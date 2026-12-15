--!strict
-- Profession levels and XP: Miner, Blacksmith, Hunter (GDD 6.3, 7). Profile key `Professions` (schema v2).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Net = require(Shared:WaitForChild("Net"))
local Validate = require(Shared:WaitForChild("Util"):WaitForChild("Validate"))

local ProfessionService = {}

local PlayerDataService: any

local function isProfession(profession: any): boolean
	return type(profession) == "string" and table.find(Balance.Professions.List, profession) ~= nil
end

-- The player's entry for `profession`, created on demand (a profession added to Balance later).
local function getEntry(player: Player, profession: string): { [string]: any }?
	local data = PlayerDataService:Get(player)
	if not data or not isProfession(profession) then
		return nil
	end
	if type(data.Professions) ~= "table" then
		data.Professions = {}
	end
	local entry = data.Professions[profession]
	if type(entry) ~= "table" then
		entry = { Level = 1, XP = 0 }
		data.Professions[profession] = entry
	end
	return entry
end

-- Profession level (1..MaxLevel). 0 if the profile is not loaded or the profession is unknown, so level checks fail.
function ProfessionService:GetLevel(player: Player, profession: string): number
	local entry = getEntry(player, profession)
	if not entry then
		return 0
	end
	return tonumber(entry.Level) or 1
end

-- Adds profession XP, levelling up per Balance.ProfessionXPToNext up to Balance.Professions.MaxLevel.
function ProfessionService:AddXP(player: Player, profession: string, amount: number)
	if not Validate.finite(amount) or amount <= 0 then
		return
	end
	local entry = getEntry(player, profession)
	if not entry then
		warn(("[Profession] AddXP: unknown profession %s or profile not loaded"):format(tostring(profession)))
		return
	end
	local maxLevel = Balance.Professions.MaxLevel
	local level = tonumber(entry.Level) or 1
	if level >= maxLevel then
		return
	end
	local xp = (tonumber(entry.XP) or 0) + math.floor(amount)
	local gained = 0
	while level < maxLevel and xp >= Balance.ProfessionXPToNext(level) do
		xp -= Balance.ProfessionXPToNext(level)
		level += 1
		gained += 1
	end
	if level >= maxLevel then
		xp = 0
	end
	entry.Level = level
	entry.XP = xp
	PlayerDataService:Replicate(player, "Professions")
	if gained > 0 then
		Net.fire("Notify", player, "Message", { Text = ("%s level %d"):format(profession, level) })
	end
end

function ProfessionService:Init(registry)
	PlayerDataService = registry.PlayerDataService
end

function ProfessionService:Start() end

return ProfessionService
