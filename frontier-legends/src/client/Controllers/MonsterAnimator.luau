-- Procedural movement for the monster 3D models (models phase). The meshes are static single MeshParts with no rig
-- and no bones, so the whole `Visual` model is moved on top of the hitbox every frame:
--   wolf, boar, goat: a trot bob with a pitch and roll sway that grows with speed (the goat's is short and choppy:
--     quick bouncy steps, a nodding head, little side roll);
--   rabbit: hops (nose up on take-off, down on landing);
--   spider: a fast, low skitter with a small jitter;
--   slime: a bouncy bob that sinks a little on each landing (an offset only, no per-frame ScaleTo);
--   all: idle breathing when standing still, smooth turning with a slight lean into turns, and a small
--   lunge (or a head-down brace for the boar's charge) on the Telegraph / TelegraphLine wind-up effects.
--
-- How it fits with the server: MonsterService still moves the whole monster model with Model:PivotTo (the hitbox
-- `HumanoidRootPart` and the `Visual`), so the Visual is already in the right place without this module (far
-- monsters, the carcass clone, a client that lags). Within ANIMATE_RANGE of the camera this module overrides the
-- Visual's pivot in RenderStepped from the root's CFrame plus the gait offset. The client's write is local only,
-- and it is made after the frame's replicated updates are applied, right before drawing, so a server update can at
-- worst put the Visual back on its neutral pose (the root's bottom centre) for a frame: never a jump, because the
-- override uses the live root position (no positional smoothing) and only adds a small offset.
-- Skips `training_dummy` and any monster without a `Visual`. State is dropped when the monster is untagged or leaves
-- the world (monsters are pooled: death unparents the model, respawn parents it again at a new spot and level).
--
-- Rigged monsters (Plan 1.0 Stage 1; see "Rigged monsters" below): a Visual with the attribute Rig = "<name>" and a
-- skinned MeshPart with bones (from a Bone named "Root") is posed bone by bone from Client/MonsterRigs/<name>
-- instead of getting the fake bob, sway and lunge. The check is made once per Visual; every other monster keeps
-- exactly the path above.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Monsters = require(Shared:WaitForChild("Data"):WaitForChild("Monsters"))
local Net = require(Shared:WaitForChild("Net"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))
local HitFeel = require(script.Parent:WaitForChild("HitFeel"))

local TAG = "Monster"
local ANIMATE_RANGE = 150 -- studs from the camera; farther monsters keep the server's pose
local TELEPORT_DISTANCE = 12 -- studs the root may jump in one update before the pose snaps instead of turning
local STOP_TIMEOUT = 0.25 -- seconds without a root update before the monster counts as standing still
local MAX_SAMPLE_GAP = 0.1 -- seconds; caps the time a speed sample is spread over (replication is not every frame)
local SPEED_SHARPNESS = 10 -- how fast the measured speed follows the samples (1/s)
local WEIGHT_SHARPNESS = 7 -- how fast the gait fades in and out when starting or stopping (1/s)
local TURN_SHARPNESS = 14 -- how fast the visual turns toward the root's facing (1/s)
local MOVING_SPEED = 0.4 -- studs/s; slower than this is standing still
local MAX_CADENCE = 4.5 -- gait cycles per second at most (the boar's charge would otherwise blur)
local TURN_LEAN = 0.06 -- radians of roll per radian/s of turning, at full gait
local MAX_LEAN = math.rad(7)
local BREATH_RATE = 0.32 -- breaths per second
local VETERAN_CADENCE = 0.9 -- veterans move a little heavier
local LUNGE_FORWARD_TIME = 0.1 -- seconds of the forward snap after the wind-up
local LUNGE_RECOVER_TIME = 0.3
local TELEGRAPH_MATCH = 3.5 -- studs between a Telegraph disc and a monster's expected disc centre
local LINE_MATCH = 2.5 -- studs between a TelegraphLine start and a monster's root (flat)

-- Rigged monsters only.
local RIG_NEAR = { High = 60, Med = 45, Low = 30 } -- studs: bones posed every frame within this
-- Poses per second beyond RIG_NEAR (up to ANIMATE_RANGE). Measured in Play (2026-12-23, desktop Studio): 0.10-0.13 ms
-- per rigged wolf posed; phones are slower, so Low poses the mid-distance ones least often.
local RIG_FAR_RATE = { High = 15, Med = 12, Low = 10 }
local RIG_LOD = { High = 70, Med = 50, Low = 35 } -- studs: the low-poly copy (RigLod) is shown beyond this
local LOCO_FADE = 0.2 -- seconds of crossfade between idle, walk and run
local ACTION_FADE_IN = 0.06 -- clip seconds
local ACTION_FADE_OUT = 0.2
local DEATH_FADE_IN = 0.1 -- seconds from the last live pose into the death clip
local HIT_RESTART = 0.1 -- clip seconds before another hit restarts the reaction
local WALK_RUN_SPLIT = 0.55 -- run once faster than this share of the way from the walk's speed to the run's
local RATE_MIN, RATE_MAX = 0.6, 1.9 -- playback rates of walk and run (the paws slide a little outside them)
local ACTION_RATE_MIN, ACTION_RATE_MAX = 0.5, 2
local ACTOR_HOLD = 2.5 -- seconds a death actor with no carcass lies there before fading
local ACTOR_FADE = 0.5
local CARCASS_MATCH = 4 -- studs (flat) between a carcass and the death actor of the same monster
local DEATH_FLASH = 0.16 -- seconds of the white flash on the death actor (EffectsController draws none then)
local RECENT_TIME = 1 -- seconds a rigged monster's state is kept after its model leaves (for its MonsterDied)

-- Per kind of monster. Stride = studs per gait cycle as a share of the body length (root Size.Z);
-- Bob = share of the body height; Pitch, Roll = radians; Breath = idle bob as a share of the body height.
type Gait = {
	Kind: string, -- "Trot" | "Hop" | "Skitter" | "Bounce"
	Stride: number,
	Bob: number,
	Pitch: number,
	Roll: number,
	Breath: number,
}

local GAITS: { [string]: Gait } = {
	wild_wolf = { Kind = "Trot", Stride = 1.3, Bob = 0.055, Pitch = math.rad(3.5), Roll = math.rad(2.5), Breath = 0.012 },
	thornback_boar = { Kind = "Trot", Stride = 1.1, Bob = 0.045, Pitch = math.rad(2.5), Roll = math.rad(3.5), Breath = 0.015 },
	ridge_goat = { Kind = "Trot", Stride = 0.9, Bob = 0.07, Pitch = math.rad(4.5), Roll = math.rad(1.5), Breath = 0.014 },
	meadow_rabbit = { Kind = "Hop", Stride = 3.0, Bob = 0.45, Pitch = math.rad(16), Roll = 0, Breath = 0.02 },
	cave_spider = { Kind = "Skitter", Stride = 0.4, Bob = 0.05, Pitch = math.rad(1.5), Roll = math.rad(3), Breath = 0.01 },
	forest_slime = { Kind = "Bounce", Stride = 1.2, Bob = 0.2, Pitch = math.rad(6), Roll = math.rad(3), Breath = 0.035 },
}
local DEFAULT_GAIT = GAITS.wild_wolf -- for a new four-legged monster that has a model but no entry yet
local SKIP = { training_dummy = true }

type Lunge = {
	Kind: string, -- "Melee" | "Charge"
	Start: number,
	WindUp: number,
}

type State = {
	Model: Model,
	Id: string,
	Gait: Gait,
	Def: any,
	Root: BasePart?,
	Visual: Model?,
	Parts: { BasePart }, -- the Visual's parts and their frames in the neutral pose's space (captured once per Visual)
	Offsets: { CFrame },
	Active: boolean, -- false = far away or no visual; the Visual has the server's pose
	LastPos: Vector3,
	LastChange: number,
	RawSpeed: number,
	Speed: number,
	Weight: number, -- 0 = standing still, 1 = full gait
	Cycle: number, -- gait cycles travelled
	Yaw: number, -- the visual's heading (radians)
	YawRate: number,
	Seed: number, -- breathing phase offset, so a pack does not breathe in step
	Lunge: Lunge?,
	Rig: any, -- Rig (below) when the Visual is rigged, else nil (the static path)
}

local MonsterAnimator = {}

local states: { [Model]: State } = {}
local rng = Random.new()

local function expAlpha(sharpness: number, dt: number): number
	return 1 - math.exp(-sharpness * dt)
end

local function yawOf(cframe: CFrame): number
	local look = cframe.LookVector
	return math.atan2(-look.X, -look.Z)
end

-- Shortest signed angle from a to b.
local function angleDelta(a: number, b: number): number
	return (b - a + math.pi) % (2 * math.pi) - math.pi
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Rigged monsters ---------------------------------------------------------------
-- Clips (from Blender, see tools/blender/wolf_anim.py): Idle / Walk / Run picked by the measured speed and played at
-- the speed the paws need; Bite on the melee Telegraph, time-scaled so its Impact frame lands at the end of the
-- wind-up (Attack.WindUp); Hit added on top on Effect "Hit"; Death on a local copy of the Visual (the "actor") on
-- Effect "MonsterDied". The actor then stands in for the server's carcass Corpse (hidden while the actor shows)
-- until the carcass goes; a Corpse seen without an actor (a late arrival) is stood back up and given the last frame.
-- Distance levels: every frame within RIG_NEAR, RIG_FAR_RATE poses a second up to ANIMATE_RANGE, the rest pose past
-- it. A MeshPart with the attribute RigLod = true is the low-poly copy, shown past RIG_LOD instead of the full mesh.
-- The clip data is in the Blender armature's axes; each model's own axes and size come from its bones' rest
-- positions (Head - Root and the shoulders), so it does not depend on how the importer orients bones.

type Skeleton = {
	Part: BasePart,
	Bones: { Bone },
	Names: { string },
	Parent: { number }, -- index of the parent bone, 0 for the root
	Local: { CFrame }, -- bone.CFrame at rest (relative to the parent bone, or the part for the root)
	RestRot: { CFrame }, -- rest rotation in the part's space
	RestPos: { Vector3 },
	Index: { [string]: number },
	Posed: { CFrame }, -- scratch: this frame's bone frames in the part's space
}

type Play = { Name: string, Time: number, Rate: number }

type Rig = {
	Name: string,
	Set: any, -- the clips in this model's axes and size
	Main: Skeleton,
	Lod: Skeleton?, -- the low-poly copy's own bones, when it has them (else it is skinned to Main)
	Shown: Skeleton, -- the skeleton being posed
	MainMeshes: { BasePart },
	LodMeshes: { BasePart },
	LodShown: boolean,
	Loco: Play,
	Prev: Play?,
	FadeStart: number,
	Action: Play?,
	Hit: number?, -- clip time into the hit reaction
	Last: { [string]: CFrame }, -- the last rotation away from rest per bone (the death actor blends from it)
	LastMove: Vector3,
	Wait: number, -- seconds since the last pose (far rigs)
	Posed: boolean, -- bones are off their rest pose
}

type Actor = {
	Model: Model,
	Skel: Skeleton,
	Set: any,
	Id: string,
	Position: Vector3,
	Start: number,
	From: { [string]: CFrame },
	FromMove: Vector3,
	Deltas: { [string]: CFrame },
	Done: boolean,
	Carcass: BasePart?,
	Until: number?, -- when to start fading
	FadeStart: number?,
}

local IDENTITY = CFrame.identity
local rigsFolder: Instance? = script.Parent.Parent:FindFirstChild("MonsterRigs")
local rigData: { [string]: any } = {} -- the required clip modules by rig name (false: missing or broken)
local clipSets: { [string]: any } = {} -- converted clips by rig name and model basis
local actors: { Actor } = {}
local actorFolder: Folder? = nil
local recent: { [Model]: { State: State, Until: number } } = {}
-- Client cost of the rigged path (posing and death actors), for perf checks: see MonsterAnimator:RigStats().
local rigStats = { Time = 0, Frames = 0, Rigs = 0 }

local function vec(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- A rotation with its X along a and its Y along b (made perpendicular).
local function basisFrame(a: Vector3, b: Vector3): CFrame?
	if a.Magnitude < 1e-4 then
		return nil
	end
	local e1 = a.Unit
	local side = b - e1 * b:Dot(e1)
	if side.Magnitude < 1e-4 then
		return nil
	end
	local e2 = side.Unit
	return CFrame.fromMatrix(Vector3.zero, e1, e2, e1:Cross(e2))
end

local function buildSkeleton(rootBone: Bone): Skeleton?
	local part = rootBone.Parent
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local skel: Skeleton = {
		Part = part,
		Bones = {},
		Names = {},
		Parent = {},
		Local = {},
		RestRot = {},
		RestPos = {},
		Index = {},
		Posed = {},
	}
	local queue: { Bone } = { rootBone }
	local parents: { number } = { 0 }
	local i = 1
	while i <= #queue do
		local bone = queue[i]
		local p = parents[i]
		local rest = if p == 0 then bone.CFrame else CFrame.new(skel.RestPos[p]) * skel.RestRot[p] * bone.CFrame
		skel.Bones[i] = bone
		skel.Names[i] = bone.Name
		skel.Parent[i] = p
		skel.Local[i] = bone.CFrame
		skel.RestRot[i] = rest.Rotation
		skel.RestPos[i] = rest.Position
		skel.Index[bone.Name] = i
		for _, child in bone:GetChildren() do
			if child:IsA("Bone") then
				table.insert(queue, child)
				table.insert(parents, i)
			end
		end
		i += 1
	end
	return skel
end

-- The full mesh's skeleton and the low-poly copy's (RigLod = true), from Bones named "Root" on parts of `model`.
-- The low-poly copy: a part marked RigLod, or named "<mesh>_LOD" (as the 3D Importer names wolf_rigged.fbx's copy).
local function isLod(part: Instance): boolean
	return part:GetAttribute("RigLod") == true or string.sub(part.Name, -4) == "_LOD"
end

-- The visible meshes of a rigged model, split into the full and the low-poly ones.
local function meshesOf(model: Instance): ({ BasePart }, { BasePart })
	local main, lod = {}, {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			table.insert(if isLod(descendant) then lod else main, descendant)
		end
	end
	return main, lod
end

-- The skeletons (a Bone "Root" on a part; the 3D Importer puts it on a "RootPart" that both meshes are skinned to).
local function findSkeletons(model: Instance): (Skeleton?, Skeleton?)
	local main, lod = nil, nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Bone") and descendant.Name == "Root" then
			local parent = descendant.Parent
			if parent and parent:IsA("BasePart") then
				local skel = buildSkeleton(descendant)
				if skel then
					if isLod(parent) then
						lod = lod or skel
					else
						main = main or skel
					end
				end
			end
		end
	end
	return main, lod
end

local function loadRigData(name: string): any
	local cached = rigData[name]
	if cached ~= nil then
		return cached or nil
	end
	local module = rigsFolder and rigsFolder:FindFirstChild(name)
	local ok, data = false, nil
	if module and module:IsA("ModuleScript") then
		ok, data = pcall(require, module)
	end
	if not ok or typeof(data) ~= "table" or typeof(data.Clips) ~= "table" or typeof(data.Rest) ~= "table" then
		warn("[MonsterAnimator] no usable clip data for rig " .. name .. "; the static path is used")
		rigData[name] = false
		return nil
	end
	rigData[name] = data
	return data
end

-- The clips turned into the skeleton's part space and size (shared by every model with the same basis).
local function clipSetFor(name: string, data: any, skel: Skeleton): any
	local rest = data.Rest
	local index = skel.Index
	local iRoot, iHead, iLeft, iRight = index.Root, index.Head, index["UpperArm.L"], index["UpperArm.R"]
	if not (iRoot and iHead and iLeft and iRight and rest.Root and rest.Head and rest["UpperArm.L"]) then
		return nil
	end
	local blenderUp = vec(rest.Head) - vec(rest.Root)
	local fromBlender = basisFrame(blenderUp, vec(rest["UpperArm.L"]) - vec(rest["UpperArm.R"]))
	local modelUp = skel.RestPos[iHead] - skel.RestPos[iRoot]
	local fromModel = basisFrame(modelUp, skel.RestPos[iLeft] - skel.RestPos[iRight])
	if not fromBlender or not fromModel then
		return nil
	end
	local turn = fromModel * fromBlender:Inverse()
	local scale = modelUp.Magnitude / blenderUp.Magnitude
	local components = { turn:GetComponents() }
	local key = name .. string.format("|%.3f", scale)
	for c = 4, 12 do
		key ..= string.format("|%.3f", components[c])
	end
	local cached = clipSets[key]
	if cached then
		return cached
	end
	local back = turn:Inverse()
	local fps = data.Fps or 30
	local set = { Clips = {} }
	for clipName, clip in data.Clips do
		local frames = clip.Frames
		local rot = {}
		for bone, flat in clip.Rot do
			local list = table.create(frames)
			for f = 0, frames - 1 do
				local q = CFrame.new(0, 0, 0, flat[4 * f + 1], flat[4 * f + 2], flat[4 * f + 3], flat[4 * f + 4])
				list[f + 1] = turn * q * back
			end
			rot[bone] = list
		end
		local move = table.create(frames)
		for f = 0, frames - 1 do
			local m = clip.Move
			move[f + 1] = turn:VectorToWorldSpace(Vector3.new(m[3 * f + 1], m[3 * f + 2], m[3 * f + 3]) * scale)
		end
		set.Clips[clipName] = {
			Frames = frames,
			Loop = clip.Loop == true,
			Fps = fps,
			Duration = if clip.Loop then frames / fps else (frames - 1) / fps,
			Speed = (clip.Speed or 0) * scale, -- studs per second
			Impact = if clip.Impact then clip.Impact / fps else nil, -- seconds
			Rot = rot,
			Move = move,
		}
	end
	clipSets[key] = set
	return set
end

-- A Rig for this Visual, or nil for the static path.
local function setupRig(visual: Model): Rig?
	local name = visual:GetAttribute("Rig")
	if typeof(name) ~= "string" then
		return nil
	end
	local data = loadRigData(name)
	if not data then
		return nil
	end
	local main, lod = findSkeletons(visual)
	if not main then
		return nil
	end
	local set = clipSetFor(name, data, main)
	if not set or not set.Clips.Idle then
		return nil
	end
	local mainMeshes, lodMeshes = meshesOf(visual)
	for _, part in mainMeshes do
		part.LocalTransparencyModifier = 0
	end
	for _, part in lodMeshes do
		part.LocalTransparencyModifier = 1 -- one mesh at a time; setShown switches by distance
	end
	return {
		Name = name,
		Set = set,
		Main = main,
		Lod = lod,
		Shown = main,
		MainMeshes = mainMeshes,
		LodMeshes = lodMeshes,
		LodShown = false,
		Loco = { Name = "Idle", Time = rng:NextNumber() * set.Clips.Idle.Duration, Rate = 1 },
		Prev = nil,
		FadeStart = 0,
		Action = nil,
		Hit = nil,
		Last = {},
		LastMove = Vector3.zero,
		Wait = math.huge,
		Posed = false,
	}
end

-- Sampling ----------------------------------------------------------------------

local function frameAt(clip: any, t: number): (number, number, number)
	local n = clip.Frames
	local f = t * clip.Fps
	if clip.Loop then
		f %= n
		local i = math.floor(f)
		return i + 1, (i + 1) % n + 1, f - i
	end
	f = math.clamp(f, 0, n - 1)
	local i = math.floor(f)
	return i + 1, math.min(i + 1, n - 1) + 1, f - i
end

local function sampleRot(clip: any, name: string, t: number): CFrame
	local frames = clip.Rot[name]
	if not frames then
		return IDENTITY
	end
	local i, j, a = frameAt(clip, t)
	return frames[i]:Lerp(frames[j], a)
end

local function sampleMove(clip: any, t: number): Vector3
	local i, j, a = frameAt(clip, t)
	return clip.Move[i]:Lerp(clip.Move[j], a)
end

-- Writes the bones from a rotation away from rest per bone name and the root's move (both in the part's space).
local function applySkeleton(skel: Skeleton, deltas: { [string]: CFrame }, move: Vector3)
	local posed = skel.Posed
	for i, bone in skel.Bones do
		local p = skel.Parent[i]
		local base = if p == 0 then skel.Local[i] else posed[p] * skel.Local[i]
		local position = if p == 0 then base.Position + move else base.Position
		local target = CFrame.new(position) * (deltas[skel.Names[i]] or IDENTITY) * skel.RestRot[i]
		posed[i] = target
		bone.Transform = base:ToObjectSpace(target)
	end
end

local function restSkeleton(skel: Skeleton)
	for _, bone in skel.Bones do
		bone.Transform = IDENTITY
	end
end

-- Shows the full or the low-poly meshes (only if there are low-poly ones) and picks the skeleton to pose.
local function setShown(rig: Rig, useLod: boolean)
	useLod = useLod and #rig.LodMeshes > 0
	if rig.LodShown == useLod then
		return
	end
	rig.LodShown = useLod
	for _, part in rig.MainMeshes do
		part.LocalTransparencyModifier = if useLod then 1 else 0
	end
	for _, part in rig.LodMeshes do
		part.LocalTransparencyModifier = if useLod then 0 else 1
	end
	local skel = if useLod and rig.Lod then rig.Lod else rig.Main
	if skel ~= rig.Shown then
		restSkeleton(rig.Shown)
		rig.Shown = skel
	end
end

-- Blends the layers into rig.Last (per bone) and rig.LastMove.
local function evaluate(rig: Rig, skel: Skeleton)
	local clips = rig.Set.Clips
	local loco = clips[rig.Loco.Name]
	local locoTime = rig.Loco.Time
	local prevPlay = rig.Prev
	local prev = prevPlay and clips[prevPlay.Name]
	local fade = 1
	if prevPlay and prev then
		fade = math.clamp((os.clock() - rig.FadeStart) / LOCO_FADE, 0, 1)
	end
	local actionPlay = rig.Action
	local action = actionPlay and clips[actionPlay.Name]
	local actionWeight, actionTime = 0, 0
	if actionPlay and action then
		actionTime = math.min(actionPlay.Time, action.Duration)
		actionWeight = math.clamp(actionPlay.Time / ACTION_FADE_IN, 0, 1)
			* (1 - math.clamp((actionPlay.Time - action.Duration) / ACTION_FADE_OUT, 0, 1))
	end
	local hitTime = rig.Hit
	local hit = if hitTime then clips.Hit else nil

	local last = rig.Last
	for _, name in skel.Names do
		local d = sampleRot(loco, name, locoTime)
		if prev and fade < 1 then
			d = sampleRot(prev, name, (prevPlay :: Play).Time):Lerp(d, fade)
		end
		if action and actionWeight > 0 then
			d = d:Lerp(sampleRot(action, name, actionTime), actionWeight)
		end
		if hit and hitTime then
			d = sampleRot(hit, name, hitTime) * d
		end
		last[name] = d
	end
	local move = sampleMove(loco, locoTime)
	if prev and fade < 1 then
		move = sampleMove(prev, (prevPlay :: Play).Time):Lerp(move, fade)
	end
	if action and actionWeight > 0 then
		move = move:Lerp(sampleMove(action, actionTime), actionWeight)
	end
	if hit and hitTime then
		move += sampleMove(hit, hitTime)
	end
	rig.LastMove = move
end

-- Advances the clips by dt and picks idle / walk / run from the speed (studs/s).
local function advanceRig(rig: Rig, speed: number, dt: number)
	local clips = rig.Set.Clips
	local walk, run = clips.Walk, clips.Run
	local want, rate = "Idle", 1
	if speed > MOVING_SPEED and walk and run and walk.Speed > 0 and run.Speed > walk.Speed then
		local split = walk.Speed + (run.Speed - walk.Speed) * WALK_RUN_SPLIT
		if rig.Loco.Name == "Run" then
			split *= 0.85 -- hysteresis: no flicker at the threshold
		end
		if speed < split then
			want, rate = "Walk", math.clamp(speed / walk.Speed, RATE_MIN, RATE_MAX)
		else
			want, rate = "Run", math.clamp(speed / run.Speed, RATE_MIN, RATE_MAX)
		end
	end
	local loco = rig.Loco
	if want ~= loco.Name then
		local from, to = clips[loco.Name], clips[want]
		-- Keep the step phase across walk and run, so the paws do not skip.
		local phase = if from.Loop and from.Duration > 0 then (loco.Time % from.Duration) / from.Duration else 0
		rig.Prev = loco
		rig.FadeStart = os.clock()
		rig.Loco = { Name = want, Time = phase * to.Duration, Rate = rate }
		loco = rig.Loco
	end
	loco.Rate = rate
	loco.Time += dt * rate
	local prev = rig.Prev
	if prev then
		prev.Time += dt * prev.Rate
		if os.clock() - rig.FadeStart >= LOCO_FADE then
			rig.Prev = nil
		end
	end
	local action = rig.Action
	if action then
		action.Time += dt * action.Rate
		local clip = clips[action.Name]
		if not clip or action.Time > clip.Duration + ACTION_FADE_OUT then
			rig.Action = nil
		end
	end
	if rig.Hit then
		rig.Hit += dt
		local clip = clips.Hit
		if not clip or (rig.Hit :: number) > clip.Duration then
			rig.Hit = nil
		end
	end
end

-- Poses a rigged monster: the shown skeleton, every frame near the camera, RIG_FAR_RATE times a second farther.
local function poseRig(rig: Rig, distance: number, dt: number)
	local tier = VfxQuality.tier()
	setShown(rig, distance > (RIG_LOD[tier] or RIG_LOD.Low))
	rig.Wait += dt
	if distance > (RIG_NEAR[tier] or RIG_NEAR.Low) and rig.Wait < 1 / (RIG_FAR_RATE[tier] or RIG_FAR_RATE.Low) then
		return
	end
	rig.Wait = 0
	evaluate(rig, rig.Shown)
	applySkeleton(rig.Shown, rig.Last, rig.LastMove)
	rig.Posed = true
end

local function releaseRig(rig: Rig)
	if rig.Posed then
		restSkeleton(rig.Main)
		if rig.Lod then
			restSkeleton(rig.Lod)
		end
		rig.Posed = false
	end
	-- Far away: the low-poly copy when there is one.
	setShown(rig, true)
end

local function playAction(rig: Rig, name: string, rate: number)
	if rig.Set.Clips[name] then
		rig.Action = { Name = name, Time = 0, Rate = math.clamp(rate, ACTION_RATE_MIN, ACTION_RATE_MAX) }
	end
end

-- Death actors and carcasses -------------------------------------------------------

local function getActorFolder(): Folder
	local folder = actorFolder
	if folder and folder.Parent then
		return folder
	end
	local made = Instance.new("Folder")
	made.Name = "MonsterDeathActors" -- client only
	made.Parent = workspace
	actorFolder = made
	return made
end

local function setTransparency(model: Instance, value: number, skip: BasePart?)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= skip then
			descendant.LocalTransparencyModifier = value
		end
	end
end

-- Shows only the full mesh of a copy (the actor, a corpse).
local function onlyMain(model: Instance, _main: Skeleton)
	local mainMeshes, lodMeshes = meshesOf(model)
	for _, part in mainMeshes do
		part.LocalTransparencyModifier = 0
	end
	for _, part in lodMeshes do
		part.LocalTransparencyModifier = 1
	end
end

local function deathDeltas(set: any, skel: Skeleton, t: number, from: { [string]: CFrame }?, fromMove: Vector3?, out: { [string]: CFrame }): Vector3
	local death = set.Clips.Death
	local w = if from then math.clamp(t / DEATH_FADE_IN, 0, 1) else 1
	for _, name in skel.Names do
		local d = sampleRot(death, name, t)
		if from and w < 1 then
			d = (from[name] or IDENTITY):Lerp(d, w)
		end
		out[name] = d
	end
	local move = sampleMove(death, t)
	if fromMove and w < 1 then
		move = fromMove:Lerp(move, w)
	end
	return move
end

-- Whether a death at `position` plays its clip: within ANIMATE_RANGE of the camera. (Not state.Active: the
-- MonsterDied effect is unreliable and usually lands after the model has left, which already released the state.)
local function deathInRange(state: State, position: any): boolean
	local camera = workspace.CurrentCamera
	local root = state.Root
	local at = if typeof(position) == "Vector3" then position elseif root then root.Position else nil
	return camera ~= nil and at ~= nil and (at - camera.CFrame.Position).Magnitude <= ANIMATE_RANGE
end

local claimCarcass: (actor: Actor) -> () -- below, with the carcass handover

local function startDeath(state: State, position: any)
	local rig: Rig? = state.Rig
	local visual = state.Visual
	if not rig or not visual or not rig.Set.Clips.Death or not deathInRange(state, position) then
		return
	end
	local ok, copy = pcall(function()
		return visual:Clone()
	end)
	if not ok or not copy then
		return
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		elseif descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") or descendant:IsA("Constraint") then
			descendant:Destroy()
		end
	end
	for _, tag in copy:GetTags() do
		copy:RemoveTag(tag)
	end
	local main = findSkeletons(copy)
	if not main then
		copy:Destroy()
		return
	end
	copy.Name = "DeathActor"
	copy.Parent = getActorFolder()
	onlyMain(copy, main)
	HitFeel.Flash(copy, nil, DEATH_FLASH)
	local root = state.Root
	local actor: Actor = {
		Model = copy,
		Skel = main,
		Set = rig.Set,
		Id = state.Id,
		Position = if root then root.Position else main.Part.Position,
		Start = os.clock(),
		From = table.clone(rig.Last),
		FromMove = rig.LastMove,
		Deltas = {},
		Done = false,
		Carcass = nil,
		Until = nil,
		FadeStart = nil,
	}
	table.insert(actors, actor)
	claimCarcass(actor)
end

-- The rigged state a MonsterDied payload is about (by Model, else MonsterId: Model can already be nil).
local function deathState(payload: any): State?
	local model = payload.Model
	if typeof(model) == "Instance" and model:IsA("Model") then
		local entry = recent[model]
		local state = states[model] or (entry and entry.State)
		if state then
			return state
		end
	end
	-- No model (it streamed out): the nearest recent one of this kind (MonsterId is the kind, e.g. "wild_wolf").
	local id, at = payload.MonsterId, payload.Position
	if id == nil or typeof(at) ~= "Vector3" then
		return nil
	end
	local best, bestDistance = nil, CARCASS_MATCH
	for _, entry in recent do
		local root = entry.State.Root
		if entry.State.Id == id and root then
			local distance = (root.Position - at).Magnitude
			if distance <= bestDistance then
				best, bestDistance = entry.State, distance
			end
		end
	end
	return best
end

local function stepActors(now: number)
	for i = #actors, 1, -1 do
		local actor = actors[i]
		if not actor.Model.Parent then
			table.remove(actors, i)
			continue
		end
		if not actor.Done then
			local t = now - actor.Start
			local move = deathDeltas(actor.Set, actor.Skel, t, actor.From, actor.FromMove, actor.Deltas)
			applySkeleton(actor.Skel, actor.Deltas, move)
			if t >= actor.Set.Clips.Death.Duration then
				actor.Done = true -- the last frame stays (Bone.Transform is kept)
				if not actor.Carcass then
					actor.Until = now + ACTOR_HOLD
				end
			end
		end
		local fadeAt = actor.Until
		if fadeAt and now >= fadeAt then
			local start = actor.FadeStart or now
			actor.FadeStart = start
			local k = (now - start) / ACTOR_FADE
			if k >= 1 then
				actor.Model:Destroy()
				table.remove(actors, i)
			else
				local mainMeshes, lodMeshes = meshesOf(actor.Model)
				for _, part in mainMeshes do
					part.LocalTransparencyModifier = k
				end
				for _, part in lodMeshes do
					part.LocalTransparencyModifier = 1
				end
			end
		end
	end
end

-- A corpse nobody saw die (streamed in, a late arrival): stood back up on the carcass block, then the death clip's
-- last frame. The server lays the Visual on its side (rolled 90 degrees); the clip lies it down instead.
local function poseCorpse(corpse: Model, carcass: BasePart)
	local name = corpse:GetAttribute("Rig")
	local data = if typeof(name) == "string" then loadRigData(name) else nil
	if not data then
		return
	end
	local main = findSkeletons(corpse)
	local set = main and clipSetFor(name :: string, data, main)
	if not main or not set or not set.Clips.Death then
		return
	end
	local upright = carcass.CFrame * CFrame.new(0, -carcass.Size.Y / 2, 0)
	local rolled = corpse:GetPivot()
	for _, descendant in corpse:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CFrame = upright * rolled:ToObjectSpace(descendant.CFrame)
		end
	end
	local deltas = {}
	local move = deathDeltas(set, main, set.Clips.Death.Duration, nil, nil, deltas)
	applySkeleton(main, deltas, move)
	onlyMain(corpse, main)
end

local function matches(actor: Actor, carcass: BasePart): boolean
	if actor.Carcass or actor.Id ~= carcass:GetAttribute("MonsterId") then
		return false
	end
	local dx, dz = actor.Position.X - carcass.Position.X, actor.Position.Z - carcass.Position.Z
	return dx * dx + dz * dz <= CARCASS_MATCH * CARCASS_MATCH
end

-- The actor is the body while the carcass lasts; the server's Corpse stays hidden on this client. Skinned, expired
-- or streamed out: the body goes with it (the Skin prompt is on the carcass part, which is never hidden).
local function attachCarcass(actor: Actor, carcass: BasePart, corpse: Model)
	actor.Carcass = carcass
	actor.Until = nil
	setTransparency(corpse, 1)
	local function gone()
		if (not carcass:IsDescendantOf(workspace) or not corpse:IsDescendantOf(carcass)) and not actor.Until then
			actor.Until = os.clock()
		end
	end
	carcass.AncestryChanged:Connect(gone)
	corpse.AncestryChanged:Connect(gone)
end

-- The MonsterDied effect is unreliable and often lands after the carcass (whose Corpse was then posed as a late
-- corpse): a new actor takes over such a carcass.
function claimCarcass(actor: Actor)
	local runtime = workspace:FindFirstChild("Runtime")
	local folder = runtime and runtime:FindFirstChild("Carcasses")
	if not folder then
		return
	end
	for _, carcass in folder:GetChildren() do
		local corpse = carcass:FindFirstChild("Corpse")
		if carcass:IsA("BasePart") and corpse and corpse:IsA("Model") and matches(actor, carcass) then
			attachCarcass(actor, carcass, corpse)
			return
		end
	end
end

local function onCarcass(child: Instance)
	if not child:IsA("BasePart") then
		return
	end
	local carcass = child
	local corpse = carcass:FindFirstChild("Corpse") or carcass:WaitForChild("Corpse", 3)
	if not corpse or not corpse:IsA("Model") or typeof(corpse:GetAttribute("Rig")) ~= "string" then
		return -- static models keep the server's carcass as it is
	end
	for _, actor in actors do
		if matches(actor, carcass) then
			attachCarcass(actor, carcass, corpse)
			return
		end
	end
	poseCorpse(corpse, carcass)
end

local function watchCarcassFolder(folder: Instance)
	folder.ChildAdded:Connect(function(child)
		task.spawn(onCarcass, child)
	end)
	for _, child in folder:GetChildren() do
		task.spawn(onCarcass, child)
	end
end

-- workspace.Runtime.Carcasses (MonsterService), whenever it appears; no waiting (a Place may have no monsters).
local function watchCarcasses()
	local function onRuntime(runtime: Instance)
		if runtime.Name ~= "Runtime" then
			return
		end
		local folder = runtime:FindFirstChild("Carcasses")
		if folder then
			watchCarcassFolder(folder)
			return
		end
		local connection
		connection = runtime.ChildAdded:Connect(function(child)
			if child.Name == "Carcasses" then
				connection:Disconnect()
				watchCarcassFolder(child)
			end
		end)
	end
	local runtime = workspace:FindFirstChild("Runtime")
	if runtime then
		onRuntime(runtime)
		return
	end
	local connection
	connection = workspace.ChildAdded:Connect(function(child)
		if child.Name == "Runtime" then
			connection:Disconnect()
			onRuntime(child)
		end
	end)
end

-- Static path ----------------------------------------------------------------------

local function findRoot(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function findVisual(model: Model): Model?
	local visual = model:FindFirstChild("Visual")
	return if visual and visual:IsA("Model") then visual else nil
end

-- The Visual's neutral pose: the root's bottom centre (as MonsterService places it).
local function neutralPivot(root: BasePart): CFrame
	return root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0)
end

local function reset(state: State, root: BasePart)
	state.LastPos = root.Position
	state.LastChange = os.clock()
	state.RawSpeed = 0
	state.Speed = 0
	state.Weight = 0
	state.Yaw = yawOf(root.CFrame)
	state.YawRate = 0
	state.Lunge = nil
end

-- Parts are placed one by one from offsets captured while the Visual still has the server's pose. Never use
-- Visual:PivotTo here: the nested model's WorldPivot is not kept in step with the part CFrames the server replicates,
-- so a client PivotTo keeps a stale pivot-to-part offset and the mesh drifts away (seen in Studio: slimes 50+ studs up).
local function capture(state: State, root: BasePart, visual: Model)
	table.clear(state.Parts)
	table.clear(state.Offsets)
	local neutral = neutralPivot(root)
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(state.Parts, descendant)
			table.insert(state.Offsets, neutral:ToObjectSpace(descendant.CFrame))
		end
	end
end

local function place(state: State, pose: CFrame)
	for i, part in state.Parts do
		part.CFrame = pose * state.Offsets[i]
	end
end

local function release(state: State)
	-- Hand the Visual back to the server's pose (it may not move again soon).
	local root, visual = state.Root, state.Visual
	if state.Active and root and visual and visual.Parent == state.Model then
		place(state, neutralPivot(root))
	end
	state.Active = false
	local rig: Rig? = state.Rig
	if rig then
		releaseRig(rig)
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or states[model] then
		return
	end
	local id = model:GetAttribute("MonsterId")
	if typeof(id) ~= "string" or SKIP[id] then
		return
	end
	states[model] = {
		Model = model,
		Id = id,
		Gait = GAITS[id] or DEFAULT_GAIT,
		Def = Monsters[id],
		Root = nil,
		Visual = nil,
		Parts = {},
		Offsets = {},
		Active = false,
		LastPos = Vector3.zero,
		LastChange = 0,
		RawSpeed = 0,
		Speed = 0,
		Weight = 0,
		Cycle = rng:NextNumber(),
		Yaw = 0,
		YawRate = 0,
		Seed = rng:NextNumber(0, 2 * math.pi),
		Lunge = nil,
		Rig = nil,
	}
end

local function untrack(model: Instance)
	local state = states[model :: Model]
	if state then
		states[model :: Model] = nil
		-- Pooled: the server re-places the whole model on respawn, so there is nothing to restore here.
		if state.Rig then
			-- Death unparents the model; its MonsterDied may be handled just after (the death actor needs it).
			recent[model :: Model] = { State = state, Until = os.clock() + RECENT_TIME }
		end
	end
end

-- Gait -------------------------------------------------------------------------

-- Offset of the visual from its neutral pose, in the monster's local space: position (x right, y up, z back)
-- and rotation (pitch nose-up positive, yaw, roll), applied around the body's centre.
local function gaitPose(state: State, now: number, size: Vector3): (Vector3, number, number, number)
	local gait = state.Gait
	local w = state.Weight
	local idle = 1 - math.min(w, 1)
	local height = size.Y
	local phase = state.Cycle % 1
	local tau = 2 * math.pi

	local x, y, z = 0, 0, 0
	local pitch, yaw, roll = 0, 0, 0

	-- Idle breathing (fades out while moving).
	local breath = math.sin(tau * BREATH_RATE * now + state.Seed)
	y += idle * gait.Breath * height * (0.5 + 0.5 * breath)
	pitch += idle * math.rad(0.8) * breath

	if w > 0.001 then
		if gait.Kind == "Trot" then
			-- Two footfalls per stride: the body is lowest on each landing; it rocks and sways once per stride.
			y += w * gait.Bob * height * math.abs(math.sin(tau * phase))
			pitch += w * gait.Pitch * math.sin(tau * phase)
			roll += w * gait.Roll * math.sin(tau * phase + math.pi / 2)
			pitch -= w * math.rad(1.5) -- leans a little forward into the run
		elseif gait.Kind == "Hop" then
			-- One hop per cycle: a parabola, nose up on take-off and down on landing.
			local arc = 4 * phase * (1 - phase)
			y += w * gait.Bob * height * arc
			pitch += w * gait.Pitch * (1 - 2 * phase)
		elseif gait.Kind == "Skitter" then
			-- Low and fast: four small bobs per cycle, a quick yaw wiggle and a side jitter.
			y += w * (gait.Bob * height * math.abs(math.sin(tau * phase * 2)) - 0.03 * height)
			yaw += w * gait.Roll * math.sin(tau * phase * 1.5)
			x += w * 0.03 * size.X * math.sin(tau * phase * 3.1)
			pitch += w * gait.Pitch * math.sin(tau * phase * 2)
		else -- "Bounce"
			-- One bounce per cycle; it dips slightly into the ground on landing, which reads as a squash.
			local up = math.sin(math.pi * phase)
			y += w * (gait.Bob * height * up - 0.05 * height * (1 - up) ^ 4)
			pitch -= w * gait.Pitch * (0.5 + 0.5 * math.cos(tau * phase)) -- leans into the hop
			roll += w * gait.Roll * math.sin(tau * phase)
		end
	end

	-- Lean into turns (not for the slime and the spider, which do not bank).
	if gait.Kind == "Trot" or gait.Kind == "Hop" then
		-- A left turn (yaw growing) rolls the body left (+roll): it leans into the turn.
		roll += math.clamp(state.YawRate * TURN_LEAN * math.min(w, 1), -MAX_LEAN, MAX_LEAN)
	end

	-- Wind-up lunge / charge brace.
	local lunge = state.Lunge
	if lunge then
		local t = now - lunge.Start
		if lunge.Kind == "Charge" then
			if t < lunge.WindUp then
				-- Head down, weight back, pawing the ground.
				local k = smoothstep(t / 0.2)
				pitch -= k * math.rad(7)
				z += k * 0.06 * size.Z
				y += k * 0.02 * height * math.abs(math.sin(t * 22))
			else
				state.Lunge = nil
			end
		else
			local length = size.Z
			if t < lunge.WindUp then
				-- Gather: pull back and crouch.
				local k = smoothstep(t / lunge.WindUp)
				z += k * 0.1 * length
				y -= k * 0.04 * height
				pitch -= k * math.rad(4)
			elseif t < lunge.WindUp + LUNGE_FORWARD_TIME then
				local k = smoothstep((t - lunge.WindUp) / LUNGE_FORWARD_TIME)
				z += 0.1 * length - k * 0.35 * length
				y -= 0.04 * height * (1 - k)
				pitch -= math.rad(4) * (1 - k) - k * math.rad(3)
			elseif t < lunge.WindUp + LUNGE_FORWARD_TIME + LUNGE_RECOVER_TIME then
				local k = smoothstep((t - lunge.WindUp - LUNGE_FORWARD_TIME) / LUNGE_RECOVER_TIME)
				z -= 0.25 * length * (1 - k)
				pitch += math.rad(3) * (1 - k)
			else
				state.Lunge = nil
			end
		end
	end

	return Vector3.new(x, y, z), pitch, yaw, roll
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	dt = math.min(dt, 0.1)

	for model, state in states do
		local root = state.Root
		if not root or root.Parent ~= model then
			root = findRoot(model)
			state.Root = root
		end
		local visual = state.Visual
		if not visual or visual.Parent ~= model then
			-- New Visual (first frame, or the server swapped it for the veteran model): take it fresh.
			visual = findVisual(model)
			state.Visual = visual
			state.Active = false
			state.Rig = nil
			table.clear(state.Parts) -- recaptured below once the root is known
		end
		if not root or not visual then
			state.Active = false
			continue
		end
		if #state.Parts == 0 then
			capture(state, root, visual)
			state.Rig = setupRig(visual) -- once per Visual: nil keeps the static path
		end

		local position = root.Position
		local distance = (position - eye).Magnitude
		if distance > ANIMATE_RANGE then
			release(state)
			continue
		end
		if not state.Active then
			reset(state, root)
			state.Active = true
		end

		-- Speed from the root's flat movement. Replicated updates do not come every frame, so a sample is spread
		-- over the time since the last change, and no change for STOP_TIMEOUT means standing still.
		local moved = position - state.LastPos
		local flat = Vector3.new(moved.X, 0, moved.Z).Magnitude
		if flat > TELEPORT_DISTANCE then
			reset(state, root) -- respawn or a reset at home: no turning or gait through the jump
		elseif moved.Magnitude > 1e-4 then
			local gap = math.clamp(now - state.LastChange, 1 / 120, MAX_SAMPLE_GAP)
			state.RawSpeed = flat / gap
			state.LastChange = now
			state.LastPos = position
		elseif now - state.LastChange > STOP_TIMEOUT then
			state.RawSpeed = 0
		end
		state.Speed += (state.RawSpeed - state.Speed) * expAlpha(SPEED_SHARPNESS, dt)

		local def = state.Def
		local moveSpeed = if def and def.MoveSpeed and def.MoveSpeed > 0 then def.MoveSpeed else 12
		local wantWeight = 0
		if state.Speed > MOVING_SPEED then
			-- Wandering (40% speed) still shows a clear gait; a charge goes a little past full.
			wantWeight = math.clamp(state.Speed / moveSpeed, 0, 1.5) ^ 0.6
		end
		state.Weight += (wantWeight - state.Weight) * expAlpha(WEIGHT_SHARPNESS, dt)

		local size = root.Size -- Look.Size times the level scale
		local strideLength = math.max(0.5, state.Gait.Stride * size.Z)
		local cadence = math.min(state.Speed / strideLength, MAX_CADENCE)
		if model:GetAttribute("Veteran") == true then
			cadence *= VETERAN_CADENCE
		end
		if state.Speed > MOVING_SPEED then
			state.Cycle += cadence * dt
		end

		-- Smooth turning toward the root's facing (the server snaps to the move direction).
		local targetYaw = yawOf(root.CFrame)
		local delta = angleDelta(state.Yaw, targetYaw)
		local turn = delta * expAlpha(TURN_SHARPNESS, dt)
		state.Yaw += turn
		local rate = if dt > 0 then turn / dt else 0
		state.YawRate += (rate - state.YawRate) * expAlpha(10, dt)

		local rig: Rig? = state.Rig
		local offset, pitch, yaw, roll
		if rig then
			-- The clips carry the gait and the lunge; only the lean into turns is kept.
			offset, pitch, yaw = Vector3.zero, 0, 0
			roll = math.clamp(state.YawRate * TURN_LEAN * math.min(state.Weight, 1), -MAX_LEAN, MAX_LEAN)
		else
			offset, pitch, yaw, roll = gaitPose(state, now, size)
		end
		local halfHeight = size.Y / 2
		local base = CFrame.new(position.X, position.Y - halfHeight, position.Z) * CFrame.Angles(0, state.Yaw, 0)
		local pose = base
			* CFrame.new(offset)
			* CFrame.new(0, halfHeight, 0)
			* CFrame.Angles(pitch, yaw, roll)
			* CFrame.new(0, -halfHeight, 0)
		place(state, pose)
		if rig then
			local started = os.clock()
			advanceRig(rig, state.Speed, dt)
			poseRig(rig, distance, dt)
			rigStats.Time += os.clock() - started
			rigStats.Rigs += 1
		end
	end

	rigStats.Frames += 1
	if #actors > 0 then
		local started = os.clock()
		stepActors(now)
		rigStats.Time += os.clock() - started
	end
	for model, entry in recent do
		if now > entry.Until then
			recent[model] = nil
		end
	end
end

-- Lunges from the wind-up effects ----------------------------------------------------

local function flatDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Melee Telegraph: Position = the disc centre on the ground, Reach * 0.5 in front of the root.
local function onTelegraph(position: Vector3, duration: number)
	local best: State? = nil
	local bestDistance = TELEGRAPH_MATCH
	for _, state in states do
		local root = state.Root
		local attack = state.Def and state.Def.Attack
		if state.Active and root and attack and (attack.Kind == nil or attack.Kind == "Melee") then
			local look = root.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			flatLook = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.zero
			local reach = (attack.Range or 0) + root.Size.Z / 2
			local distance = flatDistance(root.Position + flatLook * (reach * 0.5), position)
			if distance < bestDistance then
				best, bestDistance = state, distance
			end
		end
	end
	if best then
		local rig: Rig? = best.Rig
		if rig then
			-- The bite's Impact frame lands at the end of the wind-up (the server strikes then).
			local bite = rig.Set.Clips.Bite
			if bite and bite.Impact and bite.Impact > 0 then
				playAction(rig, "Bite", bite.Impact / duration)
			end
		else
			best.Lunge = { Kind = "Melee", Start = os.clock(), WindUp = duration }
		end
	end
end

-- Charge TelegraphLine: Position = the start of the line, on the ground under the root.
local function onTelegraphLine(position: Vector3, duration: number)
	local best: State? = nil
	local bestDistance = LINE_MATCH
	for _, state in states do
		local root = state.Root
		local attack = state.Def and state.Def.Attack
		if state.Active and root and attack and attack.Kind == "Charge" then
			local distance = flatDistance(root.Position, position)
			if distance < bestDistance then
				best, bestDistance = state, distance
			end
		end
	end
	if best then
		best.Lunge = { Kind = "Charge", Start = os.clock(), WindUp = duration }
	end
end

-- A rigged monster's wind-up, matched by payload.Source (the monster model, sent with every wind-up): the clip named
-- after its Special when the rig has one, else the bite for a melee or charge attack, time-scaled so its Impact frame
-- lands at the end of the wind-up. Returns true when handled (static monsters keep the position match below).
local function onRiggedWindUp(payload: any, duration: number): boolean
	local source = payload.Source
	local state = if typeof(source) == "Instance" and source:IsA("Model") then states[source] else nil
	local rig: Rig? = state and state.Rig
	if not state or not rig then
		return false
	end
	if not state.Active then
		return true
	end
	local clips = rig.Set.Clips
	local special = payload.Special
	local name = if typeof(special) == "string" and clips[special] then special else nil
	local attackKind = payload.AttackKind
	if not name and (attackKind == nil or attackKind == "Melee" or attackKind == "Charge") then
		name = "Bite"
	end
	local clip = name and clips[name]
	if clip then
		local impact = if clip.Impact and clip.Impact > 0 then clip.Impact else clip.Duration
		playAction(rig, name :: string, impact / duration)
	end
	return true
end

local function onEffect(kind: any, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Position) ~= "Vector3" then
		return
	end
	local duration = if typeof(payload.Duration) == "number" then math.clamp(payload.Duration, 0.05, 5) else 0.6
	if (kind == "Telegraph" or kind == "TelegraphLine") and onRiggedWindUp(payload, duration) then
		return
	end
	if kind == "Telegraph" then
		onTelegraph(payload.Position, duration)
	elseif kind == "TelegraphLine" then
		onTelegraphLine(payload.Position, duration)
	elseif kind == "Hit" then
		-- Rigged monsters flinch (added on top of whatever they are doing).
		local target = payload.Target
		local state = if typeof(target) == "Instance" and target:IsA("Model") then states[target] else nil
		local rig: Rig? = state and state.Rig
		if state and rig and state.Active and (rig.Hit == nil or (rig.Hit :: number) > HIT_RESTART) then
			rig.Hit = 0
		end
	elseif kind == "MonsterDied" then
		local state = deathState(payload)
		if state and state.Rig then
			startDeath(state, payload.Position)
		end
	end
end

-- For EffectsController (DeathBurst): seconds from the kill until the death actor's body is down, or nil when no
-- death clip will play (no rig, or too far to animate). Called before this controller's own MonsterDied handler.
function MonsterAnimator:DeathDelay(payload: any): number?
	if typeof(payload) ~= "table" then
		return nil
	end
	local state = deathState(payload)
	local rig: Rig? = state and state.Rig
	if not state or not rig or not state.Visual or not deathInRange(state, payload.Position) then
		return nil
	end
	local death = rig.Set.Clips.Death
	if not death then
		return nil
	end
	return death.Impact or death.Duration * 0.75
end

-- Perf check: seconds spent on rigged monsters (posing + death actors), frames counted and rig updates, since the
-- last call (which resets them). Average ms per frame = Time / Frames * 1000.
function MonsterAnimator:RigStats(): { Time: number, Frames: number, Rigs: number }
	local out = table.clone(rigStats)
	rigStats.Time, rigStats.Frames, rigStats.Rigs = 0, 0, 0
	return out
end

-- Lifecycle -------------------------------------------------------------------------

function MonsterAnimator:Init(_registry) end

function MonsterAnimator:Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
	for _, model in CollectionService:GetTagged(TAG) do
		track(model)
	end
	Net.listen("Effect", onEffect)
	RunService.RenderStepped:Connect(step)
	watchCarcasses()
end

return MonsterAnimator
