--!strict
-- Server-authoritative player combat for all four schools (GDD 4, 5, 16; CONTRACTS.md "CombatService", Slice 3).
-- The client plays feedback at once and sends Action(action, aimDir, seq). This service checks the action,
-- keeps every timer, finds melee hits at the impact frame, fires server projectiles and computes damage with
-- DamageCalculator. Everything per school comes from Weapons.Schools[school] and Skills[school].

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance"))
local Weapons = require(DataFolder:WaitForChild("Weapons")) :: any
local Skills = require(DataFolder:WaitForChild("Skills")) :: any
local Monsters = require(DataFolder:WaitForChild("Monsters")) :: any
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))

local Systems = script.Parent.Parent:WaitForChild("Systems")
local DamageCalculator = require(Systems:WaitForChild("DamageCalculator"))
local Projectiles = require(Systems:WaitForChild("Projectiles"))

-- Tuning that is not in Balance yet (candidates for Balance.Combat).
local EFFECT_RADIUS = 120 -- studs; effects go to players this close
local HITBOX_WIDTH = 6 -- studs across the melee box
local HITBOX_HEIGHT = 8 -- studs tall, centered on the root part
local REGEN_INTERVAL = 0.1 -- seconds between Stamina/Mana regen steps (~10 Hz)
local BLOCK_COST_PER_DAMAGE = 0.5 -- GDD 5.3: the block resource pays half of the blocked damage
local PARRY_REARM = 0.6 -- seconds between BlockStarts that may open a new parry window (stops parry spam)
local FRONT_DOT = 0 -- block and parry work when the source is in the front half
local BEHIND_DOT = -0.3 -- contract: monster look . direction to attacker below this = attacker is behind
local PROJECTILE_HEIGHT = 1.5 -- contract: projectiles start 1.5 studs above the root
local DASH_GRACE = 4 -- contract: a dash may end at most Distance + 4 studs from its start
-- The client's dash reaches the server late (latency plus interpolation, ~0.2 s even in Studio). After Duration the
-- server waits until the root stops moving, at most this long, before it reads the end of the dash.
local DASH_SETTLE_MAX = 0.6
local DASH_SETTLE_STEP = 0.05 -- studs per frame below which the root counts as stopped
local DASH_SETTLE_STILL = 0.12 -- seconds the root must stay stopped
local DEFAULT_HIT_INTERVAL = 0.12 -- seconds between strikes of a multi-hit attack without HitInterval
local DEFAULT_PROJECTILE_SPEED = 100
local DEFAULT_PROJECTILE_RADIUS = 1

type Ctx = {
	Player: Player,
	Character: Model,
	School: string,
	SchoolDef: any,
	Weapon: any,
	Item: any,
	Stat: number,
	CritChance: number,
	Intelligence: number,
	Passive: boolean, -- the equipped school's passive is unlocked
}

type HitOpts = {
	Stagger: boolean?,
	Stun: number?,
	BreaksBlock: boolean?,
	ForceCrit: boolean?,
}

-- One projectile volley: basic shot, charged heavy or skill.
type Shot = {
	Kind: string,
	Multiplier: number,
	Pierce: number?,
	Explode: number?,
	Count: number?,
	Spread: number?,
	Burn: boolean?,
	Slow: any?,
	Mark: any?,
	Chain: any?,
	Stagger: boolean?,
	Basic: boolean?, -- a basic attack (counts for Arcane Flow)
}

type State = {
	LastSeq: number,
	Character: Model?,
	Token: number, -- bumped on stun and respawn; pending hits with an old token are cancelled
	BusyUntil: number,
	StunUntil: number,
	NextAttackAt: number,
	Combo: number,
	ComboSchool: string?,
	ComboExpires: number,
	DodgeReadyAt: number,
	DodgeStart: number,
	IFrameUntil: number,
	PerfectUsed: boolean,
	Blocking: boolean,
	BlockResource: string,
	LastBlockStart: number,
	ParryUntil: number,
	CounterUntil: number,
	CounterSkill: any?,
	StanceUntil: number,
	StanceMultiplier: number,
	ArcaneHits: number,
	Cooldowns: { [string]: number },
	LastStaminaSpend: number,
	LastCombat: number,
	MasteryRemainder: { [string]: number },
}

local CombatService = {}

local PlayerData: any = nil
local CharacterSvc: any = nil
local MonsterSvc: any = nil
local MasterySvc: any = nil

local states: { [Player]: State } = {}
local monstersFolder: Instance? = nil
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

-- Helpers ---------------------------------------------------------------------

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function getState(player: Player): State
	local state = states[player]
	if not state then
		state = {
			LastSeq = 0,
			Character = nil,
			Token = 0,
			BusyUntil = 0,
			StunUntil = 0,
			NextAttackAt = 0,
			Combo = 0,
			ComboSchool = nil,
			ComboExpires = 0,
			DodgeReadyAt = 0,
			DodgeStart = -math.huge,
			IFrameUntil = 0,
			PerfectUsed = true,
			Blocking = false,
			BlockResource = "Stamina",
			LastBlockStart = -math.huge,
			ParryUntil = 0,
			CounterUntil = 0,
			CounterSkill = nil,
			StanceUntil = 0,
			StanceMultiplier = 1,
			ArcaneHits = 0,
			Cooldowns = {},
			LastStaminaSpend = 0,
			LastCombat = -math.huge,
			MasteryRemainder = {},
		}
		states[player] = state
	end
	-- A new character starts clean (skill cooldowns stay, so dying cannot reset them).
	local character = player.Character
	if state.Character ~= character then
		state.Character = character
		state.Token += 1
		state.BusyUntil = 0
		state.StunUntil = 0
		state.Combo = 0
		state.ComboExpires = 0
		state.IFrameUntil = 0
		state.PerfectUsed = true
		state.Blocking = false
		state.ParryUntil = 0
		state.CounterUntil = 0
		state.CounterSkill = nil
		state.StanceUntil = 0
		if player.Parent ~= nil then
			player:SetAttribute("StanceUntil", 0)
			player:SetAttribute("SmokeUntil", 0)
			player:SetAttribute("CounterUntil", 0)
		end
	end
	return state
