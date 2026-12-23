-- After building (session K): does the chunk hold together? Reads only. Run in Edit after pieces.lua.
local C, M = assert(_G.KC, "run 02-data.lua first"), assert(_G.KM, "run 05-map-data.lua first")
local G = assert(_G.KCG, "run terrain.lua in this session first") local T, CS, bad, ok = workspace.Terrain, game:GetService("CollectionService"), {}, {}
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { T } rp.IgnoreWater = true
local function gy(x, z) local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -600, 0), rp) return r and r.Position.Y end
-- 1. the ground is where the plan says (gentle places only; a ray on a steep cell can land on either side)
local n, off, worst = 0, 0, 0
for x = C.box[1] + 42, C.box[2] - 42, 28 do for z = C.box[3] + 42, C.box[4] - 42, 28 do
	local g = G[x] and G[x][z] local a, b, c, d = G[x + 4] and G[x + 4][z], G[x - 4] and G[x - 4][z], G[x] and G[x][z + 4], G[x] and G[x][z - 4]
	if g and a and b and c and d and math.max(math.abs(a[1] - g[1]), math.abs(b[1] - g[1]), math.abs(c[1] - g[1]), math.abs(d[1] - g[1])) < 1 then n += 1 local y = gy(x, z) local e = y and math.abs(y - g[1]) or 99 worst = math.max(worst, e) if e > 1 then off += 1 end end
end end
table.insert(off == 0 and ok or bad, string.format("ground: %d of %d gentle points off by more than 1 (worst %.2f)", off, n, worst))
-- 2. every tag is there as often as planned
local want = { ZoneArrival = #M.arrivals, Waystone = #M.waystones, QuestArea = #M.areas, MonsterSpawn = #M.spawns, SafeZone = 1, ZonePortal = 1, Shop = 1, NPC = #M.npc, ResourceNode = #M.nodes }
for t, c in want do local k = 0 for _, i in CS:GetTagged(t) do if i:IsDescendantOf(workspace) then k += 1 end end table.insert(k == c and ok or bad, t .. " " .. k .. " of " .. c) end
-- 3. spawns stand on level ground, away from camp
for _, s in M.spawns do local lo, hi = 999, -999 for a = 0, 330, 30 do local y = gy(s[3] + s[6] * math.cos(math.rad(a)), s[4] + s[6] * math.sin(math.rad(a))) or -500 lo, hi = math.min(lo, y), math.max(hi, y) end if hi - lo > 6 then table.insert(bad, s[1] .. " ring differs by " .. string.format("%.1f", hi - lo)) end end
-- 4. the walls close: a loop round the inside, one ray outward every 12 studs
local wf = workspace.Map.Walls:FindFirstChild(C.name) local wp = RaycastParams.new() wp.FilterType = Enum.RaycastFilterType.Include wp.FilterDescendantsInstances = { wf } local lim = { N = M.walls[1][3], S = M.walls[2][3], W = M.walls[3][2], E = M.walls[4][2] } local holes = 0
local function out(x, z, dx, dz) for _, p in wf:GetChildren() do p.CanQuery = true end local r = workspace:Raycast(Vector3.new(x, 40, z), Vector3.new(dx * 30, 0, dz * 30), wp) for _, p in wf:GetChildren() do p.CanQuery = false end if not r then holes += 1 end end
for x = lim.W + 6, lim.E - 6, 12 do out(x, lim.N + 10, 0, -1) out(x, lim.S - 10, 0, 1) end for z = lim.N + 6, lim.S - 6, 12 do out(lim.W + 10, z, -1, 0) out(lim.E - 10, z, 1, 0) end
table.insert(holes == 0 and ok or bad, "walls: " .. holes .. " holes")
-- 5. no scripts, no prompts placed by hand
local sc = 0 for _, d in workspace:GetDescendants() do if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") then sc += 1 end end table.insert(sc == 0 and ok or bad, "scripts or prompts in the map: " .. sc)
return (#bad == 0 and "ALL GOOD" or "LOOK AT: " .. table.concat(bad, "; ")) .. "\nfine: " .. table.concat(ok, "; ")
