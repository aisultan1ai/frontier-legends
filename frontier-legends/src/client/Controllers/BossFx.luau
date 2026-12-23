-- World-side boss moments (Plan 1.0, boss feel); EffectsController forwards the effects, BossCard draws the text.
--   * Fall: the server leaves a still copy of a dead boss for about 3 s (attribute DeathShow = the monster id). It
--     sways, topples, hits the ground at IMPACT (thud, cracks, shake) and fades as the death burst rises from it.
--     Found by the attribute as well as by Effect "BossDefeated", because that effect is unreliable.
--   * Slow moment: everyone within NEAR gets a 0.3 s hit-stop (HitStop setting) and a small zoom (Shake setting).
--   * Raised shield: while the boss attribute ShieldUntil is ahead, a pale wall of light stands in front of it over
--     the guarded angle, so players see which way to circle.
-- BossFx.Start(deps { Shake, Cracks }); BossFx.Defeated(payload). BURST_DELAY: when the death burst should play.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Dungeons = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Dungeons")) :: any
local HitFeel = require(script.Parent:WaitForChild("HitFeel"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local player = Players.LocalPlayer

local STILL = 0.35 -- seconds it stands, dying, before it goes over
local IMPACT = 1.25 -- seconds after the kill it hits the ground
local FADE_AT, FADE_TIME = 1.55, 0.8
local TILT = math.rad(82)
local NEAR = 90 -- studs
local SHIELD_COLOR = Color3.fromRGB(140, 196, 255)
local SHIELD_PANELS = 7
local DEFAULT_ANGLE = 60 -- half the guarded arc, degrees

local BossFx = {}
BossFx.BURST_DELAY = IMPACT + 0.25

local shake: (amplitude: number, duration: number) -> ()
local cracks: (position: Vector3) -> ()
local started = false
local falling: { [Instance]: boolean } = {}
local lastSlow = -math.huge

local function distanceTo(position: Vector3): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then (root.Position - position).Magnitude else math.huge
end

local function slowMoment(position: Vector3)
	local now = os.clock()
	if now - lastSlow < 3 or distanceTo(position) > NEAR then
		return
	end
	lastSlow = now
	HitFeel.Stop(0.3, nil, true)
	HitFeel.Push(6, 0.12, 0.5, 0.7)
end

-- Fall ------------------------------------------------------------------------------------------------

local function fall(copy: Model)
	if falling[copy] then
		return
	end
	falling[copy] = true
	copy.Destroying:Connect(function()
		falling[copy] = nil
	end)
	local frame, size = copy:GetBoundingBox()
	slowMoment(frame.Position)
	local parts: { BasePart } = {}
	local rest: { CFrame } = {}
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
			table.insert(rest, item.CFrame)
		end
	end
	-- Over backwards, about the heel line on the ground.
	local look = copy:GetPivot().LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.zAxis
	local heel = frame.Position - Vector3.new(0, size.Y / 2, 0) - flat * (math.min(size.X, size.Z) * 0.35)
	local axis = Vector3.new(-flat.Z, 0, flat.X) -- the boss's right: a positive turn tips it backwards
	local start = os.clock()
	local landed, fading = false, false
	local frames = table.create(#parts)
	local loop
	loop = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if not copy.Parent then
			loop:Disconnect()
			return
		end
		local angle
		if t < STILL then
			angle = math.rad(-4) * math.sin(t / STILL * math.pi) -- a last sway forward
		else
			local k = math.min(1, (t - STILL) / (IMPACT - STILL))
			angle = TILT * k ^ 2.6 -- slow to go, heavy at the end
		end
		local turn = CFrame.new(heel) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-heel)
		for index, cf in rest do
			frames[index] = turn * cf
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		if t >= IMPACT and not landed then
			landed = true
			local ground = heel - flat * (size.Y * 0.5)
			SoundController:Play("BossFall", ground)
			cracks(ground + Vector3.new(0, 1, 0))
			if distanceTo(ground) <= NEAR then
				shake(0.5, 0.45)
			end
		end
		if t >= FADE_AT and not fading then
			fading = true
			for _, part in parts do
				if part.Transparency < 1 then
					TweenService:Create(part, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
				end
			end
			loop:Disconnect()
		end
	end)
end

-- Effect("BossDefeated"). The copy itself is picked up in Start; this only covers it arriving without the attribute.
function BossFx.Defeated(payload: { [string]: any })
	if typeof(payload.Position) == "Vector3" then
		slowMoment(payload.Position)
	end
	local copy = payload.Model
	if typeof(copy) == "Instance" and copy:IsA("Model") then
		fall(copy)
	end
end

-- Raised shield ------------------------------------------------------------------------------------------

type Shield = { Folder: Folder, Loop: RBXScriptConnection }
local shields: { [Instance]: Shield } = {}
local watched: { [Instance]: RBXScriptConnection } = {}

local function guardAngle(id: any): number
	for _, dungeon in Dungeons do
		local boss = if type(dungeon) == "table" then dungeon.Boss else nil
		if type(boss) == "table" and boss.MonsterId == id and type(boss.Shield) == "table" then
			return tonumber(boss.Shield.Angle) or DEFAULT_ANGLE
		end
	end
	return DEFAULT_ANGLE
end

local function dropShield(model: Instance)
	local shield = shields[model]
	if not shield then
		return
	end
	shields[model] = nil
	shield.Loop:Disconnect()
	for _, part in shield.Folder:GetChildren() do
		TweenService:Create(part, TweenInfo.new(0.2), { Transparency = 1 }):Play()
	end
	task.delay(0.25, function()
		shield.Folder:Destroy()
	end)
end

local function raiseShield(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if shields[model] or not root or not root:IsA("BasePart") then
		return
	end
	local size = root.Size
	local radius = math.max(size.X, size.Z) / 2 + 2.4
	local height = size.Y * 0.8
	local half = math.rad(guardAngle(model:GetAttribute("MonsterId")))
	local step = 2 * half / SHIELD_PANELS
	local folder = Instance.new("Folder")
	folder.Name = "BossShield"
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	for index = 1, SHIELD_PANELS do
		local part = Instance.new("Part")
		part.Name = "ShieldPanel"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = SHIELD_COLOR
		part.Size = Vector3.new(2 * radius * math.tan(step / 2), height, 0.12)
		part.Transparency = 1
		part.Parent = folder
		table.insert(parts, part)
		table.insert(offsets, CFrame.Angles(0, -half + (index - 0.5) * step, 0) * CFrame.new(0, 0, -radius))
		-- The middle panels are the brightest: that is the front.
		local centre = math.abs(index - (SHIELD_PANELS + 1) / 2) / (SHIELD_PANELS / 2)
		TweenService:Create(part, TweenInfo.new(0.2), { Transparency = 0.55 + 0.25 * centre }):Play()
	end
	folder.Parent = workspace:FindFirstChild("ClientEffects") or workspace
	local frames = table.create(#parts)
	local loop = RunService.RenderStepped:Connect(function()
		local untilTime = model:GetAttribute("ShieldUntil")
		if not root.Parent or typeof(untilTime) ~= "number" or untilTime <= workspace:GetServerTimeNow() then
			dropShield(model)
			return
		end
		local look = root.CFrame.LookVector
		local base = CFrame.lookAt(root.Position, root.Position + Vector3.new(look.X, 0, look.Z))
		for index, offset in offsets do
			frames[index] = base * offset
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
	shields[model] = { Folder = folder, Loop = loop }
end

local function watch(inst: Instance)
	if not inst:IsA("Model") or watched[inst] then
		return
	end
	local function check()
		local untilTime = inst:GetAttribute("ShieldUntil")
		if typeof(untilTime) == "number" and untilTime > workspace:GetServerTimeNow() then
			raiseShield(inst)
		else
			dropShield(inst)
		end
	end
	watched[inst] = inst:GetAttributeChangedSignal("ShieldUntil"):Connect(check)
	check()
end

local function unwatch(inst: Instance)
	if watched[inst] then
		watched[inst]:Disconnect()
		watched[inst] = nil
	end
	dropShield(inst)
end

-- Lifecycle ------------------------------------------------------------------------------------------------

function BossFx.Start(deps: { Shake: (number, number) -> (), Cracks: (Vector3) -> () })
	if started then
		return
	end
	started = true
	shake, cracks = deps.Shake, deps.Cracks
	CollectionService:GetInstanceAddedSignal("Monster"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("Monster"):Connect(unwatch)
	for _, inst in CollectionService:GetTagged("Monster") do
		watch(inst)
	end
	task.spawn(function()
		local runtime = workspace:WaitForChild("Runtime", 60)
		if runtime then
			runtime.DescendantAdded:Connect(function(inst)
				if inst:IsA("Model") and inst:GetAttribute("DeathShow") ~= nil then
					task.defer(fall, inst) -- deferred: its parts arrive with it
				end
			end)
		end
	end)
end

return BossFx
