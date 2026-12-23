--!strict
-- Quests (GDD 10.1). Content lives in Shared/Data/Quests; this service runs it.
-- Map: parts (or Models) tagged NPC with attribute NpcId get a "Talk" prompt; parts tagged QuestBoard get a
-- "Daily Quests" prompt; invisible parts tagged QuestArea with attribute AreaId drive "Reach" objectives.
-- None of them is required: the dungeon place has none, and there only kills and state objectives advance.
-- Profile key `Quests` (schema v3): Active[questId] = { Progress = { [objectiveIndex] = number } },
-- Completed[questId] = true, Daily = { Day, Offered = { questId }, Done = { [questId] = true } }.
-- Progress per objective: counts for Kill/Gather/Collect/Craft/Skin/UseItem; the mastery level reached for Mastery;
-- 0/1 for Enhance, Talk, Reach, Travel and Equip. Mastery, Equip and Enhance stay done once done; Collect follows
-- the inventory and is checked again (and taken) at turn-in.
-- Remotes: AcceptQuest, TurnInQuest, AbandonQuest, TalkTo. Every check runs on the server; accept and turn-in are one
-- synchronous transaction each (check -> take -> give -> SaveNow), no yields in between (GDD 17.3).
-- Hidden quests (Slice 7): a Hidden quest without Requires starts only on TalkTo at its Giver when the server-only
-- rules in ServerStorage.Data.HiddenQuests hold (otherwise the rule's hint goes out); AcceptQuest refuses it.
-- Every turn-in fires GameEvents "QuestComplete" (questId) after Completed is set and SaveNow is called
-- (WorldBossService: Data/WorldBosses.UnlockQuest).
-- Studio dev hook (execute_luau): QuestService:DevSetQuest(player, questId, "Active" | "Ready" | "Completed" | "Clear").
-- Plan 1.0 opening (Quests.Switches.NewOpening, off by default; E-quests.md "Hero origin and the first 10 minutes"):
--   AutoAccept = true on a Main quest starts it without a giver as soon as its Level and Requires hold (on load,
--   after each turn-in and every tick). Objective { Kind = "Origin" }: done once the profile has an origin
--   (Origin.Id, A's OriginService; GameEvents "Origin"). { Kind = "Equip", School = "Any" }: any school weapon.
--   TurnIn = "school_trainer": any NPC with a School. Rewards.SchoolWeapon = { [school] = { itemId, fallback... } }:
--   one Bound weapon of the equipped school (Sword if none), the first id that exists in Data/Weapons.
--   Active entries carry Sig (one string per objective); when a quest's objective list changed since the entry was
--   saved, progress is remapped by matching objectives. Entries saved before Sig existed are read against
--   Quests.Legacy (the objective lists a switch replaced) or the current list.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance"))
local Items = require(DataFolder:WaitForChild("Items"))
local Lines = require(DataFolder:WaitForChild("Lines"))
local Monsters = require(DataFolder:WaitForChild("Monsters"))
local Npcs = require(DataFolder:WaitForChild("Npcs"))
local Places = require(DataFolder:WaitForChild("Places"))
local Dungeons = require(DataFolder:WaitForChild("Dungeons"))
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
local SCHOOL_TRAINER = "school_trainer" -- TurnIn: any NPC with a School (Data/Npcs)
local ANY_SCHOOL = "Any" -- Equip objective: a weapon of any school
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

local QUEST_TYPES = { Main = true, Side = true, Daily = true, School = true, Profession = true, Hidden = true }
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
	DungeonClear = "Dungeon", -- DungeonService, when the player opens the run's chest (Slice 6)
	Origin = "", -- OriginService, when an origin is confirmed (Plan 1.0); also checked as state (profile Origin.Id)
}
-- Objective kinds whose goal is Count; Mastery uses Level; every other kind is a 0/1 flag.
local COUNTED =
	{ Kill = true, Gather = true, Collect = true, Craft = true, Skin = true, UseItem = true, DungeonClear = true }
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
	DungeonClear = true,
	Origin = true,
}

local QuestDefs: { [string]: any } = Quests :: any
local StackDefs: { [string]: any } = Items :: any
local WeaponItems: { [string]: any } = Weapons.Items :: any
local SchoolDefs: { [string]: any } = Weapons.Schools :: any
local MonsterDefs: { [string]: any } = Monsters :: any
local NpcDefs: { [string]: any } = Npcs :: any
local PlaceDefs: any = Places

