-- Visual feedback for combat: damage numbers (orange for burn ticks), result text, per-school slash arcs,
-- projectiles (ProjectileVisuals), explosions, chain lightning, heal rings, buff auras, dash trails, the Bow/Staff
-- charge ring, the target-lock ring, telegraph discs, death puffs, level-up rings and a light camera shake.
-- Everything here is local, placeholder art (neon parts and particles).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local ProjectileVisuals = require(script.Parent:WaitForChild("ProjectileVisuals"))

local player = Players.LocalPlayer

local SLASH_TIME = 0.15
local ARC_SEGMENTS = 7
local RING_SEGMENTS = 20
local NUMBER_MAX_DISTANCE = 120

local EffectsController = {}

local effectsFolder: Folder? = nil

local function getFolder(): Folder
	local folder = effectsFolder
	if folder and folder.Parent then
		return folder
	end
	local existing = workspace:FindFirstChild("ClientEffects")
	if existing and existing:IsA("Folder") then
		effectsFolder = existing
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "ClientEffects"
	created.Parent = workspace
	effectsFolder = created
	return created
end

local function tween(inst: Instance, time: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local info = TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local t = TweenService:Create(inst, info, goal)
	t:Play()
	return t
end

-- Anchored, non-colliding, non-queryable neon part in the local effects folder.
local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = getFolder()
	return part
end

local function getRoot(character: any): BasePart?
	if typeof(character) ~= "Instance" or not character:IsA("Model") then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Point above a character's head for text popups.
local function headPosition(character: any): Vector3?
	if typeof(character) ~= "Instance" or not character:IsA("Model") then
		return nil
	end
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position + Vector3.new(0, 1.5, 0)
	end
	local root = getRoot(character)
	return if root then root.Position + Vector3.new(0, 3, 0) else nil
end

-- Ground height below a position (ignores characters, monsters and effects); nil if nothing is hit.
local function findGroundY(position: Vector3): number?
	local exclude: { Instance } = { getFolder() }
	local runtime = workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(exclude, runtime)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	local result = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
	return if result then result.Position.Y else nil
end

-- Popups ---------------------------------------------------------------------

export type PopupStyle = {
	Color: Color3?,
	Size: number?,
	Font: Enum.Font?,
	Pop: boolean?, -- starts larger and snaps to size (crits, parries)
	Rise: number?,
	Duration: number?,
	Alpha: number?, -- starting text transparency
}

-- Floating text on an Attachment in workspace.Terrain that rises and fades.
function EffectsController:Popup(position: Vector3, text: string, style: PopupStyle?)
	local s: PopupStyle = style or {}
	local size = s.Size or 26
	local duration = s.Duration or 0.9
	local rise = s.Rise or 3
	local jitter = Vector3.new((math.random() - 0.5) * 1.4, (math.random() - 0.5) * 0.6, (math.random() - 0.5) * 1.4)

	local attachment = Instance.new("Attachment")
	attachment.Name = "Popup"
	attachment.Position = position + jitter -- Terrain sits at the origin, so this is a world position
	attachment.Parent = workspace.Terrain

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 64)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = NUMBER_MAX_DISTANCE
	gui.Adornee = attachment
	gui.Parent = attachment

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = s.Font or Theme.Font.Bold
	label.TextSize = if s.Pop then math.floor(size * 1.45) else size
	label.TextColor3 = s.Color or Theme.Color.Text
	label.TextTransparency = s.Alpha or 0
	label.Text = text
	label.Parent = gui
	local stroke = Theme.textStroke(label, 0.15, 2)

	if s.Pop then
		tween(label, 0.14, { TextSize = size }, Enum.EasingStyle.Back)
	end
	tween(gui, duration, { StudsOffsetWorldSpace = Vector3.new(0, rise, 0) }, Enum.EasingStyle.Quad)
	task.delay(duration * 0.55, function()
		tween(label, duration * 0.45, { TextTransparency = 1 }, Enum.EasingStyle.Linear)
		tween(stroke, duration * 0.45, { Transparency = 1 }, Enum.EasingStyle.Linear)
	end)
	Debris:AddItem(attachment, duration + 0.1)
end

