--!strict
-- Forest Guardian, the hub world boss (GDD 9.4; B-combat-monsters-loot.md "Forest Guardian design"; numbers in
-- Data/WorldBosses.forest_guardian). A Brain for MonsterService: it touches its monster only through the Body handle.
-- WorldBossService spawns it and hands over its arena and hooks through Spawn opts.BrainOpts (body:Options()):
--   Center (ground Vector3), Radius, InArena(point) -> bool, IsEngaged() -> bool, Participants() -> number,
--   SproutPoints() -> { Vector3 }, SetThornWall(raised, seconds), Announce(event), Root(player, s), ClearRoot(player).
--
-- Dormant (spawned, not engaged): untargetable at home. WorldBossService engages it when a player stays in the arena.
-- Phase 1 (100-70 %): Root Slam (line), Thorn Volley (cone), Stomp if in reach; sprouts rise at engage and heal it
--   (Sap link, HealPerSecond of MaxHealth per living sprout).
-- At 70 %: a roar (untargetable), a new sprout wave, phase 2: Root Prison every Every s on a random player (never the
--   current target when there are 2+), Spore Ring every Every s, plus the phase 1 pattern.
-- At 35 %: a roar, a last sprout wave, phase 3: the Thorn Wall rises (outside its radius hurts every second after the
--   warning) and Wrath of the Forest every Every s: a channel with glowing safe spots, then Exposed (Stun + Mark).
-- Plan 1.0 (B-boss-review.md, approved 2026-12-23):
--   Intro: on engage, a 3 s name card (body:PlayIntro), untargetable, no attacks or sprouts; skipped after a reset.
--   Root Prison escape: the prisoner taps (remote RootStruggle "Tap") or holds ("Hold" / "Release"); Struggle.Taps
--     accepted taps free them (TapGap s apart, a hold counts one per HoldGap s). Player attribute RootStruggle 0..1.
--   Thorn wall step 2 at ThornWall.Step2.AtHealth: the wall moves in to Step2.Radius after the same warning.
--   Soft enrage after Enrage.After s from engage: attacks and timers Enrage.Speed times faster (wind-ups unchanged).
--   Every telegraph carries Attack (the move name) and Sound (a SoundLibrary key).
-- Only players inside the arena are targets; with none it walks home (WorldBossService resets it after ResetDelay).
-- Model attributes: Phase (1..3), ExposedUntil (server time), BrainSpawnsAdds = true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local WorldBosses = require(DataFolder:WaitForChild("WorldBosses")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any

local DEFAULT_CONFIG = WorldBosses.forest_guardian

-- Plan 1.0 tuning: Data/WorldBosses.forest_guardian overrides these once the shared patch lands.
local DEFAULT_INTRO = { Time = 3, Title = "Forest Guardian", Subtitle = "Heart of the Whispering Wood" }
local DEFAULT_ENRAGE = { After = 480, Speed = 1.15 }
local DEFAULT_STRUGGLE = { Taps = 6, TapGap = 0.3, HoldGap = 0.5 }
local DEFAULT_WALL_STEP = { AtHealth = 0.15, Radius = 24 }

-- Tuning that is not in Data yet.
local ROAR_TIME = 2 -- seconds untargetable during a phase roar
local DORMANT_HOLD = 1e6 -- body:SetUntargetable this long = until cleared (MonsterService UNTARGETABLE_HOLD)
local SPROUT_GROUP = "forest_guardian_sprouts"
local SPROUT_MARK_RADIUS = 3
local SPROUT_RING_RADIUS = 22 -- fallback ring around the centre without GuardianSproutPoint parts
local SPROUT_TETHER_TIME = 600 -- the client ends a tether as soon as either model is gone
local HEAL_INTERVAL = 1 -- seconds between Sap heals
local WALL_TICK = 1 -- seconds between thorn-wall damage ticks
local AREA_SLACK = 10 -- area attacks reach this far past the arena radius (the elder band is no hiding place)
local STOMP_RADIUS = 9
local SLAM_RANGE_SCALE = 0.9 -- Root Slam is used when the target is within this share of its Length
local CLOSE_IN = 12 -- studs from the target the boss walks to between attacks
local HOME_SLACK = 3
local PHASE2_FIRST_PRISON = 6 -- seconds after the phase 2 roar
local PHASE2_FIRST_RING = 10
local PHASE3_FIRST_WRATH = 4 -- seconds after the wall warning ends
local SAFE_SPOT_GAP = 3 -- studs between safe spot edges
local SAFE_SPOT_TRIES = 40

type Target = { Player: Player, Root: BasePart }
type RootHold = { Model: Model?, CrushAt: number, Taps: number, LastTap: number, Holding: boolean }

local Brain = {}
Brain.__index = Brain

local rng = Random.new()
local activeBrains: { [any]: boolean } = {} -- living Guardian brains, for the RootStruggle remote
local struggleBound = false

local function flatDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function shuffle<T>(list: { T })
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function Brain.new(body: any)
	local opts = body:Options()
	local hooks: { [string]: any } = if type(opts) == "table" then opts else {}
	local self = setmetatable({
		Body = body,
		Hooks = hooks,
		Config = hooks.Config or DEFAULT_CONFIG,
		Center = if typeof(hooks.Center) == "Vector3" then hooks.Center else body:GroundPosition(),
		Radius = if type(hooks.Radius) == "number" then hooks.Radius else 50,
		Phase = 1,
		Engaged = false,
		Dormant = false,
		Busy = false, -- roars and the Wrath channel
		Dead = false,
		Step = 0, -- Root Slam, Thorn Volley, Stomp
		NextAttackAt = 0,
		NextPrisonAt = math.huge,
		NextRingAt = math.huge,
		NextWrathAt = math.huge,
		WallActiveAt = math.huge,
		NextWallTick = 0,
		NextHealAt = 0,
		Waves = {} :: { [number]: boolean },
		Sprouts = {} :: { Model },
		Roots = {} :: { [Player]: RootHold },
		EngagedAt = 0, -- os.clock()
		Enraged = false,
		WallRadius = 0, -- the wall's current damage radius (set when it rises)
		WallStepDone = false,
		WallStepAt = math.huge, -- os.clock(): the inner wall starts hurting
	}, Brain)
	local config = self.Config
	self.Intro = config.Intro or DEFAULT_INTRO
	self.Enrage = config.Enrage or DEFAULT_ENRAGE
	self.Struggle = (config.RootPrison and config.RootPrison.Struggle) or DEFAULT_STRUGGLE
	self.WallStep = (config.ThornWall and config.ThornWall.Step2) or DEFAULT_WALL_STEP
	self.WallRadius = config.ThornWall.Radius
	body:SetAttribute("Phase", 1)
	body:SetAttribute("ExposedUntil", nil)
	body:SetAttribute("BrainSpawnsAdds", true)
	body:SetAttribute("Enraged", nil)
	activeBrains[self] = true
	Brain.BindStruggle()
	return self
end

-- RootStruggle(action): "Tap" | "Hold" | "Release" from a rooted player. Bound once, when the remote exists.
function Brain.BindStruggle()
	if struggleBound then
		return
	end
	struggleBound = true
	local ok, err = pcall(Net.on, "RootStruggle", function(player: Player, action: string)
		for brain in activeBrains do
			if brain.Roots[player] then
				brain:OnStruggle(player, action)
			end
		end
	end)
	if not ok then
		warn("[ForestGuardian] RootStruggle remote missing, the solo escape is off: " .. tostring(err))
	end
end

-- Hooks -------------------------------------------------------------------------------

function Brain:Hook(name: string, ...: any): any
	local fn = self.Hooks[name]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, result = pcall(fn, ...)
	if not ok then
		warn("[ForestGuardian] hook " .. name .. " failed: " .. tostring(result))
		return nil
	end
	return result
end

function Brain:InArena(point: Vector3): boolean
	local result = self:Hook("InArena", point)
	if result == nil then
		return flatDistance(point, self.Center) <= self.Radius
	end
	return result == true
end

function Brain:Participants(): number
	local n = self:Hook("Participants")
	return if type(n) == "number" then n else #Players:GetPlayers()
end

-- Sprouts -----------------------------------------------------------------------------

function Brain:AliveSprouts(): number
	local body = self.Body
	local alive: { Model } = {}
	for _, model in self.Sprouts do
		if body:IsMonsterAlive(model) then
			table.insert(alive, model)
		end
	end
	self.Sprouts = alive
	return #alive
end

function Brain:SproutPoints(count: number): { Vector3 }
	local bases: { Vector3 } = {}
	local given = self:Hook("SproutPoints")
	if type(given) == "table" then
		for _, point in given do
			if typeof(point) == "Vector3" then
				table.insert(bases, point)
			end
		end
	end
	if #bases == 0 then
		for i = 1, count do
			local angle = (i - 1) / count * 2 * math.pi
			table.insert(bases, self.Center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * SPROUT_RING_RADIUS)
		end
	end
	shuffle(bases)
	local points: { Vector3 } = {}
	for i = 1, count do
		local base = bases[(i - 1) % #bases + 1]
		local round = (i - 1) // #bases
		if round > 0 then
			local angle = rng:NextNumber(0, 2 * math.pi)
			base += Vector3.new(math.cos(angle), 0, math.sin(angle)) * 3 * round
		end
		table.insert(points, base)
	end
	return points
end

-- A sprout wave: telegraphs at the sprout points, then the sprouts rise, each tethered to the boss (Sap link).
-- Base (+1 per PerParticipants beyond 2) per wave, never more than Max alive at once.
function Brain:SproutWave(inside: { Target })
	local body = self.Body
	local config = self.Config.Sprouts
	local extra = math.max(0, self:Participants() - 2)
	-- Max caps the sprouts alive at once: a wave only tops the living ones up to it.
	local count = math.min(config.Base + extra // math.max(1, config.PerParticipants), config.Max - self:AliveSprouts())
	if count <= 0 then
		return
	end
	local points = self:SproutPoints(count)
	for _, point in points do
		body:Telegraph(point, SPROUT_MARK_RADIUS, config.Telegraph, "SproutWave", "GuardianSprouts")
	end
	task.delay(config.Telegraph, function()
		if self.Dead or not body:IsAlive() then
			return
		end
		local center = self.Center
		for i, point in points do
			local aggro = if #inside > 0 then inside[(i - 1) % #inside + 1].Player else nil
			local facing = CFrame.lookAt(point, Vector3.new(center.X, point.Y, center.Z))
			local model = body:Spawn(config.MonsterId, facing, {
				Level = config.Level,
				XPMultiplier = 0,
				NoLoot = true,
				Respawn = false,
				Leash = self.Radius,
				Group = SPROUT_GROUP,
				Aggro = aggro,
			})
			if model then
				table.insert(self.Sprouts, model)
				body:Tether(model, body.Model, SPROUT_TETHER_TIME, "Sap")
			end
		end
	end)
end

-- Sap link: every HEAL_INTERVAL the boss heals HealPerSecond of its MaxHealth per living sprout.
function Brain:SapHeal(now: number)
	if now < self.NextHealAt then
		return
	end
	self.NextHealAt = now + HEAL_INTERVAL
	local alive = self:AliveSprouts()
	if alive > 0 then
		local body = self.Body
		body:Heal(alive * self.Config.Sprouts.HealPerSecond * body:MaxHealth() * HEAL_INTERVAL)
	end
end

-- Root Prison ----------------------------------------------------------------------------

function Brain:ReleaseRoot(player: Player, hold: RootHold)
	self.Roots[player] = nil
	if player.Parent ~= nil then
		player:SetAttribute("RootStruggle", nil)
	end
	local model = hold.Model
	if model and self.Body:IsMonsterAlive(model) then
		self.Body:Despawn(model)
	end
	self:Hook("ClearRoot", player)
end

-- One struggle step for a rooted player (rate-limited here, on the server). Enough of them break the roots.
function Brain:AddStruggle(player: Player, hold: RootHold, now: number)
	local struggle = self.Struggle
	hold.Taps += 1
	hold.LastTap = now
	player:SetAttribute("RootStruggle", math.min(1, hold.Taps / struggle.Taps))
	if hold.Taps >= struggle.Taps then
		self:ReleaseRoot(player, hold) -- despawns the roots: free
	end
end

function Brain:OnStruggle(player: Player, action: string)
	local hold = self.Roots[player]
	if not hold or self.Dead then
		return
	end
	local now = os.clock()
	if action == "Tap" then
		if now - hold.LastTap >= self.Struggle.TapGap then
			self:AddStruggle(player, hold, now)
		end
	elseif action == "Hold" then
		hold.Holding = true
	elseif action == "Release" then
		hold.Holding = false
	end
end

-- Broken roots free their prisoner; unbroken ones Crush when the time is up.
function Brain:TickRoots(now: number)
	local body = self.Body
	local config = self.Config.RootPrison
	for player, hold in self.Roots do
		local model = hold.Model
		if hold.Holding and model and now - hold.LastTap >= self.Struggle.HoldGap then
			self:AddStruggle(player, hold, now) -- holding the button: the accessible, slower way out
		end
		if not self.Roots[player] then
			continue -- freed just now
		end
		if player.Parent == nil or not rootOf(player) or not (model and body:IsMonsterAlive(model)) then
			self:ReleaseRoot(player, hold) -- gone, or the roots broke: the prison ends early
		elseif now >= hold.CrushAt then
			self:ReleaseRoot(player, hold)
			body:DamagePlayer(player, config.CrushDamage, { Unblockable = true, Unavoidable = true })
		end
	end
end

function Brain:RootPrison(now: number, inside: { Target })
	local config = self.Config.RootPrison
	self.NextPrisonAt = now + config.Every / self:Pace()
	local current = self.Body:Target()
	local pool: { Target } = {}
	for _, target in inside do
		if not self.Roots[target.Player] and (#inside < 2 or target.Player ~= current) then
			table.insert(pool, target)
		end
	end
	if #pool == 0 then
		return
	end
	local victim = pool[rng:NextInteger(1, #pool)]
	local player = victim.Player
	local spot = victim.Root.Position
	local ground = Vector3.new(spot.X, self.Center.Y, spot.Z)
	local body = self.Body
	body:Telegraph(ground, config.Radius, config.WindUp, "RootPrison", "GuardianPrison")
	task.delay(config.WindUp, function()
		if self.Dead or not body:IsAlive() or self.Roots[player] then
			return
		end
		local root = rootOf(player)
		if not root or flatDistance(root.Position, spot) > config.Radius + 1 then
			return -- dodged out of the disc
		end
		local hold: RootHold = {
			Model = nil,
			CrushAt = os.clock() + config.Duration,
			Taps = 0,
			LastTap = 0,
			Holding = false,
		}
		self.Roots[player] = hold
		player:SetAttribute("RootStruggle", 0)
		self:Hook("Root", player, config.Duration)
		local at = root.Position
		hold.Model = body:Spawn(config.Monster, CFrame.new(at.X, self.Center.Y, at.Z), {
			Level = 20,
			XPMultiplier = 0,
			NoLoot = true,
			Respawn = false,
		})
		if not hold.Model then
			self:ReleaseRoot(player, hold) -- no roots to break: no prison
		end
	end)
end

-- Attacks ------------------------------------------------------------------------------

-- 1, or Enrage.Speed once enraged.
function Brain:Pace(): number
	return if self.Enraged then self.Enrage.Speed else 1
end

function Brain:AttackGap(): number
	local attack = self.Body.Def.Attack
	return (if attack and attack.Cooldown then attack.Cooldown else 2.5) / self:Pace()
end

function Brain:AttackDone()
	if not self.Dead then
		self.NextAttackAt = os.clock() + self:AttackGap()
	end
end

function Brain:Started(ok: boolean): boolean
	if ok then
		self.NextAttackAt = math.huge -- set again by AttackDone
	end
	return ok
end

function Brain:RootSlam(targetPosition: Vector3): boolean
	local slam = self.Config.RootSlam
	return self:Started(self.Body:LineStrike({
		Toward = targetPosition,
		Length = slam.Length,
		Width = slam.Width,
		WindUp = slam.WindUp,
		Damage = slam.Damage,
		Name = "RootSlam",
		Sound = "GuardianRootSlam",
		OnDone = function()
			self:AttackDone()
		end,
	}))
end

function Brain:ThornVolley(targetPosition: Vector3): boolean
	local volley = self.Config.ThornVolley
	return self:Started(self.Body:ConeStrike({
		Toward = targetPosition,
		Range = volley.Range,
		Angle = volley.Angle,
		WindUp = volley.WindUp,
		Damage = volley.Damage,
		Name = "ThornVolley",
		Sound = "GuardianVolley",
		OnDone = function()
			self:AttackDone()
		end,
	}))
end

function Brain:Stomp(): boolean
	local attack = self.Body.Def.Attack
	return self:Started(self.Body:CircleStrike({
		Forward = self.Body:HalfLength() + STOMP_RADIUS * 0.5,
		Radius = STOMP_RADIUS,
		WindUp = attack.WindUp,
		Damage = attack.Damage,
		Name = "Stomp",
		Sound = "GuardianStomp",
		OnDone = function()
			self:AttackDone()
		end,
	}))
end

function Brain:SporeRing(now: number): boolean
	local ring = self.Config.SporeRing
	local ok = self:Started(self.Body:RingWave({
		StartRadius = ring.StartRadius,
		EndRadius = ring.EndRadius,
		Speed = ring.Speed,
		Width = ring.Width,
		WindUp = ring.WindUp,
		Damage = ring.Damage,
		Slow = ring.Slow,
		Name = "SporeRing",
		Sound = "GuardianSporeRing",
		OnDone = function()
			self:AttackDone()
		end,
	}))
	if ok then
		self.NextRingAt = now + ring.Every / self:Pace()
	end
	return ok
end

-- Safe spots for Wrath: random points inside the thorn wall, apart from each other.
function Brain:SafeSpots(count: number): { Vector3 }
	local wrath = self.Config.Wrath
	-- Inside the wall as it will stand (the inner ring once its step has started).
	local wallRadius = if self.WallStepDone then self.WallStep.Radius else self.Config.ThornWall.Radius
	local limit = math.max(0, wallRadius - wrath.SafeRadius - 2)
	local spots: { Vector3 } = {}
	local tries = 0
	while #spots < count and tries < SAFE_SPOT_TRIES do
		tries += 1
		local angle = rng:NextNumber(0, 2 * math.pi)
		local r = limit * math.sqrt(rng:NextNumber(0.15, 1))
		local point = self.Center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
		local clear = true
		for _, other in spots do
			if flatDistance(point, other) < wrath.SafeRadius * 2 + SAFE_SPOT_GAP then
				clear = false
				break
			end
		end
		if clear then
			table.insert(spots, point)
		end
	end
	return spots
end

-- Wrath of the Forest: a channel with safe spots, an arena-wide hit outside them, then Exposed.
function Brain:Wrath(now: number)
	local body = self.Body
	local wrath = self.Config.Wrath
	self.NextWrathAt = now + wrath.Every / self:Pace()
	local participants = self:Participants()
	local count = math.min(wrath.SafeMax, wrath.SafeBase + participants // math.max(1, wrath.SafePerParticipants))
	local spots = self:SafeSpots(count)
	self.Busy = true
	body:Stop()
	if type(body.HoldPostureBreak) == "function" then
		body:HoldPostureBreak(wrath.WindUp + 0.1) -- a Posture Break waits for the channel to end
	end
	body:SafeZones(spots, wrath.SafeRadius, wrath.WindUp, "Wrath", "GuardianWrath")
	task.delay(wrath.WindUp, function()
		self.Busy = false
		if self.Dead or not body:IsAlive() then
			return
		end
		body:DamageArea({
			Center = self.Center,
			MaxRadius = self.Radius + AREA_SLACK,
			SafeSpots = spots,
			SafeRadius = wrath.SafeRadius,
			Damage = wrath.Damage,
			Unblockable = true,
			Unavoidable = true,
		})
		body:ApplyStatus("Stun", { Duration = wrath.ExposedTime })
		body:ApplyStatus("Mark", { Bonus = wrath.ExposedBonus, Duration = wrath.ExposedTime })
		body:SetAttribute("ExposedUntil", workspace:GetServerTimeNow() + wrath.ExposedTime)
		self:AttackDone()
	end)
end

-- Phases ------------------------------------------------------------------------------

function Brain:Roar(after: () -> ())
	local body = self.Body
	self.Busy = true
	body:Stop()
	body:SetUntargetable(ROAR_TIME)
	task.delay(ROAR_TIME, function()
		self.Busy = false
		if not self.Dead and body:IsAlive() then
			after()
		end
	end)
end

-- Health thresholds: sprout waves (Sprouts.AtHealth) and the phase changes (Phases). True if a roar started.
function Brain:CheckThresholds(_now: number, inside: { Target }): boolean
	local body = self.Body
	local config = self.Config
	-- The lowest fraction so far, not the current one: a threshold crossed by damage stays crossed even if the
	-- sprouts heal the boss back above it before this tick (playtest: 34 % healed to 45 % kept phase 2).
	local ratio = body:LowestHealthFraction()
	local newPhase = self.Phase
	for i, at in config.Phases do
		if ratio <= at and newPhase < i + 1 then
			newPhase = i + 1
		end
	end
	local wave: number? = nil
	for index, at in config.Sprouts.AtHealth do
		if not self.Waves[index] and ratio <= at then
			self.Waves[index] = true
			wave = index
		end
	end
	if newPhase > self.Phase then
		self.Phase = newPhase
		body:SetAttribute("Phase", newPhase)
		local wall = config.ThornWall
		self:Roar(function()
			local t = os.clock()
			if newPhase >= 2 and self.NextPrisonAt == math.huge then
				self.NextPrisonAt = t + PHASE2_FIRST_PRISON
				self.NextRingAt = t + PHASE2_FIRST_RING
			end
			if newPhase >= 3 and self.WallActiveAt == math.huge then
				self:Hook("Announce", "Wall")
				self:Hook("SetThornWall", true, wall.RaiseTime)
				self.WallActiveAt = t + wall.Warning
				self.NextWrathAt = t + wall.Warning + PHASE3_FIRST_WRATH
			end
			if wave then
				self:SproutWave(inside)
			end
		end)
		return true
	end
	if wave then
		self:SproutWave(inside)
	end
	return false
end

-- Plan 1.0 moments ----------------------------------------------------------------------

-- The second wall step: the ring moves in to WallStep.Radius (never below 24, so a full server fits), with the
-- same warning before it hurts. WorldBossService slides the wall parts inward.
function Brain:CheckWallStep(now: number)
	if self.WallStepDone or self.WallActiveAt == math.huge then
		return
	end
	if self.Body:LowestHealthFraction() > self.WallStep.AtHealth then
		return
	end
	local wall = self.Config.ThornWall
	local radius = math.max(24, self.WallStep.Radius)
	if radius >= wall.Radius then
		self.WallStepDone = true
		return
	end
	self.WallStepDone = true
	self:Hook("Announce", "Wall2")
	self:Hook("SetThornWall", true, wall.RaiseTime, wall.Radius - radius)
	self.WallStepAt = now + wall.Warning
end

function Brain:CheckEnrage(now: number)
	if not self.Enraged and now - self.EngagedAt >= self.Enrage.After then
		self.Enraged = true
		self.Body:SetAttribute("Enraged", true)
		self.Body:Moment("BossEnrage", { Text = "The forest's patience ends!" })
		self:Hook("Announce", "Enrage")
	end
end

-- Think -------------------------------------------------------------------------------

function Brain:Think(now: number, targets: { Target })
	if self.Dead then
		return
	end
	local body = self.Body

	-- Dormant until WorldBossService engages the fight: untargetable at home.
	if not self.Engaged then
		if self:Hook("IsEngaged") == true then
			self.Engaged = true
			self.Dormant = false
			self.EngagedAt = now
			body:SetUntargetable(0)
			self.NextAttackAt = now + 1
			local intro = self.Intro
			if body:PlayIntro(intro.Time, intro.Title, intro.Subtitle) then
				-- No attacks, sprouts or roots while the card is up (players must not be hit during it).
				self.Busy = true
				task.delay(intro.Time, function()
					self.Busy = false
					self.NextAttackAt = os.clock() + 1
				end)
				return
			end
		else
			if not self.Dormant then
				self.Dormant = true
				body:SetUntargetable(DORMANT_HOLD)
				body:ResetTo(true)
			end
			return
		end
	end

	self:TickRoots(now)
	self:SapHeal(now)
	if self.Busy then
		return
	end

	local inside: { Target } = {}
	for _, target in targets do
		if self:InArena(target.Root.Position) then
			table.insert(inside, target)
		end
	end
	if self:CheckThresholds(now, inside) then
		return
	end
	self:CheckEnrage(now)
	self:CheckWallStep(now)
	if now >= self.WallStepAt then
		self.WallRadius = math.max(24, self.WallStep.Radius)
	end

	-- Thorn wall: everyone outside its radius (inside the glade) is hurt every tick once the warning is over.
	if now >= self.WallActiveAt and now >= self.NextWallTick then
		self.NextWallTick = now + WALL_TICK
		local wall = self.Config.ThornWall
		body:DamageArea({
			Center = self.Center,
			MinRadius = self.WallRadius,
			MaxRadius = self.Radius + AREA_SLACK,
			Damage = wall.DamagePerSecond * WALL_TICK,
			Unblockable = true,
			Unavoidable = true,
		})
	end

	local pos = body:Position()
	if #inside == 0 then
		body:SetTarget(nil)
		local home = body:Home()
		if flatDistance(pos, home) > HOME_SLACK then
			body:MoveTo(home, 1)
		else
			body:Stop()
		end
		return
	end

	if self.Phase >= 2 and now >= self.NextPrisonAt then
		self:RootPrison(now, inside)
	end

	-- Keep the current target while it is inside, else take the nearest.
	local current: Player? = body:Target()
	local target: Target? = nil
	local nearestDistance = math.huge
	for _, candidate in inside do
		if candidate.Player == current then
			target = candidate
			break
		end
		local distance = flatDistance(candidate.Root.Position, pos)
		if distance < nearestDistance then
			target, nearestDistance = candidate, distance
		end
	end
	assert(target, "unreachable")
	if target.Player ~= current then
		body:SetTarget(target.Player)
	end
	local targetPosition = target.Root.Position
	local distance = flatDistance(targetPosition, pos)

	if now >= self.NextAttackAt then
		if self.Phase >= 3 and now >= self.NextWrathAt then
			self:Wrath(now)
			return
		end
		if self.Phase >= 2 and now >= self.NextRingAt and self:SporeRing(now) then
			return
		end
		local stompReach = body:HalfLength() + STOMP_RADIUS
		local step = self.Step % 3
		if step == 2 and distance > stompReach then
			self.Step += 1 -- no Stomp out of reach
			step = 0
		end
		local volleyReach = body:HalfLength() + self.Config.ThornVolley.Range
		local slamReach = self.Config.RootSlam.Length * SLAM_RANGE_SCALE
		local started = false
		if step == 0 and distance <= slamReach then
			started = self:RootSlam(targetPosition)
		elseif step == 1 and distance <= volleyReach then
			started = self:ThornVolley(targetPosition)
		elseif step == 2 then
			body:Face(targetPosition)
			started = body:IsFacing(targetPosition) and self:Stomp()
		end
		if started then
			self.Step += 1
			return
		end
	end

	-- Between attacks: close in and turn to the target.
	if distance > CLOSE_IN then
		body:MoveTo(targetPosition, CLOSE_IN)
	else
		body:Stop()
		body:Face(targetPosition)
	end
end

-- Called by MonsterService on death, :Despawn and :Reset: sprouts and roots go with the boss, the wall goes down.
function Brain:Cleanup()
	self.Dead = true
	activeBrains[self] = nil
	local body = self.Body
	for _, model in self.Sprouts do
		if body:IsMonsterAlive(model) then
			body:Despawn(model)
		end
	end
	table.clear(self.Sprouts)
	for player, hold in self.Roots do
		self:ReleaseRoot(player, hold)
	end
	if self.WallActiveAt ~= math.huge then
		self:Hook("SetThornWall", false, self.Config.ThornWall.RaiseTime)
	end
end

return Brain
