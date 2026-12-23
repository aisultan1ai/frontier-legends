--!strict
-- Monsters: spawning, server AI, damage, death and respawn (GDD 9, 16.2; CONTRACTS.md "MonsterService").
-- Placeholder bodies are built from Monsters[id].Look: one anchored root part (no Humanoid) moved
-- kinematically on the server and snapped to the ground with raycasts.
-- Only awake monsters cost per-frame work; sleeping ones are checked about once a second.
-- Status effects (GDD 5.6): Burn, Slow, Stun, Mark, plus Taunt and DropAggro for skills. Internal timers use
-- os.clock(); the *Until attributes the client reads hold workspace:GetServerTimeNow() when the effect ends.
-- Slice 4: Attack.Kind "Charge" (TelegraphLine + rush) and "Projectile" (Web shot through Systems/Projectiles),
-- Behavior "Flee", Pack spawning, GameEvents "Kill", and Skinnable carcasses with a "Skin" prompt.
-- Slice 6 (dungeon): the Died signal, :Spawn / :Despawn / :Reset for scripted spawns (pooled, no respawn by default),
-- the Guard front block, Boss immunities, FixedHealth, and Brain modules (Systems/Brains) that replace the generic
-- AI through a per-monster Body handle (see makeBody).
-- Slice 7 (world boss): def.Leash, support credit (AddSupport, CreditAllySupport) passed with the damage in Died,
-- SetMaxHealth keeping the health fraction, Spawn opts.BrainOpts, and the Body helpers LineStrike, ConeStrike,
-- RingWave, DamageArea, DamagePlayer, Heal and Tether.
-- Main quests 7-12: marker LevelMin / LevelMax, def.Asset / def.AssetScale (borrow another monster's model until a
-- model of its own exists), Attack.Kind "Slam" (a disc around the monster) and def.Summon (adds at health thresholds).
-- Zones (Slice 9): def.AssetTint (tints a borrowed model), Attack.Knockback (pushes the player hit), and population
-- scaling: in a Zone server with Balance.Monster.Population.From+ players, MonsterSpawn markers of Count >= 2 (not
-- Boss, Elite or MoveSpeed 0) get extra monsters; when players leave, extras are retired at their next respawn.
-- Studio: workspace attribute DevPopulationPlayers fakes the player count.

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
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local PlaceConfig = require(script.Parent.Parent:WaitForChild("PlaceConfig")) :: any
local Systems = script.Parent.Parent:WaitForChild("Systems")
local GameEvents = require(Systems:WaitForChild("GameEvents"))
local Projectiles = require(Systems:WaitForChild("Projectiles"))

-- Tuning that is not in Balance yet (candidates for Balance.Monster).
local EFFECT_RADIUS = 120 -- studs; effects go to players this close
local BOSS_EFFECT_RADIUS = 220 -- studs; boss intro, defeat and enrage moments reach the whole arena and its edge
local BOSS_DEATH_TIME = 2.5 -- seconds the fallen boss stays on show (Effect "BossDefeated"); loot is instant
local WEAK_WINDUP_SCALE = 1.5 -- the first attack after a Posture Break: slower to read ...
local WEAK_DAMAGE_SCALE = 0.5 -- ... and weaker, so the opening does not end in a hit
local SLEEP_CHECK_INTERVAL = 1 -- seconds between wake checks of a sleeping monster
local MARKERS_PER_FRAME = 6 -- MonsterSpawn markers set up per frame at Start
-- Support credit on normal monsters: a heal counts only within this range of the monster, and a supporter is
-- rewarded only within it at the kill (bosses use their arena or dungeon instead).
local SUPPORT_RANGE = 60
local WANDER_SPEED_SCALE = 0.4 -- share of MoveSpeed while wandering
local WANDER_PAUSE_MIN = 3 -- seconds between wander moves
local WANDER_PAUSE_MAX = 7
local STAGGER_STUN = 0.8 -- seconds stunned by a Stagger hit (Shield Bash)
-- Juice pack: knockback of normal monsters on crits and heavy hits (bosses never move; MoveSpeed 0 never moves).
local KNOCK_CRIT = 2.5 -- studs
local KNOCK_HEAVY = 4 -- studs (a heavy crit adds KNOCK_CRIT / 2)
local KNOCK_TIME = 0.15 -- seconds the push takes
local KNOCK_REFERENCE = 3.8 -- cube root of the hitbox volume that takes the full push (a wolf); bigger ones less
local KNOCK_MIN_SHARE = 0.25
local KNOCK_ELITE = 0.5 -- elites take half
-- Knockback pushed on players (studs/s, applied by their own client; Effect "PlayerHit" Knockback).
local PLAYER_KNOCK_SLAM = 38 -- Attack.Kind "Slam" (Moss Golem)
local PLAYER_KNOCK_RING = 30 -- RingWave
local PLAYER_KNOCK_AREA = 42 -- DamageArea (Wrath, stomps)
local PARRY_STUN = 1.5 -- seconds stunned after the player parries
local CHASE_STOP_SCALE = 0.8 -- stop chasing at this share of the attack reach
local ARRIVE_DISTANCE = 0.75 -- studs; close enough to a move target
local STRIKE_GRACE = 1 -- studs added to the strike disc radius
local PLAYER_RADIUS = 1 -- studs; player body size for the strike check
local VERTICAL_REACH = 6 -- studs of height difference an attack can still reach
local STEP_HEIGHT = 4 -- studs a monster can step up per frame
local FALL_DEPTH = 30 -- studs a ground ray looks down while moving
local SPAWN_RAY_HEIGHT = 100 -- studs above a spawn point the ground ray starts
local SPAWN_NEAR_ABOVE = 8 -- studs above a spawn point the first (cave-safe) ground ray starts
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
local SPAWN_GROUND_ABOVE = 3 -- studs above a scripted spawn point its ground ray starts (dungeons have ceilings)
local UNTARGETABLE_HOLD = 1e6 -- seconds; setUntargetable this long = until cleared, with no timer
local RING_STEP = 0.05 -- seconds between RingWave band checks
local BUSY_STATES = { WindUp = true, Charge = true, Stunned = true } -- a Brain is not asked to think in these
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
	Level: { number }?, -- marker LevelMin / LevelMax: overrides def.Level for this spawn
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
	NextSpecialAt: number, -- os.clock(); def.Special is ready again
	Token: number, -- bumped to cancel a pending strike
	MoveTo: Vector3?,
	StopDistance: number,
	Speed: number,
	NextWander: number,
	Contributors: { [Player]: number }, -- damage dealt per player
	Support: { [Player]: number }, -- Slice 7: damage prevented and HP healed on allies (AddSupport)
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
	-- Slice 6
	Leash: number, -- studs from Home before it gives up (Balance.Monster.Leash; opts.Leash; Boss: none)
	Spawned: boolean, -- made by :Spawn (pooled on death/despawn unless Respawn)
	Respawn: boolean, -- comes back RespawnTime s after death (markers: always)
	FixedLevel: number?, -- :Spawn opts.Level
	HealthOverride: number?, -- :Spawn opts.MaxHealth (beats def.FixedHealth)
	XPMultiplier: number,
	NoLoot: boolean,
	Group: string?,
	HomeRotation: CFrame, -- facing at spawn (:Reset restores it)
	Life: number, -- bumped on every activate / despawn; a pending respawn only runs for its own life
	GuardOpenUntil: number, -- os.clock(); Guard monsters cannot block before this
	UntargetableUntil: number, -- os.clock(); takes no damage or statuses and is not found by hit queries
	Brain: any?, -- the Brain instance (def.Brain), recreated on every activate and Reset
	Body: any?, -- the Brain's handle on this monster (made once)
	BrainOpts: any?, -- :Spawn opts.BrainOpts, handed to the Brain through body:Options() (Slice 7)
	LowestFraction: number, -- lowest Health / MaxHealth since the last fill (heals never raise it): phase latches
	Summons: { Model }, -- def.Summon adds still tracked
	Knock: { Direction: Vector3, Left: number, Speed: number }?, -- a knockback in progress
	Population: any?, -- the PopulationEntry this monster is an extra of (population scaling)
	SummonsDone: { [number]: boolean }, -- def.Summon.AtHealth index -> fired since the last fill
	-- Posture (GDD 5.3-5.4; elites and bosses): the bar, when it last filled, and when it may fill again.
	Posture: number,
	PostureLastFill: number, -- os.clock()
	PostureLockUntil: number, -- os.clock(); no fill during and right after a Break
	PostureBreakUntil: number, -- server time the current Break ends (0 = none)
	PostureHoldUntil: number, -- os.clock(); a Brain channel: a full bar waits for this instead of breaking
	PostureBreakPending: boolean, -- the bar filled during a hold
	WeakNext: boolean, -- after a Posture Break: the next attack is slow and weak
	NoSpecial: boolean, -- :Spawn opts.NoSpecial: def.Special is never used (boss adds)
	IntroSeen: boolean, -- a boss played its intro this life (kept through :Reset, so retries skip it)
	ShieldUntil: number, -- os.clock(); a Brain's Raised Shield: front hits deal (1 - ShieldReduction)
	ShieldReduction: number,
	ShieldAngle: number, -- degrees from the facing that count as the front
}

type Pack = { Members: { Monster }, SpecialUntil: number? } -- SpecialUntil: os.clock(), one Special per pack at a time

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

local MonsterService = {
	-- (model, monsterId, contributors: { Player }, damage: { [Player]: number }, support: { [Player]: number }) after
	-- a kill (not on :Despawn). Fired before the model is pooled. damage and support are copies (Slice 7).
	Died = Signal.new(),
}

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
local pool: { [string]: { Monster } } = {} -- :Spawn records waiting for reuse, per monster id
local groups: { [string]: Pack } = {} -- :Spawn opts.Group -> the pack its members aggro with
local brainModules: { [string]: any } = {}
local makeBody: (rec: Monster) -> any -- defined with the Brain helpers below
local clearSummons: (rec: Monster) -> () -- defined with the summon helpers below
local applyStatusTo: (rec: Monster, kind: string, params: { [string]: any }?) -> boolean -- defined with ApplyStatus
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

-- Leash for a def: none for bosses, else def.Leash (Slice 7, e.g. heartbound_golem) or Balance.Monster.Leash.
local function defLeash(def: any): number
	if def.Boss then
		return math.huge
	end
	local leash = def.Leash
	if typeof(leash) == "number" and leash == leash and leash > 0 and leash < math.huge then
		return leash
	end
	return Balance.Monster.Leash
end

-- A finite number > 0, or nil (the same check as `positive` in the public API, usable above it).
local function positiveNumber(value: any): number?
	if typeof(value) == "number" and value == value and value > 0 and value < math.huge then
		return value
	end
	return nil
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
	if rec.MaxHealth > 0 then
		rec.LowestFraction = math.min(rec.LowestFraction, health / rec.MaxHealth)
	end
end

-- Posture back to empty (spawn, Reset, death). Ends a Break's ExposedUntil, but not one a Brain set itself.
local postureActive: { [Monster]: boolean } = {} -- monsters with a filled bar, for the decay loop
local function clearPosture(rec: Monster)
	rec.Posture = 0
	rec.PostureLockUntil = 0
	rec.PostureHoldUntil = 0
	rec.PostureBreakPending = false
	rec.WeakNext = false
	postureActive[rec] = nil
	if rec.PostureBreakUntil > 0 then
		local exposedUntil = rec.Model:GetAttribute("ExposedUntil")
		if typeof(exposedUntil) == "number" and math.abs(exposedUntil - rec.PostureBreakUntil) < 0.01 then
			rec.Model:SetAttribute("ExposedUntil", nil)
		end
		rec.PostureBreakUntil = 0
	end
	rec.Model:SetAttribute("Posture", nil)
end

-- A full refill (spawn, Reset, a new max health): thresholds start over.
local function fillHealth(rec: Monster)
	clearPosture(rec)
	rec.LowestFraction = 1
	table.clear(rec.SummonsDone) -- summon thresholds start over too
	setHealth(rec, rec.MaxHealth)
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
	local guard = rec.Def.Guard
	if guard then
		-- A stagger or stun breaks the guard for BreakTime (at least as long as the stun).
		rec.GuardOpenUntil = math.max(rec.GuardOpenUntil, now + math.max(duration, guard.BreakTime or 0))
	end
end

