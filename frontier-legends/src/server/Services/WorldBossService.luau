--!strict
-- World bosses on the hub (GDD 9.1, 9.4; CONTRACTS "Slice 7"; B-combat-monsters-loot.md "Forest Guardian design").
-- Numbers in Data/WorldBosses. This service owns the schedule, the announcements, the shared gate, engage and
-- scaling, wipes, the thorn wall parts, contribution and rewards; the boss's Brain (Systems/Brains) runs the fight.
--
-- Schedule, per server: a countdown of Interval s runs only while at least one player here has finished UnlockQuest
-- (profile Quests.Completed, or GameEvents "QuestComplete" on turn-in). The first turn-in on a server before any
-- appearance shortens it to Announce s (the chain's finale). Warnings to everyone at Announce and AnnounceAgain s
-- (Notify "WorldBoss" Soon, with At = server time of the awakening); after an appearance ends the countdown restarts.
-- Appearance: the boss rises at WorldBossSpawn (Awake), dormant and untargetable until a living player stays in the
-- WorldBossArena part for EngageDwell s. Engage: MaxHealth = PerParticipant x clamp(players inside, Min, Max); during
-- phase 1 every new player who enters tops it up (Health.TopUpInPhase1, keeping the health fraction). No living
-- player inside for ResetDelay s: MonsterService:Reset (full health, phase 1, dormant again; Reset). IdleDespawn s
-- without engage or FightLimit s after engage: it sinks back with no loot (Fled).
-- Rewards (Defeated): each player with damage + support >= DamageShare x MaxHealth and >= MinArenaTime s alive in
-- the arena gets XP and personal loot: the first such kill of their UTC day rolls Rewards.Full plus the
-- Rewards.Blueprint pity roll, later kills Rewards.Reduced (PlayerDataService:GetWorldBoss). Without free slots the
-- loot waits OWED_TIME s and is granted when room appears.
-- Map tags (BossId attribute = the WorldBosses id where noted): WorldBossSpawn (BossId), WorldBossArena (BossId; a
-- Cylinder with a vertical axis or a box), GuardianSproutPoint, GuardianThornWall (built raised; sunk THORN_SINK at
-- Start), GuardianGate (built closed; attribute OpenOffset Vector3, default (0, -16, 0)).
-- Boss model attributes: WorldBoss = id, Engaged = true during the fight; the Brain sets Phase and ExposedUntil.
-- Studio dev hooks (execute_luau): DevAppearNow(), DevSetBossHealth(fraction), DevUnlock(player),
-- DevResetDaily(player), DevEndAppearance(). Workspace attribute DevWorldBossInterval (s) shortens Interval in Studio.
--
-- Zones (Slice 9, I-zones-spec.md section 5). Two modes, decided at Init:
--   Host: this Place lists WorldBossService in its Data/Places Extra (WhisperingForest), or Places has no Slice 9
--     API yet (the old single place). Runs everything above, and publishes MessagingService "WorldBoss"
--     { V, Boss, PlaceKey, JobId, Event, At?, Engaged?, Players, Max } on Soon / Awake / Defeated / Fled and every
--     HEARTBEAT s while it is Soon or Awake.
--   Relay: a Hub that does not host. Listens to "WorldBoss", keeps per boss the best server (Awake before Soon, then
--     the soonest At, never a full one; entries silent for RELAY_STALE s are dropped) and tells its players with
--     Notify "WorldBoss" { Event, Text, BossId, At?, Engaged?, Remote = true, PlaceKey, Toast }: sent when the best
--     server or its event changes, and to each player on load; Toast = true at most once per RELAY_TOAST_GAP s per
--     boss (the client banners only those; the Go button follows every Remote notify). Event "Ended" = no server.
--     Remote WorldBossGo(bossId) joins that server: TravelService:JoinPlaceServer(player, PlaceKey, JobId,
--     { Kind = "Join", Fallback = "Public" }).
-- In Studio the messaging is in memory (GuildService style); DevRelay(payload) feeds the relay by hand.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Monsters = require(DataFolder:WaitForChild("Monsters")) :: any
local WorldBosses = require(DataFolder:WaitForChild("WorldBosses")) :: any
local Net = require(Shared:WaitForChild("Net"))
local Places = require(DataFolder:WaitForChild("Places")) :: any
local MessagingService = game:GetService("MessagingService")

local Systems = script.Parent.Parent:WaitForChild("Systems")
local GameEvents = require(Systems:WaitForChild("GameEvents"))

-- Tuning that is not in Data yet.
local TICK = 1 -- seconds between service ticks
local GATE_CHECK_EVERY = 5 -- seconds between "may the gate close?" checks
local GATE_CLEAR_SLACK = 12 -- the gate closes only with no living player within arena radius + this
local GATE_TWEEN = 3 -- seconds the gate takes to open or close
local DEFAULT_GATE_OFFSET = Vector3.new(0, -16, 0)
local THORN_SINK = 14 -- studs the thorn wall parts are sunk while lowered
local ARENA_FALLBACK_RADIUS = 50 -- without a WorldBossArena part: this close to the spawn counts as inside
local ARENA_HEIGHT_SLACK = 6 -- studs above / below the arena part that still count as inside
local SPROUT_POINT_RANGE = 40 -- studs past the arena radius a GuardianSproutPoint may be
local OWED_TIME = 300 -- seconds unclaimed loot waits for free slots
local SLOTS_FULL = 4 -- free slots needed for the full reward (bark, stones, potion, blueprint)
local SLOTS_REDUCED = 1
local IS_STUDIO = RunService:IsStudio()
local DEV_HEALTH_WAIT = 5 -- seconds DevSetBossHealth waits for a roar to end
local TOPIC = "WorldBoss" -- MessagingService topic shared by every server of the experience
local HEARTBEAT = 60 -- seconds between a host's repeats while a boss is Soon or Awake
local RELAY_STALE = 150 -- seconds a relay keeps a server it has not heard from
local RELAY_TOAST_GAP = 300 -- seconds between relay toasts for one boss
local GO_COOLDOWN = 5 -- seconds between Go requests of one player

local RELAY_TEXT = {
	Soon = "%s stirs in %s. Go now to be there when it wakes!",
	Awake = "%s has awakened in %s!",
}

local TEXT = {
	Soon = "%s stirs in the Whispering Forest glade",
	SoonAgain = "%s wakes in 1 minute!",
	Awake = "%s has awakened in the glade!",
	Defeated = "%s has fallen. The forest rests.",
	Fled = "%s sinks back into the earth.",
	Reset = "No one stands in the glade: %s's wounds close.",
	Wall = "Thorns rise around %s: stay inside the ring!",
	Wall2 = "The thorns close in around %s!",
	Enrage = "%s's patience ends: its attacks quicken!",
}

type MovingPart = { Part: BasePart, Home: CFrame, Offset: Vector3 }
type Owed = { Full: boolean, Until: number }

type Boss = {
	Id: string,
	Config: any,
	Name: string,
	Unlocked: { [Player]: boolean },
	Remaining: number?, -- unlocked seconds until the awakening; nil = not scheduled
	Appearances: number,
	Announced: { [string]: boolean },
	State: string, -- "Waiting" | "Dormant" | "Fight"
	Model: Model?,
	SpawnedAt: number,
	EngagedAt: number,
	EmptySince: number?,
	DwellSince: { [Player]: number },
	Entered: { [Player]: boolean },
	ArenaTime: { [Player]: number },
	Qualified: { [Player]: boolean }, -- told "you count for the reward" (Notify "BossParticipation")
	Participants: number,
	Owed: { [Player]: Owed },
	GateOpen: boolean,
	GateParts: { [BasePart]: MovingPart },
	WallParts: { [BasePart]: MovingPart },
	WarnedNoSpawn: boolean,
}

local WorldBossService = {}

local MonsterSvc: any = nil
local PlayerData: any = nil
local CharacterSvc: any = nil
local LootSvc: any = nil
local InventorySvc: any = nil

local bosses: { [string]: Boss } = {}
local tickCount = 0

-- Zones (Slice 9) -----------------------------------------------------------------------------

type RemoteServer = {
	Boss: string,
	PlaceKey: string,
	JobId: string,
	Event: string, -- "Soon" | "Awake"
	At: number?,
	Engaged: boolean,
	Players: number,
	Max: number,
	Seen: number, -- os.clock() of the last message
}
type Shown = { JobId: string, Event: string, Engaged: boolean, Payload: { [string]: any } }

local mode = "Host" -- "Host" | "Relay"
local currentKey = "Greenhaven"
local TravelSvc: any = nil
local remoteServers: { [string]: { [string]: RemoteServer } } = {} -- boss id -> job id -> server
local shown: { [string]: Shown } = {} -- boss id -> what the hub was last told
local lastToast: { [string]: number } = {}
local lastGo: { [Player]: number } = {}

-- Studio: in-memory messaging (no cross-server traffic in a single Studio server).
local localTopics: { [string]: { (any) -> () } } = {}
local memoryMessaging = {}
function memoryMessaging.PublishAsync(_self, topic: string, data: any)
	for _, callback in table.clone(localTopics[topic] or {}) do
		task.spawn(callback, { Data = data, Sent = os.time() })
	end
end
function memoryMessaging.SubscribeAsync(_self, topic: string, callback: (any) -> ()): any
	local list = localTopics[topic] or {}
	localTopics[topic] = list
	table.insert(list, callback)
	return nil
end
local messaging: any = if IS_STUDIO then memoryMessaging else MessagingService

-- This server's Places key (Slice 9 API when it exists, else the old Hub / Dungeon split).
local function placeKey(): string
	if type(Places.CurrentKey) == "function" then
		local ok, key = pcall(Places.CurrentKey)
		if ok and type(key) == "string" then
			return key
		end
	end
	return if Places.Current() == "Hub" then "Greenhaven" else "AncientRuins"
end

-- Host when this Place lists the service in Extra; before the Slice 9 Places patch every server that loads it hosts.
local function decideMode(key: string): string
	if type(Places.Get) ~= "function" then
		return "Host"
	end
	local entry = Places.Get(key)
	local extra = if type(entry) == "table" then entry.Extra else nil
	if type(extra) == "table" and table.find(extra, "WorldBossService") ~= nil then
		return "Host"
	end
	return "Relay"
end

local function placeName(key: string): string
	local entry = if type(Places.Get) == "function" then Places.Get(key) else nil
	return if type(entry) == "table" and type(entry.Name) == "string" then entry.Name else "the Whispering Forest"
end

local warnedPublish = false
local function publish(boss: Boss, event: string, at: number?)
	if mode ~= "Host" then
		return
	end
	local payload = {
		V = 1,
		Boss = boss.Id,
		PlaceKey = currentKey,
		JobId = game.JobId,
		Event = event,
		At = at,
		Engaged = if boss.State == "Fight" then true else nil,
		Players = #Players:GetPlayers(),
		Max = Players.MaxPlayers,
	}
	task.spawn(function()
		local ok, err = pcall(messaging.PublishAsync, messaging, TOPIC, payload)
		if not ok and not warnedPublish then
			warnedPublish = true
			warn("[WorldBossService] publish failed: " .. tostring(err))
		end
	end)
end

local function flatDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function now(): number
	return os.clock()
end

local function interval(boss: Boss): number
	if IS_STUDIO then
		local dev = workspace:GetAttribute("DevWorldBossInterval")
		if type(dev) == "number" and dev > 0 then
			return dev
		end
	end
	return boss.Config.Interval
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Markers -------------------------------------------------------------------------------

local function taggedFor(tag: string, bossId: string): BasePart?
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
			local id = instance:GetAttribute("BossId")
			if id == nil or id == bossId then
				return instance
			end
		end
	end
	return nil
end

local function spawnPart(boss: Boss): BasePart?
	return taggedFor("WorldBossSpawn", boss.Id)
end

local function arenaPart(boss: Boss): BasePart?
	return taggedFor("WorldBossArena", boss.Id)
end

-- The arena's floor centre and radius: from the arena part, else the spawn point and ARENA_FALLBACK_RADIUS.
local function arenaShape(boss: Boss): (Vector3?, number)
	local spawn = spawnPart(boss)
	local floorY = if spawn then spawn.Position.Y - spawn.Size.Y / 2 else nil
	local arena = arenaPart(boss)
	if arena then
		local size = arena.Size
		local isCylinder = arena:IsA("Part") and (arena :: Part).Shape == Enum.PartType.Cylinder
		local radius = if isCylinder then math.min(size.Y, size.Z) / 2 else math.min(size.X, size.Z) / 2
		local p = arena.Position
		return Vector3.new(p.X, floorY or p.Y, p.Z), radius
	end
	if spawn then
		return Vector3.new(spawn.Position.X, floorY or spawn.Position.Y, spawn.Position.Z), ARENA_FALLBACK_RADIUS
	end
	return nil, ARENA_FALLBACK_RADIUS
end

local function inArena(boss: Boss, point: Vector3): boolean
	local arena = arenaPart(boss)
	if arena then
		local rel = arena.CFrame:PointToObjectSpace(point)
		local half = arena.Size / 2
		if arena:IsA("Part") and (arena :: Part).Shape == Enum.PartType.Cylinder then
			-- A Roblox cylinder's axis is its local X: stood upright, X is the height.
			local radius = math.min(half.Y, half.Z)
			return math.abs(rel.X) <= half.X + ARENA_HEIGHT_SLACK and math.sqrt(rel.Y * rel.Y + rel.Z * rel.Z) <= radius
		end
		return math.abs(rel.X) <= half.X
			and math.abs(rel.Z) <= half.Z
			and math.abs(rel.Y) <= half.Y + ARENA_HEIGHT_SLACK
	end
	local center = arenaShape(boss)
	return center ~= nil and flatDistance(point, center) <= ARENA_FALLBACK_RADIUS
end

-- Living players inside the arena.
local function playersInside(boss: Boss): { Player }
	local list: { Player } = {}
	for _, player in Players:GetPlayers() do
		local root = aliveRoot(player)
		if root and inArena(boss, root.Position) then
			table.insert(list, player)
		end
	end
	return list
end

local function sproutPoints(boss: Boss): { Vector3 }
	local center, radius = arenaShape(boss)
	local points: { Vector3 } = {}
	for _, instance in CollectionService:GetTagged("GuardianSproutPoint") do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
			if not center or flatDistance(instance.Position, center) <= radius + SPROUT_POINT_RANGE then
				table.insert(points, instance.Position - Vector3.new(0, instance.Size.Y / 2, 0))
			end
		end
	end
	return points
end

-- Remembers new tagged parts: their built pose is Home (the wall raised, the gate closed).
local function collectMoving(tag: string, into: { [BasePart]: MovingPart }, defaultOffset: Vector3)
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) and not into[instance] then
			local offset = instance:GetAttribute("OpenOffset")
			into[instance] = {
				Part = instance,
				Home = instance.CFrame,
				Offset = if typeof(offset) == "Vector3" then offset else defaultOffset,
			}
			instance.Anchored = true
		end
	end
