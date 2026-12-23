--!strict
-- The Places of the experience (GDD 15.1; CONTRACTS "Slice 6" and "Slice 9"). One codebase runs in every Place;
-- PlaceConfig asks Places.Current() which mode this server is in, and the client uses the same answer.
-- Hub = Greenhaven (town, 4 gates). Zone = an open-world region behind a gate (I-zones-spec.md). Dungeon = a run.
-- Gate: the town gate whose portal leads there. Levels: the recommended range (gate sign, confirm, arrival title).
-- DeepLevels (optional): a second, harder area of the same zone, shown after Levels as "deep a-b".
-- RequiresQuest: the gate stays sealed until that quest is completed. Extra: services only that Place runs on top
-- of its mode's list (PlaceConfig). Color: the zone's accent (teleport screen, gate runes, map).
-- Studio only: workspace attribute DevPlaceMode ("Hub" | "Zone" | "Dungeon") overrides the PlaceId, and DevZone
-- names the zone for "Zone" (default WhisperingForest). A live server ignores both.

local RunService = game:GetService("RunService")

local Places = {
	Greenhaven = { PlaceId = 133593704297365, Mode = "Hub", Name = "Greenhaven", Color = Color3.fromRGB(201, 168, 92) },
	MeadowFields = {
		PlaceId = 139481899045341,
		Mode = "Zone",
		Name = "Meadow Fields",
		Gate = "North",
		Levels = { 1, 5 },
		RequiresQuest = "main_first_steps",
		Color = Color3.fromRGB(240, 200, 90),
	},
	WhisperingForest = {
		PlaceId = 119046862395163,
		Mode = "Zone",
		Name = "Whispering Forest",
		Gate = "East",
		Levels = { 4, 10 },
		DeepLevels = { 16, 20 }, -- the deep forest (thornlings, Moss Golem, Forest Guardian): "Lv 4-10 · deep 16-20"
		Extra = { "WorldBossService" }, -- the Forest Guardian lives here; the hub only relays its announcements
		Color = Color3.fromRGB(70, 200, 130),
	},
	IronHills = {
		PlaceId = 122570930330717,
		Mode = "Zone",
		Name = "Iron Hills",
		Gate = "West",
		Levels = { 7, 13 },
		Color = Color3.fromRGB(150, 200, 240),
	},
	AncientRuins = {
		PlaceId = 82154494921947,
		Mode = "Dungeon",
		Name = "Ancient Ruins",
		Gate = "South",
		Levels = { 12, 16 },
		DungeonId = "ancient_ruins",
		Color = Color3.fromRGB(150, 100, 220), -- violet: apart from Meadow gold
	},
}

local MODES = { Hub = true, Zone = true, Dungeon = true }
local DEV_KEYS = { Hub = "Greenhaven", Dungeon = "AncientRuins" }
local DEFAULT_DEV_ZONE = "WhisperingForest"
local warnedDevZone = false

local function entry(key: any): any
	if type(key) ~= "string" then
		return nil
	end
	local value = (Places :: any)[key]
	return if type(value) == "table" and type(value.PlaceId) == "number" then value else nil
end

-- The Places key of the Place with this PlaceId, or nil (0 and unknown ids too).
function Places.KeyForPlaceId(placeId: any): string?
	if type(placeId) ~= "number" or placeId == 0 then
		return nil
	end
	for key, value in Places :: any do
		if type(value) == "table" and value.PlaceId == placeId then
			return key
		end
	end
	return nil
end

-- This server's (or client's) Places key. Unknown PlaceIds (an unsaved local file) count as Greenhaven.
function Places.CurrentKey(): string
	if RunService:IsStudio() then
		local override = workspace:GetAttribute("DevPlaceMode")
		if type(override) == "string" and MODES[override] then
			if override ~= "Zone" then
				return DEV_KEYS[override]
			end
			local zone = workspace:GetAttribute("DevZone")
			local value = entry(zone)
			if value and value.Mode == "Zone" then
				return zone :: string
			end
			if not warnedDevZone then
				warnedDevZone = true
				warn(("[Places] DevPlaceMode = Zone but DevZone %s is not a Zone; using %s"):format(
					tostring(zone),
					DEFAULT_DEV_ZONE
				))
			end
			return DEFAULT_DEV_ZONE
		end
	end
	return Places.KeyForPlaceId(game.PlaceId) or "Greenhaven"
end

-- "Hub" | "Zone" | "Dungeon" for this server or client.
function Places.Current(): string
	return entry(Places.CurrentKey()).Mode
end

-- The entry for a key, or nil.
function Places.Get(key: any): any
	return entry(key)
end

-- True when the Place exists on Roblox (a PlaceId has been filled in).
function Places.IsOpen(key: any): boolean
	local value = entry(key)
	return value ~= nil and value.PlaceId ~= 0
end

-- The Places entry key ("AncientRuins") for a dungeon id, or nil.
function Places.ForDungeon(dungeonId: string): string?
	for key, value in Places :: any do
		if type(value) == "table" and value.DungeonId == dungeonId then
			return key
		end
	end
	return nil
end

return Places
