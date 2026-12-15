--!strict
-- Quests (GDD 10.1). Content lives in Shared/Data/Quests; this service runs it.
-- Map: parts (or Models) tagged NPC with attribute NpcId get a "Talk" prompt; parts tagged QuestBoard get a
-- "Daily Quests" prompt; invisible parts tagged QuestArea with attribute AreaId drive "Reach" objectives.
-- Profile key `Quests` (schema v3): Active[questId] = { Progress = { [objectiveIndex] = number } },
-- Completed[questId] = true, Daily = { Day, Offered = { questId }, Done = { [questId] = true } }.
-- Progress per objective: counts for Kill/Gather/Collect/Craft/Skin/UseItem; the mastery level reached for Mastery;
-- 0/1 for Enhance, Talk, Reach, Travel and Equip. Mastery, Equip and Enhance stay done once done; Collect follows
-- the inventory and is checked again (and taken) at turn-in.
-- Remotes: AcceptQuest, TurnInQuest, AbandonQuest, TalkTo. Every check runs on the server; accept and turn-in are one
-- synchronous transaction each (check -> take -> give -> SaveNow), no yields in between (GDD 17.3).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance"))
local Items = require(DataFolder:WaitForChild("Items"))
local Monsters = require(DataFolder:WaitForChild("Monsters"))
local Npcs = require(DataFolder:WaitForChild("Npcs"))
local Quests = require(DataFolder:WaitForChild("Quests"))
local Waystones = require(DataFolder:WaitForChild("Waystones"))
local Weapons = require(DataFolder:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local NPC_TAG = "NPC"
local BOARD_TAG = "QuestBoard"
local AREA_TAG = "QuestArea"
local NPC_PROMPT = "NpcPrompt"
local BOARD_PROMPT = "QuestBoardPrompt"
local BOARD = "board" -- Giver / TurnIn of Daily quests: any part tagged QuestBoard
-- Extra studs beyond Balance.Interact.Distance, measured from the part's surface (same margin as Shop and Forge, so
-- the server never rejects while the client still shows the dialog).
local INTERACT_GRACE = 4
local PROGRESS_INTERVAL = 1 -- at most one "Progress" notification per quest per second
local SECONDS_PER_DAY = 86400

local MSG_TOO_FAR = "Move closer to %s."
local MSG_ACTIVE = "That quest is already in your log."
local MSG_DONE = "You have already completed that quest."
local MSG_DAILY_GONE = "That notice is no longer on the board."
local MSG_DAILY_DONE = "You have already done that one today."
local MSG_LEVEL = "Requires level %d."
local MSG_LOCKED = "You are not ready for that quest yet."
local MSG_LOG_FULL = "Your quest log is full (%d quests)."
local MSG_NOT_ACTIVE = "That quest is not in your log."
local MSG_NOT_DONE = "You haven't finished that quest yet."
local MSG_BRING = "Bring %d × %s."
local MSG_BAG_FULL = "Your inventory is full. Make room for the reward."
local MSG_MAIN = "Main quests can't be abandoned."
local MSG_ABANDONED = "Quest abandoned: %s"
local MSG_UNAVAILABLE = "That quest isn't available."

local QUEST_TYPES = { Main = true, Side = true, Daily = true, School = true, Profession = true }
-- Objective kinds that advance from GameEvents, and the objective field their event id must match.
local EVENT_FIELD: { [string]: string } = {
	Kill = "Target",
	Skin = "Target",
	Gather = "Item",
	Craft = "Item",
	UseItem = "Item",
	Talk = "Npc",
	Reach = "Area",
	Travel = "Waystone",
	Enhance = "", -- any weapon
}
-- Objective kinds whose goal is Count; Mastery uses Level; every other kind is a 0/1 flag.
local COUNTED = { Kill = true, Gather = true, Collect = true, Craft = true, Skin = true, UseItem = true }
local KNOWN_KINDS = {
	Kill = true,
	Gather = true,
	Collect = true,
	Craft = true,
	Skin = true,
	UseItem = true,
	Enhance = true,
	Talk = true,
	Reach = true,
	Travel = true,
	Mastery = true,
	Equip = true,
}

local QuestDefs: { [string]: any } = Quests :: any
local StackDefs: { [string]: any } = Items :: any
local WeaponItems: { [string]: any } = Weapons.Items :: any
local SchoolDefs: { [string]: any } = Weapons.Schools :: any
local MonsterDefs: { [string]: any } = Monsters :: any
local NpcDefs: { [string]: any } = Npcs :: any
local WaystoneDefs: { [string]: any } = Waystones :: any

type ProgressNotice = { Last: number, Pending: boolean, Index: number }
type PlayerState = {
	Ready: { [string]: boolean }, -- quests whose "Ready" was already sent this session
	Notices: { [string]: ProgressNotice },
	Areas: { [string]: boolean }, -- QuestArea ids the character is inside now
	Dirty: boolean,
	WarnedMissing: boolean,
}

