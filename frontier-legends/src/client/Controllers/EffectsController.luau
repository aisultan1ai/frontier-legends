-- Visual feedback for combat: damage numbers (orange for burn ticks), result text, per-school slash arcs,
-- projectiles (ProjectileVisuals), explosions, chain lightning, heal rings, buff auras, dash trails, the Bow/Staff
-- charge ring, the target-lock ring, telegraph discs, level-up rings and a light camera shake.
-- Slice 7 (world boss): cone telegraphs, the expanding spore ring, glowing-leaf safe spots, sap tethers and green
-- heal numbers.
-- Combat juice pack (review plan item 3): anime slashes, star sparks, shards, speed lines, ground cracks and element
-- touches (CombatVfx), hit-stop, monster hit flash and FOV kick (HitFeel), sounds and zone music (SoundController,
-- started here; ids in SoundLibrary), a bigger outlined crit number and the PlayerHit knockback on our own character.
-- Camera shake and kick follow ClientSettings.Shake (Settings window).
-- Monster deaths and the rewards that fly to the player live in DeathBurst and RewardFlight.
-- Everything here is local art (neon parts, billboards and particles).

local CollectionService = game:GetService("CollectionService")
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
local CombatVfx = require(script.Parent:WaitForChild("CombatVfx"))
local HitFeel = require(script.Parent:WaitForChild("HitFeel"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))
local WorldBosses = require(Shared:WaitForChild("Data"):WaitForChild("WorldBosses")) :: any
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local PortalVfx = require(script.Parent:WaitForChild("PortalVfx"))
local HorizonVfx = require(script.Parent:WaitForChild("HorizonVfx"))
local Spinner = require(script.Parent:WaitForChild("Spinner"))
local AmbientLife = require(script.Parent:WaitForChild("AmbientLife"))
local BossFx = require(script.Parent:WaitForChild("BossFx"))
local BreakMoment = require(script.Parent:WaitForChild("BreakMoment"))
local DeathBurst = require(script.Parent:WaitForChild("DeathBurst"))
local OriginFx = require(script.Parent:WaitForChild("OriginFx"))
local RewardFlight = require(script.Parent:WaitForChild("RewardFlight"))
local OriginInfo = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("OriginInfo"))
local ClientSettings = require(script.Parent:WaitForChild("ClientSettings"))
local CharacterAnimator = require(script.Parent:WaitForChild("CharacterAnimator")) -- CharacterAnimator hook

local player = Players.LocalPlayer

