-- Run in Edit, in number order (later steps refine earlier ones; state lives in _G.SL / _G.SF).
game:GetService("ChangeHistoryService"):SetWaypoint("H slice park: before")
_G.H_ping=(_G.H_ping or 0)+1
local SS=game.ServerStorage
local P=SS:FindFirstChild("H_SliceParked") or Instance.new("Folder"); P.Name="H_SliceParked"; P.Parent=SS
local D=workspace.Map.Dressing local n={}
local function park(m) m:SetAttribute("H_From",m.Parent:GetFullName()); n[m.Name]=(n[m.Name] or 0)+1; m.Parent=P end
if D.Closures:FindFirstChild("Rockslide") then park(D.Closures.Rockslide) end
for _,m in D.EdgeBarriers:GetDescendants() do if m:IsA("Model") and m.Parent and not m.Parent:IsA("Model") then local p=m:GetPivot().Position
 if p.X<-190 and p.Z>-118 and p.Z<8 then park(m) end end end
for _,m in D:GetDescendants() do if m:IsA("Model") and m.Parent and not m.Parent:IsA("Model") and not m:IsDescendantOf(P) then local p=m:GetPivot().Position if m.Name~="Horizon" and p.X<-186 and p.X>-424 and p.Z>-236 and p.Z<44 and not m:IsDescendantOf(D.MeadowHorizon) then n["left:"..m:GetFullName():gsub("Workspace.Map.Dressing.","")..string.format("(%d,%d)",p.X,p.Z)]=1 end end end
local o={"ping ".._G.H_ping} for k,v in n do table.insert(o,k.." "..v) end
-- old trail leftovers from the rockslide: boulders and broken sign outside the model
for _,m in workspace.Map:GetDescendants() do if m.Name=="BrokenSignpost" or m.Name=="TrailBoulder" then table.insert(o,m:GetFullName()) end end
game:GetService("ChangeHistoryService"):SetWaypoint("H slice park: after")
return table.concat(o,"\n")