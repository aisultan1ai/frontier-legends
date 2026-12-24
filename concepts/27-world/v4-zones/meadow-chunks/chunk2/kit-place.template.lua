-- Meadow chunk 2 on nature kit v3 (rows made by place_kit_c2.py). Run 05b, 06, 07, 08, 09 in order, in Edit.
local DATA=[[
@DATA@
]]
local SUM,COUNT=@SUM@,@COUNT@   -- sum of every number and row count, guards against a mistyped row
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
