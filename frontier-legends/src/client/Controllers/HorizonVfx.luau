-- Horizon effects (C). Client-only scenery life for the hub's horizon dressing (G's Horizon_* models). Everything is
-- driven by anchors G placed, so this runs in any Place and does nothing where there are none.
--
-- Anchor contract (G, models/town/horizon/Horizon.json "vfx"):
--   * An invisible anchored part tagged HorizonVfx, attribute Effect = Aurora | SnowPlume | Canopy | Spores | Fireflies |
--     LightShaft | Waterfall | Clouds | Birds | VolcanoGlow | Smoke | Runes | Glint | Lightning; optional Side and Color
--     (Color3; else a default per effect). Its size is the emitter volume or the beam span; beams run between its -X and
--     +X faces (Waterfall: Attachments Top and Bottom). Canopy / VolcanoGlow / Runes pulse the Neon parts of the same
--     model named MoonwoodGlow / LavaGlow / RuneGlyphs (Runes: only those inside the anchor's box) and the anchor's
--     PointLight (Runes get a dim teal one).
--   * Waterfall options (attributes): WaterSheet = false leaves out our falling water where a model already has its own
--     (mist, spray, cloud and sound stay); SoundVolume (default 0.35) and SoundFar (studs, default NEAR_RANGE).
--   * Floating islands: Models tagged HorizonBob (optional Amplitude, studs, default 4; Period, s, default 9), moved with
--     PivotTo from the one loop (no physics).
--   * All horizon models are ModelStreamingMode Persistent.
--   * Glint: a sun flash on the citadel keep by day (one Spark particle, 0 -> 30 -> 0 studs in 0.4 s, every 6-12 s).
--   * Lightning: ONE straight vertical bolt between G's Top and Bottom attachments (owner's rule: never forked, branched
--     or crossing; up to 3 chained segments jitter at most 15 studs sideways), 0.15 s with a faint sky flash (a local
--     ColorCorrection), every 40-90 s at dusk and night (its 3 beams only exist for 0.15 s).
-- Plus a shooting star at dusk and night (one every 25-60 s; Low 60-120 s), placed in front of the camera.
--
-- Budget (owner-approved plan): High <= 600 live particles / 20 emitters / 24 beams, Med 350 / 14 / 16, Low 150 / 8 / 10.
-- G's 19 anchors use, on High, 7 emitters (~350 particles alive), 11 beams, 4 lights; on Low 4 emitters (~90), 5 beams,
-- no lights, no light shafts, a still aurora and at most 3 bobbing islands (the nearest to the camera). Waterfalls
-- within NEAR_RANGE (the sky islands just behind the castle, 230-330 studs from the plaza) add a close-up set (its sound
-- follows distance only); with 3 near falls High peaks at 16 emitters (~490), 20 beams, 3 sounds.
-- Pausing (checked twice a second): an anchor is off past MAX_RANGE or well behind the camera; everything is off
-- indoors (inside a part tagged Indoor, or a roof within 20 studs over the camera) and until the arrival screen is gone
-- (Player attribute ClientReady). Emitters switch with Enabled, so particles already out finish (no pop).
-- One Heartbeat loop at VfxQuality.rate() (30 / 15 / 10 Hz). Shapes: soft dots, beams, chevron birds (no crosses).
-- Checked in Studio: a FaceCamera-off beam spreads its width along the attachments' Y axis (so the aurora's Y is the
-- part's Y), and a positive TextureSpeed moves the texture from Attachment0 toward Attachment1 (waterfalls run Top ->
-- Bottom, i.e. downhill), and the aurora texture needs AURORA_FLIP to stand its bright edge at the bottom.
-- Started by EffectsController:Start (ClientBootstrap is frozen).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

local HORIZON_TAG = "HorizonVfx"
local BOB_TAG = "HorizonBob"
local INDOOR_TAG = "Indoor"
-- G's textures (white on transparent, tinted here).
local TEX = {
	Aurora = "rbxassetid://125014813475082", -- G v2: rays, bright lower edge, top 30% and U ends fade (scrolling: soft gaps)
	Waterfall = "rbxassetid://127950553402297", -- 512x128, streaks along U
	Smoke = "rbxassetid://96209249526060", -- G (Image assets; verified on ParticleEmitters 2026-12-16)
	Mote = "rbxassetid://139439831728073",
	Spark = "rbxassetid://128814421242578",
}
local GLOW_PARTS = { Canopy = "MoonwoodGlow", VolcanoGlow = "LavaGlow", Runes = "RuneGlyphs" }
local DEFAULT_COLORS = {
	Aurora = Color3.fromRGB(90, 255, 170),
	SnowPlume = Color3.fromRGB(245, 248, 255),
	Canopy = Color3.fromRGB(150, 236, 220),
	Spores = Color3.fromRGB(190, 255, 220),
	Fireflies = Color3.fromRGB(255, 240, 150),
	LightShaft = Color3.fromRGB(255, 236, 190),
	Waterfall = Color3.fromRGB(230, 245, 255),
	Clouds = Color3.fromRGB(250, 250, 255),
	Birds = Color3.fromRGB(44, 44, 54),
	VolcanoGlow = Color3.fromRGB(255, 140, 60),
	Smoke = Color3.fromRGB(150, 140, 140),
	Runes = Color3.fromRGB(80, 236, 214),
	Glint = Color3.fromRGB(255, 240, 200),
	Lightning = Color3.fromRGB(225, 235, 255),
}
local MAX_RANGE = 4000 -- the horizon sits 700-2600 studs out; this only drops it when far outside the hub
local NEAR_RANGE = 650 -- closer than this a waterfall adds its close-up detail (the near islands sit 150-400 studs out)
local WATER_SOUND = "rbxassetid://9120550276" -- ProSoundEffects "Waterfall Cu 2" (Creator Store, licensed), 55.6 s loop
local CHECK_INTERVAL = 0.5
local CEILING_RAY = 20
local READY_TIMEOUT = 45 -- treat the arrival screen as gone after this, in case ClientReady never comes
local WATERFALL_SPEED = 1.2 -- texture lengths per second, Top -> Bottom (checked in Play: runs downhill)
local AURORA_BRIGHTNESS = 4
local AURORA_FLIP = true -- checked in Play: puts the texture's bright edge at the bottom (rays rising from it)
local WHITE = Color3.new(1, 1, 1)
local MIST = Color3.fromRGB(226, 232, 238) -- a touch under white so sunlit mist stays below the Bloom threshold
local BLACK = Color3.new(0, 0, 0)

