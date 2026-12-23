-- Style C "Elegant Dark Fantasy": colors, fonts, sizes and small builders shared by every UI module.
-- Charcoal panels, sharp corners, thin gold lines, emerald accents. Serif (Garamond) only for titles.

local TweenService = game:GetService("TweenService")

local Theme = {}

Theme.Color = {
	Panel = Color3.fromRGB(18, 20, 24),
	PanelRaised = Color3.fromRGB(30, 33, 39),
	PanelDeep = Color3.fromRGB(10, 11, 14),
	Gold = Color3.fromRGB(201, 168, 92),
	GoldDim = Color3.fromRGB(122, 102, 58),
	Emerald = Color3.fromRGB(46, 204, 140),
	EmeraldDim = Color3.fromRGB(22, 104, 72),
	Text = Color3.fromRGB(236, 232, 222),
	TextDim = Color3.fromRGB(160, 158, 150),
	Health = Color3.fromRGB(176, 42, 52),
	Trail = Color3.fromRGB(236, 214, 200),
	Mana = Color3.fromRGB(62, 116, 204),
	Stamina = Color3.fromRGB(212, 150, 60),
	Danger = Color3.fromRGB(232, 72, 72),
	Track = Color3.fromRGB(6, 7, 9),
	Black = Color3.new(0, 0, 0),
}

Theme.Transparency = {
	Panel = 0.12,
	Track = 0.2,
	Line = 0.3,
}

-- Only fonts that certainly exist in Enum.Font.
Theme.Font = {
	Title = Enum.Font.Garamond,
	Text = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
}

-- The UI is laid out in design units and scaled by one UIScale (UIController, Theme.computeScale).
-- DesignSize is the smallest canvas: every menu panel (700 x 316) fits it, so the scale never makes the canvas
-- smaller than this. On phones the scale is exactly that fit (~0.9-1.1 on a landscape phone), so the phone canvas is
-- always about 720 x 330 and every touch size below is a fixed share of the screen. Touch sizes assume the lowest
-- phone scale ~0.92: 48 units -> 44 pt.
-- DesktopSize is the mouse/gamepad reference: a window of this size shows the UI at scale 1, smaller windows
-- shrink it, bigger ones grow it up to MaxScale (950 x 500 -> ~0.9, 1280 x 720 -> ~1.2, 1920 x 1080 -> 1.4).
Theme.DesignSize = Vector2.new(720, 330)
Theme.DesktopSize = Vector2.new(1060, 540)
Theme.MinScale = 0.6
Theme.MaxScale = 1.4

