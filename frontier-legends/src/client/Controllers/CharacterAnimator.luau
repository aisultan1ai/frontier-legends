--!strict
-- Procedural attack poses for player characters (R15), layered on top of the default Animate tracks.
-- No animation assets: each clip is a short list of keyframes in code (joint rotations in degrees, small root
-- offsets), played on this client only. Every client plays the clip for every character it sees from the same
-- trigger the slash VFX uses (your own swing from CombatController, other players' from Effect("Swing")), so the
-- motion is "replicated" exactly like the VFX, with no extra network traffic.
--
-- How a pose is applied (Roblox best practice for the Avatar Joint Upgrade): in RunService.PreSimulation, after the
-- Animator has written this frame's pose, joint.Transform = offset * joint.Transform. Joints are found by name and
-- class (Motor6D today, AnimationConstraint after the upgrade); C0/C1 and rig attachments are never touched.
-- A joint the Animator did not write this frame still holds our last value, so the Animator's own value is kept
-- (lastBase) and the offset is always applied to that, never stacked. Characters whose Animator is throttled
-- (far away) are skipped.
--
-- Timing: each clip is authored with its own Impact time and is time-scaled when played so that Impact lands on the
-- school's data (Data/Weapons HitDelay, or Heavy.HitDelay): the impact frame, where the server hit lands and the
-- slash VFX is drawn (EffectsController delays the arc by ImpactDelay). Change HitDelay and the swing follows.
-- API (CONTRACTS-style):
--   CharacterAnimator:PlaySwing(character, kind, combo, school)   kind "Attack" | "Heavy" | "Skill"
--   CharacterAnimator:ImpactDelay(kind, combo, school) -> seconds from the swing input to the impact frame (0 = no clip)
--   CharacterAnimator:Stop(character)
-- Starts itself on the first PlaySwing (Start is idempotent), so it needs no ClientBootstrap ORDER entry.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Weapons = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Weapons")) :: any
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

-- Studs from the camera within which other characters are posed, per VfxQuality tier (High, Med, Low). Your own
-- character is always posed: the cost is a few CFrame multiplies per joint, so Low only trims the crowd.
local MAX_DISTANCE = { High = 200, Med = 120, Low = 60 }
local BLEND_IN = 0.06 -- seconds of crossfade when a clip interrupts another (combo chaining)

local JOINT_NAMES = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightHip",
	"RightKnee",
	"LeftHip",
	"LeftKnee",
}

-- Clips -------------------------------------------------------------------------

