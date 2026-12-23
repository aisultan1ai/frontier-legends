-- Shop (opened by a Shop ProximityPrompt through InteractionController): Buy tab with the shop's stock,
-- prices and a quantity stepper, and a Sell tab listing everything sellable. ShopService checks it all again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Items = require(Data:WaitForChild("Items"))
local Shops = require(Data:WaitForChild("Shops"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local LIST_W = 250
local DETAIL_X = LIST_W + 12
local DETAIL_W = 676 - DETAIL_X
local ACTION_Y = 192
local MAX_BUY = 99 -- Net validation allows 1..99
local MAX_SELL = 100000

local ShopPanel = {}
ShopPanel.__index = ShopPanel

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

function ShopPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, ShopPanel)
	self.State = registry.StateController
	self.IsOpen = false
	self.ShopId = nil :: string?
	self.Tab = "Buy"
	self.SelectedBuy = nil :: string?
	self.SelectedSell = nil :: string?
	self.Count = 1

	self.Window = Widgets.window(gui, {
		Name = "Shop",
		Title = "Shop",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.Window.Title.Size = UDim2.new(0, 200, 1, 0)

	self:_buildHeader()
	self:_buildBody()

	self.State.Changed:Connect(function(key)
		if self.IsOpen and (key == "*" or key == "Inventory" or key == "Gold" or key == "Loadout") then
			self:Refresh()
		end
	end)
	return self
end

-- Layout ---------------------------------------------------------------------------------

function ShopPanel:_buildHeader()
	local header = self.Window.Header
	self.Tabs = Widgets.tabs({
		Parent = header,
		Position = UDim2.fromOffset(226, 0),
		Names = { "Buy", "Sell" },
		Width = 92,
		OnSelect = function(name)
			self.Tab = name
			self.Count = 1
			self:Refresh()
		end,
	})
	local gold = Theme.create("Frame", {
		Name = "Gold",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(Widgets.Touch + 12), 0, 0),
		Size = UDim2.fromOffset(180, Widgets.HeaderHeight),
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

function ShopPanel:_buildBody()
	local body = self.Window.Body
	self.List = Widgets.list({
		Parent = body,
		Size = UDim2.fromOffset(LIST_W, 248),
	})
	local details = Theme.create("Frame", {
		Name = "Details",
		Position = UDim2.fromOffset(DETAIL_X, 0),
		Size = UDim2.fromOffset(DETAIL_W, 248),
		BackgroundTransparency = 1,
		Parent = body,
	})
	self.NameLabel = Theme.label({
		Name = "ItemName",
		Size = UDim2.new(1, 0, 0, 26),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = details,
	})
	self.Lines = {}
	for i = 1, 5 do
		self.Lines[i] = Theme.label({
			Name = "Line" .. i,
			Position = UDim2.fromOffset(0, 28 + (i - 1) * 24),
			Size = UDim2.new(1, 0, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			RichText = true,
			Parent = details,
		})
	end
	self.Stepper = Widgets.stepper({
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		OnChanged = function(value)
			self.Count = value
			if self.IsOpen then
				self:_refreshDetails()
			end
		end,
	})
	self.Action = Widgets.action({
		Name = "Main",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = DETAIL_W,
		Text = "",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_onAction()
		end,
	})
end

local function placeAction(self, withStepper: boolean)
	local x = if withStepper then 3 * Widgets.Touch + 48 + 12 + 8 else 0
	self.Stepper:SetVisible(withStepper)
	self.Action.Button.Position = UDim2.fromOffset(x, ACTION_Y)
	self.Action.Button.Size = UDim2.fromOffset(DETAIL_W - x, Widgets.Touch)
end

-- Data -------------------------------------------------------------------------------------

function ShopPanel:_shop(): any
	return if self.ShopId then (Shops :: any)[self.ShopId] else nil
end

function ShopPanel:_stockEntry(itemId: string?): any
	local shop = self:_shop()
	if not shop or not itemId then
		return nil
	end
	for _, stock in shop.Stock do
		if stock.Id == itemId then
			return stock
		end
	end
	return nil
end

function ShopPanel:_sellable(): { any }
	local list = {}
	for _, entry in ItemInfo.entries(self.State.Data) do
		local _, reason = ItemInfo.sellInfo(entry)
		if not reason then
			table.insert(list, entry)
		end
	end
	return list
end

-- Lists ------------------------------------------------------------------------------------

function ShopPanel:_buildBuyList()
	local shop = self:_shop()
	local first = nil
	if not shop then
		return nil
	end
	if not self:_stockEntry(self.SelectedBuy) and shop.Stock[1] then
		self.SelectedBuy = shop.Stock[1].Id
	end
	local data = self.State.Data
	for order, stock in shop.Stock do
		local def = (Items :: any)[stock.Id]
		local button, setSelected = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = if def then def.Name else stock.Id,
			TitleColor = ItemInfo.rarityColor(def and def.Rarity),
			Subtitle = string.format("Owned %s", Theme.formatNumber(ItemInfo.countStack(data, stock.Id))),
			Right = Theme.formatNumber(stock.Price) .. " G",
			OnSelect = function()
				self.SelectedBuy = stock.Id
				self.Count = 1
				self:Refresh()
			end,
		})
		setSelected(stock.Id == self.SelectedBuy)
		first = first or button
	end
	return first
end

function ShopPanel:_buildSellList()
	local first = nil
	local sellable = self:_sellable()
	local found = false
	for _, entry in sellable do
		if entry.Key == self.SelectedSell then
			found = true
		end
	end
	if not found then
		self.SelectedSell = if sellable[1] then sellable[1].Key else nil
	end
	for order, entry in sellable do
		local price = ItemInfo.sellInfo(entry)
		local button, setSelected = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = ItemInfo.displayName(entry),
			TitleColor = ItemInfo.rarityColor(entry.Rarity),
			Subtitle = if entry.Kind == "Stack"
				then string.format("x%s  -  %s", Theme.formatNumber(entry.Count), entry.Category)
				else (entry.Instance and entry.Instance.Quality or "Standard"),
			Right = Theme.formatNumber(price) .. " G",
			OnSelect = function()
				self.SelectedSell = entry.Key
				self.Count = 1
				self:Refresh()
			end,
		})
		setSelected(entry.Key == self.SelectedSell)
		first = first or button
	end
	if #sellable == 0 then
		Theme.label({
			Size = UDim2.new(1, 0, 0, 56),
			Text = "Nothing to sell",
			TextColor3 = Theme.Color.TextDim,
			Parent = self.List,
		})
	end
	return first
end

-- Details ----------------------------------------------------------------------------------

function ShopPanel:_refreshDetails()
	for _, label in self.Lines do
		label.Text = ""
	end
	self.NameLabel.Text = ""
	local data = self.State.Data
	local gold = ItemInfo.gold(data)

	if self.Tab == "Buy" then
		local stock = self:_stockEntry(self.SelectedBuy)
		if not stock then
			placeAction(self, false)
			self.Lines[1].Text = "Nothing for sale"
			self.Action:Set(false, "Buy")
			return
		end
		local def = (Items :: any)[stock.Id]
		local affordable = if stock.Price > 0 then math.floor(gold / stock.Price) else MAX_BUY
		local max = math.clamp(affordable, 1, MAX_BUY)
		self.Count = math.clamp(self.Count, 1, max)
		local total = stock.Price * self.Count

		self.NameLabel.Text = if def then def.Name else stock.Id
		self.NameLabel.TextColor3 = ItemInfo.rarityColor(def and def.Rarity)
		self.Lines[1].Text = string.format("Price <b>%s Gold</b> each", Theme.formatNumber(stock.Price))
		self.Lines[2].Text = string.format("Owned <b>%s</b>", Theme.formatNumber(ItemInfo.countStack(data, stock.Id)))
		local color = if gold >= total then Theme.Color.Emerald else Theme.Color.Danger
		self.Lines[3].Text = string.format('Total  <font color="%s"><b>%s Gold</b></font>', hex(color), Theme.formatNumber(total))
		if def and def.Use and def.Use.Heal then
			self.Lines[4].Text = string.format(
				'<font color="%s">Heals %d%% of max health</font>',
				hex(Theme.Color.TextDim),
				math.floor(def.Use.Heal * 100 + 0.5)
			)
		end
		placeAction(self, true)
		self.Stepper:SetQuiet(self.Count, max)
		if gold < total then
			self.Action:Set(false, string.format("Need %s Gold", Theme.formatNumber(total)))
		else
			self.Action:Set(true, "Buy")
		end
	else
		local entry = ItemInfo.findEntry(data, self.SelectedSell)
		local price, reason = 0, "Nothing selected"
		if entry then
			price, reason = ItemInfo.sellInfo(entry)
		end
		if not entry or reason then
			placeAction(self, false)
			self.Lines[1].Text = if entry then "Cannot be sold" else "Select an item to sell"
			self.Action:Set(false, reason or "Sell")
			return
		end
		self.NameLabel.Text = ItemInfo.displayName(entry)
		self.NameLabel.TextColor3 = ItemInfo.rarityColor(entry.Rarity)
		self.Lines[1].Text = string.format("Sells for <b>%s Gold</b>%s", Theme.formatNumber(price), if entry.Kind == "Stack" then " each" else "")
		if entry.Kind == "Stack" then
			local max = math.clamp(entry.Count, 1, MAX_SELL)
			self.Count = math.clamp(self.Count, 1, max)
			self.Lines[2].Text = string.format("Owned <b>%s</b>", Theme.formatNumber(entry.Count))
			self.Lines[3].Text = string.format(
				'Total  <font color="%s"><b>%s Gold</b></font>',
				hex(Theme.Color.Gold),
				Theme.formatNumber(price * self.Count)
			)
			placeAction(self, true)
			self.Stepper:SetQuiet(self.Count, max)
		else
			local quality = entry.Instance and entry.Instance.Quality or "Standard"
			self.Lines[2].Text = string.format(
				'<font color="%s">%s</font>  -  %s',
				hex(ItemInfo.qualityColor(quality)),
				quality,
				if ItemInfo.isArmor(entry.Def)
					then ItemInfo.statText(ItemInfo.armorStats(entry.Def, entry.Instance))
					else string.format("Damage <b>%.1f</b>", ItemInfo.weaponDamage(entry.Def, entry.Instance))
			)
			placeAction(self, false)
		end
		self.Action:Set(true, "Sell")
	end
end

-- Actions ------------------------------------------------------------------------------------

function ShopPanel:_onAction()
	local data = self.State.Data
	if self.Tab == "Buy" then
		local stock = self:_stockEntry(self.SelectedBuy)
		if stock and self.ShopId then
			Net.send("Buy", self.ShopId, stock.Id, math.clamp(self.Count, 1, MAX_BUY))
		end
		return
	end
	local entry = ItemInfo.findEntry(data, self.SelectedSell)
	if not entry then
		return
	end
	local price, reason = ItemInfo.sellInfo(entry)
	if reason then
		return
	end
	if entry.Kind == "Stack" then
		Net.send("SellStack", entry.Id, math.clamp(self.Count, 1, entry.Count))
		self.Count = 1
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

-- Panel ----------------------------------------------------------------------------------------

function ShopPanel:Refresh()
	local shop = self:_shop()
	self.Window:SetTitle(if shop then shop.Name else "Shop")
	self.GoldLabel.Text = Theme.formatNumber(ItemInfo.gold(self.State.Data))
	self.Tabs:Select(self.Tab, true)
	Widgets.clear(self.List)
	local first
	if self.Tab == "Buy" then
		first = self:_buildBuyList()
	else
		first = self:_buildSellList()
	end
	self:_refreshDetails()
	return first
end

-- info = InteractionController info ({ ShopId })
function ShopPanel:Open(info: { [string]: any }?)
	local shopId = info and info.ShopId
	if typeof(shopId) == "string" then
		if shopId ~= self.ShopId then
			self.SelectedBuy = nil
			self.Count = 1
		end
		self.ShopId = shopId
	end
	self.IsOpen = true
	local first = self:Refresh()
	self.Window:Open(first)
end

function ShopPanel:Close()
	self.IsOpen = false
	self.Window:Close()
end

return ShopPanel
