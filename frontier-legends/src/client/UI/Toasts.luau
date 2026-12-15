-- Notifications: level-up banner, loot feed ("+3 Gold", "+1 Slime Gel"), forge results, mastery, quest events,
-- the daily login reward, server messages and short hints
-- (e.g. "Not enough stamina"). Fed by Notify(kind, payload) and by CombatController.Rejected via UIController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))
local LoginRewardPopup = require(script.Parent:WaitForChild("LoginRewardPopup"))

local TOAST_LIFETIME = 3
local MAX_TOASTS = 4
local HINT_LIFETIME = 1.4
local BANNER_LIFETIME = 2.6

local Toasts = {}
Toasts.__index = Toasts

-- opts: Touch (bool)
function Toasts.new(gui: ScreenGui, opts: { [string]: any }?)
	local self = setmetatable({}, Toasts)
	self._order = 0
	self._entries = {} -- oldest first
	self._loot = {} -- [itemId] = entry still on screen (amounts add up)
	self._messages = {} -- [text] = entry still on screen (no duplicates)

	-- Toast column, top-center but never over the status block (x 8..300). Mouse/gamepad: under the status chips
	-- (y 64), left of the quest tracker (x 595+ at 1280 x 720). Touch: the top strip, above the touch buttons.
	local touch = opts ~= nil and opts.Touch == true
	local columnWidth = 280
	local top = if touch then 8 else 64
	self.Column = Theme.create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, top),
		Size = UDim2.fromOffset(columnWidth, 180),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = gui,
	})
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	local function layoutColumn()
		local scale = if uiScale then uiScale.Scale else 1
		local canvasWidth = gui.AbsoluteSize.X / math.max(scale, 0.01)
		local center = math.max(canvasWidth / 2, 308 + columnWidth / 2)
		self.Column.Position = UDim2.new(0, math.floor(center), 0, top)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutColumn)
	if uiScale then
		uiScale:GetPropertyChangedSignal("Scale"):Connect(layoutColumn)
	end
	layoutColumn()
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = self.Column,
	})

	-- Hint line, lower middle of the screen (above the skill bar on PC, left of the touch cluster on phones).
	self.Hint = Theme.label({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -92),
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.2,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})
	Theme.padding(self.Hint, 14, 14, 0, 0)
	Theme.corner(self.Hint)
	Theme.stroke(self.Hint, Theme.Color.GoldDim, 0.3, 1)
	self._hintToken = 0

	-- Level-up banner, center-upper screen.
	local banner = Theme.create("Frame", {
		Name = "LevelUpBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromOffset(420, 92),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 15,
		Parent = gui,
	})
	Theme.create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = Theme.create("Frame", {
			Name = "Shade",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Color.Panel,
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			ZIndex = 15,
			Parent = banner,
		}),
	})
	for _, y in { 0, 1 } do
		local line = Theme.line({
			AnchorPoint = Vector2.new(0.5, y),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundTransparency = 0,
			ZIndex = 16,
			Parent = banner,
		})
		Theme.create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = line,
		})
	end
	self.BannerTitle = Theme.title({
		Name = "Title",
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 48),
		TextSize = Theme.TextSize.Huge,
		Text = "Level Up",
		ZIndex = 16,
		Parent = banner,
	})
	self.BannerText = Theme.label({
		Name = "Detail",
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 0, 28),
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		ZIndex = 16,
		Parent = banner,
	})
	self.Banner = banner
	self._bannerToken = 0

	return self
end

-- Toast entries ------------------------------------------------------------------

function Toasts:_fade(entry)
	if entry.Dead then
		return
	end
	entry.Dead = true
	local index = table.find(self._entries, entry)
	if index then
		table.remove(self._entries, index)
	end
	if entry.LootId and self._loot[entry.LootId] == entry then
		self._loot[entry.LootId] = nil
	end
	if entry.Message and self._messages[entry.Message] == entry then
		self._messages[entry.Message] = nil
	end
	Theme.tween(entry.Frame, 0.25, { BackgroundTransparency = 1 })
	Theme.tween(entry.Label, 0.25, { TextTransparency = 1 })
	Theme.tween(entry.Stroke, 0.25, { Transparency = 1 })
	Theme.tween(entry.Accent, 0.25, { BackgroundTransparency = 1 })
	task.delay(0.3, function()
		entry.Frame:Destroy()
	end)
