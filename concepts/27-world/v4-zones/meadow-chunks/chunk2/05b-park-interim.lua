-- Chunk 2: park what nature kit v3 replaces (C2_Interim, South_Hedge_C2, the old hedge plants on the west edge z > -20). Nothing is deleted; H_From = old parent.
local D=workspace.Map.Dressing local SS=game:GetService("ServerStorage") local CH=game:GetService("ChangeHistoryService") CH:SetWaypoint("C2 park interim: before")
local P=SS:FindFirstChild("H_Chunk2Parked") or Instance.new("Folder") P.Name="H_Chunk2Parked" P.Parent=SS
local n={} local list={}
local function add(m) if #m:GetTags()>0 then n.tagged=(n.tagged or 0)+1 return end for _,d in m:GetDescendants() do if #d:GetTags()>0 then n.tagged=(n.tagged or 0)+1 return end end list[#list+1]=m end
for _,f in {"C2_Interim","South_Hedge_C2"} do local F=D:FindFirstChild(f) if F then for _,m in F:GetChildren() do add(m) end end end
for _,F in {D.EdgeBarriers.West_Hedge,D.EdgeBarriers.West_Hedge.West_Hedge_Fill,D.EdgeBarriers.Crest} do for _,m in F:GetChildren() do if m:IsA("Model") or m:IsA("BasePart") then local p=m:GetPivot().Position if p.X<-190 and p.X>-216 and p.Z>-20 and p.Z<420 then add(m) end end end end
for i,m in list do local k=m.Parent.Name n[k]=(n[k] or 0)+1 m:SetAttribute("H_From",m.Parent:GetFullName()) m.Parent=P if i%80==0 then task.wait() end end
CH:SetWaypoint("C2 park interim: after")
local o={} for k,v in n do o[#o+1]=k.." "..v end return "parked now "..#list..": "..table.concat(o,", ").."; folder holds "..#P:GetChildren()
