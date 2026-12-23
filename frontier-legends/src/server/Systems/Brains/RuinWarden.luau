--!strict
-- Ruin Warden, the Ancient Ruins boss (GDD 9.3; I-dungeon.md 4.4; numbers in Data/Dungeons.ancient_ruins.Boss).
-- A Brain for MonsterService: it touches its monster only through the Body handle (see MonsterService makeBody),
-- so the Forest Guardian can be written the same way.
--
-- Phase 1 (100-50 %): Shield Slam, Shield Slam, Shield Rush (at the farthest player), 2.5 s between attacks.
--   A target that stays out of Slam reach for KITE_RUSH_TIME gets a Rush early.
-- At 50 %: Call of the Ruins (untargetable roar, a telegraph at each add point, then 1 + players skeletons with no
--   XP or loot), and phase 2. At 25 %: a second Call, only if fewer than 2 adds are alive.
-- Phase 2: Whirlwind every Every s (3 ticks around the boss), then Exposed: stunned ExposedTime s and taking
--   ExposedBonus more damage (Stun + Mark on itself). Slam / Rush in between.
-- Plan 1.0 (B-boss-review.md, approved 2026-12-23):
--   Intro: the first time a player is in the arena, a 3 s name card (body:PlayIntro), untargetable and not
--     attacking; a retry after a wipe skips it (MonsterService keeps IntroSeen through :Reset).
--   Phase 1 pattern: Shield Slam, Bash Combo (two quick frontal swipes, 0.8 s then 0.5 s; parrying the second fills
--     much Posture), Shield Rush. Raised Shield every Shield.Every s while a target is close: front hits deal 70 %
--     less for Shield.Time s, so circling pays.
--   Whirlwind: a parried tick adds ParryBonus s to the Exposed window.
--   Last Stand at LastStand.AtHealth, once: the floor near the Warden and the arena beyond a safe band is hit after
--     a 1.2 s tell (Telegraph disc + TelegraphRing).
--   Soft enrage after Enrage.After s from the first engage: attacks and timers Enrage.Speed times faster (wind-ups
--     unchanged, so the tells still read). Model attribute Enraged = true, Effect "BossEnrage".
--   Summoned skeletons spawn with NoSpecial (no Shield Rush of their own).
--   Every telegraph carries Attack (the move name) and Sound (a SoundLibrary key).
-- Arena-bound: only players inside the BossArena part are targets; with none it walks home. Wipes and resets are
-- DungeonService's (MonsterService:Reset gives a fresh Brain; Cleanup despawns the adds).
-- Model attributes: Phase (1 | 2) and ExposedUntil (server time) for the HUD; BrainSpawnsAdds = true tells
-- DungeonService not to summon adds itself.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataFolder = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance")) :: any
local Dungeons = require(DataFolder:WaitForChild("Dungeons")) :: any

local CONFIG = Dungeons.ancient_ruins.Boss

-- Plan 1.0 tuning: Data/Dungeons.ancient_ruins.Boss overrides each table once the shared patch lands.
local INTRO = CONFIG.Intro or { Time = 3, Title = "Ruin Warden", Subtitle = "Keeper of the Sealed Hall" }
local BASH = CONFIG.BashCombo
	or { Radius = 7, WindUp = 0.8, Damage = 30, SecondWindUp = 0.5, SecondDamage = 25, ParryPosture = 2.5 }
local SHIELD = CONFIG.Shield or { Time = 3, Reduction = 0.7, Angle = 60, Every = 16, First = 8 }
local LAST_STAND = CONFIG.LastStand or { AtHealth = 0.15, WindUp = 1.2, InnerRadius = 6, SafeWidth = 10, Damage = 80 }
local ENRAGE = CONFIG.Enrage or { After = 420, Speed = 1.15 }
local WHIRL_PARRY_BONUS = (CONFIG.Whirlwind and CONFIG.Whirlwind.ParryBonus) or 1

