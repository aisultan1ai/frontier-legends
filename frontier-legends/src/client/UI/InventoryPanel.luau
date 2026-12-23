-- Inventory (I key, D-pad left or the HUD bag button): a 60-slot grid with category tabs, item details,
-- Equip / Use, and Sell while a Shop interaction is open. Armour (its own tab) has one Equip / Unequip button, and its
-- stats are compared with the piece worn in that slot. :ShowArmor(slot, key?) opens it filtered to one slot. Fits the 720 x 330 canvas; buttons are 56 px.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemDisplay = require(Shared:WaitForChild("Data"):WaitForChild("ItemDisplay"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local CELL = 56
local CELL_GAP = 6
local TAB_W = 64
local GRID_X = 2 * TAB_W + 6 + 8 -- 142
local GRID_W = 4 * CELL + 3 * CELL_GAP + 8 + 8 -- 4 columns + padding + scroll bar
local DETAIL_X = GRID_X + GRID_W + 8
local DETAIL_W = 676 - DETAIL_X

-- Short labels so every tab fits a 64 x 56 square.
local TAB_LABELS = {
	All = "All",
	Weapons = "Arms",
	Armor = "Armor",
	Ore = "Ore",
	Crystal = "Crystal",
	Wood = "Wood",
	Herbs = "Herbs",
	["Monster Parts"] = "Parts",
	Materials = "Mats",
	Consumables = "Potions",
	Quest = "Quest",
}

local InventoryPanel = {}
InventoryPanel.__index = InventoryPanel

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

function InventoryPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, InventoryPanel)
	self.State = registry.StateController
	self.Interaction = registry.InteractionController
	self.Input = registry.InputController
	self.Category = "All"
	self.SlotFilter = nil :: string? -- an armour slot, set by :ShowArmor, cleared by any tab
	self.SelectedKey = nil :: string?
	self.SellCount = 1
	self.IsOpen = false

	self.Window = Widgets.window(gui, {
		Name = "Inventory",
		Title = "Inventory",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop

	self:_buildHeader()
	self:_buildTabs()
	self:_buildGrid()
	self:_buildDetails()

	self.State.Changed:Connect(function(key)
		local shown = key == "Inventory" or key == "Loadout" or key == "Armor" or key == "Gold"
		if self.IsOpen and (key == "*" or shown) then
			self:Refresh()
		end
	end)
	self.Interaction.Opened:Connect(function()
		if self.IsOpen then
			self:_refreshDetails()
		end
	end)
	self.Interaction.Closed:Connect(function()
		if self.IsOpen then
			self:_refreshDetails()
		end
	end)
	return self
end

-- Layout ---------------------------------------------------------------------------

function InventoryPanel:_buildHeader()
	local header = self.Window.Header
	self.InfoLabel = Theme.label({
		Name = "Info",
		Position = UDim2.fromOffset(170, 0),
		Size = UDim2.fromOffset(260, Widgets.HeaderHeight),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = header,
	})
	local gold = Theme.create("Frame", {
		Name = "Gold",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(Widgets.Touch + 12), 0, 0),
		Size = UDim2.fromOffset(160, Widgets.HeaderHeight),
		BackgroundTransparency = 1,
		Parent = header,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = gold,
	})
	Widgets.coin(gold, { LayoutOrder = 1 })
	self.GoldLabel = Theme.label({
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Gold,
		LayoutOrder = 2,
		Parent = gold,
	})
end

function InventoryPanel:_buildTabs()
	-- Scrolls when the categories need more than four rows (ten tabs since the Quest category).
	local holder = Theme.create("ScrollingFrame", {
		Name = "Categories",
		Size = UDim2.fromOffset(2 * TAB_W + 6, 248),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Color.GoldDim,
		VerticalScrollBarInset = Enum.ScrollBarInset.None,
		Selectable = false,
		Parent = self.Window.Body,
	})
	Theme.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(TAB_W, Widgets.Touch),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = holder,
	})
	self.TabButtons = {}
	local names = { "All" }
	for _, category in ItemDisplay.Categories do
		table.insert(names, category)
	end
	for index, name in names do
		local button, stroke = Theme.button({
			Name = name,
			LayoutOrder = index,
			Text = TAB_LABELS[name] or name,
			TextSize = Theme.TextSize.Caption,
			TextColor3 = Theme.Color.TextDim,
			Parent = holder,
		})
		button.Activated:Connect(function()
			self.Category = name
			self.SlotFilter = nil
			self:Refresh()
		end)
		self.TabButtons[name] = { Button = button, Stroke = stroke }
	end
