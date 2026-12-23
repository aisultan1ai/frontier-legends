-- Waystone travel (a Waystone's "Travel" prompt through InteractionController): every Waystone in order, which ones
-- are attuned (Profile.Waystones.Active), which is your respawn point (Last), and a Travel button with a cast bar
-- (Balance.Waystone.TravelCastTime). WaystoneService checks everything and cancels the cast if you take damage;
-- the bar shows "Interrupted" when your health drops during the cast. Arriving elsewhere closes the panel
-- (InteractionController's distance check).
-- Slice 9 (zones behind portals): stones are grouped by Place (Data/Waystones Place, missing = Greenhaven) under a
-- header per Place, this Place first, then Greenhaven, then the zones in gate order. A stone in another Place says
-- "-> Whispering Forest"; travelling there loads that Place (WaystoneService hands the hop to TravelService), so the
-- cast bar waits longer before giving up.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Waystones = require(Data:WaitForChild("Waystones"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local player = Players.LocalPlayer

local LIST_W = 300
local DETAIL_X = LIST_W + 12
local DETAIL_W = 676 - DETAIL_X
local ACTION_Y = 192
local BAR_Y = 128
local HEADER_H = 24
local HOP_GRACE = 12 -- seconds a cross-Place cast may wait for the teleport before the bar gives up
-- Group order after this Place and the hub.
local PLACE_ORDER = { "Greenhaven", "MeadowFields", "WhisperingForest", "IronHills", "AncientRuins" }

local TravelPanel = {}
TravelPanel.__index = TravelPanel

local function placeOf(id: string): string
	return ZoneInfo.placeOf((Waystones :: any)[id])
end

-- Rank of a Place in the list: this Place first, then PLACE_ORDER, then anything unknown.
local function placeRank(key: string): number
	if key == ZoneInfo.currentKey() then
		return 0
	end
	return table.find(PLACE_ORDER, key) or 99
end

-- Waystone ids grouped by Place (placeRank), then by Order (Waystones.Default is a string, not an entry).
local function waystoneIds(): { string }
	local ids = {}
	local all: any = Waystones
	for id, def in all do
		if typeof(def) == "table" then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		local ra, rb = placeRank(placeOf(a)), placeRank(placeOf(b))
		if ra ~= rb then
			return ra < rb
		end
		if placeOf(a) ~= placeOf(b) then
			return placeOf(a) < placeOf(b)
		end
		local oa, ob = (Waystones :: any)[a].Order or 99, (Waystones :: any)[b].Order or 99
		if oa ~= ob then
			return oa < ob
		end
		return a < b
	end)
	return ids
end

function TravelPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, TravelPanel)
	self.State = registry.StateController
	self.IsOpen = false
	self.Here = nil :: string?
	self.Selected = nil :: string?
	self.Cast = nil :: { Id: string, Start: number, Health: number }?

	self.Window = Widgets.window(gui, {
		Name = "Travel",
		Title = "Waystones",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self:_buildBody()

	self.State.Changed:Connect(function(key)
		if self.IsOpen and (key == "*" or key == "Waystones") then
			self:Refresh()
		end
	end)
	RunService.Heartbeat:Connect(function()
		self:_updateCast()
	end)
	return self
end

function TravelPanel:_buildBody()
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
		Name = "WaystoneName",
		Size = UDim2.new(1, 0, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = details,
	})
	self.InfoLabel = Theme.label({
		Name = "Info",
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 0, 72),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = Theme.Color.TextDim,
		Parent = details,
	})
	-- Cast bar.
	local bar = Theme.create("Frame", {
		Name = "CastBar",
		Position = UDim2.fromOffset(0, BAR_Y),
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundColor3 = Theme.Color.Track,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Visible = false,
		Parent = details,
	})
	Theme.stroke(bar, Theme.Color.GoldDim, 0.3, 1)
	self.CastFill = Theme.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = bar,
	})
	self.CastText = Theme.label({
		Size = UDim2.fromScale(1, 1),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Caption,
		ZIndex = 2,
		Parent = bar,
	})
	Theme.textStroke(self.CastText, 0.3, 1)
	self.CastBar = bar

	self.Action = Widgets.action({
		Name = "Travel",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = DETAIL_W,
		Text = "Travel",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_travel()
		end,
	})
end

function TravelPanel:_profile(): ({ [string]: boolean }, string?)
	local waystones = self.State:Get("Waystones")
	local active = if typeof(waystones) == "table" and typeof(waystones.Active) == "table" then waystones.Active else {}
	local last = if typeof(waystones) == "table" and typeof(waystones.Last) == "string" then waystones.Last else nil
	-- ws_town is active for everyone.
	local default = (Waystones :: any).Default
	if typeof(default) == "string" and active[default] == nil then
		active = table.clone(active)
		active[default] = true
	end
	return active, last
end

