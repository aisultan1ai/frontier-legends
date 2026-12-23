-- Anime-style combat effects (review section 5, "Effects language"), replacing the neon-block placeholders:
--   * Slash: a crescent sweep, white core with a school-colour edge, thick in the middle and tapered at the tips,
--     drawn tip to tip in 0.05-0.07 s and gone in 0.16-0.2 s.
--   * Spark: a 6-point star flash (rays at 90/30/150 degrees, never a "+" or an "X") with a round glow, plus 6-10
--     chunky shards that fly out and shrink.
--   * Crit / heavy: radial speed lines, ground cracks and a quick shock disc.
--   * Elements: frost = crystal spikes, fire = flame tongues and embers, storm = jagged bolts, celestial = gold motes.
-- School colours: Sword #C8413A, Daggers #7A4FB5, Bow #4E9A4A, Staff #3C78C8. Element colours from the style sheet.
-- Budget: touch devices get about half the parts and particles (LOW). Everything is local, anchored, non-colliding
-- and cleaned up by Debris. A mesh crescent with a gradient texture can replace the part sweep later (G): only
-- CombatVfx.Slash changes.
-- EffectsController calls CombatVfx.Setup(makePart, findGroundY) once, so the parts land in its effects folder.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local CombatVfx = {}

CombatVfx.SchoolColor = {
	Sword = Color3.fromRGB(200, 65, 58),
	Daggers = Color3.fromRGB(122, 79, 181),
	Bow = Color3.fromRGB(78, 154, 74),
	Staff = Color3.fromRGB(60, 120, 200),
}
CombatVfx.ElementColor = {
	Frost = Color3.fromRGB(155, 231, 255),
	Fire = Color3.fromRGB(255, 122, 46),
	Storm = Color3.fromRGB(176, 108, 255),
	Celestial = Color3.fromRGB(255, 241, 194),
}
local WHITE = Color3.fromRGB(255, 252, 245)
local CRACK_COLOR = Color3.fromRGB(59, 63, 92) -- the style sheet's shadow colour, not black
local LOW = UserInputService.TouchEnabled

local makePart: (props: { [string]: any }) -> BasePart
local findGroundY: (position: Vector3) -> number?

function CombatVfx.Setup(partMaker, groundFinder)
	makePart = partMaker
	findGroundY = groundFinder
end

local function tween(inst: Instance, time: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

local function budget(count: number): number
	return if LOW then math.max(1, math.ceil(count * 0.55)) else count
end

local function terrainAttachment(position: Vector3, name: string): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position -- Terrain sits at the origin, so this is a world position
	attachment.Parent = workspace.Terrain
	return attachment
end

local function randomUnit(minY: number, maxY: number): Vector3
	local y = minY + math.random() * (maxY - minY)
	local angle = math.random() * math.pi * 2
	local flat = math.sqrt(math.max(0, 1 - y * y))
	return Vector3.new(math.cos(angle) * flat, y, math.sin(angle) * flat)
end

-- Slash ---------------------------------------------------------------------------------------

export type SlashOpts = {
	Radius: number,
	Spread: number, -- degrees
	Roll: number, -- radians, tilts the arc plane
	Width: number,
	School: string?,
	Heavy: boolean?,
	Mirror: boolean?, -- sweep left to right instead of right to left
}

-- Crescent sweep around `origin` (the character root CFrame).
function CombatVfx.Slash(origin: CFrame, opts: SlashOpts)
	local color = CombatVfx.SchoolColor[opts.School or ""] or Color3.fromRGB(240, 236, 224)
	local segments = budget(12)
	local base = origin * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, opts.Roll)
	local spread = math.rad(opts.Spread)
	local radius = opts.Radius
	local sweep = if opts.Heavy then 0.07 else 0.05
	local life = if opts.Heavy then 0.2 else 0.16
	local arcLength = radius * spread / segments * 1.12
	for i = 0, segments - 1 do
		local t = (i + 0.5) / segments
		local along = if opts.Mirror then t else 1 - t
		local angle = spread * (along - 0.5)
		local thickness = opts.Width * (0.25 + 0.75 * math.sin(math.pi * t))
		local around = base * CFrame.Angles(0, angle, 0)
		local edgeAt = around * CFrame.new(0, 0, -(radius + thickness * 0.25))
		local edge = makePart({
			Name = "SlashEdge",
			Size = Vector3.new(arcLength, 0.05, thickness * 1.7),
			CFrame = edgeAt,
			Color = color,
			Transparency = 1,
		})
		local core = makePart({
			Name = "SlashCore",
			Size = Vector3.new(arcLength * 0.98, 0.07, thickness * 0.6),
			CFrame = around * CFrame.new(0, 0.01, -(radius + thickness * 0.1)),
			Color = WHITE,
			Transparency = 1,
		})
		local fade = math.abs(t - 0.5)
		task.delay(sweep * i / segments, function()
			edge.Transparency = 0.15 + 0.5 * fade
			core.Transparency = 0.6 * fade
			tween(edge, life, { Transparency = 1, CFrame = edgeAt * CFrame.new(0, 0, -0.5) })
			tween(core, life * 0.8, { Transparency = 1, Size = Vector3.new(arcLength * 0.98, 0.07, thickness * 0.15) })
		end)
		Debris:AddItem(edge, sweep + life + 0.1)
		Debris:AddItem(core, sweep + life + 0.1)
	end
