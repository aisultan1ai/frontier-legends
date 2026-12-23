--!strict
-- Forge recipes (GDD 7.1, 6.1). Shared so the client can show requirements; the server re-checks everything.
-- Blacksmith = profession level needed (also the "recipe level" for crafted quality, GDD 7.2).
-- XP = Blacksmith XP per craft (per smelted output for Smelt).
-- Bowstring needs Spider Silk, which drops from Cave Spiders (a later content update).

local Recipes = {}

-- 2 ore -> 1 ingot. Smelt(recipeId, count) repeats the recipe `count` times.
Recipes.Smelt = {
	smelt_iron = { Output = "ingot_iron", OutputCount = 1, Inputs = { ore_iron = 2 }, Blacksmith = 1, XP = 5 },
	smelt_silver = { Output = "ingot_silver", OutputCount = 1, Inputs = { ore_silver = 2 }, Blacksmith = 8, XP = 10 },
	smelt_bowstring = { Output = "mat_bowstring", OutputCount = 1, Inputs = { part_spider_silk = 2 }, Blacksmith = 3, XP = 8 },
}

-- Creates one unique weapon or armour piece. Gold fee = Weapons.Items[Output].Value * Balance.Forge.CraftFeeRatio.
Recipes.Craft = {
	craft_sword_iron = { Output = "wpn_sword_iron", Inputs = { ingot_iron = 6, wood_oak = 2 }, Blacksmith = 1, XP = 40 },
	craft_daggers_iron = { Output = "wpn_daggers_iron", Inputs = { ingot_iron = 4, part_wolf_fang = 2 }, Blacksmith = 2, XP = 40 },
	craft_bow_oak = { Output = "wpn_bow_oak", Inputs = { wood_oak = 6, mat_bowstring = 1 }, Blacksmith = 3, XP = 40 },
	craft_staff_apprentice = { Output = "wpn_staff_apprentice", Inputs = { wood_oak = 5, crystal_mana = 2 }, Blacksmith = 4, XP = 40 },
	craft_sword_silver = {
		Output = "wpn_sword_silver",
		Inputs = { ingot_silver = 6, ingot_iron = 2, part_wolf_pelt = 3 },
		Blacksmith = 10,
		XP = 120,
	},
	craft_daggers_silver = { Output = "wpn_daggers_silver", Inputs = { ingot_silver = 5, part_wolf_fang = 4 }, Blacksmith = 10, XP = 120 },
	craft_bow_silkwood = {
		Output = "wpn_bow_silkwood",
		Inputs = { wood_oak = 6, mat_bowstring = 2, ingot_silver = 2 },
		Blacksmith = 10,
		XP = 120,
	},
	craft_staff_crystal = { Output = "wpn_staff_crystal", Inputs = { ingot_silver = 4, crystal_mana = 5 }, Blacksmith = 10, XP = 120 },
	-- Tier 3 Elemental (GDD 6.2 ladder, 7.1 "T2+" slot: damage 42, Blacksmith 15). Frost and Inferno of a school cost the
	-- same; the player picks the look by picking the recipe. Each craft spends one Elemental Blueprint.
	craft_sword_frost = { Output = "wpn_sword_frost", Inputs = { blueprint_elemental = 1, ingot_silver = 6, crystal_mana = 4, part_wolf_pelt = 4 }, Blacksmith = 15, XP = 250 },
	craft_sword_inferno = { Output = "wpn_sword_inferno", Inputs = { blueprint_elemental = 1, ingot_silver = 6, crystal_mana = 4, part_wolf_pelt = 4 }, Blacksmith = 15, XP = 250 },
	craft_daggers_frost = { Output = "wpn_daggers_frost", Inputs = { blueprint_elemental = 1, ingot_silver = 5, crystal_mana = 4, part_wolf_fang = 6 }, Blacksmith = 15, XP = 250 },
	craft_daggers_inferno = { Output = "wpn_daggers_inferno", Inputs = { blueprint_elemental = 1, ingot_silver = 5, crystal_mana = 4, part_wolf_fang = 6 }, Blacksmith = 15, XP = 250 },
	craft_bow_frost = { Output = "wpn_bow_frost", Inputs = { blueprint_elemental = 1, ingot_silver = 4, crystal_mana = 4, mat_bowstring = 2 }, Blacksmith = 15, XP = 250 },
	craft_bow_inferno = { Output = "wpn_bow_inferno", Inputs = { blueprint_elemental = 1, ingot_silver = 4, crystal_mana = 4, mat_bowstring = 2 }, Blacksmith = 15, XP = 250 },
	craft_staff_frost = { Output = "wpn_staff_frost", Inputs = { blueprint_elemental = 1, ingot_silver = 4, crystal_mana = 7 }, Blacksmith = 15, XP = 250 },
	craft_staff_inferno = { Output = "wpn_staff_inferno", Inputs = { blueprint_elemental = 1, ingot_silver = 4, crystal_mana = 7 }, Blacksmith = 15, XP = 250 },
	-- Armour (GDD 7.1): Heavy = Iron / Silver Ingot, Light = Wolf Pelt, Arcane = Healing Herb + Slime Gel (T1), Spider Silk + Mana Crystal (T2); T2 adds
	-- silver. Output ids are Data/Armor items (merged into Weapons.Items, so the fee and Craft code are unchanged).
	craft_heavy_helmet_1 = { Output = "arm_heavy_helmet_1", Inputs = { ingot_iron = 4 }, Blacksmith = 3, XP = 30 },
	craft_heavy_chest_1 = { Output = "arm_heavy_chest_1", Inputs = { ingot_iron = 7 }, Blacksmith = 3, XP = 30 },
	craft_heavy_boots_1 = { Output = "arm_heavy_boots_1", Inputs = { ingot_iron = 4 }, Blacksmith = 3, XP = 30 },
	craft_heavy_helmet_2 = { Output = "arm_heavy_helmet_2", Inputs = { ingot_silver = 4, ingot_iron = 2 }, Blacksmith = 11, XP = 90 },
	craft_heavy_chest_2 = { Output = "arm_heavy_chest_2", Inputs = { ingot_silver = 7, ingot_iron = 3 }, Blacksmith = 11, XP = 90 },
	craft_heavy_boots_2 = { Output = "arm_heavy_boots_2", Inputs = { ingot_silver = 4, ingot_iron = 2 }, Blacksmith = 11, XP = 90 },
	craft_light_helmet_1 = { Output = "arm_light_helmet_1", Inputs = { part_wolf_pelt = 3 }, Blacksmith = 4, XP = 30 },
	craft_light_chest_1 = { Output = "arm_light_chest_1", Inputs = { part_wolf_pelt = 5, part_wolf_fang = 2 }, Blacksmith = 4, XP = 30 },
	craft_light_boots_1 = { Output = "arm_light_boots_1", Inputs = { part_wolf_pelt = 3 }, Blacksmith = 4, XP = 30 },
	craft_light_helmet_2 = { Output = "arm_light_helmet_2", Inputs = { part_wolf_pelt = 5, ingot_silver = 1 }, Blacksmith = 11, XP = 90 },
	craft_light_chest_2 = { Output = "arm_light_chest_2", Inputs = { part_wolf_pelt = 8, ingot_silver = 2 }, Blacksmith = 11, XP = 90 },
	craft_light_boots_2 = { Output = "arm_light_boots_2", Inputs = { part_wolf_pelt = 5, ingot_silver = 1 }, Blacksmith = 11, XP = 90 },
	craft_arcane_helmet_1 = { Output = "arm_arcane_helmet_1", Inputs = { herb_healing = 4, part_slime_gel = 4 }, Blacksmith = 5, XP = 30 },
	craft_arcane_chest_1 = { Output = "arm_arcane_chest_1", Inputs = { herb_healing = 7, part_slime_gel = 6 }, Blacksmith = 5, XP = 30 },
	craft_arcane_boots_1 = { Output = "arm_arcane_boots_1", Inputs = { herb_healing = 4, part_slime_gel = 4 }, Blacksmith = 5, XP = 30 },
	craft_arcane_helmet_2 = { Output = "arm_arcane_helmet_2", Inputs = { part_spider_silk = 3, crystal_mana = 3, ingot_silver = 1 }, Blacksmith = 12, XP = 90 },
	craft_arcane_chest_2 = { Output = "arm_arcane_chest_2", Inputs = { part_spider_silk = 6, crystal_mana = 4, ingot_silver = 1 }, Blacksmith = 12, XP = 90 },
	craft_arcane_boots_2 = { Output = "arm_arcane_boots_2", Inputs = { part_spider_silk = 3, crystal_mana = 2, ingot_silver = 1 }, Blacksmith = 12, XP = 90 },
}


