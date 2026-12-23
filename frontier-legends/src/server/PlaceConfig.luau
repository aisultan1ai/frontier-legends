-- Per-Place settings (CONTRACTS "Slice 6", "Slice 9"). One codebase runs in every Place of the experience; Data/Places
-- picks the mode from game.PlaceId (Studio: workspace attributes DevPlaceMode and DevZone override it).
-- A Place's Data/Places `Extra` list adds services on top of its mode's list (WorldBossService in the Forest).
-- Services listed in OPTIONAL are skipped with a warning while their module does not exist yet, so the hub keeps
-- booting before session I lands them.

local Places = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Places"))

local CORE = {
	"PlayerDataService",
	"EconomyService",
	"InventoryService",
	"ProfessionService",
	"MasteryService",
	"CharacterService",
	"OriginService", -- everywhere: Fate Tokens are paid in every Place; draws only work at the obelisk
	"CombatService",
	"LootService",
	"MonsterService",
}

local function list(...: { string }): { string }
	local out = {}
	for _, part in { ... } do
		for _, name in part do
			table.insert(out, name)
		end
	end
	return out
end

local CONFIGS = {
	Hub = {
		PlaceName = "Greenhaven",
		-- Init and Start run in this order.
		Services = list(CORE, {
			"GatheringService",
			"ForgeService",
			"ShopService",
			"WaystoneService",
			"LoginRewardService",
			"QuestService",
			"MountService", -- session I: grants the mount (quest) and rides outside the town core
			"PartyService",
			"TravelService",
			"WorldBossService", -- relay only here: announcements and "Go" (the Guardian lives in WhisperingForest)
			"TradeService", -- Slice 8 (session J)
			"GuildService", -- Slice 8 (session J)
			"SocialChatService", -- Slice 8 (session J): guild and party chat channels
		}),
		-- With no MonsterSpawn markers in the map, spawn a few test monsters near the origin.
		DevSpawnsIfEmpty = true,
	},
	-- Meadow Fields, Whispering Forest, Iron Hills (I-zones-spec.md §1). Forge, trade, login rewards and dailies are
	-- hub-only; the camp vendor at each zone entrance uses ShopService.
	Zone = {
		PlaceName = "Zone", -- replaced by the entry's Name below
		Services = list(CORE, {
			"GatheringService",
			"ShopService",
			"WaystoneService",
			"QuestService",
			"ActivityService", -- small games (session I; Data/ZoneEvents.Activities)
			"MountService", -- session I: riding (Data/Mounts)
			"PartyService",
			"TravelService",
			"GuildService",
			"SocialChatService",
		}),
		DevSpawnsIfEmpty = false,
	},
	Dungeon = {
		PlaceName = "Ancient Ruins",
		Services = list(CORE, {
			"QuestService", -- kills in the dungeon count for quests; nothing is accepted or turned in there
			"TravelService",
			"DungeonService", -- last: it drives the run
		}),
		DevSpawnsIfEmpty = false, -- the dungeon spawns only through DungeonService
	},
}

local OPTIONAL = {
	PartyService = true,
	TravelService = true,
	DungeonService = true,
	WorldBossService = true,
	TradeService = true,
	GuildService = true,
	SocialChatService = true,
	OriginService = true,
	ActivityService = true,
	MountService = true,
}

local placeKey = Places.CurrentKey()
local entry = Places.Get(placeKey)
local mode = Places.Current()
local config = CONFIGS[mode]
local folder = script.Parent:WaitForChild("Services")
local services = {}
local wanted = table.clone(config.Services)
if entry and type(entry.Extra) == "table" then
	for _, name in entry.Extra do
		if not table.find(wanted, name) then
			table.insert(wanted, name)
		end
	end
end
if mode == "Zone" and entry and type(entry.Name) == "string" then
	config.PlaceName = entry.Name
end
for _, name in wanted do
	if OPTIONAL[name] and not folder:FindFirstChild(name) then
		warn(("[FRONTIER] %s is not in Services yet; skipped"):format(name))
	else
		table.insert(services, name)
	end
end
config.Services = services
config.Mode = mode
config.PlaceKey = placeKey

return config