end

-- Returns the character, humanoid and root part only if the character is alive.
local function getAlive(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character or character.Parent == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root :: BasePart
end

local function getMonstersFolder(): Instance?
	if monstersFolder and monstersFolder.Parent then
		return monstersFolder
	end
	local runtime = workspace:FindFirstChild("Runtime")
	monstersFolder = runtime and runtime:FindFirstChild("Monsters")
	if monstersFolder then
		overlapParams.FilterDescendantsInstances = { monstersFolder }
	end
	return monstersFolder
end

local function flatDirection(v: Vector3, fallback: Vector3): Vector3
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(fallback.X, 0, fallback.Z)
		if flat.Magnitude < 1e-3 then
			return Vector3.new(0, 0, -1)
		end
	end
	return flat.Unit
end

-- Projectile aim: keeps the vertical part, clamped to |Y| <= VerticalAim, renormalized.
local function projectileAim(aimDir: Vector3, root: BasePart): Vector3
	local limit = Balance.Projectile.VerticalAim
	local y = math.clamp(aimDir.Y, -limit, limit)
	local flat = flatDirection(aimDir, root.CFrame.LookVector)
	local horizontal = math.sqrt(math.max(0, 1 - y * y))
	return Vector3.new(flat.X * horizontal, y, flat.Z * horizontal)
end

local function getResource(player: Player, name: string): (number, number)
	local value = player:GetAttribute(name)
	local max = player:GetAttribute("Max" .. name)
	return (if typeof(value) == "number" then value else 0), (if typeof(max) == "number" then max else 0)
end

local function addResource(player: Player, name: string, amount: number)
	local value, max = getResource(player, name)
	if max > 0 then
		player:SetAttribute(name, math.min(max, value + amount))
	end
end

-- Sends an Effect to every player near `position`, optionally skipping one player
-- (who already played it locally).
local function fireEffect(kind: string, payload: { [string]: any }, position: Vector3, except: Player?)
	for _, other in Players:GetPlayers() do
		if other ~= except then
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= EFFECT_RADIUS then
				Net.fire("Effect", other, kind, payload)
			end
		end
	end
end

local function reject(player: Player, action: string, reason: string)
	Net.fire("Correction", player, action, reason)
end

local function stun(state: State, untilTime: number)
	state.StunUntil = math.max(state.StunUntil, untilTime)
	state.Token += 1 -- a stun cancels pending hits
	state.Blocking = false
	state.Combo = 0
	state.ComboExpires = 0
end

-- True when `now` is past `readyAt`, with LatencyGrace so network jitter does not cause false rejections.
local function ready(now: number, readyAt: number): boolean
	return now + Balance.LatencyGrace >= readyAt
end

-- Next ready time. Counted from the planned time when the action came a little early,
-- so the latency grace never adds up into a faster attack rate.
local function nextReady(now: number, readyAt: number, duration: number): number
	return math.max(now, readyAt) + duration
end

local function isInFront(root: BasePart, sourcePosition: Vector3): boolean
	local toSource = Vector3.new(sourcePosition.X - root.Position.X, 0, sourcePosition.Z - root.Position.Z)
	if toSource.Magnitude < 1e-3 then
		return true
	end
	local look = flatDirection(root.CFrame.LookVector, Vector3.new(0, 0, -1))
	return look:Dot(toSource.Unit) >= FRONT_DOT
end

local function modelPosition(model: Model): Vector3
	local primary = model.PrimaryPart
	return if primary then primary.Position else model:GetPivot().Position
end

local function isAliveMonster(model: Model): boolean
	local health = model:GetAttribute("Health")
	return typeof(health) == "number" and health > 0
end

-- The attacker stands behind the monster (contract: dot < -0.3).
local function isBehind(model: Model, attackerPosition: Vector3): boolean
	local primary = model.PrimaryPart
	if not primary then
		return false
	end
	local look = flatDirection(primary.CFrame.LookVector, Vector3.new(0, 0, -1))
	local toAttacker = Vector3.new(attackerPosition.X - primary.Position.X, 0, attackerPosition.Z - primary.Position.Z)
	if toAttacker.Magnitude < 1e-3 then
		return false
	end
	return look:Dot(toAttacker.Unit) < BEHIND_DOT
end

local function hasPassive(player: Player, school: string): boolean
	return MasterySvc ~= nil and type(MasterySvc.HasPassive) == "function" and MasterySvc:HasPassive(player, school) == true
end

local function masteryLevel(player: Player, school: string): number
	if MasterySvc ~= nil and type(MasterySvc.GetLevel) == "function" then
		local level = MasterySvc:GetLevel(player, school)
		return if typeof(level) == "number" then level else 0
	end
	local profile = PlayerData:Get(player)
	local mastery = profile and profile.Mastery and profile.Mastery[school]
	return if mastery and typeof(mastery.Level) == "number" then mastery.Level else 0
end

local function monsterXP(def: any, level: number): number
	local lo = def.Level[1]
	local hi = def.Level[2] or lo
	local xpLo = def.XP[1] or 0
	local xpHi = def.XP[2] or xpLo
	if hi <= lo then
		return xpLo
	end
	local t = math.clamp((level - lo) / (hi - lo), 0, 1)
	return math.floor(xpLo + (xpHi - xpLo) * t + 0.5)
end

-- Everything an attack needs about the attacker, read once when the action is accepted.
local function buildCtx(player: Player, character: Model): Ctx?
	local weaponDef, item = CharacterSvc:GetWeapon(player)
	if not weaponDef then
		return nil
	end
	local schoolName: string = weaponDef.School
	local school = Weapons.Schools[schoolName]
	if not school then
		return nil
	end
	local stats = CharacterSvc:GetStats(player)
	local stat = if stats then (stats :: any)[school.Stat] else nil
	return {
		Player = player,
		Character = character,
		School = schoolName,
		SchoolDef = school,
		Weapon = weaponDef,
		Item = item,
		Stat = if typeof(stat) == "number" then stat else Balance.Stats.BasePrimary,
		CritChance = if stats then stats.CritChance else Balance.Stats.BaseCritChance,
		Intelligence = if stats then stats.Intelligence else Balance.Stats.BasePrimary,
		Passive = hasPassive(player, schoolName),
	}
end

-- The root part if the attack that started with `token` may still land.
local function stillValid(ctx: Ctx, token: number): BasePart?
	local player = ctx.Player
	if player.Parent == nil or player.Character ~= ctx.Character then
		return nil
	end
	local state = states[player]
	if not state or state.Token ~= token then
		return nil
	end
	local _, _, root = getAlive(player)
	return root
end

-- Living monsters whose parts touch the box.
local function boxTargets(center: Vector3, direction: Vector3, width: number, length: number): { Model }
	local found: { Model } = {}
	if not getMonstersFolder() then
		return found
	end
	local boxCFrame = CFrame.lookAt(center, center + direction)
	local parts = workspace:GetPartBoundsInBox(boxCFrame, Vector3.new(width, HITBOX_HEIGHT, length), overlapParams)
	local seen: { [Model]: boolean } = {}
	for _, part in parts do
		local model = MonsterSvc:GetMonster(part)
		if model and not seen[model] then
			seen[model] = true
			if isAliveMonster(model) then
				table.insert(found, model)
			end
		end
	end
	return found
end

local function monstersInRadius(position: Vector3, radius: number): { Model }
	if type(MonsterSvc.GetMonstersInRadius) == "function" then
		return MonsterSvc:GetMonstersInRadius(position, radius)
	end
	-- Fallback while MonsterService has no GetMonstersInRadius.
	local found: { Model } = {}
	if not getMonstersFolder() then
		return found
	end
	local seen: { [Model]: boolean } = {}
	for _, part in workspace:GetPartBoundsInRadius(position, radius, overlapParams) do
		local model = MonsterSvc:GetMonster(part)
		if model and not seen[model] then
			seen[model] = true
			if isAliveMonster(model) then
				table.insert(found, model)
			end
		end
	end
	return found
end

-- Mastery ------------------------------------------------------------------------

local function grantMastery(ctx: Ctx, monsterId: any, level: any, damage: number, died: boolean)
	if not MasterySvc or type(MasterySvc.AddXP) ~= "function" then
		return
	end
	local player = ctx.Player
	local state = states[player]
	if not state or player.Parent == nil then
		return
	end
	local def = if typeof(monsterId) == "string" then Monsters[monsterId] else nil
	if def and def.MasteryCap and masteryLevel(player, ctx.School) >= def.MasteryCap then
		return
	end
	local xp = damage * Balance.Mastery.XPPerDamage
	if died and def then
		xp += monsterXP(def, if typeof(level) == "number" then level else def.Level[1]) * Balance.Mastery.KillShare
	end
	-- Fractions carry over so small hits still add up.
	local total = (state.MasteryRemainder[ctx.School] or 0) + xp
	local whole = math.floor(total)
	state.MasteryRemainder[ctx.School] = total - whole
	if whole > 0 then
		local ok, err = pcall(MasterySvc.AddXP, MasterySvc, player, ctx.School, whole)
		if not ok then
			warn("[CombatService] Mastery AddXP failed: " .. tostring(err))
		end
	end
end

-- Damage -----------------------------------------------------------------------

-- Computes and applies one hit. Returns the damage dealt (nil if the monster was already dead), whether it died,
-- and the damage before the target's Mark bonus (Burn is based on it; MonsterService adds the Mark per tick).
local function dealDamage(ctx: Ctx, model: Model, multiplier: number, opts: HitOpts?): (number?, boolean, number)
	local player = ctx.Player
	if player.Parent == nil or not isAliveMonster(model) then
		return nil, false, 0
	end
	local position = modelPosition(model)

	-- Eagle Eye: extra crit damage on far targets.
	local critBonus = 0
	if ctx.Passive and ctx.School == "Bow" then
		local passive = Skills.Passives.Bow
		local root = ctx.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude > passive.FarDistance then
			critBonus = passive.FarCritBonus
		end
	end

	local damage, crit = DamageCalculator.Compute({
		WeaponDamage = ctx.Weapon.BaseDamage or 1,
		Quality = if ctx.Item then ctx.Item.Quality else nil,
		Enhance = if ctx.Item then ctx.Item.Enhance else 0,
		Stat = ctx.Stat,
		Multiplier = multiplier,
		Defense = MonsterSvc:GetDefense(model),
		CritChance = ctx.CritChance or 0,
		ForceCrit = opts ~= nil and opts.ForceCrit == true,
		CritBonus = critBonus,
	})
	local unmarked = damage
	if type(MonsterSvc.GetDamageTakenMultiplier) == "function" then
		local mark = MonsterSvc:GetDamageTakenMultiplier(model)
		if typeof(mark) == "number" and mark > 0 and mark == mark then
			damage = math.max(1, math.floor(damage * mark + 0.5))
		end
	end

	local monsterId = model:GetAttribute("MonsterId")
	local level = model:GetAttribute("Level")
	local died = MonsterSvc:ApplyDamage(model, damage, player, {
		Stagger = opts ~= nil and opts.Stagger == true,
		Stun = if opts then opts.Stun else nil,
		BreaksBlock = opts ~= nil and opts.BreaksBlock == true,
	}) == true
	fireEffect("Hit", { Position = position, Amount = damage, Crit = crit, AttackerId = player.UserId }, position)

	local state = states[player]
	if state then
		state.LastCombat = os.clock()
		-- Bloodrush: a crit cuts every skill cooldown.
		if crit and ctx.Passive and ctx.School == "Daggers" then
			local cut = Skills.Passives.Daggers.CritCooldownCut
			for id, readyAt in state.Cooldowns do
				state.Cooldowns[id] = readyAt - cut
			end
		end
	end
	grantMastery(ctx, monsterId, level, damage, died)
	return damage, died, unmarked
end

local function applyStatus(model: Model, kind: string, params: { [string]: any })
	if type(MonsterSvc.ApplyStatus) == "function" and isAliveMonster(model) then
		MonsterSvc:ApplyStatus(model, kind, params)
	end
end

-- `damage` = the hit before the Mark bonus; MonsterService multiplies each Burn tick by the Mark active at that tick.
local function applyShotStatuses(ctx: Ctx, model: Model, damage: number, shot: Shot)
	if shot.Burn then
		applyStatus(model, "Burn", {
			Damage = math.max(1, math.floor(damage * Balance.Status.BurnRatio + 0.5)),
			Duration = Balance.Status.BurnDuration,
			Tick = Balance.Status.BurnTick,
			Source = ctx.Player,
		})
	end
	if shot.Slow then
		applyStatus(model, "Slow", { Amount = shot.Slow.Amount, Duration = shot.Slow.Duration })
	end
	if shot.Mark then
		applyStatus(model, "Mark", { Bonus = shot.Mark.Bonus, Duration = shot.Mark.Duration })
	end
end

-- Melee --------------------------------------------------------------------------

type MeleeSpec = {
	Range: number,
	Width: number?,
	Multiplier: number,
	Backstab: any?, -- { Back = K, Front = K }
	BackCrit: boolean?,
	Opts: HitOpts,
	Behind: { [Model]: boolean }?, -- side of each monster, decided at its first strike of this action
}

local function meleeStrike(ctx: Ctx, token: number, aimDir: Vector3, spec: MeleeSpec)
	local root = stillValid(ctx, token)
	if not root then
		return
	end
	local look = flatDirection(aimDir, root.CFrame.LookVector)
	local length = spec.Range + Balance.HitboxGrace
	local center = root.Position + look * (length / 2)
	for _, model in boxTargets(center, look, spec.Width or HITBOX_WIDTH, length) do
		local multiplier = spec.Multiplier
		local opts = spec.Opts
		if spec.Backstab or spec.BackCrit then
			-- Monsters turn toward whoever hits them, so a multi-hit attack (Twin Fang) keeps the side its first
			-- strike found on each monster.
			local behind = if spec.Behind then spec.Behind[model] else nil
			if behind == nil then
				behind = isBehind(model, root.Position)
				if spec.Behind then
					spec.Behind[model] = behind
				end
			end
			if spec.Backstab then
				multiplier = if behind then spec.Backstab.Back else spec.Backstab.Front
			end
			if spec.BackCrit and behind then
				opts = table.clone(opts)
				opts.ForceCrit = true
			end
		end
		dealDamage(ctx, model, multiplier, opts)
	end
end

local function scheduleMelee(
	ctx: Ctx,
	token: number,
	aimDir: Vector3,
	hitDelay: number,
	hits: number,
	interval: number,
	spec: MeleeSpec
)
	if (spec.Backstab or spec.BackCrit) and not spec.Behind then
		spec.Behind = {}
	end
	for i = 1, math.max(1, hits) do
		task.delay(hitDelay + (i - 1) * interval, meleeStrike, ctx, token, aimDir, spec)
	end
end

-- Projectiles --------------------------------------------------------------------

local function arcaneFlow(ctx: Ctx)
	if not (ctx.Passive and ctx.School == "Staff") then
		return
	end
	local state = states[ctx.Player]
	if not state then
		return
	end
	local passive = Skills.Passives.Staff
	state.ArcaneHits += 1
	if state.ArcaneHits % passive.EveryNth == 0 then
		addResource(ctx.Player, "Mana", passive.Mana)
	end
end

-- Lightning: after the first hit, jump to up to Count other monsters near the last one.
local function chainFrom(ctx: Ctx, first: Model, position: Vector3, chain: any)
	local points: { Vector3 } = { position }
	local hit: { [Model]: boolean } = { [first] = true }
	local last = position
	for _ = 1, chain.Count or 0 do
		local best: Model? = nil
		local bestDistance = math.huge
		for _, model in monstersInRadius(last, chain.Radius) do
			if not hit[model] then
				local distance = (modelPosition(model) - last).Magnitude
				if distance < bestDistance then
					best, bestDistance = model, distance
				end
			end
		end
		if not best then
			break
		end
		hit[best] = true
		local at = modelPosition(best)
		dealDamage(ctx, best, chain.Multiplier, nil)
		table.insert(points, at)
		last = at
	end
	if #points > 1 then
		fireEffect("Chain", { Points = points }, position)
	end
end

local function explode(ctx: Ctx, position: Vector3, shot: Shot)
	for _, model in monstersInRadius(position, shot.Explode or 0) do
		local damage, _, unmarked = dealDamage(ctx, model, shot.Multiplier, { Stagger = shot.Stagger })
		if damage then
			applyShotStatuses(ctx, model, unmarked, shot)
		end
	end
end

local function fireShots(ctx: Ctx, token: number, aimDir: Vector3, shot: Shot)
	local root = stillValid(ctx, token)
	if not root then
		return
	end
	local school = ctx.SchoolDef
	local attack = school.Attack or {}
	local origin = root.Position + Vector3.new(0, PROJECTILE_HEIGHT, 0)
	local base = projectileAim(aimDir, root)
	local count = math.max(1, math.floor(shot.Count or 1))
	local spread = math.rad(shot.Spread or 0)

	for i = 1, count do
		local angle = if count > 1 then -spread / 2 + spread * (i - 1) / (count - 1) else 0
		local direction = CFrame.Angles(0, angle, 0):VectorToWorldSpace(base)
		local chained = false
		local onHit = function(model: Model, position: Vector3)
			if shot.Explode then
				return -- the explosion in OnEnd hits everything, this monster included
			end
			local damage, _, unmarked = dealDamage(ctx, model, shot.Multiplier, { Stagger = shot.Stagger })
			if damage then
				applyShotStatuses(ctx, model, unmarked, shot)
				if shot.Basic then
					arcaneFlow(ctx)
				end
				if shot.Chain and not chained then
					chained = true
					chainFrom(ctx, model, position, shot.Chain)
				end
			end
		end
		local onEnd: ((Vector3, string) -> ())? = nil
		if shot.Explode then
			onEnd = function(position: Vector3, _reason: string)
				explode(ctx, position, shot)
			end
		end
		Projectiles.Fire({
			Owner = ctx.Player,
			Origin = origin,
			Direction = direction,
			Speed = attack.Speed or DEFAULT_PROJECTILE_SPEED,
			Range = school.Range,
			Radius = attack.Radius or DEFAULT_PROJECTILE_RADIUS,
			Pierce = if shot.Explode then 0 else shot.Pierce,
			Kind = shot.Kind,
			Explode = shot.Explode,
			OnHit = onHit,
			OnEnd = onEnd,
		})
	end
end

-- Skills -------------------------------------------------------------------------

local function startDash(ctx: Ctx, token: number, aimDir: Vector3, root: BasePart, skill: any)
	local startPosition = root.Position
	local look = flatDirection(aimDir, root.CFrame.LookVector)
	fireEffect("Dash", { Character = ctx.Character, Kind = skill.Id }, startPosition, ctx.Player)
	task.delay(skill.Duration or 0.3, function()
		local nowRoot = stillValid(ctx, token)
		if not nowRoot then
			return
		end
		-- Wait for the client's movement to arrive: until the root has left the start and stopped, or the time is up.
		-- Replicated positions arrive in steps, so the root must stay still for DASH_SETTLE_STILL, not one frame.
		local settleUntil = os.clock() + DASH_SETTLE_MAX
		local last = nowRoot.Position
		local stillSince: number? = nil
		while os.clock() < settleUntil do
			RunService.Heartbeat:Wait()
			local root = stillValid(ctx, token)
			if not root then
				return
			end
			nowRoot = root
			local current = root.Position
			if (current - last).Magnitude < DASH_SETTLE_STEP then
				stillSince = stillSince or os.clock()
				if os.clock() - stillSince >= DASH_SETTLE_STILL and (current - startPosition).Magnitude > 0.5 then
					break
				end
			else
				stillSince = nil
			end
			last = current
		end
		-- The client moved the character; accept at most Distance + 4 studs and clamp the rest.
		local endPosition = nowRoot.Position
		local offset = endPosition - startPosition
		local maxDistance = (skill.Distance or 0) + DASH_GRACE
		if offset.Magnitude > maxDistance then
			endPosition = startPosition + offset.Unit * maxDistance
			ctx.Character:PivotTo(CFrame.new(endPosition) * nowRoot.CFrame.Rotation)
		end
		-- Hit monsters in a capsule of Width along the path (a box with the width added to its length).
		local path = Vector3.new(endPosition.X - startPosition.X, 0, endPosition.Z - startPosition.Z)
		local direction = if path.Magnitude > 0.5 then path.Unit else look
		local width = skill.Width or HITBOX_WIDTH
		local center = startPosition:Lerp(endPosition, 0.5)
		for _, model in boxTargets(center, direction, width, path.Magnitude + width) do
			dealDamage(ctx, model, skill.Multiplier or 1, { Stun = skill.Stun, BreaksBlock = skill.BreaksBlock == true })
		end
	end)
end

local function startHeal(ctx: Ctx, token: number, skill: any)
	task.delay(skill.HitDelay or 0, function()
		local root = stillValid(ctx, token)
		if not root then
			return
		end
		local radius = skill.Radius or 0
		for _, other in Players:GetPlayers() do
			local _, humanoid, otherRoot = getAlive(other)
			if humanoid and otherRoot and (otherRoot.Position - root.Position).Magnitude <= radius then
				local amount = humanoid.MaxHealth * (skill.HealPercent or 0) + (skill.PerIntelligence or 0) * ctx.Intelligence
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + math.floor(amount + 0.5))
			end
		end
		fireEffect("Heal", { Position = root.Position, Radius = radius }, root.Position)
	end)