-- Display order in the forge UI.
Recipes.SmeltOrder = { "smelt_iron", "smelt_silver", "smelt_bowstring" }
Recipes.CraftOrder = {
	"craft_sword_iron",
	"craft_daggers_iron",
	"craft_bow_oak",
	"craft_staff_apprentice",
	"craft_sword_silver",
	"craft_daggers_silver",
	"craft_bow_silkwood",
	"craft_staff_crystal",
	"craft_sword_frost",
	"craft_sword_inferno",
	"craft_daggers_frost",
	"craft_daggers_inferno",
	"craft_bow_frost",
	"craft_bow_inferno",
	"craft_staff_frost",
	"craft_staff_inferno",
	"craft_heavy_helmet_1", "craft_heavy_chest_1", "craft_heavy_boots_1",
	"craft_light_helmet_1", "craft_light_chest_1", "craft_light_boots_1",
	"craft_arcane_helmet_1", "craft_arcane_chest_1", "craft_arcane_boots_1",
	"craft_heavy_helmet_2", "craft_heavy_chest_2", "craft_heavy_boots_2",
	"craft_light_helmet_2", "craft_light_chest_2", "craft_light_boots_2",
	"craft_arcane_helmet_2", "craft_arcane_chest_2", "craft_arcane_boots_2",
}

return Recipes
