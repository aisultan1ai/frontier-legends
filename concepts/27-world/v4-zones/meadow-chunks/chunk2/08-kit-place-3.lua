-- first: the daisies of 07 were lost in the grass, so they grow by half (once)
for _,p in workspace.Map.Dressing.C2_Nature.Plant:GetChildren() do if p.Name=="FlowersDaisy" and not p:GetAttribute("Grown") then local cf=p:GetPivot() p.Size*=1.5 p.PivotOffset=CFrame.new(p.PivotOffset.Position*1.5) p:PivotTo(cf) p:SetAttribute("Grown",true) end end
-- Meadow chunk 2 on nature kit v3 (rows made by place_kit_c2.py). Run 05b, 06, 07, 08, 09 in order, in Edit.
local DATA=[[
CliffWallB*|-193.4,-139,87,4,95,137,91,-1;-193.4,-111.5,87,2,95,128,91,-1;-205.8,63,89,0,95,97,81,-1;-206.6,221,90,-5,100,171,101,-1;-206.6,251.5,92,-5,100,174,101,-1;-223,-109.8,359,0,72,116,71,-1;-210.6,-86,269,0,75,109,71,-1;-206.5,-113.2,3,10,75,130,71,-1;-211,-136,267,13,92,113,81,-1;-211,-68.5,272,0,60,116,71,-1
CliffWall*|-193.4,-124,87,4,90,135,84,-1;-189.5,-160.5,93,0,93,124,75,-1;-205.8,77.5,87,0,90,83,75,-1;-204.4,206,87,-5,96,155,94,-1;-206.6,236.5,93,-5,96,169,94,-1;-248.7,-109.6,2,0,74,121,66,-1;-210.6,-76.5,270,0,71,127,66,-1;-211,-121,267,13,88,120,75,-1;-211,-150,272,13,88,121,75,-1
CliffTall*|-196.3,-164.5,91,8,100,78,88,-1
FlowersDaisy|99.3,383.9,291,178;65.2,388.8,159,181;70.1,383.8,282,164;88.8,404.7,28,180;68.5,395.1,238,172;77.1,403.9,325,173;80.6,399.5,89,151;105.9,391.6,172,162;105.5,386.9,125,186;88.7,383.1,0,166;96.6,378.7,172,144;71,386.1,166,168;93.5,385.6,255,157;82.4,402.5,118,186;110.3,395.1,315,170;72.8,401,224,144;73,401.6,310,145;82.9,378.8,238,163;82.1,397.7,31,134;65.6,394.5,107,177;107.7,389.2,130,155;103.9,396.1,219,162;87.9,381.6,226,178;85.3,400.7,137,159;86.1,407.8,145,135;94,382.8,310,154;95.9,386.8,258,149;65.1,397.2,4,174;84.2,411.7,255,144;110.3,397.6,138,184;25.3,332.6,36,139;27,329.5,121,144;23.8,328,42,148;25.4,334.9,161,153;26.2,333.9,264,150;28.4,328.8,154,119;21.8,330.7,56,112;24.3,327.5,334,135;-27.1,335.7,49,121;-25.9,336,20,118;-26.5,336.5,347,143;-23.2,334.5,322,141
FlowersButtercup|20.8,355.6,214,138;20.5,355.4,82,161;18.5,355.9,350,139;19.2,355.4,245,117
FlowersBlue|-24,354.5,131,170;-22.4,353.6,145,139;-25.3,351.5,30,155;-21.3,353.8,94,162;-25.5,353.5,13,158;-22.2,355.4,358,134
FlowersPink|14.1,306,218,125;20.7,304.4,217,136;19.5,306.3,355,129;20.7,302.6,60,156;15.7,302.8,55,155;21.3,304.2,264,154
]]
local SUM,COUNT=47076.2,78   -- sum of every number and row count, guards against a mistyped row
local total,n=0,0 for line in DATA:gmatch("[^\n]+") do local _,r=line:match("^(.-)|(.+)$") for row in r:gmatch("[^;]+") do n+=1 for v in row:gmatch("[^,]+") do total+=tonumber(v) end end end
if n~=COUNT or math.abs(total-SUM)>0.02 then return "BAD DATA "..n.." "..total end
local CS=game:GetService("CollectionService") game:GetService("ChangeHistoryService"):SetWaypoint("C2 nature place: before")
local kit=game:GetService("ServerStorage").NatureKit local slice=workspace.Map.Dressing
local root=slice:FindFirstChild("C2_Nature") or Instance.new("Folder") root.Name="C2_Nature" root.Parent=slice
local function folder(k) local f=root:FindFirstChild(k) or Instance.new("Folder") f.Name=k f.Parent=root return f end
local rp=RaycastParams.new() rp.FilterType=Enum.RaycastFilterType.Include rp.FilterDescendantsInstances={workspace.Terrain} rp.IgnoreWater=true
local rw=RaycastParams.new() rw.FilterType=Enum.RaycastFilterType.Include rw.FilterDescendantsInstances={workspace.Terrain}
local rs=RaycastParams.new() rs.FilterType=Enum.RaycastFilterType.Include
local SINK={Tree=0.4,Bush=0.3,Plant=0.06} local miss,made={},0
for line in DATA:gmatch("[^\n]+") do local name,rows=line:match("^(.-)|(.+)$") local full=name:sub(-1)=="*" name=name:gsub("%*","")
 local t=kit[name] local far=name:match("_far$")
 local kind=(name=="GiantOak" or name=="Waterfall" or name:match("^Cliff")) and "Rock faces" or far and "Backdrop" or (name:match("^Oak") or name:match("^Birch") or name:match("^Fir")) and "Tree" or name:match("^Boulder") and "Boulders" or name:match("^Bush") and "Bush" or "Plant"
 local dest=folder(kind)
 for row in rows:gmatch("[^;]+") do local v={} for x in row:gmatch("[^,]+") do v[#v+1]=tonumber(x) end
  local x,z,yaw=v[1],v[2],v[3] local s,y,sink
  if full then y=v[4] s=Vector3.new(v[5],v[6],v[7])/100 sink=v[8] else s=Vector3.one*v[4]/100 sink=SINK[far and "Tree" or kind] end
  if sink>=0 then local h=workspace:Raycast(Vector3.new(x,200,z),Vector3.new(0,-400,0),rp) local w=workspace:Raycast(Vector3.new(x,200,z),Vector3.new(0,-400,0),rw) if h and w and w.Material==Enum.Material.Water and name~="Reeds" then miss[#miss+1]="WET "..name.." "..x..","..z y=nil elseif h then y=h.Position.Y-sink else miss[#miss+1]=name.." "..x..","..z y=nil end
  elseif sink==-2 then rs.FilterDescendantsInstances={root["Rock faces"]} local h=workspace:Raycast(Vector3.new(x,60,z),Vector3.new(0,-30,0),rs) if h then y=h.Position.Y-0.05 end end
  if y then local cf=CFrame.new(x,y,z)*CFrame.Angles(0,math.rad(yaw),0) local parts=t:GetChildren() local inst
   if #parts==1 then local src=parts[1] inst=src:Clone() inst.Name=name inst.Size=src.Size*s inst.PivotOffset=CFrame.new(-src.Position*s) inst:PivotTo(cf)
   else inst=Instance.new("Model") inst.Name=name for _,src in parts do local p=src:Clone() p.Size=src.Size*s p.CFrame=cf*CFrame.new(src.Position*s) p.Parent=inst end inst.WorldPivot=cf
    if kind=="Rock faces" then inst.ModelStreamingMode=Enum.ModelStreamingMode.Persistent end end
   if kind=="Tree" then CS:AddTag(inst,"Sway") inst:SetAttribute("SwayAngle",1) inst:SetAttribute("SwayRange",160) elseif kind=="Bush" or kind=="Plant" then CS:AddTag(inst,"Sway") end
   inst.Parent=dest made+=1 if made%40==0 then task.wait() end end end end
game:GetService("ChangeHistoryService"):SetWaypoint("C2 nature place: after")
return "placed "..made.."; no ground: "..table.concat(miss," | ")
