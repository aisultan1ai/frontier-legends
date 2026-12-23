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

	-- Centred, but clear of the player card when the canvas has room (Theme.placeWindow).
	local function target(): UDim2
		local position = Theme.placeWindow(gui, Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset))
		return position
	end
	local function relayout()
		if window.IsOpen then
			frame.Position = target()
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	if uiScale then
		uiScale:GetPropertyChangedSignal("Scale"):Connect(relayout)
	end

	function window.Open(self, firstSelection: GuiObject?)
		if not self.IsOpen then
			self.IsOpen = true
			backdrop.Visible = true
			frame.Visible = true
			local goal = target()
			frame.Position = goal + UDim2.fromOffset(0, 14)
			Theme.tween(frame, 0.16, { Position = goal })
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

-- Slice 8 helpers (trade slots, guild colours, social settings) ---------------------------------

-- Item slot in the inventory cell style: a square button with the item's initials in its rarity colour, a count
-- (stacks) or a corner tag (e.g. "+3") and an optional flash. Empty slots are a dim frame.
-- opts: Parent, Position?, LayoutOrder?, Size? (56), OnClick?
-- slot:Set(content?) with content { Text, Color?, Count?, Corner?, Dim? } (nil = empty); slot:Flash() for a short
-- gold pulse ("changed"); slot:SetSelected(bool).
function Widgets.slot(opts: { [string]: any })
	local size = opts.Size or Widgets.Touch
	local button = Theme.create("TextButton", {
		Name = opts.Name or "Slot",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Parent = opts.Parent,
	})
	local stroke = Theme.stroke(button, Theme.Color.GoldDim, 0.6, 1)
	local text = Theme.label({
		Name = "Initials",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		Parent = button,
	})
	local count = Theme.label({
		Name = "Count",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -3, 1, 0),
		Size = UDim2.fromOffset(size - 6, 20),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 2,
		Parent = button,
	})
	Theme.textStroke(count, 0.2, 1)
	local corner = Theme.label({
		Name = "Corner",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 1),
		Size = UDim2.fromOffset(size - 6, 18),
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 2,
		Parent = button,
	})
	local flash = Theme.create("Frame", {
		Name = "Flash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Gold,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = button,
	})
	local slot = { Button = button, Selected = false, Color = Theme.Color.GoldDim, Empty = true }
	local function restyle()
		if slot.Selected then
			stroke.Color = Theme.Color.Emerald
			stroke.Transparency = 0
			stroke.Thickness = 2
		else
			stroke.Color = slot.Color
			stroke.Transparency = if slot.Empty then 0.6 else 0.35
			stroke.Thickness = 1
		end
	end
	function slot.Set(_self, content: { [string]: any }?)
		slot.Empty = content == nil
		if content then
			slot.Color = content.Color or Theme.Color.Text
			text.Text = content.Text or ""
			text.TextColor3 = slot.Color
			count.Text = if typeof(content.Count) == "number" and content.Count > 1
				then (if content.Count > 999 then "999+" else tostring(content.Count))
				else ""
			corner.Text = content.Corner or ""
			text.TextTransparency = if content.Dim then 0.6 else 0
			button.BackgroundColor3 = Theme.Color.PanelDeep
		else
			slot.Color = Theme.Color.GoldDim
			text.Text = ""
			count.Text = ""
			corner.Text = ""
		end
		restyle()
	end
	function slot.SetSelected(_self, selected: boolean)
		slot.Selected = selected
		button.BackgroundColor3 = if selected then Theme.Color.PanelRaised else Theme.Color.PanelDeep
		restyle()
	end
	function slot.Flash(_self)
		flash.BackgroundTransparency = 0.45
		Theme.tween(flash, 0.9, { BackgroundTransparency = 1 })
	end
	button.Activated:Connect(function()
		if opts.OnClick then
			opts.OnClick()
		end
	end)
	slot.Set(slot, nil)
	return slot
end

-- A grid of `Columns x Rows` slots (Widgets.slot) with `Gap` between them. Returns { Holder, Slots = { slot } }.
-- opts: Parent, Position?, Columns, Rows, Size? (56), Gap? (6), OnClick?(index)
function Widgets.slotGrid(opts: { [string]: any })
	local size = opts.Size or Widgets.Touch
	local gap = opts.Gap or 6
	local columns, rows = opts.Columns or 4, opts.Rows or 2
	local holder = Theme.create("Frame", {
		Name = opts.Name or "SlotGrid",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(columns * size + (columns - 1) * gap, rows * size + (rows - 1) * gap),
		BackgroundTransparency = 1,
		Parent = opts.Parent,
	})
	local grid = { Holder = holder, Slots = {} }
	for index = 1, columns * rows do
		local column = (index - 1) % columns
		local row = (index - 1) // columns
		grid.Slots[index] = Widgets.slot({
			Name = "Slot" .. index,
			Parent = holder,
			Size = size,
			Position = UDim2.fromOffset(column * (size + gap), row * (size + gap)),
			OnClick = if opts.OnClick
				then function()
					opts.OnClick(index)
				end
				else nil,
		})
	end
	return grid