-- Tuning that is not in Data yet.
local ROAR_TIME = 2 -- seconds untargetable during Call of the Ruins
local ADD_TELEGRAPH = 1.5 -- seconds between the add-point telegraphs and the adds rising
local ADD_MARK_RADIUS = 3
local ADD_GROUP = "ruin_warden_adds" -- adds aggro together
local ADD_SPREAD = 3 -- studs between adds that share one BossAdds point
local ADD_POINT_RANGE = 150 -- BossAdds parts farther than this from the boss home are ignored
local ADD_RING_RADIUS = 12 -- fallback ring around home when the map has no BossAdds parts
local WHIRLWIND_TICK = 0.5 -- seconds between Whirlwind ticks
local FIRST_WHIRLWIND_DELAY = 4 -- seconds after the first Call ends
local KITE_RUSH_TIME = 4 -- seconds chasing a target out of Slam reach before a Rush
local ARENA_FALLBACK_RADIUS = 60 -- without a BossArena part: players this close to home are targets
local ARENA_HEIGHT_SLACK = 20 -- studs above / below the arena part that still count as inside
local LAST_STAND_REACH = 200 -- studs: the outer Last Stand area (limited to the arena by InArena)
local HOME_SLACK = 3 -- studs from home that count as "at home"

type Target = { Player: Player, Root: BasePart }

local Brain = {}
Brain.__index = Brain

