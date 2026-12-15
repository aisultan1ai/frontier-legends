-- Always-on HUD.
-- Status block: level badge, HP/Mana/Stamina with numbers, a thin emerald XP line, Gold and the weapon schools
-- (Primary / Secondary school names, hint X). Top-left on every device; the ScreenGui's CoreUISafeInsets keep it
-- below Roblox's top bar.
-- Menu buttons on the left edge under the status block: Character (unspent-points badge), Inventory, Specialization,
-- Quests. Mouse/gamepad: one column (key hints to the right). Touch: 2 x 2 (a column of four does not fit 330 px).
-- Status chips: XP boost timer (attribute XPBoostUntil) and "Slowed" (SlowUntil). Mouse/gamepad: right of the status
-- block. Touch: right of the menu buttons.
-- The skill bar follows the equipped school (SkillSlot reads Skills[school] through CombatController).
-- Mouse/gamepad only: the skill bar and the potion quick slot (hint H), bottom-center.
-- Touch players get skills, potion and swap in MobileControls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local SkillSlot = require(script.Parent:WaitForChild("SkillSlot"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local player = Players.LocalPlayer

local KEYBOARD_HINTS = { "1", "2", "3", "4" }
local GAMEPAD_HINTS = { "X", "Y", "LB", "RB" }
local SLOT = 64
local STATUS_W = 292
local STATUS_H = 150

local HUD = {}
HUD.__index = HUD

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

-- opts: Touch (bool), OnMenu, OnInventory, OnSpecialization, OnQuests (functions)
function HUD.new(gui: ScreenGui, registry, opts: { [string]: any })
	local self = setmetatable({}, HUD)
	self.State = registry.StateController
	self.Combat = registry.CombatController
	self.Input = registry.InputController
	self.Touch = opts.Touch == true
	self._humanoidConnections = {}

	self:_buildStatus(gui)
	self:_buildMenuButtons(gui, opts.OnMenu, opts.OnInventory, opts.OnSpecialization, opts.OnQuests)
	self:_buildChips(gui)
	self.Slots = {}
	if not self.Touch then
		self:_buildSkillBar(gui)
	end

	-- Profile values.
	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Level" or key == "XP" then
			self:_updateLevel()
		end
		if key == "*" or key == "Gold" then
			self:_updateGold()
		end
		if key == "*" or key == "UnspentPoints" then
			self:_updatePoints()
		end
		if key == "*" or key == "Loadout" or key == "Inventory" then
			self:_updateWeapons()
			self:_updatePotion()
		end
		if key == "*" or key == "Mastery" or key == "Loadout" or key == "Inventory" then
			for _, slot in self.Slots do
				slot:Refresh()
			end
		end
	end)
	self:_updateLevel()
	self:_updateGold()
	self:_updatePoints()
	self:_updateWeapons()
	self:_updatePotion()

	-- Mana and Stamina live in player attributes (set by the server on spawn).
	for _, name in { "Mana", "MaxMana", "Stamina", "MaxStamina" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			self:_updateResources(false)
		end)
	end
	self:_updateResources(true)

	-- Health lives on the Humanoid; rebind on every respawn.
	player.CharacterAdded:Connect(function(character)
		self:_bindCharacter(character)
	end)
	if player.Character then
		self:_bindCharacter(player.Character)
	else
		self.HealthBar:Set(nil, nil, true)
	end

	if not self.Touch then
		RunService.Heartbeat:Connect(function()
			for _, slot in self.Slots do
				slot:Update()
			end
			self:_updatePotionCooldown()
		end)
	end

	return self
end

-- Status block ------------------------------------------------------------------

function HUD:_buildStatus(gui: ScreenGui)
	local panel = Theme.panel({
		Name = "Status",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(STATUS_W, STATUS_H),
		Parent = gui,
	})
	self.StatusPanel = panel

	-- Level badge: double gold frame with the level number.
	local badge = Theme.create("Frame", {
		Name = "LevelBadge",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(56, 72),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Parent = panel,
	})
	Theme.stroke(badge, Theme.Color.Gold, 0.1, 1)
	local inner = Theme.create("Frame", {
		Name = "Inner",
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundTransparency = 1,
		Parent = badge,
	})
	Theme.stroke(inner, Theme.Color.GoldDim, 0.4, 1)
	Theme.label({
		Name = "Caption",
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "LVL",
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.TextDim,
		Parent = badge,
	})
	self.LevelLabel = Theme.label({
		Name = "Level",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 36),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Large,
		TextColor3 = Theme.Color.Gold,
		Text = "1",
		Parent = badge,
	})

	local x = 74
	local width = STATUS_W - x - 8
	self.HealthBar = Theme.bar({
		Parent = panel,
		Name = "Health",
		Position = UDim2.fromOffset(x, 8),
		Size = UDim2.fromOffset(width, 24),
		Color = Theme.Color.Health,
		Trail = true,
	})
	self.ManaBar = Theme.bar({
		Parent = panel,
		Name = "Mana",
		Position = UDim2.fromOffset(x, 36),
		Size = UDim2.fromOffset(width, 20),
		Color = Theme.Color.Mana,
	})
	self.StaminaBar = Theme.bar({
		Parent = panel,
		Name = "Stamina",
		Position = UDim2.fromOffset(x, 60),
		Size = UDim2.fromOffset(width, 20),
		Color = Theme.Color.Stamina,
	})

	-- Thin emerald XP line under the bars.
	local xpTrack = Theme.create("Frame", {
		Name = "XP",
		Position = UDim2.fromOffset(8, 86),
		Size = UDim2.new(1, -16, 0, 4),
		BackgroundColor3 = Theme.Color.Track,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = panel,
	})
	self.XPFill = Theme.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = xpTrack,
	})
	Theme.create("UIStroke", {
		Color = Theme.Color.Emerald,
		Transparency = 0.6,
		Thickness = 1,
		Parent = self.XPFill,
	})

	Theme.line({
		Position = UDim2.fromOffset(8, 96),
		Size = UDim2.new(1, -16, 0, 1),
		BackgroundTransparency = 0.7,
		Parent = panel,
	})

	-- Gold row (was top-right, where Roblox's top-bar buttons covered it).
	local goldRow = Theme.create("Frame", {
		Name = "Gold",
		Position = UDim2.fromOffset(8, 100),
		Size = UDim2.new(1, -16, 0, 24),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = goldRow,
	})
	-- Coin placeholder: a small gold diamond (needs a real icon later).
	local coin = Theme.create("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = goldRow,
	})
	Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(11, 11),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = coin,
	})
	self.GoldLabel = Theme.label({
		Name = "Amount",
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Gold,
		Text = "-",
		LayoutOrder = 2,
		Parent = goldRow,
	})

	-- Weapon slots row: Primary (bright) / Secondary (dim), with the swap key hint.
	local showHint = not self.Touch and UserInputService.KeyboardEnabled
	self.WeaponLabel = Theme.label({
		Name = "Weapons",
		Position = UDim2.fromOffset(8, 124),
		Size = UDim2.new(1, if showHint then -44 else -16, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		RichText = true,
		Parent = panel,
	})
	if showHint then
		Theme.label({
			Name = "SwapHint",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 124),
			Size = UDim2.fromOffset(28, 22),
			Text = "X",
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Caption,
			TextColor3 = Theme.Color.TextDim,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = panel,
		})
	end
