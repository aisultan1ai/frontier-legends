--!strict
-- Resource nodes: mining, chopping and herb picking (GDD 6.3; CONTRACTS.md "GatheringService").
-- Nodes are BaseParts or Models tagged ResourceNode with a ResourceId attribute (an Items id with Gather).
-- Each player has their own state per node: hits left and when it refills. The server holds the truth;
-- the client only hides the prompt of an empty node after NodeState.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance"))
local Items = require(DataFolder:WaitForChild("Items")) :: any
local Net = require(Shared:WaitForChild("Net"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local NODE_TAG = "ResourceNode"
local PROMPT_NAME = "GatherPrompt"
local DISTANCE_GRACE = 2 -- studs added to Gathering.Distance (contract)
local ACTION_TEXT: { [string]: string } = { Ore = "Mine", Wood = "Chop", Herbs = "Gather" }

type Node = {
	Id: string,
	Instance: Instance,
	ResourceId: string,
	Gather: any,
	Hits: number,
	Respawn: number,
	Connection: RBXScriptConnection?,
}

type NodeState = { HitsLeft: number, ReadyAt: number } -- ReadyAt 0 = available

local GatheringService = {}

local Inventory: any = nil
local Profession: any = nil
local Origin: any = nil

local rng = Random.new()
local nodes: { [string]: Node } = {}
local nodeIdOf: { [Instance]: string } = {}
local nextNodeNumber = 0
local playerNodes: { [Player]: { [string]: NodeState } } = {}
local lastHit: { [Player]: number } = {}

-- Helpers ---------------------------------------------------------------------

-- The hero origin's passive (Data/Origins Passive) when it is of `kind`, else nil (OriginService may be absent).
local function originPassive(player: Player, kind: string): any
	if Origin == nil or type(Origin.GetOrigin) ~= "function" then
		return nil
	end
	local ok, _, def = pcall(Origin.GetOrigin, Origin, player)
	local passive = if ok and type(def) == "table" then def.Passive else nil
	if type(passive) == "table" and passive.Kind == kind then
		return passive
	end
	return nil
end

local function message(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Distance from `point` to the node's bounding box (0 inside it).
local function distanceTo(instance: Instance, point: Vector3): number
	local cf: CFrame, size: Vector3
	if instance:IsA("BasePart") then
		cf, size = instance.CFrame, instance.Size
	elseif instance:IsA("Model") then
		cf, size = instance:GetBoundingBox()
	else
		return math.huge
	end
	local p = cf:PointToObjectSpace(point)
	local half = size / 2
	local dx = math.max(math.abs(p.X) - half.X, 0)
	local dy = math.max(math.abs(p.Y) - half.Y, 0)
	local dz = math.max(math.abs(p.Z) - half.Z, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function promptParent(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function numberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	if typeof(value) == "number" and value == value and value > 0 then
		return value
	end
	return nil
end

local function getState(player: Player, node: Node): NodeState
	local states = playerNodes[player]
	if not states then
		states = {}
		playerNodes[player] = states
	end
	local state = states[node.Id]
	if not state then
		state = { HitsLeft = node.Hits, ReadyAt = 0 }
		states[node.Id] = state
	end
	if state.ReadyAt > 0 and os.clock() >= state.ReadyAt then
		state.HitsLeft = node.Hits
		state.ReadyAt = 0
	end
	return state
end

-- Gathering ----------------------------------------------------------------------

local function refill(player: Player, nodeId: string, readyAt: number)
	local states = playerNodes[player]
	local state = states and states[nodeId]
	local node = nodes[nodeId]
	if not state or not node or state.ReadyAt ~= readyAt or player.Parent == nil then
		return
	end
	state.HitsLeft = node.Hits
	state.ReadyAt = 0
	Net.fire("NodeState", player, nodeId, 0)
end

local function onGather(player: Player, nodeId: string)
	local node = nodes[nodeId]
	if not node or node.Instance.Parent == nil or player.Parent == nil then
		return
	end
	local root = aliveRoot(player)
	if not root then
		return
	end
	if distanceTo(node.Instance, root.Position) > Balance.Gathering.Distance + DISTANCE_GRACE then
		return -- the prompt cannot fire from this far; ignore quietly
	end
	local now = os.clock()
	-- Rootborn (origin GatherSpeed): gathering is Value faster. The client shortens its prompt hold the same way.
	local fast = originPassive(player, "GatherSpeed")
	local cut = if fast then math.clamp(tonumber(fast.Value) or 0, 0, 0.5) else 0
	local interval = Balance.Gathering.HitInterval * (1 - cut)
	if now - (lastHit[player] or -math.huge) < interval then
		return
	end

	local gather = node.Gather
	local profession: string? = gather.Profession
	local level = 1
	if profession then
		level = Profession:GetLevel(player, profession)
		if level < (gather.Level or 1) then
			message(player, ("Requires %s level %d"):format(profession, gather.Level))
			return
		end
	end

	local state = getState(player, node)
	if state.ReadyAt > 0 or state.HitsLeft <= 0 then
		local readyIn = math.max(0, state.ReadyAt - now)
		Net.fire("NodeState", player, nodeId, readyIn) -- resync the client prompt
		return
	end

	local count = 1
	if profession == "Miner" and rng:NextNumber() < Balance.Gathering.MinerDoublePerLevel * level then
		count = 2
	end
	-- Starwoven (origin BonusCommonDrop): a chance of the yield again, Common resources only.
	local bonus = originPassive(player, "BonusCommonDrop")
	local def = Items[node.ResourceId]
	if bonus and def and def.Rarity == "Common" and rng:NextNumber() < (tonumber(bonus.Value) or 0) then
		count *= 2
	end
	lastHit[player] = now
	if not Inventory:AddStack(player, node.ResourceId, count) then
		message(player, "Inventory is full")
		return
	end

	state.HitsLeft -= 1
	if state.HitsLeft <= 0 then
		local readyAt = now + node.Respawn
		state.ReadyAt = readyAt
		Net.fire("NodeState", player, nodeId, node.Respawn)
		task.delay(node.Respawn, refill, player, nodeId, readyAt)
	end

	if profession and (gather.XP or 0) > 0 then
		Profession:AddXP(player, profession, gather.XP)
	end
	GameEvents.Fire(player, "Gather", node.ResourceId, count)
	Net.fire("Notify", player, "Loot", { Gold = 0, Items = { { Id = node.ResourceId, Count = count } } })
end

-- Nodes ------------------------------------------------------------------------

local function setupNode(instance: Instance)
	if nodeIdOf[instance] then
		return
	end
	local resourceId = instance:GetAttribute("ResourceId")
	local def = if typeof(resourceId) == "string" then Items[resourceId] else nil
	if not def or not def.Gather then
		warn("[GatheringService] ResourceNode needs a ResourceId with Gather: " .. instance:GetFullName())
		return
	end
	local parent = promptParent(instance)
	if not parent then
		warn("[GatheringService] ResourceNode has no BasePart for its prompt: " .. instance:GetFullName())
		return
	end

	-- Keep a NodeId set in the map if it is unique, otherwise make one.
	local nodeId = instance:GetAttribute("NodeId")
	if typeof(nodeId) ~= "string" or nodeId == "" or nodes[nodeId] then
		repeat
			nextNodeNumber += 1
			nodeId = "node_" .. nextNodeNumber
		until nodes[nodeId] == nil
		instance:SetAttribute("NodeId", nodeId)
	end
	local id: string = nodeId :: string

	local gather = def.Gather
	local node: Node = {
		Id = id,
		Instance = instance,
		ResourceId = resourceId :: string,
		Gather = gather,
		Hits = math.floor(numberAttribute(instance, "Hits") or gather.Hits or Balance.Gathering.DefaultHits),
		Respawn = numberAttribute(instance, "RespawnTime") or gather.Respawn or Balance.Gathering.DefaultRespawn,
	}
	node.Hits = math.max(1, node.Hits)
	nodes[id] = node
	nodeIdOf[instance] = id

	local prompt = parent:FindFirstChild(PROMPT_NAME)
	if not (prompt and prompt:IsA("ProximityPrompt")) then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = PROMPT_NAME
	end
	local p = prompt :: ProximityPrompt
	p.ActionText = ACTION_TEXT[def.Category] or "Gather"
	p.ObjectText = def.Name
	p.HoldDuration = Balance.Gathering.HoldDuration
	p.MaxActivationDistance = Balance.Gathering.Distance
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Default
	p:SetAttribute("Interaction", "Gather")
	p:SetAttribute("NodeId", id)
	p.Parent = parent
	node.Connection = p.Triggered:Connect(function(player: Player)
		onGather(player, id)
	end)
end

local function removeNode(instance: Instance)
	local id = nodeIdOf[instance]
	if not id then
		return
	end
	nodeIdOf[instance] = nil
	local node = nodes[id]
	if node and node.Connection then
		node.Connection:Disconnect() -- a re-tagged node connects again in setupNode
	end
	nodes[id] = nil
	for _, states in playerNodes do
		states[id] = nil
	end
end

-- Lifecycle ----------------------------------------------------------------------

function GatheringService:Init(registry: { [string]: any })
	Inventory = registry.InventoryService
	Profession = registry.ProfessionService
	Origin = registry.OriginService
end

function GatheringService:Start()
	for _, instance in CollectionService:GetTagged(NODE_TAG) do
		setupNode(instance)
	end
	CollectionService:GetInstanceAddedSignal(NODE_TAG):Connect(setupNode)
	CollectionService:GetInstanceRemovedSignal(NODE_TAG):Connect(removeNode)

	Players.PlayerRemoving:Connect(function(player)
		playerNodes[player] = nil
		lastHit[player] = nil
	end)
end

return GatheringService