local RING_SEGMENTS = 20
local NUMBER_MAX_DISTANCE = 120
local HEAL_COLOR = Color3.fromRGB(120, 230, 120)
local SPORE_COLOR = Color3.fromRGB(235, 175, 60) -- RingWave: amber, "danger coming", not the red of a strike
local SAFE_COLOR = Color3.fromRGB(110, 235, 130) -- SafeZone: bright leaf green, "stand here"
-- A monster's Special (Plan 1.0): violet ground marker and name, so it never looks like a normal red wind-up.
local SPECIAL_COLOR = Color3.fromRGB(104, 34, 224) -- deep: the Neon marker shows much lighter (a mid violet read as pink)
local SPECIAL_TEXT = Color3.fromRGB(216, 164, 255)
local ATTACK_NAME_RANGE = 70 -- studs
local WEAK_COLOR = Color3.fromRGB(150, 104, 96) -- the tired attack after a Posture Break: a washed-out red
local BLOCK_BLUE = Color3.fromRGB(140, 196, 255) -- the Warden's raised shield
local INTRO_RANGE = 120 -- studs: the intro zoom
local SAFE_BAND_FROM = 0.375 -- the safe band starts at this share of the ring: 6 of 16 studs (Dungeons LastStand)
local RING_DRAWN = 90 -- studs: a "to the walls" ring is drawn this far out
local BREAK_COLOR = Color3.fromRGB(255, 214, 120) -- PostureBreak: bright gold, the same as the Posture countdown
local BREAK_SHAKE_RANGE = 60 -- studs
local SAP_COLOR = Color3.fromRGB(120, 220, 90) -- Tether: green sap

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
	Stroke: number?, -- outline thickness (default 2)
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
	local stroke = Theme.textStroke(label, 0.15, s.Stroke or 2)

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
	-- kind: "Dealt", "Heavy", "Crit", "Other" (someone else's hit), "Taken" (local player), "TakenOther",
	-- "Heal" (green "+N"). Crits are big, outlined thick and pop in from 1.45x.
	local text = Theme.formatNumber(amount)
	if kind == "Crit" then
		self:Popup(position, text .. "!", {
			Color = Theme.Color.Gold,
			Size = 46,
			Pop = true,
			Rise = 3.8,
			Duration = 1.1,
			Stroke = 3,
		})
	elseif kind == "Heavy" then
		self:Popup(position, text, { Color = Theme.Color.Text, Size = 32, Pop = true, Rise = 3.2, Stroke = 3 })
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
	elseif kind == "Heal" then
		self:Popup(position, "+" .. text, { Color = HEAL_COLOR, Size = 22, Rise = 2.6 })
	else
		self:Popup(position, text, { Color = Theme.Color.Text, Size = 26 })
	end
end

-- Slash arc ------------------------------------------------------------------

-- Anime crescent (CombatVfx.Slash): white core, school-colour edge, swept tip to tip, gone in 0.16-0.2 s.
-- kind: "Attack" | "Heavy" | "Skill"; combo tilts the arc and flips the sweep so a combo reads as different swings.
-- school: Daggers draw short, quick arcs; projectile schools (Bow, Staff) draw none (their shot is the effect).
-- Plays the swing sound from the character.
-- CharacterAnimator hook: Sword arcs follow its clips, { roll (degrees), sweep right to left }: 1 forehand, a shallow
-- diagonal down to the left; 2 level backhand to the right; 3 wide level forehand to the left. All rolls are small and
-- tilt the same way, so consecutive arcs only fan out and never cross into an X or a cross (owner rule).
local SWORD_STEPS = { { 20, true }, { 0, false }, { 8, true } }
local DAGGER_ROLLS = { 28, -28, 14, -14, 0 }
local SLASH_LEAD = 0.03 -- CharacterAnimator hook: the arc sweeps in 0.05 s, so it starts this much before the impact

function EffectsController:Slash(character: any, kind: string?, combo: number?, school: string?, atImpact: boolean?)
	local root = getRoot(character)
	if not root then
		return
	end
	-- CharacterAnimator hook: the body swing starts on the press; the arc and the swish wait for the impact frame
	-- (the school's HitDelay). Swings without a clip yet keep drawing at once (ImpactDelay 0).
	-- For a Heavy or Skill, combo is the strike number and the caller spaces strikes by HitInterval: one clip covers
	-- them all, so only strike 1 starts it. Later strikes keep the same delay, which puts each arc on its server hit.
	if not atImpact then
		if kind == "Attack" or (combo or 1) == 1 then
			CharacterAnimator:PlaySwing(character, kind, combo, school)
		end
		local impact = CharacterAnimator:ImpactDelay(kind, combo, school)
		if impact > SLASH_LEAD then
			task.delay(impact - SLASH_LEAD, self.Slash, self, character, kind, combo, school, true)
			return
		end
	end
	local schoolDef = if school then Weapons.Schools[school] else nil
	if schoolDef and schoolDef.Attack and schoolDef.Attack.Kind == "Projectile" then
		return
	end
	local daggers = school == "Daggers"
	local step = combo or 1
	local mirror = step % 2 == 0
	local radius, spread, roll, width
	if kind == "Heavy" then
		if daggers then
			radius, spread, roll, width = 2.6, 130, math.rad(if step % 2 == 0 then -24 else 24), 0.9
		else
			radius, spread, roll, width = 3.4, 150, math.rad(-8), 1.5
		end
	elseif kind == "Skill" then
		if daggers then
			radius, spread, roll, width = 2.9, 140, math.rad(DAGGER_ROLLS[step] or 0), 0.8
		else
			radius, spread, roll, width = 4.6, 180, math.rad(-12), 1.3
		end
	elseif daggers then
		radius, spread, roll, width = 2.6, 110, math.rad(DAGGER_ROLLS[step] or 0), 0.6
	else
		local sword = SWORD_STEPS[step] or SWORD_STEPS[1] -- CharacterAnimator hook
		radius, spread, roll, width = 3.6, 130, math.rad(sword[1]), 1
		mirror = sword[2]
	end
	CombatVfx.Slash(root.CFrame, {
		Radius = radius,
		Spread = spread,
		Roll = roll,
		Width = width,
		School = school,
		Heavy = kind == "Heavy" or kind == "Skill",
		Mirror = mirror,
	})
	local sound = if kind == "Heavy" or kind == "Skill" then "SwingHeavy" elseif daggers then "SwingDaggers" else "SwingSword"
	SoundController:Play(sound, root)
end

-- Telegraph ------------------------------------------------------------------

-- A monster that dies mid-wind-up takes its ground marker along: it would warn of a hit that never comes.
local function dropWithSource(source: any, parts: { BasePart }, duration: number)
	if typeof(source) ~= "Instance" or not source:IsDescendantOf(workspace) then
		return
	end
	local connection
	connection = source.AncestryChanged:Connect(function()
		if source:IsDescendantOf(workspace) then
			return
		end
		connection:Disconnect()
		for _, part in parts do
			tween(part, 0.12, { Transparency = 1 })
		end
	end)
	task.delay(duration, function()
		connection:Disconnect()
	end)
end

-- Red ground disc for the wind-up; an inner disc grows to the edge when the attack lands. color: SPECIAL_COLOR for a
-- monster's Special.
function EffectsController:Telegraph(position: Vector3, radius: number, duration: number, color: Color3?, source: any)
	local tint = color or Theme.Color.Danger
	local groundY = findGroundY(position) or (position.Y - 2)
	local cf = CFrame.new(position.X, groundY + 0.06, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	local diameter = radius * 2

	local outer = makePart({
		Name = "Telegraph",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, diameter, diameter),
		CFrame = cf,
		Color = tint,
		Transparency = 0.72,
	})
	local inner = makePart({
		Name = "TelegraphFill",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 0.2, 0.2),
		CFrame = cf,
		Color = tint,
		Transparency = 0.45,
	})
	tween(inner, duration, { Size = Vector3.new(0.08, diameter, diameter) }, Enum.EasingStyle.Linear)
	task.delay(duration, function()
		tween(outer, 0.15, { Transparency = 1 })
		tween(inner, 0.15, { Transparency = 1 })
	end)
	Debris:AddItem(outer, duration + 0.2)
	Debris:AddItem(inner, duration + 0.2)
	dropWithSource(source, { outer, inner }, duration)
end

-- Line telegraph (charging monsters): a red ground rectangle from Position along Direction; the inner fill runs
-- to the far end when the charge starts.
function EffectsController:TelegraphLine(
	position: Vector3,
	direction: Vector3,
	length: number,
	width: number,
	duration: number,
	color: Color3?,
	source: any
)
	local tint = color or Theme.Color.Danger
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
		Color = tint,
		Transparency = 0.72,
	})
	local nearCenter = start + heading * 0.1
	local inner = makePart({
		Name = "TelegraphLineFill",
		Size = Vector3.new(width, 0.08, 0.2),
		CFrame = CFrame.lookAt(nearCenter + Vector3.new(0, 0.01, 0), nearCenter + Vector3.new(0, 0.01, 0) + heading),
		Color = tint,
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
	dropWithSource(source, { outer, inner }, duration)
end

-- A Special's name over the monster while it winds up, in the colour of its ground marker. Above the nameplate; at the
-- middle of the body on tall monsters, whose head is off screen up close. Goes with the monster if it dies.
function EffectsController:AttackName(source: any, text: string, duration: number)
	local root = getRoot(source)
	local own = getRoot(player.Character)
	if not root or not own or (root.Position - own.Position).Magnitude > ATTACK_NAME_RANGE then
		return
	end
	local old = root:FindFirstChild("AttackName")
	if old then
		old:Destroy()
	end
	local tall = root.Size.Y >= 9
	local gui = Theme.create("BillboardGui", {
		Name = "AttackName",
		Size = UDim2.fromOffset(180, 24),
		ExtentsOffsetWorldSpace = Vector3.new(0, if tall then 0 else 1, 0),
		StudsOffsetWorldSpace = Vector3.new(0, if tall then 2 else 1.2, 0),
		SizeOffset = Vector2.new(0, if tall then 0 else 1.9),
		LightInfluence = 0,
		AlwaysOnTop = true,
		ResetOnSpawn = false,
		Adornee = root,
	})
	local label = Theme.label({
		Name = "Text",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = 24,
		TextColor3 = SPECIAL_TEXT,
		Text = string.sub(text, 1, 24),
		Parent = gui,
	})
	local stroke = Theme.textStroke(label, 0.05, 2)
	gui.Parent = root
	tween(label, 0.15, { TextSize = 18 }, Enum.EasingStyle.Back)
	task.delay(duration, function()
		tween(label, 0.2, { TextTransparency = 1 })
		tween(stroke, 0.2, { Transparency = 1 })
	end)
	Debris:AddItem(gui, duration + 0.25)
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
	amplitude *= ClientSettings.ShakeScale()
	if amplitude <= 0 then
		return
	end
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
	origin_blink = OriginInfo.accent("starwoven"),
	origin_gust_step = OriginInfo.accent("reedfolk"),
}

function EffectsController:DashTrail(character: any, key: string?, duration: number?)
	local root = getRoot(character)
	if not root then
		return
	end
	SoundController:Play("Dodge", root)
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
	self:ReleaseSound(kind, origin)
end

-- Bow release or staff cast, by projectile kind (arrows twang, everything else is a spell).
function EffectsController:ReleaseSound(kind: string?, origin: Vector3)
	local arrow = typeof(kind) == "string" and string.find(kind, "Arrow", 1, true) ~= nil
	SoundController:Play(if arrow then "BowRelease" else "StaffCast", origin)
end

-- Our own dodge roll (CombatController draws no trail for it): just the whoosh.
function EffectsController:Dodge(character: any)
	local root = getRoot(character)
	if root then
		SoundController:Play("Dodge", root)
	end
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

-- World boss shapes (Slice 7) --------------------------------------------------

-- Flat right triangle on the ground (a WedgePart on its side): right angle at `corner`, legs to `a` and `b`.
local function groundTriangle(corner: Vector3, a: Vector3, b: Vector3, props: { [string]: any }): WedgePart?
	local legA = a - corner
	local legB = b - corner
	if legA.Magnitude < 0.05 or legB.Magnitude < 0.05 then
		return nil
	end
	-- WedgePart: right angle at local (-Y, +Z); its legs run along +Y (Size.Y) and -Z (Size.Z).
	local yAxis = legB.Unit
	local zAxis = -legA.Unit
	local xAxis = yAxis:Cross(zAxis)
	local wedge = Instance.new("WedgePart")
	wedge.Anchored = true
	wedge.CanCollide = false
	wedge.CanQuery = false
	wedge.CanTouch = false
	wedge.CastShadow = false
	wedge.Material = Enum.Material.Neon
	wedge.Size = Vector3.new(props.Thickness or 0.06, legB.Magnitude, legA.Magnitude)
	wedge.CFrame = CFrame.fromMatrix(corner + legB / 2 + legA / 2, xAxis, yAxis, zAxis)
	wedge.Color = props.Color
	wedge.Transparency = props.Transparency
	wedge.Name = props.Name or "Wedge"
	wedge.Parent = getFolder()
	return wedge
end

-- Ground fan from `apex` along `heading` (flat unit vector): `range` studs, `angle` degrees full width.
local function groundFan(apex: Vector3, heading: Vector3, range: number, angle: number, props: { [string]: any }): { BasePart }
	local parts = {}
	local slices = math.clamp(math.ceil(angle / 10), 1, 36)
	local step = math.rad(angle) / slices
	local first = -math.rad(angle) / 2
	for i = 0, slices - 1 do
		local a0 = first + i * step
		local a1 = a0 + step
		local p0 = apex + (CFrame.fromAxisAngle(Vector3.yAxis, a0) * heading) * range
		local p1 = apex + (CFrame.fromAxisAngle(Vector3.yAxis, a1) * heading) * range
		local mid = (p0 + p1) / 2
		for _, edge in { p0, p1 } do
			local part = groundTriangle(mid, apex, edge, props)
			if part then
				table.insert(parts, part)
			end
		end
	end
	return parts
end

-- Cone telegraph (Thorn Volley): a red ground wedge from Position along Direction. It darkens over the wind-up
-- and its rim brightens, then it flashes and fades when the strike lands.
function EffectsController:TelegraphCone(
	position: Vector3,
	direction: Vector3,
	range: number,
	angle: number,
	duration: number,
	color: Color3?
)
	local tint = color or Theme.Color.Danger
	if angle >= 359 then
		self:Telegraph(position, range, duration, color)
		return
	end
	local heading = Vector3.new(direction.X, 0, direction.Z)
	if heading.Magnitude < 1e-3 then
		return
	end
	heading = heading.Unit
	local groundY = findGroundY(position) or (position.Y - 2)
	local apex = Vector3.new(position.X, groundY + 0.06, position.Z)
	local outer = groundFan(apex, heading, range, angle, { Name = "TelegraphCone", Color = tint, Transparency = 0.72 })
	local fill = groundFan(apex + Vector3.new(0, 0.02, 0), heading, range, angle, {
		Name = "TelegraphConeFill",
		Color = tint,
		Transparency = 0.95,
		Thickness = 0.08,
	})
	for _, part in fill do
		tween(part, duration, { Transparency = 0.4 }, Enum.EasingStyle.Linear)
	end
	-- Rim: short neon segments along the far arc.
	local rim = {}
	local segments = math.clamp(math.ceil(angle / 8), 2, 45)
	local step = math.rad(angle) / segments
	local chord = 2 * range * math.sin(step / 2)
	for i = 0, segments - 1 do
		local a = -math.rad(angle) / 2 + (i + 0.5) * step
		local out = CFrame.fromAxisAngle(Vector3.yAxis, a) * heading
		local at = apex + out * range + Vector3.new(0, 0.03, 0)
		table.insert(rim, makePart({
			Name = "TelegraphConeRim",
			Size = Vector3.new(chord, 0.1, 0.35),
			CFrame = CFrame.lookAt(at, at + out),
			Color = tint,
			Transparency = 0.5,
		}))
	end
	task.delay(duration, function()
		for _, part in outer do
			tween(part, 0.25, { Transparency = 1 })
		end
		for _, part in fill do
			part.Transparency = 0.2
			tween(part, 0.25, { Transparency = 1 })
		end
		for _, part in rim do
			tween(part, 0.25, { Transparency = 1 })
		end
	end)
	for _, list in { outer, fill, rim } do
		for _, part in list do
			Debris:AddItem(part, duration + 0.35)
		end
	end
end

-- Flat ring between two radii, as trapezoids that share edges (no overlaps, so the colour stays even).
local function groundRing(
	center: Vector3,
	inner: number,
	outer: number,
	slices: number,
	props: { [string]: any }
): { BasePart }
	local parts = {}
	local half = math.pi / slices
	for i = 0, slices - 1 do
		local turn = CFrame.fromAxisAngle(Vector3.yAxis, i * 2 * half)
		local ahead, side = turn * Vector3.zAxis, turn * Vector3.xAxis
		local near, far = ahead * (inner * math.cos(half)), ahead * (outer * math.cos(half))
		local w0, w1 = inner * math.sin(half), outer * math.sin(half)
		local middle = center + (near + far) / 2
		table.insert(parts, makePart({
			Name = props.Name,
			Size = Vector3.new(2 * w0, 0.06, (far - near).Magnitude),
			CFrame = CFrame.lookAt(middle, middle + ahead),
			Color = props.Color,
			Transparency = props.Transparency,
		}))
		for _, sign in { -1, 1 } do
			local corner = center + far + side * (sign * w0)
			local wedge =
				groundTriangle(corner, center + near + side * (sign * w0), center + far + side * (sign * w1), props)
			if wedge then
				table.insert(parts, wedge)
			end
		end
	end
	return parts
end

-- Effect "TelegraphRing" (the Warden's Last Stand): danger from innerRadius to the walls, while a normal disc marks the
-- danger around the boss. The band between the two is the only safe place, so it is drawn green and bright-edged.
function EffectsController:TelegraphRing(position: Vector3, innerRadius: number, outerRadius: number, duration: number)
	local groundY = findGroundY(position) or (position.Y - 2)
	local center = Vector3.new(position.X, groundY + 0.06, position.Z)
	local slices = VfxQuality.pick(28, 24, 18)
	local danger = groundRing(center, innerRadius, math.clamp(outerRadius, innerRadius + 1, RING_DRAWN), slices, {
		Name = "TelegraphRing",
		Color = Theme.Color.Danger,
		Transparency = 0.8,
	})
	for _, part in danger do
		tween(part, duration, { Transparency = 0.35 }, Enum.EasingStyle.Linear)
	end
	local safe = groundRing(center, innerRadius * SAFE_BAND_FROM, innerRadius, slices, {
		Name = "TelegraphSafeBand",
		Color = SAFE_COLOR,
		Transparency = 0.45,
	})
	local rims = {}
	for _, radius in { innerRadius * SAFE_BAND_FROM + 0.3, innerRadius - 0.3 } do
		local rim = ringModel(radius, SAFE_COLOR, slices * 2, 0.4, 0)
		rim:PivotTo(CFrame.new(center + Vector3.new(0, 0.05, 0)))
		table.insert(rims, rim)
	end
	task.delay(duration, function()
		for _, list in { danger, safe } do
			for _, part in list do
				tween(part, 0.2, { Transparency = 1 })
			end
		end
	end)
	for _, list in { danger, safe } do
		for _, part in list do
			Debris:AddItem(part, duration + 0.25)
		end
	end
	for _, rim in rims do
		Debris:AddItem(rim, duration + 0.05)
	end
end

-- Expanding ring (Spore Ring): during the wind-up an amber circle pulses at the start radius; then a raised amber
-- band (Width studs) runs out from StartRadius to EndRadius at Speed studs/s. Dodge through it as it passes.
function EffectsController:RingWave(position: Vector3, startRadius: number, endRadius: number, speed: number, width: number, delay: number)
	local groundY = findGroundY(position) or (position.Y - 2)
	local center = Vector3.new(position.X, groundY + 0.1, position.Z)
	local base = CFrame.new(center)
	local count = math.clamp(math.floor(endRadius * 1.2), 24, 64)
	local travel = math.max(endRadius - startRadius, 0) / speed

	-- Wind-up warning ring.
	if delay > 0 then
		local warn = ringModel(startRadius, SPORE_COLOR, math.clamp(math.floor(startRadius * 3), 12, 32), 0.5, 0.35)
		warn:PivotTo(base)
		for _, part in warn:GetChildren() do
			if part:IsA("BasePart") then
				tween(part, delay / 2, { Transparency = 0.05 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			end
		end
		Debris:AddItem(warn, delay + 0.05)
	end

	task.delay(delay, function()
		for i = 0, count - 1 do
			local around = base * CFrame.Angles(0, (i / count) * math.pi * 2, 0)
			local part = makePart({
				Name = "RingWave",
				Size = Vector3.new(2 * math.pi * startRadius / count * 1.05, 0.9, width),
				CFrame = around * CFrame.new(0, 0.45, -startRadius),
				Color = SPORE_COLOR,
				Transparency = 0.25,
			})
			tween(part, travel, {
				Size = Vector3.new(2 * math.pi * endRadius / count * 1.05, 0.9, width),
				CFrame = around * CFrame.new(0, 0.45, -endRadius),
			}, Enum.EasingStyle.Linear)
			task.delay(travel, function()
				tween(part, 0.2, { Transparency = 1 })
			end)
			Debris:AddItem(part, travel + 0.25)
		end
	end)
end

-- Safe spot (Wrath of the Forest): a soft green disc with a bright rim, a light column and rising leaf motes, so it
-- reads as "stand here" (green and inviting, never the red of a telegraph).
function EffectsController:SafeZone(position: Vector3, radius: number, duration: number)
	local groundY = findGroundY(position) or (position.Y - 2)
	local center = Vector3.new(position.X, groundY + 0.07, position.Z)
	local diameter = radius * 2
	local disc = makePart({
		Name = "SafeZone",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, diameter, diameter),
		CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		Color = SAFE_COLOR,
		Transparency = 0.6,
	})
	local pulse = TweenService:Create(
		disc,
		TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.4 }
	)
	pulse:Play()
	local rim = ringModel(radius, SAFE_COLOR, math.clamp(math.floor(radius * 5), 16, 40), 0.35, 0.05)
	rim:PivotTo(CFrame.new(center + Vector3.new(0, 0.03, 0)))
	local column = makePart({
		Name = "SafeZoneLight",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(10, diameter * 0.9, diameter * 0.9),
		CFrame = CFrame.new(center + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = SAFE_COLOR,
		Transparency = 0.9,
	})
	column.Material = Enum.Material.ForceField
	local light = Instance.new("PointLight")
	light.Color = SAFE_COLOR
	light.Range = math.min(radius * 2.5, 20)
	light.Brightness = 1.5
	light.Parent = disc
	local leaves = Instance.new("ParticleEmitter")
	leaves.Rate = 6 + radius * 2
	leaves.Lifetime = NumberRange.new(1.2, 1.8)
	leaves.Speed = NumberRange.new(1.5, 3)
	leaves.EmissionDirection = Enum.NormalId.Right -- the cylinder's axis (X) points up after the roll
	leaves.Shape = Enum.ParticleEmitterShape.Box -- the disc part's volume, so motes rise from the whole disc
	leaves.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	leaves.Rotation = NumberRange.new(0, 360)
	leaves.RotSpeed = NumberRange.new(-90, 90)
	leaves.LightEmission = 0.8
	leaves.Color = ColorSequence.new(SAFE_COLOR, Color3.fromRGB(220, 255, 170))
	leaves.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.1) })
	leaves.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	leaves.Parent = disc

	task.delay(duration, function()
		pulse:Cancel()
		leaves.Enabled = false
		tween(disc, 0.3, { Transparency = 1 })
		tween(column, 0.3, { Transparency = 1 })
		for _, part in rim:GetChildren() do
			if part:IsA("BasePart") then
				tween(part, 0.3, { Transparency = 1 })
			end
		end
	end)
	Debris:AddItem(disc, duration + 0.4)
	Debris:AddItem(column, duration + 0.4)
	Debris:AddItem(rim, duration + 0.4)
