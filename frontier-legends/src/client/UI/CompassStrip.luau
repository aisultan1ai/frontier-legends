-- Compass strip (C; owner-approved over a radar). A thin bearing ribbon top-center, under the zone pill:
--   * the 8 points (N NE E SE S SW W NW; north is -Z, east +X) scroll with the camera's heading;
--   * a diamond in the zone colour for every gate in this Place (ZonePortal / DungeonEntrance tags), the same colours as
--     the light pillars;
--   * a gold dot per party member (their character when it is streamed in, else PartyService's PartyPositions feed,
--     session I) and a small white dot per other player within NEARBY_RANGE studs.
-- 180 degrees fit the strip (90 each side); the edges fade (CanvasGroup gradient). Updated at 20 Hz.
-- Hidden in the dungeon Place and while something else holds the top-center (world boss strip: SetTopReserved).
-- PC: 360 wide at y 36 (under the pill, above the toasts at y 50). Touch: 170 wide at the very top.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Places = require(Shared:WaitForChild("Data"):WaitForChild("Places"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local GATE_TAGS = { "ZonePortal", "DungeonEntrance" }
local NEARBY_RANGE = 250
local FEED_STALE = 3 -- seconds without PartyPositions before feed positions are dropped
local UPDATE = 1 / 20
local POINTS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }

local CompassStrip = {}
CompassStrip.__index = CompassStrip

local player = Players.LocalPlayer

-- Bearing in degrees of a flat direction: 0 = north (-Z), 90 = east (+X).
local function bearing(dx: number, dz: number): number
	return math.deg(math.atan2(dx, -dz))
end

local function wrap(degrees: number): number
	return (degrees + 180) % 360 - 180
end

-- opts: Touch (bool), Party (PartyController?)
function CompassStrip.new(gui: ScreenGui, opts: { [string]: any }?)
	local self = setmetatable({}, CompassStrip)
	self.Touch = opts ~= nil and opts.Touch == true
	self.Party = opts and opts.Party
	self._reserved = false
	self._feed = {} -- [userId] = Vector3
	self._feedAt = 0
	self.Width = if self.Touch then 170 else 360
	local height = if self.Touch then 16 else 18
	local key = ZoneInfo.currentKey()
	local entry = ZoneInfo.get(key)
	self._dungeon = (entry and entry.Mode == "Dungeon") or Places.Current() == "Dungeon"

	local root = Theme.create("CanvasGroup", {
		Name = "Compass",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if self.Touch then Theme.Layout.Margin else 36),
		Size = UDim2.fromOffset(self.Width, height),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = gui,
	})
	Theme.round(root)
	Theme.create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, 0),
			NumberSequenceKeypoint.new(0.88, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = root,
	})
	self.Root = root
	self.Height = height

	-- The heading notch: a small gold diamond at the centre, on the top edge.
	Theme.create("Frame", {
		Name = "Notch",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(7, 7),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = root,
	})

	self.Points = {}
	for i, name in POINTS do
		local cardinal = #name == 1
		local label = Theme.label({
			Name = "Point" .. name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(24, height),
			Font = if cardinal then Theme.Font.Bold else Theme.Font.Text,
			TextSize = if cardinal then 13 else 10,
			TextColor3 = if name == "N" then Theme.Color.Gold else (if cardinal then Theme.Color.Text else Theme.Color.TextDim),
			Text = name,
			ZIndex = 3,
			Parent = root,
		})
		table.insert(self.Points, { Label = label, Bearing = (i - 1) * 45 })
	end

	self._gates = {} -- [Instance] = Frame
	self._dots = {} -- pool of Frames
	for _, tag in GATE_TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			self:_addGate(inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			self:_addGate(inst)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			local marker = self._gates[inst]
			if marker then
				marker:Destroy()
				self._gates[inst] = nil
			end
		end)
	end

	-- PartyService's 1 s feed (session I); quietly absent until that remote exists.
	pcall(function()
		Net.listen("PartyPositions", function(list)
			if typeof(list) ~= "table" then
				return
			end
			local feed = {}
			for _, item in list do
				if typeof(item) == "table" and typeof(item.UserId) == "number" and typeof(item.Position) == "Vector3" then
					feed[item.UserId] = item.Position
				end
			end
			self._feed = feed
			self._feedAt = os.clock()
		end)
	end)

	self:_sync()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= UPDATE then
			acc = 0
			if root.Visible then
				self:_update()
			end
		end
	end)
	return self
