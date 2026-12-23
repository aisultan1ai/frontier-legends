-- Turns InputController actions into Net.send("Action", action, aimDir, seq) with instant local feedback,
-- fully per weapon school (Data/Weapons, Data/Skills): combo timings, Heavy hold and charge (Bow slows while
-- charging), dodge cost, dash skills (Shadow Dash ends behind the target), the Smoke speed buff, local projectile
-- visuals for your own shots, ranged aiming and target lock, and the player slow from monsters
-- (attributes SlowAmount / SlowUntil, server time). Also sends UseItem (healing potion) and SwapWeapon.
-- The server stays authoritative: a Correction resets the prediction.
--
-- Aiming:
--   Melee: the locked target, else aim assist (nearest monster within 30 degrees and 10 studs), else the camera
--   look (on phones the stick direction while moving). Flattened.
--   Ranged: the locked target; else the mouse's world point (mouse and keyboard) or the camera centre
--   (gamepad and touch, with aim assist inside the school's range). Vertical part clamped to
--   Balance.Projectile.VerticalAim; origin = root + 1.5 up (same as the server).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Items = require(Data:WaitForChild("Items"))
local Origins = require(Data:WaitForChild("Origins"))
local Skills = require(Data:WaitForChild("Skills"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Targeting = require(script.Parent:WaitForChild("Targeting"))

local player = Players.LocalPlayer

local AIM_ASSIST_RANGE = 10 -- studs, melee
local MAX_SEQ = 2 ^ 31
local DEFAULT_SCHOOL = "Sword"
local NET_SLACK = 0.05 -- local timers wait a little longer than the server's, so jitter does not cause rejections
local SKILL_COUNT = 4
local POTION_ID = "potion_health_small"
local POTION_CONFIRM_TIME = 1.5 -- seconds to see the potion stack shrink before the predicted cooldown is dropped
local PROJECTILE_HEIGHT = 1.5 -- projectile origin above the root (contract)
local MOUSE_RAY_LENGTH = 1000
local SHADOW_BEHIND = 3 -- studs past the target where Shadow Dash ends
local SHADOW_SEARCH_COS = math.cos(math.rad(45))
local DASH_SLACK = 3 -- extra studs a dash may cover (the server accepts Distance + 4)

local CombatController = {}

CombatController.Rejected = Signal.new() -- (action, reason) from a local check or a server Correction
CombatController.Performed = Signal.new() -- (action) after an action was sent

local Effects = nil

local seq = 0
local cooldowns: { [number]: { Start: number, Total: number } } = {}
local nextAttackAt = 0
local busyUntil = 0
local dodgeReadyAt = 0
local comboIndex = 0
local comboExpires = 0
local blocking = false
local lastAim = Vector3.new(0, 0, -1)
local activeDash: Instance? = nil
local dashToken = 0
local healReadyAt = 0
local healTotal = 0
local potionPending: { SentAt: number, Count: number }? = nil

-- Movement speed: base WalkSpeed times the active multipliers (Bow charge, Smoke).
local speedBase: number? = nil
local speedWritten: number? = nil
local chargeSlow: number? = nil
local smokeUntil = 0 -- os.clock()
local smokeBonus = 0
local veilUntil = 0 -- server time: a SmokeUntil up to here comes from Moonveil, which hides but gives no speed
local originPredicted = 0 -- os.clock() the Origin action is ready, until the server's OriginReadyAt arrives
local chargeVisual: any = nil

-- Helpers --------------------------------------------------------------------

local function getAlive(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character or character.Parent == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root :: BasePart
end

-- Horizontal unit vector, or nil when the vector is (almost) vertical or zero.
local function flat(v: Vector3): Vector3?
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then
		return nil
	end
	return f.Unit
end

-- Unit vector with |Y| <= Balance.Projectile.VerticalAim; `fallback` gives the heading if `v` is vertical.
local function clampVertical(v: Vector3, fallback: Vector3): Vector3
	local limit = Balance.Projectile.VerticalAim or 0.6
	local unit = if v.Magnitude > 1e-3 then v.Unit else fallback
	local y = math.clamp(unit.Y, -limit, limit)
	local heading = flat(unit) or flat(fallback) or Vector3.new(0, 0, -1)
	local horizontal = math.sqrt(math.max(0, 1 - y * y))
	return Vector3.new(heading.X * horizontal, y, heading.Z * horizontal)
end

local function hasResource(resource: string, cost: number?): boolean
	if not cost or cost <= 0 then
		return true
	end
	local value = player:GetAttribute(resource)
	if typeof(value) ~= "number" then
		return true -- not known yet: let the server decide
	end
	return value >= cost
end

-- Bow-type aim (a Heavy with AimSpeed): the server pauses sprint from AimStart until the Heavy fires or AimEnd
-- (B, CombatService -> CharacterService:SuppressSprint), so aim-walking is never faster than walking.
local aimHeld = false

local function nextSeq(): number
	seq += 1
	if seq >= MAX_SEQ then
		seq = 1
	end
	return seq
end

local function sendAim(name: string, aimDir: Vector3)
	Net.send("Action", name, aimDir, nextSeq())
end

local function send(action: string, aimDir: Vector3)
	if aimHeld then
		aimHeld = false
		-- An early release fires a normal Attack: close the aim hold first so it cannot clear the Attack's own pause.
		-- A Heavy clears the hold on the server by itself.
		if action ~= "Heavy" then
			sendAim("AimEnd", aimDir)
		end
	end
	Net.send("Action", action, aimDir, nextSeq())
	CombatController.Performed:Fire(action)
end

local function isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- True when the player is using mouse and keyboard right now.
local function usingMouse(): boolean
	if not UserInputService.MouseEnabled then
		return false
	end
	local last = UserInputService:GetLastInputType()
	return last == Enum.UserInputType.Keyboard
		or last == Enum.UserInputType.MouseMovement
		or last == Enum.UserInputType.MouseButton1
		or last == Enum.UserInputType.MouseButton2
		or last == Enum.UserInputType.MouseButton3
		or last == Enum.UserInputType.MouseWheel
end

-- Raycast params that see the world and monsters, not players, characters or local effects.
local function aimParams(): RaycastParams
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local effects = workspace:FindFirstChild("ClientEffects")
	if effects then
		table.insert(exclude, effects)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	return params
end

-- World only: also leaves out monsters (for dash wall checks).
local function worldParams(): RaycastParams
	local params = aimParams()
	local exclude = params.FilterDescendantsInstances
	for _, monster in CollectionService:GetTagged("Monster") do
		table.insert(exclude, monster)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

-- Point the camera ray through a viewport position hits (or a far point along it).
local function viewportPoint(x: number, y: number): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ViewportPointToRay(x, y)
	local result = workspace:Raycast(ray.Origin, ray.Direction * MOUSE_RAY_LENGTH, aimParams())
	return if result then result.Position else ray.Origin + ray.Direction * MOUSE_RAY_LENGTH
end

-- Direction the player means for melee: on phones the stick direction while moving, otherwise the camera look.
local function baseDirection(humanoid: Humanoid, root: BasePart): Vector3
	if isTouchOnly() then
		local move = flat(humanoid.MoveDirection)
		if move then
			return move
		end
	end
	local camera = workspace.CurrentCamera
	local look = if camera then flat(camera.CFrame.LookVector) else nil
	return look or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
end

local function assistCos(): number
	local targeting = (Balance :: any).Targeting
	local degrees = if targeting and targeting.AssistAngle then targeting.AssistAngle else 30
	return math.cos(math.rad(degrees))
end

-- On touch the first attack locks the nearest monster in view (GDD 5.1).
local function autoLock(root: BasePart)
	if isTouchOnly() and not Targeting.get(root.Position) then
		Targeting.acquire(root.Position)
	end
end

local function meleeAim(humanoid: Humanoid, root: BasePart): Vector3
	local target = Targeting.get(root.Position)
	local point = if target then Targeting.aimPoint(target) else nil
	local aim = if point then flat(point - root.Position) else nil
	if not aim then
		local base = baseDirection(humanoid, root)
		local _, assist = Targeting.nearestInCone(root.Position, base, AIM_ASSIST_RANGE, assistCos())
		aim = assist or base
	end
	lastAim = aim :: Vector3
	return aim :: Vector3
end

local function rangedAim(humanoid: Humanoid, root: BasePart, range: number): Vector3
	local origin = root.Position + Vector3.new(0, PROJECTILE_HEIGHT, 0)
	local fallback = flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	local target = Targeting.get(root.Position)
	local point = if target then Targeting.aimPoint(target) else nil
	if not point then
		if usingMouse() then
			-- GetMouseLocation and ViewportPointToRay both use full-viewport pixels (top bar included).
			local mouse = UserInputService:GetMouseLocation()
			point = viewportPoint(mouse.X, mouse.Y)
		else
			local camera = workspace.CurrentCamera
			if camera then
				local size = camera.ViewportSize
				point = viewportPoint(size.X / 2, size.Y / 2)
			end
			-- Aim assist inside the school's range around the camera heading (or the stick on phones).
			local heading = if point then flat(point - origin) else nil
			heading = heading or baseDirection(humanoid, root)
			local assisted = Targeting.nearestInCone(origin, heading :: Vector3, range, assistCos())
			local assistPoint = if assisted then Targeting.aimPoint(assisted) else nil
			if assistPoint then
				point = assistPoint
			end
		end
	end
	local aim = if point then clampVertical(point - origin, fallback) else clampVertical(baseDirection(humanoid, root), fallback)
	lastAim = flat(aim) or lastAim
	return aim
end

local function face(root: BasePart, direction: Vector3)
	local heading = flat(direction)
	if not heading then
		return
	end
	local position = root.Position
	root.CFrame = CFrame.lookAt(position, position + heading)
end

-- Local dash with a LinearVelocity in Plane mode (gravity untouched): `distance` studs over `duration`.
local function velocityDash(root: BasePart, direction: Vector3, distance: number, duration: number)
	if activeDash then
		activeDash:Destroy()
		activeDash = nil
	end
	dashToken += 1
	local speed = distance / math.max(duration, 0.05)

	local attachment = Instance.new("Attachment")
	attachment.Name = "DodgeAttachment"
	local mover = Instance.new("LinearVelocity")
	mover.Name = "DodgeVelocity"
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	mover.PrimaryTangentAxis = Vector3.xAxis
	mover.SecondaryTangentAxis = Vector3.zAxis
	mover.PlaneVelocity = Vector2.new(direction.X, direction.Z) * speed
	mover.MaxForce = math.huge
	mover.Parent = attachment
	attachment.Parent = root
	activeDash = attachment

	task.delay(duration, function()
		attachment:Destroy()
		if activeDash == attachment then
			activeDash = nil
		end
	end)
end

-- Shadow Dash: slides the root through monsters to `goal` (world geometry still stops it), then faces `lookAt`.
local function phaseDash(root: BasePart, goal: Vector3, duration: number, lookAt: Vector3?)
	if activeDash then
		activeDash:Destroy()
		activeDash = nil
	end
	dashToken += 1
	local token = dashToken
	local start = root.Position
	local startTime = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function()
		local alive = root.Parent ~= nil and token == dashToken
		local t = if alive then math.clamp((os.clock() - startTime) / math.max(duration, 0.05), 0, 1) else 1
		if alive then
			local position = start:Lerp(goal, t)
			-- Keep the current height so slopes and gravity still work.
			position = Vector3.new(position.X, root.Position.Y, position.Z)
			local heading = flat(goal - start) or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
			if t >= 1 and lookAt then
				heading = flat(lookAt - position) or heading
			end
			root.CFrame = CFrame.lookAt(position, position + heading)
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end
		if t >= 1 and connection then
			connection:Disconnect()
			connection = nil
		end
	end)
end

-- Furthest point toward `goal` before world geometry (keeps 1.5 studs off walls).
local function clearPath(from: Vector3, goal: Vector3): Vector3
	local offset = goal - from
	if offset.Magnitude < 0.1 then
		return goal
	end
	local result = workspace:Raycast(from, offset, worldParams())
	if not result then
		return goal
	end
	local back = math.max(0, (result.Position - from).Magnitude - 1.5)
	return from + offset.Unit * back
end

local function reject(action: string, reason: string)
	CombatController.Rejected:Fire(action, reason)
end

-- Public helpers (also used by the UI) ----------------------------------------

-- Weapon school of the equipped Primary weapon ("Sword" until the profile says otherwise).
function CombatController:GetSchool(): string
	local state = self._state
	local data = state and state.Data
	if typeof(data) ~= "table" then
		return DEFAULT_SCHOOL
	end
	local loadout = data.Loadout
	local inventory = data.Inventory
	local guid = typeof(loadout) == "table" and loadout.Primary or nil
	local items = typeof(inventory) == "table" and inventory.Items or nil
	local item = if guid and typeof(items) == "table" then items[guid] else nil
	local def = if typeof(item) == "table" then Weapons.Items[item.Id] else nil
	if def and Weapons.Schools[def.School] then
		return def.School
	end
	return DEFAULT_SCHOOL
end

function CombatController:GetSchoolDef(): any
	return Weapons.Schools[self:GetSchool()] or Weapons.Schools[DEFAULT_SCHOOL]
end

-- True for schools whose basic attack is a projectile (Bow, Staff): their Heavy is a charge.
function CombatController:IsChargeSchool(): boolean
	local school = self:GetSchoolDef()
	return school.Attack ~= nil and school.Attack.Kind == "Projectile"
end

-- Seconds the attack input is held for a Heavy with the equipped school.
function CombatController:GetHeavyHoldTime(): number
	local school = self:GetSchoolDef()
	local heavy = school.Heavy
	return if heavy and heavy.HoldTime then heavy.HoldTime else 0.6
end

-- Skill definition in a slot, whether the player's mastery unlocks it, and the mastery level it needs.
function CombatController:GetSkill(slot: number): (any, boolean, number)
	local school = self:GetSchool()
	local list = (Skills :: any)[school]
	local def = if list then list[slot] else nil
	if not def then
		return nil, false, 0
	end
	local required = def.Mastery or 1
	local level = if self._state then self._state:GetMasteryLevel(school) else 1
	return def, level >= required, required
end

-- Predicted cooldown of a skill slot: (remaining seconds, total seconds).
function CombatController:GetCooldown(slot: number): (number, number)
	local entry = cooldowns[slot]
	if entry then
		local remaining = entry.Total - (os.clock() - entry.Start)
		if remaining > 0 then
			return remaining, entry.Total
		end
		cooldowns[slot] = nil
	end
	local def = self:GetSkill(slot)
	return 0, if def and def.Cooldown then def.Cooldown else 0
end

-- The hero's bloodline and its active (Data/Origins), or nil before the Awakening.
function CombatController:GetOrigin(): (string?, any)
	local origin = self._state and self._state:Get("Origin")
	local id = if typeof(origin) == "table" then origin.Id else nil
	local def = if typeof(id) == "string" then (Origins :: any).List[id] else nil
	if not def or not def.Active then
		return nil, nil
	end
	return id, def.Active
end

-- Cooldown of the Origin action: (remaining seconds, total seconds). The server's OriginReadyAt is the truth.
function CombatController:GetOriginCooldown(): (number, number)
	local _, active = self:GetOrigin()
	local total = if active then active.Cooldown or 0 else 0
	local readyAt = player:GetAttribute("OriginReadyAt")
	local remaining = if typeof(readyAt) == "number" then readyAt - workspace:GetServerTimeNow() else 0
	return math.clamp(math.max(remaining, originPredicted - os.clock()), 0, math.max(total, 0)), total
end

function CombatController:IsBlocking(): boolean
	return blocking
end

-- Locked monster (or nil).
function CombatController:GetLockedTarget(): Model?
	local _, _, root = getAlive()
	return Targeting.get(if root then root.Position else nil)
end

-- Movement speed -------------------------------------------------------------------

-- Active player slow from a monster (cave spider webs): (amount 0..1, seconds left), or (0, 0).
function CombatController:GetSlow(): (number, number)
	local untilTime = player:GetAttribute("SlowUntil")
	local amount = player:GetAttribute("SlowAmount")
	if typeof(untilTime) ~= "number" or typeof(amount) ~= "number" then
		return 0, 0
	end
	local remaining = untilTime - workspace:GetServerTimeNow()
	if remaining <= 0 or amount <= 0 then
		return 0, 0
	end
	return math.clamp(amount, 0, 0.95), remaining
end

local function speedMultiplier(): number
	local multiplier = 1
	local slow = CombatController:GetSlow()
	if slow > 0 then
		multiplier *= 1 - slow
	end
	if chargeSlow then
		multiplier *= chargeSlow
	end
	local serverSmoke = player:GetAttribute("SmokeUntil")
	local smokeActive = os.clock() < smokeUntil
		or (typeof(serverSmoke) == "number" and serverSmoke > math.max(workspace:GetServerTimeNow(), veilUntil))
	if smokeActive and smokeBonus > 0 then
		multiplier *= 1 + smokeBonus
	end
	return multiplier
end

local function updateSpeed()
	local _, humanoid = getAlive()
	if not humanoid then
		return
	end
	if speedBase == nil then
		speedBase = humanoid.WalkSpeed
	end
	local target = (speedBase :: number) * speedMultiplier()
	if math.abs(humanoid.WalkSpeed - target) > 1e-3 then
		speedWritten = target
		humanoid.WalkSpeed = target
	end
end

local function bindSpeed(character: Model)
	speedBase = nil
	speedWritten = nil
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 15)
		if not humanoid or not humanoid:IsA("Humanoid") or player.Character ~= character then
			return
		end
		speedBase = humanoid.WalkSpeed
		-- A WalkSpeed written by anything else (the server, a swap) becomes the new base; the next Heartbeat
		-- applies the active multipliers on top of it.
		humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
			local value = humanoid.WalkSpeed
			if speedWritten == nil or math.abs(value - speedWritten) > 1e-3 then
				speedBase = value
			end
		end)
	end)
