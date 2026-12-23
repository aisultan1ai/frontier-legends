-- Texts and colours for hero origins (Data/Origins), shared by the Awakening screen and the Origin button. The words
-- come from E's opening texts; every number is read from the data, so a rebalance never needs a text change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local ItemDisplay = require(Data:WaitForChild("ItemDisplay"))
local Origins = require(Data:WaitForChild("Origins")) :: any

local OriginInfo = {}

OriginInfo.RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local PITY = { "Rare", "Epic", "Legendary" }

-- The light of each bloodline (the stone's veins, the glow, the name).
local ACCENTS: { [string]: Color3 } = {
	hearthfolk = Color3.fromRGB(242, 178, 92),
	stonekin = Color3.fromRGB(168, 184, 204),
	reedfolk = Color3.fromRGB(196, 214, 108),
	rootborn = Color3.fromRGB(104, 190, 116),
	moonmarked = Color3.fromRGB(176, 200, 255),
	emberblood = Color3.fromRGB(255, 122, 72),
	starwoven = Color3.fromRGB(134, 226, 224),
}

function OriginInfo.get(id: any): any
	return if typeof(id) == "string" then Origins.List[id] else nil
end

function OriginInfo.accent(id: any): Color3
	local def = OriginInfo.get(id)
	return ACCENTS[id] or (if def then OriginInfo.rarityColor(def.Rarity) else Color3.fromRGB(201, 168, 92))
end

function OriginInfo.rarityColor(rarity: string): Color3
	return (ItemDisplay.RarityColor :: any)[rarity] or ItemDisplay.RarityColor.Common
end

-- 0.02 -> "2%", 0.055 -> "5.5%", 0.25 -> "25%": whole numbers, one decimal place under 10.
local function percent(value: any): string
	local n = (tonumber(value) or 0) * 100
	if n >= 10 then
		return string.format("%d%%", math.floor(n + 0.5))
	end
	local tenths = math.floor(n * 10 + 0.5)
	return if tenths % 10 == 0 then string.format("%d%%", tenths // 10) else string.format("%.1f%%", tenths / 10)
end

-- 3 -> "3", 1.5 -> "1.5"
local function seconds(value: any): string
	return string.format("%g", tonumber(value) or 0)
end

local PASSIVES: { [string]: (any) -> string } = {
	PotionHealing = function(p)
		return `Potions heal {percent(p.Value)} more.`
	end,
	MaxHealth = function(p)
		return `+{percent(p.Value)} max health.`
	end,
	OutOfCombatSpeed = function(p)
		return `+{percent(p.Value)} speed out of combat.`
	end,
	GatherSpeed = function(p)
		return `Gather {percent(p.Value)} faster.`
	end,
	NightCrit = function(p)
		return `+{percent(p.Value)} crit chance at night.`
	end,
	BurnOnHit = function(p)
		return `{percent(p.Chance)} of hits set enemies burning.`
	end,
	BonusCommonDrop = function()
		return "Find a few more common materials."
	end,
}

local ACTIVES: { [string]: (any) -> string } = {
	origin_second_wind = function(a)
		return `heal {percent(a.HealPercent)} over {seconds(a.Over)}s.`
	end,
	origin_stand_firm = function(a)
		return `take {percent(1 - (a.DamageTakenMultiplier or 1))} less damage, can't be staggered.`
	end,
	origin_gust_step = function()
		return "an extra dodge."
	end,
	origin_bramble_snare = function(a)
		return `hit and root an enemy for {seconds(a.Root)}s.`
	end,
	origin_moonveil = function(a)
		return `fade for {seconds(a.Duration)}s, enemies lose track of you.`
	end,
	origin_kindle = function(a)
		return `your next {seconds(a.NextHits)} hits deal {percent(a.BonusMultiplier)} more.`
	end,
	origin_blink = function()
		return "flash a short way forward."
	end,
}

function OriginInfo.passiveLine(id: any): string
	local def = OriginInfo.get(id)
	local line = def and def.Passive and PASSIVES[def.Passive.Kind]
	return if line then line(def.Passive) else ""
end

-- "Stand Firm - take 25% less damage, can't be staggered."
function OriginInfo.activeLine(id: any): string
	local def = OriginInfo.get(id)
	local active = def and def.Active
	if not active then
		return ""
	end
	local line = ACTIVES[active.Id]
	return if line then `{active.Name} - {line(active)}` else active.Name
end

function OriginInfo.activeName(id: any): string
	local def = OriginInfo.get(id)
	return if def and def.Active then def.Active.Name else ""
end

function OriginInfo.cooldownLine(id: any): string
	local def = OriginInfo.get(id)
	return if def and def.Active then `Cooldown {seconds(def.Active.Cooldown)}s` else ""
end

-- { { Rarity, Text = "Hearthfolk 28%, Stonekin 26%" } }: the base odds of one draw, straight from the weights.
function OriginInfo.oddsRows(): { { Rarity: string, Text: string } }
	local total = 0
	for _, id in Origins.Order do
		total += Origins.List[id].Weight
	end
	local rows = {}
	for _, rarity in OriginInfo.RARITIES do
		local names = {}
		for _, id in Origins.Order do
			local def = Origins.List[id]
			if def.Rarity == rarity then
				table.insert(names, `{def.Name} {percent(def.Weight / total)}`)
			end
		end
		if #names > 0 then
			table.insert(rows, { Rarity = rarity, Text = table.concat(names, ", ") })
		end
	end
	return rows
end

function OriginInfo.guaranteeText(): string
	local pity = Origins.Draw.Pity
	return `Guaranteed: Rare or better within {pity.Rare} draws, Epic or better within {pity.Epic}, `
		.. `Legendary within {pity.Legendary}.`
end

-- The counters after these draws, starting from none (the server's rule: a draw resets every counter up to its rank).
function OriginInfo.pityAfter(ids: { string }): { [string]: number }
	local counters = { Rare = 0, Epic = 0, Legendary = 0 }
	for _, id in ids do
		local def = OriginInfo.get(id)
		local rank = if def then Origins.RarityRank[def.Rarity] or 0 else 0
		for _, rarity in PITY do
			counters[rarity] = if rank >= Origins.RarityRank[rarity] then 0 else counters[rarity] + 1
		end
	end
	return counters
end

-- "Rare or better in 4 draws" for each guarantee. counters = the profile's Origin.Pity.
function OriginInfo.pityLines(counters: any): { string }
	local lines = {}
	for _, rarity in PITY do
		local done = if typeof(counters) == "table" then tonumber(counters[rarity]) or 0 else 0
		local left = math.max(1, Origins.Draw.Pity[rarity] - done)
		local name = if rarity == "Legendary" then rarity else rarity .. " or better"
		table.insert(lines, `{name} in {left} draw{if left == 1 then "" else "s"}`)
	end
	return lines
end

function OriginInfo.maxTokens(): number
	return Origins.Draw.MaxTokens
end

function OriginInfo.creationDraws(): number
	return Origins.Draw.CreationDraws
end

-- Character levels after the first at which the trait grows: "6, 12 and 18".
function OriginInfo.stageLevels(id: any): string
	local def = OriginInfo.get(id)
	local levels = {}
	for level in if def and def.Trait then def.Trait.Stages else {} do
		if level > 1 then
			table.insert(levels, level)
		end
	end
	table.sort(levels)
	if #levels < 2 then
		return tostring(levels[1] or "")
	end
	local last = table.remove(levels)
	return `{table.concat(levels, ", ")} and {last}`
end

return OriginInfo
