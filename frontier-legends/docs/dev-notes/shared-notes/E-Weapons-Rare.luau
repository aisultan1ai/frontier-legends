-- PATCH PROPOSAL (E, 2026-12-23) for src/shared/Data/Weapons.luau, Weapons.Items: insert after the Tier 1 rows.
-- The first Rare (blue) weapon per school; reward of main_quenching_gel in the new opening (Quests.SchoolWeapon,
-- switch NewOpening). Not sold in shops, not crafted, not dropped. Agreed with B (combat), 2026-12-23.
-- Fallback: Asset / ShieldAsset name the models to come; until they exist CharacterService shows the Tier 1 model
-- ("<School>_1" / "Shield_1"), so the weapon works on day one. The blue frame comes from ItemDisplay.Rare.
-- BaseDamage 20: between Tier 1 (18) and Tier 2 (30); outgrown at the Tier 2 craft (about level 8). Bound (B): the quest
-- reward creates it with { Bound = true } (Bound is per item, as for starters), so an alt can't pass it on.
local _rows = {
	-- Tier 1, Rare: the first-quest school weapons
	wpn_sword_oathblade = { Name = "Greenhaven Oathblade", School = "Sword", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Asset = "Sword_1_Oath", ShieldAsset = "Shield_1_Oath" },
	wpn_daggers_twinfang = { Name = "Twinfang Daggers", School = "Daggers", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Asset = "Daggers_1_Twinfang" },
	wpn_bow_skyreach = { Name = "Skyreach Bow", School = "Bow", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Asset = "Bow_1_Skyreach" },
	wpn_staff_lantern = { Name = "Lantern Staff", School = "Staff", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Asset = "Staff_1_Lantern" },
}
return _rows