local HorizonVfx = {}

local anchors: { [Instance]: any } = {}
local bobs: { [Instance]: any } = {}
local bobOrder: { any } = {} -- nearest island first (re-sorted every few seconds): on Low only the first few bob
local nextBobSort = 0
local started = false
local player = Players.LocalPlayer
local rng = Random.new()
local startedAt = os.clock()
local allOff = true
local holder: Folder? = nil

local function tone(color: Color3, amount: number): Color3
	return if amount >= 0 then color:Lerp(WHITE, amount) else color:Lerp(BLACK, -amount)
end

local function seq(points: { { number } }): NumberSequence
	local keys = {}
	for _, p in points do
		table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(keys)
end

local function range(a: number, b: number): number
	return rng:NextNumber(a, b)
end

local function rateScale(): number
	return VfxQuality.pick(1, 0.6, 0.3)
end

-- 0 by day, 1 at night, ramping over dusk (16-19) and dawn (5-7).
local function nightness(): number
	local clock = Lighting.ClockTime
	if clock >= 19 or clock < 5 then
		return 1
	elseif clock >= 16 then
		return (clock - 16) / 3
	elseif clock < 7 then
		return 1 - (clock - 5) / 2
	end
	return 0
end

local function getHolder(): Folder
	if holder and holder.Parent then
		return holder
	end
	local folder = Instance.new("Folder")
	folder.Name = "HorizonVfxLocal"
	folder.Parent = workspace
	holder = folder
	return folder
end

local function localPart(name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	return part
end

-- Building blocks ---------------------------------------------------------------------------------------------------

local function own(a, inst: Instance): any
	table.insert(a.Owned, inst)
	return inst
end

local function attach(a, part: BasePart, cframe: CFrame, name: string?): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name or "HorizonPoint"
	attachment.CFrame = cframe
	attachment.Parent = part
	return own(a, attachment)
end

local function emitter(a, parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightInfluence = 0
	e.Enabled = false
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	own(a, e)
	table.insert(a.Emitters, { Emitter = e, Rate = e.Rate })
	return e
end

local function beam(a, att0: Attachment, att1: Attachment, props: { [string]: any }): Beam
	local b = Instance.new("Beam")
	b.Attachment0 = att0
	b.Attachment1 = att1
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Enabled = false
	for key, value in props do
		(b :: any)[key] = value
	end
	b.Parent = att0.Parent
	own(a, b)
	table.insert(a.Beams, b)
	return b
end

-- Moves the item just made into the anchor's close-up set (on only within NEAR_RANGE).
local function nearOnly(a, kind: string)
	local list = if kind == "Emitter" then a.Emitters else a.Beams
	local item = table.remove(list)
	table.insert(a.Near, { Kind = kind, Item = item })
end

-- The anchor's own PointLight (G's), or a new one; nil on Low (lights off).
local function light(a, part: BasePart, make: { Range: number, Brightness: number }?): PointLight?
	local found = part:FindFirstChildWhichIsA("PointLight")
	if VfxQuality.tier() == "Low" then
		if found then
			found.Enabled = false
		end
		return nil
	end
	if not found and make then
		local new = Instance.new("PointLight")
		new.Range = make.Range
		new.Brightness = make.Brightness
		new.Color = a.Color
		new.Shadows = false
		new.Parent = part
		own(a, new)
		found = new
	end
	if found then
		a.Light = found
		a.LightBase = a.LightBase or found.Brightness
		found.Shadows = false
	end
	return found
end

-- The Neon parts this anchor pulses: named parts in its model (Runes: inside the anchor's box too).
local function findGlows(a, part: BasePart)
	local name = GLOW_PARTS[a.Effect]
	local model = part:FindFirstAncestorOfClass("Model")
	if not name or not model then
		return
	end
	local inBox = a.Effect == "Runes"
	local half = part.Size / 2 + Vector3.new(6, 6, 6)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and string.sub(d.Name, 1, #name) == name then
			local keep = true
			if inBox then
				local p = part.CFrame:PointToObjectSpace(d.Position)
				keep = math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z
			end
			if keep then
				table.insert(a.Glows, { Part = d, Color = d.Color })
			end
		end
	end
end

local function setGlow(a, intensity: number)
	for _, glow in a.Glows do
		if glow.Part.Parent then
			glow.Part.Color = glow.Color:Lerp(BLACK, math.clamp(1 - intensity, 0, 0.85))
		end
	end
	if a.Light and a.LightBase then
		a.Light.Brightness = a.LightBase * intensity
	end
end

-- Effects: build(a, part) sets things up; a.Update(a, t, dt) animates (optional). ------------------------------------

local EFFECTS = {}

-- Faces of the part along X (the span of a beam).
local function spanPoints(a, part: BasePart, yAxis: Vector3): (Attachment, Attachment)
	local half = part.Size.X / 2
	local a0 = attach(a, part, CFrame.fromMatrix(Vector3.new(-half, 0, 0), Vector3.xAxis, yAxis), "SpanA")
	local a1 = attach(a, part, CFrame.fromMatrix(Vector3.new(half, 0, 0), Vector3.xAxis, yAxis), "SpanB")
	return a0, a1
end

function EFFECTS.Aurora(a, part: BasePart)
	-- A curtain: FaceCamera off; the width runs along the attachments' Y, so Y = the part's Y stands it upright.
	local up = if AURORA_FLIP then -Vector3.yAxis else Vector3.yAxis
	local a0, a1 = spanPoints(a, part, up)
	a.Base0, a.Base1 = a0.CFrame, a1.CFrame
	a.Ends = { a0, a1 }
	local tier = VfxQuality.tier()
	local height = part.Size.Y
	local fade = seq({ { 0, 1 }, { 0.12, 0.45 }, { 0.5, 0.3 }, { 0.88, 0.45 }, { 1, 1 } })
	local second = tone(a.Color:Lerp(Color3.fromRGB(150, 120, 255), 0.55), 0.1)
	local layers = if tier == "High" then { { 1, 0.05, 0 }, { 0.7, -0.08, 0.02 } } else { { 1, 0.05, 0 } }
	a.Curtains = {}
	for i, layer in layers do
		local b = beam(a, a0, a1, {
			Name = "Aurora",
			Texture = TEX.Aurora,
			TextureMode = Enum.TextureMode.Wrap,
			TextureLength = height * 2 * layer[1] + i * 37,
			TextureSpeed = if tier == "Low" then 0 else layer[2],
			FaceCamera = false,
			-- 2,000+ studs out the Atmosphere haze washes a plain beam out; checked in Play at night.
			Brightness = AURORA_BRIGHTNESS,
			Segments = if tier == "Low" then 8 else 24,
			Width0 = height * layer[1],
			Width1 = height * layer[1],
			CurveSize0 = part.Size.X * 0.3,
			CurveSize1 = part.Size.X * 0.3,
			Transparency = fade,
			Color = ColorSequence.new(a.Color, second),
			ZOffset = layer[3],
		})
		table.insert(a.Curtains, b)
	end
	a.Second = second
	if tier == "Low" then
		return
	end
	a.Update = function(self, t: number)
		-- Sway: turn both ends about the vertical (their Y), which bends the curtain into a slow S.
		local s0 = math.sin(t * 0.07 + self.Phase) * 0.28
		local s1 = math.sin(t * 0.09 + self.Phase * 1.7) * 0.28
		-- Swing the ends about the vertical, so the curtain folds toward and away from the viewer.
		self.Ends[1].CFrame = self.Base0 * CFrame.Angles(0, s0, 0)
		self.Ends[2].CFrame = self.Base1 * CFrame.Angles(0, s1, 0)
		if VfxQuality.tier() == "High" and t >= (self.NextColor or 0) then
			self.NextColor = t + 0.25
			local k = (math.sin(t * 0.05 + self.Phase) + 1) / 2
			local mid = self.Color:Lerp(self.Second, k)
			for _, b in self.Curtains do
				b.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, self.Color),
					ColorSequenceKeypoint.new(0.5, mid),
					ColorSequenceKeypoint.new(1, self.Second),
				})
			end
		end
	end
