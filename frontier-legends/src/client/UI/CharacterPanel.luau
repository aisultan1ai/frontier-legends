-- Character panel (C key, D-pad up or the HUD menu button): level, unspent points, the 4 primary stats
-- with "+" buttons (AllocateStat), derived stats from Formulas.DerivedStats, and "Reset points" (RespecStats).
-- Right edge: the four armour slots. A worn piece opens the inventory on it, an empty slot shows what fits there
-- (OnArmorSlot, set by UIController). The stats include what the armour adds.
-- The client only displays and asks; the server checks points, safe zone and everything else.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local PANEL_WIDTH = 684 -- 600 of stats plus the armour column
local ARMOR_X = 602
local SLOT_W, SLOT_H, SLOT_GAP = 66, 52, 4
local PANEL_HEIGHT = 300
local CLICK_COOLDOWN = 0.12 -- seconds between "+" presses (server rate limit is 10/s)

local STAT_LABELS = {
	Strength = "Strength",
	Agility = "Agility",
	Intelligence = "Intelligence",
	Defense = "Defense",
}

local CharacterPanel = {}
CharacterPanel.__index = CharacterPanel

function CharacterPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, CharacterPanel)
	self.State = registry.StateController
	self.IsOpen = false
	self._lastClick = 0
	self._plusButtons = {}
	self._statValues = {}
	self._derivedValues = {}

	-- Invisible backdrop (no dimming): blocks world clicks while the panel is open; tapping it closes the panel.
	self.Backdrop = Theme.create("TextButton", {
		Name = "CharacterBackdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Black,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	self.Backdrop.Activated:Connect(function()
		self:Close()
	end)

	local panel = Theme.panel({
		Name = "CharacterPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT),
		BackgroundTransparency = 0,
		Visible = false,
		ZIndex = 21,
		Parent = gui,
	})
	self.Panel = panel
	self.Gui = gui
	local function relayout()
		if self.IsOpen then
			panel.Position = (Theme.placeWindow(gui, Vector2.new(PANEL_WIDTH, PANEL_HEIGHT)))
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	if uiScale then
		uiScale:GetPropertyChangedSignal("Scale"):Connect(relayout)
	end

	self:_buildHeader(panel)
	self:_buildStats(panel)
	self:_buildDerived(panel)
	self:_buildArmor(panel)

	self.State.Changed:Connect(function(key)
		local shown = key == "Level"
			or key == "UnspentPoints"
			or key == "Allocated"
			or key == "Armor"
			or key == "Inventory"
		if self.IsOpen and (key == "*" or shown) then
			self:Refresh()
		end
	end)

	return self
end

-- Layout -----------------------------------------------------------------------

function CharacterPanel:_buildHeader(panel: Frame)
	Theme.title({
		Name = "Title",
		Position = UDim2.fromOffset(20, 8),
		Size = UDim2.fromOffset(130, 40),
		Text = "Character",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 22,
		Parent = panel,
	})
	self.LevelLabel = Theme.label({
		Name = "Level",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -64, 0, 8),
		Size = UDim2.fromOffset(160, 40),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Text,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "Level 1",
		ZIndex = 22,
		Parent = panel,
	})

	-- Settings (volumes, camera shake, hit-stop): UIController sets OnSettings to open the Settings window.
	local settings = Theme.button({
		Name = "Settings",
		Position = UDim2.fromOffset(156, 10),
		Size = UDim2.fromOffset(108, 36),
		Text = "Settings",
		TextSize = Theme.TextSize.Caption,
		ZIndex = 22,
		Parent = panel,
	})
	settings.Activated:Connect(function()
		if self.OnSettings then
			self.OnSettings()
		end
	end)

	-- Close button: an X drawn with two thin gold lines.
	local close = Theme.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = Theme.Color.Panel,
		ZIndex = 22,
		Parent = panel,
	})
	for _, rotation in { 45, -45 } do
		Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(20, 2),
			Rotation = rotation,
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			ZIndex = 23,
			Parent = close,
		})
	end
	close.Activated:Connect(function()
		self:Close()
	end)

	Theme.line({
		Position = UDim2.fromOffset(16, 54),
		Size = UDim2.new(1, -32, 0, 1),
		ZIndex = 22,
		Parent = panel,
	})
end

