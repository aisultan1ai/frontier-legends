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
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

-- Storage settings. TODO(coordinator): move the tunables below into Balance (e.g. Balance.Data).
-- STORE_NAME keeps "_v1": it names the DataStore, not the schema. Changing it would orphan every saved profile.
local STORE_NAME = "PlayerData_v1"
local KEY_PREFIX = "player_"
local SCHEMA_VERSION = 3
local FIRST_SCHEMA_VERSION = 1 -- assumed for a saved profile that somehow lacks SchemaVersion
local LOCK_EXPIRY = 30 * 60 -- seconds; a lock older than this belongs to a crashed server and may be taken
local LOAD_ATTEMPTS = 6
local LOAD_RETRY_DELAY = 5 -- seconds between load attempts
local RELEASE_ATTEMPTS = 3
local RELEASE_RETRY_DELAY = 2 -- seconds between release attempts
local MIN_WRITE_INTERVAL = 6 -- seconds between writes of one key (DataStore per-key write limit); SaveNow waits for it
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
}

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
	for attempt = 1, LOAD_ATTEMPTS do
		if isGone(player) or closing then
			break
		end
		local status, loaded, detail = acquire(key)
		if status == "Ok" and loaded then
			data = loaded
			break
		end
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