local function flatDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- The BossArena part around (or nearest to) the boss home, if the map has one.
local function findArena(home: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, instance in CollectionService:GetTagged("BossArena") do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
			local rel = instance.CFrame:PointToObjectSpace(home)
			local half = instance.Size / 2
			local inside = math.abs(rel.X) <= half.X and math.abs(rel.Z) <= half.Z
			local distance = if inside then 0 else (instance.Position - home).Magnitude
			if distance < bestDistance then
				best, bestDistance = instance, distance
			end
		end
	end
	return best
end

function Brain.new(body: any)
	local self = setmetatable({
		Body = body,
		Phase = 1,
		Step = 0, -- position in the Slam, Slam, Rush pattern
		NextAttackAt = 0, -- os.clock()
		NextWhirlwindAt = math.huge,
		ChaseSince = 0, -- os.clock() when the target left Slam reach (0 = in reach)
		Calls = {} :: { [number]: boolean }, -- CONFIG.Adds.AtHealth index -> done
		Adds = {} :: { Model },
		LastTargets = {} :: { Target },
		Busy = false, -- during the Call roar, the intro and the Last Stand
		Dead = false, -- after Cleanup
		Arena = findArena(body:Home()),
		Started = false, -- the first player has entered (intro played or skipped)
		EngagedAt = 0, -- os.clock() of that moment (the soft enrage counts from it)
		Enraged = false,
		NextShieldAt = math.huge,
		LastStandDone = false,
	}, Brain)
	body:SetAttribute("Phase", 1)
	body:SetAttribute("ExposedUntil", nil)
	body:SetAttribute("BrainSpawnsAdds", true) -- DungeonService then leaves the Calls to this Brain
	return self
end

function Brain:InArena(point: Vector3): boolean
	local arena = self.Arena
	if arena and arena.Parent then
		local p = arena.CFrame:PointToObjectSpace(point)
		local half = arena.Size / 2
		return math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z and math.abs(p.Y) <= half.Y + ARENA_HEIGHT_SLACK
	end
	return flatDistance(point, self.Body:Home()) <= ARENA_FALLBACK_RADIUS
end

-- Living adds; drops the dead ones from the list.
function Brain:AliveAdds(): number
	local body = self.Body
	local alive: { Model } = {}
	for _, model in self.Adds do
		if body:IsMonsterAlive(model) then
			table.insert(alive, model)
		end
	end
	self.Adds = alive
	return #alive
end

-- 1, or Enrage.Speed once enraged.
function Brain:Pace(): number
	return if self.Enraged then ENRAGE.Speed else 1
end

function Brain:AttackGap(): number
	local attack = self.Body.Def.Attack
	return (if attack and attack.Cooldown then attack.Cooldown else 2.5) / self:Pace()
end

-- After an attack: the next one waits the attack gap.
function Brain:AttackDone()
	if not self.Dead then
		self.NextAttackAt = os.clock() + self:AttackGap()
	end
end

-- Ground points for `count` adds: BossAdds parts (shuffled, reused with an offset when there are fewer than
-- `count`), else a ring around home.
function Brain:AddPoints(count: number): { Vector3 }
	local home = self.Body:Home()
	local bases: { Vector3 } = {}
	for _, instance in CollectionService:GetTagged("BossAdds") do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
			if (instance.Position - home).Magnitude <= ADD_POINT_RANGE then
				table.insert(bases, instance.Position - Vector3.new(0, instance.Size.Y / 2, 0))
			end
		end
	end
	if #bases == 0 then
		local ground = self.Body:GroundPosition()
		for i = 1, count do
			local angle = (i - 1) / count * 2 * math.pi
			table.insert(bases, ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * ADD_RING_RADIUS)
		end
	end
	local rng = Random.new()
	for i = #bases, 2, -1 do
		local j = rng:NextInteger(1, i)
		bases[i], bases[j] = bases[j], bases[i]
	end
	local points: { Vector3 } = {}
	for i = 1, count do
		local base = bases[(i - 1) % #bases + 1]
		local round = (i - 1) // #bases -- 0 the first time a point is used
		if round > 0 then
			local angle = rng:NextNumber(0, 2 * math.pi)
			base += Vector3.new(math.cos(angle), 0, math.sin(angle)) * ADD_SPREAD * round
		end
		table.insert(points, base)
	end
	return points
end

-- Call of the Ruins: untargetable roar, telegraphs at the add points, then the adds rise.
function Brain:Call()
	local body = self.Body
	local adds = CONFIG.Adds
	self.Busy = true
	body:Stop()
	body:SetUntargetable(ROAR_TIME)
	local players = #Players:GetPlayers()
	local count = math.clamp(math.floor(adds.Base + adds.PerPlayer * players), 1, adds.Max)
	local points = self:AddPoints(count)
	for _, point in points do
		body:Telegraph(point, ADD_MARK_RADIUS, ADD_TELEGRAPH, "CallOfTheRuins", "WardenCall")
	end
	task.delay(ADD_TELEGRAPH, function()
		if self.Dead or not body:IsAlive() then
			return
		end
		local bossPosition = body:Position()
		local targets = self.LastTargets
		for i, point in points do
			local aggro = if #targets > 0 then targets[(i - 1) % #targets + 1].Player else nil
			local model = body:Spawn(
				adds.MonsterId,
				CFrame.lookAt(point, Vector3.new(bossPosition.X, point.Y, bossPosition.Z)),
				{
					Level = adds.Level,
					XPMultiplier = 0,
					NoLoot = true,
					Respawn = false,
					Leash = Balance.Dungeon.HallLeash,
					Group = ADD_GROUP,
					Aggro = aggro,
					NoSpecial = true, -- their own Shield Rush on top of the Warden's was too much (coordinator)
				}
			)
			if model then
				table.insert(self.Adds, model)
			end
		end
	end)
	task.delay(ROAR_TIME, function()
		self.Busy = false
	end)
end

function Brain:Slam(targetPosition: Vector3)
	local slam = CONFIG.Slam
	local started = self.Body:CircleStrike({
		Forward = slam.Radius * 0.5,
		Radius = slam.Radius,
		WindUp = slam.WindUp,
		Damage = slam.Damage,
		Name = "ShieldSlam",
		Sound = "WardenSlam",
		OnDone = function()
			self:AttackDone()
		end,
	})
	if started then
		self.Step += 1
		self.NextAttackAt = math.huge -- set again when the strike ends
	else
		self.Body:Face(targetPosition)
	end
end

-- Shield Rush at the farthest player in the arena.
function Brain:Rush(targets: { Target })
	local body = self.Body
	local pos = body:Position()
	local farthest: Target? = nil
	local farDistance = -1
	for _, target in targets do
		local distance = flatDistance(target.Root.Position, pos)
		if distance > farDistance then
			farthest, farDistance = target, distance
		end
	end
	if not farthest then
		return
	end
	local rush = CONFIG.Rush
	local started = body:LineCharge({
		Toward = farthest.Root.Position,
		Length = rush.Length,
		Width = rush.Width,
		WindUp = rush.WindUp,
		Damage = rush.Damage,
		Speed = rush.Speed,
		Name = "ShieldRush",
		Sound = "WardenRush",
		OnDone = function()
			self:AttackDone()
		end,
	})
	if started then
		self.Step += 1
		self.ChaseSince = 0
		self.NextAttackAt = math.huge
	end
end

-- Whirlwind, then Exposed (stun + extra damage taken) if it ran to the end.
function Brain:Whirlwind(now: number)
	local body = self.Body
	local whirl = CONFIG.Whirlwind
	if type(body.HoldPostureBreak) == "function" then
		-- A Posture Break waits for the spin to finish (wind-up and every tick).
		body:HoldPostureBreak(whirl.WindUp + whirl.Ticks * WHIRLWIND_TICK + 0.1)
	end
	local parried = false
	local started = body:CircleStrike({
		Radius = whirl.Radius,
		WindUp = whirl.WindUp,
		Damage = whirl.TickDamage,
		Ticks = whirl.Ticks,
		TickInterval = WHIRLWIND_TICK,
		Name = "Whirlwind",
		Sound = "WardenWhirlwind",
		OnParry = function()
			parried = true -- a parried tick leaves it dizzier
		end,
		OnDone = function(completed: boolean)
			if self.Dead or not body:IsAlive() then
				return
			end
			if completed then
				local exposed = whirl.ExposedTime + (if parried then WHIRL_PARRY_BONUS else 0)
				body:ApplyStatus("Stun", { Duration = exposed })
				body:ApplyStatus("Mark", { Bonus = whirl.ExposedBonus, Duration = exposed })
				body:SetAttribute("ExposedUntil", workspace:GetServerTimeNow() + exposed)
			end
			self:AttackDone()
		end,
	})
	if started then
		self.NextWhirlwindAt = now + whirl.Every / self:Pace()
		self.NextAttackAt = math.huge
	end
end

-- Bash Combo: a quick frontal swipe, then a quicker second one. Parrying the second fills a lot of Posture.
function Brain:BashCombo(targetPosition: Vector3)
	local body = self.Body
	local started = body:CircleStrike({
		Forward = BASH.Radius * 0.6,
		Radius = BASH.Radius,
		WindUp = BASH.WindUp,
		Damage = BASH.Damage,
		Name = "BashCombo1",
		Sound = "WardenBash",
		OnDone = function(completed: boolean)
			if self.Dead or not body:IsAlive() then
				return
			end
			local second = completed
				and body:CircleStrike({
					Forward = BASH.Radius * 0.6,
					Radius = BASH.Radius,
					WindUp = BASH.SecondWindUp,
					Damage = BASH.SecondDamage,
					ParryPosture = BASH.ParryPosture,
					Name = "BashCombo2",
					Sound = "WardenBash",
					OnDone = function()
						self:AttackDone()
					end,
				})
			if not second then
				self:AttackDone()
			end
		end,
	})
	if started then
		self.Step += 1
		self.NextAttackAt = math.huge
	else
		body:Face(targetPosition)
	end
end

-- Raised Shield: a guard stance; front hits deal Reduction less, circling behind lands in full (and fills Posture
-- as weak-point hits). No attack while it is up.
function Brain:RaiseShield(now: number)
	local body = self.Body
	body:Stop()
	body:RaiseShield(SHIELD.Time, SHIELD.Reduction, SHIELD.Angle)
	body:Moment("BossStance", { Attack = "RaisedShield", Sound = "WardenShieldUp", Duration = SHIELD.Time })
	self.NextShieldAt = now + SHIELD.Every / self:Pace()
	self.NextAttackAt = now + SHIELD.Time
end

-- Last Stand: the shield hits the floor; near the Warden and beyond the safe band, rubble falls.
function Brain:LastStand()
	local body = self.Body
	local stand = LAST_STAND
	self.LastStandDone = true
	self.Busy = true
	body:Stop()
	body:DropShield()
	body:HoldPostureBreak(stand.WindUp + 0.1)
	local ground = body:GroundPosition()
	local band = stand.InnerRadius + stand.SafeWidth
	body:Telegraph(ground, stand.InnerRadius, stand.WindUp, "LastStand", "WardenLastStand")
	body:TelegraphRing(ground, band, LAST_STAND_REACH, stand.WindUp, "LastStand")
	task.delay(stand.WindUp, function()
		self.Busy = false
		if self.Dead or not body:IsAlive() then
			return
		end
		local center = body:Position()
		local function inside(point: Vector3): boolean
			return self:InArena(point)
		end
		body:DamageArea({
			Center = center,
			MaxRadius = stand.InnerRadius,
			Damage = stand.Damage,
			Unblockable = true,
			Filter = inside,
		})
		body:DamageArea({
			Center = center,
			MinRadius = band,
			MaxRadius = LAST_STAND_REACH,
			Damage = stand.Damage,
			Unblockable = true,
			Filter = inside,
		})
		self:AttackDone()
	end)
end

-- The first player in the arena starts the fight: the intro card once per life, then the timers.
function Brain:Begin(now: number)
	self.Started = true
	self.EngagedAt = now
	self.NextShieldAt = now + SHIELD.First
	local body = self.Body
	if body:PlayIntro(INTRO.Time, INTRO.Title, INTRO.Subtitle) then
		self.Busy = true
		body:SetTarget(nil)
		task.delay(INTRO.Time, function()
			self.Busy = false
			self.NextAttackAt = os.clock() + 1
		end)
	end
end

function Brain:CheckEnrage(now: number)
	if not self.Enraged and self.Started and now - self.EngagedAt >= ENRAGE.After then
		self.Enraged = true
		self.Body:SetAttribute("Enraged", true)
		self.Body:Moment("BossEnrage", { Text = "The Warden's fury grows!" })
	end
end

function Brain:Think(now: number, targets: { Target })
	if self.Dead or self.Busy then
		return
	end
	local body = self.Body
	self:AliveAdds()

	-- Health thresholds: phase 2 and the Calls.
	local ratio = body:Health() / math.max(1, body:MaxHealth())
	for index, at in CONFIG.Adds.AtHealth do
		if not self.Calls[index] and ratio <= at then
			self.Calls[index] = true
			if index == 1 then
				self.Phase = 2
				body:SetAttribute("Phase", 2)
				self.NextWhirlwindAt = now + ROAR_TIME + FIRST_WHIRLWIND_DELAY
			end
			if index == 1 or self:AliveAdds() < 2 then
				self.LastTargets = targets
				self:Call()
				return
			end
		end
	end

	-- Only players inside the arena count.
	local inside: { Target } = {}
	for _, target in targets do
		if self:InArena(target.Root.Position) then
			table.insert(inside, target)
		end
	end
	self.LastTargets = inside
	local pos = body:Position()
	if #inside > 0 and not self.Started then
		self:Begin(now)
		if self.Busy then
			return
		end
	end
	self:CheckEnrage(now)
	if
		#inside > 0
		and not self.LastStandDone
		and ratio <= LAST_STAND.AtHealth
		and now >= self.NextAttackAt
		and not body:IsBusy()
	then
		self:LastStand()
		return
	end
	if #inside == 0 then
		body:SetTarget(nil)
		self.ChaseSince = 0
		local home = body:Home()
		if flatDistance(pos, home) > HOME_SLACK then
			body:MoveTo(home, 1)
		else
			body:Stop()
		end
		return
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
	local reach = CONFIG.Slam.Radius
	if distance > reach then
		if self.ChaseSince == 0 then
			self.ChaseSince = now
		end
	else
		self.ChaseSince = 0
	end

	if now >= self.NextAttackAt then
		if self.Phase >= 2 and now >= self.NextWhirlwindAt then
			self:Whirlwind(now)
			return
		end
		local kited = self.ChaseSince > 0 and now - self.ChaseSince >= KITE_RUSH_TIME
		if self.Step % 3 == 2 or kited then
			self:Rush(inside)
			return
		end
		if distance <= reach then
			body:Stop()
			body:Face(targetPosition)
			if now >= self.NextShieldAt and not body:IsShielded() then
				self:RaiseShield(now)
			elseif body:IsFacing(targetPosition) then
				if self.Step % 3 == 1 then
					self:BashCombo(targetPosition)
				else
					self:Slam(targetPosition)
				end
			end
			return
		end
	end

	-- Between attacks: close in and turn to the target.
	if distance > reach * 0.8 then
		body:MoveTo(targetPosition, reach * 0.8)
	else
		body:Stop()
		body:Face(targetPosition)
	end
end

-- Called by MonsterService on death, :Despawn and :Reset: the adds go with the boss.
function Brain:Cleanup()
	self.Dead = true
	local body = self.Body
	for _, model in self.Adds do
		if body:IsMonsterAlive(model) then
			body:Despawn(model)
		end
	end
	table.clear(self.Adds)
end

return Brain
