--!strict
-- Weapon mastery per school (GDD 3.3, 4): levels, XP, skill and passive unlocks. Profile key `Mastery`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Skills = require(Shared:WaitForChild("Data"):WaitForChild("Skills"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local Validate = require(Shared:WaitForChild("Util"):WaitForChild("Validate"))

local SchoolDefs: { [string]: any } = Weapons.Schools :: any
local SkillsBySchool: { [string]: any } = Skills :: any
local Passives: { [string]: any } = Skills.Passives :: any

local MasteryService = {}

local PlayerDataService: any

-- The player's entry for `school`, created on demand. nil if the profile is not loaded or the school is unknown.
local function getEntry(player: Player, school: string): { [string]: any }?
	local data = PlayerDataService:Get(player)
	if not data or type(school) ~= "string" or SchoolDefs[school] == nil then
		return nil
	end
	if type(data.Mastery) ~= "table" then
		data.Mastery = {}
	end
	local entry = data.Mastery[school]
	if type(entry) ~= "table" then
		entry = { Level = 1, XP = 0 }
		data.Mastery[school] = entry
	end
	return entry
end

-- Name of the skill or passive of `school` that unlocks exactly at `level`, or nil.
local function unlockedAt(school: string, level: number): string?
	local list = SkillsBySchool[school]
	if type(list) == "table" then
		for _, skill in ipairs(list) do
			if skill.Mastery == level then
				return skill.Name
			end
		end
	end
	local passive = Passives[school]
	if passive and passive.Mastery == level then
		return passive.Name
	end
	return nil
end

-- Mastery level of `school` (1..MaxLevel); 0 if the profile is not loaded or the school is unknown.
function MasteryService:GetLevel(player: Player, school: string): number
	local entry = getEntry(player, school)
	if not entry then
		return 0
	end
	return tonumber(entry.Level) or 1
end

-- Adds mastery XP per Balance.MasteryXPToNext, capped at Balance.Mastery.MaxLevel. Sends one MasteryUp per level gained.
-- Multiplied by Balance.XPBoost.Multiplier while an XP boost (Profile.ActiveEffects.XPBoost) is active.
function MasteryService:AddXP(player: Player, school: string, amount: number)
	if not Validate.finite(amount) or amount <= 0 then
		return
	end
	local entry = getEntry(player, school)
	if not entry then
		return
	end
	local data = PlayerDataService:Get(player)
	local effects = if data then data.ActiveEffects else nil
	if type(effects) == "table" and type(effects.XPBoost) == "number" and effects.XPBoost > 0 then
		amount *= Balance.XPBoost.Multiplier
	end
	local maxLevel = Balance.Mastery.MaxLevel
	local level = math.floor(tonumber(entry.Level) or 1)
	if level >= maxLevel then
		return
	end
	-- Fractional XP (damage * XPPerDamage) is kept, so many small hits still add up.
	local xp = (tonumber(entry.XP) or 0) + amount
	local reached: { number } = {}
	while level < maxLevel and xp >= Balance.MasteryXPToNext(level) do
		xp -= Balance.MasteryXPToNext(level)
		level += 1
		table.insert(reached, level)
	end
	if level >= maxLevel then
		xp = 0
	end
	entry.Level = level
	entry.XP = xp
	PlayerDataService:Replicate(player, "Mastery")
	for _, newLevel in reached do
		Net.fire("Notify", player, "MasteryUp", { School = school, Level = newLevel, Unlocked = unlockedAt(school, newLevel) })
	end
end

-- True when the school's passive is unlocked (mastery >= Skills.Passives[school].Mastery).
function MasteryService:HasPassive(player: Player, school: string): boolean
	local passive = Passives[school]
	if not passive then
		return false
	end
	return MasteryService:GetLevel(player, school) >= passive.Mastery
end

function MasteryService:Init(registry)
	PlayerDataService = registry.PlayerDataService
end

function MasteryService:Start() end

return MasteryService