end

local function tweenParts(parts: { [BasePart]: MovingPart }, away: boolean, seconds: number)
	for part, entry in parts do
		if part.Parent then
			local goal = if away then entry.Home + entry.Offset else entry.Home
			if seconds > 0 then
				TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { CFrame = goal }):Play()
			else
				part.CFrame = goal
			end
		end
	end
end

-- inward (studs, Plan 1.0 wall step 2): the raised wall slides that far toward the arena centre.
local function setThornWall(boss: Boss, raised: boolean, seconds: number?, inward: number?)
	collectMoving("GuardianThornWall", boss.WallParts, Vector3.new(0, -THORN_SINK, 0))
	local step = if raised and typeof(inward) == "number" and inward > 0 then inward else 0
	if step <= 0 then
		tweenParts(boss.WallParts, not raised, seconds or 0)
		return
	end
	local center = arenaShape(boss)
	if not center then
		return
	end
	for part, entry in boss.WallParts do
		if part.Parent then
			local home = entry.Home.Position
			local toCenter = Vector3.new(center.X - home.X, 0, center.Z - home.Z)
			if toCenter.Magnitude > step then
				local goal = entry.Home + toCenter.Unit * step
				local time = seconds or 0
				if time > 0 then
					TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Sine), { CFrame = goal }):Play()
				else
					part.CFrame = goal
				end
			end
		end
	end
