--!strict
-- Hero origins: the Awakening draw, Fate Tokens, pity and the Origin Book (PLAN-1.0 "Hero"; design: E-quests.md
-- "Hero origin and the first 10 minutes" + its own-avatar update and approval; data: Data/Origins). Session A.
-- Fully server-side: the client only asks to draw and says which result it keeps. The origin's combat passive and
-- Origin skill belong to CombatService (B), which reads OriginService:GetOrigin(player).
--
-- Profile (v10) Origin = { Id, Variant, Book, Tokens, Draws, Pity = { Rare, Epic, Legendary }, Pending, Granted }:
--   Id ""          not awakened yet. The first OriginDraw at the obelisk rolls Draw.CreationDraws origins into
--                  Pending; OriginChoose(i) keeps Pending[i] (any of them; "Skip" on the client sends 1).
--   later draws    OriginDraw at the obelisk spends a Fate Token and rolls one origin. The same origin you have is
--                  kept at once (a Book count, maybe a colour variant); a different one waits in Pending for
--                  OriginChoose(1) "Take new" or OriginChoose(0) "Keep mine". Pending survives a disconnect, so a
--                  rejoin can never re-roll, and a new draw waits until Pending is answered.
--   Pity           draws since the last Rare+ / Epic+ / Legendary. The draw that would reach Draw.Pity[rank] is forced
--                  to that rank or better, picked by Weight among those origins.
--   Book[id]       times drawn; Draw.VariantAt[k] draws of your current origin unlock colour variant k
--                  (OriginSetVariant).
--   Tokens         0..Draw.MaxTokens. Granted[key] = true once a token source has paid (GrantToken). A source that
--                  pays while the player is at the cap is not marked: the derived ones (levels, quests, login day 7)
--                  pay later, a weekly one on the next qualifying event of that week.
-- Players see the tokens as "Awakening tokens" (E-Opening-Texts.md); code and data say Fate Token.
-- Tokens are earned by play only and are never sold, traded or bought with Robux, Gems or Gold (GDD 21.1).
-- Remotes (guarded until defined): OriginDraw(), OriginChoose(index), OriginSetVariant(variant). Results are the
-- replicated "Origin" key; Notify "OriginDrawn" { Ids, Forced } after a draw, "FateToken" { Tokens, Key } on a grant.
-- GameEvents "Origin" (originId) whenever an origin is confirmed (the quest objective; E).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local NetDefinitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions")) :: any
local Origins = require(Shared:WaitForChild("Data"):WaitForChild("Origins")) :: any
local WorldBosses = require(Shared:WaitForChild("Data"):WaitForChild("WorldBosses")) :: any
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local OriginService = {}

local PlayerDataService: any
local CharacterService: any -- re-applies the origin passives it owns (max health, walk speed) on a change

local DRAW = Origins.Draw
local MAX_TOKENS: number = DRAW.MaxTokens or 5
local CREATION_DRAWS: number = DRAW.CreationDraws or 3
local MAX_PENDING = 3
local OBELISK_AREA = "area_obelisk" -- a QuestArea part (H); draws happen inside it or within OBELISK_REACH of it
local OBELISK_REACH = 12
local AREA_TAG = "QuestArea"
local WEEK_SECONDS = 604800
local WEEKLY_DUNGEON = "ancient_ruins" -- the dungeon whose clear counts for the weekly token
local SYNC_INTERVAL = 15 -- seconds between checks of the derived token sources (levels, quests, login day)

-- Pity counters, lowest first, with the rank a draw needs to reset them.
local PITY_RANKS = { { Name = "Rare", Rank = 1 }, { Name = "Epic", Rank = 2 }, { Name = "Legendary", Rank = 3 } }

local MSG_FAR = "Draws happen at the obelisk in Greenhaven."
local MSG_NO_TOKEN = "You have no Awakening token."
local MSG_ANSWER_FIRST = "Choose what to keep from your last draw first."
local MSG_TOKEN_CAP = "You hold %d tokens. Use one at the obelisk."
local MSG_VARIANT = "Your %s trait has a new colour variant."

local random = Random.new()
local busy: { [Player]: boolean } = {} -- a draw or choice is being applied (they never yield, this is a guard)

-- Helpers ------------------------------------------------------------------------------------

