-- Always-on HUD, compact (design units; Theme.Layout has the shared sizes).
-- Player card 232 x 84 (phone: 184 x 60, see CARD_SPECS), top-left on every device (the ScreenGui's
-- CoreUISafeInsets keep it below Roblox's top bar):
-- level badge, HP/Mana/Stamina with numbers sized to the bars, a thin emerald XP line, then gold on the left and the
-- weapon schools (Primary / Secondary, hint X) on the right.
-- Menu buttons under the card: Character (unspent-points badge), Inventory, Specialization, Quests, and Party
-- (Slice 6, key P) when the Party panel exists. The party frames slot sits next to them (PartySlot).
-- Mouse/gamepad: one column of 40 (key hints to the right). Touch: one row of four 48s under the card.
-- Status chips (72 x 34): XP boost timer (attribute XPBoostUntil) and "Slowed" (SlowUntil). Mouse/gamepad: right of
-- the card. Touch: right of the menu buttons.
-- The skill bar follows the equipped school (SkillSlot reads Skills[school] through CombatController).
-- Mouse/gamepad only: the skill bar and the potion quick slot (46 each, hint H), bottom-center.
-- The active-synergy badge (SynergyBadge) sits left of the skill bar; hidden while no synergy is active.
-- Touch players get skills, potion and swap in MobileControls.
-- While a panel covers the card (small canvases), UIController calls :SetCovered(true) and the left cluster hides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local SkillSlot = require(script.Parent:WaitForChild("SkillSlot"))
local OriginSlot = require(script.Parent:WaitForChild("OriginSlot"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))
local SynergyBadge = require(script.Parent:WaitForChild("SynergyBadge"))
local RewardFlight = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("RewardFlight"))

local player = Players.LocalPlayer

local KEYBOARD_HINTS = { "1", "2", "3", "4" }
local GAMEPAD_HINTS = { "X", "Y", "LB", "RB" }
local ORIGIN_HINT, ORIGIN_HINT_GAMEPAD = "R", "R3" -- R3 held
local SLOT = Theme.Layout.SkillSlot
local SYNERGY_SIZE = 34

local HUD = {}
HUD.__index = HUD

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

-- opts: Touch (bool), OnMenu, OnInventory, OnSpecialization, OnQuests, OnParty, OnGuild (functions; no Party or
-- Guild button without its callback)
function HUD.new(gui: ScreenGui, registry, opts: { [string]: any })
	local self = setmetatable({}, HUD)
	self.Registry = registry
	self.State = registry.StateController
	self.Combat = registry.CombatController
	self.Input = registry.InputController
	self.Touch = opts.Touch == true
	self._humanoidConnections = {}

	self:_buildStatus(gui)
	self:_buildMenuButtons(gui, opts.OnMenu, opts.OnInventory, opts.OnSpecialization, opts.OnQuests, opts.OnParty, opts.OnGuild)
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
	-- The numbers above are always the server's; a landing XP mote or coin only makes its bar or coin pulse.
	RewardFlight.Landed:Connect(function(kind)
		if kind == "XP" then
			self:_pulseXP()
		elseif kind == "Gold" then
			self:_pulseGold()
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
			if self.Origin then
				self.Origin:Update()
			end
			self:_updatePotionCooldown()
		end)
	end

	return self
end

-- Status block ------------------------------------------------------------------

-- Player card specs (design units). Mouse/gamepad 232 x 84:
--   LVL badge 34 x 45 | HP 15 tall (13 pt numbers), Mana and Stamina 12 tall (11 pt)
--   XP line 3 tall across the card
--   coin + gold on the left, Primary / Secondary weapon (and the X hint) on the right, one 18 tall row.
-- Phone 184 x 60: badge 26 x 31 with just the number, HP 13 tall (11 pt), Mana and Stamina 7 tall without numbers,
-- XP 2, then gold and the weapon on one 12 tall row (no wrapping; the weapon truncates).
local CARD_SPECS = {
	Desktop = {
		Pad = 6,
		BottomPad = 5,
		BadgeW = 34,
		BadgeCaption = true,
		LevelText = 19,
		HpH = 15,
		HpText = 13,
		ResH = 12,
		ResText = 11,
		BarGap = 3,
		XpH = 3,
		RowH = 18,
		GoldText = 13,
		WeaponText = 12,
		Coin = 10,
	},
	Touch = {
		Pad = 5,
		BottomPad = 3,
		BadgeW = 26,
		BadgeCaption = false,
		LevelText = 16,
		HpH = 13,
		HpText = 11,
		ResH = 7,
		ResText = nil,
		BarGap = 2,
		XpH = 2,
		RowH = 12,
		GoldText = 11,
		WeaponText = 10,
		Coin = 8,
	},
}

