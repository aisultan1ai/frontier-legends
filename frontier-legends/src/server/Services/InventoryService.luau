--!strict
-- The only place where inventory contents change (GDD 6, 12.2, TDD 16).
-- Stacks: resource id -> count. Items: guid ("itm_" + 8 hex) -> item instance.
-- Capacity counts distinct stacks plus individual items.
-- Every method is synchronous (no yields), so a caller's check -> take -> give sequence is one transaction.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Validate = require(Shared:WaitForChild("Util"):WaitForChild("Validate"))

local DEFAULT_QUALITY = "Standard"
local GUID_PREFIX = "itm_"
local GUID_HALF = 0xFFFF -- two 16-bit halves = 8 hex characters
local EQUIP_SLOTS = { "Primary", "Secondary" }

-- Lookup views of the data modules (their literal types have no string indexer).
local StackDefs: { [string]: any } = Items :: any
local ItemDefs: { [string]: any } = Weapons.Items :: any -- weapons only for now; armor joins here later
local Qualities: { [string]: number } = Balance.QualityMultiplier :: any

local InventoryService = {
	-- (player, guid, key) after SetItemField changes an item. CharacterService refreshes gear if it is equipped.
	ItemChanged = Signal.new(),
}

local PlayerDataService: any
local rng = Random.new()

local function getInventory(player: Player): { [string]: any }?
	local data = PlayerDataService:Get(player)
	if not data then
		return nil
	end
	return data.Inventory
end

local function usedSlots(inventory: { [string]: any }): number
	local used = 0
	for _ in inventory.Stacks do
		used += 1
	end
	for _ in inventory.Items do
		used += 1
	end
	return used
end

local function isEquipped(player: Player, guid: string): boolean
	local data = PlayerDataService:Get(player)
	local loadout = if data then data.Loadout else nil
	if type(loadout) ~= "table" then
		return false
	end
	for _, slot in EQUIP_SLOTS do
		if loadout[slot] == guid then
			return true
		end
	end
	return false
end

local function newGuid(items: { [string]: any }): string
	local guid
	repeat
		guid = ("%s%04x%04x"):format(GUID_PREFIX, rng:NextInteger(0, GUID_HALF), rng:NextInteger(0, GUID_HALF))
	until items[guid] == nil
	return guid
end

local function isCount(n: any): boolean
	return Validate.integer(n, 1, math.huge)
end

local function replicate(player: Player)
	PlayerDataService:Replicate(player, "Inventory")
end

-- Adds `count` of a stackable resource. False if the id is unknown or a new stack would exceed Capacity.
function InventoryService:AddStack(player: Player, id: string, count: number): boolean
	if type(id) ~= "string" or StackDefs[id] == nil then
		warn(("[Inventory] AddStack: unknown stack id %s"):format(tostring(id)))
		return false
	end
	if not isCount(count) then
		return false
	end
	local inventory = getInventory(player)
	if not inventory then
		return false
	end
	local stacks = inventory.Stacks
	local have = stacks[id]
	if have == nil and usedSlots(inventory) >= inventory.Capacity then
		return false
	end
	stacks[id] = (tonumber(have) or 0) + count
	replicate(player)
	return true
end

-- Removes `count` of a resource. False (and nothing removed) if the player has fewer.
function InventoryService:RemoveStack(player: Player, id: string, count: number): boolean
	if type(id) ~= "string" or not isCount(count) then
		return false
	end
	local inventory = getInventory(player)
	if not inventory then
		return false
	end
	local stacks = inventory.Stacks
	local have = tonumber(stacks[id]) or 0
	if have < count then
		return false
	end
	local left = have - count
	stacks[id] = if left > 0 then left else nil
	replicate(player)
	return true
end

-- How many of a stackable resource the player has (0 if none or not loaded).
function InventoryService:CountStack(player: Player, id: string): number
	local inventory = getInventory(player)
	if not inventory or type(id) ~= "string" then
		return 0
	end
	return tonumber(inventory.Stacks[id]) or 0
end

