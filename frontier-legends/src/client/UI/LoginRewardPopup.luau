-- Daily login reward popup (Notify "LoginReward" { Day, Reward }): the 7-day track from Balance.LoginRewards with
-- past days marked claimed and today's reward highlighted. The reward is already granted by the server;
-- the button only closes the popup. Counts as a menu (one at a time).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Items = require(Data:WaitForChild("Items"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local DAYS = 7
local CELL_W = 90
local CELL_GAP = 7
local CELL_H = 176
local BUTTON_Y = 192

local LoginRewardPopup = {}
LoginRewardPopup.__index = LoginRewardPopup

-- Reward lines: "50 Gold", "2x Minor Healing Potion", "5 Gems".
function LoginRewardPopup.rewardLines(reward: any): { string }
	local lines = {}
	if typeof(reward) ~= "table" then
		return lines
	end
	if typeof(reward.Gold) == "number" and reward.Gold > 0 then
		table.insert(lines, string.format("%d Gold", reward.Gold))
	end
	if typeof(reward.Items) == "table" then
		local ids = {}
		for id in reward.Items do
			table.insert(ids, id)
		end
		table.sort(ids)
		for _, id in ids do
			local def = (Items :: any)[id]
			table.insert(lines, string.format("%dx %s", tonumber(reward.Items[id]) or 1, if def then def.Name else tostring(id)))
		end
	end
	if typeof(reward.Gems) == "number" and reward.Gems > 0 then
		table.insert(lines, string.format("%d Gems", reward.Gems))
	end
	return lines
end

function LoginRewardPopup.new(gui: ScreenGui, _registry)
	local self = setmetatable({}, LoginRewardPopup)
	self.IsOpen = false
	self.Day = 1

	self.Window = Widgets.window(gui, {
		Name = "LoginReward",
		Title = "Daily Reward",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.Window.Title.Size = UDim2.new(0, 220, 1, 0)
	self.DayLabel = Theme.label({
		Name = "Day",
		Position = UDim2.fromOffset(240, 0),
		Size = UDim2.fromOffset(320, Widgets.HeaderHeight),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = self.Window.Header,
	})

	self.Cells = {}
	for day = 1, DAYS do
		local cell = Theme.create("Frame", {
			Name = "Day" .. day,
			Position = UDim2.fromOffset((day - 1) * (CELL_W + CELL_GAP), 0),
			Size = UDim2.fromOffset(CELL_W, CELL_H),
			BackgroundColor3 = Theme.Color.PanelRaised,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			Parent = self.Window.Body,
		})
		local stroke = Theme.stroke(cell, Theme.Color.GoldDim, 0.6, 1)
		local title = Theme.label({
			Name = "Title",
			Position = UDim2.fromOffset(0, 6),
			Size = UDim2.new(1, 0, 0, 24),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Body,
			Text = "Day " .. day,
			Parent = cell,
		})
		local rewards = Theme.label({
			Name = "Rewards",
			Position = UDim2.fromOffset(4, 36),
			Size = UDim2.new(1, -8, 0, 104),
			TextSize = 14,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = table.concat(LoginRewardPopup.rewardLines(Balance.LoginRewards[day]), "\n"),
			Parent = cell,
		})
		local status = Theme.label({
			Name = "Status",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -6),
			Size = UDim2.new(1, 0, 0, 22),
			Font = Theme.Font.Bold,
			TextSize = 14,
			Parent = cell,
		})
		self.Cells[day] = { Frame = cell, Stroke = stroke, Title = title, Rewards = rewards, Status = status }
	end

	self.Continue = Widgets.action({
		Name = "Continue",
		Parent = self.Window.Body,
		Position = UDim2.fromOffset(0, BUTTON_Y),
		Width = 676,
		Text = "Continue",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:Close()
		end,
	})
	return self
end

function LoginRewardPopup:Refresh()
	local today = math.clamp(self.Day, 1, DAYS)
	self.DayLabel.Text = string.format("Day %d of %d  -  come back tomorrow for day %d", today, DAYS, today % DAYS + 1)
	for day, cell in self.Cells do
		local isToday = day == today
		local past = day < today
		cell.Stroke.Color = if isToday then Theme.Color.Emerald else Theme.Color.GoldDim
		cell.Stroke.Transparency = if isToday then 0 else 0.6
		cell.Stroke.Thickness = if isToday then 2 else 1
		cell.Frame.BackgroundTransparency = if isToday then 0.15 else 0.5
		cell.Title.TextColor3 = if isToday then Theme.Color.Gold elseif past then Theme.Color.TextDim else Theme.Color.Text
		cell.Rewards.TextColor3 = if past then Theme.Color.TextDim else Theme.Color.Text
		cell.Status.Text = if isToday then "Today" elseif past then "Claimed" else ""
		cell.Status.TextColor3 = if isToday then Theme.Color.Emerald else Theme.Color.TextDim
	end
end

-- payload: { Day, Reward } from Notify("LoginReward").
function LoginRewardPopup:Show(payload: { [string]: any })
	self.Day = if typeof(payload.Day) == "number" then payload.Day else 1
	local today = self.Cells[math.clamp(self.Day, 1, DAYS)]
	if today and typeof(payload.Reward) == "table" then
		-- The server's reward wins over the local table (in case they ever differ).
		today.Rewards.Text = table.concat(LoginRewardPopup.rewardLines(payload.Reward), "\n")
	end
end

function LoginRewardPopup:Open()
	self.IsOpen = true
	self:Refresh()
	self.Window:Open(self.Continue.Button)
end

function LoginRewardPopup:Close()
	self.IsOpen = false
	self.Window:Close()
end

return LoginRewardPopup
