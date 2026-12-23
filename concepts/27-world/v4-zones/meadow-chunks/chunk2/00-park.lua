-- Chunk 2, step 0: list what stands in the box, then park the old dressing. DRY = true only lists.
local DRY = true
local X0, X1, Z0, Z1 = -206, 176, -138, 592          -- north strip (z < -138) keeps its thorn line until chunk 5
local CS, SS, Map = game:GetService("CollectionService"), game.ServerStorage, workspace.Map
local KEEP_FOLDERS = { "Camp", "Travel", "Waystones", "Spawns", "QuestAreas", "Herbs", "EventSites", "Brookfarm", "Slice", "PhaseWalls", "BoundaryWalls" }
local KEEP_NAMES = { "Bridge", "StoneBridge", "WashedOutBridge", "StandingStone", "RuneStone", "RuneCircleRing", "SunkenRuinlet", "Ruinlet", "Signpost", "FishingJetty", "PeddlerDecor", "SlimeBurrow", "Waterfall_W", "FloodedFord_LogJam",
	"MarketAwning", "MeadowLampPost", "Planter", "CampFence", "HayBale", "RuinPillar", "FieldWall", "Bench" }
-- hedges along the west wall (x -206) stay until chunks 4 and 6: they are the visible reason for that wall. The sunken ruin stays as one group.
local KEEP_PARENTS = { "SunkenRuin", "West_Hedge", "West_Hedge_Fill", "Crest", "Seams" }
local SKIP = { MeadowHorizon = true }                  -- its pivot is at 0, 0, 0: never move it
local function tagged(m) if #m:GetTags() > 0 then return true end for _, d in m:GetDescendants() do if #d:GetTags() > 0 then return true end end return false end
local keep, park, ground = {}, {}, {}
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { workspace.Terrain } rp.IgnoreWater = true
local function gy(p) local r = workspace:Raycast(Vector3.new(p.X, 250, p.Z), Vector3.new(0, -400, 0), rp) return r and r.Position.Y or p.Y end
for _, m in Map:GetDescendants() do
	if (m:IsA("Model") or m:IsA("BasePart")) and not m:FindFirstAncestorOfClass("Model") then
		local p = m:IsA("Model") and m:GetPivot().Position or m.Position
		if p.X > X0 and p.X < X1 and p.Z > Z0 and p.Z < Z1 and not SKIP[m.Name] then
			local k = tagged(m) or table.find(KEEP_NAMES, m.Name) ~= nil or table.find(KEEP_PARENTS, m.Parent.Name) ~= nil for _, f in KEEP_FOLDERS do if Map:FindFirstChild(f) and m:IsDescendantOf(Map[f]) then k = true end end
			if k then table.insert(keep, m) ground[m] = gy(p) else table.insert(park, m) end
		end
	end
end
_G.CH2KEEP = ground
local function count(t) local c, o = {}, {} for _, m in t do local n = m.Parent.Name .. "/" .. m.Name c[n] = (c[n] or 0) + 1 end for n, v in c do table.insert(o, n .. " x" .. v) end table.sort(o) return table.concat(o, "\n  ") end
if not DRY then
	game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 park: before")
	local P = SS:FindFirstChild("H_Chunk2Parked") or Instance.new("Folder") P.Name = "H_Chunk2Parked" P.Parent = SS
	for _, m in park do m:SetAttribute("H_From", m.Parent:GetFullName()) m.Parent = P end
	game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 park: after")
end
return (DRY and "DRY RUN\n" or "PARKED\n") .. "KEEP " .. #keep .. "\n  " .. count(keep) .. "\nPARK " .. #park .. "\n  " .. count(park)