function TravelPanel:Refresh()
	local active, last = self:_profile()
	local ids = waystoneIds()
	if not self.Selected or not table.find(ids, self.Selected) then
		-- Start on the first attuned Waystone that is not this one.
		for _, id in ids do
			if active[id] and id ~= self.Here then
				self.Selected = id
				break
			end
		end
		self.Selected = self.Selected or ids[1]
	end

	Widgets.clear(self.List)
	local first = nil
	local here = ZoneInfo.currentKey()
	-- Headers only when the stones span more than one Place.
	local places = {}
	for _, id in ids do
		places[placeOf(id)] = true
	end
	local grouped = next(places) ~= nil and next(places, next(places)) ~= nil
	local lastPlace = nil
	local order = 0
	for _, id in ids do
		local def = (Waystones :: any)[id]
		local place = placeOf(id)
		if grouped and place ~= lastPlace then
			lastPlace = place
			order += 1
			self:_header(place, place == here, order)
		end
		order += 1
		local status
		if id == self.Here then
			status = "You are here"
		elseif active[id] then
			status = "Attuned"
		else
			status = "Not attuned yet"
		end
		if id == last then
			status ..= "  -  respawn point"
		end
		if place ~= here then
			status = "-> " .. ZoneInfo.name(place) .. "  -  " .. status
		end
		local button, setSelected = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = def.Name or id,
			TitleColor = if active[id] then Theme.Color.Text else Theme.Color.TextDim,
			Subtitle = status,
			OnSelect = function()
				self.Selected = id
				self:Refresh()
			end,
		})
		setSelected(id == self.Selected)
		first = first or button
	end
	self:_refreshDetails(active, last)
	return first
end

-- A Place header in the list: a zone-colour diamond, the name, "you are here" for this Place, and the level range.
function TravelPanel:_header(place: string, isHere: boolean, order: number)
	local header = Theme.create("Frame", {
		Name = "Header_" .. place,
		Size = UDim2.new(1, 0, 0, HEADER_H),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = self.List,
	})
	Theme.create("Frame", {
		Name = "Diamond",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(7, 7),
		Rotation = 45,
		BackgroundColor3 = ZoneInfo.color(place),
		BorderSizePixel = 0,
		Parent = header,
	})
	local parts = { ZoneInfo.name(place) }
	local levels = ZoneInfo.levelText(place)
	if levels then
		table.insert(parts, levels)
	end
	if isHere then
		table.insert(parts, "you are here")
	end
	Theme.label({
		Name = "Text",
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -26, 1, 0),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = ZoneInfo.color(place),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = table.concat(parts, "  -  "),
		Parent = header,
	})
end

function TravelPanel:_refreshDetails(active: { [string]: boolean }, last: string?)
	local id = self.Selected
	local def = if id then (Waystones :: any)[id] else nil
	if not id or typeof(def) ~= "table" then
		self.NameLabel.Text = ""
		self.InfoLabel.Text = ""
		self.Action:Set(false, "Travel")
		return
	end
	self.NameLabel.Text = def.Name or id
	local info = {}
	if id == last then
		table.insert(info, "You respawn here.")
	end
	local place = placeOf(id)
	if place ~= ZoneInfo.currentKey() then
		table.insert(info, "In " .. ZoneInfo.name(place) .. ": a short loading screen on the way.")
	end
	if active[id] then
		table.insert(info, "Travel is free. Stand still; taking damage cancels it.")
	else
		table.insert(info, "Walk up to this Waystone once to attune it.")
	end
	self.InfoLabel.Text = table.concat(info, " ")
	if self.Cast then
		self.Action:Set(false, "Traveling...")
	elseif id == self.Here then
		self.Action:Set(false, "You are here")
	elseif not active[id] then
		self.Action:Set(false, "Not attuned")
	else
		self.Action:Set(true, "Travel")
	end
end

local function currentHealth(): number
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.Health else 0
end

function TravelPanel:_travel()
	local id = self.Selected
	if not id or id == self.Here or self.Cast then
		return
	end
	local active = self:_profile()
	if not active[id] then
		return
	end
	Net.send("Travel", id)
	self.Cast = { Id = id, Start = os.clock(), Health = currentHealth() }
	self.CastBar.Visible = true
	self.CastFill.BackgroundColor3 = Theme.Color.Emerald
	self.CastText.Text = "Traveling to " .. ((Waystones :: any)[id].Name or id)
	self:Refresh()
end

function TravelPanel:_endCast(text: string?)
	self.Cast = nil
	if text then
		self.CastText.Text = text
		self.CastFill.BackgroundColor3 = Theme.Color.Danger
		task.delay(1.2, function()
			if not self.Cast then
				self.CastBar.Visible = false
			end
		end)
	else
		self.CastBar.Visible = false
	end
	if self.IsOpen then
		self:Refresh()
	end
end

function TravelPanel:_updateCast()
	local cast = self.Cast
	if not cast then
		return
	end
	local castTime = Balance.Waystone.TravelCastTime or 1.5
	local elapsed = os.clock() - cast.Start
	self.CastFill.Size = UDim2.fromScale(math.clamp(elapsed / castTime, 0, 1), 1)
	if currentHealth() < cast.Health - 0.01 then
		self:_endCast("Interrupted")
	elseif elapsed > castTime + (if placeOf(cast.Id) ~= ZoneInfo.currentKey() then HOP_GRACE else 1.5) then
		-- No teleport arrived (refused by the server, which sends a message).
		self:_endCast(nil)
	end
end

-- info: { WaystoneId } of the Waystone used.
function TravelPanel:Open(info: { [string]: any }?)
	local here = info and info.WaystoneId
	self.Here = if typeof(here) == "string" then here else nil
	self.Selected = nil
	self.IsOpen = true
	local first = self:Refresh()
	self.Window:Open(first)
end

function TravelPanel:Close()
	self.IsOpen = false
	self.Window:Close()
	if self.Cast then
		self.Cast = nil
		self.CastBar.Visible = false
	end
end

return TravelPanel
