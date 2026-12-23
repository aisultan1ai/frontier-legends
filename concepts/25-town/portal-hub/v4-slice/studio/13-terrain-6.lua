-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 6: before")
local S,F,OLD=_G.SL,_G.SF,_G.H_SliceOld local line,dist,mix,sm=F.line,F.dist,F.mix,F.sm local T=workspace.Terrain
local h3=F.h3 or F.height F.h3=h3
function F.height(x,z)
 if x<-312.5 and x>-372 then local d=(line(x,z,S.BROOK)) if d<6.2 then return d<3.9 and 29.8 or mix(29.8,36,sm((d-3.9)/2.3)) end end
 local h=h3(x,z) local s=F.south(x)
 if z>s and x<-348 then local w=F.west(z) local b=mix(43,OLD[x][z],sm((math.max(w-x,0)+(z-s)-3)/34)) h=mix(h,b,sm((-348-x)/20)) end
 return h end
F.build() task.wait(1)
for cx=-392,-328,32 do local reg=Region3.new(Vector3.new(cx,24,-120),Vector3.new(cx+32,48,-72)) local v=T:ReadVoxelChannels(reg,4,{"SolidMaterialIndex","SolidOccupancy","LiquidOccupancy"}) local s=v.Size
 for i=1,s.X do for k=1,s.Z do local x,z=cx+4*i-2,-120+4*k-2 if x<-312.5 and x>-372 and (line(x,z,S.BROOK))<6.2 then for j=1,s.Y do local y=24+4*j-2 v.LiquidOccupancy[i][j][k]=(y<32 and v.SolidOccupancy[i][j][k]<1) and 1 or 0 end end end end
 T:WriteVoxelChannels(reg,4,{SolidMaterialIndex=v.SolidMaterialIndex,SolidOccupancy=v.SolidOccupancy,LiquidOccupancy=v.LiquidOccupancy}) end
local f=workspace.Map.Slice.Ambient.Falls_Vfx f.CFrame=CFrame.new(-309.5,17.5,-82.3)*CFrame.Angles(0,math.rad(-113),0) f.Top.Position=Vector3.new(0,16.6,0) f.Bottom.Position=Vector3.new(0,-17,0)
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 6: after") return "ok"