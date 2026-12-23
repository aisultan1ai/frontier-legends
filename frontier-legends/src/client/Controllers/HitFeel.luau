-- Hit feel for the attacker (review plan item 3, GDD 5.7): hit-stop, a monster hit flash and a small camera kick.
-- Client-side and local only: a hit-stop freezes the local character's animations and the struck monster's
-- animations for a moment (the server simulation never pauses). Durations:
--   normal hit 0.05 s; heavy hit 0.10 s; crit 0.12 s; heavy crit 0.16 s (review: 0.04-0.08 and 0.10-0.18).
-- The flash is a Highlight on the monster: white (or the school colour on a crit) for ~0.12 s.
-- The FOV kick narrows the camera by 1-3 degrees and springs back; strength follows ClientSettings.Shake.
-- Push is a slow zoom for boss moments (intro, death); same setting.
-- Settings: ClientSettings.HitStop off skips the freeze; Shake "Off" skips the kick.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ClientSettings = require(script.Parent:WaitForChild("ClientSettings"))

local player = Players.LocalPlayer

local HitFeel = {}

HitFeel.STOP = { Normal = 0.05, Heavy = 0.10, Crit = 0.12, HeavyCrit = 0.16 }
local MAX_FLASHES = 8 -- Highlights are capped by the engine (31); keep plenty for the lock ring and others

-- Hit-stop ----------------------------------------------------------------------------

-- Frozen tracks: [track] = speed before the freeze. One shared end time; a new stop only ever extends it.
local frozen: { [AnimationTrack]: number } = {}
local stopUntil = 0

local function animatorOf(model: Instance?): Animator?
	if typeof(model) ~= "Instance" then
		return nil
	end
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	return if animator and animator:IsA("Animator") then animator else nil
end

local function freeze(model: Instance?)
	local animator = animatorOf(model)
	if not animator then
		return
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		if frozen[track] == nil then
			frozen[track] = track.Speed
			track:AdjustSpeed(0)
		end
	end
end

local function release()
	for track, speed in frozen do
		if track.IsPlaying then
			track:AdjustSpeed(speed)
		end
	end
	table.clear(frozen)
end

-- Freezes `target` (the struck monster) and, for melee (includeSelf), the local character for `duration` seconds.
-- Ranged hits freeze only the target: the archer is already moving on to the next shot.
function HitFeel.Stop(duration: number, target: Instance?, includeSelf: boolean?)
	if not ClientSettings.Get("HitStop") or duration <= 0 then
		return
	end
	if includeSelf ~= false then
		freeze(player.Character)
	end
	freeze(target)
	local untilTime = os.clock() + duration
	if untilTime <= stopUntil then
		return
	end
	stopUntil = untilTime
	task.delay(duration, function()
		if os.clock() >= stopUntil - 1e-3 then
			release()
		end
	end)
end

-- Flash -------------------------------------------------------------------------------------

local flashes: { [Instance]: Highlight } = {}
local flashCount = 0
local flashSerial = 0

function HitFeel.Flash(model: Instance?, color: Color3?, duration: number?)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model.Parent then
		return
	end
	local time = duration or 0.12
	local highlight = flashes[model]
	if not highlight or not highlight.Parent then
		if flashCount >= MAX_FLASHES then
			return
		end
		highlight = Instance.new("Highlight")
		highlight.Name = "HitFlash"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.OutlineTransparency = 1
		highlight.Adornee = model
		highlight.Parent = model
		flashes[model] = highlight
		flashCount += 1
	end
	local h = highlight :: Highlight
	h.FillColor = color or Color3.new(1, 1, 1)
	h.FillTransparency = 0.15
	local tween = TweenService:Create(h, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = 1,
	})
	tween:Play()
	-- The newest flash on this model owns the cleanup (a repeat hit re-uses the Highlight and restarts it).
	flashSerial += 1
	local serial = flashSerial
	h:SetAttribute("Serial", serial)
	task.delay(time + 0.05, function()
		if h:GetAttribute("Serial") ~= serial then
			return
		end
		if flashes[model] == h then
			flashes[model] = nil
			flashCount -= 1
		end
		h:Destroy()
	end)
end

-- Camera kick and sprint widening ------------------------------------------------------------

-- The resting field of view is read once; sprint adds a few degrees on top (eased by SprintController through
-- HitFeel.StepSprintFov), and a hit kick springs back to rest + the current sprint offset, so the two never fight.
local restFov: number? = nil
local sprintShown = 0
local pushShown = 0 -- degrees the current Push narrows the view by
local pushLoop: RBXScriptConnection? = nil
local kicking = false
local kickToken = 0

local function rest(camera: Camera): number
	restFov = restFov or camera.FieldOfView
	return (restFov :: number) + sprintShown - pushShown
end

-- Narrows the field of view by `degrees` (scaled by the Shake setting) and springs back over 0.18 s.
function HitFeel.Kick(degrees: number)
	local scale = ClientSettings.ShakeScale()
	local camera = workspace.CurrentCamera
	if scale <= 0 or not camera then
		return
	end
	kickToken += 1
	local token = kickToken
	kicking = true
	local base = rest(camera)
	camera.FieldOfView = base - degrees * scale
	local tween = TweenService:Create(camera, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		FieldOfView = base,
	})
	tween:Play()
	tween.Completed:Connect(function()
		if kickToken == token then
			kicking = false
		end
	end)
end

-- A slow zoom for a boss moment: narrows the view by `degrees` (scaled by the Shake setting) over `into` seconds, holds,
-- and eases back over `out`. Field of view only: it never moves, turns or locks the camera.
function HitFeel.Push(degrees: number, into: number, hold: number, out: number)
	local scale = ClientSettings.ShakeScale()
	local camera = workspace.CurrentCamera
	if scale <= 0 or not camera then
		return
	end
	rest(camera) -- reads the resting field of view before anything changes it
	if pushLoop then
		pushLoop:Disconnect()
	end
	local start = os.clock()
	local from = pushShown
	local peak = degrees * scale
	pushLoop = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if t < into then
			local k = t / into
			pushShown = from + (peak - from) * (1 - (1 - k) ^ 2)
		elseif t < into + hold then
			pushShown = peak
		else
			local k = math.min(1, (t - into - hold) / out)
			pushShown = peak * (1 - k * k * (3 - 2 * k))
			if k >= 1 and pushLoop then
				pushShown = 0
				pushLoop:Disconnect()
				pushLoop = nil
			end
		end
		local current = workspace.CurrentCamera
		if current and not kicking then
			current.FieldOfView = rest(current)
		end
	end)
end

-- Eases the sprint widening towards `target` degrees (0 = none). Skipped while the Shake setting is off.
function HitFeel.StepSprintFov(target: number, dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if ClientSettings.ShakeScale() <= 0 then
		target = 0
	end
	if math.abs(sprintShown - target) < 0.01 and not kicking then
		return
	end
	local base = rest(camera) - sprintShown
	sprintShown += (target - sprintShown) * math.min(1, dt * 6)
	if math.abs(sprintShown - target) < 0.01 then
		sprintShown = target
	end
	if not kicking then
		camera.FieldOfView = base + sprintShown
	end
end

return HitFeel
