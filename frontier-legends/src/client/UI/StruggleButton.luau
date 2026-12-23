-- "Break free" button for the Forest Guardian's Root Prison (Plan 1.0, boss feel). Shown while the player attribute
-- RootStruggle is set (0..1, the server's progress); gone when it is nil.
--   * Tap the button, E, Space or gamepad A: RootStruggle "Tap", at most one per TAP_GAP.
--   * Keep it held: "Hold" once after HOLD_AFTER, "Release" on let-go. Slower to mash, same result: no tapping needed.
-- The server counts the taps. The ring only follows its value, eased, so it fills smoothly instead of in steps.
-- StruggleButton.new(gui, opts { Touch }).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local player = Players.LocalPlayer

local SIZE = 112
local RING = 8
local TAP_GAP = 0.2 -- seconds; the server ignores anything faster than 0.3 anyway
local HOLD_AFTER = 0.35
local EASE = 5 -- higher = the ring catches up faster
local GREEN = Color3.fromRGB(150, 220, 110)
local KEYS = { [Enum.KeyCode.E] = true, [Enum.KeyCode.Space] = true, [Enum.KeyCode.ButtonA] = true }

local StruggleButton = {}
StruggleButton.__index = StruggleButton

local function send(action: string)
	pcall(Net.send, "RootStruggle", action) -- pcall: Net asserts on a remote an older server doesn't have
end

-- One half of the ring: a clipped circle whose stroke is visible on one side of a turning gradient.
local function halfRing(parent: Instance, side: number): UIGradient
	local clip = Theme.create("Frame", {
		Name = if side == 0 then "Left" else "Right",
		Position = UDim2.fromScale(side * 0.5, 0),
		Size = UDim2.fromScale(0.5, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 33,
		Parent = parent,
	})
	local circle = Theme.create("Frame", {
		Position = UDim2.new(-side, RING, 0, RING),
		Size = UDim2.new(2, -2 * RING, 1, -2 * RING),
		BackgroundTransparency = 1,
		ZIndex = 33,
		Parent = clip,
	})
	Theme.round(circle)
	local stroke = Theme.stroke(circle, GREEN, 0, RING)
	return Theme.create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.501, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rotation = if side == 0 then 180 else 0,
		Parent = stroke,
	})
end

function StruggleButton.new(gui: Instance, opts: { [string]: any }?)
	local self = setmetatable({}, StruggleButton)
	local touch = opts ~= nil and opts.Touch == true
	self._shown = 0
	self._goal = 0
	self._pressed = nil :: any -- the input (key or touch) holding it
	self._pressId = 0
	self._holding = false
	self._lastTap = 0

	local button = Theme.create("TextButton", {
		Name = "BreakFree",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 31,
		Parent = gui,
	})
	Theme.round(button)
	self.Button = button
	self.Scale = Theme.create("UIScale", { Parent = button })
	-- The empty track under the ring.
	local track = Theme.create("Frame", {
		Name = "Track",
		Position = UDim2.fromOffset(RING, RING),
		Size = UDim2.new(1, -2 * RING, 1, -2 * RING),
		BackgroundTransparency = 1,
		ZIndex = 32,
		Parent = button,
	})
	Theme.round(track)
	Theme.stroke(track, Theme.Color.Track, 0.1, RING)
	self.Left = halfRing(button, 0)
	self.Right = halfRing(button, 1)
	Theme.label({
		Name = "Title",
		Position = UDim2.fromScale(0, 0.24),
		Size = UDim2.fromScale(1, 0.34),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Text,
		Text = "BREAK\nFREE",
		ZIndex = 34,
		Parent = button,
	})
	Theme.label({
		Name = "Hint",
		Position = UDim2.fromScale(0, 0.61),
		Size = UDim2.fromScale(1, 0.16),
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = GREEN,
		Text = if touch then "tap or hold" else "E or hold",
		ZIndex = 34,
		Parent = button,
	})

	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			self:_press(input)
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if button.Visible and KEYS[input.KeyCode] and not UserInputService:GetFocusedTextBox() then
			self:_press(input.KeyCode)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if self._pressed ~= nil and (input == self._pressed or input.KeyCode == self._pressed) then
			self:_release()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		self:_release()
	end)
	player:GetAttributeChangedSignal("RootStruggle"):Connect(function()
		self:_update()
	end)
	self:_update()
	return self
end

function StruggleButton:_press(input: any)
	if self._pressed ~= nil then
		return
	end
	self._pressed = input
	self._pressId += 1
	local id = self._pressId
	local now = os.clock()
	if now - self._lastTap >= TAP_GAP then
		self._lastTap = now
		send("Tap")
	end
	self.Scale.Scale = 0.9
	Theme.tween(self.Scale, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(HOLD_AFTER, function()
		if self._pressed ~= nil and self._pressId == id and self.Button.Visible then
			self._holding = true
			send("Hold")
		end
	end)
end

function StruggleButton:_release()
	self._pressed = nil
	if self._holding then
		self._holding = false
		send("Release")
	end
end

function StruggleButton:_draw()
	local p = math.clamp(self._shown, 0, 1)
	self.Right.Rotation = math.min(p, 0.5) * 360
	self.Left.Rotation = 180 + math.max(p - 0.5, 0) * 360
end

function StruggleButton:_update()
	local value = player:GetAttribute("RootStruggle")
	local active = typeof(value) == "number"
	if active then
		self._goal = value
	end
	if active == self.Button.Visible then
		return
	end
	self.Button.Visible = active
	if active then
		self._shown = 0
		self:_draw()
		self._loop = RunService.RenderStepped:Connect(function(dt)
			self._shown += (self._goal - self._shown) * math.min(1, dt * EASE)
			self:_draw()
		end)
	else
		self:_release()
		if self._loop then
			self._loop:Disconnect()
			self._loop = nil
		end
	end
end

return StruggleButton