-- Posture (GDD 5.3-5.4) -------------------------------------------------------
-- Elites and bosses have a Posture bar instead of being stunned by players. Parries, heavy hits, stuns (converted
-- at PerStunSecond) and weak-point hits (from behind) fill it; a full bar is a Break: the same Stun + Mark the
-- Ruin Warden and Forest Guardian use for their Exposed window, with ExposedUntil for the HUD. No fill while
-- Exposed (a Break or a Brain's), untargetable, or LockAfterBreak s after a Break. It drains after DecayDelay s.
-- Off when Balance.Posture is missing; def.Posture = false opts a monster out.
-- Model attributes: Posture = fill 0..1 (2 decimals, nil when empty), ExposedUntil (server time) during a Break.

local function hasPosture(rec: Monster): boolean
	local def = rec.Def
	return (def.Boss == true or def.Elite == true) and def.Posture ~= false and Balance.Posture ~= nil
end

-- The bar's size: def.PostureMax or the Elite/Boss default, grown by PerExtraFighter for each fighter past the first
-- (up to MaxScale), so a raid does not break a world boss every few seconds.
local function postureMax(rec: Monster): number
	local config = (Balance :: any).Posture
	local base = positiveNumber(rec.Def.PostureMax) or (if rec.Def.Boss then config.BossMax else config.EliteMax)
	local fighters = 0
	for _ in rec.Contributors do
		fighters += 1
	end
	return base * math.min(config.MaxScale, 1 + config.PerExtraFighter * math.max(0, fighters - 1))
end

local function postureFraction(rec: Monster): number
	return math.clamp(rec.Posture / postureMax(rec), 0, 1)
end

local function showPosture(rec: Monster)
	local fraction = math.floor(postureFraction(rec) * 100 + 0.5) / 100
	local shown = if fraction > 0 then fraction else nil
	if rec.Model:GetAttribute("Posture") ~= shown then
		rec.Model:SetAttribute("Posture", shown)
	end
end

local function isExposed(rec: Monster): boolean
	local exposedUntil = rec.Model:GetAttribute("ExposedUntil")
	return typeof(exposedUntil) == "number" and exposedUntil > workspace:GetServerTimeNow()
end

local function breakPosture(rec: Monster)
	local config = (Balance :: any).Posture
	local now = os.clock()
	rec.Posture = 0
	postureActive[rec] = nil
	rec.PostureLockUntil = now + config.BreakTime + config.LockAfterBreak
	applyStatusTo(rec, "Stun", { Duration = config.BreakTime }) -- the same Exposed stun the Brains use
	applyStatusTo(rec, "Mark", { Bonus = config.BreakBonus, Duration = config.BreakTime })
	rec.PostureBreakUntil = workspace:GetServerTimeNow() + config.BreakTime
	rec.Model:SetAttribute("ExposedUntil", rec.PostureBreakUntil)
	rec.WeakNext = true
	showPosture(rec)
	Net.fireNear("Effect", rec.Root.Position, EFFECT_RADIUS, "PostureBreak", {
		Target = rec.Model,
		MonsterId = rec.Id,
		Boss = if rec.Def.Boss then true else nil,
		Position = rec.Root.Position,
		Duration = config.BreakTime,
		Bonus = config.BreakBonus,
	})
end

-- Adds to the bar. Returns true when this fill caused a Break.
local function addPosture(rec: Monster, amount: number): boolean
	if not rec.Alive or not hasPosture(rec) or amount <= 0 then
		return false
	end
	local now = os.clock()
	if now < rec.PostureLockUntil or now < rec.UntargetableUntil or isExposed(rec) then
		return false
	end
	rec.Posture += amount
	rec.PostureLastFill = now
	local max = postureMax(rec)
	if rec.Posture >= max and now < rec.PostureHoldUntil then
		-- A Brain channel (Wrath, Whirlwind) is running: the bar stays full and breaks when the channel ends.
		rec.Posture = max
		rec.PostureBreakPending = true
		postureActive[rec] = true
		showPosture(rec)
		return false
	end
	if rec.Posture >= max then
		breakPosture(rec)
		return true
	end
	postureActive[rec] = true
	showPosture(rec)
	return false
end

-- A hit from the back half (beyond Posture.BehindDot) lands on the weak point.
local function fromBehind(rec: Monster, from: any): boolean
	if typeof(from) ~= "Vector3" then
		return false
	end
	local offset = Vector3.new(from.X - rec.Root.Position.X, 0, from.Z - rec.Root.Position.Z)
	if offset.Magnitude < 0.1 then
		return false
	end
	return flatLook(rec.Root):Dot(offset.Unit) < (Balance :: any).Posture.BehindDot
end

-- Drains bars that have not filled for DecayDelay s (called from Start's loop).
local function decayPosture(dt: number)
	local config = (Balance :: any).Posture
	if not config then
		return
	end
	local now = os.clock()
	for rec in postureActive do
		if not rec.Alive then
			postureActive[rec] = nil
		elseif rec.PostureBreakPending then
			-- A full bar held through a channel: break when it ends. If the channel ended in the Brain's own
			-- Exposed window, that window is the opening: the bar empties instead of stacking a second one.
			if now >= rec.PostureHoldUntil then
				rec.PostureBreakPending = false
				if isExposed(rec) then
					rec.Posture = 0
					postureActive[rec] = nil
					rec.PostureLockUntil = now + config.LockAfterBreak
					showPosture(rec)
				else
					breakPosture(rec)
				end
			end
		elseif now - rec.PostureLastFill >= config.DecayDelay then
			rec.Posture = math.max(0, rec.Posture - config.DecayPerSecond * dt)
			if rec.Posture <= 0 then
				postureActive[rec] = nil
			end
			showPosture(rec)
		end
	end
end

-- The stun a monster takes when a player parries its attack. Elites and bosses take Posture instead.
local function parryStun(rec: Monster)
	if hasPosture(rec) then
		addPosture(rec, (Balance :: any).Posture.Parry)
	elseif not rec.Def.Boss then
		stunMonster(rec, PARRY_STUN)
	end
end

-- After an attack lands, a Guard monster stays open for OpenAfterStrike seconds.
local function openGuardAfterAttack(rec: Monster)
	local guard = rec.Def.Guard
	if guard then
		rec.GuardOpenUntil = math.max(rec.GuardOpenUntil, os.clock() + (guard.OpenAfterStrike or 0))
	end
end

local function setUntargetable(rec: Monster, seconds: number)
	local now = os.clock()
	if seconds <= 0 then
		rec.UntargetableUntil = 0
		rec.Root.CanQuery = true
		rec.Model:SetAttribute("UntargetableUntil", nil)
		return
	end
	rec.UntargetableUntil = math.max(rec.UntargetableUntil, now + seconds)
	rec.Root.CanQuery = false -- melee boxes and projectiles pass through
	setUntilAttribute(rec, "UntargetableUntil", rec.UntargetableUntil - now)
	if seconds >= UNTARGETABLE_HOLD then
		return -- "until cleared" (a dormant world boss): setUntargetable(rec, 0) ends it
	end
	local life = rec.Life
	task.delay(seconds, function()
		if rec.Life == life and not rec.Removed and os.clock() >= rec.UntargetableUntil - 1e-3 then
			rec.Root.CanQuery = true
			rec.Model:SetAttribute("UntargetableUntil", nil)
		end
	end)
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

-- The model a monster borrows while it has none of its own: def.Asset is a name or a list of names in
-- Assets.Monsters (the first that exists wins), scaled by def.AssetScale (default 1).
local function borrowedAsset(def: any): string?
	local names = def.Asset
	if type(names) == "string" then
		names = { names }
	end
	if type(names) ~= "table" then
		return nil
	end
	for _, name in names do
		if type(name) == "string" and findAsset(name) then
			return name
		end
	end
	return nil
end

local function buildModel(id: string, def: any): (Model, BasePart)
	local look = def.Look
	local size: Vector3 = look.Size
	-- A borrowed model (def.Asset) counts too: its root must be the invisible hitbox, with no placeholder eyes.
	local hasAsset = findAsset(id) ~= nil or borrowedAsset(def) ~= nil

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
	-- Look just above the marker first, so a marker in a cave finds the cave floor and not the hill above it; fall
	-- back to the long ray from high up for markers sunk into the ground.
	local y = groundY(x, z, spawn.Center.Y + SPAWN_NEAR_ABOVE, SPAWN_NEAR_ABOVE + SPAWN_RAY_HEIGHT)
		or groundY(x, z, spawn.Center.Y + SPAWN_RAY_HEIGHT, SPAWN_RAY_HEIGHT * 2)
		or spawn.Center.Y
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
		local borrowed = visual:GetAttribute("AssetScale") -- a borrowed model (def.Asset) is sized for its owner
		local extra = rec.Def.VisualScale -- the model grown with its Look.Size (owner, 2026-12-16: bigger wolves, goat)
		visual:ScaleTo(
			scale
				* (if type(borrowed) == "number" and borrowed > 0 then borrowed else 1)
				* (if type(extra) == "number" and extra > 0 then extra else 1)
		)
		visual:PivotTo(root.CFrame * CFrame.new(0, -size.Y / 2, 0))
	else
		placeEyes(rec.Model, root)
	end
end

-- Uses the "<id>_veteran" model at the top level when it exists, else "<id>", else a borrowed def.Asset model.
-- Swaps only on a change. Purely visual: stats come from the level as for any monster.
local function applyVisual(rec: Monster)
	local def = rec.Def
	local lo, hi = def.Level[1], def.Level[2] or def.Level[1]
	local veteranName = rec.Id .. "_veteran"
	local veteran = Balance.MonsterScale.VeteranAtTopLevel == true
		and hi > lo
		and rec.Level == hi
		and findAsset(veteranName) ~= nil
	local wanted = if veteran then veteranName else rec.Id
	local borrowedScale: number? = nil
	if not findAsset(wanted) then
		local borrowed = borrowedAsset(def)
		if borrowed then
			wanted = borrowed
			borrowedScale = if type(def.AssetScale) == "number" and def.AssetScale > 0 then def.AssetScale else 1
		end
	end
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
	visual:SetAttribute("AssetScale", borrowedScale)
	local tint = if borrowedScale ~= nil then def.AssetTint else nil
	if typeof(tint) == "Color3" then
		-- A borrowed model in this monster's colours (frost_wolf on the wild wolf).
		for _, item in visual:GetDescendants() do
			if item:IsA("SurfaceAppearance") then
				(item :: any).Color = tint
			elseif item:IsA("BasePart") then
				item.Color = tint
			end
		end
	end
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

-- Scripted spawns (:Spawn) stand exactly on their point: a short ray, since dungeon rooms have ceilings.
local function scriptedHome(spawn: SpawnPoint, halfHeight: number): Vector3
	local c = spawn.Center
	local y = groundY(c.X, c.Z, c.Y + SPAWN_GROUND_ABOVE, SPAWN_GROUND_ABOVE + FALL_DEPTH) or c.Y
	return Vector3.new(c.X, y + halfHeight, c.Z)
end

local function loadBrain(name: string): any
	local cached = brainModules[name]
	if cached ~= nil then
		return cached or nil
	end
	local folder = Systems:FindFirstChild("Brains")
	local module = folder and folder:FindFirstChild(name)
	local loaded: any = false
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" and type(result.new) == "function" then
			loaded = result
		else
			warn(("[MonsterService] Brain %s failed to load: %s"):format(name, tostring(result)))
		end
	else
		warn(("[MonsterService] Brain %s not found in Systems/Brains; using the generic AI"):format(name))
	end
	brainModules[name] = loaded
	return loaded or nil
end

-- Calls the Brain's Cleanup (despawns its adds, stops its sequences) and forgets it.
local function dropBrain(rec: Monster)
	local brain = rec.Brain
	rec.Brain = nil
	if brain and type(brain.Cleanup) == "function" then
		local ok, err = pcall(brain.Cleanup, brain)
		if not ok then
			warn("[MonsterService] Brain cleanup failed on " .. rec.Id .. ": " .. tostring(err))
		end
	end
end

-- A fresh Brain instance for def.Brain (nil without one or if it fails to start).
local function startBrain(rec: Monster)
	dropBrain(rec)
	local name = rec.Def.Brain
	if type(name) ~= "string" then
		return
	end
	local module = loadBrain(name)
	if not module then
		return
	end
	rec.Body = rec.Body or makeBody(rec)
	local ok, brain = pcall(module.new, rec.Body)
	if ok and brain then
		rec.Brain = brain
	else
		warn(("[MonsterService] Brain %s.new failed: %s"):format(name, tostring(brain)))
	end
end

-- Puts a monster (new or pooled) into the world at full health with a fresh level.
local function activate(rec: Monster)
	if rec.Removed then
		return
	end
	local def = rec.Def
	local range: { number } = rec.Spawn.Level or def.Level
	local level = rec.FixedLevel or rng:NextInteger(range[1], range[2] or range[1])
	local maxHealth = rec.HealthOverride
		or (if type(def.FixedHealth) == "number" and def.FixedHealth > 0 then def.FixedHealth else nil)
		or Formulas.MonsterMaxHealth(level, def.HealthMultiplier)
	maxHealth = math.max(1, math.floor(maxHealth + 0.5))
	local now = os.clock()
	rec.Life += 1

	rec.Level = level
	rec.MaxHealth = maxHealth
	rec.Health = maxHealth
	rec.LowestFraction = 1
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
	rec.Home = if rec.Spawned then scriptedHome(rec.Spawn, rec.HalfHeight) else pickHome(rec.Spawn, rec.HalfHeight)
	rec.State = "Idle"
	rec.StateUntil = 0
	rec.Target = nil
	rec.NextAttackAt = 0
	rec.Token += 1
	rec.Awake = false
	rec.NextWakeCheck = os.clock() + rng:NextNumber(0, SLEEP_CHECK_INTERVAL) -- spread wake checks over ticks
	rec.NextWander = now + rng:NextNumber(0, WANDER_PAUSE_MAX)
	rec.FleeUntil = 0
	table.clear(rec.Contributors)
	table.clear(rec.Support)
	stopMove(rec)
	clearStatuses(rec)
	rec.GuardOpenUntil = 0
	rec.IntroSeen = false -- a new life: the next fight opens with the intro again
	rec.ShieldUntil = 0
	setUntargetable(rec, 0)
	clearSummons(rec) -- leftovers from its previous life

	if not rec.Spawned then
		rec.HomeRotation = CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
	end
	rec.Model:PivotTo(CFrame.new(rec.Home) * rec.HomeRotation)
	local model = rec.Model
	model:SetAttribute("Level", level)
	model:SetAttribute("MaxHealth", maxHealth)
	model:SetAttribute("Health", maxHealth)
	model:SetAttribute("Boss", if def.Boss then true else nil)
	model:SetAttribute("Elite", if def.Elite then true else nil)
	model:SetAttribute("Group", rec.Group)
	rec.Alive = true
	if def.Brain then
		rec.Awake = true -- Brain monsters never sleep: the Brain decides what to do without players
		startBrain(rec)
	end
	model.Parent = monstersFolder
end

-- `setup` fills the :Spawn fields before the first activate.
local function createMonster(spawn: SpawnPoint, pack: Pack?, setup: ((Monster) -> ())?): Monster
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
		NextSpecialAt = 0,
		Token = 0,
		MoveTo = nil,
		StopDistance = ARRIVE_DISTANCE,
		Speed = 0,
		NextWander = 0,
		Contributors = {},
		Support = {},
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
		Leash = defLeash(def),
		Spawned = false,
		Respawn = true,
		FixedLevel = nil,
		HealthOverride = nil,
		XPMultiplier = 1,
		NoLoot = false,
		Group = nil,
		HomeRotation = CFrame.identity,
		Life = 0,
		GuardOpenUntil = 0,
		UntargetableUntil = 0,
		Brain = nil,
		Body = nil,
		BrainOpts = nil,
		LowestFraction = 1,
		Summons = {},
		SummonsDone = {},
		Posture = 0,
		PostureLastFill = 0,
		PostureLockUntil = 0,
		PostureBreakUntil = 0,
		PostureHoldUntil = 0,
		PostureBreakPending = false,
		WeakNext = false,
		NoSpecial = false,
		IntroSeen = false,
		ShieldUntil = 0,
		ShieldReduction = 0,
		ShieldAngle = 60,
		Knock = nil,
		Population = nil,
	}
	if setup then
		setup(rec)
	end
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
		dropBrain(rec)
	end)
	activate(rec)
	return rec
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
				or (mate.State == "Return" and flatDistance(mate.Root.Position, mate.Home) < mate.Leash)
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
	-- The attribute CarcassModel says which one was used (true = the model, false = the block), so a smoke check
	-- can tell without a screenshot: the block part always exists, only its Transparency and the Corpse child differ.
	part:SetAttribute("CarcassModel", false)
	local visual = rec.Model:FindFirstChild("Visual")
	if visual and visual:IsA("Model") then
		local ok, err = pcall(function()
			local corpse = visual:Clone()
			if not corpse then
				error("the Visual could not be cloned (Archivable off?)")
			end
			corpse.Name = "Corpse"
			-- One streaming unit: with StreamingEnabled a mesh nested under a part could otherwise arrive later
			-- than the (invisible) block, or not at all at the edge of the streaming radius.
			corpse.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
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
			part:SetAttribute("CarcassModel", true)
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

local function rewardPlayer(
	player: Player,
	xp: number,
	monsterId: string,
	level: number,
	veteran: boolean,
	noLoot: boolean,
	position: Vector3
)
	if player.Parent == nil then
		return
	end
	if xp > 0 then
		local ok, err = pcall(CharacterSvc.AddXP, CharacterSvc, player, xp)
		if not ok then
			warn("[MonsterService] AddXP failed: " .. tostring(err))
		end
	end
	if noLoot then
		return
	end
	-- Veteran adds the Elemental blueprint roll (CONTRACTS "Slice 5c").
	local ok, err = pcall(LootSvc.Roll, LootSvc, player, monsterId, level, { Veteran = veteran, Position = position })
	if not ok then
		warn("[MonsterService] Loot roll failed: " .. tostring(err))
	end
end

-- Leaves its :Spawn group and waits in the pool for the next :Spawn of this id.
local function toPool(rec: Monster)
	local pack = rec.Pack
	if pack and rec.Group then
		local index = table.find(pack.Members, rec)
		if index then
			table.remove(pack.Members, index)
		end
		if #pack.Members == 0 and groups[rec.Group] == pack then
			groups[rec.Group] = nil
		end
		rec.Pack = nil
	end
	rec.Group = nil
	local list = pool[rec.Id]
	if not list then
		list = {}
		pool[rec.Id] = list
	end
	table.insert(list, rec)
end

-- Summons (def.Summon, main quest 7: the Ancient Spider's spiderlings) ------------------------------------------
-- def.Summon = { MonsterId, Count = { lo, hi }, AtHealth = { fractions }, Level?, Telegraph? (s), Radius? (studs from
-- the summoner), MaxAlive?, XPMultiplier? }. Each threshold fires once per fill (latched on LowestFraction): telegraph
-- discs, then the adds rise around the summoner and attack its target. They give no loot. A summoner that returns
-- home, sleeps or respawns takes its adds with it; when it dies they stay to finish the fight.
local SUMMON_MARK_RADIUS = 2.5
local summonGroups = 0

clearSummons = function(rec: Monster)
	for _, model in rec.Summons do
		local other = byModel[model]
		if other and other.Alive then
			MonsterService:Despawn(model)
		end
	end
	table.clear(rec.Summons)
	table.clear(rec.SummonsDone)
end

local function aliveSummons(rec: Monster): number
	local alive: { Model } = {}
	for _, model in rec.Summons do
		local other = byModel[model]
		if other and other.Alive then
			table.insert(alive, model)
		end
	end
	rec.Summons = alive
	return #alive
end

local function summonWave(rec: Monster, summon: any)
	local life = rec.Life
	local range = if type(summon.Count) == "table" then summon.Count else { 2, 3 }
	local lo = math.max(1, math.floor(range[1] or 1))
	local count = rng:NextInteger(lo, math.max(lo, math.floor(range[2] or lo)))
	local maxAlive = positiveNumber(summon.MaxAlive)
	if maxAlive then
		count = math.min(count, math.floor(maxAlive) - aliveSummons(rec))
	end
	if count <= 0 then
		return
	end
	local center = rec.Root.Position
	local ground = center - Vector3.new(0, rec.HalfHeight, 0)
	local distance = rec.BodyRadius + (positiveNumber(summon.Radius) or 4)
	local start = rng:NextNumber(0, 2 * math.pi)
	local points: { Vector3 } = {}
	for i = 1, count do
		local angle = start + (i - 1) / count * 2 * math.pi
		table.insert(points, ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance)
	end
	local telegraph = positiveNumber(summon.Telegraph) or 1
	for _, point in points do
		Net.fireNear("Effect", point, EFFECT_RADIUS, "Telegraph", {
			Position = point,
			Radius = SUMMON_MARK_RADIUS,
			Duration = telegraph,
		})
	end
	task.wait(telegraph)
	if not rec.Alive or rec.Life ~= life then
		return
	end
	summonGroups += 1
	local group = ("%s_summons_%d"):format(rec.Id, summonGroups)
	local xp = summon.XPMultiplier
	for _, point in points do
		local spawnAt = CFrame.lookAt(point, Vector3.new(center.X, point.Y, center.Z))
		local model = MonsterService:Spawn(summon.MonsterId, spawnAt, {
			Level = summon.Level,
			XPMultiplier = if typeof(xp) == "number" and xp >= 0 then xp else 0,
			NoLoot = true,
			Respawn = false,
			Leash = rec.Leash,
			Group = group,
			Aggro = rec.Target,
		})
		if model then
			table.insert(rec.Summons, model)
		end
	end
end

-- Fires the summon thresholds that damage has crossed (called from ApplyDamage).
local function checkSummons(rec: Monster)
	local summon = rec.Def.Summon
	if type(summon) ~= "table" or type(summon.AtHealth) ~= "table" or type(summon.MonsterId) ~= "string" then
		return
	end
	for index, at in summon.AtHealth do
		if not rec.SummonsDone[index] and typeof(at) == "number" and rec.LowestFraction <= at then
			rec.SummonsDone[index] = true
			task.spawn(summonWave, rec, summon)
		end
	end
end

-- A pending respawn: only for the life it was scheduled in (a :Despawn or :Spawn in between cancels it).
local retireExtra: (rec: Monster) -> boolean -- population scaling, below

local function respawnLater(rec: Monster)
	local life = rec.Life
	task.delay(rec.Spawn.RespawnTime, function()
		if rec.Life == life and not rec.Alive and not retireExtra(rec) then
			activate(rec)
		end
	end)
end

-- kill = the killing blow for MonsterDied: { KillerId, Kind?, Element?, Crit? } (nil: no player blow).
-- A boss's fall (Plan 1.0): a still copy of the model stays for BOSS_DEATH_TIME, so the client can play the kneel /
-- wither on it while the real model goes back to the pool at once (loot and credit stay instant). The copy has no
-- tags or attributes (nothing targets or labels it) apart from DeathShow = the monster id.
local function bossDeathShow(rec: Monster)
	local show = rec.Model:Clone()
	CollectionService:RemoveTag(show, "Monster")
	for name in show:GetAttributes() do
		show:SetAttribute(name, nil)
	end
	for _, item in show:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
		elseif item:IsA("Script") or item:IsA("LocalScript") then
			item:Destroy()
		end
	end
	show.Name = rec.Id .. "_Fallen"
	show:SetAttribute("DeathShow", rec.Id)
	show.Parent = runtimeFolder
	local position = rec.Root.Position
	Net.fireNear("Effect", position, BOSS_EFFECT_RADIUS, "BossDefeated", {
		Model = show,
		MonsterId = rec.Id,
		Name = rec.Def.Name,
		Position = position,
		Duration = BOSS_DEATH_TIME, -- the client may hold the loot popups this long
	})
	task.delay(BOSS_DEATH_TIME + 0.5, function()
		show:Destroy()
	end)
end

local function die(rec: Monster, kill: { [string]: any }?)
	rec.Alive = false
	rec.Knock = nil
	rec.State = "Dead"
	rec.Token += 1
	rec.Target = nil
	stopMove(rec)
	clearStatuses(rec)
	clearPosture(rec)

	local cframe = rec.Root.CFrame
	local position = cframe.Position
	-- The death moment (juice pack): fired before loot, the carcass and the model leaving the workspace.
	Net.fireNear("Effect", position, EFFECT_RADIUS, "MonsterDied", {
		Position = position,
		Model = rec.Model,
		MonsterId = rec.Id,
		Boss = if rec.Def.Boss then true else nil,
		Elite = if rec.Def.Elite then true else nil,
		Scale = rec.Model:GetAttribute("Scale"),
		Size = rec.Root.Size,
		KillerId = if kill then kill.KillerId else 0,
		Kind = if kill then kill.Kind else nil,
		Element = if kill then kill.Element else nil,
		Crit = if kill then kill.Crit else nil,
	})

	local xp = math.floor(xpFor(rec.Def, rec.Level) * rec.XPMultiplier + 0.5)
	local veteran = rec.Model:GetAttribute("Veteran") == true
	local fighters: { [Player]: boolean } = {}
	local fighterList: { Player } = {}
	local damageBy = table.clone(rec.Contributors)
	local supportBy = table.clone(rec.Support)
	local function credit(player: Player)
		fighters[player] = true
		table.insert(fighterList, player)
		task.spawn(rewardPlayer, player, xp, rec.Id, rec.Level, veteran, rec.NoLoot, position)
		GameEvents.Fire(player, "Kill", rec.Id)
	end
	for player in rec.Contributors do
		if player.Parent ~= nil then
			credit(player)
		end
	end
	-- Healers and blockers who never hit it share the kill too (owner, 2026-12-16): any support on this monster
	-- during the fight (Support is cleared on reset), and near it at the kill unless it is a boss.
	for player in rec.Support do
		if player.Parent ~= nil and not fighters[player] then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local near = rec.Def.Boss
				or (root ~= nil and root:IsA("BasePart") and (root.Position - position).Magnitude <= SUPPORT_RANGE)
			if near then
				credit(player)
			end
		end
	end
	table.clear(rec.Contributors)
	table.clear(rec.Support)
	dropBrain(rec)
	if rec.Def.Skinnable and next(fighters) ~= nil then
		local ok, err = pcall(createCarcass, rec, cframe, fighters)
		if not ok then
			warn("[MonsterService] carcass failed: " .. tostring(err))
		end
	end

	if rec.Def.Boss then
		local ok, err = pcall(bossDeathShow, rec)
		if not ok then
			warn("[MonsterService] boss death show failed: " .. tostring(err))
		end
	end
	rec.Model.Parent = nil -- pooled; the same model comes back on respawn
	-- Before toPool, so a handler's :Spawn gets another model.
	MonsterService.Died:Fire(rec.Model, rec.Id, fighterList, damageBy, supportBy)
	if rec.Respawn then
		respawnLater(rec)
	else
		toPool(rec)
	end
end

-- def.Special (Plan 1.0): a second attack beside def.Attack, using the same kinds (melee, "Slam", "Charge",
-- "Projectile"). It is used when ready (its own Cooldown), the target is within its Range (and beyond MinRange),
-- and no packmate is using its Special. Afterwards the monster recovers for def.Attack.Cooldown, so a Special never
-- doubles the attack rate. Special.Name goes into the wind-up effects (Telegraph / TelegraphLine) for the animator.
local SPECIAL_PACK_GAP = 2 -- s after a packmate's Special ends before another may start one

-- Seconds before the next attack of any kind after `attack` (a weak copy keeps its base in attack.Base).
local function recoverTime(rec: Monster, attack: any): number
	local main = rec.Def.Attack
	local base = attack.Base or attack
	if base ~= main and main then
		return main.Cooldown
	end
	return base.Cooldown
end

-- How far `attack` reaches from the root (def.Attack uses the scaled rec.Reach).
local function attackReach(rec: Monster, attack: any): number
	local base = attack.Base or attack
	if base == rec.Def.Attack then
		return rec.Reach
	end
	return base.Range + rec.HalfLength
end

-- Fields every wind-up effect carries, so the client can match the monster and pick a clip.
local function windUpInfo(rec: Monster, attack: any, payload: { [string]: any }): { [string]: any }
	local base = attack.Base or attack
	payload.Source = rec.Model
	payload.AttackKind = base.Kind or "Melee"
	if base ~= rec.Def.Attack then
		payload.Special = base.Name or "Special"
	end
	if attack.Weak then
		payload.Weak = true -- the tired first attack after a Posture Break
	end
	return payload
end

-- The first attack after a Posture Break (GDD 5.4): a copy with a longer wind-up and less damage.
local function takeWeak(rec: Monster, attack: any): any
	if not rec.WeakNext then
		return attack
	end
	rec.WeakNext = false
	local copy = table.clone(attack)
	copy.Base = attack
	copy.Weak = true
	copy.WindUp = (attack.WindUp or 0) * WEAK_WINDUP_SCALE
	copy.Damage = (attack.Damage or 0) * WEAK_DAMAGE_SCALE
	return copy
end

local function strike(rec: Monster, token: number, center: Vector3, radius: number, attack: any)
	if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
		return
	end
	rec.State = "Chase"
	rec.NextAttackAt = os.clock() + recoverTime(rec, attack)
	openGuardAfterAttack(rec)

	local source = rec.Root.Position
	local parried = false
	-- opts.Source lets CombatService answer a Counter Strike against this monster. A Slam is a heavy hit that
	-- knocks players back (juice pack).
	local slam = attack.Kind == "Slam"
	local damageOpts = {
		Source = rec.Model,
		Heavy = if slam or rec.Def.Boss then true else nil,
		Knockback = positiveNumber(attack.Knockback) or (if slam then PLAYER_KNOCK_SLAM else nil),
	}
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
		parryStun(rec)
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
							parryStun(rec) -- also ends the charge (bosses are immune and keep going)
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

-- Runs a rush frame by frame until it ends; `onDone` runs once after (also when cancelled).
local function runCharge(rec: Monster, run: ChargeRun, onDone: (() -> ())?)
	local token = run.Token
	rec.State = "Charge"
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
				openGuardAfterAttack(rec)
			end
			if onDone then
				task.spawn(onDone)
			end
		end
	end)
end

local function startCharge(rec: Monster, token: number, direction: Vector3, attack: any)
	if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
		return
	end
	rec.NextAttackAt = os.clock() + recoverTime(rec, attack)
	runCharge(rec, {
		Token = token,
		Start = rec.Root.Position,
		Direction = direction,
		Distance = attack.Distance or attack.Range,
		Speed = attack.ChargeSpeed or (rec.Def.MoveSpeed or 0) * 2,
		HalfWidth = (attack.Width or rec.BodyRadius * 2) / 2,
		Damage = attack.Damage,
		Traveled = 0,
		Hit = {},
		-- Source lets CombatService answer a Counter Strike; Attack.Knockback butts the player back (ridge goat).
		DamageOpts = { Source = rec.Model, Knockback = positiveNumber(attack.Knockback) },
	}, nil)
end

-- Charge wind-up: lock the line toward the target and show it on the ground (Effect "TelegraphLine").
local function beginChargeWindUp(rec: Monster, targetPosition: Vector3, attack: any)
	stopMove(rec)
	local pos = rec.Root.Position
	local toTarget = Vector3.new(targetPosition.X - pos.X, 0, targetPosition.Z - pos.Z)
	local direction = if toTarget.Magnitude > 0.05 then toTarget.Unit else flatLook(rec.Root)
	rec.Model:PivotTo(CFrame.lookAt(pos, pos + direction)) -- already within ~45 degrees (facing())
	rec.LastFaceAt = os.clock()
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	local distance = attack.Distance or attack.Range
	Net.fireNear("Effect", pos, EFFECT_RADIUS, "TelegraphLine", windUpInfo(rec, attack, {
		Position = pos - Vector3.new(0, rec.HalfHeight, 0), -- start of the line, on the ground under the monster
		Direction = direction,
		Length = distance + rec.HalfLength, -- the body's front reaches this far
		Width = attack.Width or rec.BodyRadius * 2,
		Duration = attack.WindUp,
	}))
	task.delay(attack.WindUp, startCharge, rec, token, direction, attack)
end

-- Projectile attack: a Web shot at the target's position when the wind-up ends. Monsters fly through, the
-- first player hit takes the damage (and Attack.Slow) through DamagePlayer, so it can be blocked or dodged.
local function fireShot(rec: Monster, token: number, target: Player?, attack: any)
	if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
		return
	end
	rec.State = "Chase"
	rec.NextAttackAt = os.clock() + recoverTime(rec, attack)
	openGuardAfterAttack(rec)

	local reach = attackReach(rec, attack)
	local look = flatLook(rec.Root)
	local origin = rec.Root.Position + look * rec.HalfLength
	local aim = origin + look * reach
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
		Range = reach + PROJECTILE_RANGE_GRACE,
		Radius = positiveNumber(attack.ShotRadius) or WEB_RADIUS,
		Kind = if type(attack.ProjectileKind) == "string" then attack.ProjectileKind else "Web",
		TargetPlayers = true,
		Exclude = { runtimeFolder },
		OnHitPlayer = function(player: Player, _position: Vector3)
			local ok, result = pcall(CombatSvc.DamagePlayer, CombatSvc, player, attack.Damage, origin, {
				Source = model,
				Slow = attack.Slow,
				Ranged = true, -- Vanguard softens ranged hits
			})
			if not ok then
				warn("[MonsterService] DamagePlayer failed: " .. tostring(result))
			elseif result == "Parried" and rec.Alive then
				parryStun(rec)
			end
		end,
	})
