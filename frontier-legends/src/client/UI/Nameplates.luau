-- Nameplate over every Model tagged "Monster": name, level and HP from its attributes
-- (MonsterId, Level, Health, MaxHealth). Streaming-safe: plates follow the tag's added/removed signals,
-- so a monster that streams out, dies (pooled) or respawns simply gets its plate removed and rebuilt.
-- Status chips (Burn, Slow, Stun, Mark) under the bar come from the attributes BurnUntil, SlowUntil, StunUntil and
-- MarkUntil, which hold the server time the effect ends (compared with workspace:GetServerTimeNow()).
-- The name is tinted with the colour of the first active status.
--
-- Compact style (matches the HUD): a 130 x 42 plate at scale 1 - one name line ("Lv 3  Grey Wolf", 12 pt), a thin
-- 7 tall HP bar and small chips. Offset-sized, so it keeps its pixel size at any distance; one plate scale follows
-- the viewport like the HUD (Theme.DesktopSize), clamped 0.9..1.3. The HP numbers show only while the monster is
-- damaged or locked (then the bar is 11 tall).
-- Elites and bosses also get a thin Posture bar under the HP bar (PostureBar; the plate is POSTURE_H taller). While the
-- monster is exposed it drains as the countdown of the open window.
-- Who gets a plate (re-checked every 0.2 s), to keep groups readable:
--   * the locked target (gold edge on the bar), a damaged monster, or one with a status or Posture: within
--     ACTIVE_RANGE;
--   * otherwise ("idle", full HP): only the single nearest idle monster, and only within IDLE_RANGE
--     (IDLE_RANGE_AGGRESSIVE for Behavior "Aggressive", so threats are seen earlier).
-- The target-lock Highlight itself is EffectsController's; this only follows Targeting.Changed.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Monsters = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Monsters"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local PostureBar = require(script.Parent:WaitForChild("PostureBar"))
local Targeting = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Targeting"))

local player = Players.LocalPlayer

local TAG = "Monster"
local MAX_DISTANCE = 70 -- BillboardGui cap
local ACTIVE_RANGE = 60 -- locked / damaged / status
local IDLE_RANGE = 20 -- full-HP Passive and Flee monsters
local IDLE_RANGE_AGGRESSIVE = 40
local PART_WAIT = 5 -- seconds to wait for the model's parts after the tag appears
local STATUS_REFRESH = 0.2 -- seconds between status and visibility checks (statuses also refresh on attribute changes)

local PLATE_W = 130
local PLATE_H = 42
local NAME_H = 14
local BAR_W = 96
local BAR_H = 7
local BAR_H_NUMBERS = 11
local POSTURE_BAR_H = 4
local POSTURE_H = POSTURE_BAR_H + 3 -- what the Posture bar adds to the plate
local CHIP_W = 30
local CHIP_H = 12
local MIN_PLATE_SCALE = 0.9
local MAX_PLATE_SCALE = 1.3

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

-- Plate scale from the camera viewport, like the HUD's mouse/gamepad scale.
local function plateScale(): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 1
	end
	local viewport = camera.ViewportSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return 1
	end
	local scale = math.min(viewport.X / Theme.DesktopSize.X, viewport.Y / Theme.DesktopSize.Y)
	return math.clamp(scale, MIN_PLATE_SCALE, MAX_PLATE_SCALE)
end

-- Where distances are measured from: the character, else the camera.
local function viewerPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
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
	self._plates = {} :: { [Instance]: any }
	self._locked = nil :: Model?
	self._scale = plateScale()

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
		self:_updateVisibility()
	end)

	Targeting.Changed:Connect(function(model)
		local previous = self._locked
		self._locked = model
		for _, target in { previous, model } do
			local plate = target and self._plates[target]
			if plate then
				plate.UpdateLock()
			end
		end
		self:_updateVisibility()
	end)

	-- One plate scale for every plate, following the viewport.
	local cameraConnection: RBXScriptConnection? = nil
	local function rescale()
		local scale = plateScale()
		if math.abs(scale - self._scale) < 0.001 then
			return
		end
		self._scale = scale
		for _, plate in self._plates do
			plate.ApplyScale(scale)
		end
	end
	local function bindCamera()
		if cameraConnection then
			cameraConnection:Disconnect()
			cameraConnection = nil
		end
		local camera = workspace.CurrentCamera
		if camera then
			cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
		end
		rescale()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
	bindCamera()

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