end

-- (Re)starts the entry's lifetime.
function Toasts:_schedule(entry)
	entry.Token += 1
	local token = entry.Token
	task.delay(TOAST_LIFETIME, function()
		if entry.Token == token then
			self:_fade(entry)
		end
	end)
end

function Toasts:Push(text: string, color: Color3?, accent: Color3?)
	self._order += 1
	local frame = Theme.create("Frame", {
		Name = "Toast",
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		BorderSizePixel = 0,
		LayoutOrder = self._order,
		Parent = self.Column,
	})
	Theme.corner(frame)
	local stroke = Theme.stroke(frame, Theme.Color.GoldDim, 0.35, 1)
	Theme.padding(frame, 16, 14, 0, 0)
	local accentBar = Theme.create("Frame", {
		Name = "Accent",
		Position = UDim2.new(0, -16, 0, 0),
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = accent or Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = frame,
	})
	local label = Theme.label({
		Name = "Text",
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.XY,
		TextSize = Theme.TextSize.Body,
		TextColor3 = color or Theme.Color.Text,
		TextWrapped = true,
		Text = text,
		Parent = frame,
	})
	-- Long lines wrap inside the toast column instead of spilling over the status block or the tracker.
	Theme.create("UISizeConstraint", {
		MaxSize = Vector2.new(250, math.huge),
		Parent = label,
	})

	local entry = { Frame = frame, Label = label, Stroke = stroke, Accent = accentBar, Token = 0, Dead = false }
	table.insert(self._entries, entry)
	while #self._entries > MAX_TOASTS do
		self:_fade(self._entries[1])
	end
	self:_schedule(entry)
	return entry
end

function Toasts:Message(text: string)
	local existing = self._messages[text]
	if existing and not existing.Dead then
		self:_schedule(existing)
		return
	end
	local entry = self:Push(text, Theme.Color.Text, Theme.Color.Gold)
	entry.Message = text
	self._messages[text] = entry
end

-- Loot line; repeated drops of the same thing while the line is visible add up.
function Toasts:Loot(id: string, count: number)
	local name = if id == "Gold" then "Gold" else (Items[id] and Items[id].Name or id)
	local color = if id == "Gold" then Theme.Color.Gold else Theme.Color.Text
	local existing = self._loot[id]
	if existing and not existing.Dead then
		existing.Count += count
		existing.Label.Text = string.format("+%s %s", Theme.formatNumber(existing.Count), name)
		self:_schedule(existing)
		return
	end
	local entry = self:Push(string.format("+%s %s", Theme.formatNumber(count), name), color, color)
	entry.LootId = id
	entry.Count = count
	self._loot[id] = entry
end

-- Forge result line: success in emerald, failure in muted red (ForgeService writes the text).
local MUTED_RED = Color3.fromRGB(196, 96, 96)

function Toasts:ForgeResult(payload: { [string]: any })
	local success = payload.Success == true
	local text = payload.Text
	if typeof(text) ~= "string" or text == "" then
		local op = if typeof(payload.Op) == "string" then payload.Op else "Forge"
		text = if success then op .. " succeeded" else op .. " failed"
	end
	local color = if success then Theme.Color.Emerald else MUTED_RED
	self:Push(text, color, color)
end

-- Mastery level-up line: "Sword Mastery 5 - Shield Charge unlocked".
function Toasts:MasteryUp(payload: { [string]: any })
	local school = if typeof(payload.School) == "string" then payload.School else "Weapon"
	local level = if typeof(payload.Level) == "number" then payload.Level else nil
	local text = if level then string.format("%s Mastery %d", school, level) else school .. " Mastery up"
	if typeof(payload.Unlocked) == "string" and payload.Unlocked ~= "" then
		text ..= " - " .. payload.Unlocked .. " unlocked"
	end
	self:Push(text, Theme.Color.Emerald, Theme.Color.Gold)