end

local function beginShotWindUp(rec: Monster, targetPosition: Vector3, attack: any)
	stopMove(rec)
	face(rec, targetPosition)
	rec.State = "WindUp"
	rec.Token += 1
	if (attack.Base or attack) ~= rec.Def.Attack then
		-- A Special shot shows its line on the ground, so it can be read and dodged (the spider web has none).
		local pos = rec.Root.Position
		local toTarget = Vector3.new(targetPosition.X - pos.X, 0, targetPosition.Z - pos.Z)
		Net.fireNear("Effect", pos, EFFECT_RADIUS, "TelegraphLine", windUpInfo(rec, attack, {
			Position = pos - Vector3.new(0, rec.HalfHeight, 0),
			Direction = if toTarget.Magnitude > 0.05 then toTarget.Unit else flatLook(rec.Root),
			Length = attackReach(rec, attack),
			Width = (positiveNumber(attack.ShotRadius) or WEB_RADIUS) * 2,
			Duration = attack.WindUp,
		}))
	end
	task.delay(attack.WindUp, fireShot, rec, rec.Token, rec.Target, attack)
end

local function beginWindUp(rec: Monster, targetPosition: Vector3, attack: any)
	attack = takeWeak(rec, attack)
	local kind = attack.Kind
	if kind == "Charge" then
		beginChargeWindUp(rec, targetPosition, attack)
		return
	elseif kind == "Projectile" then
		beginShotWindUp(rec, targetPosition, attack)
		return
	end
	-- Melee (no Kind): a disc in front of the monster. "Slam": a disc of Attack.Radius around the monster.
	stopMove(rec)
	face(rec, targetPosition)
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	local reach = attackReach(rec, attack)
	local look = flatLook(rec.Root)
	local center = rec.Root.Position + look * (reach * 0.5)
	local radius = reach * 0.5 + STRIKE_GRACE
	if kind == "Slam" then
		center = rec.Root.Position
		radius = (positiveNumber(attack.Radius) or reach) + STRIKE_GRACE
	end
	Net.fireNear("Effect", center, EFFECT_RADIUS, "Telegraph", windUpInfo(rec, attack, {
		Position = center - Vector3.new(0, rec.HalfHeight, 0), -- on the ground
		Radius = radius,
		Duration = attack.WindUp,
	}))
	task.delay(attack.WindUp, strike, rec, token, center, radius, attack)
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
	table.clear(rec.Support)
	clearSummons(rec)
	if rec.Health < rec.MaxHealth then
		fillHealth(rec)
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
	local limit = rec.Leash * FLEE_LEASH_SCALE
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

