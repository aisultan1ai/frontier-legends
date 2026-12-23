-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 5: before")
local S,F=_G.SL,_G.SF local line,dist,mix,sm=F.line,F.dist,F.mix,F.sm local T=workspace.Terrain
local h2=F.h2 or F.height F.h2=h2
function F.height(x,z)
 if x<-312.5 and x>-380 then local d=(line(x,z,S.BROOK)) if d<5.4 then local h=h2(x,z) if x>-363 then h=36 end return d<2.9 and 30.5 or mix(30.5,math.min(h,36),sm((d-2.9)/2.5)) end end
 local h=h2(x,z)
 if dist(x,z,F.SPUR)<5.5 then return 38 end
 if dist(x,z,F.POOL)<=17 and h<3 and x>-306 then local d=(line(x,z,S.STREAM)) if d<8.2 then h=math.min(h,d<4.2 and -4 or mix(-4,2,sm((d-4.2)/4))) end end
 return h end
local s2=F.s2 or F.slot F.s2=s2
function F.slot(x,z,h,sl) if x<-314 and x>-380 and h>28 and (line(x,z,S.BROOK))<6.2 then return 28 end return s2(x,z,h,sl) end
F.build() task.wait(1)
-- hill brook water, level 34
for cx=-392,-328,32 do local reg=Region3.new(Vector3.new(cx,24,-120),Vector3.new(cx+32,48,-72)) local v=T:ReadVoxelChannels(reg,4,{"SolidMaterialIndex","SolidOccupancy","LiquidOccupancy"}) local s=v.Size
 for i=1,s.X do for k=1,s.Z do local x,z=cx+4*i-2,-120+4*k-2 if x<-312.5 and x>-372 and (line(x,z,S.BROOK))<5.4 then for j=1,s.Y do local y=24+4*j-2 v.LiquidOccupancy[i][j][k]=(y<32 and v.SolidOccupancy[i][j][k]<1) and 1 or 0 end end end end
 T:WriteVoxelChannels(reg,4,{SolidMaterialIndex=v.SolidMaterialIndex,SolidOccupancy=v.SolidOccupancy,LiquidOccupancy=v.LiquidOccupancy}) end
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 5: after")
return string.format("spur %.1f",F.gy(-304,-102))