--!strict
-- Small games and events in the zones (PLAN-1.0; Meadow v4 places "stones", "well", "bubble", "chute", "raid",
-- "frogs", "signal", "lamb"; design: docs/dev-notes/sessions/I-activities.md). Session I.
-- Data: Data/ZoneEvents.Activities (one entry per game, keyed by id) and ZoneEvents.ActivitySettings. A new game of an
-- existing Kind is a data entry plus tagged map parts; nothing here changes.
--
-- Map (H's markers, concepts/27-world/v4-zones/SMALL-GAMES.md): a Folder workspace.Map.Games.<GameId> holding an
-- invisible part Root tagged ActivitySettings.Tag ("MiniGame") with attributes GameId (a key of Activities) and
-- Radius, plus named points beside it. A point's name gives its role through ActivitySettings.Points (Stone_3 ->
-- Piece with Index 3; Spring_1 -> Pad; Top -> Start; WolfFrom_2 -> Spawn ...); a Role attribute overrides the name.
-- The Root itself is the Offering's Use spot. Roles per Kind:
--   Sequence  "Piece" with Note = 1..Pieces (stones, frogs)
--   Offering  "Use" (the well's prompt spot)
--   Launcher  "Pad" (each spring)
--   Slide     "Start", "Path" with Index = 1..n (in order), "End"
--   Defend    "Door" (the prompt and the thing held), "Spawn" (one or more monster spots)
--   Beacon    "Fire" (the prompt; descendants with Role "Flame" are lights and emitters it switches on), "Horn"
--             (optional: where the town's answer comes from)
--   Escort    "Lamb" (where the lamb waits), "Pen" (the goal), "Spawn" (wolf spots)
-- A game whose Place is not this server's, whose data is broken, or whose parts are missing stays off silently (one
-- warn in Studio): it gets no prompt, so no prompt ever does nothing.
--
-- Rewards (server only): Reward = { Table?, XP?, Gold? }, at most once per UTC day per player and game when Daily is
-- set (profile Counters["Act_<id>"] = day number). Small and never needed for progress. Each reward fires GameEvents
-- "Activity" (id) for E's dailies. The game itself stays playable after the day's reward (no reward, no prompt
-- hidden) except a paid Offering, which hides on the client once used today.
--
-- Client: Notify "Activity" { Event, Id, ... } (ActivityController shows it; Toasts ignore the kind):
--   Note { Note, Part, Position, By }     a piece sounded (nearby players)    Wrong {}    Solved { By, Chest?, Position }
--   Song { Notes, Parts, Gap, Timeout }   an Echo game's song for this player to repeat
--   Blessed { Seconds, Part, Position }   Slide { Points, Speed }    Beacon { Part, Position, HornDelay, Horn?, By }
--   Defend { Phase = "Start"|"Won"|"Lost", By? }                     Escort { Phase = "Start"|"Smelled"|"Won"|"Lost" }
-- Player attributes: ActivityDay (UTC day number) and ActivityDone ("id1,id2"), today's used daily rewards.
-- Root attributes (replicated): ActivityOn; Defend State, EndsAt, Integrity, IntegrityMax; Beacon LitUntil; Escort
-- State, LambUser. Points get Role and Index (from their names); Launcher pads get Offset.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Places = require(Data:WaitForChild("Places")) :: any
local ZoneEvents = require(Data:WaitForChild("ZoneEvents")) :: any
local Net = require(Shared:WaitForChild("Net"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local IS_STUDIO = RunService:IsStudio()
local PROMPT_NAME = "ActivityPrompt"
local NEAR = 90 -- studs: players this close hear notes and see shared events
local DAY = 86400

-- Point names -> roles (overridden by ActivitySettings.Points).
local POINTS = {
	Stone = "Piece",
	Frog = "Piece",
	Note = "Piece", -- a neutral name for any sounding piece (trunks, chains, strings)
	Chest = "Chest",
	Water = "Water",
	Spring = "Pad",
	Top = "Start",
	Path = "Path",
	Bottom = "End",
	Door = "Door",
	WolfFrom = "Spawn",
	Fire = "Fire",
	Flame = "Flame",
	Horn = "Horn",
	Start = "Lamb",
	Goal = "Pen",
}

-- Roles that take one point only (the first one found is used; more is a map mistake).
local SINGLE_ROLES = { Chest = true, Water = true, Use = true, Start = true, End = true, Door = true, Fire = true,
	Horn = true, Pen = true }

local DEFAULTS = {
	Tag = "MiniGame",
	IdAttribute = "GameId",
	Range = 10,
	NoteTimeout = 8, -- s between notes before a Sequence resets
	SongGap = 0.7, -- s between an Echo song's notes
	SongTimeout = 30, -- s to repeat a song
}

type Activity = {
	Id: string,
	Def: { [string]: any },
	Root: Instance,
	Roles: { [string]: { Instance } },
	Prompts: { ProximityPrompt },
	State: { [string]: any },
}

local ActivityService = {}

local PlayerData: any = nil
local Character: any = nil
local Combat: any = nil
local Economy: any = nil
local Loot: any = nil
local Monsters: any = nil
local Mount: any = nil

local settings: { [string]: any } = {}
local activities: { [string]: Activity } = {}
local warned: { [string]: boolean } = {}
local busy: { [Player]: boolean } = {}
-- Event monsters by model, while alive: MonsterService pools models, so a dead one is dropped at once (its model may
-- come back as somebody else's monster). onDied gets the fighters.
type Owned = { List: { Model }, OnDied: ((Model, { Player }) -> ())? }
local owned: { [Model]: Owned } = {}
local placeKey = "Greenhaven"

-- Helpers ------------------------------------------------------------------------------------------------------------

local function setting(name: string): any
	local value = settings[name]
	if value == nil then
		return DEFAULTS[name]
	end
	return value
end

local function warnOnce(key: string, text: string)
	if IS_STUDIO and not warned[key] then
		warned[key] = true
		warn("[ActivityService] " .. text)
	end
end

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function notify(player: Player, payload: { [string]: any })
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Activity", payload)
	end
end

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function rootPart(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function distance(player: Player, position: Vector3): number
	local root = rootPart(player)
	return if root then (root.Position - position).Magnitude else math.huge
end

local function playersNear(position: Vector3, radius: number): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if distance(player, position) <= radius then
			table.insert(list, player)
		end
	end
	return list
end

local function notifyNear(position: Vector3, radius: number, payload: { [string]: any })
	for _, player in playersNear(position, radius) do
		notify(player, payload)
	end
end

local function inCombat(player: Player): boolean
	return Combat ~= nil and type(Combat.IsInCombat) == "function" and Combat:IsInCombat(player) == true
end

local function sortedByIndex(list: { Instance }): { Instance }
	local copy = table.clone(list)
	table.sort(copy, function(a, b)
		return (tonumber(a:GetAttribute("Index")) or 0) < (tonumber(b:GetAttribute("Index")) or 0)
	end)
	return copy
end

local function rangeRoll(range: any, default: number): number
	if type(range) == "table" and type(range[1]) == "number" then
		local high = if type(range[2]) == "number" then range[2] else range[1]
		return math.random(math.floor(range[1]), math.floor(math.max(range[1], high)))
	end
	return if type(range) == "number" then range else default
end

-- The solid ground under a point: collidable world only (no characters, monsters, canopies or visual meshes).
local function groundAt(position: Vector3, ignore: { Instance }?, from: number?): Vector3?
	local list = if ignore then table.clone(ignore) else {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(list, other.Character)
		end
	end
	local runtime = workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(list, runtime)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = list
	params.RespectCanCollide = true
	local up = from or 6
	local hit = workspace:Raycast(position + Vector3.new(0, up, 0), Vector3.new(0, -(up + 40), 0), params)
	return if hit then hit.Position else nil
end

-- Daily rewards ------------------------------------------------------------------------------------------------------

local function today(): number
	return math.floor(os.time() / DAY)
end

local function counters(player: Player): { [string]: any }?
	if PlayerData == nil or type(PlayerData.GetCounters) ~= "function" then
		return nil
	end
	local value = PlayerData:GetCounters(player)
	return if type(value) == "table" then value else nil
end

-- One day's state in four small Counters keys, cleared when the UTC day changes (so 50+ chests never pile up):
--   ActDay = day number, ActDone = "id,id" (daily games rewarded), ActBless = the id that gave today's one blessing,
--   ActChests = "m3,m7,f12" (world chests opened, by each chest group's Short code and the chest's number).
local function dayState(player: Player): { [string]: any }?
	local c = counters(player)
	if not c then
		return nil
	end
	local day = today()
	if c.ActDay ~= day then
		c.ActDay = day
		c.ActDone = nil
		c.ActBless = nil
		c.ActChests = nil
		for key in c do
			if string.sub(key, 1, 4) == "Act_" then
				c[key] = nil -- an older build's one key per game
			end
		end
	end
	return c
end

local function listHas(list: any, key: string): boolean
	return type(list) == "string" and string.find("," .. list .. ",", "," .. key .. ",", 1, true) ~= nil
end

local function listAdd(list: any, key: string): string
	return if type(list) == "string" and list ~= "" then list .. "," .. key else key
end

local function listCount(list: any): number
	if type(list) ~= "string" or list == "" then
		return 0
	end
	local _, commas = string.gsub(list, ",", "")
	return commas + 1
end

-- Today's state rides on player attributes (replicated, so a client that starts late still sees it):
-- ActivityDay, ActivityDone ("id,id"), ActivityBless (id or ""), ActivityChests ("m3,f12").
local function sendState(player: Player)
	if player.Parent == nil then
		return
	end
	local c = dayState(player)
	if not c then
		return
	end
	player:SetAttribute("ActivityDay", c.ActDay)
	player:SetAttribute("ActivityDone", if type(c.ActDone) == "string" then c.ActDone else "")
	player:SetAttribute("ActivityBless", if type(c.ActBless) == "string" then c.ActBless else "")
	player:SetAttribute("ActivityChests", if type(c.ActChests) == "string" then c.ActChests else "")
end

-- Reward = { Table?, Gold?, XP? }: a loot roll (it sends its own Notify Loot), gold and XP.
local function giveReward(player: Player, reward: any, source: string)
	if type(reward) ~= "table" then
		return
	end
	if type(reward.Table) == "string" and Loot and type(Loot.RollTable) == "function" then
		local ok, err = pcall(Loot.RollTable, Loot, player, reward.Table)
		if not ok then
			warn("[ActivityService] RollTable failed: " .. tostring(err))
		end
	end
	if type(reward.Gold) == "number" and reward.Gold > 0 and Economy then
		Economy:AddGold(player, math.floor(reward.Gold), source)
		Net.fire("Notify", player, "Loot", { Gold = math.floor(reward.Gold), Items = {} })
	end
	if type(reward.XP) == "number" and reward.XP > 0 and Character then
		Character:AddXP(player, reward.XP)
	end
end

-- Gives the activity's reward (once a day when Daily). Returns false when today's reward was already taken; `quiet`
-- skips the "come back tomorrow" line (bystanders of a shared event who did not press anything).
local function grant(player: Player, activity: Activity, quiet: boolean?): boolean
	local def = activity.Def
	local id = activity.Id
	if player.Parent == nil or type(PlayerData:Get(player)) ~= "table" then
		return false
	end
	if def.Daily then
		local c = dayState(player)
		if not c then
			return false
		end
		if listHas(c.ActDone, id) then
			if not quiet then
				message(player, "You have had today's reward here. Come back tomorrow.")
			end
			return false
		end
		c.ActDone = listAdd(c.ActDone, id)
	end
	giveReward(player, def.Reward, "Activity:" .. id)
	GameEvents.Fire(player, "Activity", id)
	sendState(player)
	return true
end

-- Prompts ------------------------------------------------------------------------------------------------------------

local function makePrompt(activity: Activity, host: Instance, action: string, hold: number?): ProximityPrompt?
	if not host:IsA("BasePart") and not host:IsA("Attachment") then
		return nil
	end
	local existing = host:FindFirstChild(PROMPT_NAME)
	if existing and existing:IsA("ProximityPrompt") then
		existing:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = action
	prompt.ObjectText = tostring(activity.Def.Name or "")
	prompt.HoldDuration = hold or 0
	prompt.MaxActivationDistance = tonumber(activity.Def.Range) or setting("Range")
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Interaction", "Activity")
	prompt:SetAttribute("ActivityId", activity.Id)
	prompt.Parent = host
	table.insert(activity.Prompts, prompt)
	return prompt
end

-- Every Triggered goes through here: one handler per player at a time, alive players only.
local function onTrigger(prompt: ProximityPrompt, handler: (Player) -> ())
	prompt.Triggered:Connect(function(player: Player)
		if busy[player] or not isAlive(player) or type(PlayerData:Get(player)) ~= "table" then
			return
		end
		-- The server checks the distance itself (a little slack for latency).
		local at = prompt.Parent and positionOf(prompt.Parent)
		if not at or distance(player, at) > prompt.MaxActivationDistance + 6 then
			return
		end
		-- No small game on horseback: step down first.
		if Mount and type(Mount.IsMounted) == "function" and Mount:IsMounted(player) then
			Mount:Dismount(player)
		end
		busy[player] = true
		local ok, err = pcall(handler, player)
		busy[player] = nil
		if not ok then
			warn("[ActivityService] " .. prompt:GetFullName() .. ": " .. tostring(err))
		end
	end)
end

-- Sequence: stones (Order "Ascending": play Note 1..n in order) and frogs (Order "Echo": repeat a song) ---------------

local function sequenceNote(activity: Activity, part: Instance, note: number, by: Player)
	local position = positionOf(part)
	if position then
		notifyNear(position, NEAR, {
			Event = "Note",
			Id = activity.Id,
			Note = note,
			Part = part,
			Position = position,
			By = by.UserId,
		})
	end
end

local function setupSequence(activity: Activity): boolean
	local def = activity.Def
	local count = tonumber(def.Pieces) or 0
	local byNote: { [number]: Instance } = {}
	for _, piece in activity.Roles.Piece or {} do
		local note = tonumber(piece:GetAttribute("Note"))
		if note and note >= 1 and note <= count and note % 1 == 0 then
			byNote[note] = piece
		end
	end
	for note = 1, count do
		if not byNote[note] then
			warnOnce(activity.Id, ("%s: no Piece with Note %d"):format(activity.Id, note))
			return false
		end
	end
	local echo = def.Order == "Echo"
	-- Per player: Ascending { Next, At }; Echo { Song, Index, ReadyAt, ExpiresAt }.
	local progress: { [Player]: { [string]: any } } = {}
	activity.State.Progress = progress

	local function solved(player: Player)
		progress[player] = nil
		local position = positionOf(activity.Root)
		if position then
			local chest = (activity.Roles.Chest or {})[1]
			notifyNear(position, NEAR, {
				Event = "Solved",
				Id = activity.Id,
				By = player.UserId,
				Chest = chest,
				Position = if chest then positionOf(chest) else position,
			})
		end
		grant(player, activity)
	end

	local function wrong(player: Player)
		progress[player] = nil
		notify(player, { Event = "Wrong", Id = activity.Id })
	end

	for note = 1, count do
		local piece = byNote[note]
		local prompt = makePrompt(activity, piece, tostring(def.Prompt or "Play"))
		if not prompt then
			return false
		end
		onTrigger(prompt, function(player: Player)
			local now = os.clock()
			local state = progress[player]
			if echo then
				if not state or now > state.ExpiresAt then
					-- No song yet: this frog starts one for this player.
					local length = rangeRoll(def.Length, 4)
					local song, parts = {}, {}
					for i = 1, length do
						local n = math.random(1, count)
						song[i] = n
						parts[i] = byNote[n]
					end
					local gap = tonumber(def.Gap) or setting("SongGap")
					progress[player] = {
						Song = song,
						Index = 1,
						ReadyAt = now + gap * length,
						ExpiresAt = now + gap * length + setting("SongTimeout"),
					}
					notify(player, {
						Event = "Song",
						Id = activity.Id,
						Notes = song,
						Parts = parts,
						Gap = gap,
						Timeout = setting("SongTimeout"),
					})
					return
				end
				if now < state.ReadyAt - 0.3 then
					return -- still singing (the client keeps the prompts off until the song ends)
				end
				sequenceNote(activity, piece, note, player)
				if state.Song[state.Index] ~= note then
					wrong(player)
					return
				end
				state.Index += 1
				state.ExpiresAt = now + setting("SongTimeout")
				if state.Index > #state.Song then
					solved(player)
				end
				return
			end
			-- Ascending
			sequenceNote(activity, piece, note, player)
			if state and now - state.At > setting("NoteTimeout") then
				state = nil
			end
			local nextNote = if state then state.Next else 1
			if note ~= nextNote then
				-- A wrong stone ends the run; a 1 starts a new one at once.
				if state then
					notify(player, { Event = "Wrong", Id = activity.Id })
				end
				progress[player] = if note == 1 then { Next = 2, At = now } else nil
				return
			end
			if note == count then
				solved(player)
			else
				progress[player] = { Next = note + 1, At = now }
			end
		end)
	end
	return true
end

-- Offering: the well (pay, get a blessing) ---------------------------------------------------------------------------

local function setupOffering(activity: Activity): boolean
	local def = activity.Def
	local use = (activity.Roles.Use or {})[1] or activity.Root
	local blessing = def.Blessing
	if not use or type(blessing) ~= "table" then
		warnOnce(activity.Id, activity.Id .. ": needs a Use part and a Blessing")
		return false
	end
	-- Only blessings the game can actually give: a missing hook means no prompt.
	if blessing.Kind == "XPBoost" then
		if not Character or type(Character.AddXPBoost) ~= "function" then
			warnOnce(activity.Id, activity.Id .. ": CharacterService:AddXPBoost is missing (session A); the well is off")
			return false
		end
	else
		warnOnce(activity.Id, activity.Id .. ": unknown Blessing.Kind " .. tostring(blessing.Kind))
		return false
	end
	local cost = math.max(0, math.floor(tonumber(def.Cost) or 0))
	local prompt = makePrompt(activity, use, tostring(def.Prompt or "Toss a coin"))
	if not prompt then
		return false
	end
	if cost > 0 then
		prompt.ObjectText = ("%s (%d gold)"):format(tostring(def.Name or ""), cost)
	end
	onTrigger(prompt, function(player: Player)
		-- One blessing a day in all (the Wishing Well, the Hot Spring, ...): whichever comes first counts.
		local c = dayState(player)
		if not c then
			return
		end
		if type(c.ActBless) == "string" then
			local defs = ZoneEvents.Activities
			local first = if type(defs) == "table" then defs[c.ActBless] else nil
			local where = if type(first) == "table" and type(first.Name) == "string" then first.Name else "a spring"
			if c.ActBless == activity.Id then
				message(player, ("The %s has already blessed you today. Come back tomorrow."):format(tostring(def.Name)))
			else
				message(player, ("You've had today's blessing at the %s. Come back tomorrow!"):format(where))
			end
			return
		end
		if cost > 0 and not Economy:SpendGold(player, cost, "Activity:" .. activity.Id) then
			message(player, ("You need %d gold."):format(cost))
			return
		end
		local seconds = math.max(1, math.floor(tonumber(blessing.Seconds) or 600))
		local ok, given = pcall(Character.AddXPBoost, Character, player, seconds, activity.Id)
		if not ok or given == false then
			if cost > 0 then
				Economy:AddGold(player, cost, "Activity:" .. activity.Id .. ":refund")
			end
			if not ok then
				warn("[ActivityService] AddXPBoost failed: " .. tostring(given))
			end
			return -- AddXPBoost tells the player why (a full boost)
		end
		c.ActBless = activity.Id
		local water = (activity.Roles.Water or {})[1] or use
		notify(player, { Event = "Blessed", Id = activity.Id, Seconds = seconds, Part = water, Position = positionOf(water) })
		grant(player, activity) -- also sends the new state
	end)
	return true
end

-- Launcher: bubble springs (client physics; the server only staggers the pads) ---------------------------------------

local function setupLauncher(activity: Activity): boolean
	local pads = activity.Roles.Pad or {}
	if #pads == 0 then
		warnOnce(activity.Id, activity.Id .. ": no Pad parts")
		return false
	end
	local period = tonumber(activity.Def.Period) or 4
	for i, pad in pads do
		if pad:IsA("BasePart") then
			pad:SetAttribute("Offset", (i - 1) * period / #pads + math.random() * 0.4)
		end
	end
	return true
end

-- Slide: the flour chute (the server checks and clears the speed check; the client moves the character) -------------

local function setupSlide(activity: Activity): boolean
	local roles = activity.Roles
	local start = (roles.Start or {})[1]
	local finish = (roles.End or {})[1]
	local path = sortedByIndex(roles.Path or {})
	if not start or not finish or #path == 0 then
		warnOnce(activity.Id, activity.Id .. ": needs Start, Path (Index 1..n) and End")
		return false
	end
	local points: { Vector3 } = {}
	for _, node in { start, table.unpack(path) } do
		local position = positionOf(node)
		if position then
			table.insert(points, position)
		end
	end
	local finishAt = positionOf(finish)
	if not finishAt or #points < 2 then
		return false
	end
	table.insert(points, finishAt)
	local length = 0
	for i = 2, #points do
		length += (points[i] - points[i - 1]).Magnitude
	end
	local speed = tonumber(activity.Def.Speed) or 60
	local duration = length / speed
	local sliding: { [Player]: number } = {}
	activity.State.Sliding = sliding
	local prompt = makePrompt(activity, start, tostring(activity.Def.Prompt or "Slide"))
	if not prompt then
		return false
	end
	onTrigger(prompt, function(player: Player)
		if sliding[player] and os.clock() < sliding[player] then
			return
		end
		if inCombat(player) then
			message(player, "You can't slide in combat.")
			return
		end
		if Character and type(Character.IsRooted) == "function" and Character:IsRooted(player) then
			message(player, "You can't move right now.")
			return
		end
		local untilAt = os.clock() + duration + 1
		sliding[player] = untilAt
		notify(player, { Event = "Slide", Id = activity.Id, Points = points, Speed = speed })
		-- The speed check would flag the fast slide: skip its windows while it lasts.
		task.spawn(function()
			while player.Parent ~= nil and os.clock() < untilAt do
				if Character and type(Character.MarkTeleport) == "function" then
					Character:MarkTeleport(player)
				end
				task.wait(0.4)
			end
			if Character and type(Character.MarkTeleport) == "function" and player.Parent ~= nil then
				Character:MarkTeleport(player)
			end
		end)
		if activity.Def.Reward then
			-- At the bottom, not on the press.
			task.delay(duration, function()
				if player.Parent ~= nil and isAlive(player) then
					grant(player, activity)
				end
			end)
		end
	end)
	return true
end

-- Monster waves (Defend, Escort) -------------------------------------------------------------------------------------

local function spawnWave(
	activity: Activity,
	wave: { [string]: any },
	spawns: { Instance },
	center: Vector3,
	radius: number,
	group: string,
	list: { Model },
	onDied: ((Model, { Player }) -> ())?
): { Model }
	local out = {}
	if not Monsters or type(Monsters.Spawn) ~= "function" then
		return out
	end
	local near = playersNear(center, radius)
	-- Count is for one player; each extra player nearby adds PerExtraPlayer (fractions add up), up to MaxCount.
	local count = tonumber(wave.Count) or 1
	local extra = tonumber(wave.PerExtraPlayer)
	if extra and extra > 0 then
		count += math.max(0, #near - 1) * extra
	end
	count = math.floor(count + 1e-6)
	local cap = tonumber(wave.MaxCount)
	if cap then
		count = math.min(count, math.floor(cap))
	end
	for i = 1, count do
		-- No Spawn points: on a ring around the centre (the lamb's wolves come out of the grass).
		local position: Vector3?
		if #spawns > 0 then
			position = positionOf(spawns[((i - 1) % #spawns) + 1])
		else
			local angle = math.random() * math.pi * 2
			local ring = tonumber(wave.Ring) or 40
			local guess = center + Vector3.new(math.cos(angle) * ring, 0, math.sin(angle) * ring)
			position = groundAt(guess, nil, 30) or guess
		end
		if position then
			local jitter = Vector3.new(math.random(-30, 30) / 10, 0, math.random(-30, 30) / 10)
			local target = near[((i - 1) % math.max(1, #near)) + 1]
			local ok, model = pcall(Monsters.Spawn, Monsters, wave.MonsterId, CFrame.new(position + jitter), {
				Level = rangeRoll(wave.Level, 1),
				XPMultiplier = tonumber(activity.Def.XPMultiplier) or 0.5,
				NoLoot = true,
				Group = group,
				Aggro = target,
				Leash = radius + 40,
			})
			if ok and model then
				table.insert(out, model)
				table.insert(list, model)
				owned[model] = { List = list, OnDied = onDied }
			elseif not ok then
				warn("[ActivityService] Spawn failed: " .. tostring(model))
			end
		end
	end
	return out
end

local function onMonsterDied(model: Model, _id: string, fighters: { Player })
	local entry = owned[model]
	if not entry then
		return
	end
	owned[model] = nil
	local index = table.find(entry.List, model)
	if index then
		table.remove(entry.List, index)
	end
	if entry.OnDied then
		entry.OnDied(model, fighters)
	end
end

-- Removes the still-living monsters of `list` (they are all alive: the dead ones left it on Died).
local function despawnAll(list: { Model })
	for _, model in table.clone(list) do
		owned[model] = nil
		if Monsters and type(Monsters.Despawn) == "function" then
			pcall(Monsters.Despawn, Monsters, model)
		end
	end
	table.clear(list)
end

-- Defend: the raided stores (a group event; hold out for Duration while the wolves tear at the door) -----------------

local function setupDefend(activity: Activity): boolean
	local def = activity.Def
	local door = (activity.Roles.Door or {})[1]
	local spawns = activity.Roles.Spawn or {}
	local waves = def.Waves
	-- WolfFrom points are optional: without them the waves come from a ring around the door.
	if not door or type(waves) ~= "table" or #waves == 0 then
		warnOnce(activity.Id, activity.Id .. ": needs a Door point and Waves")
		return false
	end
	if not Monsters or type(Monsters.Spawn) ~= "function" then
		warnOnce(activity.Id, activity.Id .. ": MonsterService:Spawn is missing; the event is off")
		return false
	end
	local center = positionOf(door) :: Vector3
	local radius = tonumber(def.Radius) or tonumber(activity.Root:GetAttribute("Radius")) or 40
	local duration = tonumber(def.Duration) or 60
	local integrityMax = tonumber(def.Integrity) or 100
	local drain = tonumber(def.DrainPerMonster) or 2
	local cooldown = tonumber(def.Cooldown) or 600
	local minTime = tonumber(def.MinTime) or math.floor(duration / 3)
	local root = activity.Root
	root:SetAttribute("State", "Idle")
	local prompt = makePrompt(activity, door, tostring(def.Prompt or "Defend"), 0.5)
	if not prompt then
		return false
	end
	local group = "act_" .. activity.Id
	local hitters: { [Player]: boolean } = {}
	local present: { [Player]: number } = {}
	local spawned: { Model } = {}

	local function onDied(_model: Model, fighters: { Player })
		for _, fighter in fighters do
			hitters[fighter] = true
		end
	end

	local function finish(won: boolean)
		root:SetAttribute("State", "Cooldown")
		root:SetAttribute("EndsAt", workspace:GetServerTimeNow() + cooldown)
		despawnAll(spawned)
		local phase = if won then "Won" else "Lost"
		notifyNear(center, radius + NEAR, { Event = "Defend", Id = activity.Id, Phase = phase })
		if won then
			for player, seconds in present do
				if player.Parent ~= nil and seconds >= minTime and hitters[player] then
					grant(player, activity, true)
				end
			end
		end
		table.clear(hitters)
		table.clear(present)
		task.delay(cooldown, function()
			root:SetAttribute("State", "Idle")
			root:SetAttribute("EndsAt", nil)
			prompt.Enabled = true
		end)
	end

	onTrigger(prompt, function(player: Player)
		if root:GetAttribute("State") ~= "Idle" then
			return
		end
		prompt.Enabled = false
		local startedAt = os.clock()
		root:SetAttribute("State", "Running")
		root:SetAttribute("EndsAt", workspace:GetServerTimeNow() + duration)
		root:SetAttribute("IntegrityMax", integrityMax)
		root:SetAttribute("Integrity", integrityMax)
		notifyNear(center, radius + NEAR, { Event = "Defend", Id = activity.Id, Phase = "Start", By = player.UserId })
		task.spawn(function()
			local integrity = integrityMax
			local nextWave = 1
			local last = os.clock()
			local function step(): boolean? -- true/false = won/lost, nil = still running
				local now = os.clock()
				local dt = now - last
				last = now
				local elapsed = now - startedAt
				while nextWave <= #waves and elapsed >= (tonumber(waves[nextWave].At) or 0) do
					spawnWave(activity, waves[nextWave], spawns, center, radius, group, spawned, onDied)
					nextWave += 1
				end
				for _, p in playersNear(center, radius) do
					present[p] = (present[p] or 0) + dt
				end
				integrity -= #spawned * drain * dt
				root:SetAttribute("Integrity", math.max(0, math.floor(integrity)))
				if integrity <= 0 then
					return false
				end
				if elapsed >= duration then
					return true
				end
				return nil
			end
			while true do
				task.wait(0.5)
				local ok, result = pcall(step)
				if not ok then
					warn("[ActivityService] " .. activity.Id .. ": " .. tostring(result))
					finish(false)
					return
				elseif result ~= nil then
					finish(result)
					return
				end
			end
		end)
	end)
	return true
end

-- Beacon: the signal fire (light it; the town's horn answers) ------------------------------------------------------

local function setFlames(activity: Activity, on: boolean)
	-- Our own flame on the Fire point (H places only the hearth), plus any Flame lights or emitters H adds.
	local fire = (activity.Roles.Fire or {})[1]
	if fire and fire:IsA("BasePart") then
		local made = fire:FindFirstChild("ActivityFlame")
		if on and not made then
			local holder = Instance.new("Attachment")
			holder.Name = "ActivityFlame"
			holder.Parent = fire
			-- Flame = "Fire" (default: a real fire) or "Light" (only a glow, e.g. the Elder blossom).
			local glowOnly = activity.Def.Flame == "Light"
			if not glowOnly then
				local flame = Instance.new("Fire")
				flame.Size = tonumber(activity.Def.FlameSize) or 12
				flame.Heat = 18
				flame.Color = Color3.fromRGB(255, 150, 60)
				flame.SecondaryColor = Color3.fromRGB(255, 220, 120)
				flame.Parent = holder
			end
			local light = Instance.new("PointLight")
			light.Range = if glowOnly then 60 else 40
			light.Brightness = 4
			light.Color = if typeof(activity.Def.LightColor) == "Color3"
				then activity.Def.LightColor
				else Color3.fromRGB(255, 170, 90)
			light.Parent = holder
		elseif not on and made then
			made:Destroy()
		end
	end
	for _, flame in activity.Roles.Flame or {} do
		if flame:IsA("ParticleEmitter") or flame:IsA("Fire") or flame:IsA("Light") or flame:IsA("Smoke") then
			local effect: any = flame
			effect.Enabled = on
		end
	end
	-- Role "Flame" on a part: also any light or emitter inside it.
	for _, holder in activity.Roles.Flame or {} do
		for _, child in holder:GetDescendants() do
			if child:IsA("ParticleEmitter") or child:IsA("Fire") or child:IsA("Light") or child:IsA("Smoke") then
				local effect: any = child
				effect.Enabled = on
			end
		end
	end
	-- Glow = "ElderGlow": every part of that name under workspace.Map brightens while lit (Neon plus its lights).
	local glows = activity.State.Glows
	if type(glows) == "table" then
		for part, material in glows do
			if part.Parent ~= nil then
				part.Material = if on then Enum.Material.Neon else material
				for _, child in part:GetDescendants() do
					if child:IsA("Light") or child:IsA("ParticleEmitter") then
						local effect: any = child
				effect.Enabled = on
					end
				end
			end
		end
	end
end

local function collectGlows(activity: Activity)
	local name = activity.Def.Glow
	local map = workspace:FindFirstChild("Map")
	if type(name) ~= "string" or not map then
		return
	end
	local glows: { [BasePart]: Enum.Material } = {}
	for _, part in map:GetDescendants() do
		if part.Name == name and part:IsA("BasePart") then
			glows[part] = part.Material
		end
	end
	if next(glows) == nil then
		warnOnce(activity.Id .. "Glow", activity.Id .. ": no parts named " .. name .. " under workspace.Map")
	end
	activity.State.Glows = glows
end

local function hornPosition(activity: Activity): Vector3?
	local horn = (activity.Roles.Horn or {})[1]
	if horn then
		return positionOf(horn)
	end
	-- The town is through the zone's portal home.
	for _, portal in CollectionService:GetTagged("ZonePortal") do
		if portal:GetAttribute("Place") == "Greenhaven" then
			return positionOf(portal)
		end
	end
	return nil
end

local function setupBeacon(activity: Activity): boolean
	local def = activity.Def
	local fire = (activity.Roles.Fire or {})[1]
	if not fire then
		warnOnce(activity.Id, activity.Id .. ": no Fire part")
		return false
	end
	local center = positionOf(fire) :: Vector3
	local litTime = tonumber(def.LitTime) or 300
	local radius = tonumber(def.Radius) or 30
	local hear = tonumber(def.HearRadius) or 1500
	local root = activity.Root
	collectGlows(activity)
	setFlames(activity, false)
	local prompt = makePrompt(activity, fire, tostring(def.Prompt or "Light"), tonumber(def.Hold) or 1.5)
	if not prompt then
		return false
	end
	onTrigger(prompt, function(player: Player)
		local litUntil = root:GetAttribute("LitUntil")
		if typeof(litUntil) == "number" and litUntil > workspace:GetServerTimeNow() then
			return
		end
		prompt.Enabled = false
		root:SetAttribute("LitUntil", workspace:GetServerTimeNow() + litTime)
		setFlames(activity, true)
		notifyNear(center, hear, {
			Event = "Beacon",
			Id = activity.Id,
			Part = fire,
			Position = center,
			HornDelay = tonumber(def.HornDelay) or 4,
			Horn = hornPosition(activity),
			By = player.UserId,
		})
		-- The one who lit it and everyone at the fire share the moment (once a day each).
		local rewarded = { [player] = true }
		grant(player, activity)
		for _, other in playersNear(center, radius) do
			if not rewarded[other] then
				rewarded[other] = true
				grant(other, activity, true)
			end
		end
		task.delay(litTime, function()
			setFlames(activity, false)
			root:SetAttribute("LitUntil", nil)
			prompt.Enabled = true
		end)
	end)
	return true
end

-- Chest: world chests (one game per zone holds them all as Chest_1..n; each opens once a day per player) ----------
-- Over ActivitySettings.ChestDailyCap chests a day (all zones together) a chest gives only ChestToken, so chest
-- routes never beat playing. The opened look is local: the client hides that player's prompt and opens the lid.

local function setupChest(activity: Activity): boolean
	local def = activity.Def
	local chests = sortedByIndex(activity.Roles.Chest or {})
	if #chests == 0 then
		warnOnce(activity.Id, activity.Id .. ": no Chest_n points")
		return false
	end
	local short = tostring(def.Short or activity.Id)
	local cap = tonumber(setting("ChestDailyCap")) or 12
	local count = 0
	for _, chest in chests do
		local index = tonumber(chest:GetAttribute("Index"))
		if index then
			local key = short .. tostring(index)
			chest:SetAttribute("ChestKey", key)
			local prompt = makePrompt(activity, chest, tostring(def.Prompt or "Open"), tonumber(def.Hold) or 0.6)
			if prompt then
				count += 1
				onTrigger(prompt, function(player: Player)
					local c = dayState(player)
					if not c then
						return
					end
					if listHas(c.ActChests, key) then
						message(player, "You've already emptied this chest today.")
						return
					end
					local opened = listCount(c.ActChests)
					c.ActChests = listAdd(c.ActChests, key)
					if opened >= cap then
						giveReward(player, setting("ChestToken"), "Chest:" .. activity.Id)
						message(player, "Just a few coins left in this one. Chests fill up again tomorrow.")
					else
						giveReward(player, def.Reward, "Chest:" .. activity.Id)
					end
					GameEvents.Fire(player, "Chest", activity.Id)
					notify(player, { Event = "Opened", Id = activity.Id, Key = key, Part = chest, Position = positionOf(chest) })
					sendState(player)
				end)
			end
		end
	end
	return count > 0
end

-- Escort: the lost lamb (written last; needs the lamb model) ---------------------------------------------------------

local setupEscort: (Activity) -> boolean -- defined below

-- Discovery ----------------------------------------------------------------------------------------------------------

local SETUP: { [string]: (Activity) -> boolean } = {
	Sequence = setupSequence,
	Offering = setupOffering,
	Launcher = setupLauncher,
	Slide = setupSlide,
	Defend = setupDefend,
	Beacon = setupBeacon,
	Chest = setupChest,
}

-- The game's points: everything in the Root's folder (or under a Model root), by name or Role attribute.
local function collectRoles(root: Instance, kind: string): { [string]: { Instance } }
	local names = if type(settings.Points) == "table" then settings.Points else POINTS
	local scope: Instance = root
	if root:IsA("BasePart") and root.Parent and (root.Parent:IsA("Folder") or root.Parent:IsA("Model")) then
		scope = root.Parent
	end
	local roles: { [string]: { Instance } } = {}
	local function add(instance: Instance)
		if instance == root then
			return
		end
		local role = instance:GetAttribute("Role")
		local prefix, number = string.match(instance.Name, "^(%a+)_?(%d*)$")
		if type(role) ~= "string" or role == "" then
			role = if prefix then names[prefix] else nil
		end
		if type(role) ~= "string" then
			return
		end
		if number and number ~= "" and instance:GetAttribute("Index") == nil then
			instance:SetAttribute("Index", tonumber(number))
		end
		if instance:GetAttribute("Role") == nil then
			instance:SetAttribute("Role", role) -- replicated: the client reads roles, not names
		end
		if role == "Piece" and instance:GetAttribute("Note") == nil then
			instance:SetAttribute("Note", tonumber(instance:GetAttribute("Index")))
		end
		roles[role] = roles[role] or {}
		table.insert(roles[role], instance)
	end
	-- Markers only: BaseParts and Attachments that are not inside a Model in the folder (a Model there is scenery,
	-- such as the store door or the hearth, even when it shares a point's name).
	for _, child in scope:GetDescendants() do
		if child:IsA("BasePart") or child:IsA("Attachment") then
			local inside = child:FindFirstAncestorWhichIsA("Model")
			if inside == nil or not inside:IsDescendantOf(scope) then
				add(child)
			end
		end
	end
	for role, list in roles do
		if SINGLE_ROLES[role] and #list > 1 and not (kind == "Chest" and role == "Chest") then
			local text = string.format("%s: %d points take the role %s; using %s", root:GetFullName(), #list, role, list[1].Name)
			warnOnce(tostring(root:GetAttribute(setting("IdAttribute"))) .. role, text)
		end
	end
	return roles
end

local function setupRoot(root: Instance)
	local id = root:GetAttribute(setting("IdAttribute"))
	local defs = ZoneEvents.Activities
	local def = if type(id) == "string" and type(defs) == "table" then defs[id] else nil
	if type(def) ~= "table" then
		warnOnce(tostring(id), "unknown GameId on " .. root:GetFullName())
		return
	end
	if def.Place ~= placeKey or activities[id] then
		return -- another Place's game, or a second root for the same id
	end
	local setup = SETUP[def.Kind] or (if def.Kind == "Escort" then setupEscort else nil)
	if not setup then
		warnOnce(id, id .. ": unknown Kind " .. tostring(def.Kind))
		return
	end
	local activity: Activity = {
		Id = id,
		Def = def,
		Root = root,
		Roles = collectRoles(root, tostring(def.Kind)),
		Prompts = {},
		State = {},
	}
	local ok, result = pcall(setup, activity)
	if ok and result then
		activities[id] = activity
		root:SetAttribute("ActivityOn", true)
	else
		if not ok then
			warn("[ActivityService] " .. id .. " setup failed: " .. tostring(result))
		end
		for _, prompt in activity.Prompts do
			prompt:Destroy()
		end
	end
end

-- Escort ---------------------------------------------------------------------------------------------------------------
-- The lamb (Role "Lamb": where it waits) follows the player who picks it up, along the ground, to the Pen. After
-- SmellAfter seconds the wolves smell it: a wave from the Spawn parts. A wolf within CatchRadius of the lamb scares it
-- home (it runs back to its spot: failed). Reaching the Pen wins: reward for the escort (once a day). One escort at a
-- time per lamb. The lamb model: ServerStorage.Assets.Activities.<def.Model>; without it the game is off.

-- The lamb model from ServerStorage.Assets.Activities.<def.Model>. No model means no game (no stand-in box).
local function lambModel(def: { [string]: any }): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Activities")
	local template = folder and type(def.Model) == "string" and folder:FindFirstChild(def.Model)
	if template and template:IsA("Model") then
		return template:Clone()
	end
	return nil
end

-- The lamb's walk, played on the server's Animator so every player sees it (def.WalkAnimation, optional).
local function lambWalk(lamb: Model, def: { [string]: any })
	if type(def.WalkAnimation) ~= "string" then
		return
	end
	local controller = lamb:FindFirstChildWhichIsA("AnimationController", true)
		or lamb:FindFirstChildWhichIsA("Humanoid", true)
	local animator = controller and controller:FindFirstChildWhichIsA("Animator")
	if not animator then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = def.WalkAnimation
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(animation)
	end)
	if not ok or not track then
		warn("[ActivityService] lamb walk animation failed: " .. tostring(track))
		return
	end
	track.Looped = true
	lamb:GetAttributeChangedSignal("Moving"):Connect(function()
		if lamb:GetAttribute("Moving") then
			if not track.IsPlaying then
				track:Play(0.2)
			end
		elseif track.IsPlaying then
			track:Stop(0.3)
		end
	end)
end

setupEscort = function(activity: Activity): boolean
	local def = activity.Def
	local starts = activity.Roles.Lamb or {}
	local pen = (activity.Roles.Pen or {})[1]
	local spawns = activity.Roles.Spawn or {}
	if #starts == 0 or not pen then
		warnOnce(activity.Id, activity.Id .. ": needs Start (Lamb) and Goal (Pen) points")
		return false
	end
	if not Monsters or type(Monsters.Spawn) ~= "function" or type(Monsters.GetMonstersInRadius) ~= "function" then
		warnOnce(activity.Id, activity.Id .. ": MonsterService is missing; the lamb is off")
		return false
	end
	local penAt = positionOf(pen) :: Vector3
	local penRadius = tonumber(def.PenRadius) or 10
	local follow = tonumber(def.FollowDistance) or 5
	local speed = tonumber(def.Speed) or 14
	local smellAfter = tonumber(def.SmellAfter) or 25
	local catchRadius = tonumber(def.CatchRadius) or 5
	local leashRadius = tonumber(def.LeashRadius) or 40
	local timeLimit = tonumber(def.TimeLimit) or 180
	local cooldown = tonumber(def.Cooldown) or 60
	local root = activity.Root
	local group = "act_" .. activity.Id

	local maybeLamb = lambModel(def)
	if not maybeLamb then
		warnOnce(activity.Id, activity.Id .. ": no lamb model in ServerStorage.Assets.Activities; the game is off")
		return false
	end
	local lamb: Model = maybeLamb
	lamb.Name = "Lamb_" .. activity.Id
	local body = lamb.PrimaryPart or lamb:FindFirstChildWhichIsA("BasePart", true)
	if not body then
		lamb:Destroy()
		warnOnce(activity.Id, activity.Id .. ": the lamb model has no parts")
		return false
	end
	-- Only the root is anchored: the limbs stay on their Motor6Ds so the walk animation moves them.
	for _, part in lamb:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanTouch = false
		end
	end
	body.Anchored = true
	-- How far the pivot sits above the model's lowest point (any pivot convention).
	local boxCFrame, boxSize = lamb:GetBoundingBox()
	local pivotLift = lamb:GetPivot().Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
	local function place(at: Vector3, facing: Vector3?)
		local ground = groundAt(at, { lamb }) or at
		local position = Vector3.new(at.X, ground.Y + pivotLift, at.Z)
		local look = if facing and facing.Magnitude > 1e-3 then facing.Unit else lamb:GetPivot().LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 1e-3 then
			flat = Vector3.new(0, 0, -1)
		end
		lamb:PivotTo(CFrame.lookAt(position, position + flat))
	end
	-- A new waiting spot for every run.
	local function goHome()
		local spot = starts[math.random(1, #starts)]
		local at = positionOf(spot)
		if at then
			place(at, nil)
		end
	end
	lamb.Parent = workspace
	goHome()
	lamb:SetAttribute("Moving", false)
	lambWalk(lamb, def)
	root:SetAttribute("State", "Idle")
	local prompt = makePrompt(activity, body, tostring(def.Prompt or "Lead home"))
	if not prompt then
		lamb:Destroy()
		return false
	end
	local wolves: { Model } = {}

	local function finish(player: Player?, won: boolean)
		prompt.Enabled = false
		root:SetAttribute("State", "Cooldown")
		root:SetAttribute("LambUser", nil)
		lamb:SetAttribute("Moving", false)
		despawnAll(wolves)
		if player then
			notify(player, { Event = "Escort", Id = activity.Id, Phase = if won then "Won" else "Lost" })
			if won then
				grant(player, activity)
			end
		end
		task.delay(if won then cooldown else 3, function()
			goHome()
			root:SetAttribute("State", "Idle")
			prompt.Enabled = true
		end)
	end

	onTrigger(prompt, function(player: Player)
		if root:GetAttribute("State") ~= "Idle" then
			return
		end
		if inCombat(player) then
			message(player, "The lamb is too scared while you fight.")
			return
		end
		prompt.Enabled = false
		root:SetAttribute("State", "Running")
		root:SetAttribute("LambUser", player.UserId)
		notify(player, { Event = "Escort", Id = activity.Id, Phase = "Start" })
		task.spawn(function()
			local started = os.clock()
			local smelled = false
			local last = os.clock()
			-- One tick: nil = keep going, otherwise (won, text).
			local function step(): (boolean?, string?)
				local now = os.clock()
				local dt = now - last
				last = now
				if player.Parent == nil or not isAlive(player) then
					return false, nil
				end
				local target = rootPart(player)
				local here = lamb:GetPivot().Position
				if not target or (target.Position - here).Magnitude > leashRadius then
					return false, "The lamb lost sight of you and ran home."
				end
				local offset = Vector3.new(target.Position.X - here.X, 0, target.Position.Z - here.Z)
				local moving = offset.Magnitude > follow
				if moving then
					local stepLength = math.min(offset.Magnitude - follow, speed * 1.4 * dt)
					place(here + offset.Unit * stepLength, offset)
				end
				if lamb:GetAttribute("Moving") ~= moving then
					lamb:SetAttribute("Moving", moving)
				end
				if (Vector3.new(penAt.X, 0, penAt.Z) - Vector3.new(here.X, 0, here.Z)).Magnitude <= penRadius then
					return true, nil
				end
				if not smelled and now - started >= smellAfter then
					smelled = true
					notify(player, { Event = "Escort", Id = activity.Id, Phase = "Smelled" })
					for _, wave in (def.Waves or {}) :: { any } do
						spawnWave(activity, wave, spawns, here, 60, group, wolves, nil)
					end
				end
				if smelled then
					for _, model in Monsters:GetMonstersInRadius(lamb:GetPivot().Position, catchRadius) do
						if table.find(wolves, model) then
							return false, "A wolf scared the lamb away."
						end
					end
				end
				if now - started > timeLimit then
					return false, "The lamb got tired and wandered off home."
				end
				return nil, nil
			end
			while true do
				task.wait(1 / 15)
				local ok, won, text = pcall(step)
				if not ok then
					warn("[ActivityService] " .. activity.Id .. ": " .. tostring(won))
					finish(player, false)
					return
				elseif won ~= nil then
					if text then
						message(player, text)
					end
					finish(player, won)
					return
				end
			end
		end)
	end)
	return true
end

-- Lifecycle ----------------------------------------------------------------------------------------------------------

function ActivityService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	Character = registry.CharacterService
	Combat = registry.CombatService
	Economy = registry.EconomyService
	Loot = registry.LootService
	Monsters = registry.MonsterService
	Mount = registry.MountService
end

function ActivityService:Start()
	if type(ZoneEvents.Activities) ~= "table" then
		return -- Data/ZoneEvents has no Activities yet
	end
	if type(ZoneEvents.ActivitySettings) == "table" then
		settings = ZoneEvents.ActivitySettings
	end
	if type(Places.CurrentKey) == "function" then
		placeKey = Places.CurrentKey()
	end
	if Monsters and Monsters.Died then
		Monsters.Died:Connect(onMonsterDied)
	end
	local tag = setting("Tag")
	for _, root in CollectionService:GetTagged(tag) do
		setupRoot(root)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(setupRoot)
	if IS_STUDIO then
		for id, def in ZoneEvents.Activities do
			if type(def) == "table" and def.Place == placeKey and not activities[id] then
				warnOnce(id, id .. " has no working map parts here; it stays off")
			end
		end
	end
	PlayerData.Loaded:Connect(function(player: Player)
		sendState(player)
	end)
	for _, player in Players:GetPlayers() do
		if type(PlayerData:Get(player)) == "table" then
			sendState(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		busy[player] = nil
		for _, activity in activities do
			local progress = activity.State.Progress
			if progress then
				progress[player] = nil
			end
			local sliding = activity.State.Sliding
			if sliding then
				sliding[player] = nil
			end
		end
	end)
end

-- Studio dev hook (execute_luau): forget today's rewards so a game can be replayed for its reward.
function ActivityService:DevResetDaily(player: Player)
	local c = counters(player)
	if c then
		c.ActDay = nil
	end
	sendState(player)
end

return ActivityService
