-- Quest helpers for the UI: reads Data/Quests (written by the quest session; tolerated missing or empty, and loaded
-- when it appears) and the replicated profile (Quests, Level, Mastery, Inventory, Loadout).
-- Availability mirrors QuestService's checks so the UI only offers what the server should accept:
-- level, Requires, not active, not completed (unless Repeatable), the MaxActive limit for non-Main quests,
-- and for Daily quests: in today's Offered list and not done today.
-- Hidden quests (E's rule, Slice 7): a Hidden quest with no Requires (or an empty list) starts a hidden chain and is
-- never offered: no "!" over its Giver and no Accept. The server starts it on Talk when the reveal rules are met; the
-- UI shows it only while active (log, tracker, dialog progress, "?" when ready) or once completed. A Hidden quest with
-- Requires is offered like any other once they are done.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Items = require(Data:WaitForChild("Items"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Monsters = require(Data:WaitForChild("Monsters"))
local Npcs = require(Data:WaitForChild("Npcs"))
local Waystones = require(Data:WaitForChild("Waystones"))
local Dungeons = require(Data:WaitForChild("Dungeons"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Places = require(Data:WaitForChild("Places"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local QuestInfo = {}

QuestInfo.Loaded = Signal.new() -- fired when Data/Quests is (re)loaded
QuestInfo.BOARD = "board" -- Giver of Daily quests

local TYPE_ORDER = { Main = 1, School = 2, Profession = 3, Side = 4, Hidden = 4, Daily = 5 }
QuestInfo.HIDDEN_COLOR = Color3.fromRGB(130, 220, 120) -- Hidden quests in the log and tracker (leaf green)

local quests: { [string]: any } = {}
local loaded = false

local function tryLoad(module: Instance)
	if loaded or not module:IsA("ModuleScript") then
		return
	end
	local ok, result = pcall(require, module)
	if ok and typeof(result) == "table" then
		quests = result
		loaded = true
		QuestInfo.Loaded:Fire()
	else
		warn("[QuestInfo] Data/Quests could not be loaded: " .. tostring(result))
	end
end

do
	local module = Data:FindFirstChild("Quests")
	if module then
		task.spawn(tryLoad, module)
	end
	Data.ChildAdded:Connect(function(child)
		if child.Name == "Quests" then
			task.spawn(tryLoad, child)
		end
	end)
end

function QuestInfo.isLoaded(): boolean
	return loaded
end

-- Quest definition, or nil (non-quest keys like MainOrder are skipped).
function QuestInfo.get(id: any): any
	if typeof(id) ~= "string" then
		return nil
	end
	local def = quests[id]
	if typeof(def) == "table" and typeof(def.Objectives) == "table" then
		return def
	end
	return nil
end

-- All quest ids with a definition.
function QuestInfo.ids(): { string }
	local list = {}
	for id, def in quests do
		if typeof(id) == "string" and typeof(def) == "table" and typeof(def.Objectives) == "table" then
			table.insert(list, id)
		end
	end
	return list
end

local function mainIndex(id: string): number
	local order = quests.MainOrder
	if typeof(order) == "table" then
		local index = table.find(order, id)
		if index then
			return index
		end
	end
	return math.huge
end

-- Sort: Main (chain order), School, Profession, Side, Daily; then level, then name.
function QuestInfo.sort(ids: { string })
	table.sort(ids, function(a, b)
		local da, db = QuestInfo.get(a) or {}, QuestInfo.get(b) or {}
		local ta, tb = TYPE_ORDER[da.Type] or 9, TYPE_ORDER[db.Type] or 9
		if ta ~= tb then
			return ta < tb
		end
		local ma, mb = mainIndex(a), mainIndex(b)
		if ma ~= mb then
			return ma < mb
		end
		local la, lb = da.Level or 0, db.Level or 0
		if la ~= lb then
			return la < lb
		end
		return tostring(da.Name or a) < tostring(db.Name or b)
	end)
	return ids
end

-- Profile access ------------------------------------------------------------------

local function profileQuests(data: any): (any, any, any)
	local q = if typeof(data) == "table" and typeof(data.Quests) == "table" then data.Quests else {}
	local active = if typeof(q.Active) == "table" then q.Active else {}
	local completed = if typeof(q.Completed) == "table" then q.Completed else {}
	local daily = if typeof(q.Daily) == "table" then q.Daily else {}
	return active, completed, daily
end

function QuestInfo.isActive(data: any, id: string): boolean
	local active = profileQuests(data)
	return active[id] ~= nil
end

function QuestInfo.isCompleted(data: any, id: string): boolean
	local _, completed = profileQuests(data)
	return completed[id] == true
end

-- Active quest ids, sorted.
function QuestInfo.activeIds(data: any): { string }
	local active = profileQuests(data)
	local list = {}
	for id in active do
		if typeof(id) == "string" then
			table.insert(list, id)
		end
	end
	return QuestInfo.sort(list)
end

function QuestInfo.completedCount(data: any): number
	local _, completed = profileQuests(data)
	local count = 0
	for _, done in completed do
		if done == true then
			count += 1
		end
	end
	return count
end

-- Today's offered daily quest ids (in the server's order) and whether each is done today.
function QuestInfo.dailyOffered(data: any): ({ string }, { [string]: boolean })
	local _, _, daily = profileQuests(data)
	local offered = {}
	if typeof(daily.Offered) == "table" then
		for _, id in daily.Offered do
			if typeof(id) == "string" then
				table.insert(offered, id)
			end
		end
	end
	local done = if typeof(daily.Done) == "table" then daily.Done else {}
	return offered, done
end

local function level(data: any): number
	return if typeof(data) == "table" and typeof(data.Level) == "number" then data.Level else 1
end

local function masteryLevel(data: any, school: string): number
	local mastery = if typeof(data) == "table" then data.Mastery else nil
	local entry = if typeof(mastery) == "table" then mastery[school] else nil
	return if typeof(entry) == "table" and typeof(entry.Level) == "number" then entry.Level else 1
end

local function stackCount(data: any, id: string): number
	local inventory = if typeof(data) == "table" then data.Inventory else nil
	local stacks = if typeof(inventory) == "table" then inventory.Stacks else nil
	local count = if typeof(stacks) == "table" then stacks[id] else nil
	return if typeof(count) == "number" then count else 0
end

local function primarySchool(data: any): string?
	local loadout = if typeof(data) == "table" then data.Loadout else nil
	local inventory = if typeof(data) == "table" then data.Inventory else nil
	local guid = if typeof(loadout) == "table" then loadout.Primary else nil
	local items = if typeof(inventory) == "table" then inventory.Items else nil
	local item = if typeof(guid) == "string" and typeof(items) == "table" then items[guid] else nil
	local def = if typeof(item) == "table" then Weapons.Items[item.Id] else nil
	return if def then def.School else nil
end

local function activeNonMainCount(data: any): number
	local active = profileQuests(data)
	local count = 0
	for id in active do
		local def = QuestInfo.get(id)
		if not def or def.Type ~= "Main" then
			count += 1
		end
	end
	return count
end

-- The first step of a hidden chain: Type "Hidden" with no Requires. Never offered (see the header).
function QuestInfo.isHiddenStart(def: any): boolean
	return typeof(def) == "table"
		and def.Type == "Hidden"
		and (typeof(def.Requires) ~= "table" or next(def.Requires) == nil)
end

-- Whether the player can accept a quest now, and why not.
function QuestInfo.canAccept(data: any, id: string): (boolean, string?)
	local def = QuestInfo.get(id)
	if not def then
		return false, "Unknown quest"
	end
	if QuestInfo.isActive(data, id) then
		return false, "Already active"
	end
	if QuestInfo.isHiddenStart(def) then
		return false, "Hidden"
	end
	if def.Type == "Daily" then
		local offered, done = QuestInfo.dailyOffered(data)
		if not table.find(offered, id) then
			return false, "Not offered today"
		end
		if done[id] then
			return false, "Done today"
		end
	elseif QuestInfo.isCompleted(data, id) and not def.Repeatable then
		return false, "Completed"
	end
	if level(data) < (def.Level or 1) then
		return false, "Requires level " .. (def.Level or 1)
	end
	if typeof(def.Requires) == "table" then
		for _, required in def.Requires do
			if not QuestInfo.isCompleted(data, required) then
				return false, "Locked"
			end
		end
	end
	if def.Type ~= "Main" and activeNonMainCount(data) >= (Balance.Quests.MaxActive or 10) then
		return false, "Quest log full"
	end
	return true, nil
end

-- Objectives -----------------------------------------------------------------------

local function itemName(id: any): string
	if typeof(id) ~= "string" then
		return "?"
	end
	local def = (Items :: any)[id] or Weapons.Items[id]
	return if def then def.Name else id
end

local function monsterName(id: any): string
	local def = if typeof(id) == "string" then (Monsters :: any)[id] else nil
	return if def then def.Name else tostring(id)
end

function QuestInfo.npcName(id: any): string
	if id == QuestInfo.BOARD then
		return "Quest Board"
	end
	local def = if typeof(id) == "string" then (Npcs :: any)[id] else nil
	return if def then def.Name else tostring(id)
end

-- "area_forest_edge" -> "Forest Edge"
local function areaName(id: any): string
	local text = string.gsub(tostring(id), "^area_", "")
	text = string.gsub(text, "_", " ")
	text = string.gsub(text, "(%a)([%w]*)", function(first, rest)
		return string.upper(first) .. rest
	end)
	return text
end

local function dungeonName(id: any): string
	local def = if typeof(id) == "string" then (Dungeons :: any)[id] else nil
	return if typeof(def) == "table" and def.Name then def.Name else tostring(id)
end

local function waystoneName(id: any): string
	local def = if typeof(id) == "string" then (Waystones :: any)[id] else nil
	return if typeof(def) == "table" and def.Name then def.Name else tostring(id)
end

function QuestInfo.objectiveText(objective: any): string
	local kind = objective.Kind
	if kind == "Kill" then
		local text = "Defeat " .. monsterName(objective.Target)
		local school = if typeof(objective.School) == "string" then Weapons.Schools[objective.School] else nil
		if school then
			text ..= " with " .. school.Name
		end
		return text
	elseif kind == "Gather" then
		return "Gather " .. itemName(objective.Item)
	elseif kind == "Collect" then
		return "Bring " .. itemName(objective.Item)
	elseif kind == "Craft" then
		return "Craft " .. itemName(objective.Item)
	elseif kind == "Skin" then
		return "Skin " .. monsterName(objective.Target)
	elseif kind == "UseItem" then
		return "Use " .. itemName(objective.Item)
	elseif kind == "Enhance" then
		return string.format("Enhance a weapon to +%d", objective.Level or 1)
	elseif kind == "Talk" then
		return "Talk to " .. QuestInfo.npcName(objective.Npc)
	elseif kind == "Reach" then
		return "Reach " .. areaName(objective.Area)
	elseif kind == "Travel" then
		return "Travel to " .. waystoneName(objective.Waystone)
	elseif kind == "DungeonClear" then
		-- Counted like Kill (Progress from the server, counted in the dungeon place when the chest opens); with
		-- Count 1 objectiveLine shows no "0/1", only the done tick.
		return "Clear the " .. dungeonName(objective.Dungeon)
	elseif kind == "Mastery" then
		local school = Weapons.Schools[objective.School]
		return string.format("Reach %s Mastery %d", if school then school.Name else tostring(objective.School), objective.Level or 1)
	elseif kind == "Equip" then
		local school = Weapons.Schools[objective.School]
		return "Equip " .. (if school then school.Name else tostring(objective.School))
	end
	return tostring(kind)
end

-- Progress of objective `index`: (current, needed). Server progress, except state checks shown from the profile.
function QuestInfo.progress(data: any, id: string, index: number): (number, number)
	local def = QuestInfo.get(id)
	local objective = if def then def.Objectives[index] else nil
	if not objective then
		return 0, 1
	end
	local kind = objective.Kind
	local needed = if kind == "Mastery" then (objective.Level or 1) else (objective.Count or 1)
	if kind == "Enhance" or kind == "Talk" or kind == "Reach" or kind == "Travel" or kind == "Equip" then
		needed = 1
	end
	local active = profileQuests(data)
	local entry = active[id]
	local progress = if typeof(entry) == "table" and typeof(entry.Progress) == "table" then entry.Progress else {}
	local current = progress[index] or progress[tostring(index)]
	current = if typeof(current) == "number" then current else 0
	if kind == "Mastery" and typeof(objective.School) == "string" then
		current = math.max(current, masteryLevel(data, objective.School))
	elseif kind == "Collect" and typeof(objective.Item) == "string" then
		current = stackCount(data, objective.Item)
	elseif kind == "Equip" and typeof(objective.School) == "string" then
		current = math.max(current, if primarySchool(data) == objective.School then 1 else 0)
	end
	return math.min(current, needed), needed
end

-- "Defeat Wild Wolf 3/5" (no count for one-off objectives).
function QuestInfo.objectiveLine(data: any, id: string, index: number): (string, boolean)
	local def = QuestInfo.get(id)
	local objective = def and def.Objectives[index]
	if not objective then
		return "", false
	end
	local current, needed = QuestInfo.progress(data, id, index)
	local text = QuestInfo.objectiveText(objective)
	if needed > 1 then
		text ..= string.format(" %d/%d", current, needed)
	end
	return text, current >= needed
end

function QuestInfo.isReady(data: any, id: string): boolean
	local def = QuestInfo.get(id)
	if not def or not QuestInfo.isActive(data, id) then
		return false
	end
	for index in def.Objectives do
		local current, needed = QuestInfo.progress(data, id, index)
		if current < needed then
			return false
		end
	end
	return true
end

function QuestInfo.turnInNpc(def: any): string?
	return def.TurnIn or def.Giver
end

function QuestInfo.rewardText(def: any): string
	local rewards = def.Rewards
	if typeof(rewards) ~= "table" then
		return ""
	end
	local parts = {}
	if typeof(rewards.XP) == "number" and rewards.XP > 0 then
		table.insert(parts, string.format("%d XP", rewards.XP))
	end
	if typeof(rewards.Gold) == "number" and rewards.Gold > 0 then
		table.insert(parts, string.format("%d Gold", rewards.Gold))
	end
	if typeof(rewards.Items) == "table" then
		for id, count in rewards.Items do
			table.insert(parts, string.format("%dx %s", tonumber(count) or 1, itemName(id)))
		end
	end
	if typeof(rewards.Mastery) == "table" and typeof(rewards.Mastery.XP) == "number" then
		table.insert(parts, string.format("%d %s Mastery XP", rewards.Mastery.XP, tostring(rewards.Mastery.School)))
	end
	if typeof(rewards.Gems) == "number" and rewards.Gems > 0 then
		table.insert(parts, string.format("%d Gems", rewards.Gems))
	end
	return table.concat(parts, ", ")
end

-- NPCs -------------------------------------------------------------------------------

-- Quests this giver offers that can be accepted now (Daily quests only at the board).
function QuestInfo.offersFor(data: any, npcId: string): { string }
	local list = {}
	for _, id in QuestInfo.ids() do
		local def = QuestInfo.get(id)
		if def.Giver == npcId and QuestInfo.canAccept(data, id) then
			table.insert(list, id)
		end
	end
	return QuestInfo.sort(list)
end

-- Quests this giver would offer if not for the player's level or a full quest log: { { Id, Reason } }, so the dialog
-- can show them locked ("Requires level 4") instead of "nothing for you". Prerequisite chains stay hidden.
function QuestInfo.lockedFor(data: any, npcId: string): { any }
	local ids = {}
	local reasons = {}
	for _, id in QuestInfo.ids() do
		local def = QuestInfo.get(id)
		if def.Giver == npcId and def.Type ~= "Daily" then
			local ok, reason = QuestInfo.canAccept(data, id)
			local requiresMet = true
			if typeof(def.Requires) == "table" then
				for _, required in def.Requires do
					if not QuestInfo.isCompleted(data, required) then
						requiresMet = false
					end
				end
			end
			local blocked = reason ~= nil and (string.sub(reason, 1, 14) == "Requires level" or reason == "Quest log full")
			if not ok and requiresMet and blocked then
				table.insert(ids, id)
				reasons[id] = reason
			end
		end
	end
	local list = {}
	for _, id in QuestInfo.sort(ids) do
		table.insert(list, { Id = id, Reason = reasons[id] })
	end
	return list
end

-- Active quests at this NPC: (ready to turn in here, in progress and turned in here, given here but turned in
-- elsewhere).
function QuestInfo.turnInsFor(data: any, npcId: string): ({ string }, { string }, { string })
	local ready, progress, elsewhere = {}, {}, {}
	for _, id in QuestInfo.activeIds(data) do
		local def = QuestInfo.get(id)
		if def and QuestInfo.turnInNpc(def) == npcId then
			table.insert(if QuestInfo.isReady(data, id) then ready else progress, id)
		elseif def and def.Giver == npcId then
			table.insert(elsewhere, id)
		end
	end
	return ready, progress, elsewhere
end

-- Marker over an NPC: "Ready" (gold ?), "Available" (gold !), "Progress" (grey ?) or nil.
function QuestInfo.npcStatus(data: any, npcId: string): string?
	local ready, progress = QuestInfo.turnInsFor(data, npcId)
	if #ready > 0 then
		return "Ready"
	end
	if npcId == QuestInfo.BOARD then
		local offered = QuestInfo.dailyOffered(data)
		for _, id in offered do
			if QuestInfo.canAccept(data, id) then
				return "Available"
			end
		end
	elseif #QuestInfo.offersFor(data, npcId) > 0 then
		return "Available"
	end
	if #progress > 0 then
		return "Progress"
	end
	return nil
end

-- Places (Slice 9, zones behind portals) -------------------------------------------------------------------------
-- Npcs[id].Place and Waystones[id].Place (missing = Greenhaven), Quests.Areas[areaId], the dungeon's Place for
-- DungeonClear, and Monsters[id].Place when the data gains it. Unknown = nil (no hint).

function QuestInfo.npcPlace(npcId: any): string
	if npcId == QuestInfo.BOARD then
		return ZoneInfo.HUB
	end
	return ZoneInfo.placeOf(if typeof(npcId) == "string" then (Npcs :: any)[npcId] else nil)
end

function QuestInfo.objectivePlace(objective: any): string?
	if typeof(objective) ~= "table" then
		return nil
	end
	local kind = objective.Kind
	if kind == "Talk" then
		return QuestInfo.npcPlace(objective.Npc)
	elseif kind == "Reach" then
		local areas = quests.Areas
		local place = if typeof(areas) == "table" then areas[objective.Area] else nil
		return if typeof(place) == "string" then place else nil
	elseif kind == "Travel" then
		local def = if typeof(objective.Waystone) == "string" then (Waystones :: any)[objective.Waystone] else nil
		return if typeof(def) == "table" then ZoneInfo.placeOf(def) else nil
	elseif kind == "DungeonClear" then
		return if typeof(objective.Dungeon) == "string" then Places.ForDungeon(objective.Dungeon) else nil
	elseif kind == "Kill" or kind == "Skin" then
		local def = if typeof(objective.Target) == "string" then (Monsters :: any)[objective.Target] else nil
		return if typeof(def) == "table" and typeof(def.Place) == "string" then def.Place else nil
	end
	return nil
end

-- Where the quest's next step happens: the turn-in NPC's Place when it is ready, else the Place of the first
-- unfinished objective (nil when that one has no known Place).
function QuestInfo.nextPlace(data: any, id: string): string?
	local def = QuestInfo.get(id)
	if not def then
		return nil
	end
	if QuestInfo.isReady(data, id) then
		return QuestInfo.npcPlace(QuestInfo.turnInNpc(def))
	end
	for index, objective in def.Objectives do
		local current, needed = QuestInfo.progress(data, id, index)
		if current < needed then
			return QuestInfo.objectivePlace(objective)
		end
	end
	return nil
end

-- "Whispering Forest - East gate" when the quest's next step is in another Place, else nil.
function QuestInfo.routeHint(data: any, id: string): string?
	return ZoneInfo.route(QuestInfo.nextPlace(data, id))
end

local STATUS_RANK = { Ready = 3, Available = 2, Progress = 1 }

-- The strongest marker status of quest work per Place ({ [placeKey] = "Ready" | "Available" | "Progress" }): NPC
-- statuses by their Place, plus "Progress" where an active quest's next step is. For the portal markers.
function QuestInfo.placeStatus(data: any): { [string]: string }
	local result: { [string]: string } = {}
	local function merge(place: string?, status: string?)
		if place and status and (STATUS_RANK[status] or 0) > (STATUS_RANK[result[place]] or 0) then
			result[place] = status
		end
	end
	for npcId, def in Npcs :: any do
		if typeof(npcId) == "string" and typeof(def) == "table" then
			merge(QuestInfo.npcPlace(npcId), QuestInfo.npcStatus(data, npcId))
		end
	end
	merge(ZoneInfo.HUB, QuestInfo.npcStatus(data, QuestInfo.BOARD))
	for _, id in QuestInfo.activeIds(data) do
		merge(QuestInfo.nextPlace(data, id), "Progress")
	end
	return result
end

return QuestInfo
