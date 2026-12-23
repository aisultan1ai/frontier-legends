--!strict
-- One dungeon run on a reserved server of a dungeon Place (GDD 9.3, 13; CONTRACTS "Slice 6"; design: I-dungeon.md §3.4, §4).
--
-- Who may be here: the run record that TravelService wrote to MemoryStore under this server's PrivateServerId
-- (TeleportData is only a fallback: the client can tamper with it). Anyone else, and everyone on a public server of
-- this Place, is sent back to Greenhaven.
--
-- Flow: Waiting (members arrive, at most ArrivalWait) -> Hall 1..3 (Ruin Skeleton packs scaled by player count; the
-- hall's gate opens when all are dead) -> Boss (Ruin Warden; HP scaled by players; adds at 50 % and 25 %; a wipe or
-- an empty arena resets it) -> Cleared (personal chest: Full on the first clear of the UTC day, Reduced after) or
-- Failed (time limit). After ExitDelay everyone returns to Greenhaven; DungeonLeave returns one player at any time.
--
-- Map tags (H builds them): DungeonSpawnPoint, DungeonCheckpoint (Hall), DungeonPack (Hall, MonsterId, Radius),
-- DungeonGate (Hall), BossArena, BossSpawn (MonsterId), BossAdds, DungeonExit, DungeonChest.
-- Monsters come from MonsterService:Spawn (no respawn); MonsterService.Died tells us about deaths (session B).
--
-- API: :GetRespawnCFrame(player) -> CFrame? (CharacterService respawns players at the current checkpoint).
-- Studio dev hooks (execute_luau): DevClearHall, DevSkipToBoss, DevSetBossHealth(fraction), DevResetDaily(player),
-- DevEndRun("Cleared" | "Failed"). Workspace attribute DevTimeLimit (seconds) shortens the time limit in Studio.