end

-- Colour picker: a grid of round swatches; the selected one gets a gold ring. Every swatch is a 40 px circle in a
-- 44 px tap cell (one row of 6 is 274 px wide with the default gap).
-- opts: Parent, Position?, Colors = { Color3 }, Names? = { string } (tooltips via the swatch's Name), Columns? (6),
-- Size? (44), Gap? (2), Selected? (index), OnSelect?(index)
-- swatches:Set(index) selects without calling OnSelect; swatches:SetDisabled(index?) greys out one swatch (for
-- example the colour already picked as the other one); nil clears it.
function Widgets.swatches(opts: { [string]: any })
	local size = opts.Size or 44
	local gap = opts.Gap or 2
	local colors = opts.Colors or {}
	local columns = opts.Columns or 6
	local rows = math.max(1, math.ceil(#colors / columns))
	local holder = Theme.create("Frame", {
		Name = opts.Name or "Swatches",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(columns * size + (columns - 1) * gap, rows * size + (rows - 1) * gap),
		BackgroundTransparency = 1,
		Parent = opts.Parent,
	})
	local picker = { Holder = holder, Selected = opts.Selected, Disabled = nil :: number? }
	local rings = {}
	local dots = {}
	local function restyle()
		for index, ring in rings do
			ring.Transparency = if index == picker.Selected then 0 else 1
			dots[index].BackgroundTransparency = if index == picker.Disabled then 0.75 else 0
		end
	end
	for index, color in colors do
		local column = (index - 1) % columns
		local row = (index - 1) // columns
		local cell = Theme.create("TextButton", {
			Name = if opts.Names and opts.Names[index] then tostring(opts.Names[index]) else "Swatch" .. index,
			Position = UDim2.fromOffset(column * (size + gap), row * (size + gap)),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			Parent = holder,
		})
		local dot = Theme.create("Frame", {
			Name = "Dot",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(size - 10, size - 10),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = cell,
		})
		Theme.round(dot)
		rings[index] = Theme.stroke(dot, Theme.Color.Gold, 1, 2.5)
		dots[index] = dot
		cell.Activated:Connect(function()
			if index == picker.Disabled then
				return
			end
			picker.Selected = index
			restyle()
			if opts.OnSelect then
				opts.OnSelect(index)
			end
		end)
	end
	function picker.Set(_self, index: number?)
		picker.Selected = index
		restyle()
	end
	function picker.SetDisabled(_self, index: number?)
		picker.Disabled = index
		restyle()
	end
	restyle()
	return picker
end

-- On/off row: the text at the left, a pill switch at the right; the whole row is the tap target (56 px tall).
-- opts: Parent, Position?, Width? (300), Text, Value? (false), OnChanged?(value)
-- toggle:Set(value) changes it without calling OnChanged; toggle:SetEnabled(bool) greys it out.
function Widgets.toggle(opts: { [string]: any })
	local width = opts.Width or 300
	local row = Theme.create("TextButton", {
		Name = opts.Name or "Toggle",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(width, Widgets.Touch),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Parent = opts.Parent,
	})
	local label = Theme.label({
		Name = "Text",
		Size = UDim2.new(1, -70, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = opts.Text or "",
		Parent = row,
	})
	local track = Theme.create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(52, 28),
		BorderSizePixel = 0,
		Parent = row,
	})
	Theme.round(track)
	local trackStroke = Theme.stroke(track, Theme.Color.GoldDim, 0.4, 1)
	local knob = Theme.create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Theme.Color.Text,
		BorderSizePixel = 0,
		Parent = track,
	})
	Theme.round(knob)
	local toggle = { Button = row, Value = opts.Value == true, Enabled = true }
	local function restyle(animate: boolean)
		track.BackgroundColor3 = if toggle.Value then Theme.Color.Emerald else Theme.Color.PanelDeep
		trackStroke.Transparency = if toggle.Value then 1 else 0.4
		local goal = UDim2.new(0, if toggle.Value then 27 else 3, 0.5, 0)
		if animate then
			Theme.tween(knob, 0.12, { Position = goal })
		else
			knob.Position = goal
		end
		label.TextColor3 = if toggle.Enabled then Theme.Color.Text else Theme.Color.TextDim
		knob.BackgroundTransparency = if toggle.Enabled then 0 else 0.5
	end
	function toggle.Set(_self, value: boolean)
		toggle.Value = value == true
		restyle(false)
	end
	function toggle.SetEnabled(_self, enabled: boolean)
		toggle.Enabled = enabled
		row.Active = enabled
		restyle(false)
	end
	row.Activated:Connect(function()
		if not toggle.Enabled then
			return
		end
		toggle.Value = not toggle.Value
		restyle(true)
		if opts.OnChanged then
			opts.OnChanged(toggle.Value)
		end
	end)
	restyle(false)
	return toggle
