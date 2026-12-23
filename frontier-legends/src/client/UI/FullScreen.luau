-- A calm full-screen page (the Awakening, the look screen): its own ScreenGui above the HUD, an opaque background out
-- to the edges of the display, and a Safe frame that matches the main UI's canvas (design units, clear of notches and
-- the top bar). It opens and closes through a short curtain, never a hard cut.
-- To UIController it is a menu: IsOpen, Backdrop (its Visible drives the menu sync) and Panel (canvas-sized, so the
-- HUD card steps aside).

local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local CURTAIN_IN, CURTAIN_OUT = 0.22, 0.45
local TOP = Color3.fromRGB(21, 24, 31)
local BOTTOM = Color3.fromRGB(8, 9, 12)

local FullScreen = {}
FullScreen.Floor = BOTTOM -- the background at the bottom edge
FullScreen.__index = FullScreen

-- opts: Name, OnClose (the close button), OnLayout(canvas, offset, full) whenever the canvas changes: the
-- Safe frame's size, where it starts on the display, and the display's size (all in design units)
function FullScreen.new(mainGui: ScreenGui, opts: { [string]: any })
	local self = setmetatable({}, FullScreen)
	self.IsOpen = false
	self._token = 0
	self._main = mainGui
	self._onLayout = opts.OnLayout

	local gui = Theme.create("ScreenGui", {
		Name = opts.Name,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = mainGui.DisplayOrder + 1,
		Enabled = false,
	})
	self.Gui = gui
	self._scale = Theme.create("UIScale", { Parent = gui })

	local backdrop = Theme.create("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Active = true, -- nothing behind the page takes a click or a tap
		Visible = false,
		Parent = gui,
	})
	Theme.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(TOP, BOTTOM), Parent = backdrop })
	self.Backdrop = backdrop

	self.Panel = Theme.create("Frame", {
		Name = "Safe",
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 2,
		Parent = gui,
	})
	-- The whole display, for pictures that should run off the edges.
	self.Full = Theme.create("Frame", {
		Name = "Full",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 1,
		Parent = gui,
	})
	self.Curtain = Theme.create("Frame", {
		Name = "Curtain",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BOTTOM,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 10,
		Parent = gui,
	})

	-- Close: the same thin gold mark as every other window.
	local close = Theme.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(48, 48),
		BackgroundTransparency = 1,
		ZIndex = 8,
		Parent = self.Panel,
	})
	local closeStroke = close:FindFirstChildOfClass("UIStroke")
	if closeStroke then
		closeStroke:Destroy()
	end
	for _, rotation in { 45, -45 } do
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(18, 1.5),
			Rotation = rotation,
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 8,
			Parent = close,
		})
	end
	close.Activated:Connect(function()
		opts.OnClose()
	end)
	self.CloseButton = close

	local function layout()
		self:_layout()
	end
	mainGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	mainGui:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout)
	local mainScale = mainGui:FindFirstChildOfClass("UIScale")
	if mainScale then
		mainScale:GetPropertyChangedSignal("Scale"):Connect(layout)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	gui.Parent = mainGui.Parent
	return self
end

function FullScreen:_layout()
	local main = self._main
	if not self.Gui.Parent then
		self.Gui.Parent = main.Parent -- the main gui is parented after every panel is built
	end
	local mainScale = main:FindFirstChildOfClass("UIScale")
	local scale = if mainScale then math.max(mainScale.Scale, 0.01) else 1
	self._scale.Scale = scale
	local offset = main.AbsolutePosition - self.Gui.AbsolutePosition
	local canvas = Theme.canvasSize(main)
	self.Canvas = canvas
	self.Panel.Position = UDim2.fromOffset(offset.X / scale, offset.Y / scale)
	self.Panel.Size = UDim2.fromOffset(canvas.X, canvas.Y)
	if self._onLayout and canvas.X > 0 then
		self._onLayout(canvas, offset / scale, self.Gui.AbsoluteSize / scale)
	end
end

-- firstSelection: the gamepad focus once the page is up. onShown runs behind the closed curtain.
function FullScreen:Open(onShown: (() -> ())?)
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	self._token += 1
	local token = self._token
	self:_layout()
	self.Gui.Enabled = true
	ProximityPromptService.Enabled = false -- world prompts would draw over the page
	self.Curtain.BackgroundTransparency = 1
	Theme.tween(self.Curtain, CURTAIN_IN, { BackgroundTransparency = 0 })
	task.delay(CURTAIN_IN, function()
		if self._token ~= token then
			return
		end
		self.Backdrop.Visible = true
		self.Panel.Visible = true
		self.Full.Visible = true
		if onShown then
			onShown()
		end
		Theme.tween(self.Curtain, CURTAIN_OUT, { BackgroundTransparency = 1 })
	end)
end

function FullScreen:Close(onHidden: (() -> ())?)
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self._token += 1
	local token = self._token
	ProximityPromptService.Enabled = true
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(self.Gui) then
		GuiService.SelectedObject = nil
	end
	Theme.tween(self.Curtain, CURTAIN_IN, { BackgroundTransparency = 0 })
	task.delay(CURTAIN_IN, function()
		if self._token ~= token then
			return
		end
		self.Panel.Visible = false
		self.Full.Visible = false
		self.Backdrop.Visible = false
		if onHidden then
			onHidden()
		end
		Theme.tween(self.Curtain, CURTAIN_OUT, { BackgroundTransparency = 1 })
		task.delay(CURTAIN_OUT, function()
			if self._token == token then
				self.Gui.Enabled = false
			end
		end)
	end)
end

function FullScreen:Focus(button: GuiObject?)
	if self.IsOpen and Widgets.isGamepad() then
		GuiService.SelectedObject = button or self.CloseButton
	end
end

return FullScreen