end

-- Spark ------------------------------------------------------------------------------------------

local STAR_RAYS = { 90, 30, 150 } -- three bars = a 6-point star; no horizontal bar, so never a "+" or an "X"

-- Star flash and shards at `position`. color: the school colour (white if nil). big: crits and heavies.
-- light: the star only, no shards (other players' hits, to keep group fights cheap).
function CombatVfx.Spark(position: Vector3, color: Color3?, big: boolean?, light: boolean?)
	local tint = color or WHITE
	local size = if big then 6 else 3.6
	local attachment = terrainAttachment(position, "Spark")
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(size, 0, size, 0) -- scale = studs
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = attachment
	gui.Parent = attachment
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Rotation = math.random(-12, 12)
	holder.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.35
	scale.Parent = holder

	local glow = Instance.new("Frame")
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(0.24, 0.24)
	glow.BackgroundColor3 = WHITE
	glow.BorderSizePixel = 0
	glow.Parent = holder
	local glowCorner = Instance.new("UICorner")
	glowCorner.CornerRadius = UDim.new(0.5, 0)
	glowCorner.Parent = glow
	local glowStroke = Instance.new("UIStroke")
	glowStroke.Color = tint
	glowStroke.Thickness = if big then 3 else 2
	glowStroke.Parent = glow

	local rays = {}
	for index, rotation in STAR_RAYS do
		local ray = Instance.new("Frame")
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(if index == 1 then 1 else 0.82, 0.1)
		ray.Rotation = rotation
		ray.BackgroundColor3 = WHITE
		ray.BorderSizePixel = 0
		ray.Parent = holder
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, tint),
			ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(1, tint),
		})
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 0.2),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.65, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = ray
		table.insert(rays, ray)
	end

	tween(scale, 0.05, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(holder, 0.2, { Rotation = holder.Rotation + 20 })
	task.delay(0.06, function()
		tween(glow, 0.14, { BackgroundTransparency = 1, Size = UDim2.fromScale(0.38, 0.38) })
		tween(glowStroke, 0.14, { Transparency = 1 })
		for _, ray in rays do
			tween(ray, 0.14, { BackgroundTransparency = 1, Size = UDim2.fromScale(ray.Size.X.Scale * 1.15, 0.02) })
		end
	end)
	Debris:AddItem(attachment, 0.3)
	if light then
		return
	end

	-- Chunky shards: small neon blocks that fly out, tumble and shrink (big forms, not dots).
	for _ = 1, budget(if big then 10 else 7) do
		local direction = randomUnit(0.05, 0.85)
		local distance = 2 + math.random() * (if big then 2.6 else 1.6)
		local start = CFrame.new(position) * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, 0)
		local shard = makePart({
			Name = "Shard",
			Size = Vector3.new(0.18 + math.random() * 0.22, 0.18 + math.random() * 0.22, 0.45 + math.random() * 0.4),
			CFrame = start,
			Color = if math.random() < 0.5 then WHITE else tint,
			Transparency = 0,
		})
		local goal = CFrame.new(position + direction * distance - Vector3.new(0, 0.6, 0))
			* CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		tween(shard, 0.3, { CFrame = goal, Size = Vector3.new(0.05, 0.05, 0.12), Transparency = 0.4 })
		Debris:AddItem(shard, 0.32)
	end