end

local function startBuff(ctx: Ctx, state: State, root: BasePart, skill: any, now: number)
	local player = ctx.Player
	local duration = skill.Duration or 0
	local endsAt = serverNow() + duration
	if skill.DamageTakenMultiplier or skill.Taunt then
		state.StanceUntil = now + duration
		state.StanceMultiplier = skill.DamageTakenMultiplier or 1
		player:SetAttribute("StanceUntil", endsAt)
		fireEffect("Buff", { Character = ctx.Character, Kind = "Stance", Duration = duration }, root.Position)
		if skill.Taunt and type(MonsterSvc.Taunt) == "function" then
			for _, model in monstersInRadius(root.Position, skill.Taunt) do
				MonsterSvc:Taunt(model, player, duration)
			end
		end
	end
	if skill.SpeedBonus or skill.DropAggro then
		player:SetAttribute("SmokeUntil", endsAt)
		fireEffect("Buff", { Character = ctx.Character, Kind = "Smoke", Duration = duration }, root.Position)
		if skill.DropAggro and type(MonsterSvc.DropAggro) == "function" then
			MonsterSvc:DropAggro(player, skill.DropAggro)
		end
	end
end

local KNOWN_KINDS = { Melee = true, Dash = true, Counter = true, Buff = true, Projectile = true, Heal = true }