end

local function setGate(boss: Boss, open: boolean)
	collectMoving("GuardianGate", boss.GateParts, DEFAULT_GATE_OFFSET)
	if boss.GateOpen == open then
		return
	end
	boss.GateOpen = open
	tweenParts(boss.GateParts, open, GATE_TWEEN)
end

-- Notify ---------------------------------------------------------------------------------

local function announce(boss: Boss, event: string, at: number?)
	local center = arenaShape(boss)
	local key = if event == "Soon" and boss.Announced.Again then "SoonAgain" else event
	local text = (TEXT[key] or "%s"):format(boss.Name)
	text = text:sub(1, 1):upper() .. text:sub(2) -- "the Forest Guardian ..." starts a sentence
	Net.fireAll("Notify", "WorldBoss", {
		Event = event,
		Text = text,
		BossId = boss.Id,
		Position = center,
		At = at,
	})
	if event == "Soon" or event == "Awake" or event == "Defeated" or event == "Fled" then
		publish(boss, event, at)
	end
end

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

-- Appearance -------------------------------------------------------------------------------

local function clearFight(boss: Boss)
	boss.EmptySince = nil
	table.clear(boss.DwellSince)
	table.clear(boss.Entered)
	table.clear(boss.ArenaTime)
	table.clear(boss.Qualified)
	boss.Participants = 0
