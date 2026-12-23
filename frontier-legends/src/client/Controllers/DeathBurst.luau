-- Monster death burst (PLAN-1.0 Stage 1): the body flashes, then breaks up into 6-point sparks and small leaf-like
-- flecks in the zone's colour (Places Color), which spread, drift up and fade.
--   * Flash: a glowing copy of the monster's visible parts for a moment. The effect always arrives after the server
--     has removed the model, so payload.Model is nil here (seen in Play); the body is taken from the models that left
--     in the last second. Low tier, no body found, or too many at once: one soft round glow instead.
--   * Flecks: pooled leaf-shaped parts, moved together by one RenderStepped loop that only runs while any are alive.
--   * Sparks: a ring of reused emitters.
-- Bosses are bigger and slower, with a second spark wave. Skinnable animals leave a carcass at the same spot: they
-- get fewer flecks, which start at the back and only rise, so the body and its Skin prompt stay clear.
-- Death clip (rigged monsters, B): Play(payload, clipDelay) leaves the body to MonsterAnimator's clip. No glowing copy
-- (MonsterAnimator flashes the falling body through HitFeel.Flash); the sparks and flecks rise from the ground after
-- clipDelay seconds, when the body lands.
-- Budget: caps per VfxQuality tier (CAP); past half the cap a burst halves, and at the cap it is dropped.
-- The flash is softer when ClientSettings.Shake is Reduced or Off.
-- EffectsController calls DeathBurst.Setup(getFolder) once, then DeathBurst.Play(payload, clipDelay?) on Effect("MonsterDied").

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Monsters = require(Data:WaitForChild("Monsters")) :: any
local ZoneInfo = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ZoneInfo"))
local ClientSettings = require(script.Parent:WaitForChild("ClientSettings"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

local SPARK_IMAGE = "rbxassetid://128814421242578" -- G's 6-point star
local WHITE = Color3.fromRGB(255, 252, 245)

local CAP = { High = 150, Med = 84, Low = 36 } -- flecks alive at once
local FLECKS = { High = 20, Med = 12, Low = 7 } -- per normal kill
local SPARKS = { High = 20, Med = 12, Low = 7 }
local BOSS_COUNT = 2.6 -- multiplies both for a boss
local CARCASS_COUNT = 0.6 -- fewer flecks over a carcass
local FAR = 90 -- studs from the camera; past it a burst uses half the counts
local MAX_GHOSTS = 5 -- glowing copies at once
local MAX_GHOST_PARTS = 12
local FLASH = 0.16 -- seconds
local BOSS_FLASH = 0.45
local MAX_CLIP_DELAY = 3
local RIGS = 8 -- spark emitters per kind (normal, boss), reused in turn

local DeathBurst = {}

type Fleck = {
	Part: BasePart,
	Start: number,
	Life: number,
	Origin: Vector3,
	Out: Vector3, -- how far it spreads
	Rise: number,
	Sway: number,
	Phase: number,
	Turn: CFrame,
	Spin: Vector3,
	Shown: boolean,
	Faded: number,
}

local getFolder: () -> Instance
local zoneColor: Color3? = nil

local free: { BasePart } = {}
local active: { Fleck } = {}
local loop: RBXScriptConnection? = nil
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}
local ghosts = 0

local function newPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	return part
end

-- A stretched, flattened ellipsoid: reads as a small leaf when it tumbles, never as a shard.
local function newFleck(): BasePart
	local created = newPart("LeafFleck")
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = created
	created.Parent = getFolder()
	return created
end

-- Monsters that just left the workspace: the client keeps the removed model whole for as long as we hold it.
type Gone = { Model: Model, Id: any, Position: Vector3, Time: number }
local gone: { Gone } = {}
local WARM_DELAY = 4 -- seconds after Setup before the pool fills, one part a frame (no hitch on the first kill)
local GONE_TIME = 1 -- seconds
local GONE_RANGE = 6 -- studs between the death and the body's last place here (the server is a little ahead)

local function forgetGone()
	local now = os.clock()
	while gone[1] and (now - gone[1].Time > GONE_TIME or #gone > 20) do
		table.remove(gone, 1)
	end
end

function DeathBurst.Setup(folderGetter: () -> Instance)
	getFolder = folderGetter
	CollectionService:GetInstanceRemovedSignal("Monster"):Connect(function(inst)
		local root = inst:FindFirstChild("HumanoidRootPart")
		if not inst:IsA("Model") or not root or not root:IsA("BasePart") then
			return
		end
		forgetGone()
		table.insert(gone, {
			Model = inst,
			Id = inst:GetAttribute("MonsterId"),
			Position = root.Position,
			Time = os.clock(),
		})
		task.delay(GONE_TIME + 0.1, forgetGone)
	end)
	task.delay(WARM_DELAY, function()
		for _ = 1, 2 * (FLECKS[VfxQuality.tier()] or FLECKS.Low) do
			table.insert(free, newFleck())
			RunService.Heartbeat:Wait()
		end
	end)
end

-- The body of a monster that died at `position`: the nearest one of its kind that just left.
local function bodyOf(payload: { [string]: any }): Instance?
	if typeof(payload.Model) == "Instance" then
		return payload.Model
	end
	forgetGone()
	local best: number? = nil
	local bestDistance = GONE_RANGE
	for index, entry in gone do
		local distance = (entry.Position - payload.Position).Magnitude
		if (payload.MonsterId == nil or entry.Id == payload.MonsterId) and distance <= bestDistance then
			best, bestDistance = index, distance
		end
	end
	return if best then table.remove(gone, best).Model else nil
end

local function color(): Color3
	local value = zoneColor
	if not value then
		value = ZoneInfo.color(ZoneInfo.currentKey()) -- one Place per client: it never changes
		zoneColor = value
	end
	return value :: Color3
end

-- Flecks ----------------------------------------------------------------------------------------------

local function takeFleck(): BasePart
	local part = table.remove(free)
	if part and part.Parent then
		return part
	end
	return newFleck()
end

local function step()
	local now = os.clock()
	table.clear(moveParts)
	table.clear(moveFrames)
	for i = #active, 1, -1 do
		local fleck = active[i]
		local t = (now - fleck.Start) / fleck.Life
		if t >= 1 then
			fleck.Part.Transparency = 1
			table.insert(free, fleck.Part)
			active[i] = active[#active]
			active[#active] = nil
			continue
		elseif t < 0 then
			continue -- still hidden inside the flash
		end
		if not fleck.Shown then
			fleck.Shown = true
			fleck.Part.Transparency = 0
		end
		-- Spread quickly and settle, then rise faster and faster with a small sideways sway.
		local spread = 1 - (1 - t) ^ 3
		local sway = math.sin(fleck.Phase + t * 7) * fleck.Sway * t
		local offset = fleck.Out * spread
			+ Vector3.new(sway, fleck.Rise * t ^ 1.6, math.cos(fleck.Phase + t * 5) * fleck.Sway * t)
		local turn = fleck.Turn * CFrame.Angles(fleck.Spin.X * t, fleck.Spin.Y * t, fleck.Spin.Z * t)
		table.insert(moveParts, fleck.Part)
		table.insert(moveFrames, CFrame.new(fleck.Origin + offset) * turn)
		-- Fade over the last 45%, in steps of 0.1 (fewer property writes).
		local faded = if t > 0.55 then math.floor((t - 0.55) / 0.45 * 10) / 10 else 0
		if faded ~= fleck.Faded then
			fleck.Faded = faded
			fleck.Part.Transparency = faded
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if #active == 0 and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function throwFlecks(
	center: Vector3,
	size: Vector3,
	scale: number,
	count: number,
	boss: boolean,
	carcass: boolean
)
	local tint = color()
	local shades = { tint, tint:Lerp(WHITE, 0.45), tint:Lerp(Color3.new(0, 0, 0), 0.25) }
	local now = os.clock()
	local delay = if boss then 0.22 else 0.06
	local life = if boss then 2 else 1
	for i = 1, count do
		local part = takeFleck()
		local angle = (i + math.random()) / count * math.pi * 2
		local flat = Vector3.new(math.cos(angle), 0, math.sin(angle))
		-- They come off the whole body; over a carcass only off its upper half.
		local height = if carcass then 0.1 + math.random() * 0.4 else math.random() - 0.5
		local origin = center
			+ flat * (math.min(size.X, size.Z) * 0.4 * math.random())
			+ Vector3.new(0, size.Y * height, 0)
		local length = (0.6 + math.random() * 0.45) * scale
		part.Size = Vector3.new(length, 0.07 * scale, length * 0.42)
		part.Color = shades[math.random(1, #shades)]
		part.Transparency = 1
		part.CFrame = CFrame.new(origin)
		table.insert(active, {
			Part = part,
			Start = now + delay + math.random() * delay,
			Life = life * (0.75 + math.random() * 0.45),
			Origin = origin,
			Out = flat * (1.6 + math.random() * 1.8) * scale + Vector3.new(0, (0.3 + math.random() * 0.8) * scale, 0),
			Rise = (2.2 + math.random() * 1.8) * scale,
			Sway = (0.25 + math.random() * 0.35) * scale,
			Phase = math.random() * 6.28,
			Turn = CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28),
			Spin = Vector3.new(math.random() * 8 - 4, math.random() * 8 - 4, math.random() * 6 - 3),
			Shown = false,
			Faded = 0,
		})
	end
	if #active > 0 and not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
end

-- Sparks ----------------------------------------------------------------------------------------------

type Ring = { Items: { { Attachment: Attachment, Emitter: ParticleEmitter } }, Next: number }
local rings: { [string]: Ring } = {
	Normal = { Items = {}, Next = 1 },
	Boss = { Items = {}, Next = 1 },
}

local function sparks(position: Vector3, count: number, boss: boolean)
	local ring = if boss then rings.Boss else rings.Normal
	local rig = ring.Items[ring.Next]
	if not rig or not rig.Attachment.Parent then
		local tint = color()
		local attachment = Instance.new("Attachment")
		attachment.Name = "DeathSparks"
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Texture = SPARK_IMAGE
		emitter.LightEmission = 0.7
		emitter.LightInfluence = 0
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-60, 60)
		emitter.Drag = 4
		emitter.Color = ColorSequence.new(WHITE, tint)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.6, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		local size = if boss then 1.9 else 1.1
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size),
			NumberSequenceKeypoint.new(1, size * 0.15),
		})
		emitter.Lifetime = if boss then NumberRange.new(0.9, 1.6) else NumberRange.new(0.45, 0.85)
		emitter.Speed = if boss then NumberRange.new(12, 26) else NumberRange.new(7, 14)
		emitter.Acceleration = Vector3.new(0, if boss then 7 else 9, 0) -- they rise once the push is spent
		emitter.Parent = attachment
		attachment.Parent = workspace.Terrain
		rig = { Attachment = attachment, Emitter = emitter }
		ring.Items[ring.Next] = rig
	end
	ring.Next = ring.Next % RIGS + 1
	rig.Attachment.Position = position -- Terrain sits at the origin; live particles stay where they are
	rig.Emitter:Emit(count)
