--!strict
-- Weapon mastery per school (GDD 3.3, 4): levels, XP, skill and passive unlocks. Profile key `Mastery`.
-- School synergies (GDD 4.6): Skills.Synergies[id] unlocks at Mastery >= its Mastery in both its Schools. One is
-- active, saved as profile key `Synergy` (an id, "" = none; schema v8), chosen with the SetSynergy remote out of
-- combat, and works with any weapon. CombatService asks GetSynergy for the effects.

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
local Synergies: { [string]: any }? = (Skills :: any).Synergies -- nil until the shared data lands: synergies off

local MasteryService = {}

local PlayerDataService: any
local CombatService: any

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

-- Ids of the synergies a level-up to `level` in `school` just unlocked.
local function synergiesUnlockedBy(player: Player, school: string, level: number): { string }
	local list = {}
	if not Synergies then
		return list
	end
	for id, def in Synergies do
		if type(def) == "table" and type(def.Schools) == "table" and table.find(def.Schools, school) then
			if level == (tonumber(def.Mastery) or 10) and MasteryService:IsSynergyUnlocked(player, id) then
				table.insert(list, id)
			end
		end
	end
	table.sort(list)
	return list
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
		local synergies = synergiesUnlockedBy(player, school, newLevel)
		Net.fire("Notify", player, "MasteryUp", {
			School = school,
			Level = newLevel,
			Unlocked = unlockedAt(school, newLevel),
			Synergies = if #synergies > 0 then synergies else nil, -- synergy ids this level unlocked
		})
	end
end

-- True when both schools of synergy `id` are at its Mastery level.
function MasteryService:IsSynergyUnlocked(player: Player, id: string): boolean
	local def = if Synergies and type(id) == "string" then Synergies[id] else nil
	if type(def) ~= "table" or type(def.Schools) ~= "table" then
		return false
	end
	local need = tonumber(def.Mastery) or 10
	for _, school in def.Schools do
		if MasteryService:GetLevel(player, school) < need then
			return false
		end
	end
	return true
end

-- The active synergy's id and data, or nil. A saved id that is unknown or no longer unlocked counts as none.
function MasteryService:GetSynergy(player: Player): (string?, any)
	local data = PlayerDataService:Get(player)
	local id = if data then data.Synergy else nil
	if type(id) ~= "string" or id == "" or not Synergies or not MasteryService:IsSynergyUnlocked(player, id) then
		return nil, nil
	end
	return id, Synergies[id]
end

-- Sets the active synergy ("" clears it). Returns (ok, reason): "Unknown", "Locked", "InCombat", "NoProfile".
function MasteryService:SetSynergy(player: Player, id: string): (boolean, string?)
	local data = PlayerDataService:Get(player)
	if not data then
		return false, "NoProfile"
	end
	if type(id) ~= "string" then
		return false, "Unknown"
	end
	if id ~= "" then
		if not Synergies or type(Synergies[id]) ~= "table" then
			return false, "Unknown"
		end
		if not MasteryService:IsSynergyUnlocked(player, id) then
			return false, "Locked"
		end
	end
	if CombatService and type(CombatService.IsInCombat) == "function" and CombatService:IsInCombat(player) then
		return false, "InCombat"
	end
	if data.Synergy == id then
		return true, nil
	end
	data.Synergy = id
	player:SetAttribute("Synergy", if id ~= "" then id else nil)
	PlayerDataService:Replicate(player, "Synergy")
	return true, nil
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
	CombatService = registry.CombatService
end

function MasteryService:Start()
	-- The Synergy attribute mirrors the saved choice (other clients' nameplates or tooltips may read it).
	if type(PlayerDataService.Loaded) == "table" and type(PlayerDataService.Loaded.Connect) == "function" then
		PlayerDataService.Loaded:Connect(function(player: Player)
			local id = MasteryService:GetSynergy(player)
			player:SetAttribute("Synergy", id)
		end)
	end
	-- SetSynergy(id: string): needs the remote in Net/Definitions (coordinator); until then this does nothing.
	local ok, err = pcall(Net.on, "SetSynergy", function(player: Player, id: string)
		local done, reason = MasteryService:SetSynergy(player, id)
		Net.fire("Notify", player, "Synergy", { Id = id, Ok = done, Reason = reason })
	end)
	if not ok then
		warn("[MasteryService] SetSynergy remote not defined yet: " .. tostring(err))
	end
end

return MasteryService