function HUD:_buildStatus(gui: ScreenGui)
	local layout = Theme.Layout
	local spec = if self.Touch then CARD_SPECS.Touch else CARD_SPECS.Desktop
	self._cardSpec = spec
	local pad = spec.Pad
	local panel = Theme.panel({
		Name = "Status",
		Position = UDim2.fromOffset(layout.Margin, layout.Margin),
		Size = UDim2.fromOffset(layout.CardW, layout.CardH),
		Parent = gui,
	})
	self.StatusPanel = panel

	local barsTop = pad
	local barsHeight = spec.HpH + 2 * spec.ResH + 2 * spec.BarGap

	-- Level badge: double gold frame with the level number ("LVL" caption on mouse/gamepad only).
	local badge = Theme.create("Frame", {
		Name = "LevelBadge",
		Position = UDim2.fromOffset(pad, barsTop),
		Size = UDim2.fromOffset(spec.BadgeW, barsHeight),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Parent = panel,
	})
	Theme.stroke(badge, Theme.Color.Gold, 0.1, 1)
	local inner = Theme.create("Frame", {
		Name = "Inner",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundTransparency = 1,
		Parent = badge,
	})
	Theme.stroke(inner, Theme.Color.GoldDim, 0.45, 1)
	if spec.BadgeCaption then
		Theme.label({
			Name = "Caption",
			Position = UDim2.fromOffset(0, 4),
			Size = UDim2.new(1, 0, 0, 11),
			Text = "LVL",
			TextSize = 10,
			TextColor3 = Theme.Color.TextDim,
			Parent = badge,
		})
	end
	self.LevelLabel = Theme.label({
		Name = "Level",
		Position = if spec.BadgeCaption then UDim2.fromOffset(0, 16) else UDim2.new(),
		Size = if spec.BadgeCaption then UDim2.new(1, 0, 0, 24) else UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = spec.LevelText,
		TextColor3 = Theme.Color.Gold,
		Text = "1",
		Parent = badge,
	})

	local x = pad + spec.BadgeW + pad
	local width = layout.CardW - x - pad
	self.HealthBar = Theme.bar({
		Parent = panel,
		Name = "Health",
		Position = UDim2.fromOffset(x, barsTop),
		Size = UDim2.fromOffset(width, spec.HpH),
		Color = Theme.Color.Health,
		Trail = true,
		TextSize = spec.HpText,
	})
	self.ManaBar = Theme.bar({
		Parent = panel,
		Name = "Mana",
		Position = UDim2.fromOffset(x, barsTop + spec.HpH + spec.BarGap),
		Size = UDim2.fromOffset(width, spec.ResH),
		Color = Theme.Color.Mana,
		ShowText = spec.ResText ~= nil,
		TextSize = spec.ResText,
	})
	self.StaminaBar = Theme.bar({
		Parent = panel,
		Name = "Stamina",
		Position = UDim2.fromOffset(x, barsTop + spec.HpH + spec.ResH + 2 * spec.BarGap),
		Size = UDim2.fromOffset(width, spec.ResH),
		Color = Theme.Color.Stamina,
		ShowText = spec.ResText ~= nil,
		TextSize = spec.ResText,
	})

	-- Thin emerald XP line under the bars.
	local xpTop = barsTop + barsHeight + 4
	local xpTrack = Theme.create("Frame", {
		Name = "XP",
		Position = UDim2.fromOffset(pad, xpTop),
		Size = UDim2.new(1, -2 * pad, 0, spec.XpH),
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
	self.XPGlow = Theme.create("UIStroke", {
		Color = Theme.Color.Emerald,
		Transparency = 0.6,
		Thickness = 1,
		Parent = self.XPFill,
	})

	-- Bottom row: gold on the left, weapons on the right (CardH = rowTop + RowH + BottomPad).
	local rowTop = xpTop + spec.XpH + 3
	local rowHeight = spec.RowH
	local goldRow = Theme.create("Frame", {
		Name = "Gold",
		Position = UDim2.fromOffset(pad, rowTop),
		Size = UDim2.fromOffset(0, rowHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Parent = panel,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = goldRow,
	})
	-- Coin placeholder: a small gold diamond (needs a real icon later).
	local coin = Theme.create("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(spec.Coin, spec.Coin),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = goldRow,
	})
	local diamond = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(spec.Coin - 3, spec.Coin - 3),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = coin,
	})
	self.CoinScale = Theme.create("UIScale", { Parent = diamond }) -- _pulseGold; inside the coin, so the row keeps still
	self.GoldLabel = Theme.label({
		Name = "Amount",
		Size = UDim2.fromOffset(0, rowHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Theme.Font.Bold,
		TextSize = spec.GoldText,
		TextColor3 = Theme.Color.Gold,
		Text = "-",
		LayoutOrder = 2,
		Parent = goldRow,
	})

	-- Weapons: Primary (bright) / Secondary (dim), right-aligned, with the swap key hint at the far right.
	-- Its left edge follows the gold amount (_updateGold), so long names truncate instead of overlapping it.
	local showHint = not self.Touch and UserInputService.KeyboardEnabled
	self._weaponRight = pad + (if showHint then 14 else 0)
	self._rowTop = rowTop
	self._rowHeight = rowHeight
	self.WeaponLabel = Theme.label({
		Name = "Weapons",
		Position = UDim2.fromOffset(70, rowTop),
		Size = UDim2.new(1, -(70 + self._weaponRight), 0, rowHeight),
		TextSize = spec.WeaponText,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		RichText = true,
		Parent = panel,
	})
	if showHint then
		Theme.label({
			Name = "SwapHint",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -pad, 0, rowTop),
			Size = UDim2.fromOffset(14, rowHeight),
			Text = "X",
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Color.TextDim,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = panel,
		})
	end