end

-- Quest events: "Quest accepted: First Steps", "Wolves 3/5", "Ready to turn in: ...", "Quest complete: ...".
function Toasts:Quest(payload: { [string]: any })
	local def = QuestInfo.get(payload.QuestId)
	local name = if def and def.Name then def.Name elseif typeof(payload.QuestId) == "string" then payload.QuestId else "Quest"
	local text = if typeof(payload.Text) == "string" and payload.Text ~= "" then payload.Text else nil
	local event = payload.Event
	if event == "Accepted" then
		self:Push("Quest accepted: " .. name, Theme.Color.Gold, Theme.Color.Gold)
	elseif event == "Progress" then
		self:Push(text or (name .. " updated"), Theme.Color.Text, Theme.Color.GoldDim)
	elseif event == "Ready" then
		local turnIn = if def then QuestInfo.npcName(QuestInfo.turnInNpc(def)) else nil
		self:Push(
			text or ("Ready to turn in: " .. name .. (if turnIn then " (" .. turnIn .. ")" else "")),
			Theme.Color.Emerald,
			Theme.Color.Emerald
		)
	elseif event == "Completed" then
		self:Push("Quest complete: " .. name, Theme.Color.Gold, Theme.Color.Emerald)
	elseif text then
		self:Message(text)
	end
end

-- Daily login reward line (the popup shows the full 7-day track).
function Toasts:LoginReward(payload: { [string]: any })
	local day = if typeof(payload.Day) == "number" then payload.Day else 1
	local lines = LoginRewardPopup.rewardLines(payload.Reward)
	local text = string.format("Daily reward, day %d", day)
	if #lines > 0 then
		text ..= ": " .. table.concat(lines, ", ")
	end
	self:Push(text, Theme.Color.Gold, Theme.Color.Emerald)
end

-- Banner and hint --------------------------------------------------------------

function Toasts:LevelUp(level: number?)
	self._bannerToken += 1
	local token = self._bannerToken
	self.BannerTitle.Text = if level then "Level " .. level else "Level Up"
	self.BannerText.Text = string.format("+%d stat points to spend", Balance.Stats.PointsPerLevel)
	local banner = self.Banner
	banner.Visible = true
	banner.Size = UDim2.fromOffset(300, 92)
	Theme.tween(banner, 0.35, { Size = UDim2.fromOffset(420, 92) }, Enum.EasingStyle.Quart)
	task.delay(BANNER_LIFETIME, function()
		if self._bannerToken == token then
			banner.Visible = false
		end
	end)
end

function Toasts:Hint(text: string)
	self._hintToken += 1
	local token = self._hintToken
	self.Hint.Text = text
	self.Hint.Visible = true
	task.delay(HINT_LIFETIME, function()
		if self._hintToken == token then
			self.Hint.Visible = false
		end
	end)
end

-- Notify(kind, payload) from the server.
function Toasts:HandleNotify(kind: any, payload: any)
	if typeof(payload) ~= "table" then
		payload = {}
	end
	if kind == "LevelUp" then
		self:LevelUp(if typeof(payload.Level) == "number" then payload.Level else nil)
	elseif kind == "Loot" then
		if typeof(payload.Gold) == "number" and payload.Gold > 0 then
			self:Loot("Gold", payload.Gold)
		end
		if typeof(payload.Items) == "table" then
			for _, item in payload.Items do
				if typeof(item) == "table" then
					local id = item.Id or item[1]
					local count = item.Count or item[2] or 1
					if typeof(id) == "string" and typeof(count) == "number" and count > 0 then
						self:Loot(id, count)
					end
				end
			end
		end
	elseif kind == "Message" then
		if typeof(payload.Text) == "string" and payload.Text ~= "" then
			self:Message(payload.Text)
		end
	elseif kind == "ForgeResult" then
		self:ForgeResult(payload)
	elseif kind == "MasteryUp" then
		self:MasteryUp(payload)
	elseif kind == "Quest" then
		self:Quest(payload)
	elseif kind == "LoginReward" then
		self:LoginReward(payload)
	end
end

return Toasts
