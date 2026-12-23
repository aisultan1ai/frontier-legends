-- One skill slot: the skill's icon (Skills[school][n].Icon, frameless art; the slot draws the gold border), with
-- the initials as the fallback when a skill has no Icon. On top of it, in this order: the cooldown wipe with seconds,
-- the opaque lock overlay with the mastery level needed, and the key hint. Used by the HUD skill bar (mouse/gamepad)
-- and by the round touch skill buttons (MobileControls).
--
-- Layers (ZIndex inside the button): icon / initials 1, cooldown wipe 2, seconds 3, lock 4-6, key hint 7.

local Theme = require(script.Parent:WaitForChild("Theme"))

local SkillSlot = {}
SkillSlot.__index = SkillSlot

local function initials(name: string): string
	local letters = {}
	for word in string.gmatch(name, "%a+") do
		table.insert(letters, string.upper(string.sub(word, 1, 1)))
		if #letters >= 2 then
			break
		end
	end
	return table.concat(letters)
end

-- Text sizes that follow the slot size (design units): big for initials, seconds and the lock level, small for the
-- key hint and the "Mastery" caption. 46 -> 17 / 11, 53 -> 19 / 12.
function SkillSlot.bigText(size: number): number
	return math.max(14, math.floor(size * 0.37 + 0.5))
end

function SkillSlot.smallText(size: number): number
	return math.max(10, math.floor(size * 0.235 + 0.5))
end

-- opts: Parent, Slot, Size (design units), Position, AnchorPoint, LayoutOrder, Round (bool), KeyHint (string?),
--       Combat (CombatController), OnPress (function?)
function SkillSlot.new(opts: { [string]: any })
	local self = setmetatable({}, SkillSlot)
	self.Slot = opts.Slot
	self.Combat = opts.Combat
	self.Round = opts.Round == true
	self._wasCooling = false
	self._locked = false
	self._hasIcon = false

	local size = opts.Size or 46
	local big = SkillSlot.bigText(size)
	local small = SkillSlot.smallText(size)
	local button = Theme.create("TextButton", {
		Name = "Skill" .. opts.Slot,
		Size = UDim2.fromOffset(size, size),
		Position = opts.Position or UDim2.new(),
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		LayoutOrder = opts.LayoutOrder or opts.Slot,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		ClipsDescendants = not self.Round,
		Parent = opts.Parent,
	})
	if self.Round then
		Theme.round(button)
	else
		Theme.corner(button)
	end
	self.Stroke = Theme.stroke(button, Theme.Color.Gold, 0.25, if self.Round then 1.5 else 1)
	self.Button = button

	-- Icon: fills the slot just inside the gold border (inset 2), clipped to a circle on round buttons.
	local inset = 2
	self.Icon = Theme.create("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -2 * inset, 1, -2 * inset),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		Visible = false,
		ZIndex = 1,
		Parent = button,
	})
	if self.Round then
		Theme.round(self.Icon)
	else
		Theme.corner(self.Icon)
	end

	self.Name = Theme.label({
		Name = "Initials",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = big,
		TextColor3 = Theme.Color.Gold,
		Parent = button,
	})

	-- Cooldown: a dark wipe that drains downward (square) or a dark disc (round), plus seconds left.
	self.Wipe = Theme.create("Frame", {
		Name = "Cooldown",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Theme.Color.Black,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 2,
		Parent = button,
	})
	if self.Round then
		self.Wipe.Size = UDim2.fromScale(1, 1)
		Theme.round(self.Wipe)
	end
	self.Seconds = Theme.label({
		Name = "Seconds",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = big,
		TextColor3 = Theme.Color.Text,
		Visible = false,
		ZIndex = 3,
		Parent = button,
	})
	Theme.textStroke(self.Seconds, 0.2, 1)

	-- Lock (opaque, the initials are hidden behind it). Square (mouse/gamepad): level needed in the middle, "Mastery"
	-- along the bottom; the top row stays free for the key hint. Round (touch): a small padlock over the level only,
	-- everything inside the circle.
	local lock = Theme.create("Frame", {
		Name = "Lock",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 4,
		Parent = button,
	})
	if self.Round then
		Theme.round(lock)
		-- Padlock: a gold ring (shackle) behind a small gold body.
		local glyphTop = math.floor(size * 0.17)
		local shackle = Theme.create("Frame", {
			Name = "Shackle",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, glyphTop),
			Size = UDim2.fromOffset(8, 9),
			BackgroundTransparency = 1,
			ZIndex = 5,
			Parent = lock,
		})
		Theme.round(shackle)
		Theme.stroke(shackle, Theme.Color.Gold, 0.1, 1.5)
		Theme.create("Frame", {
			Name = "Body",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, glyphTop + 5),
			Size = UDim2.fromOffset(12, 8),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 6,
			Parent = lock,
		})
	end
	self.LockLevel = Theme.label({
		Name = "Level",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, math.floor(size * (if self.Round then 0.44 else 0.24))),
		Size = UDim2.fromOffset(size, big + 2),
		Font = Theme.Font.Bold,
		TextSize = if self.Round then big - 2 else big,
		TextColor3 = Theme.Color.Gold,
		ZIndex = 5,
		Parent = lock,
	})
	if not self.Round then
		Theme.label({
			Name = "Caption",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -2),
			Size = UDim2.fromOffset(size, small + 2),
			Text = "Mastery",
			TextSize = small,
			TextColor3 = Theme.Color.TextDim,
			ZIndex = 5,
			Parent = lock,
		})
	end
	self.Lock = lock

	self.KeyHint = Theme.label({
		Name = "KeyHint",
		Size = UDim2.fromOffset(24, small + 2),
		Position = UDim2.fromOffset(3, 1),
		Text = opts.KeyHint or "",
		TextSize = small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = opts.KeyHint ~= nil,
		ZIndex = 7,
		Parent = button,
	})
	-- Readable over the bright parts of an icon.
	Theme.textStroke(self.KeyHint, 0.25, 1)

	if opts.OnPress then
		local onPress = opts.OnPress
		button.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
				onPress()
			end
		end)
	end

	self:Refresh()
	return self
