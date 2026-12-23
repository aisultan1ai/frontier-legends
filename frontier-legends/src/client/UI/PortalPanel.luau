-- Portal travel on the client (Slice 9; design: docs/dev-notes/sessions/I-zones-spec.md §2). Session I.
-- UIController mounts it as Menus.Portal = PortalPanel.new(gui, registry) (optional, like PartyPanel).
--
-- The menu: the Confirm window TravelService asks for (Notify "Zone" Confirm) when a party leader, a low level, the
-- first use of a portal or a party member travelling alone makes it worth one: zone, coloured levels, who comes
-- along, notes, Travel / Cancel.
-- Overlays on the same gui, which show and hide themselves (never closed by OpenMenu):
--   * the travel bar: the solo charge or the party countdown, with Cancel;
--   * a card for PartyLeft (Follow) and Continue ("Continue in <zone>?" after a join);
--   * the teleport screen: C's ReplicatedFirst.ZoneArt.build(parent, placeKey) when it exists (a plain card in the
--     zone's colour otherwise), also handed to TeleportService:SetTeleportGui so C's arrival loading screen picks it
--     up with no flash. The arrival title is C's (HUD).
-- World: gate signs (a TextLabel named PortalLevels under a ZonePortal) get "Lv a-b" coloured for this player, and a
-- gate whose Place has RequiresQuest is sealed locally until that quest is done (prompt hidden, attribute Sealed for
-- the VFX). The server refuses a sealed gate too.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Places = require(Data:WaitForChild("Places"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local player = Players.LocalPlayer

local PORTAL_TAG = "ZonePortal"
local PORTAL_PROMPT = "ZonePortalPrompt"
local SIGN_LABEL = "PortalLevels"
local DEFAULT_COLOR = Color3.fromRGB(201, 168, 92)
local SCREEN_TIMEOUT = 40 -- a bit past TravelService's 30 s teleport watchdog
local BAR_W = 340
local CARD_W = 360
local ACTION_Y = 192
local HALF_W = math.floor((676 - 8) / 2)

local PlacesAny = Places :: any

-- C's shared zone art (ReplicatedFirst/ZoneArt), optional.
local zoneArt: any = nil
do
	local module = game:GetService("ReplicatedFirst"):FindFirstChild("ZoneArt")
	if module and module:IsA("ModuleScript") then
		local ok, value = pcall(require, module)
		if ok and type(value) == "table" and type(value.build) == "function" then
			zoneArt = value
		end
	end
end

local PortalPanel = {}
PortalPanel.__index = PortalPanel

local function entryOf(key: any): { [string]: any }?
	if type(key) ~= "string" then
		return nil
	end
	local entry = PlacesAny[key]
	return if type(entry) == "table" and type(entry.PlaceId) == "number" then entry else nil
end

local function warnBelow(): number
	local zone = (Balance :: any).Zone
	return if type(zone) == "table" and type(zone.LevelWarnBelow) == "number" then zone.LevelWarnBelow else 2
end

local function rangeText(levels: any): string?
	if type(levels) ~= "table" or type(levels[1]) ~= "number" then
		return nil
	end
	if type(levels[2]) == "number" then
		return ("%d-%d"):format(levels[1], levels[2])
	end
	return ("%d+"):format(levels[1])
end

-- "Lv 4-10 · deep 16-20" when the zone has a deeper area (Places DeepLevels).
local function zoneLevelsText(levels: any, deep: any): string?
	local main = rangeText(levels)
	if not main then
		return nil
	end
	local extra = rangeText(deep)
	return if extra then ("Lv %s \u{B7} deep %s"):format(main, extra) else "Lv " .. main
end

-- Green: in range or above; amber: up to LevelWarnBelow levels under; red: further under.
local function levelColor(levels: any, level: number): Color3
	if type(levels) ~= "table" or type(levels[1]) ~= "number" or level >= levels[1] then
		return Theme.Color.Emerald
	end
	if levels[1] - level <= warnBelow() then
		return Theme.Color.Stamina
	end
	return Theme.Color.Danger
end

local function hex(color: Color3): string
	return ("#%02X%02X%02X"):format(
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

function PortalPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, PortalPanel)
	self.Gui = gui
	self.Registry = registry
	self.Party = registry.PartyController
	self.State = registry.StateController
	self.IsOpen = false
	self.Confirm = nil :: { [string]: any }?
	self.TravelEndsAt = nil :: number?
	self.TravelDuration = 1
	self.CardExpires = nil :: number?
	self.CardKind = nil :: string?

	self.Window = Widgets.window(gui, {
		Name = "PortalPanel",
		Title = "Travel",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self:_buildWindow()
	self:_buildOverlays()

	if self.Party and self.Party.ZoneEvent then
		self.Party.ZoneEvent:Connect(function(event, payload)
			self:_onZoneEvent(event, payload)
		end)
	end

	-- Signs and seals follow the local profile.
	local function refreshWorld()
		self:_refreshPortals()
	end
	if self.State then
		self.State.Changed:Connect(function(key)
			if key == "*" or key == "Level" or key == "Quests" then
				refreshWorld()
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(PORTAL_TAG):Connect(function(portal)
		self:_refreshPortal(portal)
		portal.DescendantAdded:Connect(function(child)
			if child.Name == PORTAL_PROMPT or child.Name == SIGN_LABEL then
				self:_refreshPortal(portal)
			end
		end)
	end)
	for _, portal in CollectionService:GetTagged(PORTAL_TAG) do
		portal.DescendantAdded:Connect(function(child)
			if child.Name == PORTAL_PROMPT or child.Name == SIGN_LABEL then
				self:_refreshPortal(portal)
			end
		end)
	end
	refreshWorld()

	RunService.Heartbeat:Connect(function()
		self:_tick()
	end)
	return self
end

-- Confirm window ---------------------------------------------------------------------------------------------------

function PortalPanel:_buildWindow()
	local body = self.Window.Body
	self.InfoLabel = Theme.label({
		Name = "Info",
		Size = UDim2.new(1, 0, 0, ACTION_Y - 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		TextSize = Theme.TextSize.Body,
		Parent = body,
	})
	self.Primary = Widgets.action({
		Name = "Travel",
		Parent = body,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = HALF_W,
		Text = "Travel",
		OnClick = function()
			local confirm = self.Confirm
			self:Close()
			if confirm and self.Party then
				self.Party:ZoneTravel(confirm.PlaceKey)
			end
		end,
	})
	self.Secondary = Widgets.action({
		Name = "Cancel",
		Parent = body,
		Position = UDim2.fromOffset(HALF_W + 8, ACTION_Y),
		Width = HALF_W,
		Text = "Cancel",
		Color = Theme.Color.Danger,
		OnClick = function()
			self:Close()
		end,
	})
end

function PortalPanel:_level(): number
	local data = self.State and self.State.Data
	return if typeof(data) == "table" then (tonumber(data.Level) or 1) else 1
end

function PortalPanel:_confirmText(confirm: { [string]: any }): string
	local lines = { ('<font size="%d"><b>%s</b></font>'):format(Theme.TextSize.Large, tostring(confirm.Name or confirm.PlaceKey)) }
	local levels = confirm.Levels
	local text = zoneLevelsText(levels, confirm.DeepLevels)
	if text then
		table.insert(lines, ('<font color="%s"><b>%s</b></font>   (you are level %d)'):format(
			hex(levelColor(levels, self:_level())),
			text,
			self:_level()
		))
	end
	local reasons = {}
	if typeof(confirm.Reasons) == "table" then
		for _, reason in confirm.Reasons do
			reasons[reason] = true
		end
	end
	if reasons.Party then
		local radius = (Balance :: any).Zone and (Balance :: any).Zone.GatherRadius or 30
		table.insert(lines, ("Your party comes along: everyone within %d studs of the gate when the countdown ends. "
			.. "The others can follow."):format(radius))
		if typeof(confirm.Members) == "table" then
			local names = {}
			for _, member in confirm.Members do
				local mark = if member.Near then "" else ' <font color="#A09E96">(far)</font>'
				table.insert(names, tostring(member.Name or "?") .. mark)
			end
			table.insert(lines, table.concat(names, ", "))
		end
	end
	if reasons.LeaveParty then
		table.insert(lines, "You are in a party. Travelling alone takes you out of it.")
	end
	if reasons.LowLevel then
		table.insert(lines, ('<font color="%s">The monsters there are above your level.</font>'):format(hex(Theme.Color.Danger)))
	end
	if reasons.FirstUse then
		table.insert(lines, "Each region is its own world. If you log out there, you start in Greenhaven next time "
			.. "and can continue with one tap.")
	end
	return table.concat(lines, "\n\n")
end

function PortalPanel:Open(info: { [string]: any }?)
	local confirm = info or self.Confirm
	if typeof(confirm) ~= "table" or typeof(confirm.PlaceKey) ~= "string" then
		return -- nothing to confirm (opened by a key or a toggle)
	end
	self.Confirm = confirm
	self.Window:SetTitle("Travel") -- the window title is narrow; the zone name leads the body
	self.InfoLabel.Text = self:_confirmText(confirm)
	self.IsOpen = true
	self.Window:Open(self.Primary.Button)
end

function PortalPanel:Close()
	self.IsOpen = false
	self.Confirm = nil
	self.Window:Close()
end

-- Overlays ---------------------------------------------------------------------------------------------------------

function PortalPanel:_buildOverlays()
	local gui = self.Gui

	-- Travel bar: bottom centre, above the skill bar area.
	local bar = Theme.panel({
		Name = "PortalTravelBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -96),
		Size = UDim2.fromOffset(BAR_W, 64),
		Visible = false,
		ZIndex = 15,
		Parent = gui,
	})
	self.BarFrame = bar
	self.BarLabel = Theme.label({
		Name = "Label",
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -110, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		ZIndex = 16,
		Parent = bar,
	})
	self.Bar = Theme.bar({
		Name = "Progress",
		Parent = bar,
		Position = UDim2.fromOffset(10, 36),
		Size = UDim2.new(1, -110, 0, 16),
		ShowText = false,
	})
	self.BarCancel = Theme.button({
		Name = "Cancel",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(88, 48),
		Text = "Cancel",
		TextColor3 = Theme.Color.Danger,
		ZIndex = 16,
		Parent = bar,
	})
	self.BarCancel.Activated:Connect(function()
		if self.Party then
			self.Party:ZoneCancel()
		end
	end)

	-- Card: the middle band (Follow, Continue); the top centre belongs to the toasts.
	local card = Theme.panel({
		Name = "PortalCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(CARD_W, 112),
		Visible = false,
		ZIndex = 15,
		Parent = gui,
	})
	self.Card = card
	self.CardLabel = Theme.label({
		Name = "Text",
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 44),
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = Theme.TextSize.Body,
		ZIndex = 16,
		Parent = card,
	})
	local half = math.floor((CARD_W - 32) / 2)
	self.CardPrimary = Theme.button({
		Name = "Primary",
		Position = UDim2.fromOffset(12, 54),
		Size = UDim2.fromOffset(half, 48),
		TextColor3 = Theme.Color.Emerald,
		ZIndex = 16,
		Parent = card,
	})
	self.CardSecondary = Theme.button({
		Name = "Secondary",
		Position = UDim2.fromOffset(20 + half, 54),
		Size = UDim2.fromOffset(half, 48),
		TextColor3 = Theme.Color.TextDim,
		ZIndex = 16,
		Parent = card,
	})
	self.CardPrimary.Activated:Connect(function()
		local run = self.CardOnPrimary
		self:_hideCard()
		if run then
			run()
		end
	end)
	self.CardSecondary.Activated:Connect(function()
		local run = self.CardOnSecondary
		self:_hideCard()
		if run then
			run()
		end
	end)
end

function PortalPanel:_showBar(text: string, endsAt: number, canCancel: boolean)
	self.BarLabel.Text = text
	self.TravelEndsAt = endsAt
	self.TravelDuration = math.max(0.1, endsAt - workspace:GetServerTimeNow())
	self.BarCancel.Visible = canCancel
	self.Bar:Set(0, 1, true)
	self.BarFrame.Visible = true
end

function PortalPanel:_hideBar()
	self.TravelEndsAt = nil
	self.BarFrame.Visible = false
end

function PortalPanel:_showCard(kind: string, text: string, primary: string, onPrimary: () -> (), secondary: string,
	onSecondary: (() -> ())?, expiresIn: number?)
	self.CardKind = kind
	self.CardLabel.Text = text
	self.CardPrimary.Text = primary
	self.CardSecondary.Text = secondary
	self.CardOnPrimary = onPrimary
	self.CardOnSecondary = onSecondary
	self.CardExpires = if expiresIn then os.clock() + expiresIn else nil
	self.Card.Visible = true
end

function PortalPanel:_hideCard()
	self.CardKind = nil
	self.CardOnPrimary = nil
	self.CardOnSecondary = nil
	self.CardExpires = nil
	self.Card.Visible = false
end

-- A full-screen card in the zone's colour: shown here while the teleport starts and handed to SetTeleportGui.
function PortalPanel:_teleportScreen(key: string, name: string)
	local entry = entryOf(key)
	local color = if entry and typeof(entry.Color) == "Color3" then entry.Color else DEFAULT_COLOR
	local screen = Instance.new("ScreenGui")
	screen.Name = "PortalTeleportScreen"
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 100
	screen.ResetOnSpawn = false
	if zoneArt and pcall(zoneArt.build, screen, key) and #screen:GetChildren() > 0 then
		return self:_showScreen(screen)
	end
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Theme.Color.PanelDeep
	back.BorderSizePixel = 0
	back.Parent = screen
	local glow = Instance.new("UIGradient")
	glow.Rotation = 90
	glow.Color = ColorSequence.new(Theme.Color.PanelDeep, color:Lerp(Theme.Color.PanelDeep, 0.55))
	glow.Parent = back
	local title = Instance.new("TextLabel")
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.45)
	title.Size = UDim2.fromScale(0.8, 0.12)
	title.BackgroundTransparency = 1
	title.Font = Theme.Font.Title
	title.TextScaled = true
	title.TextColor3 = color
	title.Text = name
	title.Parent = back
	local levels = zoneLevelsText(entry and entry.Levels, entry and entry.DeepLevels)
	local sub = Instance.new("TextLabel")
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.Position = UDim2.fromScale(0.5, 0.56)
	sub.Size = UDim2.fromScale(0.6, 0.05)
	sub.BackgroundTransparency = 1
	sub.Font = Theme.Font.Bold
	sub.TextScaled = true
	sub.TextColor3 = Theme.Color.TextDim
	sub.Text = if levels then levels .. "  -  Travelling..." else "Travelling..."
	sub.Parent = back
	self:_showScreen(screen)
end

function PortalPanel:_showScreen(screen: ScreenGui)
	pcall(function()
		TeleportService:SetTeleportGui(screen:Clone())
	end)
	if self.Screen then
		self.Screen:Destroy()
	end
	self.Screen = screen
	screen.Parent = player:WaitForChild("PlayerGui")
	-- Still here long after the teleport started: it never went through (the server says so with a message).
	task.delay(SCREEN_TIMEOUT, function()
		if self.Screen == screen then
			self:_clearScreen()
		end
	end)
end

function PortalPanel:_clearScreen()
	if self.Screen then
		self.Screen:Destroy()
		self.Screen = nil
	end
end

-- Events -------------------------------------------------------------------------------------------------------------

function PortalPanel:_onZoneEvent(event: string, payload: { [string]: any })
	local name = tostring(payload.Name or payload.PlaceKey or "")
	if event == "Confirm" then
		local ui = self.Registry.UIController
		if ui and ui.Menus and ui.Menus.Portal == self then
			ui:OpenMenu("Portal", payload)
		else
			self:Open(payload)
		end
	elseif event == "Countdown" then
		local startsAt = tonumber(payload.StartsAt)
		if startsAt then
			local text = if payload.Charge then "Travelling to " .. name .. "..." else "Party travels to " .. name
			self:_showBar(text, startsAt, true)
		end
	elseif event == "CountdownEnded" then
		self:_hideBar()
	elseif event == "Teleporting" then
		self:_hideBar()
		self:_teleportScreen(tostring(payload.PlaceKey or ""), name)
	elseif event == "Failed" then
		self:_clearScreen()
	elseif event == "PartyLeft" then
		local travelId = payload.TravelId
		if typeof(travelId) ~= "string" then
			return
		end
		self:_showCard("Follow", ("<b>%s</b> took your party to <b>%s</b>."):format(
			tostring(payload.LeaderName or "Your leader"),
			name
		), "Follow", function()
			if self.Party then
				self.Party:ZoneFollow(travelId)
			end
		end, "Stay", nil, tonumber(payload.ExpiresIn) or 300)
	elseif event == "Continue" then
		self:_showCard("Continue", ("Continue in <b>%s</b>?"):format(name), "Continue", function()
			if self.Party then
				self.Party:ZoneContinue(true)
			end
		end, "Stay here", function()
			if self.Party then
				self.Party:ZoneContinue(false)
			end
		end, tonumber(payload.ExpiresIn) or 120)
	end
end

function PortalPanel:_tick()
	local endsAt = self.TravelEndsAt
	if endsAt then
		local left = endsAt - workspace:GetServerTimeNow()
		self.Bar:Set(math.clamp(1 - left / self.TravelDuration, 0, 1), 1, true)
	end
	if self.CardExpires and os.clock() > self.CardExpires then
		self:_hideCard()
	end
end

-- Gate signs and seals ------------------------------------------------------------------------------------------------

function PortalPanel:_questDone(questId: string): boolean
	local data = self.State and self.State.Data
	local quests = if typeof(data) == "table" then data.Quests else nil
	local completed = if typeof(quests) == "table" then quests.Completed else nil
	return typeof(completed) == "table" and completed[questId] == true
end

function PortalPanel:_refreshPortal(portal: Instance)
	local entry = entryOf(portal:GetAttribute("Place"))
	if not entry then
		return
	end
	local level = self:_level()
	local sign = portal:FindFirstChild(SIGN_LABEL, true)
	if sign and sign:IsA("TextLabel") then
		sign.Text = zoneLevelsText(entry.Levels, entry.DeepLevels) or ""
		sign.TextColor3 = levelColor(entry.Levels, level)
	end
	local needed = entry.RequiresQuest
	local sealed = type(needed) == "string" and self.State ~= nil and self.State.Data ~= nil and not self:_questDone(needed)
	portal:SetAttribute("Sealed", sealed) -- local only: G/H's runes dim on it
	for _, prompt in portal:GetDescendants() do
		if prompt.Name == PORTAL_PROMPT and prompt:IsA("ProximityPrompt") then
			prompt.Enabled = not sealed
		end
	end
end

function PortalPanel:_refreshPortals()
	for _, portal in CollectionService:GetTagged(PORTAL_TAG) do
		self:_refreshPortal(portal)
	end
end

return PortalPanel
