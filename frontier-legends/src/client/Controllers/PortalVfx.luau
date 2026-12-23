-- Portal surfaces (Slice 9, zones behind portals; C). Client-only, every Place that has portals.
-- Finds ZonePortal (attribute Place) and DungeonEntrance (DungeonId) gates and dresses the part named PortalSurface
-- inside them (G's gates) in the zone's colour (Data/Places Color through ZoneInfo).
--
-- PortalSurface (G): one thin part filling the opening's bounding rectangle, thinnest axis towards the player, upright,
-- set back inside the arch so the stone covers its top corners. Attribute ArchTop = "Round" (default: a semicircle of
-- radius width / 2) or "Flat" shapes the rim.
--
-- Layers:
--   * Well (SurfaceGui on both faces): concentric discs from a bright rim down to a dark centre, so the opening reads
--     deep; on top, two swirl layers turning against each other (SWIRL_IMAGE, G's spiral; banded gradient discs until
--     it exists); a small light at the very centre, pulsing.
--   * Rim glow: Beams along the arch outline (straight sides, two bezier quarter-arcs for a round top): a thin bright
--     line and, on High, a wide faint halo.
--   * Inward stream: motes born on the rim that accelerate into the centre and shrink away there (one small emitter
--     per rim point; each emitter's Acceleration points at the centre). MOTE_IMAGE when set, else a soft puff.
--   * A breathing PointLight (no shadows) and a looped hum (APM "Mid-Tone Drone 51", pitch per zone) on the
--     FrontierSfx SoundGroup.
-- Charge: holding the gate's prompt (ZonePortalPrompt) charges it a little; TravelService's Notify "Zone" Countdown
-- (via PartyController.ZoneEvent; PlaceKey, StartsAt) ramps it to full by StartsAt: faster spin, brighter well, rim and
-- light, a denser stream, a higher hum. CountdownEnded / Failed let it settle. Teleporting fires a burst (motes thrown
-- out, a light flash, the core pops).
-- States: Sealed = true (PortalPanel, until the Place's RequiresQuest is done) -> grey, slow, no stream, no hum, dim.
-- Open = false (the Place has no PlaceId yet) -> nothing.
-- Budget: everything switches off past ACTIVE_RANGE from the camera (checked twice a second); one Heartbeat loop at
-- VfxQuality.rate() (30 / 15 / 10 Hz) animates only active portals. Per active gate on High: 2 SurfaceGuis of ~10
-- frames, 8 beams, 10 stream emitters (~24 particles/s, ~34 alive) + 1 burst emitter, 1 light, 1 hum.
-- Shapes: discs, arcs and soft dots only (no crosses).
-- Beacons (owner-approved hub plan, docs/reviews/2026-12-hub-zones-consult.md 3): a light pillar over each gate,
-- 180 studs, in the zone colour, seen over the roofs from anywhere in town. Anchor: a part tagged PortalBeacon at the
-- pillar's foot (attribute Place, or inside the ZonePortal / DungeonEntrance gate it belongs to; optional Height,
-- RingSize, Ring = false, Color). Pillar = a textured core Beam scrolling upward + a wide soft halo Beam, a few rising
-- motes near the top, and a neon ground ring where a ray down from the anchor meets the ground. Always on (no range
-- cutoff), animated at 10 Hz: gentle pulse, brighter at night (Lighting.ClockTime), flares with its gate's charge.
-- A sealed gate's pillar is dim grey, still and has no motes; Open = false hides it. Budget for 4 pillars: 8 beams,
-- 4 emitters (~20 particles alive on High), 4 small anchored parts.
-- Started by EffectsController:Start(registry) (ClientBootstrap is frozen).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Places = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Places"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))
local ZoneInfo = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ZoneInfo"))

local PORTAL_TAG = "ZonePortal"
local GATE_TAG = "DungeonEntrance"
local SURFACE_NAME = "PortalSurface"
local PORTAL_PROMPT = "ZonePortalPrompt"
local HUM_ID = "rbxassetid://1843755486" -- APMOfficial "Mid-Tone Drone 51" (Creator Store, licensed)
-- G's textures (white on transparent). Empty = the built-in fallbacks (banded discs, a soft puff).
local SWIRL_IMAGE = "rbxassetid://102161461239007" -- G: 3 feathered log-spiral arms, clear at the rim
-- (They failed once in Play while still processing; preloaded fine on ParticleEmitters on 2026-12-16.)
local MOTE_IMAGE = "rbxassetid://139439831728073" -- G: small 6-point star (no cross at any rotation)
local SPARK_IMAGE = "rbxassetid://128814421242578" -- G: 6-point star, one ray pair horizontal (checked by G)
local FALLBACK_MOTE = "rbxasset://textures/particles/smoke_main.dds" -- a soft round puff (not the 4-point sparkle)
local ACTIVE_RANGE = 240
local HUM_RANGE = 70
local CHECK_INTERVAL = 0.5
local STREAM_LIFE = 1.4 -- seconds from the rim to the centre
local HOLD_CHARGE = 0.35 -- charge while the prompt is held, before the server's countdown
local CHARGE_EASE = 4 -- per second
local SEALED_COLOR = Color3.fromRGB(128, 130, 140)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- The well: share of the longer side, brightness towards white (negative = towards black), transparency. Seven fine
-- steps, each a little darker and laid over the last, so the fall from the bright rim to the dark centre reads smooth.
local WELL = {}
for i = 0, 6 do
	table.insert(WELL, { Scale = 1.3 - i * 0.15, Tone = 0.35 - i * 0.18, Alpha = if i == 0 then 0.45 else 0.62 })
end
-- Swirl layers: size, turn speed (deg/s), transparency; banded fallback adds Bands.
local SWIRLS = {
	{ Scale = 1.35, Speed = 22, Alpha = 0.45, Bands = 3, Tone = 0.25 },
	{ Scale = 0.9, Speed = -38, Alpha = 0.35, Bands = 2, Tone = 0.6 },
}
local FACES = {
	X = { Enum.NormalId.Right, Enum.NormalId.Left },
	Y = { Enum.NormalId.Top, Enum.NormalId.Bottom },
	Z = { Enum.NormalId.Front, Enum.NormalId.Back },
}
local AXES = {
	X = Vector3.new(1, 0, 0),
	Y = Vector3.new(0, 1, 0),
	Z = Vector3.new(0, 0, 1),
}

local PortalVfx = {}

local portals: { [Instance]: any } = {}
local started = false
local player = Players.LocalPlayer

local function placeOf(inst: Instance): string?
	local place = inst:GetAttribute("Place")
	if typeof(place) == "string" and place ~= "" then
		return place
	end
	local dungeonId = inst:GetAttribute("DungeonId")
	return if typeof(dungeonId) == "string" then Places.ForDungeon(dungeonId) else nil
end

local function findSurface(inst: Instance): BasePart?
	if inst:IsA("BasePart") and inst.Name == SURFACE_NAME then
		return inst
	end
	local found = inst:FindFirstChild(SURFACE_NAME, true)
	return if found and found:IsA("BasePart") then found else nil
end

local function tone(color: Color3, amount: number): Color3
	return if amount >= 0 then color:Lerp(WHITE, amount) else color:Lerp(BLACK, -amount)
end

-- A transparency sequence with `bands` bright stripes across a disc.
local function bandSequence(bands: number, alpha: number): NumberSequence
	local points = { NumberSequenceKeypoint.new(0, 1) }
	local steps = bands * 2
	for i = 1, steps - 1 do
		table.insert(points, NumberSequenceKeypoint.new(i / steps, if i % 2 == 1 then alpha else 1))
	end
	table.insert(points, NumberSequenceKeypoint.new(1, 1))
	return NumberSequence.new(points)
end

local function circle(parent: Instance, size: number, color: Color3, alpha: number, z: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = alpha
	frame.BorderSizePixel = 0
	frame.ZIndex = z
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	frame.Parent = parent
	return frame
end

local function softDot(): string
	return if MOTE_IMAGE ~= "" then MOTE_IMAGE else FALLBACK_MOTE
end

-- Geometry ------------------------------------------------------------------------------------------------------------

-- The surface's frame in its own space: u (width), v (up), n (normal) as local unit vectors, and the half sizes.
local function surfaceFrame(surface: BasePart)
	local size = surface.Size
	local normal, widthAxis, upAxis
	if size.X <= size.Y and size.X <= size.Z then
		normal, widthAxis, upAxis = "X", "Z", "Y"
	elseif size.Y <= size.X and size.Y <= size.Z then
		normal, widthAxis, upAxis = "Y", "X", "Z"
	else
		normal, widthAxis, upAxis = "Z", "X", "Y"
	end
	local function along(axis: string): number
		return (size :: any)[axis]
	end
	return {
		Normal = normal,
		U = AXES[widthAxis],
		V = AXES[upAxis],
		N = AXES[normal],
		HalfW = along(widthAxis) / 2,
		HalfH = along(upAxis) / 2,
	}
end

-- The arch outline as segments { From = {u, v}, To = {u, v}, Arc = centre? } from bottom-left round to bottom-right.
local function outline(frame, round: boolean)
	local hw, hh = frame.HalfW, frame.HalfH
	if not round then
		return {
			{ From = { -hw, -hh }, To = { -hw, hh } },
			{ From = { -hw, hh }, To = { hw, hh } },
			{ From = { hw, hh }, To = { hw, -hh } },
		}, nil
	end
	local r = hw
	local spring = math.max(hh - r, -hh) -- the springline (where the round top starts)
	local top = spring + r
	return {
		{ From = { -hw, -hh }, To = { -hw, spring } },
		{ From = { -hw, spring }, To = { 0, top }, Arc = true },
		{ From = { 0, top }, To = { hw, spring }, Arc = true },
		{ From = { hw, spring }, To = { hw, -hh } },
	}, { 0, spring, r }
end

local function segmentLength(segment, arc): number
	if segment.Arc and arc then
		return math.pi * arc[3] / 2
	end
	return math.sqrt((segment.To[1] - segment.From[1]) ^ 2 + (segment.To[2] - segment.From[2]) ^ 2)
end

-- A point a share `t` (0..1) along the outline.
local function pointAlong(segments, arc, t: number): (number, number)
	local total = 0
	for _, segment in segments do
		total += segmentLength(segment, arc)
	end
	local target = t * total
	for _, segment in segments do
		local length = segmentLength(segment, arc)
		if target <= length or segment == segments[#segments] then
			local k = math.clamp(target / math.max(length, 1e-3), 0, 1)
			if segment.Arc and arc then
				local a0 = math.atan2(segment.From[2] - arc[2], segment.From[1] - arc[1])
				local a1 = math.atan2(segment.To[2] - arc[2], segment.To[1] - arc[1])
				local angle = a0 + (a1 - a0) * k
				return arc[1] + math.cos(angle) * arc[3], arc[2] + math.sin(angle) * arc[3]
			end
			return segment.From[1] + (segment.To[1] - segment.From[1]) * k, segment.From[2] + (segment.To[2] - segment.From[2]) * k
		end
		target -= length
	end
	return 0, 0
end

-- Build -------------------------------------------------------------------------------------------------------------

local function own(state, inst: Instance): any
	table.insert(state.Owned, inst)
	return inst
end

local function buildFace(state, surface: BasePart, face: Enum.NormalId, frame, color: Color3)
	local ppS = VfxQuality.pick(24, 16, 12)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PortalWell"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = ppS
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.ClipsDescendants = true
	gui.MaxDistance = ACTIVE_RANGE
	gui.ZOffset = 1
	gui.Adornee = surface
	local long = math.max(frame.HalfW, frame.HalfH) * 2 * ppS

	local base = Instance.new("Frame")
	base.Name = "Base"
	base.Size = UDim2.fromScale(1, 1)
	base.BackgroundColor3 = tone(color, -0.85)
	base.BackgroundTransparency = 0.08
	base.BorderSizePixel = 0
	base.Parent = gui

	-- Well: bright at the rim, darker and more solid towards the centre.
	for i, ring in WELL do
		local disc = circle(gui, long * ring.Scale, tone(color, ring.Tone), ring.Alpha, 1 + i)
		if i == 1 then
			table.insert(state.RimRings, { Frame = disc, Alpha = ring.Alpha })
		end
	end
	-- Swirls.
	local layers = VfxQuality.pick(2, 2, 1)
	for i = 1, layers do
		local def = SWIRLS[i]
		local size = long * def.Scale
		local disc: GuiObject
		if SWIRL_IMAGE ~= "" then
			local image = Instance.new("ImageLabel")
			image.AnchorPoint = Vector2.new(0.5, 0.5)
			image.Position = UDim2.fromScale(0.5, 0.5)
			image.Size = UDim2.fromOffset(size, size)
			image.BackgroundTransparency = 1
			image.Image = SWIRL_IMAGE
			image.ImageColor3 = tone(color, def.Tone)
			image.ImageTransparency = def.Alpha
			image.ZIndex = 10 + i
			image.Parent = gui
			disc = image
		else
			disc = circle(gui, size, WHITE, 0, 10 + i)
			local gradient = Instance.new("UIGradient")
			gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, color),
				ColorSequenceKeypoint.new(0.5, tone(color, def.Tone)),
				ColorSequenceKeypoint.new(1, color),
			})
			gradient.Transparency = bandSequence(def.Bands, 0.5 + def.Alpha * 0.6)
			gradient.Parent = disc
		end
		disc.Rotation = i * 67
		table.insert(state.Swirls, { Frame = disc, Speed = def.Speed, Angle = i * 67 })
	end
	-- The light at the end of the well.
	for k, dot in { { 0.16, 0.55 }, { 0.08, 0.15 } } do
		local size = long * dot[1]
		local core = circle(gui, size, tone(color, 0.1 + k * 0.3), dot[2], 20 + k) -- coloured, white only at the very centre
		table.insert(state.Cores, { Frame = core, Base = size })
	end
	gui.Parent = surface
	own(state, gui)
	table.insert(state.Guis, gui)
end

local function attachmentAt(surface: BasePart, frame, u: number, v: number, xAxis: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "PortalRimPoint"
	attachment.CFrame = CFrame.fromMatrix(frame.U * u + frame.V * v, xAxis, frame.N)
	attachment.Parent = surface
	return attachment
end

local function buildRim(state, surface: BasePart, frame, segments, arc, color: Color3)
	-- Attachment X axes follow the outline (Beam curve control points sit along them).
	local points = {}
	for i, segment in segments do
		local fromX, toX
		if segment.Arc and arc then
			-- Tangents in the direction of travel: from the left springline over the top to the right (clockwise).
			local function tangent(p)
				local du, dv = p[1] - arc[1], p[2] - arc[2]
				return (frame.U * dv - frame.V * du).Unit
			end
			fromX, toX = tangent(segment.From), tangent(segment.To)
		else
			local dir = frame.U * (segment.To[1] - segment.From[1]) + frame.V * (segment.To[2] - segment.From[2])
			dir = if dir.Magnitude > 1e-3 then dir.Unit else frame.V
			fromX, toX = dir, dir
		end
		local a0 = attachmentAt(surface, frame, segment.From[1], segment.From[2], fromX)
		local a1 = attachmentAt(surface, frame, segment.To[1], segment.To[2], toX)
		own(state, a0)
		own(state, a1)
		points[i] = { a0, a1, segment.Arc and arc ~= nil }
	end
	local layers = if VfxQuality.tier() == "High" then { { 0.35, 0.05 }, { 1.8, 0.6 } } else { { 0.45, 0.1 } }
	for _, layer in layers do
		for _, pair in points do
			local beam = Instance.new("Beam")
			beam.Name = "PortalRim"
			beam.Attachment0 = pair[1]
			beam.Attachment1 = pair[2]
			beam.Color = ColorSequence.new(tone(color, 0.35))
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.FaceCamera = true
			beam.Width0 = layer[1]
			beam.Width1 = layer[1]
			beam.Transparency = NumberSequence.new(layer[2])
			beam.Segments = if pair[3] then 14 else 1
			if pair[3] and arc then
				local k = arc[3] * 0.5523 -- quarter circle as a cubic bezier
				beam.CurveSize0 = k
				beam.CurveSize1 = k
			end
			beam.Enabled = false
			beam.Parent = surface
			own(state, beam)
			table.insert(state.Beams, { Beam = beam, Alpha = layer[2] })
		end
	end
end

local function buildStream(state, surface: BasePart, frame, segments, arc, color: Color3)
	local count = VfxQuality.pick(10, 8, 6)
	local total = VfxQuality.pick(24, 14, 7)
	local centre = surface.CFrame:PointToWorldSpace(Vector3.zero)
	for i = 1, count do
		local u, v = pointAlong(segments, arc, (i - 0.5) / count)
		local attachment = attachmentAt(surface, frame, u, v, frame.U)
		own(state, attachment)
		local toCentre = centre - attachment.WorldPosition
		local distance = toCentre.Magnitude
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "PortalStream"
		emitter.Texture = softDot()
		emitter.Rate = total / count
		emitter.Lifetime = NumberRange.new(STREAM_LIFE)
		emitter.Speed = NumberRange.new(0)
		emitter.SpreadAngle = Vector2.new(0, 0)
		-- From rest to the centre in STREAM_LIFE: d = a t^2 / 2.
		emitter.Acceleration = if distance > 0.1 then toCentre.Unit * (2 * distance / (STREAM_LIFE * STREAM_LIFE)) else Vector3.zero
		emitter.Drag = 0
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.25, 0.32),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.1),
			NumberSequenceKeypoint.new(0.85, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Color = ColorSequence.new(tone(color, 0.55), tone(color, 0.15))
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.ZOffset = 1 -- drawn in front of the well on whichever side the camera is
		emitter.Enabled = false
		emitter.Parent = attachment
		own(state, emitter)
		table.insert(state.Streams, { Emitter = emitter, Rate = emitter.Rate })
	end
	-- The teleport burst: motes thrown out of the whole surface.
	local burst = Instance.new("ParticleEmitter")
	burst.Name = "PortalBurst"
	burst.Texture = SPARK_IMAGE
	burst.Rate = 0
	burst.Shape = Enum.ParticleEmitterShape.Box
	burst.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	burst.Lifetime = NumberRange.new(0.6, 1.2)
	burst.Speed = NumberRange.new(8, 16)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Drag = 3
	burst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	burst.Transparency = NumberSequence.new(0.1, 1)
	burst.Color = ColorSequence.new(WHITE, tone(color, 0.3))
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.ZOffset = 1
	burst.Parent = surface
	own(state, burst)
	state.Burst = burst
end

local function destroy(state)
	for _, inst in state.Owned do
		inst:Destroy()
	end
	state.Owned = {}
	state.Guis = {}
	state.RimRings = {}
	state.Swirls = {}
	state.Cores = {}
	state.Beams = {}
	state.Streams = {}
	state.Burst = nil
	state.Light = nil
	state.Hum = nil
	state.Active = false
end

local function build(state)
	destroy(state)
	local inst = state.Inst
	local surface = findSurface(inst)
	state.Surface = surface
	if not surface then
		return
	end
	-- G's surface is tinted glass so the gate reads in Edit mode; in game the well replaces it (and an unopened gate
	-- shows an empty arch).
	surface.LocalTransparencyModifier = 1
	-- G's Glow mesh (gems, trim, rim) is open in the middle since revision 2, so it stays lit. A PortalFill part, if a
	-- gate ever carries one, would cover the well: hide it.
	local fill = inst:FindFirstChild("PortalFill", true)
	if fill and fill:IsA("BasePart") then
		fill.LocalTransparencyModifier = 1
	end
	if inst:GetAttribute("Open") == false then
		state.Closed = true
		return
	end
	state.Closed = false
	local sealed = inst:GetAttribute("Sealed") == true
	state.Sealed = sealed
	local place = placeOf(inst)
	state.Place = place
	local color = if sealed then SEALED_COLOR else ZoneInfo.color(place)

	local frame = surfaceFrame(surface)
	for _, face in FACES[frame.Normal] do
		buildFace(state, surface, face, frame, color)
	end
	local round = surface:GetAttribute("ArchTop") ~= "Flat"
	local segments, arc = outline(frame, round)
	buildRim(state, surface, frame, segments, arc, color)

	if not sealed then
		buildStream(state, surface, frame, segments, arc, color)
		local hum = Instance.new("Sound")
		hum.Name = "PortalHum"
		hum.SoundId = HUM_ID
		hum.Looped = true
		hum.Volume = 0.28
		hum.RollOffMode = Enum.RollOffMode.InverseTapered
		hum.RollOffMinDistance = 6
		hum.RollOffMaxDistance = 55
		-- A slightly different pitch per zone, so the gates do not sound identical.
		local seed = 0
		for i = 1, #(place or "") do
			seed += string.byte(place :: string, i)
		end
		hum.PlaybackSpeed = 0.9 + (seed % 5) * 0.045
		local group = SoundService:FindFirstChild("FrontierSfx")
		if group and group:IsA("SoundGroup") then
			hum.SoundGroup = group
		end
		hum.Parent = surface
		own(state, hum)
		state.Hum = hum
		state.HumSpeed = hum.PlaybackSpeed
	end

	if VfxQuality.tier() ~= "Low" or not sealed then
		local light = Instance.new("PointLight")
		light.Name = "PortalLight"
		light.Color = color
		light.Range = VfxQuality.pick(16, 14, 10)
		light.Brightness = if sealed then 0.4 else 1.4
		light.Shadows = false
		light.Enabled = false
		light.Parent = surface
		own(state, light)
		state.Light = light
		state.LightBase = light.Brightness
	end
	state.Active = nil -- forces the next range check to apply