end

-- Charge (Bow, Staff) -----------------------------------------------------------------

function CombatController:_onCharge(state: string, holdTime: number?, isCharge: boolean?)
	if state == "Start" then
		if not isCharge then
			return
		end
		local character = getAlive()
		if not character then
			return
		end
		local school = self:GetSchoolDef()
		local heavy = school.Heavy
		chargeSlow = if heavy and heavy.AimSpeed then heavy.AimSpeed else nil
		if chargeVisual then
			chargeVisual:Stop()
		end
		chargeVisual = Effects:ChargeRing(character, holdTime or self:GetHeavyHoldTime(), self:GetSchool())
		updateSpeed()
		if chargeSlow and not aimHeld then
			aimHeld = true
			local root = character:FindFirstChild("HumanoidRootPart")
			local aim = if root and root:IsA("BasePart") then flat(root.CFrame.LookVector) or lastAim else lastAim
			sendAim("AimStart", aim)
		end
	elseif state == "Full" then
		if chargeVisual then
			chargeVisual:Full()
		end
	elseif state == "End" then
		if chargeVisual then
			chargeVisual:Stop()
			chargeVisual = nil
		end
		if chargeSlow then
			chargeSlow = nil
			updateSpeed()
		end
		-- Released or interrupted without a shot sent (yet): close the hold. If the shot follows, send() skips it.
		if aimHeld then
			aimHeld = false
			sendAim("AimEnd", lastAim)
		end
	end
