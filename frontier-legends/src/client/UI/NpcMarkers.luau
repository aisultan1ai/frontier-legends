-- Markers over NPC-tagged parts (attribute NpcId, Data/Npcs) and QuestBoard-tagged parts: the name and role, plus a
-- gold "!" when a quest is available, a gold "?" when one is ready to turn in, and a grey "?" while one is in
-- progress (QuestInfo.npcStatus). Streaming-safe: markers follow the tags' added/removed signals and are parented
-- to the tagged part, so they vanish with it.
-- Slice 9 (zones behind portals): ZonePortal-tagged parts (attribute Place) and the DungeonEntrance gate (DungeonId)
-- get a marker too: the zone's name in its colour, its level range, and the strongest quest mark of that Place
-- (QuestInfo.placeStatus). In a zone, the return portal (Place = Greenhaven) carries the hub's marks, so quest work
-- in another Place always points at the portal that leads towards it. A sealed gate (Sealed = true, set locally by
-- PortalPanel until its RequiresQuest is done) says "Sealed" with no quest mark; a closed one (Open = false) has none.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Npcs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Npcs"))
local Places = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Places"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local NPC_TAG = "NPC"
local BOARD_TAG = "QuestBoard"
local MAX_DISTANCE = 80
local PORTAL_TAG = "ZonePortal"
local GATE_TAG = "DungeonEntrance"
local PORTAL_MAX_DISTANCE = 220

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
-- Height of a model's visible top above `part`. Invisible helpers (a PortalBeacon anchor over a gate, collision
-- slabs) are skipped, so a marker sits on the stone rather than up where an anchor floats.
local function visibleTop(model: Instance): number?
	local top: number? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local cf, size = d.CFrame, d.Size
			local extent = math.abs(cf.XVector.Y) * size.X / 2 + math.abs(cf.YVector.Y) * size.Y / 2
				+ math.abs(cf.ZVector.Y) * size.Z / 2
			local y = cf.Position.Y + extent
			if not top or y > top then
				top = y
			end
		end
	end
	return top
end

local function topOffset(inst: Instance, part: BasePart): number
	local model = if inst:IsA("Model") then inst else part.Parent
	if model and model:IsA("Model") and model ~= workspace then
		local top = visibleTop(model)
		if top then
			return math.max(part.Size.Y / 2, top - part.Position.Y) + 0.6
		end
	end
	return part.Size.Y / 2 + 0.6
end

-- Shared with WorldLines, whose bubbles sit over the same heads.
NpcMarkers.adorneeOf = adorneeOf
NpcMarkers.topOffset = topOffset

function NpcMarkers.new(registry)
	local self = setmetatable({}, NpcMarkers)
	self.State = registry.StateController
	self._markers = {} :: { [Instance]: { Gui: BillboardGui, Mark: TextLabel, NpcId: string } }

	self._placeStatus = {} :: { [string]: string }
	for _, tag in { NPC_TAG, BOARD_TAG, PORTAL_TAG, GATE_TAG } do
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

-- The Places key a portal or the dungeon gate leads to, or nil.
local function portalPlace(inst: Instance, tag: string): string?
	if tag == PORTAL_TAG then
		local place = inst:GetAttribute("Place")
		return if typeof(place) == "string" and place ~= "" then place else nil
	end
	local dungeonId = inst:GetAttribute("DungeonId")
	return if typeof(dungeonId) == "string" then Places.ForDungeon(dungeonId) else nil
end

local function portalHidden(inst: Instance): boolean
	return inst:GetAttribute("Open") == false
end

function NpcMarkers:_addPortal(inst: Instance, tag: string)
	local place = portalPlace(inst, tag)
	local part = adorneeOf(inst)
	if not place or not part then
		return
	end
	local color = ZoneInfo.color(place)
	local gui = Theme.create("BillboardGui", {
		Name = "PortalMarker",
		Size = UDim2.fromOffset(240, 84),
		StudsOffsetWorldSpace = Vector3.new(0, topOffset(inst, part) + 2.2, 0),
		MaxDistance = PORTAL_MAX_DISTANCE,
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
		Size = UDim2.new(1, 0, 0, 24),
		Font = Theme.Font.Bold,
		TextSize = 20,
		TextColor3 = color,
		Text = ZoneInfo.name(place),
		Parent = gui,
	})
	Theme.textStroke(nameLabel, 0.2, 2)
	local levels = Theme.label({
		Name = "Levels",
		Position = UDim2.fromOffset(0, 64),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 14,
		TextColor3 = Theme.Color.GoldDim,
		Text = ZoneInfo.levelText(place) or "",
		Parent = gui,
	})
	Theme.textStroke(levels, 0.3, 1)
	gui.Enabled = not portalHidden(inst)
	gui.Parent = part
	local marker = { Gui = gui, Mark = mark, Place = place, Inst = inst, Levels = levels, LevelText = levels.Text }
	self._markers[inst] = marker
	for _, attribute in { "Open", "Sealed" } do
		inst:GetAttributeChangedSignal(attribute):Connect(function()
			if self._markers[inst] == marker then
				gui.Enabled = not portalHidden(inst)
				self:_refresh(marker)
			end
		end)
	end
	self:_refresh(marker)
end

function NpcMarkers:_add(inst: Instance, tag: string)
	if self._markers[inst] then
		return
	end
	if tag == PORTAL_TAG or tag == GATE_TAG then
		self:_addPortal(inst, tag)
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
	local status
	if marker.Place then
		-- A portal shows the work of the Place it leads towards (from a zone, everything else goes via the hub).
		local here = ZoneInfo.currentKey()
		local sealed = marker.Inst:GetAttribute("Sealed") == true
		marker.Levels.Text = if sealed then "Sealed" else marker.LevelText
		marker.Levels.TextColor3 = if sealed then Theme.Color.TextDim else Theme.Color.GoldDim
		if sealed then
			status = nil
		elseif marker.Place == ZoneInfo.HUB and here ~= ZoneInfo.HUB then
			local best, rank = nil, 0
			local ranks = { Ready = 3, Available = 2, Progress = 1 }
			for place, placeStatus in self._placeStatus do
				if place ~= here and (ranks[placeStatus] or 0) > rank then
					best, rank = placeStatus, ranks[placeStatus]
				end
			end
			status = best
		else
			status = self._placeStatus[marker.Place]
		end
	else
		status = QuestInfo.npcStatus(self.State.Data, marker.NpcId)
	end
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
	self._placeStatus = QuestInfo.placeStatus(self.State.Data)
	for _, marker in self._markers do
		self:_refresh(marker)
	end
end

return NpcMarkers