end

function HUD:_updateLevel()
	local level = self.State:Get("Level")
	local xp = self.State:Get("XP")
	if typeof(level) ~= "number" then
		return
	end
	self.LevelLabel.Text = tostring(level)
	local ratio = 1
	if level < Balance.MaxLevel and typeof(xp) == "number" then
		ratio = math.clamp(xp / Balance.XPToNext(level), 0, 1)
	end
	Theme.tween(self.XPFill, 0.25, { Size = UDim2.fromScale(ratio, 1) })
end

function HUD:_updateGold()
	local gold = self.State:Get("Gold")
	if typeof(gold) == "number" then
		self.GoldLabel.Text = Theme.formatNumber(gold)
	end
end

-- Escapes text for a RichText label (weapon names contain "&").
local function escape(text: string): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	return escaped
end

function HUD:_updateWeapons()
	local data = self.State.Data
	local loadout = if data and typeof(data.Loadout) == "table" then data.Loadout else {}
	-- School name of an equipped weapon ("Sword & Shield"), or the item name for an unknown school.
	local function nameOf(guid: any): string?
		if typeof(guid) ~= "string" then
			return nil
		end
		local entry = ItemInfo.findEntry(data, guid)
		if not entry then
			return nil
		end
		local school = if entry.Def then Weapons.Schools[entry.Def.School] else nil
		return if school then school.Name else ItemInfo.displayName(entry)
	end
	local primary = nameOf(loadout.Primary) or "-"
	local secondary = nameOf(loadout.Secondary)
	if secondary then
		self.WeaponLabel.Text = string.format(
			'%s  <font color="%s">/  %s</font>',
			escape(primary),
			hex(Theme.Color.TextDim),
			escape(secondary)
		)
	else
		self.WeaponLabel.Text = escape(primary)
	end
