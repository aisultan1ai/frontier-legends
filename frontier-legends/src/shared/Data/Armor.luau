--!strict
-- Armour (GDD 3.1, 7.1; PLAN-1.0 stage 3). 3 sets x 3 crafted slots x 2 tiers = 18 pieces; the Accessory slot exists
-- but has no items yet. Weapons.luau merges Armor.Items into Weapons.Items, so every unique-item path (inventory,
-- forge, trade, shop, loot, quests) sees armour; code that means "a weapon" checks def.School (armour has Slot).
--   Slot: Armor.Slots. Set: Armor.Sets key. Tier: 1 or 2.
--   Stats: flat bonuses at Standard +0 (Formulas.ArmorStats scales them by quality and enhance):
--     Defense, Health, Stamina, Strength, Agility, Intelligence.
--   Value: base price in Gold (sell = Value * Balance.Shop.SellRatio; craft fee = Value * Balance.Forge.CraftFeeRatio).
--   Asset: model name under ServerStorage.Assets.Armor (CONTRACTS "Armour models"); missing = code-built stand-in.
--   Hides: Look pieces this piece hides while it is shown ("Hair" for a closed helm).

local Armor = {}

Armor.Slots = { "Helmet", "Chest", "Boots", "Accessory" }

-- Per set: display name, the school it suits (UI hint and accent colour), the colours of the code-built stand-ins
-- per tier (Base = main surface, Trim = edges and straps, Accent = gem / school colour).
Armor.Sets = {
	Heavy = {
		Name = "Heavy",
		Suits = "Sword",
		Look = {
			[1] = { Base = Color3.fromRGB(122, 126, 134), Trim = Color3.fromRGB(70, 72, 78), Accent = Color3.fromRGB(200, 65, 58), Material = "Metal" },
			[2] = { Base = Color3.fromRGB(196, 202, 212), Trim = Color3.fromRGB(212, 175, 92), Accent = Color3.fromRGB(200, 65, 58), Material = "Metal" },
		},
	},
	Light = {
		Name = "Light",
		Suits = "Daggers",
		Look = {
			[1] = { Base = Color3.fromRGB(112, 82, 58), Trim = Color3.fromRGB(64, 48, 36), Accent = Color3.fromRGB(78, 154, 74), Material = "Leather" },
			[2] = { Base = Color3.fromRGB(58, 52, 66), Trim = Color3.fromRGB(190, 196, 206), Accent = Color3.fromRGB(122, 79, 181), Material = "Leather" },
		},
	},
	Arcane = {
		Name = "Arcane",
		Suits = "Staff",
		Look = {
			[1] = { Base = Color3.fromRGB(46, 62, 120), Trim = Color3.fromRGB(196, 170, 104), Accent = Color3.fromRGB(60, 120, 200), Material = "Fabric" },
			[2] = { Base = Color3.fromRGB(236, 232, 222), Trim = Color3.fromRGB(212, 175, 92), Accent = Color3.fromRGB(110, 180, 255), Material = "Fabric" },
		},
	},
}

local HAIR = { "Hair" }

