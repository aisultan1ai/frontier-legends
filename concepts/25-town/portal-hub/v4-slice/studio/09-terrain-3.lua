-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 3: before")
local S,F,IDX=_G.SL,_G.SF,_G.H_SliceIdx local T=workspace.Terrain local n=math.noise local line,dist=F.line,F.dist
local h1=F.h1 or F.height F.h1=h1
function F.height(x,z) local h=h1(x,z) if h<-3.5 and h>-4 then h=-4 end return h end
local s1=F.s1 or F.slot F.s1=s1
function F.slot(x,z,h,sl)
 local k=s1(x,z,h,sl)
 if k==29 and h<6 and x>-300 and x<-212 and (line(x,z,S.STREAM))<10.5 and math.min((line(x,z,S.TERR,true)),z<-60 and 99 or -17-z)>5 then return n(x/6,z/6,8)>0 and 30 or 28 end
 return k end
local r=F.build()
-- wheat outside the old play area becomes the new meadow grass
local changed=0
for cx=-680,-216,32 do
 for cz=-460,212,96 do
  local reg=Region3.new(Vector3.new(cx,0,cz),Vector3.new(cx+32,64,cz+96))
  local v=T:ReadVoxelChannels(reg,4,{"SolidMaterialIndex","SolidOccupancy"}) local s=v.Size local hit=false
  for i=1,s.X do local x=cx+4*i-2 for k=1,s.Z do local z=cz+4*k-2 if x<-210 then
   local a=n(x/15,z/15,20) local e=n(x/31,z/31,2)
   local sk=e<-0.28 and 26 or a>0.2 and 31 or a<-0.22 and 30 or 24
   for j=1,s.Y do local id=v.SolidMaterialIndex[i][j][k] if id==2 or id==19 or id==12 then v.SolidMaterialIndex[i][j][k]=sk hit=true changed+=1 end end end end end
  if hit then T:WriteVoxelChannels(reg,4,{SolidMaterialIndex=v.SolidMaterialIndex,SolidOccupancy=v.SolidOccupancy}) end end task.wait() end
local P=game.ServerStorage.H_SliceParked.OldLighting
for _,m in {"LeafyGrass","Grass"} do if not P:GetAttribute("Mat_"..m) then P:SetAttribute("Mat_"..m,T:GetMaterialColor(Enum.Material[m])) end end
T:SetMaterialColor(Enum.Material.LeafyGrass,Color3.fromRGB(122,162,74)) T:SetMaterialColor(Enum.Material.Grass,Color3.fromRGB(186,180,86))
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 3: after")
return r.." repainted "..changed