end

function EFFECTS.SnowPlume(a, part: BasePart)
	emitter(a, part, {
		Name = "SnowPlume",
		Texture = TEX.Smoke,
		Shape = Enum.ParticleEmitterShape.Box,
		EmissionDirection = Enum.NormalId.Right, -- spindrift streams off towards the part's +X
		Rate = math.max(2, 6 * rateScale()),
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(25, 45),
		SpreadAngle = Vector2.new(8, 8),
		Acceleration = Vector3.new(0, -2, 0),
		Drag = 0.4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-12, 12),
		Size = seq({ { 0, 14 }, { 0.4, 40 }, { 1, 70 } }),
		Transparency = seq({ { 0, 1 }, { 0.15, 0.35 }, { 1, 1 } }),
		Color = ColorSequence.new(a.Color),
		LightEmission = 0.2,
		LightInfluence = 0.6,
	})
end

function EFFECTS.Canopy(a, part: BasePart)
	findGlows(a, part)
	light(a, part, nil)
	a.Period = range(4, 6)
	a.Update = function(self, t: number)
		setGlow(self, 0.78 + 0.22 * math.sin(t * 2 * math.pi / self.Period + self.Phase))
	end
end

function EFFECTS.Spores(a, part: BasePart)
	emitter(a, part, {
		Name = "Spores",
		Texture = TEX.Mote,
		Shape = Enum.ParticleEmitterShape.Box,
		EmissionDirection = Enum.NormalId.Top,
		Rate = math.max(3, 12 * rateScale()),
		Lifetime = NumberRange.new(10, 16),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(40, 40),
		Size = seq({ { 0, 0 }, { 0.2, 6 }, { 0.8, 5 }, { 1, 0 } }),
		Transparency = seq({ { 0, 1 }, { 0.2, 0.2 }, { 0.8, 0.3 }, { 1, 1 } }),
		Color = ColorSequence.new(a.Color),
		LightEmission = 1,
	})
end

function EFFECTS.Fireflies(a, part: BasePart)
	emitter(a, part, {
		Name = "Fireflies",
		Texture = TEX.Mote,
		Shape = Enum.ParticleEmitterShape.Box,
		Rate = math.max(3, 10 * rateScale()),
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new(2.4),
		-- A few blinks over a life.
		Transparency = seq({
			{ 0, 1 },
			{ 0.1, 0.1 },
			{ 0.2, 0.8 },
			{ 0.35, 0.1 },
			{ 0.5, 0.9 },
			{ 0.65, 0.2 },
			{ 0.8, 0.7 },
			{ 1, 1 },
		}),
		Color = ColorSequence.new(a.Color),
		LightEmission = 1,
	})
	a.Update = function(self)
		-- Strongest at dusk and night.
		local item = self.Emitters[1]
		if item then
			item.Emitter.Rate = item.Rate * (0.25 + 0.75 * nightness())
		end
	end