end

-- Projectiles ----------------------------------------------------------------------

-- Draws your own shot(s) at release time. Speed and range come from the school's basic attack.
local function fireLocal(
	kind: string?,
	aim: Vector3,
	delay: number,
	count: number?,
	spread: number?,
	reach: number?
)
	if not kind then
		return
	end
	local school = CombatController:GetSchoolDef()
	local attack = school.Attack or {}
	local speed = attack.Speed or 100
	local range = reach or school.Range or 60
	local n = math.max(1, math.floor(count or 1))
	local spreadRad = math.rad(spread or 0)
	task.delay(delay, function()
		local _, _, root = getAlive()
		if not root then
			return
		end
		local origin = root.Position + Vector3.new(0, PROJECTILE_HEIGHT, 0)
		for i = 1, n do
			local angle = if n > 1 then -spreadRad / 2 + spreadRad * (i - 1) / (n - 1) else 0
			local direction = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(aim)
			Effects:LocalProjectile(kind, origin, direction, speed, range)
		end
	end)
end

-- Actions --------------------------------------------------------------------

function CombatController:_attack()
	local character, humanoid, root = getAlive()
	if not character or not humanoid or not root then
		return
	end
	local now = os.clock()
	if now < busyUntil or now < nextAttackAt then
		return -- the server would answer Busy/Cooldown; stay quiet instead of spamming the remote
	end
	local schoolName = self:GetSchool()
	local school = self:GetSchoolDef()
	local comboLength = if school.Combo then #school.Combo else 3
	if school.ComboWindow and school.ComboWindow > 0 and now <= comboExpires and comboIndex < comboLength then
		comboIndex += 1
	else
		comboIndex = 1
	end
	comboExpires = now + (school.ComboWindow or 1)
	nextAttackAt = now + (school.AttackInterval or 0.45) + NET_SLACK

	autoLock(root)
	local ranged = school.Attack and school.Attack.Kind == "Projectile"
	local aim = if ranged then rangedAim(humanoid, root, school.Range or 60) else meleeAim(humanoid, root)
	face(root, aim)
	if ranged then
		fireLocal(school.Attack.Projectile, aim, school.HitDelay or 0)
	else
		Effects:Slash(character, "Attack", comboIndex, schoolName)
	end
	send("Attack", aim)
