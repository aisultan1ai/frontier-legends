--!strict
-- Waystones (GDD 2.2, 3.4): attuning on approach, fast travel between attuned Waystones, and the respawn point.
-- Map: parts (or models) tagged Waystone with the string attribute WaystoneId = a key of Data/Waystones.
-- An optional Attachment named "Arrival" under the part marks where travellers land; otherwise they land in front
-- of the stone. Profile key `Waystones = { Active = { [id] = true }, Last = id }`.
-- Places (Slice 9, I-zones-spec 3): each stone belongs to one Place (Data/Waystones[id].Place, nil = Greenhaven).
-- Only this Place's stones are set up, attuned and used for respawn; travel to a stone in another Place is a hop
-- through TravelService:TeleportToPlace, and TravelService calls OnHopArrival on the other side.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Places = require(Shared:WaitForChild("Data"):WaitForChild("Places"))
local Waystones = require(Shared:WaitForChild("Data"):WaitForChild("Waystones"))
local Net = require(Shared:WaitForChild("Net"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local WAYSTONE_TAG = "Waystone"
local PROMPT_NAME = "WaystonePrompt"
local ARRIVAL_NAME = "Arrival" -- optional Attachment under the Waystone part
local POLL_INTERVAL = 0.5 -- seconds between proximity checks for attuning
local CAST_STEP = 0.1 -- seconds between checks during the travel cast
-- TODO(coordinator): move the tunables below into Balance.Waystone if they need tuning.
local ARRIVAL_GAP = 5 -- studs between the stone's surface and the landing spot
local ROOT_HEIGHT = 3 -- studs from the ground to the HumanoidRootPart centre of a standard character
local GROUND_PROBE = 12 -- studs above and below the landing spot searched for ground
local MOVE_TOLERANCE = 3 -- studs a player may drift during the cast before it is cancelled
-- Extra studs accepted beyond Balance.Interact.Distance, measured from the stone's surface (same rule as ShopService).
local INTERACT_GRACE = 4

local MSG_ATTUNED = "Waystone attuned: %s"
local MSG_NOT_ACTIVE = "You haven't attuned that Waystone yet."
local MSG_UNAVAILABLE = "That Waystone can't be reached right now."
local MSG_NOT_NEAR = "Stand next to a Waystone to travel."
local MSG_ALREADY_HERE = "You are already at that Waystone."
local MSG_IN_COMBAT = "You can't travel in combat."
local MSG_CANCELLED = "Travel cancelled."

local WaystoneService = {}

local PlayerDataService: any
local CombatService: any
local CharacterService: any -- MarkTeleport after a PivotTo (speed check)
local TravelService: any -- optional (Slice 9): session spawn, entrance and cross-Place hops

local DEFAULT_PLACE = "Greenhaven" -- the Place of a stone without a Place field
local here = DEFAULT_PLACE -- this server's Places key, set in Start

local WaystoneDefs: { [string]: any } = Waystones :: any
local parts: { [string]: BasePart } = {} -- waystoneId -> its part on the map
local setUp: { [Instance]: { Id: string, Part: BasePart } } = {} -- tagged instance -> its id and part
local nearby: { [Player]: string } = {} -- the Waystone a player currently stands within ActivateDistance of
local traveling: { [Player]: boolean } = {}

local function notify(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

local function isWaystoneId(id: any): boolean
	return type(id) == "string" and type(WaystoneDefs[id]) == "table"
end

-- The Places key a Waystone belongs to.
local function placeOf(id: string): string
	local place = WaystoneDefs[id].Place
	return if type(place) == "string" and place ~= "" then place else DEFAULT_PLACE
end

-- This server's Places key: Places.CurrentKey() once the Slice 9 Places module has it, else Greenhaven.
local function currentPlaceKey(): string
	local placesAny: any = Places
	if type(placesAny.CurrentKey) == "function" then
		local ok, key = pcall(placesAny.CurrentKey)
		if ok and type(key) == "string" then
			return key
		end
		warn(("[Waystone] Places.CurrentKey failed: %s"):format(tostring(key)))
	end
	return DEFAULT_PLACE
end

-- TravelService:<method> if this Place runs a TravelService that has it.
local function travelHas(method: string): boolean
	return TravelService ~= nil and type(TravelService[method]) == "function"
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function inCombat(player: Player): boolean
	return CombatService ~= nil
		and type(CombatService.IsInCombat) == "function"
		and CombatService:IsInCombat(player) == true
end

-- Distance from `position` to the surface of `part`'s box (0 inside it).
local function distanceToPart(part: BasePart, position: Vector3): number
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return Vector3.new(
		math.max(math.abs(localPos.X) - half.X, 0),
		math.max(math.abs(localPos.Y) - half.Y, 0),
		math.max(math.abs(localPos.Z) - half.Z, 0)
	).Magnitude
end

-- The BasePart that represents a tagged instance (a BasePart, or a Model's PrimaryPart / first BasePart).
local function waystonePart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true) :: BasePart?
	end
	return nil
end

-- The profile's Waystones table, repaired if damaged: ws_town (Default) is always active, Last is a known id.
local function getState(data: any): any
	local state = data.Waystones
	if type(state) ~= "table" then
		state = {}
		data.Waystones = state
	end
	if type(state.Active) ~= "table" then
		state.Active = {}
	end
	state.Active[Waystones.Default] = true
	if not isWaystoneId(state.Last) then
		state.Last = Waystones.Default
	end
	return state
end

-- Where a player lands at Waystone `id`: the Arrival attachment, else in front of the stone on the ground below,
-- facing away from it. nil if the Waystone is not on the map.
local function arrivalCFrame(id: string): CFrame?
	local part = parts[id]
	if not part or not part.Parent then
		return nil
	end
	local arrival = part:FindFirstChild(ARRIVAL_NAME)
	if arrival and arrival:IsA("Attachment") then
		local world = arrival.WorldCFrame
		return world + Vector3.new(0, ROOT_HEIGHT, 0)
	end
	local forward = Vector3.new(part.CFrame.LookVector.X, 0, part.CFrame.LookVector.Z)
	if forward.Magnitude < 1e-3 then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end
	-- Half the stone's horizontal extent along `forward`, so wide stones push the spot out further.
	local localForward = part.CFrame:VectorToObjectSpace(forward)
	local halfDepth = math.abs(localForward.X) * part.Size.X / 2 + math.abs(localForward.Z) * part.Size.Z / 2
	local base = part.Position + forward * (halfDepth + ARRIVAL_GAP)
	local groundY = part.Position.Y - part.Size.Y / 2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { part }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local origin = Vector3.new(base.X, groundY + GROUND_PROBE, base.Z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -2 * GROUND_PROBE, 0), params)
	if hit then
		groundY = hit.Position.Y
	end
	local position = Vector3.new(base.X, groundY + ROOT_HEIGHT, base.Z)
	return CFrame.lookAt(position, position + forward)
end

-- Within Balance.Interact.Distance (+ grace) of any Waystone on the map; returns that Waystone's id.
local function nearestInteractable(position: Vector3): string?
	local best: string? = nil
	local bestDistance = Balance.Interact.Distance + INTERACT_GRACE
	for id, part in parts do
		local distance = distanceToPart(part, position)
		if distance <= bestDistance then
			best = id
			bestDistance = distance
		end
	end
	return best
end

-- Attuning ---------------------------------------------------------------------------

-- Makes Waystone `id` active (first time: message and save) and the player's Last. Replicates on change.
local function attune(player: Player, id: string)
	local data = PlayerDataService:Get(player)
	if not data or not isWaystoneId(id) then
		return
	end
	local state = getState(data)
	local changed = false
	if not state.Active[id] then
		state.Active[id] = true
		changed = true
		notify(player, MSG_ATTUNED:format(tostring(WaystoneDefs[id].Name)))
		PlayerDataService:SaveNow(player)
	end
	if state.Last ~= id then
		state.Last = id
		changed = true
	end
	if changed then
		PlayerDataService:Replicate(player, "Waystones")
	end
end

-- Attunes when a living player walks within Balance.Waystone.ActivateDistance of a Waystone (on entering the radius).
local function pollProximity()
	local radius = Balance.Waystone.ActivateDistance
	for _, player in PlayerDataService:GetLoadedPlayers() do
		local root = getRoot(player)
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local inside: string? = nil
		if root and humanoid and humanoid.Health > 0 then
			for id, part in parts do
				if distanceToPart(part, root.Position) <= radius then
					inside = id
					break
				end
			end
		end
		if inside ~= nearby[player] then
			nearby[player] = inside
			if inside then
				attune(player, inside)
			end
		end
	end
end

-- Map parts ----------------------------------------------------------------------------

local function setupWaystone(instance: Instance)
	if setUp[instance] then
		return
	end
	local id = instance:GetAttribute("WaystoneId")
	if not isWaystoneId(id) then
		warn(("[Waystone] %s is tagged Waystone but its WaystoneId %s is unknown"):format(
			instance:GetFullName(),
			tostring(id)
		))
		return
	end
	local waystoneId = id :: string
	if placeOf(waystoneId) ~= here then
		warn(("[Waystone] %s is %s, which belongs to %s, not this Place (%s); ignored"):format(
			instance:GetFullName(),
			waystoneId,
			placeOf(waystoneId),
			here
		))
		return
	end
	local part = waystonePart(instance)
	if not part then
		warn(("[Waystone] %s is tagged Waystone but has no BasePart"):format(instance:GetFullName()))
		return
	end
	if parts[waystoneId] and parts[waystoneId] ~= part and parts[waystoneId].Parent then
		warn(("[Waystone] %s duplicates WaystoneId %s; the first one is used"):format(
			instance:GetFullName(),
			waystoneId
		))
		return
	end
	setUp[instance] = { Id = waystoneId, Part = part }
	parts[waystoneId] = part

	local old = part:FindFirstChild(PROMPT_NAME)
	if old then
		old:Destroy() -- e.g. saved into the place by an earlier test; it would have no Triggered handler
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Travel"
	prompt.ObjectText = tostring(WaystoneDefs[waystoneId].Name)
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Balance.Interact.Distance
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Interaction", "Waystone")
	prompt:SetAttribute("WaystoneId", waystoneId)
	-- The client opens the travel panel. Using a Waystone also attunes it.
	prompt.Triggered:Connect(function(player: Player)
		local root = getRoot(player)
		if root and distanceToPart(part, root.Position) <= Balance.Interact.Distance + INTERACT_GRACE then
			attune(player, waystoneId)
		end
	end)
	prompt.Parent = part
end

local function removeWaystone(instance: Instance)
	local entry = setUp[instance]
	if not entry then
		return
	end
	setUp[instance] = nil
	if parts[entry.Id] == entry.Part then
		parts[entry.Id] = nil
	end
end

-- Travel --------------------------------------------------------------------------------

-- Travel(id): to an attuned Waystone, from next to any Waystone, alive and out of combat. Takes
-- Balance.Waystone.TravelCastTime standing still; damage, moving away or death cancels it. Travel is free: no gold
-- or item cost, within this Place or across Places.
local function onTravel(player: Player, id: string)
	if traveling[player] then
		return
	end
	local data = PlayerDataService:Get(player)
	if not data or not isWaystoneId(id) then
		return
	end
	local state = getState(data)
	if not state.Active[id] then
		notify(player, MSG_NOT_ACTIVE)
		return
	end
	-- A stone in another Place is a hop: TravelService teleports the player once the cast is done.
	local hopTo: string? = if placeOf(id) ~= here then placeOf(id) else nil
	if hopTo then
		if not travelHas("TeleportToPlace") then
			notify(player, MSG_UNAVAILABLE)
			return
		end
	elseif not parts[id] or not parts[id].Parent then
		notify(player, MSG_UNAVAILABLE)
		return
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = getRoot(player)
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	local from = nearestInteractable(root.Position)
	if not from then
		notify(player, MSG_NOT_NEAR)
		return
	end
	if from == id then
		notify(player, MSG_ALREADY_HERE)
		return
	end
	if inCombat(player) then
		notify(player, MSG_IN_COMBAT)
		return
	end

	traveling[player] = true
	local cancelled = false
	local lastHealth = humanoid.Health
	local healthConnection = humanoid.HealthChanged:Connect(function(health: number)
		if health < lastHealth then
			cancelled = true
		end
		lastHealth = health
	end)
	local start = root.Position
	local deadline = os.clock() + Balance.Waystone.TravelCastTime
	while not cancelled and os.clock() < deadline do
		task.wait(CAST_STEP)
		if
			not player.Parent
			or player.Character ~= character
			or humanoid.Health <= 0
			or (root.Position - start).Magnitude > MOVE_TOLERANCE
		then
			cancelled = true
		end
	end
	healthConnection:Disconnect()
	if not player.Parent then
		traveling[player] = nil
		return
	end
	if cancelled or inCombat(player) then
		traveling[player] = nil
		notify(player, MSG_CANCELLED)
		return
	end

	if hopTo then
		-- Saves, then teleports; yields. A refusal comes back as (false, reason) for us to show; a failure after the
		-- teleport went out is messaged by TravelService itself. The destination sets Last through OnHopArrival.
		-- `traveling` stays set meanwhile so a second Travel is ignored.
		local ok, sent, reason = pcall(TravelService.TeleportToPlace, TravelService, player, hopTo, {
			Kind = "Waystone",
			Waystone = id,
		})
		traveling[player] = nil
		if not ok then
			warn(("[Waystone] TeleportToPlace failed for %s: %s"):format(player.Name, tostring(sent)))
		end
		if player.Parent and (not ok or sent == false) then
			notify(player, if ok and type(reason) == "string" and reason ~= "" then reason else MSG_UNAVAILABLE)
		end
		return
	end
	traveling[player] = nil

	local spot = arrivalCFrame(id)
	if not spot then
		notify(player, MSG_UNAVAILABLE)
		return
	end
	character:PivotTo(spot)
	if CharacterService and type(CharacterService.MarkTeleport) == "function" then
		CharacterService:MarkTeleport(player)
	end
	nearby[player] = id -- arriving inside the radius is not a new approach
	state.Last = id
	PlayerDataService:Replicate(player, "Waystones")
	GameEvents.Fire(player, "Travel", id)
end

-- Public API ------------------------------------------------------------------------------

-- Where the player (re)spawns. The first spawn of a session is TravelService's arrival spot (a hop's stone or the
-- entrance used). After that: the Last Waystone if it is in this Place and on the map, else the entrance this
-- session came through, else ws_town if it is on this map. nil keeps CharacterService's SpawnLocation.
function WaystoneService:GetRespawnCFrame(player: Player): CFrame?
	if travelHas("TakeSessionSpawn") then
		local first = TravelService:TakeSessionSpawn(player)
		if typeof(first) == "CFrame" then
			return first
		end
	end
	local data = PlayerDataService:Get(player)
	if not data then
		return nil
	end
	local last = getState(data).Last
	local spot = if placeOf(last) == here then arrivalCFrame(last) else nil
	if spot then
		return spot
	end
	if travelHas("GetEntranceCFrame") then
		local entrance = TravelService:GetEntranceCFrame(player)
		if typeof(entrance) == "CFrame" then
			return entrance
		end
	end
	return arrivalCFrame(Waystones.Default)
end

-- Where a traveller lands at Waystone `id`; nil if the stone is unknown, in another Place or not on this map.
function WaystoneService:GetArrivalCFrame(id: string): CFrame?
	if not isWaystoneId(id) or placeOf(id) ~= here then
		return nil
	end
	return arrivalCFrame(id)
end

-- Called by TravelService once the profile has loaded after a Waystone hop to stone `id` in this Place: it becomes
-- the player's Last (only if attuned), the stone counts as already approached, and quests get the Travel event.
function WaystoneService:OnHopArrival(player: Player, id: string)
	if not isWaystoneId(id) or placeOf(id) ~= here then
		return
	end
	local data = PlayerDataService:Get(player)
	if not data then
		return
	end
	local state = getState(data)
	if not state.Active[id] then
		return
	end
	nearby[player] = id
	if state.Last ~= id then
		state.Last = id
		PlayerDataService:Replicate(player, "Waystones")
	end
	GameEvents.Fire(player, "Travel", id)
end

-- Service lifecycle -------------------------------------------------------------------------

function WaystoneService:Init(registry)
	PlayerDataService = registry.PlayerDataService
	CombatService = registry.CombatService
	TravelService = registry.TravelService
	CharacterService = registry.CharacterService
end

function WaystoneService:Start()
	here = currentPlaceKey()
	Players.PlayerRemoving:Connect(function(player)
		nearby[player] = nil
		traveling[player] = nil
	end)

	for _, instance in CollectionService:GetTagged(WAYSTONE_TAG) do
		setupWaystone(instance)
	end
	CollectionService:GetInstanceAddedSignal(WAYSTONE_TAG):Connect(setupWaystone)
	CollectionService:GetInstanceRemovedSignal(WAYSTONE_TAG):Connect(removeWaystone)
	if next(parts) == nil then
		warn("[Waystone] No Waystone-tagged parts on the map; players respawn at the SpawnLocation")
	end

	Net.on("Travel", function(player: Player, id: any)
		onTravel(player, id)
	end)

	task.spawn(function()
		while true do
			task.wait(POLL_INTERVAL)
			pollProximity()
		end
	end)
end

return WaystoneService
