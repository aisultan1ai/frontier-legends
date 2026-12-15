-- Shared building blocks for the menu panels (inventory, forge, shop), in style C.
-- Every panel fits the 720 x 330 design canvas, and every tappable control is at least 56 px.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent:WaitForChild("Theme"))

local Widgets = {}

Widgets.WindowSize = Vector2.new(700, 316)
Widgets.HeaderHeight = 56
Widgets.Pad = 12
Widgets.Touch = 56 -- minimum size of anything tappable

function Widgets.isGamepad(): boolean
	local last = UserInputService:GetLastInputType()
	return string.sub(last.Name, 1, 7) == "Gamepad"
end

-- Destroys every child except layout/padding helpers.
function Widgets.clear(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIGridStyleLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

-- Small gold diamond used as the coin placeholder.
function Widgets.coin(parent: Instance, props: { [string]: any }?)
	local holder = Theme.create("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	if props then
		for key, value in props do
			(holder :: any)[key] = value
		end
	end
	Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(11, 11),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = holder,
	})
	return holder
end

-- Window -------------------------------------------------------------------------

-- Modal window: dim backdrop (tap to close), charcoal frame, header with title and a close button.
-- opts: Name, Title, OnClose (called by the close button and the backdrop; defaults to window:Close())
function Widgets.window(gui: Instance, opts: { [string]: any })
	local size = Widgets.WindowSize
	local window = { IsOpen = false }

	local backdrop = Theme.create("TextButton", {
		Name = (opts.Name or "Window") .. "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Black,
		-- Invisible (no dimming), but still catches outside taps (closes the window) and blocks world clicks.
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	local frame = Theme.panel({
		Name = opts.Name or "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 0, -- opaque: nothing in the world or the HUD shows through
		Visible = false,
		ZIndex = 21,
		Parent = gui,
	})
	-- A frame that swallows clicks so they do not reach the backdrop behind the window.
	frame.Active = true

	local header = Theme.create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, Widgets.HeaderHeight),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local title = Theme.title({
		Name = "Title",
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(0, 160, 1, 0),
		Text = opts.Title or "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = header,
	})

	-- Close button: an X drawn with two thin gold lines.
	local close = Theme.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(Widgets.Touch, Widgets.Touch),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 1,
		Parent = header,
	})
	for _, rotation in { 45, -45 } do
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(20, 2),
			Rotation = rotation,
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Parent = close,
		})
	end

	Theme.line({
		Name = "HeaderLine",
		Position = UDim2.fromOffset(Widgets.Pad, Widgets.HeaderHeight),
		Size = UDim2.new(1, -2 * Widgets.Pad, 0, 1),
		Parent = frame,
	})

	local body = Theme.create("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(Widgets.Pad, Widgets.HeaderHeight + 4),
		Size = UDim2.new(1, -2 * Widgets.Pad, 1, -(Widgets.HeaderHeight + 4 + 8)),
		BackgroundTransparency = 1,
		Parent = frame,
	})

	window.Backdrop = backdrop
	window.Frame = frame
	window.Header = header
	window.Title = title
	window.CloseButton = close
	window.Body = body

	local function requestClose()
		if opts.OnClose then
			opts.OnClose()
		else
			window.Close(window)
		end
	end
	close.Activated:Connect(requestClose)
	backdrop.Activated:Connect(requestClose)

	function window.Open(self, firstSelection: GuiObject?)
		if not self.IsOpen then
			self.IsOpen = true
			backdrop.Visible = true
			frame.Visible = true
			frame.Position = UDim2.new(0.5, 0, 0.5, 14)
			Theme.tween(frame, 0.16, { Position = UDim2.fromScale(0.5, 0.5) })
		end
		if Widgets.isGamepad() then
			GuiService.SelectedObject = firstSelection or close
		end
	end

	function window.Close(self)
		if not self.IsOpen then
			return
		end
		self.IsOpen = false
		backdrop.Visible = false
		frame.Visible = false
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(frame) then
			GuiService.SelectedObject = nil
		end
	end

	function window.SetTitle(_self, text: string)
		title.Text = text
	end

	return window
end

-- Tabs -----------------------------------------------------------------------------