function EffectsController:DamageNumber(position: Vector3, amount: number, kind: string)
	-- kind: "Dealt", "Crit", "Other" (someone else's hit), "Taken" (local player), "TakenOther"
	local text = Theme.formatNumber(amount)
	if kind == "Crit" then
		self:Popup(position, text .. "!", { Color = Theme.Color.Gold, Size = 38, Pop = true, Rise = 3.6, Duration = 1.05 })
	elseif kind == "Taken" then
		self:Popup(position, "-" .. text, { Color = Theme.Color.Danger, Size = 28, Rise = 2.4 })
	elseif kind == "Burn" then
		self:Popup(position, text, { Color = Color3.fromRGB(255, 150, 60), Size = 20, Rise = 2 })
	elseif kind == "BurnOther" then
		self:Popup(position, text, { Color = Color3.fromRGB(255, 150, 60), Size = 16, Rise = 2, Alpha = 0.35 })
	elseif kind == "TakenOther" then
		self:Popup(position, "-" .. text, { Color = Theme.Color.Danger, Size = 20, Rise = 2.2, Alpha = 0.25 })
	elseif kind == "Other" then
		self:Popup(position, text, { Color = Theme.Color.TextDim, Size = 20, Alpha = 0.25 })
	else
		self:Popup(position, text, { Color = Theme.Color.Text, Size = 26 })
	end
end

-- Slash arc ------------------------------------------------------------------

-- Placeholder swing: a short neon arc in front of the character for 0.15 s.
-- kind: "Attack" | "Heavy" | "Skill"; combo tilts the arc so a combo reads as different swings.
-- school: Daggers draw short, quick arcs; projectile schools (Bow, Staff) draw none.
local SWORD_ROLLS = { 32, -32, 0 }
local DAGGER_ROLLS = { 28, -28, 14, -14, 0 }

function EffectsController:Slash(character: any, kind: string?, combo: number?, school: string?)
	local root = getRoot(character)
	if not root then
		return
	end
	local schoolDef = if school then Weapons.Schools[school] else nil
	if schoolDef and schoolDef.Attack and schoolDef.Attack.Kind == "Projectile" then
		return
	end
	local daggers = school == "Daggers"
	local radius, spread, roll, width, color
	if kind == "Heavy" then
		if daggers then
			radius, spread, roll, width, color = 2.4, 120, math.rad(if (combo or 1) % 2 == 0 then -24 else 24), 0.4, Theme.Color.Gold
		else
			radius, spread, roll, width, color = 2.6, 100, 0, 0.7, Theme.Color.Gold
		end
	elseif kind == "Skill" then
		if daggers then
			radius, spread, roll, width, color = 2.8, 140, math.rad(DAGGER_ROLLS[combo or 1] or 0), 0.35, Theme.Color.Emerald
		else
			radius, spread, roll, width, color = 4.6, 170, math.rad(-12), 0.55, Theme.Color.Emerald
		end
	elseif daggers then
		radius, spread, roll, width, color = 2.6, 110, math.rad(DAGGER_ROLLS[combo or 1] or 0), 0.28, Color3.fromRGB(240, 236, 224)
	else
		radius, spread, roll, width, color = 3.6, 130, math.rad(SWORD_ROLLS[combo or 1] or 0), 0.4, Color3.fromRGB(240, 236, 224)
	end

	local base = root.CFrame * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, roll)
	local spreadRad = math.rad(spread)
	local segmentLength = radius * spreadRad / ARC_SEGMENTS * 1.1
	for i = 0, ARC_SEGMENTS - 1 do
		local t = (i + 0.5) / ARC_SEGMENTS
		local angle = spreadRad * (t - 0.5)
		local around = base * CFrame.Angles(0, angle, 0)
		local part = makePart({
			Name = "Slash",
			Size = Vector3.new(segmentLength, 0.08, width),
			CFrame = around * CFrame.new(0, 0, -radius),
			Color = color,
			-- Thinner towards the ends of the arc.
			Transparency = 0.1 + 0.6 * math.abs(t - 0.5),
		})
		tween(part, SLASH_TIME, {
			Transparency = 1,
			CFrame = around * CFrame.new(0, 0, -(radius + 0.7)),
		}, Enum.EasingStyle.Quad)
		Debris:AddItem(part, SLASH_TIME + 0.05)
	end