end

function CombatController:_heavy()
	local character, humanoid, root = getAlive()
	if not character or not humanoid or not root then
		return
	end
	local now = os.clock()
	if now < busyUntil then
		return
	end
	local schoolName = self:GetSchool()
	local school = self:GetSchoolDef()
	local heavy = school.Heavy
	local resource = if heavy and heavy.Resource then heavy.Resource else "Stamina"
	if heavy and not hasResource(resource, heavy.Cost) then
		reject("Heavy", resource)
		return
	end
	busyUntil = now + (if heavy then heavy.Busy or 0 else 0)
	comboIndex = 0
	comboExpires = 0

	autoLock(root)
	local ranged = school.Attack and school.Attack.Kind == "Projectile"
	local aim = if ranged then rangedAim(humanoid, root, school.Range or 60) else meleeAim(humanoid, root)
	face(root, aim)
	if ranged then
		fireLocal(heavy and heavy.Projectile or school.Attack.Projectile, aim, if heavy then heavy.HitDelay or 0 else 0)
	else
		Effects:Slash(character, "Heavy", 1, schoolName)
		if heavy and heavy.Hits and heavy.Hits > 1 then
			for hit = 2, heavy.Hits do
				task.delay((heavy.HitInterval or 0.12) * (hit - 1), function()
					if getAlive() == character then
						Effects:Slash(character, "Heavy", hit, schoolName)
					end
				end)
			end
		end
	end
	send("Heavy", aim)
