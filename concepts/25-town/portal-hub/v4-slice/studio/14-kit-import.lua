-- Nature kit v3 -> ServerStorage.NatureKit (one ready template per piece, reused by chunk 2). Run in Edit.
-- Template = Model with flat parts, pivot at the asset origin. Attributes DX/DY/DZ = whole size at scale 1.
local IDS={OakS=111658667781629,OakM=137571054047370,OakL=89476914113137,BirchS=104614023225688,BirchM=71793615614990,BirchL=80623277851244,FirS=134339823770798,FirM=114178910714537,FirL=92430367452232,OakL_far=76079473048485,OakM_far=82592426025883,BirchL_far=97466538633940,FirL_far=123714882501498,FirM_far=110400640947146,BushRound=92961036738474,BushFlower=91315322016500,BushLow=87943911033120,CliffWall=115362138443264,CliffWallB=97666311959963,CliffTall=136924679601814,CliffCorner=122179997030894,CliffSpur=75585889540242,Waterfall=94028302348999,GiantOak=93094309693297,FlowersDaisy=124589886959944,FlowersButtercup=74034540207390,FlowersPink=90428230329651,FlowersBlue=77376235236890,BoulderA=87076029933872,BoulderB=84233478111514,BoulderC=103582327362123,BoulderD=83264030925654,GrassA=89791836668077,GrassB=96145206087029,GrassC=106650522039679,Reeds=101161670020480}
local SS=game:GetService("ServerStorage") local IS=game:GetService("InsertService") local out={}
local kit=SS:FindFirstChild("NatureKit") or Instance.new("Folder") kit.Name="NatureKit" kit.Parent=SS
for name,id in IDS do if not kit:FindFirstChild(name) then
 local ok,src=pcall(function() return IS:LoadAsset(id) end)
 if not ok then out[#out+1]="FAILED "..name.." "..tostring(src) continue end
 local m=Instance.new("Model") m.Name=name local lo,hi=Vector3.one*1e9,Vector3.one*-1e9
 local small=name:match("^Grass") or name:match("^Flower") or name=="Reeds"
 local solid=name:match("^Cliff") or name:match("^Boulder")
 local info={}
 for _,p in src:GetDescendants() do if p:IsA("MeshPart") then
  local n=p.Name local a,b=p.Position-p.Size/2,p.Position+p.Size/2 lo=lo:Min(a) hi=hi:Max(b)
  local tex=p.TextureID local card=n:match("Crown$") or n:match("Cards?$") or n:match("Leaves$") or (name:match("^Bush") and tex~="")
  local fall=name=="Waterfall" and n~="Rocks"
  p.Anchored=true p.Color=Color3.new(1,1,1) p.Material=Enum.Material.Fabric p.CastShadow=not small and not fall
  p.CanCollide=(solid and n~="Turf") or n=="Trunk" or n=="Bark" or false
  if name:match("_far$") then p.CanCollide=false end
  if n=="Bark" or n=="CliffSpur" or (n=="Trunk" and name:match("^Oak")) then p.CollisionFidelity=Enum.CollisionFidelity.PreciseConvexDecomposition end
  p.CanTouch=false p.CanQuery=p.CanCollide p.DoubleSided=(card or fall or small) and true or false
  if (card or fall) and tex~="" then local s=Instance.new("SurfaceAppearance") s.ColorMap=tex s.AlphaMode=Enum.AlphaMode.Transparency s.Parent=p p.Transparency=fall and 0.02 or 0 end
  p.Parent=m info[#info+1]=n..(p.CanCollide and "+col" or "")..(p:FindFirstChildOfClass("SurfaceAppearance") and "+SA" or "")..(tex~="" and "+tex" or "")
 end end
 local d=hi-lo m:SetAttribute("DX",d.X) m:SetAttribute("DY",d.Y) m:SetAttribute("DZ",d.Z) m:SetAttribute("AssetId",id)
 m.PrimaryPart=nil m.WorldPivot=CFrame.new() m.Parent=kit src:Destroy()
 out[#out+1]=string.format("%s %.1fx%.1fx%.1f: %s",name,d.X,d.Y,d.Z,table.concat(info,", ")) task.wait() end end
table.sort(out) return #kit:GetChildren().." templates\n"..table.concat(out,"\n")