end

function HUD:_updateResources(instant: boolean)
	local function read(name: string): number?
		local value = player:GetAttribute(name)
		return if typeof(value) == "number" then value else nil
	end
	self.ManaBar:Set(read("Mana"), read("MaxMana"), instant)
	self.StaminaBar:Set(read("Stamina"), read("MaxStamina"), instant)
end

function HUD:_bindCharacter(character: Model)
	for _, connection in self._humanoidConnections do
		connection:Disconnect()
	end
	table.clear(self._humanoidConnections)

	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 15)
		if not humanoid or not humanoid:IsA("Humanoid") or player.Character ~= character then
			return
		end
		local function update(instant: boolean)
			self.HealthBar:Set(humanoid.Health, humanoid.MaxHealth, instant)
		end
		table.insert(self._humanoidConnections, humanoid.HealthChanged:Connect(function()
			update(false)
		end))
		table.insert(self._humanoidConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
			update(false)
		end))
		update(true)
	end)
end

-- Menu buttons ------------------------------------------------------------------------

-- Square menu button with a key hint to its right (keyboard only).
local function menuButton(gui: ScreenGui, name: string, position: UDim2, anchor: Vector2, hint: string?)
	local button = Theme.button({
		Name = name,
		AnchorPoint = anchor,
		Position = position,
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Parent = gui,
	})
	if hint then
		Theme.label({
			Name = "KeyHint",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, 6, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = hint,
			TextSize = Theme.TextSize.Caption,
			TextColor3 = Theme.Color.TextDim,
			Parent = button,
		})
	end
	return button
end