-- Actions ----------------------------------------------------------------------

function CombatService:_OnAction(player: Player, action: string, aimDir: Vector3, seq: number)
	local state = getState(player)
	if seq <= state.LastSeq then
		return -- replayed or reordered request
	end
	state.LastSeq = seq

	if action == "BlockEnd" then
		state.Blocking = false
		return
	end

	local character, _, root = getAlive(player)
	if not character or not root then
		reject(player, action, "Dead")
		return
	end
	local now = os.clock()
	if now < state.StunUntil then
		reject(player, action, "Stunned")
		return
	end

	local ctx = buildCtx(player, character)
	if not ctx then
		reject(player, action, "Locked")
		return
	end
	local school = ctx.SchoolDef
	if not school.Implemented then
		reject(player, action, "NotImplemented")
		return
	end
	local isProjectileSchool = school.Attack ~= nil and school.Attack.Kind == "Projectile"

	if action == "Attack" then
		if not ready(now, state.BusyUntil) then
			reject(player, action, "Busy")
			return
		end
		if not ready(now, state.NextAttackAt) then
			reject(player, action, "Cooldown")
			return
		end
		local combo = school.Combo or { 1 }
		if state.ComboSchool == ctx.School and now <= state.ComboExpires and state.Combo < #combo then
			state.Combo += 1
		else
			state.Combo = 1
		end
		state.ComboSchool = ctx.School
		state.ComboExpires = now + (school.ComboWindow or 0)
		state.NextAttackAt = nextReady(now, state.NextAttackAt, school.AttackInterval)
		state.Blocking = false
		local multiplier = combo[state.Combo] or 1
		fireEffect("Swing", { Character = character, Kind = "Attack", Combo = state.Combo }, root.Position, player)
		if isProjectileSchool then
			task.delay(school.HitDelay or 0, fireShots, ctx, state.Token, aimDir, {
				Kind = school.Attack.Projectile or "Arrow",
				Multiplier = multiplier,
				Basic = true,
			} :: Shot)
		else
			scheduleMelee(ctx, state.Token, aimDir, school.HitDelay or 0, 1, 0, {
				Range = school.Range,
				Multiplier = multiplier,
				Opts = {},
			})
		end
	elseif action == "Heavy" then
		local heavy = school.Heavy
		if not heavy then
			reject(player, action, "NotImplemented")
			return
		end
		if not ready(now, state.BusyUntil) then
			reject(player, action, "Busy")
			return
		end
		local resource: string = heavy.Resource or "Stamina"
		if not self:Spend(player, resource, heavy.Cost or 0) then
			reject(player, action, resource)
			return
		end
		state.BusyUntil = nextReady(now, state.BusyUntil, heavy.Busy or 0)
		state.Combo = 0
		state.ComboExpires = 0
		state.Blocking = false
		fireEffect("Swing", { Character = character, Kind = "Heavy", Combo = 1 }, root.Position, player)
		if isProjectileSchool then
			task.delay(heavy.HitDelay or school.HitDelay or 0, fireShots, ctx, state.Token, aimDir, {
				Kind = heavy.Projectile or school.Attack.Projectile or "Arrow",
				Multiplier = heavy.Multiplier or 1,
				Pierce = heavy.Pierce,
				Explode = heavy.Explode,
				Stagger = heavy.Stagger == true,
			} :: Shot)
		else
			scheduleMelee(
				ctx,
				state.Token,
				aimDir,
				heavy.HitDelay or school.HitDelay or 0,
				heavy.Hits or 1,
				heavy.HitInterval or DEFAULT_HIT_INTERVAL,
				{
					Range = heavy.Range or school.Range,
					Multiplier = heavy.Multiplier or 1,
					BackCrit = heavy.BackCrit == true,
					Opts = { Stagger = heavy.Stagger == true, BreaksBlock = heavy.BreaksBlock == true },
				}
			)
		end
	elseif action == "Dodge" then
		local dodge = Balance.Dodge
		if not ready(now, state.DodgeReadyAt) then
			reject(player, action, "Cooldown")
			return
		end
		if not self:Spend(player, "Stamina", school.DodgeCost or dodge.Cost) then
			reject(player, action, "Stamina")
			return
		end
		state.DodgeReadyAt = nextReady(now, state.DodgeReadyAt, dodge.Cooldown)
		state.DodgeStart = now
		state.IFrameUntil = now + dodge.IFrames + Balance.LatencyGrace
		state.PerfectUsed = false
		state.Blocking = false
		-- GDD 5.2: a dodge cancels attack recovery, but not the swing that is already coming.
		state.BusyUntil = math.min(state.BusyUntil, now)
	elseif action == "BlockStart" then
		local block = school.Block
		if not block then
			reject(player, action, "NotImplemented")
			return
		end
		if not ready(now, state.BusyUntil) then
			reject(player, action, "Busy")
			return
		end
		state.Blocking = true
		state.BlockResource = block.Resource or "Stamina"
		if now - state.LastBlockStart >= PARRY_REARM then
			state.ParryUntil = now + (block.ParryWindow or Balance.Block.ParryWindow) + Balance.LatencyGrace
		else
			state.ParryUntil = 0
		end
		state.LastBlockStart = now
	else
		-- Skill1..Skill4
		local index = tonumber(string.sub(action, 6))
		local list = Skills[ctx.School]
		local skill = if list and index then list[index] else nil
		if not skill then
			reject(player, action, "Locked")
			return
		end
		if not skill.Implemented or not KNOWN_KINDS[skill.Kind or "Melee"] then
			reject(player, action, "NotImplemented")
			return
		end
		if masteryLevel(player, ctx.School) < (skill.Mastery or 1) then
			reject(player, action, "Locked")
			return
		end
		if not ready(now, state.BusyUntil) then
			reject(player, action, "Busy")
			return
		end
		local readyAt = state.Cooldowns[skill.Id] or 0
		if not ready(now, readyAt) then
			reject(player, action, "Cooldown")
			return
		end
		local resource: string = skill.Resource or "Stamina"
		if not self:Spend(player, resource, skill.Cost or 0) then
			reject(player, action, resource)
			return
		end
		state.Cooldowns[skill.Id] = nextReady(now, readyAt, skill.Cooldown or 0)
		state.BusyUntil = nextReady(now, state.BusyUntil, skill.Busy or 0)
		state.Combo = 0
		state.ComboExpires = 0
		state.Blocking = false

		local kind: string = skill.Kind or "Melee"
		local token = state.Token
		if kind == "Melee" then
			fireEffect("Swing", { Character = character, Kind = "Skill", Combo = 1 }, root.Position, player)
			scheduleMelee(ctx, token, aimDir, skill.HitDelay or school.HitDelay or 0, skill.Hits or 1, skill.HitInterval or DEFAULT_HIT_INTERVAL, {
				Range = skill.Range or school.Range,
				Multiplier = skill.Multiplier or 1,
				Backstab = skill.Backstab,
				Opts = { Stun = skill.Stun, BreaksBlock = skill.BreaksBlock == true, Stagger = skill.Stagger == true },
			})
		elseif kind == "Dash" then
			startDash(ctx, token, aimDir, root, skill)
		elseif kind == "Counter" then
			state.CounterUntil = now + (skill.Window or 0) + Balance.LatencyGrace
			state.CounterSkill = skill
			player:SetAttribute("CounterUntil", serverNow() + (skill.Window or 0))
			fireEffect("Buff", { Character = character, Kind = "Counter", Duration = skill.Window or 0 }, root.Position)
		elseif kind == "Buff" then
			startBuff(ctx, state, root, skill, now)
		elseif kind == "Projectile" then
			fireEffect("Swing", { Character = character, Kind = "Skill", Combo = 1 }, root.Position, player)
			task.delay(skill.HitDelay or school.HitDelay or 0, fireShots, ctx, token, aimDir, {
				Kind = skill.Projectile or (school.Attack and school.Attack.Projectile) or "Arrow",
				Multiplier = skill.Multiplier or 1,
				Pierce = skill.Pierce,
				Explode = skill.Explode,
				Count = skill.Count,
				Spread = skill.Spread,
				Burn = skill.Burn == true,
				Slow = skill.Slow,
				Mark = skill.Mark,
				Chain = skill.Chain,
				Stagger = skill.Stagger == true,
			} :: Shot)
		elseif kind == "Heal" then
			fireEffect("Swing", { Character = character, Kind = "Skill", Combo = 1 }, root.Position, player)
			startHeal(ctx, token, skill)
		end
	end