Armor.Items = {
	-- Heavy (Iron T1, Silver T2): Defense, Health, Strength.
	arm_heavy_helmet_1 = { Name = "Iron Warhelm", Slot = "Helmet", Set = "Heavy", Tier = 1, Stats = { Defense = 4, Health = 5, Strength = 1 }, Value = 200, Rarity = "Common", Category = "Armor", Asset = "Armor_Heavy_Helmet_1", Hides = HAIR },
	arm_heavy_chest_1 = { Name = "Iron Cuirass", Slot = "Chest", Set = "Heavy", Tier = 1, Stats = { Defense = 5, Health = 6, Strength = 2 }, Value = 260, Rarity = "Common", Category = "Armor", Asset = "Armor_Heavy_Chest_1" },
	arm_heavy_boots_1 = { Name = "Iron Sabatons", Slot = "Boots", Set = "Heavy", Tier = 1, Stats = { Defense = 3, Health = 4, Strength = 1 }, Value = 200, Rarity = "Common", Category = "Armor", Asset = "Armor_Heavy_Boots_1" },
	arm_heavy_helmet_2 = { Name = "Silver Warhelm", Slot = "Helmet", Set = "Heavy", Tier = 2, Stats = { Defense = 7, Health = 8, Strength = 2 }, Value = 600, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Heavy_Helmet_2", Hides = HAIR },
	arm_heavy_chest_2 = { Name = "Silver Cuirass", Slot = "Chest", Set = "Heavy", Tier = 2, Stats = { Defense = 9, Health = 10, Strength = 3 }, Value = 780, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Heavy_Chest_2" },
	arm_heavy_boots_2 = { Name = "Silver Sabatons", Slot = "Boots", Set = "Heavy", Tier = 2, Stats = { Defense = 6, Health = 7, Strength = 2 }, Value = 600, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Heavy_Boots_2" },

	-- Light (Wolf Pelt): Agility, Stamina, some Defense.
	arm_light_helmet_1 = { Name = "Wolfhide Cap", Slot = "Helmet", Set = "Light", Tier = 1, Stats = { Defense = 2, Agility = 2 }, Value = 200, Rarity = "Common", Category = "Armor", Asset = "Armor_Light_Helmet_1" },
	arm_light_chest_1 = { Name = "Wolfhide Jerkin", Slot = "Chest", Set = "Light", Tier = 1, Stats = { Defense = 3, Agility = 3, Stamina = 10 }, Value = 260, Rarity = "Common", Category = "Armor", Asset = "Armor_Light_Chest_1" },
	arm_light_boots_1 = { Name = "Wolfhide Boots", Slot = "Boots", Set = "Light", Tier = 1, Stats = { Defense = 2, Agility = 2, Stamina = 10 }, Value = 200, Rarity = "Common", Category = "Armor", Asset = "Armor_Light_Boots_1" },
	arm_light_helmet_2 = { Name = "Nightpelt Cap", Slot = "Helmet", Set = "Light", Tier = 2, Stats = { Defense = 3, Agility = 3 }, Value = 600, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Light_Helmet_2" },
	arm_light_chest_2 = { Name = "Nightpelt Jerkin", Slot = "Chest", Set = "Light", Tier = 2, Stats = { Defense = 5, Agility = 5, Stamina = 15 }, Value = 780, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Light_Chest_2" },
	arm_light_boots_2 = { Name = "Nightpelt Boots", Slot = "Boots", Set = "Light", Tier = 2, Stats = { Defense = 4, Agility = 3, Stamina = 15 }, Value = 600, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Light_Boots_2" },

	-- Arcane (T1 Healing Herb + Slime Gel, so a new mage can make it in the Meadow; T2 Spider Silk +
	-- Mana Crystal): Intelligence (which also raises Mana), a little Defense.
	arm_arcane_helmet_1 = { Name = "Meadowweave Circlet", Slot = "Helmet", Set = "Arcane", Tier = 1, Stats = { Defense = 1, Intelligence = 2 }, Value = 200, Rarity = "Common", Category = "Armor", Asset = "Armor_Arcane_Helmet_1" },
	arm_arcane_chest_1 = { Name = "Meadowweave Coat", Slot = "Chest", Set = "Arcane", Tier = 1, Stats = { Defense = 2, Intelligence = 3 }, Value = 260, Rarity = "Common", Category = "Armor", Asset = "Armor_Arcane_Chest_1" },
	arm_arcane_boots_1 = { Name = "Meadowweave Boots", Slot = "Boots", Set = "Arcane", Tier = 1, Stats = { Defense = 1, Intelligence = 2 }, Value = 200, Rarity = "Common", Category = "Armor", Asset = "Armor_Arcane_Boots_1" },
	arm_arcane_helmet_2 = { Name = "Starweave Diadem", Slot = "Helmet", Set = "Arcane", Tier = 2, Stats = { Defense = 2, Intelligence = 4 }, Value = 600, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Arcane_Helmet_2" },
	arm_arcane_chest_2 = { Name = "Starweave Coat", Slot = "Chest", Set = "Arcane", Tier = 2, Stats = { Defense = 3, Intelligence = 5 }, Value = 780, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Arcane_Chest_2" },
	arm_arcane_boots_2 = { Name = "Starweave Boots", Slot = "Boots", Set = "Arcane", Tier = 2, Stats = { Defense = 2, Intelligence = 3 }, Value = 600, Rarity = "Uncommon", Category = "Armor", Asset = "Armor_Arcane_Boots_2" },
}

-- Display order (inventory / forge): set, then tier, then slot.
Armor.Order = {
	"arm_heavy_helmet_1", "arm_heavy_chest_1", "arm_heavy_boots_1",
	"arm_heavy_helmet_2", "arm_heavy_chest_2", "arm_heavy_boots_2",
	"arm_light_helmet_1", "arm_light_chest_1", "arm_light_boots_1",
	"arm_light_helmet_2", "arm_light_chest_2", "arm_light_boots_2",
	"arm_arcane_helmet_1", "arm_arcane_chest_1", "arm_arcane_boots_1",
	"arm_arcane_helmet_2", "arm_arcane_chest_2", "arm_arcane_boots_2",
}

return Armor
