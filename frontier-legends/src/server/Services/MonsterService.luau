--!strict
-- Monsters: spawning, server AI, damage, death and respawn (GDD 9, 16.2; CONTRACTS.md "MonsterService").
-- Placeholder bodies are built from Monsters[id].Look: one anchored root part (no Humanoid) moved
-- kinematically on the server and snapped to the ground with raycasts.
-- Only awake monsters cost per-frame work; sleeping ones are checked about once a second.
-- Status effects (GDD 5.6): Burn, Slow, Stun, Mark, plus Taunt and DropAggro for skills. Internal timers use
-- os.clock(); the *Until attributes the client reads hold workspace:GetServerTimeNow() when the effect ends.
-- Slice 4: Attack.Kind "Charge" (TelegraphLine + rush) and "Projectile" (Web shot through Systems/Projectiles),
-- Behavior "Flee", Pack spawning, GameEvents "Kill", and Skinnable carcasses with a "Skin" prompt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance"))
local Monsters = require(DataFolder:WaitForChild("Monsters")) :: any
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))

local PlaceConfig = require(script.Parent.Parent:WaitForChild("PlaceConfig")) :: any
local Systems = script.Parent.Parent:WaitForChild("Systems")
local GameEvents = require(Systems:WaitForChild("GameEvents"))
local Projectiles = require(Systems:WaitForChild("Projectiles"))

-- Tuning that is not in Balance yet (candidates for Balance.Monster).
local EFFECT_RADIUS = 120 -- studs; effects go to players this close
local SLEEP_CHECK_INTERVAL = 1 -- seconds between wake checks of a sleeping monster
local WANDER_SPEED_SCALE = 0.4 -- share of MoveSpeed while wandering
local WANDER_PAUSE_MIN = 3 -- seconds between wander moves
local WANDER_PAUSE_MAX = 7
local STAGGER_STUN = 0.8 -- seconds stunned by a Stagger hit (Shield Bash)
local PARRY_STUN = 1.5 -- seconds stunned after the player parries
local CHASE_STOP_SCALE = 0.8 -- stop chasing at this share of the attack reach
local ARRIVE_DISTANCE = 0.75 -- studs; close enough to a move target
local STRIKE_GRACE = 1 -- studs added to the strike disc radius
local PLAYER_RADIUS = 1 -- studs; player body size for the strike check
local VERTICAL_REACH = 6 -- studs of height difference an attack can still reach
local STEP_HEIGHT = 4 -- studs a monster can step up per frame
local FALL_DEPTH = 30 -- studs a ground ray looks down while moving
local SPAWN_RAY_HEIGHT = 100 -- studs above a spawn point the ground ray starts
local MAX_PER_MARKER = 30
local DEFAULT_COUNT = 3
local DEFAULT_RADIUS = 15
local DEFAULT_RESPAWN = 20
local TURN_RATE = math.rad(240) -- radians per second a monster turns to face its target (snapping made back attacks impossible)
local WINDUP_FACING_DOT = 0.7 -- a monster starts a strike only when it faces its target within ~45 degrees
local BURN_EPSILON = 1e-3 -- seconds; lets the last burn tick land exactly at the end of the duration
local STATUS_ATTRIBUTES = { "BurnUntil", "SlowUntil", "StunUntil", "MarkUntil" }
local PACK_RADIUS = 5 -- studs; pack members spawn and wander this close to their pack's center
local FLEE_STEP = 12 -- studs a fleeing monster runs per decision
local FLEE_LEASH_SCALE = 0.9 -- fleeing stays inside this share of the leash
local FLEE_HIT_TIME = 3 -- seconds a hit Flee monster keeps running from its attacker, even beyond FleeRange
local WEB_RADIUS = 1.5 -- studs; hit sphere of monster projectiles
local PROJECTILE_RANGE_GRACE = 4 -- studs a monster projectile flies past the attack reach
local DEFAULT_MONSTER_PROJECTILE_SPEED = 60
local SKIN_DISTANCE_GRACE = 2 -- studs added to Balance.Skinning.Distance for the server check
local CARCASS_DARKEN = 0.35 -- carcass colour = Look.Color blended this much toward black
local DEV_SPAWNS = {
	{ MonsterId = "forest_slime", Center = Vector3.new(40, 0, 0), Count = 5, Radius = 12, RespawnTime = 20 },
	{ MonsterId = "wild_wolf", Center = Vector3.new(-60, 0, 20), Count = 3, Radius = 12, RespawnTime = 20 },
}

type SpawnPoint = {
	MonsterId: string,
	Center: Vector3,
	Count: number,
	Radius: number,
	RespawnTime: number,
}

type Monster = {
	Model: Model,
	Root: BasePart,
	Id: string,
	Def: any,
	Spawn: SpawnPoint,
	HalfHeight: number,
	HalfLength: number, -- half the body length along its look direction
	Reach: number, -- attack range measured from the root's center (0 without an Attack)
	Home: Vector3,
	Level: number,
	Health: number,
	MaxHealth: number,
	Defense: number,
	Alive: boolean,
	Removed: boolean,
	Awake: boolean,
	NextWakeCheck: number,
	State: string, -- "Idle" | "Chase" | "WindUp" | "Charge" | "Flee" | "Return" | "Stunned" | "Dead"
	StateUntil: number,
	Target: Player?,
	NextAttackAt: number,
	Token: number, -- bumped to cancel a pending strike
	MoveTo: Vector3?,
	StopDistance: number,
	Speed: number,
	NextWander: number,
	Contributors: { [Player]: number },
	BodyRadius: number, -- horizontal half-size, added to radius queries
	-- Status effects (os.clock() times; 0 = inactive)
	BurnDamage: number,
	BurnTick: number,
	BurnNext: number,
	BurnUntil: number,
	BurnSource: Player?,
	SlowAmount: number,
	SlowUntil: number,
	MarkBonus: number,
	MarkUntil: number,
	TauntTarget: Player?,
	TauntUntil: number,
	LastFaceAt: number, -- os.clock() of the last turn step
	FleeUntil: number, -- Flee monsters: os.clock() until which they run from Target after being hit
	Pack: Pack?, -- Pack monsters (wolves): the group this monster spawned with
}

type Pack = { Members: { Monster } }

-- One running Charge attack (Attack.Kind "Charge").
type ChargeRun = {
	Token: number,
	Start: Vector3, -- root position when the rush began
	Direction: Vector3, -- flat unit
	Distance: number,
	Speed: number,
	HalfWidth: number,
	Damage: number,
	Traveled: number,
	Hit: { [Player]: boolean },
	DamageOpts: { [string]: any },
}

type Target = { Player: Player, Root: BasePart }

local MonsterService = {}

local CombatSvc: any = nil
local CharacterSvc: any = nil
local LootSvc: any = nil
local InventorySvc: any = nil
local ProfessionSvc: any = nil

local rng = Random.new()
local runtimeFolder: Folder
local monstersFolder: Folder
local carcassFolder: Folder
local records: { Monster } = {}
local byModel: { [Model]: Monster } = {}
local moving: { [Monster]: boolean } = {}
local seenMarkers: { [BasePart]: boolean } = {}
local excludeBase: { Instance } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-- Helpers ---------------------------------------------------------------------

local function refreshRayFilter(characters: { Instance }?)
	local list = table.clone(excludeBase)
	if characters then
		for _, character in characters do
			table.insert(list, character)
		end
	end
	rayParams.FilterDescendantsInstances = list
end

