--!strict
-- Dungeons (GDD 2.x, 9.3; CONTRACTS "Slice 6"). Run flow, scaling and rewards live here; DungeonService reads them.
-- Halls: each DungeonPack marker in a hall spawns max(1, round(PackBase + PackPerPlayer * (players - 1))) monsters.
-- Boss.Health = BaseHealth * (1 + PerPlayer * (players - 1)) (GDD 9.3: 1 player 6000, 4 players 19500).
-- Chest: the first clear of the UTC day gives Full, later clears give Reduced (LootTables on the server).

local Dungeons = {
	ancient_ruins = {
		Name = "Ancient Ruins",
		Place = "AncientRuins", -- key in Data/Places
		Entrance = "ws_ruins", -- Waystone at the entrance on Greenhaven
		Halls = {
			{ PackBase = 2, PackPerPlayer = 0.34, Level = { 12, 13 } },
			{ PackBase = 2, PackPerPlayer = 0.34, Level = { 13, 14 } },
			{ PackBase = 2, PackPerPlayer = 0.67, Level = { 14, 16 } },
		},
		Boss = {
			MonsterId = "ruin_warden",
			BaseHealth = 6000,
			PerPlayer = 0.75,
			-- Summoned at 50 % and 25 % health; summoned adds give no XP or loot.
			Adds = { MonsterId = "ruin_skeleton", Level = 13, Base = 1, PerPlayer = 1, Max = 5, AtHealth = { 0.5, 0.25 } },
			-- Phase 2: after the Whirlwind the Warden is stunned for ExposedTime and takes ExposedBonus more damage.
			Whirlwind = { Radius = 14, WindUp = 1.5, Ticks = 3, TickDamage = 30, Every = 18, ExposedTime = 4, ExposedBonus = 0.5, ParryBonus = 1 },
			Rush = { Length = 30, Width = 6, WindUp = 1.2, Damage = 60, Speed = 55 },
			Slam = { Radius = 9, WindUp = 1.0, Damage = 45 },
			Intro = { Time = 3, Title = "Ruin Warden", Subtitle = "Keeper of the Sealed Hall" },
			BashCombo = { Radius = 7, WindUp = 0.8, Damage = 30, SecondWindUp = 0.5, SecondDamage = 25, ParryPosture = 2.5 },
			Shield = { Time = 3, Reduction = 0.7, Angle = 60, Every = 16, First = 8 },
			LastStand = { AtHealth = 0.15, WindUp = 1.2, InnerRadius = 6, SafeWidth = 10, Damage = 80 },
			Enrage = { After = 420, Speed = 1.15 }, -- 7 min
		},
		Chest = {
			Full = "chest_ruins_full",
			Reduced = "chest_ruins_reduced",
			-- Extra roll in the Full chest only, with bad-luck protection kept in the profile at Counters[Counter].
			Blueprint = { Item = "blueprint_elemental", Chance = 0.15, PityChests = 7, Counter = "RuinsBlueprintPity" },
		},
	},
}

return Dungeons