function CharacterPanel:_buildStats(panel: Frame)
	local column = Theme.create("Frame", {
		Name = "Primary",
		Position = UDim2.fromOffset(20, 64),
		Size = UDim2.fromOffset(280, 224),
		BackgroundTransparency = 1,
		ZIndex = 22,
		Parent = panel,
	})

	Theme.label({
		Name = "PointsCaption",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(190, 28),
		Text = "Available points",
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 22,
		Parent = column,
	})
	self.PointsLabel = Theme.label({
		Name = "Points",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(80, 28),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Emerald,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0",
		ZIndex = 22,
		Parent = column,
	})

	for index, stat in Balance.PrimaryStats do
		local row = Theme.create("Frame", {
			Name = stat,
			Position = UDim2.fromOffset(0, 34 + (index - 1) * 48),
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = Theme.Color.PanelRaised,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			ZIndex = 22,
			Parent = column,
		})
		Theme.label({
			Name = "Name",
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(0, 140, 1, 0),
			Text = STAT_LABELS[stat] or stat,
			TextSize = Theme.TextSize.Body,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 23,
			Parent = row,
		})
		self._statValues[stat] = Theme.label({
			Name = "Value",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -60, 0, 0),
			Size = UDim2.new(0, 84, 1, 0),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			TextColor3 = Theme.Color.Text,
			TextXAlignment = Enum.TextXAlignment.Right,
			RichText = true,
			Text = "-",
			ZIndex = 23,
			Parent = row,
		})
		local plus = Theme.button({
			Name = "Add",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -2, 0.5, 0),
			Size = UDim2.fromOffset(44, 40),
			Text = "+",
			TextSize = Theme.TextSize.Large,
			TextColor3 = Theme.Color.Emerald,
			ZIndex = 23,
			Parent = row,
		})
		plus.Activated:Connect(function()
			self:_allocate(stat)
		end)
		self._plusButtons[stat] = plus
	end
end

local DERIVED_ROWS = {
	{ Key = "MaxHealth", Label = "Health" },
	{ Key = "MaxMana", Label = "Mana" },
	{ Key = "MaxStamina", Label = "Stamina" },
	{ Key = "CritChance", Label = "Crit chance" },
	{ Key = "Reduction", Label = "Damage reduction" },
}

function CharacterPanel:_buildDerived(panel: Frame)
	-- Thin vertical divider between the columns.
	Theme.line({
		Position = UDim2.fromOffset(316, 68),
		Size = UDim2.fromOffset(1, 216),
		ZIndex = 22,
		Parent = panel,
	})

	local column = Theme.create("Frame", {
		Name = "Derived",
		Position = UDim2.fromOffset(334, 64),
		Size = UDim2.fromOffset(246, 224),
		BackgroundTransparency = 1,
		ZIndex = 22,
		Parent = panel,
	})
	Theme.label({
		Name = "Caption",
		Size = UDim2.fromOffset(246, 28),
		Text = "Attributes",
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 22,
		Parent = column,
	})
	for index, row in DERIVED_ROWS do
		local y = 30 + (index - 1) * 26
		Theme.label({
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.fromOffset(160, 26),
			Text = row.Label,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 22,
			Parent = column,
		})
		self._derivedValues[row.Key] = Theme.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, y),
			Size = UDim2.fromOffset(90, 26),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "-",
			ZIndex = 22,
			Parent = column,
		})
	end

	-- Reset points: free, but the server accepts it only inside a SafeZone (town).
	local reset = Theme.button({
		Name = "Reset",
		Position = UDim2.fromOffset(0, 168),
		Size = UDim2.fromOffset(150, 44),
		Text = "Reset points",
		ZIndex = 22,
		Parent = column,
	})
	reset.Activated:Connect(function()
		if reset.Active then
			Net.send("RespecStats")
		end
	end)
	self.ResetButton = reset
	Theme.label({
		Name = "ResetNote",
		Position = UDim2.fromOffset(158, 164),
		Size = UDim2.fromOffset(92, 52),
		Text = "Free.\nTown only.",
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		ZIndex = 22,
		Parent = column,
	})
end

-- Four slots, top to bottom like on a body: Helmet, Chest, Boots, Accessory.
function CharacterPanel:_buildArmor(panel: Frame)
	Theme.line({
		Position = UDim2.fromOffset(ARMOR_X - 11, 68),
		Size = UDim2.fromOffset(1, 216),
		ZIndex = 22,
		Parent = panel,
	})
	self._armorSlots = {}
	for index, slot in ItemInfo.ArmorSlots do
		local button = Theme.create("TextButton", {
			Name = slot,
			Position = UDim2.fromOffset(ARMOR_X, 64 + (index - 1) * (SLOT_H + SLOT_GAP)),
			Size = UDim2.fromOffset(SLOT_W, SLOT_H),
			BackgroundColor3 = Theme.Color.PanelDeep,
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 22,
			Parent = panel,
		})
		local stroke = Theme.stroke(button, Theme.Color.GoldDim, 0.4, 1)
		local initials = Theme.label({
			Name = "Initials",
			Position = UDim2.fromOffset(0, 2),
			Size = UDim2.new(1, 0, 0, 32),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			ZIndex = 23,
			Parent = button,
		})
		local enhance = Theme.label({
			Name = "Enhance",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 2),
			Size = UDim2.fromOffset(28, 14),
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Color.Gold,
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 23,
			Parent = button,
		})
		Theme.label({
			Name = "Slot",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -3),
			Size = UDim2.new(1, 0, 0, 14),
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Color.TextDim,
			Text = slot,
			ZIndex = 23,
			Parent = button,
		})
		button.Activated:Connect(function()
			if self.OnArmorSlot then
				local piece = ItemInfo.armorPiece(self.State.Data, slot)
				self.OnArmorSlot(slot, if piece then piece.Key else nil)
			end
		end)
		self._armorSlots[slot] = { Stroke = stroke, Initials = initials, Enhance = enhance }
	end
