--!strict
-- The first mount (PLAN-1.0; design: docs/dev-notes/sessions/I-mount.md). Session I. Hub and zones; not in dungeons.
-- Data: Data/Mounts (tuning, kinds, UnlockQuest, Places). Free through E's quest, never for Robux.
--
-- Ownership: profile Counters.Mount = the kind id (lazy, no schema bump). Granted on GameEvents "QuestComplete" for
-- Mounts.UnlockQuest, and on load for a player who finished that quest before this service existed.
-- Riding: Net "MountToggle"(on). Calling takes SummonTime standing still; the model from ServerStorage.Assets.Mounts
-- (in Studio a block stand-in when it is missing) is welded under the character's HumanoidRootPart (massless, no
-- collision), HipHeight rises by SaddleHeight, and CharacterService:SetMountSpeed (A) makes the server WalkSpeed
-- Mounts.Speed, so the existing speed check covers riding. The client (MountController) only ever goes slower.
-- Dismounts: the same input; combat (hitting or being hit, via CombatService:IsInCombat), any health drop, water,
-- a NoMount volume, death, a new character, an ActivityService prompt. A Cooldown follows every dismount.
-- Replicated: player attributes MountOwned (kind id or nil), MountReady (the button may show), Mounted (kind id);
-- character attribute Mounted (kind id). Notify "Mount" { Event = "Calling", Time } | { Event = "Granted", Kind }.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Places = require(Data:WaitForChild("Places")) :: any
local Net = require(Shared:WaitForChild("Net"))
local Definitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions")) :: any
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local MountsModule = Data:FindFirstChild("Mounts")
local Mounts: any = if MountsModule and MountsModule:IsA("ModuleScript") then require(MountsModule) else nil

local IS_STUDIO = RunService:IsStudio()
local CHECK_EVERY = 0.2 -- s between rider checks
local SUMMON_DRIFT = 2 -- studs a player may move while calling

type Ride = {
	Kind: string,
	Model: Model,
	Character: Model,
	Humanoid: Humanoid,
	HipBase: number,
	Saddle: number,
	Lift: number,
	Weld: Weld,
	Health: number,
	Connections: { RBXScriptConnection },
}

local MountService = {}

local PlayerData: any = nil
local Character: any = nil
local Combat: any = nil

local rides: { [Player]: Ride } = {}
local calling: { [Player]: number } = {} -- token of the call in progress
local cooldownUntil: { [Player]: number } = {}
local noMount: { BasePart } = {}
local placeAllowed = false
local warned = false

-- Helpers ------------------------------------------------------------------------------------------------------------

local function tuning(name: string, default: number): number
	local value = if Mounts then Mounts[name] else nil
	return if type(value) == "number" then value else default
end

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function humanoidOf(character: Model?): Humanoid?
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function counters(player: Player): { [string]: any }?
	if not PlayerData or type(PlayerData.GetCounters) ~= "function" then
		return nil
	end
	local value = PlayerData:GetCounters(player)
	return if type(value) == "table" then value else nil
end

local function ownedKind(player: Player): (string?, { [string]: any }?)
	local c = counters(player)
	local id = c and c.Mount
	local kinds = Mounts and Mounts.Kinds
	if type(id) == "string" and type(kinds) == "table" and type(kinds[id]) == "table" then
		return id, kinds[id]
	end
	return nil, nil
end

local function template(kind: { [string]: any }): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Mounts")
	local model = folder and type(kind.Model) == "string" and folder:FindFirstChild(kind.Model)
	return if model and model:IsA("Model") then model else nil
end

