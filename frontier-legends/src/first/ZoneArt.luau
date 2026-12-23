-- Full-screen zone art for loading screens (Slice 9, zones behind portals; C). Lives in ReplicatedFirst, so it works
-- before ReplicatedStorage has replicated: no Theme, no Shared. Used by:
--   * ArrivalScreen (LocalScript next to this module, both directly in ReplicatedFirst): the arrival screen;
--   * PortalPanel (session I, finds ReplicatedFirst.ZoneArt): the teleport GUI shown while leaving, also handed to
--     TeleportService:SetTeleportGui, so departure and arrival look the same.
-- API:
--   ZoneArt.build(parent, placeKey?, opts?) -> (frame, api)
--     frame: a full-size Frame drawn into `parent` (a ScreenGui with IgnoreGuiInset, or any frame).
--     api.SetStatus(text)  - the small status line ("Loading Whispering Forest...").
--     api.SetTip(text?)    - replaces the tip (nil = a random one).
--     opts: { Tip = string?, Status = string? }
--   ZoneArt.info(placeKey) -> { Name, Subtitle, Color }
-- Art: drawn from plain Frames (ZIndex 1-70; the text overlay 80-91) (sky gradient, sun, layered silhouettes in each zone's palette); stylized heroic
-- fantasy, no crosses anywhere (diamonds and rounded shapes only). Image ids can replace it later per zone
-- (ZONES[key].Image).

local ZoneArt = {}

local FONT_TITLE = Enum.Font.Garamond
local FONT_TEXT = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamBold
local GOLD = Color3.fromRGB(201, 168, 92)
local TEXT = Color3.fromRGB(236, 232, 222)
local DARK = Color3.fromRGB(10, 11, 14)

-- Per Places key: name, subtitle, palette (sky top / horizon / far / mid / near), accent and the scene kind.
local ZONES = {
	Greenhaven = {
		Name = "Greenhaven",
		Subtitle = "The town at the heart of the frontier",
		Sky = { Color3.fromRGB(64, 92, 150), Color3.fromRGB(246, 198, 130) },
		Far = Color3.fromRGB(122, 132, 160),
		Mid = Color3.fromRGB(86, 118, 86),
		Near = Color3.fromRGB(40, 52, 44),
		Stone = Color3.fromRGB(122, 104, 88),
		Accent = Color3.fromRGB(232, 196, 110),
		Scene = "Town",
	},
	MeadowFields = {
		Name = "Meadow Fields",
		Subtitle = "Lv 1-5  -  beyond the North gate",
		Sky = { Color3.fromRGB(92, 150, 210), Color3.fromRGB(255, 226, 150) },
		Far = Color3.fromRGB(150, 186, 140),
		Mid = Color3.fromRGB(104, 160, 84),
		Near = Color3.fromRGB(58, 108, 52),
		Accent = Color3.fromRGB(240, 200, 90),
		Scene = "Meadow",
	},
	WhisperingForest = {
		Name = "Whispering Forest",
		Subtitle = "Lv 4-10 \u{B7} deep 16-20  -  beyond the East gate",
		Sky = { Color3.fromRGB(34, 64, 70), Color3.fromRGB(150, 210, 170) },
		Far = Color3.fromRGB(58, 104, 92),
		Mid = Color3.fromRGB(32, 76, 60),
		Near = Color3.fromRGB(14, 36, 30),
		Accent = Color3.fromRGB(70, 200, 130),
		Scene = "Forest",
	},
	IronHills = {
		Name = "Iron Hills",
		Subtitle = "Lv 7-13  -  beyond the West gate",
		Sky = { Color3.fromRGB(70, 96, 140), Color3.fromRGB(214, 226, 240) },
		Far = Color3.fromRGB(132, 150, 178),
		Mid = Color3.fromRGB(84, 96, 118),
		Near = Color3.fromRGB(44, 48, 60),
		Accent = Color3.fromRGB(150, 200, 240),
		Scene = "Hills",
	},
	AncientRuins = {
		Name = "Ancient Ruins",
		Subtitle = "Lv 12-16  -  dungeon beyond the South gate",
		Sky = { Color3.fromRGB(32, 22, 56), Color3.fromRGB(178, 120, 214) }, -- violet dusk (zone colour: violet)
		Far = Color3.fromRGB(96, 74, 122),
		Mid = Color3.fromRGB(62, 48, 84),
		Near = Color3.fromRGB(28, 22, 40),
		Accent = Color3.fromRGB(150, 100, 220),
		Scene = "Ruins",
	},
}
local DEFAULT = {
	Name = "Frontier: Legends",
	Subtitle = "",
	Sky = { Color3.fromRGB(40, 50, 80), Color3.fromRGB(220, 170, 110) },
	Far = Color3.fromRGB(100, 110, 140),
	Mid = Color3.fromRGB(64, 84, 78),
	Near = Color3.fromRGB(28, 36, 34),
	Accent = GOLD,
	Scene = "Meadow",
}

local TIPS = {
	"A perfect dodge right before a hit refunds stamina.",
	"Hold Block as the blow lands to parry: the attacker is stunned.",
	"Waystones you have touched take you anywhere, even to other lands.",
	"Your weapon mastery unlocks new skills. Keep fighting with it.",
	"Crits from behind hit harder. Circle your foes.",
	"Monsters with glowing runes are veterans: tougher, richer loot.",
	"Party up at a gate and the whole party travels together.",
	"Skin beasts and gather ore for the forge in Greenhaven.",
	"Daily quests on the town board reset every day.",
	"The Forest Guardian wakes on a schedule. Watch for the call.",
}

function ZoneArt.info(key: string?)
	local zone = if key then ZONES[key] else nil
	zone = zone or DEFAULT
	return { Name = zone.Name, Subtitle = zone.Subtitle, Color = zone.Accent }
end

local function new(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	inst.Parent = props.Parent
	return inst
end

local function round(parent: Instance)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = parent })
end