-- def.Special is ready: off cooldown, not mid-recovery, the target in its band, and no packmate using its own.
local function specialReady(rec: Monster, special: any, now: number, distance: number, dy: number): boolean
	if now < rec.NextAttackAt or now < rec.NextSpecialAt or math.abs(dy) > VERTICAL_REACH then
		return false
	end
	if distance > special.Range + rec.HalfLength or distance < (positiveNumber(special.MinRange) or 0) then
		return false
	end
	local pack = rec.Pack
	return not (pack and pack.SpecialUntil and now < pack.SpecialUntil)
end

local function startSpecial(rec: Monster, special: any, now: number)
	rec.NextSpecialAt = now + special.Cooldown
	local pack = rec.Pack
	if pack then
		-- One Special per pack at a time: packmates wait out this wind-up, the attack and a short gap.
		local speed = special.ChargeSpeed or math.max(1, (rec.Def.MoveSpeed or 0) * 2)
		local travel = if special.Kind == "Charge" then (special.Distance or special.Range) / speed else 0
		pack.SpecialUntil = now + special.WindUp + travel + SPECIAL_PACK_GAP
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

	if flatDistance(pos, rec.Home) > rec.Leash then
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
	local special = if rec.NoSpecial then nil else def.Special
	if special and def.Attack and specialReady(rec, special, now, distance, targetPosition.Y - pos.Y) then
		stopMove(rec)
		face(rec, targetPosition)
		if facing(rec, targetPosition) then
			startSpecial(rec, special, now)
			beginWindUp(rec, targetPosition, special)
		end
	elseif def.Attack and distance <= rec.Reach and math.abs(targetPosition.Y - pos.Y) <= VERTICAL_REACH then
		stopMove(rec)
		face(rec, targetPosition)
		if now >= rec.NextAttackAt and facing(rec, targetPosition) then
			beginWindUp(rec, targetPosition, def.Attack)
		end
	elseif def.Attack then
		setMove(rec, targetPosition, rec.Reach * CHASE_STOP_SCALE, def.MoveSpeed)
	else
		stopMove(rec) -- no attack (guardian_root): it never walks after anyone
	end
end

-- One Burn tick: goes through ApplyDamage (contributors, aggro, death) and shows an orange number.
-- BurnDamage is stored without the Mark; the Mark active at the moment of the tick multiplies it.
local function burnTick(rec: Monster)
	local position = rec.Root.Position
	local source = rec.BurnSource
	local damage = rec.BurnDamage * MonsterService:GetDamageTakenMultiplier(rec.Model)
	local model = rec.Model
	local died, dealt = MonsterService:ApplyDamage(model, damage, source, { Kind = "Burn", Element = "Fire" })
	if dealt <= 0 then
		return -- untargetable (a roaring boss)
	end
	Net.fireNear("Effect", position, EFFECT_RADIUS, "Hit", {
		Position = position,
		Amount = dealt,
		Crit = false,
		AttackerId = if source then source.UserId else 0,
		Burn = true, -- the client gives Burn ticks no hit-stop; Target and Killing are extra
		Target = model,
		Killing = if died then true else nil,
	})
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

-- A Brain monster: stuns run out here, and the Brain is asked only while it is not busy with an attack or a stun.
local function thinkBrain(rec: Monster, now: number, targets: { Target })
	if rec.State == "Stunned" then
		if now < rec.StateUntil then
			return
		end
		rec.State = if rec.Target then "Chase" else "Idle"
	end
	if BUSY_STATES[rec.State] then
		return
	end
	local brain = rec.Brain
	brain:Think(now, targets)
end

local function aiTick()
	local now = os.clock()
	local targets, rootOf, characters = gatherTargets()
	refreshRayFilter(characters)
	for _, rec in records do
		if rec.Alive and (rec.BurnUntil > 0 or rec.TauntUntil > 0) then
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
				local ok, err
				if rec.Brain then
					ok, err = pcall(thinkBrain, rec, now, targets)
				else
					ok, err = pcall(think, rec, now, targets, rootOf)
				end
				if not ok then
					warn("[MonsterService] AI error on " .. rec.Id .. ": " .. tostring(err))
				end
			end
		end
	end
end

-- Kinematic movement for awake, moving monsters only. An active Slow scales the step.
-- Knockbacks in progress (juice pack). A pushed monster does not walk until the push ends.
local knocked: { [Monster]: boolean } = {}

local function knockStep(dt: number)
	for rec in knocked do
		local knock = rec.Knock
		if not knock or not rec.Alive or rec.State == "Charge" then
			rec.Knock = nil
			knocked[rec] = nil
			continue
		end
		local step = math.min(knock.Left, knock.Speed * dt)
		knock.Left -= step
		local pos = rec.Root.Position
		local x, z = pos.X + knock.Direction.X * step, pos.Z + knock.Direction.Z * step
		local ground = groundY(x, z, pos.Y - rec.HalfHeight + STEP_HEIGHT, STEP_HEIGHT + FALL_DEPTH)
		if ground then
			rec.Model:PivotTo(CFrame.new(x, ground + rec.HalfHeight, z) * rec.Root.CFrame.Rotation)
		end
		if not ground or knock.Left <= 1e-3 then
			rec.Knock = nil -- a cliff edge or the end of the push
			knocked[rec] = nil
		end
	end