end

function EFFECTS.LightShaft(a, part: BasePart)
	if VfxQuality.tier() == "Low" then
		return
	end
	local a0, a1 = spanPoints(a, part, Vector3.yAxis)
	local width = part.Size.Y
	local shaft = beam(a, a0, a1, {
		Name = "LightShaft",
		FaceCamera = true,
		Segments = 1,
		Width0 = width,
		Width1 = width * 0.6,
		Transparency = seq({ { 0, 1 }, { 0.2, 0.84 }, { 0.75, 0.88 }, { 1, 1 } }),
		Color = ColorSequence.new(a.Color),
	})
	a.Update = function(self, t: number)
		-- A slow breath, gone at night.
		local day = 1 - nightness()
		local alpha = 0.84 + 0.06 * math.sin(t * 0.2 + self.Phase)
		local strength = math.clamp(day, 0, 1)
		local mid = 1 - (1 - alpha) * strength
		shaft.Transparency = seq({ { 0, 1 }, { 0.2, mid }, { 0.75, math.min(1, mid + 0.04) }, { 1, 1 } })
	end
end

-- Far: a scrolling sheet and a little mist. Near (NEAR_RANGE, for the islands just behind the wall): a third sheet
-- layer, spray at the lip, a mist cloud where the water dissolves and a faint water sound (no rainbow: the owner
-- found it too much). The close-up set costs, per near waterfall on High, 2 emitters (~40 particles), 1 beam, 1 sound.
function EFFECTS.Waterfall(a, part: BasePart)
	local top = part:FindFirstChild("Top")
	local bottom = part:FindFirstChild("Bottom")
	if not (top and top:IsA("Attachment")) then
		top = attach(a, part, CFrame.new(0, part.Size.Y / 2, 0), "Top")
	end
	if not (bottom and bottom:IsA("Attachment")) then
		bottom = attach(a, part, CFrame.new(0, -part.Size.Y / 2, 0), "Bottom")
	end
	local topAtt, bottomAtt = top :: Attachment, bottom :: Attachment
	local tier = VfxQuality.tier()
	local width = part.Size.X
	-- { width share, scroll share, body transparency, near only }
	local layers = { { 1, 1, 0.35, false }, { 0.55, 1.45, 0.15, false }, { 1.25, 0.7, 0.6, true } }
	if part:GetAttribute("WaterSheet") == false then
		layers = {}
	end
	for i, layer in layers do
		if tier == "High" or i == 1 or (tier == "Med" and layer[4]) then
			beam(a, topAtt, bottomAtt, {
				Name = "Waterfall",
				Texture = TEX.Waterfall,
				TextureMode = Enum.TextureMode.Wrap,
				TextureLength = width * 4 * layer[1],
				TextureSpeed = WATERFALL_SPEED * layer[2],
				FaceCamera = true,
				Segments = 1,
				Width0 = width * 0.8 * layer[1],
				Width1 = width * 1.15 * layer[1],
				-- Thins out towards the bottom: the water dissolves into the mist there.
				Transparency = seq({ { 0, 0.5 }, { 0.12, layer[3] }, { 0.78, layer[3] }, { 1, 1 } }),
				Color = ColorSequence.new(a.Color),
				LightEmission = 0.5,
				LightInfluence = 0.5,
				ZOffset = (i - 1) * 0.05,
			})
			if layer[4] then
				nearOnly(a, "Beam")
			end
		end
	end
	-- Where it dissolves: a mist point a little above the bottom.
	local mistAt = attach(a, part, part.CFrame:ToObjectSpace(CFrame.new(bottomAtt.WorldPosition:Lerp(topAtt.WorldPosition, 0.12))), "Mist")
	if tier ~= "Low" then
		emitter(a, mistAt, {
			Name = "WaterfallMist",
			Texture = TEX.Smoke,
			EmissionDirection = Enum.NormalId.Top,
			Rate = 6 * rateScale(),
			Lifetime = NumberRange.new(2, 3),
			Speed = NumberRange.new(4, 8),
			SpreadAngle = Vector2.new(70, 70),
			Size = seq({ { 0, width * 0.6 }, { 1, width * 1.6 } }),
			Transparency = seq({ { 0, 0.65 }, { 1, 1 } }),
			Color = ColorSequence.new(MIST),
			LightInfluence = 1,
		})
	end
	-- Close-up: a slow, wide mist cloud hanging there.
	emitter(a, mistAt, {
		Name = "WaterfallCloud",
		Texture = TEX.Smoke,
		Shape = Enum.ParticleEmitterShape.Sphere,
		Rate = VfxQuality.pick(4, 3, 1.5),
		Lifetime = NumberRange.new(4, 6),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-6, 6),
		Size = seq({ { 0, width * 1.2 }, { 1, width * 3.2 } }),
		-- Stacked in full sun this blooms into a white blob (checked in Play from the Viewpoint): kept thin and grey-white.
		Transparency = seq({ { 0, 1 }, { 0.25, 0.78 }, { 1, 1 } }),
		Color = ColorSequence.new(MIST),
		LightInfluence = 1,
	})
	nearOnly(a, "Emitter")
	-- Close-up: spray thrown off the lip.
	if tier ~= "Low" then
		emitter(a, topAtt, {
			Name = "WaterfallSpray",
			Texture = TEX.Mote,
			Rate = VfxQuality.pick(14, 8, 0),
			Lifetime = NumberRange.new(1, 1.6),
			Speed = NumberRange.new(6, 12),
			SpreadAngle = Vector2.new(35, 35),
			EmissionDirection = Enum.NormalId.Bottom,
			Acceleration = Vector3.new(0, -30, 0),
			Size = seq({ { 0, width * 0.15 }, { 1, width * 0.4 } }),
			Transparency = seq({ { 0, 0.3 }, { 1, 1 } }),
			Color = ColorSequence.new(WHITE),
			LightInfluence = 0.6,
		})
		nearOnly(a, "Emitter")
	end
	-- Close-up: a faint water sound at the mist.
	local sound = Instance.new("Sound")
	sound.Name = "WaterfallSound"
	sound.SoundId = WATER_SOUND
	sound.Looped = true
	local volume, far = part:GetAttribute("SoundVolume"), part:GetAttribute("SoundFar")
	sound.Volume = if typeof(volume) == "number" then math.clamp(volume, 0, 2) else 0.35
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 40
	sound.RollOffMaxDistance = if typeof(far) == "number" then math.clamp(far, 41, NEAR_RANGE) else NEAR_RANGE
	local group = game:GetService("SoundService"):FindFirstChild("FrontierSfx")
	if group and group:IsA("SoundGroup") then
		sound.SoundGroup = group
	end
	sound.Parent = mistAt
	own(a, sound)
	table.insert(a.Near, { Kind = "Sound", Item = sound })