end

local function endAppearance(boss: Boss, event: string?)
	local model = boss.Model
	boss.Model = nil
	boss.State = "Waiting"
	boss.Remaining = interval(boss)
	table.clear(boss.Announced)
	clearFight(boss)
	if model then
		model:SetAttribute("Engaged", nil)
	end
	setThornWall(boss, false, boss.Config.ThornWall and boss.Config.ThornWall.RaiseTime or 0)
	if event then
		announce(boss, event)
	end
end

local function unlockedCount(boss: Boss): number
	local n = 0
	for player in boss.Unlocked do
		if player.Parent ~= nil then
			n += 1
		end
	end
	return n
end

local function brainOpts(boss: Boss): { [string]: any }
	local center, radius = arenaShape(boss)
	return {
		Config = boss.Config,
		Center = center,
		Radius = radius,
		InArena = function(point: Vector3): boolean
			return inArena(boss, point)
		end,
		IsEngaged = function(): boolean
			return boss.State == "Fight"
		end,
		Participants = function(): number
			return boss.Participants
		end,
		SproutPoints = function(): { Vector3 }
			return sproutPoints(boss)
		end,
		SetThornWall = function(raised: boolean, seconds: number?, inward: number?)
			setThornWall(boss, raised, seconds, inward)
		end,
		Announce = function(event: string)
			announce(boss, event)
		end,
		Root = function(player: Player, seconds: number)
			if CharacterSvc and type(CharacterSvc.ApplyRoot) == "function" then
				CharacterSvc:ApplyRoot(player, seconds)
			end
		end,
		ClearRoot = function(player: Player)
			if CharacterSvc and type(CharacterSvc.ClearRoot) == "function" then
				CharacterSvc:ClearRoot(player)
			end
		end,
	}
end

local function spawnBoss(boss: Boss): boolean
	local spawn = spawnPart(boss)
	if not spawn then
		if not boss.WarnedNoSpawn then
			boss.WarnedNoSpawn = true
			warn(("[WorldBossService] no WorldBossSpawn part for %s: the boss cannot appear"):format(boss.Id))
		end
		return false
	end
	local config = boss.Config
	local health = config.Health
	local cf = spawn.CFrame - Vector3.new(0, spawn.Size.Y / 2, 0) -- the floor under the marker, its facing
	local model = MonsterSvc:Spawn(config.MonsterId, cf, {
		Respawn = false,
		XPMultiplier = 0, -- XP goes through the contribution rules here
		NoLoot = true,
		MaxHealth = health.PerParticipant * health.MinParticipants,
		BrainOpts = brainOpts(boss),
	})
	if not model then
		warn("[WorldBossService] MonsterService:Spawn failed for " .. boss.Id)
		return false
	end
	model:SetAttribute("WorldBoss", boss.Id)
	model:SetAttribute("Engaged", nil)
	boss.Model = model
	boss.State = "Dormant"
	boss.SpawnedAt = now()
	boss.Appearances += 1
	boss.Remaining = nil
	clearFight(boss)
	setThornWall(boss, false, 0)
	setGate(boss, true)
	announce(boss, "Awake")
	return true
end

