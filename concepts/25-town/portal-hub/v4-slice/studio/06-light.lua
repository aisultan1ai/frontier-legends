-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice light: before")
local L=game.Lighting local P=game.ServerStorage.H_SliceParked
local out={}
local function rec(o,props) local t={} for _,p in props do local ok,v=pcall(function() return o[p] end) if ok then table.insert(t,p.."="..tostring(v)) end end table.insert(out,o.Name..": "..table.concat(t,"; ")) return table.concat(t,"; ") end
if not P:FindFirstChild("OldLighting") then
 local f=Instance.new("Folder") f.Name="OldLighting" f.Parent=P
 for _,c in L:GetChildren() do c:Clone().Parent=f end
 for _,c in workspace.Terrain:GetChildren() do c:Clone().Parent=f end
 for _,p in {"ClockTime","GeographicLatitude","Brightness","Ambient","OutdoorAmbient","ExposureCompensation","EnvironmentDiffuseScale","EnvironmentSpecularScale","ShadowSoftness"} do f:SetAttribute(p,L[p]) end
 for _,p in {"WaterColor","WaterReflectance","WaterTransparency","WaterWaveSize","WaterWaveSpeed","GrassLength"} do f:SetAttribute(p,workspace.Terrain[p]) end
 f:SetAttribute("GlobalWind",workspace.GlobalWind)
end
rec(L.Atmosphere,{"Density","Offset","Color","Decay","Glare","Haze"}) rec(L.SunRays,{"Intensity","Spread","Enabled"}) rec(L.Bloom,{"Intensity","Size","Threshold","Enabled"})
rec(L.DepthOfField,{"FarIntensity","FocusDistance","InFocusRadius","NearIntensity","Enabled"}) rec(L.GreenhavenGrade,{"Brightness","Contrast","Saturation","TintColor","Enabled"}) rec(L.Sky,{"SkyboxFt","CelestialBodiesShown","SunAngularSize"})
rec(workspace.Terrain,{"WaterColor","WaterReflectance","WaterTransparency","WaterWaveSize","WaterWaveSpeed"}) rec(workspace.Terrain.Clouds,{"Cover","Density","Color","Enabled"})
table.insert(out,"Tech "..tostring(gethiddenproperty and "" or "").." style "..tostring(select(2,pcall(function() return L.LightingStyle end))))
for _,t in {8.5,9,9.5,10} do L.ClockTime=t table.insert(out,t.." sun "..tostring(L:GetSunDirection())) end
return table.concat(out,"\n")