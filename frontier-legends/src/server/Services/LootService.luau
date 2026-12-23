--!strict
-- Rolls monster loot on the server (GDD 9.2, CONTRACTS.md "LootService").
-- Gold goes through EconomyService, items through InventoryService; the player gets one Notify("Loot").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))

local LootTables = require(ServerStorage:WaitForChild("Data"):WaitForChild("LootTables")) :: any

local LootService = {}

local Economy: any = nil
local Inventory: any = nil
local PlayerData: any = nil
local OriginSvc: any = nil
local rng = Random.new()

-- The hero origin's passive (Data/Origins Passive) when it is of `kind`, else nil (OriginService may be absent).
local function originPassive(player: Player, kind: string): any
	if OriginSvc == nil or type(OriginSvc.GetOrigin) ~= "function" then
		return nil
	end
	local ok, _, def = pcall(OriginSvc.GetOrigin, OriginSvc, player)
	local passive = if ok and type(def) == "table" then def.Passive else nil
	if type(passive) == "table" and passive.Kind == kind then
		return passive
	end
	return nil
end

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
	PlayerData = registry.PlayerDataService
	OriginSvc = registry.OriginService
end

function LootService:Start() end

-- Rolls one table: gold through EconomyService, items through InventoryService (appended to `given`).
-- Returns the gold given. Items that do not fit are skipped.
local function rollInto(
	player: Player,
	lootTable: any,
	sourceId: string,
	given: { { Id: string, Count: number } }
): number
	local goldGiven = 0
	local bonus = originPassive(player, "BonusCommonDrop") -- Starwoven: Common drops may come twice
	local gold = rollRange(lootTable.Gold)
	if gold > 0 then
		local ok, added = pcall(Economy.AddGold, Economy, player, gold, "Loot:" .. sourceId)
		if ok and added then
			goldGiven = gold
		elseif not ok then
			warn("[LootService] AddGold failed: " .. tostring(added))
		end
	end

	for _, drop in lootTable.Drops or {} do
		if rng:NextNumber() < (drop.Chance or 0) then
			local count = rollRange(drop.Count)
			if count > 0 and bonus and Items[drop.Id] and Items[drop.Id].Rarity == "Common" then
				if rng:NextNumber() < (tonumber(bonus.Value) or 0) then
					count *= 2
				end
			end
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
					warn(("[LootService] unknown drop id %s in table %s"):format(tostring(drop.Id), sourceId))
				end
				if added > 0 then
					table.insert(given, { Id = drop.Id, Count = added })
				end
			end
		end
	end
	return goldGiven
end

-- A chance roll with bad-luck protection (CONTRACTS "Slice 5c", "Slice 7"). The pity counter lives in the profile at
-- Counters[counter] (created lazily; reconcile never removes it): +1 on every miss, 0 on a drop. With PityKills set,
-- the roll always drops once the counter reaches it. Returns the item id when it was added to the inventory, else nil.
-- Won but not given (inventory full): the counter is kept at PityKills, so the next roll drops it for sure.
local function rollPityItem(player: Player, item: string, chance: number, pityKills: number?, counter: string): string?
	if Items[item] == nil then
		warn("[LootService] pity roll: unknown item " .. tostring(item))
		return nil
	end
	local counters = PlayerData and PlayerData:GetCounters(player)
	if type(counters) ~= "table" then
		return nil
	end
	local pity = tonumber(counters[counter]) or 0

	local drop = (pityKills ~= nil and pity >= pityKills) or rng:NextNumber() < chance
	if not drop then
		counters[counter] = pity + 1
		return nil
	end

	local ok, added = pcall(Inventory.AddStack, Inventory, player, item, 1)
	if ok and added then
		counters[counter] = 0
		PlayerData:SaveNow(player) -- a rare drop: do not wait for the autosave
		return item
	end
	if not ok then
		warn("[LootService] pity AddStack failed: " .. tostring(added))
	end
	counters[counter] = if pityKills then math.max(pity + 1, pityKills) else pity + 1
	if player.Parent ~= nil then
		local def = Items[item] :: any
		local name = if def and type(def.Name) == "string" then def.Name else item
		Net.fire("Notify", player, "Message", { Text = "Inventory is full: no room for the " .. name })
	end
	return nil
