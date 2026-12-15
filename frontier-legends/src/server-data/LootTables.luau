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
			{ Id = "stone_enhance_1", Chance = 0.03, Count = { 1, 1 } }, -- placeholder source until dungeons exist
		},
	},
	-- training_dummy: no table on purpose (LootService:Roll returns quietly for ids without a table).
}

return LootTables
