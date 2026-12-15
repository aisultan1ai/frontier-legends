--!strict
-- Starting balance values from the GDD (sections 3, 5, 9). Tune numbers here, never inside services.

local Balance = {}

Balance.MaxLevel = 20

-- XP needed to go from `level` to `level + 1` (GDD 3.2): 100 at level 1, 19 000 at level 19.
function Balance.XPToNext(level: number): number
	return 50 * level * level + 50 * level
end

Balance.PrimaryStats = { "Strength", "Agility", "Intelligence", "Defense" }

Balance.Stats = {
	BaseHealth = 100,
	HealthPerLevel = 12,
	BaseMana = 50,
	ManaPerLevel = 5,
	ManaPerIntelligence = 2, -- per point of Intelligence above the base
	BaseStamina = 100,
	BasePrimary = 5, -- Strength, Agility, Intelligence and Defense at level 1
	-- Owner decision: stat points are spent by hand (respec is free in town).
	-- 4 points per level keeps the same total as the GDD's "+1 to every stat per level".
	PointsPerLevel = 4,
	BaseCritChance = 0.05,
	CritPerAgility = 0.001,
	CritMultiplier = 1.5,
}

Balance.Stamina = {
	RegenPerSecond = 25,
	RegenDelay = 0.8, -- seconds after the last spend
}

Balance.Mana = {
	RegenOutOfCombat = 0.03, -- share of max mana per second
	RegenInCombat = 0.01,
}

Balance.CombatTimeout = 3 -- seconds without dealing or taking damage = out of combat

Balance.Dodge = {
	Cost = 25,
	Distance = 8,
	Duration = 0.4,
	IFrames = 0.25,
	Cooldown = 0.6,
	PerfectWindow = 0.15,
	PerfectRefund = 15,
}

Balance.Block = {
	ParryWindow = 0.2,
	GuardBreakStun = 1.2,
}

Balance.LatencyGrace = 0.1 -- added to dodge and parry windows in the player's favour
Balance.HitboxGrace = 1.5 -- extra studs on melee hitboxes for latency

Balance.DamageVariance = { Min = 0.95, Max = 1.05 }
Balance.QualityMultiplier = { Standard = 1.0, Fine = 1.08, Superior = 1.16, Masterwork = 1.25 }
Balance.EnhancePerLevel = 0.05

Balance.Monster = {
	BaseHealth = 60,
	HealthPerLevel = 30,
	DefensePerLevel = 2,
	SleepDistance = 80, -- AI sleeps when no player is this close
	ThinkInterval = 0.15, -- AI decisions ~7 times per second
	Leash = 45, -- studs from home before a monster gives up
}

Balance.Inventory = {
	Capacity = 60, -- distinct stacks + unique items (GDD 12.2)
}

Balance.Interact = {
	Distance = 12, -- studs from a part tagged Forge or Shop for its remotes to be accepted
}

Balance.WeaponSwap = {
	Duration = 1, -- seconds; only out of combat (GDD 4.5)
}

Balance.Shop = {
	SellRatio = 0.2, -- NPCs buy at 20 % of Value (GDD 11.1)
}

Balance.Professions = {
	List = { "Miner", "Blacksmith", "Hunter" },
	MaxLevel = 20,
}

-- XP a profession needs to go from `level` to `level + 1`.
function Balance.ProfessionXPToNext(level: number): number
	return 30 * level * level + 70 * level
end

Balance.Gathering = {
	Distance = 10, -- studs from the node (GDD 6.3)
	HitInterval = 0.5, -- minimum seconds between hits on any node
	HoldDuration = 0.8, -- ProximityPrompt hold time at Miner level 1
	MinerSpeedPerLevel = 0.02, -- hold time shrinks by 2 % per Miner level
	MinerDoublePerLevel = 0.01, -- chance of a double yield per Miner level
	DefaultHits = 4, -- used when neither the node nor Items[id].Gather sets Hits
	DefaultRespawn = 90,
}