end

-- Flash -----------------------------------------------------------------------------------------------

local function fade(part: BasePart, time: number, goal: { [string]: any })
	TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.In), goal):Play()
	Debris:AddItem(part, time + 0.05)
end

-- A soft round glow, for when there is no body to copy.
local function glow(center: Vector3, size: Vector3, time: number, strength: number)
	local ball = newPart("DeathGlow")
	ball.Shape = Enum.PartType.Ball
	ball.Color = color():Lerp(WHITE, 0.6)
	ball.Size = Vector3.one * math.clamp(size.Magnitude * 0.45, 1.5, 12)
	ball.Transparency = 1 - 0.6 * strength
	ball.CFrame = CFrame.new(center)
	ball.Parent = getFolder()
	fade(ball, time, { Transparency = 1, Size = ball.Size * 1.35 })
end

-- A glowing copy of the monster's visible parts. False when there is nothing to copy.
local function ghost(model: any, time: number, strength: number): boolean
	if typeof(model) ~= "Instance" or not model:IsA("Model") or ghosts >= MAX_GHOSTS then
		return false
	end
	local visual = model:FindFirstChild("Visual") or model
	local copied = 0
	local tint = color():Lerp(WHITE, 0.7)
	for _, inst in visual:GetDescendants() do
		if copied >= MAX_GHOST_PARTS then
			break
		end
		if inst:IsA("BasePart") and inst.Transparency < 0.9 and inst.Archivable then
			local copy = inst:Clone()
			for _, child in copy:GetChildren() do
				if child:IsA("Bone") then
					continue -- a rigged body keeps its pose (B; whether a clone keeps a client-set Transform is untested)
				elseif not child:IsA("DataModelMesh") then
					child:Destroy() -- textures, welds, rune lights
				elseif child:IsA("FileMesh") then
					child.TextureId = ""
				end
			end
			for _, tag in copy:GetTags() do
				copy:RemoveTag(tag)
			end
			if copy:IsA("MeshPart") then
				copy.TextureID = ""
			end
			copy.Name = "DeathGhost"
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.CastShadow = false
			copy.Material = Enum.Material.Neon
			copy.Color = tint
			copy.Transparency = 1 - 0.95 * strength
			copy.Parent = getFolder()
			fade(copy, time, { Transparency = 1 })
			copied += 1
		end
	end
	if copied == 0 then
		return false
	end
	ghosts += 1
	task.delay(time, function()
		ghosts -= 1
	end)
	return true