local function notify(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

local function rankOf(id: string): number
	local def = Origins.List[id]
	return if def then (Origins.RarityRank[def.Rarity] or 0) else 0
end

local function isOrigin(id: any): boolean
	return type(id) == "string" and Origins.List[id] ~= nil
end

local function whole(value: any, low: number, high: number): number
	local n = tonumber(value) or low
	if n ~= n then
		n = low
	end
	return math.clamp(math.floor(n), low, high)
end

-- Repairs the Origin table to its v10 shape and E's rules (tokens 0..cap, pity >= 0, Pending <= 3 known ids).
local function originOf(data: any): any
	if type(data.Origin) ~= "table" then
		data.Origin = {}
	end
	local origin = data.Origin
	if not isOrigin(origin.Id) then
		origin.Id = ""
	end
	origin.Tokens = whole(origin.Tokens, 0, MAX_TOKENS)
	origin.Draws = whole(origin.Draws, 0, math.huge)
	if type(origin.Book) ~= "table" then
		origin.Book = {}
	end
	for id, count in origin.Book do
		if not isOrigin(id) or type(count) ~= "number" then
			origin.Book[id] = nil
		end
	end
	if type(origin.Granted) ~= "table" then
		origin.Granted = {}
	end
	if type(origin.Pity) ~= "table" then
		origin.Pity = {}
	end
	for _, entry in PITY_RANKS do
		origin.Pity[entry.Name] = whole(origin.Pity[entry.Name], 0, math.huge)
	end
	local pending = {}
	if type(origin.Pending) == "table" then
		for _, id in origin.Pending do
			if isOrigin(id) and #pending < MAX_PENDING then
				table.insert(pending, id)
			end
		end
	end
	origin.Pending = pending
	origin.Variant = whole(origin.Variant, 0, #(DRAW.VariantAt or {}))
	return origin
end

-- The highest colour variant `origin` has unlocked for its current Id.
local function unlockedVariant(origin: any): number
	local count = if origin.Id ~= "" then (origin.Book[origin.Id] or 0) else 0
	local best = 0
	for k, need in DRAW.VariantAt or {} do
		if count >= need then
			best = k
		end
	end
	return best
end

local function replicate(player: Player)
	PlayerDataService:Replicate(player, "Origin")
end

-- The player stands at the obelisk (inside the area_obelisk QuestArea part, or within OBELISK_REACH of it).
local function atObelisk(player: Player): boolean
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not (root and root:IsA("BasePart")) then
		return false
	end
	for _, instance in CollectionService:GetTagged(AREA_TAG) do
		if
			instance:IsA("BasePart")
			and instance:GetAttribute("AreaId") == OBELISK_AREA
			and instance:IsDescendantOf(workspace)
		then
			local localPoint = instance.CFrame:PointToObjectSpace(root.Position)
			local half = instance.Size / 2
			local outside = Vector3.new(
				math.max(math.abs(localPoint.X) - half.X, 0),
				math.max(math.abs(localPoint.Y) - half.Y, 0),
				math.max(math.abs(localPoint.Z) - half.Z, 0)
			)
			if outside.Magnitude <= OBELISK_REACH then
				return true
			end
		end
	end
	return false
end

-- Drawing ------------------------------------------------------------------------------------

-- One origin id, by Weight among the origins of rank >= minRank.
local function pick(minRank: number): string
	local total = 0
	for _, id in Origins.Order do
		if rankOf(id) >= minRank then
			total += Origins.List[id].Weight or 0
		end
	end
	local roll = random:NextNumber() * total
	local last = Origins.Order[1]
	for _, id in Origins.Order do
		if rankOf(id) >= minRank then
			last = id
			roll -= Origins.List[id].Weight or 0
			if roll < 0 then
				return id
			end
		end
	end
	return last
end

-- One draw with pity; updates Draws, Book and Pity. Returns the id and whether pity forced it.
local function drawOne(origin: any): (string, boolean)
	local minRank = 0
	for _, entry in PITY_RANKS do
		local limit = DRAW.Pity and DRAW.Pity[entry.Name]
		if type(limit) == "number" and origin.Pity[entry.Name] + 1 >= limit then
			minRank = math.max(minRank, entry.Rank)
		end
	end
	local id = pick(minRank)
	local rank = rankOf(id)
	for _, entry in PITY_RANKS do
		origin.Pity[entry.Name] = if rank >= entry.Rank then 0 else origin.Pity[entry.Name] + 1
	end
	origin.Draws += 1
	origin.Book[id] = (origin.Book[id] or 0) + 1
	return id, minRank > 0
end

local function confirm(player: Player, origin: any, id: string)
	origin.Id = id
	origin.Variant = 0
	origin.Pending = {}
	GameEvents.Fire(player, "Origin", id)
	if CharacterService and type(CharacterService.RefreshOrigin) == "function" then
		-- deferred: the caller replicates and saves first; RefreshOrigin reads the new Id through GetOrigin
		task.defer(function()
			local ok, err = pcall(CharacterService.RefreshOrigin, CharacterService, player)
			if not ok then
				warn("[Origin] RefreshOrigin failed: " .. tostring(err))
			end
		end)
	end
end

-- OriginDraw(): the Awakening (Id "", CreationDraws free) or a token draw, at the obelisk.
local function onDraw(player: Player)
	local data = PlayerDataService:Get(player)
	if not data or busy[player] then
		return
	end
	local origin = originOf(data)
	if origin.Id == "" and #origin.Pending > 0 then
		replicate(player) -- the Awakening's draws are already rolled; the client just lost them
		return
	end
	if origin.Id ~= "" and #origin.Pending > 0 then
		notify(player, MSG_ANSWER_FIRST)
		return
	end
	if not atObelisk(player) then
		notify(player, MSG_FAR)
		return
	end
	if origin.Id ~= "" and origin.Tokens < 1 then
		notify(player, MSG_NO_TOKEN)
		return
	end

	busy[player] = true
	local ids, forced = {}, false
	if origin.Id == "" then
		for _ = 1, CREATION_DRAWS do
			local id, wasForced = drawOne(origin)
			table.insert(ids, id)
			forced = forced or wasForced
		end
		origin.Pending = ids
	else
		origin.Tokens -= 1
		local before = unlockedVariant(origin)
		local id, wasForced = drawOne(origin)
		ids, forced = { id }, wasForced
		if id == origin.Id then
			if unlockedVariant(origin) > before then
				notify(player, MSG_VARIANT:format(Origins.List[id].Name))
			end
		else
			origin.Pending = { id }
		end
	end
	busy[player] = nil
	replicate(player)
	PlayerDataService:SaveNow(player)
	Net.fire("Notify", player, "OriginDrawn", { Ids = ids, Forced = forced })
end

-- OriginChoose(index): index 1..#Pending keeps that draw; 0 = "Keep mine" (only once awakened).
local function onChoose(player: Player, index: any)
	local data = PlayerDataService:Get(player)
	if not data or busy[player] or type(index) ~= "number" or index % 1 ~= 0 then
		return
	end
	local origin = originOf(data)
	if #origin.Pending == 0 then
		return
	end
	if index == 0 then
		if origin.Id == "" then
			return -- the Awakening must keep one of its draws
		end
		origin.Pending = {}
	else
		local id = origin.Pending[index]
		if not id then
			return
		end
		confirm(player, origin, id)
	end
	replicate(player)
	PlayerDataService:SaveNow(player)
end

-- OriginSetVariant(variant): 0 = base, k = colour variant k if unlocked for the current origin.
local function onSetVariant(player: Player, variant: any)
	local data = PlayerDataService:Get(player)
	if not data or type(variant) ~= "number" or variant % 1 ~= 0 then
		return
	end
	local origin = originOf(data)
	if origin.Id == "" or variant < 0 or variant > unlockedVariant(origin) or origin.Variant == variant then
		return
	end
	origin.Variant = variant
	replicate(player)
end

-- Fate Tokens --------------------------------------------------------------------------------

-- Pays the token of source `key` once ("level5", "quest:<id>", "login7", "week:<n>", "code:<id>"). False when it
-- was already paid, the profile isn't loaded, or the player is at the token cap (then the key stays unpaid).
function OriginService:GrantToken(player: Player, key: string): boolean
	local data = PlayerDataService:Get(player)
	if not data or type(key) ~= "string" then
		return false
	end
	local origin = originOf(data)
	if origin.Granted[key] then
		return false
	end
	if origin.Tokens >= MAX_TOKENS then
		notify(player, MSG_TOKEN_CAP:format(MAX_TOKENS))
		return false
	end
	origin.Granted[key] = true
	origin.Tokens += 1
	replicate(player)
	PlayerDataService:SaveNow(player)
	Net.fire("Notify", player, "FateToken", { Tokens = origin.Tokens, Key = key })
	return true
end

-- The sources that follow from the profile: levels, main quests, login day 7. At the cap they wait silently.
local function syncGrants(player: Player)
	local data = PlayerDataService:Get(player)
	if not data then
		return
	end
	local origin = originOf(data)
	local due: { string } = {}
	local sources = DRAW.Tokens or {}
	for _, level in sources.Levels or {} do
		if (tonumber(data.Level) or 1) >= level then
			table.insert(due, "level" .. level)
		end
	end
	local completed = if type(data.Quests) == "table" then data.Quests.Completed else nil
	for _, questId in sources.Quests or {} do
		if type(completed) == "table" and completed[questId] then
			table.insert(due, "quest:" .. questId)
		end
	end
	local login = data.Login
	if sources.LoginDay and type(login) == "table" and (tonumber(login.Streak) or 0) >= sources.LoginDay then
		table.insert(due, "login" .. sources.LoginDay)
	end
	for _, key in due do
		if not origin.Granted[key] then
			if origin.Tokens >= MAX_TOKENS then
				return
			end
			OriginService:GrantToken(player, key)
		end
	end
end

-- World-boss monster ids, for the weekly token.
local WORLD_BOSS_MONSTERS: { [string]: boolean } = {}
for _, boss in WorldBosses do
	if type(boss) == "table" and type(boss.MonsterId) == "string" then
		WORLD_BOSS_MONSTERS[boss.MonsterId] = true
	end
end

local function weeklySource(kind: string, id: string): boolean
	local sources = DRAW.Tokens and DRAW.Tokens.Weekly and DRAW.Tokens.Weekly.Sources or {}
	if kind == "DungeonClear" then
		return id == WEEKLY_DUNGEON and table.find(sources, kind) ~= nil
	elseif kind == "WorldBossKill" then
		return table.find(sources, kind) ~= nil
	end
	-- Until WorldBossService fires "WorldBossKill" for every rewarded player, the killer's "Kill" counts.
	return kind == "Kill" and WORLD_BOSS_MONSTERS[id] == true and table.find(sources, "WorldBossKill") ~= nil
end

local function onGameEvent(player: Player, kind: string, id: string)
	if kind == "QuestComplete" then
		syncGrants(player)
	elseif weeklySource(kind, id) then
		OriginService:GrantToken(player, "week:" .. (os.time() // WEEK_SECONDS))
	end
end

-- Public API ---------------------------------------------------------------------------------

-- The player's origin id and its Data/Origins entry (nil, nil before the Awakening), and the colour variant.
function OriginService:GetOrigin(player: Player): (string?, any, number)
	local data = PlayerDataService:Get(player)
	local origin = if data and type(data.Origin) == "table" then data.Origin else nil
	if not origin or not isOrigin(origin.Id) then
		return nil, nil, 0
	end
	return origin.Id, Origins.List[origin.Id], tonumber(origin.Variant) or 0
end

-- Studio dev hooks (execute_luau, Server).
function OriginService:DevGiveTokens(player: Player, count: number)
	local data = PlayerDataService:Get(player)
	if data then
		local origin = originOf(data)
		origin.Tokens = whole(origin.Tokens + count, 0, MAX_TOKENS)
		replicate(player)
	end
end

function OriginService:DevReset(player: Player)
	local data = PlayerDataService:Get(player)
	if data then
		data.Origin = nil
		originOf(data)
		replicate(player)
		if CharacterService and type(CharacterService.RefreshOrigin) == "function" then
			CharacterService:RefreshOrigin(player)
		end
	end
end

-- Draw `n` times with the real odds and pity on a scratch table; returns counts per id (balance checks).
function OriginService:DevSimulate(n: number): { [string]: number }
	local scratch = originOf({})
	local counts = {}
	for _ = 1, n do
		local id = drawOne(scratch)
		counts[id] = (counts[id] or 0) + 1
	end
	return counts
end

-- Service lifecycle --------------------------------------------------------------------------

local function onProfileLoaded(player: Player, data: any)
	if not data or not player.Parent then
		return
	end
	originOf(data)
	replicate(player)
	-- LoginRewardService updates the streak on load too; wait for it before checking the day-7 token.
	task.delay(5, function()
		if player.Parent then
			syncGrants(player)
		end
	end)
end

function OriginService:Init(registry: { [string]: any })
	PlayerDataService = registry.PlayerDataService
	CharacterService = registry.CharacterService
end

function OriginService:Start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	PlayerDataService.Loaded:Connect(onProfileLoaded)
	for _, player in PlayerDataService:GetLoadedPlayers() do
		task.spawn(onProfileLoaded, player, PlayerDataService:Get(player))
	end
	GameEvents.Connect(onGameEvent)

	local remotes = {
		OriginDraw = function(player: Player)
			onDraw(player)
		end,
		OriginChoose = onChoose,
		OriginSetVariant = onSetVariant,
	}
	for name, handler in remotes do
		if NetDefinitions[name] then
			Net.on(name, handler)
		else
			warn(("[Origin] Net remote %s is not defined yet"):format(name))
		end
	end

	-- Level-ups have no event; check the derived sources now and then (cheap: a few table reads per player).
	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			for _, player in PlayerDataService:GetLoadedPlayers() do
				syncGrants(player)
			end
		end
	end)
end

return OriginService
