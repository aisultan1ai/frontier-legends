-- Builds the whole UI from src/client/UI/* in one ScreenGui (style C, Elegant Dark Fantasy) and wires it
-- to the other controllers: HUD, menu panels (Character, Specialization, Inventory, Forge, Shop, QuestLog, QuestDialog,
-- DailyBoard, Travel, LoginReward, and Slice 6 Party), the quest tracker, NPC markers, touch controls, monster
-- nameplates and toasts. Only one menu panel is open at a time (GDD 12.3).
-- Slice 6 hook (session I's modules, optional until they land; looked up with FindFirstChild):
--   PartyPanel.new(gui, registry)            -> a menu like the others (IsOpen, Backdrop, Window or Panel, Open(info?),
--                                               Close()); registered as Menus.Party (key P, menu button, D-pad Right
--                                               hold, the DungeonEntrance gate prompt with info.DungeonId).
--   PartyFrames.new(slot, registry, opts)    -> fills HUD.PartySlot (under the card; phones: right of the card).
--   DungeonHud.new(slot, registry, opts)     -> fills a full-canvas slot below the menu panels.
--   opts = { Touch = boolean }. Slots are transparent Frames inside the UIScale (design units).
-- Slice 7: WorldBossHud (C) fills its own full-canvas slot on the hub and gets Notify("WorldBoss") payloads.
-- Slice 8 hook (session J's modules, optional until they land; same pattern):
--   GuildPanel.new(gui, registry)            -> Menus.Guild (key G, the 6th menu button).
--   TradePanel.new(gui, registry)            -> Menus.Trade. No key or button: UIController opens it on TradeState
--                                               (view) and calls panel:SetView(view) when the panel has it; it
--                                               closes on TradeState(nil). Closing it any other way (its close
--                                               button, Esc, another menu) sends TradeCancel(view.Id).
--   GuildCreate.new(gui, registry)           -> Menus.GuildCreate, opened by the GuildRegistrar prompt.
--   PlayerMenu.new(gui, registry)            -> an overlay, not a menu: built after the panels (drawn above them),
--                                               never closed by OpenMenu. It shows and hides itself.
--   SocialMarkers.new(slot, registry, opts)  -> fills a full-canvas slot below the panels (both places).
--   Menus need the usual fields: IsOpen, Backdrop (its Visible drives sync), Window or Panel, Open(info?), Close().
-- Slice 9 (zones behind portals, I-zones-spec section 6):
--   PortalPanel.new(gui, registry)           -> Menus.Portal (session I; optional). It hears Notify("Zone") through
--                                               PartyController.ZoneEvent; Toasts ignore "Zone". The ZonePortal
--                                               prompt is the server's own (no client route).
--   ZoneBanner (C): the zone pill on the HUD and the big arrival title, shown once the profile is in.
--   Player attribute ClientReady (local only) = true once StateController has the profile and the character is in
--   (or 6 s passed): the ReplicatedFirst arrival screen waits for it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local HUD = require(UIFolder:WaitForChild("HUD"))
local CharacterPanel = require(UIFolder:WaitForChild("CharacterPanel"))
local SettingsPanel = require(UIFolder:WaitForChild("SettingsPanel"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local InventoryPanel = require(UIFolder:WaitForChild("InventoryPanel"))
local SpecializationPanel = require(UIFolder:WaitForChild("SpecializationPanel"))
local BossCard = require(UIFolder:WaitForChild("BossCard"))
local StruggleButton = require(UIFolder:WaitForChild("StruggleButton"))
local ForgePanel = require(UIFolder:WaitForChild("ForgePanel"))
local ShopPanel = require(UIFolder:WaitForChild("ShopPanel"))
local MobileControls = require(UIFolder:WaitForChild("MobileControls"))
local Nameplates = require(UIFolder:WaitForChild("Nameplates"))
local Toasts = require(UIFolder:WaitForChild("Toasts"))
local QuestLog = require(UIFolder:WaitForChild("QuestLog"))
local QuestDialog = require(UIFolder:WaitForChild("QuestDialog"))
local DailyBoard = require(UIFolder:WaitForChild("DailyBoard"))
local QuestTracker = require(UIFolder:WaitForChild("QuestTracker"))
local TravelPanel = require(UIFolder:WaitForChild("TravelPanel"))
local LoginRewardPopup = require(UIFolder:WaitForChild("LoginRewardPopup"))
local NpcMarkers = require(UIFolder:WaitForChild("NpcMarkers"))
local ZoneBanner = require(UIFolder:WaitForChild("ZoneBanner"))
local CompassStrip = require(UIFolder:WaitForChild("CompassStrip"))
local AwakeningScreen = require(UIFolder:WaitForChild("AwakeningScreen"))
local LookScreen = require(UIFolder:WaitForChild("LookScreen"))
local WorldLines = require(UIFolder:WaitForChild("WorldLines"))
local OriginInfo = require(UIFolder:WaitForChild("OriginInfo"))
local Places = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Places"))

-- Slice 6 UI modules built by session I: optional, so the game runs before they exist.
local function optionalUI(name: string): any
	local module = UIFolder:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		return require(module) :: any
	end
	return nil
end
local PartyPanel = optionalUI("PartyPanel")
local PartyFrames = optionalUI("PartyFrames")
local DungeonHud = optionalUI("DungeonHud")
local WorldBossHud = optionalUI("WorldBossHud")
local GuildPanel = optionalUI("GuildPanel")
local TradePanel = optionalUI("TradePanel")
local GuildCreate = optionalUI("GuildCreate")
local PlayerMenu = optionalUI("PlayerMenu")
local SocialMarkers = optionalUI("SocialMarkers")
local PortalPanel = optionalUI("PortalPanel") -- Slice 9 (session I)

local player = Players.LocalPlayer

-- Short hints for rejected actions; reasons not listed here stay silent (Busy, Cooldown, Dead...).
local REJECT_HINTS = {
	Stamina = "Not enough stamina",
	Mana = "Not enough mana",
	Locked = "Skill locked: raise your weapon mastery",
	NotImplemented = "Not available yet",
	Stunned = "Stunned",
	NoPotion = "No healing potions",
	PotionCooldown = "Potion not ready",
	FullHealth = "Health is already full",
	NoSecondary = "No secondary weapon equipped",
	Rooted = "You are rooted! Break the roots", -- Slice 7: Dodge refused while RootUntil is ahead (B)
}

-- Menus opened by a ProximityPrompt (InteractionController): they close when the player walks away.
local INTERACTION_MENUS = {
	Forge = "Forge",
	Shop = "Shop",
	Npc = "QuestDialog",
	QuestBoard = "DailyBoard",
	Waystone = "Travel",
	DungeonEntrance = "Party", -- Slice 6: the Ruins gate opens the Party panel (info.DungeonId -> its Enter tab)
	GuildRegistrar = "GuildCreate", -- Slice 8: the Guild Registry desk (no-op until J's GuildCreate exists)
	Awakening = "Awakening", -- Plan 1.0: the obelisk
	Mirror = "Look", -- Plan 1.0: a LookMirror part
	-- Slice 9: ZonePortal is deliberately absent: TravelService handles its prompt on the server and answers with
	-- Notify("Zone") (Confirm, Charge, Countdown...), which PortalPanel shows.
}

local UIController = {}

function UIController:Init(registry)
	self._registry = registry
end

-- Hides Roblox's default health bar and backpack (retries: SetCore may not be ready right away).
local function hideCoreGui()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		if ok then
			return
		end
		task.wait(1)
	end
end

-- Menus ------------------------------------------------------------------------------

-- Opens one menu and closes every other one. `...` is passed to the panel's Open (Shop info).
function UIController:OpenMenu(name: string, ...)
	for menuName, panel in self.Menus do
		if menuName ~= name and panel.IsOpen then
			panel:Close()
		end
	end
	local panel = self.Menus[name]
	if panel then
		if not panel.IsOpen then
			SoundController:Play("PanelOpen")
		end
		panel:Open(...)
	end
end

function UIController:CloseMenu(name: string)
	local panel = self.Menus[name]
	if panel and panel.IsOpen then
		panel:Close()
	end
end

function UIController:ToggleMenu(name: string)
	local panel = self.Menus[name]
	if not panel then
		return
	end
	if panel.IsOpen then
		panel:Close()
	else
		self:OpenMenu(name)
	end
end

function UIController:IsAnyMenuOpen(): boolean
	for _, panel in self.Menus do
		if panel.IsOpen then
			return true
		end
	end
	return false
end

-- Opens the daily login reward popup once nothing else is open.
function UIController:_showPendingPopup()
	if self._loginRewardPending and not self:IsAnyMenuOpen() then
		self._loginRewardPending = false
		self:OpenMenu("LoginReward")
	end
end

-- Trade (Slice 8) -------------------------------------------------------------------------

-- The trade window follows the server: TradeState(view) opens it (or updates it), TradeState(nil) closes it. When
-- the player closes it (its close button, Esc, another menu taking over), the trade is cancelled on the server.
function UIController:_wireTrade()
	local panel = self.Menus.Trade
	if not panel then
		return
	end
	local tradeId: string? = nil -- the live trade shown in the panel
	local cancelled: string? = nil -- a trade we cancelled: ignore its late views until the server's nil arrives
	local function apply(view: any)
		if typeof(view) ~= "table" or typeof(view.Id) ~= "string" then
			tradeId = nil
			cancelled = nil
			self:CloseMenu("Trade") -- tradeId is nil, so this sends nothing
			return
		end
		if view.Id == cancelled then
			return
		end
		tradeId = view.Id
		if typeof(panel.SetView) == "function" then
			panel:SetView(view)
		end
		if not panel.IsOpen then
			self:OpenMenu("Trade", view)
		end
	end
	Net.listen("TradeState", apply)
	panel.Backdrop:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.IsOpen or not tradeId then
			return
		end
		cancelled = tradeId
		tradeId = nil
		Net.send("TradeCancel", cancelled)
	end)
end

-- The Awakening leads into the look screen the first time, and names the new ability on the way out.
function UIController:_wireAwakening(registry)
	self.Menus.Awakening.OnFinished = function(first: boolean)
		local origin = registry.StateController:Get("Origin")
		local ability = if typeof(origin) == "table" then OriginInfo.activeName(origin.Id) else ""
		if ability ~= "" then
			self._abilityToast = "New ability: " .. ability
		end
		local look = registry.StateController:Get("Look")
		if first and typeof(look) == "table" and look.Chosen ~= true then
			self:OpenMenu("Look")
		end
	end
end

-- A server line for an open full-screen page goes on that page: the toasts are behind it.
function UIController:_messagePage(text: any): boolean
	for _, name in { "Awakening", "Look" } do
		local page = self.Menus[name]
		if page.IsOpen and typeof(text) == "string" then
			page:Message(text)
			return true
		end
	end
	return false
end

-- Slice 9: tells the ReplicatedFirst arrival screen the game is ready (profile in, character in or 6 s), then shows
-- the arrival title once that screen has faded.
function UIController:_signalReady(registry)
	task.spawn(function()
		local state = registry.StateController
		if state and typeof(state.WaitForData) == "function" then
			state:WaitForData()
		end
		local deadline = os.clock() + 6
		while not player.Character and os.clock() < deadline do
			task.wait(0.1)
		end
		player:SetAttribute("ClientReady", true)
		task.wait(0.7) -- the arrival screen's fade
		self.ZoneBanner:ShowArrival()
	end)
end

-- Lifecycle ----------------------------------------------------------------------------

function UIController:Start()
	local registry = self._registry
	local playerGui = player:WaitForChild("PlayerGui")
	local touch = UserInputService.TouchEnabled
	local interaction = registry.InteractionController

	task.spawn(hideCoreGui)
	-- Slice 8: chat tabs (General, plus J's Guild and Party channels). The chat window sits bottom-right (set in the
	-- place); with tabs it is a little taller. Nothing of the HUD lives there on PC (skill bar bottom-centre, quest
	-- tracker top-right); on phones the chat opens over the touch cluster only while the player has it open.
	pcall(function()
		local tabs = TextChatService:FindFirstChildOfClass("ChannelTabsConfiguration")
		if tabs then
			tabs.Enabled = true
		end
	end)
	if touch then
		-- Phone card and menu row sizes (Theme.Layout), before any HUD piece reads them.
		Theme.useTouchLayout()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "FrontierUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- stays clear of the top bar and phone notches
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	self.Gui = gui

	-- One UIScale for everything (Theme.computeScale): computed from the camera's real viewport, so a PC window gets
	-- a compact HUD (scale ~0.9 at 950 x 500, 1.4 at 1920 x 1080), while the panels' 720 x 330 canvas always fits
	-- the safe area. Phones use that fit, as before.
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local function updateScale()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.zero
		local area = gui.AbsoluteSize
		if area.X <= 0 or area.Y <= 0 then
			area = viewport
		end
		if viewport.X <= 0 or viewport.Y <= 0 then
			viewport = area
		end
		if area.X <= 0 or area.Y <= 0 then
			return
		end
		local scale = Theme.computeScale(viewport, area, touch)
		if math.abs(uiScale.Scale - scale) > 0.001 then
			uiScale.Scale = scale
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	local cameraConnection: RBXScriptConnection? = nil
	local function bindCamera()
		if cameraConnection then
			cameraConnection:Disconnect()
			cameraConnection = nil
		end
		local camera = workspace.CurrentCamera
		if camera then
			cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
		end
		updateScale()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
	bindCamera()

	local inDungeon = Places.Current() == "Dungeon"
	self.Toasts = Toasts.new(gui, { Touch = touch, Dungeon = inDungeon and DungeonHud ~= nil })
	self.HUD = HUD.new(gui, registry, {
		Touch = touch,
		OnMenu = function()
			self:ToggleMenu("Character")
		end,
		OnInventory = function()
			self:ToggleMenu("Inventory")
		end,
		OnSpecialization = function()
			self:ToggleMenu("Specialization")
		end,
		OnQuests = function()
			self:ToggleMenu("QuestLog")
		end,
		OnParty = if PartyPanel
			then function()
				self:ToggleMenu("Party")
			end
			else nil,
		OnGuild = if GuildPanel
			then function()
				self:ToggleMenu("Guild")
			end
			else nil,
	})
	if touch and self.HUD.ChipsRight then
		self.Toasts:SetMinLeft(self.HUD.ChipsRight + Theme.Layout.Margin)
	end
	self.QuestTracker = QuestTracker.new(gui, registry, { Touch = touch })
	if touch then
		self.MobileControls = MobileControls.new(gui, registry)
	end
	-- Slice 6 HUD add-ons (session I), mounted into slots before the panels so the panels draw above them.
	if PartyFrames then
		self.PartyFrames = PartyFrames.new(self.HUD.PartySlot, registry, { Touch = touch })
	end
	-- Boss feel (Plan 1.0): the intro card (EffectsController fills it) and the Root Prison button.
	self.BossCard = BossCard.new(gui, { Touch = touch })
	self.StruggleButton = StruggleButton.new(gui, { Touch = touch })
	if DungeonHud then
		local dungeonSlot = Theme.create("Frame", {
			Name = "DungeonHudSlot",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = gui,
		})
		self.DungeonHudSlot = dungeonSlot
		self.DungeonHud = DungeonHud.new(dungeonSlot, registry, { Touch = touch, Card = self.BossCard })
	end
	-- Slice 7: the world boss strip, banners and the Rooted line (hub only; the dungeon strip owns that zone there).
	if WorldBossHud and not inDungeon then
		local bossSlot = Theme.create("Frame", {
			Name = "WorldBossHudSlot",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = gui,
		})
		self.WorldBossHud =
			WorldBossHud.new(bossSlot, registry, { Touch = touch, Toasts = self.Toasts, Card = self.BossCard })
	end
	-- Slice 9: the zone pill and the arrival title. The world boss strip shares the top-center with the pill.
	self.ZoneBanner = ZoneBanner.new(gui, { Touch = touch })
	-- The compass strip under the pill: gates in zone colours, party (gold) and nearby players (white).
	local compassOk, compass = pcall(CompassStrip.new, gui, { Touch = touch, Party = registry.PartyController })
	if compassOk then
		self.Compass = compass
	else
		warn("[UIController] compass strip failed: " .. tostring(compass))
	end
	self.Toasts.OnTopReserved = function(reserved: boolean)
		self.ZoneBanner:SetTopReserved(reserved)
		if self.Compass then
			self.Compass:SetTopReserved(reserved)
		end
	end
	-- Slice 8: party diamonds, edge arrows and guild tags (J), below the panels.
	if SocialMarkers then
		local markerSlot = Theme.create("Frame", {
			Name = "SocialMarkersSlot",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = gui,
		})
		self.SocialMarkers = SocialMarkers.new(markerSlot, registry, { Touch = touch })
	end
	-- Panels last, so they draw above the HUD and the touch cluster.
	self.Menus = {
		Character = CharacterPanel.new(gui, registry),
		Specialization = SpecializationPanel.new(gui, registry),
		Inventory = InventoryPanel.new(gui, registry),
		Forge = ForgePanel.new(gui, registry),
		Shop = ShopPanel.new(gui, registry),
		QuestLog = QuestLog.new(gui, registry),
		QuestDialog = QuestDialog.new(gui, registry),
		DailyBoard = DailyBoard.new(gui, registry),
		Travel = TravelPanel.new(gui, registry),
		LoginReward = LoginRewardPopup.new(gui, registry),
		Settings = SettingsPanel.new(gui, registry), -- juice pack: volumes, camera shake, hit-stop
		Awakening = AwakeningScreen.new(gui, registry), -- Plan 1.0: full-screen pages with their own ScreenGui
		Look = LookScreen.new(gui, registry),
	}
	if PartyPanel then
		self.Menus.Party = PartyPanel.new(gui, registry)
	end
	if GuildPanel then
		self.Menus.Guild = GuildPanel.new(gui, registry)
	end
	if TradePanel then
		self.Menus.Trade = TradePanel.new(gui, registry)
	end
	if GuildCreate then
		self.Menus.GuildCreate = GuildCreate.new(gui, registry)
	end
	if PortalPanel then
		self.Menus.Portal = PortalPanel.new(gui, registry)
	end
	-- The player menu is an overlay above the panels; OpenMenu never closes it.
	if PlayerMenu then
		self.PlayerMenu = PlayerMenu.new(gui, registry)
	end
	self.CharacterPanel = self.Menus.Character
	self.CharacterPanel.OnSettings = function()
		self:OpenMenu("Settings")
	end
	self.CharacterPanel.OnArmorSlot = function(slot, key)
		self.Menus.Inventory:ShowArmor(slot, key)
		self:OpenMenu("Inventory")
	end
	self.Nameplates = Nameplates.new()
	self.NpcMarkers = NpcMarkers.new(registry)
	-- Rumour bubbles and caption scenes (Data/Lines).
	self.WorldLines = WorldLines.new(gui, registry, {
		Touch = touch,
		IsBusy = function()
			return self:IsAnyMenuOpen()
		end,
		Toast = function(text)
			self.Toasts:Message(text)
		end,
	})

	gui.Parent = playerGui
	updateScale()

	-- Keys and touch buttons.
	registry.InputController.Action:Connect(function(name)
		if name == "ToggleStats" then
			self:ToggleMenu("Character")
		elseif name == "ToggleInventory" then
			self:ToggleMenu("Inventory")
		elseif name == "ToggleSpecialization" then
			self:ToggleMenu("Specialization")
		elseif name == "ToggleQuestLog" then
			self:ToggleMenu("QuestLog")
		elseif name == "ToggleParty" then
			self:ToggleMenu("Party") -- no-op until PartyPanel exists
		elseif name == "ToggleGuild" then
			self:ToggleMenu("Guild") -- no-op until GuildPanel exists
		end
	end)

	-- Forge, Shop, NPC quest dialog, quest board, Waystone travel and the dungeon gate (Party) open from their
	-- ProximityPrompts and close when the player walks away or dies.
	interaction.Opened:Connect(function(kind, info)
		local menu = INTERACTION_MENUS[kind]
		if menu then
			self:OpenMenu(menu, info)
		end
	end)
	interaction.Closed:Connect(function()
		for _, menu in INTERACTION_MENUS do
			self:CloseMenu(menu)
		end
	end)

	registry.CombatController.Rejected:Connect(function(action, reason)
		-- "Locked" speaks of weapon mastery; for the Origin action it only means there is no bloodline yet.
		local hint = if action == "Origin" and reason == "Locked" then nil else REJECT_HINTS[reason]
		if hint then
			self.Toasts:Hint(hint)
		end
	end)
	Net.listen("Notify", function(kind, payload)
		if typeof(payload) ~= "table" then
			payload = {}
		end
		if kind == "Message" and self:_messagePage(payload.Text) then
			return
		end
		self.Toasts:HandleNotify(kind, payload)
		if kind == "WorldBoss" then
			if self.WorldBossHud then
				self.WorldBossHud:HandleNotify(payload)
			end
		elseif kind == "OriginDrawn" then
			self.Menus.Awakening:HandleDrawn(payload)
		elseif kind == "BossParticipation" then
			if self.WorldBossHud and payload.Qualified == true then
				self.WorldBossHud:SetQualified(true)
			end
		elseif kind == "Synergy" then
			-- The answer to SetSynergy: shown in the open panel, else as a hint.
			local refusal = self.Menus.Specialization:SynergyResult(payload)
			if refusal then
				self.Toasts:Hint(refusal)
			end
		elseif kind == "LoginReward" then
			-- The popup waits until no other menu is open (one menu at a time, never over a shop or a dialog).
			self.Menus.LoginReward:Show(payload)
			self._loginRewardPending = true
			self:_showPendingPopup()
		end
	end)

	-- Menus are modal: hide the touch cluster and the quest tracker while one is open. Panels are placed clear of
	-- the player card (Theme.placeWindow); where the canvas is too small for that (phones), the card, the menu
	-- buttons and the chips hide while the panel is open instead of peeking out from behind it.
	local function sync()
		local anyOpen = self:IsAnyMenuOpen()
		if self.MobileControls then
			self.MobileControls:SetVisible(not anyOpen)
		end
		self.QuestTracker:SetHidden(anyOpen)
		local covered = false
		for _, panel in self.Menus do
			if panel.IsOpen then
				local frame = if panel.Window then panel.Window.Frame else panel.Panel
				if frame then
					local _, overlaps = Theme.placeWindow(gui, Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset))
					covered = covered or overlaps
				end
			end
		end
		self.HUD:SetCovered(covered)
		if not anyOpen then
			if self._abilityToast then
				self.Toasts:Push(self._abilityToast, Theme.Color.Gold, Theme.Color.Gold)
				self._abilityToast = nil
			end
			task.defer(function()
				self:_showPendingPopup()
			end)
		end
	end
	for _, panel in self.Menus do
		panel.Backdrop:GetPropertyChangedSignal("Visible"):Connect(sync)
	end
	self:_wireTrade()
	self:_wireAwakening(registry)
	self:_signalReady(registry)
	uiScale:GetPropertyChangedSignal("Scale"):Connect(sync)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(sync)
	sync()
end

return UIController
