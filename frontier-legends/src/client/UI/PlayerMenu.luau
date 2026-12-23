-- Player menu (J-social.md §3.4, §4.5; mock-up concepts/23-social/player-menu.png), incoming trade requests and
-- guild invites.
-- An overlay, not a menu: UIController builds it after the panels and never closes it through OpenMenu.
--   * The card opens when SocialController.MenuRequested fires (a click or tap on another player's character, or a
--     row in the Party, Guild or "Players here" lists). It shows name, level, school and guild, then the actions from
--     PlayerMenu.actionsFor(userId). A tap outside, a menu opening, or the player leaving/walking away closes it.
--   * Trade requests ("Trade: Mira") and guild invites ("Guild: Iron Wolves [IRWF]"), with Accept / Decline and a
--     timer bar, stack at the top centre.
-- PlayerMenu.actionsFor(userId) is shared with other panels (I's PartyPanel "Players here" rows): a list of
-- { Id, Text, Enabled, Reason?, Run } built from the current state. No crosses anywhere: dots and diamonds only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local player = Players.LocalPlayer

local CARD_W = 200
local CARD_W_TOUCH = 300
local BUTTON_H = 36
local BUTTON_H_TOUCH = 48
local TOUCH_COLUMNS = 3
local Z = 30 -- above the menu windows (20 / 21)
local REQUEST_W = 330
local REQUEST_H = 56
local CLOSE_SLACK = 10 -- studs past MenuRange before an open card closes

local PlayerMenu = {}
PlayerMenu.__index = PlayerMenu

local registryRef: { [string]: any }? = nil

local function social(): any
	return registryRef and registryRef.SocialController
end

local function schoolName(school: any): string?
	local def = typeof(school) == "string" and (Weapons.Schools :: any)[school] or nil
	return if def then def.Name else nil
end

local function myLevel(): number
	local state = registryRef and registryRef.StateController
	local data = state and state.Data
	return if data and typeof(data.Level) == "number" then data.Level else 1
end

-- Party member row of the party view, if `userId` is in my party (level and school without an Inspect).
local function partyMember(userId: number): { [string]: any }?
	local party = registryRef and registryRef.PartyController
	local state = party and party.Party
	if typeof(state) ~= "table" or typeof(state.Members) ~= "table" then
		return nil
	end
	for _, member in state.Members do
		if typeof(member) == "table" and member.UserId == userId then
			return member
		end
	end
	return nil
end

-- Actions for the player menu and for other panels' player rows. Each: { Id, Text, Enabled, Reason?, Run }.
function PlayerMenu.actionsFor(userId: number): { { [string]: any } }
	local actions = {}
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player then
		return actions
	end
	local controller = social()
	local party = registryRef and registryRef.PartyController
	-- Party and guild invites work in the hub and in zones; trade is Greenhaven only (I-zones-spec.md §1); none of
	-- them in a dungeon.
	local hub = controller == nil or controller.Mode ~= "Dungeon"
	local tradeHere = controller == nil or controller.Mode == "Hub"

	if hub and party then
		local enabled, reason = true, nil
		if typeof(party.HasMember) == "function" and party:HasMember(userId) then
			enabled, reason = false, "In your party"
		elseif typeof(party.InParty) == "function" and party:InParty() and not party:IsLeader() then
			enabled, reason = false, "Leader only"
		end
		table.insert(actions, {
			Id = "Party",
			Text = "Invite to party",
			Enabled = enabled,
			Reason = reason,
			Run = function()
				party:Invite(userId)
			end,
		})
	end

	if hub and controller then
		local enabled, reason = true, nil
		if not tradeHere then
			enabled, reason = false, "Greenhaven only"
		elseif controller:IsTrading() then
			enabled, reason = false, "Already trading"
		elseif myLevel() < Balance.Trade.MinLevel then
			enabled, reason = false, ("Level %d"):format(Balance.Trade.MinLevel)
		end
		table.insert(actions, {
			Id = "Trade",
			Text = "Trade",
			Enabled = enabled,
			Reason = reason,
			Run = function()
				controller:RequestTrade(userId)
			end,
		})
	end

	local guild = controller and controller.Guild
	if hub and controller and typeof(guild) == "table" and (guild.Rank == "Leader" or guild.Rank == "Officer") then
		local enabled, reason = true, nil
		local theirGuild = target:GetAttribute("GuildId")
		if typeof(theirGuild) == "string" and theirGuild ~= "" then
			enabled, reason = false, if theirGuild == guild.Id then "In your guild" else "In a guild"
		end
		table.insert(actions, {
			Id = "Guild",
			Text = "Invite to guild",
			Enabled = enabled,
			Reason = reason,
			Run = function()
				if typeof(controller.GuildInvite) == "function" then
					controller:GuildInvite(userId)
				end
			end,
		})
	end

	table.insert(actions, {
		Id = "Friend",
		Text = "Add friend",
		Enabled = target.UserId > 0, -- Studio test players have negative ids
		Reason = if target.UserId > 0 then nil else "Test player",
		Run = function()
			pcall(function()
				StarterGui:SetCore("PromptSendFriendRequest", target)
			end)
		end,
	})

	if controller then
		table.insert(actions, {
			Id = "Inspect",
			Text = "Inspect",
			Enabled = true,
			Run = function()
				controller:Inspect(userId)
			end,
		})
	end
	return actions
end

-- Construction -------------------------------------------------------------------------------------------------------

function PlayerMenu.new(gui: ScreenGui, registry)
	registryRef = registry
	local self = setmetatable({}, PlayerMenu)
	self.Gui = gui
	self.Social = registry.SocialController
	self.Touch = UserInputService.TouchEnabled
	self.UserId = nil :: number?
	self.Anchor = nil :: Vector2?
	self.ShowInspect = false

	-- A transparent catcher behind the card: a tap outside closes the card.
	self.Catcher = Theme.create("TextButton", {
		Name = "PlayerMenuCatcher",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		Visible = false,
		ZIndex = Z - 1,
		Parent = gui,
	})
	self.Catcher.Activated:Connect(function()
		self:Hide()
	end)

	local width = if self.Touch then CARD_W_TOUCH else CARD_W
	self.Card = Theme.panel({
		Name = "PlayerMenu",
		Size = UDim2.fromOffset(width, 100),
		BackgroundTransparency = 0,
		Visible = false,
		ZIndex = Z,
		Parent = gui,
	})
	self.Card.Active = true
	local nameLabel = Theme.label({
		Name = "PlayerName",
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = Z,
		Parent = self.Card,
	})
	local infoLabel = Theme.label({
		Name = "Info",
		Position = UDim2.fromOffset(12, 30),
		Size = UDim2.new(1, -24, 0, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = Z,
		Parent = self.Card,
	})
	local guildLabel = Theme.label({
		Name = "Guild",
		Position = UDim2.fromOffset(12, 48),
		Size = UDim2.new(1, -24, 0, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		RichText = true,
		ZIndex = Z,
		Parent = self.Card,
	})
	self.NameLabel, self.InfoLabel, self.GuildLabel = nameLabel, infoLabel, guildLabel
	self.Line = Theme.line({
		Position = UDim2.fromOffset(12, 70),
		Size = UDim2.new(1, -24, 0, 1),
		ZIndex = Z,
		Parent = self.Card,
	})
	self.Buttons = Theme.create("Frame", {
		Name = "Buttons",
		Position = UDim2.fromOffset(8, 78),
		Size = UDim2.new(1, -16, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = Z,
		Parent = self.Card,
	})
	self.InspectLabel = Theme.label({
		Name = "InspectText",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 0, 0),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Visible = false,
		ZIndex = Z,
		Parent = self.Card,
	})

	self:_buildRequests()

	if self.Social then
		self.Social.MenuRequested:Connect(function(userId, position)
			self:Show(userId, position)
		end)
		self.Social.InspectChanged:Connect(function(userId)
			if userId == self.UserId then
				self:Refresh()
			end
		end)
		self.Social.TradeChanged:Connect(function()
			self:Refresh()
		end)
		self.Social.GuildChanged:Connect(function()
			self:Refresh()
		end)
		self.Social.RequestsChanged:Connect(function()
			self:_refreshRequests()
		end)
		self.Social.GuildInvitesChanged:Connect(function()
			self:_refreshRequests()
		end)
	end
	local party = registry.PartyController
	if party then
		party.PartyChanged:Connect(function()
			self:Refresh()
		end)
	end
	Players.PlayerRemoving:Connect(function(leaving)
		if leaving.UserId == self.UserId then
			self:Hide()
		end
	end)
	-- Close when a menu panel opens, or the target walks out of range; move the timer bars.
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then
			return
		end
		acc = 0
		self:_tickRequests()
		if self.UserId then
			local ui = registry.UIController
			if ui and ui.Menus and ui:IsAnyMenuOpen() then
				self:Hide()
				return
			end
			local target = Players:GetPlayerByUserId(self.UserId)
			local mine = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local theirs = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
			if
				mine
				and theirs
				and ((mine :: BasePart).Position - (theirs :: BasePart).Position).Magnitude
					> Balance.Social.MenuRange + CLOSE_SLACK
			then
				self:Hide()
			end
		end
	end)
	return self
end

-- Card --------------------------------------------------------------------------------------------------------------

function PlayerMenu:Show(userId: number, position: Vector2?)
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player then
		return
	end
	self.UserId = userId
	self.Anchor = position
	self.ShowInspect = false
	if self.Social then
		self.Social:Inspect(userId) -- level, school and guild for the header
	end
	self.Catcher.Visible = true
	self.Card.Visible = true
	self:Refresh()
end

function PlayerMenu:Hide()
	self.UserId = nil
	self.Catcher.Visible = false
	self.Card.Visible = false
end

function PlayerMenu:IsOpen(): boolean
	return self.UserId ~= nil
end

local function hex(color: Color3): string
	return ("#%02X%02X%02X"):format(
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

function PlayerMenu:_header(target: Player)
	local inspect = self.Social and self.Social.Inspects[target.UserId]
	local member = partyMember(target.UserId)
	local level = (inspect and inspect.Level) or (member and member.Level)
	local school = schoolName((inspect and inspect.School) or (member and member.School))
	self.NameLabel.Text = target.DisplayName
	local parts = {}
	if typeof(level) == "number" then
		table.insert(parts, "Lv " .. level)
	end
	if school then
		table.insert(parts, school)
	end
	self.InfoLabel.Text = if #parts > 0 then table.concat(parts, "  ·  ") else "@" .. target.Name

	local tag = target:GetAttribute("GuildTag")
	if typeof(tag) == "string" and tag ~= "" then
		local colors = Balance.Guild.Colors
		local c1 = colors[tonumber(target:GetAttribute("GuildC1")) or 1] or Theme.Color.Gold
		local guildName = inspect and typeof(inspect.Guild) == "table" and inspect.Guild.Name or nil
		self.GuildLabel.Text = ('<font color="%s">[%s]</font>%s'):format(
			hex(c1),
			tag,
			if typeof(guildName) == "string" then " " .. guildName else ""
		)
	else
		self.GuildLabel.Text = ""
	end
end

function PlayerMenu:Refresh()
	local userId = self.UserId
	if not userId then
		return
	end
	local target = Players:GetPlayerByUserId(userId)
	if not target then
		self:Hide()
		return
	end
	self:_header(target)
	local hasGuild = self.GuildLabel.Text ~= ""
	local top = if hasGuild then 70 else 54
	self.Line.Position = UDim2.fromOffset(12, top)
	self.Buttons.Position = UDim2.fromOffset(8, top + 8)

	Widgets.clear(self.Buttons)
	local actions = PlayerMenu.actionsFor(userId)
	local height = if self.Touch then BUTTON_H_TOUCH else BUTTON_H
	local columns = if self.Touch then TOUCH_COLUMNS else 1
	local inner = (if self.Touch then CARD_W_TOUCH else CARD_W) - 16
	local gap = 6
	local buttonW = math.floor((inner - (columns - 1) * gap) / columns)
	for index, action in actions do
		local column = (index - 1) % columns
		local row = (index - 1) // columns
		local button = Theme.button({
			Name = action.Id,
			Position = UDim2.fromOffset(column * (buttonW + gap), row * (height + gap)),
			Size = UDim2.fromOffset(buttonW, height),
			Text = if action.Enabled then action.Text else (action.Reason or action.Text),
			TextSize = if self.Touch then Theme.TextSize.Small else Theme.TextSize.Caption,
			TextColor3 = if action.Enabled then Theme.Color.Text else Theme.Color.TextDim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Active = action.Enabled,
			ZIndex = Z,
			Parent = self.Buttons,
		})
		button.Activated:Connect(function()
			if not action.Enabled then
				return
			end
			action.Run()
			if action.Id == "Inspect" then
				self.ShowInspect = true
				self:Refresh()
			elseif action.Id ~= "Friend" then
				self:Hide()
			end
		end)
	end
	local rows = math.max(1, math.ceil(#actions / columns))
	local buttonsH = rows * height + (rows - 1) * gap
	self.Buttons.Size = UDim2.new(1, -16, 0, buttonsH)
	local bottom = top + 8 + buttonsH + 8

	-- Inspect details (server-built, read-only).
	local inspect = self.Social and self.Social.Inspects[userId]
	if self.ShowInspect and inspect then
		local lines = {}
		local weapon = (Weapons.Items :: any)[inspect.Weapon]
		if weapon then
			local enhance = tonumber(inspect.Enhance) or 0
			table.insert(lines, ("%s%s  (Tier %d)"):format(
				weapon.Name,
				if enhance > 0 then " +" .. enhance else "",
				tonumber(inspect.Tier) or weapon.Tier or 0
			))
		end
		if typeof(inspect.Mastery) == "table" then
			local parts = {}
			for _, school in Weapons.SchoolOrder do
				local level = inspect.Mastery[school]
				if typeof(level) == "number" then
					table.insert(parts, ("%s %d"):format(schoolName(school) or school, level))
				end
			end
			if #parts > 0 then
				table.insert(lines, "Mastery: " .. table.concat(parts, ", "))
			end
		end
		local text = if #lines > 0 then table.concat(lines, "\n") else "Nothing to show."
		local lineCount = #lines + 1 + (if self.Touch then 0 else 1) -- room for wrapping on the narrow card
		self.InspectLabel.Text = text
		self.InspectLabel.Position = UDim2.fromOffset(12, bottom - 2)
		self.InspectLabel.Size = UDim2.new(1, -24, 0, lineCount * 16)
		self.InspectLabel.Visible = true
		bottom += lineCount * 16 + 4
	else
		self.InspectLabel.Visible = false
	end

	local width = if self.Touch then CARD_W_TOUCH else CARD_W
	self.Card.Size = UDim2.fromOffset(width, bottom)
	self:_place(Vector2.new(width, bottom))
end

-- Next to the clicked character (right of it, else left), clamped to the canvas; centred on touch and when opened
-- from a list row without a position.
function PlayerMenu:_place(size: Vector2)
	local canvas = Theme.canvasSize(self.Gui)
	local margin = Theme.Layout.Margin
	local x, y
	if self.Touch or not self.Anchor then
		x = (canvas.X - size.X) / 2
		y = math.max(margin, (canvas.Y - size.Y) / 2 - 20)
	else
		local anchor = self.Anchor :: Vector2
		x = anchor.X + 24
		if x + size.X > canvas.X - margin then
			x = anchor.X - 24 - size.X
		end
		y = anchor.Y - size.Y / 2
	end
	x = math.clamp(x, margin, math.max(margin, canvas.X - size.X - margin))
	y = math.clamp(y, margin, math.max(margin, canvas.Y - size.Y - margin))
	self.Card.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
end

-- Trade requests --------------------------------------------------------------------------------------------------

function PlayerMenu:_buildRequests()
	self.RequestHolder = Theme.create("Frame", {
		Name = "SocialRequests",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Theme.Layout.Margin),
		Size = UDim2.fromOffset(REQUEST_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = Z,
		Parent = self.Gui,
	})
	Theme.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = self.RequestHolder,
	})
	self.RequestRows = {} :: { [string]: { Row: Frame, Bar: Frame, ExpiresAt: number, Duration: number } }
end

-- Trade requests and guild invites as one list of rows: { Key, Text, ExpiresAt, Duration, Respond(accept) }.
function PlayerMenu:_requestEntries(): { { [string]: any } }
	local entries = {}
	local controller = self.Social
	if not controller then
		return entries
	end
	for _, request in controller.TradeRequests do
		table.insert(entries, {
			Key = request.TradeId,
			Text = "Trade: " .. tostring(request.FromName),
			ExpiresAt = request.ExpiresAt,
			Duration = request.Duration,
			Respond = function(accept: boolean)
				controller:RespondTrade(request.TradeId, accept)
			end,
		})
	end
	for _, invite in controller.GuildInvites do
		table.insert(entries, {
			Key = "guild:" .. invite.GuildId,
			Text = ("Guild: %s [%s]"):format(invite.Name, invite.Tag),
			ExpiresAt = invite.ExpiresAt,
			Duration = invite.Duration,
			Respond = function(accept: boolean)
				controller:GuildRespond(invite.GuildId, accept)
			end,
		})
	end
	return entries
end

function PlayerMenu:_refreshRequests()
	local live: { [string]: boolean } = {}
	for order, entry in self:_requestEntries() do
		live[entry.Key] = true
		if not self.RequestRows[entry.Key] then
			self:_requestRow(order, entry)
		end
	end
	for id, entry in self.RequestRows do
		if not live[id] then
			entry.Row:Destroy()
			self.RequestRows[id] = nil
		end
	end
end

function PlayerMenu:_requestRow(order: number, request: { [string]: any })
	local row = Theme.panel({
		Name = request.Key,
		LayoutOrder = order,
		Size = UDim2.fromOffset(REQUEST_W, REQUEST_H),
		BackgroundTransparency = 0,
		ZIndex = Z,
		Parent = self.RequestHolder,
	})
	Theme.label({
		Name = "Text",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -196, 1, -6),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = request.Text,
		ZIndex = Z,
		Parent = row,
	})
	local accept = Theme.button({
		Name = "Accept",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -96, 0.5, -2),
		Size = UDim2.fromOffset(86, 42),
		Text = "Accept",
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Emerald,
		ZIndex = Z,
		Parent = row,
	})
	local decline = Theme.button({
		Name = "Decline",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, -2),
		Size = UDim2.fromOffset(86, 42),
		Text = "Decline",
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.TextDim,
		ZIndex = Z,
		Parent = row,
	})
	local bar = Theme.create("Frame", {
		Name = "Timer",
		Position = UDim2.new(0, 0, 1, -3),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		ZIndex = Z,
		Parent = row,
	})
	accept.Activated:Connect(function()
		request.Respond(true)
	end)
	decline.Activated:Connect(function()
		request.Respond(false)
	end)
	self.RequestRows[request.Key] = {
		Row = row,
		Bar = bar,
		ExpiresAt = request.ExpiresAt,
		Duration = math.max(request.Duration or Balance.Trade.RequestTimeout, 1),
	}
end

function PlayerMenu:_tickRequests()
	local now = os.clock()
	for _, entry in self.RequestRows do
		local left = math.clamp((entry.ExpiresAt - now) / entry.Duration, 0, 1)
		entry.Bar.Size = UDim2.new(left, 0, 0, 3)
	end
end

return PlayerMenu