-- Studio only: a block creature, so riding can be tuned before the art exists. Players never see it.
local function standIn(kind: { [string]: any }): Model
	local model = Instance.new("Model")
	model.Name = "MountStandIn"
	local saddle = tonumber(kind.SaddleHeight) or 2.6
	local function block(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.CFrame = CFrame.new(offset)
		part.Parent = model
		return part
	end
	local wool = Color3.fromRGB(236, 228, 210)
	local body = block("Body", Vector3.new(2.4, 1.8, 4.4), Vector3.new(0, saddle - 0.6, 0), wool)
	block("Head", Vector3.new(1.4, 1.4, 1.6), Vector3.new(0, saddle + 0.3, -2.6), wool)
	for _, x in { -0.8, 0.8 } do
		for _, z in { -1.6, 1.6 } do
			block("Leg", Vector3.new(0.6, saddle - 1.3, 0.6), Vector3.new(x, (saddle - 1.5) / 2, z), wool:Lerp(Color3.new(), 0.4))
		end
	end
	model.PrimaryPart = body
	model:SetAttribute("SaddleHeight", saddle)
	return model
end

local function modelFor(kind: { [string]: any }): Model?
	local found = template(kind)
	if found then
		return found:Clone()
	end
	return if IS_STUDIO then standIn(kind) else nil
end

local function hooksReady(): boolean
	return Mounts ~= nil
		and Character ~= nil
		and type(Character.SetMountSpeed) == "function"
		and (Definitions :: any).MountToggle ~= nil
end

local function inCombat(player: Player): boolean
	return Combat ~= nil and type(Combat.IsInCombat) == "function" and Combat:IsInCombat(player) == true
end

local function inNoMount(position: Vector3): boolean
	for _, part in noMount do
		if part.Parent ~= nil then
			local p = part.CFrame:PointToObjectSpace(position)
			local half = part.Size / 2
			if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
				return true
			end
		end
	end
	return false
end

local function excludeParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = { character }
	local runtime = workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(list, runtime)
	end
	params.FilterDescendantsInstances = list
	return params
end

-- Water deeper than MaxWade under the rider (a shallow stream is waded through): the surface ray (water counts)
-- against the ground ray (water ignored).
local function inWater(character: Model, root: BasePart, humanoid: Humanoid): boolean
	-- The root itself under water (a ray starting inside water doesn't report it): the 4-stud cell holding the root.
	local cell = Region3.new(root.Position - Vector3.one * 0.1, root.Position + Vector3.one * 0.1):ExpandToGrid(4)
	local ok, materials, occupancies = pcall(function()
		return workspace.Terrain:ReadVoxels(cell, 4)
	end)
	if ok and materials and occupancies then
		local m = materials[1] and materials[1][1] and materials[1][1][1]
		local o = occupancies[1] and occupancies[1][1] and occupancies[1][1][1]
		if m == Enum.Material.Water and type(o) == "number" and o > 0.5 then
			return true
		end
	end
	local params = excludeParams(character)
	params.RespectCanCollide = true
	local reach = root.Size.Y / 2 + humanoid.HipHeight + 12
	params.IgnoreWater = false
	local surface = workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params)
	if not surface or surface.Material ~= Enum.Material.Water then
		return false
	end
	params.IgnoreWater = true
	local ground = workspace:Raycast(root.Position, Vector3.new(0, -(reach + 40), 0), params)
	local depth = if ground then surface.Position.Y - ground.Position.Y else math.huge
	return depth > tuning("MaxWade", 2.5)
end

-- A long fall: falling fast with more than FallDismount studs of open air below (small ledges stay mounted).
local function fallingFar(character: Model, root: BasePart): boolean
	if root.AssemblyLinearVelocity.Y > -25 then
		return false
	end
	local params = excludeParams(character)
	params.RespectCanCollide = true
	local drop = tuning("FallDismount", 30)
	return workspace:Raycast(root.Position, Vector3.new(0, -drop, 0), params) == nil
end

local function headroom(character: Model, root: BasePart): boolean
	local params = excludeParams(character)
	params.RespectCanCollide = true
	local need = tuning("MinCeiling", 9)
	return workspace:Raycast(root.Position, Vector3.new(0, need, 0), params) == nil
end

-- Can this player have the button at all (owns one, riding allowed here, hooks and model present)?
local function canRideHere(player: Player): boolean
	local _, kind = ownedKind(player)
	return kind ~= nil and placeAllowed and hooksReady() and (template(kind) ~= nil or IS_STUDIO)
end

local function publish(player: Player)
	if player.Parent == nil then
		return
	end
	local id = ownedKind(player)
	player:SetAttribute("MountOwned", id)
	player:SetAttribute("MountReady", canRideHere(player))
end

-- Riding -------------------------------------------------------------------------------------------------------------

local function dismount(player: Player, text: string?)
	local ride = rides[player]
	calling[player] = nil
	if not ride then
		return
	end
	rides[player] = nil
	for _, connection in ride.Connections do
		connection:Disconnect()
	end
	if ride.Model.Parent ~= nil then
		ride.Model:Destroy()
	end
	if ride.Humanoid.Parent ~= nil then
		ride.Humanoid.HipHeight = ride.HipBase
	end
	if ride.Character.Parent ~= nil then
		ride.Character:SetAttribute("Mounted", nil)
	end
	if player.Parent ~= nil then
		player:SetAttribute("Mounted", nil)
		-- applySpeed already carried the riding peak into the next window, which covers the ping before the client
		-- sees the walking speed (a MarkTeleport here would drop that grace).
		pcall(Character.SetMountSpeed, Character, player, nil)
		cooldownUntil[player] = os.clock() + tuning("Cooldown", 3)
		if text then
			message(player, text)
		end
	end
end

-- Why this player can't call the mount now (nil = they can).
local function blocker(player: Player): string?
	local _, kind = ownedKind(player)
	if not kind or not canRideHere(player) then
		return "" -- no button should show; say nothing
	end
	local character = player.Character
	local root = rootOf(character)
	local humanoid = humanoidOf(character)
	if not character or not root or not humanoid or humanoid.Health <= 0 then
		return ""
	end
	if os.clock() < (cooldownUntil[player] or 0) then
		return "Your mount needs a moment."
	end
	if inCombat(player) then
		return "You can't call your mount in combat."
	end
	if type(Character.IsRooted) == "function" and Character:IsRooted(player) then
		return "You can't call your mount right now."
	end
	if inWater(character, root, humanoid) then
		return "Your mount won't come into the water."
	end
	if inNoMount(root.Position) or not headroom(character, root) then
		return "There's no room for your mount here."
	end
	return nil
end

local function attach(player: Player)
	local id, kind = ownedKind(player)
	local character = player.Character
	local root = rootOf(character)
	local humanoid = humanoidOf(character)
	if not id or not kind or not character or not root or not humanoid then
		return
	end
	local model = modelFor(kind)
	if not model then
		return
	end
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not body then
		model:Destroy()
		return
	end
	local saddle = tonumber(model:GetAttribute("SaddleHeight")) or tonumber(kind.SaddleHeight) or 2.6
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	-- The model faces the root's way with its feet on the ground under the raised root. An explicit Weld (not a
	-- WeldConstraint) so the seat doesn't depend on where the server sees the root at this moment.
	local hipBase = humanoid.HipHeight
	local boxCFrame, boxSize = model:GetBoundingBox()
	local lift = model:GetPivot().Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
	local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local look = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local ground = root.Position.Y - root.Size.Y / 2 - hipBase
	local at = Vector3.new(root.Position.X, ground + lift, root.Position.Z)
	model:PivotTo(CFrame.lookAt(at, at + look))
	-- Weld every loose part to the body (the art may come as loose parts); parts already joined stay as they are.
	local joined: { [BasePart]: boolean } = {}
	for _, joint in model:GetDescendants() do
		if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
			local j: any = joint
			if j.Part0 then
				joined[j.Part0] = true
			end
			if j.Part1 then
				joined[j.Part1] = true
			end
		end
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= body then
			if not joined[part] then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = body
				weld.Part1 = part
				weld.Parent = part
			end
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "MountWeld"
	weld.Part0 = root
	weld.Part1 = body
	weld.C0 = CFrame.new(0, lift - (root.Size.Y / 2 + hipBase + saddle), 0)
	weld.C1 = body.CFrame:ToObjectSpace(model:GetPivot())
	weld.Parent = body
	model.Name = "Mount"
	model:SetAttribute("Rig", "mount")
	model:SetAttribute("MountKind", id)
	model.Parent = character
	humanoid.HipHeight = hipBase + saddle
	local ok, err = pcall(Character.SetMountSpeed, Character, player, tuning("Speed", 48))
	if not ok then
		warn("[MountService] SetMountSpeed failed: " .. tostring(err))
		model:Destroy()
		humanoid.HipHeight = hipBase
		return
	end
	local ride: Ride = {
		Kind = id,
		Model = model,
		Character = character,
		Humanoid = humanoid,
		HipBase = hipBase,
		Saddle = saddle,
		Lift = lift,
		Weld = weld,
		Health = humanoid.Health,
		Connections = {},
	}
	rides[player] = ride
	-- Any health drop, from anything, dismounts.
	table.insert(
		ride.Connections,
		humanoid.HealthChanged:Connect(function(health: number)
			-- A real hit, not rounding, and not a lower MaxHealth clamping a full bar (a gear change).
			local clamped = health >= humanoid.MaxHealth - 0.01
			if health < ride.Health - 0.5 and not clamped then
				task.defer(dismount, player, nil)
			end
			ride.Health = health
		end)
	)
	-- Something else reset HipHeight (a look change re-scaling the body): take it as the new base, keep the seat.
	table.insert(
		ride.Connections,
		humanoid:GetPropertyChangedSignal("HipHeight"):Connect(function()
			local want = ride.HipBase + ride.Saddle
			if math.abs(humanoid.HipHeight - want) > 0.01 then
				ride.HipBase = humanoid.HipHeight
				ride.Weld.C0 = CFrame.new(0, ride.Lift - (root.Size.Y / 2 + ride.HipBase + ride.Saddle), 0)
				humanoid.HipHeight = ride.HipBase + ride.Saddle
			end
		end)
	)
	table.insert(
		ride.Connections,
		humanoid.Died:Connect(function()
			dismount(player, nil)
		end)
	)
	character:SetAttribute("Mounted", id)
	player:SetAttribute("Mounted", id)
