--!strict
-- Guilds on Greenhaven and zone servers (CONTRACTS "Slice 8"; design: J-social.md §2; zones: I-zones-spec.md §1, §6).
-- Founding (the Guild Registry desk) is hub only; everything else works in zones too. Dungeons don't run this service,
-- so a player there looks offline. v1: found (Guild Registry desk, level
-- and Gold), invite (same server, or another server by exact username), accept / decline, leave, kick, ranks
-- (Leader / Officer / Member), transfer, disband (alone only), MOTD, event log, roster with presence, "Join their
-- server", per-server guild chat channel (SocialChatService) and a cross-server system feed.
--
-- Data (store names get "_studio" in Studio):
--   DataStore Guilds_v1      "guild_<id>"  -> GuildRecord (the truth; every change is one UpdateAsync transform that
--                                              re-checks the rule against the fresh record)
--   DataStore GuildNames_v1  "name_<key>" / "tag_<TAG>" -> guild id (claims)
--   MemoryStore SortedMap GuildOnline_<id>  userId -> Presence (members online, PresenceTTL)
--   MemoryStore SortedMap Presence          userId -> Presence (everyone; invites by username)
--     Presence = { J = JobId, P = Places key ("Greenhaven", "IronHills", ...), M = mode ("Hub" | "Zone"), L = level,
--                  S = school, N = display name, G = guild id or "", I = accepts guild invites }
--   MessagingService G_<id> (Changed / Feed), S_<JobId> (Invite / Kicked / Refresh)
--   Profile v5: Guild = { Id = "" | id, JoinedAt, LeftAt } (a pointer; checked against the record on load)
-- Open invites live in the record (Invites = { [userId] = { At, Until, FromId, FromName } }), so accepting re-checks
-- the invite and the room in the same write.
-- In Studio the DataStores fall back to memory when API access is off, and MemoryStore / MessagingService are always
-- in memory (one Studio server is all a local test has).
--
-- Remotes in: GuildCreate(name, tag, c1, c2), GuildInvite(userId), GuildInviteName(username), GuildRespond(id, ok),
--   GuildLeave(), GuildKick(userId), GuildSetRank(userId, rank), GuildTransfer(userId), GuildDisband(),
--   GuildSetMotd(text), GuildRoster(), GuildJoinServer(userId).
-- Remotes out: GuildState(GuildView?), GuildInvited(payload), GuildRosterList(rows), GuildFeed({ Text, At }),
--   Notify("Guild", { Event, Text }), Notify("Message", { Text }).
-- Player attributes: GuildId, GuildTag, GuildC1, GuildC2, GuildRank (nil when not in a guild).
-- API: :PublicInfo(player) -> { Id, Name, Tag, Rank }?, :GetGuildId(player) -> string?

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local CONFIG = Balance.Guild
local IS_STUDIO = RunService:IsStudio()
local Places = require(Data:WaitForChild("Places"))

-- This server's Places key and mode. Works before and after the zones patch (Places.CurrentKey is Slice 9).
local PLACE_MODE: string = Places.Current()
local PLACE_KEY: string = (function()
	local places = Places :: any
	if type(places.CurrentKey) == "function" then
		local ok, current = pcall(places.CurrentKey)
		if ok and type(current) == "string" then
			return current
		end
	end
	return if PLACE_MODE == "Dungeon" then "AncientRuins" else "Greenhaven"
end)()
local IS_HUB = PLACE_MODE == "Hub"
local SUFFIX = if IS_STUDIO then "_studio" else ""
local RECORD_STORE = "Guilds_v1" .. SUFFIX
local NAMES_STORE = "GuildNames_v1" .. SUFFIX
local PRESENCE_MAP = "Presence" .. SUFFIX
local ONLINE_MAP_PREFIX = "GuildOnline_"
local REGISTRAR_TAG = "GuildRegistrar"
local PROMPT_NAME = "GuildRegistrarPrompt"
local REGISTRAR_REACH = 6 -- prompt reach in studs; the server check (nearRegistrar) is looser, for lag
local REGISTRAR_SLACK = 6 -- studs past the prompt distance a create request may come from
local RETRIES = 3
local RANKS = { Leader = 3, Officer = 2, Member = 1 }
local ONLINE_RANGE = 50

-- Checked on the normalised name: exact for short words, "contains" for long ones.
local RESERVED_EXACT = { "admin", "mod", "dev", "gm", "staff", "owner", "system", "official" }
local RESERVED_CONTAINS = { "roblox", "moderator", "administrator", "developer", "frontier", "greenhaven" }
local RESERVED_TAGS = { "ADM", "ADMN", "MOD", "MODS", "DEV", "DEVS", "GM", "STAF", "RBLX", "SYS" }

local GuildService = {
	Changed = Signal.new(), -- (guildId) after this server applied a new record
}

local PlayerData: any = nil
local Economy: any = nil
local Registry: { [string]: any } = {}

-- Storage backends ---------------------------------------------------------------------------------------------

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

-- In-memory stand-ins with the same method shapes as the Roblox objects this file uses.
local function memoryDataStore(): any
	local store = { Data = {} :: { [string]: any } }
	function store.GetAsync(self, key: string): any
		return deepCopy(self.Data[key])
	end
	function store.UpdateAsync(self, key: string, transform: (any) -> any): any
		local result = transform(deepCopy(self.Data[key]))
		if result == nil then
			return nil
		end
		self.Data[key] = deepCopy(result)
		return deepCopy(result)
	end
	function store.RemoveAsync(self, key: string): any
		local old = self.Data[key]
		self.Data[key] = nil
		return old
	end
	return store
end

local function memorySortedMap(): any
	local map = { Data = {} :: { [string]: { Value: any, Until: number } } }
	function map.SetAsync(self, key: string, value: any, expiration: number): boolean
		self.Data[key] = { Value = deepCopy(value), Until = os.clock() + expiration }
		return true
	end
	function map.GetAsync(self, key: string): any
		local entry = self.Data[key]
		if entry and entry.Until > os.clock() then
			return deepCopy(entry.Value)
		end
		return nil
	end
	function map.RemoveAsync(self, key: string)
		self.Data[key] = nil
	end
	function map.GetRangeAsync(self, _direction: any, count: number): { { key: string, value: any } }
		local list = {}
		local keys = {}
		for key in self.Data do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			local entry = self.Data[key]
			if entry.Until > os.clock() then
				table.insert(list, { key = key, value = deepCopy(entry.Value) })
				if #list >= count then
					break
				end
			end
		end
		return list
	end
	return map
end

local localTopics: { [string]: { (any) -> () } } = {}
local memoryMessaging = {}
function memoryMessaging.PublishAsync(_self, topic: string, data: any)
	for _, callback in table.clone(localTopics[topic] or {}) do
		task.spawn(callback, { Data = deepCopy(data), Sent = os.time() })
	end
end
function memoryMessaging.SubscribeAsync(_self, topic: string, callback: (any) -> ()): any
	local list = localTopics[topic]
	if not list then
		list = {}
		localTopics[topic] = list
	end
	table.insert(list, callback)
	return {
		Disconnect = function()
			local index = table.find(list, callback)
			if index then
				table.remove(list, index)
			end
		end,
	}
end