end

local function tetherPart(target: any): BasePart?
	if typeof(target) ~= "Instance" then
		return nil
	end
	if target:IsA("BasePart") then
		return target
	end
	if target:IsA("Model") then
		local root = target:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			return root
		end
		return target.PrimaryPart
	end
	return nil
end

-- Live tethers by their end parts, so a repeated Tether for the same pair extends it instead of stacking beams.
type TetherEntry = { From: BasePart, To: BasePart, Until: number, Beam: Beam }
local tethers: { TetherEntry } = {}

local function isDead(target: Instance): boolean
	local health = if target:IsA("Model") then target:GetAttribute("Health") else nil
	return typeof(health) == "number" and health <= 0
end

-- Sap link: a green beam from a sprout to the boss that sags a little and flows toward the boss. It ends after
-- `duration` or as soon as either end is gone (died, removed).
-- kind: only "Sap" so far (the payload's Kind); other kinds draw the same beam until they get their own look.
function EffectsController:Tether(from: Instance, to: Instance, duration: number, _kind: string?)
	local fromPart = tetherPart(from)
	local toPart = tetherPart(to)
	if not fromPart or not toPart or fromPart == toPart then
		return
	end
	for _, existing in tethers do
		if existing.From == fromPart and existing.To == toPart and existing.Beam.Parent then
			existing.Until = math.max(existing.Until, os.clock() + duration)
			return
		end
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "TetherFrom"
	a0.Parent = fromPart
	local a1 = Instance.new("Attachment")
	a1.Name = "TetherTo"
	a1.Parent = toPart
	local beam = Instance.new("Beam")
	beam.Name = "Tether"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(SAP_COLOR, Color3.fromRGB(200, 255, 150))
	beam.Width0 = 0.7
	beam.Width1 = 0.45
	beam.FaceCamera = true
	beam.LightEmission = 0.8
	beam.LightInfluence = 0
	beam.CurveSize0 = -2
	beam.CurveSize1 = 2
	beam.Segments = 16
	beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 3
	beam.TextureSpeed = 1.5
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.15),
		NumberSequenceKeypoint.new(1, 0.35),
	})
	beam.Parent = a0
	local entry: TetherEntry = { From = fromPart, To = toPart, Until = os.clock() + duration, Beam = beam }
	table.insert(tethers, entry)
	-- Ends for good the moment either end leaves the workspace or its Health drops to 0. B pools these models, so
	-- a model that comes back later never revives the beam: the server sends a new Tether then.
	local connections: { RBXScriptConnection } = {}
	local ended = false
	local function finish()
		if ended then
			return
		end
		ended = true
		for _, connection in connections do
			connection:Disconnect()
		end
		local index = table.find(tethers, entry)
		if index then
			table.remove(tethers, index)
		end
		a0:Destroy()
		a1:Destroy()
	end
	local function gone(target: Instance): boolean
		return not target:IsDescendantOf(workspace) or isDead(target)
	end
	for _, target in { from, to, fromPart, toPart } do
		table.insert(connections, target.AncestryChanged:Connect(function()
			if gone(target) then
				finish()
			end
		end))
	end
	for _, target in { from, to } do
		if target:IsA("Model") then
			table.insert(connections, target:GetAttributeChangedSignal("Health"):Connect(function()
				if isDead(target) then
					finish()
				end
			end))
		end
	end
	if gone(from) or gone(to) or gone(fromPart) or gone(toPart) then
		finish()
		return
	end
	task.spawn(function()
		while not ended do
			task.wait(0.5)
			if os.clock() >= entry.Until or beam.Parent == nil or a0.Parent == nil or a1.Parent == nil then
				finish()
			end
		end
	end)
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

