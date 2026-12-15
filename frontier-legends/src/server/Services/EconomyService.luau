--!strict
-- The only place where Gold changes (GDD 6, TDD 16). Gold never goes negative; every change is logged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Validate = require(Shared:WaitForChild("Util"):WaitForChild("Validate"))

local EconomyService = {}

local PlayerDataService: any

local function currentGold(data: { [string]: any }): number
	local gold = tonumber(data.Gold) or 0
	return math.max(math.floor(gold), 0)
end

local function log(player: Player, delta: number, balance: number, reason: string?)
	-- TODO: report economy events with AnalyticsService:LogEconomyEvent(player, Source/Sink flow type, "Gold",
	-- math.abs(delta), balance, transaction type, reason) once analytics is set up.
	print(("[Economy] %s (%d) gold %s%d -> %d (%s)"):format(
		player.Name,
		player.UserId,
		if delta >= 0 then "+" else "-",
		math.floor(math.abs(delta)),
		math.floor(balance),
		reason or "unknown"
	))
end

-- Adds gold. `amount` is rounded down; returns false for invalid amounts or a player without a loaded profile.
function EconomyService:AddGold(player: Player, amount: number, reason: string): boolean
	if not Validate.finite(amount) or amount < 0 then
		warn(("[Economy] AddGold rejected invalid amount %s (%s)"):format(tostring(amount), tostring(reason)))
		return false
	end
	local data = PlayerDataService:Get(player)
	if not data then
		return false
	end
	local delta = math.floor(amount)
	if delta == 0 then
		return true
	end
	local balance = currentGold(data) + delta
	data.Gold = balance
	log(player, delta, balance, reason)
	PlayerDataService:Replicate(player, "Gold")
	return true
end

-- Spends gold. `amount` is rounded up (never undercharges); returns false if the player cannot afford it.
function EconomyService:SpendGold(player: Player, amount: number, reason: string): boolean
	if not Validate.finite(amount) or amount < 0 then
		warn(("[Economy] SpendGold rejected invalid amount %s (%s)"):format(tostring(amount), tostring(reason)))
		return false
	end
	local data = PlayerDataService:Get(player)
	if not data then
		return false
	end
	local cost = math.ceil(amount)
	local gold = currentGold(data)
	if gold < cost then
		return false
	end
	if cost == 0 then
		return true
	end
	local balance = gold - cost
	data.Gold = balance
	log(player, -cost, balance, reason)
	PlayerDataService:Replicate(player, "Gold")
	return true
end

function EconomyService:Init(registry)
	PlayerDataService = registry.PlayerDataService
end

function EconomyService:Start() end

return EconomyService