end

-- Telegraph ------------------------------------------------------------------

-- Red ground disc for the wind-up; an inner disc grows to the edge when the attack lands.
function EffectsController:Telegraph(position: Vector3, radius: number, duration: number)
	local groundY = findGroundY(position) or (position.Y - 2)
	local cf = CFrame.new(position.X, groundY + 0.06, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	local diameter = radius * 2

	local outer = makePart({
		Name = "Telegraph",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, diameter, diameter),
		CFrame = cf,
		Color = Theme.Color.Danger,
		Transparency = 0.72,
	})
	local inner = makePart({
		Name = "TelegraphFill",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 0.2, 0.2),
		CFrame = cf,
		Color = Theme.Color.Danger,
		Transparency = 0.45,
	})
	tween(inner, duration, { Size = Vector3.new(0.08, diameter, diameter) }, Enum.EasingStyle.Linear)
	task.delay(duration, function()
		tween(outer, 0.15, { Transparency = 1 })
		tween(inner, 0.15, { Transparency = 1 })
	end)
	Debris:AddItem(outer, duration + 0.2)
	Debris:AddItem(inner, duration + 0.2)
end

-- Line telegraph (charging monsters): a red ground rectangle from Position along Direction; the inner fill runs
-- to the far end when the charge starts.
function EffectsController:TelegraphLine(position: Vector3, direction: Vector3, length: number, width: number, duration: number)
	local heading = Vector3.new(direction.X, 0, direction.Z)
	if heading.Magnitude < 1e-3 then
		return
	end
	heading = heading.Unit
	local groundY = findGroundY(position) or (position.Y - 2)
	local start = Vector3.new(position.X, groundY + 0.06, position.Z)
	local center = start + heading * (length / 2)
	local outer = makePart({
		Name = "TelegraphLine",
		Size = Vector3.new(width, 0.06, length),
		CFrame = CFrame.lookAt(center, center + heading),
		Color = Theme.Color.Danger,
		Transparency = 0.72,
	})
	local nearCenter = start + heading * 0.1
	local inner = makePart({
		Name = "TelegraphLineFill",
		Size = Vector3.new(width, 0.08, 0.2),
		CFrame = CFrame.lookAt(nearCenter + Vector3.new(0, 0.01, 0), nearCenter + Vector3.new(0, 0.01, 0) + heading),
		Color = Theme.Color.Danger,
		Transparency = 0.45,
	})
	local farCenter = center + Vector3.new(0, 0.01, 0)
	tween(inner, duration, {
		Size = Vector3.new(width, 0.08, length),
		CFrame = CFrame.lookAt(farCenter, farCenter + heading),
	}, Enum.EasingStyle.Linear)
	task.delay(duration, function()
		tween(outer, 0.15, { Transparency = 1 })
		tween(inner, 0.15, { Transparency = 1 })
	end)
	Debris:AddItem(outer, duration + 0.2)
	Debris:AddItem(inner, duration + 0.2)
end

-- Death puff -----------------------------------------------------------------

function EffectsController:DeathPuff(position: Vector3)
	local ball = makePart({
		Name = "DeathPuff",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.5,
		CFrame = CFrame.new(position),
		Color = Color3.fromRGB(214, 222, 210),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.35,
	})
	tween(ball, 0.45, { Size = Vector3.one * 7, Transparency = 1 })
	Debris:AddItem(ball, 0.5)

	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(6, 12)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4
	emitter.LightEmission = 0.4
	emitter.Color = ColorSequence.new(Color3.fromRGB(230, 236, 226), Theme.Color.Emerald)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	emitter.Parent = attachment
	emitter:Emit(18)
	Debris:AddItem(attachment, 1.2)
end

-- Level-up ring --------------------------------------------------------------