end

function InventoryPanel:_buildGrid()
	local grid = Theme.create("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(GRID_X, 0),
		Size = UDim2.fromOffset(GRID_W, 248),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.Color.GoldDim,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Selectable = false,
		Parent = self.Window.Body,
	})
	Theme.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(CELL, CELL),
		CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	Theme.padding(grid, 4, 4, 4, 4)
	self.Grid = grid
end

function InventoryPanel:_buildDetails()
	local details = Theme.create("Frame", {
		Name = "Details",
		Position = UDim2.fromOffset(DETAIL_X, 0),
		Size = UDim2.fromOffset(DETAIL_W, 248),
		BackgroundTransparency = 1,
		Parent = self.Window.Body,
	})
	self.Details = details

	local function line(name: string, y: number, props: { [string]: any }?): TextLabel
		local label = Theme.label({
			Name = name,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			RichText = true,
			Parent = details,
		})
		if props then
			for key, value in props do
				(label :: any)[key] = value
			end
		end
		return label
	end
	-- Item names may contain "&", so the name line is plain text (not RichText).
	self.NameLabel = line("ItemName", 0, {
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		Size = UDim2.new(1, 0, 0, 26),
		RichText = false,
	})
	self.Line1 = line("Line1", 28)
	self.Line2 = line("Line2", 52)
	self.Line3 = line("Line3", 76)
	self.Line4 = line("Line4", 100)

	local half = math.floor((DETAIL_W - 6) / 2)
	-- Row B (y 128): equip or use.
	self.PrimaryButton = Widgets.action({
		Name = "EquipPrimary",
		Parent = details,
		Position = UDim2.fromOffset(0, 128),
		Width = half,
		Text = "Primary",
		OnClick = function()
			self:_equip("Primary")
		end,
	})
	self.SecondaryButton = Widgets.action({
		Name = "EquipSecondary",
		Parent = details,
		Position = UDim2.fromOffset(half + 6, 128),
		Width = half,
		Text = "Secondary",
		OnClick = function()
			self:_equipSecondary()
		end,
	})
	self.ArmorButton = Widgets.action({
		Name = "EquipArmor",
		Parent = details,
		Position = UDim2.fromOffset(0, 128),
		Width = DETAIL_W,
		Text = "Equip",
		OnClick = function()
			self:_equipArmor()
		end,
	})
	self.UseButton = Widgets.action({
		Name = "Use",
		Parent = details,
		Position = UDim2.fromOffset(0, 128),
		Width = DETAIL_W,
		Text = "Use",
		OnClick = function()
			self:_use()
		end,
	})
	-- Row A (y 192): sell.
	self.Stepper = Widgets.stepper({
		Parent = details,
		Position = UDim2.fromOffset(0, 192),
		NoMax = true,
		OnChanged = function(value)
			self.SellCount = value
			self:_refreshSellText()
		end,
	})
	self.SellButton = Widgets.action({
		Name = "Sell",
		Parent = details,
		Position = UDim2.fromOffset(0, 192),
		Width = DETAIL_W,
		Text = "Sell",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_sell()
		end,
	})
end

-- Grid -------------------------------------------------------------------------------

function InventoryPanel:_makeCell(entry: any, order: number)
	local rarity = ItemInfo.rarityColor(entry.Rarity)
	local selected = entry.Key == self.SelectedKey
	local cell = Theme.create("TextButton", {
		Name = entry.Key,
		LayoutOrder = order,
		BackgroundColor3 = if selected then Theme.Color.PanelRaised else Theme.Color.PanelDeep,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Parent = self.Grid,
	})
	Theme.stroke(cell, if selected then Theme.Color.Emerald else rarity, if selected then 0 else 0.35, if selected then 2 else 1)
	Theme.label({
		Name = "Initials",
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = rarity,
		Text = ItemInfo.initials(entry.Name),
		Parent = cell,
	})
	if entry.Kind == "Stack" then
		local count = Theme.label({
			Name = "Count",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -3, 1, 0),
			Size = UDim2.fromOffset(50, 20),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = if entry.Count > 999 then "999+" else tostring(entry.Count),
			ZIndex = 2,
			Parent = cell,
		})
		Theme.textStroke(count, 0.2, 1)
	else
		local enhance = entry.Instance and entry.Instance.Enhance
		if typeof(enhance) == "number" and enhance > 0 then
			Theme.label({
				Name = "Enhance",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -3, 0, 1),
				Size = UDim2.fromOffset(36, 18),
				TextSize = Theme.TextSize.Caption,
				TextColor3 = Theme.Color.Gold,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = "+" .. enhance,
				ZIndex = 2,
				Parent = cell,
			})
		end
		if entry.Equipped then
			Theme.label({
				Name = "Equipped",
				Position = UDim2.fromOffset(4, 1),
				Size = UDim2.fromOffset(18, 18),
				TextSize = Theme.TextSize.Caption,
				Font = Theme.Font.Bold,
				TextColor3 = Theme.Color.Emerald,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = if entry.Equipped == "Primary" then "P" elseif entry.Equipped == "Secondary" then "S" else "E",
				ZIndex = 2,
				Parent = cell,
			})
		end
	end
	cell.Activated:Connect(function()
		self.SelectedKey = entry.Key
		self.SellCount = 1
		self:Refresh()
	end)
	return cell
