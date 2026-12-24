-- Chunk 2: props, Wishing Well, Bubble Springs, stone circle stones, world chests 1-5 (Meadow, Edit; saved in v28).
-- Needs the templates from 10-props-import.lua in ServerStorage.NatureKit. Run once: it adds, it does not clean up.
local Map, SS = workspace.Map, game.ServerStorage
local kit, G, park = SS.NatureKit, Map.Games, SS.H_Chunk2Parked
for _, c in Map.Dressing.Props:GetChildren() do
	if c.Name == "StandingStone" or c.Name == "RuneStone" or c.Name == "Signpost" then
		c:SetAttribute("ParkedFrom", "Dressing.Props")
		c.Parent = park
	end
end
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
rp.IgnoreWater = true
local function gy(x, z)
	return workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), rp).Position.Y
end
local function put(name, parent, cf, s, label)
	s = s or Vector3.one
	if typeof(s) == "number" then s = Vector3.one * s end
	local m = Instance.new("Model")
	m.Name = label or name
	for _, q in kit[name]:GetChildren() do
		local p = q:Clone()
		p.Size = q.Size * s
		p.CFrame = cf * CFrame.new(q.Position * s)
		p.Parent = m
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end
local function at(x, z, yaw, dy)
	return CFrame.new(x, gy(x, z) + (dy or 0), z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end
local function mark(f, n, pos, attrs)
	local p = Instance.new("Part")
	p.Name = n
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(pos)
	for k, v in attrs or {} do p:SetAttribute(k, v) end
	p.Parent = f
	return p
end
local function folder(id)
	local f = Instance.new("Folder")
	f.Name = id
	return f
end

-- Stone circle: one stone behind each existing marker, facing the middle.
local sc, mid, kinds = G.stone_circle, Vector3.new(112, 0, 302), { "A", "B", "C", "A", "B", "C", "A" }
for i = 1, 7 do
	local m = sc["Stone_" .. i].Position
	local q = mid + (Vector3.new(m.X, 0, m.Z) - mid).Unit * 12.2
	local y = gy(q.X, q.Z) - 0.4
	put("StandingStone" .. kinds[i], sc, CFrame.lookAt(Vector3.new(q.X, y, q.Z), Vector3.new(mid.X, y, mid.Z)), 1, "Menhir_" .. i)
end

-- Wishing Well
local f = folder("wishing_well")
local w = at(-102, 344, 60)
put("WishingWell", f, w)
f.Parent = G
mark(f, "Water", w.Position + Vector3.new(0, 1.6, 0))
mark(f, "Root", w.Position + Vector3.new(0, 3.5, 0), { GameId = "wishing_well", Radius = 8 }):AddTag("MiniGame")

-- Bubble Springs (mound 1 sits in a hollow: 1.1 higher)
f = folder("bubble_springs")
for i, s in { { 6, -62, 5, 1 }, { -6, -50, 4, -0.1 }, { 20, -52, 4, -0.1 }, { 14, -74, 4, -0.1 } } do
	local k = s[3] * 2 / 7.2
	put("SpringMound", f, at(s[1], s[2], i * 70, s[4]), Vector3.new(k, 0.8, k), "Mound_" .. i)
	mark(f, "Spring_" .. i, Vector3.new(s[1], gy(s[1], s[2]), s[2]), { Size = s[3] })
end
f.Parent = G
mark(f, "Root", Vector3.new(6, gy(6, -62) + 1, -62), { GameId = "bubble_springs", Radius = 22 }):AddTag("MiniGame")

-- World chests 1-5
f = folder("meadow_chests")
for _, c in { { 1, 52, 189, -120 }, { 2, 77, 10, 40 }, { 3, 122, -48, -150 }, { 4, 34, 565, 20 }, { 5, 127, 525, 130 } } do
	local cf = at(c[2], c[3], c[4], -0.05)
	put("WorldChest", f, cf, 1, "WorldChest_" .. c[1])
	mark(f, "Chest_" .. c[1], (cf * CFrame.new(0, 1.5, -2)).Position)
end
f.Parent = G
mark(f, "Root", Vector3.new(-48, gy(-48, 314) + 1, 314), { GameId = "meadow_chests", Radius = 8 }):AddTag("MiniGame")

-- Landmarks
local L = Map.Dressing:FindFirstChild("C2_Props") or folder("C2_Props")
L.Parent = Map.Dressing
put("Signpost", L, at(4, 270, 200))
put("HollowStump", L, at(45, 185, -120, -0.2))
put("BrokenCart", L, at(114, -55, -35, -0.2))
put("MushroomLog", L, at(142, 118, 25, -0.2))
put("MushroomLog", L, at(150, 129, -50, -0.2), 0.8)
put("MushroomLog", L, at(133, 128, 80, -0.2), 0.7)
for i, h in { { -88, 540 }, { -81, 546 }, { -95, 546 }, { -79, 535 }, { -97, 534 }, { -88, 551 } } do
	put("Beehive", L, at(h[1], h[2], i * 55), 0.95 + 0.05 * (i % 3))
end
put("BrokenWallA", L, at(28, 560, 8, -0.3))
put("BrokenWallB", L, at(16, 558, 12, -0.3))
put("BrokenWallA", L, at(4, 555, 190, -0.3))
put("BrokenWallB", L, at(40.5, 560, -6, -0.3))
-- Lily pads in the slice pool
for _, p in { { "A", -303, -70, 20, 0.9 }, { "B", -292, -74, 130, 0.9 }, { "A", -289.5, -82, 250, 0.6 }, { "B", -297, -68.5, 10, 0.6 } } do
	put("LilyPads" .. p[1], L, CFrame.new(p[2], 0.8, p[3]) * CFrame.Angles(0, math.rad(p[4]), 0), p[5])
end