-- This server's Data/Places key (Slice 9). Before Places.CurrentKey exists: "AncientRuins" in the dungeon, else
-- "Greenhaven".
local function currentPlaceKey(): string
	if type(PlaceDefs.CurrentKey) == "function" then
		return PlaceDefs.CurrentKey()
	end
	return if Places.Current() == "Dungeon" then "AncientRuins" else "Greenhaven"
end

-- The Place whose map holds a quest NPC (Data/Npcs Place) or a Reach area (Quests.Areas); nil means Greenhaven.
local function npcPlace(npcId: any): string
	local def = if type(npcId) == "string" then NpcDefs[npcId] else nil
	return if type(def) == "table" and type(def.Place) == "string" then def.Place else "Greenhaven"
end

local function areaPlace(areaId: any): string
	local areas = QuestDefs.Areas
	local place = if type(areas) == "table" and type(areaId) == "string" then areas[areaId] else nil
	return if type(place) == "string" then place else "Greenhaven"
end
local WaystoneDefs: { [string]: any } = Waystones :: any
local DungeonDefs: { [string]: any } = Dungeons :: any
local LegacyDefs: { [string]: any } = if type(Quests.Legacy) == "table" then Quests.Legacy :: any else {}
local NEW_OPENING = type(Quests.Switches) == "table" and Quests.Switches.NewOpening == true
local autoAcceptIds: { string } = {} -- Main quests with AutoAccept, filled by validateData

type ProgressNotice = { Last: number, Pending: thread?, Index: number }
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
-- Reveal rules of hidden chains (ServerStorage.Data.HiddenQuests), loaded in Start.
local Reveals: { [string]: any } = {}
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
	elseif npcId == SCHOOL_TRAINER then
		return "a school trainer"
	end
	local def = NpcDefs[npcId]
	return if def then tostring(def.Name) else npcId
end

local function turnInOf(def: any): string
	return if type(def.TurnIn) == "string" then def.TurnIn else def.Giver
end

-- Objective signature: what an objective counts, whatever its position in the list.
local function objectiveSig(objective: any): string
	if type(objective) ~= "table" then
		return ""
	end
	local key = objective.Target
		or objective.Item
		or objective.Npc
		or objective.Area
		or objective.Waystone
		or objective.Dungeon
		or objective.School
		or objective.Level
	return tostring(objective.Kind) .. ":" .. tostring(key)
end

local function sigsOf(objectives: any): { string }
	local list = {}
	if type(objectives) == "table" then
		for index, objective in ipairs(objectives) do
			list[index] = objectiveSig(objective)
		end
	end
	return list
end