end

local function flash(payload: { [string]: any }, center: Vector3, size: Vector3, boss: boolean, tier: string)
	local strength = 0.5 + 0.5 * ClientSettings.ShakeScale()
	local time = if boss then BOSS_FLASH else FLASH
	if tier == "Low" or not ghost(bodyOf(payload), time, strength) then
		glow(center, size, time, strength)
	end
end

-- API -------------------------------------------------------------------------------------------------

local function burst(payload: { [string]: any }, afterClip: boolean)
	local center: Vector3 = payload.Position
	local boss = payload.Boss == true
	local size: Vector3 = if typeof(payload.Size) == "Vector3" then payload.Size else Vector3.new(3, 3, 3)
	local def = if typeof(payload.MonsterId) == "string" then Monsters[payload.MonsterId] else nil
	local carcass = typeof(def) == "table" and def.Skinnable ~= nil
	-- 1 for a wolf or a slime; elites and veterans grow with their body.
	local scale = math.clamp(size.Magnitude / 6, 0.7, if boss then 2.6 else 1.6)

	local tier = VfxQuality.tier()
	if afterClip then
		center -= Vector3.new(0, size.Y * 0.3, 0) -- the body lies on the ground now
	else
		flash(payload, center, size, boss, tier)
	end

	local share = if boss then BOSS_COUNT else 1
	local camera = workspace.CurrentCamera
	if not boss and camera and (camera.CFrame.Position - center).Magnitude > FAR then
		share *= 0.5
	end
	local cap = CAP[tier] or CAP.Low
	if #active > cap / 2 and not boss then
		share *= 0.5
	end
	local sparkCount = math.ceil((SPARKS[tier] or SPARKS.Low) * share)
	local fleckCount = math.ceil((FLECKS[tier] or FLECKS.Low) * share * (if carcass then CARCASS_COUNT else 1))
	fleckCount = math.min(fleckCount, cap - #active)

	local sparkAt = if carcass then center + Vector3.new(0, size.Y * 0.3, 0) else center
	sparks(sparkAt, sparkCount, boss)
	if boss then
		task.delay(0.4, sparks, center + Vector3.new(0, size.Y * 0.25, 0), sparkCount, true)
	end
	if fleckCount > 0 then
		throwFlecks(center, size, scale, fleckCount, boss, carcass)
	end
end

-- payload: the Effect("MonsterDied") table; only Position is required. clipDelay: seconds until the body of a monster
-- with a death clip hits the ground (nil: no clip, flash and burst at once).
function DeathBurst.Play(payload: { [string]: any }, clipDelay: number?)
	if clipDelay and clipDelay > 0 then
		task.delay(math.min(clipDelay, MAX_CLIP_DELAY), burst, payload, true)
	else
		burst(payload, false)
	end
end

return DeathBurst
