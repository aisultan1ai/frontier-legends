-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
local S,F,OLD,IDX=_G.SL,_G.SF,_G.H_SliceOld,_G.H_SliceIdx
local T=workspace.Terrain
local X0,X1,Y0,Y1,Z0,Z1=-424,-168,-32,64,-236,44
local n=math.noise local line,inside,sm,mix,dist=F.line,F.inside,F.sm,F.mix,F.dist
function F.height(x,z)
 local old=OLD[x][z]
 local s,nn,w=F.south(x),F.north(x),F.west(z)
 local roll=1.6*n(x/26,z/26,1)
 if x<-316 and x>-378 and line(x,z,S.BROOK)<2.6 then return 33.2 end
 if x>-208 then
  if z>-47 and z<-18 then return mix(2,old,sm((x+184)/12)) end
  if math.abs(z+100)<3.6 and x<-199 then return -3.4 end
  if z<-117 then return old end
  if z<-47 then return math.min(old,17+roll) end
  return mix(math.min(old,18),old,sm((z+17)/20))
 end
 if z>s then return mix(18+roll,old,sm((z-s-5)/24)) end
 if z<nn or x<w then
  local o=math.max(nn-z,w-x,0)
  local top=mix(44.5,30,sm((x+312)/22))+roll*1.3
  if z<nn-6 and x<-355 then top=44.5+roll end
  return mix(top,old,sm((o-7)/36)) end
 local hill=inside(x,z,S.HILL) or (x<=-296 and z<=-165) or (x<=-355 and z<-50)
 local terr=inside(x,z,S.TERR) or (x>-294 and z<=-165)
 local h=hill and 36 or terr and 16 or 2
 local dS,dP=line(x,z,S.STREAM),dist(x,z,F.POOL)
 if not hill and not terr then
  if dP<16 then return dP<9 and -7 or mix(-7,2,sm((dP-9)/7)) end
  if dS<5.5 then return dS<1.8 and -3.6 or mix(-3.6,2,sm((dS-1.8)/3.7)) end end
 local d,k,t=line(x,z,S.PATH) local py=mix(S.PY[k],S.PY[k+1],t)
 if hill and dist(x,z,F.SPUR)<9 then return 38.5 end
 if math.abs(py-h)>0.3 and k>5 and d<7 and (hill or terr or py<=16) then py=math.min(py,39) return d<4.2 and py or mix(py,h,sm((d-4.2)/2.8)) end
 local calm=math.min(d-3,dist(x,z,F.RINGS[1])-19,dist(x,z,F.RINGS[2])-16,line(x,z,S.HILL,true)-3,line(x,z,S.TERR,true)-3,dist(x,z,F.OAK)-15,dS-6)
 return h+sm(calm/9)*(2.1*n(x/17,z/17,9)+0.9*n(x/8,z/8,4)+0.5)
end
function F.slot(x,z,h,sl)
 local old=IDX[x][z] if old>=23 then old=2 end
 local a,b=n(x/15,z/15,20),n(x/6.5,z/6.5,30)
 if x>-196 then if line(x,z,S.PATH)<2.8 then return 27 end return (h<OLD[x][z]-0.3) and (sl>1.2 and 29 or 24) or old end
 local edge=math.min(x-X0,z-Z0,Z1-z) if edge<30 and edge/30+b*0.7<0.55 then return old end
 if sl>1.25 then return 29 end
 local dS,dP,dp=line(x,z,S.STREAM),dist(x,z,F.POOL),line(x,z,S.PATH)
 if h<8 and (dP<15.2+2.6*b or dS<4.4+2.2*b) then return 28 end
 if h>30 and x<-314 and line(x,z,S.BROOK)<3 then return 28 end
 if dp<2.7+1.3*b then return 27 end
 for _,r in F.RINGS do if dist(x,z,r)<r[3]+1+3*b then return a>0.12 and 23 or 30 end end
 if sl>0.8 then return 26 end
 if x>-360 and x<-210 and z>-170 and z<-20 then
  local e=math.min(line(x,z,S.HILL,true),line(x,z,S.TERR,true))
  if h>12 and e<5+3*b then return 26 end
  if h<14 and e<6+3*b then return 25 end end
 for _,t in S.TREES do if (x-t[1])^2+(z-t[2])^2<(t[3]*(1.05+0.35*b))^2 then return 25 end end
 if dp<5.5+2.5*b then return 23 end
 if dist(x,z,F.OAK)<30 then return a>0.1 and 25 or 24 end
 return a>0.22 and 31 or a<-0.2 and 30 or 24
end
function F.build()
 local H={} for x=X0+2,X1-2,4 do H[x]={} for z=Z0+2,Z1-2,4 do H[x][z]=F.height(x,z) end end _G.H_SliceH=H
 local cnt={}
 for cx=X0,X1-32,32 do
  local reg=Region3.new(Vector3.new(cx,Y0,Z0),Vector3.new(cx+32,Y1,Z1))
  local v=T:ReadVoxelChannels(reg,4,{"SolidMaterialIndex","SolidOccupancy","LiquidOccupancy"}) local s=v.Size
  for i=1,s.X do local x=cx+4*i-2 for k=1,s.Z do local z=Z0+4*k-2 local h=H[x][z]
   local sl=0 for _,o in {{4,0},{-4,0},{0,4},{0,-4}} do local q=H[x+o[1]] and H[x+o[1]][z+o[2]] if q then sl=math.max(sl,math.abs(q-h)/4) end end
   local sk=F.slot(x,z,h,sl) cnt[sk]=(cnt[sk] or 0)+1
   local wet=h<1.5 and x>-316 and (dist(x,z,F.POOL)<17 or line(x,z,S.STREAM)<6 or (x>-212 and x<-199 and math.abs(z+100)<3.6))
   local brook=x<-314 and x>-378 and line(x,z,S.BROOK)<3.4
   for j=1,s.Y do local y=Y0+4*j-2 local o=math.clamp((h-(y-2))/4,0,1)
    v.SolidOccupancy[i][j][k]=o v.SolidMaterialIndex[i][j][k]=o>0 and ((h-y>8) and 29 or sk) or 0
    v.LiquidOccupancy[i][j][k]=o<1 and ((wet and y<0) and 1 or (brook and y<36 and y>30) and 0.75) or 0
   end end end
  T:WriteVoxelChannels(reg,4,{SolidMaterialIndex=v.SolidMaterialIndex,SolidOccupancy=v.SolidOccupancy,LiquidOccupancy=v.LiquidOccupancy}) task.wait()
 end
 local o={} for k,c in cnt do table.insert(o,k..":"..c) end return "cells by slot "..table.concat(o," ")
end
function F.tones(t) for i,c in t do T:SetMaterialSlot(i,c[1],c[2],Color3.fromRGB(c[3],c[4],c[5])) end end
local L,G,D,R=Enum.Material.LeafyGrass,Enum.Material.Grass,Enum.Material.Ground,Enum.Material.Rock
F.tones({[23]={L,"FL_GroundLawn",158,192,84},[24]={G,"FL_GroundGrass",124,168,74},[25]={G,"FL_GroundGrass",94,138,68},[26]={L,"FL_GroundLawn",178,186,98},[27]={D,"FL_GroundSoil",206,172,118},[28]={D,"FL_GroundSoil",230,208,156},[29]={R,"FL_GroundRock",150,142,130},[30]={L,"FL_GroundLawn",126,172,76},[31]={G,"FL_GroundGrass",154,186,84}})
local r=F.build()
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain: after")
return r