-- Turns PC, gamepad and touch input into named actions (docs/CONTRACTS.md, InputController).
-- PC: LMB tap = Attack, hold = Heavy, Shift = Dodge, Q hold = Block, 1-4 = skills, C = stats panel,
--     I = inventory, K = specialization, J = quest log, X = swap weapon, H = potion, Tab / middle mouse = target lock.
-- Gamepad: RT attack (hold = Heavy), B dodge, LT block, X/Y/LB/RB skills, R3 target lock,
--     D-pad up = stats panel (hold = specialization), left = inventory (hold = quest log), right = swap weapon,
--     down = potion.
-- Touch: the on-screen buttons call :Press(name) / :Release(name).
--
-- Heavy: the hold time comes from the equipped school (CombatController:GetHeavyHoldTime).
-- Melee schools fire the Heavy as soon as the hold time is reached. Charge schools (Bow, Staff) charge instead:
-- releasing after a full charge fires the Heavy, releasing earlier fires a normal Attack.
-- The Charge signal reports the hold for visuals: ("Start", holdTime, isCharge), ("Full"), ("End").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local DEFAULT_HEAVY_HOLD = 0.6 -- seconds, used until CombatController answers
local MENU_HOLD = 0.5 -- seconds a D-pad menu key must be held for its second panel
-- D-pad keys with a tap action and a hold action.
local MENU_KEYS = {
	[Enum.KeyCode.DPadUp] = { Tap = "ToggleStats", Hold = "ToggleSpecialization" },
	[Enum.KeyCode.DPadLeft] = { Tap = "ToggleInventory", Hold = "ToggleQuestLog" },
}

local InputController = {}

InputController.Action = Signal.new() -- (name)
InputController.Charge = Signal.new() -- ("Start", holdTime, isCharge) | ("Full") | ("End")
InputController.HeavyHoldTime = DEFAULT_HEAVY_HOLD -- hold time of the current (or last) attack hold

-- One-shot actions by key (keyboard and gamepad key codes never overlap).
local PRESS_ACTIONS = {
	[Enum.KeyCode.LeftShift] = "Dodge",
	[Enum.KeyCode.RightShift] = "Dodge",
	[Enum.KeyCode.One] = "Skill1",
	[Enum.KeyCode.Two] = "Skill2",
	[Enum.KeyCode.Three] = "Skill3",
	[Enum.KeyCode.Four] = "Skill4",
	[Enum.KeyCode.C] = "ToggleStats",
	[Enum.KeyCode.I] = "ToggleInventory",
	[Enum.KeyCode.K] = "ToggleSpecialization",
	[Enum.KeyCode.J] = "ToggleQuestLog",
	[Enum.KeyCode.X] = "SwapWeapon",
	[Enum.KeyCode.H] = "UsePotion",
	[Enum.KeyCode.Tab] = "TargetLock",

	[Enum.KeyCode.ButtonB] = "Dodge",
	[Enum.KeyCode.ButtonX] = "Skill1",
	[Enum.KeyCode.ButtonY] = "Skill2",
	[Enum.KeyCode.ButtonL1] = "Skill3",
	[Enum.KeyCode.ButtonR1] = "Skill4",
	[Enum.KeyCode.ButtonR3] = "TargetLock",
	[Enum.KeyCode.DPadRight] = "SwapWeapon",
	[Enum.KeyCode.DPadDown] = "UsePotion",
}

local registry = nil
local attackHeld = false
local heavyFired = false
local charging = false
local charged = false
local holdToken = 0
local blockHeld = false
local menuHeld: Enum.KeyCode? = nil -- the D-pad menu key being held
local menuToken = 0
local menuConsumed = false

local function fire(name: string)
	InputController.Action:Fire(name)
end

-- Hold time and charge mode of the equipped school.
local function heavyMode(): (number, boolean)
	local combat = registry and registry.CombatController
	if combat and combat.GetHeavyHoldTime then
		local ok, holdTime, isCharge = pcall(function()
			return combat:GetHeavyHoldTime(), combat:IsChargeSchool()
		end)
		if ok and typeof(holdTime) == "number" and holdTime > 0 then
			return holdTime, isCharge == true
		end
	end
	return DEFAULT_HEAVY_HOLD, false
end

local function endCharge()
	if charging then
		charging = false
		charged = false
		InputController.Charge:Fire("End")
	end
end

local function attackDown()
	if attackHeld then
		return
	end
	attackHeld = true
	heavyFired = false
	charged = false
	holdToken += 1
	local token = holdToken
	local holdTime, isCharge = heavyMode()
	InputController.HeavyHoldTime = holdTime
	charging = true
	InputController.Charge:Fire("Start", holdTime, isCharge)
	task.delay(holdTime, function()
		if not attackHeld or token ~= holdToken then
			return
		end
		if isCharge then
			charged = true
			InputController.Charge:Fire("Full")
		else
			heavyFired = true
			endCharge()
			fire("Heavy")
		end
	end)
