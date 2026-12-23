-- Zone helpers for the UI (Slice 9, I-zones-spec): names, gates, levels and colours of the Places, which Place this
-- client is in, and the "how do I get there" hint for something in another Place.
-- Works before and after the coordinator's Data/Places patch (spec 9.1): it uses Places.CurrentKey / Places.Get
-- when they exist and falls back to the old Places.Current() ("Hub" | "Dungeon") and built-in names otherwise.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Places"))

local ZoneInfo = {}

ZoneInfo.HUB = "Greenhaven"

-- Shown until Data/Places carries Name / Gate / Levels / Color (spec 9.1 values).
local FALLBACK = {
	Greenhaven = { Name = "Greenhaven", Mode = "Hub", Color = Color3.fromRGB(232, 196, 110) },
	MeadowFields = { Name = "Meadow Fields", Mode = "Zone", Gate = "North", Levels = { 1, 5 }, Color = Color3.fromRGB(240, 200, 90) },
	WhisperingForest = { Name = "Whispering Forest", Mode = "Zone", Gate = "East", Levels = { 4, 10 }, DeepLevels = { 16, 20 }, Color = Color3.fromRGB(70, 200, 130) },
	IronHills = { Name = "Iron Hills", Mode = "Zone", Gate = "West", Levels = { 7, 13 }, Color = Color3.fromRGB(150, 200, 240) },
	AncientRuins = { Name = "Ancient Ruins", Mode = "Dungeon", Gate = "South", Levels = { 12, 16 }, Color = Color3.fromRGB(150, 100, 220) }, -- violet (hub plan)
}

local function spaced(key: string): string
	return (string.gsub(key, "(%l)(%u)", "%1 %2"))
end

-- The entry for a Places key: Data/Places first, the built-in values for anything it lacks.
function ZoneInfo.get(key: any): { [string]: any }?
	if typeof(key) ~= "string" then
		return nil
	end
	local entry: any = nil
	local getter = (Places :: any).Get
	if typeof(getter) == "function" then
		local ok, result = pcall(getter, key)
		entry = if ok then result else nil
	end
	if typeof(entry) ~= "table" then
		local raw = (Places :: any)[key]
		entry = if typeof(raw) == "table" then raw else nil
	end
	local fallback = FALLBACK[key]
	if not entry and not fallback then
		return nil
	end
	local merged = {}
	if fallback then
		for field, value in fallback do
			merged[field] = value
		end
	end
	if entry then
		for field, value in entry do
			merged[field] = value
		end
	end
	return merged
end

-- The Places key of this client's Place ("Greenhaven", "WhisperingForest", "AncientRuins", ...).
function ZoneInfo.currentKey(): string
	local current = (Places :: any).CurrentKey
	if typeof(current) == "function" then
		local ok, key = pcall(current)
		if ok and typeof(key) == "string" then
			return key
		end
	end
	local mode = Places.Current()
	if mode == "Dungeon" then
		return "AncientRuins"
	end
	return ZoneInfo.HUB
end

function ZoneInfo.name(key: any): string
	local entry = ZoneInfo.get(key)
	if entry and typeof(entry.Name) == "string" then
		return entry.Name
	end
	return if typeof(key) == "string" then spaced(key) else "?"
end

function ZoneInfo.color(key: any): Color3
	local entry = ZoneInfo.get(key)
	return if entry and typeof(entry.Color) == "Color3" then entry.Color else Color3.fromRGB(232, 196, 110)
end

local DOT = " \u{B7} " -- a middle dot (kept as an escape: source stays ASCII)

local function rangeText(range: any): string?
	if typeof(range) == "table" and typeof(range[1]) == "number" and typeof(range[2]) == "number" then
		return string.format("%d-%d", range[1], range[2])
	end
	return nil
end

-- "Lv 4-10", plus the deeper area when the Place has one (Places DeepLevels, informational only):
-- "Lv 4-10 \u{B7} deep 16-20". Nil for the hub. Level colouring elsewhere still uses Levels alone.
function ZoneInfo.levelText(key: any): string?
	local entry = ZoneInfo.get(key)
	local main = rangeText(entry and entry.Levels)
	if not main then
		return nil
	end
	local deep = rangeText(entry and entry.DeepLevels)
	return if deep then "Lv " .. main .. DOT .. "deep " .. deep else "Lv " .. main
end

-- "East gate", or nil.
function ZoneInfo.gateText(key: any): string?
	local entry = ZoneInfo.get(key)
	return if entry and typeof(entry.Gate) == "string" then entry.Gate .. " gate" else nil
end

-- How to reach Place `target` from here, or nil when it is this Place (or unknown):
--   in the hub: "Whispering Forest - East gate"; in a zone: "Greenhaven" for the hub, "Iron Hills (via Greenhaven)"
--   for another zone.
function ZoneInfo.route(target: any): string?
	if typeof(target) ~= "string" or not ZoneInfo.get(target) then
		return nil
	end
	local here = ZoneInfo.currentKey()
	if target == here then
		return nil
	end
	if here == ZoneInfo.HUB then
		local gate = ZoneInfo.gateText(target)
		return if gate then ZoneInfo.name(target) .. " - " .. gate else ZoneInfo.name(target)
	end
	if target == ZoneInfo.HUB then
		return ZoneInfo.name(target)
	end
	return ZoneInfo.name(target) .. " (via " .. ZoneInfo.name(ZoneInfo.HUB) .. ")"
end

-- Which portal of this Place leads towards `target`: the target itself from the hub, the hub from anywhere else.
function ZoneInfo.portalToward(target: any): string?
	if typeof(target) ~= "string" then
		return nil
	end
	local here = ZoneInfo.currentKey()
	if target == here then
		return nil
	end
	return if here == ZoneInfo.HUB then target else ZoneInfo.HUB
end

-- The Place of a data entry with an optional Place field (Waystones, Npcs): Place, else the hub.
function ZoneInfo.placeOf(def: any): string
	if typeof(def) == "table" and typeof(def.Place) == "string" then
		return def.Place
	end
	return ZoneInfo.HUB
end

return ZoneInfo