local function groundY(x: number, z: number, fromY: number, depth: number): number?
	local result = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -depth, 0), rayParams)
	return if result then result.Position.Y else nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function flatLook(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
end

-- Turns toward `point` at most TURN_RATE per second (time since the last turn step, capped at two AI ticks).
local function face(rec: Monster, point: Vector3)
	local pos = rec.Root.Position
	if flatDistance(pos, point) <= 0.05 then
		return
	end
	local now = os.clock()
	local dt = math.clamp(now - rec.LastFaceAt, 0, Balance.Monster.ThinkInterval * 2)
	rec.LastFaceAt = now
	local current = flatLook(rec.Root)
	local want = Vector3.new(point.X - pos.X, 0, point.Z - pos.Z).Unit
	local angle = math.acos(math.clamp(current:Dot(want), -1, 1))
	local maxTurn = TURN_RATE * dt
	local direction = want
	if angle > maxTurn then
		local sign = if current:Cross(want).Y >= 0 then 1 else -1
		direction = CFrame.fromAxisAngle(Vector3.yAxis, sign * maxTurn):VectorToWorldSpace(current)
	end
	rec.Model:PivotTo(CFrame.lookAt(pos, pos + direction))
end

local function facing(rec: Monster, point: Vector3): boolean
	local pos = rec.Root.Position
	local toPoint = Vector3.new(point.X - pos.X, 0, point.Z - pos.Z)
	return toPoint.Magnitude < 0.05 or flatLook(rec.Root):Dot(toPoint.Unit) >= WINDUP_FACING_DOT
end

local function stopMove(rec: Monster)
	rec.MoveTo = nil
	moving[rec] = nil
end

local function setMove(rec: Monster, point: Vector3, stopDistance: number, speed: number)
	if speed <= 0 then
		-- Stationary monsters (MoveSpeed 0, e.g. training_dummy) only turn toward where they would go.
		stopMove(rec)
		face(rec, point)
		return
	end
	rec.MoveTo = point
	rec.StopDistance = stopDistance
	rec.Speed = speed
	moving[rec] = true
end

-- Alive players with a root part, gathered once per AI tick.
local function gatherTargets(): ({ Target }, { [Player]: BasePart }, { Instance })
	local list: { Target } = {}
	local map: { [Player]: BasePart } = {}
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(characters, character)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
				table.insert(list, { Player = player, Root = root })
				map[player] = root
			end
		end
	end
	return list, map, characters
end

local function nearest(targets: { Target }, position: Vector3, maxDistance: number): (Player?, number)
	local best: Player? = nil
	local bestDistance = math.huge
	for _, target in targets do
		local distance = (target.Root.Position - position).Magnitude
		if distance < bestDistance then
			best, bestDistance = target.Player, distance
		end
	end
	if bestDistance > maxDistance then
		return nil, bestDistance
	end
	return best, bestDistance
end

local function xpFor(def: any, level: number): number
	local lo, hi = def.Level[1], def.Level[2] or def.Level[1]
	local xpLo = def.XP[1] or 0
	local xpHi = def.XP[2] or xpLo
	if hi <= lo then
		return xpLo
	end
	local t = math.clamp((level - lo) / (hi - lo), 0, 1)
	return math.floor(xpLo + (xpHi - xpLo) * t + 0.5)
end

local function setHealth(rec: Monster, health: number)
	rec.Health = health
	rec.Model:SetAttribute("Health", health)
end

-- Sets a status attribute to the server time at which it ends (read by the client for icons and tints).
local function setUntilAttribute(rec: Monster, name: string, seconds: number)
	rec.Model:SetAttribute(name, workspace:GetServerTimeNow() + seconds)
end

-- Stagger, parry and skill stuns. A shorter stun never cuts a longer one short.
local function stunMonster(rec: Monster, duration: number)
	local now = os.clock()
	if rec.State == "Stunned" and rec.StateUntil >= now + duration then
		return
	end
	rec.Token += 1 -- cancels a wind-up in progress
	rec.State = "Stunned"
	rec.StateUntil = now + duration
	stopMove(rec)
	setUntilAttribute(rec, "StunUntil", duration)
end

local function clearStatuses(rec: Monster)
	rec.BurnDamage = 0
	rec.BurnNext = 0
	rec.BurnUntil = 0
	rec.BurnSource = nil
	rec.SlowAmount = 0
	rec.SlowUntil = 0
	rec.MarkBonus = 0
	rec.MarkUntil = 0
	rec.TauntTarget = nil
	rec.TauntUntil = 0
	for _, name in STATUS_ATTRIBUTES do
		rec.Model:SetAttribute(name, nil)
	end
end

-- Model ------------------------------------------------------------------------

-- 3D models (slice 5a): ServerStorage.Assets.Monsters[<id>] and [<id>_veteran]. Pivot = bottom centre, -Z = face,
-- sized to Look.Size at scale 1. Never modified here: clone only.
local function findAsset(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Monsters")
	local asset = folder and folder:FindFirstChild(name)
	return if asset and asset:IsA("Model") then asset else nil
end

-- Placeholder eyes follow the root's size (they only exist when no asset is used).
local function placeEyes(model: Model, root: BasePart)
	local size = root.Size
	for _, eye in model:GetChildren() do
		local side = eye:GetAttribute("Side")
		if eye:IsA("BasePart") and eye.Name == "Eye" and typeof(side) == "number" then
			eye.Size = Vector3.one * math.max(0.3, size.X * 0.15)
			eye.CFrame = root.CFrame * CFrame.new(side * size.X * 0.2, size.Y * 0.15, -size.Z * 0.5 + 0.05)
		end
	end
end

local function buildModel(id: string, def: any): (Model, BasePart)
	local look = def.Look
	local size: Vector3 = look.Size
	local hasAsset = findAsset(id) ~= nil

	local model = Instance.new("Model")
	model.Name = id
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Shape = if look.Shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
	root.Size = size
	root.Color = look.Color
	-- With a 3D model the root is only the invisible hitbox; all combat code keeps using it.
	root.Transparency = if hasAsset then 1 else (look.Transparency or 0)
	root.Material = Enum.Material.SmoothPlastic
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = true -- melee hitboxes find monsters through this part
	root.Parent = model

	if not hasAsset then
		-- Two dark eyes so the facing direction reads at a glance (placeholder only).
		-- Anchored, no welds: the whole model is moved with Model:PivotTo, which also works while pooled.
		for _, side in { -1, 1 } do
			local eye = Instance.new("Part")
			eye.Name = "Eye"
			eye.Shape = Enum.PartType.Ball
			eye.Color = Color3.new(0.08, 0.08, 0.08)
			eye.Material = Enum.Material.SmoothPlastic
			eye.Anchored = true
			eye.CanCollide = false
			eye.CanTouch = false
			eye.CanQuery = false
			eye:SetAttribute("Side", side)
			eye.Parent = model
		end
		placeEyes(model, root)
	end

	model.PrimaryPart = root
	CollectionService:AddTag(model, "Monster")
	model:SetAttribute("MonsterId", id)
	return model, root
end

local function pickHome(spawn: SpawnPoint, halfHeight: number): Vector3
	local angle = rng:NextNumber(0, 2 * math.pi)
	local radius = spawn.Radius * math.sqrt(rng:NextNumber())
	local x = spawn.Center.X + math.cos(angle) * radius
	local z = spawn.Center.Z + math.sin(angle) * radius
	local fromY = spawn.Center.Y + SPAWN_RAY_HEIGHT
	local y = groundY(x, z, fromY, SPAWN_RAY_HEIGHT * 2) or spawn.Center.Y
	return Vector3.new(x, y + halfHeight, z)
end

-- Size by level (slice 5a): 1 at the lowest level, 1 + MaxBonus at the highest.
local function levelScale(def: any, level: number): number
	local lo, hi = def.Level[1], def.Level[2] or def.Level[1]
	if hi <= lo then
		return 1
	end
	local t = math.clamp((level - lo) / (hi - lo), 0, 1)
	return 1 + Balance.MonsterScale.MaxBonus * t
end

-- Sets the hitbox to Look.Size * scale and everything derived from it (ground height, reach, radius queries).
local function applyScale(rec: Monster, scale: number)
	local def = rec.Def
	local size: Vector3 = def.Look.Size * scale
	local root = rec.Root
	root.Size = size -- resized around its centre; the visual is re-pivoted below
	rec.HalfHeight = size.Y / 2
	rec.HalfLength = size.Z / 2
	rec.BodyRadius = math.max(size.X, size.Z) / 2
	rec.Reach = if def.Attack then def.Attack.Range + size.Z / 2 else 0
	rec.Model:SetAttribute("Scale", scale)

	local visual = rec.Model:FindFirstChild("Visual")
	if visual and visual:IsA("Model") then
		visual:ScaleTo(scale) -- absolute, around the asset pivot (bottom centre)
		visual:PivotTo(root.CFrame * CFrame.new(0, -size.Y / 2, 0))
	else
		placeEyes(rec.Model, root)
	end
end

-- Uses the "<id>_veteran" model at the top level when it exists, else "<id>". Swaps only on a change.
-- Purely visual: stats come from the level as for any monster.
local function applyVisual(rec: Monster)
	local def = rec.Def
	local lo, hi = def.Level[1], def.Level[2] or def.Level[1]
	local veteranName = rec.Id .. "_veteran"
	local veteran = Balance.MonsterScale.VeteranAtTopLevel == true
		and hi > lo
		and rec.Level == hi
		and findAsset(veteranName) ~= nil
	local wanted = if veteran then veteranName else rec.Id
	rec.Model:SetAttribute("Veteran", veteran)

	local current = rec.Model:FindFirstChild("Visual")
	if current and current:GetAttribute("AssetName") == wanted then
		return
	end
	local asset = findAsset(wanted)
	if not asset then
		return -- no model (training_dummy): keep the placeholder
	end
	if current then
		current:Destroy()
	end
	local visual = asset:Clone()
	visual.Name = "Visual"
	visual:SetAttribute("AssetName", wanted)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true -- moved with the monster model by Model:PivotTo, like the old eyes
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false -- hits go to the HumanoidRootPart hitbox only
		end
	end
	visual.Parent = rec.Model -- placed by applyScale
end

-- Puts a monster (new or pooled) into the world at full health with a fresh level.
local function activate(rec: Monster)
	if rec.Removed then
		return
	end
	local def = rec.Def
	local level = rng:NextInteger(def.Level[1], def.Level[2] or def.Level[1])
	local maxHealth = math.max(1, math.floor(Formulas.MonsterMaxHealth(level, def.HealthMultiplier) + 0.5))
	local now = os.clock()

	rec.Level = level
	rec.MaxHealth = maxHealth
	rec.Health = maxHealth
	rec.Defense = Formulas.MonsterDefense(level)
	-- Size and model before the home point: pickHome uses the new HalfHeight.
	local okVisual, errVisual = pcall(applyVisual, rec)
	if not okVisual then
		warn("[MonsterService] visual failed for " .. rec.Id .. ": " .. tostring(errVisual))
	end
	if not rec.Model:FindFirstChild("Visual") then
		rec.Root.Transparency = def.Look.Transparency or 0 -- never leave an invisible hitbox without a body
	end
	applyScale(rec, levelScale(def, level))
	rec.Home = pickHome(rec.Spawn, rec.HalfHeight)
	rec.State = "Idle"
	rec.StateUntil = 0
	rec.Target = nil
	rec.NextAttackAt = 0
	rec.Token += 1
	rec.Awake = false
	rec.NextWakeCheck = 0
	rec.NextWander = now + rng:NextNumber(0, WANDER_PAUSE_MAX)
	rec.FleeUntil = 0
	table.clear(rec.Contributors)
	stopMove(rec)
	clearStatuses(rec)

	rec.Model:PivotTo(CFrame.new(rec.Home) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0))
	local model = rec.Model
	model:SetAttribute("Level", level)
	model:SetAttribute("MaxHealth", maxHealth)
	model:SetAttribute("Health", maxHealth)
	rec.Alive = true
	model.Parent = monstersFolder
end

local function createMonster(spawn: SpawnPoint, pack: Pack?)
	local def = Monsters[spawn.MonsterId]
	local model, root = buildModel(spawn.MonsterId, def)
	local size: Vector3 = def.Look.Size
	local rec: Monster = {
		Model = model,
		Root = root,
		Id = spawn.MonsterId,
		Def = def,
		Spawn = spawn,
		HalfHeight = size.Y / 2,
		HalfLength = size.Z / 2,
		Reach = if def.Attack then def.Attack.Range + size.Z / 2 else 0, -- meadow_rabbit has no Attack
		Home = spawn.Center,
		Level = 1,
		Health = 1,
		MaxHealth = 1,
		Defense = 0,
		Alive = false,
		Removed = false,
		Awake = false,
		NextWakeCheck = 0,
		State = "Idle",
		StateUntil = 0,
		Target = nil,
		NextAttackAt = 0,
		Token = 0,
		MoveTo = nil,
		StopDistance = ARRIVE_DISTANCE,
		Speed = 0,
		NextWander = 0,
		Contributors = {},
		BodyRadius = math.max(size.X, size.Z) / 2,
		BurnDamage = 0,
		BurnTick = Balance.Status.BurnTick,
		BurnNext = 0,
		BurnUntil = 0,
		BurnSource = nil,
		SlowAmount = 0,
		SlowUntil = 0,
		MarkBonus = 0,
		MarkUntil = 0,
		TauntTarget = nil,
		TauntUntil = 0,
		LastFaceAt = 0,
		FleeUntil = 0,
		Pack = pack,
	}
	if pack then
		table.insert(pack.Members, rec)
	end
	byModel[model] = rec
	table.insert(records, rec)
	model.Destroying:Connect(function()
		rec.Removed = true
		rec.Alive = false
		moving[rec] = nil
		byModel[model] = nil
	end)
	activate(rec)
end

-- Combat -----------------------------------------------------------------------

-- A pack member found or was hit by `player`: idle packmates (and returning ones still inside the leash) join in.
local function alertPack(rec: Monster, player: Player)
	local pack = rec.Pack
	if not pack then
		return
	end
	for _, mate in pack.Members do
		if mate ~= rec and mate.Alive then
			local canJoin = mate.State == "Idle"
				or (mate.State == "Return" and flatDistance(mate.Root.Position, mate.Home) < Balance.Monster.Leash)
			if canJoin then
				mate.Target = player
				mate.State = "Chase"
				mate.Awake = true
				stopMove(mate)
			end
		end
	end
end

local function notifyMessage(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

-- Skinnable monsters leave a carcass that the players who fought it can skin once each (GDD 6.4).
local function createCarcass(rec: Monster, cframe: CFrame, contributors: { [Player]: boolean })
	local def = rec.Def
	local skin = def.Skinnable
	local config = Balance.Skinning
	if not (InventorySvc and ProfessionSvc) then
		warn("[MonsterService] skinning needs InventoryService and ProfessionService")
		return
	end

	local size: Vector3 = rec.Root.Size -- Look.Size times the level scale
	local part = Instance.new("Part")
	part.Name = rec.Id .. "_carcass"
	part.Size = Vector3.new(size.X, math.max(0.4, size.Y * 0.35), size.Z)
	part.Color = (def.Look.Color :: Color3):Lerp(Color3.new(0, 0, 0), CARCASS_DARKEN)
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	local position = cframe.Position
	local feetY = position.Y - rec.HalfHeight
	part.CFrame = CFrame.new(position.X, feetY + part.Size.Y / 2, position.Z) * cframe.Rotation
	part:SetAttribute("MonsterId", rec.Id)

	-- With a 3D model: a darkened clone of it lying on its side; the block stays as the invisible prompt holder.
	local visual = rec.Model:FindFirstChild("Visual")
	if visual and visual:IsA("Model") then
		local ok, err = pcall(function()
			local corpse = visual:Clone()
			local _, body = visual:GetBoundingBox() -- the mesh's own box (pivot-aligned), often slimmer than the hitbox
			-- Rolled 90 degrees around its look axis: the body (height body.Y) now lies along local -X from the
			-- pivot, so shift the pivot +X by half the height to keep it centred, and lift it by half the width.
			corpse:PivotTo(
				CFrame.new(position.X, feetY + body.X / 2, position.Z)
					* cframe.Rotation
					* CFrame.new(body.Y / 2, 0, 0)
					* CFrame.Angles(0, 0, math.rad(90))
			)
			for _, child in corpse:GetDescendants() do
				if child:IsA("BasePart") then
					child.Color = child.Color:Lerp(Color3.new(0, 0, 0), CARCASS_DARKEN)
				elseif child:IsA("SurfaceAppearance") then
					-- Tints the ColorMap where supported; harmless to skip.
					local appearance: any = child
					pcall(function()
						appearance.Color = Color3.new(1, 1, 1):Lerp(Color3.new(0, 0, 0), CARCASS_DARKEN)
					end)
				end
			end
			corpse.Parent = part
		end)
		if ok then
			part.Transparency = 1
		else
			warn("[MonsterService] carcass model failed, using the block: " .. tostring(err))
		end
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Skin"
	prompt.ObjectText = def.Name or rec.Id
	prompt.HoldDuration = config.HoldDuration
	prompt.MaxActivationDistance = config.Distance
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Interaction", "Skin")
	prompt.Parent = part
	part.Parent = carcassFolder

	local skinned: { [Player]: boolean } = {}
	local remaining = 0
	for _ in contributors do
		remaining += 1
	end
	local function close()
		if part.Parent then
			part:Destroy()
		end
	end

	prompt.Triggered:Connect(function(player: Player)
		if not part.Parent then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and humanoid.Health > 0 and root and root:IsA("BasePart")) then
			return
		end
		if (root.Position - part.Position).Magnitude > config.Distance + SKIN_DISTANCE_GRACE then
			return
		end
		if not contributors[player] then
			notifyMessage(player, "Only hunters who fought this beast can skin it.")
			return
		end
		if skinned[player] then
			notifyMessage(player, "You already skinned this.")
			return
		end
		local okLevel, level = pcall(ProfessionSvc.GetLevel, ProfessionSvc, player, "Hunter")
		if not okLevel or typeof(level) ~= "number" then
			warn("[MonsterService] Hunter level failed: " .. tostring(level))
			return
		end
		local needed = skin.Level or 1
		if level < needed then
			notifyMessage(player, ("Requires Hunter level %d."):format(needed))
			return
		end
		local count = (skin.Count or 1) + math.floor(level / config.BonusEvery)
		skinned[player] = true -- reserved before the inventory call, so a double trigger cannot skin twice
		local okAdd, added = pcall(InventorySvc.AddStack, InventorySvc, player, skin.Item, count)
		if not okAdd then
			skinned[player] = nil
			warn("[MonsterService] AddStack failed: " .. tostring(added))
			return
		end
		if not added then
			skinned[player] = nil
			notifyMessage(player, "Your inventory is full.")
			return
		end
		local okXP, errXP = pcall(ProfessionSvc.AddXP, ProfessionSvc, player, "Hunter", skin.XP or 0)
		if not okXP then
			warn("[MonsterService] Hunter XP failed: " .. tostring(errXP))
		end
		GameEvents.Fire(player, "Skin", rec.Id)
		Net.fire("Notify", player, "Loot", { Gold = 0, Items = { { Id = skin.Item, Count = count } } })
		remaining -= 1
		if remaining <= 0 then
			close() -- everyone who could skin it has
		end
	end)
	task.delay(config.CarcassTime, close)
end

local function rewardPlayer(player: Player, xp: number, monsterId: string, level: number)
	if player.Parent == nil then
		return
	end
	local ok, err = pcall(CharacterSvc.AddXP, CharacterSvc, player, xp)
	if not ok then
		warn("[MonsterService] AddXP failed: " .. tostring(err))
	end
	ok, err = pcall(LootSvc.Roll, LootSvc, player, monsterId, level)
	if not ok then
		warn("[MonsterService] Loot roll failed: " .. tostring(err))
	end
end

local function die(rec: Monster)
	rec.Alive = false
	rec.State = "Dead"
	rec.Token += 1
	rec.Target = nil
	stopMove(rec)
	clearStatuses(rec)

	local cframe = rec.Root.CFrame
	local position = cframe.Position
	Net.fireNear("Effect", position, EFFECT_RADIUS, "MonsterDied", { Position = position })

	local xp = xpFor(rec.Def, rec.Level)
	local fighters: { [Player]: boolean } = {}
	for player in rec.Contributors do
		if player.Parent ~= nil then
			fighters[player] = true
			task.spawn(rewardPlayer, player, xp, rec.Id, rec.Level)
			GameEvents.Fire(player, "Kill", rec.Id)
		end
	end
	table.clear(rec.Contributors)
	if rec.Def.Skinnable and next(fighters) ~= nil then
		local ok, err = pcall(createCarcass, rec, cframe, fighters)
		if not ok then
			warn("[MonsterService] carcass failed: " .. tostring(err))
		end
	end

	rec.Model.Parent = nil -- pooled; the same model comes back on respawn
	task.delay(rec.Spawn.RespawnTime, activate, rec)
end

local function strike(rec: Monster, token: number, center: Vector3, radius: number)
	if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
		return
	end
	local attack = rec.Def.Attack
	rec.State = "Chase"
	rec.NextAttackAt = os.clock() + attack.Cooldown

	local source = rec.Root.Position
	local parried = false
	-- opts.Source lets CombatService answer a Counter Strike against this monster.
	local damageOpts = { Source = rec.Model }
	for _, player in Players:GetPlayers() do
		if not rec.Alive then
			break -- a counter killed it mid-strike
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local pos = root.Position
			if flatDistance(pos, center) <= radius + PLAYER_RADIUS and math.abs(pos.Y - center.Y) <= VERTICAL_REACH then
				local ok, result =
					pcall(CombatSvc.DamagePlayer, CombatSvc, player, attack.Damage, source, damageOpts)
				if not ok then
					warn("[MonsterService] DamagePlayer failed: " .. tostring(result))
				elseif result == "Parried" then
					parried = true
				end
			end
		end
	end
	if parried and rec.Alive then
		stunMonster(rec, PARRY_STUN)
	end
end

-- Charge hits: each player once whose root lies in the strip the body swept this frame
-- (along the line from fromT to Traveled, padded by the half body length; across, Width / 2).
local function chargeHits(rec: Monster, run: ChargeRun, fromT: number, bodyPosition: Vector3)
	local pad = rec.HalfLength + PLAYER_RADIUS
	local direction = run.Direction
	for _, player in Players:GetPlayers() do
		if not rec.Alive or rec.Token ~= run.Token or rec.State ~= "Charge" then
			return -- a parry stunned it or a counter killed it
		end
		if not run.Hit[player] then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local offset = root.Position - run.Start
				local flat = Vector3.new(offset.X, 0, offset.Z)
				local t = flat:Dot(direction)
				if t >= fromT - pad and t <= run.Traveled + pad then
					local lateral = (flat - direction * t).Magnitude
					if
						lateral <= run.HalfWidth + PLAYER_RADIUS
						and math.abs(root.Position.Y - bodyPosition.Y) <= VERTICAL_REACH
					then
						run.Hit[player] = true
						local ok, result = pcall(
							CombatSvc.DamagePlayer,
							CombatSvc,
							player,
							run.Damage,
							bodyPosition,
							run.DamageOpts
						)
						if not ok then
							warn("[MonsterService] DamagePlayer failed: " .. tostring(result))
						elseif result == "Parried" and rec.Alive then
							stunMonster(rec, PARRY_STUN) -- also ends the charge
						end
					end
				end
			end
		end
	end
end

-- One frame of a charge. Returns false when the charge is over (distance done, wall, ledge, cancelled).
local function chargeStep(rec: Monster, run: ChargeRun, dt: number): boolean
	if not rec.Alive or rec.Token ~= run.Token or rec.State ~= "Charge" then
		return false
	end
	local now = os.clock()
	local speed = if now < rec.SlowUntil then run.Speed * (1 - rec.SlowAmount) else run.Speed
	local step = math.min(speed * dt, run.Distance - run.Traveled)
	if step <= 1e-3 then
		return false
	end
	local direction = run.Direction
	local pos = rec.Root.Position
	local feet = pos.Y - rec.HalfHeight
	-- Walls: a ray at step height (lower bumps are climbed like normal movement), a half body length ahead.
	local wall = workspace:Raycast(
		Vector3.new(pos.X, feet + STEP_HEIGHT, pos.Z),
		direction * (step + rec.HalfLength),
		rayParams
	)
	if wall then
		step = math.max(0, wall.Distance - rec.HalfLength)
	end
	local x, z = pos.X + direction.X * step, pos.Z + direction.Z * step
	local ground = groundY(x, z, feet + STEP_HEIGHT, STEP_HEIGHT + FALL_DEPTH)
	if not ground then
		return false -- a ledge: stop at the edge
	end
	local newPos = Vector3.new(x, ground + rec.HalfHeight, z)
	rec.Model:PivotTo(CFrame.lookAt(newPos, newPos + direction))
	local fromT = run.Traveled
	run.Traveled += step
	chargeHits(rec, run, fromT, newPos)
	if wall or not rec.Alive or rec.Token ~= run.Token or rec.State ~= "Charge" then
		return false
	end
	return run.Traveled < run.Distance - 1e-3
end

local function startCharge(rec: Monster, token: number, direction: Vector3)
	if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
		return
	end
	local attack = rec.Def.Attack
	rec.State = "Charge"
	rec.NextAttackAt = os.clock() + attack.Cooldown
	local run: ChargeRun = {
		Token = token,
		Start = rec.Root.Position,
		Direction = direction,
		Distance = attack.Distance or attack.Range,
		Speed = attack.ChargeSpeed or (rec.Def.MoveSpeed or 0) * 2,
		HalfWidth = (attack.Width or rec.BodyRadius * 2) / 2,
		Damage = attack.Damage,
		Traveled = 0,
		Hit = {},
		DamageOpts = { Source = rec.Model }, -- lets CombatService answer a Counter Strike
	}
	local busy = false -- DamagePlayer could yield; frames must not overlap
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function(dt: number)
		if busy then
			return
		end
		busy = true
		local ok, going = pcall(chargeStep, rec, run, dt)
		busy = false
		if not ok then
			warn("[MonsterService] charge error on " .. rec.Id .. ": " .. tostring(going))
		end
		if not ok or not going then
			if connection then
				connection:Disconnect()
				connection = nil
			end
			if rec.Alive and rec.Token == token and rec.State == "Charge" then
				rec.State = "Chase"
			end
		end
	end)
