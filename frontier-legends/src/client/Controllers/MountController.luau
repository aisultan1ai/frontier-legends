-- The first mount, client side (MountService; docs/dev-notes/sessions/I-mount.md). Session I. Optional controller.
-- Input: V on the keyboard (bound here); InputController Action "ToggleMount" (gamepad: hold D-pad Down, C); the
-- touch Mount button (MobileControls, C) calls registry.MountController:Toggle(). Attack, Heavy and skill presses
-- while riding send the dismount at once (the server also dismounts on any combat mark).
-- Riding feel (the server owns the top speed, Mounts.Speed as WalkSpeed; this only ever goes slower):
--   * Humanoid:Move after the default controls (RenderStep Input + 1) with a speed scale that rises over Accel and
--     falls over Decel, and a heading that turns at TurnSlow degrees/s at a walk and TurnFast at full speed. The
--     same for thumbstick, keys and gamepad, since it reads the PlayerModule's move vector.
--   * JumpHeight and MaxSlopeAngle from the data while mounted (no cliff climbing), restored after.
--   * The camera pulls back CameraZoom studs and widens by up to FovAtSpeed degrees (HitFeel's sprint FOV;
--     SprintController stands aside while the character attribute Mounted is set).
--   * Every visible mount (anyone's): dust at the feet by speed and Hoof steps at the stride rate.
-- Notify "Mount": Calling { Time } shows a caption and the call sound; Granted { Kind } the welcome line.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Net = require(Shared:WaitForChild("Net"))
local Definitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions")) :: any
local HitFeel = require(script.Parent:WaitForChild("HitFeel")) :: any

local MountsModule = Data:FindFirstChild("Mounts")
local Mounts: any = if MountsModule and MountsModule:IsA("ModuleScript") then require(MountsModule) else nil

local player = Players.LocalPlayer

local DISMOUNT_ACTIONS = {
	Attack = true,
	Heavy = true,
	Skill1 = true,
	Skill2 = true,
	Skill3 = true,
	Skill4 = true,
	Dodge = true,
	BlockStart = true,
}
local HOOF_RANGE = 90 -- studs: hoof steps and dust beyond this are skipped
local DUST_COLOR = Color3.fromRGB(196, 184, 160)

local MountController = {}

local registry: { [string]: any } = {}
local controls: any = nil
local riding = false
local speedScale = 0 -- 0..1 of the server's WalkSpeed
local heading = Vector3.new(0, 0, -1)
local saved: { [string]: any } = {}
local fovShown = false

type Visual = { Dust: ParticleEmitter?, StepAt: number, Model: Model }
local visuals: { [Model]: Visual } = {}

local function tuning(name: string, default: number): number
	local value = if Mounts then Mounts[name] else nil
	return if type(value) == "number" then value else default
end

local function send(on: boolean)
	if Definitions.MountToggle then
		Net.send("MountToggle", on)
	end
end

local function toasts(): any
	local ui = registry.UIController
	return ui and ui.Toasts
end

local function caption(text: string)
	local t = toasts()
	if t and type(t.Hint) == "function" then
		t:Hint(text)
	end
end

local function line(text: string)
	local t = toasts()
	if t and type(t.Message) == "function" then
		t:Message(text)
	end
end

local function sound(name: string, at: any)
	local sounds = registry.SoundController
	if sounds and type(sounds.Play) == "function" then
		pcall(sounds.Play, sounds, name, at)
	end
end

local function isMounted(): boolean
	local character = player.Character
	local id = character and character:GetAttribute("Mounted")
	return type(id) == "string" and id ~= ""
end

-- Toggle -------------------------------------------------------------------------------------------------------------

function MountController:Toggle()
	if isMounted() then
		send(false)
	elseif player:GetAttribute("MountReady") == true then
		send(true)
	end
end

-- Steering -----------------------------------------------------------------------------------------------------------

local function getControls(): any
	if controls then
		return controls
	end
	local scripts = player:FindFirstChildOfClass("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if module and module:IsA("ModuleScript") then
		local ok, playerModule = pcall(require, module)
		if ok and type(playerModule) == "table" and type(playerModule.GetControls) == "function" then
			controls = playerModule:GetControls()
		end
	end
	return controls
end

-- The player's wanted direction on the ground (world space, length 0..1).
local function wantedMove(): Vector3
	local c = getControls()
	local camera = workspace.CurrentCamera
	if not c or type(c.GetMoveVector) ~= "function" or not camera then
		return Vector3.zero
	end
	local move: Vector3 = c:GetMoveVector()
	if move.Magnitude < 1e-3 then
		return Vector3.zero
	end
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 1e-3 then
		forward = Vector3.new(0, 0, -1)
	end
	forward = forward.Unit
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local world = forward * -move.Z + right * move.X
	return if world.Magnitude > 1 then world.Unit else world
end

local function rotateToward(from: Vector3, to: Vector3, maxRadians: number): Vector3
	local angleFrom = math.atan2(from.X, from.Z)
	local angleTo = math.atan2(to.X, to.Z)
	local delta = (angleTo - angleFrom + math.pi) % (2 * math.pi) - math.pi
	local step = math.clamp(delta, -maxRadians, maxRadians)
	local angle = angleFrom + step
	return Vector3.new(math.sin(angle), 0, math.cos(angle))
end

local function steer(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local want = wantedMove()
	local target = want.Magnitude
	if target > speedScale then
		speedScale = math.min(target, speedScale + dt / math.max(0.05, tuning("Accel", 1.2)))
	else
		speedScale = math.max(target, speedScale - dt / math.max(0.05, tuning("Decel", 0.6)))
	end
	if target > 1e-3 then
		local turn = tuning("TurnSlow", 540) + (tuning("TurnFast", 150) - tuning("TurnSlow", 540)) * speedScale
		heading = rotateToward(heading, want.Unit, math.rad(turn) * dt)
	end
	-- After the default controls: this Move wins the frame.
	humanoid:Move(heading * speedScale, false)
	if fovShown or speedScale > 0.01 then
		fovShown = true
		HitFeel.StepSprintFov(tuning("FovAtSpeed", 4) * speedScale, dt)
	end
end

-- Pulls the camera out (positive) or in by `studs`: the minimum (or maximum) zoom pushes it, then lets go. The
-- player's own limits are saved once per nudge run and always restored, even when nudges overlap.
local zoomBase: { Min: number, Max: number }? = nil
local zoomToken = 0
local function nudgeZoom(studs: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not zoomBase then
		zoomBase = { Min = player.CameraMinZoomDistance, Max = player.CameraMaxZoomDistance }
	end
	local base = zoomBase :: { Min: number, Max: number }
	player.CameraMinZoomDistance = base.Min
	player.CameraMaxZoomDistance = base.Max
	local current = (camera.CFrame.Position - camera.Focus.Position).Magnitude
	local goal = math.clamp(current + studs, base.Min, base.Max)
	if studs > 0 then
		player.CameraMinZoomDistance = goal
	else
		player.CameraMaxZoomDistance = goal
	end
	zoomToken += 1
	local token = zoomToken
	task.delay(0.1, function()
		if token == zoomToken and zoomBase then
			player.CameraMinZoomDistance = zoomBase.Min
			player.CameraMaxZoomDistance = zoomBase.Max
			zoomBase = nil
		end
	end)
end

local function startRiding()
	if riding then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	riding = true
	speedScale = 0
	local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	heading = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	saved = {
		Humanoid = humanoid,
		UseJumpPower = humanoid.UseJumpPower,
		JumpHeight = humanoid.JumpHeight,
		MaxSlopeAngle = humanoid.MaxSlopeAngle,
	}
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = tuning("JumpHeight", 9)
	humanoid.MaxSlopeAngle = tuning("MaxSlope", 40)
	RunService:BindToRenderStep("MountSteer", Enum.RenderPriority.Input.Value + 1, steer)
	nudgeZoom(tuning("CameraZoom", 4))
end

local function stopRiding()
	if not riding then
		return
	end
	riding = false
	RunService:UnbindFromRenderStep("MountSteer")
	local humanoid = saved.Humanoid
	-- Put back only what still holds our values: a root (JumpHeight 0 from the server) must stay.
	if humanoid and humanoid.Parent ~= nil then
		if not humanoid.UseJumpPower and math.abs(humanoid.JumpHeight - tuning("JumpHeight", 9)) < 0.01 then
			humanoid.UseJumpPower = saved.UseJumpPower
			humanoid.JumpHeight = saved.JumpHeight
		end
		if math.abs(humanoid.MaxSlopeAngle - tuning("MaxSlope", 40)) < 0.01 then
			humanoid.MaxSlopeAngle = saved.MaxSlopeAngle
		end
	end
	saved = {}
	speedScale = 0
	nudgeZoom(-tuning("CameraZoom", 4))
	fovShown = false -- SprintController eases the view back once Mounted is cleared
end

local function watchCharacter(character: Model)
	stopRiding()
	local function apply()
		if character:GetAttribute("Mounted") ~= nil then
			startRiding()
		else
			stopRiding()
		end
	end
	character:GetAttributeChangedSignal("Mounted"):Connect(apply)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 15)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.StateChanged:Connect(function(_, new)
				if new == Enum.HumanoidStateType.Swimming and isMounted() then
					send(false)
				end
			end)
		end
	end)
	apply()
end

-- Dust and hooves for every mount nearby -----------------------------------------------------------------------------

local function visualFor(model: Model): Visual
	local visual = visuals[model]
	if visual then
		return visual
	end
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	local dust: ParticleEmitter? = nil
	if body then
		local holder = Instance.new("Attachment")
		holder.Name = "MountDust"
		local box, size = model:GetBoundingBox()
		holder.Parent = body -- first: WorldPosition only means world space once parented
		holder.WorldPosition = Vector3.new(body.Position.X, box.Position.Y - size.Y / 2, body.Position.Z)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(DUST_COLOR)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
		emitter.Lifetime = NumberRange.new(0.5, 0.9)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(60, 20)
		emitter.Rate = 0
		emitter.LightEmission = 0
		emitter.Parent = holder
		dust = emitter
	end
	local fresh: Visual = { Dust = dust, StepAt = 0, Model = model }
	visuals[model] = fresh
	return fresh
end

local function stepVisuals()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local kinds = Mounts and Mounts.Kinds or {}
	local now = os.clock()
	local seen: { [Model]: boolean } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local mount = character and character:FindFirstChild("Mount")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if mount and mount:IsA("Model") and root and root:IsA("BasePart") then
			seen[mount] = true
			local near = (root.Position - eye).Magnitude <= HOOF_RANGE
			local visual = visualFor(mount)
			local velocity = root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			-- FloorMaterial is only computed where the humanoid is simulated, so judge other riders by vertical speed.
			local grounded = if other == player
				then (function()
					local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
					return humanoid ~= nil and humanoid.FloorMaterial ~= Enum.Material.Air
				end)()
				else math.abs(velocity.Y) < 6
			if visual.Dust then
				visual.Dust.Rate = if near and grounded and speed > 8 then speed * 0.8 else 0
			end
			if near and grounded and speed > 4 then
				local kind = kinds[tostring(mount:GetAttribute("MountKind"))]
				local stride = if type(kind) == "table" and type(kind.Stride) == "number" then kind.Stride else 9
				-- Two steps per stride (fore pair, hind pair).
				local gap = stride / 2 / math.max(speed, 1)
				if now >= visual.StepAt then
					visual.StepAt = now + gap
					sound("Hoof", root.Position - Vector3.new(0, 3, 0))
				end
			end
		end
	end
	for model in visuals do
		if not seen[model] then
			visuals[model] = nil
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------------------------------------

function MountController:Init(reg: { [string]: any })
	registry = reg
end

function MountController:Start()
	if not Mounts then
		return -- Data/Mounts has not landed yet
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.V then
			MountController:Toggle()
		end
	end)
	local input = registry.InputController
	if input and input.Action then
		input.Action:Connect(function(name: string)
			if name == "ToggleMount" then
				MountController:Toggle()
			elseif DISMOUNT_ACTIONS[name] and isMounted() then
				send(false)
			end
		end)
	end
	Net.listen("Notify", function(kind, payload)
		if kind ~= "Mount" or typeof(payload) ~= "table" then
			return
		end
		if payload.Event == "Calling" then
			caption("Calling your mount...")
			sound("MountCall", nil)
		elseif payload.Event == "Granted" then
			local kinds = Mounts.Kinds or {}
			local kindDef = kinds[tostring(payload.Kind)]
			local name = if type(kindDef) == "table" and type(kindDef.Name) == "string" then kindDef.Name else "mount"
			if payload.Ready == true then
				local how = if UserInputService.TouchEnabled then "the mount button" else "V"
				line(("Your %s is ready! Press %s to ride."):format(name, how))
			else
				line(("Your %s is yours! It will be ready to ride soon."):format(name))
			end
		end
	end)
	if player.Character then
		watchCharacter(player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 1 / 30 then
			accumulator = 0
			stepVisuals()
		end
	end)
end

return MountController