end

local function moveStep(dt: number)
	knockStep(dt)
	local now = os.clock()
	for rec in moving do
		if knocked[rec] then
			continue
		end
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

-- Population scaling (Slice 9) ----------------------------------------------------------------
-- One entry per eligible MonsterSpawn marker: its packs (Pack monsters) and the extras added for a busy server.
type PopulationEntry = { Spawn: SpawnPoint, Def: any, Packs: { Pack }, Extras: { Monster } }
local populationEntries: { PopulationEntry } = {}
local populationBonus = 0
local POPULATION_CHECK = 30 -- seconds between population checks

local function populationEligible(def: any, spawn: SpawnPoint): boolean
	return spawn.Count >= 2 and not def.Boss and not def.Elite and (def.MoveSpeed or 0) > 0
end

-- Extra monsters per marker for `players` on this server (0 outside Zone servers).
local function bonusFor(players: number): number
	local config = Balance.Monster.Population
	if type(config) ~= "table" or PlaceConfig.Mode ~= "Zone" or players < (config.From or math.huge) then
		return 0
	end
	local steps = 1 + math.floor((players - config.From) / math.max(1, config.Step or 1))
	return math.min(config.MaxBonus or 0, steps * (config.PerStep or 1))
end

local function playerCount(): number
	local fake = if RunService:IsStudio() then workspace:GetAttribute("DevPopulationPlayers") else nil
	if typeof(fake) == "number" and fake >= 0 then
		return fake
	end
	return #Players:GetPlayers()
end

-- An extra that died while the server has fewer players than it was added for leaves instead of respawning.
retireExtra = function(rec: Monster): boolean
	local entry = rec.Population
	if not entry or #entry.Extras <= populationBonus then
		return false
	end
	local index = table.find(entry.Extras, rec)
	if index then
		table.remove(entry.Extras, index)
	end
	rec.Population = nil
	local pack = rec.Pack
	if pack then
		local at = table.find(pack.Members, rec)
		if at then
			table.remove(pack.Members, at)
		end
	end
	toPool(rec)
	return true
end

local function addExtra(entry: PopulationEntry)
	local def = entry.Def
	local setup = function(rec: Monster)
		rec.Population = entry
	end
	local rec: Monster
	if type(def.Pack) == "table" and #entry.Packs > 0 then
		-- Join a pack below its maximum, else start a new pack where the first one lives.
		local hi = math.max(1, math.floor(def.Pack[2] or def.Pack[1] or 1))
		local target: Pack? = nil
		for _, pack in entry.Packs do
			if #pack.Members > 0 and #pack.Members < hi then
				target = pack
				break
			end
		end
		local anchor = target or entry.Packs[1]
		local member = anchor.Members[1]
		local spawn = if member then member.Spawn else entry.Spawn
		if not target then
			target = { Members = {} }
			table.insert(entry.Packs, target :: Pack)
		end
		rec = createMonster(spawn, target, setup)
	else
		rec = createMonster(entry.Spawn, nil, setup)
	end
	rec.Population = entry
	table.insert(entry.Extras, rec)
end

local function updatePopulation()
	populationBonus = bonusFor(playerCount())
	for _, entry in populationEntries do
		while #entry.Extras < populationBonus do
			addExtra(entry)
		end
	end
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
	local entry: PopulationEntry? = nil
	if populationEligible(def, spawn) then
		entry = { Spawn = spawn, Def = def, Packs = {}, Extras = {} }
		table.insert(populationEntries, entry :: PopulationEntry)
	end
	local packSize = def.Pack
	if type(packSize) ~= "table" then
		for _ = 1, spawn.Count do
			createMonster(spawn, nil)
		end
		if entry then
			for _ = 1, populationBonus do
				addExtra(entry)
			end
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
			Level = spawn.Level,
		}
		local pack: Pack = { Members = {} }
		for _ = 1, size do
			createMonster(packSpawn, pack)
		end
		if entry then
			table.insert(entry.Packs, pack)
		end
	end
	if entry then
		for _ = 1, populationBonus do
			addExtra(entry)
		end
	end
end

-- Marker attributes LevelMin / LevelMax (main quest 9: hub ruin skeletons at 12-13), clamped to def.Level.
local function markerLevels(instance: Instance, def: any): { number }?
	if not def then
		return nil
	end
	local lo, hi = def.Level[1], def.Level[2] or def.Level[1]
	local minLevel = instance:GetAttribute("LevelMin")
	local maxLevel = instance:GetAttribute("LevelMax")
	if type(minLevel) ~= "number" and type(maxLevel) ~= "number" then
		return nil
	end
	local a = math.clamp(math.floor(if type(minLevel) == "number" then minLevel else lo), lo, hi)
	local b = math.clamp(math.floor(if type(maxLevel) == "number" then maxLevel else hi), a, hi)
	return { a, b }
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
		Level = markerLevels(instance, Monsters[monsterId]),
	})
end

-- Public API -------------------------------------------------------------------

-- A finite number > 0, or nil.
local function positive(value: any): number?
	if typeof(value) == "number" and value == value and value > 0 and value < math.huge then
		return value
	end
	return nil
end

-- Whether a Guard monster is blocking now: not during a wind-up, charge or stun, nor in its open window.
local function guardUp(rec: Monster): boolean
	return not BUSY_STATES[rec.State] and os.clock() >= rec.GuardOpenUntil
end

-- Guard (slice 6): a hit from within Guard.Angle degrees of the facing deals (1 - Reduction). Stagger, Stun and
-- BreaksBlock hits always land in full. Needs opts.From (the attacker's position); Burn ticks have none.
-- A Brain's Raised Shield (rec.ShieldUntil, the Ruin Warden) works the same way while it is up.
local function guardedAmount(rec: Monster, amount: number, opts: { [string]: any }?): number
	local guard = rec.Def.Guard
	local shield = os.clock() < rec.ShieldUntil
	if (not guard and not shield) or not opts then
		return amount
	end
	local from = opts.From
	if typeof(from) ~= "Vector3" or opts.Stagger == true or opts.BreaksBlock == true or positive(opts.Stun) then
		return amount
	end
	local angle, reduction
	if shield then
		angle, reduction = rec.ShieldAngle, rec.ShieldReduction
	elseif guardUp(rec) then
		angle, reduction = guard.Angle or 60, guard.Reduction or 0
	else
		return amount
	end
	local pos = rec.Root.Position
	local look = flatLook(rec.Root)
	local toAttacker = Vector3.new(from.X - pos.X, 0, from.Z - pos.Z)
	if toAttacker.Magnitude >= 0.05 and look:Dot(toAttacker.Unit) < math.cos(math.rad(angle)) then
		return amount -- a side or back hit
	end
	local front = pos + look * rec.HalfLength
	Net.fireNear("Effect", front, EFFECT_RADIUS, "GuardBlock", { Position = front, Shield = shield or nil })
	return amount * (1 - math.clamp(reduction, 0, 1))
end

-- How far a crit or heavy hit pushes this monster (0 = not at all).
local function knockDistance(rec: Monster, crit: boolean, heavy: boolean): number
	local def = rec.Def
	if def.Boss or (def.MoveSpeed or 0) <= 0 or rec.State == "Charge" or not (crit or heavy) then
		return 0
	end
	local distance = if heavy then KNOCK_HEAVY + (if crit then KNOCK_CRIT / 2 else 0) else KNOCK_CRIT
	local size = rec.Root.Size
	local share = math.clamp(KNOCK_REFERENCE / math.max(0.1, (size.X * size.Y * size.Z) ^ (1 / 3)), KNOCK_MIN_SHARE, 1)
	local scale = if typeof(def.Knockback) == "number" and def.Knockback >= 0 then def.Knockback else 1
	return distance * share * scale * (if def.Elite then KNOCK_ELITE else 1)
end

-- Starts a push away from `from`. Returns the flat offset it will travel, or nil.
local function knockBack(rec: Monster, from: Vector3?, distance: number): Vector3?
	if distance <= 0 or typeof(from) ~= "Vector3" then
		return nil
	end
	local pos = rec.Root.Position
	local away = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z)
	if away.Magnitude < 0.05 then
		away = -flatLook(rec.Root)
	end
	local direction = away.Unit
	rec.Knock = { Direction = direction, Left = distance, Speed = distance / KNOCK_TIME }
	knocked[rec] = true
	return direction * distance
end

-- Applies already-computed damage. Returns (died, damage actually dealt after the Guard; 0 if ignored).
-- opts.Stagger = stun STAGGER_STUN s (interrupts a wind-up); opts.Stun = stun this many seconds (the longer wins);
-- opts.From = the attacker's position (Guard check); opts.BreaksBlock = ignores the Guard. Bosses ignore stuns.
-- Posture (elites, bosses): stuns, staggers, opts.Heavy and weak-point hits (opts.WeakPoint, or from behind) fill the
-- bar instead of stunning; react gains Posture (0..1), Break = true and WeakPoint = true.
-- Juice pack: opts.Crit / opts.Heavy push a normal monster away from opts.From (knockDistance); opts.Kind and
-- opts.Element describe the blow for MonsterDied. A third result tells the caller what the hit did, for Effect "Hit":
-- { Guarded = true?, Stunned = seconds?, Knockback = Vector3? }.
function MonsterService:ApplyDamage(
	model: Model,
	amount: number,
	attacker: Player?,
	opts: { [string]: any }?
): (boolean, number, { [string]: any })
	local react: { [string]: any } = {}
	local rec = byModel[model]
	if not rec or not rec.Alive then
		return false, 0, react
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return false, 0, react
	end
	if os.clock() < rec.UntargetableUntil then
		return false, 0, react
	end
	local guarded = guardedAmount(rec, amount, opts)
	if guarded < amount then
		react.Guarded = true
	end
	amount = math.max(1, math.floor(guarded + 0.5))
	setHealth(rec, math.max(0, rec.Health - amount))

	local player: Player? = nil
	if typeof(attacker) == "Instance" and attacker:IsA("Player") and attacker.Parent ~= nil then
		player = attacker
		rec.Contributors[attacker] = (rec.Contributors[attacker] or 0) + amount
	end

	if rec.Health <= 0 then
		die(rec, {
			KillerId = if player then player.UserId else 0,
			Kind = if opts then opts.Kind else nil,
			Element = if opts then opts.Element else nil,
			Crit = if opts and opts.Crit then true else nil,
		})
		return true, amount, react
	end
	if rec.Def.Summon then
		checkSummons(rec)
	end

	rec.Awake = true
	if player and rec.Def.Behavior == "Flee" then
		-- Flee monsters never fight back: they run from the attacker for a while (thinkFlee).
		rec.Target = player
		rec.FleeUntil = os.clock() + FLEE_HIT_TIME
	elseif player then
		-- Passive monsters fight back only now. A returning monster turns around while inside its leash.
		local canTurn = rec.State ~= "Return" or flatDistance(rec.Root.Position, rec.Home) < rec.Leash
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
		if hasPosture(rec) then
			-- Elites and bosses: stuns, staggers, heavy hits and weak-point hits fill Posture instead (GDD 5.4, 5.6).
			local config = (Balance :: any).Posture
			local fill = stun * config.PerStunSecond
			if opts.Stagger then
				fill += config.Stagger
			end
			if opts.Heavy then
				fill += config.Heavy
			end
			if opts.WeakPoint == true or fromBehind(rec, opts.From) then
				fill += config.WeakPoint
				react.WeakPoint = true
			end
			if addPosture(rec, fill) then
				react.Break = true
			end
			if rec.Posture > 0 or react.Break then
				react.Posture = postureFraction(rec)
			end
		elseif not rec.Def.Boss then
			if opts.Stagger then
				stun = math.max(stun, STAGGER_STUN)
			end
			if stun > 0 then
				stunMonster(rec, stun)
				react.Stunned = stun
			end
		end
		if not rec.Def.Boss then
			react.Knockback = knockBack(rec, opts.From, knockDistance(rec, opts.Crit == true, opts.Heavy == true))
		end
	end
	return false, amount, react
end

-- Status effects on a living monster (GDD 5.6). Returns true if the status was applied.
--   "Burn" { Damage, Duration?, Tick?, Source: Player? } ticks through ApplyDamage; a new Burn keeps the stronger
--          damage, extends to the later end and does not reset the tick timer. Attribute BurnUntil.
--   "Slow" { Amount, Duration } move speed * (1 - Amount), Amount capped at Balance.Status.MaxSlow; a weaker slow
--          never replaces a stronger active one. Attribute SlowUntil.
--   "Stun" { Duration? } same state as a stagger (default Balance.Status.SkillStunDefault). Attribute StunUntil.
--   "Mark" { Bonus, Duration } extra damage taken (GetDamageTakenMultiplier); a weaker mark never replaces a
--          stronger active one. Attribute MarkUntil.
-- Bosses ignore Stun and Slow from players; an untargetable monster ignores every status.
function MonsterService:ApplyStatus(model: Model, kind: string, params: { [string]: any }?): boolean
	local rec = byModel[model]
	if not rec or not rec.Alive or os.clock() < rec.UntargetableUntil then
		return false
	end
	if kind == "Root" then
		-- Origin Bramble Snare: a normal monster can't move or attack for Duration (a stun shown as roots, model
		-- attribute RootUntil); elites and bosses get a Slow of BossSlow instead (Data/Origins), past the boss Slow
		-- immunity on purpose.
		local p: { [string]: any } = if type(params) == "table" then params else {}
		local duration = positive(p.Duration)
		if not duration then
			return false
		end
		if hasPosture(rec) or rec.Def.Boss then
			return applyStatusTo(rec, "Slow", { Amount = positive(p.BossSlow) or 0.3, Duration = duration })
		end
		stunMonster(rec, duration)
		setUntilAttribute(rec, "RootUntil", duration)
		return true
	end
	if kind == "Stun" and hasPosture(rec) then
		-- Elites and bosses are not stunned by players: the stun fills Posture (GDD 5.6). False = not stunned.
		local duration = positive(type(params) == "table" and params.Duration or nil) or Balance.Status.SkillStunDefault
		addPosture(rec, duration * (Balance :: any).Posture.PerStunSecond)
		return false
	end
	if rec.Def.Boss and (kind == "Stun" or kind == "Slow") then
		return false
	end
	return applyStatusTo(rec, kind, params)
