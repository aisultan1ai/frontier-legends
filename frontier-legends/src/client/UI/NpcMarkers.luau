-- Markers over NPC-tagged parts (attribute NpcId, Data/Npcs) and QuestBoard-tagged parts: the name and role, plus a
-- gold "!" when a quest is available, a gold "?" when one is ready to turn in, and a grey "?" while one is in
-- progress (QuestInfo.npcStatus). Streaming-safe: markers follow the tags' added/removed signals and are parented
-- to the tagged part, so they vanish with it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Npcs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Npcs"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))

local NPC_TAG = "NPC"
local BOARD_TAG = "QuestBoard"
local MAX_DISTANCE = 80

local NpcMarkers = {}
NpcMarkers.__index = NpcMarkers

-- Part the marker hangs on: the tagged part, or a tagged Model's root / primary / first part.
local function adorneeOf(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		local root = inst:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			return root
		end
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- Height above the part's centre where the marker sits: the top of the NPC's model if the part is in one.
local function topOffset(inst: Instance, part: BasePart): number
	local model = if inst:IsA("Model") then inst else part.Parent
	if model and model:IsA("Model") and model ~= workspace then
		local ok, cf, size = pcall(function()
			return model:GetBoundingBox()
		end)
		if ok then
			return math.max(part.Size.Y / 2, cf.Position.Y + size.Y / 2 - part.Position.Y) + 0.6
		end
	end
	return part.Size.Y / 2 + 0.6
end

function NpcMarkers.new(registry)
	local self = setmetatable({}, NpcMarkers)
	self.State = registry.StateController
	self._markers = {} :: { [Instance]: { Gui: BillboardGui, Mark: TextLabel, NpcId: string } }

	for _, tag in { NPC_TAG, BOARD_TAG } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			self:_add(inst, tag)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			self:_remove(inst)
		end)
		for _, inst in CollectionService:GetTagged(tag) do
			task.spawn(function()
				self:_add(inst, tag)
			end)
		end
	end

	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Quests" or key == "Level" or key == "Mastery" or key == "Inventory" or key == "Loadout" then
			self:RefreshAll()
		end
	end)
	QuestInfo.Loaded:Connect(function()
		self:RefreshAll()
	end)
	return self
end

function NpcMarkers:_remove(inst: Instance)
	local marker = self._markers[inst]
	if marker then
		self._markers[inst] = nil
		marker.Gui:Destroy()
	end
end

function NpcMarkers:_add(inst: Instance, tag: string)
	if self._markers[inst] then
		return
	end
	local npcId: string
	local name, role
	if tag == BOARD_TAG then
		npcId = QuestInfo.BOARD
		name, role = "Quest Board", "Daily quests"
	else
		local id = inst:GetAttribute("NpcId")
		if typeof(id) ~= "string" then
			return
		end
		npcId = id
		local def = (Npcs :: any)[id]
		name = if def then def.Name else id
		role = if def then def.Role else ""
	end
	local part = adorneeOf(inst)
	if not part then
		return
	end

	local gui = Theme.create("BillboardGui", {
		Name = "NpcMarker",
		Size = UDim2.fromOffset(220, 84),
		StudsOffsetWorldSpace = Vector3.new(0, topOffset(inst, part) + 1.6, 0),
		MaxDistance = MAX_DISTANCE,
		LightInfluence = 0,
		AlwaysOnTop = false,
		ResetOnSpawn = false,
		Adornee = part,
	})
	local mark = Theme.label({
		Name = "Mark",
		Size = UDim2.new(1, 0, 0, 38),
		Font = Theme.Font.Bold,
		TextSize = 34,
		TextColor3 = Theme.Color.Gold,
		Text = "",
		Parent = gui,
	})
	Theme.textStroke(mark, 0.2, 2)
	local nameLabel = Theme.label({
		Name = "Name",
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 0, 22),
		Font = Theme.Font.Bold,
		TextSize = 18,
		Text = name,
		Parent = gui,
	})
	Theme.textStroke(nameLabel, 0.3, 1)
	local roleLabel = Theme.label({
		Name = "Role",
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 14,
		TextColor3 = Theme.Color.GoldDim,
		Text = role,
		Parent = gui,
	})
	Theme.textStroke(roleLabel, 0.3, 1)
	gui.Parent = part

	self._markers[inst] = { Gui = gui, Mark = mark, NpcId = npcId }
	self:_refresh(self._markers[inst])
end

function NpcMarkers:_refresh(marker: any)
	local status = QuestInfo.npcStatus(self.State.Data, marker.NpcId)
	if status == "Ready" then
		marker.Mark.Text = "?"
		marker.Mark.TextColor3 = Theme.Color.Gold
	elseif status == "Available" then
		marker.Mark.Text = "!"
		marker.Mark.TextColor3 = Theme.Color.Gold
	elseif status == "Progress" then
		marker.Mark.Text = "?"
		marker.Mark.TextColor3 = Color3.fromRGB(150, 150, 150)
	else
		marker.Mark.Text = ""
	end
end

function NpcMarkers:RefreshAll()
	for _, marker in self._markers do
		self:_refresh(marker)
	end
end

return NpcMarkers