end

local function attackUp()
	if not attackHeld then
		return
	end
	attackHeld = false
	holdToken += 1 -- cancels a pending Heavy
	local wasCharged = charged
	endCharge()
	if wasCharged then
		fire("Heavy")
	elseif not heavyFired then
		fire("Attack")
	end
end

local function blockDown()
	if blockHeld then
		return
	end
	blockHeld = true
	fire("BlockStart")
end

local function blockUp()
	if not blockHeld then
		return
	end
	blockHeld = false
	fire("BlockEnd")
end

-- D-pad menu keys (MENU_KEYS): tap = first panel, hold = second panel.
local function menuDown(keyCode: Enum.KeyCode)
	if menuHeld then
		return
	end
	menuHeld = keyCode
	menuConsumed = false
	menuToken += 1
	local token = menuToken
	task.delay(MENU_HOLD, function()
		if menuHeld == keyCode and token == menuToken then
			menuConsumed = true
			fire(MENU_KEYS[keyCode].Hold)
		end
	end)
end

local function menuUp(keyCode: Enum.KeyCode)
	if menuHeld ~= keyCode then
		return
	end
	menuHeld = nil
	menuToken += 1
	if not menuConsumed then
		fire(MENU_KEYS[keyCode].Tap)
	end
end

-- Drops every held input without firing Attack (focus lost, respawn).
local function releaseAll()
	if attackHeld then
		attackHeld = false
		holdToken += 1
	end
	endCharge()
	blockUp()
	if menuHeld then
		menuHeld = nil
		menuToken += 1
	end
end

local function isAttackInput(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
end

local function isBlockInput(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL2
end

-- Shift is Dodge, so move Roblox's shift-lock toggle to Ctrl (the default PlayerModule reads this value).
local function moveShiftLockToCtrl()
	local player = Players.LocalPlayer
	local playerScripts = player:WaitForChild("PlayerScripts", 15)
	local playerModule = playerScripts and playerScripts:WaitForChild("PlayerModule", 15)
	local cameraModule = playerModule and playerModule:WaitForChild("CameraModule", 15)
	local mouseLock = cameraModule and cameraModule:WaitForChild("MouseLockController", 15)
	local boundKeys = mouseLock and mouseLock:WaitForChild("BoundKeys", 15)
	if boundKeys and boundKeys:IsA("StringValue") then
		boundKeys.Value = "LeftControl,RightControl"
	end
end

function InputController:Init(reg)
	registry = reg
end

function InputController:Start()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			-- Roblox's player list binds Tab, so Tab always arrives processed: still lock unless a text box is focused.
			local isTabLock = input.KeyCode == Enum.KeyCode.Tab and UserInputService:GetFocusedTextBox() == nil
			if not isTabLock then
				return
			end
		end
		if isAttackInput(input) then
			attackDown()
		elseif isBlockInput(input) then
			blockDown()
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			fire("TargetLock")
		elseif MENU_KEYS[input.KeyCode] then
			menuDown(input.KeyCode)
		else
			local action = PRESS_ACTIONS[input.KeyCode]
			if action then
				fire(action)
			end
		end
	end)

	-- Releases are handled even when processed by the UI, so a hold that ends over a button never sticks.
	UserInputService.InputEnded:Connect(function(input, _gameProcessed)
		if isAttackInput(input) then
			attackUp()
		elseif isBlockInput(input) then
			blockUp()
		elseif MENU_KEYS[input.KeyCode] then
			menuUp(input.KeyCode)
		end
	end)

	UserInputService.WindowFocusReleased:Connect(releaseAll)
	Players.LocalPlayer.CharacterAdded:Connect(releaseAll)

	if UserInputService.KeyboardEnabled then
		task.spawn(moveShiftLockToCtrl)
	end
end

-- Touch buttons: Attack (hold = Heavy / charge), Block (held), Dodge, Skill1-4, ToggleStats, ToggleInventory,
-- ToggleSpecialization, ToggleQuestLog, SwapWeapon, UsePotion, TargetLock.
function InputController:Press(name: string)
	if name == "Attack" then
		attackDown()
	elseif name == "Block" or name == "BlockStart" then
		blockDown()
	else
		fire(name)
	end
end

function InputController:Release(name: string)
	if name == "Attack" then
		attackUp()
	elseif name == "Block" or name == "BlockStart" or name == "BlockEnd" then
		blockUp()
	end
end

function InputController:IsAttackHeld(): boolean
	return attackHeld
end

-- Hold time for a Heavy with the equipped school (for UI charge visuals before a hold starts).
function InputController:GetHeavyHoldTime(): number
	return (heavyMode())
end

return InputController