end

-- Horizontal slider 0..1 (volume): name on the left, a track with a gold fill and a knob, the percent on the right.
-- Drag or tap anywhere on the 56 px row; on a gamepad, select it and use the D-pad / stick left and right (10 %).
-- opts: Parent, Position, Width (default 400), Text, Value (0..1), OnChanged(value) (called while dragging)
function Widgets.slider(opts: { [string]: any })
	local width = opts.Width or 400
	local labelWidth = 130
	local valueWidth = 52
	local row = Theme.create("Frame", {
		Name = opts.Name or "Slider",
		Position = opts.Position or UDim2.new(),
		Size = UDim2.fromOffset(width, Widgets.Touch),
		BackgroundTransparency = 1,
		Parent = opts.Parent,
	})
	Theme.label({
		Name = "Text",
		Size = UDim2.new(0, labelWidth, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = opts.Text or "",
		Parent = row,
	})
	local valueLabel = Theme.label({
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, valueWidth, 1, 0),
		Font = Theme.Font.Bold,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
	-- The hit area: the whole strip between the name and the percent, full row height.
	local hit = Theme.create("TextButton", {
		Name = "Hit",
		Position = UDim2.fromOffset(labelWidth, 0),
		Size = UDim2.new(1, -(labelWidth + valueWidth + 12), 1, 0),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Parent = row,
	})
	local track = Theme.create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 11, 0.5, 0),
		Size = UDim2.new(1, -22, 0, 8),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		Parent = hit,
	})
	Theme.round(track)
	local trackStroke = Theme.stroke(track, Theme.Color.GoldDim, 0.4, 1)
	local fill = Theme.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = track,
	})
	Theme.round(fill)
	local knob = Theme.create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Theme.Color.Text,
		BorderSizePixel = 0,
		Parent = track,
	})
	Theme.round(knob)
	local knobStroke = Theme.stroke(knob, Theme.Color.Gold, 0, 2)

	local slider = { Value = 0, Row = row, Button = hit }
	local function show()
		fill.Size = UDim2.fromScale(slider.Value, 1)
		knob.Position = UDim2.fromScale(slider.Value, 0.5)
		valueLabel.Text = tostring(math.floor(slider.Value * 100 + 0.5)) .. "%"
	end
	local function set(value: number, notify: boolean)
		local clamped = math.clamp(value, 0, 1)
		if clamped == slider.Value then
			return
		end
		slider.Value = clamped
		show()
		if notify and opts.OnChanged then
			opts.OnChanged(clamped)
		end
	end
	function slider.Set(_self, value: number)
		set(value, false)
	end
	local function fromX(x: number)
		local left = track.AbsolutePosition.X
		local span = math.max(1, track.AbsoluteSize.X)
		set((x - left) / span, true)
	end

	local dragging: InputObject? = nil
	hit.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			dragging = input
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		local kind = input.UserInputType
		if
			(kind == Enum.UserInputType.MouseMovement and dragging.UserInputType == Enum.UserInputType.MouseButton1)
			or (kind == Enum.UserInputType.Touch and input == dragging)
		then
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1) then
			dragging = nil
		end
	end)
	-- Gamepad: while the slider is selected, left/right step it by 10 %.
	UserInputService.InputBegan:Connect(function(input)
		if GuiService.SelectedObject ~= hit then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.DPadLeft or key == Enum.KeyCode.Left then
			set(math.floor(slider.Value * 10 + 0.5) / 10 - 0.1, true)
		elseif key == Enum.KeyCode.DPadRight or key == Enum.KeyCode.Right then
			set(math.floor(slider.Value * 10 + 0.5) / 10 + 0.1, true)
		end
	end)
	hit.SelectionGained:Connect(function()
		trackStroke.Color = Theme.Color.Emerald
		knobStroke.Color = Theme.Color.Emerald
	end)
	hit.SelectionLost:Connect(function()
		trackStroke.Color = Theme.Color.GoldDim
		knobStroke.Color = Theme.Color.Gold
	end)

	slider.Value = math.clamp(if typeof(opts.Value) == "number" then opts.Value else 0, 0, 1)
	show()
	return slider
end

return Widgets