local CollectionService = game:GetService("CollectionService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Dungeons = require(Data:WaitForChild("Dungeons"))
local Items = require(Data:WaitForChild("Items"))
local Monsters = require(Data:WaitForChild("Monsters"))
local Places = require(Data:WaitForChild("Places"))
local Net = require(Shared:WaitForChild("Net"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))
local LootTables = require(ServerStorage:WaitForChild("Data"):WaitForChild("LootTables")) :: any

local CONFIG = Balance.Dungeon
local IS_STUDIO = RunService:IsStudio()
local RUN_MAP = "DungeonRuns"
local RECORD_TRIES = 5
local DEV_JOIN_WINDOW = 5 -- Studio: players who join in the first seconds form the dev run
local TICK = 0.5 -- seconds between run checks (arena, time, safety net)
local GATE_TIME = 2 -- seconds a gate takes to sink
local EFFECT_RADIUS = 150
local ADD_TELEGRAPH = 1.5 -- seconds the ground glows before a summoned skeleton rises
local ADD_TELEGRAPH_RADIUS = 3
local SECOND_CALL_MAX_ALIVE = 2 -- the 25 % call happens only if fewer adds than this are alive
local ARENA_FALLBACK_RADIUS = 60 -- studs around BossSpawn when the map has no BossArena part
local CHEST_DISTANCE_GRACE = 4
local DEFAULT_PACK_RADIUS = 8
local SPAWN_HEIGHT = 3 -- studs above a checkpoint for respawns

type RunRecord = {
	RunId: string,
	DungeonId: string,
	Leader: number?,
	Members: { number },
	SourceJobId: string?,
	PartyId: string?,
}

local DungeonService = {}

local PlayerData: any = nil
local Economy: any = nil
local Inventory: any = nil
local CharacterSvc: any = nil
local MonsterSvc: any = nil
local TravelSvc: any = nil

local rng = Random.new()
local mode = Places.Current()
local def: any = nil -- Dungeons[dungeonId]
local dungeonId = ""

local run = {
	Ready = false, -- the record (or the dev run) is known
	Public = false, -- a public server of the dungeon Place: nobody plays here
	Dev = false,
	Record = nil :: RunRecord?,
	Allowed = {} :: { [number]: boolean },
	Phase = "Waiting", -- "Waiting" | "Hall" | "Boss" | "Cleared" | "Failed"
	Hall = 0,
	Checkpoint = 0,
	BootAt = os.clock(),
	StartedAt = 0, -- server time
	EndsAt = 0, -- server time
	Warned = {} :: { [number]: boolean },
	Wipes = 0,
	HallAlive = {} :: { [Model]: boolean },
	Boss = nil :: Model?,
	BossEngaged = false,
	LastPresence = 0,
	AddWaves = {} :: { [number]: boolean },
	AddsAlive = {} :: { [Model]: boolean },
	AddsPending = 0,
	ClearedAt = 0, -- server time
	Eligible = {} :: { [number]: boolean },
	Opened = {} :: { [number]: boolean },
	ReturnAt = nil :: number?,
	ReturnParty = nil :: { number }?,
	Ended = false, -- the return has been scheduled
}

local chestPart: BasePart? = nil
local chestPrompt: ProximityPrompt? = nil
local exitPrompts: { ProximityPrompt } = {}

-- Helpers -----------------------------------------------------------------------------------------------------------

local function now(): number
	return workspace:GetServerTimeNow()
end

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function announce(event: string, text: string)
	for _, player in Players:GetPlayers() do
		Net.fire("Notify", player, "Dungeon", { Event = event, Text = text })
	end
end

local function tagged(tag: string): { Instance }
	return CollectionService:GetTagged(tag)
end

local function hallOf(instance: Instance): number?
	local value = instance:GetAttribute("Hall")
	return if type(value) == "number" then math.floor(value) else nil
end

local function cframeOf(instance: Instance): CFrame?
	if instance:IsA("BasePart") then
		return instance.CFrame
	elseif instance:IsA("Model") then
		return instance:GetPivot()
	elseif instance:IsA("Attachment") then
		return instance.WorldCFrame
	end
	return nil
end

local function partsOf(instance: Instance): { BasePart }
	if instance:IsA("BasePart") then
		return { instance }
	end
	local list = {}
	for _, child in instance:GetDescendants() do
		if child:IsA("BasePart") then
			table.insert(list, child)
		end
	end
	return list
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

-- Players taking part: loaded and (outside a dev run) on the member list.
local function players(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if PlayerData:Get(player) and (run.Dev or run.Allowed[player.UserId]) then
			table.insert(list, player)
		end
	end
	return list
end

local function hasApi(name: string): boolean
	return MonsterSvc ~= nil and type(MonsterSvc[name]) == "function"
end

local warnedApi: { [string]: boolean } = {}
local function missingApi(name: string)
	if not warnedApi[name] then
		warnedApi[name] = true
		warn(("[DungeonService] MonsterService:%s is missing (session B); the run cannot use it yet"):format(name))
	end
end

local function spawnMonster(monsterId: string, cframe: CFrame, opts: { [string]: any }): Model?
	if not hasApi("Spawn") then
		missingApi("Spawn")
		return nil
	end
	local ok, model = pcall(MonsterSvc.Spawn, MonsterSvc, monsterId, cframe, opts)
	if not ok then
		warn("[DungeonService] Spawn failed: " .. tostring(model))
		return nil
	end
	return if typeof(model) == "Instance" and model:IsA("Model") then model else nil
end

local function despawn(model: Model)
	if hasApi("Despawn") then
		local ok, err = pcall(MonsterSvc.Despawn, MonsterSvc, model)
		if not ok then
			warn("[DungeonService] Despawn failed: " .. tostring(err))
		end
	else
		missingApi("Despawn")
	end
end

local function randomYaw(position: Vector3): CFrame
	return CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
end

-- A point inside a part's box (flat), for "is this player in the arena".
local function insidePart(part: BasePart, position: Vector3): boolean
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y + 6 and math.abs(localPos.Z) <= half.Z
end

-- State to clients ----------------------------------------------------------------------------------------------------

local function viewFor(player: Player): { [string]: any }
	return {
		DungeonId = dungeonId,
		RunId = if run.Record then run.Record.RunId else "dev",
		Phase = run.Phase,
		Hall = math.clamp(run.Hall, 1, #def.Halls),
		Halls = #def.Halls,
		EndsAt = if run.Phase == "Hall" or run.Phase == "Boss" then run.EndsAt else nil,
		Wipes = run.Wipes,
		ChestOpen = if run.Phase == "Cleared" then run.Opened[player.UserId] == true else nil,
		ChestReady = if run.Phase == "Cleared" then run.Eligible[player.UserId] == true else nil,
		ReturnAt = run.ReturnAt,
	}
end

local function sendState(player: Player)
	if player.Parent ~= nil and def then
		Net.fire("DungeonState", player, viewFor(player))
	end
end

local function broadcast()
	for _, player in Players:GetPlayers() do
		sendState(player)
	end
end

-- Map pieces ----------------------------------------------------------------------------------------------------------

local function checkpointCFrame(index: number): CFrame?
	for i = index, 1, -1 do
		for _, point in tagged("DungeonCheckpoint") do
			if hallOf(point) == i then
				local cf = cframeOf(point)
				if cf then
					return cf
				end
			end
		end
	end
	for _, point in tagged("DungeonSpawnPoint") do
		local cf = cframeOf(point)
		if cf then
			return cf
		end
	end
	return nil
end

local function openGate(hall: number)
	for _, gate in tagged("DungeonGate") do
		if hallOf(gate) == hall then
			local parts = partsOf(gate)
			local height = 0
			if gate:IsA("Model") then
				local _, size = gate:GetBoundingBox()
				height = size.Y
			elseif gate:IsA("BasePart") then
				height = gate.Size.Y
			end
			for _, part in parts do
				part.CanCollide = false
				part.Anchored = true
				TweenService:Create(
					part,
					TweenInfo.new(GATE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ CFrame = part.CFrame - Vector3.new(0, height + 0.5, 0) }
				):Play()
			end
		end
	end
end

local chestLook: { [BasePart]: { Transparency: number, CanCollide: boolean } } = {}

local function setChestVisible(visible: boolean)
	for part, look in chestLook do
		part.Transparency = if visible then look.Transparency else 1
		part.CanCollide = visible and look.CanCollide
	end
	if chestPrompt then
		chestPrompt.Enabled = visible
	end
end

local function setExitsEnabled(enabled: boolean)
	for _, prompt in exitPrompts do
		prompt.Enabled = enabled
	end
end

-- Return --------------------------------------------------------------------------------------------------------------

local function returnInfo(party: { number }?): { [string]: any }
	local record = run.Record
	return {
		RunId = if record then record.RunId else "dev",
		SourceJobId = if record then record.SourceJobId else nil,
		Party = party,
	}
end

local function returnPlayers(list: { Player }, party: { number }?)
	if TravelSvc and type(TravelSvc.ReturnToHub) == "function" then
		TravelSvc:ReturnToHub(list, returnInfo(party))
	else
		warn("[DungeonService] TravelService is missing; cannot return players")
	end
end

-- The party to re-form on Greenhaven: the run record's whole member list in its order (leader first). Every return
-- (early Leave, the end of the run, a kick-back) sends the same list, so PartyService sees one mutual list per run and
-- members who come back at different times still end up together. A Studio dev run has no record: players here.
local function partyList(): { number }
	local list = {}
	if run.Record then
		for _, id in run.Record.Members do
			table.insert(list, id)
		end
		return list
	end
	for _, player in players() do
		table.insert(list, player.UserId)
	end
	return list
end

local function scheduleReturn()
	if run.Ended then
		return
	end
	run.Ended = true
	run.ReturnParty = partyList()
	run.ReturnAt = now() + CONFIG.ExitDelay
	setExitsEnabled(true)
	task.delay(CONFIG.ExitDelay, function()
		announce("Returning", "Returning to Greenhaven...")
		returnPlayers(Players:GetPlayers(), run.ReturnParty)
	end)
end

-- Halls ---------------------------------------------------------------------------------------------------------------

local spawnBoss: () -> ()
local clearHall: (number) -> ()

local function packSize(hallDef: any, count: number): number
	return math.max(1, math.floor(hallDef.PackBase + hallDef.PackPerPlayer * (count - 1) + 0.5))
end

local function activateHall(hall: number)
	run.Phase = "Hall"
	run.Hall = hall
	run.Checkpoint = math.max(run.Checkpoint, hall)
	table.clear(run.HallAlive)
	local hallDef = def.Halls[hall]
	local count = math.max(1, #players())
	local size = packSize(hallDef, count)
	local spawned = 0
	local packIndex = 0
	for _, pack in tagged("DungeonPack") do
		if hallOf(pack) == hall then
			packIndex += 1
			local group = ("hall%d_pack%d"):format(hall, packIndex) -- each pack aggroes on its own
			local cf = cframeOf(pack)
			local monsterId = pack:GetAttribute("MonsterId")
			if type(monsterId) ~= "string" or Monsters[monsterId] == nil then
				monsterId = "ruin_skeleton"
			end
			local radius = pack:GetAttribute("Radius")
			radius = if type(radius) == "number" then radius else DEFAULT_PACK_RADIUS
			if cf then
				for _ = 1, size do
					local angle = rng:NextNumber(0, 2 * math.pi)
					local distance = radius * math.sqrt(rng:NextNumber())
					local point = cf.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
					local level = rng:NextInteger(hallDef.Level[1], hallDef.Level[2] or hallDef.Level[1])
					local model = spawnMonster(monsterId :: string, randomYaw(point), {
						Level = level,
						Respawn = false,
						Leash = CONFIG.HallLeash,
						Group = group,
					})
					if model then
						run.HallAlive[model] = true
						spawned += 1
					end
				end
			end
		end
	end
	broadcast()
	if spawned == 0 then
		if hasApi("Spawn") then
			warn(("[DungeonService] hall %d has no DungeonPack markers; it counts as cleared"):format(hall))
			task.delay(1, function()
				if run.Phase == "Hall" and run.Hall == hall then
					clearHall(hall)
				end
			end)
		else
			warn("[DungeonService] no monsters spawned (MonsterService:Spawn missing); use DevClearHall in Studio")
		end
	end
end

clearHall = function(hall: number)
	if run.Phase ~= "Hall" or run.Hall ~= hall then
		return
	end
	openGate(hall)
	if hall < #def.Halls then
		announce("HallCleared", ("Hall %d cleared. The gate opens."):format(hall))
		activateHall(hall + 1)
	else
		announce("HallCleared", "The last hall is clear. The Warden's chamber is open.")
		run.Phase = "Boss"
		run.Hall = #def.Halls
		run.Checkpoint = #def.Halls + 1
		spawnBoss()
		broadcast()
	end
end

-- Boss ----------------------------------------------------------------------------------------------------------------

local function arenaPart(): BasePart?
	for _, part in tagged("BossArena") do
		if part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function bossSpawnCFrame(): CFrame?
	for _, point in tagged("BossSpawn") do
		local cf = cframeOf(point)
		if cf then
			return cf
		end
	end
	return nil
end

local function inArena(position: Vector3): boolean
	local arena = arenaPart()
	if arena then
		return insidePart(arena, position)
	end
	local home = bossSpawnCFrame()
	return home ~= nil and (home.Position - position).Magnitude <= ARENA_FALLBACK_RADIUS
end

local function livingInArena(): { Player }
	local list = {}
	for _, player in players() do
		local root = rootOf(player)
		if root and isAlive(player) and inArena(root.Position) then
			table.insert(list, player)
		end
	end
	return list
end

local function bossFraction(): number
	local boss = run.Boss
	if not boss then
		return 1
	end
	local health = boss:GetAttribute("Health")
	local maxHealth = boss:GetAttribute("MaxHealth")
	if type(health) ~= "number" or type(maxHealth) ~= "number" or maxHealth <= 0 then
		return 1
	end
	return health / maxHealth
end

local function aliveAdds(): number
	local count = 0
	for model in run.AddsAlive do
		if model.Parent ~= nil then
			count += 1
		end
	end
	return count + run.AddsPending
end

local function summonAdds(wave: number)
	local boss = run.Boss
	if not boss or boss:GetAttribute("BrainSpawnsAdds") == true then
		return -- the Brain summons them itself
	end
	local adds = def.Boss.Adds
	local count = math.min(adds.Max, adds.Base + adds.PerPlayer * #players())
	local points = {}
	for _, point in tagged("BossAdds") do
		local cf = cframeOf(point)
		if cf then
			table.insert(points, cf.Position)
		end
	end
	if #points == 0 then
		local home = bossSpawnCFrame()
		if not home then
			return
		end
		for i = 1, count do
			local angle = (i / count) * 2 * math.pi
			table.insert(points, home.Position + Vector3.new(math.cos(angle) * 12, 0, math.sin(angle) * 12))
		end
	end
	announce("BossPhase", if wave == 1 then "The Warden calls the ruins to arms!" else "More bones answer the Warden's call!")
	for i = 1, count do
		local position = points[((i - 1) % #points) + 1]
		Net.fireNear("Effect", position, EFFECT_RADIUS, "Telegraph", {
			Position = position,
			Radius = ADD_TELEGRAPH_RADIUS,
			Duration = ADD_TELEGRAPH,
		})
		run.AddsPending += 1
		task.delay(ADD_TELEGRAPH, function()
			run.AddsPending -= 1
			if run.Phase ~= "Boss" or not run.BossEngaged then
				return
			end
			local targets = livingInArena()
			local model = spawnMonster(adds.MonsterId, randomYaw(position), {
				Level = adds.Level,
				Respawn = false,
				XPMultiplier = 0,
				NoLoot = true,
				Aggro = if #targets > 0 then targets[rng:NextInteger(1, #targets)] else nil,
				Group = "adds",
			})
			if model then
				run.AddsAlive[model] = true
			end
		end)
	end
end

local function checkBossHealth()
	if run.Phase ~= "Boss" or not run.BossEngaged then
		return
	end
	local fraction = bossFraction()
	for wave, at in def.Boss.Adds.AtHealth do
		if fraction <= at and not run.AddWaves[wave] then
			run.AddWaves[wave] = true
			if wave == 1 or aliveAdds() < SECOND_CALL_MAX_ALIVE then
				summonAdds(wave)
			end
		end
	end
end

spawnBoss = function()
	local home = bossSpawnCFrame()
	if not home then
		warn("[DungeonService] no BossSpawn in the map")
		return
	end
	local bossDef = def.Boss
	local monsterDef = Monsters[bossDef.MonsterId]
	local count = math.max(1, #players())
	local maxHealth = math.floor(bossDef.BaseHealth * (1 + bossDef.PerPlayer * (count - 1)) + 0.5)
	local look = home.LookVector * Vector3.new(1, 0, 1)
	local cframe = if look.Magnitude > 1e-3 then CFrame.lookAt(home.Position, home.Position + look.Unit) else CFrame.new(home.Position)
	local model = spawnMonster(bossDef.MonsterId, cframe, {
		Level = if monsterDef then monsterDef.Level[1] else nil,
		MaxHealth = maxHealth,
		Respawn = false,
		Group = "boss",
	})
	run.Boss = model
	if model then
		model:GetAttributeChangedSignal("Health"):Connect(checkBossHealth)
		-- The Brain flips Phase to 2 at 50 % and summons its own adds (BrainSpawnsAdds): announce it here.
		model:GetAttributeChangedSignal("Phase"):Connect(function()
			if run.Boss == model and run.BossEngaged and model:GetAttribute("Phase") == 2 then
				announce("BossPhase", "The Warden calls the ruins to arms!")
			end
		end)
	end
end

-- GDD 9.3: HP = BaseHealth * (1 + PerPlayer * (players - 1)), counted when the fight starts (design §4.4).
local function scaleBossAtEngage()
	local boss = run.Boss
	if not boss or not hasApi("SetMaxHealth") then
		return -- the spawn-time value stays
	end
	local bossDef = def.Boss
	local count = math.max(1, #players())
	local maxHealth = math.floor(bossDef.BaseHealth * (1 + bossDef.PerPlayer * (count - 1)) + 0.5)
	-- Only an untouched boss is rescaled: SetMaxHealth also refills, which would undo damage already dealt.
	local health = boss:GetAttribute("Health")
	local current = boss:GetAttribute("MaxHealth")
	if type(health) == "number" and type(current) == "number" and health < current then
		return
	end
	if current ~= maxHealth then
		local ok, err = pcall(MonsterSvc.SetMaxHealth, MonsterSvc, boss, maxHealth)
		if not ok then
			warn("[DungeonService] SetMaxHealth failed: " .. tostring(err))
		end
	end
end

local function despawnAdds()
	for model in run.AddsAlive do
		despawn(model)
	end
	table.clear(run.AddsAlive)
end

local function wipe(reason: string)
	run.Wipes += 1
	run.BossEngaged = false
	table.clear(run.AddWaves)
	despawnAdds()
	local boss = run.Boss
	if boss then
		if hasApi("Reset") then
			local ok, err = pcall(MonsterSvc.Reset, MonsterSvc, boss)
			if not ok then
				warn("[DungeonService] Reset failed: " .. tostring(err))
			end
		else
			missingApi("Reset")
		end
	end
	announce("Wipe", reason)
	broadcast()
end

local function onBossKilled(contributors: { Player })
	if run.Phase ~= "Boss" then
		return
	end
	run.Phase = "Cleared"
	run.Boss = nil
	run.BossEngaged = false
	run.ClearedAt = now()
	despawnAdds()

	local bossId = def.Boss.MonsterId
	local monsterDef = Monsters[bossId]
	local xp = if monsterDef and monsterDef.XP then tonumber(monsterDef.XP[1]) or 0 else 0
	-- Contributors as a list of players (the contract) or a player -> damage map: accept both.
	local got: { [Player]: boolean } = {}
	for key, value in contributors :: any do
		if typeof(key) == "Instance" and key:IsA("Player") then
			got[key] = true
		elseif typeof(value) == "Instance" and value:IsA("Player") then
			got[value] = true
		end
	end
	for _, player in players() do
		run.Eligible[player.UserId] = true
		-- MonsterService already rewarded contributors; everyone else in the run gets the same boss XP (design §4.5).
		if not got[player] then
			if xp > 0 and CharacterSvc then
				local ok, err = pcall(CharacterSvc.AddXP, CharacterSvc, player, xp)
				if not ok then
					warn("[DungeonService] AddXP failed: " .. tostring(err))
				end
			end
			GameEvents.Fire(player, "Kill", bossId)
		end
	end

	setChestVisible(true)
	local seconds = math.floor(run.ClearedAt - run.StartedAt)
	announce("Cleared", ("%s cleared in %d:%02d! Open the chest."):format(def.Name, seconds // 60, seconds % 60))
	scheduleReturn()
	broadcast()
end

-- Chest ---------------------------------------------------------------------------------------------------------------

local function rollRange(range: { number }?): number
	if not range then
		return 0
	end
	local lo = math.floor(range[1] or 0)
	local hi = math.floor(range[2] or lo)
	if hi < lo then
		lo, hi = hi, lo
	end
	return if hi <= 0 then 0 else rng:NextInteger(math.max(0, lo), hi)
end

-- The profile's record for this dungeon (profile v4, session A; created here if the migration has not landed yet).
local function dungeonRecord(data: { [string]: any }): { [string]: any }
	if type(data.Dungeon) ~= "table" then
		data.Dungeon = {}
	end
	local rec = data.Dungeon[dungeonId]
	if type(rec) ~= "table" then
		rec = {}
		data.Dungeon[dungeonId] = rec
	end
	rec.LastFullDay = tonumber(rec.LastFullDay) or 0
	rec.Clears = tonumber(rec.Clears) or 0
	rec.BestTime = tonumber(rec.BestTime) or 0
	return rec
end

local function openChest(player: Player)
	if run.Phase ~= "Cleared" or not run.Eligible[player.UserId] then
		message(player, "This chest is not yours to open.")
		return
	end
	if run.Opened[player.UserId] then
		message(player, "You already opened the chest.")
		return
	end
	local root = rootOf(player)
	if not root or not chestPart or (root.Position - chestPart.Position).Magnitude > Balance.Interact.Distance + CHEST_DISTANCE_GRACE then
		return
	end
	local data = PlayerData:Get(player)
	if type(data) ~= "table" then
		return
	end

	-- One synchronous block from here (GDD 17.3): check, roll, give, mark, save.
	local chest = def.Chest
	local rec = dungeonRecord(data)
	local today = os.time() // 86400
	local full = rec.LastFullDay < today
	local tableId = if full then chest.Full else chest.Reduced
	local lootTable = LootTables[tableId]
	if type(lootTable) ~= "table" then
		warn("[DungeonService] missing loot table " .. tostring(tableId))
		return
	end
	local blueprint = if full then chest.Blueprint else nil

	-- Room for every stack this chest could give (worst case, before rolling: no reroll by failing on purpose).
	local possible: { [string]: boolean } = {}
	for _, drop in lootTable.Drops or {} do
		if Items[drop.Id] then
			possible[drop.Id] = true
		end
	end
	if blueprint and Items[blueprint.Item] then
		possible[blueprint.Item] = true
	end
	local needed = 0
	for id in possible do
		if Inventory:CountStack(player, id) == 0 then
			needed += 1
		end
	end
	local free = Inventory:FreeSlots(player)
	if needed > free then
		message(player, ("Free %d inventory slot%s, then open the chest."):format(needed - free, if needed - free == 1 then "" else "s"))
		return
	end

	local grants: { [string]: number } = {}
	local order: { string } = {}
	local function add(id: string, count: number)
		if count <= 0 then
			return
		end
		if not grants[id] then
			table.insert(order, id)
		end
		grants[id] = (grants[id] or 0) + count
	end
	for _, drop in lootTable.Drops or {} do
		if Items[drop.Id] and rng:NextNumber() < (tonumber(drop.Chance) or 0) then
			add(drop.Id, rollRange(drop.Count))
		end
	end
	local gotBlueprint = false
	if blueprint then
		if type(data.Counters) ~= "table" then
			data.Counters = {}
		end
		local pity = tonumber(data.Counters[blueprint.Counter]) or 0
		gotBlueprint = pity + 1 >= blueprint.PityChests or rng:NextNumber() < blueprint.Chance
		if gotBlueprint then
			add(blueprint.Item, 1)
			data.Counters[blueprint.Counter] = 0
		else
			data.Counters[blueprint.Counter] = pity + 1
		end
	end

	local gold = rollRange(lootTable.Gold)
	local goldGiven = 0
	if gold > 0 and Economy:AddGold(player, gold, "DungeonChest:" .. dungeonId) then
		goldGiven = gold
	end
	local given = {}
	for _, id in order do
		if Inventory:AddStack(player, id, grants[id]) then
			table.insert(given, { Id = id, Count = grants[id] })
		else
			warn(("[DungeonService] chest AddStack %s x%d failed for %s"):format(id, grants[id], player.Name))
		end
	end

	if full then
		rec.LastFullDay = today
	end
	rec.Clears += 1
	local duration = math.max(1, math.floor(run.ClearedAt - run.StartedAt))
	if rec.BestTime <= 0 or duration < rec.BestTime then
		rec.BestTime = duration
	end
	run.Opened[player.UserId] = true
	PlayerData:Replicate(player, "Dungeon")
	PlayerData:SaveNow(player)

	GameEvents.Fire(player, "DungeonClear", dungeonId)
	Net.fire("Notify", player, "Loot", { Gold = goldGiven, Items = given })
	message(
		player,
		if full then "The Warden's chest: today's full reward." else "The Warden's chest: reduced reward (today's full chest is claimed)."
	)
	sendState(player)
end

local function setupChest()
	local found: Instance? = nil
	for _, instance in tagged("DungeonChest") do
		found = instance
		break
	end
	if not found then
		local home = bossSpawnCFrame()
		if not home then
			return
		end
		local part = Instance.new("Part")
		part.Name = "WardenChest"
		part.Size = Vector3.new(4, 3, 3)
		part.Color = Color3.fromRGB(110, 80, 45)
		part.Material = Enum.Material.Wood
		part.Anchored = true
		part.CFrame = home * CFrame.new(0, 0, -10)
		part.Parent = workspace
		found = part
		warn("[DungeonService] no DungeonChest in the map; using a placeholder chest near the boss")
	end
	local instance = found :: Instance
	local host: BasePart? = nil
	for _, part in partsOf(instance) do
		chestLook[part] = { Transparency = part.Transparency, CanCollide = part.CanCollide }
		host = host or part
	end
	if instance:IsA("Model") and instance.PrimaryPart then
		host = instance.PrimaryPart
	end
	if not host then
		return
	end
	chestPart = host
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ChestPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Warden's Chest"
	prompt.HoldDuration = CONFIG.ChestHold
	prompt.MaxActivationDistance = Balance.Interact.Distance
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Interaction", "DungeonChest")
	prompt.Parent = host
	prompt.Triggered:Connect(openChest)
	chestPrompt = prompt
	setChestVisible(false)
end

local function setupExits()
	for _, instance in tagged("DungeonExit") do
		local host: BasePart? = nil
		for _, part in partsOf(instance) do
			host = host or part
		end
		if instance:IsA("Model") and instance.PrimaryPart then
			host = instance.PrimaryPart
		end
		if host then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "ExitPrompt"
			prompt.ActionText = "Return to Greenhaven"
			prompt.ObjectText = def.Name
			prompt.HoldDuration = 0.5
			prompt.MaxActivationDistance = Balance.Interact.Distance
			prompt.RequiresLineOfSight = false
			prompt.Enabled = false
			prompt:SetAttribute("Interaction", "DungeonExit")
			prompt.Parent = host
			prompt.Triggered:Connect(function(player: Player)
				if run.Phase == "Cleared" or run.Phase == "Failed" then
					returnPlayers({ player }, run.ReturnParty)
				end
			end)
			table.insert(exitPrompts, prompt)
		end
	end
end

-- Run lifecycle -------------------------------------------------------------------------------------------------------

local function fail(reason: string)
	if run.Phase == "Cleared" or run.Phase == "Failed" then
		return
	end
	run.Phase = "Failed"
	for model in run.HallAlive do
		despawn(model)
	end
	table.clear(run.HallAlive)
	despawnAdds()
	if run.Boss then
		despawn(run.Boss)
		run.Boss = nil
	end
	run.BossEngaged = false
	announce("Failed", reason)
	scheduleReturn()
	broadcast()
end

local function timeLimit(): number
	if IS_STUDIO then
		local dev = workspace:GetAttribute("DevTimeLimit")
		if type(dev) == "number" and dev > 0 then
			return dev
		end
	end
	return CONFIG.TimeLimit
end

local function startRun()
	if run.Phase ~= "Waiting" then
		return
	end
	run.StartedAt = now()
	run.EndsAt = run.StartedAt + timeLimit()
	announce("Started", def.Name .. ": clear the three halls and defeat the Ruin Warden.")
	activateHall(1)
end

local function onDied(model: Model, _monsterId: string?, contributors: { Player }?)
	if run.HallAlive[model] then
		run.HallAlive[model] = nil
		if next(run.HallAlive) == nil and run.Phase == "Hall" then
			clearHall(run.Hall)
		end
	elseif run.AddsAlive[model] then
		run.AddsAlive[model] = nil
	elseif model == run.Boss then
		onBossKilled(contributors or {})
	end
end

-- Arena, wipe, time limit, and a safety net for deaths the Died signal did not report.
local function tick()
	if run.Phase == "Waiting" then
		if not run.Ready then
			return
		end
		local here = players()
		local expected = 0
		if run.Record then
			expected = #run.Record.Members
		end
		local waited = os.clock() - run.BootAt
		if #here > 0 and (run.Dev and waited >= DEV_JOIN_WINDOW or (expected > 0 and #here >= expected) or waited >= CONFIG.ArrivalWait) then
			startRun()
		end
		return
	end
	if run.Phase ~= "Hall" and run.Phase ~= "Boss" then
		return
	end

	-- Collect first: onDied changes HallAlive, and a table must not change while it is being iterated.
	local gone: { Model } = {}
	for model in run.HallAlive do
		if model.Parent == nil then
			table.insert(gone, model)
		end
	end
	for _, model in gone do
		onDied(model, nil, nil)
	end
	table.clear(gone)
	for model in run.AddsAlive do
		if model.Parent == nil then
			table.insert(gone, model)
		end
	end
	for _, model in gone do
		run.AddsAlive[model] = nil
	end

	local t = now()
	local remaining = run.EndsAt - t
	for _, mark in CONFIG.TimeWarnings do
		if remaining <= mark and not run.Warned[mark] then
			run.Warned[mark] = true
			announce("TimeWarning", ("%d:%02d left."):format(mark // 60, mark % 60))
		end
	end
	if remaining <= 0 then
		fail("Time is up. The ruins seal their treasure.")
		return
	end

	if run.Phase == "Boss" and run.Boss then
		if run.Boss.Parent == nil then
			onDied(run.Boss, nil, nil)
			return
		end
		local inside = livingInArena()
		if not run.BossEngaged then
			if #inside > 0 then
				scaleBossAtEngage()
				run.BossEngaged = true
				run.LastPresence = os.clock()
				announce("BossPhase", "The Ruin Warden awakens!")
				broadcast()
			end
			return
		end
		local anyAlive = false
		for _, player in players() do
			if isAlive(player) then
				anyAlive = true
				break
			end
		end
		if not anyAlive then
			wipe("The party has fallen. The Warden resets.")
		elseif #inside > 0 then
			run.LastPresence = os.clock()
		elseif os.clock() - run.LastPresence >= CONFIG.BossResetDelay then
			wipe("The arena is empty. The Warden resets.")
		end
	end
end

-- Arrival -------------------------------------------------------------------------------------------------------------

local function validRecord(value: any): RunRecord?
	if type(value) ~= "table" or value.V ~= 1 or type(value.RunId) ~= "string" or type(value.Members) ~= "table" then
		return nil
	end
	local members = {}
	for _, id in value.Members do
		if type(id) == "number" and id >= 1 and id == math.floor(id) then
			table.insert(members, id)
		end
	end
	if #members == 0 or #members > Balance.Party.MaxSize then
		return nil
	end
	return {
		RunId = string.sub(value.RunId, 1, 64),
		DungeonId = if type(value.DungeonId) == "string" then value.DungeonId else "",
		Leader = if type(value.Leader) == "number" then value.Leader else nil,
		Members = members,
		SourceJobId = if type(value.SourceJobId) == "string" then string.sub(value.SourceJobId, 1, 64) else nil,
		PartyId = if type(value.PartyId) == "string" then value.PartyId else nil,
	}
end

local function readRecord(): RunRecord?
	local map = MemoryStoreService:GetHashMap(RUN_MAP)
	for attempt = 1, RECORD_TRIES do
		local ok, value = pcall(function()
			return map:GetAsync(game.PrivateServerId)
		end)
		if ok then
			local record = validRecord(value)
			if record then
				return record
			end
			if value ~= nil then
				warn("[DungeonService] run record has an unexpected shape")
				return nil
			end
		else
			warn(("[DungeonService] run record read %d/%d failed: %s"):format(attempt, RECORD_TRIES, tostring(value)))
		end
		task.wait(1)
	end
	return nil
end

-- Fallback when MemoryStore failed: the first arrival's TeleportData. Safe enough: only our servers know the access code.
local function recordFromTeleportData(player: Player): RunRecord?
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return nil
	end
	return validRecord(joinData.TeleportData)
end

local function admit(player: Player)
	if run.Public then
		if TravelSvc then
			TravelSvc:SendToHub(player, "The Ancient Ruins open only through their gate in Greenhaven.")
		end
		return
	end
	if not run.Ready or run.Dev then
		return
	end
	if not run.Allowed[player.UserId] then
		if TravelSvc then
			TravelSvc:SendToHub(player, "You are not part of this run.")
		end
	end
end

local function boot()
	if not IS_STUDIO and game.PrivateServerId == "" then
		run.Public = true
		for _, player in Players:GetPlayers() do
			admit(player)
		end
		return
	end

	local record: RunRecord? = nil
	if game.PrivateServerId ~= "" then
		record = readRecord()
		if not record then
			-- Wait for a first arrival and use its TeleportData.
			local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
			record = recordFromTeleportData(first)
			if record then
				warn("[DungeonService] using TeleportData for the run (MemoryStore record missing)")
			end
		end
	end

	if record then
		run.Record = record
		for _, id in record.Members do
			run.Allowed[id] = true
		end
		if record.DungeonId ~= "" and record.DungeonId ~= dungeonId and (Dungeons :: any)[record.DungeonId] then
			warn(("[DungeonService] record names %s, this Place runs %s"):format(record.DungeonId, dungeonId))
		end
	elseif IS_STUDIO then
		run.Dev = true
		print("[DungeonService] Studio dev run: players who join in the first seconds take part")
	else
		-- No record and no TeleportData: admit whoever is here (only our servers can send players here).
		warn("[DungeonService] no run record; admitting the players present")
		run.Dev = true
	end
	run.BootAt = os.clock()
	run.Ready = true
	for _, player in Players:GetPlayers() do
		admit(player)
	end
	broadcast()
end

-- Public API ----------------------------------------------------------------------------------------------------------

-- CharacterService respawn provider: the checkpoint of the furthest opened hall.
function DungeonService:GetRespawnCFrame(_player: Player): CFrame?
	local cf = checkpointCFrame(run.Checkpoint)
	if not cf then
		return nil
	end
	local offset = Vector3.new(rng:NextNumber(-3, 3), SPAWN_HEIGHT, rng:NextNumber(-3, 3))
	local look = cf.LookVector * Vector3.new(1, 0, 1)
	local position = cf.Position + offset
	return if look.Magnitude > 1e-3 then CFrame.lookAt(position, position + look.Unit) else CFrame.new(position)
end

function DungeonService:GetPhase(): string
	return run.Phase
end

-- Studio dev hooks (execute_luau) ---------------------------------------------------------------------------------------

local function devOnly(): boolean
	if not IS_STUDIO then
		warn("[DungeonService] dev hooks work only in Studio")
		return false
	end
	return true
end

function DungeonService:DevClearHall()
	if not devOnly() or run.Phase ~= "Hall" then
		return
	end
	local hall = run.Hall
	for model in run.HallAlive do
		despawn(model)
	end
	table.clear(run.HallAlive)
	clearHall(hall)
end

function DungeonService:DevSkipToBoss()
	if not devOnly() then
		return
	end
	if run.Phase == "Waiting" then
		startRun()
	end
	local guard = 0
	while run.Phase == "Hall" and guard < 10 do
		guard += 1
		self:DevClearHall()
	end
end

function DungeonService:DevSetBossHealth(fraction: number)
	if not devOnly() or not run.Boss or not hasApi("ApplyDamage") then
		return
	end
	local boss = run.Boss :: Model
	local health = boss:GetAttribute("Health")
	local maxHealth = boss:GetAttribute("MaxHealth")
	if type(health) == "number" and type(maxHealth) == "number" then
		local target = math.clamp(fraction, 0, 1) * maxHealth
		if health > target then
			MonsterSvc:ApplyDamage(boss, health - target, nil)
		end
	end
end

function DungeonService:DevResetDaily(player: Player)
	if not devOnly() then
		return
	end
	local data = PlayerData:Get(player)
	if type(data) == "table" then
		dungeonRecord(data).LastFullDay = 0
		PlayerData:Replicate(player, "Dungeon")
	end
end

function DungeonService:DevEndRun(result: string)
	if not devOnly() then
		return
	end
	if result == "Cleared" then
		if run.Phase ~= "Boss" then
			self:DevSkipToBoss()
		end
		if run.Phase == "Boss" then
			if run.Boss then
				despawn(run.Boss)
			end
			onBossKilled({})
		end
	else
		fail("Dev: the run was ended.")
	end
end

-- Service lifecycle ---------------------------------------------------------------------------------------------------

function DungeonService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	Economy = registry.EconomyService
	Inventory = registry.InventoryService
	CharacterSvc = registry.CharacterService
	MonsterSvc = registry.MonsterService
	TravelSvc = registry.TravelService

	local placeKey = nil
	for key, place in Places :: any do
		if type(place) == "table" and place.PlaceId == game.PlaceId and place.DungeonId then
			placeKey = key
		end
	end
	local id = if placeKey then (Places :: any)[placeKey].DungeonId else "ancient_ruins" -- Studio DevPlaceMode default
	dungeonId = id
	def = (Dungeons :: any)[id]
	assert(def, "[DungeonService] unknown dungeon " .. tostring(id))
end

function DungeonService:Start()
	if mode ~= "Dungeon" then
		warn("[DungeonService] not a dungeon Place; idle")
		return
	end

	if MonsterSvc and MonsterSvc.Died and type(MonsterSvc.Died.Connect) == "function" then
		MonsterSvc.Died:Connect(onDied)
	else
		missingApi("Died")
	end

	Net.on("DungeonLeave", function(player: Player)
		returnPlayers({ player }, run.ReturnParty or partyList())
	end)

	Players.PlayerAdded:Connect(admit)
	PlayerData.Loaded:Connect(function(player: Player)
		sendState(player)
	end)

	setupChest()
	setupExits()

	task.spawn(boot)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(tick)
			if not ok then
				warn("[DungeonService] tick error: " .. tostring(err))
			end
		end
	end)
end

return DungeonService