end

-- Runtime -------------------------------------------------------------------------------------------------------------

local function setActive(state, active: boolean, near: boolean)
	if state.Active ~= active then
		state.Active = active
		for _, gui in state.Guis do
			gui.Enabled = active
		end
		for _, item in state.Beams do
			item.Beam.Enabled = active
		end
		for _, item in state.Streams do
			item.Emitter.Enabled = active
		end
		if state.Light then
			state.Light.Enabled = active
		end
	end
	local hum = state.Hum
	if hum then
		local play = active and near
		if play and not hum.IsPlaying then
			hum:Play()
		elseif not play and hum.IsPlaying then
			hum:Stop()
		end
	end
end

local function add(inst: Instance)
	if portals[inst] then
		return
	end
	local state = {
		Inst = inst,
		Owned = {},
		Guis = {},
		RimRings = {},
		Swirls = {},
		Cores = {},
		Beams = {},
		Streams = {},
		Connections = {},
		Phase = math.random() * 10,
		Charge = 0, -- eased level 0..1
		Hold = false,
		CountdownFrom = nil :: number?,
		CountdownTo = nil :: number?,
		HoldFullUntil = 0,
		Flash = 0,
	}
	portals[inst] = state
	build(state)
	for _, attribute in { "Open", "Sealed", "Place" } do
		table.insert(state.Connections, inst:GetAttributeChangedSignal(attribute):Connect(function()
			build(state)
		end))
	end
	-- The surface may stream in after the gate (or be swapped by an edit).
	table.insert(state.Connections, inst.DescendantAdded:Connect(function(child)
		if child.Name == SURFACE_NAME and child:IsA("BasePart") and state.Surface ~= child then
			build(state)
		end
	end))
