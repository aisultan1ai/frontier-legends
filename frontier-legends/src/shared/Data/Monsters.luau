--!strict
-- Monster definitions the client may see (GDD 9.2). Loot tables live on the server only.
-- Look describes the placeholder shape used until real models arrive.
-- Behavior: "Passive" (fights back only), "Aggressive" (attacks within AggroRange), "Flee" (never attacks, runs from
--   players within FleeRange; Attack = nil).
-- Attack.Kind (default "Melee"): "Melee" = circle in front after WindUp (existing);
--   "Charge" = line telegraph Distance x Width for WindUp, then the monster rushes Distance at ChargeSpeed and hits
--   every player on the line once;
--   "Projectile" = after WindUp shoots at the target (Speed, Range); on hit applies Slow = { Amount, Duration } to
--   the player. Melee range still uses Range; projectile monsters keep their distance at Range * 0.8.
-- Skinnable: after death a carcass stays CarcassTime seconds; contributors can skin it once each (Hunter profession,
--   GDD 6.4): Item x Count (+1 per Balance.Skinning.BonusEvery Hunter levels), Hunter XP. Level = Hunter level needed.
-- Pack: spawn markers of this monster spawn in groups of Pack[1]..Pack[2] around one point (wolves, GDD 9.2).
-- Slice 6 (dungeon) fields:
-- Guard: blocks in front (GDD 9.2) until Posture exists. Hits from within Angle degrees of its facing deal
--   (1 - Reduction); the guard drops during its wind-up, for OpenAfterStrike s after a strike and for BreakTime s
--   after any Stagger or Stun. Back hits always land in full. A reduced hit sends Effect "GuardBlock" { Position }.
-- Boss: immune to Stun/Stagger/Slow/Taunt and parry-stun; no MonsterSpawn leash (the Brain keeps it in its arena).
-- Brain: name of a module in server Systems/Brains that replaces the generic AI for this monster.
-- FixedHealth: max health regardless of level; the spawner may still pass a party-scaled MaxHealth.
-- Leash (optional): studs from its spawn point before it gives up and returns; default Balance.Monster.Leash.
-- Forest Guardian (world boss, Data/WorldBosses) and the "Сердце леса" chain (Data/Quests, Type Hidden).
-- Main quests 7-12 fields (B, MonsterService):
--   Attack.Kind "Slam" = a disc of Attack.Radius (default Range) centred on the monster, after the usual
--   telegraph and WindUp.
--   Elite = true sets the model attribute Elite (nameplate).
--   Summon = { MonsterId, Count = { lo, hi }, AtHealth = { fractions }, Level?, Telegraph?, Radius?, MaxAlive?,
--   XPMultiplier? }: adds rise once per threshold (latched on the lowest health), attack the summoner's target and
--   drop no loot; they despawn if the summoner goes home or respawns.
--   Asset (a name or a list of names in Assets.Monsters) and AssetScale: a model borrowed while this monster has no
--   model of its own; Assets.Monsters.<id> always wins.
-- Zone fields (Slice 9, review 2026-12 hub-zones section 5; B, MonsterService):
--   AssetTint (Color3): tints a borrowed model (SurfaceAppearance.Color, else the part Color) - frost_wolf on the
--   wild wolf until it has a model of its own.
--   Attack.Knockback (studs/s): pushes a player it hits away (Effect "PlayerHit" Knockback; the client applies it).
--   Knockback (number, default 1): how far crits and heavy hits push this monster (0 = never).
--   Special (optional, Plan 1.0): a second attack table like Attack (same kinds) plus Name, Cooldown (how often)
--   and MinRange. Used when ready and the target is within Range (beyond MinRange); recovery after it is
--   Attack.Cooldown. One packmate at a time. Projectile extras: ShotRadius, ProjectileKind (client style).
--   VisualScale (number, default 1): extra scale for the model on top of the level scale and AssetScale, when
--   Look.Size was grown past the size the model was built at.
--   Population: zone servers with Balance.Monster.Population.From+ players add monsters to MonsterSpawn markers.

