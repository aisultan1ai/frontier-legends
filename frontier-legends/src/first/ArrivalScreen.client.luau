-- Arrival loading screen (Slice 9, zones behind portals; C). A LocalScript directly in ReplicatedFirst, next to
-- ZoneArt (Rojo: "ReplicatedFirst": { "$path": "src/first" }), so it runs before anything else replicates.
-- 1. Removes Roblox's default loading screen and adopts the teleport GUI the previous Place handed over
--    (TeleportService:GetArrivingTeleportGui, PortalPanel's ZoneArt screen), so there is no flash between them.
-- 2. Draws ZoneArt for the destination: TeleportData.To (TravelService), else this PlaceId's key (copied ids below),
--    else Greenhaven; once Shared has replicated, Data/Places.CurrentKey() has the last word (it also knows Studio's
--    DevPlaceMode / DevZone) and the art is redrawn if it differs.
-- 3. Holds until UIController sets the local Player attribute ClientReady (profile loaded and character in), at
--    least MIN_TIME so the tip can be read, at most MAX_WAIT; then fades out over 0.6 s and removes itself.
--    UIController shows the big arrival title right after.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local ZoneArt = require(script.Parent:WaitForChild("ZoneArt"))

local MIN_TIME = 1.6
local MAX_WAIT = 45
local FADE = 0.6

-- Until Data/Places can be read (it is in ReplicatedStorage, which may not have arrived yet). Copied from Data/Places.
local KNOWN_PLACES = {
	[133593704297365] = "Greenhaven",
	[139481899045341] = "MeadowFields",
	[119046862395163] = "WhisperingForest",
	[122570930330717] = "IronHills",
	[82154494921947] = "AncientRuins",
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local started = os.clock()

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local arriving = nil
pcall(function()
	arriving = TeleportService:GetArrivingTeleportGui()
end)
if arriving then
	arriving.Parent = playerGui
end

local function destinationKey(): string?
	local ok, data = pcall(function()
		return TeleportService:GetLocalPlayerTeleportData()
	end)
	if ok and typeof(data) == "table" and typeof(data.To) == "string" then
		return data.To
	end
	return KNOWN_PLACES[game.PlaceId]
end

local gui = Instance.new("ScreenGui")
gui.Name = "ArrivalScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local group = Instance.new("CanvasGroup")
group.Name = "Fade"
group.Size = UDim2.fromScale(1, 1)
group.BackgroundTransparency = 1
group.Parent = gui

local key = destinationKey() or "Greenhaven"
local _, art = ZoneArt.build(group, key)
art.SetStatus("Travelling to " .. ZoneArt.info(key).Name .. "...")
gui.Parent = playerGui

if arriving then
	task.defer(function()
		arriving:Destroy()
	end)
end

-- Data/Places.CurrentKey() once Shared is here; redraw when it names another Place.
task.spawn(function()
	local shared = ReplicatedStorage:WaitForChild("Shared", 10)
	local data = shared and shared:WaitForChild("Data", 5)
	local module = data and data:WaitForChild("Places", 5)
	if not module or not gui.Parent then
		return
	end
	local ok, places = pcall(require, module)
	if not ok or typeof(places) ~= "table" or typeof(places.CurrentKey) ~= "function" then
		return
	end
	local found = places.CurrentKey()
	if typeof(found) == "string" and found ~= key and gui.Parent then
		key = found
		local status = "Travelling to " .. ZoneArt.info(found).Name .. "..."
		for _, child in group:GetChildren() do
			child:Destroy()
		end
		local _, rebuilt = ZoneArt.build(group, found)
		rebuilt.SetStatus(if game:IsLoaded() then "Preparing your hero..." else status)
		art = rebuilt
	end
end)

if not game:IsLoaded() then
	game.Loaded:Wait()
end
art.SetStatus("Preparing your hero...")

local deadline = os.clock() + MAX_WAIT
while player:GetAttribute("ClientReady") ~= true and os.clock() < deadline do
	task.wait(0.1)
end
local rest = MIN_TIME - (os.clock() - started)
if rest > 0 then
	task.wait(rest)
end

local fade = TweenService:Create(group, TweenInfo.new(FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
	GroupTransparency = 1,
})
fade:Play()
fade.Completed:Wait()
gui:Destroy()
