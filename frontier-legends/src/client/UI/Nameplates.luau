-- Nameplate over every Model tagged "Monster": name, level and HP from its attributes
-- (MonsterId, Level, Health, MaxHealth). Streaming-safe: plates follow the tag's added/removed signals,
-- so a monster that streams out, dies (pooled) or respawns simply gets its plate removed and rebuilt.
-- Status chips (Burn, Slow, Stun, Mark) under the bar come from the attributes BurnUntil, SlowUntil, StunUntil and
-- MarkUntil, which hold the server time the effect ends (compared with workspace:GetServerTimeNow()).
-- The name is tinted with the colour of the first active status.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Monsters = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Monsters"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local TAG = "Monster"
local MAX_DISTANCE = 60
local PART_WAIT = 5 -- seconds to wait for the model's parts after the tag appears
local STATUS_REFRESH = 0.2 -- seconds between status checks (statuses also refresh on attribute changes)

-- In display order; the first active one tints the name.
local STATUSES = {
	{ Attribute = "StunUntil", Label = "Stun", Color = Color3.fromRGB(236, 204, 120) },
	{ Attribute = "BurnUntil", Label = "Burn", Color = Color3.fromRGB(255, 150, 60) },
	{ Attribute = "SlowUntil", Label = "Slow", Color = Color3.fromRGB(150, 210, 255) },
	{ Attribute = "MarkUntil", Label = "Mark", Color = Color3.fromRGB(225, 90, 100) },
}
local STATUS_ATTRIBUTES = {}
for _, status in STATUSES do
	STATUS_ATTRIBUTES[status.Attribute] = true
end

local Nameplates = {}
Nameplates.__index = Nameplates

local function findAdornee(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

function Nameplates.new()
	local self = setmetatable({}, Nameplates)
	self._plates = {} :: { [Instance]: { Gui: BillboardGui, Connections: { RBXScriptConnection }, UpdateStatus: () -> () } }

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < STATUS_REFRESH then
			return
		end
		elapsed = 0
		for _, plate in self._plates do
			plate.UpdateStatus()
		end
	end)

	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
		self:_add(inst)
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(inst)
		self:_remove(inst)
	end)
	for _, inst in CollectionService:GetTagged(TAG) do
		task.spawn(function()
			self:_add(inst)
		end)
	end
	return self
end

function Nameplates:_remove(model: Instance)
	local plate = self._plates[model]
	if not plate then
		return
	end
	self._plates[model] = nil
	for _, connection in plate.Connections do
		connection:Disconnect()
	end
	plate.Gui:Destroy()
end

function Nameplates:_add(model: Instance)
	if not model:IsA("Model") or self._plates[model] then
		return
	end
	local adornee = findAdornee(model)
	if not adornee then
		-- Parts may arrive a moment after the tag; wait briefly.
		local deadline = os.clock() + PART_WAIT
		while not adornee and os.clock() < deadline and model.Parent and CollectionService:HasTag(model, TAG) do
			task.wait(0.2)
			adornee = findAdornee(model)
		end
		if not adornee or self._plates[model] or not CollectionService:HasTag(model, TAG) then
			return
		end
	end

	-- A Humanoid would draw Roblox's own name and health bar: hide it locally.
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end

	local gui = Theme.create("BillboardGui", {
		Name = "Nameplate",
		Size = UDim2.fromOffset(190, 72),
		ExtentsOffsetWorldSpace = Vector3.new(0, 1, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0),
		MaxDistance = MAX_DISTANCE,
		LightInfluence = 0,
		AlwaysOnTop = false,
		ResetOnSpawn = false,
		Adornee = adornee,
	})

	local nameLabel = Theme.label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = Theme.TextSize.Caption,
		Font = Theme.Font.Text,
		TextColor3 = Theme.Color.Text,
		RichText = true,
		Parent = gui,
	})
	Theme.textStroke(nameLabel, 0.2, 1)

	local bar = Theme.bar({
		Parent = gui,
		Name = "Health",
		Position = UDim2.new(0, 10, 0, 28),
		Size = UDim2.new(1, -20, 0, 18),
		Color = Theme.Color.Health,
		Trail = true,
		TextSize = 18,
	})
	if bar.Label then
		bar.Label.TextXAlignment = Enum.TextXAlignment.Center
	end

	-- Status chips row.
	local statusRow = Theme.create("Frame", {
		Name = "Status",
		Position = UDim2.fromOffset(10, 50),
		Size = UDim2.new(1, -20, 0, 20),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = statusRow,
	})
	local chips = {}
	for order, status in STATUSES do
		local chip = Theme.create("Frame", {
			Name = status.Label,
			Size = UDim2.fromOffset(40, 20),
			BackgroundColor3 = Theme.Color.PanelDeep,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			Visible = false,
			LayoutOrder = order,
			Parent = statusRow,
		})
		Theme.stroke(chip, status.Color, 0.1, 1)
		Theme.label({
			Size = UDim2.fromScale(1, 1),
			Text = status.Label,
			Font = Theme.Font.Bold,
			TextSize = 14,
			TextColor3 = status.Color,
			Parent = chip,
		})
		chips[status.Attribute] = chip
	end
	local tint: Color3? = nil

	local function updateTitle()
		local id = model:GetAttribute("MonsterId")
		local def = if typeof(id) == "string" then Monsters[id] else nil
		local name = if def then def.Name elseif typeof(id) == "string" then id else model.Name
		local level = model:GetAttribute("Level")
		if typeof(level) == "number" then
			-- Level in emerald, name in ivory.
			nameLabel.Text = string.format('<font color="#2ECC8C">Lv %d</font>  %s', level, name)
		else
			nameLabel.Text = name
		end
		nameLabel.TextColor3 = tint or Theme.Color.Text
	end

	local function updateStatus()
		local now = workspace:GetServerTimeNow()
		local first: Color3? = nil
		for _, status in STATUSES do
			local untilTime = model:GetAttribute(status.Attribute)
			local active = typeof(untilTime) == "number" and untilTime > now
			chips[status.Attribute].Visible = active
			if active and not first then
				first = status.Color
			end
		end
		if first ~= tint then
			tint = first
			nameLabel.TextColor3 = tint or Theme.Color.Text
		end
	end

	local function updateHealth(instant: boolean)
		local health = model:GetAttribute("Health")
		local maxHealth = model:GetAttribute("MaxHealth")
		if typeof(health) == "number" and typeof(maxHealth) == "number" then
			bar:Set(health, maxHealth, instant)
			gui.Enabled = health > 0
		else
			bar:Set(nil, nil, true)
		end
	end

	local connections = {}
	table.insert(connections, model.AttributeChanged:Connect(function(attribute)
		if attribute == "Health" or attribute == "MaxHealth" then
			updateHealth(false)
		elseif attribute == "MonsterId" or attribute == "Level" then
			updateTitle()
		elseif STATUS_ATTRIBUTES[attribute] then
			updateStatus()
		end
	end))
	table.insert(connections, adornee.AncestryChanged:Connect(function()
		if not adornee:IsDescendantOf(model) then
			-- The part was replaced: rebuild on a fresh part.
			self:_remove(model)
			if model.Parent and CollectionService:HasTag(model, TAG) then
				task.defer(function()
					self:_add(model)
				end)
			end
		end
	end))

	updateTitle()
	updateHealth(true)
	updateStatus()
	-- Parented to the monster's own part, so it disappears with it (stream-out, pooling) and is never seen by the server.
	gui.Parent = adornee
	self._plates[model] = { Gui = gui, Connections = connections, UpdateStatus = updateStatus }
end

return Nameplates
