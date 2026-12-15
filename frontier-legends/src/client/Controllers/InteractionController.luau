-- Proximity interactions (docs/CONTRACTS.md, Slice 2 > InteractionController).
-- Forge, Shop, Npc (quest dialog; also sends TalkTo), QuestBoard (daily quests) and Waystone (travel) prompts open a
-- UI through Opened(kind, info); walking away or dying fires Closed(). Skin prompts stay server-only.
-- Gathering stays server-side: here we only hide prompts of nodes that are empty for this player
-- (NodeState) and shorten the hold time of mining prompts by the local Miner level.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local player = Players.LocalPlayer

local NODE_TAG = "ResourceNode"
local CLOSE_MARGIN = 4 -- studs beyond Balance.Interact.Distance before an open Forge/Shop closes
local CHECK_INTERVAL = 0.25

local InteractionController = {}

-- (kind: "Forge" | "Shop" | "Npc" | "QuestBoard" | "Waystone", info: { ShopId?, NpcId?, WaystoneId? })
InteractionController.Opened = Signal.new()
InteractionController.Closed = Signal.new() -- ()

local openKind: string? = nil
local openInfo: { [string]: any }? = nil
local openAnchor: Instance? = nil -- the part (or attachment/model) the prompt belongs to

local nodeReadyAt: { [string]: number } = {} -- nodeId -> os.clock() when the node refills for this player

-- Helpers ----------------------------------------------------------------------

local function anchorPosition(anchor: Instance?): Vector3?
	if not anchor or not anchor:IsDescendantOf(workspace) then
		return nil
	end
	if anchor:IsA("BasePart") then
		return anchor.Position
	elseif anchor:IsA("Attachment") then
		return anchor.WorldPosition
	elseif anchor:IsA("Model") then
		return anchor:GetPivot().Position
	end
	return nil
end

-- Attribute on the prompt, or on its parent as a fallback.
local function promptAttribute(prompt: ProximityPrompt, name: string): any
	local value = prompt:GetAttribute(name)
	if value == nil and prompt.Parent then
		value = prompt.Parent:GetAttribute(name)
	end
	return value
end

