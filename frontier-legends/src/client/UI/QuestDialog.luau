-- Quest dialog with an NPC (opened by an NPC's "Talk" prompt through InteractionController), and the same layout
-- for the Daily quest board (opts.Board). Left: the quests here (ready to turn in, available, in progress).
-- Right: the quest text in the NPC's voice, objectives with progress, rewards and Accept / Complete.
-- QuestService checks everything again; this only offers what it should accept.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Npcs = require(Shared:WaitForChild("Data"):WaitForChild("Npcs"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local LIST_W = 260
local DETAIL_X = LIST_W + 12
local DETAIL_W = 676 - DETAIL_X
local ACTION_Y = 192

local QuestDialog = {}
QuestDialog.__index = QuestDialog

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

-- opts: Board (bool) for the Daily quest board.
function QuestDialog.new(gui: ScreenGui, registry, opts: { [string]: any }?)
	local self = setmetatable({}, QuestDialog)
	self.State = registry.StateController
	self.Board = opts ~= nil and opts.Board == true
	self.IsOpen = false
	self.NpcId = if self.Board then QuestInfo.BOARD else nil :: string?
	self.Selected = nil :: string?

	self.Window = Widgets.window(gui, {
		Name = if self.Board then "DailyBoard" else "QuestDialog",
		Title = if self.Board then "Daily Quests" else "",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.Window.Title.Size = UDim2.new(0, 250, 1, 0)
	self.RoleLabel = Theme.label({
		Name = "Role",
		Position = UDim2.fromOffset(270, 0),
		Size = UDim2.fromOffset(300, Widgets.HeaderHeight),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Window.Header,
	})
	self:_buildBody()

	self.State.Changed:Connect(function(key)
		if
			self.IsOpen
			and (key == "*" or key == "Quests" or key == "Level" or key == "Inventory" or key == "Mastery" or key == "Loadout")
		then
			self:Refresh()
		end
	end)
	QuestInfo.Loaded:Connect(function()
		if self.IsOpen then
			self:Refresh()
		end
	end)
	return self
end

function QuestDialog:_buildBody()
	local body = self.Window.Body
	self.List = Widgets.list({
		Parent = body,
		Size = UDim2.fromOffset(LIST_W, 248),
	})
	local details = Theme.create("Frame", {
		Name = "Details",
		Position = UDim2.fromOffset(DETAIL_X, 0),
		Size = UDim2.fromOffset(DETAIL_W, 248),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local content = Theme.create("ScrollingFrame", {
		Name = "Content",
		Size = UDim2.fromOffset(DETAIL_W, ACTION_Y - 6),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Color.GoldDim,
		Selectable = false,
		Parent = details,
	})
	Theme.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = content,
	})
	local function textLabel(name: string, order: number, props: { [string]: any }?): TextLabel
		local label = Theme.label({
			Name = name,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			LayoutOrder = order,
			Parent = content,
		})
		for key, value in props or {} do
			(label :: any)[key] = value
		end
		return label
	end
	self.NameLabel = textLabel("QuestName", 1, { Font = Theme.Font.Bold, TextSize = Theme.TextSize.Number })
	self.TypeLabel = textLabel("Type", 2, { TextColor3 = Theme.Color.TextDim, TextSize = Theme.TextSize.Caption })
	self.StoryLabel = textLabel("Story", 3, { TextColor3 = Theme.Color.Text, Font = Theme.Font.Text })
	self.ObjectivesLabel = textLabel("Objectives", 4, { RichText = true })
	self.RewardsLabel = textLabel("Rewards", 5, { RichText = true, TextSize = Theme.TextSize.Caption })

	self.Action = Widgets.action({
		Name = "Main",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = DETAIL_W,
		Text = "",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_onAction()
		end,
	})
end

-- Entries -----------------------------------------------------------------------------

-- { Id, State = "Ready" | "Available" | "Progress" | "Done" | "Locked", Reason? }
function QuestDialog:_entries(): { any }
	local data = self.State.Data
	local entries = {}
	if self.Board then
		local offered, done = QuestInfo.dailyOffered(data)
		for _, id in offered do
			if QuestInfo.get(id) then
				if done[id] then
					table.insert(entries, { Id = id, State = "Done" })
				elseif QuestInfo.isActive(data, id) then
					table.insert(entries, { Id = id, State = if QuestInfo.isReady(data, id) then "Ready" else "Progress" })
				else
					local ok, reason = QuestInfo.canAccept(data, id)
					table.insert(entries, { Id = id, State = if ok then "Available" else "Locked", Reason = reason })
				end
			end
		end
		return entries
	end
	local npcId = self.NpcId
	if not npcId then
		return entries
	end
	local ready, progress, elsewhere = QuestInfo.turnInsFor(data, npcId)
	for _, id in ready do
		table.insert(entries, { Id = id, State = "Ready" })
	end
	for _, id in QuestInfo.offersFor(data, npcId) do
		table.insert(entries, { Id = id, State = "Available" })
	end
	for _, id in progress do
		table.insert(entries, { Id = id, State = "Progress" })
	end
	for _, id in elsewhere do
		-- Given here, turned in to someone else: shown with where to go (the action button names them).
		table.insert(entries, { Id = id, State = if QuestInfo.isReady(data, id) then "Ready" else "Progress" })
	end
	for _, locked in QuestInfo.lockedFor(data, npcId) do
		-- Needs a higher level (or room in the log): shown locked with the reason.
		table.insert(entries, { Id = locked.Id, State = "Locked", Reason = locked.Reason })
	end
	return entries
end

local STATE_TEXT = {
	Ready = "Ready to turn in",
	Available = "New quest",
	Progress = "In progress",
	Done = "Done today",
	Locked = "Not available",
}

local function marker(state: string): (string, Color3)
	if state == "Ready" then
		return "?", Theme.Color.Gold
	elseif state == "Available" then
		return "!", Theme.Color.Gold
	elseif state == "Done" then
		return "Done", Theme.Color.Emerald
	end
	return "?", Theme.Color.TextDim
end

-- Refresh -----------------------------------------------------------------------------

function QuestDialog:Refresh()
	local data = self.State.Data
	if not self.Board then
		local npc = if self.NpcId then (Npcs :: any)[self.NpcId] else nil
		self.Window:SetTitle(QuestInfo.npcName(self.NpcId))
		self.RoleLabel.Text = if npc and npc.Role then npc.Role else ""
	else
		self.RoleLabel.Text = "New quests every day (UTC)"
	end

	local entries = self:_entries()
	local selectedEntry = nil
	for _, entry in entries do
		if entry.Id == self.Selected then
			selectedEntry = entry
		end
	end
	if not selectedEntry then
		selectedEntry = entries[1]
		self.Selected = if selectedEntry then selectedEntry.Id else nil
	end

	Widgets.clear(self.List)
	local first = nil
	for order, entry in entries do
		local def = QuestInfo.get(entry.Id)
		local mark, markColor = marker(entry.State)
		local button, setSelected = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = def.Name or entry.Id,
			TitleColor = if entry.State == "Locked" or entry.State == "Done" then Theme.Color.TextDim else Theme.Color.Text,
			Subtitle = (def.Type or "Quest") .. "  -  " .. (entry.Reason or STATE_TEXT[entry.State] or ""),
			Right = mark,
			RightColor = markColor,
			OnSelect = function()
				self.Selected = entry.Id
				self:Refresh()
			end,
		})
		setSelected(entry.Id == self.Selected)
		first = first or button
	end
	if #entries == 0 then
		Theme.label({
			Size = UDim2.new(1, 0, 0, 56),
			Text = if QuestInfo.isLoaded() then "Nothing for you right now." else "Quests are not available yet.",
			TextColor3 = Theme.Color.TextDim,
			TextWrapped = true,
			Parent = self.List,
		})
	end

	self:_refreshDetails(data, selectedEntry)
	return first
end

function QuestDialog:_refreshDetails(data: any, entry: any)
	local def = if entry then QuestInfo.get(entry.Id) else nil
	if not def then
		self.NameLabel.Text = ""
		self.TypeLabel.Text = ""
		self.StoryLabel.Text = if self.Board
			then "No daily quests today. Come back tomorrow."
			else QuestInfo.npcName(self.NpcId) .. " has nothing for you right now."
		self.ObjectivesLabel.Text = ""
		self.RewardsLabel.Text = ""
		self.Action:SetVisible(false)
		return
	end
	local id = entry.Id
	self.NameLabel.Text = def.Name or id
	local turnIn = QuestInfo.turnInNpc(def)
	local typeLine = string.format("%s quest  -  Level %d", def.Type or "", def.Level or 1)
	if turnIn and turnIn ~= self.NpcId then
		typeLine ..= "  -  Turn in: " .. QuestInfo.npcName(turnIn)
		-- Slice 9: the turn-in NPC lives in another Place.
		local turnInPlace = QuestInfo.npcPlace(turnIn)
		if turnInPlace ~= ZoneInfo.currentKey() then
			typeLine ..= " (" .. ZoneInfo.name(turnInPlace) .. ")"
		end
	end
	self.TypeLabel.Text = typeLine

	local text = typeof(def.Text) == "table" and def.Text or {}
	local turnsInHere = self.Board or turnIn == self.NpcId
	local story = if entry.State == "Ready" and turnsInHere
		then text.Complete
		elseif entry.State == "Ready" or entry.State == "Progress" then text.Progress
		else text.Offer
	self.StoryLabel.Text = if typeof(story) == "string" then story else (if typeof(text.Offer) == "string" then text.Offer else "")

	local lines = {}
	local active = QuestInfo.isActive(data, id)
	for index, objective in def.Objectives do
		local line, done = QuestInfo.objectiveLine(data, id, index)
		-- Slice 9: an objective in another Place says how to get there ("Whispering Forest - East gate").
		local place = QuestInfo.objectivePlace(objective)
		local route = if done then nil else ZoneInfo.route(place)
		if route then
			line ..= string.format('  <font color="%s">(%s)</font>', hex(ZoneInfo.color(place)), route)
		end
		if active then
			local color = if done then Theme.Color.Emerald else Theme.Color.Text
			table.insert(lines, string.format('<font color="%s">%s %s</font>', hex(color), if done then "+" else "-", line))
		else
			-- objectiveLine, not objectiveText: an offer must show how many are needed ("Defeat Forest Slime 0/6").
			table.insert(lines, "- " .. line)
		end
	end
	self.ObjectivesLabel.Text = table.concat(lines, "\n")
	local rewards = QuestInfo.rewardText(def)
	self.RewardsLabel.Text = if rewards ~= ""
		then string.format('<font color="%s">Rewards:</font> %s', hex(Theme.Color.Gold), rewards)
		else ""

	self.Action:SetVisible(true)
	if entry.State == "Ready" then
		local here = self.Board or turnIn == self.NpcId
		self.Action:Set(here, if here then "Complete" else "Turn in to " .. QuestInfo.npcName(turnIn))
	elseif entry.State == "Available" then
		self.Action:Set(true, "Accept")
	elseif entry.State == "Locked" then
		self.Action:Set(false, entry.Reason or "Not available")
	elseif entry.State == "Done" then
		self.Action:Set(false, "Done today")
	else
		self.Action:Set(false, "In progress")
	end
end

function QuestDialog:_onAction()
	local data = self.State.Data
	local id = self.Selected
	if not id then
		return
	end
	if QuestInfo.isActive(data, id) then
		if QuestInfo.isReady(data, id) then
			Net.send("TurnInQuest", id)
		end
	elseif QuestInfo.canAccept(data, id) then
		Net.send("AcceptQuest", id)
	end
end

-- Panel ---------------------------------------------------------------------------------

-- info: { NpcId } from InteractionController (ignored for the board).
function QuestDialog:Open(info: { [string]: any }?)
	if not self.Board then
		local npcId = info and info.NpcId
		if typeof(npcId) == "string" then
			self.NpcId = npcId
		end
	end
	-- Every opening starts on the first entry (ready turn-ins first, then new quests).
	self.Selected = nil
	self.IsOpen = true
	local first = self:Refresh()
	self.Window:Open(first)
end

function QuestDialog:Close()
	self.IsOpen = false
	self.Window:Close()
end

return QuestDialog