-- Row of tab buttons (56 px tall). onSelect(name) runs when a tab is picked.
-- opts: Parent, Position, Names, Labels ({ [name]: label }?), Width (per tab), OnSelect
function Widgets.tabs(opts: { [string]: any })
	local width = opts.Width or 96
	local names: { string } = opts.Names
	local holder = Theme.create("Frame", {
		Name = "Tabs",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(#names * width + (#names - 1) * 4, Widgets.Touch),
		BackgroundTransparency = 1,
		Parent = opts.Parent,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = holder,
	})

	local tabs = { Holder = holder, Buttons = {}, Selected = nil :: string? }
	local underlines = {}

	function tabs.Select(_self, name: string, silent: boolean?)
		tabs.Selected = name
		for tabName, button in tabs.Buttons do
			local active = tabName == name
			button.TextColor3 = if active then Theme.Color.Gold else Theme.Color.TextDim
			underlines[tabName].Visible = active
		end
		if not silent and opts.OnSelect then
			opts.OnSelect(name)
		end
	end

	for index, name in names do
		local button = Theme.create("TextButton", {
			Name = name,
			Size = UDim2.fromOffset(width, Widgets.Touch),
			BackgroundColor3 = Theme.Color.PanelRaised,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Color.TextDim,
			Text = if opts.Labels and opts.Labels[name] then opts.Labels[name] else name,
			LayoutOrder = index,
			Parent = holder,
		})
		underlines[name] = Theme.create("Frame", {
			Name = "Underline",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = Theme.Color.Emerald,
			BorderSizePixel = 0,
			Visible = false,
			Parent = button,
		})
		button.Activated:Connect(function()
			tabs.Select(tabs, name)
		end)
		tabs.Buttons[name] = button
	end

	return tabs
end

-- Lists ----------------------------------------------------------------------------

-- Vertical scrolling list. opts: Parent, Position, Size, Padding
function Widgets.list(opts: { [string]: any }): ScrollingFrame
	local frame = Theme.create("ScrollingFrame", {
		Name = opts.Name or "List",
		Position = opts.Position or UDim2.new(),
		Size = opts.Size,
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.Color.GoldDim,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Selectable = false,
		Parent = opts.Parent,
	})
	Theme.create("UIListLayout", {
		Padding = UDim.new(0, opts.Padding or 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	Theme.padding(frame, 4, 4, 4, 4)
	return frame
end

-- Selectable list row (56 px): a title and a dimmer second line. Returns the button and a SetSelected function.
-- opts: Parent, LayoutOrder, Title, TitleColor, Subtitle, Right (text at the right), RightColor, OnSelect
function Widgets.row(opts: { [string]: any })
	local button = Theme.create("TextButton", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, Widgets.Touch),
		BackgroundColor3 = Theme.Color.PanelRaised,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = opts.LayoutOrder or 0,
		Parent = opts.Parent,
	})
	local stroke = Theme.stroke(button, Theme.Color.Emerald, 1, 1)
	local rightWidth = if opts.Right then 90 else 0
	Theme.label({
		Name = "Title",
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -(20 + rightWidth), 0, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = opts.TitleColor or Theme.Color.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = opts.Title or "",
		Parent = button,
	})
	Theme.label({
		Name = "Subtitle",
		Position = UDim2.fromOffset(10, 29),
		Size = UDim2.new(1, -(20 + rightWidth), 0, 20),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = opts.Subtitle or "",
		Parent = button,
	})
	if opts.Right then
		Theme.label({
			Name = "Right",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 0),
			Size = UDim2.new(0, rightWidth, 1, 0),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			TextColor3 = opts.RightColor or Theme.Color.Gold,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = opts.Right,
			Parent = button,
		})
	end
	local function setSelected(selected: boolean)
		stroke.Transparency = if selected then 0 else 1
		button.BackgroundTransparency = if selected then 0.2 else 0.55
	end
	if opts.OnSelect then
		button.Activated:Connect(opts.OnSelect)
	end
	return button, setSelected
end

-- Buttons ----------------------------------------------------------------------------

-- Action button (56 px tall). :Set(enabled, text) changes the state; a disabled button shows why in its text.
-- opts: Parent, Position, AnchorPoint, Width, Text, OnClick
function Widgets.action(opts: { [string]: any })
	local button, stroke = Theme.button({
		Name = opts.Name or "Action",
		Position = opts.Position or UDim2.new(),
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		Size = UDim2.fromOffset(opts.Width or 160, Widgets.Touch),
		Text = opts.Text or "",
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Color.Emerald,
		Parent = opts.Parent,
	})
	local action = { Button = button, Enabled = true }
	function action.Set(_self, enabled: boolean, text: string?)
		action.Enabled = enabled
		button.Active = enabled
		button.AutoButtonColor = false
		button.TextColor3 = if enabled then (opts.Color or Theme.Color.Emerald) else Theme.Color.TextDim
		button.BackgroundTransparency = if enabled then 0.08 else 0.5
		stroke.Transparency = if enabled then Theme.Transparency.Line else 0.7
		if text then
			button.Text = text
		end
	end
	function action.SetVisible(_self, visible: boolean)
		button.Visible = visible
	end
	button.Activated:Connect(function()
		if action.Enabled and opts.OnClick then
			opts.OnClick()
		end
	end)
	action.Set(action, true, opts.Text)
	return action
end

-- Count stepper: [-] [n] [+] [Max], every part 56 px (168 px wide without Max, 228 with it).
-- opts: Parent, Position, NoMax, OnChanged(value)
function Widgets.stepper(opts: { [string]: any })
	local size = Widgets.Touch
	local holder = Theme.create("Frame", {
		Name = "Stepper",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(if opts.NoMax then size * 2 + 48 + 8 else size * 3 + 48 + 12, size),
		BackgroundTransparency = 1,
		Parent = opts.Parent,
	})
	local stepper = { Value = 1, Max = 1, Holder = holder }

	local minus = Theme.button({
		Name = "Minus",
		Size = UDim2.fromOffset(size, size),
		Text = "-",
		TextSize = Theme.TextSize.Large,
		Parent = holder,
	})
	local valueLabel = Theme.label({
		Name = "Value",
		Position = UDim2.fromOffset(size + 4, 0),
		Size = UDim2.fromOffset(48, size),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		Text = "1",
		Parent = holder,
	})
	local plus = Theme.button({
		Name = "Plus",
		Position = UDim2.fromOffset(size + 4 + 48 + 4, 0),
		Size = UDim2.fromOffset(size, size),
		Text = "+",
		TextSize = Theme.TextSize.Large,
		Parent = holder,
	})
	local max = Theme.button({
		Name = "Max",
		Position = UDim2.fromOffset(2 * size + 4 + 48 + 4 + 4, 0),
		Size = UDim2.fromOffset(size, size),
		Text = "Max",
		TextSize = Theme.TextSize.Caption,
		Visible = not opts.NoMax,
		Parent = holder,
	})

	function stepper.Set(_self, value: number, maxValue: number?)
		if maxValue then
			stepper.Max = math.max(1, maxValue)
		end
		stepper.Value = math.clamp(math.floor(value), 1, stepper.Max)
		valueLabel.Text = tostring(stepper.Value)
		if opts.OnChanged then
			opts.OnChanged(stepper.Value)
		end
	end
	-- Same as Set, without calling OnChanged (for refreshes driven by OnChanged itself).
	function stepper.SetQuiet(_self, value: number, maxValue: number?)
		if maxValue then
			stepper.Max = math.max(1, maxValue)
		end
		stepper.Value = math.clamp(math.floor(value), 1, stepper.Max)
		valueLabel.Text = tostring(stepper.Value)
	end
	function stepper.SetVisible(_self, visible: boolean)
		holder.Visible = visible
	end

	minus.Activated:Connect(function()
		stepper.Set(stepper, stepper.Value - 1)
	end)
	plus.Activated:Connect(function()
		stepper.Set(stepper, stepper.Value + 1)
	end)
	max.Activated:Connect(function()
		stepper.Set(stepper, stepper.Max)
	end)
	return stepper
end

-- Text line helper: label at the left, value at the right of the same row.
-- Returns the value label (and the name label).
function Widgets.pair(parent: Instance, y: number, name: string, width: number?): (TextLabel, TextLabel)
	local w = width or 300
	local nameLabel = Theme.label({
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.fromOffset(w, 24),
		Text = name,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
	local valueLabel = Theme.label({
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.fromOffset(w, 24),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = parent,
	})
	return valueLabel, nameLabel
end

-- Confirm dialog -------------------------------------------------------------------

-- Small modal dialog over a window frame. Calls onConfirm only if the player confirms.
function Widgets.confirm(window: any, titleText: string, bodyText: string, confirmText: string, onConfirm: () -> ())
	local frame: Frame = window.Frame
	local shade = Theme.create("TextButton", {
		Name = "ConfirmShade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Black,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		ZIndex = 30,
		Parent = frame,
	})
	local dialog = Theme.panel({
		Name = "Confirm",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 190),
		BackgroundTransparency = 0,
		ZIndex = 31,
		Parent = shade,
	})
	dialog.Active = true
	Theme.title({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -32, 0, 34),
		Text = titleText,
		TextSize = Theme.TextSize.Large,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 32,
		Parent = dialog,
	})
	Theme.label({
		Position = UDim2.fromOffset(16, 44),
		Size = UDim2.new(1, -32, 0, 66),
		Text = bodyText,
		TextSize = Theme.TextSize.Body,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 32,
		Parent = dialog,
	})
	local function dismiss()
		shade:Destroy()
		if Widgets.isGamepad() then
			GuiService.SelectedObject = window.CloseButton
		end
	end
	local cancel = Theme.button({
		Name = "Cancel",
		Position = UDim2.new(0, 16, 1, -(Widgets.Touch + 12)),
		Size = UDim2.new(0.5, -22, 0, Widgets.Touch),
		Text = "Cancel",
		TextColor3 = Theme.Color.Text,
		ZIndex = 32,
		Parent = dialog,
	})
	local ok = Theme.button({
		Name = "Confirm",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 1, -(Widgets.Touch + 12)),
		Size = UDim2.new(0.5, -22, 0, Widgets.Touch),
		Text = confirmText,
		TextColor3 = Theme.Color.Danger,
		ZIndex = 32,
		Parent = dialog,
	})
	cancel.Activated:Connect(dismiss)
	shade.Activated:Connect(dismiss)
	ok.Activated:Connect(function()
		dismiss()
		onConfirm()
	end)
	if Widgets.isGamepad() then
		GuiService.SelectedObject = cancel
	end
end

return Widgets
