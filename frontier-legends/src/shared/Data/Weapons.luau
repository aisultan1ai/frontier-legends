--!strict
-- Weapon schools and weapon items (GDD section 4 and 7.1).
-- All four schools are playable.

local Weapons = {}

-- Per school (GDD 4, 5.2, 5.3):
--   Stat: primary stat S in the damage formula. Attack.Kind: "Melee" (hit box) or "Projectile" (server projectile).
--   Combo: multiplier per hit of the basic chain; ComboWindow: seconds to continue it; AttackInterval: min seconds
--   between basic attacks; HitDelay: impact frame (melee) or release (projectile) after the input.
--   Range: melee reach, or projectile max distance. Projectile: display key + Speed (studs/s) + Radius (hit sphere).
--   Heavy: hold attack. HoldTime = how long the attack input is held to fire it (also the charge time for
--   Bow/Staff). Hits = strikes, BackCrit = guaranteed crit from behind, Pierce = extra targets,
--   Explode = area radius, Stagger = interrupts a monster wind-up. Resource/Cost as for skills.
--   AimSpeed: WalkSpeed multiplier while holding the heavy charge (Bow).
--   DodgeCost: overrides Balance.Dodge.Cost. Block: Reduction of frontal damage while blocking (after the parry
--   window), ParryWindow overrides Balance.Block.ParryWindow, Resource pays the block (half the blocked damage).
Weapons.Schools = {
	Sword = {
		Name = "Sword & Shield",
		Archetype = "Warrior",
		Stat = "Strength",
		Implemented = true,
		Attack = { Kind = "Melee" },
		Range = 7,
		Combo = { 1.0, 1.1, 1.4 },
		ComboWindow = 1.0,
		AttackInterval = 0.45,
		HitDelay = 0.25,
		BlockReduction = 0.8,
		Block = { Reduction = 0.8, Resource = "Stamina" },
		Heavy = {
			Name = "Shield Bash",
			Multiplier = 1.6,
			Resource = "Stamina",
			Cost = 15,
			Busy = 0.8,
			HitDelay = 0.35,
			HoldTime = 0.6,
			Stagger = true,
		},
	},
	Daggers = {
		Name = "Dual Daggers",
		Archetype = "Assassin",
		Stat = "Agility",
		Implemented = true,
		Attack = { Kind = "Melee" },
		Range = 5,
		Combo = { 0.55, 0.6, 0.6, 0.65, 0.7 },
		ComboWindow = 0.8,
		AttackInterval = 0.25,
		HitDelay = 0.15,
		BlockReduction = 0,
		Block = { Reduction = 0, ParryWindow = 0.25, Resource = "Stamina" }, -- parry only
		DodgeCost = 15,
		Heavy = {
			Name = "Twin Fang",
			Multiplier = 1.2,
			Hits = 2,
			HitInterval = 0.12,
			BackCrit = true,
			Resource = "Stamina",
			Cost = 15,
			Busy = 0.6,
			HitDelay = 0.25,
			HoldTime = 0.6,
		},
	},
	Bow = {
		Name = "Bow",
		Archetype = "Archer",
		Stat = "Agility",
		Implemented = true,
		Attack = { Kind = "Projectile", Projectile = "Arrow", Speed = 160, Radius = 1 },
		Range = 80,
		Combo = { 0.7 },
		ComboWindow = 0,
		AttackInterval = 0.5,
		HitDelay = 0.1,
		BlockReduction = 0.4,
		Block = { Reduction = 0.4, Resource = "Stamina" },
		Heavy = {
			Name = "Charged Shot",
			Multiplier = 2.2,
			Pierce = 1,
			Projectile = "ChargedArrow",
			Resource = "Stamina",
			Cost = 15,
			Busy = 0.4,
			HitDelay = 0.05,
			HoldTime = 0.8,
			AimSpeed = 0.6,
		},
	},
	Staff = {
		Name = "Staff",
		Archetype = "Mage",
		Stat = "Intelligence",
		Implemented = true,
		Attack = { Kind = "Projectile", Projectile = "Bolt", Speed = 90, Radius = 1.5 },
		Range = 60,
		Combo = { 0.8, 0.8, 0.8 },
		ComboWindow = 1.2,
		AttackInterval = 0.5,
		HitDelay = 0.15,
		BlockReduction = 0.6,
		Block = { Reduction = 0.6, Resource = "Mana" }, -- Mana Barrier
		Heavy = {
			Name = "Charged Sphere",
			Multiplier = 2,
			Explode = 5,
			Projectile = "Sphere",
			Resource = "Mana",
			Cost = 10,
			Busy = 0.5,
			HitDelay = 0.05,
			HoldTime = 0.8,
		},
	},
}

Weapons.SchoolOrder = { "Sword", "Daggers", "Bow", "Staff" }