-- A shape anchored at its centre, in scale units of the art frame. Width is a share of the HEIGHT so shapes keep
-- their proportions on any aspect ratio (UIAspectRatioConstraint).
local function shape(parent: Instance, x: number, y: number, h: number, aspect: number, color: Color3, props: { [string]: any }?)
	local frame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(1, h),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = parent,
	})
	frame.Size = UDim2.fromScale(h * aspect, h)
	if props then
		for key, value in props do
			(frame :: any)[key] = value
		end
	end
	return frame
end

local function ground(parent: Instance, top: number, color: Color3, z: number)
	return new("Frame", {
		Name = "Ground",
		Position = UDim2.fromScale(0, top),
		Size = UDim2.fromScale(1, 1 - top + 0.01),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	})
end

-- A bar sized in plain scale units (width follows the screen width), for things that must span other shapes.
local function bar(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, z: number)
	return new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	})
end

local function clouds(art: Instance, rng: Random, count: number)
	for _ = 1, count do
		local x, y = rng:NextNumber(0.05, 0.95), rng:NextNumber(0.1, 0.3)
		for part = -1, 1 do
			local puff = shape(art, x + part * 0.035, y + math.abs(part) * 0.012, rng:NextNumber(0.05, 0.07), 1.8,
				Color3.new(1, 1, 1), { ZIndex = 5, BackgroundTransparency = 0.55 })
			round(puff)
		end
	end
end

-- Scenes ----------------------------------------------------------------------------------------------------------
-- Depth layers by ZIndex (siblings): sky 1-5, far 20s, mid 30s-40s, near 40s-50s, particles 60. A layer's ground has
-- a higher ZIndex than its shapes, so it hides their lower halves (round hills, the bottom tier of a pine).

local function sceneMeadow(art: Frame, zone: any)
	clouds(art, Random.new(2), 3)
	for i = 0, 5 do
		round(shape(art, i * 0.22 - 0.05, 0.66, 0.5, 2.6, zone.Far, { ZIndex = 20 }))
	end
	ground(art, 0.66, zone.Far, 21)
	for i = 0, 4 do
		round(shape(art, i * 0.27 + 0.05, 0.78, 0.42, 3.2, zone.Mid, { ZIndex = 30 }))
	end
	ground(art, 0.78, zone.Mid, 31)
	for i = 0, 3 do
		round(shape(art, i * 0.36 - 0.02, 0.95, 0.36, 3.4, zone.Near, { ZIndex = 40 }))
	end
	ground(art, 0.93, zone.Near, 41)
	local rng = Random.new(5)
	for _ = 1, 26 do
		local color = if rng:NextNumber() < 0.5 then Color3.fromRGB(255, 236, 150) else Color3.fromRGB(255, 255, 240)
		round(shape(art, rng:NextNumber(0.02, 0.98), rng:NextNumber(0.82, 0.97), 0.012, 1, color, { ZIndex = 50 }))
	end
