--!strict
-- Loads, locks, saves and replicates player profiles (GDD 13, TDD 16).
-- DataStore record per player: { Data = profile, Lock = { JobId, Time } }.
-- A server only plays on a profile whose lock it holds, and never overwrites a record locked by another server.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Waystones = require(Shared:WaitForChild("Data"):WaitForChild("Waystones"))
local Net = require(Shared:WaitForChild("Net"))
local NetDefinitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

-- Storage settings. The teleport lock wait is in Balance.Data; the rest stay here (they define the storage format).
-- STORE_NAME keeps "_v1": it names the DataStore, not the schema. Changing it would orphan every saved profile.
-- Studio play-tests use their own "_studio" store (same convention as GuildService and TradeService). That way new
-- code tested in Studio never writes a newer SchemaVersion into a real profile, which would make the published
-- (older) servers kick that player.
-- Each Place has its own Studio store (the hub keeps the plain name): two Studio windows in Play use the same account,
-- and one shared profile would kick the first window with "opened on another server".
local HUB_PLACE_ID = 133593704297365
local STORE_NAME = if not RunService:IsStudio()
	then "PlayerData_v1"
	elseif game.PlaceId == HUB_PLACE_ID then "PlayerData_v1_studio"
	else "PlayerData_v1_studio_" .. game.PlaceId
local KEY_PREFIX = "player_"
local SCHEMA_VERSION = 10
local FIRST_SCHEMA_VERSION = 1 -- assumed for a saved profile that somehow lacks SchemaVersion
local LOCK_EXPIRY = 30 * 60 -- seconds; a lock older than this belongs to a crashed server and may be taken
local LOAD_ATTEMPTS = 6
local LOAD_RETRY_DELAY = 5 -- seconds between load attempts
local RELEASE_ATTEMPTS = 3
local RELEASE_RETRY_DELAY = 2 -- seconds between release attempts
local MIN_WRITE_INTERVAL = 6 -- seconds between writes of one key (DataStore per-key write limit); SaveNow waits for it
-- Teleport arrivals (slice 6): while the source server is still releasing the lock, poll faster and longer.
local DataTuning: { [string]: any } = (Balance :: any).Data or {}
local TELEPORT_LOCK_POLL = math.max(tonumber(DataTuning.TeleportLockPoll) or 1, 0.5) -- seconds
local TELEPORT_LOCK_WAIT = tonumber(DataTuning.TeleportLockWait) or 45 -- seconds
local IS_STUDIO = RunService:IsStudio()

local KICK_LOAD_FAILED = "Your save data could not be loaded. It may still be open on another server. "
	.. "Please rejoin in a minute."
local KICK_LOCK_LOST = "Your save data was opened on another server. Please rejoin."
local KICK_NEWER_SCHEMA = "This server is running an older version of the game. Please rejoin."

type Data = { [string]: any }

type Profile = {
	Player: Player,
	Key: string,
	Data: Data,
	Offline: boolean, -- in-memory Studio fallback: never written to the DataStore
	ReadOnly: boolean, -- release the lock but never write Data (e.g. a profile from a newer schema)
	PlayClock: number, -- os.clock() of the last PlayTime update
	LastWrite: number, -- os.clock() of the last write attempt (load counts as one)
	Saving: boolean,
	SaveQueued: boolean,
	Lost: boolean, -- another server took the lock; never write again
	Released: boolean,
}

local PlayerDataService = {
	Loaded = Signal.new(), -- (player, data)
}

local store: DataStore? = nil
local storeError: string = "DataStore not initialised"
local profiles: { [Player]: Profile } = {}
local loading: { [Player]: boolean } = {}
local removed: { [Player]: boolean } = {} -- PlayerRemoving already ran while a load was in flight
local waiters: { [Player]: { thread } } = {}
local activeReleases: { [string]: number } = {} -- key -> releases in flight on this server
local loadsInFlight = 0
local closing = false
local warnedOffline = false

-- Profile template and migrations -----------------------------------------

