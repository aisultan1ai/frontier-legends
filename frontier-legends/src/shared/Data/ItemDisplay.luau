--!strict
-- Display-only item data for the UI (GDD 6.2, 12.2).

local ItemDisplay = {}

-- Inventory filter tabs, in display order. Weapons are unique items (Weapons.Items), the rest are stacks (Items).
ItemDisplay.Categories = { "Weapons", "Armor", "Ore", "Crystal", "Wood", "Herbs", "Monster Parts", "Materials", "Consumables", "Quest" }

-- Rarity colors. Rarity is also shown as a text label, not only by color (color-blind players).
ItemDisplay.RarityColor = {
	Common = Color3.fromRGB(225, 225, 225),
	Uncommon = Color3.fromRGB(90, 200, 110),
	Rare = Color3.fromRGB(80, 140, 235),
	Epic = Color3.fromRGB(170, 95, 230),
	Legendary = Color3.fromRGB(235, 185, 60),
	Mythic = Color3.fromRGB(225, 70, 70),
}

ItemDisplay.QualityColor = {
	Standard = Color3.fromRGB(200, 200, 200),
	Fine = Color3.fromRGB(110, 200, 140),
	Superior = Color3.fromRGB(110, 160, 235),
	Masterwork = Color3.fromRGB(230, 180, 70),
}

return ItemDisplay