local Monsters = {
	forest_slime = {
		Name = "Forest Slime",
		Level = { 1, 3 },
		Behavior = "Passive", -- attacks only after being hit
		HealthMultiplier = 1,
		XP = { 15, 15 }, -- at min level, at max level
		MoveSpeed = 8,
		AggroRange = 0,
		Attack = { Damage = 6, Range = 4, WindUp = 0.6, Cooldown = 1.8 },
		-- Special: a teaching attack. A slow, readable hop that barely hurts (Plan 1.0).
		Special = { Name = "Belly Flop", Kind = "Slam", Damage = 3, Range = 3, Radius = 4, WindUp = 1.0, Cooldown = 9,
			Knockback = 10 },
		Look = { Shape = "Ball", Size = Vector3.new(3, 3, 3), Color = Color3.fromRGB(110, 190, 90), Transparency = 0.2 },
	},
	-- Meadow elite (Slime King hollow): jump slam, calls forest slimes, borrows the slime model at 2.2x.
	slime_king = {
		Name = "Slime King",
		Level = { 5, 5 },
		Behavior = "Aggressive",
		Elite = true,
		HealthMultiplier = 4, -- 840 HP
		XP = { 250, 250 },
		MoveSpeed = 7,
		AggroRange = 18,
		Leash = 30,
		Knockback = 0,
		Attack = { Kind = "Slam", Damage = 16, Range = 5, Radius = 7, WindUp = 1.2, Cooldown = 3.2, Knockback = 28 },
		Summon = { MonsterId = "forest_slime", Count = { 2, 3 }, AtHealth = { 0.6, 0.3 }, Level = 2, Telegraph = 1.2,
			Radius = 4, MaxAlive = 5, XPMultiplier = 0.5 },
		Look = { Shape = "Ball", Size = Vector3.new(6.6, 6.6, 6.6), Color = Color3.fromRGB(90, 175, 70), Transparency = 0.2 },
		Asset = "forest_slime", -- until Assets.Monsters.slime_king exists
		AssetScale = 2.2,
	},
	wild_wolf = {
		Name = "Wild Wolf",
		Level = { 3, 6 },
		Pack = { 2, 3 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 35, 55 },
		MoveSpeed = 16,
		AggroRange = 30,
		Attack = { Damage = 9, Range = 6, WindUp = 0.6, Cooldown = 2.0 }, -- softened: packs of 3 were deadly at L4-7 (slice 4 playtest)
		-- Special: no harder than the bite; one wolf per pack at a time (packs of 3 were deadly at L4-7).
		Special = { Name = "Pounce", Kind = "Charge", Damage = 9, Range = 9, MinRange = 4, WindUp = 0.9, Cooldown = 8,
			Distance = 9, Width = 3, ChargeSpeed = 40 },
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 1, XP = 12 },
		VisualScale = 1.25, -- x1.25 bigger (owner, 2026-12-16): hitbox, reach and model together
		Look = { Shape = "Block", Size = Vector3.new(2.5, 3.125, 6.25), Color = Color3.fromRGB(120, 120, 125), Transparency = 0 },
	},
	thornback_boar = {
		Name = "Thornback Boar",
		Level = { 6, 9 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 70, 95 },
		MoveSpeed = 14,
		AggroRange = 28,
		Attack = { Kind = "Charge", Damage = 24, Range = 16, WindUp = 0.8, Cooldown = 3, Distance = 18, Width = 4, ChargeSpeed = 45 },
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 2, XP = 18 },
		Look = { Shape = "Block", Size = Vector3.new(3, 3, 5.5), Color = Color3.fromRGB(105, 75, 55), Transparency = 0 },
	},
	-- Forest, Mossy Ravine (lv 10-12): a moss-coated wolf that waits low and lunges. Borrows the wild wolf, mossy.
	ravine_stalker = {
		Name = "Ravine Stalker",
		Level = { 10, 12 },
		Pack = { 1, 2 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 120, 150 },
		MoveSpeed = 15,
		AggroRange = 22,
		Attack = { Kind = "Charge", Damage = 20, Range = 15, WindUp = 0.7, Cooldown = 3.0, Distance = 15, Width = 4.4,
			ChargeSpeed = 55 },
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 3, XP = 22 },
		VisualScale = 1.25,
		Look = { Shape = "Block", Size = Vector3.new(2.75, 3, 6.9), Color = Color3.fromRGB(90, 120, 75), Transparency = 0 },
		Asset = "wild_wolf", -- until Assets.Monsters.ravine_stalker exists
		AssetScale = 1.1,
		AssetTint = Color3.fromRGB(116, 160, 107), -- offsets the warmer wolf fur v2, stays mossy
	},
	-- Iron Hills top tier: the wild wolf in a frost coat; its bite slows (frost).
	frost_wolf = {
		Name = "Frost Wolf",
		Level = { 11, 13 },
		Pack = { 2, 3 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 130, 170 },
		MoveSpeed = 16,
		AggroRange = 30,
		Attack = { Damage = 16, Range = 6, WindUp = 0.6, Cooldown = 2.0, Slow = { Amount = 0.3, Duration = 2 } },
		Special = { Name = "Frost Breath", Kind = "Projectile", Damage = 14, Range = 10, MinRange = 3, WindUp = 1.0,
			Cooldown = 8, Speed = 45, ShotRadius = 1.5, ProjectileKind = "IceSpear",
			Slow = { Amount = 0.35, Duration = 2.5 } },
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 3, XP = 24 },
		VisualScale = 1.25,
		Look = { Shape = "Block", Size = Vector3.new(2.5, 3.125, 6.25), Color = Color3.fromRGB(200, 225, 240), Transparency = 0 },
		Asset = "wild_wolf", -- until Assets.Monsters.frost_wolf exists
		AssetTint = Color3.fromRGB(172, 206, 255), -- cooler to offset the warmer wolf fur v2 (G, 2026-12-16)
	},
	-- Iron Hills middle tier (east ledges): grazes, charges whoever comes close and butts them back.
	ridge_goat = {
		Name = "Ridge Goat",
		Level = { 9, 11 },
		Pack = { 1, 2 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 100, 130 },
		MoveSpeed = 15,
		AggroRange = 18,
		Attack = { Kind = "Charge", Damage = 22, Range = 18, WindUp = 0.8, Cooldown = 3.2, Distance = 20, Width = 5,
			ChargeSpeed = 48, Knockback = 35 },
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 2, XP = 20 },
		VisualScale = 1.25,
		Look = { Shape = "Block", Size = Vector3.new(3, 4, 5.6), Color = Color3.fromRGB(190, 180, 160), Transparency = 0 },
	},
	cave_spider = {
		Name = "Cave Spider",
		Level = { 8, 12 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 90, 130 },
		MoveSpeed = 15,
		AggroRange = 26,
		Attack = { Kind = "Projectile", Damage = 18, Range = 24, WindUp = 0.6, Cooldown = 2.4, Speed = 60, Slow = { Amount = 0.4, Duration = 2.5 } },
		Look = { Shape = "Block", Size = Vector3.new(4, 1.6, 4), Color = Color3.fromRGB(60, 55, 70), Transparency = 0 },
	},
	meadow_rabbit = {
		Name = "Meadow Rabbit",
		Level = { 1, 1 },
		Behavior = "Flee", -- harmless, gives no XP; needed later for the Rabbit Kingdom secret (GDD 2.3)
		HealthMultiplier = 0.3,
		XP = { 0, 0 },
		MoveSpeed = 18,
		AggroRange = 0,
		FleeRange = 14,
		Attack = nil,
		Look = { Shape = "Ball", Size = Vector3.new(2.4, 2.4, 2.4), Color = Color3.fromRGB(205, 190, 170), Transparency = 0 },
	},
	-- Training Ground (GDD 2.2): never moves (MoveSpeed 0), hits back slowly with a long telegraph so new players
	-- can practise dodge, block and parry. Tiny XP, no loot table.
	-- Ancient Ruins (dungeon place only, GDD 9.2 / 9.3). HP 420-540 from the base formula (60 + 30 x level).
	ruin_skeleton = {
		Name = "Ruin Skeleton",
		Level = { 12, 16 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 140, 180 },
		MoveSpeed = 13,
		AggroRange = 30,
		Attack = { Damage = 20, Range = 5, WindUp = 0.7, Cooldown = 2.2 },
		-- Special: the Guard drops for OpenAfterStrike after the rush, its one opening.
		Special = { Name = "Shield Rush", Kind = "Charge", Damage = 20, Range = 10, MinRange = 4, WindUp = 1.0,
			Cooldown = 8, Distance = 10, Width = 3.5, ChargeSpeed = 38, Knockback = 25 },
		Guard = { Reduction = 0.5, Angle = 60, OpenAfterStrike = 1.0, BreakTime = 2.5 },
		Look = { Shape = "Block", Size = Vector3.new(2.4, 5.5, 2), Color = Color3.fromRGB(205, 200, 180), Transparency = 0 },
	},
	ruin_warden = {
		Name = "Ruin Warden",
		Level = { 15, 15 },
		Behavior = "Aggressive",
		Boss = true,
		Brain = "RuinWarden",
		FixedHealth = 6000, -- DungeonService passes the party-scaled MaxHealth (Dungeons.ancient_ruins.Boss)
		HealthMultiplier = 1,
		XP = { 2000, 2000 },
		MoveSpeed = 12,
		AggroRange = 60,
		Attack = { Damage = 45, Range = 9, WindUp = 1.0, Cooldown = 2.5 }, -- Shield Slam; the Brain adds Rush and Whirlwind
		Look = { Shape = "Block", Size = Vector3.new(5, 10, 4), Color = Color3.fromRGB(150, 140, 120), Transparency = 0 },
	},
	-- "Сердце леса" (GDD 10.1, E's design): deep-forest content for levels 16-18, open to everyone.
	blight_thornling = {
		Name = "Blight Thornling",
		Level = { 16, 18 },
		Pack = { 2, 3 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 190, 230 },
		MoveSpeed = 14,
		AggroRange = 26,
		Attack = { Damage = 24, Range = 5, WindUp = 0.6, Cooldown = 2.0 },
		Special = { Name = "Thorn Spit", Kind = "Projectile", Damage = 18, Range = 18, MinRange = 6, WindUp = 1.0,
			Cooldown = 6, Speed = 60, ShotRadius = 1, ProjectileKind = "Thorn" },
		Look = { Shape = "Block", Size = Vector3.new(2.5, 3.5, 2.5), Color = Color3.fromRGB(95, 105, 80), Transparency = 0 },
	},
	-- Guardian's Reach (lv 18-20, around the Glade): a hulking thornling that slams the ground. Borrows the
	-- thornling model at 1.5x, darker. Keep its markers 40+ studs outside the Guardian's arena (its leash is 30).
	blight_brute = {
		Name = "Blight Brute",
		Level = { 18, 20 },
		Pack = { 1, 2 },
		Behavior = "Aggressive",
		HealthMultiplier = 1.6,
		XP = { 260, 300 },
		MoveSpeed = 12,
		AggroRange = 24,
		Leash = 30,
		Knockback = 0.5,
		Attack = { Kind = "Slam", Damage = 34, Range = 5, Radius = 6, WindUp = 1.0, Cooldown = 2.8, Knockback = 30 },
		Look = { Shape = "Block", Size = Vector3.new(3.75, 5.25, 3.75), Color = Color3.fromRGB(80, 70, 85), Transparency = 0 },
		Asset = "blight_thornling", -- until Assets.Monsters.blight_brute exists
		AssetScale = 1.5,
		AssetTint = Color3.fromRGB(150, 120, 165),
	},
	heartbound_golem = { -- awakened Moss Golem, a mini boss in its hollow (one spawn, 10 min respawn); not a Boss
		Name = "Heartbound Golem",
		Level = { 18, 18 },
		Behavior = "Aggressive",
		Elite = true, -- mini boss: elite badge and a Posture bar; HP, XP and loot unchanged (Plan 1.0)
		HealthMultiplier = 8,
		XP = { 1500, 1500 },
		MoveSpeed = 9,
		AggroRange = 24,
		Leash = 30, -- stays in its hollow (B, E-quests.md §3)
		Attack = { Damage = 50, Range = 8, WindUp = 1.1, Cooldown = 2.8 },
		Special = { Name = "Heartquake", Kind = "Slam", Damage = 60, Range = 9, Radius = 10, WindUp = 1.4,
			Cooldown = 10, Knockback = 38 },
		-- At half health the Blight in its hollow answers: 2 thornlings at their lowest level (count for their quests).
		Summon = { MonsterId = "blight_thornling", Count = { 2, 2 }, AtHealth = { 0.5 }, Level = 16, Telegraph = 1.2,
			Radius = 6, MaxAlive = 2, XPMultiplier = 0.5 },
		Look = { Shape = "Block", Size = Vector3.new(6, 9, 5), Color = Color3.fromRGB(90, 115, 75), Transparency = 0 },
		Asset = { "moss_golem_veteran", "moss_golem" }, -- shares the golem model with moss_golem
	},
	ancient_spider = { -- elite brood mother (GDD 9.2), Iron Cave nest; borrows the cave spider veteran model
		Name = "Ancient Spider",
		Level = { 10, 10 },
		Behavior = "Aggressive",
		Elite = true,
		HealthMultiplier = 3, -- 1 080 HP
		XP = { 450, 450 },
		MoveSpeed = 13,
		AggroRange = 30,
		Leash = 35,
		Attack = { Kind = "Projectile", Damage = 26, Range = 24, WindUp = 0.7, Cooldown = 2.2, Speed = 60,
			Slow = { Amount = 0.45, Duration = 2.5 } },
		Summon = { MonsterId = "cave_spider", Count = { 2, 3 }, AtHealth = { 0.66, 0.33 }, Level = 8, Telegraph = 1.2,
			Radius = 4, MaxAlive = 5, XPMultiplier = 0.5 }, -- spiderlings count for "Kill cave_spider"
		Look = { Shape = "Block", Size = Vector3.new(6.4, 2.56, 6.4), Color = Color3.fromRGB(45, 40, 55), Transparency = 0 },
		Asset = "cave_spider_veteran", -- until Assets.Monsters.ancient_spider exists
		AssetScale = 1.6, -- the borrowed model is sized for cave_spider (4 x 1.6 x 4)
	},
	moss_golem = { -- mini boss (GDD 9.2), deep forest, one spawn with a 10 min respawn; no Ancient Core yet
		Name = "Moss Golem",
		Level = { 12, 12 },
		Behavior = "Aggressive",
		Elite = true, -- mini boss: elite badge and a Posture bar; HP, XP and loot unchanged (Plan 1.0)
		HealthMultiplier = 10, -- 4 200 HP
		XP = { 1000, 1000 },
		MoveSpeed = 9,
		AggroRange = 22,
		Leash = 30,
		Attack = { Kind = "Slam", Damage = 38, Range = 6, Radius = 9, WindUp = 1.3, Cooldown = 3.2 }, -- ground slam
		Look = { Shape = "Block", Size = Vector3.new(6, 9, 5), Color = Color3.fromRGB(95, 120, 80), Transparency = 0 },
	},
	-- Forest Guardian (world boss, GDD 9.4). Spawned only by WorldBossService (Data/WorldBosses.forest_guardian).
	forest_guardian = {
		Name = "Forest Guardian",
		Level = { 20, 20 },
		Behavior = "Aggressive",
		Boss = true,
		Brain = "ForestGuardian",
		FixedHealth = 60000, -- WorldBossService sets PerParticipant x participants at engage (and tops up in phase 1)
		HealthMultiplier = 1,
		XP = { 0, 0 }, -- XP goes through WorldBossService (contribution rules)
		MoveSpeed = 10,
		AggroRange = 50,
		Attack = { Damage = 55, Range = 10, WindUp = 1.0, Cooldown = 2.5 }, -- Stomp; the Brain adds the rest
		Look = { Shape = "Block", Size = Vector3.new(12, 18, 10), Color = Color3.fromRGB(85, 110, 60), Transparency = 0 },
	},
	guardian_sprout = { -- summoned only; heals the Guardian while alive (Sap link)
		Name = "Guardian Sprout",
		Level = { 18, 18 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 0, 0 },
		MoveSpeed = 11,
		AggroRange = 40,
		Attack = { Damage = 22, Range = 5, WindUp = 0.7, Cooldown = 2.0 },
		Look = { Shape = "Block", Size = Vector3.new(2.5, 4, 2.5), Color = Color3.fromRGB(120, 170, 70), Transparency = 0 },
	},
	guardian_root = { -- Root Prison: holds one player until broken; never attacks or moves
		Name = "Binding Roots",
		Level = { 20, 20 },
		Behavior = "Passive",
		FixedHealth = 900,
		HealthMultiplier = 1,
		XP = { 0, 0 },
		MoveSpeed = 0,
		AggroRange = 0,
		Attack = nil,
		Look = { Shape = "Block", Size = Vector3.new(4, 5, 4), Color = Color3.fromRGB(90, 70, 45), Transparency = 0 },
	},
	training_dummy = {
		Name = "Training Dummy",
		Level = { 1, 1 },
		Behavior = "Passive",
		HealthMultiplier = 2,
		XP = { 2, 2 },
		MasteryCap = 3, -- hitting dummies gives weapon mastery only below this mastery level
		MoveSpeed = 0,
		AggroRange = 0,
		Attack = { Damage = 3, Range = 5, WindUp = 1.0, Cooldown = 2.5 },
		Look = { Shape = "Block", Size = Vector3.new(2.5, 5, 2.5), Color = Color3.fromRGB(150, 110, 70), Transparency = 0 },
	},
}

return Monsters