local stores: { Records: any, Names: any }? = nil
local storesResolving = false
local presenceMap: any = nil
local onlineMaps: { [string]: any } = {}
local messaging: any = if IS_STUDIO then memoryMessaging else MessagingService

-- The two DataStores (yields once to probe Studio API access).
local function getStores(): { Records: any, Names: any }
	while storesResolving do
		task.wait()
	end
	if stores then
		return stores
	end
	storesResolving = true
	local records, names = nil, nil
	local ok = pcall(function()
		records = DataStoreService:GetDataStore(RECORD_STORE)
		names = DataStoreService:GetDataStore(NAMES_STORE)
		if IS_STUDIO then
			names:GetAsync("probe") -- throws without Studio API access
		end
	end)
	if ok and records and names then
		stores = { Records = records, Names = names }
	else
		warn("[Guild] DataStores unavailable" .. (if IS_STUDIO then ": using memory for this Studio session" else ""))
		stores = { Records = memoryDataStore(), Names = memoryDataStore() }
	end
	storesResolving = false
	return stores :: { Records: any, Names: any }
end

local function getPresenceMap(): any
	if not presenceMap then
		presenceMap = if IS_STUDIO
			then memorySortedMap()
			else MemoryStoreService:GetSortedMap(PRESENCE_MAP)
	end
	return presenceMap
end

local function getOnlineMap(guildId: string): any
	local map = onlineMaps[guildId]
	if not map then
		map = if IS_STUDIO
			then memorySortedMap()
			else MemoryStoreService:GetSortedMap(ONLINE_MAP_PREFIX .. guildId .. SUFFIX)
		onlineMaps[guildId] = map
	end
	return map
end

-- pcall with RETRIES attempts and a growing pause. Returns (ok, results...).
local function retry(label: string, fn: (...any) -> ...any, ...: any): (boolean, ...any)
	local lastErr = nil
	for attempt = 1, RETRIES do
		local result = table.pack(pcall(fn, ...))
		if result[1] then
			return table.unpack(result, 1, result.n)
		end
		lastErr = result[2]
		if attempt < RETRIES then
			task.wait(attempt)
		end
	end
	warn(("[Guild] %s failed: %s"):format(label, tostring(lastErr)))
	return false
end

-- State ------------------------------------------------------------------------------------------------------------

type Member = { Rank: string, Name: string, JoinedAt: number, Seen: number? }
type Record = { [string]: any }

local cache: { [string]: { Record: Record, At: number } } = {}
local memberOf: { [Player]: string } = {} -- online members here -> guild id
local working: { [Player]: boolean } = {} -- one guild action per player at a time
local locks: { [string]: boolean } = {} -- one write per guild at a time on this server
local subscriptions: { [string]: any } = {}
local rosterCache: { [string]: { At: number, Rows: { any } } } = {}
local rng = Random.new()