end

function InventoryPanel:_rebuildGrid(entries: { any }, capacity: number)
	Widgets.clear(self.Grid)
	local shown = 0
	local firstCell = nil
	for _, entry in entries do
		local inTab = self.Category == "All" or entry.Category == self.Category
		if inTab and (self.SlotFilter == nil or (entry.Def and entry.Def.Slot == self.SlotFilter)) then
			shown += 1
			local cell = self:_makeCell(entry, shown)
			firstCell = firstCell or cell
		end
	end
	-- Empty slots show the capacity on the All tab.
	if self.Category == "All" then
		for i = shown + 1, capacity do
			local empty = Theme.create("Frame", {
				Name = "Empty",
				LayoutOrder = i,
				BackgroundColor3 = Theme.Color.PanelDeep,
				BackgroundTransparency = 0.55,
				BorderSizePixel = 0,
				Parent = self.Grid,
			})
			Theme.stroke(empty, Theme.Color.GoldDim, 0.8, 1)
		end
	end
	self._anyShown = shown > 0
	return firstCell
end

-- Details ------------------------------------------------------------------------------

function InventoryPanel:_selectedEntry()
	return ItemInfo.findEntry(self.State.Data, self.SelectedKey)
end

local function shopOpen(self): boolean
	local kind = self.Interaction:GetOpen()
	return kind == "Shop"
end

function InventoryPanel:_refreshSellText()
	local entry = self:_selectedEntry()
	if not entry then
		return
	end
	local price, reason = ItemInfo.sellInfo(entry)
	if reason then
		self.Line4.Text = string.format('<font color="%s">Cannot be sold (%s)</font>', hex(Theme.Color.TextDim), reason)
	elseif entry.Kind == "Stack" then
		self.Line4.Text = string.format(
			"Sells for %s each  <b>x%d = %s Gold</b>",
			Theme.formatNumber(price),
			self.SellCount,
			Theme.formatNumber(price * self.SellCount)
		)
	else
		self.Line4.Text = string.format("Sells for <b>%s Gold</b>", Theme.formatNumber(price))
	end
end