end

-- Public API -------------------------------------------------------------------

-- Deals monster (or other source) damage to a player. Applies dodge i-frames and the perfect dodge refund,
-- Counter (opts.Source = attacking monster model), parry, block with its resource cost, guard break,
-- Defensive Stance and Defense.
function CombatService:DamagePlayer(
	player: Player,
	rawDamage: number,
	sourcePosition: Vector3,
	opts: { Unavoidable: boolean?, Source: Instance?, Slow: { Amount: number, Duration: number }? }?
): string
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent == nil then
		return "Ignored"
	end
	if typeof(rawDamage) ~= "number" or rawDamage ~= rawDamage or rawDamage <= 0 then
		return "Ignored"
	end
	local character, humanoid, root = getAlive(player)
	if not character or not humanoid or not root then
		return "Ignored"
	end
	if character:FindFirstChildOfClass("ForceField") then
		return "Ignored" -- spawn protection
	end

	local state = getState(player)
	local now = os.clock()
	local unavoidable = opts ~= nil and opts.Unavoidable == true
	state.LastCombat = now

	-- Dodge
	if not unavoidable and now < state.IFrameUntil then
		if not state.PerfectUsed and now - state.DodgeStart <= Balance.Dodge.PerfectWindow + Balance.LatencyGrace then
			state.PerfectUsed = true
			addResource(player, "Stamina", Balance.Dodge.PerfectRefund)
		end
		fireEffect("PlayerHit", { Character = character, Amount = 0, Result = "Dodged" }, root.Position)
		return "Dodged"
	end

	-- Counter Strike: the next hit is fully blocked and answered.
	if now < state.CounterUntil then
		local skill = state.CounterSkill
		state.CounterUntil = 0
		state.CounterSkill = nil
		player:SetAttribute("CounterUntil", 0)
		local source = if opts then opts.Source else nil
		if skill and typeof(source) == "Instance" then
			local model = MonsterSvc:GetMonster(source)
			if model and (modelPosition(model) - root.Position).Magnitude <= (skill.Range or 0) then
				local ctx = buildCtx(player, character)
				if ctx then
					dealDamage(ctx, model, skill.CounterMultiplier or 1, nil)
				end
			end
		end
		fireEffect("PlayerHit", { Character = character, Amount = 0, Result = "Blocked" }, root.Position)
		return "Blocked"
	end

	local result = "Hit"
	local damage = rawDamage

	-- Block and parry (front only, GDD 5.3)
	if state.Blocking and isInFront(root, sourcePosition) then
		local weaponDef = CharacterSvc:GetWeapon(player)
		local schoolName = if weaponDef then weaponDef.School else nil
		local school = if schoolName then Weapons.Schools[schoolName] else nil
		if now <= state.ParryUntil then
			-- Bulwark: a parry restores Stamina.
			if schoolName == "Sword" and hasPassive(player, "Sword") then
				addResource(player, "Stamina", Skills.Passives.Sword.ParryStamina)
			end
			fireEffect("PlayerHit", { Character = character, Amount = 0, Result = "Parried" }, root.Position)
			return "Parried"
		end
		local block = if school then school.Block else nil
		local reduction = if block then (block.Reduction or 0) else 0
		if reduction > 0 then
			local resource: string = block.Resource or "Stamina"
			local blocked = rawDamage * reduction
			local cost = blocked * BLOCK_COST_PER_DAMAGE
			local available = getResource(player, resource)
			if resource == "Stamina" then
				state.LastStaminaSpend = now
			end
			if available >= cost and available > 0 then
				player:SetAttribute(resource, available - cost)
				damage = rawDamage - blocked
				result = "Blocked"
			else
				-- Guard break: what is left of the resource absorbs what it can, the rest goes through.
				local absorbed = available / BLOCK_COST_PER_DAMAGE
				player:SetAttribute(resource, 0)
				damage = math.max(0, rawDamage - absorbed)
				stun(state, now + Balance.Block.GuardBreakStun)
				result = "GuardBreak"
			end
		end
	end

	local final = 0
	if damage > 0 then
		local stats = CharacterSvc:GetStats(player)
		local defense = if stats then stats.Defense else Balance.Stats.BasePrimary
		local stance = if now < state.StanceUntil then state.StanceMultiplier else 1
		final = math.max(1, math.floor(damage * Formulas.DamageTaken(defense) * stance + 0.5))
		humanoid.Health = math.max(0, humanoid.Health - final)
	end
	fireEffect("PlayerHit", { Character = character, Amount = final, Result = result }, root.Position)

	-- opts.Slow = { Amount, Duration } (spider web): applies on a hit or an ordinary block, not on a guard break,
	-- parry, dodge or Counter. CharacterService sets the attributes the client reads.
	local slow = if opts then (opts :: any).Slow else nil
	if (result == "Hit" or result == "Blocked") and type(slow) == "table" and humanoid.Health > 0 then
		if CharacterSvc and type(CharacterSvc.ApplySlow) == "function" then
			local ok, err = pcall(CharacterSvc.ApplySlow, CharacterSvc, player, slow.Amount, slow.Duration)
			if not ok then
				warn("[CombatService] ApplySlow failed: " .. tostring(err))
			end
		end
	end
	return result