local function engage(boss: Boss, inside: { Player })
	local model = boss.Model
	if not model then
		return
	end
	local health = boss.Config.Health
	boss.Participants = math.clamp(#inside, health.MinParticipants, health.MaxParticipants)
	MonsterSvc:SetMaxHealth(model, health.PerParticipant * boss.Participants)
	boss.State = "Fight"
	boss.EngagedAt = now()
	boss.EmptySince = nil
	table.clear(boss.DwellSince)
	for _, player in inside do
		boss.Entered[player] = true
	end
	model:SetAttribute("Engaged", true)
end

-- A wipe: back to dormant at full health and phase 1 (MonsterService:Reset gives a fresh Brain).
local function wipe(boss: Boss)
	local model = boss.Model
	boss.State = "Dormant" -- before Reset: the new Brain asks IsEngaged at once
	boss.SpawnedAt = now()
	clearFight(boss)
	if model then
		model:SetAttribute("Engaged", nil)
		MonsterSvc:Reset(model)
	end
	setThornWall(boss, false, boss.Config.ThornWall and boss.Config.ThornWall.RaiseTime or 0)
	announce(boss, "Reset")
end

local function flee(boss: Boss)
	local model = boss.Model
	if model then
		MonsterSvc:Despawn(model) -- no rewards, no Died
	end
	endAppearance(boss, "Fled")
end

-- Rewards ----------------------------------------------------------------------------------

local function grantLoot(boss: Boss, player: Player, full: boolean)
	local rewards = boss.Config.Rewards
	local tableId = if full then rewards.Full else rewards.Reduced
	local opts = if full then { Pity = rewards.Blueprint } else nil
	local ok, err = pcall(LootSvc.RollTable, LootSvc, player, tableId, opts)
	if not ok then
		warn("[WorldBossService] loot failed: " .. tostring(err))
	end
	PlayerData:SaveNow(player)
end

local function freeSlots(player: Player): number
	local ok, n = pcall(InventorySvc.FreeSlots, InventorySvc, player)
	return if ok and type(n) == "number" then n else 0
end

local function tryOwed(boss: Boss)
	local t = now()
	for player, owed in boss.Owed do
		if player.Parent == nil or t > owed.Until then
			boss.Owed[player] = nil
			if player.Parent ~= nil then
				message(player, ("The reward for %s was lost: no free slots."):format(boss.Name))
			end
		elseif freeSlots(player) >= (if owed.Full then SLOTS_FULL else SLOTS_REDUCED) then
			boss.Owed[player] = nil
			grantLoot(boss, player, owed.Full)
		end
	end
end

local function rewardPlayer(boss: Boss, player: Player, fightTime: number)
	local record = PlayerData:GetWorldBoss(player, boss.Id)
	if not record then
		return
	end
	local day = os.time() // 86400
	local full = record.LastFullDay ~= day
	if full then
		record.LastFullDay = day -- set with the grant decision, so a second kill today is never full
	end
	record.Kills += 1
	if fightTime > 0 and (record.BestTime <= 0 or fightTime < record.BestTime) then
		record.BestTime = math.floor(fightTime + 0.5)
	end
	local ok, err = pcall(CharacterSvc.AddXP, CharacterSvc, player, boss.Config.XP or 0)
	if not ok then
		warn("[WorldBossService] AddXP failed: " .. tostring(err))
	end
	pcall(PlayerData.Replicate, PlayerData, player, "WorldBosses")
	GameEvents.Fire(player, "WorldBossKill", boss.Config.MonsterId)
	local needed = if full then SLOTS_FULL else SLOTS_REDUCED
	if freeSlots(player) >= needed then
		grantLoot(boss, player, full)
	else
		boss.Owed[player] = { Full = full, Until = now() + OWED_TIME }
		PlayerData:SaveNow(player)
		local text = "Free %d inventory slots within %d minutes for %s's reward."
		message(player, text:format(needed, OWED_TIME // 60, boss.Name))
	end
end

local function onDefeated(boss: Boss, damage: { [Player]: number }, support: { [Player]: number })
	local model = boss.Model
	local maxHealth = if model then model:GetAttribute("MaxHealth") else nil
	local needed = boss.Config.Contribution.DamageShare * (if type(maxHealth) == "number" then maxHealth else 0)
	local minTime = boss.Config.Contribution.MinArenaTime
	local fightTime = if boss.State == "Fight" then now() - boss.EngagedAt else 0
	for _, player in Players:GetPlayers() do
		local contribution = (damage[player] or 0) + (support[player] or 0)
		local arenaTime = boss.ArenaTime[player] or 0
		if contribution >= needed and contribution > 0 and arenaTime >= minTime then
			task.spawn(rewardPlayer, boss, player, fightTime)
		elseif contribution > 0 or arenaTime > 0 then
			message(player, "Not enough contribution for a reward")
		end
	end
	endAppearance(boss, "Defeated")
end

-- Ticks -------------------------------------------------------------------------------------

local function tickWaiting(boss: Boss)
	local config = boss.Config
	if boss.Remaining ~= nil and unlockedCount(boss) > 0 then
		boss.Remaining = (boss.Remaining :: number) - TICK
	end
	local remaining = boss.Remaining
	if remaining ~= nil then
		local at = workspace:GetServerTimeNow() + math.max(0, remaining)
		if remaining <= config.Announce and not boss.Announced.First then
			boss.Announced.First = true
			setGate(boss, true)
			announce(boss, "Soon", at)
		end
		if remaining <= config.AnnounceAgain and not boss.Announced.Again then
			boss.Announced.Again = true
			announce(boss, "Soon", at)
		end
		if remaining <= 0 then
			spawnBoss(boss)
			return
		end
	end
	-- The gate closes once the glade is empty and no warning is running.
	if boss.GateOpen and not boss.Announced.First and tickCount % GATE_CHECK_EVERY == 0 then
		local center, radius = arenaShape(boss)
		local clear = true
		if center then
			for _, player in Players:GetPlayers() do
				local root = aliveRoot(player)
				if root and flatDistance(root.Position, center) <= radius + GATE_CLEAR_SLACK then
					clear = false
					break
				end
			end
		end
		if clear then
			setGate(boss, false)
		end
	end
end

local function tickDormant(boss: Boss)
	local config = boss.Config
	local t = now()
	if t - boss.SpawnedAt >= config.IdleDespawn then
		flee(boss)
		return
	end
	local inside = playersInside(boss)
	local present: { [Player]: boolean } = {}
	local ready: { Player } = {}
	for _, player in inside do
		present[player] = true
		local since = boss.DwellSince[player]
		if not since then
			boss.DwellSince[player] = t
		elseif t - since >= config.EngageDwell then
			table.insert(ready, player)
		end
	end
	for player in boss.DwellSince do
		if not present[player] then
			boss.DwellSince[player] = nil
		end
	end
	if #ready > 0 then
		engage(boss, inside)
	end
end

local function tickFight(boss: Boss)
	local config = boss.Config
	local model = boss.Model
	local t = now()
	if t - boss.EngagedAt >= config.FightLimit then
		flee(boss)
		return
	end
	local inside = playersInside(boss)
	for _, player in inside do
		boss.ArenaTime[player] = (boss.ArenaTime[player] or 0) + TICK
		boss.Entered[player] = true
	end
	-- Participation tick (Plan 1.0): tell each player once when they count for the reward.
	if model and type(MonsterSvc.GetContribution) == "function" then
		local maxHealth = model:GetAttribute("MaxHealth")
		local needed = config.Contribution.DamageShare * (if type(maxHealth) == "number" then maxHealth else 0)
		for _, player in inside do
			if not boss.Qualified[player] and (boss.ArenaTime[player] or 0) >= config.Contribution.MinArenaTime then
				local damage, support = MonsterSvc:GetContribution(model, player)
				local total = damage + support
				if total > 0 and total >= needed then
					boss.Qualified[player] = true
					Net.fire("Notify", player, "BossParticipation", { BossId = boss.Id, Qualified = true })
				end
			end
		end
	end
	-- Phase 1 top-up for players who joined (owner Q3), keeping the health fraction.
	local health = config.Health
	if health.TopUpInPhase1 and model and model:GetAttribute("Phase") == 1 then
		local seen = 0
		for player in boss.Entered do
			if player.Parent ~= nil then
				seen += 1
			end
		end
		local wanted = math.clamp(seen, health.MinParticipants, health.MaxParticipants)
		if wanted > boss.Participants then
			boss.Participants = wanted
			MonsterSvc:SetMaxHealth(model, health.PerParticipant * wanted, true)
		end
	end
	if #inside == 0 then
		boss.EmptySince = boss.EmptySince or t
		if t - (boss.EmptySince :: number) >= config.ResetDelay then
			wipe(boss)
		end
	else
		boss.EmptySince = nil
	end
end

-- A host's repeat of its current state for hub relays (they drop servers they have not heard from).
local function heartbeat(boss: Boss)
	if boss.State ~= "Waiting" then
		publish(boss, "Awake", nil)
	elseif boss.Announced.First and boss.Remaining ~= nil then
		publish(boss, "Soon", workspace:GetServerTimeNow() + math.max(0, boss.Remaining :: number))
	end
end

local function tickBoss(boss: Boss)
	if boss.State ~= "Waiting" then
		local model = boss.Model
		if not model or model.Parent == nil then
			endAppearance(boss, "Fled") -- removed from outside (should not happen)
			return
		end
	end
	if boss.State == "Waiting" then
		tickWaiting(boss)
	elseif boss.State == "Dormant" then
		tickDormant(boss)
	elseif boss.State == "Fight" then
		tickFight(boss)
	end
	tryOwed(boss)
end

-- Unlocks -----------------------------------------------------------------------------------

local function completed(player: Player, questId: string): boolean
	local data = PlayerData:Get(player)
	local quests = if type(data) == "table" then data.Quests else nil
	local done = if type(quests) == "table" then quests.Completed else nil
	return type(done) == "table" and done[questId] == true
end

-- An unlocked player is here: start the countdown if none runs. `finale` = they just finished the chain.
local function unlock(boss: Boss, player: Player, finale: boolean)
	boss.Unlocked[player] = true
	if boss.State ~= "Waiting" then
		return
	end
	if finale and boss.Appearances == 0 then
		boss.Remaining = math.min(boss.Remaining or math.huge, boss.Config.Announce)
	elseif boss.Remaining == nil then
		boss.Remaining = interval(boss)
	end
end

-- Relay (a hub that does not host) --------------------------------------------------------------

local function validServer(data: any): boolean
	return type(data) == "table"
		and type(data.Boss) == "string"
		and bosses[data.Boss] ~= nil
		and type(data.PlaceKey) == "string"
		and #data.PlaceKey <= 40
		and type(data.JobId) == "string"
		and #data.JobId <= 64
		and type(data.Event) == "string"
end

-- The server hub players should go to: Awake before Soon, then the soonest At; never a full or silent one.
local function bestServer(bossId: string): RemoteServer?
	local best: RemoteServer? = nil
	local clock = os.clock()
	for jobId, server in remoteServers[bossId] or {} do
		if clock - server.Seen > RELAY_STALE then
			(remoteServers[bossId] :: any)[jobId] = nil
			continue
		end
		if server.Players >= server.Max then
			continue
		end
		if not best then
			best = server
		else
			local b = best :: RemoteServer
			local awake, bestAwake = server.Event == "Awake", b.Event == "Awake"
			if (awake and not bestAwake) or (awake == bestAwake and (server.At or 0) < (b.At or 0)) then
				best = server
			end
		end
	end
	return best
end

local function relayPayload(boss: Boss, server: RemoteServer?, toast: boolean): { [string]: any }
	if not server then
		return { Event = "Ended", BossId = boss.Id, Remote = true, Toast = false }
	end
	local name = boss.Name:sub(1, 1):upper() .. boss.Name:sub(2)
	return {
		Event = server.Event,
		Text = (RELAY_TEXT[server.Event] or "%s"):format(name, placeName(server.PlaceKey)),
		BossId = boss.Id,
		At = server.At,
		Engaged = if server.Engaged then true else nil,
		Remote = true,
		PlaceKey = server.PlaceKey,
		Toast = toast,
	}
end

-- Tells the hub when the best server (or its event) changed.
local function refreshRelay(boss: Boss)
	local server = bestServer(boss.Id)
	local last = shown[boss.Id]
	if not server then
		if last then
			shown[boss.Id] = nil
			Net.fireAll("Notify", "WorldBoss", relayPayload(boss, nil, false))
		end
		return
	end
	if last and last.JobId == server.JobId and last.Event == server.Event and last.Engaged == server.Engaged then
		return
	end
	local clock = os.clock()
	local toast = clock - (lastToast[boss.Id] or -math.huge) >= RELAY_TOAST_GAP
	if toast then
		lastToast[boss.Id] = clock
	end
	local payload = relayPayload(boss, server, toast)
	shown[boss.Id] = { JobId = server.JobId, Event = server.Event, Engaged = server.Engaged, Payload = payload }
	Net.fireAll("Notify", "WorldBoss", payload)
end

local function onRelayMessage(data: any)
	if not validServer(data) or data.JobId == game.JobId then
		return
	end
	local boss = bosses[data.Boss]
	local servers = remoteServers[boss.Id] or {}
	remoteServers[boss.Id] = servers
	if data.Event == "Soon" or data.Event == "Awake" then
		servers[data.JobId] = {
			Boss = boss.Id,
			PlaceKey = data.PlaceKey,
			JobId = data.JobId,
			Event = data.Event,
			At = if type(data.At) == "number" then data.At else nil,
			Engaged = data.Engaged == true,
			Players = if type(data.Players) == "number" then data.Players else 0,
			Max = if type(data.Max) == "number" and data.Max > 0 then data.Max else math.huge,
			Seen = os.clock(),
		}
	else
		servers[data.JobId] = nil -- Defeated / Fled
	end
	refreshRelay(boss)
end

local function goTo(player: Player, bossId: any)
	local boss = if type(bossId) == "string" then bosses[bossId] else nil
	if not boss or mode ~= "Relay" then
		return
	end
	local clock = os.clock()
	if clock - (lastGo[player] or -math.huge) < GO_COOLDOWN then
		return
	end
	lastGo[player] = clock
	local server = bestServer(boss.Id)
	if not server then
		message(player, ("%s is not awake anywhere right now."):format(boss.Name:sub(1, 1):upper() .. boss.Name:sub(2)))
		return
	end
	if not TravelSvc or type(TravelSvc.JoinPlaceServer) ~= "function" then
		message(player, "Travel to other places is not available yet.")
		return
	end
	local ok, okOrErr, reason = pcall(TravelSvc.JoinPlaceServer, TravelSvc, player, server.PlaceKey, server.JobId, {
		Kind = "Join",
		Fallback = "Public", -- a full or closed server: a public server of the same Place (I's TravelService)
	})
	if not ok then
		warn("[WorldBossService] JoinPlaceServer failed: " .. tostring(okOrErr))
		message(player, "Could not travel there. Try the portal.")
	elseif okOrErr ~= true then
		message(player, if type(reason) == "string" then reason else "Could not travel there.")
	end
end

local function startRelay()
	task.spawn(function()
		local ok, err = pcall(messaging.SubscribeAsync, messaging, TOPIC, function(packet: any)
			onRelayMessage(if type(packet) == "table" then packet.Data else nil)
		end)
		if not ok then
			warn("[WorldBossService] subscribe failed: " .. tostring(err))
		end
	end)
	-- WorldBossGo(bossId) comes with the Slice 9 Net patch; until then there is no Go button to answer.
	local ok, err = pcall(Net.on, "WorldBossGo", goTo)
	if not ok then
		warn("[WorldBossService] no WorldBossGo remote yet: " .. tostring(err))
	end
	PlayerData.Loaded:Connect(function(player: Player)
		for _, last in shown do
			local payload = table.clone(last.Payload)
			payload.Toast = false
			Net.fire("Notify", player, "WorldBoss", payload)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastGo[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK * 10)
			for _, boss in bosses do
				refreshRelay(boss) -- drops silent servers
			end
		end
	end)
end

-- Lifecycle ---------------------------------------------------------------------------------

function WorldBossService:Init(registry: { [string]: any })
	MonsterSvc = registry.MonsterService
	PlayerData = registry.PlayerDataService
	CharacterSvc = registry.CharacterService
	LootSvc = registry.LootService
	InventorySvc = registry.InventoryService
	TravelSvc = registry.TravelService
	currentKey = placeKey()
	mode = decideMode(currentKey)
	for id, config in WorldBosses do
		local def = Monsters[config.MonsterId]
		if not def then
			warn(("[WorldBossService] %s: unknown MonsterId %s"):format(id, tostring(config.MonsterId)))
			continue
		end
		bosses[id] = {
			Id = id,
			Config = config,
			Name = "the " .. (def.Name or id),
			Unlocked = {},
			Remaining = nil,
			Appearances = 0,
			Announced = {},
			State = "Waiting",
			Model = nil,
			SpawnedAt = 0,
			EngagedAt = 0,
			EmptySince = nil,
			DwellSince = {},
			Entered = {},
			ArenaTime = {},
			Qualified = {},
			Participants = 0,
			Owed = {},
			GateOpen = false, -- the gate parts are built closed
			GateParts = {},
			WallParts = {},
			WarnedNoSpawn = false,
		}
	end
end

function WorldBossService:Start()
	if mode == "Relay" then
		startRelay()
		return
	end
	for _, boss in bosses do
		setThornWall(boss, false, 0)
		collectMoving("GuardianGate", boss.GateParts, DEFAULT_GATE_OFFSET)
	end

	PlayerData.Loaded:Connect(function(player: Player)
		for _, boss in bosses do
			if completed(player, boss.Config.UnlockQuest) then
				unlock(boss, player, false)
			end
		end
	end)
	for _, player in PlayerData:GetLoadedPlayers() do
		for _, boss in bosses do
			if completed(player, boss.Config.UnlockQuest) then
				unlock(boss, player, false)
			end
		end
	end
	GameEvents.Connect(function(player: Player, kind: string, id: string)
		if kind ~= "QuestComplete" then
			return
		end
		for _, boss in bosses do
			if id == boss.Config.UnlockQuest then
				unlock(boss, player, true)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, boss in bosses do
			boss.Unlocked[player] = nil
			boss.DwellSince[player] = nil
			boss.Owed[player] = nil
		end
	end)
	MonsterSvc.Died:Connect(function(model: Model, _id: string, _list: any, damage: any, support: any)
		for _, boss in bosses do
			if boss.Model == model then
				local damageBy = if type(damage) == "table" then damage else {}
				local supportBy = if type(support) == "table" then support else {}
				onDefeated(boss, damageBy, supportBy)
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(TICK)
			tickCount += 1
			for _, boss in bosses do
				local ok, err = pcall(tickBoss, boss)
				if not ok then
					warn("[WorldBossService] tick error on " .. boss.Id .. ": " .. tostring(err))
				end
				if tickCount % HEARTBEAT == 0 then
					heartbeat(boss)
				end
			end
		end
	end)
end

-- Studio dev hooks (execute_luau) ---------------------------------------------------------------

local function devOnly(): boolean
	if not IS_STUDIO then
		warn("[WorldBossService] dev hooks work only in Studio")
		return false
	end
	return true
end

local function devBoss(bossId: string?): Boss?
	local boss = bosses[bossId or "forest_guardian"]
	if not boss then
		warn("[WorldBossService] unknown boss " .. tostring(bossId))
	end
	return boss
end

-- The boss rises now (no warning), even with no unlocked player here.
function WorldBossService:DevAppearNow(bossId: string?): boolean
	local boss = devBoss(bossId)
	if not devOnly() or not boss or boss.State ~= "Waiting" then
		return false
	end
	return spawnBoss(boss)
end

-- Lowers the boss to `fraction` of its MaxHealth. The boss ignores damage while dormant or roaring (untargetable), so
-- this waits up to DEV_HEALTH_WAIT s for that to end, then warns if it still could not apply. Yields; returns the
-- damage dealt (0 = nothing changed).
function WorldBossService:DevSetBossHealth(fraction: number, bossId: string?): number
	local boss = devBoss(bossId)
	local model = boss and boss.Model
	if not devOnly() or not boss or not model then
		return 0
	end
	local deadline = os.clock() + DEV_HEALTH_WAIT
	while model:GetAttribute("UntargetableUntil") ~= nil and os.clock() < deadline and boss.Model == model do
		task.wait(0.1)
	end
	local health = model:GetAttribute("Health")
	local maxHealth = model:GetAttribute("MaxHealth")
	if type(health) ~= "number" or type(maxHealth) ~= "number" then
		return 0
	end
	local target = math.clamp(fraction, 0, 1) * maxHealth
	if health <= target then
		return 0
	end
	local _, dealt = MonsterSvc:ApplyDamage(model, health - target, nil)
	if not dealt or dealt <= 0 then
		local why = if boss.State == "Dormant" then "dormant (engage first)" else "untargetable (roar)"
		warn(("[WorldBossService] DevSetBossHealth(%s) not applied: the boss is %s"):format(tostring(fraction), why))
		return 0
	end
	print(("[WorldBossService] DevSetBossHealth: %d -> %d / %d"):format(health, health - dealt, maxHealth))
	return dealt
end

-- Counts `player` as unlocked on this server as if they had just finished the chain (the profile is not changed;
-- QuestService:DevSetQuest(player, "heart_planting", "Completed") does that).
function WorldBossService:DevUnlock(player: Player, bossId: string?)
	local boss = devBoss(bossId)
	if devOnly() and boss then
		unlock(boss, player, true)
	end
end

function WorldBossService:DevResetDaily(player: Player, bossId: string?)
	local boss = devBoss(bossId)
	if not devOnly() or not boss then
		return
	end
	local record = PlayerData:GetWorldBoss(player, boss.Id)
	if record then
		record.LastFullDay = 0
	end
end

-- Ends the current appearance with no rewards (Fled).
function WorldBossService:DevEndAppearance(bossId: string?)
	local boss = devBoss(bossId)
	if devOnly() and boss and boss.State ~= "Waiting" then
		flee(boss)
	end
end

-- State for a smoke check: State, Remaining, Participants, Unlocked count, GateOpen.
-- Feeds the relay one "WorldBoss" message, as a Forest server would send it (Studio only; relay mode).
function WorldBossService:DevRelay(payload: { [string]: any })
	if devOnly() and mode == "Relay" then
		onRelayMessage(payload)
	end
end

function WorldBossService:DevMode(): string
	return mode
end

function WorldBossService:DevState(bossId: string?): { [string]: any }?
	local boss = devBoss(bossId)
	if not boss then
		return nil
	end
	return {
		State = boss.State,
		Remaining = boss.Remaining,
		Participants = boss.Participants,
		Unlocked = unlockedCount(boss),
		GateOpen = boss.GateOpen,
		Appearances = boss.Appearances,
	}
end

return WorldBossService
