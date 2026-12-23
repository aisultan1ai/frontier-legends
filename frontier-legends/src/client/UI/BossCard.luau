-- Boss name card and one-line boss calls (Plan 1.0, boss feel), upper centre like the other banners.
--   BossCard:Show(title, subtitle, seconds)  the intro card: gold serif name between two lines that draw outwards.
--   BossCard:Line(text, color?)              a single line for a boss moment without its own banner (enrage).
--   BossCard:BusyFor() -> seconds            the world boss and dungeon banners wait this long, so they never overlap.
-- Takes no input: it never blocks a click, a tap or the camera.

local Theme = require(script.Parent:WaitForChild("Theme"))

local FADE_IN, FADE_OUT = 0.35, 0.5
local LINE_TIME = 3

local BossCard = {}
BossCard.__index = BossCard

function BossCard.new(gui: Instance, opts: { [string]: any }?)
	local self = setmetatable({}, BossCard)
	local touch = opts ~= nil and opts.Touch == true
	self._token = 0
	self._until = 0

	local card = Theme.create("Frame", {
		Name = "BossCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if touch then 0.4 else 0.3),
		Size = UDim2.fromOffset(if touch then 400 else 520, if touch then 78 else 96),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 16,
		Parent = gui,
	})
	self.Card = card
	-- A dark band that fades out to both sides: readable over snow and sky without a box.
	self.Shade = Theme.create("Frame", {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 16,
		Parent = card,
	})
	Theme.create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0),
			NumberSequenceKeypoint.new(0.7, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = self.Shade,
	})
	self.Lines = {}
	for index, y in { 0, 1 } do
		self.Lines[index] = Theme.create("Frame", {
			Name = "Line" .. index,
			AnchorPoint = Vector2.new(0.5, y),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.new(0, 0, 0, 1),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 17,
			Parent = card,
		})
	end
	self.Title = Theme.title({
		Name = "Title",
		Position = UDim2.fromScale(0, 0.1),
		Size = UDim2.fromScale(1, 0.52),
		TextSize = if touch then 36 else 46,
		TextTransparency = 1,
		ZIndex = 17,
		Parent = card,
	})
	self.TitleStroke = Theme.textStroke(self.Title, 1, 2)
	self.Subtitle = Theme.label({
		Name = "Subtitle",
		Position = UDim2.fromScale(0, 0.62),
		Size = UDim2.fromScale(1, 0.28),
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Text,
		TextTransparency = 1,
		ZIndex = 17,
		Parent = card,
	})
	return self
end

function BossCard:BusyFor(): number
	return math.max(0, self._until - os.clock())
end

function BossCard:_play(title: string, subtitle: string?, seconds: number, color: Color3, lines: boolean)
	self._token += 1
	local token = self._token
	self._until = os.clock() + seconds
	self.Title.Text = title
	self.Title.TextColor3 = color
	self.Subtitle.Text = subtitle or ""
	self.Card.Visible = true
	for _, line in self.Lines do
		line.Size = UDim2.new(0, 0, 0, 1)
		line.BackgroundTransparency = if lines then 0 else 1
		Theme.tween(line, 0.6, { Size = UDim2.new(0.8, 0, 0, 1) }, Enum.EasingStyle.Quart)
	end
	Theme.tween(self.Shade, FADE_IN, { BackgroundTransparency = 0.35 })
	Theme.tween(self.Title, FADE_IN, { TextTransparency = 0 })
	Theme.tween(self.TitleStroke, FADE_IN, { Transparency = 0.3 })
	task.delay(0.2, function()
		if self._token == token then
			Theme.tween(self.Subtitle, FADE_IN, { TextTransparency = 0 })
		end
	end)
	task.delay(math.max(0.8, seconds - FADE_OUT), function()
		if self._token ~= token then
			return
		end
		Theme.tween(self.Shade, FADE_OUT, { BackgroundTransparency = 1 })
		Theme.tween(self.Title, FADE_OUT, { TextTransparency = 1 })
		Theme.tween(self.TitleStroke, FADE_OUT, { Transparency = 1 })
		Theme.tween(self.Subtitle, FADE_OUT, { TextTransparency = 1 })
		for _, line in self.Lines do
			Theme.tween(line, FADE_OUT, { BackgroundTransparency = 1 })
		end
		task.delay(FADE_OUT, function()
			if self._token == token then
				self.Card.Visible = false
			end
		end)
	end)
end

function BossCard:Show(title: string, subtitle: string?, seconds: number)
	self:_play(title, subtitle, seconds, Theme.Color.Gold, true)
end

function BossCard:Line(text: string, color: Color3?)
	local wait = self:BusyFor()
	if wait > 0 then
		task.delay(wait, function()
			self:Line(text, color)
		end)
		return
	end
	self:_play(text, nil, LINE_TIME, color or Theme.Color.Gold, false)
end

return BossCard
