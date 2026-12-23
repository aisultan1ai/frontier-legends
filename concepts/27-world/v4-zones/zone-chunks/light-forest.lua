-- Light and air for Whispering Forest (session K): start values from the plan, one base mood for the whole Place. The old values are kept in ServerStorage.K_OldLighting. Run in Edit.
local C = assert(_G.KC, "run 02-data.lua first") assert(game.PlaceId == C.place or game.PlaceId == 0, "wrong Place")
assert(C.base == 4, "this light belongs to the other zone")
local CH, L, T = game:GetService("ChangeHistoryService"), game:GetService("Lighting"), workspace.Terrain CH:SetWaypoint("K light: before")
if not game.ServerStorage:FindFirstChild("K_OldLighting") then
	local f = Instance.new("Folder") f.Name = "K_OldLighting" for _, c in L:GetChildren() do c:Clone().Parent = f end
	for _, p in { "ClockTime", "GeographicLatitude", "Brightness", "Ambient", "OutdoorAmbient", "ShadowSoftness" } do f:SetAttribute(p, L[p]) end
	for _, p in { "WaterColor", "WaterReflectance", "WaterTransparency", "WaterWaveSize", "WaterWaveSpeed" } do f:SetAttribute(p, T[p]) end f.Parent = game.ServerStorage
end
local function get(class, parent) local o = parent:FindFirstChildOfClass(class) if not o then o = Instance.new(class) o.Parent = parent end return o end
local rgb = Color3.fromRGB
L.ClockTime = 9.4 L.GeographicLatitude = 38 L.Brightness = 2.3 L.Ambient = rgb(62, 78, 74) L.OutdoorAmbient = rgb(112, 136, 128) L.ShadowSoftness = 0.3
-- density stays low: the Elders are up to 1440 studs from the portal and must be seen
local A = get("Atmosphere", L) A.Density = 0.24 A.Offset = 0.15 A.Color = rgb(186, 218, 196) A.Decay = rgb(120, 168, 150) A.Glare = 0.1 A.Haze = 1.2
local g = get("ColorCorrectionEffect", L) g.TintColor = rgb(250, 255, 244) g.Contrast = 0.06 g.Saturation = 0.1 g.Brightness = 0
local b = get("BloomEffect", L) b.Intensity = 0.4 b.Size = 28 b.Threshold = 1.6
local s = get("SunRaysEffect", L) s.Intensity = 0.08 s.Spread = 0.7
T.WaterColor = rgb(44, 140, 138) T.WaterTransparency = 0.5 T.WaterReflectance = 0.45 T.WaterWaveSize = 0.06 T.WaterWaveSpeed = 7 workspace.GlobalWind = Vector3.new(4, 0, 2)
CH:SetWaypoint("K light: after")
return "light set; sun " .. tostring(L:GetSunDirection())