end

-- Crit and heavy extras --------------------------------------------------------------------------

-- Radial speed lines around the hit (an anime impact frame), on top of everything for 0.22 s.
function CombatVfx.SpeedLines(position: Vector3, color: Color3?)
	local attachment = terrainAttachment(position, "SpeedLines")
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(14, 0, 14, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = attachment
	gui.Parent = attachment
	local count = budget(16)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.25
		local r0, r1 = 0.16 + math.random() * 0.06, 0.44 + math.random() * 0.06
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromScale(0.1 + math.random() * 0.1, 0.008 + math.random() * 0.008)
		line.Position = UDim2.fromScale(0.5 + math.cos(angle) * r0, 0.5 + math.sin(angle) * r0)
		line.Rotation = math.deg(angle)
		line.BackgroundColor3 = if color and i % 3 == 0 then color else WHITE
		line.BackgroundTransparency = 0.1
		line.BorderSizePixel = 0
		line.Parent = gui
		tween(line, 0.22, {
			Position = UDim2.fromScale(0.5 + math.cos(angle) * r1, 0.5 + math.sin(angle) * r1),
			BackgroundTransparency = 1,
		}, Enum.EasingStyle.Quart)
	end
	Debris:AddItem(attachment, 0.3)
end

-- Ground cracks radiating from under the hit, plus a quick shock disc. Fades after ~0.7 s.
function CombatVfx.Cracks(position: Vector3, color: Color3?)
	local groundY = findGroundY(position)
	if not groundY then
		return -- in the air (a flying target): no cracks
	end
	local center = Vector3.new(position.X, groundY + 0.04, position.Z)
	local parts = {}
	local count = budget(6)
	for i = 1, count do
		local heading = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
		local at = center
		for segment = 1, math.random(2, 3) do
			heading += (math.random() - 0.5) * 0.9
			local length = (1.3 - segment * 0.25) * (0.8 + math.random() * 0.5)
			local dir = Vector3.new(math.cos(heading), 0, math.sin(heading))
			local mid = at + dir * (length / 2)
			local crack = makePart({
				Name = "Crack",
				Size = Vector3.new(0.18 - segment * 0.03, 0.04, length),
				CFrame = CFrame.lookAt(mid, mid + dir),
				Color = CRACK_COLOR,
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.05,
			})
			table.insert(parts, crack)
			at += dir * length
		end
	end
	-- Glowing seam in the first ring of cracks (the school colour), so the cracks read on dark ground too.
	local disc = makePart({
		Name = "Shock",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, 1.5, 1.5),
		CFrame = CFrame.new(center + Vector3.new(0, 0.02, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color or WHITE,
		Transparency = 0.35,
	})
	tween(disc, 0.25, { Size = Vector3.new(0.05, 8, 8), Transparency = 1 })
	Debris:AddItem(disc, 0.3)
	task.delay(0.7, function()
		for _, crack in parts do
			tween(crack, 0.5, { Transparency = 1 })
		end
	end)
	for _, crack in parts do
		Debris:AddItem(crack, 1.3)
	end
end

-- Elements ----------------------------------------------------------------------------------------

local function frost(position: Vector3)
	local color = CombatVfx.ElementColor.Frost
	for _ = 1, budget(5) do
		local direction = randomUnit(0.2, 0.95)
		local length = 1 + math.random() * 0.8
		local at = position + direction * 0.4
		-- Long axis (Y) along `direction`.
		local cf = CFrame.lookAt(at, at + direction) * CFrame.Angles(math.rad(-90), 0, 0)
		local crystal = makePart({
			Name = "FrostCrystal",
			Size = Vector3.new(0.1, 0.1, 0.1),
			CFrame = cf,
			Color = color,
			Material = Enum.Material.Glass,
			Transparency = 0.15,
		})
		local full = Vector3.new(0.32, length, 0.32)
		tween(crystal, 0.08, { Size = full, CFrame = cf * CFrame.new(0, length / 2, 0) }, Enum.EasingStyle.Back)
		task.delay(0.35, function()
			tween(crystal, 0.2, { Transparency = 1, Size = full * Vector3.new(0.4, 0.6, 0.4) })
		end)
		Debris:AddItem(crystal, 0.6)
	end
end

local function fire(position: Vector3)
	local color = CombatVfx.ElementColor.Fire
	for _ = 1, budget(3) do
		local offset = Vector3.new((math.random() - 0.5) * 1.2, 0, (math.random() - 0.5) * 1.2)
		local tongue = makePart({
			Name = "FlameTongue",
			Size = Vector3.new(0.4, 1.1, 0.4),
			CFrame = CFrame.new(position + offset) * CFrame.Angles(0, math.random() * 6.28, (math.random() - 0.5) * 0.4),
			Color = color,
			Transparency = 0.1,
		})
		tween(tongue, 0.35, {
			Size = Vector3.new(0.08, 1.8, 0.08),
			CFrame = tongue.CFrame + Vector3.new(0, 1.6, 0),
			Transparency = 1,
			Color = Color3.fromRGB(255, 210, 90),
		})
		Debris:AddItem(tongue, 0.4)
	end
	local attachment = terrainAttachment(position, "Embers")
	local embers = Instance.new("ParticleEmitter")
	embers.Enabled = false
	embers.Lifetime = NumberRange.new(0.4, 0.8)
	embers.Speed = NumberRange.new(6, 12)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Acceleration = Vector3.new(0, 8, 0)
	embers.Drag = 3
	embers.LightEmission = 1
	embers.Color = ColorSequence.new(color, Color3.fromRGB(255, 220, 120))
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	embers.Parent = attachment
	embers:Emit(budget(12))
	Debris:AddItem(attachment, 1)
end

-- Broken lightning. Never an X (owner rule): the two bolts come down in separate sectors, one left and one right of
-- the hit along the camera's right axis, and each one jitters only outward on its own side, so the two paths can only
-- meet at the hit point (a V). Each bolt only ever goes down, so it cannot cross itself either.
local function storm(position: Vector3)
	local color = CombatVfx.ElementColor.Storm
	local camera = workspace.CurrentCamera
	local right = if camera then camera.CFrame.RightVector * Vector3.new(1, 0, 1) else Vector3.xAxis
	right = if right.Magnitude > 0.05 then right.Unit else Vector3.xAxis
	local sides = if LOW then { 1 } else { -1, 1 }
	for _, side in sides do
		local spread = 1.2 + math.random() * 1.2
		local top = position + right * (side * spread) + Vector3.new(0, 6, 0)
		local points = { top }
		for step = 1, 3 do
			local t = step / 4
			local outward = side * (spread * (1 - t) + 0.2 + math.random() * 0.8)
			table.insert(points, Vector3.new(position.X, top.Y + (position.Y - top.Y) * t, position.Z) + right * outward)
		end
		table.insert(points, position)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local bolt = makePart({
				Name = "Bolt",
				Size = Vector3.new(0.14, 0.14, (b - a).Magnitude),
				CFrame = CFrame.lookAt((a + b) / 2, b),
				Color = color,
				Transparency = 0,
			})
			task.delay(0.12, function()
				tween(bolt, 0.1, { Transparency = 1 })
			end)
			Debris:AddItem(bolt, 0.25)
		end
	end
end

local function celestial(position: Vector3)
	local attachment = terrainAttachment(position, "Motes")
	local motes = Instance.new("ParticleEmitter")
	motes.Enabled = false
	motes.Lifetime = NumberRange.new(0.5, 0.9)
	motes.Speed = NumberRange.new(3, 6)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Drag = 4
	motes.LightEmission = 1
	motes.Rotation = NumberRange.new(0, 360)
	motes.Color = ColorSequence.new(CombatVfx.ElementColor.Celestial)
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	motes.Parent = attachment
	motes:Emit(budget(14))
	Debris:AddItem(attachment, 1.1)
end

local ELEMENTS = { Frost = frost, Fire = fire, Storm = storm, Celestial = celestial }

function CombatVfx.Element(position: Vector3, element: string?)
	local fn = if element then ELEMENTS[element] else nil
	if fn then
		fn(position)
	end
end

return CombatVfx
