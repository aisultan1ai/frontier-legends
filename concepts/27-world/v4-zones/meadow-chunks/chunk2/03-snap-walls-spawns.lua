-- Chunk 2, step 3: after the terrain. Kept objects follow the ground, walls open the south, spawns take their planned places. Names, tags and attributes stay.
local ground = assert(_G.CH2KEEP, "run 00-park.lua in this session first") local Map = workspace.Map local out = {}
game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 snap: before")
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { workspace.Terrain } rp.IgnoreWater = true
local function gy(x, z) local r = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -400, 0), rp) return r and r.Position.Y or 0 end
local function move(m, cf) if m:IsA("Model") then m:PivotTo(cf) else m.CFrame = cf end end
local function cfOf(m) return m:IsA("Model") and m:GetPivot() or m.CFrame end
-- 1. planned moves first (old x, z -> new x, z); height above ground is kept by step 2
local MOVES = { Spawn_Slime_Green = { 60, 262 }, Spawn_Slime_West = { -104, 84 }, Spawn_Slime_East = { 22, 48 }, Spawn_Slime_North = { -62, -14 }, Spawn_Slime_Field = { 158, 26 }, Spawn_Rabbit_Green = { -74, 262 } }
for m, old in ground do
	if m.Parent then
		local cf = cfOf(m) local above = cf.Position.Y - old local x, z = cf.X, cf.Z
		if MOVES[m.Name] then x, z = MOVES[m.Name][1], MOVES[m.Name][2] end
		if m:HasTag("ResourceNode") then for _, q in { { -160, 110, -146, 116 }, { -180, 140, -190, 142 }, { -150, 40, -132, 44 } } do if math.abs(x - q[1]) < 3 and math.abs(z - q[2]) < 3 then x, z = q[3], q[4] end end end
		local skip = m:HasTag("SafeZone") or m:HasTag("QuestArea") or m:IsDescendantOf(Map.PhaseWalls) or m:IsDescendantOf(Map.BoundaryWalls)
		local y = gy(x, z) + above
		if not skip and (math.abs(y - cf.Y) > 0.05 or x ~= cf.X or z ~= cf.Z) then
			move(m, CFrame.new(x, y, z) * cf.Rotation) if math.abs(x - cf.X) + math.abs(z - cf.Z) > 1 or math.abs(y - cf.Y) > 2.5 then table.insert(out, string.format("%s (%.0f, %.1f, %.0f) -> (%.0f, %.1f, %.0f)", m.Name, cf.X, cf.Y, cf.Z, x, y, z)) end
		end
	end
end
-- the old south hedge moves with the wall, so the new wall has a visible reason until G's trees stand there
local P = game.ServerStorage:FindFirstChild("H_Chunk2Parked") local F = Map.Dressing:FindFirstChild("South_Hedge_C2") or Instance.new("Folder") F.Name = "South_Hedge_C2" F.Parent = Map.Dressing local nh = 0
if P then for _, m in P:GetChildren() do if m.Name == "Hedgerow" and tostring(m:GetAttribute("H_From")):find("South_Hedge") then local cf = m:GetPivot() m:PivotTo(CFrame.new(cf.X, gy(cf.X, 580) - 0.4, 580) * cf.Rotation) m.Parent = F nh += 1 end end end
table.insert(out, nh .. " hedgerows moved to the new south edge, z 580")
-- 2. new spawns
for _, s in { { "Spawn_Slime_Green", "Spawn_Slime_South", -28, 516, 14 }, { "Spawn_Rabbit_Green", "Spawn_Rabbit_Daisy", 134, 362, 12 } } do
	if not Map.Spawns:FindFirstChild(s[2]) then local c = Map.Spawns[s[1]]:Clone() c.Name = s[2] c:SetAttribute("Radius", s[5]) c.Position = Vector3.new(s[3], gy(s[3], s[4]) + 1, s[4]) c.Parent = Map.Spawns table.insert(out, "new " .. s[2]) end
end
-- 3. walls: the south edge moves from z 420 to z 588 between x -206 and 176
local B = Map.BoundaryWalls local e = B:FindFirstChild("Edge_South")
if e and not B:FindFirstChild("Edge_South_Chunk2") then
	local function wall(n, x0, z0, x1, z1) local w = e:Clone() w.Name = n local a, b = Vector3.new(x0, 35, z0), Vector3.new(x1, 35, z1) w.Size = Vector3.new(2, 90, (a - b).Magnitude + 2) w.CFrame = CFrame.lookAt((a + b) / 2, b) w.Parent = B end
	wall("Edge_South_Chunk2", -206, 588, 176, 588) wall("Edge_South_Link", 176, 588, 176, 420) wall("Edge_South_East", 176, 420, 431, 420) wall("Edge_West_Chunk2", -206, 420, -206, 588) e:Destroy()
	table.insert(out, "south wall moved to z 588 (x -206 to 176)")
end
game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 snap: after")
return table.concat(out, "\n")
