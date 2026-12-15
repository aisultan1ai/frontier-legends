-- Touch controls (only created when TouchEnabled): a big Attack button bottom-right (hold = Heavy),
-- the 4 skills in an arc around it, Dodge, Block (held), Jump, a Potion button with its count and cooldown,
-- a weapon Swap button and a Target (lock) button. Every button is at least 56 px.
-- Roblox's own jump button sits where Attack goes, so it is hidden and replaced by our Jump button.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Targeting = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Targeting"))
local SkillSlot = require(script.Parent:WaitForChild("SkillSlot"))

local player = Players.LocalPlayer

-- Centers are offsets from the bottom-right corner of the safe area (design canvas units).
local ATTACK_CENTER = Vector2.new(-104, -96)
local ATTACK_SIZE = 108
local SKILL_SIZE = 62
local SKILL_RADIUS = 132
local SKILL_ANGLES = { 186, 156, 126, 96 } -- degrees, counter-clockwise from +X (screen up = positive)
local SMALL_SIZE = 60
local DODGE_CENTER = Vector2.new(-306, -58)
local BLOCK_CENTER = Vector2.new(-306, -138)
local JUMP_CENTER = Vector2.new(-44, -196)
local POTION_CENTER = Vector2.new(-306, -218)
local SWAP_CENTER = Vector2.new(-248, -240)
local SWAP_SIZE = 56
local TARGET_CENTER = Vector2.new(-44, -264)
local TARGET_SIZE = 56

local MobileControls = {}
MobileControls.__index = MobileControls

local function centerPosition(center: Vector2): UDim2
	return UDim2.new(1, center.X, 1, center.Y)
end

-- Calls onDown when a touch (or mouse, for Studio testing) begins on the button and onUp when that same input ends,
-- even if the finger slid off the button.
local function bindHold(button: GuiButton, onDown: () -> (), onUp: (() -> ())?)
	local activeInput: InputObject? = nil
	local stateConnection: RBXScriptConnection? = nil

	local function release()
		if not activeInput then
			return
		end
		activeInput = nil
		if stateConnection then
			stateConnection:Disconnect()
			stateConnection = nil
		end
		if onUp then
			onUp()
		end
	end

	button.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if activeInput or (t ~= Enum.UserInputType.Touch and t ~= Enum.UserInputType.MouseButton1) then
			return
		end
		activeInput = input
		stateConnection = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			local s = input.UserInputState
			if s == Enum.UserInputState.End or s == Enum.UserInputState.Cancel then
				release()
			end
		end)
		onDown()
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == activeInput then
			release()
		end
	end)

	return release
end

-- Round action button: charcoal disc, gold ring, caption.
local function makeRound(parent: Instance, name: string, center: Vector2, size: number, caption: string, textSize: number?)
	local button = Theme.create("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = centerPosition(center),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Theme.Font.Bold,
		TextSize = textSize or Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Gold,
		Text = caption,
		Parent = parent,
	})
	Theme.round(button)
	local stroke = Theme.stroke(button, Theme.Color.Gold, 0.15, 1.5)
	local scale = Theme.create("UIScale", { Parent = button })
	return button, stroke, scale
end

local function pressVisual(stroke: UIStroke, scale: UIScale, pressed: boolean)
	stroke.Color = if pressed then Theme.Color.Emerald else Theme.Color.Gold
	stroke.Transparency = if pressed then 0 else 0.15
	Theme.tween(scale, 0.08, { Scale = if pressed then 0.93 else 1 })
end

-- Keeps Roblox's default jump button hidden (the PlayerModule may re-show or re-create it).
local function hideDefaultJump(playerGui: Instance)
	local function hook(inst: Instance)
		if inst.Name ~= "JumpButton" or not inst:IsA("GuiObject") or not inst:FindFirstAncestor("TouchGui") then
			return
		end
		local guiObject = inst :: GuiObject
		guiObject.Visible = false
		guiObject:GetPropertyChangedSignal("Visible"):Connect(function()
			if guiObject.Visible then
				guiObject.Visible = false
			end
		end)
	end
	for _, inst in playerGui:GetDescendants() do
		hook(inst)
	end
	playerGui.DescendantAdded:Connect(hook)
end

