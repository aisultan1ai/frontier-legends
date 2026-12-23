-- Proximity interactions (docs/CONTRACTS.md, Slice 2 > InteractionController).
-- Forge, Shop, Npc (quest dialog; also sends TalkTo), QuestBoard (daily quests), Waystone (travel), DungeonEntrance
-- (Slice 6 Ruins gate) and GuildRegistrar (Slice 8 Guild Registry desk: GuildCreate) prompts open a UI through Opened(kind, info); walking away or dying fires Closed().
-- Skin prompts stay server-only.
-- Two prompts are made here, on this client only (the server checks the distance itself): "Touch the stone" at the
-- obelisk (the QuestArea part area_obelisk; kind "Awakening") and "Change your look" at a part tagged LookMirror (kind
-- "Mirror").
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
local AREA_TAG = "QuestArea"
local OBELISK_AREA = "area_obelisk"
local MIRROR_TAG = "LookMirror"
local OBELISK_RANGE = 16 -- studs; the server accepts 12 from the area's edge
local MIRROR_RANGE = 10

local InteractionController = {}

-- (kind: "Forge" | "Shop" | "Npc" | "QuestBoard" | "Waystone" | "DungeonEntrance" | "GuildRegistrar",
--  | "Awakening" | "Mirror", info: { ShopId?, NpcId?, WaystoneId?, DungeonId?, Range? })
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
	elseif kind == "DungeonEntrance" then
		-- Slice 6: the Ruins gate (TravelService's prompt) opens the Party panel on its Enter tab.
		local dungeonId = promptAttribute(prompt, "DungeonId")
		self:_open("DungeonEntrance", { DungeonId = if typeof(dungeonId) == "string" then dungeonId else nil }, prompt.Parent)
	elseif kind == "GuildRegistrar" then
		-- Slice 8: the Guild Registry desk (GuildService's prompt) opens GuildCreate.
		self:_open("GuildRegistrar", {}, prompt.Parent)
	elseif kind == "Awakening" then
		self:_open("Awakening", { Range = OBELISK_RANGE }, prompt.Parent)
	elseif kind == "Mirror" then
		self:_open("Mirror", { Range = MIRROR_RANGE }, prompt.Parent)
	end
end

-- Local prompts (obelisk, mirror) ---------------------------------------------------

function InteractionController:_addLocalPrompt(inst: Instance, kind: string, range: number)
	local part = if inst:IsA("BasePart")
		then inst
		elseif inst:IsA("Model") then inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if not part or self._localPrompts[inst] then
		return
	end
	local holder = Instance.new("Attachment")
	holder.Name = kind .. "Prompt"
	-- Three studs over the foot of the part, so a tall area still has its prompt at chest height.
	holder.Parent = part -- first: WorldPosition means nothing without a parent
	holder.WorldPosition = part.Position - Vector3.new(0, math.max(part.Size.Y / 2 - 3, 0), 0)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = kind
	prompt.ActionText = if kind == "Mirror" then "Change your look" else "Touch the stone"
	prompt.MaxActivationDistance = range
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt:SetAttribute("Interaction", kind)
	prompt.Parent = holder
	self._localPrompts[inst] = prompt
	self:_refreshObelisk()
end

-- "Touch the stone" before the Awakening, "Awaken again" with a token or an unanswered draw, nothing otherwise.
function InteractionController:_refreshObelisk()
	local origin = self._state:Get("Origin")
	local awake = typeof(origin) == "table" and origin.Id ~= nil and origin.Id ~= ""
	local pending = typeof(origin) == "table" and typeof(origin.Pending) == "table" and #origin.Pending > 0
	local tokens = if typeof(origin) == "table" then tonumber(origin.Tokens) or 0 else 0
	for _, prompt in self._localPrompts do
		if prompt.Name == "Awakening" then
			prompt.ActionText = if awake then "Awaken again" else "Touch the stone"
			prompt.Enabled = typeof(origin) == "table" and (not awake or pending or tokens > 0)
		end
	end
end

function InteractionController:_watchLocalPrompts()
	local function watch(tag: string, add: (Instance) -> ())
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			local prompt = self._localPrompts[inst]
			if prompt then
				self._localPrompts[inst] = nil
				if prompt.Parent then
					prompt.Parent:Destroy()
				end
			end
		end)
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
	end
	watch(AREA_TAG, function(inst)
		if inst:GetAttribute("AreaId") == OBELISK_AREA then
			self:_addLocalPrompt(inst, "Awakening", OBELISK_RANGE)
		end
	end)
	watch(MIRROR_TAG, function(inst)
		self:_addLocalPrompt(inst, "Mirror", MIRROR_RANGE)
	end)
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
	local range = if openInfo and openInfo.Range then openInfo.Range else Balance.Interact.Distance
	if (root.Position - position).Magnitude > range + CLOSE_MARGIN then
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
	self._localPrompts = {} :: { [Instance]: ProximityPrompt }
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
		if key == "*" or key == "Origin" then
			self:_refreshObelisk()
		end
	end)
	self:_watchLocalPrompts()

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