local QuestService = {}

local PlayerDataService: any
local EconomyService: any
local InventoryService: any
local CharacterService: any
local MasteryService: any

local states: { [Player]: PlayerState } = {}
local broken: { [string]: boolean } = {} -- quests whose data failed validation; never offered or advanced
local warnedStudioNpc: { [string]: boolean } = {}

-- Helpers ------------------------------------------------------------------------------

local function notifyMessage(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

local function notifyQuest(player: Player, event: string, questId: string, text: string?)
	Net.fire("Notify", player, "Quest", { Event = event, QuestId = questId, Text = text })
end

local function stateOf(player: Player): PlayerState
	local state = states[player]
	if not state then
		state = { Ready = {}, Notices = {}, Areas = {}, Dirty = false, WarnedMissing = false }
		states[player] = state
	end
	return state
end

-- A quest definition, or nil for unknown ids, the MainOrder / DailyPool lists and quests with broken data.
local function getDef(questId: any): any
	if type(questId) ~= "string" or broken[questId] then
		return nil
	end
	local def = QuestDefs[questId]
	if type(def) == "table" and type(def.Objectives) == "table" and type(def.Type) == "string" then
		return def
	end
	return nil
end

local function npcName(npcId: string): string
	if npcId == BOARD then
		return "the Quest Board"
	end
	local def = NpcDefs[npcId]
	return if def then tostring(def.Name) else npcId
end

local function turnInOf(def: any): string
	return if type(def.TurnIn) == "string" then def.TurnIn else def.Giver
end

-- The profile's Quests table, repaired if any part is missing (profile v3 normally has it). nil if not loaded.
local function getQuests(player: Player): any
	local data = PlayerDataService:Get(player)
	if not data then
		return nil
	end
	local quests = data.Quests
	if type(quests) ~= "table" then
		local state = stateOf(player)
		if not state.WarnedMissing then
			state.WarnedMissing = true
			warn(("[Quest] %s has no Quests table in the profile (schema v3 expected); creating an empty one"):format(
				player.Name
			))
		end
		quests = {}
		data.Quests = quests
	end
	if type(quests.Active) ~= "table" then
		quests.Active = {}
	end
	if type(quests.Completed) ~= "table" then
		quests.Completed = {}
	end
	local daily = quests.Daily
	if type(daily) ~= "table" then
		daily = {}
		quests.Daily = daily
	end
	if type(daily.Day) ~= "number" then
		daily.Day = 0
	end
	if type(daily.Offered) ~= "table" then
		daily.Offered = {}
	end
	if type(daily.Done) ~= "table" then
		daily.Done = {}
	end
	return quests
end

-- Replicates `Quests` once at the end of this frame, however many objectives changed.
local function markDirty(player: Player)
	local state = stateOf(player)
	if state.Dirty then
		return
	end
	state.Dirty = true
	task.defer(function()
		state.Dirty = false
		if player.Parent then
			PlayerDataService:Replicate(player, "Quests")
		end
	end)
end

local function replicateNow(player: Player)
	stateOf(player).Dirty = false
	PlayerDataService:Replicate(player, "Quests")
end

-- Objectives ------------------------------------------------------------------------------

local function goalOf(objective: any): number
	if COUNTED[objective.Kind] then
		return math.max(math.floor(tonumber(objective.Count) or 1), 1)
	elseif objective.Kind == "Mastery" then
		return math.max(math.floor(tonumber(objective.Level) or 1), 1)
	end
	return 1
end

-- The enhance level an Enhance objective asks for (its progress itself is a 0/1 flag).
local function enhanceTarget(objective: any): number
	return math.max(math.floor(tonumber(objective.Level) or 1), 1)
end

-- Makes sure entry.Progress holds a number for every objective (quest data may gain objectives after a save).
local function ensureProgress(entry: any, def: any)
	if type(entry.Progress) ~= "table" then
		entry.Progress = {}
	end
	local progress = entry.Progress
	for index in ipairs(def.Objectives) do
		if type(progress[index]) ~= "number" then
			progress[index] = 0
		end
	end
end

local function progressAt(entry: any, index: number): number
	local value = entry.Progress[index]
	return if type(value) == "number" then value else 0
end

local function allDone(def: any, entry: any): boolean
	for index, objective in ipairs(def.Objectives) do
		if progressAt(entry, index) < goalOf(objective) then
			return false
		end
	end
	return true
end

local function itemName(id: any): string
	local def = if type(id) == "string" then (StackDefs[id] or WeaponItems[id]) else nil
	return if def then tostring(def.Name) else tostring(id)
end

local function monsterName(id: any): string
	local def = if type(id) == "string" then MonsterDefs[id] else nil
	return if def then tostring(def.Name) else tostring(id)
end

local function schoolName(id: any): string
	local def = if type(id) == "string" then SchoolDefs[id] else nil
	return if def then tostring(def.Name) else tostring(id)
end

-- "area_forest_edge" -> "Forest Edge" (same wording as the client QuestInfo).
local function areaName(id: any): string
	local text = string.gsub(tostring(id), "^area_", "")
	text = string.gsub(text, "_", " ")
	text = string.gsub(text, "(%a)([%w]*)", function(first: string, rest: string)
		return string.upper(first) .. rest
	end)
	return text
end

-- Toast text for an objective, e.g. "Defeat Wild Wolf 3/5" or "Reach Meadow (done)".
local function objectiveLine(objective: any, current: number): string
	local kind = objective.Kind
	local text: string
	if kind == "Kill" then
		text = "Defeat " .. monsterName(objective.Target)
		if type(objective.School) == "string" then
			text ..= " with " .. schoolName(objective.School)
		end
	elseif kind == "Gather" then
		text = "Gather " .. itemName(objective.Item)
	elseif kind == "Collect" then
		text = "Bring " .. itemName(objective.Item)
	elseif kind == "Craft" then
		text = "Craft " .. itemName(objective.Item)
	elseif kind == "Skin" then
		text = "Skin " .. monsterName(objective.Target)
	elseif kind == "UseItem" then
		text = "Use " .. itemName(objective.Item)
	elseif kind == "Enhance" then
		text = ("Enhance a weapon to +%d"):format(enhanceTarget(objective))
	elseif kind == "Talk" then
		text = "Talk to " .. npcName(tostring(objective.Npc))
	elseif kind == "Reach" then
		text = "Reach " .. areaName(objective.Area)
	elseif kind == "Travel" then
		local waystone = if type(objective.Waystone) == "string" then WaystoneDefs[objective.Waystone] else nil
		text = "Travel to " .. (if type(waystone) == "table" then tostring(waystone.Name) else tostring(objective.Waystone))
	elseif kind == "Mastery" then
		local goal = goalOf(objective)
		return ("%s Mastery %d/%d"):format(schoolName(objective.School), math.min(current, goal), goal)
	elseif kind == "Equip" then
		text = "Equip " .. schoolName(objective.School)
	else
		text = tostring(kind)
	end
	local goal = goalOf(objective)
	if goal > 1 then
		return ("%s %d/%d"):format(text, math.min(current, goal), goal)
	end
	return text .. " (done)"
end

-- Sends "Progress" for the objective that moved last, at most once per PROGRESS_INTERVAL per quest. A change inside
-- the interval is sent when it ends, so the last count always reaches the player.
local function queueProgress(player: Player, questId: string, index: number)
	local state = stateOf(player)
	local notice = state.Notices[questId]
	if not notice then
		notice = { Last = -math.huge, Pending = false, Index = index }
		state.Notices[questId] = notice
	end
	notice.Index = index
	local function send()
		local quests = getQuests(player)
		local def = getDef(questId)
		local entry = if quests then quests.Active[questId] else nil
		if not def or type(entry) ~= "table" or type(entry.Progress) ~= "table" then
			return
		end
		local objective = def.Objectives[notice.Index]
		if objective then
			notice.Last = os.clock()
			notifyQuest(player, "Progress", questId, objectiveLine(objective, progressAt(entry, notice.Index)))
		end
	end
	local now = os.clock()
	if now - notice.Last >= PROGRESS_INTERVAL then
		send()
	elseif not notice.Pending then
		notice.Pending = true
		task.delay(PROGRESS_INTERVAL - (now - notice.Last), function()
			notice.Pending = false
			if player.Parent and states[player] == state then
				send()
			end
		end)
	end
end

-- Sets objective `index` to `value` (clamped to 0..goal). Returns true if it changed. A rise sends "Progress"
-- unless `silent`.
local function setProgress(player: Player, questId: string, def: any, entry: any, index: number, value: number, silent: boolean): boolean
	local goal = goalOf(def.Objectives[index])
	local new = math.clamp(math.floor(value), 0, goal)
	local old = progressAt(entry, index)
	if new == old then
		return false
	end
	entry.Progress[index] = new
	markDirty(player)
	if new > old and not silent then
		queueProgress(player, questId, index)
	end
	return true
end

-- Sends "Ready" once when every objective is done; forgets it if a Collect count drops again.
local function checkReady(player: Player, questId: string, def: any, entry: any, silent: boolean)
	local ready = stateOf(player).Ready
	if allDone(def, entry) then
		if not ready[questId] then
			ready[questId] = true
			if not silent then
				notifyQuest(
					player,
					"Ready",
					questId,
					("Ready to turn in: %s (%s)"):format(tostring(def.Name), npcName(turnInOf(def)))
				)
			end
		end
	else
		ready[questId] = nil
	end
end

local function forgetQuest(player: Player, questId: string)
	local state = states[player]
	if state then
		state.Ready[questId] = nil
		state.Notices[questId] = nil
	end
end

-- State checks -----------------------------------------------------------------------------

local function equippedSchool(player: Player): string?
	local def = CharacterService:GetWeapon(player)
	return if type(def) == "table" and type(def.School) == "string" then def.School else nil
end

local function bestEnhance(player: Player): number
	local data = PlayerDataService:Get(player)
	local inventory = if data then data.Inventory else nil
	local items = if type(inventory) == "table" then inventory.Items else nil
	local best = 0
	if type(items) == "table" then
		for _, item in items do
			if type(item) == "table" then
				best = math.max(best, tonumber(item.Enhance) or 0)
			end
		end
	end
	return best
end

-- Re-evaluates the state objectives of one active quest (Mastery, Equip, Enhance, Collect, and Reach while the
-- character stands in the area), then its Ready state.
local function refreshState(player: Player, questId: string, def: any, entry: any, silent: boolean)
	local areas = stateOf(player).Areas
	local school: string? = nil
	local schoolKnown = false
	for index, objective in ipairs(def.Objectives) do
		local kind = objective.Kind
		local current = progressAt(entry, index)
		local value: number? = nil
		if kind == "Mastery" then
			value = math.max(current, MasteryService:GetLevel(player, objective.School))
		elseif kind == "Equip" then
			if not schoolKnown then
				school = equippedSchool(player)
				schoolKnown = true
			end
			value = math.max(current, if school == objective.School then 1 else 0)
		elseif kind == "Enhance" then
			value = math.max(current, if bestEnhance(player) >= enhanceTarget(objective) then 1 else 0)
		elseif kind == "Collect" then
			value = InventoryService:CountStack(player, objective.Item)
		elseif kind == "Reach" and areas[objective.Area] then
			value = 1
		end
		if value ~= nil then
			setProgress(player, questId, def, entry, index, value, silent)
		end
	end
	checkReady(player, questId, def, entry, silent)
end

local function refreshAll(player: Player, quests: any, silent: boolean)
	for questId, entry in quests.Active do
		local def = getDef(questId)
		if def and type(entry) == "table" then
			ensureProgress(entry, def)
			refreshState(player, questId, def, entry, silent)
		end
	end
end

-- Daily quests ----------------------------------------------------------------------------

local function utcDay(): number
	return os.time() // SECONDS_PER_DAY -- os.time() is UTC on Roblox servers
end

-- At the first access of each UTC day: rolls DailyCount quests from DailyPool (that the player's level allows) into
-- Daily.Offered and resets Daily.Done. Daily quests still active from an earlier day stay active and can be finished.
local function ensureDaily(player: Player, quests: any)
	local daily = quests.Daily
	local day = utcDay()
	if daily.Day == day then
		return
	end
	local data = PlayerDataService:Get(player)
	local level = if data then (tonumber(data.Level) or 1) else 1
	local fresh: { string } = {}
	local busy: { string } = {}
	local pool = if type(Quests.DailyPool) == "table" then Quests.DailyPool else {}
	for _, questId in ipairs(pool) do
		local def = getDef(questId)
		if def and def.Type == "Daily" and level >= (tonumber(def.Level) or 1) and not table.find(fresh, questId) and not table.find(busy, questId) then
			table.insert(if quests.Active[questId] then busy else fresh, questId)
		end
	end
	-- Same roll for the same player and day, even if the day is rolled again after a failed save.
	local rng = Random.new(day * 7919 + player.UserId)
	for i = #fresh, 2, -1 do
		local j = rng:NextInteger(1, i)
		fresh[i], fresh[j] = fresh[j], fresh[i]
	end
	local offered: { string } = {}
	for _, list in { fresh, busy } do
		for _, questId in list do
			if #offered >= Balance.Quests.DailyCount then
				break
			end
			table.insert(offered, questId)
		end
	end
	daily.Day = day
	daily.Offered = offered
	daily.Done = {}
	markDirty(player)
end

-- Proximity --------------------------------------------------------------------------------

-- The BasePart that represents a tagged instance (a BasePart, or a Model's PrimaryPart / first BasePart).
local function rootPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true) :: BasePart?
	end
	return nil
end

-- Distance from `position` to the surface of `part`'s box (0 inside it).
local function distanceToPart(part: BasePart, position: Vector3): number
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return Vector3.new(
		math.max(math.abs(localPos.X) - half.X, 0),
		math.max(math.abs(localPos.Y) - half.Y, 0),
		math.max(math.abs(localPos.Z) - half.Z, 0)
	).Magnitude
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- True if the player stands near the NPC `npcId` (or any QuestBoard for "board"). If the map has no such NPC at all,
-- this is true in Studio only (with a warning), so quests stay testable before the NPC is placed.
local function isNear(player: Player, npcId: string): boolean
	local position = rootPosition(player)
	if not position then
		return false
	end
	local tag = if npcId == BOARD then BOARD_TAG else NPC_TAG
	local reach = Balance.Interact.Distance + INTERACT_GRACE
	local found = false
	for _, instance in CollectionService:GetTagged(tag) do
		if tag == BOARD_TAG or instance:GetAttribute("NpcId") == npcId then
			local part = rootPart(instance)
			if part and part:IsDescendantOf(workspace) then
				found = true
				if distanceToPart(part, position) <= reach then
					return true
				end
			end
		end
	end
	if not found and RunService:IsStudio() then
		if not warnedStudioNpc[npcId] then
			warnedStudioNpc[npcId] = true
			warn(("[Quest] no %s part for %s in the map; proximity check skipped (Studio only)"):format(tag, npcId))
		end
		return true
	end
	return false
end

-- Updates which QuestArea ids the character is inside, and fires GameEvents "Reach" on entering one.
local function checkAreas(player: Player)
	local state = stateOf(player)
	local position = rootPosition(player)
	local inside: { [string]: boolean } = {}
	if position then
		for _, instance in CollectionService:GetTagged(AREA_TAG) do
			local areaId = instance:GetAttribute("AreaId")
			if type(areaId) == "string" and not inside[areaId] and instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
				if distanceToPart(instance :: BasePart, position) == 0 then
					inside[areaId] = true
				end
			end
		end
	end
	local before = state.Areas
	state.Areas = inside
	for areaId in inside do
		if not before[areaId] then
			GameEvents.Fire(player, "Reach", areaId)
		end
	end
end

-- Prompts ----------------------------------------------------------------------------------

local function setupPrompt(instance: Instance, isBoard: boolean)
	local npcId = instance:GetAttribute("NpcId")
	local npcDef = if not isBoard and type(npcId) == "string" then NpcDefs[npcId] else nil
	if not isBoard and not npcDef then
		warn(("[Quest] %s is tagged NPC but its NpcId %s is not in Data/Npcs"):format(instance:GetFullName(), tostring(npcId)))
		return
	end
	local part = rootPart(instance)
	if not part then
		warn(("[Quest] %s is tagged %s but has no BasePart"):format(instance:GetFullName(), if isBoard then BOARD_TAG else NPC_TAG))
		return
	end
	local promptName = if isBoard then BOARD_PROMPT else NPC_PROMPT
	local existing = part:FindFirstChild(promptName)
	local prompt: ProximityPrompt
	if existing and existing:IsA("ProximityPrompt") then
		prompt = existing :: ProximityPrompt
	else
		prompt = Instance.new("ProximityPrompt")
		if isBoard then
			-- Rolls today's dailies (if the day changed while online) before the client shows the board.
			prompt.Triggered:Connect(function(player: Player)
				local quests = getQuests(player)
				if quests then
					ensureDaily(player, quests)
				end
			end)
		end
	end
	prompt.Name = promptName
	prompt.ActionText = if isBoard then "Daily Quests" else "Talk"
	prompt.ObjectText = if isBoard then "Quest Board" else tostring(npcDef.Name)
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Balance.Interact.Distance
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Interaction", if isBoard then "QuestBoard" else "Npc")
	if not isBoard then
		prompt:SetAttribute("NpcId", npcId)
	end
	prompt.Parent = part
end

-- Progress from GameEvents --------------------------------------------------------------------

local function onGameEvent(player: Player, kind: string, id: string, count: number)
	local field = EVENT_FIELD[kind]
	if field == nil then
		return
	end
	local quests = getQuests(player)
	if not quests then
		return
	end
	local school: string? = nil
	local schoolKnown = false
	for questId, entry in quests.Active do
		local def = getDef(questId)
		if def and type(entry) == "table" then
			ensureProgress(entry, def)
			local changed = false
			for index, objective in ipairs(def.Objectives) do
				if objective.Kind == kind and (field == "" or objective[field] == id) then
					local current = progressAt(entry, index)
					local value = current
					if kind == "Enhance" then
						-- count = the weapon's new enhance level
						if count >= enhanceTarget(objective) then
							value = 1
						end
					elseif COUNTED[kind] then
						local counts = true
						if kind == "Kill" and type(objective.School) == "string" then
							if not schoolKnown then
								school = equippedSchool(player)
								schoolKnown = true
							end
							counts = school == objective.School
						end
						if counts then
							value = current + math.max(math.floor(count), 1)
						end
					else
						value = 1 -- Talk, Reach, Travel
					end
					if setProgress(player, questId, def, entry, index, value, false) then
						changed = true
					end
				end
			end
			if changed then
				checkReady(player, questId, def, entry, false)
			end
		end
	end
end

-- Remote handlers (arguments already checked by Net / Definitions.Validate) -------------------

local function activeNonMain(quests: any): number
	local count = 0
	for questId in quests.Active do
		local def = getDef(questId)
		if not def or def.Type ~= "Main" then
			count += 1
		end
	end
	return count
end

local function onAccept(player: Player, questId: string)
	local def = getDef(questId)
	local quests = getQuests(player)
	local data = PlayerDataService:Get(player)
	if not def or not quests or not data then
		if data then
			notifyMessage(player, MSG_UNAVAILABLE)
		end
		return
	end
	if quests.Active[questId] ~= nil then
		notifyMessage(player, MSG_ACTIVE)
		return
	end
	if def.Type == "Daily" then
		ensureDaily(player, quests)
		if not table.find(quests.Daily.Offered, questId) then
			notifyMessage(player, MSG_DAILY_GONE)
			return
		end
		if quests.Daily.Done[questId] then
			notifyMessage(player, MSG_DAILY_DONE)
			return
		end
	elseif quests.Completed[questId] and not def.Repeatable then
		notifyMessage(player, MSG_DONE)
		return
	end
	local minLevel = tonumber(def.Level) or 1
	if (tonumber(data.Level) or 1) < minLevel then
		notifyMessage(player, MSG_LEVEL:format(minLevel))
		return
	end
	if type(def.Requires) == "table" then
		for _, required in def.Requires do
			if not quests.Completed[required] then
				notifyMessage(player, MSG_LOCKED)
				return
			end
		end
	end
	if def.Type ~= "Main" and activeNonMain(quests) >= Balance.Quests.MaxActive then
		notifyMessage(player, MSG_LOG_FULL:format(Balance.Quests.MaxActive))
		return
	end
	if not isNear(player, def.Giver) then
		notifyMessage(player, MSG_TOO_FAR:format(npcName(def.Giver)))
		return
	end

	local entry = { Progress = table.create(#def.Objectives, 0) }
	quests.Active[questId] = entry
	forgetQuest(player, questId)
	refreshState(player, questId, def, entry, true) -- state objectives that are already true count at once
	stateOf(player).Ready[questId] = nil -- so a quest that is ready on accept still announces it below
	replicateNow(player)
	notifyQuest(player, "Accepted", questId, tostring(def.Name))
	checkReady(player, questId, def, entry, false)
end

-- Inventory slots the rewards need, and slots that taking the Collect items frees.
local function rewardSlots(player: Player, rewardItems: any, inputs: { [string]: number }): (number, number)
	local needed = 0
	if type(rewardItems) == "table" then
		for id, n in rewardItems do
			local count = math.floor(tonumber(n) or 0)
			if count > 0 then
				if StackDefs[id] then
					if InventoryService:CountStack(player, id) - (inputs[id] or 0) <= 0 then
						needed += 1
					end
				elseif WeaponItems[id] then
					needed += count
				end
			end
		end
	end
	local freed = 0
	for id, count in inputs do
		local refilled = type(rewardItems) == "table" and (tonumber(rewardItems[id]) or 0) > 0
		if InventoryService:CountStack(player, id) == count and not refilled then
			freed += 1
		end
	end
	return needed, freed
end

local function grantRewards(player: Player, questId: string, rewards: any)
	if type(rewards) ~= "table" then
		return
	end
	local reason = "Quest:" .. questId
	local gold = math.floor(tonumber(rewards.Gold) or 0)
	if gold > 0 then
		EconomyService:AddGold(player, gold, reason)
	end
	if type(rewards.Items) == "table" then
		for id, n in rewards.Items do
			local count = math.floor(tonumber(n) or 0)
			if count > 0 then
				if StackDefs[id] then
					if not InventoryService:AddStack(player, id, count) then
						warn(("[Quest] %s: could not add %d × %s for %s"):format(player.Name, count, tostring(id), questId))
					end
				elseif WeaponItems[id] then
					for _ = 1, count do
						if not InventoryService:CreateItem(player, id) then
							warn(("[Quest] %s: could not create %s for %s"):format(player.Name, tostring(id), questId))
						end
					end
				end
			end
		end
	end
	local gems = math.floor(tonumber(rewards.Gems) or 0)
	if gems > 0 then
		-- No GemService yet; LoginRewardService adds Gems to the profile the same way.
		local data = PlayerDataService:Get(player)
		if data then
			data.Gems = math.max(math.floor(tonumber(data.Gems) or 0), 0) + gems
			PlayerDataService:Replicate(player, "Gems")
		end
	end
	local mastery = rewards.Mastery
	if type(mastery) == "table" and type(mastery.School) == "string" and (tonumber(mastery.XP) or 0) > 0 then
		MasteryService:AddXP(player, mastery.School, tonumber(mastery.XP) or 0)
	end
	local xp = tonumber(rewards.XP) or 0
	if xp > 0 then
		CharacterService:AddXP(player, xp)
	end
end

local function onTurnIn(player: Player, questId: string)
	local quests = getQuests(player)
	if not quests then
		return
	end
	local entry = quests.Active[questId]
	local def = getDef(questId)
	if type(entry) ~= "table" or not def then
		notifyMessage(player, MSG_NOT_ACTIVE)
		return
	end
	local turnIn = turnInOf(def)
	if not isNear(player, turnIn) then
		notifyMessage(player, MSG_TOO_FAR:format(npcName(turnIn)))
		return
	end
	ensureProgress(entry, def)
	refreshState(player, questId, def, entry, true)
	if not allDone(def, entry) then
		notifyMessage(player, MSG_NOT_DONE)
		return
	end
	local inputs: { [string]: number } = {}
	for _, objective in ipairs(def.Objectives) do
		if objective.Kind == "Collect" then
			inputs[objective.Item] = (inputs[objective.Item] or 0) + goalOf(objective)
		end
	end
	for id, count in inputs do
		if InventoryService:CountStack(player, id) < count then
			notifyMessage(player, MSG_BRING:format(count, itemName(id)))
			return
		end
	end
	local rewards = def.Rewards
	local needed, freed = rewardSlots(player, if type(rewards) == "table" then rewards.Items else nil, inputs)
	if needed > 0 and InventoryService:FreeSlots(player) + freed < needed then
		notifyMessage(player, MSG_BAG_FULL)
		return
	end
	if next(inputs) ~= nil and not InventoryService:Consume(player, inputs) then
		notifyMessage(player, MSG_NOT_DONE)
		return
	end

	quests.Active[questId] = nil
	if def.Type == "Daily" then
		quests.Daily.Done[questId] = true
	else
		quests.Completed[questId] = true
	end
	forgetQuest(player, questId)
	replicateNow(player)
	notifyQuest(player, "Completed", questId, tostring(def.Name))
	grantRewards(player, questId, rewards)
	PlayerDataService:SaveNow(player)
end

local function onAbandon(player: Player, questId: string)
	local quests = getQuests(player)
	if not quests then
		return
	end
	if quests.Active[questId] == nil then
		notifyMessage(player, MSG_NOT_ACTIVE)
		return
	end
	local def = getDef(questId)
	if def and def.Type == "Main" then
		notifyMessage(player, MSG_MAIN)
		return
	end
	quests.Active[questId] = nil
	forgetQuest(player, questId)
	replicateNow(player)
	notifyMessage(player, MSG_ABANDONED:format(if def then tostring(def.Name) else questId))
end

-- TalkTo(npcId): sent when an NPC dialog opens. Counts Talk objectives through GameEvents if the NPC is near.
local function onTalkTo(player: Player, npcId: string)
	if NpcDefs[npcId] == nil or not PlayerDataService:Get(player) then
		return
	end
	if not isNear(player, npcId) then
		return
	end
	GameEvents.Fire(player, "Talk", npcId)
end

-- Data validation --------------------------------------------------------------------------

-- Checks every quest against the other data modules once at start. Quests with bad ids are disabled with a warning,
-- so a typo in a new row can't break turn-ins.
local function validateData()
	local function bad(questId: string, problem: string)
		broken[questId] = true
		warn(("[Quest] %s disabled: %s"):format(questId, problem))
	end
	for questId, def in QuestDefs do
		if questId == "MainOrder" or questId == "DailyPool" then
			continue
		end
		if type(def) ~= "table" or type(def.Objectives) ~= "table" or #def.Objectives == 0 then
			bad(questId, "no Objectives")
			continue
		end
		if not string.match(questId, "^[%l%d_]+$") or #questId > 40 then
			bad(questId, "id must be lowercase letters, digits and _ (max 40), or the remotes reject it")
		end
		if not QUEST_TYPES[def.Type] then
			bad(questId, "unknown Type " .. tostring(def.Type))
		end
		local giverOk = if def.Type == "Daily" then (def.Giver == BOARD or NpcDefs[def.Giver] ~= nil) else NpcDefs[def.Giver] ~= nil
		if not giverOk then
			bad(questId, "unknown Giver " .. tostring(def.Giver))
		end
		if def.TurnIn ~= nil and def.TurnIn ~= BOARD and NpcDefs[def.TurnIn] == nil then
			bad(questId, "unknown TurnIn " .. tostring(def.TurnIn))
		end
		if def.School ~= nil then
			local giver = NpcDefs[def.Giver]
			if SchoolDefs[def.School] == nil or not giver or giver.School ~= def.School then
				bad(questId, ("School %s must match the giver's school"):format(tostring(def.School)))
			end
		end
		if def.Requires ~= nil then
			if type(def.Requires) ~= "table" then
				bad(questId, "Requires must be a list")
			else
				for _, required in def.Requires do
					local other = QuestDefs[required]
					if type(other) ~= "table" or type(other.Objectives) ~= "table" then
						bad(questId, "Requires unknown quest " .. tostring(required))
					end
				end
			end
		end
		for index, objective in ipairs(def.Objectives) do
			local kind = if type(objective) == "table" then objective.Kind else nil
			local problem: string? = nil
			if not KNOWN_KINDS[kind] then
				problem = "unknown Kind " .. tostring(kind)
			elseif (kind == "Kill" or kind == "Skin") and MonsterDefs[objective.Target] == nil then
				problem = "unknown Target " .. tostring(objective.Target)
			elseif kind == "Kill" and objective.School ~= nil and SchoolDefs[objective.School] == nil then
				problem = "unknown School " .. tostring(objective.School)
			elseif (kind == "Gather" or kind == "Collect" or kind == "UseItem") and StackDefs[objective.Item] == nil then
				problem = "unknown stack Item " .. tostring(objective.Item)
			elseif kind == "Craft" and StackDefs[objective.Item] == nil and WeaponItems[objective.Item] == nil then
				problem = "unknown Item " .. tostring(objective.Item)
			elseif kind == "Talk" and NpcDefs[objective.Npc] == nil then
				problem = "unknown Npc " .. tostring(objective.Npc)
			elseif kind == "Reach" and type(objective.Area) ~= "string" then
				problem = "Area must be a string"
			elseif kind == "Travel" and WaystoneDefs[objective.Waystone] == nil then
				problem = "unknown Waystone " .. tostring(objective.Waystone)
			elseif (kind == "Mastery" or kind == "Equip") and SchoolDefs[objective.School] == nil then
				problem = "unknown School " .. tostring(objective.School)
			end
			if problem then
				bad(questId, ("objective %d: %s"):format(index, problem))
			end
		end
		local rewards = def.Rewards
		if type(rewards) == "table" then
			if type(rewards.Items) == "table" then
				for id in rewards.Items do
					if StackDefs[id] == nil and WeaponItems[id] == nil then
						bad(questId, "unknown reward item " .. tostring(id))
					end
				end
			end
			if type(rewards.Mastery) == "table" and SchoolDefs[rewards.Mastery.School] == nil then
				bad(questId, "unknown reward Mastery school " .. tostring(rewards.Mastery.School))
			end
		end
	end
	for _, listName in { "MainOrder", "DailyPool" } do
		local list = QuestDefs[listName]
		if type(list) == "table" then
			for _, questId in list do
				if getDef(questId) == nil then
					warn(("[Quest] Quests.%s lists %s, which is missing or disabled"):format(listName, tostring(questId)))
				end
			end
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------------

local function onProfileLoaded(player: Player, _data: any)
	local quests = getQuests(player)
	if not quests then
		return
	end
	ensureDaily(player, quests)
	-- Silent: quests that were already ready before the player left don't toast again on join.
	refreshAll(player, quests, true)
end

-- Every ReachCheckInterval: day change, QuestArea positions, and the state objectives of every active quest.
local function tick()
	for _, player in PlayerDataService:GetLoadedPlayers() do
		local ok, err = pcall(function()
			local quests = getQuests(player)
			if not quests then
				return
			end
			ensureDaily(player, quests)
			checkAreas(player)
			refreshAll(player, quests, false)
		end)
		if not ok then
			warn(("[Quest] tick failed for %s: %s"):format(player.Name, tostring(err)))
		end
	end
end

function QuestService:Init(registry)
	PlayerDataService = registry.PlayerDataService
	EconomyService = registry.EconomyService
	InventoryService = registry.InventoryService
	CharacterService = registry.CharacterService
	MasteryService = registry.MasteryService
end

function QuestService:Start()
	validateData()

	for _, instance in CollectionService:GetTagged(NPC_TAG) do
		setupPrompt(instance, false)
	end
	CollectionService:GetInstanceAddedSignal(NPC_TAG):Connect(function(instance)
		setupPrompt(instance, false)
	end)
	for _, instance in CollectionService:GetTagged(BOARD_TAG) do
		setupPrompt(instance, true)
	end
	CollectionService:GetInstanceAddedSignal(BOARD_TAG):Connect(function(instance)
		setupPrompt(instance, true)
	end)

	GameEvents.Connect(onGameEvent)

	Net.on("AcceptQuest", function(player: Player, questId: any)
		onAccept(player, questId)
	end)
	Net.on("TurnInQuest", function(player: Player, questId: any)
		onTurnIn(player, questId)
	end)
	Net.on("AbandonQuest", function(player: Player, questId: any)
		onAbandon(player, questId)
	end)
	Net.on("TalkTo", function(player: Player, npcId: any)
		onTalkTo(player, npcId)
	end)

	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	PlayerDataService.Loaded:Connect(onProfileLoaded)
	for _, player in PlayerDataService:GetLoadedPlayers() do
		task.spawn(onProfileLoaded, player, PlayerDataService:Get(player))
	end

	task.spawn(function()
		while true do
			task.wait(Balance.Quests.ReachCheckInterval)
			tick()
		end
	end)
end

return QuestService