-- Free inventory slots (Capacity minus distinct stacks and items); 0 if not loaded.
function InventoryService:FreeSlots(player: Player): number
	local inventory = getInventory(player)
	if not inventory then
		return 0
	end
	return math.max((tonumber(inventory.Capacity) or 0) - usedSlots(inventory), 0)
end

-- Removes every input or none: all counts are checked first, then all are taken. inputs = { [stackId] = count }.
function InventoryService:Consume(player: Player, inputs: { [string]: number }): boolean
	if type(inputs) ~= "table" then
		return false
	end
	local inventory = getInventory(player)
	if not inventory then
		return false
	end
	local stacks = inventory.Stacks
	local any = false
	for id, count in inputs do
		if type(id) ~= "string" or not isCount(count) then
			warn(("[Inventory] Consume: invalid input %s x %s"):format(tostring(id), tostring(count)))
			return false
		end
		if (tonumber(stacks[id]) or 0) < count then
			return false
		end
		any = true
	end
	if not any then
		return true
	end
	for id, count in inputs do
		local left = (tonumber(stacks[id]) or 0) - count
		stacks[id] = if left > 0 then left else nil
	end
	replicate(player)
	return true
end

-- Creates a unique item (weapon) and returns its guid, or nil if the id is unknown or the inventory is full.
-- `fields` may override Quality, Enhance, EnhanceFails and Bound.
function InventoryService:CreateItem(player: Player, itemId: string, fields: { [string]: any }?): string?
	if type(itemId) ~= "string" or ItemDefs[itemId] == nil then
		warn(("[Inventory] CreateItem: unknown item id %s"):format(tostring(itemId)))
		return nil
	end
	local inventory = getInventory(player)
	if not inventory then
		return nil
	end
	if usedSlots(inventory) >= inventory.Capacity then
		return nil
	end
	local item: { [string]: any } = {
		Id = itemId,
		Quality = DEFAULT_QUALITY,
		Enhance = 0,
		EnhanceFails = 0,
		Bound = false,
	}
	if fields then
		for key, value in fields do
			if key ~= "Id" then
				item[key] = value
			end
		end
	end
	if Qualities[item.Quality] == nil then
		warn(("[Inventory] CreateItem: unknown quality %s, using %s"):format(tostring(item.Quality), DEFAULT_QUALITY))
		item.Quality = DEFAULT_QUALITY
	end
	local guid = newGuid(inventory.Items)
	inventory.Items[guid] = item
	replicate(player)
	return guid
end

-- Deletes a unique item. False if it is missing or equipped (Loadout.Primary / Secondary).
function InventoryService:RemoveItem(player: Player, guid: string): boolean
	if type(guid) ~= "string" then
		return false
	end
	local inventory = getInventory(player)
	if not inventory or inventory.Items[guid] == nil or isEquipped(player, guid) then
		return false
	end
	inventory.Items[guid] = nil
	replicate(player)
	return true
end

-- Changes one field of an item. Only Enhance (0..EnhanceMax), EnhanceFails (>= 0) and Quality (a known quality).
function InventoryService:SetItemField(player: Player, guid: string, key: string, value: any): boolean
	local item = InventoryService:GetItem(player, guid)
	if not item then
		return false
	end
	local valid = false
	if key == "Enhance" then
		valid = Validate.integer(value, 0, Balance.Forge.EnhanceMax)
	elseif key == "EnhanceFails" then
		valid = Validate.integer(value, 0, math.huge)
	elseif key == "Quality" then
		valid = type(value) == "string" and Qualities[value] ~= nil
	end
	if not valid then
		warn(("[Inventory] SetItemField rejected %s = %s"):format(tostring(key), tostring(value)))
		return false
	end
	item[key] = value
	replicate(player)
	InventoryService.ItemChanged:Fire(player, guid, key)
	return true
end

-- Returns the live item instance (read it; change items only through InventoryService).
function InventoryService:GetItem(player: Player, guid: string): { [string]: any }?
	if type(guid) ~= "string" then
		return nil
	end
	local inventory = getInventory(player)
	if not inventory then
		return nil
	end
	return inventory.Items[guid]
end

function InventoryService:Init(registry)
	PlayerDataService = registry.PlayerDataService
end

function InventoryService:Start() end

return InventoryService
