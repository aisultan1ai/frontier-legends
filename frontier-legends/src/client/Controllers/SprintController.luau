-- Sprint, client side (C). The server (CharacterService, session A) owns the speed: this only sends the player's
-- intent with Net "Sprint"(on) and shows the result, read from the replicated Player attribute Sprinting.
-- Owner rule: sprint works in combat too (a losing player can run away); an attack, cast, dodge or block pauses it
-- while it plays (server: CharacterService:SuppressSprint from CombatService) and holding resumes it.
--
-- Input:
--   PC: roll-into-run: Shift dodges at once (InputController, unchanged) and, still held after ROLL_HOLD, runs on
--       until released; double-tap W (sprints while W stays down); hold Left Ctrl to run without rolling.
--       Roblox's shift-lock moved to Right Ctrl (InputController).
--   Gamepad: click the left stick (L3) to toggle.
--   Touch: the Sprint toggle above the thumbstick (MobileControls) calls SprintController.Toggle().
-- Look: while Sprinting, moving, on the ground and not mid-action: the camera widens by SPRINT_FOV degrees (through
-- HitFeel, so hit kicks still spring back to the right place) and a few dust puffs kick up at the feet.
-- While riding (character attribute Mounted) both are left alone: MountController drives the same FOV hook.
-- Until the Sprint remote exists (A adds it), sends fail quietly and nothing changes.
-- Started from InputController:Start (ClientBootstrap is frozen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local HitFeel = require(script.Parent:WaitForChild("HitFeel"))

local DOUBLE_TAP = 0.3 -- seconds between two W presses
local ROLL_HOLD = 0.35 -- seconds Shift must stay down after its dodge before the run starts
local SPRINT_FOV = 5 -- degrees
local ACTION_PAUSE = 0.6 -- seconds an attack, skill or dodge pauses the look locally (the server decides the speed)
local PAUSING_ACTIONS = {
	Attack = true,
	Heavy = true,
	Dodge = true,
	Skill1 = true,
	Skill2 = true,
	Skill3 = true,
	Skill4 = true,
}
local DUST_COLOR = Color3.fromRGB(196, 184, 160)

local SprintController = {}

-- (wanted: boolean) when the player's intent changes; the mobile button listens.
SprintController.Changed = Signal.new()

local player = Players.LocalPlayer
local started = false
local ctrlHeld = false
local wLatched = false
local shiftRun = false
local shiftToken = 0
local toggled = false
local lastW = -math.huge
local sent = false
local pausedUntil = 0
local blocking = false
local dust: ParticleEmitter? = nil

local function wanted(): boolean
	return ctrlHeld or wLatched or shiftRun or toggled
end

local function sync(force: boolean?)
	local want = wanted()
	if want == sent and not force then
		return
	end
	sent = want
	pcall(Net.send, "Sprint", want)
	SprintController.Changed:Fire(want)
end

function SprintController.IsWanted(): boolean
	return wanted()
end

function SprintController.Toggle()
	toggled = not toggled
	sync()
end

-- A few dust puffs behind the feet; Enabled follows the look.
local function makeDust(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not (root and root:IsA("BasePart")) then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "SprintDust"
	attachment.Position = Vector3.new(0, -2.8, 0.6)
	attachment.Parent = root
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "SprintDust"
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.EmissionDirection = Enum.NormalId.Back
	emitter.Rate = 10
	emitter.Lifetime = NumberRange.new(0.45, 0.8)
	emitter.Speed = NumberRange.new(2, 4)
	emitter.SpreadAngle = Vector2.new(50, 20)
	emitter.Acceleration = Vector3.new(0, 2, 0)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	emitter.Color = ColorSequence.new(DUST_COLOR)
	emitter.LightInfluence = 1
	emitter.Enabled = false
	emitter.Parent = attachment
	dust = emitter
end

local function showing(): boolean
	if player:GetAttribute("Sprinting") ~= true or blocking or os.clock() < pausedUntil then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	return humanoid.MoveDirection.Magnitude > 0.1 and humanoid.FloorMaterial ~= Enum.Material.Air
end

function SprintController.Start(inputController: any?)
	if started then
		return
	end
	started = true

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed and UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftControl then
			ctrlHeld = true
			sync()
		elseif key == Enum.KeyCode.W and not gameProcessed then
			local now = os.clock()
			if now - lastW <= DOUBLE_TAP then
				wLatched = true
				sync()
			end
			lastW = now
		elseif (key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift) and not gameProcessed then
			-- The dodge itself fires from InputController; keep holding to run on after it.
			shiftToken += 1
			local token = shiftToken
			task.delay(ROLL_HOLD, function()
				if shiftToken == token and UserInputService:IsKeyDown(key) then
					shiftRun = true
					sync()
				end
			end)
		elseif key == Enum.KeyCode.ButtonL3 then
			SprintController.Toggle()
		end
	end)
	-- Releases count even when the UI processed them, so a sprint never sticks.
	UserInputService.InputEnded:Connect(function(input)
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftControl then
			ctrlHeld = false
			sync()
		elseif key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift then
			shiftToken += 1
			if shiftRun then
				shiftRun = false
				sync()
			end
		elseif key == Enum.KeyCode.W and wLatched then
			wLatched = false
			sync()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		ctrlHeld, wLatched, shiftRun = false, false, false
		shiftToken += 1
		sync()
	end)

	if inputController and inputController.Action then
		inputController.Action:Connect(function(name: string)
			if PAUSING_ACTIONS[name] then
				pausedUntil = os.clock() + ACTION_PAUSE
			elseif name == "BlockStart" then
				blocking = true
			elseif name == "BlockEnd" then
				blocking = false
			end
		end)
	end

	-- The server clears the intent on death; say it again for the new character.
	player.CharacterAdded:Connect(function(character)
		dust = nil
		blocking = false
		task.spawn(makeDust, character)
		task.delay(1, function()
			if wanted() then
				sync(true)
			end
		end)
	end)
	if player.Character then
		task.spawn(makeDust, player.Character)
	end

	RunService.Heartbeat:Connect(function(dt)
		local character = player.Character
		local mounted = character ~= nil and character:GetAttribute("Mounted") ~= nil
		local on = not mounted and showing()
		if not mounted then
			HitFeel.StepSprintFov(if on then SPRINT_FOV else 0, dt)
		end
		local emitter = dust
		if emitter and emitter.Enabled ~= on then
			emitter.Enabled = on
		end
	end)
end

return SprintController