-- Hits (juice pack) --------------------------------------------------------------------------

local MELEE_SCHOOLS = { Sword = true, Daggers = true }
local TARGET_SEARCH = 6 -- studs: the struck monster when an old server sends no Target

local function nearestMonster(position: Vector3): Model?
	local best: Model? = nil
	local bestDistance = TARGET_SEARCH
	for _, inst in CollectionService:GetTagged("Monster") do
		if inst:IsA("Model") then
			local root = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart
			if root and root:IsA("BasePart") then
				local distance = (root.Position - position).Magnitude
				if distance < bestDistance then
					best = inst
					bestDistance = distance
				end
			end
		end
	end
	return best
end

-- Effect "Hit" (a player hits a monster). Our own hits get the full treatment: hit-stop, flash, spark, shards,
-- element touch, speed lines (crit), ground cracks (melee heavy), FOV kick and shake. Others' hits get a light
-- star and the sound.
function EffectsController:_onHit(payload: { [string]: any })
	local position: Vector3 = payload.Position
	local own = payload.AttackerId == player.UserId
	if payload.Burn then
		self:DamageNumber(position, payload.Amount, if own then "Burn" else "BurnOther")
		return
	end
	local crit = payload.Crit == true
	local heavy = payload.Heavy == true or payload.Kind == "Heavy"
	local blocked = payload.Blocked == true
	local school = if typeof(payload.School) == "string" then payload.School else nil
	local element = if typeof(payload.Element) == "string" then payload.Element else nil
	local schoolColor = if school then CombatVfx.SchoolColor[school] else nil

	local numberKind = if not own then "Other" elseif crit then "Crit" elseif heavy then "Heavy" else "Dealt"
	self:DamageNumber(position, payload.Amount, numberKind)
	local sound = if blocked
		then "GuardBlocked"
		elseif crit then "Crit"
		elseif heavy then "HitHeavy"
		elseif school == "Bow" then "HitArrow"
		else "Hit"
	SoundController:Play(sound, position)

	if not own then
		CombatVfx.Spark(position, schoolColor, false, true)
		return
	end

	local target: Instance? = payload.Target
	if typeof(target) ~= "Instance" or not (target :: Instance):IsA("Model") then
		-- A killing blow can arrive after the model left (Target nil): never flash a bystander then.
		target = if payload.Killing == true then nil else nearestMonster(position)
	end
	local melee = school == nil or MELEE_SCHOOLS[school] == true
	local stop = if crit and heavy
		then HitFeel.STOP.HeavyCrit
		elseif crit then HitFeel.STOP.Crit
		elseif heavy then HitFeel.STOP.Heavy
		else HitFeel.STOP.Normal
	if payload.Killing == true then
		stop = math.max(stop, HitFeel.STOP.Heavy)
	end
	HitFeel.Stop(stop, target, melee)
	HitFeel.Flash(target, if crit then schoolColor else nil)
	CombatVfx.Spark(position, if blocked then nil else schoolColor, crit or heavy)
	if payload.Kindle == true then
		OriginFx.KindleHit(position)
	end
	if not blocked then
		CombatVfx.Element(position, element)
	end
	if crit then
		CombatVfx.SpeedLines(position, schoolColor)
	end
	if heavy and melee then
		CombatVfx.Cracks(position, schoolColor)
	end
	if crit or heavy then
		HitFeel.Kick(if crit and heavy then 3 elseif crit then 2 else 1.5)
		self:Shake(if crit and heavy then 0.32 else 0.22, 0.2)
	else
		self:Shake(0.08, 0.1)
	end