local function newProfile(): Data
	local allocated: { [string]: number } = {}
	for _, stat in Balance.PrimaryStats do
		allocated[stat] = 0
	end
	local mastery: { [string]: any } = {}
	for _, school in Weapons.SchoolOrder do
		mastery[school] = { Level = 1, XP = 0 }
	end
	local professions: { [string]: any } = {}
	for _, profession in Balance.Professions.List do
		professions[profession] = { Level = 1, XP = 0 }
	end
	return {
		SchemaVersion = SCHEMA_VERSION,
		Level = 1,
		XP = 0,
		Gold = Balance.StartingGold,
		Gems = 0,
		UnspentPoints = 0,
		Allocated = allocated,
		Mastery = mastery,
		Loadout = {}, -- Primary, Secondary: item guids
		Armor = {}, -- Helmet, Chest, Boots, Accessory: item guids
		Inventory = { Capacity = Balance.Inventory.Capacity, Stacks = {}, Items = {} },
		Professions = professions, -- schema v2
		-- schema v3 (slice 4): quests, waystones, timed effects, daily login.
		Quests = { Active = {}, Completed = {}, Daily = { Day = 0, Offered = {}, Done = {} } },
		Waystones = { Active = { [Waystones.Default] = true }, Last = Waystones.Default },
		ActiveEffects = { XPBoost = 0 }, -- seconds left
		Login = { LastDay = 0, Streak = 0 },
		-- schema v4 (slice 6): dungeon progress. LastFullDay = UTC day (os.time() // 86400) of the last full chest,
		-- BestTime = fastest clear in seconds (0 = none). Counters (ElementalPity, RuinsBlueprintPity) stay lazy.
		Dungeon = { ancient_ruins = { LastFullDay = 0, Clears = 0, BestTime = 0 } },
		-- schema v5 (slice 8): social. Guild.Id "" = no guild (nil can't sit in the template); JoinedAt / LeftAt are
		-- os.time() (LeftAt drives the rejoin cooldown). TradeLog = newest Balance.Trade.LogKeep receipts (TradeService
		-- trims it). Settings.Social = opt-outs for incoming requests.
		Guild = { Id = "", JoinedAt = 0, LeftAt = 0 },
		TradeLog = {},
		-- schema v6: Settings.Client = the player's client options (C's ClientSettings): Music / Sfx volume 0..1, camera
		-- Shake "Full" | "Reduced" | "Off", HitStop on/off. Saved through SetClientSettings; the client reads them from
		-- the Snapshot.
		Settings = {
			Social = { Trades = true, GuildInvites = true, PartyInvites = true },
			Client = { Music = 0.6, Sfx = 0.8, Shake = "Full", HitStop = true },
			-- schema v9 (Plan 1.0 armour): HideArmor = no armour models on this player, for everyone (stats stay).
			-- Saved through SetAppearance. (v9 also had HideClothing; v10 removed it: no Roblox clothing any more.)
			Appearance = { HideArmor = false },
		},
		-- schema v7 (slice 9): Travel.LastZone = the Places key of the zone the last session ended in ("" = the hub or
		-- none). TravelService writes it and offers "Continue in <zone>" on the next join.
		Travel = { LastZone = "" },
		-- schema v8 (Plan 1.0): Synergy = the active school synergy id (Skills.Synergies; GDD 4.6), "" = none.
		-- MasteryService sets it through SetSynergy and checks the unlock again on every use.
		Synergy = "",
		-- schema v10 (Plan 1.0 hero, A + E): the game's own avatar. Look ids are keys of Data/Looks; Chosen = false
		-- until the Look screen was confirmed once (first Awakening; the Inn mirror always can). Outfits = owned
		-- outfit ids (school outfits come with the first visit to that school's weapon rack).
		Look = { Hair = "hair_01", HairColor = "hc_brown", Face = "face_01", EyeColor = "eye_brown", Skin = "skin_06",
			Outfit = "outfit_traveller", Chosen = false },
		Outfits = { outfit_traveller = true },
		-- Origin (Data/Origins; OriginService). Id "" = not awakened yet. Book[originId] = times drawn; Variant = the
		-- colour variant in use (0 = base); Tokens = unspent Fate Tokens (cap Data/Origins.Draw.MaxTokens); Draws =
		-- all draws ever; Pity = draws since the last Rare+ / Epic+ / Legendary; Pending = up to 3 creation draws not
		-- picked yet (survives a disconnect); Granted[key] = token grants already paid ("level5", "quest:<id>", ...).
		Origin = { Id = "", Variant = 0, Book = {}, Tokens = 0, Draws = 0, Pity = { Rare = 0, Epic = 0, Legendary = 0 },
			Pending = {}, Granted = {} },
		Meta = { CreatedAt = os.time(), LastSave = 0, PlayTime = 0 },
	}
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- Fills keys that are missing in `target` from `template`. Existing values are never replaced.
local function reconcile(target: Data, template: Data)
	for key, value in template do
		local current = target[key]
		if current == nil then
			target[key] = deepCopy(value)
		elseif type(value) == "table" and type(current) == "table" then
			reconcile(current, value)
		end
	end
end

-- MIGRATIONS[n] upgrades a profile from schema n to n + 1. Never change a step once it has shipped; add a new one
-- and raise SCHEMA_VERSION. A step only adds or converts fields; it never deletes player progress.
-- Steps hard-code the shape of their schema version on purpose: later Balance edits must not change old migrations.
local MIGRATIONS: { [number]: (Data) -> () } = {
	-- v1 -> v2 (slice 2): professions.
	[1] = function(data: Data)
		if type(data.Professions) ~= "table" then
			data.Professions = {}
		end
		for _, profession in { "Miner", "Blacksmith", "Hunter" } do
			if type(data.Professions[profession]) ~= "table" then
				data.Professions[profession] = { Level = 1, XP = 0 }
			end
		end
	end,
	-- v2 -> v3 (slice 4): quests, waystones, timed effects, daily login. Only missing fields are added.
	[2] = function(data: Data)
		if type(data.Quests) ~= "table" then
			data.Quests = {}
		end
		local quests = data.Quests
		if type(quests.Active) ~= "table" then
			quests.Active = {}
		end
		if type(quests.Completed) ~= "table" then
			quests.Completed = {}
		end
		if type(quests.Daily) ~= "table" then
			quests.Daily = {}
		end
		if type(quests.Daily.Day) ~= "number" then
			quests.Daily.Day = 0
		end
		if type(quests.Daily.Offered) ~= "table" then
			quests.Daily.Offered = {}
		end
		if type(quests.Daily.Done) ~= "table" then
			quests.Daily.Done = {}
		end

		if type(data.Waystones) ~= "table" then
			data.Waystones = {}
		end
		if type(data.Waystones.Active) ~= "table" then
			data.Waystones.Active = {}
		end
		data.Waystones.Active.ws_town = true
		if type(data.Waystones.Last) ~= "string" then
			data.Waystones.Last = "ws_town"
		end

		if type(data.ActiveEffects) ~= "table" then
			data.ActiveEffects = {}
		end
		if type(data.ActiveEffects.XPBoost) ~= "number" then
			data.ActiveEffects.XPBoost = 0
		end

		if type(data.Login) ~= "table" then
			data.Login = {}
		end
		if type(data.Login.LastDay) ~= "number" then
			data.Login.LastDay = 0
		end
		if type(data.Login.Streak) ~= "number" then
			data.Login.Streak = 0
		end
	end,
	-- v3 -> v4 (slice 6): Ancient Ruins progress. Only missing or wrongly typed fields are set.
	[3] = function(data: Data)
		if type(data.Dungeon) ~= "table" then
			data.Dungeon = {}
		end
		if type(data.Dungeon.ancient_ruins) ~= "table" then
			data.Dungeon.ancient_ruins = {}
		end
		local ruins = data.Dungeon.ancient_ruins
		for _, field in { "LastFullDay", "Clears", "BestTime" } do
			if type(ruins[field]) ~= "number" then
				ruins[field] = 0
			end
		end
	end,
	-- v4 -> v5 (slice 8): guild membership, trade receipts, social settings. Only missing or wrongly typed fields are
	-- set; an existing Settings table keeps its other keys.
	[4] = function(data: Data)
		if type(data.Guild) ~= "table" then
			data.Guild = {}
		end
		local guild = data.Guild
		if type(guild.Id) ~= "string" then
			guild.Id = ""
		end
		for _, field in { "JoinedAt", "LeftAt" } do
			if type(guild[field]) ~= "number" then
				guild[field] = 0
			end
		end

		if type(data.TradeLog) ~= "table" then
			data.TradeLog = {}
		end

		if type(data.Settings) ~= "table" then
			data.Settings = {}
		end
		if type(data.Settings.Social) ~= "table" then
			data.Settings.Social = {}
		end
		local social = data.Settings.Social
		for _, field in { "Trades", "GuildInvites", "PartyInvites" } do
			if type(social[field]) ~= "boolean" then
				social[field] = true
			end
		end
	end,
	-- v5 -> v6: client options. Only missing or wrongly typed fields are set; Settings.Social is left alone.
	[5] = function(data: Data)
		if type(data.Settings) ~= "table" then
			data.Settings = {}
		end
		if type(data.Settings.Client) ~= "table" then
			data.Settings.Client = {}
		end
		local client = data.Settings.Client
		if type(client.Music) ~= "number" then
			client.Music = 0.6
		end
		if type(client.Sfx) ~= "number" then
			client.Sfx = 0.8
		end
		if client.Shake ~= "Full" and client.Shake ~= "Reduced" and client.Shake ~= "Off" then
			client.Shake = "Full"
		end
		if type(client.HitStop) ~= "boolean" then
			client.HitStop = true
		end
	end,
	-- v6 -> v7 (slice 9): travel between Places. A Travel table TravelService created lazily before v7 keeps its
	-- other keys; only a missing or non-string LastZone is reset.
	[6] = function(data: Data)
		if type(data.Travel) ~= "table" then
			data.Travel = {}
		end
		if type(data.Travel.LastZone) ~= "string" then
			data.Travel.LastZone = ""
		end
	end,
	-- v7 -> v8 (Plan 1.0): school synergies. Nobody had one before, so every profile starts with none.
	[7] = function(data: Data)
		if type(data.Synergy) ~= "string" then
			data.Synergy = ""
		end
	end,
	-- v8 -> v9 (Plan 1.0 armour). Armor (in the template since v1, never used) keeps only the four slots with
	-- string guids; CharacterService drops guids that are not owned armour of that slot on load.
	-- Settings.Appearance.HideArmor is added (v9 as shipped also added HideClothing; v10 removes it again).
	[8] = function(data: Data)
		local armor = if type(data.Armor) == "table" then data.Armor else {}
		local clean = {}
		for _, slot in { "Helmet", "Chest", "Boots", "Accessory" } do
			if type(armor[slot]) == "string" then
				clean[slot] = armor[slot]
			end
		end
		data.Armor = clean

		if type(data.Settings) ~= "table" then
			data.Settings = {}
		end
		if type(data.Settings.Appearance) ~= "table" then
			data.Settings.Appearance = {}
		end
		local appearance = data.Settings.Appearance
		if type(appearance.HideArmor) ~= "boolean" then
			appearance.HideArmor = false
		end
	end,

	-- v9 -> v10 (Plan 1.0 hero, A + E): the game's own avatar and origins. HideClothing goes (nobody wears Roblox
	-- clothing now). Look, Outfits and Origin get their shapes where missing; unknown Look ids are reset by
	-- CharacterService on load, origin values are clamped by OriginService (E's repair rules).
	[9] = function(data: Data)
		if type(data.Settings) == "table" and type(data.Settings.Appearance) == "table" then
			data.Settings.Appearance.HideClothing = nil
		end

		local defaults = {
			Hair = "hair_01",
			HairColor = "hc_brown",
			Face = "face_01",
			EyeColor = "eye_brown",
			Skin = "skin_06",
			Outfit = "outfit_traveller",
		}
		if type(data.Look) ~= "table" then
			data.Look = {}
		end
		for field, value in defaults do
			if type(data.Look[field]) ~= "string" then
				data.Look[field] = value
			end
		end
		if type(data.Look.Chosen) ~= "boolean" then
			data.Look.Chosen = false
		end
		if type(data.Outfits) ~= "table" then
			data.Outfits = {}
		end
		data.Outfits.outfit_traveller = true

		if type(data.Origin) ~= "table" then
			data.Origin = {}
		end
		local origin = data.Origin
		if type(origin.Id) ~= "string" then
			origin.Id = ""
		end
		for _, field in { "Variant", "Tokens", "Draws" } do
			if type(origin[field]) ~= "number" then
				origin[field] = 0
			end
		end
		for _, field in { "Book", "Pending", "Granted" } do
			if type(origin[field]) ~= "table" then
				origin[field] = {}
			end
		end
		if type(origin.Pity) ~= "table" then
			origin.Pity = {}
		end
		for _, field in { "Rare", "Epic", "Legendary" } do
			if type(origin.Pity[field]) ~= "number" then
				origin.Pity[field] = 0
			end
		end
	end,
}

local SHAKE_MODES = { Full = true, Reduced = true, Off = true }

-- A volume from the client: a finite number, clamped to 0..1; nil if it is not a number.
local function volume(value: any): number?
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return math.clamp(value, 0, 1)
end

-- Returns false if the profile was written by a newer schema (this server must not touch it).
local function migrate(data: Data): boolean
	local version = data.SchemaVersion
	if type(version) ~= "number" then
		version = FIRST_SCHEMA_VERSION -- every saved profile carries SchemaVersion; this is only a safety net
	end
	if version > SCHEMA_VERSION then
		return false
	end
	while version < SCHEMA_VERSION do
		local step = MIGRATIONS[version]
		if step then
			step(data)
		end
		version += 1
	end
	data.SchemaVersion = version
	return true
end

-- DataStore access ----------------------------------------------------------

local function keyFor(player: Player): string
	return KEY_PREFIX .. tostring(player.UserId)
end

local function isGone(player: Player): boolean
	return removed[player] == true or player.Parent == nil
end

local function accruePlayTime(profile: Profile)
	local now = os.clock()
	local meta = profile.Data.Meta
	if type(meta) == "table" then
		meta.PlayTime = (tonumber(meta.PlayTime) or 0) + (now - profile.PlayClock)
	end
	profile.PlayClock = now
end

-- Takes the session lock and returns the stored profile (or a new one).
-- Status: "Ok", "Locked" (another live server holds it) or "Error".
local function acquire(key: string): (string, Data?, string)
	local dataStore = store
	if not dataStore then
		return "Error", nil, storeError
	end
	local status = "Error"
	local detail = "no result"
	local loaded: Data? = nil
	local ok, err = pcall(function()
		dataStore:UpdateAsync(key, function(old: any): any
			loaded = nil
			if old ~= nil and type(old) ~= "table" then
				status, detail = "Error", "record is not a table"
				return nil
			end
			local record = old or {}
			if record.Data ~= nil and type(record.Data) ~= "table" then
				status, detail = "Error", "record.Data is not a table"
				return nil
			end
			local now = os.time()
			local lock = record.Lock
			if
				type(lock) == "table"
				and lock.JobId ~= game.JobId
				and type(lock.Time) == "number"
				and now - lock.Time < LOCK_EXPIRY
			then
				status, detail = "Locked", "session locked by server " .. tostring(lock.JobId)
				return nil -- cancel: leave the other server's record untouched
			end
			record.Data = record.Data or newProfile()
			record.Lock = { JobId = game.JobId, Time = now }
			status, detail = "Ok", ""
			loaded = record.Data
			return record
		end)
	end)
	if not ok then
		return "Error", nil, tostring(err)
	end
	return status, loaded, detail
end

-- Writes the profile and refreshes (or releases) the lock. Returns "Ok", "Lost" or "Error".
local function write(profile: Profile, release: boolean): string
	local data = profile.Data
	if not profile.ReadOnly then
		accruePlayTime(profile)
	end
	local dataStore = store
	if profile.Offline or not dataStore then
		return "Ok"
	end
	if not profile.ReadOnly and type(data.Meta) == "table" then
		data.Meta.LastSave = os.time()
	end
	local result = "Error"
	local ok, err = pcall(function()
		dataStore:UpdateAsync(profile.Key, function(old: any): any
			local lock = if type(old) == "table" then old.Lock else nil
			if type(lock) ~= "table" or lock.JobId ~= game.JobId then
				result = "Lost"
				return nil -- never overwrite a record this server does not hold
			end
			result = "Ok"
			if not profile.ReadOnly then
				old.Data = data
			end
			old.Lock = if release then nil else { JobId = game.JobId, Time = os.time() }
			return old
		end)
	end)
	if not ok then
		warn(("[PlayerData] write failed for %s: %s"):format(profile.Key, tostring(err)))
		return "Error"
	end
	return result
end

-- Profile lifecycle -----------------------------------------------------------

local function resolveWaiters(player: Player, data: Data?)
	local list = waiters[player]
	if not list then
		return
	end
	waiters[player] = nil
	for _, thread in list do
		task.spawn(thread, data)
	end
end

local function onLockLost(profile: Profile)
	if profile.Lost then
		return
	end
	profile.Lost = true
	local player = profile.Player
	if profiles[player] == profile then
		profiles[player] = nil
	end
	warn(("[PlayerData] lost the session lock for %s; the profile will not be saved again"):format(profile.Key))
	if player.Parent then
		player:Kick(KICK_LOCK_LOST)
	end
end

-- Saves without releasing. Overlapping requests are merged into one extra save, and writes of one key are spaced
-- MIN_WRITE_INTERVAL apart (SaveNow after every shop or forge transaction must not hit the DataStore write limit).
local function save(profile: Profile)
	if profile.Released or profile.Lost then
		return
	end
	if profile.Saving then
		profile.SaveQueued = true
		return
	end
	profile.Saving = true
	repeat
		-- Wait out the write interval; a release (leave / shutdown) cancels the wait and does the final write itself.
		while os.clock() < profile.LastWrite + MIN_WRITE_INTERVAL and not profile.Released and not profile.Lost do
			task.wait()
		end
		if profile.Released or profile.Lost then
			break
		end
		profile.SaveQueued = false
		profile.LastWrite = os.clock()
		if write(profile, false) == "Lost" then
			onLockLost(profile)
		end
	until not profile.SaveQueued or profile.Released or profile.Lost
	profile.Saving = false
end

-- Final save + lock release. Yields until done (or out of attempts).
local function release(profile: Profile)
	if profile.Released then
		return
	end
	profile.Released = true
	local key = profile.Key
	activeReleases[key] = (activeReleases[key] or 0) + 1
	-- Let an in-flight autosave finish so the release is the last write.
	while profile.Saving do
		task.wait()
	end
	if not profile.Lost then
		for attempt = 1, RELEASE_ATTEMPTS do
			local result = write(profile, true)
			if result == "Lost" then
				warn(("[PlayerData] %s was locked by another server at release; not saved"):format(key))
				break
			elseif result == "Ok" then
				break
			end
			if attempt < RELEASE_ATTEMPTS then
				task.wait(RELEASE_RETRY_DELAY)
			end
		end
	end
	local count = (activeReleases[key] or 1) - 1
	activeReleases[key] = if count > 0 then count else nil
end

-- True when the player arrived by teleport (from Greenhaven or the dungeon place): the source server may still be
-- releasing the profile lock, so a "Locked" load is polled for instead of counted as a failure.
local function isTeleportArrival(player: Player): boolean
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	return ok and type(joinData) == "table" and joinData.SourcePlaceId ~= nil
end

local function loadPlayer(player: Player)
	if loading[player] or profiles[player] or closing or isGone(player) then
		return
	end
	loading[player] = true
	loadsInFlight += 1
	local key = keyFor(player)

	local function finishLoading()
		loading[player] = nil
		removed[player] = nil
		loadsInFlight -= 1
	end

	-- A previous session of the same player on this server may still be releasing its lock.
	while activeReleases[key] and not isGone(player) do
		task.wait()
	end

	local data: Data? = nil
	local offline = false
	-- Teleport arrivals poll a held lock every TELEPORT_LOCK_POLL s for up to TELEPORT_LOCK_WAIT s; those polls do
	-- not count as load attempts. Errors (and every miss of a normal join) use LOAD_ATTEMPTS x LOAD_RETRY_DELAY.
	local teleported = isTeleportArrival(player)
	local lockDeadline = os.clock() + TELEPORT_LOCK_WAIT
	local warnedLock = false
	local attempt = 0
	while attempt < LOAD_ATTEMPTS do
		if isGone(player) or closing then
			break
		end
		local status, loaded, detail = acquire(key)
		if status == "Ok" and loaded then
			data = loaded
			break
		end
		if status == "Locked" and teleported then
			if os.clock() + TELEPORT_LOCK_POLL > lockDeadline then
				warn(("[PlayerData] %s still locked %s s after a teleport: %s"):format(key, tostring(TELEPORT_LOCK_WAIT), detail))
				break
			end
			if not warnedLock then
				warnedLock = true
				print(("[PlayerData] %s arrived by teleport; waiting for the previous server to release it"):format(key))
			end
			task.wait(TELEPORT_LOCK_POLL)
			continue
		end
		attempt += 1
		if status == "Error" and IS_STUDIO then
			if not warnedOffline then
				warnedOffline = true
				warn(
					"[PlayerData] DataStore unavailable in Studio ("
						.. detail
						.. "). Using an in-memory profile: progress will NOT be saved. "
						.. "Enable Game Settings > Security > Enable Studio Access to API Services to test saving."
				)
			end
			data = newProfile()
			offline = true
			break
		end
		warn(("[PlayerData] load %d/%d for %s failed: %s"):format(attempt, LOAD_ATTEMPTS, key, detail))
		if attempt < LOAD_ATTEMPTS then
			task.wait(LOAD_RETRY_DELAY)
		end
	end

	if not data then
		local gone = isGone(player)
		finishLoading()
		resolveWaiters(player, nil)
		if not gone and not closing then
			player:Kick(KICK_LOAD_FAILED)
		end
		return
	end

	local profile: Profile = {
		Player = player,
		Key = key,
		Data = data,
		Offline = offline,
		ReadOnly = false,
		PlayClock = os.clock(),
		LastWrite = os.clock(),
		Saving = false,
		SaveQueued = false,
		Lost = false,
		Released = false,
	}

	-- The player left (or the server began closing) while the lock was being taken: give the lock back.
	if isGone(player) or closing then
		profile.ReadOnly = true
		finishLoading()
		resolveWaiters(player, nil)
		release(profile)
		return
	end

	if not migrate(data) then
		warn(("[PlayerData] %s has SchemaVersion %s, newer than %d; releasing without saving"):format(
			key,
			tostring(data.SchemaVersion),
			SCHEMA_VERSION
		))
		profile.ReadOnly = true
		finishLoading()
		resolveWaiters(player, nil)
		player:Kick(KICK_NEWER_SCHEMA)
		release(profile)
		return
	end
	reconcile(data, newProfile())

	profiles[player] = profile
	finishLoading()
	-- Snapshot first, so any Delta sent by Loaded handlers arrives after it.
	Net.fire("Snapshot", player, data)
	PlayerDataService.Loaded:Fire(player, data)
	resolveWaiters(player, data)
end

local function onPlayerRemoving(player: Player)
	if loading[player] then
		removed[player] = true -- the load routine sees this and releases the lock itself
	end
	resolveWaiters(player, nil)
	local profile = profiles[player]
	if profile then
		profiles[player] = nil
		release(profile)
	end
end

-- Public API ------------------------------------------------------------------

function PlayerDataService:Get(player: Player): Data?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- Yields until the profile is loaded. Returns nil if the player leaves or the load fails.
function PlayerDataService:WaitFor(player: Player): Data?
	local profile = profiles[player]
	if profile then
		return profile.Data
	end
	if isGone(player) then
		return nil
	end
	local list = waiters[player]
	if not list then
		list = {}
		waiters[player] = list
	end
	table.insert(list, coroutine.running())
	return coroutine.yield()
end

function PlayerDataService:GetLoadedPlayers(): { Player }
	local list = {}
	for player in profiles do
		if player.Parent then
			table.insert(list, player)
		end
	end
	return list
end

-- Sends Delta(key, data[key]) to the owning client.
function PlayerDataService:Replicate(player: Player, key: string)
	local profile = profiles[player]
	if profile and player.Parent then
		Net.fire("Delta", player, key, profile.Data[key])
	end
end

-- Starts a save in the background; never yields the caller.
function PlayerDataService:SaveNow(player: Player)
	local profile = profiles[player]
	if profile then
		task.spawn(save, profile)
	end
end

-- Saves now and yields until the write finishes (slice 6: before a teleport). Waits for an in-flight save and for
-- MIN_WRITE_INTERVAL since the last write (up to 6 s), then writes the profile and refreshes the lock.
-- Returns true only if this write succeeded (always true for a Studio in-memory profile). False when the player has
-- no loaded profile, the write failed, the lock was lost, or the profile was released (left / shutdown) meanwhile.
-- The caller applies its own timeout (TravelService: Balance.Dungeon.SaveTimeout); a late result is still safe.
function PlayerDataService:SaveAsync(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	-- One writer at a time: wait for an autosave / SaveNow already writing, so this write carries the latest data.
	while profile.Saving and not profile.Released and not profile.Lost do
		task.wait()
	end
	if profile.Released or profile.Lost then
		return false
	end
	profile.Saving = true -- set with no yield since the check above, so no other save can start in between
	while os.clock() < profile.LastWrite + MIN_WRITE_INTERVAL and not profile.Released and not profile.Lost do
		task.wait()
	end
	local result = "Released"
	if not profile.Released and not profile.Lost then
		profile.SaveQueued = false -- this write includes everything a queued SaveNow asked for
		profile.LastWrite = os.clock()
		result = write(profile, false)
		if result == "Lost" then
			onLockLost(profile)
		end
	end
	profile.Saving = false
	-- A SaveNow that arrived during the write is still owed a save.
	if profile.SaveQueued and not profile.Released and not profile.Lost then
		profile.SaveQueued = false
		task.spawn(save, profile)
	end
	return result == "Ok"
end

-- The profile's Counters table (lazy pity counters such as ElementalPity and RuinsBlueprintPity), created if missing.
-- A counter that was never set reads nil: treat it as 0. Nil when the profile is not loaded.
function PlayerDataService:GetCounters(player: Player): { [string]: any }?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local data = profile.Data
	if type(data.Counters) ~= "table" then
		data.Counters = {}
	end
	return data.Counters
end

-- The profile's record for world boss `bossId` (slice 7), created on first use:
-- WorldBosses[bossId] = { LastFullDay (UTC day, os.time() // 86400, of the last full loot), Kills, BestTime (seconds,
-- 0 = none) }. Lazy, like Counters: not in the profile template, so no schema bump; reconcile only fills template keys
-- and never removes it. Missing or wrongly typed fields are reset to 0. Nil when the profile is not loaded.
function PlayerDataService:GetWorldBoss(player: Player, bossId: string): { [string]: any }?
	local profile = profiles[player]
	if not profile or type(bossId) ~= "string" or bossId == "" then
		return nil
	end
	local data = profile.Data
	if type(data.WorldBosses) ~= "table" then
		data.WorldBosses = {}
	end
	local record = data.WorldBosses[bossId]
	if type(record) ~= "table" then
		record = {}
		data.WorldBosses[bossId] = record
	end
	for _, field in { "LastFullDay", "Kills", "BestTime" } do
		if type(record[field]) ~= "number" then
			record[field] = 0
		end
	end
	return record
end

-- Service lifecycle -------------------------------------------------------------

function PlayerDataService:Init(_registry)
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		storeError = tostring(result)
		warn("[PlayerData] GetDataStore failed: " .. storeError)
	end
end

function PlayerDataService:Start()
	Players.PlayerAdded:Connect(loadPlayer)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- Client options (C's ClientSettings). Net/Definitions validates first; the values are checked again here so a
	-- loose definition can never store junk. No Replicate (the client already shows them) and no SaveNow (autosave
	-- or release writes them). Registered only once the coordinator has added the remote.
	if NetDefinitions.SetClientSettings then
		Net.on("SetClientSettings", function(player: Player, music: any, sfx: any, shake: any, hitStop: any)
			local data = PlayerDataService:Get(player)
			local musicValue, sfxValue = volume(music), volume(sfx)
			if not data or not musicValue or not sfxValue then
				return
			end
			if type(shake) ~= "string" or not SHAKE_MODES[shake] or type(hitStop) ~= "boolean" then
				return
			end
			if type(data.Settings) ~= "table" then
				data.Settings = {}
			end
			if type(data.Settings.Client) ~= "table" then
				data.Settings.Client = {}
			end
			local client = data.Settings.Client
			client.Music = musicValue
			client.Sfx = sfxValue
			client.Shake = shake
			client.HitStop = hitStop
		end)
	else
		warn("[PlayerData] Net remote SetClientSettings is not defined yet; client settings are not saved")
	end

	Net.on("RequestSnapshot", function(player: Player)
		local profile = profiles[player]
		if profile then
			Net.fire("Snapshot", player, profile.Data)
		end
		-- Not loaded yet: the Snapshot is sent automatically when loading finishes.
	end)

	-- Players who joined before Start ran. Deferred so every other service has connected to Loaded first.
	for _, player in Players:GetPlayers() do
		task.defer(loadPlayer, player)
	end

	-- Autosave: writes data and refreshes the lock time.
	task.spawn(function()
		while true do
			task.wait(Balance.AutosaveInterval)
			local list = {}
			for _, profile in profiles do
				table.insert(list, profile)
			end
			for _, profile in list do
				task.spawn(save, profile)
			end
		end
	end)

	game:BindToClose(function()
		closing = true
		local list = {}
		for player, profile in profiles do
			table.insert(list, profile)
			profiles[player] = nil
		end
		for _, profile in list do
			task.spawn(release, profile)
		end
		-- Also wait for releases started by PlayerRemoving and loads that are still taking a lock.
		while loadsInFlight > 0 or next(activeReleases) ~= nil do
			task.wait()
		end
	end)
end

return PlayerDataService
