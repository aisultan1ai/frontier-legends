--!strict
-- Pure formulas shared by server and client (the client uses them only for display).
-- Damage dealt is computed on the server only, in server/Systems/DamageCalculator.

local Balance = require(script.Parent.Data.Balance)

local Formulas = {}

export type Derived = {
	MaxHealth: number,
	MaxMana: number,
	MaxStamina: number,
	Strength: number,
	Agility: number,
	Intelligence: number,
	Defense: number,
	CritChance: number,
}

-- level: character level; allocated: points spent per primary stat; gear: flat bonuses from equipment.
function Formulas.DerivedStats(level: number, allocated: { [string]: number }, gear: { [string]: number }?): Derived
	local s = Balance.Stats
	local g: { [string]: number } = gear or {}
	local function primary(name: string): number
		return s.BasePrimary + (allocated[name] or 0) + (g[name] or 0)
	end
	local intelligence = primary("Intelligence")
	local agility = primary("Agility")
	return {
		MaxHealth = s.BaseHealth + s.HealthPerLevel * (level - 1) + (g.Health or 0),
		MaxMana = s.BaseMana + s.ManaPerLevel * (level - 1) + s.ManaPerIntelligence * (intelligence - s.BasePrimary),
		MaxStamina = s.BaseStamina + (g.Stamina or 0),
		Strength = primary("Strength"),
		Agility = agility,
		Intelligence = intelligence,
		Defense = primary("Defense"),
		CritChance = s.BaseCritChance + s.CritPerAgility * agility + (g.CritChance or 0),
	}
end

-- All stat points a character has earned by this level (spent + unspent).
function Formulas.TotalPointsForLevel(level: number): number
	return Balance.Stats.PointsPerLevel * (level - 1)
end

function Formulas.MonsterMaxHealth(level: number, multiplier: number?): number
	local m = Balance.Monster
	return (m.BaseHealth + m.HealthPerLevel * level) * (multiplier or 1)
end

function Formulas.MonsterDefense(level: number): number
	return Balance.Monster.DefensePerLevel * level
end

-- Share of damage that gets through `defense` (GDD 5.5).
function Formulas.DamageTaken(defense: number): number
	return 100 / (100 + defense)
end

-- Armour bonuses (GDD 3.1, 7.3), for the server (CharacterService:GetStats) and the client (tooltips, stat sheet).
-- pieces = { { Def = Armor.Items[id], Quality = item.Quality, Enhance = item.Enhance } }. Each stat of each piece is
-- def.Stats[stat] x QualityMultiplier x (1 + EnhancePerLevel x Enhance), summed, then rounded. The result is the
-- `gear` table of Formulas.DerivedStats (Defense, Health, Stamina, Strength, Agility, Intelligence).
function Formulas.ArmorStats(pieces: { { Def: any, Quality: string?, Enhance: number? } }): { [string]: number }
	local total: { [string]: number } = {}
	for _, piece in pieces do
		local stats = if type(piece.Def) == "table" then piece.Def.Stats else nil
		if type(stats) == "table" then
			local quality = Balance.QualityMultiplier[piece.Quality or "Standard"] or 1
			local level = math.clamp(math.floor(tonumber(piece.Enhance) or 0), 0, Balance.Forge.EnhanceMax)
			local scale = quality * (1 + Balance.EnhancePerLevel * level)
			for stat, base in stats do
				if type(base) == "number" then
					total[stat] = (total[stat] or 0) + base * scale
				end
			end
		end
	end
	for stat, value in total do
		-- Health and Stamina are whole points; the rest keep one decimal, so every Enhance level gives something.
		local step = if stat == "Health" or stat == "Stamina" then 1 else 0.1
		total[stat] = math.floor(value / step + 0.5) * step
	end
	return total
end

-- Forge (GDD 7.2, 7.3). The client calls these to preview costs and chances; the server uses the same numbers.

-- Crafted quality: (guaranteed quality, chance of one step higher).
-- anyUncommon = true when any input is Uncommon or rarer.
function Formulas.CraftQuality(blacksmithLevel: number, recipeLevel: number, anyUncommon: boolean): (string, number)
	local forge = Balance.Forge
	local delta = blacksmithLevel - recipeLevel
	local guaranteed = "Standard"
	for _, step in forge.QualitySteps do
		if delta >= step.MinDelta then
			guaranteed = step.Quality
			break
		end
	end
	local chance = forge.UpgradeChance + (if anyUncommon then forge.UncommonBonus else 0)
	return guaranteed, chance
end

-- The quality one step above `quality` (Masterwork stays Masterwork).
function Formulas.NextQuality(quality: string): string
	local order = Balance.Forge.QualityOrder
	for i, name in order do
		if name == quality then
			return order[math.min(i + 1, #order)]
		end
	end
	return quality
end

-- Enhancing to `targetLevel` (1..EnhanceMax): (gold, stones, success chance 0..1).
-- fails = the item's EnhanceFails counter (failed tries since its last success).
function Formulas.EnhanceCost(targetLevel: number, fails: number): (number, number, number)
	local forge = Balance.Forge
	local row = forge.Enhance[targetLevel]
	if not row then
		return 0, 0, 0
	end
	local gold = forge.EnhanceGoldPerLevelSq * targetLevel * targetLevel
	local chance = math.min(1, row.Chance + forge.FailBonus * math.max(0, fails))
	return gold, row.Stones, chance
end

-- Gold an NPC pays for one unit of something worth `value`.
-- Anything with a Value of at least 1 sells for at least 1 Gold; only Value 0 cannot be sold.
function Formulas.SellPrice(value: number): number
	if value <= 0 then
		return 0
	end
	return math.max(1, math.floor(value * Balance.Shop.SellRatio))
end

return Formulas