end

local MAX_KNOCKBACK = 120 -- studs/s, sanity cap on the server's velocity

-- Effect "PlayerHit" (a monster hits a player): result text, damage taken, defend sounds, a gold parry spark with a
-- short stop, shake (strong on heavy blows such as boss slams) and the knockback on our own character.
function EffectsController:_onPlayerHit(payload: { [string]: any })
	local position = headPosition(payload.Character)
	local root = getRoot(payload.Character)
	if not position or not root then
		return
	end
	local isLocal = payload.Character == player.Character
	local result = payload.Result
	local amount = if isNumber(payload.Amount) then payload.Amount else 0
	local heavy = payload.Heavy == true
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

	-- Where the blades meet: a little in front of the defender, towards the attacker when known.
	local attacker = payload.Attacker
	local attackerRoot = getRoot(attacker)
	local facing = if attackerRoot
		then (attackerRoot.Position - root.Position) * Vector3.new(1, 0, 1)
		else root.CFrame.LookVector
	local front = root.Position + (if facing.Magnitude > 0.05 then facing.Unit else root.CFrame.LookVector) * 1.6
		+ Vector3.new(0, 0.6, 0)

	if result == "Parried" then
		SoundController:Play("Parry", root)
		CombatVfx.Spark(front, Theme.Color.Gold, true, not isLocal)
		if isLocal then
			HitFeel.Stop(0.08, if typeof(attacker) == "Instance" then attacker else nil, true)
			HitFeel.Kick(1.5)
		end
	elseif result == "Blocked" or result == "GuardBreak" then
		SoundController:Play("Block", root)
		CombatVfx.Spark(front, nil, result == "GuardBreak", not isLocal)
		if isLocal then
			self:Shake(if result == "GuardBreak" then 0.3 else 0.1, if result == "GuardBreak" then 0.25 else 0.12)
		end
	elseif result == "Hit" then
		SoundController:Play("Hurt", root)
		if isLocal then
			self:Shake(if heavy then 0.38 else 0.12, if heavy then 0.32 else 0.14)
			if heavy then
				HitFeel.Kick(2.5)
			end
		end
	end

	local knockback = payload.Knockback
	if isLocal and isVector(knockback) and (knockback :: Vector3).Magnitude > 0 then
		local push = knockback :: Vector3
		if push.Magnitude > MAX_KNOCKBACK then
			push = push.Unit * MAX_KNOCKBACK
		end
		root.AssemblyLinearVelocity += push
	end
