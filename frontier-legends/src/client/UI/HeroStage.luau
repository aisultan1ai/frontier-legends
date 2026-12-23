-- The hero on a small lit stage (a ViewportFrame): a round plinth, an optional old stone behind it whose veins can
-- fill with light, and the player's own character standing at ease and turning slowly. Used by the Awakening and the
-- look screen.
-- It works with any character model. The clone's joints (Motor6D, Weld, AnimationConstraint) are read once, then
-- removed; every part is anchored and placed from those joints each frame, turned in the character's own axes, so the
-- pose does not depend on how a rig orients its joints. Parts without a joint follow the nearest body part.
-- Nothing here touches the real character. It costs nothing while stopped.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local VfxQuality = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("VfxQuality"))

local player = Players.LocalPlayer

local FOV = 26
local SWAY = math.rad(26) -- "Sway" mode: how far the hero turns to each side
local SWAY_SPEED = 0.42
local TURN_SPEED = math.rad(16) -- "Turn" mode, per second
local DRAG = 0.011 -- radians per pixel
local REST_AFTER_DRAG = 3 -- seconds before the slow turn takes over again
local MOTES = 14
local MOTES_LOW = 6
local STONE = Color3.fromRGB(58, 62, 72)
local AMBIENT = Color3.fromRGB(94, 98, 114)
local VEIN_DARK = Color3.fromRGB(34, 37, 44)

-- The old stone: width at the foot and the top, height, and where its front face stands (studs).
local STONE_FOOT, STONE_TOP, STONE_HEIGHT, STONE_FACE = 6.7, 5.2, 8.1, 2.3
-- Each vein grows up its own lane of the stone, so two of them never cross. { lane from, lane to, where it stops }
local LANES = { { -0.95, -0.52, 0.93 }, { -0.5, -0.05, 0.98 }, { 0, 0.42, 0.86 }, { 0.47, 0.93, 0.96 } }
local VEIN_SEED = 11

local HeroStage = {}
HeroStage.__index = HeroStage

local function blend(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function newPart(props: { [string]: any }): Part
	return Theme.create("Part", props, nil) :: Part
end

-- opts: Parent, Size, Position, Stone (bool), Mode ("Sway" | "Turn"), FloorColor, OnTap (function?)
function HeroStage.new(opts: { [string]: any })
	local self = setmetatable({}, HeroStage)
	self.Mode = opts.Mode or "Sway"
	self.OnTap = opts.OnTap
	self._yaw = 0
	self._offset = 0
	self._draggedAt = -math.huge
	self._clock = 0
	self._stone = opts.Stone == true
	self._light = 0 -- how far the light has climbed the veins, 0..1
	self._lightGoal = 0
	self._lightRate = 1
	self._accent = Theme.Color.Gold
	self._shownAccent = Theme.Color.Gold
	self._focus = 0 -- 0 = whole body, 1 = head and shoulders
	self._focusGoal = 0
	self._nodes = {}
	self._veins = {}
	self._height = 5.4
	self._headY = 4.7

	local frame = Theme.create("Frame", {
		Name = "HeroStage",
		BackgroundTransparency = 1,
		ClipsDescendants = false,
		Size = opts.Size or UDim2.fromOffset(320, 330),
		Position = opts.Position or UDim2.new(),
		Parent = opts.Parent,
	})
	self.Frame = frame

	-- A soft round glow behind everything, with no image: two bell-shaped fades multiplied (one across on the light, one
	-- down on the group) make a round one.
	local bell = {}
	for index = 0, 10 do
		local t = index / 10
		local d = (t - 0.5) * 2
		local value = math.max(0, (math.exp(-3.2 * d * d) - math.exp(-3.2)) / (1 - math.exp(-3.2)))
		table.insert(bell, NumberSequenceKeypoint.new(t, 1 - value))
	end
	self._glow = Theme.create("CanvasGroup", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(1.5, 1.5),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundTransparency = 1,
		GroupTransparency = 0.8,
		ZIndex = 1,
		Parent = frame,
	})
	Theme.create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(bell), Parent = self._glow })
	self._glowLight = Theme.create("Frame", {
		Name = "Light",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = self._glow,
	})
	Theme.create("UIGradient", { Transparency = NumberSequence.new(bell), Parent = self._glowLight })

	local viewport = Theme.create("ViewportFrame", {
		Name = "View",
		-- Wider than the stage, so a raised blade or an elbow never meets an edge.
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(1.6, 1),
		BackgroundTransparency = 1,
		Ambient = AMBIENT,
		LightColor = Color3.fromRGB(255, 244, 226),
		LightDirection = Vector3.new(0.55, -0.7, 1),
		ZIndex = 2,
		Parent = frame,
	})
	self.Viewport = viewport
	self._camera = Theme.create("Camera", { FieldOfView = FOV, Parent = viewport })
	viewport.CurrentCamera = self._camera
	self._world = Theme.create("WorldModel", { Parent = viewport })
	self:_buildSet(opts.Stone == true)

	-- The picture sinks into the page at the bottom instead of ending at an edge.
	local floor = Theme.create("Frame", {
		Name = "Floor",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(1.6, 0.14),
		BackgroundColor3 = opts.FloorColor or Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = frame,
	})
	Theme.create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = floor })

	-- Slow drifting motes of light.
	self._motes = {}
	for index = 1, MOTES do
		local size = 2.5 + (index % 3)
		local mote = Theme.create("Frame", {
			Name = "Mote",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Theme.Color.Gold,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = frame,
		})
		Theme.round(mote)
		self._motes[index] = {
			Frame = mote,
			X = 0.12 + 0.76 * ((index * 0.618) % 1),
			Phase = (index * 0.377) % 1,
			Speed = 0.045 + 0.02 * ((index * 0.29) % 1),
			Sway = 0.012 + 0.012 * ((index * 0.53) % 1),
		}
	end

	self:_bindDrag()
	return self