-- Decides which plates are shown (see the header): locked / damaged / status within ACTIVE_RANGE, and only the
-- nearest idle (full-HP) monster within its idle range.
function Nameplates:_updateVisibility()
	local origin = viewerPosition()
	local nearestIdle = nil
	local nearestIdleDistance = math.huge
	for model, plate in self._plates do
		local show = false
		if plate.Alive and origin then
			local distance = (plate.Adornee.Position - origin).Magnitude
			if model == self._locked or plate.Damaged or plate.HasStatus then
				show = distance <= ACTIVE_RANGE
			elseif distance <= plate.IdleRange and distance < nearestIdleDistance then
				nearestIdle = plate
				nearestIdleDistance = distance
			end
		end
		plate.Show = show
	end
	if nearestIdle then
		nearestIdle.Show = true
	end
	for _, plate in self._plates do
		if plate.Gui.Enabled ~= plate.Show then
			plate.Gui.Enabled = plate.Show
		end
	end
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

	local id = model:GetAttribute("MonsterId")
	local monsterDef = if typeof(id) == "string" then Monsters[id] else nil
	local idleRange = if monsterDef and monsterDef.Behavior == "Aggressive" then IDLE_RANGE_AGGRESSIVE else IDLE_RANGE

	local hasPosture = PostureBar.has(model)
	local plateH = if hasPosture then PLATE_H + POSTURE_H else PLATE_H

	local gui = Theme.create("BillboardGui", {
		Name = "Nameplate",
		Size = UDim2.fromOffset(PLATE_W, plateH),
		ExtentsOffsetWorldSpace = Vector3.new(0, 1, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 1.2, 0),
		MaxDistance = MAX_DISTANCE,
		LightInfluence = 0,
		AlwaysOnTop = false,
		ResetOnSpawn = false,
		Enabled = false,
		Adornee = adornee,
	})
	-- Everything inside is laid out at scale 1 (PLATE_W x plateH); ApplyScale resizes the billboard to match.
	local uiScale = Theme.create("UIScale", { Parent = gui })
	local function applyScale(scale: number)
		uiScale.Scale = scale
		gui.Size = UDim2.fromOffset(math.ceil(PLATE_W * scale), math.ceil(plateH * scale))
	end
	applyScale(self._scale)

	local nameLabel = Theme.label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, NAME_H),
		TextSize = 12,
		Font = Theme.Font.Text,
		TextColor3 = Theme.Color.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		RichText = true,
		Parent = gui,
	})
	Theme.textStroke(nameLabel, 0.15, 1)

	local barTop = NAME_H + 2
	local bar = Theme.bar({
		Parent = gui,
		Name = "Health",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, barTop),
		Size = UDim2.fromOffset(BAR_W, BAR_H),
		Color = Theme.Color.Health,
		Trail = true,
		TextSize = 10,
	})
	local barStroke = bar.Frame:FindFirstChildOfClass("UIStroke")
	if bar.Label then
		bar.Label.TextXAlignment = Enum.TextXAlignment.Center
		bar.Label.Visible = false
	end

	local posture = if hasPosture
		then PostureBar.new({
			Parent = gui,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, barTop + BAR_H_NUMBERS + 3),
			Size = UDim2.fromOffset(BAR_W, POSTURE_BAR_H),
		})
		else nil

	-- Status chips row (under the bars; space reserved so the plate does not jump).
	local statusRow = Theme.create("Frame", {
		Name = "Status",
		Position = UDim2.fromOffset(0, barTop + BAR_H_NUMBERS + 2 + (if hasPosture then POSTURE_H else 0)),
		Size = UDim2.new(1, 0, 0, CHIP_H),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = statusRow,
	})
	local chips = {}
	for order, status in STATUSES do
		local chip = Theme.create("Frame", {
			Name = status.Label,
			Size = UDim2.fromOffset(CHIP_W, CHIP_H),
			BackgroundColor3 = Theme.Color.PanelDeep,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			Visible = false,
			LayoutOrder = order,
			Parent = statusRow,
		})
		Theme.stroke(chip, status.Color, 0.2, 1)
		Theme.label({
			Size = UDim2.fromScale(1, 1),
			Text = status.Label,
			Font = Theme.Font.Bold,
			TextSize = 9,
			TextColor3 = status.Color,
			Parent = chip,
		})
		chips[status.Attribute] = chip
	end
	local tint: Color3? = nil

	local plate = {
		Gui = gui,
		Adornee = adornee,
		IdleRange = idleRange,
		Alive = true,
		Damaged = false,
		HasStatus = false,
		Show = false,
		ApplyScale = applyScale,
	}

	local function updateTitle()
		local monsterId = model:GetAttribute("MonsterId")
		local def = if typeof(monsterId) == "string" then Monsters[monsterId] else nil
		local name = if def then def.Name elseif typeof(monsterId) == "string" then monsterId else model.Name
		local level = model:GetAttribute("Level")
		if typeof(level) == "number" then
			-- Level in emerald, name in ivory.
			nameLabel.Text = string.format('<font color="#2ECC8C">Lv %d</font>  %s', level, name)
		else
			nameLabel.Text = name
		end
		nameLabel.TextColor3 = tint or Theme.Color.Text
		if def then
			plate.IdleRange = if def.Behavior == "Aggressive" then IDLE_RANGE_AGGRESSIVE else IDLE_RANGE
		end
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
		local pressured = false
		if posture then
			pressured = posture:Update(model) > 0 or model:GetAttribute("Posture") ~= nil
		end
		plate.HasStatus = first ~= nil or pressured
		if first ~= tint then
			tint = first
			nameLabel.TextColor3 = tint or Theme.Color.Text
		end
	end

	-- Thin bar at full HP; taller with numbers while damaged or locked. Gold edge while locked.
	local function updateBarStyle()
		local locked = self._locked == model
		local numbers = plate.Damaged or locked
		bar.Frame.Size = UDim2.fromOffset(BAR_W, if numbers then BAR_H_NUMBERS else BAR_H)
		if bar.Label then
			bar.Label.Visible = numbers
		end
		if barStroke then
			barStroke.Color = if locked then Theme.Color.Gold else Theme.Color.GoldDim
			barStroke.Transparency = if locked then 0 else 0.35
		end
	end
	plate.UpdateLock = updateBarStyle

	local function updateHealth(instant: boolean)
		local health = model:GetAttribute("Health")
		local maxHealth = model:GetAttribute("MaxHealth")
		if typeof(health) == "number" and typeof(maxHealth) == "number" then
			bar:Set(health, maxHealth, instant)
			plate.Alive = health > 0
			plate.Damaged = health > 0 and health < maxHealth
		else
			bar:Set(nil, nil, true)
			plate.Alive = true
			plate.Damaged = false
		end
		updateBarStyle()
	end

	local connections = {}
	table.insert(connections, model.AttributeChanged:Connect(function(attribute)
		if attribute == "Health" or attribute == "MaxHealth" then
			updateHealth(false)
		elseif attribute == "MonsterId" or attribute == "Level" then
			updateTitle()
		elseif STATUS_ATTRIBUTES[attribute] or attribute == "Posture" or attribute == "ExposedUntil" then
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
	plate.Connections = connections
	plate.UpdateStatus = updateStatus
	-- Parented to the monster's own part, so it disappears with it (stream-out, pooling) and is never seen by the server.
	gui.Parent = adornee
	self._plates[model] = plate
	self:_updateVisibility()
end

return Nameplates