end

-- Effect "PostureBreak": an elite's or boss's guard shatters. Flash, star spark, ground cracks, a low clash and a bump
-- for everyone near; BreakMoment shows the word and the countdown of the open window.
function EffectsController:PostureBreak(payload: { [string]: any })
	local position: Vector3 = payload.Position
	local boss = payload.Boss == true
	BreakMoment.Break(payload)
	SoundController:Play("PostureBreak", position)
	CombatVfx.Spark(position, BREAK_COLOR, true)
	CombatVfx.SpeedLines(position, BREAK_COLOR)
	CombatVfx.Cracks(position, BREAK_COLOR)
	HitFeel.Flash(payload.Target, BREAK_COLOR, if boss then 0.45 else 0.3)
	local root = getRoot(player.Character)
	if root and (root.Position - position).Magnitude <= BREAK_SHAKE_RANGE then
		self:Shake(if boss then 0.4 else 0.28, 0.3)
		HitFeel.Kick(if boss then 3 else 2)
	end
end

-- The Special's name in a wind-up payload; nil for a normal attack.
local function specialName(payload: { [string]: any }): string?
	return if typeof(payload.Special) == "string" and payload.Special ~= "" then payload.Special else nil
end

-- Marker colour of a wind-up: tired (after a Posture Break), a Special, or nil for the usual red.
local function windUpColor(payload: { [string]: any }): Color3?
	return if payload.Weak == true then WEAK_COLOR elseif specialName(payload) then SPECIAL_COLOR else nil