end

-- The status itself, with no immunity checks (a Brain uses it on its own monster, e.g. the Exposed stun).
applyStatusTo = function(rec: Monster, kind: string, params: { [string]: any }?): boolean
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
-- Posture fill 0..1 of an elite or boss (0 when it has none or the bar is empty).
-- Damage and support a player has put into a living monster this fight (the world boss participation tick).
function MonsterService:GetContribution(model: Model, player: Player): (number, number)
	local rec = byModel[model]
	if not rec or not rec.Alive then
		return 0, 0
	end
	return rec.Contributors[player] or 0, rec.Support[player] or 0
end

function MonsterService:GetPosture(model: Model): number
	local rec = byModel[model]
	if not rec or not rec.Alive or not hasPosture(rec) then
		return 0
	end
	return postureFraction(rec)
end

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
	if not rec or not rec.Alive or not seconds or rec.Def.Boss then
		return -- bosses cannot be taunted
	end
	if not (typeof(player) == "Instance" and player:IsA("Player") and player.Parent ~= nil) then
		return
	end
	if rec.State == "Return" and flatDistance(rec.Root.Position, rec.Home) >= rec.Leash then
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
			if rec.Brain then
				-- A Brain is never sent home: it only loses this target and picks the next one itself.
				if rec.TauntTarget == player then
					rec.TauntTarget = nil
					rec.TauntUntil = 0
				end
				rec.Target = nil
			else
				rec.Token += 1 -- cancels a wind-up aimed at them
				beginReturn(rec)
			end
		end
	end
end

-- Living monsters whose body is within `radius` of `position` (center distance <= radius + body half-size).
function MonsterService:GetMonstersInRadius(position: Vector3, radius: number): { Model }
	local list: { Model } = {}
	if typeof(position) ~= "Vector3" or typeof(radius) ~= "number" then
		return list
	end
	local now = os.clock()
	for _, rec in records do
		if
			rec.Alive
			and now >= rec.UntargetableUntil
			and (rec.Root.Position - position).Magnitude <= radius + rec.BodyRadius
		then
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

-- Scripted spawns (slice 6) ------------------------------------------------------------

-- Spawns one monster at `cframe` (its position = the spot on the ground, its look = the facing). Returns the model.
-- opts (all optional):
--   Level        fixed level (default: random in def.Level)
--   MaxHealth    max health (beats def.FixedHealth and the level formula)
--   Leash        studs from the spawn point before it returns (default Balance.Monster.Leash; bosses: none)
--   Respawn      true = respawns RespawnTime s after death like a map monster (default false: pooled)
--   RespawnTime  seconds (default 20)
--   XPMultiplier XP share for the killers (default 1; 0 = no XP)
--   NoLoot       true = no loot roll (and no veteran blueprint roll)
--   Aggro        a Player it chases at once
--   Group        name; monsters of one Group aggro together (like a wolf pack)
--   Radius       wander radius around the spawn point (default 0: stands still while idle)
--   BrainOpts    any value; the Brain reads it with body:Options() (WorldBossService passes its arena and hooks)
-- Uses pooled models of the same id first. A non-respawning monster goes back to the pool when it dies.
function MonsterService:Spawn(monsterId: string, cframe: any, opts: { [string]: any }?): Model?
	local def = Monsters[monsterId]
	if not def then
		warn("[MonsterService] Spawn: unknown MonsterId " .. tostring(monsterId))
		return nil
	end
	local cf: CFrame
	if typeof(cframe) == "CFrame" then
		cf = cframe
	elseif typeof(cframe) == "Vector3" then
		cf = CFrame.new(cframe)
	else
		warn("[MonsterService] Spawn: cframe must be a CFrame or a Vector3")
		return nil
	end
	local o: { [string]: any } = if type(opts) == "table" then opts else {}
	local look = cf.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local rotation = if flat.Magnitude > 1e-3 then CFrame.lookAt(Vector3.zero, flat.Unit) else CFrame.identity
	local spawn: SpawnPoint = {
		MonsterId = monsterId,
		Center = cf.Position,
		Count = 1,
		Radius = math.max(0, if typeof(o.Radius) == "number" and o.Radius == o.Radius then o.Radius else 0),
		RespawnTime = positive(o.RespawnTime) or DEFAULT_RESPAWN,
	}
	local groupName: string? = if type(o.Group) == "string" and o.Group ~= "" then o.Group else nil
	local pack: Pack? = nil
	if groupName then
		pack = groups[groupName] or { Members = {} }
		groups[groupName] = pack
	end
	local level = positive(o.Level)
	local xpMultiplier = o.XPMultiplier
	local function setup(rec: Monster)
		rec.Spawn = spawn
		rec.Spawned = true
		rec.Respawn = o.Respawn == true
		rec.FixedLevel = if level then math.floor(level) else nil
		rec.HealthOverride = positive(o.MaxHealth)
		rec.XPMultiplier = if typeof(xpMultiplier) == "number" and xpMultiplier >= 0 and xpMultiplier < math.huge
			then xpMultiplier
			else 1
		rec.NoLoot = o.NoLoot == true
		rec.NoSpecial = o.NoSpecial == true
		rec.Leash = positive(o.Leash) or defLeash(def)
		rec.Group = groupName
		rec.HomeRotation = rotation
		rec.BrainOpts = o.BrainOpts
	end

	local rec: Monster? = nil
	local free = pool[monsterId]
	while free and #free > 0 do
		local candidate = table.remove(free) :: Monster
		if not candidate.Removed and not candidate.Alive then
			rec = candidate
			break
		end
	end
	if rec then
		setup(rec)
		rec.Pack = pack
		if pack then
			table.insert(pack.Members, rec)
		end
		activate(rec)
	else
		rec = createMonster(spawn, pack, setup)
	end
	assert(rec, "unreachable")
	if not rec.Alive then
		return nil
	end
	local aggro = o.Aggro
	if typeof(aggro) == "Instance" and aggro:IsA("Player") and aggro.Parent ~= nil then
		rec.Target = aggro
		rec.State = "Chase"
		rec.Awake = true
	end
	return rec.Model
end

-- Removes a living monster with no rewards and no Died signal (boss adds on a wipe, the end of a run).
-- A :Spawn monster goes to the pool for good; a map (MonsterSpawn) monster comes back after its RespawnTime.
-- Also stops a dead respawning :Spawn monster from coming back. Returns true if something was removed.
function MonsterService:Despawn(model: Model): boolean
	local rec = byModel[model]
	if not rec then
		return false
	end
	if not rec.Alive then
		local free = pool[rec.Id]
		if rec.Spawned and rec.Respawn and not (free and table.find(free, rec)) then
			rec.Life += 1 -- cancels the pending respawn
			toPool(rec)
			return true
		end
		return false
	end
	rec.Alive = false
	rec.State = "Dead"
	rec.Token += 1
	rec.Target = nil
	rec.Life += 1
	stopMove(rec)
	clearStatuses(rec)
	table.clear(rec.Contributors)
	table.clear(rec.Support)
	dropBrain(rec)
	rec.Model.Parent = nil
	if rec.Spawned then
		toPool(rec)
	else
		respawnLater(rec)
	end
	return true
end