end

function EFFECTS.Clouds(a, part: BasePart)
	local count = VfxQuality.pick(5, 4, 3)
	local size = part.Size
	a.Wisps = {}
	for i = 1, count do
		local point = attach(a, part, CFrame.new(), "Wisp")
		local gui = Instance.new("BillboardGui")
		gui.Name = "HorizonWisp"
		local w = size.X * range(0.35, 0.5)
		gui.Size = UDim2.fromScale(w, w * 0.4) -- scale = studs on a BillboardGui
		gui.Adornee = point
		gui.LightInfluence = 1
		gui.Enabled = false
		local image = Instance.new("ImageLabel")
		image.Size = UDim2.fromScale(1, 1)
		image.BackgroundTransparency = 1
		image.Image = TEX.Smoke
		image.ImageColor3 = a.Color
		image.ImageTransparency = range(0.3, 0.5)
		image.Parent = gui
		gui.Parent = point
		own(a, gui)
		table.insert(a.Guis, gui)
		table.insert(a.Wisps, {
			Point = point,
			Radius = size.X * range(0.36, 0.5),
			Height = range(-0.3, 0.3) * size.Y,
			Angle = (i / count) * 2 * math.pi + range(-0.4, 0.4),
			Speed = (2 * math.pi / range(90, 140)) * (if i % 2 == 0 then -1 else 1),
		})
	end
	a.Update = function(self, t: number, dt: number)
		for i, wisp in self.Wisps do
			wisp.Angle += wisp.Speed * dt
			local y = wisp.Height + math.sin(t * 0.1 + i) * 2
			wisp.Point.Position = Vector3.new(math.cos(wisp.Angle) * wisp.Radius, y, math.sin(wisp.Angle) * wisp.Radius)
		end
	end
end

-- Birds: a chevron flock crossing the anchor's box along X every 40-90 s.
function EFFECTS.Birds(a, part: BasePart)
	local count = VfxQuality.pick(7, 6, 4)
	a.Birds = {}
	a.Wings = {}
	for i = 1, count do
		local bird = { Index = i }
		for side = -1, 1, 2 do
			local wing = localPart("BirdWing", Vector3.new(8, 0.4, 2.4))
			wing.Color = a.Color
			table.insert(a.Wings, wing)
			if side < 0 then
				bird.Left = wing
			else
				bird.Right = wing
			end
		end
		table.insert(a.Birds, bird)
		for _, wing in { bird.Left, bird.Right } do
			own(a, wing)
		end
	end
	a.NextFlight = os.clock() + range(10, 25)
	a.Update = function(self, t: number)
		local flight = self.Flight
		if not flight then
			if t < self.NextFlight then
				return
			end
			local size = part.Size
			local dirSign = if rng:NextNumber() < 0.5 then -1 else 1
			local y = range(-0.35, 0.35) * size.Y
			local z = range(-0.35, 0.35) * size.Z
			flight = {
				From = part.CFrame:PointToWorldSpace(Vector3.new(-dirSign * size.X / 2, y, z)),
				To = part.CFrame:PointToWorldSpace(Vector3.new(dirSign * size.X / 2, y + range(-20, 20), z)),
				Start = t,
				Duration = size.X / range(40, 55),
			}
			self.Flight = flight
			for _, wing in self.Wings do
				wing.Parent = getHolder()
			end
		end
		local k = (t - flight.Start) / flight.Duration
		if k >= 1 then
			self.Flight = nil
			self.NextFlight = t + range(40, 90)
			for _, wing in self.Wings do
				wing.Parent = nil
			end
			return
		end
		local direction = (flight.To - flight.From).Unit
		local lead = flight.From:Lerp(flight.To, k)
		local frame = CFrame.lookAt(lead, lead + direction)
		local parts, cframes = {}, {}
		for _, bird in self.Birds do
			local i = bird.Index - 1
			local rank = math.ceil(i / 2)
			local side = if i % 2 == 0 then 1 else -1
			local offset = Vector3.new(side * rank * 7, math.sin(t * 1.3 + i) * 2, rank * 8) -- +Z is behind the leader
			local body = frame * CFrame.new(offset)
			local flap = math.rad(22 + 20 * math.sin(t * 9 + i * 1.7))
			table.insert(parts, bird.Left)
			table.insert(cframes, body * CFrame.Angles(0, 0, -flap) * CFrame.new(-4, 0, 0))
			table.insert(parts, bird.Right)
			table.insert(cframes, body * CFrame.Angles(0, 0, flap) * CFrame.new(4, 0, 0))
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	a.OnHide = function(self)
		self.Flight = nil
		self.NextFlight = os.clock() + range(20, 40)
		for _, wing in self.Wings do
			wing.Parent = nil
		end
	end
end