end

-- Hides the card, the menu buttons and the chips while a panel covers them (small canvases; UIController).
function HUD:SetCovered(covered: boolean)
	self.StatusPanel.Visible = not covered
	for _, button in self.MenuButtons do
		button.Visible = not covered
	end
	self.PartySlot.Visible = not covered
	self.ChipsCovered = covered
	self:_updateChips()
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

-- An XP mote landed: the XP line lights up and settles.
function HUD:_pulseXP()
	self.XPFill.BackgroundColor3 = Theme.Color.Emerald:Lerp(Color3.new(1, 1, 1), 0.65)
	self.XPGlow.Transparency = 0
	self.XPGlow.Thickness = 2
	Theme.tween(self.XPFill, 0.35, { BackgroundColor3 = Theme.Color.Emerald })
	Theme.tween(self.XPGlow, 0.35, { Transparency = 0.6, Thickness = 1 })
end

-- A coin landed: the coin bumps and the amount flashes.
function HUD:_pulseGold()
	self.CoinScale.Scale = 1.5
	self.GoldLabel.TextColor3 = Theme.Color.Gold:Lerp(Color3.new(1, 1, 1), 0.7)
	Theme.tween(self.CoinScale, 0.3, { Scale = 1 })
	Theme.tween(self.GoldLabel, 0.35, { TextColor3 = Theme.Color.Gold })
end