end

-- A stylized pine: three 45-degree squares, smaller going up. Each lower tier is drawn above the one over it, so
-- only the upper tiers' side points and notches show; the layer's ground (z + 5) hides the lowest tier's bottom.
local function pine(art: Instance, x: number, base: number, h: number, color: Color3, z: number)
	for tier = 2, 0, -1 do
		local size = h * (0.42 - tier * 0.09)
		shape(art, x, base - h * tier * 0.19, size, 1, color, { ZIndex = z + 3 - tier, Rotation = 45 })
	end
end

local function sceneForest(art: Frame, zone: any)
	local rng = Random.new(11)
	for i = 0, 16 do
		pine(art, i * 0.065 + rng:NextNumber(-0.02, 0.02), 0.72, rng:NextNumber(0.32, 0.44), zone.Far, 20)
	end
	ground(art, 0.72, zone.Far, 25)
	for i = 0, 10 do
		pine(art, i * 0.1 + rng:NextNumber(-0.03, 0.03), 0.82, rng:NextNumber(0.42, 0.56), zone.Mid, 30)
	end
	ground(art, 0.82, zone.Mid, 35)
	for _, x in { -0.02, 0.1, 0.88, 0.99 } do
		pine(art, x, 0.95, 0.9, zone.Near, 40)
	end
	ground(art, 0.95, zone.Near, 45)
	-- Floating spirit motes.
	for _ = 1, 18 do
		local mote = shape(art, rng:NextNumber(0.1, 0.9), rng:NextNumber(0.35, 0.85), rng:NextNumber(0.006, 0.014), 1,
			Color3.fromRGB(190, 255, 210), { ZIndex = 60, BackgroundTransparency = 0.2 })
		round(mote)
	end
end

local function sceneHills(art: Frame, zone: any)
	local snow = Color3.fromRGB(240, 246, 252)
	-- Far peaks with snow caps: a snow square sharing the peak's top corner; a rock-coloured block over its lower half
	-- (exactly as wide as the peak there, so it stays inside the silhouette) leaves a triangle, and three small snow
	-- squares on the cut give it a dripping edge.
	for i, peak in { { 0.12, 0.62, 0.62 }, { 0.38, 0.58, 0.78 }, { 0.66, 0.6, 0.7 }, { 0.9, 0.63, 0.58 } } do
		local x, y, h = peak[1], peak[2], peak[3]
		local z = 20 + i * 4
		shape(art, x, y, h, 1, zone.Far, { ZIndex = z, Rotation = 45 })
		local cap = h * 0.36
		local capY = y - h * 0.7071 + cap * 0.7071
		shape(art, x, capY, cap, 1, snow, { ZIndex = z + 1, Rotation = 45 })
		local cutter = shape(art, x, capY + cap * 0.4, cap * 0.8, 1.7678, zone.Far, { ZIndex = z + 2 })
		cutter.AnchorPoint = Vector2.new(0.5, 0)
		cutter.Position = UDim2.fromScale(x, capY)
		for _, at in { 0.25, 0.5, 0.75 } do
			local size = if at == 0.5 then 0.375 else 0.28 -- of the cutter's height (cap * 0.8)
			new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(at, 0),
				Size = UDim2.fromScale(size, size),
				SizeConstraint = Enum.SizeConstraint.RelativeYY,
				Rotation = 45,
				BackgroundColor3 = snow,
				BorderSizePixel = 0,
				ZIndex = z + 3,
				Parent = cutter,
			})
		end
	end
	ground(art, 0.7, zone.Far, 35)
	for _, peak in { { 0.0, 0.84, 0.5 }, { 0.3, 0.82, 0.44 }, { 0.58, 0.86, 0.52 }, { 0.86, 0.83, 0.46 } } do
		shape(art, peak[1], peak[2], peak[3], 1, zone.Mid, { ZIndex = 40, Rotation = 45 })
	end
	ground(art, 0.84, zone.Mid, 41)
	ground(art, 0.93, zone.Near, 50)
	-- Snowfall.
	local rng = Random.new(7)
	for _ = 1, 30 do
		local flake = shape(art, rng:NextNumber(0, 1), rng:NextNumber(0.05, 0.9), rng:NextNumber(0.004, 0.009), 1, snow,
			{ ZIndex = 60, BackgroundTransparency = 0.25 })
		round(flake)
	end