end

function CombatController:_dodge()
	local character, humanoid, root = getAlive()
	if not character or not humanoid or not root then
		return
	end
	local now = os.clock()
	if now < dodgeReadyAt then
		return
	end
	local school = self:GetSchoolDef()
	if not hasResource("Stamina", school.DodgeCost or Balance.Dodge.Cost) then
		reject("Dodge", "Stamina")
		return
	end
	-- Move direction, or straight back from where the character faces when standing still.
	local direction = flat(humanoid.MoveDirection)
	if not direction then
		local look = flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
		direction = -look
	end
	local dir = direction :: Vector3
	dodgeReadyAt = now + Balance.Dodge.Cooldown + NET_SLACK
	busyUntil = math.min(busyUntil, now) -- a dodge cancels attack recovery (same rule as the server)
	blocking = false
	velocityDash(root, dir, Balance.Dodge.Distance, Balance.Dodge.Duration)
	Effects:Dodge(character)
	send("Dodge", dir)
end

function CombatController:_blockStart()
	local character, humanoid, root = getAlive()
	if not character or not humanoid or not root or blocking then
		return
	end
	if os.clock() < busyUntil then
		return
	end
	blocking = true
	local aim = meleeAim(humanoid, root)
	face(root, aim)
	send("BlockStart", aim)
