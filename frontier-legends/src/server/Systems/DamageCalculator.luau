--!strict
-- Damage formula (GDD 5.5), computed only on the server:
--   Damage = W * Q * (1 + 0.05 * E) * (1 + S / 100) * K * 100 / (100 + D) * C * M * R
-- W weapon base damage, Q quality multiplier, E enhance level, S the school's main stat,
-- K hit or skill multiplier (2.5 = 250 %), D target Defense, C crit multiplier or 1,
-- M element multiplier (1.25 weakness, 0.75 resistance, else 1), R random spread.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Formulas = require(Shared:WaitForChild("Formulas"))

export type Params = {
	WeaponDamage: number, -- W
	Quality: string?, -- key of Balance.QualityMultiplier; nil = Standard
	Enhance: number?, -- E, 0..10
	Stat: number, -- S
	Multiplier: number, -- K
	Defense: number, -- D
	CritChance: number, -- 0..1
	Element: number?, -- M; nil = 1
	ForceCrit: boolean?,
	CritBonus: number?, -- added to the crit multiplier on a crit (Eagle Eye)
}

local DamageCalculator = {}

local rng = Random.new()

-- Returns the final damage (an integer, at least 1) and whether it was a critical hit.
function DamageCalculator.Compute(p: Params): (number, boolean)
	local quality = Balance.QualityMultiplier[p.Quality or "Standard"] or 1
	local enhance = 1 + Balance.EnhancePerLevel * math.max(0, p.Enhance or 0)
	local stat = 1 + math.max(0, p.Stat) / 100
	local defense = Formulas.DamageTaken(math.max(0, p.Defense))
	local crit = p.ForceCrit == true or rng:NextNumber() < math.clamp(p.CritChance, 0, 1)
	local critMultiplier = if crit then Balance.Stats.CritMultiplier + math.max(0, p.CritBonus or 0) else 1
	local element = p.Element or 1
	local variance = rng:NextNumber(Balance.DamageVariance.Min, Balance.DamageVariance.Max)

	local raw = p.WeaponDamage * quality * enhance * stat * p.Multiplier * defense * critMultiplier * element * variance
	if raw ~= raw then -- NaN guard: bad data must never produce a broken number
		raw = 1
	end
	return math.max(1, math.floor(raw + 0.5)), crit
end

return DamageCalculator