function HUD:_buildMenuButtons(
	gui: ScreenGui,
	onMenu: (() -> ())?,
	onInventory: (() -> ())?,
	onSpecialization: (() -> ())?,
	onQuests: (() -> ())?
)
	local keyboard = not self.Touch and UserInputService.KeyboardEnabled
	local step = 64
	local anchor, positionAt
	anchor = Vector2.zero
	local top = 8 + STATUS_H + 8
	if self.Touch then
		-- 2 x 2 under the status block: y 166..278 of the 330 canvas.
		positionAt = function(index: number): UDim2
			return UDim2.fromOffset(8 + ((index - 1) % 2) * step, top + ((index - 1) // 2) * step)
		end
	else
		-- One column on the left edge under the status block: y 166..414 (canvas 441 tall at 1280 x 720).
		positionAt = function(index: number): UDim2
			return UDim2.fromOffset(8, top + (index - 1) * step)
		end
	end
	local characterPos, inventoryPos, specializationPos = positionAt(1), positionAt(2), positionAt(3)

	local character = menuButton(gui, "CharacterButton", characterPos, anchor, if keyboard then "C" else nil)
	-- Person silhouette placeholder (head + shoulders) until a real icon exists.
	local head = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = character,
	})
	Theme.round(head)
	local body = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 29),
		Size = UDim2.fromOffset(28, 15),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = character,
	})
	Theme.corner(body, UDim.new(0, 7))

	-- Unspent points badge.
	local badge = Theme.create("Frame", {
		Name = "PointsBadge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -2, 0, 2),
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Theme.Color.Emerald,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 3,
		Parent = character,
	})
	Theme.round(badge)
	Theme.stroke(badge, Theme.Color.Panel, 0, 1.5)
	self.PointsBadge = badge
	self.PointsLabel = Theme.label({
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.PanelDeep,
		ZIndex = 4,
		Parent = badge,
	})
	character.Activated:Connect(function()
		if onMenu then
			onMenu()
		end
	end)

	local inventory = menuButton(gui, "InventoryButton", inventoryPos, anchor, if keyboard then "I" else nil)
	-- Bag placeholder: body + handle, until a real icon exists.
	local bag = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 22),
		Size = UDim2.fromOffset(28, 22),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = inventory,
	})
	Theme.corner(bag, UDim.new(0, 4))
	local handle = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Parent = inventory,
	})
	Theme.round(handle)
	Theme.stroke(handle, Theme.Color.Gold, 0, 2)
	inventory.Activated:Connect(function()
		if onInventory then
			onInventory()
		end
	end)

	local specialization = menuButton(gui, "SpecializationButton", specializationPos, anchor, if keyboard then "K" else nil)
	-- Crossed blades placeholder, until a real icon exists.
	for _, rotation in { 45, -45 } do
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(32, 4),
			Rotation = rotation,
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Parent = specialization,
		})
	end
	Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = specialization,
	})
	specialization.Activated:Connect(function()
		if onSpecialization then
			onSpecialization()
		end
	end)

	local quests = menuButton(gui, "QuestsButton", positionAt(4), anchor, if keyboard then "J" else nil)
	-- Scroll placeholder: a parchment block with three lines, until a real icon exists.
	local scroll = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(26, 30),
		BackgroundTransparency = 1,
		Parent = quests,
	})
	Theme.stroke(scroll, Theme.Color.Gold, 0, 2)
	for i = 1, 3 do
		Theme.create("Frame", {
			Position = UDim2.fromOffset(6, 5 + (i - 1) * 7),
			Size = UDim2.fromOffset(14, 2),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Parent = scroll,
		})
	end
	quests.Activated:Connect(function()
		if onQuests then
			onQuests()
		end
	end)

	-- Mouse/gamepad: wrap the column into a second one when the canvas is too short for four (small windows).
	if not self.Touch then
		local buttons = { character, inventory, specialization, quests }
		local columnStep = if keyboard then 56 + 30 else step
		local uiScale = gui:FindFirstChildOfClass("UIScale")
		local function layoutColumn()
			local scale = if uiScale then uiScale.Scale else 1
			local canvasHeight = gui.AbsoluteSize.Y / math.max(scale, 0.01)
			local perColumn = math.clamp(math.floor((canvasHeight - top) / step), 1, #buttons)
			self.MenuColumns = math.ceil(#buttons / perColumn)
			self.MenuColumnStep = columnStep
			for index, button in buttons do
				local column = (index - 1) // perColumn
				local row = (index - 1) % perColumn
				button.Position = UDim2.fromOffset(8 + column * columnStep, top + row * step)
			end
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutColumn)
		if uiScale then
			uiScale:GetPropertyChangedSignal("Scale"):Connect(layoutColumn)
		end
		layoutColumn()
	end
end

-- Status chips (XP boost, Slowed) ------------------------------------------------------

local CHIP_W = 88
local CHIP_H = 48

local function chip(parent: Instance, name: string, order: number, captionColor: Color3)
	local frame = Theme.panel({
		Name = name,
		Size = UDim2.fromOffset(CHIP_W, CHIP_H),
		Visible = false,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.stroke(frame, captionColor, 0.4, 1)
	local caption = Theme.label({
		Name = "Caption",
		Position = UDim2.fromOffset(0, 3),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 14,
		TextColor3 = captionColor,
		Parent = frame,
	})
	local value = Theme.label({
		Name = "Value",
		Position = UDim2.fromOffset(0, 21),
		Size = UDim2.new(1, 0, 0, 24),
		Font = Theme.Font.Bold,
		TextSize = 18,
		TextColor3 = Theme.Color.Text,
		Parent = frame,
	})
	return frame, caption, value
end

local function formatTime(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", total // 60, total % 60)
end

function HUD:_buildChips(gui: ScreenGui)
	local row = Theme.create("Frame", {
		Name = "StatusChips",
		Size = UDim2.fromOffset(0, CHIP_H),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 1,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	if self.Touch then
		-- Right of the 2 x 2 menu buttons: x 136..318, y 166..214.
		row.Position = UDim2.fromOffset(8 + 2 * 64, 8 + STATUS_H + 8)
	else
		-- Right of the status block: x 308..490, y 8..56.
		row.Position = UDim2.fromOffset(8 + STATUS_W + 8, 8)
	end
	row.Parent = gui
	self.ChipRow = row
	self.BoostChip, _, self.BoostValue = chip(row, "XPBoost", 1, Theme.Color.Emerald)
	local boostCaption = self.BoostChip:FindFirstChild("Caption") :: TextLabel
	boostCaption.Text = string.format("XP x%s", tostring(Balance.XPBoost and Balance.XPBoost.Multiplier or 1.5))
	self.SlowChip, _, self.SlowValue = chip(row, "Slowed", 2, Color3.fromRGB(150, 210, 255))
	local slowCaption = self.SlowChip:FindFirstChild("Caption") :: TextLabel
	slowCaption.Text = "Slowed"

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0
		self:_updateChips()
	end)
end

function HUD:_updateChips()
	local now = workspace:GetServerTimeNow()
	local boostUntil = player:GetAttribute("XPBoostUntil")
	local boostLeft = if typeof(boostUntil) == "number" then boostUntil - now else 0
	self.BoostChip.Visible = boostLeft > 0
	if boostLeft > 0 then
		self.BoostValue.Text = formatTime(boostLeft)
	end
	local slow, slowLeft = self.Combat:GetSlow()
	self.SlowChip.Visible = slow > 0
	if slow > 0 then
		self.SlowValue.Text = string.format("-%d%%  %.1f", math.floor(slow * 100 + 0.5), slowLeft)
	end
	self.ChipRow.Visible = self.BoostChip.Visible or self.SlowChip.Visible
end

function HUD:_updatePoints()
	local points = self.State:Get("UnspentPoints")
	local count = if typeof(points) == "number" then points else 0
	self.PointsBadge.Visible = count > 0
	self.PointsLabel.Text = if count > 99 then "99" else tostring(count)
end

-- Skill bar and potion slot (mouse and gamepad) ---------------------------------------

function HUD:_buildSkillBar(gui: ScreenGui)
	local potionGap = 16
	local bar = Theme.create("Frame", {
		Name = "SkillBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(5 * SLOT + 3 * 8 + potionGap, SLOT),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	for slot = 1, 4 do
		table.insert(self.Slots, SkillSlot.new({
			Parent = bar,
			Slot = slot,
			Size = SLOT,
			Position = UDim2.fromOffset((slot - 1) * (SLOT + 8), 0),
			KeyHint = KEYBOARD_HINTS[slot],
			Combat = self.Combat,
			-- Clicking a slot also casts it (the click is processed by the UI, so it is not an Attack).
			OnPress = function()
				self.Input:Press("Skill" .. slot)
			end,
		}))
	end
	self:_buildPotionSlot(bar, UDim2.fromOffset(4 * (SLOT + 8) - 8 + potionGap, 0))

	-- Centered, but never over the left menu column (and its key hints) on narrow windows.
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	local function layoutBar()
		local scale = if uiScale then uiScale.Scale else 1
		local canvasWidth = gui.AbsoluteSize.X / math.max(scale, 0.01)
		local half = bar.Size.X.Offset / 2
		local columnsRight = 8 + (self.MenuColumns or 1) * (self.MenuColumnStep or 86)
		local center = math.max(canvasWidth / 2, columnsRight + 12 + half)
		bar.Position = UDim2.new(0, math.floor(center), 1, -10)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutBar)
	if uiScale then
		uiScale:GetPropertyChangedSignal("Scale"):Connect(layoutBar)
	end
	layoutBar()

	-- Swap key hints when the player switches between keyboard and gamepad.
	local function refreshHints()
		local last = UserInputService:GetLastInputType()
		local gamepad = string.sub(last.Name, 1, 7) == "Gamepad"
		for slot, skillSlot in self.Slots do
			skillSlot:SetKeyHint(if gamepad then GAMEPAD_HINTS[slot] else KEYBOARD_HINTS[slot])
		end
	end
	UserInputService.LastInputTypeChanged:Connect(refreshHints)
	refreshHints()
end

function HUD:_buildPotionSlot(parent: Instance, position: UDim2)
	local button = Theme.create("TextButton", {
		Name = "Potion",
		Position = position,
		Size = UDim2.fromOffset(SLOT, SLOT),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		ClipsDescendants = true,
		Text = "",
		Parent = parent,
	})
	Theme.corner(button)
	Theme.stroke(button, Theme.Color.Gold, 0.25, 1)
	-- Flask placeholder: a red disc with a short neck.
	local flask = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = Theme.Color.Health,
		BorderSizePixel = 0,
		Parent = button,
	})
	Theme.round(flask)
	Theme.stroke(flask, Theme.Color.Gold, 0.3, 1)
	Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.56, -10),
		Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = button,
	})
	Theme.label({
		Name = "KeyHint",
		Position = UDim2.fromOffset(4, 1),
		Size = UDim2.fromOffset(30, 18),
		Text = "H",
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
		Parent = button,
	})
	self.PotionCount = Theme.label({
		Name = "Count",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -4, 1, 0),
		Size = UDim2.fromOffset(40, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 4,
		Parent = button,
	})
	Theme.textStroke(self.PotionCount, 0.2, 1)
	self.PotionWipe = Theme.create("Frame", {
		Name = "Cooldown",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Theme.Color.Black,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = button,
	})
	self.PotionSeconds = Theme.label({
		Name = "Seconds",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		Visible = false,
		ZIndex = 3,
		Parent = button,
	})
	Theme.textStroke(self.PotionSeconds, 0.2, 1)
	self.PotionButton = button
	button.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			self.Input:Press("UsePotion")
		end
	end)
end

function HUD:_updatePotion()
	if not self.PotionCount then
		return
	end
	local count = self.Combat:GetStackCount(self.Combat:GetPotionId())
	self.PotionCount.Text = tostring(count)
	self.PotionCount.TextColor3 = if count > 0 then Theme.Color.Text else Theme.Color.TextDim
	self.PotionButton.BackgroundTransparency = if count > 0 then 0.1 else 0.45
end

function HUD:_updatePotionCooldown()
	if not self.PotionWipe then
		return
	end
	local remaining, total = self.Combat:GetPotionCooldown()
	local cooling = remaining > 0 and total > 0
	self.PotionSeconds.Visible = cooling
	if cooling then
		self.PotionWipe.Size = UDim2.fromScale(1, math.clamp(remaining / total, 0, 1))
		self.PotionSeconds.Text = if remaining >= 1 then tostring(math.ceil(remaining)) else string.format("%.1f", remaining)
	else
		self.PotionWipe.Size = UDim2.fromScale(1, 0)
	end
end

return HUD
