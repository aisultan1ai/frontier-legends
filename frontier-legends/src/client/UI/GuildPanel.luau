-- Guild panel (key G, the 6th menu button): J-social.md §2, §4.5; mock-up concepts/23-social/guild-panel.png.
-- Tabs:
--   Roster    members sorted Here / other server / offline; the selected member's actions by rank (Join their
--             server, Promote / Demote, Kick, Make leader).
--   Guild     name, tag and colours, leader and founding date, the message of the day (editable by Leader and
--             Officers), Leave / Disband, and the guild log.
--   Invites   in a guild: invite by exact username (Leader, Officer) and the open invites. Without a guild: the
--             invites received (Accept / Decline) and where to found one.
--   Settings  the three social toggles (trade requests, guild invites, party invites).
-- Without a guild only Invites and Settings show. Everything goes through SocialController; the server re-checks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Places = require(Data:WaitForChild("Places"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local player = Players.LocalPlayer
local CONFIG = Balance.Guild

local TAB_W = 104
local LIST_W = 410
local PANE_X = 422
local PANE_W = 676 - PANE_X
local HALF_W = math.floor((PANE_W - 6) / 2)
local ROSTER_REFRESH = 15

local GuildPanel = {}
GuildPanel.__index = GuildPanel

local function hex(color: Color3): string
	return ("#%02X%02X%02X"):format(
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

local function guildColor(index: any): Color3
	return CONFIG.Colors[tonumber(index) or 1] or Theme.Color.Gold
end

local function schoolName(school: any): string?
	local def = typeof(school) == "string" and (Weapons.Schools :: any)[school] or nil
	return if def then def.Name else nil
end

local function ago(seconds: number): string
	if seconds < 3600 then
		return ("%d min"):format(math.max(1, seconds // 60))
	elseif seconds < 86400 then
		return ("%d h"):format(seconds // 3600)
	end
	return ("%d d"):format(seconds // 86400)
end

local function clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local RANK_ORDER = { Leader = 3, Officer = 2, Member = 1 }

-- My Places key (Places.CurrentKey is Slice 9; before it every non-dungeon server is Greenhaven).
local MY_PLACE: string = (function()
	local places = Places :: any
	if type(places.CurrentKey) == "function" then
		local ok, current = pcall(places.CurrentKey)
		if ok and type(current) == "string" then
			return current
		end
	end
	return if Places.Current() == "Dungeon" then "AncientRuins" else "Greenhaven"
end)()

local function placeName(placeKey: any): string
	local places = Places :: any
	local entry = if type(placeKey) == "string"
		then (if type(places.Get) == "function" then places.Get(placeKey) else places[placeKey])
		else nil
	if type(entry) == "table" and type(entry.Name) == "string" then
		return entry.Name
	end
	if type(placeKey) ~= "string" or placeKey == "" then
		return "Greenhaven"
	end
	return (string.gsub(placeKey, "(%l)(%u)", "%1 %2")) -- "IronHills" -> "Iron Hills"
end

-- "Here" (0), same Place other server (1), another Place (2), offline (3).
local function presenceOrder(row: any): number
	if row.Here then
		return 0
	elseif row.Online and (row.PlaceKey or "Greenhaven") == MY_PLACE then
		return 1
	elseif row.Online then
		return 2
	end
	return 3
end

local function statusOf(row: any): (string, Color3)
	if row.Here or (row.UserId == player.UserId) then
		return "Here", Theme.Color.Emerald
	elseif row.Online and row.Mode == "Dungeon" then
		return "In a dungeon", Theme.Color.Gold
	elseif row.Online and (row.PlaceKey or "Greenhaven") == MY_PLACE then
		return "Other server", Theme.Color.Gold
	elseif row.Online then
		return placeName(row.PlaceKey), Theme.Color.Gold
	end
	local seen = tonumber(row.Seen)
	if seen and seen > 0 then
		return "Offline " .. ago(os.time() - seen), Theme.Color.TextDim
	end
	return "Offline", Theme.Color.TextDim
end

local function logText(entry: any): string
	local actor = tostring(entry.Actor or "Someone")
	local target = tostring(entry.Target or "someone")
	local kind = entry.Kind
	if kind == "Found" then
		return actor .. " founded the guild"
	elseif kind == "Join" then
		return actor .. " joined the guild"
	elseif kind == "Leave" then
		return actor .. " left the guild"
	elseif kind == "Kick" then
		return ("%s was removed by %s"):format(target, actor)
	elseif kind == "Rank" then
		return ("%s is now %s"):format(target, if entry.Extra == "Officer" then "an Officer" else "a Member")
	elseif kind == "Leader" then
		return target .. " is the new Leader"
	elseif kind == "Motd" then
		return "Message of the day updated"
	elseif kind == "Disband" then
		return "The guild was disbanded"
	end
	return tostring(kind)
end

function GuildPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, GuildPanel)
	self.State = registry.StateController
	self.Social = registry.SocialController
	self.IsOpen = false
	self.Tab = "Roster"
	self.Selected = nil :: number? -- roster userId
	self.SelectedInvite = nil :: string? -- received invite guild id
	self.RosterAsked = 0

	self.Window = Widgets.window(gui, {
		Name = "Guild",
		Title = "Guild",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.Tabs = Widgets.tabs({
		Parent = self.Window.Header,
		Position = UDim2.fromOffset(130, 0),
		Names = { "Roster", "Guild", "Invites", "Settings" },
		Width = TAB_W,
		OnSelect = function(name)
			self.Tab = name
			if name == "Roster" then
				self:_askRoster(true)
			end
			self:Refresh()
		end,
	})
	self:_build()

	local function refresh()
		if self.IsOpen then
			self:Refresh()
		end
	end
	if self.Social then
		self.Social.GuildChanged:Connect(refresh)
		self.Social.RosterChanged:Connect(refresh)
		self.Social.GuildInvitesChanged:Connect(refresh)
	end
	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Settings" or key == "Guild" or key == "Level" or key == "Gold" then
			refresh()
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 or not self.IsOpen then
			return
		end
		acc = 0
		if self.Tab == "Roster" then
			self:_askRoster(false)
		elseif self.Tab == "Invites" then
			self:_refreshInvites() -- countdowns
		end
	end)
	return self
end

-- Build -----------------------------------------------------------------------------------------------------------

local function page(body: Instance, name: string): Frame
	return Theme.create("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = body,
	})
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local base = {
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	}
	for k, v in props do
		base[k] = v
	end
	return Theme.label(base)
end

function GuildPanel:_build()
	local body = self.Window.Body
	self.Pages = {
		Roster = page(body, "Roster"),
		Guild = page(body, "Guild"),
		Invites = page(body, "Invites"),
		Settings = page(body, "Settings"),
	}

	-- Roster ------------------------------------------------------------------------------------------------------
	local roster = self.Pages.Roster
	self.RosterHeader = label(roster, {
		Size = UDim2.fromOffset(LIST_W, 20),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		RichText = true,
	})
	self.RosterList = Widgets.list({
		Parent = roster,
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.fromOffset(LIST_W, 226),
	})
	self.MemberName = label(roster, {
		Position = UDim2.fromOffset(PANE_X, 0),
		Size = UDim2.fromOffset(PANE_W, 26),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
	})
	self.MemberInfo = label(roster, {
		Position = UDim2.fromOffset(PANE_X, 26),
		Size = UDim2.fromOffset(PANE_W, 36),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	self.JoinButton = Widgets.action({
		Parent = roster,
		Position = UDim2.fromOffset(PANE_X, 66),
		Width = PANE_W,
		Text = "Join their server",
		OnClick = function()
			if self.Selected and self.Social then
				self.Social:GuildJoinServer(self.Selected)
			end
		end,
	})
	self.RankButton = Widgets.action({
		Parent = roster,
		Position = UDim2.fromOffset(PANE_X, 128),
		Width = HALF_W,
		Text = "Promote",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_toggleRank()
		end,
	})
	self.KickButton = Widgets.action({
		Parent = roster,
		Position = UDim2.fromOffset(PANE_X + HALF_W + 6, 128),
		Width = HALF_W,
		Text = "Kick",
		Color = Theme.Color.Danger,
		OnClick = function()
			self:_kick()
		end,
	})
	self.LeaderButton = Widgets.action({
		Parent = roster,
		Position = UDim2.fromOffset(PANE_X, 190),
		Width = PANE_W,
		Text = "Make leader",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_transfer()
		end,
	})

	-- Guild -------------------------------------------------------------------------------------------------------
	local info = self.Pages.Guild
	self.GuildName = Theme.title({
		Size = UDim2.fromOffset(330, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = info,
	})
	self.GuildLine = label(info, {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.fromOffset(330, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		RichText = true,
	})
	label(info, {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.fromOffset(330, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
		Text = "Message of the day",
	})
	local motdFrame = Theme.create("Frame", {
		Position = UDim2.fromOffset(0, 76),
		Size = UDim2.fromOffset(330, 104),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		Parent = info,
	})
	Theme.corner(motdFrame)
	Theme.stroke(motdFrame, Theme.Color.GoldDim, 0.4, 1)
	self.Motd = Theme.create("TextBox", {
		Name = "Motd",
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.new(1, -16, 1, -12),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		MultiLine = true,
		TextWrapped = true,
		Font = Theme.Font.Text,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = "No message yet.",
		PlaceholderColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
		Parent = motdFrame,
	})
	self.Motd:GetPropertyChangedSignal("Text"):Connect(function()
		if #self.Motd.Text > CONFIG.MotdMax then
			self.Motd.Text = string.sub(self.Motd.Text, 1, CONFIG.MotdMax)
		end
		self:_refreshMotdButton()
	end)
	self.MotdButton = Widgets.action({
		Parent = info,
		Position = UDim2.fromOffset(0, 192),
		Width = 162,
		Text = "Save message",
		Color = Theme.Color.Gold,
		OnClick = function()
			if self.Social then
				self.Social:GuildSetMotd(self.Motd.Text)
			end
		end,
	})
	self.LeaveButton = Widgets.action({
		Parent = info,
		Position = UDim2.fromOffset(168, 192),
		Width = 162,
		Text = "Leave guild",
		Color = Theme.Color.Danger,
		OnClick = function()
			self:_leave()
		end,
	})
	label(info, {
		Position = UDim2.fromOffset(342, 0),
		Size = UDim2.fromOffset(334, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
		Text = "Guild log",
	})
	self.LogList = Widgets.list({
		Parent = info,
		Position = UDim2.fromOffset(342, 20),
		Size = UDim2.fromOffset(334, 228),
		Padding = 2,
	})

	-- Invites -----------------------------------------------------------------------------------------------------
	local invites = self.Pages.Invites
	self.InviteCaption = label(invites, {
		Size = UDim2.fromOffset(676, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
	})
	local field = Theme.create("Frame", {
		Name = "UsernameField",
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.fromOffset(300, Widgets.Touch),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		Parent = invites,
	})
	Theme.corner(field)
	Theme.stroke(field, Theme.Color.GoldDim, 0.4, 1)
	self.UsernameField = field
	self.UsernameBox = Theme.create("TextBox", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = Theme.Font.Text,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = "Roblox username",
		PlaceholderColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = field,
	})
	self.InviteButton = Widgets.action({
		Parent = invites,
		Position = UDim2.fromOffset(306, 22),
		Width = 140,
		Text = "Invite",
		OnClick = function()
			local name = string.gsub(self.UsernameBox.Text, "%s", "")
			if name ~= "" and #name <= 20 and self.Social then
				self.Social:GuildInviteName(name)
				self.UsernameBox.Text = ""
			end
		end,
	})
	self.InviteHint = label(invites, {
		Position = UDim2.fromOffset(454, 22),
		Size = UDim2.fromOffset(222, Widgets.Touch),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextWrapped = true,
	})
	self.InviteListCaption = label(invites, {
		Position = UDim2.fromOffset(0, 86),
		Size = UDim2.fromOffset(676, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
	})
	self.InviteList = Widgets.list({
		Parent = invites,
		Position = UDim2.fromOffset(0, 106),
		Size = UDim2.fromOffset(LIST_W, 142),
	})
	self.AcceptButton = Widgets.action({
		Parent = invites,
		Position = UDim2.fromOffset(PANE_X, 106),
		Width = HALF_W,
		Text = "Accept",
		OnClick = function()
			if self.SelectedInvite and self.Social then
				self.Social:GuildRespond(self.SelectedInvite, true)
				self.SelectedInvite = nil
			end
		end,
	})
	self.DeclineButton = Widgets.action({
		Parent = invites,
		Position = UDim2.fromOffset(PANE_X + HALF_W + 6, 106),
		Width = HALF_W,
		Text = "Decline",
		Color = Theme.Color.TextDim,
		OnClick = function()
			if self.SelectedInvite and self.Social then
				self.Social:GuildRespond(self.SelectedInvite, false)
				self.SelectedInvite = nil
			end
		end,
	})
	self.FoundHint = label(invites, {
		Position = UDim2.fromOffset(PANE_X, 170),
		Size = UDim2.fromOffset(PANE_W, 78),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = ("Found your own guild at the Guild Registry in the Guild Quarter (level %d, %s Gold)."):format(
			CONFIG.CreateLevel,
			Theme.formatNumber(CONFIG.CreateCost)
		),
	})

	-- Settings ----------------------------------------------------------------------------------------------------
	local settings = self.Pages.Settings
	label(settings, {
		Size = UDim2.fromOffset(676, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
		Text = "Who can send you requests",
	})
	self.Toggles = {}
	for index, entry in { { "Trades", "Trade requests" }, { "GuildInvites", "Guild invites" }, { "PartyInvites", "Party invites" } } do
		local settingKey = entry[1]
		self.Toggles[settingKey] = Widgets.toggle({
			Parent = settings,
			Position = UDim2.fromOffset(0, 24 + (index - 1) * 60),
			Width = 400,
			Text = entry[2],
			Value = true,
			OnChanged = function(value)
				if self.Social then
					self.Social:SetSocialSetting(settingKey, value)
				end
			end,
		})
	end
	label(settings, {
		Position = UDim2.fromOffset(0, 210),
		Size = UDim2.fromOffset(676, 36),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextWrapped = true,
		Text = "Turned off, other players can't send you that request. You can still send your own.",
	})
end

-- Actions -----------------------------------------------------------------------------------------------------------

function GuildPanel:_selectedRow(): any
	for _, row in (self.Social and self.Social.Roster) or {} do
		if row.UserId == self.Selected then
			return row
		end
	end
	return nil
end

function GuildPanel:_toggleRank()
	local row = self:_selectedRow()
	if row and self.Social then
		self.Social:GuildSetRank(row.UserId, if row.Rank == "Officer" then "Member" else "Officer")
	end
end

function GuildPanel:_kick()
	local row = self:_selectedRow()
	if not row or not self.Social then
		return
	end
	Widgets.confirm(self.Window, "Remove member", ("Remove %s from the guild?"):format(tostring(row.Name)), "Remove", function()
		self.Social:GuildKick(row.UserId)
		self.Selected = nil
	end)
end

function GuildPanel:_transfer()
	local row = self:_selectedRow()
	if not row or not self.Social then
		return
	end
	Widgets.confirm(
		self.Window,
		"Make leader",
		("Make %s the Leader? You become an Officer."):format(tostring(row.Name)),
		"Make leader",
		function()
			self.Social:GuildTransfer(row.UserId)
		end
	)
end

function GuildPanel:_leave()
	local guild = self.Social and self.Social.Guild
	if not guild then
		return
	end
	if guild.Rank == "Leader" then
		if (tonumber(guild.MemberCount) or 0) <= CONFIG.DisbandMaxMembers then
			Widgets.confirm(
				self.Window,
				"Disband guild",
				("Disband %s? Its name and tag become free again. There is no refund."):format(tostring(guild.Name)),
				"Disband",
				function()
					self.Social:GuildDisband()
				end
			)
		end
		return
	end
	Widgets.confirm(
		self.Window,
		"Leave guild",
		("Leave %s? You can't join or found a guild for %d hours."):format(
			tostring(guild.Name),
			CONFIG.RejoinCooldown // 3600
		),
		"Leave",
		function()
			self.Social:GuildLeave()
		end
	)
end

function GuildPanel:_askRoster(force: boolean)
	if not self.Social or not self.Social.Guild then
		return
	end
	local now = os.clock()
	if force or now - self.RosterAsked >= ROSTER_REFRESH then
		self.RosterAsked = now
		self.Social:GuildRoster()
	end
end

-- Refresh -----------------------------------------------------------------------------------------------------------

function GuildPanel:Refresh()
	local guild = self.Social and self.Social.Guild
	self.Tabs.Buttons.Roster.Visible = guild ~= nil
	self.Tabs.Buttons.Guild.Visible = guild ~= nil
	if not guild and (self.Tab == "Roster" or self.Tab == "Guild") then
		self.Tab = "Invites"
		self.Tabs:Select("Invites", true)
	end
	for name, frame in self.Pages do
		frame.Visible = name == self.Tab
	end
	if guild then
		self.Window:SetTitle(("[%s]"):format(tostring(guild.Tag)))
	else
		self.Window:SetTitle("Guild")
	end
	if self.Tab == "Roster" then
		self:_refreshRoster()
	elseif self.Tab == "Guild" then
		self:_refreshGuild()
	elseif self.Tab == "Invites" then
		self:_refreshInvites()
	elseif self.Tab == "Settings" then
		self:_refreshSettings()
	end
end

function GuildPanel:_sortedRoster(): { any }
	local rows = table.clone((self.Social and self.Social.Roster) or {})
	table.sort(rows, function(a, b)
		local pa, pb = presenceOrder(a), presenceOrder(b)
		if pa ~= pb then
			return pa < pb
		end
		local ra, rb = RANK_ORDER[a.Rank] or 0, RANK_ORDER[b.Rank] or 0
		if ra ~= rb then
			return ra > rb
		end
		return tostring(a.Name) < tostring(b.Name)
	end)
	return rows
end

function GuildPanel:_refreshRoster()
	local guild = self.Social and self.Social.Guild
	if not guild then
		return
	end
	local rows = self:_sortedRoster()
	local online = 0
	for _, row in rows do
		if row.Online or row.UserId == player.UserId then
			online += 1
		end
	end
	local colors = guild.Colors or { 1, 2 }
	self.RosterHeader.Text = ('<font color="%s"><b>[%s]</b></font>  <b>%s</b>  ·  %d / %d  ·  %d online'):format(
		hex(guildColor(colors[1])),
		tostring(guild.Tag),
		tostring(guild.Name),
		tonumber(guild.MemberCount) or #rows,
		tonumber(guild.MaxMembers) or CONFIG.MaxMembers,
		online
	)
	if not self.Selected or not self:_selectedRow() then
		self.Selected = player.UserId
	end
	Widgets.clear(self.RosterList)
	for order, row in rows do
		local status, statusColor = statusOf(row)
		local parts = {}
		if typeof(row.Level) == "number" then
			table.insert(parts, "Lv " .. row.Level)
		end
		local school = schoolName(row.School)
		if school then
			table.insert(parts, school)
		end
		table.insert(parts, tostring(row.Rank))
		local you = row.UserId == player.UserId
		local button, setSelected = Widgets.row({
			Parent = self.RosterList,
			LayoutOrder = order,
			Title = tostring(row.Name) .. (if you then " (you)" else ""),
			TitleColor = if row.Rank == "Leader" then Theme.Color.Gold else Theme.Color.Text,
			Subtitle = table.concat(parts, "  ·  "),
			Right = status,
			RightColor = statusColor,
			OnSelect = function()
				self.Selected = row.UserId
				self:_refreshRoster()
			end,
		})
		local right = button:FindFirstChild("Right")
		if right and right:IsA("TextLabel") then
			right.TextSize = Theme.TextSize.Small
		end
		setSelected(row.UserId == self.Selected)
	end
	self:_refreshMember()
end

function GuildPanel:_refreshMember()
	local guild = self.Social and self.Social.Guild
	local row = self:_selectedRow()
	local visible = guild ~= nil and row ~= nil
	self.MemberName.Visible = visible
	self.MemberInfo.Visible = visible
	if not guild or not row then
		for _, button in { self.JoinButton, self.RankButton, self.KickButton, self.LeaderButton } do
			button:SetVisible(false)
		end
		return
	end
	local you = row.UserId == player.UserId
	local status = statusOf(row)
	local parts = { tostring(row.Rank) }
	if typeof(row.Level) == "number" then
		table.insert(parts, "Lv " .. row.Level)
	end
	local school = schoolName(row.School)
	if school then
		table.insert(parts, school)
	end
	table.insert(parts, string.lower(status))
	self.MemberName.Text = tostring(row.Name) .. (if you then " (you)" else "")
	self.MemberInfo.Text = table.concat(parts, "  ·  ")

	local myRank = guild.Rank
	local otherServer = row.Online and not row.Here and row.Mode ~= "Dungeon" and not you
	self.JoinButton:SetVisible(otherServer)
	if otherServer then
		local samePlace = (row.PlaceKey or "Greenhaven") == MY_PLACE
		self.JoinButton:Set(true, if samePlace then "Join their server" else "Join in " .. placeName(row.PlaceKey))
	end
	local leader = myRank == "Leader" and not you
	self.RankButton:SetVisible(leader and row.Rank ~= "Leader")
	self.RankButton:Set(true, if row.Rank == "Officer" then "Demote" else "Promote")
	self.KickButton:SetVisible(
		not you and (myRank == "Leader" or (myRank == "Officer" and row.Rank == "Member"))
	)
	self.LeaderButton:SetVisible(leader)
	-- Keep the buttons packed under the info lines.
	local y = 66
	if otherServer then
		y += 62
	end
	self.RankButton.Button.Position = UDim2.fromOffset(PANE_X, y)
	self.KickButton.Button.Position = UDim2.fromOffset(
		if self.RankButton.Button.Visible then PANE_X + HALF_W + 6 else PANE_X,
		y
	)
	if self.RankButton.Button.Visible or self.KickButton.Button.Visible then
		y += 62
	end
	self.LeaderButton.Button.Position = UDim2.fromOffset(PANE_X, y)
end

function GuildPanel:_refreshMotdButton()
	local guild = self.Social and self.Social.Guild
	if not guild then
		return
	end
	local canEdit = guild.Rank == "Leader" or guild.Rank == "Officer"
	self.MotdButton:SetVisible(canEdit)
	self.MotdButton:Set(canEdit and self.Motd.Text ~= tostring(guild.Motd or ""), "Save message")
end

function GuildPanel:_refreshGuild()
	local guild = self.Social and self.Social.Guild
	if not guild then
		return
	end
	local colors = guild.Colors or { 1, 2 }
	self.GuildName.Text = tostring(guild.Name)
	self.GuildName.TextColor3 = guildColor(colors[1])
	local founded = tonumber(guild.CreatedAt)
	local parts = {
		('<font color="%s"><b>[%s]</b></font>'):format(hex(guildColor(colors[2])), tostring(guild.Tag)),
	}
	if guild.LeaderName then
		table.insert(parts, "Leader " .. tostring(guild.LeaderName))
	end
	if founded and founded > 0 then
		table.insert(parts, "founded " .. os.date("!%d %b %Y", founded))
	end
	table.insert(parts, ("%d / %d"):format(tonumber(guild.MemberCount) or 1, tonumber(guild.MaxMembers) or CONFIG.MaxMembers))
	self.GuildLine.Text = table.concat(parts, "  ·  ")

	local canEdit = guild.Rank == "Leader" or guild.Rank == "Officer"
	self.Motd.TextEditable = canEdit
	if not self.Motd:IsFocused() then
		self.Motd.Text = tostring(guild.Motd or "")
	end
	self:_refreshMotdButton()

	if guild.Rank == "Leader" then
		local alone = (tonumber(guild.MemberCount) or 0) <= CONFIG.DisbandMaxMembers
		self.LeaveButton:Set(alone, if alone then "Disband" else "Make a leader first")
	else
		self.LeaveButton:Set(true, "Leave guild")
	end

	Widgets.clear(self.LogList)
	local now = os.time()
	for order, entry in guild.Log or {} do
		local row = Theme.create("Frame", {
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = self.LogList,
		})
		label(row, {
			Position = UDim2.fromOffset(6, 0),
			Size = UDim2.new(1, -60, 1, 0),
			TextSize = Theme.TextSize.Small,
			Text = logText(entry),
		})
		label(row, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 0),
			Size = UDim2.fromOffset(50, 24),
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Color.TextDim,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = ago(math.max(0, now - (tonumber(entry.At) or now))),
		})
	end
end

function GuildPanel:_refreshInvites()
	local guild = self.Social and self.Social.Guild
	local inGuild = guild ~= nil
	local canInvite = inGuild and (guild.Rank == "Leader" or guild.Rank == "Officer")
	self.UsernameField.Visible = canInvite
	self.InviteButton:SetVisible(canInvite)
	self.InviteHint.Visible = inGuild
	self.AcceptButton:SetVisible(not inGuild)
	self.DeclineButton:SetVisible(not inGuild)
	self.FoundHint.Visible = not inGuild
	Widgets.clear(self.InviteList)

	if inGuild then
		self.InviteCaption.Text = if canInvite
			then "Invite a player on any server (exact Roblox username)"
			else "Only the Leader and Officers can invite."
		self.InviteHint.Text = ("Open invites %d / %d. Players here: use the player menu."):format(
			tonumber(guild.OpenInvites) or 0,
			CONFIG.MaxOpenInvites
		)
		self.InviteListCaption.Text = "Sent invites"
		self.InviteList.Position = UDim2.fromOffset(0, 106)
		local now = os.time()
		for order, invite in guild.Invites or {} do
			Widgets.row({
				Parent = self.InviteList,
				LayoutOrder = order,
				Title = tostring(invite.Name or ("Player " .. tostring(invite.UserId))),
				Subtitle = ("invited by %s  ·  expires in %s"):format(
					tostring(invite.FromName or "?"),
					clock((tonumber(invite.Until) or now) - now)
				),
				Right = "Waiting",
				RightColor = Theme.Color.TextDim,
			})
		end
		return
	end

	-- Not in a guild: received invites.
	self.InviteCaption.Text = "Guild invites you received"
	self.InviteListCaption.Text = ""
	self.InviteList.Position = UDim2.fromOffset(0, 22)
	local invites = (self.Social and self.Social.GuildInvites) or {}
	local selectedLive = false
	for _, invite in invites do
		if invite.GuildId == self.SelectedInvite then
			selectedLive = true
		end
	end
	if not selectedLive then
		self.SelectedInvite = if invites[1] then invites[1].GuildId else nil
	end
	local now = os.clock()
	for order, invite in invites do
		local colors = invite.Colors or { 1, 2 }
		local _, setSelected = Widgets.row({
			Parent = self.InviteList,
			LayoutOrder = order,
			Title = ("%s [%s]"):format(invite.Name, invite.Tag),
			TitleColor = guildColor(colors[1]),
			Subtitle = ("from %s  ·  %s"):format(invite.FromName, clock(invite.ExpiresAt - now)),
			OnSelect = function()
				self.SelectedInvite = invite.GuildId
				self:_refreshInvites()
			end,
		})
		setSelected(invite.GuildId == self.SelectedInvite)
	end
	local has = self.SelectedInvite ~= nil
	self.AcceptButton:Set(has, "Accept")
	self.DeclineButton:Set(has, "Decline")
	if #invites == 0 then
		label(self.InviteList, {
			Size = UDim2.new(1, 0, 0, 40),
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Color.TextDim,
			TextWrapped = true,
			Text = "No invites right now. A guild's Leader or Officers can invite you.",
		})
	end
end

function GuildPanel:_refreshSettings()
	if not self.Social then
		return
	end
	for settingKey, toggle in self.Toggles do
		toggle:Set(self.Social:SocialSetting(settingKey))
	end
end

-- Menu API ----------------------------------------------------------------------------------------------------------

function GuildPanel:Open(_info: any)
	self.IsOpen = true
	local guild = self.Social and self.Social.Guild
	if not guild then
		self.Tab = if self.Social and #self.Social.GuildInvites > 0 then "Invites" else self.Tab
	end
	self.Tabs:Select(self.Tab, true)
	self:_askRoster(true)
	self:Refresh()
	self.Window:Open()
end

function GuildPanel:Close()
	self.IsOpen = false
	self.Window:Close()
end

return GuildPanel