-- HUD layout shared by the HUD, the toasts, the quest tracker and the panel placement (design units).
-- Mouse/gamepad values; Theme.useTouchLayout() (UIController, before anything is built) swaps in the phone card.
Theme.Layout = {
	Margin = 8,
	CardW = 232, -- player card, top-left
	CardH = 84,
	MenuButton = 40, -- C/I/K/J buttons, mouse/gamepad (one column under the card)
	MenuButtonTouch = 48, -- touch: one row of four under the card (>= 44 pt at a phone's lowest scale)
	MenuGap = 6,
	SkillSlot = 46, -- mouse/gamepad skill bar and potion slot
}

-- Phone card: 184 x 60 of the 720 x 330 canvas (about 25% x 18% of the screen).
Theme.TouchLayout = {
	CardW = 184,
	CardH = 60,
}

function Theme.useTouchLayout()
	for key, value in Theme.TouchLayout do
		Theme.Layout[key] = value
	end
end

-- Card right / bottom edges, plus the gap the other HUD pieces keep from it.
function Theme.cardRight(): number
	return Theme.Layout.Margin + Theme.Layout.CardW
end

function Theme.cardBottom(): number
	return Theme.Layout.Margin + Theme.Layout.CardH
end

Theme.TextSize = {
	Tiny = 11,
	Small = 13,
	Caption = 16,
	Body = 17,
	Number = 20,
	Large = 26,
	Title = 28,
	Huge = 38,
}

-- One scale for the whole UI. viewport: the camera's viewport in pixels; area: the ScreenGui's safe area in pixels
-- (viewport minus the top bar and notches).
function Theme.computeScale(viewport: Vector2, area: Vector2, touch: boolean): number
	-- The panels' canvas must fit the safe area.
	local fit = math.min(area.X / Theme.DesignSize.X, area.Y / Theme.DesignSize.Y)
	local target = fit
	if not touch then
		target = math.min(fit, viewport.X / Theme.DesktopSize.X, viewport.Y / Theme.DesktopSize.Y)
	end
	return math.clamp(target, Theme.MinScale, Theme.MaxScale)
end

-- Canvas size in design units (the ScreenGui's size divided by its UIScale).
function Theme.canvasSize(gui: Instance): Vector2
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	local scale = if uiScale then math.max(uiScale.Scale, 0.01) else 1
	return (gui :: any).AbsoluteSize / scale
end

-- Where a centred menu panel of `size` (design units) goes so it does not cover the player card: centred if it
-- clears the card, else nudged down, else nudged right. Returns the position (AnchorPoint 0.5, 0.5) and whether
-- the card is still covered (small canvases such as phones; the HUD then hides the card while the panel is open).
function Theme.placeWindow(gui: Instance, size: Vector2): (UDim2, boolean)
	local canvas = Theme.canvasSize(gui)
	local gap = Theme.Layout.Margin
	local clearX = Theme.cardRight() + gap
	local clearY = Theme.cardBottom() + gap
	local left = (canvas.X - size.X) / 2
	local top = (canvas.Y - size.Y) / 2
	if left >= clearX or top >= clearY then
		return UDim2.fromScale(0.5, 0.5), false
	end
	local dy = math.ceil(clearY - top)
	if top + dy + size.Y <= canvas.Y - gap then
		return UDim2.new(0.5, 0, 0.5, dy), false
	end
	local dx = math.ceil(clearX - left)
	if left + dx + size.X <= canvas.X - gap then
		return UDim2.new(0.5, dx, 0.5, 0), false
	end
	return UDim2.fromScale(0.5, 0.5), true
end

Theme.Corner = UDim.new(0, 2)

-- Generic instance builder: props are applied first, Parent last.
function Theme.create(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for key, value in props do
			if key == "Parent" then
				parent = value
			else
				(inst :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function merge(defaults: { [string]: any }, props: { [string]: any }?): { [string]: any }
	local result = table.clone(defaults)
	if props then
		for key, value in props do
			result[key] = value
		end
	end
	return result
end

function Theme.tween(inst: Instance, time: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local info = TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local tween = TweenService:Create(inst, info, goal)
	tween:Play()
	return tween
end

function Theme.stroke(parent: Instance, color: Color3?, transparency: number?, thickness: number?): UIStroke
	return Theme.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or Theme.Color.Gold,
		Transparency = transparency or Theme.Transparency.Line,
		Thickness = thickness or 1,
		Parent = parent,
	})
end

-- Outline for text (readability over the 3D world).
function Theme.textStroke(label: Instance, transparency: number?, thickness: number?): UIStroke
	return Theme.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Color = Theme.Color.Black,
		Transparency = transparency or 0.35,
		Thickness = thickness or 1,
		Parent = label,
	})
end

function Theme.corner(parent: Instance, radius: UDim?): UICorner
	return Theme.create("UICorner", { CornerRadius = radius or Theme.Corner, Parent = parent })
end

function Theme.round(parent: Instance): UICorner
	return Theme.create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = parent })
end

function Theme.padding(parent: Instance, left: number, right: number?, top: number?, bottom: number?): UIPadding
	return Theme.create("UIPadding", {
		PaddingLeft = UDim.new(0, left),
		PaddingRight = UDim.new(0, right or left),
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or top or 0),
		Parent = parent,
	})
end

-- Charcoal panel with a thin gold border.
function Theme.panel(props: { [string]: any }?): Frame
	local frame = Theme.create("Frame", merge({
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		BorderSizePixel = 0,
	}, props))
	Theme.corner(frame)
	Theme.stroke(frame)
	return frame
end

-- Thin gold line (1 px high unless Size says otherwise).
function Theme.line(props: { [string]: any }?): Frame
	return Theme.create("Frame", merge({
		BackgroundColor3 = Theme.Color.Gold,
		BackgroundTransparency = Theme.Transparency.Line,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
	}, props))
end

function Theme.label(props: { [string]: any }?): TextLabel
	return Theme.create("TextLabel", merge({
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Theme.Font.Text,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Text,
		Text = "",
		TextWrapped = false,
	}, props))
end

function Theme.title(props: { [string]: any }?): TextLabel
	return Theme.label(merge({
		Font = Theme.Font.Title,
		TextSize = Theme.TextSize.Title,
		TextColor3 = Theme.Color.Gold,
	}, props))
end

-- Press feedback shared by every button: gold border turns emerald on hover/press.
function Theme.bindFeedback(button: GuiButton, stroke: UIStroke, baseColor: Color3?)
	local base = baseColor or Theme.Color.Gold
	local pressed = false
	local hovered = false
	local function refresh()
		if (button :: any).Active == false then
			stroke.Color = Theme.Color.GoldDim
		elseif pressed then
			stroke.Color = Theme.Color.Emerald
			stroke.Transparency = 0
		elseif hovered then
			stroke.Color = Theme.Color.Emerald
			stroke.Transparency = 0.2
		else
			stroke.Color = base
			stroke.Transparency = Theme.Transparency.Line
		end
	end
	button.MouseEnter:Connect(function()
		hovered = true
		refresh()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		pressed = false
		refresh()
	end)
	button.MouseButton1Down:Connect(function()
		pressed = true
		refresh()
	end)
	button.MouseButton1Up:Connect(function()
		pressed = false
		refresh()
	end)
	button:GetPropertyChangedSignal("Active"):Connect(refresh)
	refresh()