end

local function sceneRuins(art: Frame, zone: any)
	ground(art, 0.72, zone.Far, 20)
	-- A colonnade: four whole columns under a lintel, broken ones either side, a half-buried block in front.
	local heights = { 0.24, 0.4, 0.4, 0.4, 0.4, 0.3, 0.14, 0.22 }
	for i, h in heights do
		local x = 0.2 + (i - 1) * 0.085
		local top = 0.72 - h
		shape(art, x, 0.72 - h / 2, h, 0.05 / h, zone.Mid, { ZIndex = 30 })
		if i <= 6 then
			shape(art, x, top - 0.015, 0.03, 2.5, zone.Mid, { ZIndex = 30 }) -- capital
		else
			shape(art, x + 0.006, top, 0.04, 1, zone.Mid, { ZIndex = 30, Rotation = 45 }) -- broken top
		end
	end
	bar(art, 0.2 + 2.5 * 0.085, 0.72 - 0.4 - 0.045, 0.3, 0.035, zone.Mid, 31)
	ground(art, 0.86, zone.Mid, 35)
	shape(art, 0.88, 0.92, 0.07, 2.6, zone.Near, { ZIndex = 44, Rotation = -10 })
	ground(art, 0.93, zone.Near, 45)
	-- Embers rising.
	local rng = Random.new(3)
	for _ = 1, 16 do
		shape(art, rng:NextNumber(0.1, 0.9), rng:NextNumber(0.3, 0.9), rng:NextNumber(0.005, 0.01), 1,
			Color3.fromRGB(214, 172, 255), { ZIndex = 60, Rotation = 45 })
	end
end

local function sceneTown(art: Frame, zone: any)
	clouds(art, Random.new(4), 2)
	for i = 0, 4 do
		round(shape(art, i * 0.26, 0.72, 0.34, 3, zone.Far, { ZIndex = 20 }))
	end
	ground(art, 0.7, zone.Far, 21)
	-- Houses: the roof is a 45-degree square centred on the top edge of the wall, which is drawn over its lower half,
	-- so a gable shows. A lit window each, and the town keep in the middle.
	local roof = Color3.fromRGB(150, 70, 56)
	local stone = zone.Stone or zone.Mid
	local light = Color3.fromRGB(255, 210, 120)
	local function house(x: number, base: number, h: number, aspect: number, z: number)
		local width = h * aspect
		shape(art, x, base - h, width / 1.4142, 1, roof, { ZIndex = z, Rotation = 45 })
		shape(art, x, base - h / 2, h, aspect, stone, { ZIndex = z + 1 })
		shape(art, x, base - h * 0.45, math.min(h * 0.22, 0.03), 0.7, light, { ZIndex = z + 2 })
	end
	local rng = Random.new(9)
	for i = 0, 9 do
		house(0.06 + i * 0.098, 0.8, rng:NextNumber(0.1, 0.15), 0.95, 30)
	end
	house(0.5, 0.8, 0.44, 0.3, 34)
	shape(art, 0.5, 0.8 - 0.44 * 0.75, 0.04, 0.6, light, { ZIndex = 37 }) -- the keep's upper window
	ground(art, 0.8, zone.Mid, 40)
	ground(art, 0.93, zone.Near, 45)
end

local SCENES = { Meadow = sceneMeadow, Forest = sceneForest, Hills = sceneHills, Ruins = sceneRuins, Town = sceneTown }

-- Build -------------------------------------------------------------------------------------------------------------