end

-- Wind-ups whose payload may name a sound to play as they start (boss moves). A key the library lacks is silent.
local WIND_UPS = {
	Telegraph = true,
	TelegraphLine = true,
	TelegraphCone = true,
	TelegraphRing = true,
	RingWave = true,
	SafeZone = true,
}

local function windUpSound(payload: { [string]: any })
	local at = payload.Position
	if not isVector(at) and typeof(payload.Positions) == "table" then
		at = payload.Positions[1]
	end
	if isVector(at) then
		SoundController:Play(payload.Sound, at)
	end
end

function EffectsController:_card(): any
	local registry = self._registry
	local ui = if typeof(registry) == "table" then registry.UIController else nil
	return ui and ui.BossCard
end

-- Boss moments (Plan 1.0): the text goes to BossCard, the world side to BossFx.
function EffectsController:BossIntro(payload: { [string]: any })
	local duration = if isNumber(payload.Duration) then math.clamp(payload.Duration, 1, 6) else 3
	local card = self:_card()
	if card and typeof(payload.Title) == "string" then
		card:Show(payload.Title, if typeof(payload.Subtitle) == "string" then payload.Subtitle else nil, duration)
	end
	local root, own = getRoot(payload.Target), getRoot(player.Character)
	if root and own and (root.Position - own.Position).Magnitude <= INTRO_RANGE then
		HitFeel.Push(8, 0.7, math.max(0.2, duration - 1.7), 0.8)
	end
end

function EffectsController:BossEnrage(payload: { [string]: any })
	for pulse = 0, 2 do
		task.delay(pulse * 0.4, HitFeel.Flash, payload.Target, Theme.Color.Danger, 0.35)
	end
	-- A world boss's line comes with Notify "WorldBoss" (WorldBossHud): only one of the two is shown.
	local card = self:_card()
	if card and typeof(payload.Text) == "string" and WorldBosses[payload.MonsterId] == nil then
		card:Line(payload.Text, Theme.Color.Danger)
	end
end