function MobileControls.new(gui: ScreenGui, registry)
	local self = setmetatable({}, MobileControls)
	local input = registry.InputController
	local combat = registry.CombatController

	local root = Theme.create("Frame", {
		Name = "TouchControls",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	self.Root = root

	-- Attack (hold for Heavy: the ring fills to emerald when the Heavy is ready).
	local attack, attackStroke, attackScale = makeRound(root, "Attack", ATTACK_CENTER, ATTACK_SIZE, "ATTACK", Theme.TextSize.Body)
	attackStroke.Thickness = 2
	local chargeTween: Tween? = nil
	bindHold(attack, function()
		input:Press("Attack")
		pressVisual(attackStroke, attackScale, true)
		attackStroke.Color = Theme.Color.Gold
		chargeTween = Theme.tween(attackStroke, input:GetHeavyHoldTime(), { Color = Theme.Color.Emerald, Thickness = 4 }, Enum.EasingStyle.Linear)
	end, function()
		input:Release("Attack")
		if chargeTween then
			chargeTween:Cancel()
			chargeTween = nil
		end
		attackStroke.Thickness = 2
		pressVisual(attackStroke, attackScale, false)
	end)

	-- Skills in an arc around Attack.
	self.Slots = {}
	for slot, degrees in SKILL_ANGLES do
		local angle = math.rad(degrees)
		local center = ATTACK_CENTER + Vector2.new(math.cos(angle), -math.sin(angle)) * SKILL_RADIUS
		table.insert(self.Slots, SkillSlot.new({
			Parent = root,
			Slot = slot,
			Size = SKILL_SIZE,
			Round = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = centerPosition(center),
			Combat = combat,
			OnPress = function()
				input:Press("Skill" .. slot)
			end,
		}))
	end

	-- Dodge (tap).
	local dodge, dodgeStroke, dodgeScale = makeRound(root, "Dodge", DODGE_CENTER, SMALL_SIZE, "Dodge")
	bindHold(dodge, function()
		input:Press("Dodge")
		pressVisual(dodgeStroke, dodgeScale, true)
	end, function()
		pressVisual(dodgeStroke, dodgeScale, false)
	end)

	-- Block (held).
	local block, blockStroke, blockScale = makeRound(root, "Block", BLOCK_CENTER, SMALL_SIZE, "Block")
	bindHold(block, function()
		input:Press("Block")
		pressVisual(blockStroke, blockScale, true)
	end, function()
		input:Release("Block")
		pressVisual(blockStroke, blockScale, false)
	end)

	-- Jump (held = keeps jumping, like the default button).
	local jumpHeld = false
	local jump, jumpStroke, jumpScale = makeRound(root, "JumpAction", JUMP_CENTER, SMALL_SIZE, "Jump")
	bindHold(jump, function()
		jumpHeld = true
		pressVisual(jumpStroke, jumpScale, true)
	end, function()
		jumpHeld = false
		pressVisual(jumpStroke, jumpScale, false)
	end)

	-- Potion (tap): count bottom-right, dark disc + seconds while the shared healing cooldown runs.
	local potion, potionStroke, potionScale = makeRound(root, "Potion", POTION_CENTER, SMALL_SIZE, "Potion")
	potion.TextYAlignment = Enum.TextYAlignment.Top
	Theme.padding(potion, 0, 0, 8, 0)
	local potionCount = Theme.label({
		Name = "Count",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(40, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		ZIndex = 4,
		Parent = potion,
	})
	Theme.textStroke(potionCount, 0.2, 1)
	local potionShade = Theme.create("Frame", {
		Name = "Cooldown",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -8),
		Size = UDim2.fromOffset(SMALL_SIZE, SMALL_SIZE),
		BackgroundColor3 = Theme.Color.Black,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 5,
		Parent = potion,
	})
	Theme.round(potionShade)
	local potionSeconds = Theme.label({
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		ZIndex = 6,
		Parent = potionShade,
	})
	bindHold(potion, function()
		input:Press("UsePotion")
		pressVisual(potionStroke, potionScale, true)
	end, function()
		pressVisual(potionStroke, potionScale, false)
	end)
	local function updatePotionCount()
		local count = combat:GetStackCount(combat:GetPotionId())
		potionCount.Text = tostring(count)
		potionCount.TextColor3 = if count > 0 then Theme.Color.Text else Theme.Color.TextDim
	end
	updatePotionCount()

	-- Weapon swap (tap).
	local swap, swapStroke, swapScale = makeRound(root, "Swap", SWAP_CENTER, SWAP_SIZE, "Swap")
	bindHold(swap, function()
		input:Press("SwapWeapon")
		pressVisual(swapStroke, swapScale, true)
	end, function()
		pressVisual(swapStroke, swapScale, false)
	end)
	local function updateSwap()
		local loadout = registry.StateController:Get("Loadout")
		local hasSecondary = typeof(loadout) == "table" and loadout.Secondary ~= nil
		swap.TextColor3 = if hasSecondary then Theme.Color.Gold else Theme.Color.GoldDim
		swap.BackgroundTransparency = if hasSecondary then 0.15 else 0.5
	end
	updateSwap()

	-- Target lock (tap): lock the nearest monster in view, tap again to cycle, then clear. Emerald while locked.
	local target, targetStroke, targetScale = makeRound(root, "Target", TARGET_CENTER, TARGET_SIZE, "Target")
	bindHold(target, function()
		input:Press("TargetLock")
		pressVisual(targetStroke, targetScale, true)
	end, function()
		pressVisual(targetStroke, targetScale, false)
	end)
	local function updateTarget(model: Model?)
		target.TextColor3 = if model then Theme.Color.Emerald else Theme.Color.Gold
		target.BackgroundTransparency = if model then 0.05 else 0.15
	end
	Targeting.Changed:Connect(updateTarget)
	updateTarget(nil)

	RunService.Heartbeat:Connect(function()
		local remaining, total = combat:GetPotionCooldown()
		local cooling = remaining > 0 and total > 0
		potionShade.Visible = cooling
		if cooling then
			potionSeconds.Text = if remaining >= 1 then tostring(math.ceil(remaining)) else string.format("%.1f", remaining)
		end
		if jumpHeld then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				humanoid.Jump = true
			end
		end
		for _, skillSlot in self.Slots do
			skillSlot:Update()
		end
	end)

	registry.StateController.Changed:Connect(function(key)
		if key == "*" or key == "Mastery" or key == "Loadout" or key == "Inventory" then
			for _, skillSlot in self.Slots do
				skillSlot:Refresh()
			end
		end
		if key == "*" or key == "Inventory" then
			updatePotionCount()
		end
		if key == "*" or key == "Loadout" then
			updateSwap()
		end
	end)

	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		hideDefaultJump(playerGui)
	end

	return self
end

function MobileControls:SetVisible(visible: boolean)
	self.Root.Visible = visible
end

return MobileControls