-- Back to its spawn point and facing at full health: aggro, contributors, statuses and attacks cleared, and a fresh
-- Brain (phase 1; the old Brain's Cleanup despawns its adds). Used for a boss wipe. False if it is not alive.
function MonsterService:Reset(model: Model): boolean
	local rec = byModel[model]
	if not rec or not rec.Alive then
		return false
	end
	rec.Token += 1 -- cancels a wind-up or a charge
	stopMove(rec)
	clearStatuses(rec)
	table.clear(rec.Contributors)
	table.clear(rec.Support)
	rec.State = "Idle"
	rec.StateUntil = 0
	rec.Target = nil
	rec.NextAttackAt = 0
	rec.FleeUntil = 0
	rec.GuardOpenUntil = 0
	setUntargetable(rec, 0)
	fillHealth(rec)
	rec.Model:PivotTo(CFrame.new(rec.Home) * rec.HomeRotation)
	rec.LastFaceAt = os.clock()
	if rec.Def.Brain then
		rec.Awake = true
		startBrain(rec)
	end
	return true
end

-- Sets a living monster's max health and fills it (a boss scaled to the party present at engage).
-- keepFraction = true keeps the current health fraction instead (the world boss top-up for late joiners).
function MonsterService:SetMaxHealth(model: Model, maxHealth: number, keepFraction: boolean?): boolean
	local rec = byModel[model]
	local value = positive(maxHealth)
	if not rec or not rec.Alive or not value then
		return false
	end
	local fraction = if keepFraction and rec.MaxHealth > 0 then math.clamp(rec.Health / rec.MaxHealth, 0, 1) else 1
	rec.MaxHealth = math.max(1, math.floor(value + 0.5))
	rec.Model:SetAttribute("MaxHealth", rec.MaxHealth)
	if keepFraction then
		setHealth(rec, math.max(1, math.floor(rec.MaxHealth * fraction + 0.5))) -- the latch is kept
	else
		fillHealth(rec)
	end
	return true
end

-- Support credit (Slice 7): damage a player prevented (block, parry) or HP they healed on allies, per monster.
-- Passed with the damage in Died; WorldBossService counts both for the contribution rule.
function MonsterService:AddSupport(model: Model, player: Player, amount: number)
	local rec = byModel[model]
	local value = positive(amount)
	if not rec or not rec.Alive or not value then
		return
	end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent == nil then
		return
	end
	rec.Support[player] = (rec.Support[player] or 0) + value
end

-- A heal from `healer` on `ally` (never themself): credited to every living monster that `ally` is fighting (has dealt
-- damage to, given support on, or is targeted by). Bosses count from anywhere (their arena rule decides); a normal
-- monster only when the healer is within SUPPORT_RANGE of it, so a heal in town never credits a far fight.
function MonsterService:CreditAllySupport(healer: Player, ally: Player, amount: number)
	local value = positive(amount)
	if not value or healer == ally then
		return
	end
	local character = healer.Character
	local healerRoot = character and character:FindFirstChild("HumanoidRootPart")
	local healerPos = if healerRoot and healerRoot:IsA("BasePart") then healerRoot.Position else nil
	for _, rec in records do
		if
			rec.Alive
			and rec.Awake
			and (rec.Contributors[ally] ~= nil or rec.Support[ally] ~= nil or rec.Target == ally)
			and (rec.Def.Boss or (healerPos ~= nil and (rec.Root.Position - healerPos).Magnitude <= SUPPORT_RANGE))
		then
			self:AddSupport(rec.Model, healer, value)
		end
	end
end

-- Brain helpers (slice 6) ------------------------------------------------------------
-- A Brain module (Systems/Brains/<def.Brain>) exports new(body) -> brain with brain:Think(now, targets) and an
-- optional brain:Cleanup(). Think runs every AI tick while the monster is alive and not in a wind-up, charge or stun;
-- targets = { { Player, Root } } of living players. The Body below is the only way a Brain touches its monster, so
-- every boss (Ruin Warden, later the Forest Guardian) reuses the same moves.

-- Fields every Brain telegraph carries: Source (the boss model), Attack = params.Name (the move, for the animator)
-- and Sound = params.Sound (a SoundLibrary key for the wind-up), and Weak when it is the post-Break attack.
local function brainInfo(rec: Monster, params: { [string]: any }, payload: { [string]: any }): { [string]: any }
	payload.Source = rec.Model
	if type(params.Name) == "string" then
		payload.Attack = params.Name
	end
	if type(params.Sound) == "string" then
		payload.Sound = params.Sound
	end
	if params.Weak then
		payload.Weak = true
	end
	return payload
end

-- The post-Break attack for Brain moves: returns the wind-up and damage to use and marks params.Weak.
local function brainWeak(rec: Monster, params: { [string]: any }, windUp: number, damage: number): (number, number)
	if not rec.WeakNext then
		return windUp, damage
	end
	rec.WeakNext = false
	params.Weak = true
	return windUp * WEAK_WINDUP_SCALE, damage * WEAK_DAMAGE_SCALE
end

-- Damages every player whose root is in the flat disc. Returns true if one of them parried.
local function hitDisc(rec: Monster, center: Vector3, radius: number, damage: number): boolean
	local parried = false
	local source = rec.Root.Position
	local damageOpts = { Source = rec.Model } -- lets CombatService answer a Counter Strike
	for _, player in Players:GetPlayers() do
		if not rec.Alive then
			break
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local pos = root.Position
			if flatDistance(pos, center) <= radius + PLAYER_RADIUS and math.abs(pos.Y - center.Y) <= VERTICAL_REACH then
				local ok, result = pcall(CombatSvc.DamagePlayer, CombatSvc, player, damage, source, damageOpts)
				if not ok then
					warn("[MonsterService] DamagePlayer failed: " .. tostring(result))
				elseif result == "Parried" then
					parried = true
				end
			end
		end
	end
	return parried
end

-- Telegraphed circle strike. params: Radius, WindUp, Damage; Center (Vector3) or Forward (studs ahead of the root,
-- default 0 = on the monster); Ticks (default 1) hits TickInterval s apart after the wind-up (a Whirlwind);
-- OnDone(completed: boolean). The disc is fixed when the wind-up starts. False if it could not start.
local function circleStrike(rec: Monster, params: { [string]: any }): boolean
	if not rec.Alive or BUSY_STATES[rec.State] then
		return false
	end
	local radius = positive(params.Radius)
	local damage = positive(params.Damage)
	if not radius or not damage then
		return false
	end
	local windUp = positive(params.WindUp) or 0
	windUp, damage = brainWeak(rec, params, windUp, damage)
	local ticks = math.max(1, math.floor(positive(params.Ticks) or 1))
	local interval = positive(params.TickInterval) or 0
	local onDone = params.OnDone
	local onParry = params.OnParry
	local parryPosture = positive(params.ParryPosture) -- a multiple of Posture.Parry (the Bash Combo's 2nd swipe)
	stopMove(rec)
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	local pos = rec.Root.Position
	local center: Vector3 = if typeof(params.Center) == "Vector3"
		then params.Center
		else pos + flatLook(rec.Root) * (if typeof(params.Forward) == "number" then params.Forward else 0)
	center = Vector3.new(center.X, pos.Y, center.Z)
	local ground = center - Vector3.new(0, rec.HalfHeight, 0)
	Net.fireNear(
		"Effect",
		center,
		EFFECT_RADIUS,
		"Telegraph",
		brainInfo(rec, params, { Position = ground, Radius = radius, Duration = windUp })
	)

	local function going(): boolean
		return rec.Alive and rec.Token == token and rec.State == "WindUp"
	end
	task.spawn(function()
		if windUp > 0 then
			task.wait(windUp)
		end
		local completed = true
		if going() and ticks > 1 and interval > 0 then
			-- Keep the area marked while the ticks run, so players see where to stay out.
			Net.fireNear("Effect", center, EFFECT_RADIUS, "Telegraph", brainInfo(rec, params, {
				Position = ground,
				Radius = radius,
				Duration = interval * (ticks - 1),
				Ticking = true, -- the area stays live while the ticks run (no new wind-up)
			}))
		end
		for tick = 1, ticks do
			if tick > 1 then
				task.wait(interval)
			end
			if not going() then
				completed = false
				break
			end
			if hitDisc(rec, center, radius, damage) and rec.Alive then
				if parryPosture and hasPosture(rec) then
					addPosture(rec, (Balance :: any).Posture.Parry * parryPosture)
				else
					parryStun(rec) -- bosses without Posture ignore it
				end
				if type(onParry) == "function" then
					pcall(onParry, tick)
				end
			end
		end
		if going() then
			rec.State = "Chase"
			openGuardAfterAttack(rec)
		end
		if type(onDone) == "function" then
			onDone(completed)
		end
	end)
	return true
end

-- Telegraphed line charge (the boar code). params: Toward (Vector3) or Direction (flat), Length, Width, WindUp,
-- Damage, Speed; OnDone(completed: boolean). The monster turns at once and the line is fixed when the wind-up starts.
local function lineCharge(rec: Monster, params: { [string]: any }): boolean
	if not rec.Alive or BUSY_STATES[rec.State] then
		return false
	end
	local length = positive(params.Length)
	local damage = positive(params.Damage)
	if not length or not damage then
		return false
	end
	local width = positive(params.Width) or rec.BodyRadius * 2
	local windUp = positive(params.WindUp) or 0
	windUp, damage = brainWeak(rec, params, windUp, damage)
	local speed = positive(params.Speed) or (rec.Def.MoveSpeed or 1) * 2
	local onDone = params.OnDone
	local pos = rec.Root.Position
	local direction: Vector3 = flatLook(rec.Root)
	if typeof(params.Direction) == "Vector3" then
		local d = Vector3.new(params.Direction.X, 0, params.Direction.Z)
		if d.Magnitude > 1e-3 then
			direction = d.Unit
		end
	elseif typeof(params.Toward) == "Vector3" then
		local d = Vector3.new(params.Toward.X - pos.X, 0, params.Toward.Z - pos.Z)
		if d.Magnitude > 0.05 then
			direction = d.Unit
		end
	end
	stopMove(rec)
	rec.Model:PivotTo(CFrame.lookAt(pos, pos + direction))
	rec.LastFaceAt = os.clock()
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	Net.fireNear("Effect", pos, EFFECT_RADIUS, "TelegraphLine", brainInfo(rec, params, {
		Position = pos - Vector3.new(0, rec.HalfHeight, 0),
		Direction = direction,
		Length = length + rec.HalfLength,
		Width = width,
		Duration = windUp,
	}))
	task.delay(windUp, function()
		if not rec.Alive or rec.Token ~= token or rec.State ~= "WindUp" then
			if type(onDone) == "function" then
				onDone(false)
			end
			return
		end
		runCharge(rec, {
			Token = token,
			Start = rec.Root.Position,
			Direction = direction,
			Distance = length,
			Speed = speed,
			HalfWidth = width / 2,
			Damage = damage,
			Traveled = 0,
			Hit = {},
			DamageOpts = { Source = rec.Model },
		}, if type(onDone) == "function" then function()
			onDone(true)
		end else nil)
	end)
	return true
end


-- Slice 7 helpers (world boss) ----------------------------------------------------------

-- One monster hit on one player through CombatService. extra may add Unblockable, Unavoidable, Slow.
-- Returns the DamagePlayer result ("Hit", "Blocked", "Parried", "Dodged", ...) or nil on an error.
local function damagePlayerFrom(
	rec: Monster,
	player: Player,
	damage: number,
	from: Vector3,
	extra: { [string]: any }?
): string?
	if rec.PostureBreakUntil > workspace:GetServerTimeNow() then
		return nil -- a Posture Break landed during a Brain's telegraph: the hit no longer comes (GDD 5.4)
	end
	local opts: { [string]: any } = { Source = rec.Model, Heavy = if rec.Def.Boss then true else nil }
	if extra then
		for key, value in extra do
			opts[key] = value
		end
	end
	local ok, result = pcall(CombatSvc.DamagePlayer, CombatSvc, player, damage, from, opts)
	if not ok then
		warn("[MonsterService] DamagePlayer failed: " .. tostring(result))
		return nil
	end
	return result
end

-- Living players with a root, for the area checks below.
local function playerRoots(): { { Player: Player, Root: BasePart } }
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			table.insert(list, { Player = player, Root = root })
		end
	end
	return list
end

-- A flat unit direction from params.Direction or params.Toward, else the monster's look.
local function aimDirection(rec: Monster, params: { [string]: any }): Vector3
	local pos = rec.Root.Position
	if typeof(params.Direction) == "Vector3" then
		local d = Vector3.new(params.Direction.X, 0, params.Direction.Z)
		if d.Magnitude > 1e-3 then
			return d.Unit
		end
	elseif typeof(params.Toward) == "Vector3" then
		local d = Vector3.new(params.Toward.X - pos.X, 0, params.Toward.Z - pos.Z)
		if d.Magnitude > 0.05 then
			return d.Unit
		end
	end
	return flatLook(rec.Root)
end

-- Turns to `direction`, holds a WindUp for `windUp` s, then runs hit() once (if not cancelled) and OnDone(completed).
local function windUpThen(rec: Monster, direction: Vector3, windUp: number, hit: () -> (), onDone: any)
	stopMove(rec)
	local pos = rec.Root.Position
	rec.Model:PivotTo(CFrame.lookAt(pos, pos + direction))
	rec.LastFaceAt = os.clock()
	rec.State = "WindUp"
	rec.Token += 1
	local token = rec.Token
	task.delay(windUp, function()
		local going = rec.Alive and rec.Token == token and rec.State == "WindUp"
		if going then
			rec.State = "Chase"
			openGuardAfterAttack(rec)
			local ok, err = pcall(hit)
			if not ok then
				warn("[MonsterService] boss attack error on " .. rec.Id .. ": " .. tostring(err))
			end
		end
		if type(onDone) == "function" then
			onDone(going)
		end
	end)
end

-- A telegraphed straight strip from the monster: params Direction|Toward, Length, Width, WindUp, Damage,
-- Unblockable?, OnDone(completed). It does not move (the Guardian's Root Slam). Shown with Effect "TelegraphLine".
local function lineStrike(rec: Monster, params: { [string]: any }): boolean
	if not rec.Alive or BUSY_STATES[rec.State] then
		return false
	end
	local length = positive(params.Length)
	local damage = positive(params.Damage)
	if not length or not damage then
		return false
	end
	local width = positive(params.Width) or rec.BodyRadius * 2
	local windUp = positive(params.WindUp) or 0
	windUp, damage = brainWeak(rec, params, windUp, damage)
	local direction = aimDirection(rec, params)
	local start = rec.Root.Position
	local reach = length + rec.HalfLength
	Net.fireNear("Effect", start, EFFECT_RADIUS, "TelegraphLine", brainInfo(rec, params, {
		Position = start - Vector3.new(0, rec.HalfHeight, 0),
		Direction = direction,
		Length = reach,
		Width = width,
		Duration = windUp,
	}))
	local extra = if params.Unblockable then { Unblockable = true } else nil
	windUpThen(rec, direction, windUp, function()
		local parried = false
		for _, target in playerRoots() do
			local offset = target.Root.Position - start
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local t = flat:Dot(direction)
			if
				t >= -PLAYER_RADIUS
				and t <= reach + PLAYER_RADIUS
				and (flat - direction * t).Magnitude <= width / 2 + PLAYER_RADIUS
				and math.abs(offset.Y) <= VERTICAL_REACH + rec.HalfHeight
			then
				if damagePlayerFrom(rec, target.Player, damage, start, extra) == "Parried" then
					parried = true
				end
			end
		end
		if parried and rec.Alive then
			parryStun(rec)
		end
	end, params.OnDone)
	return true
end

-- A telegraphed cone from the monster's front: params Direction|Toward, Range, Angle (full width, degrees), WindUp,
-- Damage, OnDone(completed). Shown with Effect "TelegraphCone" { Position, Direction, Range, Angle, Duration }.
local function coneStrike(rec: Monster, params: { [string]: any }): boolean
	if not rec.Alive or BUSY_STATES[rec.State] then
		return false
	end
	local range = positive(params.Range)
	local damage = positive(params.Damage)
	if not range or not damage then
		return false
	end
	local angle = math.clamp(positive(params.Angle) or 60, 1, 360)
	local windUp = positive(params.WindUp) or 0
	windUp, damage = brainWeak(rec, params, windUp, damage)
	local direction = aimDirection(rec, params)
	local apex = rec.Root.Position + direction * rec.HalfLength
	Net.fireNear("Effect", apex, EFFECT_RADIUS, "TelegraphCone", brainInfo(rec, params, {
		Position = apex - Vector3.new(0, rec.HalfHeight, 0),
		Direction = direction,
		Range = range,
		Angle = angle,
		Duration = windUp,
	}))
	local cosHalf = math.cos(math.rad(angle / 2))
	windUpThen(rec, direction, windUp, function()
		local parried = false
		for _, target in playerRoots() do
			local offset = target.Root.Position - apex
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			local inside = distance <= PLAYER_RADIUS
				or (distance <= range + PLAYER_RADIUS and direction:Dot(flat.Unit) >= cosHalf)
			if inside and math.abs(offset.Y) <= VERTICAL_REACH + rec.HalfHeight then
				if damagePlayerFrom(rec, target.Player, damage, apex, nil) == "Parried" then
					parried = true
				end
			end
		end
		if parried and rec.Alive then
			parryStun(rec)
		end
	end, params.OnDone)
	return true
end

-- An expanding ring from the monster: params StartRadius, EndRadius, Speed, Width, WindUp, Damage, Slow?,
-- OnDone(completed) (after the wind-up; the ring keeps running while the monster acts again). Each player is checked
-- once, when the band passes them: a dodge at that moment goes through it. Effect "RingWave" { Position,
-- StartRadius, EndRadius, Speed, Width, Delay }.
local function ringWave(rec: Monster, params: { [string]: any }): boolean
	if not rec.Alive or BUSY_STATES[rec.State] then
		return false
	end
	local endRadius = positive(params.EndRadius)
	local speed = positive(params.Speed)
	local damage = positive(params.Damage)
	if not endRadius or not speed or not damage then
		return false
	end
	local startRadius = math.min(positive(params.StartRadius) or 0, endRadius)
	local width = positive(params.Width) or 3
	local windUp = positive(params.WindUp) or 0
	windUp, damage = brainWeak(rec, params, windUp, damage)
	local center = rec.Root.Position
	local ground = center - Vector3.new(0, rec.HalfHeight, 0)
	Net.fireNear("Effect", center, EFFECT_RADIUS, "RingWave", brainInfo(rec, params, {
		Position = ground,
		StartRadius = startRadius,
		EndRadius = endRadius,
		Speed = speed,
		Width = width,
		Delay = windUp,
	}))
	local extra = {
		Slow = if type(params.Slow) == "table" then params.Slow else nil,
		Heavy = true,
		Knockback = if typeof(params.Knockback) == "number" then params.Knockback else PLAYER_KNOCK_RING,
	}
	local life = rec.Life
	windUpThen(rec, flatLook(rec.Root), windUp, function()
		task.spawn(function()
			local hit: { [Player]: boolean } = {}
			local started = os.clock()
			local radius = startRadius
			while radius < endRadius + width and rec.Alive and rec.Life == life do
				radius = startRadius + speed * (os.clock() - started)
				local inner, outer = radius - width / 2 - PLAYER_RADIUS, radius + width / 2 + PLAYER_RADIUS
				for _, target in playerRoots() do
					if not hit[target.Player] then
						local pos = target.Root.Position
						local d = flatDistance(pos, center)
						local inBand = d >= inner and d <= outer and d <= endRadius + PLAYER_RADIUS
						if inBand and math.abs(pos.Y - ground.Y) <= VERTICAL_REACH + 3 then
							hit[target.Player] = true
							damagePlayerFrom(rec, target.Player, damage, center, extra)
						end
					end
				end
				task.wait(RING_STEP)
			end
		end)
	end, params.OnDone)
	return true
end

-- One instant area hit: players with MinRadius <= flat distance from Center <= MaxRadius, except those inside a safe
-- spot (params.SafeSpots = { Vector3 }, params.SafeRadius). Unblockable / Unavoidable pass through to DamagePlayer.
-- params.Filter(position) -> boolean, when given, must also be true for a player to be hit.
-- Returns the players hit.
local function damageArea(rec: Monster, params: { [string]: any }): { Player }
	local hitList: { Player } = {}
	local damage = positive(params.Damage)
	local center = params.Center
	if not rec.Alive or not damage or typeof(center) ~= "Vector3" then
		return hitList
	end
	local minRadius = positive(params.MinRadius) or 0
	local maxRadius = positive(params.MaxRadius) or math.huge
	local safeRadius = positive(params.SafeRadius) or 0
	local safe = if type(params.SafeSpots) == "table" then params.SafeSpots else {}
	local extra = {
		Unblockable = params.Unblockable == true,
		Unavoidable = params.Unavoidable == true,
		Heavy = true,
		Knockback = if typeof(params.Knockback) == "number" then params.Knockback else PLAYER_KNOCK_AREA,
	}
	for _, target in playerRoots() do
		local pos = target.Root.Position
		local d = flatDistance(pos, center)
		local inSafe = false
		for _, spot in safe do
			if typeof(spot) == "Vector3" and flatDistance(pos, spot) <= safeRadius + PLAYER_RADIUS then
				inSafe = true
				break
			end
		end
		local filter = params.Filter -- optional (position) -> boolean, e.g. "inside the boss arena"
		if d >= minRadius and d <= maxRadius and not inSafe and (type(filter) ~= "function" or filter(pos)) then
			table.insert(hitList, target.Player)
			damagePlayerFrom(rec, target.Player, damage, center, extra)
		end
	end
	return hitList
end

makeBody = function(rec: Monster): any
	local body: any = { Model = rec.Model, Id = rec.Id, Def = rec.Def }
	-- State
	function body:IsAlive(): boolean
		return rec.Alive
	end
	function body:IsBusy(): boolean
		return BUSY_STATES[rec.State] == true
	end
	function body:Position(): Vector3
		return rec.Root.Position
	end
	function body:GroundPosition(): Vector3
		return rec.Root.Position - Vector3.new(0, rec.HalfHeight, 0)
	end
	function body:Look(): Vector3
		return flatLook(rec.Root)
	end
	function body:Home(): Vector3
		return rec.Home
	end
	function body:HalfLength(): number
		return rec.HalfLength
	end
	function body:Health(): number
		return rec.Health
	end
	function body:MaxHealth(): number
		return rec.MaxHealth
	end
	-- The lowest health fraction since the last fill: damage latches it, heals never raise it (phase thresholds).
	function body:LowestHealthFraction(): number
		return rec.LowestFraction
	end
	function body:Target(): Player?
		return rec.Target
	end
	function body:SetTarget(player: Player?)
		rec.Target = player
		if not BUSY_STATES[rec.State] then
			rec.State = if player then "Chase" else "Idle"
		end
	end
	-- Movement
	function body:Face(point: Vector3, instant: boolean?)
		if instant then
			local pos = rec.Root.Position
			local d = Vector3.new(point.X - pos.X, 0, point.Z - pos.Z)
			if d.Magnitude > 0.05 then
				rec.Model:PivotTo(CFrame.lookAt(pos, pos + d.Unit))
			end
			rec.LastFaceAt = os.clock()
		else
			face(rec, point)
		end
	end
	function body:IsFacing(point: Vector3): boolean
		return facing(rec, point)
	end
	function body:MoveTo(point: Vector3, stopDistance: number?, speed: number?)
		setMove(rec, point, stopDistance or ARRIVE_DISTANCE, speed or rec.Def.MoveSpeed or 0)
	end
	function body:Stop()
		stopMove(rec)
	end
	function body:IsMoving(): boolean
		return rec.MoveTo ~= nil
	end
	-- Attacks
	function body:CircleStrike(params: { [string]: any }): boolean
		return circleStrike(rec, params)
	end
	function body:LineCharge(params: { [string]: any }): boolean
		return lineCharge(rec, params)
	end
	function body:Telegraph(position: Vector3, radius: number, duration: number, name: string?, sound: string?)
		Net.fireNear("Effect", position, EFFECT_RADIUS, "Telegraph", {
			Position = position,
			Radius = radius,
			Duration = duration,
			Source = rec.Model,
			Attack = name,
			Sound = sound,
		})
	end
	-- Self
	function body:ApplyStatus(kind: string, params: { [string]: any }?): boolean
		return rec.Alive and applyStatusTo(rec, kind, params)
	end
	-- A channel (Wrath, Whirlwind) is starting: a Posture Break waits until it ends (seconds from now).
	function body:HoldPostureBreak(seconds: number)
		local hold = positive(seconds)
		if hold then
			rec.PostureHoldUntil = math.max(rec.PostureHoldUntil, os.clock() + hold)
		end
	end
	-- Plan 1.0 boss moments ---------------------------------------------------------------
	-- The intro card: once per life (kept through :Reset, so a retry after a wipe skips it). Untargetable for
	-- `seconds` and Effect "BossIntro" to everyone near. The Brain must not attack meanwhile. True if it played.
	function body:PlayIntro(seconds: number, title: string?, subtitle: string?): boolean
		if not rec.Alive or rec.IntroSeen then
			return false
		end
		rec.IntroSeen = true
		local duration = positive(seconds) or 3
		stopMove(rec)
		setUntargetable(rec, duration)
		Net.fireNear("Effect", rec.Root.Position, BOSS_EFFECT_RADIUS, "BossIntro", {
			Target = rec.Model,
			MonsterId = rec.Id,
			Title = title or rec.Def.Name,
			Subtitle = subtitle,
			Duration = duration,
		})
		return true
	end
	-- Raised Shield: for `seconds`, hits from within `angle` degrees of the front deal (1 - reduction).
	-- Model attribute ShieldUntil (server time) for the guard pose; nil when it drops.
	function body:RaiseShield(seconds: number, reduction: number, angle: number?)
		local duration = positive(seconds)
		if not rec.Alive or not duration then
			return
		end
		rec.ShieldUntil = os.clock() + duration
		rec.ShieldReduction = math.clamp(reduction, 0, 1)
		rec.ShieldAngle = positive(angle) or 60
		local life = rec.Life
		rec.Model:SetAttribute("ShieldUntil", workspace:GetServerTimeNow() + duration)
		task.delay(duration, function()
			if rec.Life == life and os.clock() >= rec.ShieldUntil then
				rec.Model:SetAttribute("ShieldUntil", nil)
			end
		end)
	end
	function body:DropShield()
		rec.ShieldUntil = 0
		rec.Model:SetAttribute("ShieldUntil", nil)
	end
	function body:IsShielded(): boolean
		return os.clock() < rec.ShieldUntil
	end
	-- A boss moment for everyone near (Effect kind with Target = the boss model added), e.g. "BossEnrage".
	function body:Moment(kind: string, payload: { [string]: any }?)
		local data = if payload then table.clone(payload) else {}
		data.Target = rec.Model
		data.MonsterId = rec.Id
		Net.fireNear("Effect", rec.Root.Position, BOSS_EFFECT_RADIUS, kind, data)
	end
	-- A ring telegraph: danger between inner and outer radius (Effect "TelegraphRing"), for the Warden's Last Stand.
	function body:TelegraphRing(position: Vector3, inner: number, outer: number, duration: number, name: string?)
		Net.fireNear("Effect", position, BOSS_EFFECT_RADIUS, "TelegraphRing", {
			Position = position,
			InnerRadius = inner,
			OuterRadius = outer,
			Duration = duration,
			Source = rec.Model,
			Attack = name,
		})
	end
	function body:SetUntargetable(seconds: number)
		if rec.Alive then
			setUntargetable(rec, seconds)
		end
	end
	function body:IsUntargetable(): boolean
		return os.clock() < rec.UntargetableUntil
	end
	function body:SetAttribute(name: string, value: any)
		rec.Model:SetAttribute(name, value)
	end
	-- Other monsters (adds)
	function body:Spawn(monsterId: string, cframe: any, opts: { [string]: any }?): Model?
		return MonsterService:Spawn(monsterId, cframe, opts)
	end
	function body:Despawn(model: Model): boolean
		return MonsterService:Despawn(model)
	end
	function body:IsMonsterAlive(model: Model): boolean
		local other = byModel[model]
		return other ~= nil and other.Alive
	end
	-- Slice 7 (world boss)
	function body:Options(): any
		return rec.BrainOpts
	end
	function body:LineStrike(params: { [string]: any }): boolean
		return lineStrike(rec, params)
	end
	function body:ConeStrike(params: { [string]: any }): boolean
		return coneStrike(rec, params)
	end
	function body:RingWave(params: { [string]: any }): boolean
		return ringWave(rec, params)
	end
	function body:DamageArea(params: { [string]: any }): { Player }
		return damageArea(rec, params)
	end
	function body:DamagePlayer(player: Player, damage: number, opts: { [string]: any }?): string?
		local amount = positive(damage)
		if not rec.Alive or not amount then
			return nil
		end
		local result = damagePlayerFrom(rec, player, amount, rec.Root.Position, opts)
		if result == "Parried" then
			parryStun(rec) -- a parried Brain attack fills the boss's Posture
		end
		return result
	end
	-- Heals itself (capped at MaxHealth) and shows a green number. Returns the HP restored.
	function body:Heal(amount: number): number
		local value = positive(amount)
		if not rec.Alive or not value or rec.Health >= rec.MaxHealth then
			return 0
		end
		local before = rec.Health
		setHealth(rec, math.min(rec.MaxHealth, rec.Health + math.floor(value + 0.5)))
		local restored = rec.Health - before
		if restored > 0 then
			local pos = rec.Root.Position + Vector3.new(0, rec.HalfHeight, 0)
			Net.fireNear("Effect", pos, EFFECT_RADIUS, "Hit", { Position = pos, Amount = restored, Heal = true })
		end
		return restored
	end
	-- A beam between two models (a sprout's Sap link). The client ends it early when either model is gone.
	function body:Tether(from: Model, to: Model, duration: number, kind: string?)
		Net.fireNear("Effect", rec.Root.Position, EFFECT_RADIUS, "Tether", {
			From = from,
			To = to,
			Duration = positive(duration) or 1,
			Kind = kind,
		})
	end
	function body:SafeZones(positions: { Vector3 }, radius: number, duration: number, name: string?, sound: string?)
		Net.fireNear("Effect", rec.Root.Position, EFFECT_RADIUS, "SafeZone", {
			Positions = positions,
			Radius = radius,
			Duration = duration,
			Source = rec.Model,
			Attack = name,
			Sound = sound,
		})
	end
	function body:ResetTo(home: boolean)
		if home and rec.Alive then
			stopMove(rec)
			rec.Model:PivotTo(CFrame.new(rec.Home) * rec.HomeRotation)
			rec.LastFaceAt = os.clock()
		end
	end
	return body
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
	-- Big zones (40-60 markers, a few hundred monsters): build them over several frames so Start never hitches.
	local markers = CollectionService:GetTagged("MonsterSpawn")
	task.spawn(function()
		for index, marker in markers do
			setupMarker(marker)
			if index % MARKERS_PER_FRAME == 0 then
				task.wait()
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal("MonsterSpawn"):Connect(setupMarker)

	if #markers == 0 and PlaceConfig.DevSpawnsIfEmpty then
		warn("[MonsterService] no MonsterSpawn markers; using dev spawns near the origin")
		for _, spawn in DEV_SPAWNS do
			addSpawn(table.clone(spawn))
		end
	end

	RunService.Heartbeat:Connect(moveStep)
	-- Posture drains on bars that stopped filling (4 Hz is plenty for a bar).
	task.spawn(function()
		local POSTURE_TICK = 0.25
		while true do
			task.wait(POSTURE_TICK)
			local ok, err = pcall(decayPosture, POSTURE_TICK)
			if not ok then
				warn("[MonsterService] Posture decay failed: " .. tostring(err))
			end
		end
	end)

	task.spawn(function()
		while true do
			local ok, err = pcall(updatePopulation)
			if not ok then
				warn("[MonsterService] population check failed: " .. tostring(err))
			end
			task.wait(POPULATION_CHECK)
		end
	end)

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
