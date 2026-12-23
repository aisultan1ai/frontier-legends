-- Party panel (key P, the menu button, or a dungeon gate's "Enter" prompt): CONTRACTS "Slice 6", I-dungeon.md §1, §2.
-- Tabs:
--   Party    the members (leader marked), Promote / Kick for the leader, Leave.
--   Invite   invites you received (Accept / Decline) and the other players on this server (Invite). A selected
--            player also gets J's player-menu actions (Trade, Invite to guild, Add friend, Inspect) when PlayerMenu
--            exists (Slice 8); without it the panel works as before.
--   Dungeon  the entry check per member (level, at the gate), Enter for the leader or a solo player, the countdown
--            with Cancel. In the dungeon Place it shows the run and a Leave dungeon button instead.
-- Everything goes through PartyController; the server checks every rule again.
-- UIController registers it as the "Party" menu; Open(info) takes { DungeonId } from the gate's prompt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Dungeons = require(Data:WaitForChild("Dungeons"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local player = Players.LocalPlayer

local LIST_W = 260
local DETAIL_X = LIST_W + 12
local DETAIL_W = 676 - DETAIL_X
local ACTION_Y = 192
local HALF_W = math.floor((DETAIL_W - 8) / 2)
local TAB_W = 104
local DEFAULT_DUNGEON = "ancient_ruins"
local SOCIAL_SLOTS = 4
local SOCIAL_SKIP = { InviteParty = true, Party = true } -- the panel's own Invite button covers this one

-- J's PlayerMenu (Slice 8), optional. Contract assumed here (told to J):
--   PlayerMenu.actionsFor(userId) -> { { Id: string, Label: string, Enabled: boolean?, Reason: string?, Run: () -> () } }
-- `Text` / `Callback` are accepted as aliases (J uses Text). Confirmed with J: ids Party (skipped), Trade, Guild,
-- Friend, Inspect; it returns {} until UIController has built PlayerMenu, so it is only called on row refresh. Looked up lazily, so a later-added module is picked up.
local playerMenu: any = nil
local playerMenuFailed = false
local function socialActions(userId: number): { { [string]: any } }
	if not playerMenu and not playerMenuFailed then
		local module = script.Parent:FindFirstChild("PlayerMenu")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" and type(result.actionsFor) == "function" then
				playerMenu = result
			else
				playerMenuFailed = true
				warn("[PartyPanel] PlayerMenu has no actionsFor: " .. tostring(result))
			end
		end
	end
	if not playerMenu then
		return {}
	end
	local ok, actions = pcall(playerMenu.actionsFor, userId)
	if not ok or type(actions) ~= "table" then
		return {}
	end
	local list = {}
	for _, item in actions do
		if type(item) == "table" and not SOCIAL_SKIP[item.Id] then
			local run = item.Run or item.Callback
			local label = item.Label or item.Text
			if type(run) == "function" and type(label) == "string" then
				local enabled = item.Enabled ~= false
				-- A disabled action shows its short reason, like the panel's own buttons ("Party full").
				if not enabled and type(item.Reason) == "string" and item.Reason ~= "" then
					label = item.Reason
				end
				table.insert(list, { Label = label, Enabled = enabled, Run = run })
			end
		end
	end
	return list
end

local PartyPanel = {}
PartyPanel.__index = PartyPanel

local function dungeonName(id: string): string
	local def = (Dungeons :: any)[id]
	return if def then def.Name else id
end

local function formatSeconds(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function nearEntrance(userId: number, dungeonId: string): boolean?
	local other = Players:GetPlayerByUserId(userId)
	local character = other and other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil -- not streamed in: unknown
	end
	for _, entrance in CollectionService:GetTagged("DungeonEntrance") do
		if entrance:GetAttribute("DungeonId") == dungeonId then
			local pos = if entrance:IsA("BasePart")
				then entrance.Position
				elseif entrance:IsA("Model") then entrance:GetPivot().Position
				else nil
			if pos and (pos - root.Position).Magnitude <= Balance.Dungeon.GatherRadius then
				return true
			end
		end
	end
	return false
end

function PartyPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, PartyPanel)
	self.State = registry.StateController
	self.Party = registry.PartyController
	self.IsOpen = false
	self.Tab = "Party"
	self.Selected = nil :: number? -- userId in Party / Invite tabs
	self.SelectedInvite = nil :: string? -- party id of an invite in the Invite tab
	self.DungeonId = DEFAULT_DUNGEON

	self.Window = Widgets.window(gui, {
		Name = "Party",
		Title = "Party",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.Tabs = Widgets.tabs({
		Parent = self.Window.Header,
		Position = UDim2.fromOffset(150, 0),
		Names = { "Party", "Invite", "Dungeon" },
		Labels = { Dungeon = "Ruins" },
		Width = TAB_W,
		OnSelect = function(name)
			self.Tab = name
			self.Selected = nil
			self.SelectedInvite = nil
			self:Refresh()
		end,
	})
	self:_buildBody()

	local function refresh()
		if self.IsOpen then
			self:Refresh()
		end
	end
	if self.Party then
		self.Party.PartyChanged:Connect(refresh)
		self.Party.InvitesChanged:Connect(refresh)
		self.Party.DungeonChanged:Connect(refresh)
	end
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Level" then
			refresh()
		end
	end)
	-- Countdown text and the gate checks move on their own.
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.25 and self.IsOpen and self.Tab == "Dungeon" then
			acc = 0
			self:_refreshDungeonDetails()
		end
	end)
	return self
end

function PartyPanel:_buildBody()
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
	self.NameLabel = Theme.title({
		Name = "Heading",
		Size = UDim2.new(1, 0, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = details,
	})
	self.InfoLabel = Theme.label({
		Name = "Info",
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 0, ACTION_Y - 46),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		TextColor3 = Theme.Color.TextDim,
		Parent = details,
	})
	self.Primary = Widgets.action({
		Name = "Primary",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = HALF_W,
		Text = "",
		Color = Theme.Color.Emerald,
		OnClick = function()
			self:_onPrimary()
		end,
	})
	self.Secondary = Widgets.action({
		Name = "Secondary",
		Parent = details,
		Position = UDim2.fromOffset(HALF_W + 8, ACTION_Y),
		Width = HALF_W,
		Text = "",
		Color = Theme.Color.Danger,
		OnClick = function()
			self:_onSecondary()
		end,
	})
	-- Player-menu actions (Invite tab, a selected player): one row just above Primary / Secondary.
	local socialY = ACTION_Y - Widgets.Touch - 8
	local socialW = math.floor((DETAIL_W - 8 * (SOCIAL_SLOTS - 1)) / SOCIAL_SLOTS)
	self.SocialY = socialY
	self.Social = {}
	self.SocialRun = {}
	for index = 1, SOCIAL_SLOTS do
		local action = Widgets.action({
			Name = "Social" .. index,
			Parent = details,
			Position = UDim2.fromOffset((index - 1) * (socialW + 8), socialY),
			Width = socialW,
			Text = "",
			OnClick = function()
				local run = self.SocialRun[index]
				if run then
					local ok, err = pcall(run)
					if not ok then
						warn("[PartyPanel] player-menu action failed: " .. tostring(err))
					end
					task.defer(function()
						if self.IsOpen then
							self:Refresh()
						end
					end)
				end
			end,
		})
		action:SetVisible(false)
		self.Social[index] = action
	end
end

-- Shows the player-menu actions for `userId`, or hides the row (nil, or no PlayerMenu yet).
function PartyPanel:_setSocial(userId: number?)
	local actions = if userId then socialActions(userId) else {}
	table.clear(self.SocialRun)
	for index, action in self.Social do
		local item = actions[index]
		if item then
			action:SetVisible(true)
			action:Set(item.Enabled, item.Label)
			self.SocialRun[index] = if item.Enabled then item.Run else nil
		else
			action:SetVisible(false)
		end
	end
	local bottom = if #actions > 0 then self.SocialY - 6 else ACTION_Y - 6
	self.InfoLabel.Size = UDim2.new(1, 0, 0, bottom - 40)
end

-- Rows ----------------------------------------------------------------------------------------------------------------

local function schoolText(member): string
	local parts = { "Level " .. tostring(member.Level or "?") }
	if typeof(member.School) == "string" then
		table.insert(parts, member.School)
	end
	return table.concat(parts, "  -  ")
end

function PartyPanel:_runMembers(): { { [string]: any } }
	-- The dungeon Place has no PartyService: the run is everyone on this server.
	local list = {}
	for _, other in Players:GetPlayers() do
		table.insert(list, { UserId = other.UserId, Name = other.DisplayName })
	end
	return list
end

function PartyPanel:_members(): { { [string]: any } }
	if self.Party.Mode == "Dungeon" then
		return self:_runMembers()
	end
	return self.Party:Members(self.State)
end

function PartyPanel:_addRow(order: number, title: string, subtitle: string, right: string?, selected: boolean, onSelect: () -> ())
	local button, setSelected = Widgets.row({
		Parent = self.List,
		LayoutOrder = order,
		Title = title,
		Subtitle = subtitle,
		Right = right,
		OnSelect = onSelect,
	})
	setSelected(selected)
	return button
end

function PartyPanel:Refresh(): GuiObject?
	Widgets.clear(self.List)
	self:_setSocial(nil)
	self.Tabs:Select(self.Tab, true)
	if self.Tab == "Invite" then
		return self:_refreshInvite()
	elseif self.Tab == "Dungeon" then
		return self:_refreshDungeon()
	end
	return self:_refreshParty()
end

-- Party tab ------------------------------------------------------------------------------------------------------------

function PartyPanel:_refreshParty(): GuiObject?
	local party = self.Party.Party
	local members = self:_members()
	local leader = if party then party.Leader else nil
	if not self.Selected then
		self.Selected = player.UserId
	end
	local first = nil
	local found = false
	for order, member in members do
		found = found or member.UserId == self.Selected
		local row = self:_addRow(
			order,
			member.Name or "?",
			if member.Level then schoolText(member) else "",
			if member.UserId == leader then "Leader" else nil,
			member.UserId == self.Selected,
			function()
				self.Selected = member.UserId
				self:Refresh()
			end
		)
		first = first or row
	end
	if not found then
		self.Selected = player.UserId
	end

	if self.Party.Mode == "Dungeon" then
		self.NameLabel.Text = "Run members"
		self.InfoLabel.Text = "Everyone here is in this run. Parties re-form when you return to Greenhaven together."
		self.Primary:SetVisible(false)
		self.Secondary:SetVisible(false)
		return first
	end

	self.Primary:SetVisible(true)
	self.Secondary:SetVisible(true)
	if not party then
		self.NameLabel.Text = "No party"
		self.InfoLabel.Text = ("You are on your own. Invite up to %d players on this server from the <b>Invite</b> tab. "
			.. "Parties enter the Ancient Ruins together."):format(Balance.Party.MaxSize - 1)
		self.Primary:Set(false, "Promote")
		self.Secondary:Set(false, "Leave")
		return first
	end

	local selected = nil
	for _, member in members do
		if member.UserId == self.Selected then
			selected = member
		end
	end
	local isLeader = self.Party:IsLeader()
	local busy = party.State ~= "Idle"
	if selected and selected.UserId ~= player.UserId then
		self.NameLabel.Text = selected.Name or "?"
		self.InfoLabel.Text = schoolText(selected)
			.. (if selected.UserId == leader then "\nParty leader." else "")
		self.Primary:Set(isLeader and not busy, "Make leader")
		self.Secondary:Set(isLeader and not busy, "Remove")
	else
		self.NameLabel.Text = ("Party  %d/%d"):format(#members, Balance.Party.MaxSize)
		self.InfoLabel.Text = if isLeader
			then "You lead this party. Pick a member to make them leader or remove them."
			else "The leader invites players and starts dungeons."
		self.Primary:Set(false, if isLeader then "You lead" else "Member")
		self.Secondary:Set(party.State ~= "Teleporting", "Leave party")
	end
	return first
end

-- Invite tab -----------------------------------------------------------------------------------------------------------

function PartyPanel:_refreshInvite(): GuiObject?
	if self.Party.Mode == "Dungeon" then
		self.NameLabel.Text = "Invites"
		self.InfoLabel.Text = "Invites work in Greenhaven."
		self.Primary:SetVisible(false)
		self.Secondary:SetVisible(false)
		return nil
	end
	self.Primary:SetVisible(true)
	self.Secondary:SetVisible(true)
	local order = 0
	local first = nil
	for _, invite in self.Party.Invites do
		order += 1
		local left = math.max(0, math.ceil(invite.ExpiresAt - os.clock()))
		local row = self:_addRow(order, "Invite from " .. invite.FromName, ("Expires in %d s"):format(left), nil,
			invite.PartyId == self.SelectedInvite, function()
				self.SelectedInvite = invite.PartyId
				self.Selected = nil
				self:Refresh()
			end)
		first = first or row
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			order += 1
			local inParty = self.Party:HasMember(other.UserId)
			local row = self:_addRow(order, other.DisplayName, if inParty then "In your party" else "On this server", nil,
				other.UserId == self.Selected, function()
					self.Selected = other.UserId
					self.SelectedInvite = nil
					self:Refresh()
				end)
			first = first or row
		end
	end

	if self.SelectedInvite then
		local invite = nil
		for _, item in self.Party.Invites do
			if item.PartyId == self.SelectedInvite then
				invite = item
			end
		end
		if invite then
			self.NameLabel.Text = "Invite from " .. invite.FromName
			self.InfoLabel.Text = if self.Party:InParty()
				then "Leave your party first to accept."
				else "Join " .. invite.FromName .. "'s party?"
			self.Primary:Set(not self.Party:InParty(), "Accept")
			self.Secondary:Set(true, "Decline")
			return first
		end
		self.SelectedInvite = nil
	end

	local target = if self.Selected then Players:GetPlayerByUserId(self.Selected) else nil
	local party = self.Party.Party
	local size = if party then #party.Members else 1
	if target then
		self.NameLabel.Text = target.DisplayName
		local busy = (party ~= nil and party.State ~= "Idle") or self.Party.StartsAt ~= nil
		local canInvite = (not party or self.Party:IsLeader())
			and size < Balance.Party.MaxSize
			and not self.Party:HasMember(target.UserId)
			and not busy
		local why = if self.Party:HasMember(target.UserId)
			then "In your party"
			elseif party and not self.Party:IsLeader() then "Leader invites"
			elseif busy then "Party busy"
			elseif size >= Balance.Party.MaxSize then "Party full"
			else "Invite"
		self.InfoLabel.Text = ("Invite %s to your party. Invites expire after %d s."):format(target.DisplayName, Balance.Party.InviteTimeout)
		self.Primary:Set(canInvite, if canInvite then "Invite" else why)
		self:_setSocial(target.UserId)
	else
		self.NameLabel.Text = "Invite players"
		self.InfoLabel.Text = if #Players:GetPlayers() <= 1
			then "Nobody else is on this server yet."
			else "Pick a player on this server to invite them."
		self.Primary:Set(false, "Invite")
	end
	self.Secondary:SetVisible(false)
	return first
end

-- Dungeon tab ------------------------------------------------------------------------------------------------------------

function PartyPanel:_memberBlock(member): string?
	local level = tonumber(member.Level) or 0
	if level < Balance.Dungeon.MinLevel then
		return ("needs level %d"):format(Balance.Dungeon.MinLevel)
	end
	local near = nearEntrance(member.UserId, self.DungeonId)
	if near == false then
		return "not at the gate"
	end
	return nil
end

function PartyPanel:_refreshDungeon(): GuiObject?
	if self.Party.Mode == "Dungeon" then
		local first = nil
		for order, member in self:_runMembers() do
			local row = self:_addRow(order, member.Name, "In the run", nil, false, function() end)
			first = first or row
		end
		self:_refreshDungeonDetails()
		return first
	end
	local first = nil
	for order, member in self.Party:Members(self.State) do
		local block = self:_memberBlock(member)
		local row = self:_addRow(order, member.Name or "?", block or "Ready", nil, false, function() end)
		local subtitle = row:FindFirstChild("Subtitle")
		if subtitle and subtitle:IsA("TextLabel") then
			subtitle.TextColor3 = if block then Theme.Color.Danger else Theme.Color.Emerald
		end
		first = first or row
	end
	self:_refreshDungeonDetails()
	return first
end

function PartyPanel:_refreshDungeonDetails()
	if self.Tab ~= "Dungeon" then
		return
	end
	local name = dungeonName(self.DungeonId)
	self.NameLabel.Text = name
	if self.Party.Mode == "Dungeon" then
		local run = self.Party.Dungeon
		local lines = {}
		if run then
			if run.Phase == "Hall" then
				table.insert(lines, ("Hall %d of %d."):format(run.Hall or 1, run.Halls or 3))
			elseif run.Phase == "Boss" then
				table.insert(lines, "The Ruin Warden's chamber.")
			elseif run.Phase == "Cleared" then
				table.insert(lines, "Cleared! Open the Warden's chest.")
			elseif run.Phase == "Failed" then
				table.insert(lines, "The run has ended.")
			else
				table.insert(lines, "Waiting for the party to arrive.")
			end
			if typeof(run.EndsAt) == "number" then
				table.insert(lines, "Time left: " .. formatSeconds(run.EndsAt - workspace:GetServerTimeNow()))
			end
			if typeof(run.ReturnAt) == "number" then
				table.insert(lines, "Returning to Greenhaven in " .. formatSeconds(run.ReturnAt - workspace:GetServerTimeNow()))
			end
		end
		self.InfoLabel.Text = table.concat(lines, "\n")
		self.Primary:SetVisible(true)
		self.Primary:Set(true, "Leave dungeon")
		self.Secondary:SetVisible(false)
		return
	end

	local party = self.Party.Party
	local members = self.Party:Members(self.State)
	local allReady = true
	for _, member in members do
		if self:_memberBlock(member) then
			allReady = false
		end
	end
	local info = ("Levels 12-16, 1 to %d players: three halls and the Ruin Warden. The first clear of the day "
		.. "gives the full chest. Everyone must stand at the gate."):format(Balance.Party.MaxSize)
	self.Primary:SetVisible(true)
	self.Secondary:SetVisible(false)
	-- A party's countdown comes with PartyState; a solo one only through PartyController.StartsAt.
	-- A portal trip (StartKind "Zone") shows in PortalPanel, not here.
	local dungeonStart = party ~= nil and party.State == "Starting" and party.StartKind ~= "Zone"
	local startsAt = if dungeonStart then party.StartsAt else self.Party.StartsAt
	local starting = dungeonStart or (party == nil and startsAt ~= nil)
	if starting then
		local left = if typeof(startsAt) == "number" then startsAt - workspace:GetServerTimeNow() else 0
		self.InfoLabel.Text = ("<b>Entering in %d...</b>\n"):format(math.max(0, math.ceil(left))) .. info
		self.Primary:Set(true, "Cancel")
	elseif party and party.State == "Teleporting" then
		self.InfoLabel.Text = "<b>Teleporting...</b>"
		self.Primary:Set(false, "Teleporting")
	elseif party and not self.Party:IsLeader() then
		self.InfoLabel.Text = info
		self.Primary:Set(false, "Leader starts")
	else
		self.InfoLabel.Text = info
		self.Primary:Set(allReady, if allReady then "Enter" else "Not ready")
	end
end

-- Actions ----------------------------------------------------------------------------------------------------------------

function PartyPanel:_onPrimary()
	local controller = self.Party
	if self.Tab == "Party" then
		if self.Selected and self.Selected ~= player.UserId then
			controller:Promote(self.Selected)
		end
	elseif self.Tab == "Invite" then
		if self.SelectedInvite then
			controller:Respond(self.SelectedInvite, true)
			self.SelectedInvite = nil
			self.Tab = "Party"
			self:Refresh()
		elseif self.Selected then
			controller:Invite(self.Selected)
		end
	elseif self.Tab == "Dungeon" then
		if controller.Mode == "Dungeon" then
			Widgets.confirm(self.Window, "Leave dungeon", "Return to Greenhaven now? You cannot come back to this run.",
				"Leave", function()
					controller:LeaveDungeon()
					self:Close()
				end)
			return
		end
		local party = controller.Party
		if (party and party.State == "Starting" and party.StartKind ~= "Zone") or (not party and controller.StartsAt) then
			controller:CancelDungeon()
		else
			controller:StartDungeon(self.DungeonId)
		end
	end
end

function PartyPanel:_onSecondary()
	local controller = self.Party
	if self.Tab == "Party" then
		if self.Selected and self.Selected ~= player.UserId then
			controller:Kick(self.Selected)
		else
			controller:Leave()
		end
	elseif self.Tab == "Invite" and self.SelectedInvite then
		controller:Respond(self.SelectedInvite, false)
		self.SelectedInvite = nil
		self:Refresh()
	end
end

-- Open / close -----------------------------------------------------------------------------------------------------------

-- info: { DungeonId } when opened from a dungeon gate.
function PartyPanel:Open(info: { [string]: any }?)
	local dungeonId = info and info.DungeonId
	if typeof(dungeonId) == "string" and (Dungeons :: any)[dungeonId] then
		self.DungeonId = dungeonId
		self.Tab = "Dungeon"
	elseif self.Party.Mode == "Dungeon" then
		local run = self.Party.Dungeon
		self.DungeonId = if run and typeof(run.DungeonId) == "string" then run.DungeonId else DEFAULT_DUNGEON
	end
	if self.Party.Invites[1] and not (typeof(dungeonId) == "string") then
		self.Tab = "Invite"
		self.SelectedInvite = self.Party.Invites[1].PartyId
	end
	self.IsOpen = true
	local first = self:Refresh()
	self.Window:Open(first)
end

function PartyPanel:Close()
	self.IsOpen = false
	self.Window:Close()
end

return PartyPanel