Balance.Forge = {
	CraftFeeRatio = 0.1, -- Gold fee = 10 % of the crafted item's Value (GDD 11.1)
	QualityOrder = { "Standard", "Fine", "Superior", "Masterwork" },
	-- Guaranteed quality by delta = Blacksmith level - recipe level (GDD 7.2); first matching row wins.
	QualitySteps = {
		{ MinDelta = 10, Quality = "Superior" },
		{ MinDelta = 5, Quality = "Fine" },
		{ MinDelta = 0, Quality = "Standard" },
	},
	UpgradeChance = 0.15, -- chance of one quality step above the guarantee
	UncommonBonus = 0.05, -- added when any input is Uncommon or rarer
	EnhanceMax = 10,
	EnhanceGoldPerLevelSq = 50, -- Gold = 50 * targetLevel^2 (GDD 7.3)
	EnhanceStone = "stone_enhance_1",
	-- Per target level: success chance and Enhancement Stones spent.
	Enhance = {
		{ Chance = 1, Stones = 1 },
		{ Chance = 1, Stones = 1 },
		{ Chance = 1, Stones = 2 },
		{ Chance = 1, Stones = 2 },
		{ Chance = 1, Stones = 2 },
		{ Chance = 0.85, Stones = 3 },
		{ Chance = 0.70, Stones = 3 },
		{ Chance = 0.55, Stones = 4 },
		{ Chance = 0.40, Stones = 5 },
		{ Chance = 0.30, Stones = 6 },
	},
	FailBonus = 0.05, -- each failed try on an item adds 5 % to its next try; reset on success
	Dismantle = {
		ReturnRatio = 0.3, -- share of recipe inputs returned (rounded down per input)
		StoneChance = 0.1, -- chance of 1 Enhancement Stone
		StonesBackFromLevel = 5, -- items at +5 or higher also return part of the stones spent
		StoneReturnRatio = 0.5,
	},
}

-- Weapon mastery (GDD 3.3): one level per school, 1..MaxLevel. Skills unlock at SkillLevels, the passive at PassiveLevel.
Balance.Mastery = {
	MaxLevel = 20,
	SkillLevels = { 1, 5, 10, 15 },
	PassiveLevel = 20,
	XPPerDamage = 0.1, -- mastery XP per point of damage dealt with the school's weapon
	KillShare = 1, -- the killing blow also gives the monster's character XP * KillShare as mastery XP
}

-- XP a school's mastery needs to go from `level` to `level + 1`.
function Balance.MasteryXPToNext(level: number): number
	return 40 * level * level + 60 * level
end

-- Status effects on monsters (GDD 5.6).
Balance.Status = {
	BurnRatio = 0.05, -- burn deals this share of the original hit per tick
	BurnDuration = 3,
	BurnTick = 1,
	SkillStunDefault = 1,
	MaxSlow = 0.7, -- slows never cut more than 70 % of move speed
}

Balance.Projectile = {
	MaxLifetime = 3, -- seconds before a projectile is removed
	VerticalAim = 0.6, -- max |aimDir.Y| accepted for projectiles (about 37 degrees up or down)
}

Balance.Targeting = {
	LockRange = 60, -- studs for Tab / R3 target lock
	AssistAngle = 30, -- degrees of aim assist toward the locked or nearest target
}

-- Potion of Insight (GDD 3.5): +50 % character and mastery XP (not professions), timer counts online time only.
Balance.XPBoost = {
	Multiplier = 1.5,
	MaxSeconds = 3600,
}

-- Daily login rewards (GDD 3.5, 11.2): day N of a streak of consecutive UTC days; a missed day restarts at day 1,
-- day 7 restarts the cycle. Gold, Items { [id] = count }, Gems.
Balance.LoginRewards = {
	{ Gold = 50 },
	{ Gold = 75, Items = { potion_health_small = 2 } },
	{ Items = { potion_xp = 1 } },
	{ Gold = 100 },
	{ Items = { potion_health_small = 3, stone_enhance_1 = 1 } },
	{ Gold = 150 },
	{ Items = { potion_xp = 1 }, Gems = 5 },
}

Balance.Waystone = {
	ActivateDistance = 10, -- studs; walking this close activates a Waystone
	TravelCastTime = 1.5, -- seconds standing still before the teleport (cancelled by damage)
}

Balance.Skinning = {
	CarcassTime = 20, -- seconds a skinnable carcass stays after death
	HoldDuration = 1.2,
	BonusEvery = 5, -- +1 item per this many Hunter levels
	Distance = 10,
}

Balance.Quests = {
	MaxActive = 10, -- main quests do not count
	DailyCount = 3, -- daily quests offered per UTC day (GDD 10.1)
	ReachCheckInterval = 1, -- seconds between "Reach" objective checks
}

Balance.StartingGold = 100
Balance.AutosaveInterval = 300
Balance.RespawnDelay = 5

-- Monster size by level (models phase). Scale = 1 + MaxBonus * (level - min) / (max - min) within the type's Level range.
-- A monster at the top of a range wider than one level uses the "<id>_veteran" model (glowing rune markings) if one exists.
Balance.MonsterScale = { MaxBonus = 0.25, VeteranAtTopLevel = true }

return Balance
