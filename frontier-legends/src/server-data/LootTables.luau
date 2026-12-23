--!strict
-- Server-only loot tables (GDD 9.2). Clients never see chances.
-- Gold = { min, max } rolled once per kill.
-- Drops: each entry rolls on its own. Chance 0..1, Count = { min, max }.
-- An Id from Shared.Data.Items is added as a stack; an Id from Weapons.Items creates unique items.

export type Drop = { Id: string, Chance: number, Count: { number } }
export type Table = { Gold: { number }?, Drops: { Drop }? }

local LootTables: { [string]: Table } = {
	forest_slime = {
		Gold = { 1, 3 },
		Drops = {
			{ Id = "part_slime_gel", Chance = 0.8, Count = { 1, 2 } },
		},
	},
	wild_wolf = {
		Gold = { 3, 6 },
		Drops = {
			{ Id = "part_wolf_fang", Chance = 0.6, Count = { 1, 1 } },
			-- (the 3 % stone_enhance_1 placeholder is gone: the Ancient Ruins are the stone source now)
		},
	},
	-- Zones (Slice 9, review 2026-12 hub-zones section 5).
	slime_king = { -- Meadow elite; its summoned slimes give no loot
		Gold = { 10, 20 },
		Drops = {
			{ Id = "part_slime_gel", Chance = 1, Count = { 3, 5 } },
			{ Id = "potion_health_small", Chance = 0.5, Count = { 1, 1 } },
		},
	},
	frost_wolf = { -- Iron Hills top tier
		Gold = { 9, 14 },
		Drops = {
			{ Id = "part_wolf_fang", Chance = 0.6, Count = { 1, 1 } },
			{ Id = "part_wolf_pelt", Chance = 0.15, Count = { 1, 1 } },
		},
	},
	event_slime_swarm = { -- zone event reward (Data/ZoneEvents meadow_slime_swarm), one roll per rewarded player
		Gold = { 15, 25 },
		Drops = {
			{ Id = "part_slime_gel", Chance = 1, Count = { 3, 5 } },
			{ Id = "potion_health_small", Chance = 0.6, Count = { 1, 2 } },
		},
	},
	-- Small games (ActivityService), one roll per player per day.
	act_stone_circle = { Gold = { 10, 20 }, Drops = {
		{ Id = "herb_healing", Chance = 1, Count = { 1, 2 } },
		{ Id = "potion_health_small", Chance = 0.5, Count = { 1, 1 } },
	} },
	act_frog_choir = { Gold = { 5, 10 }, Drops = { { Id = "potion_health_small", Chance = 0.4, Count = { 1, 1 } } } },
	act_lost_lamb = { Gold = { 8, 14 }, Drops = { { Id = "herb_healing", Chance = 0.6, Count = { 1, 2 } } } },
	act_raided_stores = { Gold = { 15, 25 }, Drops = {
		{ Id = "potion_health_small", Chance = 0.6, Count = { 1, 2 } },
		{ Id = "part_wolf_fang", Chance = 1, Count = { 1, 2 } },
	} },
	-- World chests (ActivityService Kind "Chest"), small and by zone level; after the daily cap only a token.
	chest_meadow = { Gold = { 4, 8 }, Drops = {
		{ Id = "herb_healing", Chance = 0.6, Count = { 1, 2 } },
		{ Id = "part_slime_gel", Chance = 0.4, Count = { 1, 2 } },
		{ Id = "potion_health_small", Chance = 0.1, Count = { 1, 1 } },
	} },
	chest_forest = { Gold = { 10, 18 }, Drops = {
		{ Id = "wood_oak", Chance = 0.6, Count = { 1, 2 } },
		{ Id = "herb_healing", Chance = 0.5, Count = { 1, 2 } },
		{ Id = "crystal_mana", Chance = 0.15, Count = { 1, 1 } },
		{ Id = "potion_health_small", Chance = 0.1, Count = { 1, 1 } },
	} },
	chest_hills = { Gold = { 16, 26 }, Drops = {
		{ Id = "ore_iron", Chance = 0.6, Count = { 1, 3 } },
		{ Id = "ore_silver", Chance = 0.2, Count = { 1, 1 } },
		{ Id = "potion_health_small", Chance = 0.12, Count = { 1, 1 } },
	} },
	ravine_stalker = { -- Forest, Mossy Ravine (lv 10-12)
		Gold = { 8, 12 },
		Drops = {
			{ Id = "part_wolf_fang", Chance = 0.5, Count = { 1, 1 } },
			{ Id = "part_wolf_pelt", Chance = 0.15, Count = { 1, 1 } },
		},
	},
	blight_brute = { -- Forest, Guardian's Reach (lv 18-20)
		Gold = { 14, 20 },
		Drops = {
			{ Id = "part_blighted_sap", Chance = 0.7, Count = { 1, 2 } },
		},
	},
	ridge_goat = { -- Iron Hills middle tier; horns are a modest crafting drop
		Gold = { 7, 11 },
		Drops = {
			{ Id = "part_goat_horn", Chance = 0.25, Count = { 1, 1 } },
		},
	},
	-- training_dummy: no table on purpose (LootService:Roll returns quietly for ids without a table).

	-- Ancient Ruins (Slice 6, session I; GDD 9.2, 9.3). Hall skeletons only: the boss's summoned adds give no loot.
	ruin_skeleton = {
		Gold = { 6, 10 },
		Drops = {
			{ Id = "stone_enhance_1", Chance = 0.06, Count = { 1, 1 } },
		},
	},
	-- The boss chest (DungeonService rolls these, not a monster kill). The first clear of the UTC day opens Full,
	-- later clears Reduced. The Elemental blueprint roll (Full only, with pity) is in Data/Dungeons.Chest.Blueprint.
	chest_ruins_full = {
		Gold = { 250, 350 },
		Drops = {
			{ Id = "stone_enhance_1", Chance = 1, Count = { 3, 4 } },
			{ Id = "potion_xp", Chance = 0.25, Count = { 1, 1 } },
		},
	},
	chest_ruins_reduced = {
		Gold = { 60, 90 },
		Drops = {
			{ Id = "stone_enhance_1", Chance = 1, Count = { 1, 1 } },
		},
	},

	-- Main quests 7-12 (GDD 9.2). The Ancient Spider (elite, Iron Cave nest) and the Moss Golem (mini boss, deep
	-- forest; no Ancient Core until it has a use). Their summoned spiderlings give no loot.
	ancient_spider = {
		Gold = { 25, 40 },
		Drops = {
			{ Id = "part_spider_silk", Chance = 1, Count = { 2, 3 } },
			{ Id = "crystal_mana", Chance = 0.6, Count = { 1, 1 } },
		},
	},
	moss_golem = {
		Gold = { 40, 60 },
		Drops = {
			{ Id = "crystal_mana", Chance = 0.4, Count = { 1, 1 } },
			{ Id = "stone_enhance_1", Chance = 0.25, Count = { 1, 1 } },
		},
	},
	-- Heart of the Forest chain (Slice 7). Thornlings in the Blighted Grove, the golem in its hollow (10 min respawn).
	blight_thornling = {
		Gold = { 8, 14 },
		Drops = {
			{ Id = "part_blighted_sap", Chance = 0.5, Count = { 1, 1 } },
		},
	},
	heartbound_golem = {
		Gold = { 60, 90 },
		Drops = {
			{ Id = "part_blighted_sap", Chance = 1, Count = { 2, 3 } },
			{ Id = "crystal_mana", Chance = 0.35, Count = { 1, 1 } },
			{ Id = "stone_enhance_1", Chance = 0.2, Count = { 1, 1 } },
		},
	},
	-- Forest Guardian (world boss, Slice 7): WorldBossService rolls these per qualified player, not a monster kill.
	-- The first qualified kill of the player's UTC day gets Full (plus the Elemental blueprint pity roll from
	-- Data/WorldBosses Rewards.Blueprint), later kills Reduced. Sprouts and roots give no loot.
	boss_forest_guardian_full = {
		Gold = { 400, 600 },
		Drops = {
			{ Id = "part_guardian_bark", Chance = 1, Count = { 2, 3 } },
			{ Id = "stone_enhance_1", Chance = 1, Count = { 2, 3 } },
			{ Id = "potion_xp", Chance = 0.3, Count = { 1, 1 } },
		},
	},
	boss_forest_guardian_reduced = {
		Gold = { 80, 120 },
		Drops = {
			{ Id = "part_guardian_bark", Chance = 1, Count = { 1, 1 } },
		},
	},
}

return LootTables