function EFFECTS.VolcanoGlow(a, part: BasePart)
	findGlows(a, part)
	light(a, part, nil)
	a.Period = range(3, 5)
	a.Update = function(self, t: number)
		local s = math.sin(t * 2 * math.pi / self.Period + self.Phase)
		setGlow(self, 0.75 + 0.25 * s + 0.05 * math.sin(t * 7.3))
	end
end

function EFFECTS.Smoke(a, part: BasePart)
	emitter(a, part, {
		Name = "VolcanoSmoke",
		Texture = TEX.Smoke,
		Shape = Enum.ParticleEmitterShape.Box,
		EmissionDirection = Enum.NormalId.Top,
		Rate = math.max(1.5, 4 * rateScale()),
		Lifetime = NumberRange.new(10, 14),
		Speed = NumberRange.new(8, 14),
		SpreadAngle = Vector2.new(12, 12),
		Acceleration = Vector3.new(5, 1, 0), -- drifts east (+X) as it rises
		Drag = 0.2,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-8, 8),
		Size = seq({ { 0, 25 }, { 1, 90 } }),
		Transparency = seq({ { 0, 1 }, { 0.12, 0.4 }, { 1, 1 } }),
		Color = ColorSequence.new(a.Color),
		LightInfluence = 1,
	})
	if VfxQuality.tier() ~= "Low" then
		emitter(a, part, {
			Name = "VolcanoEmbers",
			Texture = TEX.Spark,
			Shape = Enum.ParticleEmitterShape.Box,
			EmissionDirection = Enum.NormalId.Top,
			Rate = VfxQuality.pick(3, 2, 0),
			Lifetime = NumberRange.new(1.5, 3),
			Speed = NumberRange.new(25, 45),
			SpreadAngle = Vector2.new(20, 20),
			Acceleration = Vector3.new(0, -8, 0),
			Size = seq({ { 0, 2.5 }, { 1, 0 } }),
			Transparency = seq({ { 0, 0 }, { 1, 0.6 } }),
			Color = ColorSequence.new(Color3.fromRGB(255, 160, 70), Color3.fromRGB(255, 90, 30)),
			LightEmission = 1,
		})
	end
end

function EFFECTS.Runes(a, part: BasePart)
	findGlows(a, part)
	light(a, part, { Range = 40, Brightness = 0.8 })
	a.NextFlicker = os.clock() + range(2, 6)
	a.FlickerUntil = 0
	a.Update = function(self, t: number)
		local intensity = 0.85 + 0.15 * math.sin(t * 0.8 + self.Phase)
		if t >= self.NextFlicker then
			self.FlickerUntil = t + range(0.3, 0.7)
			self.NextFlicker = t + range(2, 6)
		end
		if t < self.FlickerUntil then
			intensity = 0.3 + 0.7 * rng:NextNumber()
		end
		setGlow(self, intensity)
	end
end

function EFFECTS.Glint(a, part: BasePart)
	-- Not in a.Emitters: it never runs continuously, Update emits one flash at a time.
	local point = attach(a, part, CFrame.new(), "GlintPoint")
	local flash = Instance.new("ParticleEmitter")
	flash.Name = "Glint"
	flash.Texture = TEX.Spark
	flash.Enabled = false
	flash.Rate = 0
	flash.LightEmission = 1
	flash.LightInfluence = 0
	flash.LockedToPart = true
	flash.Speed = NumberRange.new(0)
	flash.Lifetime = NumberRange.new(0.4)
	flash.Rotation = NumberRange.new(0, 360)
	flash.Size = seq({ { 0, 0 }, { 0.5, 30 }, { 1, 0 } })
	flash.Color = ColorSequence.new(a.Color)
	flash.ZOffset = 2
	flash.Parent = point
	own(a, flash)
	a.NextGlint = os.clock() + range(2, 8)
	a.Update = function(self, t: number)
		if t < self.NextGlint then
			return
		end
		self.NextGlint = t + range(6, 12)
		if nightness() < 0.3 then
			flash:Emit(1)
		end
	end
end

local skyFlash: ColorCorrectionEffect? = nil

local function getSkyFlash(): ColorCorrectionEffect
	if skyFlash and skyFlash.Parent then
		return skyFlash
	end
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "HorizonLightningFlash" -- local only; leaves H's own ColorCorrection alone
	effect.Enabled = false
	effect.TintColor = Color3.fromRGB(235, 240, 255)
	effect.Parent = Lighting
	skyFlash = effect
	return effect
end

function EFFECTS.Lightning(a, part: BasePart)
	local half = part.Size.Y / 2
	local top = part:FindFirstChild("Top")
	local bottom = part:FindFirstChild("Bottom")
	local topPos = if top and top:IsA("Attachment") then top.Position else Vector3.new(0, half, 0)
	local bottomPos = if bottom and bottom:IsA("Attachment") then bottom.Position else Vector3.new(0, -half, 0)
	local count = VfxQuality.pick(3, 3, 1)
	local points = {}
	for i = 0, count do
		table.insert(points, attach(a, part, CFrame.new(topPos:Lerp(bottomPos, i / count)), "BoltPoint"))
	end
	local bolts = {}
	for i = 1, count do
		local b = Instance.new("Beam")
		b.Name = "Bolt"
		b.Attachment0 = points[i]
		b.Attachment1 = points[i + 1]
		b.FaceCamera = true
		b.Segments = 1
		b.Width0 = 12
		b.Width1 = 12
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Color = ColorSequence.new(a.Color)
		b.Transparency = NumberSequence.new(0)
		b.Enabled = false
		b.Parent = part
		own(a, b)
		table.insert(bolts, b)
	end
	local function show(on: boolean)
		for _, b in bolts do
			b.Enabled = on
		end
	end
	a.NextStrike = os.clock() + range(15, 40)
	a.StrikeAt = -math.huge
	a.Struck = true
	a.OnHide = function()
		show(false)
		if skyFlash then
			skyFlash.Enabled = false
		end
	end
	a.Update = function(self, t: number)
		if t >= self.NextStrike then
			self.NextStrike = t + range(40, 90)
			if nightness() >= 0.5 then
				self.StrikeAt = t
				self.Struck = false
				-- A new path each time: the inner points step sideways (<= 15 studs), the ends stay put. Straight down.
				for i = 2, count do
					local base = topPos:Lerp(bottomPos, (i - 1) / count)
					points[i].Position = base + Vector3.new(range(-15, 15), 0, range(-15, 15))
				end
			end
		end
		local age = t - self.StrikeAt
		-- On 0-0.06 s, a blink, on again 0.09-0.15 s; the first frame after a strike always shows it (the loop may run
		-- at only 10 Hz).
		local on = (age >= 0 and age < 0.06) or (age >= 0.09 and age < 0.15)
		if age >= 0 and not self.Struck then
			on, self.Struck = true, true
		end
		show(on)
		local flash = getSkyFlash()
		if age >= 0 and age < 0.4 then
			flash.Enabled = true
			flash.Brightness = 0.08 * (1 - age / 0.4)
		elseif flash.Enabled then
			flash.Enabled = false
		end
	end