-- Helpers ----------------------------------------------------------------------------------------------------------

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function notify(player: Player, event: string, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Guild", { Event = event, Text = text })
	end
end

local function key(userId: number): string
	return tostring(userId)
end

local function newId(): string
	return ("gld_%04x%04x"):format(rng:NextInteger(0, 0xFFFF), rng:NextInteger(0, 0xFFFF))
end

local function profileGuild(data: { [string]: any }): { [string]: any }
	if type(data.Guild) ~= "table" then
		data.Guild = { Id = "", JoinedAt = 0, LeftAt = 0 }
	end
	local guild = data.Guild
	if type(guild.Id) ~= "string" then
		guild.Id = ""
	end
	return guild
end

local function socialSetting(data: { [string]: any }, name: string): boolean
	local settings = data.Settings
	local social = type(settings) == "table" and settings.Social or nil
	if type(social) ~= "table" or type(social[name]) ~= "boolean" then
		return true
	end
	return social[name]
end

local function cooldownLeft(data: { [string]: any }): number
	local guild = profileGuild(data)
	local leftAt = tonumber(guild.LeftAt) or 0
	return math.max(0, leftAt + CONFIG.RejoinCooldown - os.time())
end

local function formatDuration(seconds: number): string
	if seconds >= 3600 then
		return ("%d h"):format(math.ceil(seconds / 3600))
	end
	return ("%d min"):format(math.max(1, math.ceil(seconds / 60)))
end

local function memberCount(record: Record): number
	local n = 0
	for _ in record.Members or {} do
		n += 1
	end
	return n
end

local function rankCount(record: Record, rank: string): number
	local n = 0
	for _, member in record.Members or {} do
		if member.Rank == rank then
			n += 1
		end
	end
	return n
end

local function openInvites(record: Record): number
	local n = 0
	local now = os.time()
	for _, invite in record.Invites or {} do
		if type(invite) == "table" and (tonumber(invite.Until) or 0) > now then
			n += 1
		end
	end
	return n
end

local function pruneInvites(record: Record)
	local now = os.time()
	local invites = record.Invites
	if type(invites) ~= "table" then
		record.Invites = {}
		return
	end
	for userKey, invite in invites do
		if type(invite) ~= "table" or (tonumber(invite.Until) or 0) <= now then
			invites[userKey] = nil
		end
	end
end

local function addLog(record: Record, kind: string, actor: string?, target: string?, extra: string?)
	if type(record.Log) ~= "table" then
		record.Log = {}
	end
	table.insert(record.Log, 1, { At = os.time(), Kind = kind, Actor = actor, Target = target, Extra = extra })
	while #record.Log > CONFIG.LogKeep do
		table.remove(record.Log)
	end
end

local function rankOf(record: Record?, userId: number): string?
	local members = record and record.Members
	local member = members and members[key(userId)]
	return if type(member) == "table" then member.Rank else nil
end

local function primarySchool(data: { [string]: any }): string?
	local loadout = data.Loadout
	local inventory = data.Inventory
	local guid = type(loadout) == "table" and loadout.Primary or nil
	local item = if type(guid) == "string" and type(inventory) == "table" and type(inventory.Items) == "table"
		then inventory.Items[guid]
		else nil
	local def = if type(item) == "table" then (Weapons.Items :: any)[item.Id] else nil
	return if def then def.School else nil
end

-- The Places key of a presence entry. Entries written before Slice 9 have no P: those were hub servers.
local function presenceKey(presence: { [string]: any }): string
	if type(presence.P) == "string" and presence.P ~= "" then
		return presence.P
	end
	return "Greenhaven"
end

local function presenceValue(player: Player): { [string]: any }?
	local data = PlayerData:Get(player)
	if not data then
		return nil
	end
	local guild = profileGuild(data)
	return {
		J = game.JobId,
		P = PLACE_KEY,
		M = PLACE_MODE,
		L = tonumber(data.Level) or 1,
		S = primarySchool(data),
		N = player.DisplayName,
		G = guild.Id,
		I = socialSetting(data, "GuildInvites"),
	}
end

-- Records ----------------------------------------------------------------------------------------------------------

local function cacheRecord(record: Record)
	cache[record.Id] = { Record = record, At = os.clock() }
	rosterCache[record.Id] = nil
end

-- The record, from the cache when it is younger than `maxAge` seconds (nil = RecordRefresh). The second value says
-- whether the answer is known: false when the store failed and nothing is cached. Never treat (nil, false) as "the
-- guild is gone": that would drop members during a DataStore outage.
local function fetchRecord(guildId: string, maxAge: number?): (Record?, boolean)
	local cached = cache[guildId]
	if cached and os.clock() - cached.At < (maxAge or CONFIG.RecordRefresh) then
		return cached.Record, true
	end
	local ok, record = retry("GetAsync " .. guildId, function()
		return getStores().Records:GetAsync("guild_" .. guildId)
	end)
	if not ok then
		if cached then
			return cached.Record, true
		end
		return nil, false
	end
	if type(record) == "table" then
		cacheRecord(record)
		return record, true
	end
	cache[guildId] = nil
	return nil, true
end

-- Re-reads the record and applies it to the members here, unless the read failed.
local applyRecord: (Record?, string) -> () -- defined below (needs removeLocal)
local function refreshGuild(guildId: string)
	local record, known = fetchRecord(guildId, 0)
	if known then
		applyRecord(record, guildId)
	end
end

-- One write: `transform(record) -> (record?, failText?)` runs inside UpdateAsync on the fresh record (no yields).
-- Returns (record, nil) after a write, or (nil, text) when the rule refused it or the store failed.
local function writeRecord(guildId: string, transform: (Record) -> (Record?, string?)): (Record?, string?)
	while locks[guildId] do
		task.wait()
	end
	locks[guildId] = true
	local failText: string? = nil
	local ok, result = retry("UpdateAsync " .. guildId, function()
		failText = nil
		return getStores().Records:UpdateAsync("guild_" .. guildId, function(old)
			if type(old) ~= "table" or old.Disbanded then
				failText = "That guild no longer exists."
				return nil
			end
			pruneInvites(old)
			local new, err = transform(old)
			if not new then
				failText = err -- nil: nothing to change
				return nil
			end
			new.Rev = (tonumber(new.Rev) or 0) + 1
			return new
		end)
	end)
	locks[guildId] = nil
	if not ok then
		return nil, "The guild registry is busy. Try again in a moment."
	end
	if type(result) ~= "table" then
		return nil, failText
	end
	cacheRecord(result)
	return result, nil
end

-- Views, attributes, channels ----------------------------------------------------------------------------------------

local function view(record: Record, player: Player): { [string]: any }
	local colors = record.Colors or { 1, 2 }
	local log = {}
	for index, entry in record.Log or {} do
		if index > CONFIG.LogKeep then
			break
		end
		table.insert(log, entry)
	end
	local invites = {}
	local now = os.time()
	for userKey, invite in record.Invites or {} do
		if type(invite) == "table" and (tonumber(invite.Until) or 0) > now then
			table.insert(invites, {
				UserId = tonumber(userKey),
				Name = invite.Name,
				FromName = invite.FromName,
				Until = invite.Until,
			})
		end
	end
	table.sort(invites, function(a, b)
		return (a.Until or 0) < (b.Until or 0)
	end)
	local leader = record.Members and record.Members[key(tonumber(record.LeaderId) or 0)]
	local leaderName = if type(leader) == "table" then leader.Name else nil
	return {
		Id = record.Id,
		Name = record.Name,
		Tag = record.Tag,
		Colors = { colors[1], colors[2] },
		Rank = rankOf(record, player.UserId) or "Member",
		Motd = record.Motd or "",
		MemberCount = memberCount(record),
		MaxMembers = CONFIG.MaxMembers,
		LeaderId = record.LeaderId,
		LeaderName = leaderName,
		CreatedAt = record.CreatedAt,
		OpenInvites = openInvites(record),
		Invites = invites, -- { { UserId, Name, FromName, Until } }, soonest to expire first
		Log = log,
	}
end

local function setAttributes(player: Player, record: Record?)
	if record then
		local colors = record.Colors or { 1, 2 }
		player:SetAttribute("GuildId", record.Id)
		player:SetAttribute("GuildTag", record.Tag)
		player:SetAttribute("GuildC1", colors[1])
		player:SetAttribute("GuildC2", colors[2])
		player:SetAttribute("GuildRank", rankOf(record, player.UserId))
	else
		for _, name in { "GuildId", "GuildTag", "GuildC1", "GuildC2", "GuildRank" } do
			player:SetAttribute(name, nil)
		end
	end
end

local function syncChannels()
	local chat = Registry.SocialChatService
	if chat and type(chat.SyncGuilds) == "function" then
		task.spawn(function()
			pcall(chat.SyncGuilds, chat)
		end)
	end
end

local function sendState(player: Player, record: Record?)
	if player.Parent ~= nil then
		Net.fire("GuildState", player, if record then view(record, player) else nil)
	end
end

local function membersHere(guildId: string): { Player }
	local list = {}
	for player, id in memberOf do
		if id == guildId and player.Parent ~= nil then
			table.insert(list, player)
		end
	end
	return list
end

-- Messaging ----------------------------------------------------------------------------------------------------------

local function publish(topic: string, data: { [string]: any })
	task.spawn(function()
		local ok = retry("Publish " .. topic, function()
			messaging:PublishAsync(topic, data)
		end)
		if not ok then
			warn("[Guild] publish to " .. topic .. " lost; the record refresh will catch up")
		end
	end)
end

local function feed(guildId: string, text: string)
	publish("G_" .. guildId, { Kind = "Feed", Text = text })
end

local function onGuildMessage(guildId: string, packet: any)
	local data = type(packet) == "table" and packet.Data or nil
	if type(data) ~= "table" then
		return
	end
	if data.Kind == "Changed" then
		local cached = cache[guildId]
		if not cached or (tonumber(cached.Record.Rev) or 0) < (tonumber(data.Rev) or 0) then
			refreshGuild(guildId)
		end
	elseif data.Kind == "Feed" and type(data.Text) == "string" then
		for _, player in membersHere(guildId) do
			Net.fire("GuildFeed", player, { Text = data.Text, At = os.time() })
		end
	end
end

local function subscribe(guildId: string)
	if subscriptions[guildId] then
		return
	end
	subscriptions[guildId] = true -- placeholder while SubscribeAsync yields
	task.spawn(function()
		local ok, connection = retry("Subscribe G_" .. guildId, function()
			return messaging:SubscribeAsync("G_" .. guildId, function(packet)
				onGuildMessage(guildId, packet)
			end)
		end)
		if not ok then
			subscriptions[guildId] = nil
			return
		end
		if #membersHere(guildId) == 0 then
			pcall(function()
				connection:Disconnect()
			end)
			subscriptions[guildId] = nil
		else
			subscriptions[guildId] = connection
		end
	end)
end

local function unsubscribeIfEmpty(guildId: string)
	if #membersHere(guildId) > 0 then
		return
	end
	local connection = subscriptions[guildId]
	if type(connection) ~= "boolean" and connection ~= nil then
		pcall(function()
			connection:Disconnect()
		end)
		subscriptions[guildId] = nil
	end
	-- (a `true` placeholder is cleaned up by subscribe itself when it finishes)
end

local function changed(record: Record)
	publish("G_" .. record.Id, { Kind = "Changed", Rev = record.Rev })
end

-- Presence -----------------------------------------------------------------------------------------------------------

local function writePresence(player: Player)
	local value = presenceValue(player)
	if not value then
		return
	end
	task.spawn(function()
		pcall(function()
			getPresenceMap():SetAsync(key(player.UserId), value, CONFIG.PresenceTTL)
		end)
		local guildId = memberOf[player]
		if guildId then
			pcall(function()
				getOnlineMap(guildId):SetAsync(key(player.UserId), value, CONFIG.PresenceTTL)
			end)
		end
	end)
end

local function removePresence(userId: number, guildId: string?)
	task.spawn(function()
		pcall(function()
			getPresenceMap():RemoveAsync(key(userId))
		end)
		if guildId then
			pcall(function()
				getOnlineMap(guildId):RemoveAsync(key(userId))
			end)
		end
	end)
end

-- Going online / offline here ----------------------------------------------------------------------------------------

local function goOnline(player: Player, record: Record)
	memberOf[player] = record.Id
	setAttributes(player, record)
	subscribe(record.Id)
	writePresence(player)
	sendState(player, record)
	syncChannels()
end

-- Clears the player's membership here (and the profile pointer when `clearPointer`).
local function removeLocal(player: Player, guildId: string, event: string?, text: string?, cooldown: boolean)
	if memberOf[player] == guildId then
		memberOf[player] = nil
	end
	local data = PlayerData:Get(player)
	if data then
		local guild = profileGuild(data)
		if guild.Id == guildId then
			guild.Id = ""
			guild.JoinedAt = 0
			if cooldown then
				guild.LeftAt = os.time()
			end
			PlayerData:Replicate(player, "Guild")
			PlayerData:SaveNow(player)
		end
	end
	setAttributes(player, nil)
	sendState(player, nil)
	removePresence(player.UserId, guildId)
	writePresence(player)
	unsubscribeIfEmpty(guildId)
	syncChannels()
	if event and text then
		notify(player, event, text)
	end
end

-- Brings every member here in line with `record` (nil = gone).
applyRecord = function(record: Record?, guildId: string)
	for _, player in membersHere(guildId) do
		local live = record ~= nil and not record.Disbanded and rankOf(record, player.UserId) ~= nil
		if live and record then
			setAttributes(player, record)
			sendState(player, record)
		else
			local name = if record then record.Name else "your guild"
			local disbanded = record == nil or record.Disbanded == true
			removeLocal(
				player,
				guildId,
				if disbanded then "Disbanded" else "Kicked",
				if disbanded then ("%s was disbanded."):format(name) else ("You are no longer in %s."):format(name),
				not disbanded
			)
		end
	end
	GuildService.Changed:Fire(guildId)
end

local function onServerMessage(packet: any)
	local data = type(packet) == "table" and packet.Data or nil
	if type(data) ~= "table" then
		return
	end
	local target = Players:GetPlayerByUserId(tonumber(data.UserId) or 0)
	if not target then
		return
	end
	if data.Kind == "Invite" and type(data.Invite) == "table" then
		local playerData = PlayerData:Get(target)
		if playerData and profileGuild(playerData).Id == "" and socialSetting(playerData, "GuildInvites") then
			Net.fire("GuildInvited", target, data.Invite)
		end
	elseif data.Kind == "Refresh" and type(data.GuildId) == "string" then
		refreshGuild(data.GuildId)
	end
end

-- Loading a player -----------------------------------------------------------------------------------------------------

local function onLoaded(player: Player, data: { [string]: any })
	local guild = profileGuild(data)
	if guild.Id == "" then
		writePresence(player)
		return
	end
	local guildId = guild.Id
	local record, known = fetchRecord(guildId)
	for _ = 1, 3 do
		if known or player.Parent == nil then
			break
		end
		task.wait(10)
		record, known = fetchRecord(guildId)
	end
	if player.Parent == nil then
		return
	end
	if not known then
		warn(("[Guild] couldn't read %s for %s; guild features are off this session"):format(guildId, player.Name))
		writePresence(player)
		return
	end
	local member = record and not record.Disbanded and record.Members and record.Members[key(player.UserId)]
	if not record or type(member) ~= "table" then
		local name = if record then record.Name else "your guild"
		guild.Id = ""
		guild.JoinedAt = 0
		if record and not record.Disbanded then
			guild.LeftAt = os.time() -- kicked while away
		end
		PlayerData:Replicate(player, "Guild")
		PlayerData:SaveNow(player)
		notify(player, "Left", ("You are no longer in %s."):format(name))
		writePresence(player)
		return
	end
	goOnline(player, record :: Record)
	feed(guildId, ("%s came online."):format(player.DisplayName))
	-- Keep the member's display name current (cheap, only when it differs).
	if member.Name ~= player.DisplayName then
		task.spawn(writeRecord, guildId, function(fresh)
			local entry = fresh.Members and fresh.Members[key(player.UserId)]
			if type(entry) ~= "table" or entry.Name == player.DisplayName then
				return nil, nil
			end
			entry.Name = player.DisplayName
			return fresh, nil
		end)
	end
end

local function onPlayerRemoving(player: Player)
	local guildId = memberOf[player]
	memberOf[player] = nil
	working[player] = nil
	removePresence(player.UserId, guildId)
	if guildId then
		unsubscribeIfEmpty(guildId)
		feed(guildId, ("%s went offline."):format(player.DisplayName))
		local userId = player.UserId
		task.spawn(writeRecord, guildId, function(fresh)
			local entry = fresh.Members and fresh.Members[key(userId)]
			if type(entry) ~= "table" then
				return nil, nil
			end
			entry.Seen = os.time()
			return fresh, nil
		end)
	end
	syncChannels()
end

-- Text checks --------------------------------------------------------------------------------------------------------

local function normalise(name: string): string
	return (string.gsub(string.lower(name), "%s", ""))
end

local function validName(name: string): string?
	if #name < CONFIG.NameMin or #name > CONFIG.NameMax then
		return ("A name has %d to %d characters."):format(CONFIG.NameMin, CONFIG.NameMax)
	end
	if not string.match(name, "^%a[%a%d ]*$") or string.find(name, "  ", 1, true) or string.sub(name, -1) == " " then
		return "Use letters, digits and single spaces, starting with a letter."
	end
	local key = normalise(name)
	for _, word in RESERVED_EXACT do
		if key == word then
			return "That name isn't allowed."
		end
	end
	for _, word in RESERVED_CONTAINS do
		if string.find(key, word, 1, true) then
			return "That name isn't allowed."
		end
	end
	return nil
end

local function validTag(tag: string): string?
	if #tag < CONFIG.TagMin or #tag > CONFIG.TagMax or not string.match(tag, "^[%u%d]+$") then
		return ("A tag has %d to %d letters or digits."):format(CONFIG.TagMin, CONFIG.TagMax)
	end
	if table.find(RESERVED_TAGS, tag) then
		return "That tag isn't allowed."
	end
	return nil
end

-- Broadcast filter. Returns the filtered text, or nil when the filter failed.
local function filter(text: string, userId: number): string?
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if ok and type(result) == "string" then
		return result
	end
	if IS_STUDIO then
		warn("[Guild] text filter unavailable in Studio; using the text as typed: " .. tostring(result))
		return text
	end
	return nil
end

-- Name claims ----------------------------------------------------------------------------------------------------------

-- Claims `claimKey` for `guildId`: free, or pointing to a disbanded / missing guild. Returns (ok, failText?).
local function claim(claimKey: string, guildId: string): (boolean, string?)
	local names = getStores().Names
	local okGet, current = retry("GetAsync " .. claimKey, function()
		return names:GetAsync(claimKey)
	end)
	if not okGet then
		return false, "The guild registry is busy. Try again in a moment."
	end
	local allowed: string? = nil
	if type(current) == "string" and current ~= guildId then
		local okRecord, record = retry("GetAsync guild_" .. current, function()
			return getStores().Records:GetAsync("guild_" .. current)
		end)
		if not okRecord then
			return false, "The guild registry is busy. Try again in a moment."
		end
		if type(record) == "table" and not record.Disbanded then
			return false, nil -- taken
		end
		allowed = current
	end
	local okSet, result = retry("UpdateAsync " .. claimKey, function()
		return names:UpdateAsync(claimKey, function(old)
			if old == nil or old == allowed or old == guildId then
				return guildId
			end
			return nil
		end)
	end)
	if not okSet then
		return false, "The guild registry is busy. Try again in a moment."
	end
	return result == guildId, nil
end

local function release(claimKey: string, guildId: string)
	local names = getStores().Names
	retry("Release " .. claimKey, function()
		names:UpdateAsync(claimKey, function(old)
			-- An UpdateAsync can't delete: point it at nothing claimable. A disbanded/missing id is "free".
			if old == guildId then
				return guildId .. ":released"
			end
			return nil
		end)
	end)
end

-- Guards -------------------------------------------------------------------------------------------------------------

-- Runs `fn` as the player's one guild action at a time.
local function action(player: Player, fn: () -> ())
	if working[player] then
		message(player, "Working on your last guild action...")
		return
	end
	working[player] = true
	local ok, err = pcall(fn)
	working[player] = nil
	if not ok then
		warn("[Guild] action failed: " .. tostring(err))
		message(player, "Something went wrong. Try again.")
	end
end

-- The player's guild here: (record, id). Messages the player and returns nil when there is none or it can't be read.
local function myGuild(player: Player): (Record?, string?)
	local guildId = memberOf[player]
	if not guildId then
		message(player, "You are not in a guild.")
		return nil, nil
	end
	local record = fetchRecord(guildId, CONFIG.RosterCache)
	if not record then
		message(player, "The guild registry is busy. Try again in a moment.")
		return nil, nil
	end
	return record, guildId
end

local function nearRegistrar(player: Player): boolean
	if not IS_HUB then
		return false -- founding is hub only
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local tagged = CollectionService:GetTagged(REGISTRAR_TAG)
	if #tagged == 0 then
		return IS_STUDIO -- a map without the desk yet: allowed only in Studio
	end
	for _, desk in tagged do
		local position = if desk:IsA("BasePart")
			then desk.Position
			elseif desk:IsA("Model") then desk:GetPivot().Position
			else nil
		if position and (position - root.Position).Magnitude <= Balance.Interact.Distance + REGISTRAR_SLACK then
			return true
		end
	end
	return false
end

-- Remote handlers ------------------------------------------------------------------------------------------------------

local function onCreate(player: Player, rawName: string, rawTag: string, c1: number, c2: number)
	action(player, function()
		local data = PlayerData:Get(player)
		if not data then
			return
		end
		local name = string.gsub(rawName, "^%s+", "")
		name = string.gsub(name, "%s+$", "")
		local tag = string.upper(rawTag)
		local guild = profileGuild(data)
		if guild.Id ~= "" then
			message(player, "You are already in a guild.")
			return
		end
		if not nearRegistrar(player) then
			message(player, if IS_HUB
				then "Found a guild at the Guild Registry."
				else "Found a guild at the Guild Registry in Greenhaven.")
			return
		end
		if (tonumber(data.Level) or 1) < CONFIG.CreateLevel then
			message(player, ("Founding a guild needs level %d."):format(CONFIG.CreateLevel))
			return
		end
		if (tonumber(data.Gold) or 0) < CONFIG.CreateCost then
			message(player, ("Founding a guild costs %d Gold."):format(CONFIG.CreateCost))
			return
		end
		local wait = cooldownLeft(data)
		if wait > 0 then
			message(player, ("You can found or join a guild again in %s."):format(formatDuration(wait)))
			return
		end
		if c1 == c2 then
			message(player, "Pick two different colours.")
			return
		end
		local problem = validName(name) or validTag(tag)
		if problem then
			message(player, problem)
			return
		end
		local filteredName = filter(name, player.UserId)
		local filteredTag = filter(tag, player.UserId)
		if not filteredName or not filteredTag then
			message(player, "Couldn't check the name, try again.")
			return
		end
		if filteredName ~= name or filteredTag ~= tag then
			message(player, "That name isn't allowed.")
			return
		end

		local guildId = newId()
		local nameKey = "name_" .. normalise(name)
		local tagKey = "tag_" .. tag
		local okName, nameErr = claim(nameKey, guildId)
		if not okName then
			message(player, nameErr or "That name is taken.")
			return
		end
		local okTag, tagErr = claim(tagKey, guildId)
		if not okTag then
			release(nameKey, guildId)
			message(player, tagErr or "That tag is taken.")
			return
		end
		local now = os.time()
		local record: Record = {
			V = 1,
			Id = guildId,
			Name = name,
			Tag = tag,
			Colors = { c1, c2 },
			CreatedAt = now,
			LeaderId = player.UserId,
			Members = { [key(player.UserId)] = { Rank = "Leader", Name = player.DisplayName, JoinedAt = now } },
			Invites = {},
			Motd = "",
			Disbanded = false,
			Rev = 1,
			Log = {},
		}
		addLog(record, "Found", player.DisplayName, nil, name)
		local okCreate, created = retry("Create " .. guildId, function()
			return getStores().Records:UpdateAsync("guild_" .. guildId, function(old)
				if old ~= nil then
					return nil
				end
				return record
			end)
		end)
		if not okCreate or type(created) ~= "table" then
			release(nameKey, guildId)
			release(tagKey, guildId)
			message(player, "The guild registry is busy. Try again in a moment.")
			return
		end

		-- Synchronous from here: the player pays only if they are still here and still can.
		local fresh = PlayerData:Get(player)
		local ok = player.Parent ~= nil
			and fresh ~= nil
			and profileGuild(fresh).Id == ""
			and Economy:SpendGold(player, CONFIG.CreateCost, "GuildCreate:" .. guildId)
		if not ok or not fresh then
			task.spawn(function()
				pcall(function()
					getStores().Records:UpdateAsync("guild_" .. guildId, function(old)
						if type(old) ~= "table" then
							return nil
						end
						old.Disbanded = true
						old.Members = {}
						return old
					end)
				end)
				release(nameKey, guildId)
				release(tagKey, guildId)
			end)
			if player.Parent ~= nil then
				message(player, "The guild was not founded. Nothing was charged.")
			end
			return
		end
		local pointer = profileGuild(fresh)
		pointer.Id = guildId
		pointer.JoinedAt = now
		PlayerData:Replicate(player, "Guild")
		PlayerData:SaveNow(player)
		cacheRecord(created)
		print(("[Guild] %s founded %s [%s] (%s)"):format(player.Name, name, tag, guildId))
		goOnline(player, created)
		notify(player, "Created", ("You founded %s [%s]."):format(name, tag))
	end)
end

-- Shared invite step: checks the inviter's rank and room, writes the invite into the record, returns the payload.
local function writeInvite(player: Player, targetId: number, targetName: string): { [string]: any }?
	local record, guildId = myGuild(player)
	if not record or not guildId then
		return nil
	end
	local rank = rankOf(record, player.UserId)
	if rank ~= "Leader" and rank ~= "Officer" then
		message(player, "Only the Leader and Officers can invite.")
		return nil
	end
	local now = os.time()
	local written, err = writeRecord(guildId, function(fresh)
		local actorRank = rankOf(fresh, player.UserId)
		if actorRank ~= "Leader" and actorRank ~= "Officer" then
			return nil, "Only the Leader and Officers can invite."
		end
		if fresh.Members[key(targetId)] then
			return nil, ("%s is already in the guild."):format(targetName)
		end
		local existing = fresh.Invites[key(targetId)]
		if not existing then
			if openInvites(fresh) >= CONFIG.MaxOpenInvites then
				return nil, ("At most %d open invites at a time."):format(CONFIG.MaxOpenInvites)
			end
			if memberCount(fresh) + openInvites(fresh) >= CONFIG.MaxMembers then
				return nil, "The guild is full."
			end
		end
		fresh.Invites[key(targetId)] = {
			At = now,
			Until = now + CONFIG.InviteTTL,
			FromId = player.UserId,
			FromName = player.DisplayName,
			Name = targetName,
		}
		return fresh, nil
	end)
	if not written then
		message(player, err or "The invite didn't go through.")
		return nil
	end
	local colors = written.Colors or { 1, 2 }
	return {
		GuildId = written.Id,
		Name = written.Name,
		Tag = written.Tag,
		Colors = { colors[1], colors[2] },
		FromName = player.DisplayName,
		ExpiresIn = CONFIG.InviteTTL,
	}
end

local function inviteHere(player: Player, target: Player)
	local data = PlayerData:Get(target)
	if not data then
		message(player, ("%s isn't available."):format(target.DisplayName))
		return
	end
	if profileGuild(data).Id ~= "" then
		message(player, ("%s is already in a guild."):format(target.DisplayName))
		return
	end
	if not socialSetting(data, "GuildInvites") then
		message(player, ("%s isn't accepting guild invites."):format(target.DisplayName))
		return
	end
	if cooldownLeft(data) > 0 then
		message(player, ("%s left a guild recently and can't join yet."):format(target.DisplayName))
		return
	end
	local payload = writeInvite(player, target.UserId, target.DisplayName)
	if payload and target.Parent ~= nil then
		Net.fire("GuildInvited", target, payload)
		notify(player, "Invite", ("Guild invite sent to %s."):format(target.DisplayName))
	end
end

local function onInvite(player: Player, userId: number)
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player then
		return
	end
	action(player, function()
		inviteHere(player, target)
	end)
end

local function onInviteName(player: Player, username: string)
	action(player, function()
		local record = myGuild(player)
		if not record then
			return
		end
		local rank = rankOf(record, player.UserId)
		if rank ~= "Leader" and rank ~= "Officer" then
			message(player, "Only the Leader and Officers can invite.")
			return
		end
		local here: Player? = nil
		local lower = string.lower(username)
		for _, other in Players:GetPlayers() do
			if string.lower(other.Name) == lower then
				here = other
				break
			end
		end
		if here then
			if here ~= player then
				inviteHere(player, here)
			end
			return
		end
		if IS_STUDIO then
			-- No web lookups for Studio test players (negative ids); only the players here can be invited.
			message(player, ("No player named %s on this server."):format(username))
			return
		end
		local okId, userId = pcall(Players.GetUserIdFromNameAsync, Players, username)
		if not okId or type(userId) ~= "number" then
			message(player, ("No player named %s."):format(username))
			return
		end
		local here2 = Players:GetPlayerByUserId(userId)
		if here2 then
			if here2 ~= player then
				inviteHere(player, here2)
			end
			return
		end
		local okPresence, presence = pcall(function()
			return getPresenceMap():GetAsync(key(userId))
		end)
		if not okPresence or type(presence) ~= "table" then
			message(player, ("%s is offline."):format(username))
			return
		end
		local name = tostring(presence.N or username)
		if presence.M == "Dungeon" then
			message(player, ("%s is in a dungeon right now."):format(name))
			return
		end
		if type(presence.G) == "string" and presence.G ~= "" then
			message(player, ("%s is already in a guild."):format(name))
			return
		end
		if presence.I == false then
			message(player, ("%s isn't accepting guild invites."):format(name))
			return
		end
		local payload = writeInvite(player, userId, name)
		if payload then
			publish("S_" .. tostring(presence.J), { Kind = "Invite", UserId = userId, Invite = payload })
			notify(player, "Invite", ("Guild invite sent to %s."):format(name))
		end
	end)
end

local function onRespond(player: Player, guildId: string, accept: boolean)
	action(player, function()
		local data = PlayerData:Get(player)
		if not data then
			return
		end
		if not accept then
			local inviterId: number? = nil
			writeRecord(guildId, function(fresh)
				local invite = fresh.Invites[key(player.UserId)]
				if not invite then
					return nil, nil
				end
				inviterId = invite.FromId
				fresh.Invites[key(player.UserId)] = nil
				return fresh, nil
			end)
			local inviter = inviterId and Players:GetPlayerByUserId(inviterId)
			if inviter then
				notify(inviter, "Invite", ("%s declined the guild invite."):format(player.DisplayName))
			end
			return
		end
		if profileGuild(data).Id ~= "" then
			message(player, "You are already in a guild.")
			return
		end
		local wait = cooldownLeft(data)
		if wait > 0 then
			message(player, ("You can join a guild again in %s."):format(formatDuration(wait)))
			return
		end
		local now = os.time()
		local written, err = writeRecord(guildId, function(fresh)
			local invite = fresh.Invites[key(player.UserId)]
			if type(invite) ~= "table" then
				return nil, "That invite has expired."
			end
			if fresh.Members[key(player.UserId)] then
				fresh.Invites[key(player.UserId)] = nil
				return fresh, nil
			end
			if memberCount(fresh) >= CONFIG.MaxMembers then
				return nil, "The guild is full."
			end
			fresh.Invites[key(player.UserId)] = nil
			fresh.Members[key(player.UserId)] = { Rank = "Member", Name = player.DisplayName, JoinedAt = now }
			addLog(fresh, "Join", player.DisplayName, nil, nil)
			return fresh, nil
		end)
		if not written then
			message(player, err or "Couldn't join the guild.")
			return
		end
		-- The record lists the player now: set the pointer right away (a crash here leaves a harmless orphan, §2.3).
		local fresh = PlayerData:Get(player)
		if player.Parent == nil or not fresh then
			return
		end
		local pointer = profileGuild(fresh)
		pointer.Id = guildId
		pointer.JoinedAt = now
		PlayerData:Replicate(player, "Guild")
		PlayerData:SaveNow(player)
		goOnline(player, written)
		changed(written)
		feed(guildId, ("%s joined the guild."):format(player.DisplayName))
		notify(player, "Joined", ("You joined %s [%s]."):format(written.Name, written.Tag))
	end)
end

local function onLeave(player: Player)
	action(player, function()
		local record, guildId = myGuild(player)
		if not record or not guildId then
			return
		end
		if rankOf(record, player.UserId) == "Leader" then
			message(player, if memberCount(record) <= CONFIG.DisbandMaxMembers
				then "You're the only member: disband the guild instead."
				else "Make another member the Leader first.")
			return
		end
		local written, err = writeRecord(guildId, function(fresh)
			if not fresh.Members[key(player.UserId)] then
				return nil, nil
			end
			if fresh.Members[key(player.UserId)].Rank == "Leader" then
				return nil, "Make another member the Leader first."
			end
			fresh.Members[key(player.UserId)] = nil
			addLog(fresh, "Leave", player.DisplayName, nil, nil)
			return fresh, nil
		end)
		if not written and err then
			message(player, err)
			return
		end
		removeLocal(player, guildId, "Left", ("You left %s."):format(record.Name), true)
		if written then
			changed(written)
		end
		feed(guildId, ("%s left the guild."):format(player.DisplayName))
	end)
end

-- Tells the target's server (or this one) to re-read the record, after a kick.
local function refreshTarget(guildId: string, userId: number)
	local here = Players:GetPlayerByUserId(userId)
	if here then
		refreshGuild(guildId)
		return
	end
	task.spawn(function()
		local ok, presence = pcall(function()
			return getOnlineMap(guildId):GetAsync(key(userId))
		end)
		if ok and type(presence) == "table" and type(presence.J) == "string" then
			publish("S_" .. presence.J, { Kind = "Refresh", UserId = userId, GuildId = guildId })
		end
	end)
end

local function onKick(player: Player, userId: number)
	if userId == player.UserId then
		return
	end
	action(player, function()
		local _, guildId = myGuild(player)
		if not guildId then
			return
		end
		local targetName = "?"
		local written, err = writeRecord(guildId, function(fresh)
			local actor = rankOf(fresh, player.UserId)
			local target = fresh.Members[key(userId)]
			if not actor or type(target) ~= "table" then
				return nil, "That player isn't in the guild."
			end
			if not (actor == "Leader" or (actor == "Officer" and target.Rank == "Member")) then
				return nil, "You can't remove that member."
			end
			targetName = tostring(target.Name)
			fresh.Members[key(userId)] = nil
			addLog(fresh, "Kick", player.DisplayName, targetName, nil)
			return fresh, nil
		end)
		if not written then
			message(player, err or "Couldn't remove the member.")
			return
		end
		changed(written)
		refreshTarget(guildId, userId)
		for _, member in membersHere(guildId) do
			sendState(member, written)
		end
		feed(guildId, ("%s was removed from the guild."):format(targetName))
	end)
end

local function onSetRank(player: Player, userId: number, rank: string)
	action(player, function()
		local _, guildId = myGuild(player)
		if not guildId then
			return
		end
		local targetName = "?"
		local written, err = writeRecord(guildId, function(fresh)
			if rankOf(fresh, player.UserId) ~= "Leader" then
				return nil, "Only the Leader can change ranks."
			end
			local target = fresh.Members[key(userId)]
			if type(target) ~= "table" or target.Rank == "Leader" then
				return nil, "That player can't get that rank."
			end
			if target.Rank == rank then
				return nil, nil
			end
			if rank == "Officer" and rankCount(fresh, "Officer") >= CONFIG.MaxOfficers then
				return nil, ("At most %d Officers."):format(CONFIG.MaxOfficers)
			end
			target.Rank = rank
			targetName = tostring(target.Name)
			addLog(fresh, "Rank", player.DisplayName, targetName, rank)
			return fresh, nil
		end)
		if not written then
			if err then
				message(player, err)
			end
			return
		end
		changed(written)
		for _, member in membersHere(guildId) do
			setAttributes(member, written)
			sendState(member, written)
		end
		local target = Players:GetPlayerByUserId(userId)
		if target then
			notify(target, "Rank", ("You are now %s of %s."):format(if rank == "Officer" then "an Officer" else "a Member", written.Name))
		end
		feed(guildId, ("%s is now %s."):format(targetName, if rank == "Officer" then "an Officer" else "a Member"))
	end)
end

local function onTransfer(player: Player, userId: number)
	if userId == player.UserId then
		return
	end
	action(player, function()
		local _, guildId = myGuild(player)
		if not guildId then
			return
		end
		local targetName = "?"
		local written, err = writeRecord(guildId, function(fresh)
			if rankOf(fresh, player.UserId) ~= "Leader" then
				return nil, "Only the Leader can hand over the guild."
			end
			local target = fresh.Members[key(userId)]
			if type(target) ~= "table" then
				return nil, "That player isn't in the guild."
			end
			local officers = rankCount(fresh, "Officer") - (if target.Rank == "Officer" then 1 else 0)
			target.Rank = "Leader"
			fresh.Members[key(player.UserId)].Rank = if officers < CONFIG.MaxOfficers then "Officer" else "Member"
			fresh.LeaderId = userId
			targetName = tostring(target.Name)
			addLog(fresh, "Leader", player.DisplayName, targetName, nil)
			return fresh, nil
		end)
		if not written then
			message(player, err or "Couldn't hand over the guild.")
			return
		end
		changed(written)
		for _, member in membersHere(guildId) do
			setAttributes(member, written)
			sendState(member, written)
		end
		local target = Players:GetPlayerByUserId(userId)
		if target then
			notify(target, "Rank", ("You are now the Leader of %s."):format(written.Name))
		end
		feed(guildId, ("%s is the new Leader."):format(targetName))
	end)
end

local function onDisband(player: Player)
	action(player, function()
		local record, guildId = myGuild(player)
		if not record or not guildId then
			return
		end
		if rankOf(record, player.UserId) ~= "Leader" then
			message(player, "Only the Leader can disband the guild.")
			return
		end
		local name, tag = record.Name, record.Tag
		local written, err = writeRecord(guildId, function(fresh)
			if rankOf(fresh, player.UserId) ~= "Leader" then
				return nil, "Only the Leader can disband the guild."
			end
			if memberCount(fresh) > CONFIG.DisbandMaxMembers then
				return nil, "Disband only works when you are the last member. Hand over the guild instead."
			end
			fresh.Disbanded = true
			fresh.Members = {}
			fresh.Invites = {}
			addLog(fresh, "Disband", player.DisplayName, nil, nil)
			return fresh, nil
		end)
		if not written then
			message(player, err or "Couldn't disband the guild.")
			return
		end
		release("name_" .. normalise(name), guildId)
		release("tag_" .. tag, guildId)
		changed(written)
		removeLocal(player, guildId, "Disbanded", ("%s was disbanded."):format(name), false)
		print(("[Guild] %s disbanded %s [%s] (%s)"):format(player.Name, name, tag, guildId))
	end)
end

local function onSetMotd(player: Player, text: string)
	action(player, function()
		local _, guildId = myGuild(player)
		if not guildId then
			return
		end
		local trimmed = string.sub(text, 1, CONFIG.MotdMax)
		local filtered = if trimmed == "" then "" else filter(trimmed, player.UserId)
		if not filtered then
			message(player, "Couldn't check the message, try again.")
			return
		end
		local written, err = writeRecord(guildId, function(fresh)
			local rank = rankOf(fresh, player.UserId)
			if rank ~= "Leader" and rank ~= "Officer" then
				return nil, "Only the Leader and Officers can change the message."
			end
			fresh.Motd = filtered
			addLog(fresh, "Motd", player.DisplayName, nil, nil)
			return fresh, nil
		end)
		if not written then
			message(player, err or "Couldn't change the message.")
			return
		end
		changed(written)
		for _, member in membersHere(guildId) do
			sendState(member, written)
		end
		feed(guildId, "The guild message was updated.")
	end)
end

local function onRoster(player: Player)
	local guildId = memberOf[player]
	if not guildId then
		Net.fire("GuildRosterList", player, {})
		return
	end
	local cached = rosterCache[guildId]
	if cached and os.clock() - cached.At < CONFIG.RosterCache then
		Net.fire("GuildRosterList", player, cached.Rows)
		return
	end
	task.spawn(function()
		local record = fetchRecord(guildId, CONFIG.RosterCache)
		if not record then
			return
		end
		local online: { [string]: any } = {}
		local ok, range = pcall(function()
			return getOnlineMap(guildId):GetRangeAsync(Enum.SortDirection.Ascending, ONLINE_RANGE)
		end)
		if ok and type(range) == "table" then
			for _, entry in range do
				if type(entry) == "table" and type(entry.value) == "table" then
					online[tostring(entry.key)] = entry.value
				end
			end
		end
		-- Members on this server are known directly (the map may lag a little).
		for _, member in membersHere(guildId) do
			online[key(member.UserId)] = presenceValue(member) or online[key(member.UserId)]
		end
		local rows = {}
		for userKey, member in record.Members or {} do
			local presence = online[userKey]
			table.insert(rows, {
				UserId = tonumber(userKey),
				Name = member.Name,
				Rank = member.Rank,
				JoinedAt = member.JoinedAt,
				Seen = member.Seen,
				Online = presence ~= nil,
				Here = presence ~= nil and presence.J == game.JobId,
				Mode = presence and presence.M or nil,
				PlaceKey = presence and presenceKey(presence) or nil,
				Level = presence and presence.L or nil,
				School = presence and presence.S or nil,
			})
		end
		rosterCache[guildId] = { At = os.clock(), Rows = rows }
		if player.Parent ~= nil then
			Net.fire("GuildRosterList", player, rows)
		end
	end)
end

local function onJoinServer(player: Player, userId: number)
	action(player, function()
		local guildId = memberOf[player]
		if not guildId then
			return
		end
		if Players:GetPlayerByUserId(userId) then
			message(player, "They are on this server.")
			return
		end
		local ok, presence = pcall(function()
			return getOnlineMap(guildId):GetAsync(key(userId))
		end)
		if not ok or type(presence) ~= "table" or type(presence.J) ~= "string" then
			message(player, "They are offline.")
			return
		end
		if presence.M == "Dungeon" then
			message(player, "They are in a dungeon right now.")
			return
		end
		local placeKey = presenceKey(presence)
		local travel = Registry.TravelService
		local joined, reason
		if travel and type(travel.JoinPlaceServer) == "function" then
			joined, reason = travel:JoinPlaceServer(player, placeKey, presence.J, { Kind = "Join" })
		elseif travel and type(travel.JoinServer) == "function" and placeKey == "Greenhaven" then
			joined, reason = travel:JoinServer(player, presence.J) -- before Slice 9: hub servers only
		else
			message(player, "Changing servers isn't available yet.")
			return
		end
		if not joined then
			message(player, reason or "Couldn't join, their server is full.")
		end
	end)
end

-- Registrar prompt -----------------------------------------------------------------------------------------------------

local function setupRegistrar(instance: Instance)
	local parent: BasePart? = nil
	if instance:IsA("BasePart") then
		parent = instance
	elseif instance:IsA("Model") then
		parent = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	if not parent or parent:FindFirstChild(PROMPT_NAME) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Found a Guild"
	prompt.ObjectText = "Guild Registry"
	-- The desk is 5.6 studs from Guildmaster Rhea (E, "Talk"): a different key, a short hold and a short reach so the
	-- two prompts don't fight (H's build, Greenhaven v47).
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = REGISTRAR_REACH
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Interaction", "GuildRegistrar")
	prompt.Parent = parent