function HUD:_updateGold()
	local gold = self.State:Get("Gold")
	if typeof(gold) == "number" then
		self.GoldLabel.Text = Theme.formatNumber(gold)
	end
	-- Weapon text starts right after the coin, the amount and a gap (design units).
	local spec = self._cardSpec
	local amount = TextService:GetTextSize(self.GoldLabel.Text, spec.GoldText, Theme.Font.Bold, Vector2.new(1000, 100))
	local left = spec.Pad + spec.Coin + 5 + math.ceil(amount.X) + 8
	self.WeaponLabel.Position = UDim2.fromOffset(left, self._rowTop)
	self.WeaponLabel.Size = UDim2.new(1, -(left + self._weaponRight), 0, self._rowHeight)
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
			'%s <font color="%s">/ %s</font>',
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

-- Square menu button with a key hint to its right (keyboard only). The placeholder icon parts are drawn for a
-- 56 px button inside `icon`, which a UIScale shrinks to the button's size.
local ICON_DESIGN = 56

local function menuButton(gui: ScreenGui, name: string, size: number, position: UDim2, anchor: Vector2, hint: string?)
	local button = Theme.button({
		Name = name,
		AnchorPoint = anchor,
		Position = position,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Parent = gui,
	})
	local icon = Theme.create("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(ICON_DESIGN, ICON_DESIGN),
		BackgroundTransparency = 1,
		Parent = button,
	})
	Theme.create("UIScale", { Scale = size / ICON_DESIGN, Parent = icon })
	if hint then
		Theme.label({
			Name = "KeyHint",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, 5, 0.5, 0),
			Size = UDim2.fromOffset(14, 14),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = hint,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Color.TextDim,
			Parent = button,
		})
	end
	return button, icon
end

