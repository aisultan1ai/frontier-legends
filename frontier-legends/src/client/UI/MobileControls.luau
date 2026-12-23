-- Touch controls (only created when TouchEnabled): a big Attack button bottom-right (hold = Heavy),
-- the 4 skills in an arc around it, Dodge, Block (held), Jump, a Potion button with its count and cooldown,
-- a weapon Swap button and a Target (lock) button. Every button is at least 48 design units (>= 44 pt on a phone).
-- Roblox's own jump button sits where Attack goes, so it is hidden and replaced by our Jump button.
-- Mount: right of Sprint, only while the player attribute MountReady is true; lit while Mounted is set.
-- Sprint: a toggle above the thumbstick (bottom-left); lit while sprint is wanted (the server decides the speed).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Targeting = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Targeting"))
local SkillSlot = require(script.Parent:WaitForChild("SkillSlot"))
local OriginSlot = require(script.Parent:WaitForChild("OriginSlot"))
local SynergyBadge = require(script.Parent:WaitForChild("SynergyBadge"))

local player = Players.LocalPlayer

-- Centers are offsets from the bottom-right corner of the safe area (design canvas units). On a phone the canvas is
-- always about 720 x 330 (Theme.computeScale fits it), so these are fixed shares of the screen; at the lowest phone
-- scale (~0.92) 48 units are 44 pt.
-- Layout (no overlaps; every gap >= 4 units):
--   * Attack 80 in the corner, the 4 skills (52) in a tight arc around it (radius 72, 46 degrees apart);
--   * a top row above the arc, right to left: Jump, Target, Potion (48 each);
--   * a left column beside the arc, bottom to top: Dodge, Block, Swap (48 each);
--   * the corner where the row and the column meet: the Origin button (48; hidden before the Awakening), and left of
--     it the active-synergy badge (34, not a button; hidden without one).
-- The buttons fit x -216..0, y -218..0: about 30% of the width and 66% of the height, an L around the corner.
local ATTACK_CENTER = Vector2.new(-64, -58)
local ATTACK_SIZE = 80
local SKILL_SIZE = 52
local SKILL_RADIUS = 72
local SKILL_ANGLES = { 200, 154, 108, 62 } -- degrees, counter-clockwise from +X (screen up = positive)
local SMALL_SIZE = 48
local JUMP_CENTER = Vector2.new(-30, -183)
local TARGET_CENTER = Vector2.new(-84, -183)
local POTION_CENTER = Vector2.new(-138, -183)
local DODGE_CENTER = Vector2.new(-188, -32)
local BLOCK_CENTER = Vector2.new(-188, -86)
local SWAP_CENTER = Vector2.new(-188, -140)
local ORIGIN_CENTER = Vector2.new(-192, -194)
local SYNERGY_CENTER = Vector2.new(-237, -194)
local SWAP_SIZE = SMALL_SIZE
local SPRINT_POSITION = UDim2.new(0, 150, 1, -150) -- from the bottom-left: above the thumbstick's resting spot
local MOUNT_POSITION = SPRINT_POSITION + UDim2.fromOffset(SMALL_SIZE + 8, 0)
local TARGET_SIZE = SMALL_SIZE
local CAPTION_TEXT = 12 -- small round buttons ("Target", "Potion" fit inside 48)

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
		TextSize = textSize or CAPTION_TEXT,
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
	local attack, attackStroke, attackScale = makeRound(root, "Attack", ATTACK_CENTER, ATTACK_SIZE, "ATTACK", Theme.TextSize.Small + 2)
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

	self.Origin = OriginSlot.new({
		Parent = root,
		Size = SMALL_SIZE,
		Round = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = centerPosition(ORIGIN_CENTER),
		Combat = combat,
		State = registry.StateController,
		OnPress = function()
			input:Press("Origin")
		end,
	})

	self.Synergy = SynergyBadge.new(registry, {
		Parent = root,
		Size = 34,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = centerPosition(SYNERGY_CENTER),
	})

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

	-- Sprint (toggle).
	local sprint, sprintStroke, sprintScale = makeRound(root, "Sprint", Vector2.zero, SMALL_SIZE, "Sprint")
	sprint.Position = SPRINT_POSITION
	local function showSprint(on: boolean)
		sprintStroke.Color = if on then Theme.Color.Emerald else Theme.Color.Gold
		sprintStroke.Transparency = if on then 0 else 0.15
		sprintStroke.Thickness = if on then 3 else 1.5
		sprint.TextColor3 = if on then Theme.Color.Emerald else Theme.Color.Gold
	end
	bindHold(sprint, function()
		input:Press("SprintToggle")
		Theme.tween(sprintScale, 0.08, { Scale = 0.93 })
	end, function()
		Theme.tween(sprintScale, 0.08, { Scale = 1 })
	end)
	local sprintState = input.Sprint
	if sprintState then
		sprintState.Changed:Connect(showSprint)
		showSprint(sprintState.IsWanted())
	end

	-- Mount (tap): MountController (I) decides; missing until it is in the registry.
	local mount, mountStroke, mountScale = makeRound(root, "Mount", Vector2.zero, SMALL_SIZE, "Mount")
	mount.Position = MOUNT_POSITION
	local function showMount()
		local riding = player:GetAttribute("Mounted")
		local on = typeof(riding) == "string" and riding ~= ""
		mount.Visible = player:GetAttribute("MountReady") == true or on
		mountStroke.Color = if on then Theme.Color.Emerald else Theme.Color.Gold
		mountStroke.Transparency = if on then 0 else 0.15
		mountStroke.Thickness = if on then 3 else 1.5
		mount.TextColor3 = if on then Theme.Color.Emerald else Theme.Color.Gold
	end
	bindHold(mount, function()
		local controller = registry.MountController
		if controller and controller.Toggle then
			controller:Toggle()
		end
		Theme.tween(mountScale, 0.08, { Scale = 0.93 })
	end, function()
		Theme.tween(mountScale, 0.08, { Scale = 1 })
	end)
	player:GetAttributeChangedSignal("MountReady"):Connect(showMount)
	player:GetAttributeChangedSignal("Mounted"):Connect(showMount)
	showMount()

	-- Potion (tap): count bottom-right, dark disc + seconds while the shared healing cooldown runs.
	local potion, potionStroke, potionScale = makeRound(root, "Potion", POTION_CENTER, SMALL_SIZE, "Potion")
	potion.TextYAlignment = Enum.TextYAlignment.Top
	potion.TextSize = 10
	local potionPad = 9
	Theme.padding(potion, 0, 0, potionPad, 0)
	local potionCount = Theme.label({
		Name = "Count",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromOffset(28, 15),
		Font = Theme.Font.Bold,
		TextSize = 14,
		ZIndex = 4,
		Parent = potion,
	})
	Theme.textStroke(potionCount, 0.2, 1)
	local potionShade = Theme.create("Frame", {
		Name = "Cooldown",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -potionPad),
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
		self.Origin:Update()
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
