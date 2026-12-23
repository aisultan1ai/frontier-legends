-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
local L=game.Lighting local T=workspace.Terrain
L.ClockTime=9 L.Brightness=2.6 L.Ambient=Color3.fromRGB(70,76,88) L.OutdoorAmbient=Color3.fromRGB(128,140,160) L.ShadowSoftness=0.25
local A=L.Atmosphere A.Density=0.28 A.Offset=0.1 A.Color=Color3.fromRGB(199,220,240) A.Decay=Color3.fromRGB(150,180,215) A.Glare=0.15 A.Haze=1.1
if L.Sky.SkyboxFt~="rbxasset://textures/sky/sky512_ft.tex" then L.Sky:Destroy() local s=Instance.new("Sky") s.Name="Sky" s.SunAngularSize=9 s.Parent=L end
local g=L.GreenhavenGrade g.TintColor=Color3.fromRGB(255,252,246) g.Contrast=0.05 g.Saturation=0.08 g.Brightness=0.02
L.Bloom.Intensity=0.3 L.SunRays.Intensity=0.06
T.WaterColor=Color3.fromRGB(38,138,170) T.WaterTransparency=0.55 T.WaterReflectance=0.5 T.WaterWaveSize=0.08 T.WaterWaveSpeed=8
T.Clouds.Cover=0.45 T.Clouds.Density=0.35 T.Clouds.Color=Color3.new(1,1,1)
workspace.GlobalWind=Vector3.new(6,0,3)
game:GetService("ChangeHistoryService"):SetWaypoint("H slice light: after") return "ok"