end

local function call(player: Player)
	if rides[player] or calling[player] then
		return
	end
	local why = blocker(player)
	if why then
		if why ~= "" then
			message(player, why)
		end
		return
	end
	local root = rootOf(player.Character) :: BasePart
	local humanoid = humanoidOf(player.Character) :: Humanoid
	local token = os.clock()
	calling[player] = token
	local from = root.Position
	local health = humanoid.Health
	local summon = tuning("SummonTime", 0.8)
	Net.fire("Notify", player, "Mount", { Event = "Calling", Time = summon })
	task.delay(summon, function()
		if calling[player] ~= token then
			return
		end
		calling[player] = nil
		local nowRoot = rootOf(player.Character)
		local nowHumanoid = humanoidOf(player.Character)
		if not nowRoot or nowRoot ~= root or not nowHumanoid or nowHumanoid.Health < health - 0.01 then
			return
		end
		local drift = Vector3.new(nowRoot.Position.X - from.X, 0, nowRoot.Position.Z - from.Z).Magnitude
		if drift > SUMMON_DRIFT then
			message(player, "Stand still to call your mount.")
			return
		end
		if blocker(player) == nil then
			attach(player)
		end
	end)
end

-- Rider checks (combat, water, NoMount, a swapped character) and calls cancelled by a hit or a move.
local function checkRiders()
	for player, ride in rides do
		local character = player.Character
		local root = rootOf(character)
		local gone = player.Parent == nil or character ~= ride.Character or not root or ride.Humanoid.Health <= 0
		if gone or not root or inCombat(player) then
			dismount(player, nil)
		elseif inWater(ride.Character, root, ride.Humanoid) then
			dismount(player, "Your mount won't swim.")
		elseif inNoMount(root.Position) then
			dismount(player, "No riding here.")
		elseif fallingFar(ride.Character, root) then
			-- Soft: no fall damage in this game; the mount simply isn't under you on landing.
			dismount(player, "You slip off your mount.")
		end
	end
	for player in calling do
		if inCombat(player) then
			calling[player] = nil
		end
	end