end

function CombatController:_blockEnd()
	if not blocking then
		return
	end
	blocking = false
	local _, _, root = getAlive()
	local aim = if root then flat(root.CFrame.LookVector) or lastAim else lastAim
	send("BlockEnd", aim)
end

-- Dash skills: Shield Charge runs forward (stops at walls and bodies); Shadow Dash ends behind the target.
local function dashSkill(def: any, character: Model, root: BasePart, aim: Vector3)
	local heading = flat(aim) or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	local distance = def.Distance or 10
	local duration = def.Duration or 0.3
	Effects:DashTrail(character, def.Id, duration)
	if not def.BehindTarget then
		velocityDash(root, heading, distance, duration)
		return
	end
	local start = root.Position
	local target = Targeting.get(start)
	local targetPoint = if target then Targeting.aimPoint(target) else nil
	if not targetPoint or (targetPoint - start).Magnitude > distance + DASH_SLACK - SHADOW_BEHIND then
		local found = Targeting.nearestInCone(start, heading, distance, SHADOW_SEARCH_COS)
		targetPoint = if found then Targeting.aimPoint(found) else nil
	end
	local goal: Vector3
	local lookAt: Vector3? = nil
	if targetPoint then
		local toTarget = flat(targetPoint - start) or heading
		goal = Vector3.new(targetPoint.X, start.Y, targetPoint.Z) + toTarget * SHADOW_BEHIND
		local offset = goal - start
		if offset.Magnitude > distance + DASH_SLACK then
			goal = start + offset.Unit * (distance + DASH_SLACK)
		end
		lookAt = targetPoint
	else
		goal = start + heading * distance
	end
	goal = clearPath(start, goal)
	phaseDash(root, goal, duration, lookAt)
end

function CombatController:_skill(slot: number)
	local action = "Skill" .. slot
	local character, humanoid, root = getAlive()
	if not character or not humanoid or not root then
		return
	end
	local def, unlocked = self:GetSkill(slot)
	if not def then
		reject(action, "Empty")
		return
	end
	if not unlocked then
		reject(action, "Locked")
		return
	end
	if def.Implemented == false then
		reject(action, "NotImplemented")
		return
	end
	local now = os.clock()
	if (self:GetCooldown(slot)) > 0 then
		reject(action, "Cooldown")
		return
	end
	if now < busyUntil then
		return
	end
	local resource = def.Resource or "Stamina"
	if not hasResource(resource, def.Cost) then
		reject(action, resource)
		return
	end
	cooldowns[slot] = { Start = now, Total = (def.Cooldown or 0) + NET_SLACK }
	busyUntil = now + (def.Busy or 0)
	comboIndex = 0
	comboExpires = 0

	local schoolName = self:GetSchool()
	local school = self:GetSchoolDef()
	local kind = def.Kind or "Melee"
	local aim
	if kind == "Projectile" then
		autoLock(root)
		aim = rangedAim(humanoid, root, school.Range or 60)
	elseif kind == "Melee" or kind == "Dash" then
		autoLock(root)
		aim = meleeAim(humanoid, root)
	else
		aim = flat(root.CFrame.LookVector) or lastAim
	end
	face(root, aim)

	if kind == "Melee" then
		local hits = def.Hits or 1
		for hit = 1, hits do
			task.delay((def.HitInterval or 0.12) * (hit - 1), function()
				if getAlive() == character then
					Effects:Slash(character, "Skill", hit, schoolName)
				end
			end)
		end
	elseif kind == "Dash" then
		dashSkill(def, character, root, aim)
	elseif kind == "Projectile" then
		fireLocal(def.Projectile, aim, def.HitDelay or 0, def.Count, def.Spread)
	elseif kind == "Counter" then
		Effects:Aura(character, "Counter", def.Window or 1)
	elseif kind == "Buff" then
		local duration = def.Duration or 5
		if def.SpeedBonus then
			smokeBonus = def.SpeedBonus
			smokeUntil = now + duration
			Effects:Aura(character, "Smoke", duration)
			updateSpeed()
		else
			Effects:Aura(character, "Stance", duration)
		end
	end
	-- Heal: the ring comes from the server's Heal effect.
	send(action, aim)
