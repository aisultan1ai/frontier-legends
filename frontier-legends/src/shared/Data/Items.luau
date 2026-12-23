--!strict
-- Stackable items: resources, materials and consumables (GDD 6.1, 7, 11). IDs never change; display names may.
-- Value: base price in Gold. NPCs buy at Value * Balance.Shop.SellRatio; shops sell at their own Price (Data/Shops).
-- Gather: present on resources that come from map nodes tagged ResourceNode (GDD 6.3).
--   Profession = profession that levels up (nil = anyone can gather), Level = profession level needed,
--   Hits = hits before the node is empty for that player, Respawn = seconds until it refills, XP = profession XP per hit.
-- Use: present on consumables (UseItem remote).
-- Only item ids are keys of this table (servers validate ids with Items[id]); display tables live in Data/ItemDisplay.

local Items = {
	-- Resources
	ore_iron = {
		Name = "Iron Ore",
		Category = "Ore",
		Rarity = "Common",
		Value = 4,
		Gather = { Profession = "Miner", Level = 1, Hits = 4, Respawn = 90, XP = 8 },
	},
	ore_silver = {
		Name = "Silver Ore",
		Category = "Ore",
		Rarity = "Uncommon",
		Value = 12,
		Gather = { Profession = "Miner", Level = 8, Hits = 5, Respawn = 150, XP = 16 },
	},
	wood_oak = {
		Name = "Oak Wood",
		Category = "Wood",
		Rarity = "Common",
		Value = 3,
		Gather = { Profession = nil, Level = 1, Hits = 3, Respawn = 60, XP = 0 },
	},
	crystal_mana = {
		Name = "Mana Crystal",
		Category = "Crystal",
		Rarity = "Uncommon",
		Value = 14,
		Gather = { Profession = "Miner", Level = 5, Hits = 3, Respawn = 180, XP = 14 },
	},
	herb_healing = {
		Name = "Healing Herb",
		Category = "Herbs",
		Rarity = "Common",
		Value = 3,
		Gather = { Profession = nil, Level = 1, Hits = 1, Respawn = 60, XP = 0 },
	},

	-- Monster parts
	part_slime_gel = { Name = "Slime Gel", Category = "Monster Parts", Rarity = "Common", Value = 2 },
	part_wolf_fang = { Name = "Wolf Fang", Category = "Monster Parts", Rarity = "Common", Value = 4 },
	part_wolf_pelt = { Name = "Wolf Pelt", Category = "Monster Parts", Rarity = "Uncommon", Value = 8 },
	part_spider_silk = { Name = "Spider Silk", Category = "Monster Parts", Rarity = "Uncommon", Value = 8 }, -- Cave Spider (later)
	part_blighted_sap = { Name = "Blighted Sap", Category = "Monster Parts", Rarity = "Uncommon", Value = 6 }, -- Blight Thornling
	part_goat_horn = { Name = "Goat Horn", Category = "Monster Parts", Rarity = "Uncommon", Value = 10 }, -- Ridge Goat (crafting)
	-- Forest Guardian (GDD 6.1). No use yet: it stockpiles for the next weapon tier's recipes (owner, 2026-12-15).
	part_guardian_bark = { Name = "Guardian Bark", Category = "Monster Parts", Rarity = "Rare", Value = 60 },
	-- Zone-event trophies (Data/ZoneEvents RareDrop, 3 %): cosmetic or display later, never power. Listed with the
	-- parts until the inventory has a Trophy tab; low Value so they are not a gold farm.
	trophy_mother_gel = { Name = "Mother Gel Core", Category = "Monster Parts", Rarity = "Epic", Value = 25 },

	-- Materials (forge)
	ingot_iron = { Name = "Iron Ingot", Category = "Materials", Rarity = "Common", Value = 10 },
	ingot_silver = { Name = "Silver Ingot", Category = "Materials", Rarity = "Uncommon", Value = 28 },
	mat_bowstring = { Name = "Bowstring", Category = "Materials", Rarity = "Common", Value = 18 },
	stone_enhance_1 = { Name = "Enhancement Stone I", Category = "Materials", Rarity = "Uncommon", Value = 60 },
	-- Elemental tier (GDD 6.2 weapon ladder, step 4): one blueprint is spent per Elemental craft (a recipe input).
	-- Drops only from veteran monsters (attribute Veteran), see LootService; bosses and dungeons add sources later.
	blueprint_elemental = { Name = "Elemental Blueprint", Category = "Materials", Rarity = "Epic", Value = 200 },

	-- Quest items: cannot be sold (Value 0, Bound).
	quest_heart_seed = { Name = "Heart Seed", Category = "Quest", Rarity = "Epic", Value = 0, Bound = true }, -- "Сердце леса" step 4 -> 5

	-- Consumables
	potion_xp = {
		Name = "Potion of Insight",
		Category = "Consumables",
		Rarity = "Rare",
		Value = 0, -- cannot be sold (GDD 3.5: bound, not tradeable)
		Bound = true,
		Use = { XPBoost = 900 }, -- +50 % character and mastery XP for 15 min of online time, stacks up to 60 min
	},
	potion_health_small = {
		Name = "Minor Healing Potion",
		Category = "Consumables",
		Rarity = "Common",
		Value = 25,
		Use = { Heal = 0.4, Cooldown = 10 }, -- heals 40 % of max health; shared cooldown for healing potions
	},
}

return Items