end

-- Public API -------------------------------------------------------------------------------------------------------------

function GuildService:GetGuildId(player: Player): string?
	return memberOf[player]
end

-- For Inspect and other read-only views: { Id, Name, Tag, Rank } of the player's guild, if they are in one here.
function GuildService:PublicInfo(player: Player): { [string]: any }?
	local guildId = memberOf[player]
	local cached = guildId and cache[guildId]
	if not guildId or not cached then
		return nil
	end
	return {
		Id = guildId,
		Name = cached.Record.Name,
		Tag = cached.Record.Tag,
		Rank = rankOf(cached.Record, player.UserId),
	}
end

function GuildService:Init(registry: { [string]: any })
	Registry = registry
	PlayerData = registry.PlayerDataService
	Economy = registry.EconomyService
end

function GuildService:Start()
	Net.on("GuildCreate", onCreate)
	Net.on("GuildInvite", onInvite)
	Net.on("GuildInviteName", onInviteName)
	Net.on("GuildRespond", onRespond)
	Net.on("GuildLeave", onLeave)
	Net.on("GuildKick", onKick)
	Net.on("GuildSetRank", onSetRank)
	Net.on("GuildTransfer", onTransfer)
	Net.on("GuildDisband", onDisband)
	Net.on("GuildSetMotd", onSetMotd)
	Net.on("GuildRoster", onRoster)
	Net.on("GuildJoinServer", onJoinServer)

	if IS_HUB then -- zones have no Guild Registry (and no Guild Board)
		for _, desk in CollectionService:GetTagged(REGISTRAR_TAG) do
			setupRegistrar(desk)
		end
		CollectionService:GetInstanceAddedSignal(REGISTRAR_TAG):Connect(setupRegistrar)
	end

	task.spawn(function()
		retry("Subscribe S_" .. game.JobId, function()
			return messaging:SubscribeAsync("S_" .. game.JobId, onServerMessage)
		end)
	end)

	-- Loaded also fires for players who joined before Start (PlayerDataService defers their load).
	PlayerData.Loaded:Connect(function(player, data)
		task.spawn(onLoaded, player, data)
	end)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- Presence refresh, and the record refresh that catches any lost message.
	task.spawn(function()
		local sinceRecords = 0
		while true do
			task.wait(CONFIG.PresenceRefresh)
			sinceRecords += CONFIG.PresenceRefresh
			for _, player in Players:GetPlayers() do
				if PlayerData:Get(player) then
					writePresence(player)
				end
			end
			if sinceRecords >= CONFIG.RecordRefresh then
				sinceRecords = 0
				local present: { [string]: boolean } = {}
				for _, guildId in memberOf do
					present[guildId] = true
				end
				for guildId in present do
					local ok, err = pcall(refreshGuild, guildId)
					if not ok then
						warn("[Guild] record refresh failed: " .. tostring(err))
					end
				end
			end
		end
	end)
end

return GuildService
