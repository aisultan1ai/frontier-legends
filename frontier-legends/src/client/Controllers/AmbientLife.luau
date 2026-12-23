-- Ambient life (PLAN-1.0 Stage 1, Meadow slice; works in any Place): wind sway, butterflies, birds, falling leaves and
-- nature sounds. Client-only and driven by tags, so a zone gets it by tagging its map and nothing here names a zone.
--
-- Tag `Sway` on an anchored BasePart or Model (grass clump, tree crown): it leans about its pivot, so the pivot belongs
-- at the base of the clump or where the crown meets the trunk. Parts with collision inside it stay still, because the
-- server's copy never moves. Optional attributes:
--   SwayAngle (degrees, default 2.5), SwayPeriod (seconds, default 4), SwayRange (studs from the camera, default 90).
--
-- Tag `Ambient` on an invisible anchored BasePart whose box is the area, with the string attribute Effect:
--   Butterflies   wander inside the box. Count (5), Color (else a mix).
--   BirdFlock     circles the box's centre along its sides, so the box must be wider than what it goes round. Count (6).
--   BirdsTakeoff  birds on the ground under the box fly off when our character comes within Trigger (18) studs and come
--                 back once it has gone. Count (2).
--   Leaves        drift down from the box for Fall (30) studs. Count (14), Color.
--   Sound         attribute Sound = a key of SoundLibrary.Ambient (Waterfall, Stream, Birds, Wind). It is heard from the
--                 point of the box nearest the camera. Boxes sharing a key share one voice, which takes the nearest
--                 box, so a long stream is several boxes and still one sound. Near, Far (studs), Volume override the
--                 library's values.
--
-- Budget: only near the camera (RANGE), checked twice a second. Sway moves at most SWAY_CAP plants, the nearest ones, at
-- VfxQuality.rate(); it is off on Low. Creatures and leaves share one part pool (PART_CAP); Count shrinks on Med and Low.
-- Flying life and the Birds sound rest at night. Wind direction follows workspace.GlobalWind.
-- Shapes: soft ovals and chevron birds (no crosses, X shapes or crescents).
-- Started by EffectsController:Start, after SoundController (it uses the FrontierSfx group).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local SoundController = require(script.Parent:WaitForChild("SoundController"))
local SoundLibrary = require(script.Parent:WaitForChild("SoundLibrary"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

local SWAY_TAG = "Sway"
local AMBIENT_TAG = "Ambient"
local CHECK_INTERVAL = 0.5
local SWAY_CAP = { High = 120, Med = 50, Low = 0 }
local PART_CAP = { High = 120, Med = 80, Low = 40 }
-- Studs from the camera to the box, { High, Med, Low }.
local RANGE = {
	Butterflies = { 110, 90, 60 },
	BirdFlock = { 450, 400, 300 },
	BirdsTakeoff = { 130, 110, 80 },
	Leaves = { 150, 120, 80 },
}
local DAY_ONLY = { Butterflies = true, BirdFlock = true, BirdsTakeoff = true }

local BUTTERFLY_COLORS = {
	Color3.fromRGB(250, 248, 240),
	Color3.fromRGB(150, 200, 245),
	Color3.fromRGB(245, 175, 205),
	Color3.fromRGB(250, 215, 110),
}
local LEAF_COLORS = {
	Color3.fromRGB(132, 176, 74),
	Color3.fromRGB(168, 190, 84),
	Color3.fromRGB(206, 184, 88),
}
local BIRD_COLOR = Color3.fromRGB(70, 66, 74)
local FLOCK_SPEED = 20 -- studs per second
local FLIGHT_TIME = 3.6 -- a startled bird's flight, seconds
local LEAF_SPEED = 3.4

local AmbientLife = {}

local player = Players.LocalPlayer
local rng = Random.new()
local started = false
local folder: Folder? = nil
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function range(a: number, b: number): number
	return rng:NextNumber(a, b)
end

local function numberOf(inst: Instance, name: string, default: number): number
	local value = inst:GetAttribute(name)
	return if typeof(value) == "number" and value == value then value else default
end

local function positiveOf(inst: Instance, name: string, default: number): number
	local value = numberOf(inst, name, default)
	return if value > 0 then value else default
end

local function isDay(): boolean
	local clock = Lighting.ClockTime
	return clock >= 5.5 and clock < 19
end

local function move(part: BasePart, frame: CFrame)
	table.insert(moveParts, part)
	table.insert(moveFrames, frame)
end

-- The point of the part's box nearest to `position` (the position itself when inside).
local function nearestPoint(part: BasePart, position: Vector3): Vector3
	local point = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return part.CFrame:PointToWorldSpace(
		Vector3.new(
			math.clamp(point.X, -half.X, half.X),
			math.clamp(point.Y, -half.Y, half.Y),
			math.clamp(point.Z, -half.Z, half.Z)
		)
	)
end

-- Horizontal wind direction and a strength around 1.
local function wind(): (Vector3, number)
	local value = workspace.GlobalWind
	local flat = Vector3.new(value.X, 0, value.Z)
	if flat.Magnitude < 0.1 then
		return Vector3.new(0.894, 0, 0.447), 1
	end
	return flat.Unit, math.clamp(flat.Magnitude / 6.7, 0.5, 1.6)
end

-- Sway ------------------------------------------------------------------------------------------------------

type Plant = {
	Inst: Instance,
	Position: Vector3,
	Active: boolean,
	Parts: { BasePart },
	Rest: { CFrame }, -- where the server has each part
	Pivot: Vector3,
	Angle: number,
	Period: number,
	Range: number,
	Goal: number, -- 0..1, how strongly it should move at this distance
	Weight: number, -- eases toward Goal, so nothing starts or stops with a jump
	Distance: number,
}

local plants: { [Instance]: Plant } = {}
local swaying: { Plant } = {}
local swayClock = 0

local function pivotOf(inst: Instance): CFrame?
	return if inst:IsA("PVInstance") then inst:GetPivot() else nil
end

local function wake(plant: Plant)
	local inst = plant.Inst
	table.clear(plant.Parts)
	table.clear(plant.Rest)
	local function take(part: Instance)
		if part:IsA("BasePart") and part.Anchored and not part.CanCollide then
			table.insert(plant.Parts, part)
			table.insert(plant.Rest, part.CFrame)
		end
	end
	take(inst)
	for _, descendant in inst:GetDescendants() do
		take(descendant)
	end
	if #plant.Parts == 0 then
		return
	end
	plant.Angle = math.rad(math.clamp(numberOf(inst, "SwayAngle", 2.5), 0, 20))
	plant.Period = positiveOf(inst, "SwayPeriod", 4)
	plant.Weight = 0
	plant.Active = true
	table.insert(swaying, plant)
end

-- Puts a plant back where the server has it. `index` is its place in `swaying`.
local function rest(index: number)
	local plant = swaying[index]
	swaying[index] = swaying[#swaying]
	swaying[#swaying] = nil
	plant.Active = false
	for i, part in plant.Parts do
		if part.Parent then
			part.CFrame = plant.Rest[i]
		end
	end
	table.clear(plant.Parts)
	table.clear(plant.Rest)
end

local function addPlant(inst: Instance)
	local pivot = pivotOf(inst)
	if not pivot or plants[inst] or not inst:IsDescendantOf(workspace) then
		return
	end
	plants[inst] = {
		Inst = inst,
		Position = pivot.Position,
		Active = false,
		Parts = {},
		Rest = {},
		Pivot = pivot.Position,
		Angle = 0,
		Period = 4,
		Range = positiveOf(inst, "SwayRange", 90),
		Goal = 0,
		Weight = 0,
		Distance = 0,
	}
end

local function removePlant(inst: Instance)
	local plant = plants[inst]
	if not plant then
		return
	end
	plants[inst] = nil
	local index = table.find(swaying, plant)
	if index then
		rest(index)
	end
end

local function choosePlants(eye: Vector3)
	local cap = SWAY_CAP[VfxQuality.tier()] or 0
	local near = {}
	for _, plant in plants do
		plant.Goal = 0
		if cap > 0 then
			local distance = (plant.Position - eye).Magnitude
			if distance < plant.Range then
				plant.Distance = distance
				table.insert(near, plant)
			end
		end
	end
	if #near > cap then
		table.sort(near, function(a, b)
			return a.Distance < b.Distance
		end)
	end
	for i = 1, math.min(#near, cap) do
		local plant = near[i]
		-- Full movement up to three quarters of the range, then less and less.
		plant.Goal = math.clamp((1 - plant.Distance / plant.Range) * 4, 0, 1)
		if not plant.Active then
			wake(plant)
		end
	end
end

local function stepSway(t: number, dt: number)
	local direction, strength = wind()
	local axis = Vector3.new(direction.Z, 0, -direction.X) -- up x direction: turning about it leans the top downwind
	local ease = math.min(1, dt * 2)
	for i = #swaying, 1, -1 do
		local plant = swaying[i]
		plant.Weight += (plant.Goal - plant.Weight) * ease
		if plant.Goal == 0 and plant.Weight < 0.02 then
			rest(i)
			continue
		end
		-- The phase follows the ground downwind, so a gust visibly runs across a field.
		local phase = t * 2 * math.pi / plant.Period - direction:Dot(plant.Pivot) * 0.12
		local wave = 0.35 + 0.65 * math.sin(phase) + 0.25 * math.sin(phase * 2.3 + plant.Pivot.X)
		local turn = CFrame.fromAxisAngle(axis, plant.Angle * strength * wave * plant.Weight)
		local around = CFrame.new(plant.Pivot) * turn * CFrame.new(-plant.Pivot)
		for index, part in plant.Parts do
			move(part, around * plant.Rest[index])
		end
	end
end

-- Pooled parts --------------------------------------------------------------------------------------------

local free: { BasePart } = {}
local inUse = 0

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "AmbientLifeLocal"
	created.Parent = workspace
	folder = created
	return created
end

-- An oval of this size, hidden until it is first shown; nil when the budget is spent.
local function take(size: Vector3, color: Color3): BasePart?
	if inUse >= (PART_CAP[VfxQuality.tier()] or PART_CAP.Low) then
		return nil
	end
	local part = table.remove(free)
	if not part or not part.Parent then
		local created = Instance.new("Part")
		created.Name = "Life"
		created.Anchored = true
		created.CanCollide = false
		created.CanQuery = false
		created.CanTouch = false
		created.CastShadow = false
		created.Material = Enum.Material.SmoothPlastic
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = created
		created.Transparency = 1
		created.Parent = getFolder()
		part = created
	end
	inUse += 1
	local oval = part :: BasePart
	oval.Size = size
	oval.Color = color
	return oval
end

local function give(part: BasePart)
	part.Transparency = 1
	inUse -= 1
	table.insert(free, part)
end

type Flyer = { Body: BasePart?, Left: BasePart, Right: BasePart, Span: number, Seed: number, Alpha: number }

-- body is nil for butterflies: at their size the two wings are enough.
local function newFlyer(color: Color3, wing: Vector3, body: Vector3?): Flyer?
	local left = take(wing, color)
	local right = take(wing, color)
	local torso = if body then take(body, color) else nil
	if not left or not right or (body and not torso) then
		for _, part in { left or false, right or false, torso or false } do
			if part then
				give(part :: BasePart)
			end
		end
		return nil
	end
	return { Body = torso, Left = left, Right = right, Span = wing.X, Seed = range(0, 100), Alpha = 1 }
end

local function setAlpha(flyer: Flyer, transparency: number)
	if flyer.Alpha == transparency then
		return
	end
	flyer.Alpha = transparency
	flyer.Left.Transparency = transparency
	flyer.Right.Transparency = transparency
	if flyer.Body then
		flyer.Body.Transparency = transparency
	end
end

local function dropFlyers(flyers: { Flyer })
	for _, flyer in flyers do
		give(flyer.Left)
		give(flyer.Right)
		if flyer.Body then
			give(flyer.Body)
		end
	end
end

-- `up` raises both wings (radians); `fold` turns them back along the body.
local function pose(flyer: Flyer, frame: CFrame, up: number, fold: number)
	local half = flyer.Span / 2
	move(flyer.Left, frame * CFrame.Angles(0, fold, -up) * CFrame.new(-half, 0, 0))
	move(flyer.Right, frame * CFrame.Angles(0, -fold, up) * CFrame.new(half, 0, 0))
	if flyer.Body then
		move(flyer.Body, frame)
	end
end

-- Effects ---------------------------------------------------------------------------------------------------
-- Each builder fills an anchor and returns its step(t, eye). anchor.Flyers and anchor.Leaves go back to the pool when
-- the anchor sleeps.

type Anchor = { Part: BasePart, Effect: string, Awake: boolean, Flyers: { Flyer }, Leaves: { any }, Step: any }

local function countOf(anchor: Anchor, default: number): number
	local wanted = math.clamp(numberOf(anchor.Part, "Count", default), 1, 40)
	return math.max(1, math.floor(wanted * VfxQuality.pick(1, 0.7, 0.4) + 0.5))
end

local function colorOf(anchor: Anchor, choices: { Color3 }): Color3
	local color = anchor.Part:GetAttribute("Color")
	return if typeof(color) == "Color3" then color else choices[rng:NextInteger(1, #choices)]
end

local BUILD: { [string]: (anchor: Anchor) -> (t: number, eye: Vector3) -> () } = {}

function BUILD.Butterflies(anchor)
	local part = anchor.Part
	for _ = 1, countOf(anchor, 5) do
		local size = range(0.42, 0.6)
		local flyer = newFlyer(colorOf(anchor, BUTTERFLY_COLORS), Vector3.new(size, 0.04, size * 1.15))
		if flyer then
			table.insert(anchor.Flyers, flyer)
		end
	end
	-- A slow wandering loop through the box, never the same one twice in a row.
	local function at(seed: number, t: number): Vector3
		local half = part.Size / 2
		local s = seed + t * 0.32
		return part.CFrame:PointToWorldSpace(
			Vector3.new(
				half.X * 0.6 * math.sin(s * 1.1) + half.X * 0.4 * math.sin(s * 2.7 + seed),
				half.Y * 0.7 * math.sin(s * 1.9 + seed * 2) + half.Y * 0.3 * math.sin(s * 8),
				half.Z * 0.6 * math.cos(s * 0.9 + seed) + half.Z * 0.4 * math.sin(s * 2.3)
			)
		)
	end
	return function(t)
		for _, flyer in anchor.Flyers do
			local position = at(flyer.Seed, t)
			local ahead = at(flyer.Seed, t + 0.1) - position
			local flat = Vector3.new(ahead.X, 0, ahead.Z)
			local look = if flat.Magnitude > 1e-3 then flat else Vector3.zAxis
			local up = math.rad(40 + 38 * math.sin(t * 17 + flyer.Seed * 9))
			pose(flyer, CFrame.lookAt(position, position + look), up, 0)
			setAlpha(flyer, 0)
		end
	end
end

local function addBirds(anchor: Anchor, count: number, scale: number)
	for _ = 1, count do
		local wing = Vector3.new(1.7, 0.12, 0.7) * scale
		local flyer = newFlyer(colorOf(anchor, { BIRD_COLOR }), wing, Vector3.new(0.5, 0.45, 1.5) * scale)
		if flyer then
			table.insert(anchor.Flyers, flyer)
		end
	end
end

function BUILD.BirdFlock(anchor)
	local part = anchor.Part
	addBirds(anchor, countOf(anchor, 6), 2.3) -- seen from 80-150 studs; at 1.25 they were dots
	local function at(angle: number, wide: number, lift: number): Vector3
		local half = part.Size / 2
		local y = half.Y * 0.6 * math.sin(angle * 0.37) + lift
		return part.CFrame:PointToWorldSpace(
			Vector3.new(math.cos(angle) * half.X * wide, y, math.sin(angle) * half.Z * wide)
		)
	end
	return function(t)
		local radius = math.max(8, (part.Size.X + part.Size.Z) / 4)
		local lead = t * FLOCK_SPEED / radius
		for i, flyer in anchor.Flyers do
			-- A loose bunch: each bird trails the leader a little, on its own height and width.
			local angle = lead - (i - 1) * 7 / radius + math.sin(t * 0.4 + flyer.Seed) * 1.5 / radius
			local wide = 1 + ((i % 3) - 1) * 0.06
			local lift = math.sin(t * 0.7 + flyer.Seed) * 2 + ((i % 2) * 2 - 1) * 2
			local position = at(angle, wide, lift)
			local frame = CFrame.lookAt(position, at(angle + 0.02, wide, lift))
			-- Flaps for a while, then glides with the wings a little raised.
			local flapping = math.clamp(math.sin(t * 0.8 + flyer.Seed) * 3 + 1, 0, 1)
			local up = math.rad(12 + 32 * flapping * math.sin(t * 11 + flyer.Seed * 5))
			pose(flyer, frame * CFrame.Angles(0, 0, math.rad(-14)), up, 0)
			setAlpha(flyer, 0)
		end
	end
end

function BUILD.BirdsTakeoff(anchor)
	local part = anchor.Part
	addBirds(anchor, countOf(anchor, 2), 0.7)
	local trigger = positiveOf(part, "Trigger", 18)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { part, getFolder() }
	local spots: { CFrame } = {}
	local function land()
		local half = part.Size / 2
		for i in anchor.Flyers do
			local from = part.CFrame:PointToWorldSpace(
				Vector3.new(range(-half.X, half.X) * 0.8, half.Y, range(-half.Z, half.Z) * 0.8)
			)
			local hit = workspace:Raycast(from, Vector3.new(0, -(part.Size.Y + 8), 0), params)
			local y = if hit then hit.Position.Y else from.Y - part.Size.Y
			spots[i] = CFrame.new(from.X, y + 0.25, from.Z) * CFrame.Angles(0, range(0, 6.28), 0)
		end
	end
	land()
	local state = "Sitting"
	local since = -math.huge
	local away = Vector3.xAxis
	local backAt = 0
	return function(t)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local distance = if root and root:IsA("BasePart") then (root.Position - part.Position).Magnitude else math.huge
		if state == "Sitting" and distance < trigger and root and root:IsA("BasePart") then
			state, since = "Flying", t
			local flat = (part.Position - root.Position) * Vector3.new(1, 0, 1)
			away = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
			SoundController:Play("BirdTakeoff", part.Position)
		elseif state == "Flying" and t - since > FLIGHT_TIME + 0.4 then
			state = "Away"
			backAt = t + range(30, 55)
		elseif state == "Away" and t >= backAt and distance > trigger * 2.5 then
			land()
			state, since = "Sitting", t
		end
		for i, flyer in anchor.Flyers do
			local spot = spots[i]
			if state == "Away" then
				setAlpha(flyer, 1)
			elseif state == "Sitting" then
				local peck = math.max(0, math.sin(t * 1.3 + flyer.Seed)) ^ 8
				pose(flyer, spot * CFrame.Angles(math.rad(-38) * peck, 0, 0), math.rad(-6), math.rad(74))
				setAlpha(flyer, math.floor(math.clamp(1 - (t - since) / 0.6, 0, 1) * 10) / 10)
			else
				local k = math.clamp((t - since - (i - 1) * 0.15) / FLIGHT_TIME, 0, 1)
				local side = Vector3.new(-away.Z, 0, away.X) * ((i % 2) * 2 - 1)
				local function at(p: number): Vector3
					return spot.Position + (away * 62 + side * 16) * p ^ 1.5 + Vector3.new(0, 26 * math.sin(p * 1.5), 0)
				end
				local position = at(k)
				local frame = CFrame.lookAt(position, at(k + 0.02))
				pose(flyer, frame, math.rad(15 + 50 * math.sin(t * 24 + flyer.Seed)), 0)
				setAlpha(flyer, math.floor(math.clamp((k - 0.75) / 0.25, 0, 1) * 10) / 10)
			end
		end
	end
end

function BUILD.Leaves(anchor)
	local part = anchor.Part
	local fall = positiveOf(part, "Fall", 30)
	for _ = 1, countOf(anchor, 14) do
		local length = range(0.45, 0.75)
		local leaf = take(Vector3.new(length, 0.06, length * 0.5), colorOf(anchor, LEAF_COLORS))
		if leaf then
			local life = fall / LEAF_SPEED * range(0.85, 1.25)
			-- Start spread out over the whole fall, so they never arrive as a wave.
			local entry =
				{ Part = leaf, Life = life, Start = os.clock() - range(0, life), Seed = range(0, 100), Alpha = 1 }
			table.insert(anchor.Leaves, entry)
		end
	end
	local function restart(leaf, start: number)
		local half = part.Size / 2
		leaf.Start = start
		leaf.From = part.CFrame:PointToWorldSpace(
			Vector3.new(range(-half.X, half.X), range(-half.Y, half.Y), range(-half.Z, half.Z))
		)
	end
	for _, leaf in anchor.Leaves do
		restart(leaf, leaf.Start)
	end
	return function(t)
		local direction, strength = wind()
		for _, leaf in anchor.Leaves do
			local k = (t - leaf.Start) / leaf.Life
			if k >= 1 then
				restart(leaf, t)
				k = 0
			end
			local swing = t * 1.6 + leaf.Seed
			local position = leaf.From
				+ Vector3.new(math.sin(swing) * 1.3, -fall * k, math.cos(swing * 0.8) * 1.3)
				+ direction * (strength * fall * 0.22 * k)
			move(
				leaf.Part,
				CFrame.new(position)
					* CFrame.Angles(math.sin(swing) * 0.7, leaf.Seed + t * 0.9, math.cos(swing * 0.8) * 0.7)
			)
			-- Fades in at the crown and out at the ground.
			local shown = math.clamp(math.min(k, 1 - k) * 12, 0, 1)
			local alpha = math.floor((1 - shown) * 10) / 10
			if alpha ~= leaf.Alpha then
				leaf.Alpha = alpha
				leaf.Part.Transparency = alpha
			end
		end
	end
end

-- Sounds ----------------------------------------------------------------------------------------------------

type Voice = { Sound: Sound, Holder: Attachment, Goal: Vector3 }
local voices: { [string]: Voice } = {}

local function voiceFor(key: string, entry: any, position: Vector3): Voice
	local voice = voices[key]
	if voice and voice.Holder.Parent then
		return voice
	end
	local holder = Instance.new("Attachment")
	holder.Name = "Ambient_" .. key
	holder.Position = position -- Terrain sits at the origin, so this is a world position
	holder.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = entry.Id
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	local group = SoundService:FindFirstChild("FrontierSfx")
	if group and group:IsA("SoundGroup") then
		sound.SoundGroup = group
	end
	sound.Parent = holder
	voice = { Sound = sound, Holder = holder, Goal = position }
	voices[key] = voice
	return voice
end

-- Anchors -----------------------------------------------------------------------------------------------------

local anchors: { [Instance]: Anchor } = {}
local connections: { [Instance]: RBXScriptConnection } = {}

local function sleep(anchor: Anchor)
	if not anchor.Awake then
		return
	end
	anchor.Awake = false
	anchor.Step = nil
	dropFlyers(anchor.Flyers)
	for _, leaf in anchor.Leaves do
		give(leaf.Part)
	end
	table.clear(anchor.Flyers)
	table.clear(anchor.Leaves)
end

local function readEffect(inst: Instance): string
	local effect = inst:GetAttribute("Effect")
	return if typeof(effect) == "string" then effect else ""
end

local function addAnchor(inst: Instance)
	if anchors[inst] or not inst:IsA("BasePart") or not inst:IsDescendantOf(workspace) then
		return
	end
	local anchor: Anchor =
		{ Part = inst, Effect = readEffect(inst), Awake = false, Flyers = {}, Leaves = {}, Step = nil }
	anchors[inst] = anchor
	-- Live tuning in Studio: any attribute change rebuilds it at the next check.
	connections[inst] = inst.AttributeChanged:Connect(function()
		sleep(anchor)
		anchor.Effect = readEffect(inst)
	end)
end

local function removeAnchor(inst: Instance)
	local anchor = anchors[inst]
	if not anchor then
		return
	end
	anchors[inst] = nil
	connections[inst]:Disconnect()
	connections[inst] = nil
	sleep(anchor)
end

local function check(eye: Vector3)
	choosePlants(eye)
	local day = isDay()
	local tier = VfxQuality.pick(1, 2, 3)
	local nearest: { [string]: { Distance: number, Part: BasePart, Point: Vector3 } } = {}
	for _, anchor in anchors do
		local part = anchor.Part
		local point = nearestPoint(part, eye)
		local distance = (point - eye).Magnitude
		if anchor.Effect == "Sound" then
			local key = part:GetAttribute("Sound")
			if typeof(key) == "string" and (not nearest[key] or distance < nearest[key].Distance) then
				nearest[key] = { Distance = distance, Part = part, Point = point }
			end
			continue
		end
		local build = BUILD[anchor.Effect]
		if not build then
			continue
		end
		local reach = RANGE[anchor.Effect][tier] * (if anchor.Awake then 1.1 else 1) -- no flicker at the edge
		local wanted = distance <= reach and (day or not DAY_ONLY[anchor.Effect])
		if wanted and not anchor.Awake then
			anchor.Awake = true
			anchor.Step = build(anchor)
		elseif not wanted then
			sleep(anchor)
		end
	end

	for key, found in nearest do
		local entry = (SoundLibrary.Ambient :: any)[key]
		if not entry then
			continue
		end
		local far = positiveOf(found.Part, "Far", entry.Far)
		if found.Distance < far and (day or not entry.DayOnly) then
			local voice = voiceFor(key, entry, found.Point)
			voice.Goal = found.Point
			voice.Sound.RollOffMinDistance = math.min(positiveOf(found.Part, "Near", entry.Near), far)
			voice.Sound.RollOffMaxDistance = far
			voice.Sound.Volume = math.clamp(numberOf(found.Part, "Volume", entry.Volume), 0, 2)
			if not voice.Sound.IsPlaying then
				voice.Holder.Position = found.Point
				voice.Sound:Play()
			end
		else
			nearest[key] = nil
		end
	end
	for key, voice in voices do
		if not nearest[key] and voice.Sound.IsPlaying then
			voice.Sound:Stop()
		end
	end
end

-- Lifecycle -----------------------------------------------------------------------------------------------------

local function bind(tag: string, add: (Instance) -> (), remove: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
end

function AmbientLife.Start()
	if started then
		return
	end
	started = true
	bind(SWAY_TAG, addPlant, removePlant)
	bind(AMBIENT_TAG, addAnchor, removeAnchor)
	-- A new quality tier: put everything away; the next check brings back what the tier allows.
	VfxQuality.Changed:Connect(function()
		for _, anchor in anchors do
			sleep(anchor)
		end
	end)

	local nextCheck = 0
	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera or (next(plants) == nil and next(anchors) == nil and next(voices) == nil) then
			return
		end
		local t = os.clock()
		local eye = camera.CFrame.Position
		if t >= nextCheck then
			nextCheck = t + CHECK_INTERVAL
			check(eye)
		end
		table.clear(moveParts)
		table.clear(moveFrames)
		if #swaying > 0 then
			swayClock += dt
			if swayClock >= 1 / VfxQuality.rate() then
				stepSway(t, swayClock)
				swayClock = 0
			end
		end
		for _, anchor in anchors do
			if anchor.Step then
				anchor.Step(t, eye)
			end
		end
		if #moveParts > 0 then
			workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
		-- Voices glide to the nearest point of their box, so the sound never jumps from side to side.
		local glide = math.min(1, dt * 5)
		for _, voice in voices do
			if voice.Sound.IsPlaying then
				voice.Holder.Position = voice.Holder.Position:Lerp(voice.Goal, glide)
			end
		end
	end)
end

return AmbientLife