end

local function remove(inst: Instance)
	local state = portals[inst]
	if not state then
		return
	end
	portals[inst] = nil
	for _, connection in state.Connections do
		connection:Disconnect()
	end
	destroy(state)
end

local function checkRange()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, state in portals do
		local surface = state.Surface
		if surface and surface.Parent and not state.Closed then
			local distance = (surface.Position - eye).Magnitude
			setActive(state, distance <= ACTIVE_RANGE, distance <= HUM_RANGE)
		elseif #state.Owned > 0 then
			setActive(state, false, false)
		end
	end
end

-- How charged a portal should be right now (0..1).
local function chargeTarget(state, serverNow: number): number
	if state.Sealed then
		return 0
	end
	if os.clock() < state.HoldFullUntil then
		return 1
	end
	local from, to = state.CountdownFrom, state.CountdownTo
	if from and to then
		local span = math.max(to - from, 0.1)
		return HOLD_CHARGE + (1 - HOLD_CHARGE) * math.clamp((serverNow - from) / span, 0, 1)
	end
	return if state.Hold then HOLD_CHARGE else 0
end

local function animate(dt: number)
	local now = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	for _, state in portals do
		if state.Active then
			local target = chargeTarget(state, serverNow)
			state.Charge += (target - state.Charge) * math.min(1, dt * CHARGE_EASE)
			state.Flash = math.max(0, state.Flash - dt * 2)
			local level, flash = state.Charge, state.Flash
			local slow = if state.Sealed then 0.15 else 1
			local spin = slow * (1 + 2.5 * level)
			for _, swirl in state.Swirls do
				swirl.Angle = (swirl.Angle + swirl.Speed * spin * dt) % 360
				swirl.Frame.Rotation = swirl.Angle
			end
			local t = now + state.Phase
			local pulse = 1 + math.sin(t * 2.1) * (if state.Sealed then 0.02 else 0.08)
			local coreScale = pulse * (1 + 0.45 * level) + flash * 1.5
			for _, core in state.Cores do
				local size = core.Base * coreScale
				core.Frame.Size = UDim2.fromOffset(size, size)
			end
			for _, ring in state.RimRings do
				ring.Frame.BackgroundTransparency = math.max(0, ring.Alpha - 0.3 * level - 0.3 * flash)
			end
			for _, gui in state.Guis do
				-- Charge adds colour (rim ring, beams, stream) more than light, so a full gate keeps its zone hue.
				gui.Brightness = 1.6 + 0.5 * level + 1.5 * flash
			end
			for _, item in state.Beams do
				item.Beam.Transparency = NumberSequence.new(math.max(0, item.Alpha - 0.35 * level))
			end
			for _, item in state.Streams do
				item.Emitter.Rate = item.Rate * (1 + 2 * level)
			end
			local light = state.Light
			if light then
				light.Brightness = state.LightBase * (1 + math.sin(t * 1.4) * 0.25) * (1 + 1.0 * level) + flash * 6
			end
			local hum = state.Hum
			if hum and state.HumSpeed then
				hum.PlaybackSpeed = state.HumSpeed * (1 + 0.12 * level)
				hum.Volume = 0.28 * (1 + 0.6 * level)
			end
		end
	end