end

-- Charge wind-up: lock the line toward the target and show it on the ground (Effect "TelegraphLine").
local function beginChargeWindUp(rec: Monster, targetPosition: Vector3)
	stopMove(rec)
	local attack = rec.Def.Attack
	local pos = rec.Root.Position
	local toTarget = Vector3.new(targetPosition.X - pos.X, 0, targetPosition.Z - pos.Z)
	local direction = if toTarget.Magnitude > 0.05 then toTarget.Unit else flatLook(rec.Root)
	rec.Model:PivotTo(CFrame.lookAt(pos, pos + direction)) -- already within ~45 degrees (facing())
	rec.LastFaceAt = os.clock()
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	local distance = attack.Distance or attack.Range
	Net.fireNear("Effect", pos, EFFECT_RADIUS, "TelegraphLine", {
		Position = pos - Vector3.new(0, rec.HalfHeight, 0), -- start of the line, on the ground under the monster
		Direction = direction,
		Length = distance + rec.HalfLength, -- the body's front reaches this far
		Width = attack.Width or rec.BodyRadius * 2,
		Duration = attack.WindUp,
	})
	task.delay(attack.WindUp, startCharge, rec, token, direction)
end

-- Projectile attack: a Web shot at the target's position when the wind-up ends. Monsters fly through, the
-- first player hit takes the damage (and Attack.Slow) through DamagePlayer, so it can be blocked or dodged.
local function fireShot(rec: Monster, token: number, target: Player?)
	if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
		return
	end
	local attack = rec.Def.Attack
	rec.State = "Chase"
	rec.NextAttackAt = os.clock() + attack.Cooldown

	local look = flatLook(rec.Root)
	local origin = rec.Root.Position + look * rec.HalfLength
	local aim = origin + look * rec.Reach
	local character = if target then target.Character else nil
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		aim = root.Position
	end
	local model = rec.Model
	Projectiles.Fire({
		Owner = nil,
		Origin = origin,
		Direction = aim - origin,
		Speed = attack.Speed or DEFAULT_MONSTER_PROJECTILE_SPEED,
		Range = rec.Reach + PROJECTILE_RANGE_GRACE,
		Radius = WEB_RADIUS,
		Kind = "Web",
		TargetPlayers = true,
		Exclude = { runtimeFolder },
		OnHitPlayer = function(player: Player, _position: Vector3)
			local ok, result = pcall(CombatSvc.DamagePlayer, CombatSvc, player, attack.Damage, origin, {
				Source = model,
				Slow = attack.Slow,
			})
			if not ok then
				warn("[MonsterService] DamagePlayer failed: " .. tostring(result))
			elseif result == "Parried" and rec.Alive then
				stunMonster(rec, PARRY_STUN)
			end
		end,
	})
