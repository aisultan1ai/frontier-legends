-- Read-only helpers over the replicated profile for the item panels (inventory, forge, shop).
-- Everything here is display only: the server re-checks every request.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Armor = require(Data:WaitForChild("Armor")) :: any
local Balance = require(Data:WaitForChild("Balance"))
local ItemDisplay = require(Data:WaitForChild("ItemDisplay"))
local Items = require(Data:WaitForChild("Items"))
local Recipes = require(Data:WaitForChild("Recipes"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Formulas = require(Shared:WaitForChild("Formulas"))

local ItemInfo = {}

export type Entry = {
	Kind: "Item" | "Stack",
	Key: string, -- guid for items, id for stacks (stable selection key)
	Id: string,
	Guid: string?,
	Count: number,
	Def: any,
	Instance: any?, -- the item instance table (Quality, Enhance, EnhanceFails, Bound)
	Category: string,
	Name: string,
	Rarity: string,
	Equipped: string?, -- "Primary" | "Secondary" | an armour slot ("Helmet", ...) | nil
}

local CATEGORY_ORDER = {}
for index, name in ItemDisplay.Categories do
	CATEGORY_ORDER[name] = index
end

local function tableOr(value: any): { [any]: any }
	return if typeof(value) == "table" then value else {}
end

function ItemInfo.inventory(data: any): ({ [string]: number }, { [string]: any }, number)
	local inventory = tableOr(data and data.Inventory)
	local capacity = if typeof(inventory.Capacity) == "number" then inventory.Capacity else Balance.Inventory.Capacity
	return tableOr(inventory.Stacks), tableOr(inventory.Items), capacity
end

function ItemInfo.countStack(data: any, id: string): number
	local stacks = ItemInfo.inventory(data)
	local count = stacks[id]
	return if typeof(count) == "number" then count else 0
end

function ItemInfo.gold(data: any): number
	local gold = data and data.Gold
	return if typeof(gold) == "number" then gold else 0
end

function ItemInfo.professionLevel(data: any, profession: string): (number, number)
	local professions = tableOr(data and data.Professions)
	local entry = tableOr(professions[profession])
	local level = if typeof(entry.Level) == "number" then entry.Level else 1
	local xp = if typeof(entry.XP) == "number" then entry.XP else 0
	return level, xp
end

function ItemInfo.equippedSlot(data: any, guid: string): string?
	local loadout = tableOr(data and data.Loadout)
	if loadout.Primary == guid then
		return "Primary"
	elseif loadout.Secondary == guid then
		return "Secondary"
	end
	for slot, equipped in tableOr(data and data.Armor) do
		if equipped == guid then
			return slot
		end
	end
	return nil
end

function ItemInfo.rarityColor(rarity: string?): Color3
	return ItemDisplay.RarityColor[rarity or "Common"] or ItemDisplay.RarityColor.Common
end

function ItemInfo.qualityColor(quality: string?): Color3
	return ItemDisplay.QualityColor[quality or "Standard"] or ItemDisplay.QualityColor.Standard
end

-- Display damage of a weapon instance: base * quality * enhance (stat and skill multipliers not included).
function ItemInfo.weaponDamage(def: any, instance: any?): number
	if not def or typeof(def.BaseDamage) ~= "number" then
		return 0
	end
	local quality = instance and instance.Quality or "Standard"
	local enhance = if instance and typeof(instance.Enhance) == "number" then instance.Enhance else 0
	local q = Balance.QualityMultiplier[quality] or 1
	return def.BaseDamage * q * (1 + Balance.EnhancePerLevel * enhance)
end

-- Armour (Data/Armor) -------------------------------------------------------------------------------------
-- Armour shares Weapons.Items with the weapons: an entry with a Slot and no School.

ItemInfo.ArmorSlots = Armor.Slots
-- Display order and short names: three fit on one line of the details column.
local STATS = {
	{ Key = "Defense", Short = "DEF" },
	{ Key = "Health", Short = "HP" },
	{ Key = "Stamina", Short = "STA" },
	{ Key = "Strength", Short = "STR" },
	{ Key = "Agility", Short = "AGI" },
	{ Key = "Intelligence", Short = "INT" },
}

function ItemInfo.isArmor(def: any): boolean
	return typeof(def) == "table" and def.Slot ~= nil and def.School == nil
end

-- Stats of one piece with its quality and enhancement (the server's own formula). enhance: preview another level.
function ItemInfo.armorStats(def: any, instance: any?, enhance: number?): { [string]: number }
	return Formulas.ArmorStats({
		{ Def = def, Quality = instance and instance.Quality, Enhance = enhance or (instance and instance.Enhance) },
	})
end

-- The equipped piece of a slot, or nil.
function ItemInfo.armorPiece(data: any, slot: string): Entry?
	local guid = tableOr(data and data.Armor)[slot]
	return if typeof(guid) == "string" then ItemInfo.findEntry(data, guid) else nil
end

-- Bonuses of everything worn: the `gear` of Formulas.DerivedStats.
function ItemInfo.gearStats(data: any): { [string]: number }
	local _, items = ItemInfo.inventory(data)
	local pieces = {}
	for _, guid in tableOr(data and data.Armor) do
		local instance = items[guid]
		local def = if typeof(instance) == "table" then (Weapons.Items :: any)[instance.Id] else nil
		if ItemInfo.isArmor(def) then
			table.insert(pieces, { Def = def, Quality = instance.Quality, Enhance = instance.Enhance })
		end
	end
	return Formulas.ArmorStats(pieces)
end

-- A stat value with at most one decimal and no trailing ".0": 5, 5.3.
function ItemInfo.statNumber(value: number): string
	local tenths = math.floor(value * 10 + 0.5)
	return if tenths % 10 == 0 then tostring(tenths // 10) else string.format("%.1f", tenths / 10)
end

-- RichText parts such as "DEF <b>5.3</b>" in display order. With `other` (the piece worn now) each also shows the
-- difference in green or red, and stats only the other piece has are listed as a loss.
function ItemInfo.statParts(stats: { [string]: number }, other: { [string]: number }?): { string }
	local parts = {}
	for _, stat in STATS do
		local value = stats[stat.Key] or 0
		local before = if other then other[stat.Key] or 0 else value
		if value ~= 0 or before ~= 0 then
			local text = string.format("%s <b>%s</b>", stat.Short, ItemInfo.statNumber(value))
			local diff = value - before
			if math.abs(diff) >= 0.05 then -- smaller is float noise: armour stats have one decimal
				local color = if diff > 0 then "#2ECC8C" else "#E84848" -- Theme Emerald / Danger
				local sign = if diff > 0 then "+" else "-"
				text ..= string.format(' <font color="%s">%s%s</font>', color, sign, ItemInfo.statNumber(math.abs(diff)))
			end
			table.insert(parts, text)
		end
	end
	return parts
end

function ItemInfo.statText(stats: { [string]: number }): string
	return table.concat(ItemInfo.statParts(stats), "   ")
end

-- One number to sort pieces of a slot by (best first): the plain sum of the bonuses.
local function armorPower(entry: Entry): number
	local sum = 0
	for _, value in ItemInfo.armorStats(entry.Def, entry.Instance) do
		sum += value
	end
	return sum
end

local SLOT_ORDER = {}
for index, slot in Armor.Slots do
	SLOT_ORDER[slot] = index
end

function ItemInfo.stackName(id: string): string
	local def = (Items :: any)[id]
	return if def then def.Name else id
end

function ItemInfo.weaponName(id: string): string
	local def = (Weapons.Items :: any)[id]
	return if def then def.Name else id
end

-- "Iron Sword & Shield +3"
function ItemInfo.displayName(entry: Entry): string
	if entry.Kind == "Item" then
		local enhance = entry.Instance and entry.Instance.Enhance
		if typeof(enhance) == "number" and enhance > 0 then
			return string.format("%s +%d", entry.Name, enhance)
		end
	end
	return entry.Name
end

-- Up to two capital letters for the placeholder slot art.
function ItemInfo.initials(name: string): string
	local letters = {}
	for word in string.gmatch(name, "%a+") do
		table.insert(letters, string.upper(string.sub(word, 1, 1)))
		if #letters >= 2 then
			break
		end
	end
	return table.concat(letters)
end

-- Every stack and unique item, sorted: equipped weapons, other weapons (best first), worn armour, other armour (by slot,
-- best first), then stacks by category.
function ItemInfo.entries(data: any): { Entry }
	local stacks, items = ItemInfo.inventory(data)
	local list: { Entry } = {}
	for guid, instance in items do
		if typeof(guid) == "string" and typeof(instance) == "table" then
			local def = (Weapons.Items :: any)[instance.Id]
			table.insert(list, {
				Kind = "Item",
				Key = guid,
				Id = instance.Id,
				Guid = guid,
				Count = 1,
				Def = def,
				Instance = instance,
				Category = if def and def.Category then def.Category else "Weapons",
				Name = if def then def.Name else tostring(instance.Id),
				Rarity = if def and def.Rarity then def.Rarity else "Common",
				Equipped = ItemInfo.equippedSlot(data, guid),
			})
		end
	end
	for id, count in stacks do
		if typeof(id) == "string" and typeof(count) == "number" and count > 0 then
			local def = (Items :: any)[id]
			table.insert(list, {
				Kind = "Stack",
				Key = id,
				Id = id,
				Count = count,
				Def = def,
				Category = if def then def.Category else "Materials",
				Name = if def then def.Name else id,
				Rarity = if def and def.Rarity then def.Rarity else "Common",
			})
		end
	end
	table.sort(list, function(a, b)
		local ca, cb = CATEGORY_ORDER[a.Category] or 99, CATEGORY_ORDER[b.Category] or 99
		if ca ~= cb then
			return ca < cb
		end
		if a.Kind == "Item" and b.Kind == "Item" then
			local ea = if a.Equipped == "Secondary" then 1 elseif a.Equipped then 0 else 2
			local eb = if b.Equipped == "Secondary" then 1 elseif b.Equipped then 0 else 2
			if ea ~= eb then
				return ea < eb
			end
			if ItemInfo.isArmor(a.Def) and ItemInfo.isArmor(b.Def) then
				local sa, sb = SLOT_ORDER[a.Def.Slot] or 99, SLOT_ORDER[b.Def.Slot] or 99
				if sa ~= sb then
					return sa < sb
				end
				local pa, pb = armorPower(a), armorPower(b)
				if pa ~= pb then
					return pa > pb
				end
			end
			local da, db = ItemInfo.weaponDamage(a.Def, a.Instance), ItemInfo.weaponDamage(b.Def, b.Instance)
			if da ~= db then
				return da > db
			end
		end
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return a.Key < b.Key
	end)
	return list
end

function ItemInfo.findEntry(data: any, key: string?): Entry?
	if not key then
		return nil
	end
	for _, entry in ItemInfo.entries(data) do
		if entry.Key == key then
			return entry
		end
	end
	return nil
end

-- The equipped Primary weapon entry, if any.
function ItemInfo.primary(data: any): Entry?
	local loadout = tableOr(data and data.Loadout)
	return if typeof(loadout.Primary) == "string" then ItemInfo.findEntry(data, loadout.Primary) else nil
end

-- Gold an NPC pays for one unit, and why it cannot be sold (nil when it can).
function ItemInfo.sellInfo(entry: Entry): (number, string?)
	local value = if entry.Def and typeof(entry.Def.Value) == "number" then entry.Def.Value else 0
	local price = Formulas.SellPrice(value)
	if entry.Kind == "Item" then
		if entry.Equipped then
			return price, "Equipped"
		end
		if entry.Instance and entry.Instance.Bound then
			return price, "Bound"
		end
	end
	if price <= 0 then
		return 0, "No value"
	end
	return price, nil
end

-- Craft recipe that produces a weapon or armour id (used by Dismantle).
function ItemInfo.craftRecipeFor(weaponId: string): any
	for _, recipeId in Recipes.CraftOrder do
		local recipe = Recipes.Craft[recipeId]
		if recipe and recipe.Output == weaponId then
			return recipe
		end
	end
	for _, recipe in Recipes.Craft do
		if recipe.Output == weaponId then
			return recipe
		end
	end
	return nil
end

-- Inputs of a recipe in a stable order: { { Id, Need } }.
function ItemInfo.sortedInputs(inputs: { [string]: number }, multiplier: number?): { { Id: string, Need: number } }
	local list = {}
	for id, need in inputs do
		table.insert(list, { Id = id, Need = need * (multiplier or 1) })
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

-- True when any recipe input is Uncommon or rarer (craft upgrade bonus).
function ItemInfo.anyUncommon(inputs: { [string]: number }): boolean
	for id in inputs do
		local def = (Items :: any)[id]
		if def and def.Rarity and def.Rarity ~= "Common" then
			return true
		end
	end
	return false
end

return ItemInfo
