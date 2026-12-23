-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
local S=_G.SL assert(S,"no data")
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain: before")
local T=workspace.Terrain
local X0,X1,Y0,Y1,Z0,Z1=-424,-168,-32,64,-236,44
local n=math.noise
local F={} _G.SF=F
F.POOL={-300,-78,13} F.RINGS={{-250,-43,18},{-243,-140,15}} F.OAK={-335,-131} F.SPUR={-303,-100}
function F.seg(px,pz,a,b) local dx,dz=b[1]-a[1],b[2]-a[2] local t=math.clamp(((px-a[1])*dx+(pz-a[2])*dz)/(dx*dx+dz*dz),0,1) return math.sqrt((px-a[1]-t*dx)^2+(pz-a[2]-t*dz)^2),t end
function F.line(px,pz,p,closed) local m,k,tt=1e9,1,0 for i=1,#p-1 do local d,t=F.seg(px,pz,p[i],p[i+1]) if d<m then m,k,tt=d,i,t end end if closed then local d=F.seg(px,pz,p[#p],p[1]) if d<m then m=d end end return m,k,tt end
function F.inside(px,pz,p) local c=false local j=#p for i=1,#p do local a,b=p[i],p[j] if (a[2]>pz)~=(b[2]>pz) and px<(b[1]-a[1])*(pz-a[2])/(b[2]-a[2])+a[1] then c=not c end j=i end return c end
function F.sm(t) t=math.clamp(t,0,1) return t*t*(3-2*t) end
function F.mix(a,b,t) return a+(b-a)*t end
function F.dist(x,z,c) return math.sqrt((x-c[1])^2+(z-c[2])^2) end
function F.south(x) return -17+4.5*(1+n(x/22,3.1)*1.6)*F.sm((-214-x)/14) end
function F.north(x) return -173-4*(1+n(x/19,7.7)*1.6) end
function F.west(z) return -363-4*(1+n(z/21,5.3)*1.6) end
local OLD={} do local rp=RaycastParams.new() rp.FilterType=Enum.RaycastFilterType.Include rp.FilterDescendantsInstances={T} rp.IgnoreWater=true
 for x=X0+2,X1-2,4 do OLD[x]={} for z=Z0+2,Z1-2,4 do local r=workspace:Raycast(Vector3.new(x,200,z),Vector3.new(0,-300,0),rp) OLD[x][z]=r and r.Position.Y or 30 end end end
_G.H_SliceOld=OLD
-- remember old surface slots
local IDX={} _G.H_SliceIdx=IDX
for cx=X0,X1-32,32 do local v=T:ReadVoxelChannels(Region3.new(Vector3.new(cx,Y0,Z0),Vector3.new(cx+32,Y1,Z1)),4,{"SolidMaterialIndex","SolidOccupancy"}) local s=v.Size
 for i=1,s.X do local x=cx+4*i-2 IDX[x]=IDX[x] or {} for k=1,s.Z do local z=Z0+4*k-2 local oi=6 for j=s.Y,1,-1 do if v.SolidOccupancy[i][j][k]>0.05 then oi=v.SolidMaterialIndex[i][j][k] break end end if oi<2 then oi=6 end IDX[x][z]=oi end end task.wait() end
local c={} for _,r in IDX do for _,i in r do c[i]=(c[i] or 0)+1 end end local o={} for k,v in c do table.insert(o,k..":"..v) end
return "old slots "..table.concat(o," ").." old at gate "..OLD[-206][-30].." "..OLD[-186][-30]