local function getRoot(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil
	end
	return root
end

-- The tagged node (BasePart or Model) that owns a prompt.
local function nodeOfPrompt(prompt: ProximityPrompt): Instance?
	local current = prompt.Parent
	while current and current ~= workspace do
		if CollectionService:HasTag(current, NODE_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function minerLevel(state): number
	local professions = state and state:Get("Professions")
	local miner = if typeof(professions) == "table" then professions.Miner else nil
	local level = if typeof(miner) == "table" then miner.Level else nil
	return if typeof(level) == "number" then level else 1
end

-- Open / close -------------------------------------------------------------------

function InteractionController:GetOpen(): (string?, { [string]: any }?)
	return openKind, openInfo
end

function InteractionController:Close()
	if not openKind then
		return
	end
	openKind = nil
	openInfo = nil
	openAnchor = nil
	self.Closed:Fire()
end

function InteractionController:_open(kind: string, info: { [string]: any }, anchor: Instance?)
	if openKind and openKind ~= kind then
		self:Close()
	end
	openKind = kind
	openInfo = info
	openAnchor = anchor
	-- Fired again when the same prompt is used while already open, so the UI can re-show a closed panel.
	self.Opened:Fire(kind, info)
end

function InteractionController:_onPromptTriggered(prompt: ProximityPrompt, who: Player)
	if who ~= player then
		return
	end
	local kind = promptAttribute(prompt, "Interaction")
	if kind == "Forge" then
		self:_open("Forge", {}, prompt.Parent)
	elseif kind == "Shop" then
		local shopId = promptAttribute(prompt, "ShopId")
		self:_open("Shop", { ShopId = if typeof(shopId) == "string" then shopId else nil }, prompt.Parent)
	elseif kind == "Npc" then
		local npcId = promptAttribute(prompt, "NpcId")
		if typeof(npcId) == "string" then
			Net.send("TalkTo", npcId) -- counts Talk objectives (the server checks the distance)
			self:_open("Npc", { NpcId = npcId }, prompt.Parent)
		end
	elseif kind == "QuestBoard" then
		self:_open("QuestBoard", {}, prompt.Parent)
	elseif kind == "Waystone" then
		local waystoneId = promptAttribute(prompt, "WaystoneId")
		self:_open("Waystone", { WaystoneId = if typeof(waystoneId) == "string" then waystoneId else nil }, prompt.Parent)
	end
end

function InteractionController:_checkDistance()
	if not openKind then
		return
	end
	local root = getRoot()
	local position = anchorPosition(openAnchor)
	if not root or not position then
		self:Close()
		return
	end
	if (root.Position - position).Magnitude > Balance.Interact.Distance + CLOSE_MARGIN then
		self:Close()
	end
end

-- Resource nodes -----------------------------------------------------------------

local function isEmpty(nodeId: any): boolean
	if typeof(nodeId) ~= "string" then
		return false
	end
	local readyAt = nodeReadyAt[nodeId]
	return readyAt ~= nil and readyAt > os.clock()
end

-- Applies the empty/ready state and the Miner hold time to one prompt of a node.
function InteractionController:_applyPrompt(node: Instance, prompt: ProximityPrompt)
	prompt.Enabled = not isEmpty(node:GetAttribute("NodeId"))

	local resourceId = node:GetAttribute("ResourceId")
	local def = if typeof(resourceId) == "string" then (Items :: any)[resourceId] else nil
	local gather = def and def.Gather
	if gather and gather.Profession == "Miner" then
		local g = Balance.Gathering
		local factor = math.max(0.1, 1 - g.MinerSpeedPerLevel * (minerLevel(self._state) - 1))
		prompt.HoldDuration = g.HoldDuration * factor
	end
end

function InteractionController:_applyNode(node: Instance)
	for _, inst in node:GetDescendants() do
		if inst:IsA("ProximityPrompt") then
			self:_applyPrompt(node, inst)
		end
	end
end

function InteractionController:_applyNodeId(nodeId: string)
	for _, node in CollectionService:GetTagged(NODE_TAG) do
		if node:GetAttribute("NodeId") == nodeId then
			self:_applyNode(node)
		end
	end
end

function InteractionController:_applyAllNodes()
	for _, node in CollectionService:GetTagged(NODE_TAG) do
		self:_applyNode(node)
	end
end

function InteractionController:_onNodeState(nodeId: any, readyIn: any)
	if typeof(nodeId) ~= "string" or typeof(readyIn) ~= "number" then
		return
	end
	if readyIn > 0 then
		local readyAt = os.clock() + readyIn
		nodeReadyAt[nodeId] = readyAt
		task.delay(readyIn + 0.05, function()
			if nodeReadyAt[nodeId] == readyAt then
				nodeReadyAt[nodeId] = nil
				self:_applyNodeId(nodeId)
			end
		end)
	else
		nodeReadyAt[nodeId] = nil
	end
	self:_applyNodeId(nodeId)
end

-- A node streamed in (or was tagged later): apply its state now and to prompts added afterwards.
function InteractionController:_watchNode(node: Instance)
	self:_applyNode(node)
	local connections = {}
	table.insert(connections, node.DescendantAdded:Connect(function(inst)
		if inst:IsA("ProximityPrompt") then
			self:_applyPrompt(node, inst)
		end
	end))
	table.insert(connections, node:GetAttributeChangedSignal("NodeId"):Connect(function()
		self:_applyNode(node)
	end))
	self._nodeConnections[node] = connections
end

function InteractionController:_unwatchNode(node: Instance)
	local connections = self._nodeConnections[node]
	if connections then
		for _, connection in connections do
			connection:Disconnect()
		end
		self._nodeConnections[node] = nil
	end
end

-- Lifecycle ------------------------------------------------------------------------

function InteractionController:Init(registry)
	self._state = registry.StateController
	self._nodeConnections = {}
end

function InteractionController:Start()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		self:_onPromptTriggered(prompt, who)
	end)

	Net.listen("NodeState", function(nodeId, readyIn)
		self:_onNodeState(nodeId, readyIn)
	end)

	CollectionService:GetInstanceAddedSignal(NODE_TAG):Connect(function(node)
		self:_watchNode(node)
	end)
	CollectionService:GetInstanceRemovedSignal(NODE_TAG):Connect(function(node)
		self:_unwatchNode(node)
	end)
	for _, node in CollectionService:GetTagged(NODE_TAG) do
		self:_watchNode(node)
	end

	-- Miner level changes the local hold time.
	self._state.Changed:Connect(function(key)
		if key == "*" or key == "Professions" then
			self:_applyAllNodes()
		end
	end)

	-- Close on death, respawn and distance.
	local function bindCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 15)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				self:Close()
			end)
		end
	end
	player.CharacterAdded:Connect(function(character)
		self:Close()
		bindCharacter(character)
	end)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_INTERVAL then
			elapsed = 0
			self:_checkDistance()
		end
	end)
end

return InteractionController