end

local function beginShotWindUp(rec: Monster, targetPosition: Vector3)
	stopMove(rec)
	face(rec, targetPosition)
	rec.State = "WindUp"
	rec.Token += 1
	task.delay(rec.Def.Attack.WindUp, fireShot, rec, rec.Token, rec.Target)
end

local function beginWindUp(rec: Monster, targetPosition: Vector3)
	local kind = rec.Def.Attack.Kind
	if kind == "Charge" then
		beginChargeWindUp(rec, targetPosition)
		return
	elseif kind == "Projectile" then
		beginShotWindUp(rec, targetPosition)
		return
	end
	-- Melee (no Kind): a disc in front of the monster.
	stopMove(rec)
	face(rec, targetPosition)
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	local attack = rec.Def.Attack
	local look = flatLook(rec.Root)
	local center = rec.Root.Position + look * (rec.Reach * 0.5)
	local radius = rec.Reach * 0.5 + STRIKE_GRACE
	Net.fireNear("Effect", center, EFFECT_RADIUS, "Telegraph", {
		Position = center - Vector3.new(0, rec.HalfHeight, 0), -- on the ground
		Radius = radius,
		Duration = attack.WindUp,
	})
	task.delay(attack.WindUp, strike, rec, token, center, radius)
end

local function beginReturn(rec: Monster)
	rec.Target = nil
	rec.TauntTarget = nil -- the leash beats a taunt; it must not pull the monster out again on the way home
	rec.TauntUntil = 0
	rec.State = "Return"
	setMove(rec, rec.Home, ARRIVE_DISTANCE, rec.Def.MoveSpeed)
