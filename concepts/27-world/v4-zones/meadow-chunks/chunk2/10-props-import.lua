-- Meadow props v3 -> ServerStorage.NatureKit (Models, pivot at the ground centre, front -Z: no 180 turn). Run in Edit.
local IDS={WorldChest=72040071272654,WishingWell=78136888900039,SpringMound=123032228308146,Signpost=73075000872491,StandingStoneA=80456822727991,StandingStoneB=91342585476231,StandingStoneC=126902876701259,HollowStump=123962857907135,MushroomLog=138384702952578,BrokenCart=74800414682936,BrokenWallA=103570941290817,BrokenWallB=108519639446560,Beehive=104858451833279,LilyPadsA=74748017331199,LilyPadsB=129132293121074}
local OPEN={WishingWell=true,SpringMound=true,Signpost=true,HollowStump=true,BrokenCart=true,BrokenWallA=true,BrokenWallB=true}
local GHOST={Water=true,Rune=true,Lid=true,Small=true,Flower=true}
local kit=game.ServerStorage.NatureKit local out={}
for name,id in IDS do if not kit:FindFirstChild(name) then
 local src=game:GetService("InsertService"):LoadAsset(id) local m=Instance.new("Model") m.Name=name
 for _,p in src:GetDescendants() do if p:IsA("MeshPart") then p.Anchored=true p.Color=Color3.new(1,1,1) p.Material=Enum.Material.Fabric p.CanTouch=false
  p.CanCollide=not GHOST[p.Name] p.CanQuery=p.CanCollide p.DoubleSided=p.Name=="Flower"
  if p.Name=="Water" then p.Material=Enum.Material.SmoothPlastic p.CastShadow=false elseif p.Name=="Rune" then p.Material=Enum.Material.Neon p.Color=Color3.fromRGB(190,235,235) p.CastShadow=false end
  if OPEN[name] and p.CanCollide then p.CollisionFidelity=Enum.CollisionFidelity.PreciseConvexDecomposition end p.Parent=m end end
 m.WorldPivot=CFrame.new() m:SetAttribute("AssetId",id) m.Parent=kit src:Destroy() out[#out+1]=name.." "..#m:GetChildren() task.wait() end end
return table.concat(out,", ")
