-- One skill slot: initials (placeholder until icons exist), key hint, cooldown with seconds, and a lock
-- overlay with the mastery level needed. Used by the HUD skill bar and by the touch skill buttons.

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

-- opts: Parent, Slot, Size (px), Position, AnchorPoint, LayoutOrder, Round (bool), KeyHint (string?),
--       Combat (CombatController), OnPress (function?)
function SkillSlot.new(opts: { [string]: any })
	local self = setmetatable({}, SkillSlot)
	self.Slot = opts.Slot
	self.Combat = opts.Combat
	self.Round = opts.Round == true
	self._wasCooling = false

	local size = opts.Size or 64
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

	self.Name = Theme.label({
		Name = "Initials",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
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
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Text,
		Visible = false,
		ZIndex = 3,
		Parent = button,
	})
	Theme.textStroke(self.Seconds, 0.2, 1)

	-- Lock: level needed in the middle, "Mastery" along the bottom; the top row stays free for the key hint.
	local lock = Theme.create("Frame", {
		Name = "Lock",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 4,
		Parent = button,
	})
	if self.Round then
		Theme.round(lock)
	end
	self.LockLevel = Theme.label({
		Name = "Level",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, math.floor(size * 0.32)),
		Size = UDim2.fromOffset(size, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Gold,
		ZIndex = 5,
		Parent = lock,
	})
	Theme.label({
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.fromOffset(size + 8, 18),
		Text = "Mastery",
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.TextDim,
		ZIndex = 5,
		Parent = lock,
	})
	self.Lock = lock

	self.KeyHint = Theme.label({
		Name = "KeyHint",
		Size = UDim2.fromOffset(30, 18),
		Position = UDim2.fromOffset(4, 1),
		Text = opts.KeyHint or "",
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = opts.KeyHint ~= nil,
		ZIndex = 6,
		Parent = button,
	})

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
		self.Lock.Visible = false
		self.Button.BackgroundTransparency = 0.45
		return
	end
	self.Button.BackgroundTransparency = 0.1
	self.Name.Text = initials(def.Name or def.Id or "")
	self.Name.TextColor3 = if def.Implemented == false then Theme.Color.GoldDim else Theme.Color.Gold
	self.Lock.Visible = not unlocked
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
		self.Name.Visible = true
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