end

function CompassStrip:_addGate(inst: Instance)
	if self._gates[inst] then
		return
	end
	local place = inst:GetAttribute("Place")
	if typeof(place) ~= "string" then
		local dungeonId = inst:GetAttribute("DungeonId")
		place = if typeof(dungeonId) == "string" then Places.ForDungeon(dungeonId) else nil
	end
	local marker = Theme.create("Frame", {
		Name = "Gate",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(9, 9),
		Rotation = 45,
		BackgroundColor3 = ZoneInfo.color(place),
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 4,
		Parent = self.Root,
	})
	Theme.stroke(marker, Theme.Color.Panel, 0.3, 1)
	self._gates[inst] = marker
end

function CompassStrip:_dot(index: number): Frame
	local dot = self._dots[index]
	if not dot then
		dot = Theme.create("Frame", {
			Name = "Dot",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BorderSizePixel = 0,
			ZIndex = 5,
			Parent = self.Root,
		})
		Theme.round(dot)
		self._dots[index] = dot
	end
	return dot
end

-- x offset on the strip for a bearing, or nil when it is outside the visible 180 degrees.
function CompassStrip:_x(target: number, heading: number): number?
	local delta = wrap(target - heading)
	if math.abs(delta) > 90 then
		return nil
	end
	return self.Width / 2 + delta * (self.Width / 180)
end

local function positionOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

function CompassStrip:_update()
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not camera or not (root and root:IsA("BasePart")) then
		return
	end
	local look = camera.CFrame.LookVector
	local heading = bearing(look.X, look.Z)
	local here = root.Position
	local mid = self.Height / 2

	for _, point in self.Points do
		local x = self:_x(point.Bearing, heading)
		point.Label.Visible = x ~= nil
		if x then
			point.Label.Position = UDim2.fromOffset(x, mid)
		end
	end

	for inst, marker in self._gates do
		local position = inst.Parent and positionOf(inst)
		local x = position and self:_x(bearing(position.X - here.X, position.Z - here.Z), heading)
		marker.Visible = x ~= nil
		if x then
			marker.Position = UDim2.fromOffset(x, mid)
		end
	end

	-- Players: party first (gold, any distance), then others nearby (white).
	local used = 0
	local party = self.Party
	local feedFresh = os.clock() - self._feedAt <= FEED_STALE
	local shownParty = {}
	local function place(position: Vector3, isParty: boolean)
		local x = self:_x(bearing(position.X - here.X, position.Z - here.Z), heading)
		if not x then
			return
		end
		used += 1
		local dot = self:_dot(used)
		local size = if isParty then 7 else 5
		dot.Size = UDim2.fromOffset(size, size)
		dot.BackgroundColor3 = if isParty then Theme.Color.Gold else Theme.Color.Text
		dot.BackgroundTransparency = if isParty then 0 else 0.25
		dot.Position = UDim2.fromOffset(x, if isParty then mid + 5 else mid + 6)
		dot.Visible = true
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local isParty = party ~= nil and party.HasMember ~= nil and party:HasMember(other.UserId) == true
			local otherRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if otherRoot and otherRoot:IsA("BasePart") then
				local distance = (otherRoot.Position - here).Magnitude
				if isParty or distance <= NEARBY_RANGE then
					place(otherRoot.Position, isParty)
					if isParty then
						shownParty[other.UserId] = true
					end
				end
			end
		end
	end
	if feedFresh then
		for userId, position in self._feed do
			if not shownParty[userId] and userId ~= player.UserId then
				place(position, true)
			end
		end
	end
	for i = used + 1, #self._dots do
		self._dots[i].Visible = false
	end
end

function CompassStrip:_sync()
	self.Root.Visible = not self._dungeon and not self._reserved
end

-- The world boss strip (or anything else) holds the top-center: hide meanwhile.
function CompassStrip:SetTopReserved(reserved: boolean)
	self._reserved = reserved
	self:_sync()
end

return CompassStrip