function EffectsController:LevelUpRing(character: any)
	local root = getRoot(character)
	if not root then
		return
	end
	local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 2
	local feet = root.Position - Vector3.new(0, root.Size.Y / 2 + hip - 0.15, 0)
	local center = CFrame.new(feet)

	local startRadius, endRadius = 1, 7
	for i = 0, RING_SEGMENTS - 1 do
		local angle = (i / RING_SEGMENTS) * math.pi * 2
		local around = center * CFrame.Angles(0, angle, 0)
		local part = makePart({
			Name = "LevelRing",
			Size = Vector3.new(2 * math.pi * startRadius / RING_SEGMENTS, 0.12, 0.3),
			CFrame = around * CFrame.new(0, 0, -startRadius),
			Color = if i % 2 == 0 then Theme.Color.Emerald else Theme.Color.Gold,
			Transparency = 0.05,
		})
		tween(part, 0.8, {
			Size = Vector3.new(2 * math.pi * endRadius / RING_SEGMENTS * 0.85, 0.12, 0.3),
			CFrame = around * CFrame.new(0, 1.2, -endRadius),
			Transparency = 1,
		}, Enum.EasingStyle.Quart)
		Debris:AddItem(part, 0.85)
	end

	-- Soft column of light.
	local column = makePart({
		Name = "LevelColumn",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(6, 3, 3),
		CFrame = center * CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Theme.Color.Emerald,
		Transparency = 0.6,
	})
	tween(column, 0.9, {
		Size = Vector3.new(11, 1.2, 1.2),
		CFrame = center * CFrame.new(0, 5.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 1,
	})
	Debris:AddItem(column, 0.95)
end

-- Camera shake ---------------------------------------------------------------

local shakeStart = 0
local shakeDuration = 0
local shakeAmplitude = 0
local shaking = false

-- Light shake through Humanoid.CameraOffset (studs); a new shake never weakens a running one.
function EffectsController:Shake(amplitude: number, duration: number)
	local now = os.clock()
	local left = (shakeStart + shakeDuration) - now
	local current = if left > 0 and shakeDuration > 0 then shakeAmplitude * (left / shakeDuration) else 0
	shakeAmplitude = math.max(amplitude, current)
	shakeStart = now
	shakeDuration = duration
end

local function updateShake()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		shaking = false
		return
	end
	local elapsed = os.clock() - shakeStart
	if elapsed < shakeDuration then
		local k = 1 - elapsed / shakeDuration
		local a = shakeAmplitude * k * k
		humanoid.CameraOffset = Vector3.new((math.random() * 2 - 1) * a, (math.random() * 2 - 1) * a, 0)
		shaking = true
	elseif shaking then
		humanoid.CameraOffset = Vector3.zero
		shaking = false
	end
end

-- Shared shapes ----------------------------------------------------------------

-- Ground point under a character's feet.
local function feetOf(character: any): Vector3?
	local root = getRoot(character)
	if not root then
		return nil
	end
	local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 2
	return root.Position - Vector3.new(0, root.Size.Y / 2 + hip - 0.15, 0)
end

-- Flat ring of neon segments around the model's pivot (radius in studs). Returns the model.
local function ringModel(radius: number, color: Color3, segments: number, thickness: number, transparency: number): Model
	local model = Instance.new("Model")
	model.Name = "Ring"
	for i = 0, segments - 1 do
		local angle = (i / segments) * math.pi * 2
		local part = makePart({
			Name = "Segment",
			Size = Vector3.new(2 * math.pi * radius / segments * 0.8, 0.08, thickness),
			CFrame = CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -radius),
			Color = color,
			Transparency = transparency,
		})
		part.Parent = model
	end
	model.WorldPivot = CFrame.new()
	model.Parent = getFolder()
	return model
end

-- Expanding ground ring from `fromRadius` to `toRadius` that fades out.
local function burstRing(center: Vector3, fromRadius: number, toRadius: number, color: Color3, time: number, segments: number?)
	local count = segments or 24
	local base = CFrame.new(center)
	for i = 0, count - 1 do
		local angle = (i / count) * math.pi * 2
		local around = base * CFrame.Angles(0, angle, 0)
		local part = makePart({
			Name = "Burst",
			Size = Vector3.new(2 * math.pi * fromRadius / count, 0.12, 0.35),
			CFrame = around * CFrame.new(0, 0, -fromRadius),
			Color = color,
			Transparency = 0.1,
		})
		tween(part, time, {
			Size = Vector3.new(2 * math.pi * toRadius / count * 0.85, 0.12, 0.35),
			CFrame = around * CFrame.new(0, 0.4, -toRadius),
			Transparency = 1,
		}, Enum.EasingStyle.Quart)
		Debris:AddItem(part, time + 0.05)
	end
