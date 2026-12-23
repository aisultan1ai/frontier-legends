-- Client state for the social features (CONTRACTS "Slice 8"; design: J-social.md §1, §2, §3).
-- Holds the live trade view, incoming trade requests, Inspect results and the social settings, and turns a click or
-- tap on another player's character into a player-menu request. The UI (TradePanel, PlayerMenu, GuildPanel...) reads
-- from here and calls the intent methods; nothing in the UI talks to Net directly. The server checks every rule again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Places = require(Data:WaitForChild("Places"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local player = Players.LocalPlayer
local PRUNE_INTERVAL = 1
local CLICK_TIME = 0.35 -- a press longer than this is a camera drag, not a click
local CLICK_MOVE = 12 -- pixels of movement allowed during a click or tap
local PICK_DISTANCE = 300

local SocialController = {
	Mode = Places.Current(),

	-- Trade
	Trade = nil :: { [string]: any }?, -- TradeView (J-social.md §4.1) or nil
	TradeRequests = {} :: { { [string]: any } }, -- { TradeId, FromUserId, FromName, ExpiresAt (os.clock) }
	TradeChanged = Signal.new(), -- (view?)
	RequestsChanged = Signal.new(),

	-- Player menu and Inspect
	Inspects = {} :: { [number]: { [string]: any } }, -- userId -> InspectResult
	InspectChanged = Signal.new(), -- (userId)
	MenuRequested = Signal.new(), -- (userId, designPosition: Vector2?) -- PlayerMenu shows itself

	-- Guild
	Guild = nil :: { [string]: any }?, -- GuildView (J-social.md §4.1) or nil
	GuildInvites = {} :: { { [string]: any } }, -- { GuildId, Name, Tag, Colors, FromName, ExpiresAt, Duration }
	Roster = {} :: { { [string]: any } }, -- RosterRow list from the last GuildRosterList
	RosterAt = 0, -- os.clock() of the last roster
	Feed = {} :: { { [string]: any } }, -- newest last: { Text, At }
	GuildChanged = Signal.new(),
	GuildInvitesChanged = Signal.new(),
	RosterChanged = Signal.new(),
	FeedLine = Signal.new(), -- ({ Text, At })
}

local FEED_KEEP = 50

local registry: { [string]: any } = {}

-- Trade ------------------------------------------------------------------------------------------------------------

local function validTradeView(view: any): boolean
	return typeof(view) == "table"
		and typeof(view.Id) == "string"
		and typeof(view.Me) == "table"
		and typeof(view.Them) == "table"
end

function SocialController:Init(reg)
	registry = reg
	Net.listen("TradeState", function(view)
		self.Trade = if validTradeView(view) then view else nil
		self.TradeChanged:Fire(self.Trade)
	end)
	Net.listen("TradeRequested", function(request)
		if typeof(request) ~= "table" or typeof(request.TradeId) ~= "string" then
			return
		end
		-- One request per player: a new one replaces the old.
		for index = #self.TradeRequests, 1, -1 do
			if self.TradeRequests[index].FromUserId == request.FromUserId then
				table.remove(self.TradeRequests, index)
			end
		end
		table.insert(self.TradeRequests, {
			TradeId = request.TradeId,
			FromUserId = request.FromUserId,
			FromName = tostring(request.FromName or "Someone"),
			ExpiresAt = os.clock() + (tonumber(request.ExpiresIn) or Balance.Trade.RequestTimeout),
			Duration = tonumber(request.ExpiresIn) or Balance.Trade.RequestTimeout,
		})
		self.RequestsChanged:Fire()
	end)
	Net.listen("GuildState", function(view)
		self.Guild = if typeof(view) == "table" and typeof(view.Id) == "string" then view else nil
		if not self.Guild then
			self.Roster = {}
			self.RosterChanged:Fire()
		end
		self.GuildChanged:Fire(self.Guild)
	end)
	Net.listen("GuildInvited", function(invite)
		if typeof(invite) ~= "table" or typeof(invite.GuildId) ~= "string" then
			return
		end
		for index = #self.GuildInvites, 1, -1 do
			if self.GuildInvites[index].GuildId == invite.GuildId then
				table.remove(self.GuildInvites, index)
			end
		end
		local duration = tonumber(invite.ExpiresIn) or Balance.Guild.InviteTTL
		table.insert(self.GuildInvites, {
			GuildId = invite.GuildId,
			Name = tostring(invite.Name or "A guild"),
			Tag = tostring(invite.Tag or ""),
			Colors = if typeof(invite.Colors) == "table" then invite.Colors else { 1, 2 },
			FromName = tostring(invite.FromName or "Someone"),
			ExpiresAt = os.clock() + duration,
			Duration = duration,
		})
		self.GuildInvitesChanged:Fire()
	end)
	Net.listen("GuildRosterList", function(rows)
		self.Roster = if typeof(rows) == "table" then rows else {}
		self.RosterAt = os.clock()
		self.RosterChanged:Fire()
	end)
	Net.listen("GuildFeed", function(line)
		if typeof(line) ~= "table" or typeof(line.Text) ~= "string" then
			return
		end
		table.insert(self.Feed, line)
		while #self.Feed > FEED_KEEP do
			table.remove(self.Feed, 1)
		end
		self.FeedLine:Fire(line)
	end)
	Net.listen("InspectResult", function(result)
		if typeof(result) ~= "table" or typeof(result.UserId) ~= "number" then
			return
		end
		self.Inspects[result.UserId] = result
		self.InspectChanged:Fire(result.UserId)
	end)
end

-- Player menu targeting: a click (mouse) or a tap (touch) on another player's character ------------------------------

local function characterPlayerAt(screen: Vector2): Player?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ScreenPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local result = workspace:Raycast(ray.Origin, ray.Direction * PICK_DISTANCE, params)
	if not result then
		return nil
	end
	local node: Instance? = result.Instance
	while node and node ~= workspace do
		if node:IsA("Model") then
			local owner = Players:GetPlayerFromCharacter(node)
			if owner then
				return owner
			end
		end
		node = node.Parent
	end
	return nil
end

local function distanceTo(other: Player): number
	local mine = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
	if not mine or not theirs then
		return math.huge
	end
	return ((mine :: BasePart).Position - (theirs :: BasePart).Position).Magnitude
end

-- Screen pixels (InputObject.Position) to the UI's design units, for placing the menu card next to the click.
local function toDesign(screen: Vector2): Vector2?
	local ui = registry.UIController
	local gui = ui and ui.Gui
	if not gui then
		return nil
	end
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	local scale = if uiScale then math.max(uiScale.Scale, 0.01) else 1
	return (screen - gui.AbsolutePosition) / scale
end

function SocialController:_watchClicks()
	local pressedAt: { [InputObject]: { At: number, Position: Vector2 } } = {}
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			pressedAt[input] = { At = os.clock(), Position = Vector2.new(input.Position.X, input.Position.Y) }
		end
	end)
	UserInputService.InputEnded:Connect(function(input, _gameProcessed)
		local press = pressedAt[input]
		if not press then
			return
		end
		pressedAt[input] = nil
		local position = Vector2.new(input.Position.X, input.Position.Y)
		if os.clock() - press.At > CLICK_TIME or (position - press.Position).Magnitude > CLICK_MOVE then
			return
		end
		local ui = registry.UIController
		if ui and typeof(ui.IsAnyMenuOpen) == "function" and ui.Menus and ui:IsAnyMenuOpen() then
			return
		end
		local other = characterPlayerAt(press.Position)
		if not other or other == player or distanceTo(other) > Balance.Social.MenuRange then
			return
		end
		self:OpenPlayerMenu(other.UserId, toDesign(press.Position))
	end)
end

-- Chat (J-social.md §2.7, §3.1) ------------------------------------------------------------------------------------
-- SocialChatService makes the "Guild" and "Party" TextChannels (under TextChatService.SocialChannels) and adds the
-- members; ChannelTabsConfiguration shows them as tabs. Here: /g, /p and /s switch where the chat bar sends, and the
-- guild's cross-server feed lines show in the Guild tab as system messages in the guild colour.

-- The channel of `kind` ("Guild" | "Party") the local player belongs to, if any.
function SocialController:ChatChannel(kind: string): TextChannel?
	local folder = TextChatService:FindFirstChild("SocialChannels")
	if not folder then
		return nil
	end
	for _, channel in folder:GetChildren() do
		if channel:IsA("TextChannel") and channel.Name == kind then
			for _, source in channel:GetChildren() do
				if source:IsA("TextSource") and source.UserId == player.UserId then
					return channel
				end
			end
		end
	end
	return nil
end

local function generalChannel(): TextChannel?
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	return if general and general:IsA("TextChannel") then general else nil
end

local function systemLine(channel: TextChannel?, text: string)
	if channel then
		pcall(function()
			channel:DisplaySystemMessage(text)
		end)
	end
end

local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

function SocialController:_setupChat()
	if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then
		return
	end
	local function target(channel: TextChannel?)
		local config = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if config and channel then
			config.TargetTextChannel = channel
		end
	end
	local commands = {
		{ Name = "SocialGuildChat", Alias = "/g", Pick = function()
			local channel = self:ChatChannel("Guild")
			if not channel then
				systemLine(generalChannel(), "You are not in a guild.")
			end
			return channel
		end },
		{ Name = "SocialPartyChat", Alias = "/p", Pick = function()
			local channel = self:ChatChannel("Party")
			if not channel then
				systemLine(generalChannel(), "You are not in a party.")
			end
			return channel
		end },
		{ Name = "SocialGeneralChat", Alias = "/s", Pick = generalChannel },
	}
	for _, entry in commands do
		if not TextChatService:FindFirstChild(entry.Name) then
			local command = Instance.new("TextChatCommand")
			command.Name = entry.Name
			command.PrimaryAlias = entry.Alias
			command.Triggered:Connect(function()
				target(entry.Pick())
			end)
			command.Parent = TextChatService
		end
	end
	self.FeedLine:Connect(function(line)
		local guild = self.Guild
		local colors = guild and guild.Colors
		local color = Balance.Guild.Colors[tonumber(colors and colors[1]) or 1] or Color3.fromRGB(201, 168, 92)
		local hex = ("#%02X%02X%02X"):format(
			math.floor(color.R * 255 + 0.5),
			math.floor(color.G * 255 + 0.5),
			math.floor(color.B * 255 + 0.5)
		)
		systemLine(self:ChatChannel("Guild"), ('<font color="%s">%s</font>'):format(hex, escape(line.Text)))
	end)
end

function SocialController:Start()
	self:_watchClicks()
	task.spawn(function()
		local ok, err = pcall(self._setupChat, self)
		if not ok then
			warn("[SocialController] chat setup failed: " .. tostring(err))
		end
	end)
	task.spawn(function()
		while true do
			task.wait(PRUNE_INTERVAL)
			local now = os.clock()
			local changed = false
			for index = #self.TradeRequests, 1, -1 do
				local request = self.TradeRequests[index]
				if request.ExpiresAt <= now or Players:GetPlayerByUserId(request.FromUserId) == nil then
					table.remove(self.TradeRequests, index)
					changed = true
				end
			end
			if changed then
				self.RequestsChanged:Fire()
			end
			local invitesChanged = false
			for index = #self.GuildInvites, 1, -1 do
				if self.GuildInvites[index].ExpiresAt <= now then
					table.remove(self.GuildInvites, index)
					invitesChanged = true
				end
			end
			if invitesChanged then
				self.GuildInvitesChanged:Fire()
			end
		end
	end)
end

-- Queries ------------------------------------------------------------------------------------------------------------

function SocialController:IsTrading(): boolean
	return self.Trade ~= nil
end

-- Profile v5 Settings.Social value (true while the profile hasn't migrated yet).
function SocialController:SocialSetting(key: string): boolean
	local state = registry.StateController
	local data = state and state.Data
	local settings = data and data.Settings
	local social = typeof(settings) == "table" and settings.Social or nil
	if typeof(social) ~= "table" or typeof(social[key]) ~= "boolean" then
		return true
	end
	return social[key]
end

-- Intents: menu, inspect, settings ---------------------------------------------------------------------------------

-- Opens the player menu for `userId`. `designPosition` places the card next to a clicked character (nil = centred
-- or next to the calling row, the menu decides).
function SocialController:OpenPlayerMenu(userId: number, designPosition: Vector2?)
	if userId == player.UserId then
		return
	end
	self.MenuRequested:Fire(userId, designPosition)
end

function SocialController:Inspect(userId: number)
	Net.send("Inspect", userId)
end

function SocialController:SetSocialSetting(key: string, on: boolean)
	Net.send("SetSocialSetting", key, on)
end

-- Intents: trade ---------------------------------------------------------------------------------------------------

function SocialController:RequestTrade(userId: number)
	Net.send("TradeRequest", userId)
end

function SocialController:RespondTrade(tradeId: string, accept: boolean)
	for index, request in self.TradeRequests do
		if request.TradeId == tradeId then
			table.remove(self.TradeRequests, index)
			self.RequestsChanged:Fire()
			break
		end
	end
	Net.send("TradeRespond", tradeId, accept)
end

local function tradeId(): string?
	local view = SocialController.Trade
	return if view then view.Id else nil
end

function SocialController:TradeAddItem(guid: string)
	local id = tradeId()
	if id then
		Net.send("TradeAddItem", id, guid)
	end
end

function SocialController:TradeAddStack(stackId: string, count: number)
	local id = tradeId()
	if id and count >= 1 then
		Net.send("TradeAddStack", id, stackId, math.floor(count))
	end
end

function SocialController:TradeRemove(slot: number)
	local id = tradeId()
	if id then
		Net.send("TradeRemove", id, slot)
	end
end

function SocialController:TradeSetGold(amount: number)
	local id = tradeId()
	if id then
		Net.send("TradeSetGold", id, math.clamp(math.floor(amount), 0, Balance.Trade.MaxGold))
	end
end

function SocialController:TradeReady(ready: boolean)
	local id = tradeId()
	if id then
		Net.send("TradeReady", id, ready)
	end
end

function SocialController:TradeConfirm()
	local view = self.Trade
	if view then
		Net.send("TradeConfirm", view.Id, view.Version)
	end
end

function SocialController:TradeCancel()
	local id = tradeId()
	if id then
		Net.send("TradeCancel", id)
	end
end

-- Intents: guild ---------------------------------------------------------------------------------------------------

function SocialController:GuildCreate(name: string, tag: string, c1: number, c2: number)
	Net.send("GuildCreate", name, tag, c1, c2)
end

function SocialController:GuildInvite(userId: number)
	Net.send("GuildInvite", userId)
end

function SocialController:GuildInviteName(username: string)
	Net.send("GuildInviteName", username)
end

function SocialController:GuildRespond(guildId: string, accept: boolean)
	for index, invite in self.GuildInvites do
		if invite.GuildId == guildId then
			table.remove(self.GuildInvites, index)
			self.GuildInvitesChanged:Fire()
			break
		end
	end
	Net.send("GuildRespond", guildId, accept)
end

function SocialController:GuildLeave()
	Net.send("GuildLeave")
end

function SocialController:GuildKick(userId: number)
	Net.send("GuildKick", userId)
end

function SocialController:GuildSetRank(userId: number, rank: string)
	Net.send("GuildSetRank", userId, rank)
end

function SocialController:GuildTransfer(userId: number)
	Net.send("GuildTransfer", userId)
end

function SocialController:GuildDisband()
	Net.send("GuildDisband")
end

function SocialController:GuildSetMotd(text: string)
	Net.send("GuildSetMotd", string.sub(text, 1, Balance.Guild.MotdMax))
end

-- Asks for the roster (the server caches it for RosterCache seconds, so asking often is cheap).
function SocialController:GuildRoster()
	if self.Guild then
		Net.send("GuildRoster")
	end
end

function SocialController:GuildJoinServer(userId: number)
	Net.send("GuildJoinServer", userId)
end

-- The guild rank of the local player ("Leader" | "Officer" | "Member"), or nil.
function SocialController:GuildRank(): string?
	return if self.Guild then self.Guild.Rank else nil
end

return SocialController