end

function SkillSlot:SetKeyHint(text: string?)
	self.KeyHint.Text = text or ""
	self.KeyHint.Visible = text ~= nil and text ~= ""
end

-- Re-reads the skill definition and lock state (call when Mastery, Loadout or Inventory change).
function SkillSlot:Refresh()
	local def, unlocked, required = self.Combat:GetSkill(self.Slot)
	if not def then
		self.Name.Text = ""
		self._locked = false
		self._hasIcon = false
		self.Icon.Visible = false
		self.Icon.Image = ""
		self.Lock.Visible = false
		self.Button.BackgroundTransparency = 0.45
		return
	end
	self.Button.BackgroundTransparency = 0.1
	local icon = def.Icon
	self._hasIcon = typeof(icon) == "string" and icon ~= ""
	self.Icon.Image = if self._hasIcon then icon else ""
	-- Skills not implemented yet look dimmed (icon greyed, initials in dim gold).
	self.Icon.ImageColor3 = if def.Implemented == false then Color3.fromRGB(130, 130, 130) else Color3.new(1, 1, 1)
	self.Icon.Visible = self._hasIcon
	self.Name.Text = initials(def.Name or def.Id or "")
	self.Name.TextColor3 = if def.Implemented == false then Theme.Color.GoldDim else def.Color or Theme.Color.Gold
	self._locked = not unlocked
	self.Lock.Visible = self._locked
	self.Name.Visible = not self._hasIcon and not self._locked and not self._wasCooling
	self.LockLevel.Text = tostring(required)
end

-- Per-frame cooldown display.
function SkillSlot:Update()
	local remaining, total = self.Combat:GetCooldown(self.Slot)
	local cooling = remaining > 0 and total > 0
	self.Wipe.Visible = cooling
	self.Seconds.Visible = cooling
	if cooling then
		if not self.Round then
			self.Wipe.Size = UDim2.fromScale(1, math.clamp(remaining / total, 0, 1))
		end
		self.Seconds.Text = if remaining >= 1 then tostring(math.ceil(remaining)) else string.format("%.1f", remaining)
		self.Name.Visible = false
	else
		-- The initials stay hidden behind a lock (they used to show through it) and when the icon is shown.
		self.Name.Visible = not self._hasIcon and not self._locked
		if self._wasCooling then
			-- Ready again: short emerald flash on the border.
			self.Stroke.Color = Theme.Color.Emerald
			self.Stroke.Transparency = 0
			task.delay(0.25, function()
				self.Stroke.Color = Theme.Color.Gold
				self.Stroke.Transparency = 0.25
			end)
		end
	end
	self._wasCooling = cooling
end

return SkillSlot
