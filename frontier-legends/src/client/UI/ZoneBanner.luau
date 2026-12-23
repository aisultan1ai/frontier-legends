-- Zone name on the HUD and the big arrival title (Slice 9, I-zones-spec section 6, C).
-- Pill: "Whispering Forest  Lv 4-10" with a zone-colour diamond, top-center (y 8..32, under Roblox's top bar thanks
-- to CoreUISafeInsets), above the toast column (y 50). Mouse/gamepad: always shown, except while the world boss
-- strip holds the top-center (SetTopReserved) and in the dungeon Place (its DungeonHud strip names the dungeon).
-- Touch: the top strip belongs to the card, the party frames and the toasts, so the pill only shows for 10 s after
-- the arrival title.
-- Arrival title: once per session (each Place is a new session), when the loading screen has gone (UIController
-- calls :ShowArrival() after ClientReady): the zone name large, a gold rule with diamonds (no crosses), and the
-- level range and gate underneath; in for 0.5 s, holds 2.8 s, out over 0.9 s.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local PILL_H = 24
local TOUCH_PILL_TIME = 10
local TITLE_W = 560

local ZoneBanner = {}
ZoneBanner.__index = ZoneBanner

local function diamond(parent: Instance, size: number, color: Color3, position: UDim2, z: number?): Frame
	return Theme.create("Frame", {
		Name = "Diamond",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(size, size),
		Rotation = 45,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z or 1,
		Parent = parent,
	})
end

-- opts: Touch (bool)
function ZoneBanner.new(gui: ScreenGui, opts: { [string]: any }?)
	local self = setmetatable({}, ZoneBanner)
	self.Touch = opts ~= nil and opts.Touch == true
	self.Key = ZoneInfo.currentKey()
	local entry = ZoneInfo.get(self.Key)
	self.Mode = if entry and typeof(entry.Mode) == "string" then entry.Mode else "Hub"
	self._reserved = false
	self._touchShow = false
	self._shown = false
	local color = ZoneInfo.color(self.Key)
	local levels = ZoneInfo.levelText(self.Key)

	-- Pill ---------------------------------------------------------------------------------------------
	local pill = Theme.create("Frame", {
		Name = "ZonePill",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Theme.Layout.Margin),
		Size = UDim2.fromOffset(0, PILL_H),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 4,
		Parent = gui,
	})
	Theme.round(pill)
	Theme.stroke(pill, Theme.Color.GoldDim, 0.5, 1)
	Theme.padding(pill, 12, 12, 0, 0)
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 7),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = pill,
	})
	local holder = Theme.create("Frame", {
		Name = "Mark",
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = pill,
	})
	diamond(holder, 7, color, UDim2.fromScale(0.5, 0.5))
	local name = Theme.label({
		Name = "Name",
		Size = UDim2.fromOffset(0, PILL_H),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Theme.Font.Bold,
		TextSize = 14,
		TextColor3 = Theme.Color.Text,
		Text = ZoneInfo.name(self.Key),
		LayoutOrder = 2,
		Parent = pill,
	})
	Theme.textStroke(name, 0.5, 1)
	if levels then
		Theme.label({
			Name = "Levels",
			Size = UDim2.fromOffset(0, PILL_H),
			AutomaticSize = Enum.AutomaticSize.X,
			TextSize = 12,
			TextColor3 = color,
			Text = levels,
			LayoutOrder = 3,
			Parent = pill,
		})
	end
	self.Pill = pill

	-- Arrival title ----------------------------------------------------------------------------------
	local title = Theme.create("CanvasGroup", {
		Name = "ZoneTitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(TITLE_W, 120),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 30,
		Parent = gui,
	})
	local scale = Theme.create("UIScale", { Scale = 1.08, Parent = title })
	local big = Theme.title({
		Name = "Name",
		Size = UDim2.new(1, 0, 0, 62),
		TextSize = if self.Touch then 40 else 48,
		TextColor3 = Color3.fromRGB(255, 244, 214),
		Text = ZoneInfo.name(self.Key),
		Parent = title,
	})
	Theme.textStroke(big, 0.1, 3)
	-- Gold rule: two lines with a zone-colour diamond in the middle and small gold diamonds at the ends.
	local rule = Theme.create("Frame", {
		Name = "Rule",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 68),
		Size = UDim2.fromOffset(360, 12),
		BackgroundTransparency = 1,
		Parent = title,
	})
	for _, side in { -1, 1 } do
		local line = Theme.create("Frame", {
			Name = "Line",
			AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5),
			Position = UDim2.new(0.5, side * 14, 0.5, 0),
			Size = UDim2.new(0.5, -26, 0, 2),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Parent = rule,
		})
		Theme.create("UIGradient", {
			Transparency = NumberSequence.new(if side < 0 then 0.9 else 0, if side < 0 then 0 else 0.9),
			Parent = line,
		})
		diamond(rule, 6, Theme.Color.Gold, UDim2.new(0.5, side * 176, 0.5, 0))
	end
	diamond(rule, 11, color, UDim2.fromScale(0.5, 0.5))
	local detail = {}
	if levels then
		table.insert(detail, levels)
	end
	local gate = ZoneInfo.gateText(self.Key)
	if self.Mode == "Zone" and gate then
		table.insert(detail, "beyond the " .. gate)
	elseif self.Mode == "Hub" then
		table.insert(detail, "Town")
	end
	local sub = Theme.label({
		Name = "Detail",
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 0, 26),
		TextSize = 18,
		TextColor3 = color,
		Text = table.concat(detail, "  -  "),
		Parent = title,
	})
	Theme.textStroke(sub, 0.3, 1)
	self.Title = title
	self._titleScale = scale

	self:_sync()
	return self
end

function ZoneBanner:_sync()
	local show
	if self.Mode == "Dungeon" then
		show = false
	elseif self.Touch then
		show = self._touchShow
	else
		show = self._shown
	end
	self.Pill.Visible = show and not self._reserved
end

-- The world boss strip (or anything else) holds the top-center: hide the pill meanwhile.
function ZoneBanner:SetTopReserved(reserved: boolean)
	self._reserved = reserved
	self:_sync()
end

-- The arrival title, once per session; the pill appears with it.
function ZoneBanner:ShowArrival()
	if self._arrived then
		return
	end
	self._arrived = true
	self._shown = true
	if self.Touch then
		self._touchShow = true
		task.delay(TOUCH_PILL_TIME, function()
			self._touchShow = false
			self:_sync()
		end)
	end
	self:_sync()

	local title = self.Title
	title.Visible = true
	title.GroupTransparency = 1
	self._titleScale.Scale = 1.08
	local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(title, info, { GroupTransparency = 0 }):Play()
	TweenService:Create(self._titleScale, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	task.delay(3.3, function()
		local out = TweenService:Create(title, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			GroupTransparency = 1,
		})
		out:Play()
		out.Completed:Connect(function()
			title.Visible = false
		end)
	end)
end

return ZoneBanner