-- Lines 1-3 and the button of an armour piece: rarity, quality and slot, then its stats against the worn piece.
function InventoryPanel:_armorDetails(data: any, entry: any, rarity: Color3)
	local instance = entry.Instance or {}
	local quality = instance.Quality or "Standard"
	self.Line1.Text = string.format(
		'<font color="%s">%s</font>  <font color="%s">%s</font>  %s',
		hex(rarity),
		entry.Rarity,
		hex(ItemInfo.qualityColor(quality)),
		quality,
		entry.Def.Slot
	)
	local worn = ItemInfo.armorPiece(data, entry.Def.Slot)
	local compared = worn ~= nil and worn.Key ~= entry.Key
	local parts = ItemInfo.statParts(
		ItemInfo.armorStats(entry.Def, instance),
		if worn and compared then ItemInfo.armorStats(worn.Def, worn.Instance) else nil
	)
	-- Three to a line; a comparison across two sets can list up to six.
	self.Line2.Text = table.concat(parts, "   ", 1, math.min(3, #parts))
	if #parts > 3 then
		self.Line3.Text = table.concat(parts, "   ", 4, #parts)
	else
		local note = if entry.Equipped
			then "You are wearing this"
			elseif not worn then "Nothing worn here"
			else "Compared with yours"
		self.Line3.Text = string.format('<font color="%s">%s</font>', hex(Theme.Color.TextDim), note)
	end
	self.ArmorButton:SetVisible(true)
	self.ArmorButton:Set(true, if entry.Equipped then "Unequip" else "Equip")
end

function InventoryPanel:_refreshDetails()
	local data = self.State.Data
	local entry = self:_selectedEntry()
	self.PrimaryButton:SetVisible(false)
	self.SecondaryButton:SetVisible(false)
	self.ArmorButton:SetVisible(false)
	self.UseButton:SetVisible(false)
	self.Stepper:SetVisible(false)
	self.SellButton:SetVisible(false)

	if not entry then
		self.NameLabel.Text = ""
		self.Line1.Text = if not data
			then "Loading..."
			elseif self.SlotFilter and not self._anyShown
				then "No " .. string.lower(self.SlotFilter) .. " yet. Craft one at the Forge."
			else "Select an item"
		self.Line2.Text = ""
		self.Line3.Text = ""
		self.Line4.Text = ""
		return
	end

	local rarity = ItemInfo.rarityColor(entry.Rarity)
	self.NameLabel.Text = ItemInfo.displayName(entry)
	self.NameLabel.TextColor3 = rarity

	if entry.Kind == "Item" and ItemInfo.isArmor(entry.Def) then
		self:_armorDetails(data, entry, rarity)
	elseif entry.Kind == "Item" then
		local instance = entry.Instance or {}
		local quality = instance.Quality or "Standard"
		self.Line1.Text = string.format(
			'<font color="%s">%s</font>  <font color="%s">%s</font>',
			hex(rarity),
			entry.Rarity,
			hex(ItemInfo.qualityColor(quality)),
			quality
		)
		local damage = ItemInfo.weaponDamage(entry.Def, instance)
		local primary = ItemInfo.primary(data)
		local compare = ""
		if primary and primary.Key ~= entry.Key then
			local diff = damage - ItemInfo.weaponDamage(primary.Def, primary.Instance)
			local color = if diff > 0.05 then Theme.Color.Emerald elseif diff < -0.05 then Theme.Color.Danger else Theme.Color.TextDim
			compare = string.format('  <font color="%s">%s%.1f vs equipped</font>', hex(color), if diff >= 0 then "+" else "", diff)
		end
		self.Line2.Text = string.format("Damage <b>%.1f</b>%s", damage, compare)
		local tags = {}
		if entry.Equipped then
			table.insert(tags, entry.Equipped .. " weapon")
		end
		if instance.Bound then
			table.insert(tags, "Bound")
		end
		self.Line3.Text = if #tags > 0 then table.concat(tags, "  ") else ""

		-- Equip buttons.
		self.PrimaryButton:SetVisible(true)
		self.SecondaryButton:SetVisible(true)
		if entry.Equipped == "Primary" then
			self.PrimaryButton:Set(false, "Equipped")
			self.SecondaryButton:Set(false, "Secondary")
		elseif entry.Equipped == "Secondary" then
			self.PrimaryButton:Set(true, "Primary")
			self.SecondaryButton:Set(true, "Unequip")
		else
			self.PrimaryButton:Set(true, "Primary")
			self.SecondaryButton:Set(true, "Secondary")
		end
	else
		local def = entry.Def
		self.Line1.Text = string.format('<font color="%s">%s</font>  %s', hex(rarity), entry.Rarity, entry.Category)
		self.Line2.Text = string.format("Owned <b>%s</b>", Theme.formatNumber(entry.Count))
		self.Line3.Text = ""
		if def and def.Use then
			self.UseButton:SetVisible(true)
			if def.Use.Heal then
				self.Line3.Text = string.format("Heals %d%% of max health", math.floor(def.Use.Heal * 100 + 0.5))
			end
			self.UseButton:Set(true, "Use")
		end
	end

	-- Sell row.
	local price, reason = ItemInfo.sellInfo(entry)
	local canSell = shopOpen(self) and reason == nil
	local sell = self.SellButton
	sell:SetVisible(true)
	if entry.Kind == "Stack" and canSell then
		self.SellCount = math.clamp(self.SellCount, 1, entry.Count)
		self.Stepper:SetVisible(true)
		self.Stepper:SetQuiet(self.SellCount, entry.Count)
		local stepperWidth = 2 * Widgets.Touch + 48 + 8
		sell.Button.Position = UDim2.fromOffset(stepperWidth + 6, 192)
		sell.Button.Size = UDim2.fromOffset(DETAIL_W - stepperWidth - 6, Widgets.Touch)
	else
		sell.Button.Position = UDim2.fromOffset(0, 192)
		sell.Button.Size = UDim2.fromOffset(DETAIL_W, Widgets.Touch)
	end
	if not shopOpen(self) then
		sell:Set(false, "Sell at a shop")
	elseif reason then
		sell:Set(false, reason)
	else
		sell:Set(true, "Sell")
	end
	if price <= 0 and not reason then
		sell:Set(false, "No value")
	end
	self:_refreshSellText()
end

-- Actions ------------------------------------------------------------------------------

function InventoryPanel:_equip(slot: string)
	local entry = self:_selectedEntry()
	if entry and entry.Kind == "Item" and entry.Guid then
		Net.send("Equip", entry.Guid, slot)
	end
end

-- The slot is the item's own. Refused in combat: the server answers with a message.
function InventoryPanel:_equipArmor()
	local entry = self:_selectedEntry()
	if not entry or entry.Kind ~= "Item" or not entry.Guid or not ItemInfo.isArmor(entry.Def) then
		return
	end
	if entry.Equipped then
		Net.send("UnequipArmor", entry.Def.Slot)
	else
		Net.send("EquipArmor", entry.Guid)
	end
end

function InventoryPanel:_equipSecondary()
	local entry = self:_selectedEntry()
	if not entry or entry.Kind ~= "Item" or not entry.Guid then
		return
	end
	if entry.Equipped == "Secondary" then
		Net.send("UnequipSecondary")
	else
		Net.send("Equip", entry.Guid, "Secondary")
	end
end

function InventoryPanel:_use()
	local entry = self:_selectedEntry()
	if not entry or entry.Kind ~= "Stack" then
		return
	end
	if entry.Id == "potion_health_small" then
		-- Same path as the H key, so the shared healing cooldown is predicted.
		self.Input:Press("UsePotion")
	else
		Net.send("UseItem", entry.Id)
	end
end

function InventoryPanel:_sell()
	local entry = self:_selectedEntry()
	if not entry or not shopOpen(self) then
		return
	end
	local price, reason = ItemInfo.sellInfo(entry)
	if reason then
		return
	end
	if entry.Kind == "Stack" then
		Net.send("SellStack", entry.Id, math.clamp(self.SellCount, 1, entry.Count))
		self.SellCount = 1
	elseif entry.Guid then
		local guid = entry.Guid
		Widgets.confirm(
			self.Window,
			if ItemInfo.isArmor(entry.Def) then "Sell armor?" else "Sell weapon?",
			string.format("Sell %s for %s Gold? This cannot be undone.", ItemInfo.displayName(entry), Theme.formatNumber(price)),
			"Sell",
			function()
				Net.send("SellItem", guid)
			end
		)
	end
end

-- Panel ---------------------------------------------------------------------------------

function InventoryPanel:Refresh()
	local data = self.State.Data
	local _, _, capacity = ItemInfo.inventory(data)
	local entries = if data then ItemInfo.entries(data) else {}

	-- Drop a selection that no longer exists (sold, dismantled).
	if self.SelectedKey and not ItemInfo.findEntry(data, self.SelectedKey) then
		self.SelectedKey = nil
	end

	for name, tab in self.TabButtons do
		local active = name == self.Category
		tab.Button.TextColor3 = if active then Theme.Color.Gold else Theme.Color.TextDim
		tab.Stroke.Color = if active then Theme.Color.Emerald else Theme.Color.Gold
		tab.Stroke.Transparency = if active then 0 else Theme.Transparency.Line
	end

	local categoryName = if self.Category == "All" then "All items" else self.SlotFilter or self.Category
	self.InfoLabel.Text = string.format("%s   %d / %d slots", categoryName, #entries, capacity)
	self.GoldLabel.Text = Theme.formatNumber(ItemInfo.gold(data))

	local firstCell = self:_rebuildGrid(entries, capacity)
	self:_refreshDetails()
	return firstCell
end

function InventoryPanel:Open()
	self.IsOpen = true
	local firstCell = self:Refresh()
	self.Window:Open(firstCell)
end

-- Set up the Armor tab for one slot before opening (Character panel). key: the piece to select.
function InventoryPanel:ShowArmor(slot: string, key: string?)
	self.Category = "Armor"
	self.SlotFilter = slot
	self.SelectedKey = key
end

function InventoryPanel:Close()
	self.IsOpen = false
	self.Window:Close()
end

function InventoryPanel:Toggle()
	if self.IsOpen then
		self:Close()
	else
		self:Open()
	end
end

return InventoryPanel
