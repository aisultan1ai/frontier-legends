-- Builds the whole UI from src/client/UI/* in one ScreenGui (style C, Elegant Dark Fantasy) and wires it
-- to the other controllers: HUD, menu panels (Character, Specialization, Inventory, Forge, Shop, QuestLog, QuestDialog,
-- DailyBoard, Travel, LoginReward), the quest tracker, NPC markers, touch controls, monster nameplates and toasts.
-- Only one menu panel is open at a time (GDD 12.3).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local HUD = require(UIFolder:WaitForChild("HUD"))
local CharacterPanel = require(UIFolder:WaitForChild("CharacterPanel"))
local InventoryPanel = require(UIFolder:WaitForChild("InventoryPanel"))
local SpecializationPanel = require(UIFolder:WaitForChild("SpecializationPanel"))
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

local player = Players.LocalPlayer

local MIN_SCALE = 0.8
local MAX_SCALE = 1.5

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
}

-- Menus opened by a ProximityPrompt (InteractionController): they close when the player walks away.
local INTERACTION_MENUS = {
	Forge = "Forge",
	Shop = "Shop",
	Npc = "QuestDialog",
	QuestBoard = "DailyBoard",
	Waystone = "Travel",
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

-- Lifecycle ----------------------------------------------------------------------------

function UIController:Start()
	local registry = self._registry
	local playerGui = player:WaitForChild("PlayerGui")
	local touch = UserInputService.TouchEnabled
	local interaction = registry.InteractionController

	task.spawn(hideCoreGui)

	local gui = Instance.new("ScreenGui")
	gui.Name = "FrontierUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- stays clear of the top bar and phone notches
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	self.Gui = gui

	-- One UIScale for everything: the layout is designed on Theme.DesignSize.
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local function updateScale()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local design = Theme.DesignSize
		uiScale.Scale = math.clamp(math.min(size.X / design.X, size.Y / design.Y), MIN_SCALE, MAX_SCALE)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)

	self.Toasts = Toasts.new(gui, { Touch = touch })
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
	})
	self.QuestTracker = QuestTracker.new(gui, registry, { Touch = touch })
	if touch then
		self.MobileControls = MobileControls.new(gui, registry)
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
	}
	self.CharacterPanel = self.Menus.Character
	self.Nameplates = Nameplates.new()
	self.NpcMarkers = NpcMarkers.new(registry)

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
		end
	end)

	-- Forge, Shop, NPC quest dialog, quest board and Waystone travel open from their ProximityPrompts and close
	-- when the player walks away or dies.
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

	registry.CombatController.Rejected:Connect(function(_action, reason)
		local hint = REJECT_HINTS[reason]
		if hint then
			self.Toasts:Hint(hint)
		end
	end)
	Net.listen("Notify", function(kind, payload)
		if typeof(payload) ~= "table" then
			payload = {}
		end
		self.Toasts:HandleNotify(kind, payload)
		if kind == "LoginReward" then
			-- The popup waits until no other menu is open (one menu at a time, never over a shop or a dialog).
			self.Menus.LoginReward:Show(payload)
			self._loginRewardPending = true
			self:_showPendingPopup()
		end
	end)

	-- Menus are modal: hide the touch cluster and the quest tracker while one is open.
	local function sync()
		local anyOpen = self:IsAnyMenuOpen()
		if self.MobileControls then
			self.MobileControls:SetVisible(not anyOpen)
		end
		self.QuestTracker:SetHidden(anyOpen)
		if not anyOpen then
			task.defer(function()
				self:_showPendingPopup()
			end)
		end
	end
	for _, panel in self.Menus do
		panel.Backdrop:GetPropertyChangedSignal("Visible"):Connect(sync)
	end
	sync()
end

return UIController