end

-- Anchors -------------------------------------------------------------------------------------------------------------

-- The close-up set (waterfalls): on only while the anchor is visible and within NEAR_RANGE.
local function setNear(a, on: boolean)
	if a.NearOn == on then
		return
	end
	a.NearOn = on
	for _, entry in a.Near do
		local item = entry.Item
		if entry.Kind == "Emitter" then
			item.Emitter.Enabled = on
		elseif entry.Kind == "Beam" then
			item.Enabled = on
		end
	end
end

-- Close-up sounds follow distance only (a waterfall keeps sounding behind your back); off indoors and when far.
local function setNearSounds(a, on: boolean)
	if a.NearSoundOn == on then
		return
	end
	a.NearSoundOn = on
	for _, entry in a.Near do
		if entry.Kind == "Sound" then
			local item = entry.Item
			if on and not item.IsPlaying then
				item:Play()
			elseif not on and item.IsPlaying then
				item:Stop()
			end
		end
	end
end

local function setVisible(a, on: boolean)
	if not on then
		setNear(a, false)
	end
	if a.Visible == on then
		return
	end
	a.Visible = on
	for _, item in a.Emitters do
		item.Emitter.Enabled = on
	end
	for _, b in a.Beams do
		b.Enabled = on
	end
	for _, gui in a.Guis do
		gui.Enabled = on
	end
	if a.Light and VfxQuality.tier() ~= "Low" then
		a.Light.Enabled = on
	end
	if not on and a.OnHide then
		a:OnHide()
	end
end

local function destroyAnchor(a)
	setGlow(a, 1) -- puts the Neon colours back
	for _, inst in a.Owned do
		inst:Destroy()
	end
	a.Owned, a.Emitters, a.Beams, a.Guis, a.Glows, a.Near = {}, {}, {}, {}, {}, {}
	a.NearOn, a.NearSoundOn = nil, nil
	a.Update, a.OnHide, a.Light, a.LightBase = nil, nil, nil, nil
	a.Visible = nil
end

local function buildAnchor(a)
	destroyAnchor(a)
	local inst = a.Inst
	if not inst:IsA("BasePart") then
		return
	end
	local effect = inst:GetAttribute("Effect")
	a.Effect = effect
	local build = if typeof(effect) == "string" then EFFECTS[effect] else nil
	if not build then
		return
	end
	local color = inst:GetAttribute("Color")
	a.Color = if typeof(color) == "Color3" then color else DEFAULT_COLORS[effect]
	build(a, inst)
	a.Visible = nil
	setVisible(a, false)
end

local function addAnchor(inst: Instance)
	if anchors[inst] then
		return
	end
	local a = {
		Inst = inst,
		Owned = {},
		Emitters = {},
		Beams = {},
		Guis = {},
		Glows = {},
		Near = {},
		Phase = rng:NextNumber() * 10,
		Connections = {},
	}
	anchors[inst] = a
	buildAnchor(a)
	for _, attribute in { "Effect", "Color", "WaterSheet", "SoundVolume", "SoundFar" } do
		table.insert(a.Connections, inst:GetAttributeChangedSignal(attribute):Connect(function()
			buildAnchor(a)
		end))
	end
end

local function removeAnchor(inst: Instance)
	local a = anchors[inst]
	if not a then
		return
	end
	anchors[inst] = nil
	for _, connection in a.Connections do
		connection:Disconnect()
	end
	destroyAnchor(a)
end

local function addBob(inst: Instance)
	if bobs[inst] or not inst:IsA("Model") then
		return
	end
	local amplitude = inst:GetAttribute("Amplitude")
	local period = inst:GetAttribute("Period")
	bobs[inst] = {
		Model = inst,
		Base = inst:GetPivot(),
		Amplitude = if typeof(amplitude) == "number" then amplitude else 4,
		Period = if typeof(period) == "number" and period > 0 then period else 9,
		Phase = rng:NextNumber() * 2 * math.pi,
	}
	table.insert(bobOrder, bobs[inst])
	nextBobSort = 0
end

local function removeBob(inst: Instance)
	local bob = bobs[inst]
	if bob then
		bobs[inst] = nil
		local index = table.find(bobOrder, bob)
		if index then
			table.remove(bobOrder, index)
		end
		if inst.Parent then
			(inst :: Model):PivotTo(bob.Base)
		end
	end
end

-- Gates ---------------------------------------------------------------------------------------------------------------

local function insideIndoor(position: Vector3): boolean
	for _, part in CollectionService:GetTagged(INDOOR_TAG) do
		if part:IsA("BasePart") then
			local p = part.CFrame:PointToObjectSpace(position)
			local half = part.Size / 2
			if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
				return true
			end
		end
	end
	return false
