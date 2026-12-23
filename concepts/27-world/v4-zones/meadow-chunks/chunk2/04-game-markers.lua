-- Chunk 2, step 4: invisible markers for session I's small games. See SMALL-GAMES.md. No prompts, no scripts. Stones stand 12 from the centre; their markers sit at the inner face (10 out, 2.5 up), where the player stands. Lost Lamb is left out until it can walk.
local Map = workspace.Map
game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 games: before")
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { workspace.Terrain } rp.IgnoreWater = true
local function gy(x, z) local r = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -400, 0), rp) return r and r.Position.Y or 0 end
local G = Map:FindFirstChild("Games") or Instance.new("Folder") G.Name = "Games" G.Parent = Map
local out = {}
local function game_(id, x, z, up, radius, points)
	local old = G:FindFirstChild(id) if old then old:Destroy() end
	local f = Instance.new("Folder") f.Name = id
	local function pt(n, px, pz, h, at)
		local p = Instance.new("Part") p.Name = n p.Anchored = true p.CanCollide = false p.CanTouch = false p.CanQuery = false p.CastShadow = false p.Transparency = 1
		p.Size = Vector3.new(1, 1, 1) p.CFrame = CFrame.lookAt(Vector3.new(px, gy(px, pz) + h, pz), Vector3.new(x, gy(px, pz) + h, z - 0.01)) for k, v in at or {} do p:SetAttribute(k, v) end p.Parent = f return p
	end
	local r = pt("Root", x, z, up, { GameId = id, Radius = radius }) for _, q in points do pt(q[1], q[2], q[3], q[4], q[5]) end
	f.Parent = G r:AddTag("MiniGame") table.insert(out, id .. " at " .. tostring(r.Position))
end
game_("stone_circle", 112, 302, 1, 16, { { "Chest", 112, 302, 0 }, { "Stone_1", 112.0, 312.0, 2.5, { Note = 3 } }, { "Stone_2", 106.1, 310.1, 2.5, { Note = 6 } }, { "Stone_3", 102.2, 300.3, 2.5, { Note = 1 } }, { "Stone_4", 105.3, 294.6, 2.5, { Note = 5 } }, { "Stone_5", 114.6, 292.3, 2.5, { Note = 2 } }, { "Stone_6", 119.4, 295.3, 2.5, { Note = 7 } }, { "Stone_7", 121.9, 300.6, 2.5, { Note = 4 } } })
game_("wishing_well", -102, 344, 3.5, 8, { { "Water", -102, 344, 0.5 } })
game_("bubble_springs", 6, -62, 1, 22, { { "Spring_1", 6, -62, 0, { Size = 5 } }, { "Spring_2", -6, -50, 0, { Size = 4 } }, { "Spring_3", 20, -52, 0, { Size = 4 } }, { "Spring_4", 14, -74, 0, { Size = 4 } } })
game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 games: after")
return table.concat(out, "\n")