end

-- Back home: full health, contributors forgotten.
local function resetAtHome(rec: Monster)
	stopMove(rec)
	rec.State = "Idle"
	rec.Target = nil
	table.clear(rec.Contributors)
	if rec.Health < rec.MaxHealth then
		setHealth(rec, rec.MaxHealth)
	end
end

local function sleep(rec: Monster)
	if flatDistance(rec.Root.Position, rec.Home) > ARRIVE_DISTANCE then
		rec.Model:PivotTo(CFrame.new(rec.Home) * rec.Root.CFrame.Rotation)
	end
	resetAtHome(rec)
	rec.Awake = false
	rec.NextWakeCheck = os.clock() + SLEEP_CHECK_INTERVAL
end

-- AI ---------------------------------------------------------------------------

-- Idle stroll inside the spawn area (a pack strolls around its own center).
local function wander(rec: Monster, now: number)
	local def = rec.Def
	if not rec.MoveTo and now >= rec.NextWander and (def.MoveSpeed or 0) > 0 then
		local angle = rng:NextNumber(0, 2 * math.pi)
		local radius = rec.Spawn.Radius * math.sqrt(rng:NextNumber())
		local point = rec.Spawn.Center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		setMove(rec, point, ARRIVE_DISTANCE, def.MoveSpeed * WANDER_SPEED_SCALE)
		rec.NextWander = now + rng:NextNumber(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)
	end
