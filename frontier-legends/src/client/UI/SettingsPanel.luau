-- Settings window (the "Settings" button in the Character panel header): music and effects volume, camera shake
-- strength (Full / Reduced / Off), the hit-stop toggle and "Hide my armor" (SetAppearance; profile
-- Settings.Appearance.HideArmor, what everyone sees on us). Values live in Controllers/ClientSettings (session only
-- until the profile gains Settings.Audio; see that module).
-- Window 460 x 300, rows 56 tall: Music, Effects, Camera shake, then Hit-stop and Hide my armor side by side.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ClientSettings =
	require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("ClientSettings"))

local WIDTH = 460
local HEIGHT = 300
local ROW = 58
local SHAKE_OPTIONS = { "Full", "Reduced", "Off" }

local SettingsPanel = {}
SettingsPanel.__index = SettingsPanel

function SettingsPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, SettingsPanel)
	self.State = registry.StateController
	self.IsOpen = false
	self.Window = Widgets.window(gui, {
		Name = "Settings",
		Title = "Settings",
		OnClose = function()
			self:Close()
		end,
	})
	self.Window.Frame.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	self.Backdrop = self.Window.Backdrop
	local body = self.Window.Body
	local width = WIDTH - 2 * Widgets.Pad

	self.Music = Widgets.slider({
		Name = "Music",
		Parent = body,
		Position = UDim2.fromOffset(0, 0),
		Width = width,
		Text = "Music",
		Value = ClientSettings.Get("Music"),
		OnChanged = function(value)
			ClientSettings.Set("Music", value)
		end,
	})
	self.Sfx = Widgets.slider({
		Name = "Effects",
		Parent = body,
		Position = UDim2.fromOffset(0, ROW),
		Width = width,
		Text = "Effects",
		Value = ClientSettings.Get("Sfx"),
		OnChanged = function(value)
			ClientSettings.Set("Sfx", value)
		end,
	})

	-- Camera shake: three segment buttons; the chosen one is filled gold.
	Theme.label({
		Name = "ShakeLabel",
		Position = UDim2.fromOffset(0, 2 * ROW),
		Size = UDim2.fromOffset(130, Widgets.Touch),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Camera shake",
		Parent = body,
	})
	self._shakeButtons = {}
	local segmentWidth = math.floor((width - 130) / 3) - 4
	for index, option in SHAKE_OPTIONS do
		local button = Theme.button({
			Name = "Shake" .. option,
			Position = UDim2.fromOffset(130 + (index - 1) * (segmentWidth + 4), 2 * ROW + 6),
			Size = UDim2.fromOffset(segmentWidth, Widgets.Touch - 12),
			Text = option,
			TextSize = Theme.TextSize.Caption,
			Parent = body,
		})
		button.Activated:Connect(function()
			ClientSettings.Set("Shake", option)
		end)
		self._shakeButtons[option] = button
	end

	local half = math.floor((width - 24) / 2)
	self.HitStop = Widgets.toggle({
		Name = "HitStop",
		Parent = body,
		Position = UDim2.fromOffset(0, 3 * ROW),
		Width = half,
		Text = "Hit-stop",
		Value = ClientSettings.Get("HitStop"),
		OnChanged = function(value)
			ClientSettings.Set("HitStop", value)
		end,
	})

	self.HideArmor = Widgets.toggle({
		Name = "HideArmor",
		Parent = body,
		Position = UDim2.fromOffset(half + 24, 3 * ROW),
		Width = half,
		Text = "Hide my armor",
		Value = false,
		OnChanged = function(value)
			pcall(Net.send, "SetAppearance", value) -- pcall: Net asserts on a remote an older server doesn't have
		end,
	})
	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Settings" then
			self:_refreshAppearance()
		end
	end)

	ClientSettings.Changed:Connect(function()
		self:Refresh()
	end)
	self:Refresh()
	return self
end

function SettingsPanel:_refreshAppearance()
	local settings = self.State:Get("Settings")
	local appearance = if typeof(settings) == "table" then settings.Appearance else nil
	self.HideArmor:Set(typeof(appearance) == "table" and appearance.HideArmor == true)
end

function SettingsPanel:Refresh()
	self:_refreshAppearance()
	self.Music:Set(ClientSettings.Get("Music"))
	self.Sfx:Set(ClientSettings.Get("Sfx"))
	self.HitStop:Set(ClientSettings.Get("HitStop"))
	local shake = ClientSettings.Get("Shake")
	for option, button in self._shakeButtons do
		local chosen = option == shake
		button.BackgroundColor3 = if chosen then Theme.Color.Gold else Theme.Color.PanelRaised
		button.TextColor3 = if chosen then Theme.Color.PanelDeep else Theme.Color.Gold
	end
end

function SettingsPanel:Open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	self:Refresh()
	self.Window:Open(self.Music.Button)
end

function SettingsPanel:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self.Window:Close()
end

return SettingsPanel
