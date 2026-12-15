--!strict
-- Rolls monster loot on the server (GDD 9.2, CONTRACTS.md "LootService").
-- Gold goes through EconomyService, items through InventoryService; the player gets one Notify("Loot").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))

local LootTables = require(ServerStorage:WaitForChild("Data"):WaitForChild("LootTables")) :: any

local LootService = {}

local Economy: any = nil
local Inventory: any = nil
local rng = Random.new()

local function rollRange(range: { number }?): number
	if not range then
		return 0
	end
	local lo = math.floor(range[1] or 0)
	local hi = math.floor(range[2] or lo)
	if hi < lo then
		lo, hi = hi, lo
	end
	if hi <= 0 then
		return 0
	end
	return rng:NextInteger(math.max(0, lo), hi)
end

function LootService:Init(registry: { [string]: any })
	Economy = registry.EconomyService
	Inventory = registry.InventoryService
end

function LootService:Start() end

-- level is passed for future level-scaled tables; the first slice does not scale.
function LootService:Roll(player: Player, monsterId: string, level: number)
	local _ = level
	if player.Parent == nil then
		return
	end
	local lootTable = LootTables[monsterId]
	if not lootTable then
		return
	end

	local goldGiven = 0
	local gold = rollRange(lootTable.Gold)
	if gold > 0 then
		local ok, added = pcall(Economy.AddGold, Economy, player, gold, "Loot:" .. monsterId)
		if ok and added then
			goldGiven = gold
		elseif not ok then
			warn("[LootService] AddGold failed: " .. tostring(added))
		end
	end

	local given: { { Id: string, Count: number } } = {}
	for _, drop in lootTable.Drops or {} do
		if rng:NextNumber() < (drop.Chance or 0) then
			local count = rollRange(drop.Count)
			if count > 0 then
				local added = 0
				if Items[drop.Id] then
					local ok, result = pcall(Inventory.AddStack, Inventory, player, drop.Id, count)
					if ok and result then
						added = count
					elseif not ok then
						warn("[LootService] AddStack failed: " .. tostring(result))
					end
				elseif (Weapons.Items :: any)[drop.Id] then
					for _ = 1, count do
						local ok, guid = pcall(Inventory.CreateItem, Inventory, player, drop.Id)
						if ok and guid then
							added += 1
						elseif not ok then
							warn("[LootService] CreateItem failed: " .. tostring(guid))
						end
					end
				else
					warn(("[LootService] unknown drop id %s in table %s"):format(tostring(drop.Id), monsterId))
				end
				if added > 0 then
					table.insert(given, { Id = drop.Id, Count = added })
				end
			end
		end
	end

	if (goldGiven > 0 or #given > 0) and player.Parent ~= nil then
		Net.fire("Notify", player, "Loot", { Gold = goldGiven, Items = given })
	end
end

return LootService
