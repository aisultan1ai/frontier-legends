-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice test patch: before")
local MS=game:GetService("MaterialService"); local T=workspace.Terrain
local function mv(name,base,tex,studs)
 local v=MS:FindFirstChild(name) or Instance.new("MaterialVariant"); v.Name=name; v.BaseMaterial=base; v.ColorMap=tex; v.StudsPerTile=studs; v.MaterialPattern=Enum.MaterialPattern.Organic; v.Parent=MS return v end
mv("FL_GroundGrass",Enum.Material.Grass,"rbxassetid://103219366624004",24)
mv("FL_GroundSoil",Enum.Material.Ground,"rbxassetid://76526307257046",20)
mv("FL_GroundRock",Enum.Material.Rock,"rbxassetid://80970904371520",28)
local G,S,R=Enum.Material.Grass,Enum.Material.Ground,Enum.Material.Rock
local slots={{23,G,"FL_GroundGrass",158,196,84},{24,G,"FL_GroundGrass",122,172,72},{25,G,"FL_GroundGrass",82,134,70},{26,G,"FL_GroundGrass",190,188,98},{27,S,"FL_GroundSoil",206,172,118},{28,S,"FL_GroundSoil",230,208,156},{29,R,"FL_GroundRock",142,134,122}}
for _,s in slots do T:SetMaterialSlot(s[1],s[2],s[3],Color3.fromRGB(s[4],s[5],s[6])) end
local reg=Region3.new(Vector3.new(-320,16,-112),Vector3.new(-280,48,-72))
local v=T:ReadVoxelChannels(reg,4,{"SolidMaterialIndex","SolidOccupancy"})
local sz=v.Size
for x=1,sz.X do for y=1,sz.Y do for z=1,sz.Z do
 if v.SolidOccupancy[x][y][z]>0 then
  local k=math.clamp(math.floor((x-1+0.8*math.sin(z*0.9))/sz.X*7),0,6)
  v.SolidMaterialIndex[x][y][z]=23+k end end end end
T:WriteVoxelChannels(reg,4,{SolidMaterialIndex=v.SolidMaterialIndex,SolidOccupancy=v.SolidOccupancy})
game:GetService("ChangeHistoryService"):SetWaypoint("H slice test patch: after")
local p={} for i=23,29 do local s=T:GetMaterialSlot(i) table.insert(p,typeof(s)=="table" and game.HttpService:JSONEncode(s) or tostring(s)) end
return tostring(sz).." "..table.concat(p," | ")