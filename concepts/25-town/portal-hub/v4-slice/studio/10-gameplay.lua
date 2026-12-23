-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice gameplay: before")
local Map=workspace.Map local W=Map.PhaseWalls local out={}
-- walls: open the gate, close round the slice
local old=W:FindFirstChild("PhaseWall_West") assert(old,"no west wall")
local function wall(name,x0,z0,x1,z1) local w=old:Clone() w.Name=name local a,b=Vector3.new(x0,35,z0),Vector3.new(x1,35,z1) w.Size=Vector3.new(2,90,(a-b).Magnitude+2) w.CFrame=CFrame.lookAt((a+b)/2,b) w.Parent=W return w end
if not W:FindFirstChild("PhaseWall_Slice_S") then
 wall("PhaseWall_West_N",-206,-151,-206,-49) wall("PhaseWall_West_S",-206,-15,-206,421)
 wall("PhaseWall_Slice_S",-206,-7,-374,-7) wall("PhaseWall_Slice_W",-374,-7,-374,-184) wall("PhaseWall_Slice_N",-374,-184,-206,-184) wall("PhaseWall_Slice_NE",-206,-184,-206,-151)
 old:Destroy() end
-- spawns
local rp=RaycastParams.new() rp.FilterType=Enum.RaycastFilterType.Include rp.FilterDescendantsInstances={workspace.Terrain}
local function gy(x,z) local r=workspace:Raycast(Vector3.new(x,200,z),Vector3.new(0,-300,0),rp) return r and r.Position.Y or 0 end
for _,s in {{"Spawn_Slime_East","Spawn_Slice_Slime",-250,-43,14,5,2,3},{"Spawn_Wolf_Fence","Spawn_Slice_Wolf",-243,-140,11,3,3,4}} do
 if not Map.Spawns:FindFirstChild(s[2]) then local c=Map.Spawns[s[1]]:Clone() c.Name=s[2] c.CFrame=CFrame.new(s[3],gy(s[3],s[4])+1,s[4]) c:SetAttribute("Radius",s[5]) c:SetAttribute("Count",s[6]) c:SetAttribute("LevelMin",s[7]) c:SetAttribute("LevelMax",s[8]) c.Parent=Map.Spawns table.insert(out,s[2].." "..tostring(c.Position)) end end
-- Studio-only start pad
if not Map.Travel:FindFirstChild("H_DevStart") then local p=Map.Travel.ZoneArrival_Any:Clone() p.Name="H_DevStart" p:SetAttribute("From","DevStart") local y=gy(-196,-31) p.CFrame=CFrame.lookAt(Vector3.new(-196,y+0.5,-31),Vector3.new(-226,y+0.5,-42)) p.Parent=Map.Travel table.insert(out,"pad "..tostring(p.Position)) end
-- slice folder: C's boxes
local SL=Map:FindFirstChild("Slice") or Instance.new("Folder") SL.Name="Slice" SL.Parent=Map
local E=SL:FindFirstChild("Ambient") or Instance.new("Folder") E.Name="Ambient" E.Parent=SL E:ClearAllChildren()
local function box(n,tag,x,y,z,sx,sy,sz,yaw,at) local p=Instance.new("Part") p.Name=n p.Anchored=true p.CanCollide=false p.CanQuery=false p.CanTouch=false p.CastShadow=false p.Transparency=1 p.Size=Vector3.new(sx,sy,sz) p.CFrame=CFrame.new(x,y,z)*CFrame.Angles(0,math.rad(yaw),0) for k,v in at do p:SetAttribute(k,v) end p.Parent=E p:AddTag(tag) return p end
box("Amb_Butterflies_White","Ambient",-274,4.5,-44,12,5,12,0,{Effect="Butterflies"}) box("Amb_Butterflies_Blue","Ambient",-293,4.5,-58,12,5,12,0,{Effect="Butterflies"}) box("Amb_Butterflies_Pink","Ambient",-335,4.5,-40,14,5,14,0,{Effect="Butterflies"})
box("Amb_OakFlock","Ambient",-335,108,-131,100,12,100,0,{Effect="BirdFlock"}) box("Amb_FordBirds","Ambient",-247,2.8,-76,4,1,4,0,{Effect="BirdsTakeoff"})
box("Amb_Stream_1","Ambient",-281.5,1,-69,7,2,16.2,-111.8,{Effect="Sound",Sound="Stream"}) box("Amb_Stream_2","Ambient",-260,1,-78,7,2,36.9,-49.4,{Effect="Sound",Sound="Stream"}) box("Amb_Stream_3","Ambient",-228,1,-95,7,2,37.4,-74.5,{Effect="Sound",Sound="Stream"})
box("Amb_Birds_Meadow","Ambient",-285,14,-35,130,16,26,0,{Effect="Sound",Sound="Birds"}) box("Amb_Wind_Hill","Ambient",-328,42,-115,50,8,90,0,{Effect="Sound",Sound="Wind"})
local f=box("Falls_Vfx","HorizonVfx",-312,18.2,-83.5,9,35.5,4,-113,{Effect="Waterfall",WaterSheet=true,SoundVolume=0.6,SoundFar=170})
for _,q in {{"Top",17.6},{"Bottom",-17.7}} do local a=Instance.new("Attachment") a.Name=q[1] a.Position=Vector3.new(0,q[2],0) a.Parent=f end
game:GetService("ChangeHistoryService"):SetWaypoint("H slice gameplay: after")
for _,w in W:GetChildren() do table.insert(out,w.Name.." "..tostring(w.Position).." "..tostring(w.Size)) end
return table.concat(out,"\n")