end

-- Things that follow a character or monster every frame: { Object, Root, Offset, Until?, Update? }.
local followers = {}

local function follow(object: Instance, root: BasePart, offset: CFrame, untilTime: number?, update: ((number) -> ())?)
	local entry = { Object = object, Root = root, Offset = offset, Until = untilTime, Update = update }
	table.insert(followers, entry)
	return entry
end

local function updateFollowers()
	local now = os.clock()
	for i = #followers, 1, -1 do
		local entry = followers[i]
		local object = entry.Object
		local root = entry.Root
		local expired = entry.Until ~= nil and now >= entry.Until
		if expired or not object.Parent or not root.Parent then
			table.remove(followers, i)
			if object.Parent then
				object:Destroy()
			end
			continue
		end
		local position = root.Position
		local cf = CFrame.new(position) * entry.Offset
		if object:IsA("Model") then
			object:PivotTo(cf)
		elseif object:IsA("BasePart") then
			object.CFrame = cf
		end
		if entry.Update then
			entry.Update(now)
		end
	end
end

-- Charge ring (Bow, Staff) ---------------------------------------------------------

local CHARGE_SEGMENTS = 16

-- Ring around the waist that fills over holdTime; :Full() turns it emerald, :Stop() removes it.
function EffectsController:ChargeRing(character: any, holdTime: number, _school: string?)
	local root = getRoot(character)
	local handle = { Stopped = false }
	if not root then
		function handle.Full(_self) end
		function handle.Stop(_self) end
		return handle
	end
	local model = ringModel(2.6, Theme.Color.GoldDim, CHARGE_SEGMENTS, 0.18, 1)
	local segments = model:GetChildren()
	table.sort(segments, function(a, b)
		local pa, pb = (a :: BasePart).CFrame.Position, (b :: BasePart).CFrame.Position
		return math.atan2(pa.X, -pa.Z) < math.atan2(pb.X, -pb.Z)
	end)
	local started = os.clock()
	local full = false
	follow(model, root, CFrame.new(0, -0.6, 0), nil, function(now)
		if full then
			return
		end
		local progress = math.clamp((now - started) / math.max(holdTime, 0.05), 0, 1)
		local lit = math.floor(progress * #segments + 0.5)
		for index, segment in segments do
			(segment :: BasePart).Transparency = if index <= lit then 0.15 else 0.85
		end
	end)
	function handle.Full(_self)
		if full or not model.Parent then
			return
		end
		full = true
		for _, segment in segments do
			local part = segment :: BasePart
			part.Color = Theme.Color.Emerald
			part.Transparency = 0.05
		end
		local feet = feetOf(character)
		if feet then
			burstRing(feet, 1, 3.2, Theme.Color.Emerald, 0.3, 16)
		end
	end
	function handle.Stop(_self)
		if handle.Stopped then
			return
		end
		handle.Stopped = true
		model:Destroy()
	end
	return handle
end

-- Dash trails and auras -------------------------------------------------------------

local DASH_COLORS = {
	sword_shield_charge = Theme.Color.Gold,
	daggers_shadow_dash = Color3.fromRGB(120, 92, 170),
}

function EffectsController:DashTrail(character: any, key: string?, duration: number?)
	local root = getRoot(character)
	if not root then
		return
	end
	local color = if key and DASH_COLORS[key] then DASH_COLORS[key] else Theme.Color.Emerald
	local a0 = Instance.new("Attachment")
	a0.Name = "DashTrailTop"
	a0.Position = Vector3.new(0, 1.3, 0)
	local a1 = Instance.new("Attachment")
	a1.Name = "DashTrailBottom"
	a1.Position = Vector3.new(0, -1.6, 0)
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.3
	trail.LightEmission = 0.5
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	trail.Parent = a0
	a0.Parent = root
	a1.Parent = root
	local life = (duration or 0.3) + 0.35
	task.delay(duration or 0.3, function()
		trail.Enabled = false
	end)
	Debris:AddItem(a0, life)
	Debris:AddItem(a1, life)
	Debris:AddItem(trail, life)
end

local auras: { [string]: Instance } = {}

local function auraKey(character: Instance, kind: string): string
	return character:GetFullName() .. "|" .. kind
end

-- Buff aura on a character for `duration`: "Stance" (gold shell), "Smoke" (grey smoke), "Counter" (gold rim).
-- A new aura of the same kind on the same character replaces the old one (local cast + server effect).
function EffectsController:Aura(character: any, kind: string, duration: number)
	local root = getRoot(character)
	if not root then
		return
	end
	local key = auraKey(character, kind)
	local old = auras[key]
	if old then
		old:Destroy()
		auras[key] = nil
	end
	local life = math.clamp(duration, 0.1, 30)
	local holder: Instance
	if kind == "Smoke" then
		local attachment = Instance.new("Attachment")
		attachment.Name = "SmokeAura"
		local emitter = Instance.new("ParticleEmitter")
		emitter.Rate = 28
		emitter.Lifetime = NumberRange.new(0.6, 1.1)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Drag = 2
		emitter.Color = ColorSequence.new(Color3.fromRGB(70, 72, 80), Color3.fromRGB(40, 42, 48))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
		emitter.Parent = attachment
		attachment.Parent = root
		holder = attachment
		local feet = feetOf(character)
		if feet then
			burstRing(feet, 1, 5, Color3.fromRGB(90, 92, 100), 0.4, 18)
		end
		task.delay(life, function()
			emitter.Enabled = false
		end)
		Debris:AddItem(attachment, life + 1.2)
	else
		local isCounter = kind == "Counter"
		local shell = makePart({
			Name = kind .. "Aura",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * (if isCounter then 5.5 else 6.5),
			Material = Enum.Material.ForceField,
			Color = Theme.Color.Gold,
			Transparency = if isCounter then 0.2 else 0.45,
			CFrame = root.CFrame,
		})
		follow(shell, root, CFrame.new(0, -0.3, 0), os.clock() + life)
		holder = shell
		local feet = feetOf(character)
		if feet then
			burstRing(feet, 0.8, if isCounter then 3 else 4.5, Theme.Color.Gold, 0.35, 18)
		end
	end
	auras[key] = holder
	task.delay(life + 1.3, function()
		if auras[key] == holder then
			auras[key] = nil
		end
	end)
end

-- Target lock ring ----------------------------------------------------------------------

local lockModel: Model? = nil
local lockHighlight: Highlight? = nil

-- Gold ring under the locked monster plus a thin gold outline; nil removes both.
function EffectsController:SetLockTarget(model: Model?)
	if lockModel then
		lockModel:Destroy()
		lockModel = nil
	end
	if lockHighlight then
		lockHighlight:Destroy()
		lockHighlight = nil
	end
	if not model or not model.Parent then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		root = model.PrimaryPart
	end
	if not root then
		return
	end
	local ok, boxCFrame, boxSize = pcall(function()
		return model:GetBoundingBox()
	end)
	local radius, offsetY = 2.5, -2
	if ok then
		radius = math.max(boxSize.X, boxSize.Z) / 2 + 0.8
		offsetY = (boxCFrame.Position.Y - boxSize.Y / 2) - root.Position.Y + 0.12
	end
	local ring = ringModel(radius, Theme.Color.Gold, 20, 0.22, 0.1)
	ring.Name = "LockRing"
	follow(ring, root, CFrame.new(0, offsetY, 0))
	lockModel = ring

	local highlight = Instance.new("Highlight")
	highlight.Name = "LockHighlight"
	highlight.Adornee = model
	highlight.FillTransparency = 1
	highlight.OutlineColor = Theme.Color.Gold
	highlight.OutlineTransparency = 0.2
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = getFolder()
	lockHighlight = highlight
end

-- Projectiles, explosions, chain lightning, heals --------------------------------------------

-- Your own shot, drawn at once (CombatController).
function EffectsController:LocalProjectile(kind: string, origin: Vector3, direction: Vector3, speed: number, range: number)
	ProjectileVisuals.spawn(kind, origin, direction, speed, range, nil)
end

function EffectsController:Explosion(position: Vector3, radius: number, kind: string?)
	local style = ProjectileVisuals.style(kind)
	local ball = makePart({
		Name = "Explosion",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one,
		CFrame = CFrame.new(position),
		Color = style.Color,
		Transparency = 0.25,
	})
	tween(ball, 0.35, { Size = Vector3.one * radius * 2, Transparency = 1 })
	Debris:AddItem(ball, 0.4)
	local groundY = findGroundY(position) or (position.Y - 1)
	burstRing(Vector3.new(position.X, groundY + 0.1, position.Z), 0.5, radius, style.Color, 0.45, 28)
	local root = getRoot(player.Character)
	if root and (root.Position - position).Magnitude < radius + 12 then
		self:Shake(0.18, 0.2)
	end
end

-- Jagged bolt through the points.
function EffectsController:Chain(points: { Vector3 })
	local color = ProjectileVisuals.style("Lightning").Color
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local pieces = 4
		local previous = a
		for j = 1, pieces do
			local t = j / pieces
			local point = a:Lerp(b, t)
			if j < pieces then
				point += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.6
			end
			local length = (point - previous).Magnitude
			if length > 0.05 then
				local part = makePart({
					Name = "Chain",
					Size = Vector3.new(0.18, 0.18, length),
					CFrame = CFrame.lookAt((previous + point) / 2, point),
					Color = color,
					Transparency = 0.05,
				})
				tween(part, 0.3, { Transparency = 1 }, Enum.EasingStyle.Linear)
				Debris:AddItem(part, 0.35)
			end
			previous = point
		end
		ProjectileVisuals.impact("Lightning", b)
	end
end

function EffectsController:HealRing(position: Vector3, radius: number)
	local groundY = findGroundY(position) or (position.Y - 2.5)
	local center = Vector3.new(position.X, groundY + 0.12, position.Z)
	burstRing(center, 1, radius, Theme.Color.Emerald, 0.7, 32)
	burstRing(center, 0.5, radius * 0.6, Color3.fromRGB(190, 240, 210), 0.55, 20)
	local attachment = Instance.new("Attachment")
	attachment.Position = center
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Lifetime = NumberRange.new(0.6, 1)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 0.7
	emitter.Color = ColorSequence.new(Theme.Color.Emerald)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	emitter.Parent = attachment
	emitter:Emit(24)
	Debris:AddItem(attachment, 1.2)
end

-- Server effects -------------------------------------------------------------

local function isVector(v: any): boolean
	return typeof(v) == "Vector3"
end

local function isNumber(v: any): boolean
	return typeof(v) == "number" and v == v
end

local RESULT_TEXT = {
	Dodged = { Text = "Dodged", Color = Theme.Color.Emerald, Size = 24 },
	Blocked = { Text = "Blocked", Color = Theme.Color.Text, Size = 24 },
	Parried = { Text = "Parried!", Color = Theme.Color.Gold, Size = 30, Pop = true },
	GuardBreak = { Text = "Guard Break", Color = Theme.Color.Danger, Size = 26, Pop = true },
}

function EffectsController:_onEffect(kind: any, payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	if kind == "Swing" then
		-- Our own swings were already drawn locally by CombatController. School is optional in the payload.
		if payload.Character ~= player.Character then
			local school = if typeof(payload.School) == "string" then payload.School else nil
			self:Slash(payload.Character, payload.Kind, payload.Combo, school)
		end
	elseif kind == "Hit" then
		if not isVector(payload.Position) or not isNumber(payload.Amount) then
			return
		end
		local own = payload.AttackerId == player.UserId
		if payload.Burn then
			self:DamageNumber(payload.Position, payload.Amount, if own then "Burn" else "BurnOther")
			return
		end
		local numberKind = if not own then "Other" elseif payload.Crit then "Crit" else "Dealt"
		self:DamageNumber(payload.Position, payload.Amount, numberKind)
		if own then
			if payload.Crit then
				self:Shake(0.22, 0.18)
			else
				self:Shake(0.12, 0.14)
			end
		end
	elseif kind == "PlayerHit" then
		local position = headPosition(payload.Character)
		if not position then
			return
		end
		local isLocal = payload.Character == player.Character
		local result = payload.Result
		local amount = if isNumber(payload.Amount) then payload.Amount else 0
		local textStyle = RESULT_TEXT[result]
		if textStyle then
			self:Popup(position + Vector3.new(0, 0.8, 0), textStyle.Text, {
				Color = textStyle.Color,
				Size = if isLocal then textStyle.Size else textStyle.Size - 6,
				Pop = textStyle.Pop,
				Font = Theme.Font.Bold,
				Alpha = if isLocal then 0 else 0.25,
			})
		end
		if (result == "Hit" or result == "Blocked" or result == "GuardBreak") and amount > 0 then
			self:DamageNumber(position, amount, if isLocal then "Taken" else "TakenOther")
		end
	elseif kind == "Telegraph" then
		if isVector(payload.Position) and isNumber(payload.Radius) and isNumber(payload.Duration) then
			self:Telegraph(payload.Position, math.max(payload.Radius, 0.5), math.clamp(payload.Duration, 0.05, 5))
		end
	elseif kind == "TelegraphLine" then
		if
			isVector(payload.Position)
			and isVector(payload.Direction)
			and isNumber(payload.Length)
			and isNumber(payload.Width)
			and isNumber(payload.Duration)
		then
			self:TelegraphLine(
				payload.Position,
				payload.Direction,
				math.clamp(payload.Length, 1, 80),
				math.clamp(payload.Width, 0.5, 20),
				math.clamp(payload.Duration, 0.05, 5)
			)
		end
	elseif kind == "MonsterDied" then
		if isVector(payload.Position) then
			self:DeathPuff(payload.Position)
		end
	elseif kind == "LevelUp" then
		self:LevelUpRing(payload.Character)
	elseif kind == "Projectile" then
		-- The owner draws their own shots locally; the server should not send these to them, but check anyway.
		if payload.Owner == player.UserId then
			return
		end
		if isVector(payload.Origin) and isVector(payload.Direction) and isNumber(payload.Speed) and isNumber(payload.Range) then
			local projectileKind = if typeof(payload.Kind) == "string" then payload.Kind else "Arrow"
			ProjectileVisuals.spawn(
				projectileKind,
				payload.Origin,
				payload.Direction,
				math.clamp(payload.Speed, 1, 1000),
				math.clamp(payload.Range, 1, 500),
				if isNumber(payload.Id) then payload.Id else nil,
				true
			)
		end
	elseif kind == "ProjectileEnd" then
		if not isVector(payload.Position) then
			return
		end
		local projectileKind = if typeof(payload.Kind) == "string" then payload.Kind else nil
		local own = payload.Owner == player.UserId
		ProjectileVisuals.finish(payload.Id, own, projectileKind, payload.Position)
		ProjectileVisuals.impact(projectileKind, payload.Position)
		if isNumber(payload.Explode) and payload.Explode > 0 then
			self:Explosion(payload.Position, math.min(payload.Explode, 30), projectileKind)
		end
	elseif kind == "Chain" then
		local points = {}
		if typeof(payload.Points) == "table" then
			for _, point in payload.Points do
				if isVector(point) then
					table.insert(points, point)
				end
				if #points >= 12 then
					break
				end
			end
		end
		if #points >= 2 then
			self:Chain(points)
		end
	elseif kind == "Heal" then
		if isVector(payload.Position) then
			self:HealRing(payload.Position, if isNumber(payload.Radius) then math.clamp(payload.Radius, 2, 40) else 10)
		end
	elseif kind == "Buff" then
		local buffKind = payload.Kind
		if (buffKind == "Stance" or buffKind == "Smoke" or buffKind == "Counter") and isNumber(payload.Duration) then
			self:Aura(payload.Character, buffKind, payload.Duration)
		end
	elseif kind == "Dash" then
		-- Other players' dashes (ours was drawn locally).
		if payload.Character ~= player.Character then
			local key = if typeof(payload.Kind) == "string" then payload.Kind else nil
			self:DashTrail(payload.Character, key, 0.3)
		end
	end
end

function EffectsController:Init(_registry) end

function EffectsController:Start()
	Net.listen("Effect", function(kind, payload)
		self:_onEffect(kind, payload)
	end)
	RunService:BindToRenderStep("FrontierCameraShake", Enum.RenderPriority.Camera.Value - 1, updateShake)
	RunService.RenderStepped:Connect(updateFollowers)
end

return EffectsController