-- Category is "Weapons" here; merged armour (bottom of file) has "Armor" (inventory filter). Value: base price in Gold (NPC buys at Value * Balance.Shop.SellRatio;
-- the craft fee is Value * Balance.Forge.CraftFeeRatio). Rarity drives the frame color.
Weapons.Items = {
	-- Starter weapons: one per school, Bound, handed out by the Training Ground weapon racks (GDD 7.1).
	wpn_sword_starter = { Name = "Training Sword", School = "Sword", Tier = 0, BaseDamage = 10, Value = 0, Rarity = "Common", Category = "Weapons" },
	wpn_daggers_starter = { Name = "Training Daggers", School = "Daggers", Tier = 0, BaseDamage = 10, Value = 0, Rarity = "Common", Category = "Weapons" },
	wpn_bow_starter = { Name = "Training Bow", School = "Bow", Tier = 0, BaseDamage = 10, Value = 0, Rarity = "Common", Category = "Weapons" },
	wpn_staff_starter = { Name = "Training Staff", School = "Staff", Tier = 0, BaseDamage = 10, Value = 0, Rarity = "Common", Category = "Weapons" },
	-- Tier 1
	wpn_sword_iron = { Name = "Iron Sword & Shield", School = "Sword", Tier = 1, BaseDamage = 18, Value = 300, Rarity = "Common", Category = "Weapons" },
	wpn_daggers_iron = { Name = "Iron Daggers", School = "Daggers", Tier = 1, BaseDamage = 18, Value = 300, Rarity = "Common", Category = "Weapons" },
	wpn_bow_oak = { Name = "Runed Iron Bow", School = "Bow", Tier = 1, BaseDamage = 18, Value = 300, Rarity = "Common", Category = "Weapons" },
	wpn_staff_apprentice = { Name = "Apprentice Staff", School = "Staff", Tier = 1, BaseDamage = 18, Value = 300, Rarity = "Common", Category = "Weapons" },
	-- Tier 1, Rare: the first-quest school weapons
	wpn_sword_oathblade = { Name = "Greenhaven Oathblade", School = "Sword", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Bound = true, Asset = "Sword_1_Oath", ShieldAsset = "Shield_1_Oath" },
	wpn_daggers_twinfang = { Name = "Twinfang Daggers", School = "Daggers", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Bound = true, Asset = "Daggers_1_Twinfang" },
	wpn_bow_skyreach = { Name = "Skyreach Bow", School = "Bow", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Bound = true, Asset = "Bow_1_Skyreach" },
	wpn_staff_lantern = { Name = "Lantern Staff", School = "Staff", Tier = 1, BaseDamage = 20, Value = 500, Rarity = "Rare", Category = "Weapons", Bound = true, Asset = "Staff_1_Lantern" },
	-- Tier 2
	wpn_sword_silver = { Name = "Silver Blade & Shield", School = "Sword", Tier = 2, BaseDamage = 30, Value = 900, Rarity = "Uncommon", Category = "Weapons" },
	wpn_daggers_silver = { Name = "Silver Fangs", School = "Daggers", Tier = 2, BaseDamage = 30, Value = 900, Rarity = "Uncommon", Category = "Weapons" },
	wpn_bow_silkwood = { Name = "Royal Silver Bow", School = "Bow", Tier = 2, BaseDamage = 30, Value = 900, Rarity = "Uncommon", Category = "Weapons" },
	wpn_staff_crystal = { Name = "Crystal Staff", School = "Staff", Tier = 2, BaseDamage = 30, Value = 900, Rarity = "Uncommon", Category = "Weapons" },
	-- Tier 3: Elemental (GDD 6.2 ladder step 4). Two looks per school, Frost or Inferno, chosen by the recipe the
	-- player crafts; same stats. Asset / ShieldAsset name the 3D models (CONTRACTS slice 5c); until those exist the
	-- character falls back to the tier-2 model.
	wpn_sword_frost = { Name = "Frost Blade & Aegis", School = "Sword", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Sword_3_Frost", ShieldAsset = "Shield_3_Frost" },
	wpn_sword_inferno = { Name = "Inferno Blade & Aegis", School = "Sword", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Sword_3_Inferno", ShieldAsset = "Shield_3_Inferno" },
	wpn_daggers_frost = { Name = "Frost Fangs", School = "Daggers", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Daggers_3_Frost" },
	wpn_daggers_inferno = { Name = "Inferno Fangs", School = "Daggers", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Daggers_3_Inferno" },
	wpn_bow_frost = { Name = "Frost Bow", School = "Bow", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Bow_3_Frost" },
	wpn_bow_inferno = { Name = "Inferno Bow", School = "Bow", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Bow_3_Inferno" },
	wpn_staff_frost = { Name = "Frost Staff", School = "Staff", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Staff_3_Frost" },
	wpn_staff_inferno = { Name = "Inferno Staff", School = "Staff", Tier = 3, BaseDamage = 42, Value = 2500, Rarity = "Epic", Category = "Weapons", Asset = "Staff_3_Inferno" },
}

-- Starter weapon id per school (Training Ground racks).
Weapons.Starter = {
	Sword = "wpn_sword_starter",
	Daggers = "wpn_daggers_starter",
	Bow = "wpn_bow_starter",
	Staff = "wpn_staff_starter",
}

-- Armour (Data/Armor) joins the unique items, so inventory, forge, trade, shop, loot and quests handle it unchanged.
-- Code that means "a weapon" checks def.School (armour has Slot instead).
local Armor = require(script.Parent:WaitForChild("Armor"))
local uniqueItems = Weapons.Items :: any
for id, def in (Armor :: any).Items do
	assert(uniqueItems[id] == nil, "armour id collides with a weapon id: " .. id)
	uniqueItems[id] = def
end

return Weapons