function ZoneArt.build(parent: Instance, key: string?, opts: { [string]: any }?)
	local zone = (if key then ZONES[key] else nil) or DEFAULT
	local root = new("Frame", {
		Name = "ZoneArt",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = DARK,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = parent,
	})
	local art = new("Frame", {
		Name = "Art",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = root,
	})
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, zone.Sky[1]),
			ColorSequenceKeypoint.new(0.7, zone.Sky[2]),
			ColorSequenceKeypoint.new(1, zone.Sky[2]),
		}),
		Parent = art,
	})
	if zone.Image then
		new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = zone.Image,
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = 70,
			Parent = art,
		})
	else
		-- Sun with a soft halo.
		local halo = shape(art, 0.7, 0.4, 0.34, 1, zone.Sky[2], { ZIndex = 1, BackgroundTransparency = 0.55 })
		round(halo)
		local sun = shape(art, 0.7, 0.4, 0.16, 1, Color3.fromRGB(255, 246, 220), { ZIndex = 2 })
		round(sun)
		local scene = SCENES[zone.Scene] or sceneMeadow
		scene(art, zone)
	end

	-- Dark band at the bottom for the text.
	local shade = new("Frame", {
		Name = "Shade",
		Position = UDim2.fromScale(0, 0.55),
		Size = UDim2.fromScale(1, 0.45),
		BackgroundColor3 = DARK,
		BorderSizePixel = 0,
		ZIndex = 80,
		Parent = root,
	})
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.55, 0.35),
			NumberSequenceKeypoint.new(1, 0.1),
		}),
		Parent = shade,
	})

	-- Text block, bottom-left.
	local block = new("Frame", {
		Name = "Text",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.06, 0, 0.93, 0),
		Size = UDim2.fromScale(0.7, 0.3),
		BackgroundTransparency = 1,
		ZIndex = 90,
		Parent = root,
	})
	local name = new("TextLabel", {
		Name = "Name",
		Size = UDim2.fromScale(1, 0.42),
		BackgroundTransparency = 1,
		Font = FONT_TITLE,
		Text = zone.Name,
		TextColor3 = Color3.fromRGB(255, 244, 214),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 90,
		Parent = block,
	})
	new("UITextSizeConstraint", { MaxTextSize = 72, Parent = name })
	new("UIStroke", { Color = DARK, Transparency = 0.3, Thickness = 2, Parent = name })
	-- Rule: a gold line with a zone-colour diamond.
	local rule = new("Frame", {
		Name = "Rule",
		Position = UDim2.fromScale(0, 0.46),
		Size = UDim2.new(0.5, 0, 0, 2),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = 90,
		Parent = block,
	})
	new("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = rule })
	new("Frame", {
		Name = "Diamond",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(10, 10),
		Rotation = 45,
		BackgroundColor3 = zone.Accent,
		BorderSizePixel = 0,
		ZIndex = 91,
		Parent = rule,
	})
	local subtitle = new("TextLabel", {
		Name = "Subtitle",
		Position = UDim2.fromScale(0, 0.52),
		Size = UDim2.fromScale(1, 0.14),
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		Text = zone.Subtitle,
		TextColor3 = zone.Accent,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 90,
		Parent = block,
	})
	new("UITextSizeConstraint", { MaxTextSize = 22, Parent = subtitle })
	local tip = new("TextLabel", {
		Name = "Tip",
		Position = UDim2.fromScale(0, 0.72),
		Size = UDim2.fromScale(1, 0.14),
		BackgroundTransparency = 1,
		Font = FONT_TEXT,
		Text = "",
		TextColor3 = TEXT,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 90,
		Parent = block,
	})
	new("UITextSizeConstraint", { MaxTextSize = 18, Parent = tip })
	local status = new("TextLabel", {
		Name = "Status",
		Position = UDim2.fromScale(0, 0.88),
		Size = UDim2.fromScale(1, 0.1),
		BackgroundTransparency = 1,
		Font = FONT_TEXT,
		Text = "",
		TextColor3 = Color3.fromRGB(160, 158, 150),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 90,
		Parent = block,
	})
	new("UITextSizeConstraint", { MaxTextSize = 14, Parent = status })

	-- Indeterminate progress: a gold sliver sweeping along a thin track at the very bottom.
	local track = new("Frame", {
		Name = "Progress",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = DARK,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 90,
		Parent = root,
	})
	local sliver = new("Frame", {
		Name = "Sliver",
		Size = UDim2.fromScale(0.25, 1),
		Position = UDim2.fromScale(-0.25, 0),
		BackgroundColor3 = zone.Accent,
		BorderSizePixel = 0,
		ZIndex = 91,
		Parent = track,
	})
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = sliver,
	})
	task.spawn(function()
		local t0 = os.clock()
		while root.Parent do
			local t = ((os.clock() - t0) % 1.6) / 1.6
			sliver.Position = UDim2.fromScale(-0.25 + t * 1.25, 0)
			task.wait()
		end
	end)

	local api = {}
	function api.SetStatus(text: string)
		status.Text = text
	end
	function api.SetTip(text: string?)
		tip.Text = "Tip: " .. (text or TIPS[math.random(1, #TIPS)])
	end
	api.SetTip(opts and opts.Tip or nil)
	api.SetStatus(opts and opts.Status or "")
	return root, api
end

return ZoneArt
