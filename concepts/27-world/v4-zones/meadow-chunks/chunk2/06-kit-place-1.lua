-- Meadow chunk 2 on nature kit v3 (rows made by place_kit_c2.py). Run 05b, 06, 07, 08, 09 in order, in Edit.
local DATA=[[
OakM|-177.6,582.6,123,123;-77.4,575.7,81,123;-128.5,562.3,341,109;-54.1,539,230,110;-196.5,552.1,275,125;-6.1,578,157,109;-153.9,548.3,123,110;-53.7,572.1,333,105;-140.6,535.2,357,118;63.5,567.3,190,108;104,557.7,152,103;144.9,575.5,69,123;123.4,561.8,276,115;88.8,568.9,94,107;158.9,550.4,347,113;80.7,585.2,184,110;131.8,548.2,107,104;-62,487.1,354,114;106.4,468.1,110,108;-108,505.2,202,113;91.3,514.5,341,119;-119.7,400.2,218,116;31,316.6,283,109;-138.1,341.8,323,127;63.8,142,170,118;150,292,188,110;-92,124,305,105;-208.3,70.3,240,98;-207.1,312.4,299,114;-207.3,333,295,114;-206.4,410.6,241,106;-209.3,453,28,100;180.7,480,285,105;-210.8,516,279,115;-210,537,332,106;180.5,543,106,113
BirchM|-179.1,566.5,6,87;39.2,580.4,138,95;-37.8,569,354,77;-94.1,556.2,9,84;10.5,548.8,309,76;-100.2,586.4,295,82;12.3,583.2,11,76;-150.4,570.1,336,90;103,586.3,91,77;164.4,578.7,68,89;34.8,469.4,108,78;-97.6,363.3,293,77;47.7,508.1,253,78;133.7,410.2,349,91;-40.1,388.7,58,93;-170.4,384.9,297,88;-200.3,363.8,200,86;-117.8,332.7,71,80;-132.9,315.6,153,81;-140.1,380.8,348,77;-200,285,84,96;60.3,205.8,327,81;-81.6,-48.5,42,87;-3.8,211.6,102,93;158,-30.7,309,79;164.5,60.3,34,85;166,290,83,79;98,337,222,79;-84,366,22,83;-108,286,30,83;46,372,294,75;-209,287.9,89,84;-209,432,311,82;179.5,438,11,84;180,522,197,83;180.2,564,228,81;178.8,585,177,85
OakL|-169.1,534.4,115,103;-186.4,536.3,198,103;-123.6,539.8,162,128;-172.6,550.1,36,121;-140.7,284.3,198,126;-156.4,325.2,332,114;167,-12.6,263,105;133.2,-44.3,117,110;135,530,344,135;-112,306,74,112;178.1,459,221,116;-210.9,474,209,102;-209.2,495,137,108;178.4,501,296,106;-208.5,558,268,107;-210.1,579,32,117
BirchL|75.4,431.5,47,88;-137.5,452.9,49,87;29.9,429.6,261,81;-77.1,433,57,77;83.4,346.9,111,81;-30.9,465.3,289,77;32.8,392.5,208,81;160,306,252,85;70,338,45,76
OakS|80.5,102.9,279,101;144.3,143,27,99;-208.2,116.3,352,98;-208.1,164.9,161,104;-206.7,266.5,52,96;-208.2,358.5,300,99;-207.5,381.1,58,88
BoulderB*|-134,-79.7,18,0,74,90,68,0.72;-145.6,-78.4,129,0,95,116,87,0.92;-90.7,-92.6,282,0,96,117,88,0.93;-122.7,-94.5,142,0,84,102,77,0.81;-135,-61.4,304,0,93,113,85,0.9;-109.7,-46.3,157,0,123,149,112,1.18;17.2,-24,5,0,79,96,72,0.76;46.1,54,64,0,78,94,71,0.75;-145,68.6,53,0,103,125,94,0.99;19.2,-80.4,154,0,134,163,123,1.3;101,83.2,81,0,108,131,99,1.04;-21.8,124.8,156,0,92,112,84,0.89;53.6,98.1,24,0,91,111,83,0.88;-130.4,60,89,0,93,113,85,0.9;14.9,120,91,0,101,122,92,0.97;-71.2,107.9,40,0,80,97,73,0.77;-184,-138,177,0,91,111,83,0.88;-185.5,-108,24,0,82,100,75,0.79
BoulderC*|-90.5,-54.4,36,0,54,97,64,1.24;-91.8,-79.1,35,0,57,103,68,1.32;-103.6,-96.4,270,0,75,136,90,1.75;-138.1,74.3,109,0,52,95,63,1.21;-198.1,13.8,62,0,57,103,68,1.32;-169.3,67,46,0,50,91,61,1.17;-191.5,-87,28,0,45,82,55,1.06;-191,-60,26,0,51,92,62,1.19;-194,24,175,0,45,82,55,1.06
BoulderD*|-40.1,-25.7,306,0,47,37,63,0.7;5.1,117.2,340,0,56,45,75,0.83;-89.9,0.9,119,0,58,46,78,0.87;-14.4,182.1,8,0,46,37,62,0.68;-61.9,67,250,0,56,44,75,0.83;11.4,182.8,99,0,54,43,72,0.8;-35.2,200.6,359,0,39,31,53,0.58;-7.8,188.7,175,0,48,38,65,0.71;-139.7,59.9,242,0,42,34,57,0.63
BoulderA*|-167.3,-65.7,339,0,124,140,155,0.65;-198.2,-77.8,277,0,116,131,145,0.61;-181.9,-133,357,0,84,94,104,0.44;-184.5,-113,333,0,84,94,104,0.44;-188.8,-82,235,0,84,94,104,0.44;-189.4,-65,121,0,84,94,104,0.44
CliffWallB*|-190.1,-146,85,0,102,112,91,-1;-191,-117,81,0,100,105,91,-1;-198.6,-66,92,0,86,126,91,-1;-200.1,-13.5,97,0,104,86,91,-1;-199.2,17,96,0,102,121,91,-1;-200,47,96,0,105,94,91,-1
CliffWall*|-189.5,-131,83,0,92,136,84,-1;-196.1,-136,93,8,93,167,84,-1;-199,-79.5,90,0,88,122,84,-1;-197.6,-53.5,94,0,85,118,84,-1;-200.4,2,83,0,97,105,84,-1;-199.6,32,84,0,99,110,84,-1;-209.4,-6,87,8,100,108,103,-1;-207.9,40,96,8,94,187,103,-1
CliffTall*|-196.9,-150,95,8,102,79,79,-1;-197.2,-122.5,98,8,103,84,79,-1;-209.2,9,96,8,97,85,97,-1;-207.6,25,87,8,97,99,97,-1;-209.4,55,94,8,102,97,97,-1
FirM|-207,98.8,223,80;-207.6,191.8,325,89;-206.4,218.6,38,81;-205.9,240.8,294,86
OakL_far|-196.4,597,278,121;-123.7,595.6,148,117;-44.5,597.9,260,113;31.8,596.6,176,114;106.7,598.9,65,111
FirL_far|-186.4,601.4,334,98;-106.5,594.4,43,90;-25.7,594.4,190,92;49,594.4,30,86;122.9,598.4,197,95
BirchL_far|-172.7,596.7,245,86;-94.8,595.2,334,84;-13.6,600,116,83;64.1,598.6,81,79;139.5,601.2,27,83
OakM_far|-150.2,594.7,223,109;-79.5,601.9,61,112;-0.2,595.8,350,99;77.6,595.8,237,119;155.7,600.1,71,102
FirM_far|-134.6,602,216,83;-60.5,594.8,245,94;20.5,594.4,97,90;97.9,598.6,355,97;172.2,596.5,311,88
]]
local SUM,COUNT=108995.95,195   -- sum of every number and row count, guards against a mistyped row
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
