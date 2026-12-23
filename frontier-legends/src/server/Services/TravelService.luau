--!strict
-- Teleports between the Places of the experience (GDD 13.1, 15.1; CONTRACTS "Slice 6" and "Slice 9";
-- designs: I-dungeon.md §2, I-zones-spec.md §2).
--
-- Hub (Greenhaven), dungeon entry (Slice 6):
--   * Parts or Models tagged DungeonEntrance (attribute DungeonId) get a ProximityPrompt with
--     Interaction = "DungeonEntrance" and DungeonId; the client opens the Party panel on its dungeon tab.
--   * DungeonStart(dungeonId), sent by the leader or a solo player: every member must be loaded, alive, out of combat,
--     not trading, at least Balance.Dungeon.MinLevel and within GatherRadius of that entrance. Then a Countdown
--     (cancelled by DungeonCancel or any party change), a second check, a blocking save of every member
--     (PlayerDataService:SaveAsync), TeleportService:ReserveServer, a run record in MemoryStore (keyed by the reserved
--     server's PrivateServerId, read by DungeonService) and one TeleportAsync for the whole group.
--   * The profile lock is not released early: the source releases it on PlayerRemoving, as always.
-- Hub and zones, portals (Slice 9):
--   * Parts or Models tagged ZonePortal (attribute Place = a Data/Places key) get a "Travel" prompt that the server
--     handles itself. A portal to a Place that does not exist yet (PlaceId 0) gets no prompt and Open = false
--     (Studio: workspace.DevPortalsOpen = true opens them as logged stubs). Places[key].RequiresQuest seals a gate.
--   * The server asks for a confirm (Notify "Zone" Confirm) for a party leader, a level below the zone's range, the
--     first use of that portal, or a member who would leave their party; ZoneTravel(placeKey, true) answers it.
--     Solo: a ChargeTime charge (stepping away, dying, combat or a trade cancels). Party leader: a Countdown, then
--     every member within GatherRadius of the portal goes in one TeleportAsync; the others get Notify "Zone"
--     PartyLeft with a Follow (ZoneFollow(travelId), FollowWindow s; the arrival server's JobId is in MemoryStore
--     "ZoneTravel"). ZoneCancel() stops a charge or a countdown.
--   * Arrival: ZoneArrival parts (attribute From = the source Places key, "*" default, "Tutorial" for a hub player who
--     has not finished the tutorial quest). :TakeSessionSpawn / :GetEntranceCFrame feed WaystoneService's respawn.
--   * Filling servers (reviewer consult 2026-12-hub-zones §6): each zone server keeps its player count in the
--     MemoryStore sorted map "ZonePop_<placeKey>" (every 30 s and soon after joins and leaves). A solo trip into a
--     zone (portal, Waystone hop, Continue) goes to the fullest server with room (2 seats kept spare for Follow and
--     parties), falling back to a normal public join if that server is full, gone, or nothing is listed. Party
--     portals stay one group TeleportAsync to a public server; Follow and "Join" keep their exact server.
--   * Continue: a fresh hub join whose last session ended in a zone (profile Travel.LastZone) is offered the trip
--     back (Notify "Zone" Continue; ZoneContinue(accept)).
--   * Analytics (AnalyticsService custom events): Transfer_Started / _Failed at the source, Transfer_Arrived /
--     _LeftDuringLoad / _BuildMismatch at the destination. Field 1 = "From>To", field 2 = the kind.
-- API: :TeleportToPlace(player, placeKey, info?) (Waystone hops, Continue), :JoinPlaceServer(player, placeKey, jobId,
--   info?) (Follow, guild "Join their server", world boss "Go"), :JoinServer(player, jobId) (Greenhaven shorthand),
--   :GetArrival(player), :TakeSessionSpawn(player), :GetEntranceCFrame(player), :IsTeleporting, :IsStarting.
-- Dungeon:
--   * :ReturnToHub(players, info) sends players back to Greenhaven: the source server first, then any public server.
--     After TeleportRetries failures the player is kicked with a message (the kick releases the profile normally).
--
-- TeleportData (ids only; the client can tamper with it, so it only picks a spawn spot and a mutual party list):
--   dungeon entry v1 { V = 1, RunId, DungeonId, PartyId, Leader, Members, SourceJobId } (DungeonService);
--   everything else v2 { V = 2, Kind, From, To, TravelId?, Waystone?, Party?, Leader?, Build? }.
--   Kind: Portal | PartyPortal | Waystone | Follow | Continue | Join | Return.
--
-- Studio: TeleportService does not work there, so every teleport is a logged stub. DevTeleportFail = true walks the
-- failure path; DevArrivalFrom = "<Places key>" makes every join count as an arrival from that Place.
--   A ZoneArrival pad with From = "DevStart" is where every Studio session starts (playtests of one map area).

local AnalyticsService = game:GetService("AnalyticsService")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Dungeons = require(Data:WaitForChild("Dungeons"))
local Places = require(Data:WaitForChild("Places"))
local Quests = require(Data:WaitForChild("Quests"))
local Waystones = require(Data:WaitForChild("Waystones"))
local Net = require(Shared:WaitForChild("Net"))
local Definitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions"))

local CONFIG = Balance.Dungeon
local IS_STUDIO = RunService:IsStudio()
local RUN_MAP = "DungeonRuns" -- MemoryStore hash map: privateServerId -> run record (DungeonService reads it)
local TRAVEL_MAP = "ZoneTravel" -- MemoryStore hash map: travelId -> { PlaceId, JobId } of the arrival server
local TRAVEL_TTL = 600
local FOLLOW_TRIES = 15 -- reads of TRAVEL_MAP, 2 s apart (the group may still be loading on the other side)
local ENTRANCE_TAG = "DungeonEntrance"
local PORTAL_TAG = "ZonePortal"
local ARRIVAL_TAG = "ZoneArrival"
local PORTAL_PROMPT = "ZonePortalPrompt"
local TELEPORT_WATCHDOG = 30 -- seconds after a teleport: players still here are told it failed
local MEMORY_TRIES = 3
local RANGE_GRACE = 4 -- studs past PortalRange that still count as "at the gate"
local CHARGE_STEP = 0.1
local ROOT_HEIGHT = 3 -- studs above an arrival part's top face for the HumanoidRootPart
local DEFAULT_TUTORIAL_QUEST = "main_first_steps"
local KICK_RETURN_FAILED = "Returning to Greenhaven failed. Please rejoin the game."

-- Balance.Zone (coordinator, Slice 9); these defaults keep the service working until it lands.
local ZONE_DEFAULTS: { [string]: number } = {
	ChargeTime = 1.5,
	Countdown = 5,
	PortalRange = 14,
	GatherRadius = 30,
	FollowWindow = 300,
	ContinueWindow = 120,
}

local ARRIVAL_KINDS = {
	Portal = true,
	PartyPortal = true,
	Waystone = true,
	Follow = true,
	Continue = true,
	Join = true,
	Return = true,
	Dungeon = true,
}
-- Arrivals whose TravelId others may follow (the arrival server publishes its JobId for them).
local FOLLOWABLE = { PartyPortal = true, Follow = true }

-- Why a player can't travel, as a key; THIRD for "<Name> ..." lines, YOU for the player themselves.
local THIRD = {
	Left = "left the game",
	Loading = "is still loading",
	Dead = "is dead",
	Combat = "is in combat",
	Trade = "is trading",
	Travelling = "is changing servers",
}
local YOU = {
	Left = "You left the game.",
	Loading = "Your data is still loading.",
	Dead = "You can't travel while dead.",
	Combat = "You can't travel in combat.",
	Trade = "Finish your trade first.",
	Travelling = "You are already travelling.",
}

type Start = {
	Key: string, -- party id or "solo_<userId>"
	Token: number,
	Kind: string, -- "Dungeon" | "Zone"
	DungeonId: string?, -- Dungeon
	PlaceKey: string?, -- Zone: where to
	Portal: BasePart?, -- Zone: the gate used (distance checks)
	LeaveParty: boolean?, -- Zone: a party member travelling alone (PlayerRemoving takes them out of the party)
	Members: { Player },
	PartyId: string?,
	Leader: Player,
	Phase: string, -- "Countdown" | "Teleporting"
}

type Pending = {
	PlaceId: number,
	Options: TeleportOptions,
	Fallback: TeleportOptions?, -- used after the first failure (return to a public server instead of the source)
	Tries: number,
	GiveUp: (Player) -> (),
	Batch: number?, -- the markLeaving call this belongs to (its watchdog clears only its own entries)
}

type Arrival = { Kind: string, From: string?, Waystone: string?, TravelId: string?, Build: string? }

type Follow = {
	PlaceKey: string,
	Allowed: { [number]: boolean },
	Party: { number }?,
	Leader: number?,
	LeaderName: string,
	ExpiresAt: number,
}

-- Fallback = "Public": a join by jobId that fails on the client side (GameFull, a closed server) retries on a public
-- server of the same Place instead of keeping the player here (world boss "Go", B).
type TravelInfo = {
	Kind: string?,
	Waystone: string?,
	TravelId: string?,
	Party: { number }?,
	Leader: number?,
	Fallback: string?,
}

local TravelService = {}

local PlayerData: any = nil
local CombatSvc: any = nil
local PartySvc: any = nil
local Registry: { [string]: any } = {}

local PlacesAny = Places :: any
local mode = Places.Current()
local starts: { [string]: Start } = {}
local startOf: { [Player]: Start } = {}
local pending: { [Player]: Pending } = {}
local arrivals: { [Player]: Arrival } = {}
local loaded: { [Player]: boolean } = {}
local sessionSpawned: { [Player]: boolean } = {}
local continueOffers: { [Player]: number } = {} -- os.clock() expiry
local follows: { [string]: Follow } = {}
local following: { [Player]: boolean } = {}
local published: { [string]: boolean } = {}
local warnedNoSaveAsync = false
local nextBatch = 0

-- Build stamp (optional Shared/Build, see I-zones-spec.md §10): a stale Place shows up on the first hop.
local BUILD: string? = nil
do
	local module = Shared:FindFirstChild("Build")
	if module and module:IsA("ModuleScript") then
		local ok, build = pcall(require, module)
		if ok and type(build) == "table" and type((build :: any).Id) == "string" then
			BUILD = (build :: any).Id
		end
	end
end

-- Places and Balance helpers -------------------------------------------------------------------------------------

local function zoneNum(name: string): number
	local zone = (Balance :: any).Zone
	local value = if type(zone) == "table" then zone[name] else nil
	return if type(value) == "number" then value else ZONE_DEFAULTS[name]
end

local function placeEntry(key: any): { [string]: any }?
	if type(key) ~= "string" then
		return nil
	end
	local entry = PlacesAny[key]
	return if type(entry) == "table" and type(entry.PlaceId) == "number" then entry else nil
end

local function keyForPlaceId(placeId: any): string?
	if type(placeId) ~= "number" or placeId == 0 then
		return nil
	end
	for key, entry in PlacesAny do
		if type(entry) == "table" and entry.PlaceId == placeId then
			return key
		end
	end
	return nil
end

-- This server's Data/Places key (Places.CurrentKey once the Slice 9 Places lands).
local function currentKey(): string
	if type(PlacesAny.CurrentKey) == "function" then
		local ok, key = pcall(PlacesAny.CurrentKey)
		if ok and placeEntry(key) then
			return key
		end
	end
	return keyForPlaceId(game.PlaceId) or (if mode == "Dungeon" then "AncientRuins" else "Greenhaven")
end

local placeKey = currentKey()

local function placeName(key: string): string
	local entry = placeEntry(key)
	return if entry and type(entry.Name) == "string" then entry.Name else key
end

-- A Place that portals, Waystone hops and Continue can reach from here.
local function reachable(key: any): boolean
	local entry = placeEntry(key)
	if not entry or key == placeKey or entry.Mode == "Dungeon" then
		return false
	end
	if entry.PlaceId ~= 0 then
		return true
	end
	return IS_STUDIO and workspace:GetAttribute("DevPortalsOpen") == true
end

local function hasRemote(name: string): boolean
	return (Definitions :: any)[name] ~= nil
end

local function tutorialQuest(): string
	for _, entry in PlacesAny do
		if type(entry) == "table" and type(entry.RequiresQuest) == "string" and entry.Gate == "North" then
			return entry.RequiresQuest
		end
	end
	return DEFAULT_TUTORIAL_QUEST
end

-- Helpers -----------------------------------------------------------------------------------------------------

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function messageAll(players: { Player }, text: string)
	for _, player in players do
		message(player, text)
	end
end

local function notifyZone(player: Player, payload: { [string]: any })
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Zone", payload)
	end
end

local function userIds(players: { Player }): { number }
	local ids = {}
	for _, player in players do
		table.insert(ids, player.UserId)
	end
	return ids
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function hostPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") and instance.PrimaryPart then
		return instance.PrimaryPart
	end
	local part = instance:FindFirstChildWhichIsA("BasePart", true)
	return part
end

-- Distance from the player to the part's footprint (large arches count from their edge, not their centre).
local function distanceTo(player: Player, part: BasePart): number
	local root = rootOf(player)
	if not root then
		return math.huge
	end
	local half = math.max(part.Size.X, part.Size.Z) / 2
	return math.max(0, (root.Position - part.Position).Magnitude - half)
end

local function questDone(data: any, questId: string): boolean
	local quests = if type(data) == "table" then data.Quests else nil
	local completed = if type(quests) == "table" then quests.Completed else nil
	return type(completed) == "table" and completed[questId] == true
end

local function track(player: Player, event: string, route: string, kind: string)
	if IS_STUDIO then
		return
	end
	task.spawn(pcall, function()
		local analytics: any = AnalyticsService
		analytics:LogCustomEvent(player, event, 1, {
			[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = route,
			[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = kind,
		})
	end)
end

local function nearEntrance(player: Player, dungeonId: string): boolean
	local root = rootOf(player)
	if not root then
		return false
	end
	for _, entrance in CollectionService:GetTagged(ENTRANCE_TAG) do
		if entrance:GetAttribute("DungeonId") == dungeonId then
			local pos = positionOf(entrance)
			if pos and (pos - root.Position).Magnitude <= CONFIG.GatherRadius then
				return true
			end
		end
	end
	return false
end

-- TradeService (J, Slice 8) is optional: a trade window or a post-trade save in flight blocks teleports.
local function tradeBusy(player: Player): boolean
	local trade = Registry.TradeService
	if trade == nil or type(trade.Busy) ~= "function" then
		return false
	end
	local ok, busy = pcall(trade.Busy, trade, player)
	return ok and busy == true
end

-- Why `player` can't travel right now (a THIRD / YOU key), or nil. ignorePending: the caller set the mark itself.
local function memberBlock(player: Player, ignorePending: boolean?): string?
	if player.Parent == nil then
		return "Left"
	end
	if type(PlayerData:Get(player)) ~= "table" then
		return "Loading"
	end
	if not isAlive(player) then
		return "Dead"
	end
	if CombatSvc and CombatSvc:IsInCombat(player) then
		return "Combat"
	end
	if tradeBusy(player) then
		return "Trade"
	end
	if not ignorePending and pending[player] ~= nil then
		return "Travelling"
	end
	return nil
end

-- Why `player` cannot enter the dungeon right now ("is ..."), or nil.
local function blocker(player: Player, dungeonId: string): string?
	local why = memberBlock(player)
	if why then
		return THIRD[why]
	end
	local data = PlayerData:Get(player)
	if (tonumber(data.Level) or 1) < CONFIG.MinLevel then
		return ("is below level %d"):format(CONFIG.MinLevel)
	end
	if not nearEntrance(player, dungeonId) then
		return "is not at the entrance"
	end
	return nil
end

-- Teleport core ---------------------------------------------------------------------------------------------------

local function devFail(): boolean
	return IS_STUDIO and workspace:GetAttribute("DevTeleportFail") == true
end

local function teleportOnce(placeId: number, players: { Player }, options: TeleportOptions): (boolean, string?)
	if devFail() then
		return false, "DevTeleportFail"
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(placeId, players, options)
	end)
	return ok, if ok then nil else tostring(err)
end

-- One TeleportAsync for the whole group, retried TeleportRetries times. Players whose client later fails
-- (TeleportInitFailed) are retried one by one. Returns false if the call never went through (everyone gave up).
local function teleportGroup(
	placeId: number,
	players: { Player },
	options: TeleportOptions,
	fallback: TeleportOptions?,
	giveUp: (Player) -> (),
	batch: number?
): boolean
	local current = options
	for attempt = 1, CONFIG.TeleportRetries do
		local live = {}
		for _, player in players do
			if player.Parent ~= nil then
				table.insert(live, player)
			end
		end
		if #live == 0 then
			return true
		end
		local ok, err = teleportOnce(placeId, live, current)
		if ok then
			for _, player in live do
				pending[player] = {
					PlaceId = placeId,
					Options = current,
					Fallback = fallback,
					Tries = attempt,
					GiveUp = giveUp,
					Batch = batch,
				}
			end
			return true
		end
		warn(("[TravelService] TeleportAsync %d/%d to %d failed: %s"):format(attempt, CONFIG.TeleportRetries, placeId, tostring(err)))
		if fallback then
			current = fallback -- the source server may be full or closed: any public server will do
		end
		if attempt < CONFIG.TeleportRetries then
			task.wait(CONFIG.RetryDelay)
		end
	end
	for _, player in players do
		if player.Parent ~= nil then
			giveUp(player)
		end
	end
	return false
end

local function onTeleportInitFailed(player: Player, result: Enum.TeleportResult, errorMessage: string)
	local entry = pending[player]
	if not entry then
		return
	end
	warn(("[TravelService] teleport of %s failed (%s): %s"):format(player.Name, tostring(result), tostring(errorMessage)))
	entry.Tries += 1
	if entry.Tries > CONFIG.TeleportRetries then
		pending[player] = nil
		entry.GiveUp(player)
		return
	end
	if entry.Fallback then
		entry.Options = entry.Fallback
	end
	task.wait(CONFIG.RetryDelay)
	if player.Parent == nil or pending[player] ~= entry then
		return
	end
	local ok, err = teleportOnce(entry.PlaceId, { player }, entry.Options)
	if not ok then
		warn("[TravelService] retry failed: " .. tostring(err))
		task.spawn(onTeleportInitFailed, player, Enum.TeleportResult.Failure, tostring(err))
	end
end

-- Marks `list` as leaving right away (teleportGroup yields between retries, and a second request must not start
-- another teleport meanwhile) and arms a watchdog: a teleport that went through on the server but never moved the
-- client (and raised no TeleportInitFailed) clears after TELEPORT_WATCHDOG with `stuckText` (and `onStuck`, e.g. to
-- drop the client's teleport screen). Returns the batch id and the giveUp to pass to teleportGroup (it clears the
-- mark, then calls onGiveUp).
local function markLeaving(
	list: { Player },
	placeId: number,
	options: TeleportOptions,
	onGiveUp: (Player) -> (),
	stuckText: string,
	onStuck: ((Player) -> ())?
): (number, (Player) -> ())
	nextBatch += 1
	local batch = nextBatch
	local function giveUp(player: Player)
		local entry = pending[player]
		if entry and entry.Batch == batch then
			pending[player] = nil
		end
		onGiveUp(player)
	end
	for _, player in list do
		pending[player] = { PlaceId = placeId, Options = options, Fallback = nil, Tries = 0, GiveUp = giveUp, Batch = batch }
	end
	task.delay(TELEPORT_WATCHDOG, function()
		for _, player in list do
			local entry = pending[player]
			if entry and entry.Batch == batch then
				pending[player] = nil
				if player.Parent ~= nil then
					message(player, stuckText)
					if onStuck then
						onStuck(player)
					end
				end
			end
		end
	end)
	return batch, giveUp
end

local function unmark(player: Player, batch: number)
	local entry = pending[player]
	if entry and entry.Batch == batch then
		pending[player] = nil
	end
end

-- Waits for every member's save (at most SaveTimeout). Returns the members whose save failed or timed out.
local function saveAll(members: { Player }): { Player }
	if type(PlayerData.SaveAsync) ~= "function" then
		if not warnedNoSaveAsync then
			warnedNoSaveAsync = true
			warn("[TravelService] PlayerDataService:SaveAsync is missing; using SaveNow before teleports (session A)")
		end
		for _, member in members do
			PlayerData:SaveNow(member)
		end
		return {}
	end
	local results: { [Player]: boolean } = {}
	local left = #members
	for _, member in members do
		task.spawn(function()
			local ok, saved = pcall(PlayerData.SaveAsync, PlayerData, member)
			if not ok then
				warn("[TravelService] SaveAsync failed: " .. tostring(saved))
			end
			results[member] = ok and saved == true
			left -= 1
		end)
	end
	local deadline = os.clock() + CONFIG.SaveTimeout
	while left > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
	local failed = {}
	for _, member in members do
		if results[member] ~= true then
			table.insert(failed, member)
		end
	end
	return failed
end

local function makeOptions(data: { [string]: any }, jobId: string?): TeleportOptions
	local options = Instance.new("TeleportOptions")
	if jobId then
		options.ServerInstanceId = jobId
	end
	options:SetTeleportData(data)
	return options
end

-- Zone server population (fill the fullest server first) ------------------------------------------------------------

local POP_PREFIX = "ZonePop_" -- MemoryStore sorted map per zone: JobId -> { N, Max, At }, sortKey = N
local POP_TTL = 90
local POP_REFRESH = 30
local POP_DEBOUNCE = 5
local POP_STALE = 75 -- seconds: older entries are ignored (a server that stopped refreshing)
local POP_SPARE = 2 -- seats kept free on a matched server for Follow and party members
local POP_SCAN = 50

local function popMap(key: string): MemoryStoreSortedMap
	return MemoryStoreService:GetSortedMap(POP_PREFIX .. key)
end

-- The JobId of the fullest live server of zone `key` with room for `size` more players (plus POP_SPARE), or nil.
-- Yields for one MemoryStore read.
local function pickServer(key: string, size: number): string?
	if IS_STUDIO then
		return nil
	end
	local entry = placeEntry(key)
	if not entry or entry.Mode ~= "Zone" or entry.PlaceId == 0 then
		return nil
	end
	local ok, items = pcall(function()
		return popMap(key):GetRangeAsync(Enum.SortDirection.Descending, POP_SCAN)
	end)
	if not ok or type(items) ~= "table" then
		warn("[TravelService] zone population read failed: " .. tostring(items))
		return nil
	end
	local now = os.time()
	for _, item in items :: { any } do
		local value = item.value
		if type(item.key) == "string" and item.key ~= game.JobId and type(value) == "table"
			and type(value.N) == "number" and type(value.Max) == "number" and type(value.At) == "number"
			and now - value.At <= POP_STALE and value.N + size <= value.Max - POP_SPARE then
			return item.key
		end
	end
	return nil
end

local popScheduled = false

local function publishPopulation()
	local count = #Players:GetPlayers()
	local ok, err = pcall(function()
		popMap(placeKey):SetAsync(game.JobId, { N = count, Max = Players.MaxPlayers, At = os.time() }, POP_TTL, count)
	end)
	if not ok then
		warn("[TravelService] zone population write failed: " .. tostring(err))
	end
end

local function schedulePopulation()
	if popScheduled then
		return
	end
	popScheduled = true
	task.delay(POP_DEBOUNCE, function()
		popScheduled = false
		publishPopulation()
	end)
end

local function startPopulation()
	if IS_STUDIO or mode ~= "Zone" then
		return
	end
	task.spawn(function()
		while true do
			publishPopulation()
			task.wait(POP_REFRESH)
		end
	end)
	Players.PlayerAdded:Connect(schedulePopulation)
	Players.PlayerRemoving:Connect(schedulePopulation)
	game:BindToClose(function()
		pcall(function()
			popMap(placeKey):RemoveAsync(game.JobId)
		end)
	end)
end

-- Starts (countdowns and charges) -----------------------------------------------------------------------------------

-- Countdown state for the client. A party also gets it through PartyState; a solo start has only this.
local function notifyCountdown(start: Start, startsAt: number?)
	for _, member in start.Members do
		if member.Parent ~= nil then
			if start.Kind == "Zone" then
				local key = start.PlaceKey :: string
				Net.fire("Notify", member, "Zone", {
					Event = if startsAt then "Countdown" else "CountdownEnded",
					PlaceKey = key,
					Name = placeName(key),
					StartsAt = startsAt,
					Charge = start.PartyId == nil,
					Leader = member == start.Leader,
					Text = "",
				})
			else
				Net.fire("Notify", member, "Dungeon", {
					Event = if startsAt then "Countdown" else "CountdownEnded",
					StartsAt = startsAt,
					Text = "",
				})
			end
		end
	end
end

local function endStart(start: Start)
	if starts[start.Key] == start then
		starts[start.Key] = nil
	end
	for _, member in start.Members do
		if startOf[member] == start then
			startOf[member] = nil
		end
	end
	notifyCountdown(start, nil)
	if start.PartyId and PartySvc then
		PartySvc:SetState(start.PartyId, "Idle")
	end
end

local function cancel(start: Start, text: string)
	if starts[start.Key] ~= start then
		return
	end
	start.Token += 1
	endStart(start)
	messageAll(start.Members, text)
end

local function begin(start: Start)
	starts[start.Key] = start
	for _, member in start.Members do
		startOf[member] = start
	end
end

-- "Name is travelling" for members already in another start or teleport; nil when none is.
local function busyMembers(members: { Player }): string?
	local names = {}
	for _, member in members do
		if startOf[member] ~= nil or pending[member] ~= nil then
			table.insert(names, member.DisplayName)
		end
	end
	return if #names > 0 then table.concat(names, ", ") .. " " .. (if #names == 1 then "is" else "are") .. " already travelling." else nil
end

-- Hub: dungeon entry --------------------------------------------------------------------------------------------

-- Every member blocked, as "Name is ..." lines; nil when all can go.
local function blockers(members: { Player }, dungeonId: string): string?
	local lines = {}
	for _, member in members do
		local why = blocker(member, dungeonId)
		if why then
			table.insert(lines, member.DisplayName .. " " .. why)
		end
	end
	return if #lines > 0 then table.concat(lines, ", ") .. "." else nil
end

local function reserve(placeId: number): (string?, string?)
	for attempt = 1, CONFIG.TeleportRetries do
		local ok, code, privateServerId = pcall(function()
			return TeleportService:ReserveServer(placeId)
		end)
		if ok and type(code) == "string" and type(privateServerId) == "string" then
			return code, privateServerId
		end
		warn(("[TravelService] ReserveServer %d/%d failed: %s"):format(attempt, CONFIG.TeleportRetries, tostring(code)))
		if attempt < CONFIG.TeleportRetries then
			task.wait(1)
		end
	end
	return nil, nil
end

local function writeRunRecord(privateServerId: string, record: { [string]: any })
	local map = MemoryStoreService:GetHashMap(RUN_MAP)
	for attempt = 1, MEMORY_TRIES do
		local ok, err = pcall(function()
			map:SetAsync(privateServerId, record, CONFIG.RunRecordTTL)
		end)
		if ok then
			return
		end
		warn(("[TravelService] run record %d/%d failed: %s"):format(attempt, MEMORY_TRIES, tostring(err)))
		task.wait(0.5)
	end
	-- DungeonService falls back to TeleportData plus arrivals.
end

local function launch(start: Start)
	local dungeonId = start.DungeonId :: string
	local def = (Dungeons :: any)[dungeonId]
	local placeKeyOfDungeon: string = def.Place
	local place = (Places :: any)[placeKeyOfDungeon]
	local placeId: number = place.PlaceId
	local members = start.Members

	local failed = saveAll(members)
	if starts[start.Key] ~= start then
		return
	end
	if #failed > 0 then
		cancel(start, "Saving failed for " .. failed[1].DisplayName .. ". Try again in a moment.")
		return
	end

	if IS_STUDIO and not devFail() then
		print(("[TravelService] Studio: would teleport %s to place %d (%s)"):format(
			HttpService:JSONEncode(userIds(members)),
			placeId,
			dungeonId
		))
		endStart(start)
		messageAll(members, "Dev: the teleport to " .. def.Name .. " is skipped in Studio.")
		return
	end

	local code, privateServerId
	if IS_STUDIO then
		code, privateServerId = "dev", "dev"
	else
		code, privateServerId = reserve(placeId)
	end
	if not code or not privateServerId then
		cancel(start, "Could not open " .. def.Name .. ". Try again in a moment.")
		return
	end

	local runId = HttpService:GenerateGUID(false)
	local ids = userIds(members)
	local record = {
		V = 1,
		RunId = runId,
		DungeonId = dungeonId,
		PartyId = start.PartyId,
		Leader = start.Leader.UserId,
		Members = ids,
		SourcePlaceId = game.PlaceId,
		SourceJobId = game.JobId,
		CreatedAt = os.time(),
	}
	if not IS_STUDIO then
		writeRunRecord(privateServerId, record)
	end

	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	-- Only ids: never items or stats (GDD 13.1). The client can tamper with this; DungeonService trusts the record.
	options:SetTeleportData({
		V = 1,
		RunId = runId,
		DungeonId = dungeonId,
		PartyId = start.PartyId,
		Leader = start.Leader.UserId,
		Members = ids,
		SourceJobId = game.JobId,
	})

	local route = placeKey .. ">" .. placeKeyOfDungeon
	local function giveUp(player: Player)
		track(player, "Transfer_Failed", route, "Dungeon")
		message(player, "Could not reach " .. def.Name .. ". You stay here; try again.")
	end
	messageAll(members, "Entering " .. def.Name .. "...")
	for _, member in members do
		track(member, "Transfer_Started", route, "Dungeon")
	end
	if not teleportGroup(placeId, members, options, nil, giveUp) then
		endStart(start)
		return
	end

	-- Whoever is still here after the watchdog did not make it: free the party again.
	task.delay(TELEPORT_WATCHDOG, function()
		if starts[start.Key] ~= start then
			return
		end
		endStart(start)
		for _, member in members do
			if member.Parent ~= nil then
				pending[member] = nil -- a teleport that silently never happened must not block the next one
			end
		end
	end)
end

local function finishCountdown(start: Start, token: number)
	if starts[start.Key] ~= start or start.Token ~= token or start.Phase ~= "Countdown" then
		return
	end
	-- The party must still be exactly these players.
	if start.PartyId and PartySvc then
		local party = PartySvc:GetParty(start.Leader)
		if not party or party.Id ~= start.PartyId or #party.Members ~= #start.Members then
			cancel(start, "The party changed. Entry cancelled.")
			return
		end
	end
	local why = blockers(start.Members, start.DungeonId :: string)
	if why then
		cancel(start, "Entry cancelled: " .. why)
		return
	end
	start.Phase = "Teleporting"
	if start.PartyId and PartySvc then
		PartySvc:SetState(start.PartyId, "Teleporting", nil, "Dungeon")
	end
	launch(start)
end

local function onDungeonStart(player: Player, dungeonId: string)
	local def = (Dungeons :: any)[dungeonId]
	if type(def) ~= "table" or type((Places :: any)[def.Place]) ~= "table" then
		return
	end
	if startOf[player] then
		message(player, "Already entering.")
		return
	end
	local members: { Player }
	local partyId: string? = nil
	local key: string
	local party = PartySvc and PartySvc:GetParty(player)
	if party then
		if party.Leader ~= player then
			message(player, "Only the party leader can start.")
			return
		end
		if party.State ~= "Idle" then
			message(player, "The party is already entering.")
			return
		end
		members = party.Members
		partyId = party.Id
		key = party.Id
	else
		members = { player }
		key = "solo_" .. tostring(player.UserId)
	end
	if starts[key] then
		return
	end
	local busy = busyMembers(members)
	if busy then
		messageAll(members, "Cannot enter " .. def.Name .. ": " .. busy)
		return
	end
	-- The leader first: the run record and the return trip re-form the party with the first member as leader.
	local ordered = { player }
	for _, member in members do
		if member ~= player then
			table.insert(ordered, member)
		end
	end
	members = ordered
	local why = blockers(members, dungeonId)
	if why then
		messageAll(members, "Cannot enter " .. def.Name .. ": " .. why)
		return
	end

	local start: Start = {
		Key = key,
		Token = 1,
		Kind = "Dungeon",
		DungeonId = dungeonId,
		Members = table.clone(members),
		PartyId = partyId,
		Leader = player,
		Phase = "Countdown",
	}
	begin(start)
	local startsAt = workspace:GetServerTimeNow() + CONFIG.Countdown
	if partyId and PartySvc then
		PartySvc:SetState(partyId, "Starting", startsAt, "Dungeon")
	end
	notifyCountdown(start, startsAt)
	messageAll(members, ("Entering %s in %d s. Stay at the entrance."):format(def.Name, CONFIG.Countdown))
	local token = start.Token
	task.delay(CONFIG.Countdown, function()
		finishCountdown(start, token)
	end)
end

local function onDungeonCancel(player: Player)
	local start = startOf[player]
	if start and start.Kind == "Dungeon" and start.Phase == "Countdown" then
		cancel(start, player.DisplayName .. " cancelled the entry.")
	end
end

local function setupEntrance(instance: Instance)
	local dungeonId = instance:GetAttribute("DungeonId")
	local def = if type(dungeonId) == "string" then (Dungeons :: any)[dungeonId] else nil
	if type(def) ~= "table" then
		warn("[TravelService] DungeonEntrance without a known DungeonId: " .. instance:GetFullName())
		return
	end
	local host: Instance = instance
	if instance:IsA("Model") then
		host = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true) or instance
	end
	if not host:IsA("BasePart") and not host:IsA("Attachment") then
		return
	end
	if host:FindFirstChild("DungeonPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DungeonPrompt"
	prompt.ActionText = "Enter"
	prompt.ObjectText = def.Name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Balance.Interact.Distance
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Interaction", "DungeonEntrance")
	prompt:SetAttribute("DungeonId", dungeonId)
	prompt.Parent = host
end

-- Solo teleports to another Place (Waystone hops, Continue, Follow, joining a server) ------------------------------

-- Saves `player`, then teleports them to `key` (a public server, or `jobId` there). Yields for the save and the first
-- TeleportAsync. Returns (true) once the teleport call went through, or (false, reason) with a player-facing reason;
-- a later client-side failure is reported with a message.
local function teleportSolo(player: Player, key: string, jobId: string?, info: TravelInfo): (boolean, string?)
	local entry = placeEntry(key)
	if not entry or entry.Mode == "Dungeon" then
		return false, "That place can't be reached."
	end
	if mode == "Dungeon" then
		return false, "Leave the dungeon first."
	end
	if player.Parent == nil then
		return false, "You left the game."
	end
	if startOf[player] then
		return false, "You are already on your way somewhere."
	end
	local why = memberBlock(player)
	if why then
		return false, YOU[why]
	end
	local kind = info.Kind or "Waystone"
	if IS_STUDIO and not devFail() then
		print(("[TravelService] Studio: would send %s to %s%s (%s)"):format(
			player.Name,
			key,
			if jobId then " server " .. jobId else "",
			kind
		))
		return false, "Travelling to another place does not work in Studio."
	end
	if entry.PlaceId == 0 then
		return false, "That place can't be reached."
	end

	local teleportData: { [string]: any } = {
		V = 2,
		Kind = kind,
		From = placeKey,
		To = key,
		Waystone = info.Waystone,
		TravelId = info.TravelId,
		Party = info.Party,
		Leader = info.Leader,
		Build = BUILD,
	}
	local options = makeOptions(teleportData, jobId)
	local fallback: TeleportOptions? = if jobId and info.Fallback == "Public" then makeOptions(teleportData, nil) else nil
	local route = placeKey .. ">" .. key
	-- A failure before the teleport call went through is returned as the reason (the caller tells the player);
	-- only a later client-side failure (TeleportInitFailed retries used up) needs its own message.
	local sent = false
	local batch, giveUp = markLeaving({ player }, entry.PlaceId, options, function(who: Player)
		track(who, "Transfer_Failed", route, kind)
		notifyZone(who, { Event = "Failed", PlaceKey = key })
		if sent then
			message(who, "Could not reach " .. placeName(key) .. ". You stay here.")
		end
	end, "The trip to " .. placeName(key) .. " did not go through. Try again.", function(who: Player)
		track(who, "Transfer_Failed", route, kind)
		notifyZone(who, { Event = "Failed", PlaceKey = key })
	end)

	if #saveAll({ player }) > 0 then
		unmark(player, batch)
		return false, "Saving failed. Try again in a moment."
	end
	if player.Parent == nil then
		return false, "You left the game."
	end
	-- Combat or a trade may have started while saving.
	local again = memberBlock(player, true)
	if again then
		unmark(player, batch)
		return false, YOU[again]
	end
	-- A trip into a zone without a target server joins the fullest one with room.
	local label = kind
	if not jobId and entry.Mode == "Zone" then
		local target = pickServer(key, 1)
		if player.Parent == nil then
			unmark(player, batch)
			return false, "You left the game."
		end
		if target then
			options = makeOptions(teleportData, target)
			fallback = makeOptions(teleportData, nil)
			label = kind .. "+Fill"
		end
	end
	notifyZone(player, { Event = "Teleporting", PlaceKey = key, Name = placeName(key) })
	track(player, "Transfer_Started", route, label)
	if not teleportGroup(entry.PlaceId, { player }, options, fallback, giveUp, batch) then
		return false, "Could not reach " .. placeName(key) .. "."
	end
	sent = true
	-- The party drops the player when they leave the server (PlayerRemoving); a failed trip keeps them in it.
	return true, nil
end

-- Portals ----------------------------------------------------------------------------------------------------------

local function portalHosts(key: string): { BasePart }
	local list = {}
	for _, instance in CollectionService:GetTagged(PORTAL_TAG) do
		if instance:GetAttribute("Place") == key then
			local host = hostPart(instance)
			if host then
				table.insert(list, host)
			end
		end
	end
	return list
end

local function nearestPortal(player: Player, key: string, range: number): BasePart?
	for _, host in portalHosts(key) do
		if distanceTo(player, host) <= range then
			return host
		end
	end
	return nil
end

local function portalUsed(player: Player, key: string): boolean
	local counters = if type(PlayerData.GetCounters) == "function" then PlayerData:GetCounters(player) else nil
	return type(counters) == "table" and (tonumber(counters["Portal_" .. key]) or 0) > 0
end

local function markPortalUsed(player: Player, key: string)
	local counters = if type(PlayerData.GetCounters) == "function" then PlayerData:GetCounters(player) else nil
	if type(counters) == "table" then
		counters["Portal_" .. key] = (tonumber(counters["Portal_" .. key]) or 0) + 1
	end
end

-- Sends the start's `going` players through the portal: save, one TeleportAsync, Follow offers for `left`.
local function launchZone(start: Start, going: { Player }, left: { Player })
	local key = start.PlaceKey :: string
	local entry = placeEntry(key)
	if not entry or not reachable(key) then
		cancel(start, "That gate is closed.")
		return
	end
	-- Members staying behind are free right away: their bar ends and they can Follow or travel on their own.
	local function release(list: { Player })
		for _, member in list do
			if startOf[member] == start then
				startOf[member] = nil
			end
			notifyZone(member, { Event = "CountdownEnded", PlaceKey = key })
		end
	end
	release(left)
	local failed = saveAll(going)
	if starts[start.Key] ~= start then
		return
	end
	if #failed > 0 then
		if table.find(failed, start.Leader) then
			cancel(start, "Saving failed for " .. start.Leader.DisplayName .. ". Try again in a moment.")
			return
		end
		-- Members whose save failed stay behind and can Follow.
		for _, member in failed do
			table.remove(going, table.find(going, member) :: number)
			table.insert(left, member)
			message(member, "Saving failed, so you stay here. You can follow in a moment.")
		end
		release(failed)
	end
	-- Someone may have left the game while saving.
	for i = #going, 1, -1 do
		if going[i].Parent == nil then
			table.remove(going, i)
		end
	end

	local travelId = HttpService:GenerateGUID(false)
	local partyList: { number }? = nil
	if start.PartyId then
		-- The leader first: PartyService re-forms the party on arrival with the first ready member as leader.
		partyList = { start.Leader.UserId }
		for _, member in start.Members do
			if member ~= start.Leader and member.Parent ~= nil then
				table.insert(partyList :: { number }, member.UserId)
			end
		end
	end
	local kind = if start.PartyId then "PartyPortal" else "Portal"
	local route = placeKey .. ">" .. key
	local name = placeName(key)

	local function offerFollow()
		if #left == 0 or not start.PartyId then
			return
		end
		local allowed = {}
		for _, member in left do
			allowed[member.UserId] = true
		end
		local window = zoneNum("FollowWindow")
		follows[travelId] = {
			PlaceKey = key,
			Allowed = allowed,
			Party = partyList,
			Leader = start.Leader.UserId,
			LeaderName = start.Leader.DisplayName,
			ExpiresAt = os.clock() + window,
		}
		task.delay(window + 5, function()
			follows[travelId] = nil
		end)
		for _, member in left do
			notifyZone(member, {
				Event = "PartyLeft",
				PlaceKey = key,
				Name = name,
				TravelId = travelId,
				ExpiresIn = window,
				LeaderName = start.Leader.DisplayName,
			})
		end
	end

	for _, player in going do
		markPortalUsed(player, key)
	end

	if IS_STUDIO and not devFail() then
		print(("[TravelService] Studio: would send %s through the portal to %s (%s)"):format(
			HttpService:JSONEncode(userIds(going)),
			key,
			kind
		))
		endStart(start)
		messageAll(going, "Dev: the trip to " .. name .. " is skipped in Studio.")
		offerFollow() -- lets the Follow card be tested
		return
	end
	if entry.PlaceId == 0 then
		cancel(start, "That gate is closed.")
		return
	end

	local teleportData: { [string]: any } = {
		V = 2,
		Kind = kind,
		From = placeKey,
		To = key,
		TravelId = travelId,
		Party = partyList,
		Leader = if start.PartyId then start.Leader.UserId else nil,
		Build = BUILD,
	}
	local options = makeOptions(teleportData, nil)
	local fallback: TeleportOptions? = nil
	local label = kind
	-- A solo traveller joins the fullest zone server with room; a party stays one public-server group.
	if not start.PartyId and entry.Mode == "Zone" then
		local target = pickServer(key, #going)
		if starts[start.Key] ~= start then
			return
		end
		if target then
			options = makeOptions(teleportData, target)
			fallback = makeOptions(teleportData, nil)
			label = kind .. "+Fill"
		end
	end
	local batch, giveUp = markLeaving(going, entry.PlaceId, options, function(player: Player)
		track(player, "Transfer_Failed", route, kind)
		notifyZone(player, { Event = "Failed", PlaceKey = key })
		message(player, "Could not reach " .. name .. ". You stay here; try again.")
	end, "The trip to " .. name .. " did not go through. Try again.", function(player: Player)
		track(player, "Transfer_Failed", route, kind)
		notifyZone(player, { Event = "Failed", PlaceKey = key })
	end)
	for _, player in going do
		notifyZone(player, { Event = "Teleporting", PlaceKey = key, Name = name })
		track(player, "Transfer_Started", route, label)
	end
	if not teleportGroup(entry.PlaceId, going, options, fallback, giveUp, batch) then
		endStart(start)
		return
	end
	offerFollow()
	-- Free the start once everyone has gone (or after the watchdog).
	task.spawn(function()
		local deadline = os.clock() + TELEPORT_WATCHDOG
		while os.clock() < deadline do
			task.wait(1)
			if starts[start.Key] ~= start then
				return
			end
			local here = false
			for _, player in going do
				if player.Parent ~= nil then
					here = true
					break
				end
			end
			if not here then
				break
			end
		end
		if starts[start.Key] == start then
			endStart(start)
		end
	end)
end

local function startCharge(player: Player, key: string, portal: BasePart, leaveParty: boolean)
	local start: Start = {
		Key = "solo_" .. tostring(player.UserId),
		Token = 1,
		Kind = "Zone",
		PlaceKey = key,
		Portal = portal,
		LeaveParty = leaveParty,
		Members = { player },
		Leader = player,
		Phase = "Countdown",
	}
	if starts[start.Key] then
		return
	end
	begin(start)
	local charge = zoneNum("ChargeTime")
	notifyCountdown(start, workspace:GetServerTimeNow() + charge)
	local token = start.Token
	local range = zoneNum("PortalRange") + RANGE_GRACE
	task.spawn(function()
		local deadline = os.clock() + charge
		while os.clock() < deadline do
			task.wait(CHARGE_STEP)
			if starts[start.Key] ~= start or start.Token ~= token then
				return
			end
			if memberBlock(player) or distanceTo(player, portal) > range then
				cancel(start, "Travel cancelled.")
				return
			end
		end
		start.Phase = "Teleporting"
		launchZone(start, { player }, {})
	end)
end

local function finishZoneCountdown(start: Start, token: number)
	if starts[start.Key] ~= start or start.Token ~= token or start.Phase ~= "Countdown" then
		return
	end
	local leader = start.Leader
	local portal = start.Portal :: BasePart
	local why = memberBlock(leader)
	if why then
		cancel(start, "Travel cancelled: " .. leader.DisplayName .. " " .. THIRD[why] .. ".")
		return
	end
	if distanceTo(leader, portal) > zoneNum("PortalRange") + RANGE_GRACE then
		cancel(start, "Travel cancelled: " .. leader.DisplayName .. " left the gate.")
		return
	end
	local going, left = { leader }, {}
	local radius = zoneNum("GatherRadius")
	for _, member in start.Members do
		if member ~= leader and member.Parent ~= nil then
			if memberBlock(member) == nil and distanceTo(member, portal) <= radius then
				table.insert(going, member)
			else
				table.insert(left, member)
			end
		end
	end
	start.Phase = "Teleporting"
	if start.PartyId and PartySvc then
		PartySvc:SetState(start.PartyId, "Teleporting", nil, "Zone")
	end
	launchZone(start, going, left)
end

local function startZoneParty(leader: Player, party: any, key: string, portal: BasePart)
	local busy = busyMembers(party.Members)
	if busy then
		message(leader, busy)
		return
	end
	local countdown = zoneNum("Countdown")
	local start: Start = {
		Key = party.Id,
		Token = 1,
		Kind = "Zone",
		PlaceKey = key,
		Portal = portal,
		Members = table.clone(party.Members),
		PartyId = party.Id,
		Leader = leader,
		Phase = "Countdown",
	}
	if starts[start.Key] then
		return
	end
	begin(start)
	local startsAt = workspace:GetServerTimeNow() + countdown
	if PartySvc then
		PartySvc:SetState(party.Id, "Starting", startsAt, "Zone")
	end
	notifyCountdown(start, startsAt)
	messageAll(start.Members, ("Travelling to %s in %d s. Gather at the gate."):format(placeName(key), countdown))
	local token = start.Token
	task.delay(countdown, function()
		finishZoneCountdown(start, token)
	end)
end

-- The portal prompt (confirmed = false) or ZoneTravel(placeKey, true) after a Confirm.
local function onPortal(player: Player, key: string, confirmed: boolean)
	local entry = placeEntry(key)
	if not entry or not reachable(key) then
		return
	end
	local current = startOf[player]
	if current then
		message(player, if current.Kind == "Zone" then "You are already travelling." else "You are entering a dungeon.")
		return
	end
	local why = memberBlock(player)
	if why then
		message(player, YOU[why])
		return
	end
	local portal = nearestPortal(player, key, zoneNum("PortalRange") + RANGE_GRACE)
	if not portal then
		message(player, "Stand at the gate to travel.")
		return
	end
	local data = PlayerData:Get(player)
	local needed = entry.RequiresQuest
	if type(needed) == "string" and not questDone(data, needed) then
		local quest = (Quests :: any)[needed]
		local questName = if type(quest) == "table" and type(quest.Name) == "string" then quest.Name else needed
		message(player, ("The gate is sealed. Finish \"%s\" first."):format(questName))
		return
	end
	local party = PartySvc and PartySvc:GetParty(player)
	local isLeader = party ~= nil and party.Leader == player
	if party and party.State ~= "Idle" then
		message(player, "Your party is busy.")
		return
	end

	-- Confirm only when it matters (I-zones-spec §8.1). Without the ZoneTravel remote nobody could answer it.
	if not confirmed and hasRemote("ZoneTravel") then
		local reasons = {}
		if isLeader then
			table.insert(reasons, "Party")
		elseif party then
			table.insert(reasons, "LeaveParty")
		end
		local levels = entry.Levels
		local level = tonumber(data.Level) or 1
		if type(levels) == "table" and type(levels[1]) == "number" and level < levels[1] then
			table.insert(reasons, "LowLevel")
		end
		if not portalUsed(player, key) then
			table.insert(reasons, "FirstUse")
		end
		if #reasons > 0 then
			local members = {}
			if isLeader then
				for _, member in party.Members do
					table.insert(members, {
						UserId = member.UserId,
						Name = member.DisplayName,
						Near = distanceTo(member, portal) <= zoneNum("GatherRadius"),
					})
				end
			end
			notifyZone(player, {
				Event = "Confirm",
				PlaceKey = key,
				Name = entry.Name,
				Levels = levels,
				DeepLevels = entry.DeepLevels,
				Reasons = reasons,
				Members = members,
			})
			return
		end
	end

	if isLeader then
		startZoneParty(player, party, key, portal)
	else
		startCharge(player, key, portal, party ~= nil)
	end
end

local function onZoneCancel(player: Player)
	local start = startOf[player]
	if start and start.Kind == "Zone" and start.Phase == "Countdown" then
		cancel(start, if start.PartyId then player.DisplayName .. " cancelled the trip." else "Travel cancelled.")
	end
end

local function setupPortal(instance: Instance)
	local key = instance:GetAttribute("Place")
	if not placeEntry(key) then
		warn("[TravelService] ZonePortal without a known Place: " .. instance:GetFullName())
		return
	end
	local open = reachable(key)
	instance:SetAttribute("Open", open)
	local host = hostPart(instance)
	if not host then
		return
	end
	local existing = host:FindFirstChild(PORTAL_PROMPT)
	if not open then
		-- No label, no prompt: a closed portal is just decor (owner rule: nothing "coming soon").
		if existing then
			existing:Destroy()
		end
		return
	end
	if existing then
		return
	end
	local entry = placeEntry(key) :: { [string]: any }
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PORTAL_PROMPT
	prompt.ActionText = "Travel"
	prompt.ObjectText = entry.Name or key
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = zoneNum("PortalRange")
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Interaction", "ZonePortal")
	prompt:SetAttribute("Place", key)
	prompt.Parent = host
	prompt.Triggered:Connect(function(player: Player)
		task.spawn(onPortal, player, key :: string, false)
	end)
end

local function setupAllPortals()
	for _, instance in CollectionService:GetTagged(PORTAL_TAG) do
		setupPortal(instance)
	end
end

-- Follow -----------------------------------------------------------------------------------------------------------

local function publishTravel(travelId: string)
	if published[travelId] or IS_STUDIO then
		return
	end
	published[travelId] = true
	task.delay(TRAVEL_TTL, function()
		published[travelId] = nil
	end)
	task.spawn(function()
		local map = MemoryStoreService:GetHashMap(TRAVEL_MAP)
		for attempt = 1, MEMORY_TRIES do
			local ok, err = pcall(function()
				map:SetAsync(travelId, { PlaceId = game.PlaceId, JobId = game.JobId }, TRAVEL_TTL)
			end)
			if ok then
				return
			end
			warn(("[TravelService] travel record %d/%d failed: %s"):format(attempt, MEMORY_TRIES, tostring(err)))
			task.wait(0.5)
		end
	end)
end

local function readTravel(travelId: string): (number?, string?)
	local map = MemoryStoreService:GetHashMap(TRAVEL_MAP)
	for attempt = 1, FOLLOW_TRIES do
		local ok, value = pcall(function()
			return map:GetAsync(travelId)
		end)
		if ok and type(value) == "table" and type(value.PlaceId) == "number" and type(value.JobId) == "string" then
			return value.PlaceId, value.JobId
		end
		if attempt < FOLLOW_TRIES then
			task.wait(2)
		end
	end
	return nil, nil
end

local function onZoneFollow(player: Player, travelId: string)
	local follow = follows[travelId]
	if not follow or not follow.Allowed[player.UserId] then
		message(player, "There is no one to follow.")
		return
	end
	if os.clock() > follow.ExpiresAt then
		follows[travelId] = nil
		message(player, "Too late to follow. Use the gate.")
		return
	end
	if following[player] then
		return
	end
	following[player] = true
	local ok, reason
	if IS_STUDIO and not devFail() then
		print(("[TravelService] Studio: %s would follow %s to %s"):format(player.Name, travelId, follow.PlaceKey))
		ok, reason = false, "Following does not work in Studio."
	else
		local placeId, jobId = readTravel(travelId)
		if not jobId then
			ok, reason = false, "Could not find your party's server. Use the gate."
		else
			ok, reason = TravelService:JoinPlaceServer(player, keyForPlaceId(placeId) or follow.PlaceKey, jobId :: string, {
				Kind = "Follow",
				TravelId = travelId,
				Party = follow.Party,
				Leader = follow.Leader,
			})
		end
	end
	following[player] = nil
	if ok then
		follow.Allowed[player.UserId] = nil
		return
	end
	message(player, reason or "Could not follow your party.")
	-- The card closed when it was pressed: offer it again while the window lasts.
	local remaining = follow.ExpiresAt - os.clock()
	if follows[travelId] == follow and remaining > 5 then
		notifyZone(player, {
			Event = "PartyLeft",
			PlaceKey = follow.PlaceKey,
			Name = placeName(follow.PlaceKey),
			TravelId = travelId,
			ExpiresIn = math.floor(remaining),
			LeaderName = follow.LeaderName,
		})
	end
end

-- Arrivals, LastZone, Continue ---------------------------------------------------------------------------------------

local function readArrival(player: Player): Arrival?
	if IS_STUDIO then
		local devFrom = workspace:GetAttribute("DevArrivalFrom")
		if placeEntry(devFrom) then
			return { Kind = "Portal", From = devFrom :: string }
		end
	end
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return nil
	end
	local tp = joinData.TeleportData
	if joinData.SourcePlaceId == nil and type(tp) ~= "table" then
		return nil -- a normal join
	end
	-- SourcePlaceId comes from Roblox; TeleportData only fills in what it can't say.
	local arrival: Arrival = { Kind = "Join", From = keyForPlaceId(joinData.SourcePlaceId) }
	if type(tp) == "table" then
		if tp.V == 2 then
			if type(tp.Kind) == "string" and ARRIVAL_KINDS[tp.Kind] then
				arrival.Kind = tp.Kind
			end
			if arrival.From == nil and placeEntry(tp.From) then
				arrival.From = tp.From
			end
			if type(tp.Waystone) == "string" and #tp.Waystone <= 40 then
				arrival.Waystone = tp.Waystone
			end
			if type(tp.TravelId) == "string" and #tp.TravelId <= 64 then
				arrival.TravelId = tp.TravelId
			end
			if type(tp.Build) == "string" and #tp.Build <= 64 then
				arrival.Build = tp.Build
			end
		elseif tp.V == 1 then
			arrival.Kind = if type(tp.RunId) == "string" then "Dungeon" elseif tp.ReturnFrom ~= nil then "Return" else "Join"
		end
	end
	return arrival
end

local function travelState(player: Player): { [string]: any }?
	local data = PlayerData:Get(player)
	if type(data) ~= "table" then
		return nil
	end
	-- Profile v6 (A) adds Travel = { LastZone = "" }; until then it is created here.
	if type(data.Travel) ~= "table" then
		data.Travel = { LastZone = "" }
	end
	return data.Travel
end

local function setLastZone(player: Player, key: string)
	local state = travelState(player)
	if state then
		state.LastZone = key
	end
end

local function offerContinue(player: Player)
	if not hasRemote("ZoneContinue") then
		return
	end
	local state = travelState(player)
	local key = state and state.LastZone
	if type(key) ~= "string" or key == "" then
		return
	end
	local entry = placeEntry(key)
	if not entry or entry.Mode ~= "Zone" or not reachable(key) then
		return
	end
	local window = zoneNum("ContinueWindow")
	continueOffers[player] = os.clock() + window
	notifyZone(player, { Event = "Continue", PlaceKey = key, Name = entry.Name, ExpiresIn = window })
end

local function onZoneContinue(player: Player, accept: boolean)
	local expires = continueOffers[player]
	continueOffers[player] = nil
	if not expires or os.clock() > expires then
		return
	end
	local state = travelState(player)
	local key = state and state.LastZone
	if type(key) ~= "string" or key == "" then
		return
	end
	if not accept then
		setLastZone(player, "")
		return
	end
	local ok, reason = TravelService:TeleportToPlace(player, key, { Kind = "Continue" })
	if not ok then
		message(player, reason or ("Could not reach " .. placeName(key) .. "."))
	end
end

local function onLoaded(player: Player)
	loaded[player] = true
	local arrival = arrivals[player]
	if arrival then
		local route = (arrival.From or "?") .. ">" .. placeKey
		track(player, "Transfer_Arrived", route, arrival.Kind)
		if BUILD and arrival.Build and arrival.Build ~= BUILD then
			warn(("[TravelService] build mismatch: %s arrived from build %s, this server is %s"):format(
				player.Name,
				arrival.Build,
				BUILD
			))
			track(player, "Transfer_BuildMismatch", arrival.Build .. ">" .. BUILD, arrival.Kind)
		end
		if arrival.TravelId and FOLLOWABLE[arrival.Kind] then
			publishTravel(arrival.TravelId)
		end
		if arrival.Kind == "Waystone" and arrival.Waystone then
			local waystones = Registry.WaystoneService
			if waystones and type(waystones.OnHopArrival) == "function" then
				local ok, err = pcall(waystones.OnHopArrival, waystones, player, arrival.Waystone)
				if not ok then
					warn("[TravelService] OnHopArrival failed: " .. tostring(err))
				end
			end
		end
	end
	if mode == "Zone" then
		setLastZone(player, placeKey)
	elseif mode == "Hub" then
		if arrival then
			setLastZone(player, "") -- came back to the hub on purpose
		else
			offerContinue(player)
		end
	end
end

local function arrivalPart(from: string): BasePart?
	for _, instance in CollectionService:GetTagged(ARRIVAL_TAG) do
		if instance:GetAttribute("From") == from then
			local host = hostPart(instance)
			if host then
				return host
			end
		end
	end
	return nil
end

-- Standing on the part's top face, facing its front (flattened).
local function standOn(part: BasePart): CFrame
	local top = (part.CFrame * CFrame.new(0, part.Size.Y / 2 + ROOT_HEIGHT, 0)).Position
	local look = part.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		return CFrame.new(top)
	end
	return CFrame.lookAt(top, top + flat.Unit)
end

-- Public API ---------------------------------------------------------------------------------------------------------

-- Saves `player`, then sends them to a public server of `placeKey` (Waystone hops: info.Waystone; Continue).
function TravelService:TeleportToPlace(player: Player, key: string, info: TravelInfo?): (boolean, string?)
	local travel = info or { Kind = "Waystone" }
	local ok, reason
	if not reachable(key) then
		ok, reason = false, "That place can't be reached."
	else
		ok, reason = teleportSolo(player, key, nil, travel)
	end
	-- WaystoneService (A) relies on TravelService to tell the player why a hop did not go.
	if not ok and travel.Kind == "Waystone" then
		message(player, reason or ("Could not reach " .. placeName(key) .. "."))
	end
	return ok, reason
end

-- Saves `player`, then sends them to the server `jobId` of `placeKey` (Follow, guild "Join their server", world boss
-- "Go"). No public-server fallback: if that server is full or gone, the player stays here.
function TravelService:JoinPlaceServer(player: Player, key: string, jobId: string, info: TravelInfo?): (boolean, string?)
	local entry = placeEntry(key)
	if not entry or entry.Mode == "Dungeon" then
		return false, "That server is not available."
	end
	if type(jobId) ~= "string" or jobId == "" or #jobId > 64 then
		return false, "That server is not available."
	end
	if key == placeKey and jobId == game.JobId then
		return false, "You are already on that server."
	end
	return teleportSolo(player, key, jobId, info or { Kind = "Join" })
end

-- Slice 8 shorthand: a Greenhaven server.
function TravelService:JoinServer(player: Player, jobId: string): (boolean, string?)
	return self:JoinPlaceServer(player, "Greenhaven", jobId, { Kind = "Join" })
end

-- This session's validated arrival (nil for a normal join).
function TravelService:GetArrival(player: Player): Arrival?
	return arrivals[player]
end

-- Where this session starts: ZoneArrival for the source Place, then "*" (a hub player who has not finished the
-- tutorial quest gets "Tutorial" first). nil when the map has none of them.
function TravelService:GetEntranceCFrame(player: Player): CFrame?
	local order = {}
	local arrival = arrivals[player]
	if IS_STUDIO then
		table.insert(order, "DevStart") -- test start pad; no Places key matches it, so a live server never uses it
	end
	if arrival and arrival.From then
		table.insert(order, arrival.From)
	end
	if mode == "Hub" and not arrival and not questDone(PlayerData:Get(player), tutorialQuest()) then
		table.insert(order, "Tutorial")
	end
	table.insert(order, "*")
	for _, from in order do
		local part = arrivalPart(from)
		if part then
			return standOn(part)
		end
	end
	return nil
end

-- The first spawn of a session only (later calls return nil): a Waystone hop lands at that stone (attuned, in this
-- Place), a Continue uses the normal respawn rule (nil), everything else lands at the entrance.
function TravelService:TakeSessionSpawn(player: Player): CFrame?
	if sessionSpawned[player] or mode == "Dungeon" then
		return nil
	end
	sessionSpawned[player] = true
	local arrival = arrivals[player]
	if arrival and arrival.Kind == "Continue" then
		return nil
	end
	if arrival and arrival.Kind == "Waystone" and arrival.Waystone then
		local id = arrival.Waystone :: string
		local def = (Waystones :: any)[id]
		local data = PlayerData:Get(player)
		local active = type(data) == "table" and type(data.Waystones) == "table" and type(data.Waystones.Active) == "table"
			and data.Waystones.Active[id] == true
		local stonePlace = if type(def) == "table" then (def.Place or "Greenhaven") else nil
		local waystones = Registry.WaystoneService
		if active and stonePlace == placeKey and waystones and type(waystones.GetArrivalCFrame) == "function" then
			local ok, spot = pcall(waystones.GetArrivalCFrame, waystones, id)
			if ok and typeof(spot) == "CFrame" then
				return spot
			end
		end
	end
	return self:GetEntranceCFrame(player)
end

function TravelService:IsTeleporting(player: Player): boolean
	return pending[player] ~= nil
end

-- True during a start that includes `player` (a dungeon countdown, a portal charge or countdown, saving, teleport).
-- PartyService uses it to refuse invites around a solo start, which has no party state of its own.
function TravelService:IsStarting(player: Player): boolean
	return startOf[player] ~= nil
end

-- Studio dev hook (execute_luau): sets the profile's LastZone, e.g. to test the Continue offer on the next join.
function TravelService:DevSetLastZone(player: Player, key: string)
	setLastZone(player, key)
end

-- Dungeon: return to Greenhaven ------------------------------------------------------------------------------------

export type ReturnInfo = { RunId: string?, SourceJobId: string?, Party: { number }? }

-- Sends `players` back to Greenhaven together: the source server first, then any public server. TeleportData lets
-- PartyService on Greenhaven re-form the party. A player who cannot leave after TeleportRetries tries is kicked.
function TravelService:ReturnToHub(players: { Player }, info: ReturnInfo?)
	local hubId = Places.Greenhaven.PlaceId
	local list = {}
	for _, player in players do
		if player.Parent ~= nil and pending[player] == nil then
			table.insert(list, player)
		end
	end
	if #list == 0 then
		return
	end
	if IS_STUDIO and not devFail() then
		print(("[TravelService] Studio: would return %s to Greenhaven (%d)"):format(HttpService:JSONEncode(userIds(list)), hubId))
		messageAll(list, "Dev: the return to Greenhaven is skipped in Studio.")
		return
	end

	-- v2 for the arrival (Kind, From); ReturnFrom keeps a not-yet-updated Greenhaven re-forming the party.
	local teleportData: { [string]: any } = { V = 2, Kind = "Return", From = placeKey, To = "Greenhaven", Build = BUILD }
	if info and info.RunId and info.Party and #info.Party >= 2 then
		teleportData.TravelId = info.RunId
		teleportData.ReturnFrom = info.RunId
		teleportData.Party = info.Party
	end
	local fallback = makeOptions(teleportData, nil)
	local primary = fallback
	if info and type(info.SourceJobId) == "string" and info.SourceJobId ~= "" then
		primary = makeOptions(teleportData, info.SourceJobId)
	end
	local route = placeKey .. ">Greenhaven"
	local batch, giveUp = markLeaving(list, hubId, primary, function(player: Player)
		track(player, "Transfer_Failed", route, "Return")
		if player.Parent ~= nil then
			player:Kick(KICK_RETURN_FAILED)
		end
	end, "Returning to Greenhaven did not go through. Press Leave to try again.")
	for _, player in list do
		track(player, "Transfer_Started", route, "Return")
	end
	task.spawn(teleportGroup, hubId, list, primary, if primary ~= fallback then fallback else nil, giveUp, batch)
end

-- Sends one player back to Greenhaven with a message (non-members, a public dungeon server).
function TravelService:SendToHub(player: Player, text: string?)
	if text then
		message(player, text)
	end
	self:ReturnToHub({ player }, nil)
end

-- Service lifecycle ------------------------------------------------------------------------------------------------

function TravelService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	CombatSvc = registry.CombatService
	PartySvc = registry.PartyService
	Registry = registry
end

local function onPlayerAdded(player: Player)
	local arrival = readArrival(player)
	if arrival then
		arrivals[player] = arrival
	end
end

function TravelService:Start()
	TeleportService.TeleportInitFailed:Connect(function(player, result, errorMessage)
		task.spawn(onTeleportInitFailed, player, result, errorMessage)
	end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		if not arrivals[player] then
			onPlayerAdded(player)
		end
	end
	if PlayerData.Loaded then
		PlayerData.Loaded:Connect(function(player: Player)
			task.spawn(onLoaded, player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		local arrival = arrivals[player]
		if arrival and not loaded[player] then
			track(player, "Transfer_LeftDuringLoad", (arrival.From or "?") .. ">" .. placeKey, arrival.Kind)
		end
		pending[player] = nil
		arrivals[player] = nil
		loaded[player] = nil
		sessionSpawned[player] = nil
		continueOffers[player] = nil
		following[player] = nil
		local start = startOf[player]
		if start then
			startOf[player] = nil
			if start.Phase == "Countdown" then
				cancel(start, player.DisplayName .. " left. " .. (if start.Kind == "Zone" then "Trip" else "Entry") .. " cancelled.")
			end
		end
	end)

	if mode ~= "Hub" and mode ~= "Zone" then
		return
	end

	startPopulation()

	if PartySvc then
		PartySvc.Changed:Connect(function(partyId: string, _reason: string)
			local start = starts[partyId]
			if start and start.Phase == "Countdown" then
				cancel(start, "The party changed. " .. (if start.Kind == "Zone" then "Trip" else "Entry") .. " cancelled.")
			end
		end)
	end

	-- Portals (hub gates and the zones' way back).
	setupAllPortals()
	CollectionService:GetInstanceAddedSignal(PORTAL_TAG):Connect(setupPortal)
	if IS_STUDIO then
		workspace:GetAttributeChangedSignal("DevPortalsOpen"):Connect(setupAllPortals)
	end
	if hasRemote("ZoneTravel") then
		Net.on("ZoneTravel", function(player: Player, key: string, confirmed: boolean?)
			task.spawn(onPortal, player, key, confirmed == true)
		end)
	end
	if hasRemote("ZoneCancel") then
		Net.on("ZoneCancel", onZoneCancel)
	end
	if hasRemote("ZoneFollow") then
		Net.on("ZoneFollow", function(player: Player, travelId: string)
			task.spawn(onZoneFollow, player, travelId)
		end)
	end
	if not hasRemote("ZoneTravel") then
		warn("[TravelService] Zone remotes are not in Net/Definitions yet: portals skip the confirm step")
	end

	if mode ~= "Hub" then
		return
	end

	if hasRemote("ZoneContinue") then
		Net.on("ZoneContinue", onZoneContinue)
	end
	Net.on("DungeonStart", onDungeonStart)
	Net.on("DungeonCancel", onDungeonCancel)
	for _, instance in CollectionService:GetTagged(ENTRANCE_TAG) do
		setupEntrance(instance)
	end
	CollectionService:GetInstanceAddedSignal(ENTRANCE_TAG):Connect(setupEntrance)
end

return TravelService