function HUD:_buildMenuButtons(
	gui: ScreenGui,
	onMenu: (() -> ())?,
	onInventory: (() -> ())?,
	onSpecialization: (() -> ())?,
	onQuests: (() -> ())?,
	onParty: (() -> ())?,
	onGuild: (() -> ())?
)
	local layout = Theme.Layout
	local keyboard = not self.Touch and UserInputService.KeyboardEnabled
	local size = if self.Touch then layout.MenuButtonTouch else layout.MenuButton
	local step = size + layout.MenuGap
	local anchor = Vector2.zero
	local top = Theme.cardBottom() + layout.Margin
	local positionAt
	if self.Touch then
		-- One row under the phone card: x 8..218 (x 8..272 with Party, x 8..326 with Party and Guild), y 76..124 of
		-- the 720 x 330 canvas (48 units = 44+ pt on a phone). The phone canvas is ~720 wide at every phone size
		-- (Theme.computeScale fits 720 x 330), so six buttons stay one row; no wrap is needed.
		positionAt = function(index: number): UDim2
			return UDim2.fromOffset(layout.Margin + (index - 1) * step, top)
		end
	else
		-- One column on the left edge under the card: y 100..278 (y 100..324 with Party, y 100..370 with Guild), key
		-- hints to the right; it wraps into a second column on short windows (below).
		positionAt = function(index: number): UDim2
			return UDim2.fromOffset(layout.Margin, top + (index - 1) * step)
		end
	end
	self.MenuButtonSize = size
	self.MenuButtonStep = step

	local character, characterIcon = menuButton(gui, "CharacterButton", size, positionAt(1), anchor, if keyboard then "C" else nil)
	-- Person silhouette placeholder (head + shoulders) until a real icon exists.
	local head = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = characterIcon,
	})
	Theme.round(head)
	local body = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 29),
		Size = UDim2.fromOffset(28, 15),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = characterIcon,
	})
	Theme.corner(body, UDim.new(0, 7))

	-- Unspent points badge.
	local badgeSize = if self.Touch then 20 else 18
	local badge = Theme.create("Frame", {
		Name = "PointsBadge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -2, 0, 2),
		Size = UDim2.fromOffset(badgeSize, badgeSize),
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
		TextSize = Theme.TextSize.Tiny + 1,
		TextColor3 = Theme.Color.PanelDeep,
		ZIndex = 4,
		Parent = badge,
	})
	character.Activated:Connect(function()
		if onMenu then
			onMenu()
		end
	end)

	local inventory, inventoryIcon = menuButton(gui, "InventoryButton", size, positionAt(2), anchor, if keyboard then "I" else nil)
	-- Bag placeholder: body + handle, until a real icon exists.
	local bag = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 22),
		Size = UDim2.fromOffset(28, 22),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = inventoryIcon,
	})
	Theme.corner(bag, UDim.new(0, 4))
	local handle = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Parent = inventoryIcon,
	})
	Theme.round(handle)
	Theme.stroke(handle, Theme.Color.Gold, 0, 2)
	inventory.Activated:Connect(function()
		if onInventory then
			onInventory()
		end
	end)

	local specialization, specializationIcon =
		menuButton(gui, "SpecializationButton", size, positionAt(3), anchor, if keyboard then "K" else nil)
	-- Crossed blades placeholder, until a real icon exists.
	for _, rotation in { 45, -45 } do
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(32, 4),
			Rotation = rotation,
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Parent = specializationIcon,
		})
	end
	Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = specializationIcon,
	})
	specialization.Activated:Connect(function()
		if onSpecialization then
			onSpecialization()
		end
	end)

	local quests, questsIcon = menuButton(gui, "QuestsButton", size, positionAt(4), anchor, if keyboard then "J" else nil)
	-- Scroll placeholder: a parchment block with three lines, until a real icon exists.
	local scroll = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(26, 30),
		BackgroundTransparency = 1,
		Parent = questsIcon,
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

	self.MenuButtons = { character, inventory, specialization, quests }

	-- Slice 6: Party (key P), only when the Party panel exists.
	if onParty then
		local party, partyIcon = menuButton(gui, "PartyButton", size, positionAt(5), anchor, if keyboard then "P" else nil)
		-- Group placeholder: two dim companions behind a bright figure, until a real icon exists.
		for _, side in { -1, 1 } do
			local sideHead = Theme.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, side * 13, 0, 15),
				Size = UDim2.fromOffset(10, 10),
				BackgroundColor3 = Theme.Color.GoldDim,
				BorderSizePixel = 0,
				Parent = partyIcon,
			})
			Theme.round(sideHead)
			local sideBody = Theme.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, side * 13, 0, 27),
				Size = UDim2.fromOffset(16, 13),
				BackgroundColor3 = Theme.Color.GoldDim,
				BorderSizePixel = 0,
				Parent = partyIcon,
			})
			Theme.corner(sideBody, UDim.new(0, 5))
		end
		local frontHead = Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 12),
			Size = UDim2.fromOffset(13, 13),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = partyIcon,
		})
		Theme.round(frontHead)
		Theme.stroke(frontHead, Theme.Color.Panel, 0, 1.5)
		local frontBody = Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 28),
			Size = UDim2.fromOffset(22, 15),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = partyIcon,
		})
		Theme.corner(frontBody, UDim.new(0, 6))
		Theme.stroke(frontBody, Theme.Color.Panel, 0, 1.5)
		party.Activated:Connect(onParty)
		table.insert(self.MenuButtons, party)
	end

	-- Slice 8: Guild (key G), only when the Guild panel exists. Banner placeholder: a cloth hanging from a rod with
	-- a swallowtail notch and a diamond mark. No pole through it, so nothing reads as a cross.
	if onGuild then
		local slot = #self.MenuButtons + 1
		local guild, guildIcon = menuButton(gui, "GuildButton", size, positionAt(slot), anchor, if keyboard then "G" else nil)
		local rod = Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 13),
			Size = UDim2.fromOffset(34, 4),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = guildIcon,
		})
		Theme.corner(rod, UDim.new(0, 2))
		for _, side in { -1, 1 } do
			local knob = Theme.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, side * 18, 0, 13),
				Size = UDim2.fromOffset(6, 6),
				BackgroundColor3 = Theme.Color.Gold,
				BorderSizePixel = 0,
				ZIndex = 2,
				Parent = guildIcon,
			})
			Theme.round(knob)
		end
		local cloth = Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 14),
			Size = UDim2.fromOffset(24, 30),
			BackgroundColor3 = Theme.Color.GoldDim,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Parent = guildIcon,
		})
		-- Swallowtail: a panel-coloured diamond cuts a V into the cloth's lower edge.
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 1, 1),
			Size = UDim2.fromOffset(12, 12),
			Rotation = 45,
			BackgroundColor3 = Theme.Color.Panel,
			BorderSizePixel = 0,
			Parent = cloth,
		})
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 11),
			Size = UDim2.fromOffset(8, 8),
			Rotation = 45,
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Parent = cloth,
		})
		guild.Activated:Connect(onGuild)
		table.insert(self.MenuButtons, guild)
	end

	-- Slot for the Slice 6 party frames (PartyFrames, built by UIController): under the card, right of the menu
	-- column on mouse/gamepad (follows the column when it wraps); on phones the top strip right of the card.
	self.PartySlot = Theme.create("Frame", {
		Name = "PartyFramesSlot",
		Position = if self.Touch
			then UDim2.fromOffset(Theme.cardRight() + layout.Margin, layout.Margin)
			else UDim2.fromOffset(layout.Margin + size + 24, top),
		Size = if self.Touch then UDim2.fromOffset(176, layout.CardH) else UDim2.fromOffset(168, 0),
		AutomaticSize = if self.Touch then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = gui,
	})

	-- Mouse/gamepad: wrap the column into a second one when the canvas is too short for all buttons (small windows).
	if not self.Touch then
		local buttons = self.MenuButtons
		local columnStep = if keyboard then size + 24 else step
		local function layoutColumn()
			local canvasHeight = Theme.canvasSize(gui).Y
			local perColumn = math.clamp(math.floor((canvasHeight - top) / step), 1, #buttons)
			self.MenuColumns = math.ceil(#buttons / perColumn)
			self.MenuColumnStep = columnStep
			for index, button in buttons do
				local column = (index - 1) // perColumn
				local row = (index - 1) % perColumn
				button.Position = UDim2.fromOffset(layout.Margin + column * columnStep, top + row * step)
			end
			self.PartySlot.Position = UDim2.fromOffset(layout.Margin + self.MenuColumns * columnStep, top)
		end
		local uiScale = gui:FindFirstChildOfClass("UIScale")
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutColumn)
		if uiScale then
			uiScale:GetPropertyChangedSignal("Scale"):Connect(layoutColumn)
		end
		layoutColumn()
	end
end

-- Status chips (XP boost, Slowed) ------------------------------------------------------

local CHIP_W = 72
local CHIP_H = 34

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
		Position = UDim2.fromOffset(0, 2),
		Size = UDim2.new(1, 0, 0, 13),
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = captionColor,
		Parent = frame,
	})
	local value = Theme.label({
		Name = "Value",
		Position = UDim2.fromOffset(0, 15),
		Size = UDim2.new(1, 0, 0, 17),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Small,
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
	local layout = Theme.Layout
	if self.Touch then
		-- Right of the menu row: x 226..376 with four buttons, x 280..430 with five (Party), x 334..484 with six
		-- (Guild). ChipsRight tells UIController where the phone toast column may start.
		local count = #self.MenuButtons
		local rowRight = layout.Margin + count * self.MenuButtonSize + (count - 1) * layout.MenuGap
		row.Position = UDim2.fromOffset(rowRight + layout.Margin, Theme.cardBottom() + layout.Margin)
		self.ChipsRight = rowRight + layout.Margin + 2 * CHIP_W + 6
	else
		-- Right of the card: x 248..398, y 8..42.
		row.Position = UDim2.fromOffset(Theme.cardRight() + layout.Margin, layout.Margin)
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
	if self.ChipsCovered then
		self.ChipRow.Visible = false
		return
	end
	self.BoostChip.Visible = boostLeft > 0
	if boostLeft > 0 then
		self.BoostValue.Text = formatTime(boostLeft)
	end
	local slow, slowLeft = self.Combat:GetSlow()
	self.SlowChip.Visible = slow > 0
	if slow > 0 then
		self.SlowValue.Text = string.format("-%d%% %.1f", math.floor(slow * 100 + 0.5), slowLeft)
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
	local gap = 6
	local potionGap = 12
	local bar = Theme.create("Frame", {
		Name = "SkillBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Layout.Margin),
		Size = UDim2.fromOffset(5 * SLOT + 3 * gap + potionGap, SLOT),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	for slot = 1, 4 do
		table.insert(self.Slots, SkillSlot.new({
			Parent = bar,
			Slot = slot,
			Size = SLOT,
			Position = UDim2.fromOffset((slot - 1) * (SLOT + gap), 0),
			KeyHint = KEYBOARD_HINTS[slot],
			Combat = self.Combat,
			-- Clicking a slot also casts it (the click is processed by the UI, so it is not an Attack).
			OnPress = function()
				self.Input:Press("Skill" .. slot)
			end,
		}))
	end
	self:_buildPotionSlot(bar, UDim2.fromOffset(4 * (SLOT + gap) - gap + potionGap, 0))
	self.Synergy = SynergyBadge.new(self.Registry, {
		Parent = bar,
		Size = SYNERGY_SIZE,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0, -potionGap, 1, 0),
	})

	-- Centered, but never over the left menu column (and its key hints) on narrow windows.
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	local function layoutBar()
		local canvasWidth = Theme.canvasSize(gui).X
		local half = bar.Size.X.Offset / 2
		local columnsRight = Theme.Layout.Margin + (self.MenuColumns or 1) * (self.MenuColumnStep or 64)
		-- 12 clear of the menu column, counting the synergy badge on the bar's left.
		local center = math.max(canvasWidth / 2, columnsRight + 12 + SYNERGY_SIZE + potionGap + half)
		bar.Position = UDim2.new(0, math.floor(center), 1, -Theme.Layout.Margin)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutBar)
	if uiScale then
		uiScale:GetPropertyChangedSignal("Scale"):Connect(layoutBar)
	end
	layoutBar()

	-- The Origin button right of the potion; the bar is as wide as what it shows.
	local width = bar.Size.X.Offset
	self.Origin = OriginSlot.new({
		Parent = bar,
		Size = SLOT,
		Position = UDim2.fromOffset(width + gap, 0),
		KeyHint = ORIGIN_HINT,
		Combat = self.Combat,
		State = self.State,
		OnPress = function()
			self.Input:Press("Origin")
		end,
		OnVisible = function(visible: boolean)
			bar.Size = UDim2.fromOffset(if visible then width + gap + SLOT else width, SLOT)
			layoutBar()
		end,
	})

	-- Swap key hints when the player switches between keyboard and gamepad.
	local function refreshHints()
		local last = UserInputService:GetLastInputType()
		local gamepad = string.sub(last.Name, 1, 7) == "Gamepad"
		for slot, skillSlot in self.Slots do
			skillSlot:SetKeyHint(if gamepad then GAMEPAD_HINTS[slot] else KEYBOARD_HINTS[slot])
		end
		self.Origin:SetKeyHint(if gamepad then ORIGIN_HINT_GAMEPAD else ORIGIN_HINT)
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
	-- Flask placeholder: a red disc with a short neck (sized to the slot).
	local flaskSize = math.floor(SLOT * 0.38)
	local flask = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromOffset(flaskSize, flaskSize),
		BackgroundColor3 = Theme.Color.Health,
		BorderSizePixel = 0,
		Parent = button,
	})
	Theme.round(flask)
	Theme.stroke(flask, Theme.Color.Gold, 0.3, 1)
	Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.56, -math.floor(flaskSize / 2) + 2),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Parent = button,
	})
	local small = SkillSlot.smallText(SLOT)
	Theme.label({
		Name = "KeyHint",
		Position = UDim2.fromOffset(3, 1),
		Size = UDim2.fromOffset(20, small + 2),
		Text = "H",
		TextSize = small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
		Parent = button,
	})
	self.PotionCount = Theme.label({
		Name = "Count",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -3, 1, 0),
		Size = UDim2.fromOffset(30, small + 4),
		Font = Theme.Font.Bold,
		TextSize = small + 1,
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
		TextSize = SkillSlot.bigText(SLOT),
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