end

-- A flat point FLEE_STEP away from `threat`, kept inside the leash. Cornered against the leash edge,
-- it tries running sideways instead.
local function fleePoint(rec: Monster, threat: Vector3): Vector3
	local pos = rec.Root.Position
	local away = Vector3.new(pos.X - threat.X, 0, pos.Z - threat.Z)
	if away.Magnitude < 0.05 then
		local angle = rng:NextNumber(0, 2 * math.pi)
		away = Vector3.new(math.cos(angle), 0, math.sin(angle))
	end
	away = away.Unit
	local limit = Balance.Monster.Leash * FLEE_LEASH_SCALE
	local best = pos
	local bestGain = -math.huge
	local side = if rng:NextNumber() < 0.5 then 1 else -1
	for _, turn in { 0, side * 60, -side * 60, side * 110, -side * 110 } do
		local dir = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(turn)):VectorToWorldSpace(away)
		local point = pos + dir * FLEE_STEP
		local fromHome = Vector3.new(point.X - rec.Home.X, 0, point.Z - rec.Home.Z)
		if fromHome.Magnitude > limit then
			point = Vector3.new(rec.Home.X, point.Y, rec.Home.Z) + fromHome.Unit * limit
		end
		-- Prefer the point that ends farthest from the threat.
		local gain = flatDistance(point, threat)
		if flatDistance(point, pos) >= FLEE_STEP * 0.5 and gain > bestGain then
			best, bestGain = point, gain
		end
		if turn == 0 and flatDistance(point, pos) >= FLEE_STEP * 0.75 then
			break -- straight away is open
		end
	end
	return best
end

-- Behavior "Flee" (meadow_rabbit): runs from the nearest player inside FleeRange, and for FLEE_HIT_TIME from
-- whoever hit it. Never attacks; otherwise it wanders like an idle monster.
local function thinkFlee(rec: Monster, now: number, targets: { Target }, rootOf: { [Player]: BasePart })
	local def = rec.Def
	local pos = rec.Root.Position
	local threat: Vector3? = nil
	local player = nearest(targets, pos, def.FleeRange or 0)
	local nearRoot = if player then rootOf[player] else nil
	local attacker = rec.Target
	local attackerRoot = if attacker and now < rec.FleeUntil then rootOf[attacker] else nil
	if nearRoot then
		threat = nearRoot.Position
	elseif attackerRoot then
		threat = attackerRoot.Position
	end
	if not threat then
		if rec.State ~= "Idle" then
			rec.State = "Idle"
			rec.Target = nil
		end
		wander(rec, now)
		return
	end
	rec.State = "Flee"
	-- Pick a new point when the old one is reached or the threat got closer than the point is far.
	local moveTo = rec.MoveTo
	if not moveTo or flatDistance(moveTo, threat) < flatDistance(pos, threat) + 1 then
		local point = fleePoint(rec, threat)
		if flatDistance(point, pos) > ARRIVE_DISTANCE then
			setMove(rec, point, ARRIVE_DISTANCE, def.MoveSpeed or 0)
		end
	end
end

local function think(rec: Monster, now: number, targets: { Target }, rootOf: { [Player]: BasePart })
	local def = rec.Def
	local pos = rec.Root.Position

	if rec.State == "Stunned" then
		if now < rec.StateUntil then
			return
		end
		rec.State = if rec.Target then "Chase" else "Idle"
	end
	if rec.State == "WindUp" or rec.State == "Charge" then
		return -- the attack is already scheduled or running
	end

	local _, nearestDistance = nearest(targets, pos, math.huge)
	if nearestDistance > Balance.Monster.SleepDistance and (rec.State == "Idle" or rec.State == "Return") then
		sleep(rec)
		return
	end

	local aggressive = def.Behavior == "Aggressive" and (def.AggroRange or 0) > 0

	if rec.State == "Return" then
		if flatDistance(pos, rec.Home) <= ARRIVE_DISTANCE * 2 then
			resetAtHome(rec)
		elseif not rec.MoveTo then
			-- The mover stopped short of home (no ground on the way): put it back directly.
			rec.Model:PivotTo(CFrame.new(rec.Home) * rec.Root.CFrame.Rotation)
			resetAtHome(rec)
		end
		return
	end

	if def.Behavior == "Flee" then
		thinkFlee(rec, now, targets, rootOf)
		return
	end

	-- An active taunt overrides target choice (even for Passive monsters) while the taunter is alive and present.
	local tauntTarget: Player? = if rec.TauntTarget and now < rec.TauntUntil then rec.TauntTarget else nil
	if tauntTarget and not rootOf[tauntTarget] then
		tauntTarget = nil
	end

	if rec.State == "Idle" then
		local target = tauntTarget or (if aggressive then nearest(targets, pos, def.AggroRange) else nil)
		if not target then
			wander(rec, now)
			return
		end
		rec.Target = target
		rec.State = "Chase"
		alertPack(rec, target)
	end

	-- Chase
	if tauntTarget then
		rec.Target = tauntTarget
	end
	local target = rec.Target
	local targetRoot = if target then rootOf[target] else nil
	if not targetRoot then
		local newTarget = if aggressive then nearest(targets, pos, def.AggroRange) else nil
		targetRoot = if newTarget then rootOf[newTarget] else nil
		if not newTarget or not targetRoot then
			beginReturn(rec)
			return
		end
		rec.Target = newTarget
	end
	assert(targetRoot, "unreachable")

	if flatDistance(pos, rec.Home) > Balance.Monster.Leash then
		beginReturn(rec)
		return
	end

	local targetPosition = targetRoot.Position
	if (targetPosition - pos).Magnitude > Balance.Monster.SleepDistance then
		-- The target left (matters for monsters that cannot move, which never hit the leash).
		beginReturn(rec)
		return
	end
	local distance = flatDistance(pos, targetPosition)
	if def.Attack and distance <= rec.Reach and math.abs(targetPosition.Y - pos.Y) <= VERTICAL_REACH then
		stopMove(rec)
		face(rec, targetPosition)
		if now >= rec.NextAttackAt and facing(rec, targetPosition) then
			beginWindUp(rec, targetPosition)
		end
	else
		setMove(rec, targetPosition, rec.Reach * CHASE_STOP_SCALE, def.MoveSpeed)
	end
end

-- One Burn tick: goes through ApplyDamage (contributors, aggro, death) and shows an orange number.
-- BurnDamage is stored without the Mark; the Mark active at the moment of the tick multiplies it.
local function burnTick(rec: Monster)
	local position = rec.Root.Position
	local source = rec.BurnSource
	local damage = rec.BurnDamage * MonsterService:GetDamageTakenMultiplier(rec.Model)
	local amount = math.max(1, math.floor(damage + 0.5)) -- the same rounding as ApplyDamage
	Net.fireNear("Effect", position, EFFECT_RADIUS, "Hit", {
		Position = position,
		Amount = amount,
		Crit = false,
		AttackerId = if source then source.UserId else 0,
		Burn = true,
	})
	MonsterService:ApplyDamage(rec.Model, damage, source)
end