-- Remaps a saved entry's progress when the quest's objective list changed since it was saved (by matching
-- signatures; unmatched new objectives start at 0), then stamps the current signatures on it.
local function reconcile(questId: string, entry: any, def: any)
	local current = sigsOf(def.Objectives)
	local saved: any = entry.Sig
	if type(saved) ~= "table" then
		local legacy = LegacyDefs[questId]
		saved = if type(legacy) == "table" then sigsOf(legacy) else current
	end
	local same = #saved == #current
	if same then
		for index, sig in current do
			if saved[index] ~= sig then
				same = false
				break
			end
		end
	end
	if not same then
		local old = if type(entry.Progress) == "table" then entry.Progress else {}
		local used: { [number]: boolean } = {}
		local progress = table.create(#current, 0)
		for index, sig in current do
			for oldIndex, oldSig in saved do
				if not used[oldIndex] and oldSig == sig then
					used[oldIndex] = true
					progress[index] = if type(old[oldIndex]) == "number" then old[oldIndex] else 0
					break
				end
			end
		end
		entry.Progress = progress
	end
	entry.Sig = current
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
			warn(
				("[Quest] %s has no Quests table in the profile (schema v3 expected); creating an empty one"):format(
					player.Name
				)
			)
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
		text = "Travel to "
			.. (if type(waystone) == "table" then tostring(waystone.Name) else tostring(objective.Waystone))
	elseif kind == "Mastery" then
		local goal = goalOf(objective)
		return ("%s Mastery %d/%d"):format(schoolName(objective.School), math.min(current, goal), goal)
	elseif kind == "Equip" then
		text = if objective.School == ANY_SCHOOL
			then "Take up a weapon in a school hall"
			else "Equip " .. schoolName(objective.School)
	elseif kind == "Origin" then
		text = "Awaken at the obelisk"
	elseif kind == "DungeonClear" then
		local dungeon = if type(objective.Dungeon) == "string" then DungeonDefs[objective.Dungeon] else nil
		text = "Clear the "
			.. (if type(dungeon) == "table" then tostring(dungeon.Name) else tostring(objective.Dungeon))
	else
		text = tostring(kind)
	end
	local goal = goalOf(objective)
	if goal > 1 then
		return ("%s %d/%d"):format(text, math.min(current, goal), goal)
	end
	return text .. " (done)"
end

-- Sends the notice's "Progress" line now (skipped if the quest is no longer active).
local function sendProgress(player: Player, questId: string, notice: ProgressNotice)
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

-- Cancels the delayed send of a quest's notice, if one is waiting. Returns true if one was.
local function cancelPending(notice: ProgressNotice?): boolean
	local thread = if notice then notice.Pending else nil
	if notice and thread then
		notice.Pending = nil
		task.cancel(thread)
		return true
	end
	return false
end

-- Sends "Progress" for the objective that moved last, at most once per PROGRESS_INTERVAL per quest. A change inside
-- the interval is sent when it ends, so the last count always reaches the player. Anything that must follow the
-- last count (the "Ready" notice) calls flushProgress first.
local function queueProgress(player: Player, questId: string, index: number)
	local state = stateOf(player)
	local notice = state.Notices[questId]
	if not notice then
		notice = { Last = -math.huge, Pending = nil, Index = index }
		state.Notices[questId] = notice
	end
	notice.Index = index
	local now = os.clock()
	if now - notice.Last >= PROGRESS_INTERVAL then
		sendProgress(player, questId, notice)
	elseif not notice.Pending then
		local pending = notice
		pending.Pending = task.delay(PROGRESS_INTERVAL - (now - pending.Last), function()
			pending.Pending = nil
			if player.Parent and states[player] == state and state.Notices[questId] == pending then
				sendProgress(player, questId, pending)
			end
		end)
	end
end

-- Sends a quest's throttled "Progress" now if one is waiting, so the next notice can't overtake it.
local function flushProgress(player: Player, questId: string)
	local state = states[player]
	local notice = if state then state.Notices[questId] else nil
	if notice and cancelPending(notice) then
		sendProgress(player, questId, notice)
	end
end

-- Sets objective `index` to `value` (clamped to 0..goal). Returns true if it changed. A rise sends "Progress"
-- unless `silent`.
local function setProgress(
	player: Player,
	questId: string,
	def: any,
	entry: any,
	index: number,
	value: number,
	silent: boolean
): boolean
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
				-- The last count first: a throttled "Progress" (e.g. "Wolves 5/5") is still waiting on its timer.
				flushProgress(player, questId)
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
		cancelPending(state.Notices[questId])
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
			local matches = school ~= nil and (objective.School == ANY_SCHOOL or school == objective.School)
			value = math.max(current, if matches then 1 else 0)
		elseif kind == "Origin" then
			local data = PlayerDataService:Get(player)
			local origin = if data then (data :: any).Origin else nil
			local awakened = type(origin) == "table" and type(origin.Id) == "string" and origin.Id ~= ""
			value = math.max(current, if awakened then 1 else 0)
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
			if type(entry.Sig) ~= "table" or #entry.Sig ~= #def.Objectives then
				reconcile(questId, entry, def)
			end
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
		if
			def
			and def.Type == "Daily"
			and level >= (tonumber(def.Level) or 1)
			and not table.find(fresh, questId)
			and not table.find(busy, questId)
		then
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
	if npcId == SCHOOL_TRAINER then
		for trainerId, trainer in NpcDefs do
			if type(trainer) == "table" and type(trainer.School) == "string" and isNear(player, trainerId) then
				return true
			end
		end
		return false
	end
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
	-- Studio leniency for maps still being built, for NPCs (and boards) that belong to this Place only. Not in the
	-- dungeon: it has no NPCs or boards by design, and nothing may be accepted or turned in there (CONTRACTS
	-- "Slice 6"), in Studio as in a live server. Boards are hub only (Slice 9: dailies stay in Greenhaven).
	local here = currentPlaceKey()
	local belongsHere = if npcId == BOARD then here == "Greenhaven" else npcPlace(npcId) == here
	if not found and RunService:IsStudio() and Places.Current() ~= "Dungeon" and belongsHere then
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
			if
				type(areaId) == "string"
				and not inside[areaId]
				and instance:IsA("BasePart")
				and instance:IsDescendantOf(workspace)
			then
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
		warn(
			("[Quest] %s is tagged NPC but its NpcId %s is not in Data/Npcs"):format(
				instance:GetFullName(),
				tostring(npcId)
			)
		)
		return
	end
	local part = rootPart(instance)
	if not part then
		warn(
			("[Quest] %s is tagged %s but has no BasePart"):format(
				instance:GetFullName(),
				if isBoard then BOARD_TAG else NPC_TAG
			)
		)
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

local function hasRequires(def: any): boolean
	return type(def.Requires) == "table" and #def.Requires > 0
end

-- The first step of a hidden chain: Hidden with no Requires. Only a reveal (TalkTo) can start it.
local function revealOnly(def: any): boolean
	return def.Type == "Hidden" and not hasRequires(def)
end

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

-- Puts the quest in the log (every check already passed) and announces it.
local function startQuest(player: Player, questId: string, def: any, quests: any)
	local entry = { Progress = table.create(#def.Objectives, 0), Sig = sigsOf(def.Objectives) }
	quests.Active[questId] = entry
	forgetQuest(player, questId)
	refreshState(player, questId, def, entry, true) -- state objectives that are already true count at once
	stateOf(player).Ready[questId] = nil -- so a quest that is ready on accept still announces it below
	replicateNow(player)
	notifyQuest(player, "Accepted", questId, tostring(def.Name))
	checkReady(player, questId, def, entry, false)
end

-- Starts every AutoAccept Main quest whose Level and Requires hold (no giver, no proximity check).
local function autoAccept(player: Player, quests: any)
	if #autoAcceptIds == 0 then
		return
	end
	local data = PlayerDataService:Get(player)
	if not data then
		return
	end
	local level = tonumber(data.Level) or 1
	for _, questId in autoAcceptIds do
		local def = getDef(questId)
		if
			def
			and quests.Active[questId] == nil
			and not quests.Completed[questId]
			and level >= (tonumber(def.Level) or 1)
		then
			local ready = true
			if type(def.Requires) == "table" then
				for _, required in def.Requires do
					if not quests.Completed[required] then
						ready = false
						break
					end
				end
			end
			if ready then
				startQuest(player, questId, def, quests)
			end
		end
	end
end

-- New opening only: a player already past the old opening (any other quest of the main chain completed or active)
-- counts main_on_the_road as done, so the reordered chain can't lock them out.
local OPENING_FIRST = "main_on_the_road"
local function grandfatherOpening(quests: any)
	if not NEW_OPENING or quests.Completed[OPENING_FIRST] or quests.Active[OPENING_FIRST] ~= nil then
		return
	end
	local order = QuestDefs.MainOrder
	if type(order) ~= "table" then
		return
	end
	for _, questId in order do
		if questId ~= OPENING_FIRST and (quests.Completed[questId] or quests.Active[questId] ~= nil) then
			quests.Completed[OPENING_FIRST] = true
			return
		end
	end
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
	if revealOnly(def) then
		notifyMessage(player, MSG_UNAVAILABLE)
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

	startQuest(player, questId, def, quests)
end

-- Inventory slots the rewards need, and slots that taking the Collect items frees.
-- The weapon id a Rewards.SchoolWeapon table gives this player: the equipped school (Sword if none), first id in its
-- list that exists in Data/Weapons. nil if the rewards have none.
local function schoolWeaponId(player: Player, rewards: any): string?
	local bySchool = if type(rewards) == "table" then rewards.SchoolWeapon else nil
	if type(bySchool) ~= "table" then
		return nil
	end
	local choices = bySchool[equippedSchool(player) or "Sword"]
	if type(choices) == "string" then
		choices = { choices }
	end
	if type(choices) ~= "table" then
		return nil
	end
	for _, id in choices do
		if type(id) == "string" and WeaponItems[id] then
			return id
		end
	end
	return nil
end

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
						warn(
							("[Quest] %s: could not add %d × %s for %s"):format(
								player.Name,
								count,
								tostring(id),
								questId
							)
						)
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
	if rewards.SchoolWeapon ~= nil then
		local weaponId = schoolWeaponId(player, rewards)
		-- Bound like the starters (B): an alt can't hand the first Rare weapon to a fresh character.
		if not weaponId or not InventoryService:CreateItem(player, weaponId, { Bound = true }) then
			warn(("[Quest] %s: could not give the school weapon for %s"):format(player.Name, questId))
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
	if schoolWeaponId(player, rewards) then
		needed += 1
	end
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
	GameEvents.Fire(player, "QuestComplete", questId)
	autoAccept(player, quests)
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

-- The first rule of a reveal that the player fails, as a hint line; nil when every rule holds.
local function failedHint(rule: any, def: any, data: any): string?
	local hints: any = if type(rule.Hints) == "table" then rule.Hints else {}
	local needLevel = math.max(tonumber(rule.Level) or 1, tonumber(def.Level) or 1)
	if (tonumber(data.Level) or 1) < needLevel then
		return if type(hints.Level) == "string" then hints.Level else MSG_LEVEL:format(needLevel)
	end
	if type(rule.DungeonClears) == "table" then
		local dungeons: any = if type(data.Dungeon) == "table" then data.Dungeon else {}
		for dungeonId, need in rule.DungeonClears do
			local record = dungeons[dungeonId]
			local clears = if type(record) == "table" then tonumber(record.Clears) or 0 else 0
			if clears < (tonumber(need) or 1) then
				return if type(hints.DungeonClears) == "string" then hints.DungeonClears else MSG_LOCKED
			end
		end
	end
	return nil
end

-- Starts every hidden chain revealed at this NPC whose rules hold, or sends the hint of the first failed rule.
-- Quests already active or completed are skipped silently.
local function revealAt(player: Player, npcId: string)
	local quests = getQuests(player)
	local data = PlayerDataService:Get(player)
	if not quests or type(data) ~= "table" then
		return
	end
	for questId, rule in Reveals do
		if rule.At ~= npcId then
			continue
		end
		local def = getDef(questId)
		if not def or quests.Active[questId] ~= nil or quests.Completed[questId] then
			continue
		end
		local hint = failedHint(rule, def, data)
		if hint then
			notifyMessage(player, hint)
		elseif activeNonMain(quests) >= Balance.Quests.MaxActive then
			notifyMessage(player, MSG_LOG_FULL:format(Balance.Quests.MaxActive))
		else
			startQuest(player, questId, def, quests)
		end
	end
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
	revealAt(player, npcId)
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
		if type(questId) == "string" and string.match(questId, "^%u") then
			continue -- MainOrder, DailyPool, Areas, Switches, NewOpening, Legacy (quest ids are lowercase)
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
		local giverOk = if def.Type == "Daily"
			then (def.Giver == BOARD or NpcDefs[def.Giver] ~= nil)
			else NpcDefs[def.Giver] ~= nil
		if not giverOk then
			bad(questId, "unknown Giver " .. tostring(def.Giver))
		end
		if
			def.TurnIn ~= nil
			and def.TurnIn ~= BOARD
			and def.TurnIn ~= SCHOOL_TRAINER
			and NpcDefs[def.TurnIn] == nil
		then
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
			elseif (kind == "Kill" or kind == "Skin") and type(objective.Target) ~= "string" then
				problem = "Target must be a monster id"
			elseif
				(
					(kind == "Kill" and objective.School ~= nil)
					or kind == "Mastery"
					or (kind == "Equip" and objective.School ~= ANY_SCHOOL)
				) and SchoolDefs[objective.School] == nil
			then
				problem = "unknown School " .. tostring(objective.School)
			elseif
				(kind == "Gather" or kind == "Collect" or kind == "UseItem") and StackDefs[objective.Item] == nil
			then
				problem = "unknown stack Item " .. tostring(objective.Item)
			elseif kind == "Craft" and StackDefs[objective.Item] == nil and WeaponItems[objective.Item] == nil then
				problem = "unknown Item " .. tostring(objective.Item)
			elseif kind == "Talk" and NpcDefs[objective.Npc] == nil then
				problem = "unknown Npc " .. tostring(objective.Npc)
			elseif kind == "Reach" and type(objective.Area) ~= "string" then
				problem = "Area must be a string"
			elseif kind == "Travel" and WaystoneDefs[objective.Waystone] == nil then
				problem = "unknown Waystone " .. tostring(objective.Waystone)
			elseif kind == "DungeonClear" and DungeonDefs[objective.Dungeon] == nil then
				problem = "unknown Dungeon " .. tostring(objective.Dungeon)
			end
			if problem then
				bad(questId, ("objective %d: %s"):format(index, problem))
			elseif (kind == "Kill" or kind == "Skin") and MonsterDefs[objective.Target] == nil then
				-- Soft: the quest stays enabled (a monster may land in Data/Monsters later), but this objective can't
				-- progress until it does.
				warn(
					("[Quest] %s objective %d: monster %s is not in Data/Monsters yet; it can't progress"):format(
						questId,
						index,
						tostring(objective.Target)
					)
				)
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
	for questId, rule in Reveals do
		local def = QuestDefs[questId]
		local problem: string? = nil
		if type(rule) ~= "table" or type(rule.At) ~= "string" or NpcDefs[rule.At] == nil then
			problem = "reveal rule needs At = a known npcId"
		elseif type(def) ~= "table" then
			problem = "reveal rule for a quest that doesn't exist"
		elseif def.Type ~= "Hidden" or hasRequires(def) then
			problem = "reveal rules are only for Hidden quests without Requires"
		elseif def.Giver ~= rule.At then
			problem = "reveal At must be the quest's Giver"
		elseif rule.DungeonClears ~= nil and type(rule.DungeonClears) ~= "table" then
			problem = "DungeonClears must be { [dungeonId] = n }"
		end
		if problem then
			broken[questId] = true
			warn(("[Quest] %s disabled: %s"):format(questId, problem))
		end
	end
	for questId, def in QuestDefs do
		if type(def) == "table" and def.Type == "Hidden" and not hasRequires(def) and Reveals[questId] == nil then
			warn(
				("[Quest] %s is Hidden with no Requires and no HiddenQuests rule: nobody can start it"):format(questId)
			)
		end
	end
	-- Slice 9: every Reach area should say which Place holds it, and every Place named must exist. Warn only.
	local areas = QuestDefs.Areas
	local placesKnown = type(PlaceDefs.Get) == "function" -- Data/Places has the zone entries (Slice 9 landed)
	local function checkPlace(what: string, place: any)
		if placesKnown and type(PlaceDefs[place]) ~= "table" then
			warn(("[Quest] %s names Place %s, which is not in Data/Places"):format(what, tostring(place)))
		end
	end
	if type(areas) == "table" then
		for areaId, place in areas do
			checkPlace("Quests.Areas." .. tostring(areaId), place)
		end
	end
	for npcId, def in NpcDefs do
		if type(def) == "table" and def.Place ~= nil then
			checkPlace("Data/Npcs." .. tostring(npcId), def.Place)
		end
	end
	for questId, def in QuestDefs do
		if type(def) == "table" and type(def.Objectives) == "table" then
			for _, objective in ipairs(def.Objectives) do
				if
					type(objective) == "table"
					and objective.Kind == "Reach"
					and type(objective.Area) == "string"
					and (type(areas) ~= "table" or areas[objective.Area] == nil)
				then
					warn(
						("[Quest] %s: area %s is not in Quests.Areas (assumed Greenhaven)"):format(
							questId,
							objective.Area
						)
					)
				end
			end
		end
	end
	for _, listName in { "MainOrder", "DailyPool" } do
		local list = QuestDefs[listName]
		if type(list) == "table" then
			for _, questId in list do
				if getDef(questId) == nil then
					warn(
						("[Quest] Quests.%s lists %s, which is missing or disabled"):format(listName, tostring(questId))
					)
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
	grandfatherOpening(quests)
	-- Quest definitions can't change during a session, so saved progress is matched to them once, here.
	for questId, entry in quests.Active do
		local def = getDef(questId)
		if def and type(entry) == "table" then
			reconcile(questId, entry, def)
		end
	end
	ensureDaily(player, quests)
	-- Silent: quests that were already ready before the player left don't toast again on join.
	refreshAll(player, quests, true)
	autoAccept(player, quests)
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
			autoAccept(player, quests)
		end)
		if not ok then
			warn(("[Quest] tick failed for %s: %s"):format(player.Name, tostring(err)))
		end
	end
end

-- Studio dev hook (execute_luau) -------------------------------------------------------------------------------

-- Sets one quest's state for a playtest. "Active": fresh in the log. "Ready": in the log with every objective done
-- (missing Collect items are added to the bag). "Completed": done, without rewards, and fires GameEvents
-- "QuestComplete" as a turn-in would (so WorldBossService reacts). "Clear": neither active nor completed.
-- Active, Ready and Completed also mark the whole Requires chain completed (no rewards, no events).
-- Example: QuestService:DevSetQuest(game.Players.Player1, "heart_planting", "Ready").
function QuestService:DevSetQuest(player: Player, questId: string, state: string): boolean
	if not RunService:IsStudio() then
		warn("[Quest] dev hooks work only in Studio")
		return false
	end
	local def = getDef(questId)
	local quests = getQuests(player)
	if not def or not quests then
		warn(("[Quest] DevSetQuest: unknown or disabled quest %s, or no profile"):format(tostring(questId)))
		return false
	end
	if state ~= "Active" and state ~= "Ready" and state ~= "Completed" and state ~= "Clear" then
		warn("[Quest] DevSetQuest: state must be Active, Ready, Completed or Clear")
		return false
	end
	local function completeChain(id: string, depth: number)
		local other = getDef(id)
		if not other or depth > 20 or type(other.Requires) ~= "table" then
			return
		end
		for _, required in other.Requires do
			quests.Active[required] = nil
			quests.Completed[required] = true
			forgetQuest(player, required)
			completeChain(required, depth + 1)
		end
	end
	quests.Active[questId] = nil
	quests.Completed[questId] = nil
	quests.Daily.Done[questId] = nil
	forgetQuest(player, questId)
	if state ~= "Clear" then
		completeChain(questId, 0)
	end
	if state == "Completed" then
		if def.Type == "Daily" then
			quests.Daily.Done[questId] = true
		else
			quests.Completed[questId] = true
		end
		replicateNow(player)
		GameEvents.Fire(player, "QuestComplete", questId)
	elseif state == "Active" or state == "Ready" then
		startQuest(player, questId, def, quests)
		if state == "Ready" then
			local entry = quests.Active[questId]
			for index, objective in ipairs(def.Objectives) do
				if objective.Kind == "Collect" then
					local missing = goalOf(objective) - InventoryService:CountStack(player, objective.Item)
					if missing > 0 then
						InventoryService:AddStack(player, objective.Item, missing)
					end
				end
				setProgress(player, questId, def, entry, index, goalOf(objective), true)
			end
			checkReady(player, questId, def, entry, false)
			replicateNow(player)
		end
	else
		replicateNow(player)
	end
	print(("[Quest] DevSetQuest %s %s -> %s"):format(player.Name, questId, state))
	return true
end

function QuestService:Init(registry)
	PlayerDataService = registry.PlayerDataService
	EconomyService = registry.EconomyService
	InventoryService = registry.InventoryService
	CharacterService = registry.CharacterService
	MasteryService = registry.MasteryService
end

local function loadReveals()
	local folder = ServerStorage:WaitForChild("Data")
	local module = folder:FindFirstChild("HiddenQuests")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" then
			Reveals = result :: any
			return
		end
		warn("[Quest] ServerStorage.Data.HiddenQuests failed to load: " .. tostring(result))
	else
		warn("[Quest] ServerStorage.Data.HiddenQuests is missing; hidden chains can't start")
	end
end

-- Hub and zones: warns once for this Place's Reach areas (Quests.Areas) and quest NPCs (Data/Npcs Place) that have
-- no tagged part in the map yet (H places them). Never disables anything: the quest just waits for the marker.
local function checkMapMarkers()
	if Places.Current() == "Dungeon" then
		return
	end
	local here = currentPlaceKey()
	local areas: { [string]: boolean } = {}
	for _, instance in CollectionService:GetTagged(AREA_TAG) do
		local areaId = instance:GetAttribute("AreaId")
		if type(areaId) == "string" then
			areas[areaId] = true
		end
	end
	local npcs: { [string]: boolean } = {}
	for _, instance in CollectionService:GetTagged(NPC_TAG) do
		local npcId = instance:GetAttribute("NpcId")
		if type(npcId) == "string" then
			npcs[npcId] = true
		end
	end
	local missingAreas: { [string]: boolean } = {}
	local missingNpcs: { [string]: boolean } = {}
	for questId, def in QuestDefs do
		if type(def) ~= "table" or type(def.Objectives) ~= "table" or broken[questId] then
			continue
		end
		for _, objective in ipairs(def.Objectives) do
			if
				type(objective) == "table"
				and objective.Kind == "Reach"
				and type(objective.Area) == "string"
				and areaPlace(objective.Area) == here
				and not areas[objective.Area]
			then
				missingAreas[objective.Area] = true
			end
		end
		for _, npcId in { def.Giver, def.TurnIn } do
			if
				type(npcId) == "string"
				and npcId ~= BOARD
				and npcId ~= SCHOOL_TRAINER
				and npcPlace(npcId) == here
				and not npcs[npcId]
			then
				missingNpcs[npcId] = true
			end
		end
	end
	for areaId in missingAreas do
		warn(("[Quest] no QuestArea part with AreaId %s in the map yet; Reach objectives for it wait"):format(areaId))
	end
	for npcId in missingNpcs do
		warn(("[Quest] no NPC-tagged part for %s in the map yet"):format(npcId))
	end
end

-- AutoAccept Main quests in MainOrder order (Side quests can't auto-accept: they would fill the log unasked), plus a
-- warning for SchoolWeapon rewards whose school has no existing weapon id.
local function collectAutoAccept()
	table.clear(autoAcceptIds)
	local order = if type(QuestDefs.MainOrder) == "table" then QuestDefs.MainOrder else {}
	local seen: { [string]: boolean } = {}
	local function consider(questId: any)
		local def = getDef(questId)
		if not def or seen[questId] then
			return
		end
		seen[questId] = true
		if def.AutoAccept == true then
			if def.Type == "Main" then
				table.insert(autoAcceptIds, questId)
			else
				warn(("[Quest] %s: AutoAccept is for Main quests only; ignored"):format(questId))
			end
		end
	end
	for _, questId in order do
		consider(questId)
	end
	for questId in QuestDefs do
		consider(questId)
	end
	for questId, def in QuestDefs do
		local rewards = if type(def) == "table" then def.Rewards else nil
		local bySchool = if type(rewards) == "table" then rewards.SchoolWeapon else nil
		if type(bySchool) == "table" then
			for school in SchoolDefs do
				local choices = bySchool[school]
				local found = false
				if type(choices) == "table" then
					for _, id in choices do
						found = found or WeaponItems[id] ~= nil
					end
				end
				if not found then
					warn(("[Quest] %s: SchoolWeapon has no existing weapon for %s"):format(questId, school))
				end
			end
		end
	end
end

-- Data/Lines (E's world lines): warns on unknown speakers, quest ids and stages, so a typo shows up in the output
-- instead of a line that silently never appears.
local function checkLines()
	local lines: any = Lines
	local function check(where: string, row: any)
		if type(row) ~= "table" then
			return
		end
		local who = row.Who
		if who ~= nil and who ~= lines.PATRON and NpcDefs[who] == nil then
			warn(("[Quest] Lines.%s: unknown Who %s"):format(where, tostring(who)))
		end
		for _, key in { "After", "Before", "Active" } do
			local questId = row[key]
			if questId ~= nil and getDef(questId) == nil then
				warn(("[Quest] Lines.%s: unknown %s quest %s"):format(where, key, tostring(questId)))
			end
		end
		if row.Stage ~= nil and (type(lines.Stages) ~= "table" or lines.Stages[row.Stage] == nil) then
			warn(("[Quest] Lines.%s: unknown Stage %s"):format(where, tostring(row.Stage)))
		end
	end
	if type(lines.Stages) == "table" then
		for name, stage in lines.Stages do
			check("Stages." .. tostring(name), stage)
		end
	end
	for _, list in { "Rumors", "Moments" } do
		if type(lines[list]) == "table" then
			for index, row in lines[list] do
				check(list .. "[" .. tostring(index) .. "]", row)
			end
		end
	end
	if type(lines.Scenes) == "table" then
		for id, scene in lines.Scenes do
			if type(scene) == "table" and scene.Dungeon ~= nil and DungeonDefs[scene.Dungeon] == nil then
				warn(("[Quest] Lines.Scenes.%s: unknown Dungeon %s"):format(tostring(id), tostring(scene.Dungeon)))
			end
		end
	end
end

function QuestService:Start()
	loadReveals()
	validateData()
	collectAutoAccept()
	checkLines()
	task.defer(checkMapMarkers)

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