end

local function underRoof(camera: Camera): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { getHolder() }
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	return workspace:Raycast(camera.CFrame.Position, Vector3.new(0, CEILING_RAY, 0), params) ~= nil
end

local function checkVisibility()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local ready = player:GetAttribute("ClientReady") == true or os.clock() - startedAt > READY_TIMEOUT
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local indoors = (root ~= nil and root:IsA("BasePart") and insideIndoor(root.Position)) or underRoof(camera)
	allOff = not ready or indoors
	local eye = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	for _, a in anchors do
		local part = a.Inst
		local on, near, inRange = false, false, false
		if not allOff and part.Parent then
			local offset = part.Position - eye
			local distance = offset.Magnitude
			local radius = part.Size.Magnitude / 2
			if distance - radius <= MAX_RANGE then
				-- Keep it while any of it could be in front (lenient, so emitters that drift into view are running).
				on = distance <= radius or offset.Unit:Dot(look) > -0.25 - radius / distance
			end
			inRange = distance - radius <= NEAR_RANGE
			near = on and inRange
		end
		setVisible(a, on)
		setNear(a, near)
		setNearSounds(a, inRange)
	end
end

-- Shooting star ---------------------------------------------------------------------------------------------------------

local star: any = nil
local nextStar = os.clock() + 20

local function starGap(): number
	return if VfxQuality.tier() == "Low" then range(60, 120) else range(25, 60)
end

local function launchStar(camera: Camera, t: number)
	if not star then
		local part = localPart("ShootingStar", Vector3.new(1, 1, 1))
		part.Transparency = 1
		local tail = Instance.new("Attachment")
		tail.Parent = part
		local head = Instance.new("Attachment")
		head.Parent = part
		local b = Instance.new("Beam")
		b.Attachment0 = tail
		b.Attachment1 = head
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Segments = 1
		b.Width0 = 0
		b.Width1 = 7
		b.Color = ColorSequence.new(Color3.fromRGB(170, 200, 255), WHITE)
		b.Parent = part
		star = { Part = part, Tail = tail, Head = head, Beam = b }
	end
	local flat = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local yaw = CFrame.Angles(0, math.rad(range(-45, 45)), 0)
	local forward = yaw:VectorToWorldSpace(flat)
	local side = forward:Cross(Vector3.yAxis).Unit * (if rng:NextNumber() < 0.5 then -1 else 1)
	local eye = camera.CFrame.Position
	star.From = eye + forward * range(1600, 2200) + Vector3.new(0, range(700, 1000), 0)
	star.Dir = (side + Vector3.new(0, -0.35, 0)).Unit
	star.Start = t
	star.Part.CFrame = CFrame.new()
	star.Part.Parent = getHolder()
end

local function updateStar(t: number)
	if not star or not star.Part.Parent then
		return
	end
	local age = t - star.Start
	if age >= 1.2 then
		star.Part.Parent = nil
		return
	end
	local traveled = age / 1.2 * 520
	local head = star.From + star.Dir * traveled
	star.Head.WorldPosition = head
	star.Tail.WorldPosition = head - star.Dir * math.min(traveled, 170)
	local fade = math.clamp(math.min(age / 0.15, (1.2 - age) / 0.3), 0, 1)
	star.Beam.Transparency = seq({ { 0, 1 }, { 1, 1 - fade } })
end

-- Loop ------------------------------------------------------------------------------------------------------------------

local function animate(dt: number)
	local t = os.clock()
	local camera = workspace.CurrentCamera
	if not allOff then
		for _, a in anchors do
			if a.Visible and a.Update then
				a:Update(t, dt)
			end
		end
		local maxBobs = VfxQuality.pick(math.huge, math.huge, 3)
		if maxBobs < #bobOrder and camera and t >= nextBobSort then
			-- The islands nearest the camera keep bobbing (the hero island behind the castle from town); a far one
			-- that drops out just holds its current height.
			nextBobSort = t + 5
			local eye = camera.CFrame.Position
			table.sort(bobOrder, function(x, y)
				return (x.Base.Position - eye).Magnitude < (y.Base.Position - eye).Magnitude
			end)
		end
		local moved = 0
		for _, bob in bobOrder do
			if moved >= maxBobs then
				break
			end
			local model = bob.Model
			if model.Parent then
				moved += 1
				local y = bob.Amplitude * math.sin(t * 2 * math.pi / bob.Period + bob.Phase)
				model:PivotTo(bob.Base * CFrame.new(0, y, 0))
			end
		end
		if camera and t >= nextStar then
			nextStar = t + starGap()
			if nightness() > 0.5 then
				launchStar(camera, t)
			end
		end
	end
	updateStar(t)
end

function HorizonVfx.Start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(HORIZON_TAG):Connect(addAnchor)
	CollectionService:GetInstanceRemovedSignal(HORIZON_TAG):Connect(removeAnchor)
	for _, inst in CollectionService:GetTagged(HORIZON_TAG) do
		addAnchor(inst)
	end
	CollectionService:GetInstanceAddedSignal(BOB_TAG):Connect(addBob)
	CollectionService:GetInstanceRemovedSignal(BOB_TAG):Connect(removeBob)
	for _, inst in CollectionService:GetTagged(BOB_TAG) do
		addBob(inst)
	end
	VfxQuality.Changed:Connect(function()
		for _, a in anchors do
			buildAnchor(a)
		end
	end)
	local frameAcc, checkAcc = 0, CHECK_INTERVAL
	RunService.Heartbeat:Connect(function(dt)
		checkAcc += dt
		if checkAcc >= CHECK_INTERVAL then
			checkAcc = 0
			checkVisibility()
		end
		frameAcc += dt
		if frameAcc >= 1 / VfxQuality.rate() then
			animate(frameAcc)
			frameAcc = 0
		end
	end)
end

return HorizonVfx
