-- Light and air for Iron Hills (session K): start values from the plan, one base mood for the whole Place. The old values are kept in ServerStorage.K_OldLighting. Run in Edit.
local C = assert(_G.KC, "run 02-data.lua first") assert(game.PlaceId == C.place or game.PlaceId == 0, "wrong Place")
assert(C.base == 8, "this light belongs to the other zone")
local CH, L, T = game:GetService("ChangeHistoryService"), game:GetService("Lighting"), workspace.Terrain CH:SetWaypoint("K light: before")
if not game.ServerStorage:FindFirstChild("K_OldLighting") then
	local f = Instance.new("Folder") f.Name = "K_OldLighting" for _, c in L:GetChildren() do c:Clone().Parent = f end
	for _, p in { "ClockTime", "GeographicLatitude", "Brightness", "Ambient", "OutdoorAmbient", "ShadowSoftness" } do f:SetAttribute(p, L[p]) end
	for _, p in { "WaterColor", "WaterReflectance", "WaterTransparency", "WaterWaveSize", "WaterWaveSpeed" } do f:SetAttribute(p, T[p]) end f.Parent = game.ServerStorage
end
local function get(class, parent) local o = parent:FindFirstChildOfClass(class) if not o then o = Instance.new(class) o.Parent = parent end return o end
local rgb = Color3.fromRGB
L.ClockTime = 10.2 L.GeographicLatitude = 48 L.Brightness = 2.7 L.Ambient = rgb(74, 84, 100) L.OutdoorAmbient = rgb(130, 146, 170) L.ShadowSoftness = 0.2
-- clear cold air: the gate is 1040 studs from the portal and has to glow through
local A = get("Atmosphere", L) A.Density = 0.22 A.Offset = 0.1 A.Color = rgb(200, 216, 234) A.Decay = rgb(146, 170, 204) A.Glare = 0.12 A.Haze = 0.9
local g = get("ColorCorrectionEffect", L) g.TintColor = rgb(248, 251, 255) g.Contrast = 0.07 g.Saturation = 0.04 g.Brightness = 0
local b = get("BloomEffect", L) b.Intensity = 0.35 b.Size = 24 b.Threshold = 1.8
local s = get("SunRaysEffect", L) s.Intensity = 0.05 s.Spread = 0.5
T.WaterColor = rgb(56, 128, 160) T.WaterTransparency = 0.45 T.WaterReflectance = 0.5 T.WaterWaveSize = 0.1 T.WaterWaveSpeed = 11 workspace.GlobalWind = Vector3.new(9, 0, 4)
CH:SetWaypoint("K light: after")
return "light set; sun " .. tostring(L:GetSunDirection())