end

local ORIGIN_CONFIRM = 1.5 -- seconds a predicted Origin cooldown stands without the server's OriginReadyAt

-- The bloodline's active (the 5th button): no cost, its own cooldown, the same for every school. Movement is played
-- here at once (Gust Step = a normal dodge, Blink = a very short slide); everything else is the server's.
function CombatController:_origin()
	local character, humanoid, root = getAlive()
	local _, active = self:GetOrigin()
	if not character or not humanoid or not root or not active then
		return
	end
	if (self:GetOriginCooldown()) > 0 then
		reject("Origin", "Cooldown")
		return
	end
	local kind = active.Kind
	local now = os.clock()
	if kind == "Dodge" or kind == "Dash" then
		local rootUntil = player:GetAttribute("RootUntil")
		if typeof(rootUntil) == "number" and rootUntil > workspace:GetServerTimeNow() then
			reject("Origin", "Rooted")
			return
		end
	end
	if kind ~= "Dodge" and now < busyUntil then
		return
	end

	local aim = flat(root.CFrame.LookVector) or lastAim
	if kind == "Dodge" then
		aim = flat(humanoid.MoveDirection) or -aim
		busyUntil = math.min(busyUntil, now)
		blocking = false
		velocityDash(root, aim, Balance.Dodge.Distance, Balance.Dodge.Duration)
		Effects:Dodge(character)
	elseif kind == "Dash" then
		blocking = false
		aim = flat(meleeAim(humanoid, root)) or aim
		local start = root.Position
		Effects:DashTrail(character, active.Id, active.Duration)
		phaseDash(root, clearPath(start, start + aim * (active.Distance or 10)), active.Duration or 0.05, nil)
	elseif kind == "Projectile" then
		blocking = false
		autoLock(root)
		aim = rangedAim(humanoid, root, active.Range or 30)
		face(root, aim)
		fireLocal(active.Projectile or "Bramble", aim, active.HitDelay or 0, active.Count, nil, active.Range)
	elseif kind == "Buff" and active.DropAggro and not active.SpeedBonus then
		-- The server marks the veil with SmokeUntil, like the Daggers' Smoke, but without its speed.
		veilUntil = workspace:GetServerTimeNow() + (active.Duration or 0) + 0.5
	end
	local predicted = now + (active.Cooldown or 0) + NET_SLACK
	originPredicted = predicted
	task.delay(ORIGIN_CONFIRM, function()
		if originPredicted == predicted then
			originPredicted = 0
		end
	end)
	send("Origin", aim)
end

function CombatController:_targetLock()
	local _, _, root = getAlive()
	if root then
		Targeting.cycle(root.Position)
	end
end

-- Potions and weapon swap ------------------------------------------------------

-- Count of a stack in the replicated inventory (0 while the profile is not loaded).
function CombatController:GetStackCount(id: string): number
	local inventory = self._state and self._state:Get("Inventory")
	local stacks = if typeof(inventory) == "table" then inventory.Stacks else nil
	local count = if typeof(stacks) == "table" then stacks[id] else nil
	return if typeof(count) == "number" then count else 0
end

function CombatController:GetPotionId(): string
	return POTION_ID
end

-- Predicted shared healing cooldown: (remaining seconds, total seconds).
function CombatController:GetPotionCooldown(): (number, number)
	local remaining = healReadyAt - os.clock()
	if remaining > 0 then
		return remaining, healTotal
	end
	local use = (Items :: any)[POTION_ID] and (Items :: any)[POTION_ID].Use
	return 0, if use then use.Cooldown or 0 else 0
end

