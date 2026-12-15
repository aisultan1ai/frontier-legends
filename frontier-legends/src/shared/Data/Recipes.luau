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

-- Creates one unique weapon. Gold fee = Weapons.Items[Output].Value * Balance.Forge.CraftFeeRatio.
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
}

return Recipes
