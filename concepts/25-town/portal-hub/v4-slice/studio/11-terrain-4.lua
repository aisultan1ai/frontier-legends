-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 4: before")
local S,F=_G.SL,_G.SF local T=workspace.Terrain local X0,X1,Y0,Y1,Z0,Z1=-424,-168,-32,64,-236,44 local line,dist=F.line,F.dist
local WL,BL=0.6,35.3
function F.build()
 local H={} for x=X0+2,X1-2,4 do H[x]={} for z=Z0+2,Z1-2,4 do H[x][z]=F.height(x,z) end end _G.H_SliceH=H
 for cx=X0,X1-32,32 do
  local reg=Region3.new(Vector3.new(cx,Y0,Z0),Vector3.new(cx+32,Y1,Z1))
  local v=T:ReadVoxelChannels(reg,4,{"SolidMaterialIndex","SolidOccupancy","LiquidOccupancy"}) local s=v.Size
  for i=1,s.X do local x=cx+4*i-2 for k=1,s.Z do local z=Z0+4*k-2 local h=H[x][z]
   local sl=0 for _,o in {{4,0},{-4,0},{0,4},{0,-4}} do local q=H[x+o[1]] and H[x+o[1]][z+o[2]] if q then sl=math.max(sl,math.abs(q-h)/4) end end
   local sk=F.slot(x,z,h,sl)
   local wet=h<3 and x>-317 and (dist(x,z,F.POOL)<17.5 or line(x,z,S.STREAM)<9 or (x>-212 and x<-194 and math.abs(z+100)<6))
   local brook=x<-312 and x>-378 and line(x,z,S.BROOK)<4.5
   for j=1,s.Y do local y=Y0+4*j-2 local o=math.clamp((h-2-(y-2))/4,0,1)
    v.SolidOccupancy[i][j][k]=o v.SolidMaterialIndex[i][j][k]=o>0 and ((h-y>8) and 29 or sk) or 0
    local q=0 if o<1 then if wet then q=math.clamp((WL-2-(y-2))/4,0,1) elseif brook and y>28 then q=math.clamp((BL-2-(y-2))/4,0,1) end end
    v.LiquidOccupancy[i][j][k]=q
   end end end
  T:WriteVoxelChannels(reg,4,{SolidMaterialIndex=v.SolidMaterialIndex,SolidOccupancy=v.SolidOccupancy,LiquidOccupancy=v.LiquidOccupancy}) task.wait()
 end end
F.build() task.wait(1)
local rp=RaycastParams.new() rp.FilterType=Enum.RaycastFilterType.Include rp.FilterDescendantsInstances={T} rp.IgnoreWater=true
local function gy(x,z) return workspace:Raycast(Vector3.new(x,200,z),Vector3.new(0,-300,0),rp).Position.Y end F.gy=gy
local Map=workspace.Map for _,n in {"Spawn_Slice_Slime","Spawn_Slice_Wolf"} do local p=Map.Spawns[n] p.Position=Vector3.new(p.Position.X,gy(p.Position.X,p.Position.Z)+1,p.Position.Z) end
local p=Map.Travel.H_DevStart p.CFrame=p.CFrame+Vector3.new(0,gy(-196,-31)+0.5-p.Position.Y,0)
for _,f in game.ServerStorage.H_SliceMarkers:GetChildren() do local k=f.Name if k:find("^Tree") or k=="GiantOak" or k:find("^Boulder") then for _,v in f:GetChildren() do if v:GetAttribute("Group")~="ford" then local c=v.Value v.Value=c+Vector3.new(0,gy(c.X,c.Z)-(k=="GiantOak" and 1 or k:find("^B") and 0.6 or 0.3)-c.Y,0) end end end end
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 4: after")
return string.format("meadow %.1f slime %.1f terrace %.1f oak %.1f spur %.1f pool %.1f gate %.1f",gy(-280,-40),gy(-250,-43),gy(-243,-140),gy(-335,-131),gy(-304,-102),gy(-300,-78),gy(-206,-32))