-- Runs Burn ticks that are due and expires a Taunt. Called every AI tick for every living monster.
local function tickStatuses(rec: Monster, now: number)
	if rec.BurnUntil > 0 then
		while rec.Alive and rec.BurnUntil > 0 and rec.BurnNext <= now and rec.BurnNext <= rec.BurnUntil + BURN_EPSILON do
			rec.BurnNext += rec.BurnTick
			burnTick(rec)
		end
		if rec.BurnNext > rec.BurnUntil + BURN_EPSILON then
			rec.BurnUntil = 0
			rec.BurnDamage = 0
			rec.BurnSource = nil
		end
	end
	if rec.TauntUntil > 0 and now >= rec.TauntUntil then
		rec.TauntTarget = nil
		rec.TauntUntil = 0
	end
end

local function aiTick()
	local now = os.clock()
	local targets, rootOf, characters = gatherTargets()
	refreshRayFilter(characters)
	for _, rec in records do
		if rec.Alive then
			local statusOk, statusErr = pcall(tickStatuses, rec, now)
			if not statusOk then
				warn("[MonsterService] status error on " .. rec.Id .. ": " .. tostring(statusErr))
			end
		end
		if rec.Alive then
			if not rec.Awake and now >= rec.NextWakeCheck then
				rec.NextWakeCheck = now + SLEEP_CHECK_INTERVAL
				local _, distance = nearest(targets, rec.Root.Position, math.huge)
				if distance <= Balance.Monster.SleepDistance then
					rec.Awake = true
				end
			end
			if rec.Awake then
				local ok, err = pcall(think, rec, now, targets, rootOf)
				if not ok then
					warn("[MonsterService] AI error on " .. rec.Id .. ": " .. tostring(err))
				end
			end
		end
	end
end

-- Kinematic movement for awake, moving monsters only. An active Slow scales the step.
local function moveStep(dt: number)
	local now = os.clock()
	for rec in moving do
		local target = rec.MoveTo
		if not target or not rec.Alive then
			moving[rec] = nil
			continue
		end
		local pos = rec.Root.Position
		local dx, dz = target.X - pos.X, target.Z - pos.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance <= rec.StopDistance then
			rec.MoveTo = nil
			moving[rec] = nil
			continue
		end
		local dir = Vector3.new(dx / distance, 0, dz / distance)
		local speed = if now < rec.SlowUntil then rec.Speed * (1 - rec.SlowAmount) else rec.Speed
		local step = math.min(speed * dt, distance - rec.StopDistance)
		local x, z = pos.X + dir.X * step, pos.Z + dir.Z * step
		local feet = pos.Y - rec.HalfHeight
		local ground = groundY(x, z, feet + STEP_HEIGHT, STEP_HEIGHT + FALL_DEPTH)
		if not ground then
			-- No ground ahead (a cliff or the edge of the map): stay put.
			rec.MoveTo = nil
			moving[rec] = nil
			continue
		end
		local newPos = Vector3.new(x, ground + rec.HalfHeight, z)
		rec.Model:PivotTo(CFrame.lookAt(newPos, newPos + dir))
	end
end

-- Spawns ------------------------------------------------------------------------

local function numberAttribute(part: Instance, name: string, default: number): number
	local value = part:GetAttribute(name)
	if typeof(value) == "number" and value == value then
		return value
	end
	return default
end

-- Count is the number of monsters at the marker. Monsters with Pack = { min, max } are split into packs of
-- that size (a remainder smaller than min joins the last pack); each pack gets its own small spawn area
-- somewhere inside the marker's Radius, and its members aggro together (alertPack).
local function addSpawn(spawn: SpawnPoint)
	local def = Monsters[spawn.MonsterId]
	if not def then
		warn("[MonsterService] unknown MonsterId: " .. tostring(spawn.MonsterId))
		return
	end
	local packSize = def.Pack
	if type(packSize) ~= "table" then
		for _ = 1, spawn.Count do
			createMonster(spawn, nil)
		end
		return
	end
	local lo = math.max(1, math.floor(packSize[1] or 1))
	local hi = math.max(lo, math.floor(packSize[2] or lo))
	local left = spawn.Count
	while left > 0 do
		local size = math.min(left, rng:NextInteger(lo, hi))
		if left - size < lo then
			size = left
		end
		left -= size
		local angle = rng:NextNumber(0, 2 * math.pi)
		local offset = math.max(0, spawn.Radius - PACK_RADIUS) * math.sqrt(rng:NextNumber())
		local packSpawn: SpawnPoint = {
			MonsterId = spawn.MonsterId,
			Center = spawn.Center + Vector3.new(math.cos(angle) * offset, 0, math.sin(angle) * offset),
			Count = size,
			Radius = math.min(PACK_RADIUS, spawn.Radius),
			RespawnTime = spawn.RespawnTime,
		}
		local pack: Pack = { Members = {} }
		for _ = 1, size do
			createMonster(packSpawn, pack)
		end
	end
end

local function setupMarker(instance: Instance)
	if not instance:IsA("BasePart") or seenMarkers[instance] then
		return
	end
	seenMarkers[instance] = true
	table.insert(excludeBase, instance) -- markers never count as ground
	refreshRayFilter(nil)
	local monsterId = instance:GetAttribute("MonsterId")
	if typeof(monsterId) ~= "string" then
		warn("[MonsterService] MonsterSpawn without a MonsterId: " .. instance:GetFullName())
		return
	end
	addSpawn({
		MonsterId = monsterId,
		Center = instance.Position,
		Count = math.clamp(math.floor(numberAttribute(instance, "Count", DEFAULT_COUNT)), 0, MAX_PER_MARKER),
		Radius = math.max(0, numberAttribute(instance, "Radius", DEFAULT_RADIUS)),
		RespawnTime = math.max(1, numberAttribute(instance, "RespawnTime", DEFAULT_RESPAWN)),
	})
end

-- Public API -------------------------------------------------------------------

-- Applies already-computed damage. Returns true if this hit killed the monster.
-- opts.Stagger = stun STAGGER_STUN s (interrupts a wind-up); opts.Stun = stun this many seconds (the longer wins).
function MonsterService:ApplyDamage(model: Model, amount: number, attacker: Player?, opts: { [string]: any }?): boolean
	local rec = byModel[model]
	if not rec or not rec.Alive then
		return false
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return false
	end
	amount = math.max(1, math.floor(amount + 0.5))
	setHealth(rec, math.max(0, rec.Health - amount))

	local player: Player? = nil
	if typeof(attacker) == "Instance" and attacker:IsA("Player") and attacker.Parent ~= nil then
		player = attacker
		rec.Contributors[attacker] = (rec.Contributors[attacker] or 0) + amount
	end

	if rec.Health <= 0 then
		die(rec)
		return true
	end

	rec.Awake = true
	if player and rec.Def.Behavior == "Flee" then
		-- Flee monsters never fight back: they run from the attacker for a while (thinkFlee).
		rec.Target = player
		rec.FleeUntil = os.clock() + FLEE_HIT_TIME
	elseif player then
		-- Passive monsters fight back only now. A returning monster turns around while inside its leash.
		local canTurn = rec.State ~= "Return" or flatDistance(rec.Root.Position, rec.Home) < Balance.Monster.Leash
		if canTurn and (rec.Target == nil or rec.Target.Parent == nil) then
			rec.Target = player
		end
		if canTurn and (rec.State == "Idle" or rec.State == "Return") then
			rec.State = "Chase"
			stopMove(rec)
		end
		if canTurn then
			alertPack(rec, player)
		end
	end
	if opts then
		local stun = 0
		local requested = opts.Stun
		if typeof(requested) == "number" and requested == requested and requested > 0 and requested < math.huge then
			stun = requested
		end
		if opts.Stagger then
			stun = math.max(stun, STAGGER_STUN)
		end
		if stun > 0 then
			stunMonster(rec, stun)
		end
	end
	return false
end

-- A finite number > 0, or nil.
local function positive(value: any): number?
	if typeof(value) == "number" and value == value and value > 0 and value < math.huge then
		return value
	end
	return nil
end