end

-- Charge sources ------------------------------------------------------------------------------------------------------

local function portalOfPrompt(prompt: ProximityPrompt)
	for inst, state in portals do
		if prompt:IsDescendantOf(inst) then
			return state
		end
	end
	return nil
end

-- The gate for a Place nearest to the player (a Place can have more than one gate in view).
local function portalForPlace(placeKey: any)
	if typeof(placeKey) ~= "string" then
		return nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local best, bestDistance = nil, math.huge
	for _, state in portals do
		if state.Place == placeKey and state.Surface then
			local distance = if root and root:IsA("BasePart") then (state.Surface.Position - root.Position).Magnitude else 0
			if distance < bestDistance then
				best, bestDistance = state, distance
			end
		end
	end
	return best
end

local function onZoneEvent(event: string, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local state = portalForPlace(payload.PlaceKey)
	if not state then
		return
	end
	if event == "Countdown" then
		local startsAt = tonumber(payload.StartsAt)
		if startsAt then
			state.CountdownFrom = workspace:GetServerTimeNow()
			state.CountdownTo = startsAt
		end
	elseif event == "CountdownEnded" or event == "Failed" then
		state.CountdownFrom = nil
		state.CountdownTo = nil
	elseif event == "Teleporting" then
		state.CountdownFrom = nil
		state.CountdownTo = nil
		state.HoldFullUntil = os.clock() + 3
		state.Flash = 1
		if state.Burst and state.Active then
			state.Burst:Emit(VfxQuality.pick(60, 40, 24))
		end
	end
end


-- Beacons -----------------------------------------------------------------------------------------------------------------

local BEACON_TAG = "PortalBeacon"
local BEACON_HEIGHT = 180
local BEACON_TEXTURE = "rbxassetid://96209249526060" -- G's smoke: soft puffs scrolling up the core
local BEACON_INTERVAL = 0.1

local beacons: { [Instance]: any } = {}

local function beaconPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- The gate a beacon belongs to (its ancestor), if any.
local function beaconGate(inst: Instance): Instance?
	local node = inst.Parent
	while node and node ~= workspace do
		if CollectionService:HasTag(node, PORTAL_TAG) or CollectionService:HasTag(node, GATE_TAG) then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function beaconPlace(inst: Instance): string?
	local place = inst:GetAttribute("Place")
	if typeof(place) == "string" and place ~= "" then
		return place
	end
	local gate = beaconGate(inst)
	return if gate then placeOf(gate) else nil
end

-- The gate state (PortalVfx) for this beacon: its ancestor gate, else any gate of the same Place.
local function gateStateOf(beacon): any
	local gate = beaconGate(beacon.Inst)
	if gate and portals[gate] then
		return portals[gate]
	end
	for _, state in portals do
		if beacon.Place and state.Place == beacon.Place then
			return state
		end
	end
	return nil
end

-- (open, sealed) for a beacon: its own attributes, else its gate's.
local function beaconStatus(beacon): (boolean, boolean)
	local inst = beacon.Inst
	local gate = gateStateOf(beacon)
	local gateInst = gate and gate.Inst
	local open = inst:GetAttribute("Open") ~= false and not (gateInst and gateInst:GetAttribute("Open") == false)
	local sealed = inst:GetAttribute("Sealed") == true or (gateInst ~= nil and gateInst:GetAttribute("Sealed") == true)
	return open, sealed
end

local function destroyBeacon(beacon)
	for _, inst in beacon.Owned do
		inst:Destroy()
	end
	beacon.Owned = {}
	beacon.Beams = {}
	beacon.Ring = nil
end

local function buildBeacon(beacon)
	destroyBeacon(beacon)
	local inst = beacon.Inst
	local part = beaconPart(inst)
	beacon.Part = part
	beacon.Place = beaconPlace(inst)
	local open, sealed = beaconStatus(beacon)
	beacon.Open, beacon.Sealed = open, sealed
	if not part or not open then
		return
	end
	local override = inst:GetAttribute("Color")
	local color = if sealed
		then SEALED_COLOR
		elseif typeof(override) == "Color3" then override
		else ZoneInfo.color(beacon.Place)
	local height = inst:GetAttribute("Height")
	height = if typeof(height) == "number" and height > 10 then height else BEACON_HEIGHT
	local foot = part.Position

	local function point(name: string, position: Vector3): Attachment
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Parent = part
		attachment.WorldCFrame = CFrame.new(position) -- world-aligned: +Y is up whatever the part's rotation
		table.insert(beacon.Owned, attachment)
		return attachment
	end
	local bottom = point("BeaconFoot", foot)
	local top = point("BeaconTop", foot + Vector3.new(0, height, 0))

	-- { width at the foot, width at the top, transparency keypoints, textured }
	local layers = {
		{ 4, 2.5, { { 0, 0.1 }, { 0.7, 0.35 }, { 1, 1 } }, true },
		{ VfxQuality.pick(14, 12, 10), 8, { { 0, 0.7 }, { 0.6, 0.85 }, { 1, 1 } }, false },
	}
	for _, layer in layers do
		local beam = Instance.new("Beam")
		beam.Name = "BeaconBeam"
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 1
		beam.Width0 = layer[1]
		beam.Width1 = layer[2]
		beam.Color = ColorSequence.new(tone(color, 0.45), color)
		if layer[4] then
			beam.Texture = BEACON_TEXTURE
			beam.TextureMode = Enum.TextureMode.Wrap
			beam.TextureLength = 24
			beam.TextureSpeed = if sealed then 0 else 0.35
		end
		local base = {}
		for _, key in layer[3] do
			-- A sealed pillar is fainter.
			table.insert(base, { key[1], if sealed then math.min(1, key[2] + 0.35) else key[2] })
		end
		beam.Parent = part
		table.insert(beacon.Owned, beam)
		table.insert(beacon.Beams, { Beam = beam, Keys = base })
	end

	if not sealed then
		local motes = point("BeaconMotes", foot + Vector3.new(0, height * 0.82, 0))
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "BeaconMotes"
		emitter.Texture = softDot()
		emitter.Rate = VfxQuality.pick(4, 3, 1.5)
		emitter.Lifetime = NumberRange.new(4, 6)
		emitter.Speed = NumberRange.new(2, 4)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.SpreadAngle = Vector2.new(25, 25)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.3, 1.6),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Color = ColorSequence.new(tone(color, 0.5))
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Parent = motes
		table.insert(beacon.Owned, emitter)
	end

	if inst:GetAttribute("Ring") ~= false then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { inst }
		local gate = beaconGate(inst)
		if gate then
			table.insert(exclude, gate) -- an anchor above the arch must not ring the arch itself
		end
		if player.Character then
			table.insert(exclude, player.Character)
		end
		params.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(foot + Vector3.new(0, 1, 0), Vector3.new(0, -200, 0), params)
		local ground = if hit then hit.Position else foot
		local ringSize = inst:GetAttribute("RingSize")
		ringSize = if typeof(ringSize) == "number" and ringSize > 1 then ringSize else 16
		local ring = Instance.new("Part")
		ring.Name = "BeaconRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.2, ringSize, ringSize)
		ring.CFrame = CFrame.new(ground + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Transparency = if sealed then 0.85 else 0.6
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.Parent = part
		table.insert(beacon.Owned, ring)
		beacon.Ring = ring
		beacon.RingAlpha = ring.Transparency
	end
end

local function addBeacon(inst: Instance)
	if beacons[inst] then
		return
	end
	local beacon = { Inst = inst, Owned = {}, Beams = {}, Phase = math.random() * 10, Connections = {} }
	beacons[inst] = beacon
	buildBeacon(beacon)
	for _, attribute in { "Place", "Open", "Sealed", "Color", "Height", "Ring", "RingSize" } do
		table.insert(beacon.Connections, inst:GetAttributeChangedSignal(attribute):Connect(function()
			buildBeacon(beacon)
		end))
	end
end

local function removeBeacon(inst: Instance)
	local beacon = beacons[inst]
	if not beacon then
		return
	end
	beacons[inst] = nil
	for _, connection in beacon.Connections do
		connection:Disconnect()
	end
	destroyBeacon(beacon)
end

local function animateBeacons()
	local now = os.clock()
	local clock = Lighting.ClockTime
	local night = if clock < 6 or clock > 18.5 then 1.4 else 1
	for _, beacon in beacons do
		-- The gate's Open / Sealed can change after the beacon was built (PortalPanel seals locally).
		local open, sealed = beaconStatus(beacon)
		if open ~= beacon.Open or sealed ~= beacon.Sealed then
			buildBeacon(beacon)
		end
		if beacon.Open and #beacon.Beams > 0 then
			local gate = gateStateOf(beacon)
			local charge = if gate then gate.Charge or 0 else 0
			local flash = if gate then gate.Flash or 0 else 0
			local pulse = 1 + math.sin(now * 1.2 + beacon.Phase) * (if beacon.Sealed then 0.03 else 0.12)
			local intensity = pulse * night * (1 + 0.8 * charge + 1.5 * flash)
			for _, item in beacon.Beams do
				local keys = {}
				for _, key in item.Keys do
					local alpha = 1 - (1 - key[2]) * intensity
					table.insert(keys, NumberSequenceKeypoint.new(key[1], math.clamp(alpha, 0, 1)))
				end
				item.Beam.Transparency = NumberSequence.new(keys)
			end
			if beacon.Ring then
				beacon.Ring.Transparency = math.clamp(1 - (1 - beacon.RingAlpha) * intensity, 0, 1)
			end
		end
	end
end

-- Start -----------------------------------------------------------------------------------------------------------------

function PortalVfx.Start(registry: any?)
	if started then
		return
	end
	started = true
	for _, tag in { PORTAL_TAG, GATE_TAG } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
	end
	CollectionService:GetInstanceAddedSignal(BEACON_TAG):Connect(addBeacon)
	CollectionService:GetInstanceRemovedSignal(BEACON_TAG):Connect(removeBeacon)
	for _, inst in CollectionService:GetTagged(BEACON_TAG) do
		addBeacon(inst)
	end
	VfxQuality.Changed:Connect(function()
		for _, state in portals do
			build(state)
		end
		for _, beacon in beacons do
			buildBeacon(beacon)
		end
	end)

	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, who)
		if who == player and prompt.Name == PORTAL_PROMPT then
			local state = portalOfPrompt(prompt)
			if state then
				state.Hold = true
			end
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt, who)
		if who == player and prompt.Name == PORTAL_PROMPT then
			local state = portalOfPrompt(prompt)
			if state then
				state.Hold = false
			end
		end
	end)
	local party = if typeof(registry) == "table" then registry.PartyController else nil
	if party and party.ZoneEvent then
		party.ZoneEvent:Connect(onZoneEvent)
	end

	local frameAcc, checkAcc, beaconAcc = 0, CHECK_INTERVAL, 0
	RunService.Heartbeat:Connect(function(dt)
		beaconAcc += dt
		if beaconAcc >= BEACON_INTERVAL then
			beaconAcc = 0
			animateBeacons()
		end
		checkAcc += dt
		if checkAcc >= CHECK_INTERVAL then
			checkAcc = 0
			checkRange()
		end
		frameAcc += dt
		local step = 1 / VfxQuality.rate()
		if frameAcc >= step then
			animate(frameAcc)
			frameAcc = 0
		end
	end)
end

return PortalVfx
