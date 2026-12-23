-- Trade window (J-social.md §1, §4.5; mock-up concepts/23-social/trade-panel.png). Style C, 700 x 316.
--   left    your items: tap to offer (stacks open a count picker); untradeable rows are greyed with the reason
--   middle  your offer: 8 slots (tap one to take it back) and your Gold
--   right   the other player's offer, built by the server; slots they just changed flash and carry a CHANGED tag
--   bottom  Ready (locks your offer), Confirm (unlocks ConfirmDelay after the last change), Cancel
-- UIController registers it as Menus.Trade: TradeState(view) opens it and calls SetView, TradeState(nil) closes it,
-- and closing it any other way sends TradeCancel. A tap outside the window does nothing here (only the close button
-- or Cancel ends a trade). Everything goes through SocialController; the server is the only judge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Items = require(Data:WaitForChild("Items"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local CONFIG = Balance.Trade
local LIST_W = 220
local COLUMN_W = 220
local MINE_X = 228
local THEIRS_X = 456
local SLOT = 50
local GAP = 6
local GRID_Y = 22
local GOLD_Y = 132
local GOLD_H = 40
local STATUS_Y = 176
local BAR_Y = 192
local GOLD_STEP = 100
local CHANGED_TIME = 3

local StackDefs: { [string]: any } = Items :: any
local ItemDefs: { [string]: any } = Weapons.Items :: any

local TradePanel = {}
TradePanel.__index = TradePanel

-- Why an inventory entry can't be offered (client hint only), or nil.
local function untradeable(entry: any): string?
	if entry.Kind == "Item" then
		if entry.Instance and entry.Instance.Bound then
			return "Bound"
		end
		if entry.Equipped then
			return "Equipped"
		end
		local def = ItemDefs[entry.Id]
		if not def or def.Tradeable == false then
			return "Not tradeable"
		end
	else
		local def = StackDefs[entry.Id]
		if not def or def.Tradeable == false then
			return "Not tradeable"
		end
		if def.Category == "Quest" then
			return "Quest item"
		end
		if def.Bound then
			return "Bound"
		end
	end
	return nil
end

local function slotName(slot: any): string
	if slot.Kind == "Item" then
		local def = ItemDefs[slot.Id]
		return if def then def.Name else tostring(slot.Id)
	end
	local def = StackDefs[slot.Id]
	return if def then def.Name else tostring(slot.Id)
end

-- Widgets.slot content for one offered slot.
local function slotContent(slot: any): { [string]: any }
	local name = slotName(slot)
	local enhance = tonumber(slot.Enhance) or 0
	return {
		Text = ItemInfo.initials(name),
		Color = ItemInfo.rarityColor(slot.Rarity),
		Count = if slot.Kind == "Stack" then slot.Count else nil,
		Corner = if slot.Kind == "Item" and enhance > 0 then "+" .. enhance else nil,
	}
end

local function describeSlot(slot: any): string
	local name = slotName(slot)
	if slot.Kind == "Stack" then
		return ("%s  %s"):format(name, Theme.formatNumber(tonumber(slot.Count) or 0))
	end
	local enhance = tonumber(slot.Enhance) or 0
	local def = ItemDefs[slot.Id]
	return ("%s%s  ·  %s  ·  %s%s"):format(
		name,
		if enhance > 0 then " +" .. enhance else "",
		tostring(slot.Quality or "Standard"),
		tostring(slot.Rarity or "Common"),
		if def and def.Tier then ("  ·  Tier %d"):format(def.Tier) else ""
	)
end

local function summary(side: any): string
	local items, stacks = 0, 0
	for _, slot in side.Slots or {} do
		if slot.Kind == "Item" then
			items += 1
		else
			stacks += 1
		end
	end
	local parts = {}
	if items > 0 then
		table.insert(parts, ("%d item%s"):format(items, if items == 1 then "" else "s"))
	end
	if stacks > 0 then
		table.insert(parts, ("%d stack%s"):format(stacks, if stacks == 1 then "" else "s"))
	end
	if (tonumber(side.Gold) or 0) > 0 then
		table.insert(parts, Theme.formatNumber(side.Gold) .. " Gold")
	end
	return if #parts > 0 then table.concat(parts, ", ") else "nothing"
end

function TradePanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, TradePanel)
	self.State = registry.StateController
	self.Social = registry.SocialController
	self.IsOpen = false
	self.View = nil :: { [string]: any }?
	self.PickStack = nil :: string?
	self.Detail = nil :: string?
	self.ChangedUntil = {} :: { [number]: number } -- their slot -> os.clock() until the CHANGED tag hides
	self.RowsSignature = ""

	self.Window = Widgets.window(gui, {
		Name = "Trade",
		Title = "Trade",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	-- A stray tap outside the window must not cancel the trade: the backdrop stops taking input (it still drives
	-- UIController's open/close sync through Visible), and a plain Active frame swallows the tap instead.
	pcall(function()
		(self.Backdrop :: any).Interactable = false
	end)
	self.Sink = Theme.create("Frame", {
		Name = "TradeSink",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	self:_build()

	self.State.Changed:Connect(function(key)
		if self.IsOpen and (key == "*" or key == "Inventory" or key == "Gold" or key == "Loadout" or key == "Armor") then
			self:_refreshList(false)
			self:_refreshGold()
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.1 and self.IsOpen then
			acc = 0
			self:_refreshButtons()
			self:_refreshChangedTags()
		end
	end)
	return self
end

-- Build ---------------------------------------------------------------------------------------------------------------

local function caption(parent: Instance, x: number, text: string, width: number?): TextLabel
	return Theme.label({
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.fromOffset(width or COLUMN_W, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = text,
		Parent = parent,
	})
end

local function chip(parent: Instance, x: number): TextLabel
	return Theme.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromOffset(x + COLUMN_W, 0),
		Size = UDim2.fromOffset(80, 18),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = Theme.Color.Emerald,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = parent,
	})
end

function TradePanel:_build()
	local body = self.Window.Body

	-- Left: your items.
	caption(body, 0, "Your items", LIST_W)
	self.List = Widgets.list({
		Parent = body,
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.fromOffset(LIST_W, 228),
	})
	self.Picker = Theme.create("Frame", {
		Name = "StackPicker",
		Position = UDim2.fromOffset(0, BAR_Y),
		Size = UDim2.fromOffset(LIST_W, Widgets.Touch),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = body,
	})
	self.Stepper = Widgets.stepper({ Parent = self.Picker, NoMax = true })
	self.PickerButton = Widgets.action({
		Parent = self.Picker,
		Position = UDim2.fromOffset(172, 0),
		Width = 48,
		Text = "Add",
		OnClick = function()
			if self.PickStack and self.Social then
				self.Social:TradeAddStack(self.PickStack, self.Stepper.Value)
			end
			self:_setPick(nil)
		end,
	})

	-- Middle: your offer.
	caption(body, MINE_X, "Your offer")
	self.MyChip = chip(body, MINE_X)
	self.MyGrid = Widgets.slotGrid({
		Parent = body,
		Position = UDim2.fromOffset(MINE_X, GRID_Y),
		Columns = 4,
		Rows = 2,
		Size = SLOT,
		Gap = GAP,
		OnClick = function(index)
			self:_onMySlot(index)
		end,
	})
	local goldRow = Theme.create("Frame", {
		Name = "MyGold",
		Position = UDim2.fromOffset(MINE_X, GOLD_Y),
		Size = UDim2.fromOffset(COLUMN_W, GOLD_H),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local minus = Theme.button({
		Name = "GoldMinus",
		Size = UDim2.fromOffset(GOLD_H, GOLD_H),
		Text = "-",
		TextSize = Theme.TextSize.Large,
		Parent = goldRow,
	})
	local plus = Theme.button({
		Name = "GoldPlus",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(GOLD_H, GOLD_H),
		Text = "+",
		TextSize = Theme.TextSize.Large,
		Parent = goldRow,
	})
	local field = Theme.create("Frame", {
		Name = "Field",
		Position = UDim2.fromOffset(GOLD_H + 4, 0),
		Size = UDim2.fromOffset(COLUMN_W - 2 * GOLD_H - 8, GOLD_H),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		Parent = goldRow,
	})
	Theme.corner(field)
	self.MyGoldStroke = Theme.stroke(field, Theme.Color.GoldDim, 0.4, 1)
	Widgets.coin(field, { Position = UDim2.fromOffset(8, 12) })
	self.GoldBox = Theme.create("TextBox", {
		Name = "GoldBox",
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -36, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		PlaceholderText = "0",
		Text = "0",
		Parent = field,
	})
	self.GoldBox.FocusLost:Connect(function()
		local digits = string.gsub(self.GoldBox.Text, "[^%d]", "")
		self:_setGold(tonumber(digits) or 0)
	end)
	minus.Activated:Connect(function()
		local view = self.View
		if view then
			self:_setGold((tonumber(view.Me.Gold) or 0) - GOLD_STEP)
		end
	end)
	plus.Activated:Connect(function()
		local view = self.View
		if view then
			self:_setGold((tonumber(view.Me.Gold) or 0) + GOLD_STEP)
		end
	end)

	-- Right: their offer.
	self.TheirCaption = caption(body, THEIRS_X, "Their offer")
	self.TheirChip = chip(body, THEIRS_X)
	self.TheirGrid = Widgets.slotGrid({
		Parent = body,
		Position = UDim2.fromOffset(THEIRS_X, GRID_Y),
		Columns = 4,
		Rows = 2,
		Size = SLOT,
		Gap = GAP,
		OnClick = function(index)
			local view = self.View
			local slot = view and view.Them.Slots[index]
			self.Detail = if slot then describeSlot(slot) else nil
			self:_refreshButtons()
		end,
	})
	self.ChangedTags = {}
	for index, slot in self.TheirGrid.Slots do
		local tag = Theme.label({
			Name = "Changed",
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.fromOffset(SLOT - 4, 12),
			BackgroundColor3 = Theme.Color.Gold,
			BackgroundTransparency = 0,
			Font = Theme.Font.Bold,
			TextSize = 9,
			TextColor3 = Theme.Color.PanelDeep,
			Text = "CHANGED",
			Visible = false,
			ZIndex = 4,
			Parent = slot.Button,
		})
		self.ChangedTags[index] = tag
	end
	local theirGold = Theme.create("Frame", {
		Name = "TheirGold",
		Position = UDim2.fromOffset(THEIRS_X, GOLD_Y),
		Size = UDim2.fromOffset(COLUMN_W, GOLD_H),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		Parent = body,
	})
	Theme.corner(theirGold)
	self.TheirGoldStroke = Theme.stroke(theirGold, Theme.Color.GoldDim, 0.4, 1)
	Widgets.coin(theirGold, { Position = UDim2.fromOffset(8, 12) })
	self.TheirGoldLabel = Theme.label({
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -36, 1, 0),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0",
		Parent = theirGold,
	})

	-- Status line and the bottom bar.
	self.Status = Theme.label({
		Name = "Status",
		Position = UDim2.fromOffset(MINE_X, STATUS_Y),
		Size = UDim2.fromOffset(THEIRS_X + COLUMN_W - MINE_X, 16),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = body,
	})
	self.ReadyButton = Widgets.action({
		Parent = body,
		Position = UDim2.fromOffset(MINE_X, BAR_Y),
		Width = 140,
		Text = "Ready",
		OnClick = function()
			local view = self.View
			if view and self.Social then
				self.Social:TradeReady(not view.Me.Ready)
			end
		end,
	})
	self.ConfirmButton = Widgets.action({
		Parent = body,
		Position = UDim2.fromOffset(MINE_X + 146, BAR_Y),
		Width = 150,
		Text = "Confirm",
		Color = Theme.Color.Gold,
		OnClick = function()
			if self.Social then
				self.Social:TradeConfirm()
			end
		end,
	})
	self.CancelButton = Widgets.action({
		Parent = body,
		Position = UDim2.fromOffset(MINE_X + 302, BAR_Y),
		Width = THEIRS_X + COLUMN_W - (MINE_X + 302),
		Text = "Cancel",
		Color = Theme.Color.TextDim,
		OnClick = function()
			self:Close()
		end,
	})
end

-- Actions ------------------------------------------------------------------------------------------------------------

function TradePanel:_locked(): boolean
	local view = self.View
	return view ~= nil and view.Me.Ready == true
end

function TradePanel:_setGold(amount: number)
	local view = self.View
	if not view or not self.Social then
		return
	end
	if self:_locked() then
		self:_refreshGold()
		return
	end
	local own = ItemInfo.gold(self.State.Data)
	amount = math.clamp(math.floor(amount), 0, math.min(own, CONFIG.MaxGold))
	if amount ~= view.Me.Gold then
		self.Social:TradeSetGold(amount)
	end
	self.GoldBox.Text = Theme.formatNumber(amount)
end

function TradePanel:_onMySlot(index: number)
	local view = self.View
	if not view or not view.Me.Slots[index] or not self.Social then
		return
	end
	if self:_locked() then
		self.Detail = "Press Unready to change your offer."
		self:_refreshButtons()
		return
	end
	self.Social:TradeRemove(index)
end

function TradePanel:_offeredStack(id: string): number
	local view = self.View
	for _, slot in (view and view.Me.Slots) or {} do
		if slot.Kind == "Stack" and slot.Id == id then
			return tonumber(slot.Count) or 0
		end
	end
	return 0
end

function TradePanel:_isOffered(guid: string): boolean
	local view = self.View
	for _, slot in (view and view.Me.Slots) or {} do
		if slot.Kind == "Item" and slot.Guid == guid then
			return true
		end
	end
	return false
end

function TradePanel:_setPick(stackId: string?)
	self.PickStack = stackId
	self.Picker.Visible = stackId ~= nil
	self.List.Size = UDim2.fromOffset(LIST_W, if stackId then 166 else 228)
	if stackId then
		local have = ItemInfo.countStack(self.State.Data, stackId)
		local offered = self:_offeredStack(stackId)
		self.Stepper:SetQuiet(if offered > 0 then offered else have, have)
		self.PickerButton:Set(true, if offered > 0 then "Set" else "Add")
	end
end

function TradePanel:_onRow(entry: any)
	if not self.Social or not self.View then
		return
	end
	if self:_locked() then
		self.Detail = "Press Unready to change your offer."
		self:_refreshButtons()
		return
	end
	local reason = untradeable(entry)
	if reason then
		self.Detail = ("%s: %s."):format(ItemInfo.displayName(entry), reason)
		self:_refreshButtons()
		return
	end
	if entry.Kind == "Item" then
		if not self:_isOffered(entry.Guid) then
			self.Social:TradeAddItem(entry.Guid)
		end
		self:_setPick(nil)
	else
		self:_setPick(if self.PickStack == entry.Id then nil else entry.Id)
	end
end

-- Refresh ------------------------------------------------------------------------------------------------------------

function TradePanel:_refreshList(force: boolean)
	local data = self.State.Data
	local entries = ItemInfo.entries(data)
	-- Rebuild only when something visible changed (offers, counts), to keep the scroll position.
	local parts = {}
	for _, entry in entries do
		table.insert(parts, ("%s:%d:%s"):format(entry.Key, entry.Count, tostring(entry.Equipped)))
	end
	local view = self.View
	for _, slot in (view and view.Me.Slots) or {} do
		table.insert(parts, ("o:%s:%s:%s"):format(tostring(slot.Guid), slot.Id, tostring(slot.Count)))
	end
	local signature = table.concat(parts, "|")
	if not force and signature == self.RowsSignature then
		return
	end
	self.RowsSignature = signature
	Widgets.clear(self.List)
	for order, entry in entries do
		local reason = untradeable(entry)
		local offered = if entry.Kind == "Item"
			then self:_isOffered(entry.Guid)
			else self:_offeredStack(entry.Id) > 0
		local subtitle = reason
		if not subtitle then
			if offered then
				subtitle = if entry.Kind == "Stack"
					then ("Offered: %s"):format(Theme.formatNumber(self:_offeredStack(entry.Id)))
					else "In your offer"
			else
				subtitle = entry.Category
			end
		end
		Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = ItemInfo.displayName(entry),
			TitleColor = if reason then Theme.Color.TextDim else ItemInfo.rarityColor(entry.Rarity),
			Subtitle = subtitle,
			Right = if entry.Kind == "Stack" then Theme.formatNumber(entry.Count) else nil,
			RightColor = if reason then Theme.Color.TextDim else Theme.Color.Gold,
			OnSelect = function()
				self:_onRow(entry)
			end,
		})
	end
	if self.PickStack and ItemInfo.countStack(data, self.PickStack) <= 0 then
		self:_setPick(nil)
	end
end

function TradePanel:_refreshGold()
	local view = self.View
	if not view then
		return
	end
	if not self.GoldBox:IsFocused() then
		self.GoldBox.Text = Theme.formatNumber(tonumber(view.Me.Gold) or 0)
	end
	self.GoldBox.TextEditable = not view.Me.Ready
	self.TheirGoldLabel.Text = Theme.formatNumber(tonumber(view.Them.Gold) or 0)
end

function TradePanel:_refreshSlots()
	local view = self.View
	if not view then
		return
	end
	for index, slot in self.MyGrid.Slots do
		local offered = view.Me.Slots[index]
		slot:Set(if offered then slotContent(offered) else nil)
	end
	local changed: { [number]: boolean } = {}
	for _, index in view.Them.Changed or {} do
		if typeof(index) == "number" then
			changed[index] = true
		end
	end
	for index, slot in self.TheirGrid.Slots do
		local offered = view.Them.Slots[index]
		slot:Set(if offered then slotContent(offered) else nil)
		if changed[index] then
			slot:Flash()
			self.ChangedUntil[index] = if offered then os.clock() + CHANGED_TIME else nil
		end
	end
	if view.Them.GoldChanged then
		self.TheirGoldStroke.Color = Theme.Color.Gold
		self.TheirGoldStroke.Transparency = 0
		self.TheirGoldStroke.Thickness = 2
		self.ChangedUntil[0] = os.clock() + CHANGED_TIME
	end
end

function TradePanel:_refreshChangedTags()
	local now = os.clock()
	for index, tag in self.ChangedTags do
		local untilAt = self.ChangedUntil[index]
		tag.Visible = untilAt ~= nil and untilAt > now
	end
	local goldUntil = self.ChangedUntil[0]
	if goldUntil and goldUntil <= now then
		self.ChangedUntil[0] = nil
		self.TheirGoldStroke.Color = Theme.Color.GoldDim
		self.TheirGoldStroke.Transparency = 0.4
		self.TheirGoldStroke.Thickness = 1
	end
end

function TradePanel:_refreshButtons()
	local view = self.View
	if not view then
		return
	end
	local me, them = view.Me, view.Them
	local name = tostring(them.Name or "them")
	self.MyChip.Text = if me.Confirmed then "CONFIRMED" elseif me.Ready then "READY" else ""
	self.TheirChip.Text = if them.Confirmed then "CONFIRMED" elseif them.Ready then "READY" else ""

	self.ReadyButton:Set(true, if me.Ready then "Unready" else "Ready")
	local wait = (tonumber(view.ConfirmAt) or 0) - workspace:GetServerTimeNow()
	local status: string
	if me.Confirmed then
		self.ConfirmButton:Set(false, "Confirmed")
		status = ("Waiting for %s to confirm."):format(name)
	elseif me.Ready and them.Ready then
		if wait > 0 then
			self.ConfirmButton:Set(false, ("Confirm (%d)"):format(math.ceil(wait)))
		else
			self.ConfirmButton:Set(true, "Confirm")
		end
		status = ("You give %s  ·  You get %s"):format(summary(me), summary(them))
	else
		self.ConfirmButton:Set(false, "Confirm")
		if me.Ready then
			status = ("Waiting for %s to get ready."):format(name)
		elseif them.Ready then
			status = ("%s is ready. Check the offer and press Ready."):format(name)
		elseif #(me.Slots or {}) == 0 and (tonumber(me.Gold) or 0) == 0 then
			status = "Tap an item to offer it. Tap a slot to take it back."
		else
			status = "Press Ready when your offer is set."
		end
	end
	self.Status.Text = self.Detail or status
	self.Status.TextColor3 = if self.Detail then Theme.Color.Text else Theme.Color.TextDim
end

-- Called by UIController on every TradeState(view).
function TradePanel:SetView(view: { [string]: any })
	local previous = self.View
	self.View = view
	if not previous or previous.Id ~= view.Id then
		self.ChangedUntil = {}
		self.Detail = nil
		self:_setPick(nil)
	elseif previous.Version ~= view.Version then
		self.Detail = nil
	end
	self.TheirCaption.Text = ("%s's offer"):format(tostring(view.Them.Name or "Their"))
	self:_refreshSlots()
	self:_refreshGold()
	self:_refreshList(false)
	self:_refreshButtons()
	self:_refreshChangedTags()
end

function TradePanel:Open(view: { [string]: any }?)
	if typeof(view) == "table" then
		self:SetView(view)
	end
	self.IsOpen = true
	self.Sink.Visible = true
	self:_refreshList(true)
	self.Window:Open(self.ReadyButton.Button)
end

function TradePanel:Close()
	self.IsOpen = false
	self.Sink.Visible = false
	self:_setPick(nil)
	self.Window:Close() -- UIController sees the backdrop hide and sends TradeCancel
	self.View = nil
end

return TradePanel