-- Status effects on a living monster (GDD 5.6). Returns true if the status was applied.
--   "Burn" { Damage, Duration?, Tick?, Source: Player? } ticks through ApplyDamage; a new Burn keeps the stronger
--          damage, extends to the later end and does not reset the tick timer. Attribute BurnUntil.
--   "Slow" { Amount, Duration } move speed * (1 - Amount), Amount capped at Balance.Status.MaxSlow; a weaker slow
--          never replaces a stronger active one. Attribute SlowUntil.
--   "Stun" { Duration? } same state as a stagger (default Balance.Status.SkillStunDefault). Attribute StunUntil.
--   "Mark" { Bonus, Duration } extra damage taken (GetDamageTakenMultiplier); a weaker mark never replaces a
--          stronger active one. Attribute MarkUntil.
function MonsterService:ApplyStatus(model: Model, kind: string, params: { [string]: any }?): boolean
	local rec = byModel[model]
	if not rec or not rec.Alive then
		return false
	end
	local p: { [string]: any } = if type(params) == "table" then params else {}
	local now = os.clock()
	local status = Balance.Status

	if kind == "Burn" then
		local damage = positive(p.Damage)
		if not damage then
			return false
		end
		local duration = positive(p.Duration) or status.BurnDuration
		local tick = positive(p.Tick) or status.BurnTick
		local active = rec.BurnUntil > now
		rec.BurnDamage = if active then math.max(rec.BurnDamage, damage) else damage
		rec.BurnTick = tick
		if not active then
			rec.BurnNext = now + tick
		end
		rec.BurnUntil = math.max(rec.BurnUntil, now + duration)
		local source = p.Source
		if typeof(source) == "Instance" and source:IsA("Player") then
			rec.BurnSource = source
		end
		setUntilAttribute(rec, "BurnUntil", rec.BurnUntil - now)
	elseif kind == "Slow" then
		local amount = positive(p.Amount)
		local duration = positive(p.Duration)
		if not amount or not duration then
			return false
		end
		amount = math.min(amount, status.MaxSlow)
		if now < rec.SlowUntil and rec.SlowAmount > amount then
			return false -- the strongest slow wins
		end
		rec.SlowUntil = if now < rec.SlowUntil and rec.SlowAmount == amount
			then math.max(rec.SlowUntil, now + duration)
			else now + duration
		rec.SlowAmount = amount
		setUntilAttribute(rec, "SlowUntil", rec.SlowUntil - now)
	elseif kind == "Stun" then
		stunMonster(rec, positive(p.Duration) or status.SkillStunDefault)
	elseif kind == "Mark" then
		local bonus = positive(p.Bonus)
		local duration = positive(p.Duration)
		if not bonus or not duration then
			return false
		end
		if now < rec.MarkUntil and rec.MarkBonus > bonus then
			return false
		end
		rec.MarkBonus = bonus
		rec.MarkUntil = now + duration
		setUntilAttribute(rec, "MarkUntil", duration)
	else
		warn("[MonsterService] ApplyStatus: unknown kind " .. tostring(kind))
		return false
	end
	return true
end

-- 1 + the Mark bonus while a Mark lasts, else 1. CombatService multiplies its damage by this.
function MonsterService:GetDamageTakenMultiplier(model: Model): number
	local rec = byModel[model]
	if rec and rec.Alive and os.clock() < rec.MarkUntil then
		return 1 + rec.MarkBonus
	end
	return 1
end

-- The monster targets `player` for `duration` seconds and chases even if Passive. The leash still applies:
-- a monster already returning from beyond its leash ignores the taunt, and a leash return ends it.
function MonsterService:Taunt(model: Model, player: Player, duration: number)
	local rec = byModel[model]
	local seconds = positive(duration)
	if not rec or not rec.Alive or not seconds then
		return
	end
	if not (typeof(player) == "Instance" and player:IsA("Player") and player.Parent ~= nil) then
		return
	end
	if rec.State == "Return" and flatDistance(rec.Root.Position, rec.Home) >= Balance.Monster.Leash then
		return
	end
	rec.TauntTarget = player
	rec.TauntUntil = os.clock() + seconds
	rec.Target = player
	rec.Awake = true
	if rec.State == "Idle" or rec.State == "Return" then
		rec.State = "Chase"
		stopMove(rec)
	end
	-- Stunned / WindUp: the current stun or strike finishes first, then the monster chases `player`.
end

-- Monsters within `radius` of the player that target (or are taunted by) them forget them and return home.
function MonsterService:DropAggro(player: Player, radius: number)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not (root and root:IsA("BasePart")) or typeof(radius) ~= "number" then
		return
	end
	local position = root.Position
	for _, rec in records do
		if
			rec.Alive
			and (rec.Target == player or rec.TauntTarget == player)
			and (rec.Root.Position - position).Magnitude <= radius + rec.BodyRadius
		then
			rec.Token += 1 -- cancels a wind-up aimed at them
			beginReturn(rec)
		end
	end
end

-- Living monsters whose body is within `radius` of `position` (center distance <= radius + body half-size).
function MonsterService:GetMonstersInRadius(position: Vector3, radius: number): { Model }
	local list: { Model } = {}
	if typeof(position) ~= "Vector3" or typeof(radius) ~= "number" then
		return list
	end
	for _, rec in records do
		if rec.Alive and (rec.Root.Position - position).Magnitude <= radius + rec.BodyRadius then
			table.insert(list, rec.Model)
		end
	end
	return list
end

-- The Monsters id of a monster model ("forest_slime", ...), or nil if it is not a monster.
function MonsterService:GetMonsterId(model: Model): string?
	local rec = byModel[model]
	return if rec then rec.Id else nil
end

function MonsterService:GetDefense(model: Model): number
	local rec = byModel[model]
	return if rec then rec.Defense else 0
end

-- The monster model that `instance` belongs to, or nil.
function MonsterService:GetMonster(instance: Instance): Model?
	local current: Instance? = instance
	while current do
		if current:IsA("Model") and (byModel :: any)[current] then
			return current :: Model
		end
		current = current.Parent
	end
	return nil
end

-- Lifecycle ----------------------------------------------------------------------

function MonsterService:Init(registry: { [string]: any })
	CombatSvc = registry.CombatService
	CharacterSvc = registry.CharacterService
	LootSvc = registry.LootService
	InventorySvc = registry.InventoryService
	ProfessionSvc = registry.ProfessionService

	local runtime = workspace:FindFirstChild("Runtime")
	if not runtime then
		runtime = Instance.new("Folder")
		runtime.Name = "Runtime"
		runtime.Parent = workspace
	end
	runtimeFolder = runtime :: Folder
	local folder = runtimeFolder:FindFirstChild("Monsters")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Monsters"
		folder.Parent = runtimeFolder
	end
	monstersFolder = folder :: Folder
	local carcasses = runtimeFolder:FindFirstChild("Carcasses")
	if not carcasses then
		carcasses = Instance.new("Folder")
		carcasses.Name = "Carcasses"
		carcasses.Parent = runtimeFolder
	end
	carcassFolder = carcasses :: Folder
	table.insert(excludeBase, runtimeFolder)
	refreshRayFilter(nil)
end

function MonsterService:Start()
	local markers = CollectionService:GetTagged("MonsterSpawn")
	for _, marker in markers do
		setupMarker(marker)
	end
	CollectionService:GetInstanceAddedSignal("MonsterSpawn"):Connect(setupMarker)

	if #markers == 0 and PlaceConfig.DevSpawnsIfEmpty then
		warn("[MonsterService] no MonsterSpawn markers; using dev spawns near the origin")
		for _, spawn in DEV_SPAWNS do
			addSpawn(table.clone(spawn))
		end
	end

	RunService.Heartbeat:Connect(moveStep)

	task.spawn(function()
		while true do
			task.wait(Balance.Monster.ThinkInterval)
			local ok, err = pcall(aiTick)
			if not ok then
				warn("[MonsterService] AI tick error: " .. tostring(err))
			end
		end
	end)
end

return MonsterService