end

-- Elemental blueprint from veteran kills: Balance.ElementalBlueprint, counter Counters.ElementalPity.
local function rollBlueprint(player: Player): string?
	local config = (Balance :: any).ElementalBlueprint
	if type(config) ~= "table" or type(config.Item) ~= "string" then
		return nil
	end
	local chance = tonumber(config.VeteranChance) or 0
	return rollPityItem(player, config.Item, chance, tonumber(config.PityKills), "ElementalPity")
end

-- A pity roll from data: config = { Item, Chance, PityKills?, Counter } (e.g. Data/WorldBosses Rewards.Blueprint).
-- No Notify("Loot") of its own: the caller reports the item with the rest of the reward. Returns the item id or nil.
function LootService:RollPity(
	player: Player,
	config: { Item: string, Chance: number, PityKills: number?, Counter: string }
): string?
	if player.Parent == nil or type(config) ~= "table" then
		return nil
	end
	if type(config.Item) ~= "string" or type(config.Counter) ~= "string" or config.Counter == "" then
		warn("[LootService] RollPity: needs Item and Counter")
		return nil
	end
	return rollPityItem(player, config.Item, tonumber(config.Chance) or 0, tonumber(config.PityKills), config.Counter)
end

-- level is passed for future level-scaled tables; the first slice does not scale.
-- opts.Veteran: the kill was a veteran (model attribute Veteran), which adds the Elemental blueprint roll.
-- opts.Position: where the monster died; sent with the loot so the client can fly the rewards from there.
function LootService:Roll(player: Player, monsterId: string, level: number, opts: { Veteran: boolean?, Position: Vector3? }?)
	local _ = level
	if player.Parent == nil then
		return
	end
	local veteran = opts ~= nil and opts.Veteran == true
	local lootTable = LootTables[monsterId]
	if not lootTable and not veteran then
		return
	end

	local goldGiven = 0
	local given: { { Id: string, Count: number } } = {}
	if lootTable then
		goldGiven = rollInto(player, lootTable, monsterId, given)
	end

	if veteran then
		local blueprint = rollBlueprint(player)
		if blueprint then
			table.insert(given, { Id = blueprint, Count = 1 })
		end
	end

	if (goldGiven > 0 or #given > 0) and player.Parent ~= nil then
		local position = if opts then opts.Position else nil
		Net.fire("Notify", player, "Loot", { Gold = goldGiven, Items = given, Position = position })
	end
end

-- Rolls a LootTables entry that is not a monster (a chest): one Notify("Loot"), and returns what was given as
-- { Gold, Items = { { Id, Count } } }, or nil for an unknown table. The caller checks inventory room first:
-- items that do not fit are skipped (GDD 17.3: check before you give).
-- opts.Pity = a RollPity config: its item (if it drops) joins the same Notify("Loot") and the returned Items.
function LootService:RollTable(
	player: Player,
	tableId: string,
	opts: { Pity: any? }?
): { Gold: number, Items: { { Id: string, Count: number } } }?
	local lootTable = LootTables[tableId]
	if type(tableId) ~= "string" or not lootTable then
		warn("[LootService] RollTable: unknown table " .. tostring(tableId))
		return nil
	end
	if player.Parent == nil then
		return nil
	end
	local given: { { Id: string, Count: number } } = {}
	local goldGiven = rollInto(player, lootTable, tableId, given)
	local pity = if type(opts) == "table" then opts.Pity else nil
	if type(pity) == "table" then
		local item = self:RollPity(player, pity)
		if item then
			table.insert(given, { Id = item, Count = 1 })
		end
	end
	if (goldGiven > 0 or #given > 0) and player.Parent ~= nil then
		Net.fire("Notify", player, "Loot", { Gold = goldGiven, Items = given })
	end
	return { Gold = goldGiven, Items = given }
end

return LootService