end

function CombatService:Spend(player: Player, resource: string, amount: number): boolean
	if resource ~= "Stamina" and resource ~= "Mana" then
		return false
	end
	if amount <= 0 then
		return true
	end
	local value = getResource(player, resource)
	if value < amount then
		return false
	end
	player:SetAttribute(resource, value - amount)
	if resource == "Stamina" and player.Parent ~= nil then
		getState(player).LastStaminaSpend = os.clock()
	end
	return true
end

-- Blocks Attack, Heavy, skills and BlockStart for `seconds` (used by the weapon swap). Dodge stays allowed.
function CombatService:SetBusy(player: Player, seconds: number)
	if player.Parent == nil or typeof(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return
	end
	local state = getState(player)
	state.BusyUntil = math.max(state.BusyUntil, os.clock() + seconds)
	state.Blocking = false
	state.Combo = 0
	state.ComboExpires = 0
end

function CombatService:IsInCombat(player: Player): boolean
	local state = states[player]
	return state ~= nil and os.clock() - state.LastCombat < Balance.CombatTimeout
end

function CombatService:MarkCombat(player: Player)
	if player.Parent ~= nil then -- never recreate state for a player who already left
		getState(player).LastCombat = os.clock()
	end
end

-- Lifecycle ----------------------------------------------------------------------

function CombatService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	CharacterSvc = registry.CharacterService
	MonsterSvc = registry.MonsterService
	MasterySvc = registry.MasteryService
end

local function regenStep(dt: number)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local state = states[player]
		local blockingWith = if state and state.Blocking then state.BlockResource else nil

		local stamina, maxStamina = getResource(player, "Stamina")
		if maxStamina > 0 then
			if stamina > maxStamina then
				player:SetAttribute("Stamina", maxStamina)
			elseif stamina < maxStamina then
				local lastSpend = if state then state.LastStaminaSpend else 0
				if blockingWith ~= "Stamina" and now - lastSpend >= Balance.Stamina.RegenDelay then
					player:SetAttribute("Stamina", math.min(maxStamina, stamina + Balance.Stamina.RegenPerSecond * dt))
				end
			end
		end

		local mana, maxMana = getResource(player, "Mana")
		if maxMana > 0 then
			if mana > maxMana then
				player:SetAttribute("Mana", maxMana)
			elseif mana < maxMana and blockingWith ~= "Mana" then
				local inCombat = state ~= nil and now - state.LastCombat < Balance.CombatTimeout
				local rate = if inCombat then Balance.Mana.RegenInCombat else Balance.Mana.RegenOutOfCombat
				player:SetAttribute("Mana", math.min(maxMana, mana + maxMana * rate * dt))
			end
		end
	end
end

function CombatService:Start()
	Projectiles.Configure(function(instance: Instance): Model?
		return MonsterSvc:GetMonster(instance)
	end)

	Net.on("Action", function(player: Player, action: any, aimDir: any, seq: any)
		self:_OnAction(player, action, aimDir, seq)
	end)

	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(REGEN_INTERVAL)
			local now = os.clock()
			local ok, err = pcall(regenStep, now - last)
			if not ok then
				warn("[CombatService] regen error: " .. tostring(err))
			end
			last = now
		end
	end)
end

return CombatService