-- A pose: joint name -> offset CFrame (in the joint's parent frame, applied before the animated Transform).
type Pose = { [string]: CFrame }
type Key = { T: number, Pose: Pose, Ease: string }
type Clip = { Keys: { Key }, Length: number, Impact: number } -- Impact: the authored impact time (clip seconds)

-- Joint rotation in degrees, Y-X-Z order: Z (roll) first, then X (pitch), then Y (yaw), in the parent's axes.
-- R15 joint axes: X+ raises a limb forward (shoulder, hip) or bends it (elbow X+, knee X-); Y+ turns toward the
-- character's left; Z+ tips the right side up. Optional translation in studs (x right, y up, z back).
local function J(x: number, y: number, z: number, tx: number?, ty: number?, tz: number?): CFrame
	return CFrame.new(tx or 0, ty or 0, tz or 0) * CFrame.fromEulerAnglesYXZ(math.rad(x), math.rad(y), math.rad(z))
end

local function key(t: number, ease: string, pose: Pose): Key
	return { T = t, Pose = pose, Ease = ease }
end

local REST: Pose = {}

-- Sword & Shield, authored at its data (Weapons.Schools.Sword: HitDelay 0.25, AttackInterval 0.45, ComboWindow 1.0;
-- Heavy HitDelay 0.35, Busy 0.8), so it plays at scale 1 today. The sword grip (CharacterService) puts the blade along the hand's
-- (0.38, 0.64, -0.66) (measured in Play, 2026-12-23), so at Wrist X -125 the blade continues the arm, level with the arc
-- (-80 left it 45 degrees high); the shield sits on the outside of the left forearm.
local SWORD_CLIPS: { [string]: Clip } = {
	-- 1: forehand, a shallow diagonal from high right to low left (arc roll 20 degrees).
	Attack1 = {
		Impact = 0.25,
		Length = 0.62,
		Keys = {
			key(0, "Linear", REST),
			key(0.15, "Out", { -- wind-up: sword cocked high over the right shoulder, chest turned right
				Waist = J(4, -32, 0),
				Neck = J(0, 22, 0),
				RightShoulder = J(125, -50, 20),
				RightElbow = J(50, 0, 0),
				RightWrist = J(-95, 0, 0),
				LeftShoulder = J(35, 30, -10),
				LeftElbow = J(35, 0, 0),
				RightHip = J(-6, 0, 0),
				LeftHip = J(10, 0, 0),
			}),
			key(0.25, "In", { -- impact: arm through the front, blade extending the arm
				Root = J(0, 0, 0, 0, -0.12, -0.25),
				Waist = J(-8, 10, 0),
				Neck = J(0, -8, 0),
				RightShoulder = J(80, 25, -5),
				RightElbow = J(10, 0, 0),
				RightWrist = J(-125, 0, 0),
				LeftShoulder = J(25, 10, -15),
				LeftElbow = J(40, 0, 0),
				RightHip = J(-12, 0, 0),
				LeftHip = J(22, 0, 0),
				LeftKnee = J(-18, 0, 0),
			}),
			key(0.34, "Out", { -- follow-through: low left
				Root = J(0, 0, 0, 0, -0.18, -0.3),
				Waist = J(-12, 34, 0),
				Neck = J(0, -24, 0),
				RightShoulder = J(35, 70, -10),
				RightElbow = J(20, 0, 0),
				RightWrist = J(-115, 0, 0),
				LeftShoulder = J(20, 0, -20),
				LeftElbow = J(40, 0, 0),
				RightHip = J(-14, 0, 0),
				LeftHip = J(24, 0, 0),
				LeftKnee = J(-20, 0, 0),
			}),
			key(0.62, "InOut", REST),
		},
	},
	-- 2: flat backhand, left to right at chest height (level arc: it never crosses the first into an X).
	Attack2 = {
		Impact = 0.25,
		Length = 0.62,
		Keys = {
			key(0, "Linear", REST),
			key(0.15, "Out", { -- wind-up: sword drawn across the body to the left, chest turned left
				Root = J(0, 0, 0, 0, -0.08, -0.15),
				Waist = J(0, 38, 0),
				Neck = J(0, -26, 0),
				RightShoulder = J(90, 75, 0),
				RightElbow = J(70, 0, 0),
				RightWrist = J(-105, 0, 0),
				LeftShoulder = J(20, -10, -25),
				LeftElbow = J(30, 0, 0),
				RightHip = J(10, 0, 0),
				LeftHip = J(-6, 0, 0),
			}),
			key(0.25, "In", { -- impact: arm straight out in front, blade level
				Root = J(0, 0, 0, 0, -0.14, -0.3),
				Waist = J(-4, -6, 0),
				Neck = J(0, 4, 0),
				RightShoulder = J(90, 25, 0), -- blade through the front centre at the impact (measured in Play)
				RightElbow = J(5, 0, 0),
				RightWrist = J(-130, 0, 0),
				LeftShoulder = J(20, -20, -30),
				LeftElbow = J(30, 0, 0),
				RightHip = J(24, 0, 0),
				RightKnee = J(-20, 0, 0),
				LeftHip = J(-12, 0, 0),
			}),
			key(0.34, "Out", { -- follow-through: arm swept out to the right, still level
				Root = J(0, 0, 0, 0, -0.16, -0.32),
				Waist = J(-6, -34, 0),
				Neck = J(0, 22, 0),
				RightShoulder = J(88, -80, 0),
				RightElbow = J(5, 0, 0),
				RightWrist = J(-125, 0, 0),
				LeftShoulder = J(15, -20, -30),
				LeftElbow = J(30, 0, 0),
				RightHip = J(26, 0, 0),
				RightKnee = J(-22, 0, 0),
				LeftHip = J(-14, 0, 0),
			}),
			key(0.62, "InOut", REST),
		},
	},
	-- 3: finisher, a wide level forehand, right to left, with a long step and the whole body turning through it.
	Attack3 = {
		Impact = 0.25,
		Length = 0.75,
		Keys = {
			key(0, "Linear", REST),
			key(0.16, "Out", { -- wind-up: coiled, sword far back on the right, weight on the back foot
				Root = J(0, 0, 0, 0, -0.1, 0.2),
				Waist = J(4, -48, 0),
				Neck = J(0, 34, 0),
				RightShoulder = J(85, -105, 10),
				RightElbow = J(30, 0, 0),
				RightWrist = J(-115, 0, 0),
				LeftShoulder = J(40, 40, -10),
				LeftElbow = J(50, 0, 0),
				RightHip = J(-10, 0, 0),
				RightKnee = J(-15, 0, 0),
				LeftHip = J(14, 0, 0),
			}),
			key(0.25, "In", { -- impact: unwinding through the front, long step forward
				Root = J(0, 0, 0, 0, -0.3, -0.5),
				Waist = J(-10, 6, 0),
				Neck = J(0, -4, 0),
				RightShoulder = J(88, 20, 0), -- blade through the front centre at the impact (measured in Play)
				RightElbow = J(5, 0, 0),
				RightWrist = J(-130, 0, 0),
				LeftShoulder = J(30, -10, -25),
				LeftElbow = J(40, 0, 0),
				RightHip = J(-18, 0, 0),
				RightKnee = J(-20, 0, 0),
				LeftHip = J(38, 0, 0),
				LeftKnee = J(-35, 0, 0),
			}),
			key(0.38, "Out", { -- follow-through: sword wrapped round to the left, low and held
				Root = J(0, 0, 0, 0, -0.36, -0.55),
				Waist = J(-14, 46, 0),
				Neck = J(0, -30, 0),
				RightShoulder = J(80, 85, -5),
				RightElbow = J(15, 0, 0),
				RightWrist = J(-120, 0, 0),
				LeftShoulder = J(20, -20, -30),
				LeftElbow = J(40, 0, 0),
				RightHip = J(-20, 0, 0),
				RightKnee = J(-24, 0, 0),
				LeftHip = J(40, 0, 0),
				LeftKnee = J(-38, 0, 0),
			}),
			key(0.75, "InOut", REST),
		},
	},
	-- Heavy: Shield Bash, a shoulder-first shove with the shield (impact at 0.35, Busy 0.8).
	Heavy1 = {
		Impact = 0.35,
		Length = 0.85,
		Keys = {
			key(0, "Linear", REST),
			key(0.24, "Out", { -- load: chest turned away, shield pulled in to the chest, weight on the back foot
				Root = J(0, 0, 0, 0, -0.12, 0.25),
				Waist = J(6, -40, 0),
				Neck = J(0, 32, 0),
				LeftShoulder = J(70, -60, -10),
				LeftElbow = J(100, 0, 0),
				LeftWrist = J(0, 0, 0),
				RightShoulder = J(20, 10, 30),
				RightElbow = J(60, 0, 0),
				RightWrist = J(-75, 0, 0),
				RightHip = J(-12, 0, 0),
				RightKnee = J(-20, 0, 0),
				LeftHip = J(18, 0, 0),
				LeftKnee = J(-12, 0, 0),
			}),
			key(0.35, "In", { -- impact: shield driven forward, chest square, big step
				Root = J(0, 0, 0, 0, -0.24, -0.7),
				Waist = J(-14, 18, 0),
				Neck = J(4, -10, 0),
				LeftShoulder = J(88, -15, -5),
				LeftElbow = J(30, 0, 0),
				LeftWrist = J(0, 0, 0),
				RightShoulder = J(-15, 0, 25),
				RightElbow = J(40, 0, 0),
				RightWrist = J(-75, 0, 0),
				RightHip = J(-26, 0, 0),
				RightKnee = J(-10, 0, 0),
				LeftHip = J(40, 0, 0),
				LeftKnee = J(-30, 0, 0),
			}),
			key(0.5, "Out", { -- hold the shove
				Root = J(0, 0, 0, 0, -0.26, -0.75),
				Waist = J(-16, 22, 0),
				Neck = J(4, -12, 0),
				LeftShoulder = J(92, -10, -5),
				LeftElbow = J(25, 0, 0),
				RightShoulder = J(-18, 0, 25),
				RightElbow = J(40, 0, 0),
				RightWrist = J(-75, 0, 0),
				RightHip = J(-28, 0, 0),
				RightKnee = J(-10, 0, 0),
				LeftHip = J(42, 0, 0),
				LeftKnee = J(-32, 0, 0),
			}),
			key(0.85, "InOut", REST),
		},
	},
}

local CLIPS_BY_SCHOOL: { [string]: { [string]: Clip } } = {
	Sword = SWORD_CLIPS,
}

local function clipFor(kind: string?, combo: number?, school: string?): Clip?
	local clips = CLIPS_BY_SCHOOL[school or "Sword"]
	if not clips then
		return nil
	end
	if kind == "Heavy" then
		return clips.Heavy1
	elseif kind == "Attack" then
		return clips["Attack" .. tostring(math.clamp(combo or 1, 1, 3))] or clips.Attack1
	end
	return nil -- skills: next step
end

-- Easing -------------------------------------------------------------------------

local function ease(style: string, t: number): number
	if style == "In" then
		return t * t * t
	elseif style == "Out" then
		local u = 1 - t
		return 1 - u * u * u
	elseif style == "InOut" then
		return if t < 0.5 then 4 * t * t * t else 1 - (-2 * t + 2) ^ 3 / 2
	end
	return t
end

local IDENTITY = CFrame.identity

local function poseAt(clip: Clip, t: number, out: Pose)
	table.clear(out)
	local keys = clip.Keys
	if t >= clip.Length then
		return
	end
	local index = 1
	for i = 1, #keys - 1 do
		if t >= keys[i].T then
			index = i
		end
	end
	local a, b = keys[index], keys[index + 1]
	local span = b.T - a.T
	local alpha = if span > 0 then ease(b.Ease, math.clamp((t - a.T) / span, 0, 1)) else 1
	for name, cf in a.Pose do
		out[name] = cf:Lerp(b.Pose[name] or IDENTITY, alpha)
	end
	for name, cf in b.Pose do
		if not a.Pose[name] then
			out[name] = IDENTITY:Lerp(cf, alpha)
		end
	end
end

-- Characters ---------------------------------------------------------------------

type Joint = { Instance: any, LastBase: CFrame, LastWritten: CFrame?, Touched: boolean }

type Track = {
	Character: Model,
	Animator: Animator?,
	Joints: { [string]: Joint },
	Clip: Clip?,
	Start: number,
	Scale: number, -- real seconds per clip second (HitDelay / Clip.Impact)
	From: Pose, -- the pose this clip blends in from (the previous clip's last pose)
	Current: Pose,
}

local CharacterAnimator = {}

local tracks: { [Model]: Track } = {}
local scratch: Pose = {}
local started = false

local function findJoints(character: Model): { [string]: Joint }
	local joints: { [string]: Joint } = {}
	for _, name in JOINT_NAMES do
		local found = character:FindFirstChild(name, true)
		if found and (found:IsA("Motor6D") or found:IsA("AnimationConstraint")) then
			joints[name] = { Instance = found, LastBase = (found :: any).Transform, LastWritten = nil, Touched = false }
		end
	end
	return joints
end

local function trackFor(character: Model): Track?
	local track = tracks[character]
	if track then
		return track
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return nil -- R6 has no clips yet
	end
	track = {
		Character = character,
		Animator = humanoid:FindFirstChildOfClass("Animator"),
		Joints = findJoints(character),
		Clip = nil,
		Start = 0,
		Scale = 1,
		From = {},
		Current = {},
	}
	tracks[character] = track
	character.Destroying:Connect(function()
		tracks[character] = nil
	end)
	return track
end

-- Puts every joint we moved back on the Animator's own value and forgets the character.
local function release(track: Track)
	for _, joint in track.Joints do
		if joint.Touched and joint.LastWritten and joint.Instance.Parent then
			if joint.Instance.Transform == joint.LastWritten then
				joint.Instance.Transform = joint.LastBase
			end
		end
		joint.Touched = false
		joint.LastWritten = nil
	end
	tracks[track.Character] = nil
end

local function step()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	local now = os.clock()
	local maxDistance = MAX_DISTANCE[VfxQuality.tier()] or MAX_DISTANCE.Low
	local own = Players.LocalPlayer.Character
	for character, track in tracks do
		local clip = track.Clip
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not clip or not character.Parent or not root then
			release(track)
			continue
		end
		local t = (now - track.Start) / track.Scale
		if t >= clip.Length + 0.05 then
			release(track)
			continue
		end
		if character ~= own and eye and (root.Position - eye).Magnitude > maxDistance then
			continue
		end
		local animator = track.Animator
		if animator and animator.EvaluationThrottled then
			continue
		end

		poseAt(clip, t, scratch)
		-- Crossfade from the interrupted clip's last pose during the first BLEND_IN seconds.
		local blend = if t < BLEND_IN then t / BLEND_IN else 1
		local current = track.Current
		table.clear(current)
		for name, cf in scratch do
			current[name] = if blend < 1 then (track.From[name] or IDENTITY):Lerp(cf, blend) else cf
		end
		if blend < 1 then
			for name, cf in track.From do
				if not scratch[name] then
					current[name] = cf:Lerp(IDENTITY, blend)
				end
			end
		end

		for name, joint in track.Joints do
			local instance = joint.Instance
			if not instance.Parent then
				continue
			end
			local transform: CFrame = instance.Transform
			-- The Animator rewrites animated joints each frame; one it skipped still holds our last value.
			local base = if joint.LastWritten and transform == joint.LastWritten then joint.LastBase else transform
			joint.LastBase = base
			local offset = current[name]
			if offset then
				local written = offset * base
				instance.Transform = written
				joint.LastWritten = written
				joint.Touched = true
			elseif joint.Touched then
				instance.Transform = base
				joint.LastWritten = nil
				joint.Touched = false
			end
		end
	end
end

-- API ------------------------------------------------------------------------------

-- Seconds from the swing input to its impact frame, where the slash VFX should be drawn. 0 when this swing has no
-- clip yet (other schools, skills): the VFX keeps drawing at the input as before.
function CharacterAnimator:ImpactDelay(kind: string?, combo: number?, school: string?): number
	local clip = clipFor(kind, combo, school)
	if not clip then
		return 0
	end
	local def = Weapons.Schools[school or "Sword"]
	local hitDelay = if def and kind == "Heavy" and def.Heavy then def.Heavy.HitDelay elseif def then def.HitDelay else nil
	return if typeof(hitDelay) == "number" and hitDelay > 0 then hitDelay else clip.Impact
end

function CharacterAnimator:PlaySwing(character: any, kind: string?, combo: number?, school: string?)
	if typeof(character) ~= "Instance" or not character:IsA("Model") then
		return
	end
	-- Heavy and Skill hits after the first (Hits > 1, e.g. Daggers' heavy) are more strikes of the same swing, not new
	-- swings: keep the clip running. Their arcs still wait ImpactDelay, which matches the server (hit k lands at
	-- HitDelay + (k - 1) * HitInterval). For Attack, combo is the combo step, so every press is a new swing.
	if (kind == "Heavy" or kind == "Skill") and (combo or 1) > 1 then
		return
	end
	local clip = clipFor(kind, combo, school)
	if not clip then
		return
	end
	local track = trackFor(character)
	if not track then
		return
	end
	CharacterAnimator:Start()
	-- Blend from whatever is showing now (mid-combo), not from rest.
	local from = track.From
	table.clear(from)
	for name, cf in track.Current do
		from[name] = cf
	end
	track.Clip = clip
	track.Start = os.clock()
	track.Scale = math.clamp(CharacterAnimator:ImpactDelay(kind, combo, school) / clip.Impact, 0.5, 2)
end

function CharacterAnimator:Stop(character: any)
	local track = tracks[character]
	if track then
		release(track)
	end
end

function CharacterAnimator:Init(_registry) end

-- Also called on the first PlaySwing, so the module works without a ClientBootstrap entry. Runs once.
function CharacterAnimator:Start()
	if started then
		return
	end
	started = true
	RunService.PreSimulation:Connect(step)
	Players.PlayerRemoving:Connect(function(leaving: Player)
		local character = leaving.Character
		if character and tracks[character] then
			release(tracks[character])
		end
	end)
end

return CharacterAnimator