function CombatController:_usePotion()
	local character, humanoid = getAlive()
	if not character or not humanoid then
		return
	end
	local count = self:GetStackCount(POTION_ID)
	if count <= 0 then
		reject("UsePotion", "NoPotion")
		return
	end
	if (self:GetPotionCooldown()) > 0 then
		reject("UsePotion", "PotionCooldown")
		return
	end
	if humanoid.Health >= humanoid.MaxHealth then
		reject("UsePotion", "FullHealth")
		return
	end
	local def = (Items :: any)[POTION_ID]
	local cooldown = if def and def.Use then def.Use.Cooldown or 0 else 0
	local now = os.clock()
	healTotal = cooldown + NET_SLACK
	healReadyAt = now + healTotal
	local pending = { SentAt = now, Count = count }
	potionPending = pending
	Net.send("UseItem", POTION_ID)
	self.Performed:Fire("UsePotion")
	-- No Correction exists for UseItem: if the stack does not shrink soon, the server refused it.
	task.delay(POTION_CONFIRM_TIME, function()
		if potionPending == pending then
			potionPending = nil
			healReadyAt = 0
		end
	end)
end

function CombatController:_onInventoryChanged()
	local pending = potionPending
	if pending and self:GetStackCount(POTION_ID) < pending.Count then
		potionPending = nil -- confirmed by the server
	end
end

function CombatController:_swapWeapon()
	local character = getAlive()
	if not character then
		return
	end
	local loadout = self._state and self._state:Get("Loadout")
	if typeof(loadout) ~= "table" or loadout.Secondary == nil then
		reject("SwapWeapon", "NoSecondary")
		return
	end
	Net.send("SwapWeapon")
	self.Performed:Fire("SwapWeapon")
end

function CombatController:_onAction(name: string)
	if name == "UsePotion" then
		self:_usePotion()
	elseif name == "SwapWeapon" then
		self:_swapWeapon()
	elseif name == "TargetLock" then
		self:_targetLock()
	elseif name == "Attack" then
		self:_attack()
	elseif name == "Heavy" then
		self:_heavy()
	elseif name == "Dodge" then
		self:_dodge()
	elseif name == "BlockStart" then
		self:_blockStart()
	elseif name == "BlockEnd" then
		self:_blockEnd()
	elseif name == "Origin" then
		self:_origin()
	else
		local slot = tonumber(string.match(name, "^Skill(%d)$") or "")
		if slot and slot >= 1 and slot <= SKILL_COUNT then
			self:_skill(slot)
		end
	end
end

function CombatController:_onCorrection(action: any, reason: any)
	if typeof(action) ~= "string" then
		return
	end
	local slot = tonumber(string.match(action, "^Skill(%d)$") or "")
	if slot then
		cooldowns[slot] = nil
		busyUntil = 0
	elseif action == "Heavy" then
		busyUntil = 0
	elseif action == "Dodge" then
		dodgeReadyAt = 0
	elseif action == "Attack" then
		nextAttackAt = 0
	elseif action == "BlockStart" then
		blocking = false
	elseif action == "Origin" then
		originPredicted = 0 -- OriginReadyAt still holds if it really is on cooldown
	end
	reject(action, if typeof(reason) == "string" then reason else "Rejected")
end

function CombatController:Init(registry)
	self._state = registry.StateController
	self._input = registry.InputController
	Effects = registry.EffectsController
end

function CombatController:Start()
	self._input.Action:Connect(function(name)
		self:_onAction(name)
	end)
	self._input.Charge:Connect(function(state, holdTime, isCharge)
		self:_onCharge(state, holdTime, isCharge)
	end)
	Net.listen("Correction", function(action, reason)
		self:_onCorrection(action, reason)
	end)
	self._state.Changed:Connect(function(key)
		if key == "*" or key == "Inventory" then
			self:_onInventoryChanged()
		end
	end)
	Targeting.Changed:Connect(function(model)
		Effects:SetLockTarget(model)
	end)
	player:GetAttributeChangedSignal("SmokeUntil"):Connect(function()
		-- The server's Smoke: take the bonus from the Daggers data if the local cast was not seen.
		if smokeBonus <= 0 then
			for _, def in (Skills :: any).Daggers or {} do
				if def.SpeedBonus then
					smokeBonus = def.SpeedBonus
				end
			end
		end
		updateSpeed()
	end)
	RunService.Heartbeat:Connect(function()
		updateSpeed()
		-- Drops a lock on a dead or far monster (fires Targeting.Changed).
		local _, _, root = getAlive()
		Targeting.get(if root then root.Position else nil)
	end)
	player.CharacterAdded:Connect(function(character)
		blocking = false
		busyUntil = 0
		comboIndex = 0
		comboExpires = 0
		activeDash = nil
		dashToken += 1
		chargeSlow = nil
		smokeUntil = 0
		Targeting.clear()
		bindSpeed(character)
	end)
	if player.Character then
		bindSpeed(player.Character)
	end
end

return CombatController
