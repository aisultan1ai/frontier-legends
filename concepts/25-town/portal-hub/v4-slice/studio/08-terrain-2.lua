-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 2: before")
local S,F,OLD,IDX=_G.SL,_G.SF,_G.H_SliceOld,_G.H_SliceIdx
local T=workspace.Terrain local n=math.noise
local line,inside,sm,mix,dist=F.line,F.inside,F.sm,F.mix,F.dist
local X0,X1,Z0,Z1=-424,-168,-236,44
-- NE corner pieces of the old edge give way to the bank
local P=game.ServerStorage.H_SliceParked local k0=0
for _,m in workspace.Map.Dressing.EdgeBarriers:GetDescendants() do if m:IsA("Model") and not m.Parent:IsA("Model") then local p=m:GetPivot().Position if p.X<-187 and p.Z<-112 then m:SetAttribute("H_From",m.Parent:GetFullName()) m.Parent=P k0+=1 end end end
local h0=F.h0 or F.height F.h0=h0
function F.height(x,z)
 if x>-208 and z<-117 then local old=OLD[x][z] return mix(28+1.6*n(x/9,z/14,2),old,sm((x+199)/13)) end
 if x>-208 and x<-196 and math.abs(z+100)<4.5 then return -3.8 end
 -- wobble the hill and terrace lines a little, away from path, falls and spur
 local free=math.min((line(x,z,S.PATH))-8,dist(x,z,F.SPUR)-12,dist(x,z,{-314,-84})-12)
 local w=sm(free/8)*3.2
 local xx,zz=x+w*n(x/11,z/11,40),z+w*n(x/11,z/11,50)
 local low=not inside(xx,zz,S.HILL) and not inside(xx,zz,S.TERR) and x<-208 and x>-360 and z<-17 and z>-173 and not (x<=-296 and z<=-165) and not (x>-294 and z<=-165) and not (x<=-355 and z<-50)
 if low and dist(x,z,F.POOL)>16 then local d=(line(x,z,S.STREAM)) if d<8.2 then return d<4.2 and -3.8 or mix(-3.8,2,sm((d-4.2)/4)) end end
 if low then local h=h0(x,z) return h<12 and h or (free>2 and 2 or h) end
 if (inside(xx,zz,S.HILL) or inside(xx,zz,S.TERR)) and free>2 then local want=inside(xx,zz,S.HILL) and 36 or 16 local h=h0(x,z) return math.abs(h-want)<5 and h or want end
 return h0(x,z)
end
function F.slot(x,z,h,sl)
 local old=IDX[x][z] if old>=23 then old=2 end
 local a,b=n(x/15,z/15,20),n(x/6.5,z/6.5,30)
 local dp=(line(x,z,S.PATH))
 if x>-196 and z>-117 then if dp<2.8 then return 27 end return (h<OLD[x][z]-0.3) and (sl>1.2 and 29 or 24) or old end
 if x>-190 then return sl>1.2 and 29 or old end
 local edge=math.min(x-X0,z-Z0,Z1-z) if edge<30 and edge/30+b*0.7<0.5 then return a>0 and 24 or 30 end
 local dS,dP=(line(x,z,S.STREAM)),dist(x,z,F.POOL)
 if h<8 and x<-196 and (dP<15.5+2.6*b or dS<6.2+2*b) then return 28 end
 if sl>1.25 then return 29 end
 if h>30 and x<-314 and (line(x,z,S.BROOK))<3 then return 28 end
 if dp<2.7+1.3*b then return 27 end
 for _,r in F.RINGS do if dist(x,z,r)<r[3]+1+3*b then return a>0.12 and 23 or 30 end end
 if sl>0.8 then return 26 end
 if x>-360 and x<-210 and z>-170 and z<-20 then
  local e=math.min((line(x,z,S.HILL,true)),(line(x,z,S.TERR,true)))
  if h>12 and e<3.5+3*b then return 26 end
  if h<14 and e<5+3*b then return 25 end end
 for _,t in S.TREES do if (x-t[1])^2+(z-t[2])^2<(t[3]*(0.95+0.35*b))^2 then return 25 end end
 if dp<5.5+2.5*b then return 23 end
 return a>0.2 and 31 or a<-0.22 and 30 or 24
end
local r=F.build()
local L=game.Lighting local A=L.Atmosphere A.Density=0.24 A.Color=Color3.fromRGB(214,224,230) A.Decay=Color3.fromRGB(176,194,212) A.Haze=0.9
T.WaterColor=Color3.fromRGB(34,98,112) T.WaterTransparency=0.72 T.WaterReflectance=0.35
game:GetService("ChangeHistoryService"):SetWaypoint("H slice terrain 2: after")
return "parked "..k0.." "..r