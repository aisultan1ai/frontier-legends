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

-- Posture (GDD 5.3-5.4): elites and bosses. Fill amounts are bar points; the bar is EliteMax / BossMax, grown by
-- PerExtraFighter per fighter past the first (up to MaxScale). Break = BreakTime s stunned + BreakBonus damage taken.
Balance.Posture = {
	EliteMax = 100,
	BossMax = 300,
	PerExtraFighter = 0.35,
	MaxScale = 3,
	Parry = 25,
	Heavy = 10,
	Stagger = 8,
	WeakPoint = 4, -- per hit from behind
	PerStunSecond = 12, -- a 1.5 s skill stun = 18
	BehindDot = -0.5, -- the back third
	DecayDelay = 3,
	DecayPerSecond = 8,
	BreakTime = 4,
	BreakBonus = 0.5,
	LockAfterBreak = 6,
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
	-- Busy zone servers (Slice 9): with From+ players, each MonsterSpawn marker of Count >= 2 (not Boss, Elite or
	-- MoveSpeed 0) gets +PerStep monsters, +PerStep more every Step players after that, at most MaxBonus.
	Population = { From = 10, Step = 4, PerStep = 1, MaxBonus = 2 },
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

-- Elemental Blueprint (GDD 6.2): drops only from veteran monsters, with bad-luck protection. Kills counts per player
-- and is kept in the profile (LootService owns it): after PityKills veteran kills without one, the next veteran
-- kill drops it for sure, and the counter resets on any drop.
Balance.ElementalBlueprint = {
	Item = "blueprint_elemental",
	VeteranChance = 0.04,
	PityKills = 40,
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

-- Party (Slice 6, PartyService on Greenhaven): same-server invites only.
Balance.Party = { MaxSize = 4, InviteTimeout = 30, InviteCooldown = 10, MaxOpenInvites = 3, ReformWait = 30 }

-- Dungeon runs (Slice 6, TravelService and DungeonService). Times in seconds.
Balance.Dungeon = {
	MinLevel = 12, -- entry gate (a guide quest joins later with main quests 7-12)
	GatherRadius = 40, -- every member within this many studs of the DungeonEntrance
	Countdown = 5,
	SaveTimeout = 8, -- wait for each member's save before teleporting
	TeleportRetries = 3, -- GDD 13.1
	RetryDelay = 2,
	RunRecordTTL = 7200, -- MemoryStore run record
	ArrivalWait = 60, -- the run starts when every member has loaded, or after this
	TimeLimit = 2400, -- 40 min; no chest on time-out
	TimeWarnings = { 300, 60 },
	ExitDelay = 120, -- after the clear or a failure, everyone returns to Greenhaven
	HallLeash = 60,
	BossResetDelay = 10, -- after a wipe
	ChestHold = 1,
}

-- Profile session lock across teleports (A, PlayerDataService).
Balance.Data = { TeleportLockPoll = 1, TeleportLockWait = 45 }

-- Player-to-player trade (J, TradeService; Slice 8). Same server, inside the town SafeZone. Seconds and studs.
Balance.Trade = {
	MinLevel = 5,
	StartRange = 15, -- both players within this to request or accept
	CancelRange = 30, -- walking farther apart cancels the trade
	RequestTimeout = 20,
	RequestCooldown = 10, -- per requester and target
	MaxSlots = 8, -- items or stacks per side, plus Gold
	MaxGold = 1000000, -- sanity cap per trade
	ConfirmDelay = 3, -- Confirm stays locked this long after any change
	IdleTimeout = 180,
	CompletedCooldown = 5,
	SettleTimeout = 15, -- after a swap: no new trade or teleport until both saves finish
	LogKeep = 20, -- receipts kept in the profile's TradeLog
	LogLargeValue = 10000, -- trades worth more are flagged in the server log
	CheckInterval = 0.5,
}

-- Guilds v1 (J, GuildService; Slice 8). No bank, levels, wars or emblems in v1.
Balance.Guild = {
	CreateLevel = 10,
	CreateCost = 2500,
	MaxMembers = 30,
	MaxOfficers = 5,
	MaxOpenInvites = 5,
	InviteTTL = 300,
	RejoinCooldown = 43200, -- 12 h after leaving or being kicked
	MotdMax = 120,
	LogKeep = 30,
	DisbandMaxMembers = 1, -- the Leader disbands only when alone
	NameMin = 3,
	NameMax = 20,
	TagMin = 2,
	TagMax = 4,
	PresenceTTL = 120,
	PresenceRefresh = 60,
	RecordRefresh = 300,
	RosterCache = 10,
	-- 12-colour palette (owner-approved sheet concepts/23-social/guild-create.png); order = the colour index.
	Colors = {
		Color3.fromRGB(196, 160, 82), -- 1 Gold
		Color3.fromRGB(47, 200, 140), -- 2 Emerald
		Color3.fromRGB(150, 40, 48), -- 3 Crimson
		Color3.fromRGB(64, 96, 190), -- 4 Royal Blue
		Color3.fromRGB(120, 72, 170), -- 5 Amethyst
		Color3.fromRGB(214, 150, 60), -- 6 Amber
		Color3.fromRGB(230, 220, 195), -- 7 Ivory
		Color3.fromRGB(90, 100, 112), -- 8 Slate
		Color3.fromRGB(36, 130, 140), -- 9 Teal
		Color3.fromRGB(46, 96, 56), -- 10 Forest
		Color3.fromRGB(160, 78, 40), -- 11 Rust
		Color3.fromRGB(32, 36, 56), -- 12 Night
	},
	ColorNames = {
		"Gold", "Emerald", "Crimson", "Royal Blue", "Amethyst", "Amber",
		"Ivory", "Slate", "Teal", "Forest", "Rust", "Night",
	},
}

-- Social overlays (J, PlayerMenu and SocialMarkers; Slice 8). Studs.
Balance.Social = { MenuRange = 40, ArrowMinDistance = 40, MaxArrows = 3, TagRange = 60, MaxTags = 20 }

-- Zone travel through the town gates (TravelService, PortalPanel; Slice 9, I-zones-spec.md §2). Seconds and studs.
-- ChargeTime: the solo portal charge. Countdown: a party leader's countdown. PortalRange: the prompt distance.
-- GatherRadius: party members this close to the gate go along. FollowWindow: how long the rest can Follow.
-- ContinueWindow: how long the join-time "Continue in <zone>" card stays. LevelWarnBelow: levels under a zone's
-- range that show amber; more show red.
Balance.Zone = {
	ChargeTime = 1.5,
	Countdown = 5,
	PortalRange = 14,
	GatherRadius = 30,
	FollowWindow = 300,
	ContinueWindow = 120,
	LevelWarnBelow = 2,
}

Balance.Sprint = {
	Speed = 26, -- WalkSpeed while sprinting (base 16); usable in combat
	CheckFactor = 1.3, -- speed check (log / flag only): allowed distance = peak speed x CheckFactor x window + CheckSlack
	CheckSlack = 6, -- studs (dodge, knockback)
	CheckWindow = 1, -- seconds
}

return Balance
