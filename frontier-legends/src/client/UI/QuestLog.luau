-- Quest log (key J, D-pad left held, or the HUD button): active quests with objectives and progress, where to turn
-- them in, rewards, Abandon (not for Main quests, with a confirmation) and the number of completed quests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))

local LIST_W = 260
local DETAIL_X = LIST_W + 12
local DETAIL_W = 676 - DETAIL_X
local ACTION_Y = 192

local QuestLog = {}
QuestLog.__index = QuestLog

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

function QuestLog.new(gui: ScreenGui, registry)
	local self = setmetatable({}, QuestLog)
	self.State = registry.StateController
	self.IsOpen = false
	self.Selected = nil :: string?

	self.Window = Widgets.window(gui, {
		Name = "QuestLog",
		Title = "Quests",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.InfoLabel = Theme.label({
		Name = "Info",
		Position = UDim2.fromOffset(180, 0),
		Size = UDim2.fromOffset(380, Widgets.HeaderHeight),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = self.Window.Header,
	})
	self:_buildBody()

	self.State.Changed:Connect(function(key)
		if self.IsOpen and (key == "*" or key == "Quests" or key == "Inventory" or key == "Mastery" or key == "Loadout") then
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

function QuestLog:_buildBody()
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
	local function textLabel(name: string, order: number): TextLabel
		return Theme.label({
			Name = name,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			RichText = true,
			LayoutOrder = order,
			Parent = content,
		})
	end
	self.NameLabel = textLabel("QuestName", 1)
	self.NameLabel.RichText = false
	self.NameLabel.Font = Theme.Font.Bold
	self.NameLabel.TextSize = Theme.TextSize.Number
	self.TypeLabel = textLabel("Type", 2)
	self.TypeLabel.TextColor3 = Theme.Color.TextDim
	self.TypeLabel.TextSize = Theme.TextSize.Caption
	self.StoryLabel = textLabel("Story", 3)
	self.StoryLabel.RichText = false
	self.ObjectivesLabel = textLabel("Objectives", 4)
	self.RewardsLabel = textLabel("Rewards", 5)
	self.RewardsLabel.TextSize = Theme.TextSize.Caption

	self.Abandon = Widgets.action({
		Name = "Abandon",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = DETAIL_W,
		Text = "Abandon",
		Color = Theme.Color.Danger,
		OnClick = function()
			self:_abandon()
		end,
	})
end

function QuestLog:Refresh()
	local data = self.State.Data
	local ids = QuestInfo.activeIds(data)
	local known = {}
	for _, id in ids do
		if QuestInfo.get(id) then
			table.insert(known, id)
		end
	end
	self.InfoLabel.Text = string.format("Active %d  -  Completed %d", #known, QuestInfo.completedCount(data))
	if not self.Selected or not table.find(known, self.Selected) then
		self.Selected = known[1]
	end

	Widgets.clear(self.List)
	local first = nil
	for order, id in known do
		local def = QuestInfo.get(id)
		local ready = QuestInfo.isReady(data, id)
		local button, setSelected = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = def.Name or id,
			TitleColor = if def.Type == "Main"
				then Theme.Color.Gold
				elseif def.Type == "Hidden" then QuestInfo.HIDDEN_COLOR
				else Theme.Color.Text,
			Subtitle = (def.Type or "Quest") .. "  -  " .. (if ready then "Ready to turn in" else "In progress"),
			Right = if ready then "?" else nil,
			RightColor = Theme.Color.Gold,
			OnSelect = function()
				self.Selected = id
				self:Refresh()
			end,
		})
		setSelected(id == self.Selected)
		first = first or button
	end
	if #known == 0 then
		Theme.label({
			Size = UDim2.new(1, 0, 0, 56),
			Text = "No active quests. Look for ! over townsfolk.",
			TextColor3 = Theme.Color.TextDim,
			TextWrapped = true,
			Parent = self.List,
		})
	end
	self:_refreshDetails(data)
	return first
end

function QuestLog:_refreshDetails(data: any)
	local id = self.Selected
	local def = if id then QuestInfo.get(id) else nil
	if not id or not def then
		self.NameLabel.Text = ""
		self.TypeLabel.Text = ""
		self.StoryLabel.Text = ""
		self.ObjectivesLabel.Text = ""
		self.RewardsLabel.Text = ""
		self.Abandon:SetVisible(false)
		return
	end
	local ready = QuestInfo.isReady(data, id)
	self.NameLabel.Text = def.Name or id
	self.TypeLabel.TextColor3 = if def.Type == "Hidden" then QuestInfo.HIDDEN_COLOR else Theme.Color.TextDim
	self.TypeLabel.Text = string.format(
		"%s quest  -  from %s  -  turn in: %s",
		def.Type or "",
		QuestInfo.npcName(def.Giver),
		QuestInfo.npcName(QuestInfo.turnInNpc(def))
	)
	local text = typeof(def.Text) == "table" and def.Text or {}
	local story = if ready then text.Complete else text.Progress
	self.StoryLabel.Text = if typeof(story) == "string" then story elseif typeof(text.Offer) == "string" then text.Offer else ""

	local lines = {}
	for index in def.Objectives do
		local line, done = QuestInfo.objectiveLine(data, id, index)
		local color = if done then Theme.Color.Emerald else Theme.Color.Text
		table.insert(lines, string.format('<font color="%s">%s %s</font>', hex(color), if done then "+" else "-", line))
	end
	self.ObjectivesLabel.Text = table.concat(lines, "\n")
	local rewards = QuestInfo.rewardText(def)
	self.RewardsLabel.Text = if rewards ~= ""
		then string.format('<font color="%s">Rewards:</font> %s', hex(Theme.Color.Gold), rewards)
		else ""

	self.Abandon:SetVisible(true)
	if def.Type == "Main" then
		self.Abandon:Set(false, "Main quests cannot be abandoned")
	else
		self.Abandon:Set(true, "Abandon")
	end
end

function QuestLog:_abandon()
	local id = self.Selected
	local def = if id then QuestInfo.get(id) else nil
	if not id or not def or def.Type == "Main" then
		return
	end
	Widgets.confirm(
		self.Window,
		"Abandon quest?",
		string.format("Abandon %s? Its progress is lost.", def.Name or id),
		"Abandon",
		function()
			Net.send("AbandonQuest", id)
		end
	)
end

function QuestLog:Open()
	self.IsOpen = true
	local first = self:Refresh()
	self.Window:Open(first)
end

function QuestLog:Close()
	self.IsOpen = false
	self.Window:Close()
end

return QuestLog