end

-- Text button with a charcoal fill and a gold border. Returns the button and its border stroke.
-- UI click (juice pack): SoundController is required on the first click, so Theme stays free of load order.
local soundController: any = nil
local function playClick()
	if not soundController then
		local controllers = script.Parent.Parent:FindFirstChild("Controllers")
		local module = controllers and controllers:FindFirstChild("SoundController")
		if not module then
			return
		end
		soundController = require(module) :: any
	end
	soundController:Play("Click")
end

function Theme.button(props: { [string]: any }?): (TextButton, UIStroke)
	local button = Theme.create("TextButton", merge({
		BackgroundColor3 = Theme.Color.PanelRaised,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Gold,
		Text = "",
	}, props))
	Theme.corner(button)
	local stroke = Theme.stroke(button)
	Theme.bindFeedback(button, stroke)
	button.Activated:Connect(function()
		if button.Active then
			playClick()
		end
	end)
	return button, stroke
end

-- Thousands separators: 12345 -> "12,345".
function Theme.formatNumber(n: number): string
	local rounded = math.floor(n + 0.5)
	local negative = rounded < 0
	local digits = tostring(math.abs(rounded))
	local parts = {}
	local first = #digits % 3
	if first > 0 then
		table.insert(parts, digits:sub(1, first))
	end
	for i = first + 1, #digits, 3 do
		table.insert(parts, digits:sub(i, i + 2))
	end
	local text = table.concat(parts, ",")
	return if negative then "-" .. text else text
end

-- Resource bar: track, optional damage trail, fill and a "current / max" number.
-- opts: Parent, Name, Size, Position, AnchorPoint, LayoutOrder, Color, Trail, ShowText, TextSize (size the number
-- to the bar: about the bar's height minus 2)
function Theme.bar(opts: { [string]: any })
	local frame = Theme.create("Frame", {
		Name = opts.Name or "Bar",
		Size = opts.Size,
		Position = opts.Position or UDim2.new(),
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundColor3 = Theme.Color.Track,
		BackgroundTransparency = Theme.Transparency.Track,
		BorderSizePixel = 0,
		Parent = opts.Parent,
	})
	Theme.stroke(frame, Theme.Color.GoldDim, 0.35, 1)

	local trail = nil
	if opts.Trail then
		trail = Theme.create("Frame", {
			Name = "Trail",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Color.Trail,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Parent = frame,
		})
	end

	local fill = Theme.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = opts.Color or Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = frame,
	})
	-- Subtle vertical sheen so the fill does not look flat.
	Theme.create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 165, 165)),
		Parent = fill,
	})

	local label = nil
	if opts.ShowText ~= false then
		label = Theme.label({
			Name = "Value",
			Size = UDim2.new(1, -10, 1, 0),
			Position = UDim2.fromOffset(5, 0),
			Font = Theme.Font.Bold,
			TextSize = opts.TextSize or Theme.TextSize.Number,
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 3,
			Parent = frame,
		})
		Theme.textStroke(label, 0.2, 1)
	end

	local bar = {
		Frame = frame,
		Fill = fill,
		Trail = trail,
		Label = label,
		Ratio = 1,
		_trailToken = 0,
	}

	function bar.Set(_self, current: number?, max: number?, instant: boolean?)
		local ratio = 0
		if current and max and max > 0 then
			ratio = math.clamp(current / max, 0, 1)
		end
		local previous = bar.Ratio
		bar.Ratio = ratio
		local goal = { Size = UDim2.fromScale(ratio, 1) }
		if instant then
			fill.Size = goal.Size
		else
			Theme.tween(fill, 0.12, goal)
		end
		if trail then
			bar._trailToken += 1
			local token = bar._trailToken
			if instant or ratio >= previous then
				trail.Size = goal.Size
			else
				task.delay(0.35, function()
					if bar._trailToken == token then
						Theme.tween(trail, 0.3, goal)
					end
				end)
			end
		end
		if label then
			if current and max then
				local shown = if current > 0 then math.max(1, math.floor(current + 0.5)) else 0
				label.Text = string.format("%d / %d", shown, math.floor(max + 0.5))
			else
				label.Text = ""
			end
		end
	end

	return bar
end

return Theme