end

-- Set pieces -------------------------------------------------------------------------------------------------

function HeroStage:_buildSet(stone: boolean)
	local set = Theme.create("Model", { Name = "Set", Parent = self._world })
	local function disc(radius: number, height: number, y: number, color: Color3)
		newPart({
			Name = "Plinth",
			Shape = Enum.PartType.Cylinder,
			Anchored = true,
			Size = Vector3.new(height, radius * 2, radius * 2),
			CFrame = CFrame.new(0, y - height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
			Color = color,
			Material = Enum.Material.Slate,
			Parent = set,
		})
	end
	disc(2.5, 0.3, 0, Color3.fromRGB(74, 78, 90))
	disc(2.95, 0.4, -0.3, Color3.fromRGB(48, 51, 60))
	if stone then
		self:_buildStone(set)
	end
end

local function halfWidth(y: number): number
	return (STONE_FOOT + (STONE_TOP - STONE_FOOT) * (y / STONE_HEIGHT)) / 2
end

-- A weathered standing stone behind the hero (who faces -Z): a tapering slab with a broken, slanting top and a few
-- fallen pieces at its foot.
function HeroStage:_buildStone(set: Model)
	local thick = 1.3
	local function block(size: Vector3, frame: CFrame, shade: number, wedge: boolean?)
		local part: BasePart = if wedge then Instance.new("WedgePart") else Instance.new("Part")
		part.Name = "Stone"
		part.Anchored = true
		part.Size = size
		part.CFrame = frame
		part.Color = blend(STONE, Color3.new(), shade)
		part.Material = Enum.Material.Slate
		part.Parent = set
	end
	-- The taper is built from courses, each a little narrower than the one below.
	local courses = 6
	local bodyHeight = STONE_HEIGHT - 1.1
	for index = 1, courses do
		local y0, y1 = bodyHeight * (index - 1) / courses, bodyHeight * index / courses
		local shift = 0.05 * math.sin(index * 2.3)
		block(
			Vector3.new(halfWidth((y0 + y1) / 2) * 2, y1 - y0 + 0.02, thick),
			CFrame.new(shift, (y0 + y1) / 2 - 0.35, STONE_FACE + thick / 2),
			0.05 * (index % 2)
		)
	end
	-- The broken top: one long slant and one short one.
	local top = halfWidth(bodyHeight) * 2
	local long, short = top * 0.84, top * 0.16
	local y = bodyHeight - 0.35
	block(
		Vector3.new(thick, 1.25, long),
		CFrame.new(-top / 2 + long / 2, y + 0.62, STONE_FACE + thick / 2) * CFrame.Angles(0, math.rad(90), 0),
		0,
		true
	)
	block(
		Vector3.new(thick, 1.25, short),
		CFrame.new(top / 2 - short / 2, y + 0.62, STONE_FACE + thick / 2) * CFrame.Angles(0, math.rad(-90), 0),
		0.06,
		true
	)
	block(Vector3.new(1.3, 0.8, 0.9), CFrame.new(-3.5, -0.35, 1.9) * CFrame.Angles(0.2, 0.7, 0.25), 0.12)
	block(Vector3.new(0.8, 0.55, 0.7), CFrame.new(3.5, -0.45, 1.6) * CFrame.Angles(-0.2, 0.3, -0.2), 0.05)
	self:_growVeins(set)
end

-- Bloodlines in the stone: thin at the top, thick at the foot, wandering, with small side branches.
function HeroStage:_growVeins(set: Model)
	local random = Random.new(VEIN_SEED)
	local reach = STONE_HEIGHT - 1.3
	local function stroke(x0: number, y0: number, x1: number, y1: number, width: number)
		local from, to = Vector2.new(x0, y0), Vector2.new(x1, y1)
		local middle = (from + to) / 2
		local part = newPart({
			Name = "Vein",
			Anchored = true,
			Size = Vector3.new(width, (to - from).Magnitude + width * 0.7, 0.05),
			CFrame = CFrame.new(middle.X, middle.Y - 0.35, STONE_FACE - 0.01)
				* CFrame.Angles(0, 0, -math.atan2(x1 - x0, y1 - y0)),
			Color = VEIN_DARK,
			Material = Enum.Material.SmoothPlastic,
			Parent = set,
		})
		table.insert(self._veins, { Part = part, At = math.clamp(middle.Y / reach, 0, 1), Lit = -1 })
	end
	for _, lane in LANES do
		local across, y = random:NextNumber(0.35, 0.65), 0.1
		local x = (lane[1] + (lane[2] - lane[1]) * across) * halfWidth(0)
		local side = if random:NextNumber() < 0.5 then -1 else 1
		local step = 0
		while y < reach * lane[3] do
			step += 1
			local grown = y / reach
			local width = 0.15 - 0.1 * grown
			local nextY = y + random:NextNumber(0.34, 0.6)
			across = math.clamp(across + random:NextNumber(-0.34, 0.34), 0.12, 0.88)
			local nextX = (lane[1] + (lane[2] - lane[1]) * across) * halfWidth(nextY)
			stroke(x, y, nextX, nextY, width)
			x, y = nextX, nextY
			if step % 3 == 0 and grown < 0.85 then
				-- A side branch towards the free edge of the lane, one to two short strokes.
				side = -side
				local edge = (if side < 0 then lane[1] else lane[2]) * halfWidth(y)
				local bx, by = x, y
				for piece = 1, 2 do
					local tx = bx + (edge - bx) * random:NextNumber(0.4, 0.6)
					local ty = by + random:NextNumber(0.25, 0.4)
					stroke(bx, by, tx, ty, width * (0.6 - 0.15 * piece))
					bx, by = tx, ty
				end
			end
		end
	end
end

-- The hero ---------------------------------------------------------------------------------------------------

local DROP = {
	"LuaSourceContainer",
	"Sound",
	"ParticleEmitter",
	"Trail",
	"Beam",
	"BillboardGui",
	"SurfaceGui",
	"Highlight",
	"ForceField",
	"Light",
	"ProximityPrompt",
	"Tool",
	"BodyMover",
	"ControllerBase",
}

local function dropped(inst: Instance): boolean
	for _, class in DROP do
		if inst:IsA(class) then
			return true
		end
	end
	return false
end

-- { Part0, Part1, C0, C1 } of a joint, or nil. C0 and C1 are the joint frames in each part's space.
local function readJoint(joint: Instance): (BasePart?, BasePart?, CFrame?, CFrame?)
	if joint:IsA("Motor6D") or joint:IsA("Weld") then
		return joint.Part0, joint.Part1, joint.C0, joint.C1
	elseif joint:IsA("AnimationConstraint") then
		local a0, a1 = joint.Attachment0, joint.Attachment1
		local p0 = if a0 then a0.Parent else nil
		local p1 = if a1 then a1.Parent else nil
		if a0 and a1 and p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
			return p0, p1, a0.CFrame, a1.CFrame
		end
	elseif joint:IsA("WeldConstraint") then
		local p0, p1 = joint.Part0, joint.Part1
		if p0 and p1 then
			return p0, p1, p0.CFrame:ToObjectSpace(p1.CFrame), CFrame.identity
		end
	end
	return nil, nil, nil, nil
end

-- Takes a fresh copy of the player's character. options.KeepGear = false leaves weapons and armour out.
-- Returns the copy (nil while there is no character).
function HeroStage:SetHero(options: { KeepGear: boolean? }?): Model?
	if self.Hero then
		self.Hero:Destroy()
		self.Hero = nil
	end
	self._nodes = {}
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not character or not root or not root:IsA("BasePart") then
		return nil
	end
	local archivable = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = archivable
	if not copy then
		return nil
	end
	copy.Name = "Hero"
	if options and options.KeepGear == false then
		for _, child in copy:GetChildren() do
			if
				child:GetAttribute("ArmorPiece") ~= nil
				or child:GetAttribute("WeaponKind") ~= nil
				or child:GetAttribute("PlaceholderWeapon") ~= nil
			then
				child:Destroy()
			end
		end
	end
	for _, inst in copy:GetDescendants() do
		if inst.Parent and dropped(inst) then
			inst:Destroy()
		end
	end
	local mount = copy:FindFirstChild("Mount")
	if mount then
		mount:Destroy()
	end
	self:_readRig(copy)
	for _, inst in copy:GetDescendants() do
		if inst:IsA("JointInstance") or inst:IsA("Constraint") or inst:IsA("WeldConstraint") then
			inst:Destroy()
		elseif inst:IsA("BasePart") then
			inst.Anchored = true
			inst.CanCollide = false
			inst.LocalTransparencyModifier = 0 -- the first-person camera hides the real head
		elseif inst:IsA("Humanoid") then
			inst.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			inst.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			inst.EvaluateStateMachine = false
		end
	end
	self.Hero = copy
	self:_place(0)
	self:_measure()
	copy.Parent = self._world
	self:_aimCamera()
	return copy
end

-- Orders the parts from the root outwards: every node knows its parent part and the joint between them.
function HeroStage:_readRig(copy: Model)
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart
	local links: { [BasePart]: { any } } = {}
	for _, inst in copy:GetDescendants() do
		local p0, p1, c0, c1 = readJoint(inst)
		if p0 and p1 and p0 ~= p1 then
			links[p0] = links[p0] or {}
			links[p1] = links[p1] or {}
			table.insert(links[p0], { Part = p1, C0 = c0, C1 = c1 })
			table.insert(links[p1], { Part = p0, C0 = c1, C1 = c0 })
		end
	end
	local seen: { [BasePart]: boolean } = { [root] = true }
	local queue = { root }
	local nodes = {}
	local index = 1
	while queue[index] do
		local from = queue[index]
		index += 1
		for _, link in links[from] or {} do
			local part: BasePart = link.Part
			if not seen[part] and part:IsDescendantOf(copy) then
				seen[part] = true
				table.insert(queue, part)
				table.insert(nodes, { Part = part, From = from, C0 = link.C0, Rest = link.C0 * link.C1:Inverse() })
			end
		end
	end
	-- Loose parts keep their place next to the closest body part.
	local bodies = table.clone(queue)
	for _, inst in copy:GetDescendants() do
		if inst:IsA("BasePart") and not seen[inst] then
			local best, bestDistance = root, math.huge
			for _, body in bodies do
				local distance = (body.Position - inst.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = body, distance
				end
			end
			local rest = best.CFrame:ToObjectSpace(inst.CFrame)
			table.insert(nodes, { Part = inst, From = best, C0 = rest, Rest = rest })
		end
	end
	self._root = root
	self._nodes = nodes
	self._lift = 0
end

-- Adds a part that follows a body part (look previews). offset is in the body part's space.
function HeroStage:Attach(part: BasePart, body: BasePart, offset: CFrame)
	part.Anchored = true
	table.insert(self._nodes, { Part = part, From = body, C0 = offset, Rest = offset })
end

function HeroStage:Detach(container: Instance)
	for index = #self._nodes, 1, -1 do
		if self._nodes[index].Part:IsDescendantOf(container) then
			table.remove(self._nodes, index)
		end
	end
end

-- Small turns in the character's own axes, by body part: at ease, breathing, looking around a little.
local function easePose(t: number): { [string]: CFrame }
	local breath = math.sin(t * 1.45)
	local drift = math.sin(t * 0.37)
	return {
		UpperTorso = CFrame.Angles(0.012 * breath, 0.02 * drift, 0),
		Head = CFrame.Angles(-0.01 * breath, 0.09 * math.sin(t * 0.37 - 0.5), 0),
		LeftUpperArm = CFrame.Angles(0.05, 0, -0.11 - 0.012 * breath),
		RightUpperArm = CFrame.Angles(0.02, 0, 0.11 + 0.012 * breath),
		LeftLowerArm = CFrame.Angles(0.2, 0, 0.03),
		RightLowerArm = CFrame.Angles(0.24, 0, -0.03),
		LeftUpperLeg = CFrame.Angles(0.04, 0, -0.035),
		RightUpperLeg = CFrame.Angles(-0.03, 0, 0.035),
		LeftLowerLeg = CFrame.Angles(-0.05, 0, 0.02),
		RightLowerLeg = CFrame.Angles(-0.02, 0, -0.02),
	}
end

function HeroStage:_place(yaw: number)
	local root = self._root
	if not root then
		return
	end
	local rootFrame = CFrame.new(0, self._lift, 0) * CFrame.Angles(0, yaw, 0)
	local axes = rootFrame.Rotation
	local back = axes:Inverse()
	local pose = easePose(self._clock)
	local frames: { [BasePart]: CFrame } = { [root] = rootFrame }
	root.CFrame = rootFrame
	for _, node in self._nodes do
		local from = frames[node.From]
		if from then
			local frame = from * node.Rest
			local turn = pose[node.Part.Name]
			if turn then
				local pivot = (from * node.C0).Position
				frame = CFrame.new(pivot) * axes * turn * back * CFrame.new(-pivot) * frame
			end
			frames[node.Part] = frame
			node.Part.CFrame = frame
		end
	end
end

-- Stands the hero on the plinth and learns how tall it is, whatever body it has.
function HeroStage:_measure()
	local low, high, headY = math.huge, -math.huge, nil
	for _, node in self._nodes do
		local part = node.Part
		if part.Transparency < 1 and part.Parent == self.Hero then
			local cf, size = part.CFrame, part.Size
			local half = (
				math.abs(cf.XVector.Y) * size.X
				+ math.abs(cf.YVector.Y) * size.Y
				+ math.abs(cf.ZVector.Y) * size.Z
			) / 2
			low = math.min(low, cf.Position.Y - half)
			high = math.max(high, cf.Position.Y + half)
			if part.Name == "Head" then
				headY = cf.Position.Y
			end
		end
	end
	if low < high then
		self._lift = self._lift - low
		self._height = high - low
		self._headY = if headY then headY - low else self._height * 0.88
	end
end

-- Camera and input ---------------------------------------------------------------------------------------------

function HeroStage:_aimCamera()
	local focus = self._focus
	local ease = focus * focus * (3 - 2 * focus)
	-- Studs shown from top to bottom; the wide view leaves room for the stone's top or the plinth's foot.
	local wide, middle = self._height * 1.5, self._height * 0.52
	if self._stone then
		wide, middle = math.max(self._height * 1.62, STONE_HEIGHT + 1.7), STONE_HEIGHT * 0.45
	end
	local span = wide * (1 - ease) + self._height * 0.62 * ease
	local centre = middle * (1 - ease) + (self._headY - self._height * 0.05) * ease
	local distance = span / 2 / math.tan(math.rad(FOV / 2))
	self._camera.CFrame = CFrame.lookAt(Vector3.new(0, centre + distance * 0.055, -distance), Vector3.new(0, centre, 0))
end

-- "Body" or "Head": the camera glides there.
function HeroStage:Focus(where: string)
	self._focusGoal = if where == "Head" then 1 else 0
end

function HeroStage:_bindDrag()
	local pad = Theme.create("TextButton", {
		Name = "Drag",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		ZIndex = 4,
		Parent = self.Frame,
	})
	local active: InputObject? = nil
	local lastX, moved = 0, 0
	pad.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if not active and (t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1) then
			active = input
			lastX, moved = input.Position.X, 0
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not active then
			return
		end
		if input == active or input.UserInputType == Enum.UserInputType.MouseMovement then
			local dx = input.Position.X - lastX
			lastX = input.Position.X
			moved += math.abs(dx)
			if moved > 4 then
				self._offset += dx * DRAG
				self._draggedAt = os.clock()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input ~= active then
			return
		end
		active = nil
		if moved <= 4 and self.OnTap then
			self.OnTap()
		end
	end)
end

-- Light ----------------------------------------------------------------------------------------------------------

-- The colour everything drifts towards (glow, motes, veins).
function HeroStage:SetAccent(color: Color3)
	self._accent = color
end

-- Lets the light climb (goal 1) or sink (goal 0) over `seconds`.
function HeroStage:SetLight(goal: number, seconds: number)
	self._lightGoal = goal
	self._lightRate = 1 / math.max(seconds, 0.01)
end

function HeroStage:_updateLight(dt: number)
	local step = self._lightRate * dt
	self._light += math.clamp(self._lightGoal - self._light, -step, step)
	self._shownAccent = blend(self._shownAccent, self._accent, 1 - math.exp(-4 * dt))
	local accent, light = self._shownAccent, self._light
	local pulse = 0.5 + 0.5 * math.sin(self._clock * 1.1)
	for _, vein in self._veins do
		-- A soft edge as the light passes; at rest the lowest veins breathe faintly.
		local lit = math.clamp((light * 1.15 - vein.At) / 0.15, 0, 1)
		local idle = math.clamp(1 - vein.At * 2.2, 0, 1) * (0.12 + 0.16 * pulse)
		local value = math.max(lit * (0.86 + 0.14 * pulse), idle)
		local color = blend(VEIN_DARK, blend(accent, Color3.new(1, 1, 1), 0.18 * lit), value)
		if color ~= vein.Lit then
			vein.Lit = color
			vein.Part.Color = color
		end
	end
	self._glowLight.BackgroundColor3 = accent
	self._glow.GroupTransparency = 1 - (0.1 + 0.26 * light + 0.03 * pulse)
	self.Viewport.Ambient = blend(AMBIENT, accent, 0.08 + 0.16 * light)
end

function HeroStage:_updateMotes()
	local shown = if VfxQuality.tier() == "Low" then MOTES_LOW else MOTES
	for index, mote in self._motes do
		local frame = mote.Frame
		if index > shown then
			frame.Visible = false
			continue
		end
		local life = (self._clock * mote.Speed + mote.Phase) % 1
		local x = mote.X + mote.Sway * math.sin(self._clock * 0.6 + index)
		frame.Position = UDim2.fromScale(x, 0.95 - 0.85 * life)
		frame.BackgroundColor3 = self._shownAccent
		frame.BackgroundTransparency = 1 - math.sin(life * math.pi) * (0.35 + 0.4 * self._light)
	end
end

-- Running ----------------------------------------------------------------------------------------------------------

function HeroStage:_step(dt: number)
	self._clock += dt
	if os.clock() - self._draggedAt > REST_AFTER_DRAG then
		if self.Mode == "Turn" then
			self._offset += TURN_SPEED * dt
		else
			-- Come back to the front the short way round, then sway.
			self._offset = (self._offset + math.pi) % (2 * math.pi) - math.pi
			self._offset *= math.exp(-1.6 * dt)
		end
	end
	local stick = 0
	for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if state.KeyCode == Enum.KeyCode.Thumbstick2 and math.abs(state.Position.X) > 0.2 then
			stick = state.Position.X
		end
	end
	if stick ~= 0 then
		self._offset += stick * 2.4 * dt
		self._draggedAt = os.clock()
	end
	local sway = if self.Mode == "Sway" then SWAY * math.sin(self._clock * SWAY_SPEED) else 0
	self:_place(self._offset + sway)
	if self._focus ~= self._focusGoal then
		self._focus += math.clamp(self._focusGoal - self._focus, -dt * 2.2, dt * 2.2)
		self:_aimCamera()
	end
	self:_updateLight(dt)
	self:_updateMotes()
end

function HeroStage:Start()
	if self._connection then
		return
	end
	self._clock = 0
	self._offset = 0
	self._draggedAt = -math.huge
	self:_aimCamera()
	self._connection = RunService.RenderStepped:Connect(function(dt)
		self:_step(math.min(dt, 0.1))
	end)
end

function HeroStage:Stop()
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	if self.Hero then
		self.Hero:Destroy()
		self.Hero = nil
		self._nodes = {}
		self._root = nil
	end
end

return HeroStage