end

function CharacterPanel:_refreshArmor(data: any)
	for slot, view in self._armorSlots do
		local piece = ItemInfo.armorPiece(data, slot)
		local instance = piece and piece.Instance
		if piece then
			view.Initials.Text = ItemInfo.initials(piece.Name)
			view.Initials.TextColor3 = ItemInfo.rarityColor(piece.Rarity)
			view.Stroke.Color = ItemInfo.qualityColor(instance and instance.Quality)
			view.Stroke.Transparency = 0
		else
			view.Initials.Text = "+"
			view.Initials.TextColor3 = Theme.Color.GoldDim
			view.Stroke.Color = Theme.Color.GoldDim
			view.Stroke.Transparency = 0.4
		end
		local level = instance and instance.Enhance
		view.Enhance.Text = if typeof(level) == "number" and level > 0 then "+" .. level else ""
	end
end

-- Behaviour --------------------------------------------------------------------

function CharacterPanel:_allocate(stat: string)
	local points = self.State:Get("UnspentPoints")
	if typeof(points) ~= "number" or points <= 0 then
		return
	end
	local now = os.clock()
	if now - self._lastClick < CLICK_COOLDOWN then
		return
	end
	self._lastClick = now
	Net.send("AllocateStat", stat, 1)
end

local function setActive(button: TextButton, active: boolean)
	button.Active = active
	button.AutoButtonColor = false
	button.TextTransparency = if active then 0 else 0.6
end

function CharacterPanel:Refresh()
	local data = self.State.Data
	if typeof(data) ~= "table" then
		self.LevelLabel.Text = "Loading..."
		for _, button in self._plusButtons do
			setActive(button, false)
		end
		setActive(self.ResetButton, false)
		return
	end

	local level = if typeof(data.Level) == "number" then data.Level else 1
	local allocated = if typeof(data.Allocated) == "table" then data.Allocated else {}
	local points = if typeof(data.UnspentPoints) == "number" then data.UnspentPoints else 0
	local gear = ItemInfo.gearStats(data)
	local derived = Formulas.DerivedStats(level, allocated, gear)
	self:_refreshArmor(data)

	self.LevelLabel.Text = "Level " .. level
	self.PointsLabel.Text = tostring(points)
	self.PointsLabel.TextColor3 = if points > 0 then Theme.Color.Emerald else Theme.Color.TextDim

	local spent = 0
	for _, stat in Balance.PrimaryStats do
		local value = (derived :: any)[stat]
		-- The total, with the part that comes from armour behind it.
		local bonus = gear[stat] or 0
		self._statValues[stat].Text = if typeof(value) ~= "number"
			then "-"
			elseif bonus > 0
			then string.format(
				'%s <font size="13" color="#2ECC8C">+%s</font>',
				ItemInfo.statNumber(value),
				ItemInfo.statNumber(bonus)
			)
			else ItemInfo.statNumber(value)
		setActive(self._plusButtons[stat], points > 0)
		local n = allocated[stat]
		if typeof(n) == "number" then
			spent += n
		end
	end
	setActive(self.ResetButton, spent > 0)

	local values = self._derivedValues
	values.MaxHealth.Text = Theme.formatNumber(derived.MaxHealth)
	values.MaxMana.Text = Theme.formatNumber(derived.MaxMana)
	values.MaxStamina.Text = Theme.formatNumber(derived.MaxStamina)
	values.CritChance.Text = string.format("%.1f%%", derived.CritChance * 100)
	values.Reduction.Text = string.format("%.1f%%", (1 - Formulas.DamageTaken(derived.Defense)) * 100)
end

function CharacterPanel:Open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	self:Refresh()
	self.Backdrop.Visible = true
	self.Panel.Visible = true
	-- Short slide-in.
	-- Centred, but clear of the player card when the canvas has room (Theme.placeWindow).
	local goal = Theme.placeWindow(self.Gui, Vector2.new(PANEL_WIDTH, PANEL_HEIGHT))
	self.Panel.Position = goal + UDim2.fromOffset(0, 14)
	Theme.tween(self.Panel, 0.16, { Position = goal })
	-- Gamepad: put the selection on the first "+" so the panel can be used without a cursor.
	local last = UserInputService:GetLastInputType()
	if string.sub(last.Name, 1, 7) == "Gamepad" then
		GuiService.SelectedObject = self._plusButtons[Balance.PrimaryStats[1]]
	end
end

function CharacterPanel:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self.Backdrop.Visible = false
	self.Panel.Visible = false
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(self.Panel) then
		GuiService.SelectedObject = nil
	end
end

function CharacterPanel:Toggle()
	if self.IsOpen then
		self:Close()
	else
		self:Open()
	end
end

return CharacterPanel