function EffectsController:_onEffect(kind: any, payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	if WIND_UPS[kind] and typeof(payload.Sound) == "string" then
		windUpSound(payload)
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
		if payload.Heal == true then
			self:DamageNumber(payload.Position, payload.Amount, "Heal")
			return
		end
		self:_onHit(payload)
	elseif kind == "PlayerHit" then
		self:_onPlayerHit(payload)
	elseif kind == "Telegraph" then
		local special = specialName(payload)
		if isVector(payload.Position) and isNumber(payload.Radius) and isNumber(payload.Duration) then
			local duration = math.clamp(payload.Duration, 0.05, 5)
			self:Telegraph(payload.Position, math.max(payload.Radius, 0.5), duration, windUpColor(payload), payload.Source)
			if special then
				self:AttackName(payload.Source, special, duration)
			end
		end
	elseif kind == "TelegraphLine" then
		local special = specialName(payload)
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
				math.clamp(payload.Duration, 0.05, 5),
				windUpColor(payload),
				payload.Source
			)
			if special then
				self:AttackName(payload.Source, special, math.clamp(payload.Duration, 0.05, 5))
			end
		end
	elseif kind == "TelegraphCone" then
		if
			isVector(payload.Position)
			and isVector(payload.Direction)
			and isNumber(payload.Range)
			and isNumber(payload.Angle)
			and isNumber(payload.Duration)
		then
			self:TelegraphCone(
				payload.Position,
				payload.Direction,
				math.clamp(payload.Range, 1, 80),
				math.clamp(payload.Angle, 5, 360),
				math.clamp(payload.Duration, 0.05, 5),
				windUpColor(payload)
			)
		end
	elseif kind == "TelegraphRing" then
		if
			isVector(payload.Position)
			and isNumber(payload.InnerRadius)
			and isNumber(payload.OuterRadius)
			and isNumber(payload.Duration)
		then
			self:TelegraphRing(
				payload.Position,
				math.clamp(payload.InnerRadius, 2, 60),
				payload.OuterRadius,
				math.clamp(payload.Duration, 0.05, 5)
			)
		end
	elseif kind == "BossIntro" then
		self:BossIntro(payload)
	elseif kind == "BossDefeated" then
		RewardFlight.Hold(if isNumber(payload.Duration) then payload.Duration else 2.5)
		BossFx.Defeated(payload)
	elseif kind == "BossEnrage" then
		self:BossEnrage(payload)
	elseif kind == "BossStance" then
		local root = getRoot(payload.Target)
		if root and typeof(payload.Sound) == "string" then
			SoundController:Play(payload.Sound, root)
		end
		HitFeel.Flash(payload.Target, BLOCK_BLUE, 0.3)
	elseif kind == "GuardBlock" then
		-- Only the Warden's raised shield: an ordinary guard already sounds through the hit itself.
		if payload.Shield == true and isVector(payload.Position) then
			SoundController:Play("ShieldClang", payload.Position)
			CombatVfx.Spark(payload.Position, BLOCK_BLUE, false, true)
		end
	elseif kind == "RingWave" then
		if isVector(payload.Position) and isNumber(payload.EndRadius) and isNumber(payload.Speed) then
			local endRadius = math.clamp(payload.EndRadius, 1, 120)
			self:RingWave(
				payload.Position,
				if isNumber(payload.StartRadius) then math.clamp(payload.StartRadius, 0.5, endRadius) else 1,
				endRadius,
				math.clamp(payload.Speed, 1, 200),
				if isNumber(payload.Width) then math.clamp(payload.Width, 0.5, 12) else 3,
				if isNumber(payload.Delay) then math.clamp(payload.Delay, 0, 5) else 0
			)
		end
	elseif kind == "SafeZone" then
		local radius = if isNumber(payload.Radius) then math.clamp(payload.Radius, 1, 20) else 4
		local duration = if isNumber(payload.Duration) then math.clamp(payload.Duration, 0.2, 10) else 3
		if isVector(payload.Position) then
			self:SafeZone(payload.Position, radius, duration)
		end
		if typeof(payload.Positions) == "table" then
			local shown = 0
			for _, position in payload.Positions do
				if isVector(position) and shown < 8 then
					shown += 1
					self:SafeZone(position, radius, duration)
				end
			end
		end
	elseif kind == "Tether" then
		if typeof(payload.From) == "Instance" and typeof(payload.To) == "Instance" then
			local duration = if isNumber(payload.Duration) then math.clamp(payload.Duration, 0.1, 120) else 5
			self:Tether(payload.From, payload.To, duration, if typeof(payload.Kind) == "string" then payload.Kind else nil)
		end
	elseif kind == "PostureBreak" then
		if isVector(payload.Position) then
			self:PostureBreak(payload)
		end
	elseif kind == "MonsterDied" then
		if isVector(payload.Position) then
			RewardFlight.MonsterDied(payload)
			-- A rigged monster plays a death clip on its carcass: the burst waits for the body to hit the ground.
			local registry = self._registry
			local animator = if typeof(registry) == "table" then registry.MonsterAnimator else nil
			local boss = payload.Boss == true
			local wait = nil
			if boss then
				wait = BossFx.BURST_DELAY -- a boss topples first (BossFx), then bursts from the ground
			elseif animator and animator.DeathDelay then
				wait = animator:DeathDelay(payload)
			end
			DeathBurst.Play(payload, if isNumber(wait) then wait else nil)
			SoundController:Play(if boss then "BossDeath" else "MonsterDeath", payload.Position)
			if boss then
				self:Shake(0.4, 0.5)
				HitFeel.Kick(3)
			end
		end
	elseif kind == "LevelUp" then
		self:LevelUpRing(payload.Character)
		if payload.Character == player.Character then
			SoundController:Play("LevelUp")
		end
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
			self:ReleaseSound(projectileKind, payload.Origin)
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
			if payload.Radius == 0 then
				-- A heal over time on one character (Second Wind): a glow for as long as it lasts.
				local seconds = if isNumber(payload.Duration) then math.clamp(payload.Duration, 0.5, 20) else 1
				OriginFx.Glow(payload.Character, Theme.Color.Emerald, seconds)
			else
				self:HealRing(payload.Position, if isNumber(payload.Radius) then math.clamp(payload.Radius, 2, 40) else 10)
			end
		end
	elseif kind == "Buff" then
		local buffKind = payload.Kind
		if buffKind == "Kindle" and isNumber(payload.Duration) then
			OriginFx.Glow(payload.Character, OriginInfo.accent("emberblood"), math.clamp(payload.Duration, 0.5, 30))
		elseif buffKind == "Smoke" and self._veiled == payload.Character and os.clock() < self._veiledUntil then
			return -- Moonveil fades the character instead
		elseif
			(buffKind == "Stance" or buffKind == "Smoke" or buffKind == "Counter") and isNumber(payload.Duration)
		then
			self:Aura(payload.Character, buffKind, payload.Duration)
		end
	elseif kind == "OriginCast" then
		OriginFx.Cast(payload)
		if payload.Id == "origin_moonveil" then
			local moon = OriginInfo.get("moonmarked")
			self._veiled = payload.Character
			self._veiledUntil = os.clock() + 1
			OriginFx.Fade(payload.Character, moon.Active.Duration or 3)
		elseif payload.Id == "origin_gust_step" and payload.Character ~= player.Character then
			self:DashTrail(payload.Character, payload.Id, 0.3)
		end
	elseif kind == "Dash" then
		-- Other players' dashes (ours was drawn locally).
		if payload.Character ~= player.Character then
			local key = if typeof(payload.Kind) == "string" then payload.Kind else nil
			self:DashTrail(payload.Character, key, 0.3)
		end
	end
end

function EffectsController:Init(registry)
	self._registry = registry
	CombatVfx.Setup(makePart, findGroundY)
	DeathBurst.Setup(getFolder)
	OriginFx.Setup({ Folder = getFolder, Feet = feetOf, Ring = burstRing })
	RewardFlight.Setup(getFolder, if typeof(registry) == "table" then registry.StateController else nil)
	ClientSettings.Bind(if typeof(registry) == "table" then registry.StateController else nil)
	-- Not a bootstrap controller (ClientBootstrap is frozen): reachable through the registry all the same.
	if typeof(registry) == "table" and registry.SoundController == nil then
		registry.SoundController = SoundController
	end
end

function EffectsController:Start()
	SoundController:Start()
	-- Slice 9: portal surfaces (zone-coloured vortex, motes, light, hum). After SoundController: the hum uses its
	-- FrontierSfx group.
	PortalVfx.Start(self._registry)
	HorizonVfx.Start()
	Spinner.Start() -- windmill sails and other `Spin`-tagged scenery
	BossFx.Start({
		Shake = function(amplitude, duration)
			self:Shake(amplitude, duration)
		end,
		Cracks = function(position)
			CombatVfx.Cracks(position, nil)
		end,
	})
	OriginFx.Start() -- the roots of Bramble Snare
	BreakMoment.Start() -- the open-window countdown over broken elites and bosses
	AmbientLife.Start() -- `Sway` plants and `Ambient` butterflies, birds, leaves and nature sounds
	Net.listen("Effect", function(kind, payload)
		self:_onEffect(kind, payload)
	end)
	RunService:BindToRenderStep("FrontierCameraShake", Enum.RenderPriority.Camera.Value - 1, updateShake)
	RunService.RenderStepped:Connect(updateFollowers)
end

return EffectsController