end

local function grant(player: Player, quiet: boolean)
	local c = counters(player)
	local default = Mounts and Mounts.Default
	if not c or type(default) ~= "string" or ownedKind(player) ~= nil then
		return
	end
	c.Mount = default
	publish(player)
	if not quiet then
		Net.fire("Notify", player, "Mount", { Event = "Granted", Kind = default, Ready = canRideHere(player) })
	end
end

-- Public -------------------------------------------------------------------------------------------------------------

function MountService:IsMounted(player: Player): boolean
	return rides[player] ~= nil
end

-- Other services call this before something a rider can't do (ActivityService's prompts).
function MountService:Dismount(player: Player, text: string?)
	dismount(player, text)
end

-- Studio dev hook (execute_luau): give the default mount.
function MountService:DevGrant(player: Player)
	grant(player, false)
end

-- Lifecycle ----------------------------------------------------------------------------------------------------------

function MountService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	Character = registry.CharacterService
	Combat = registry.CombatService
end

function MountService:Start()
	if not Mounts then
		return -- Data/Mounts has not landed yet
	end
	local places = Mounts.Places
	local key = if type(Places.CurrentKey) == "function" then Places.CurrentKey() else nil
	placeAllowed = type(places) == "table" and type(key) == "string" and places[key] == true
	if IS_STUDIO and not hooksReady() and not warned then
		warned = true
		warn("[MountService] off: needs CharacterService:SetMountSpeed (A) and Net MountToggle")
	end

	local tag = if type(Mounts.NoMountTag) == "string" then Mounts.NoMountTag else "NoMount"
	local function addVolume(part: Instance)
		if part:IsA("BasePart") and not table.find(noMount, part) then
			table.insert(noMount, part)
		end
	end
	for _, part in CollectionService:GetTagged(tag) do
		addVolume(part)
	end
	-- H's blocks in workspace.Map.NoMount count with or without the tag.
	local map = workspace:FindFirstChild("Map")
	local folderName = if type(Mounts.NoMountFolder) == "string" then Mounts.NoMountFolder else "NoMount"
	local folder = map and map:FindFirstChild(folderName)
	if folder then
		for _, part in folder:GetDescendants() do
			addVolume(part)
		end
		folder.DescendantAdded:Connect(addVolume)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(addVolume)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(part)
		local index = table.find(noMount, part :: BasePart)
		if index then
			table.remove(noMount, index)
		end
	end)

	if (Definitions :: any).MountToggle then
		Net.on("MountToggle", function(player: Player, on: boolean)
			if on then
				call(player)
			else
				calling[player] = nil
				dismount(player, nil)
			end
		end)
	end

	GameEvents.Connect(function(player: Player, kind: string, id: string)
		if kind == "QuestComplete" and id == Mounts.UnlockQuest then
			grant(player, false)
		end
	end)

	local function onLoaded(player: Player, data: any)
		-- Finished the quest before this service existed: grant it quietly.
		local quests = type(data) == "table" and data.Quests
		local completed = type(quests) == "table" and quests.Completed
		if type(completed) == "table" and type(Mounts.UnlockQuest) == "string" and completed[Mounts.UnlockQuest] then
			grant(player, true)
		end
		publish(player)
		player.CharacterAdded:Connect(function()
			dismount(player, nil)
			cooldownUntil[player] = nil
		end)
	end
	PlayerData.Loaded:Connect(onLoaded)
	for _, player in Players:GetPlayers() do
		local data = PlayerData:Get(player)
		if type(data) == "table" then
			onLoaded(player, data)
		end
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		dismount(player, nil)
		calling[player] = nil
		cooldownUntil[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			if next(rides) ~= nil or next(calling) ~= nil then
				checkRiders()
			end
		end
	end)
end

return MountService
