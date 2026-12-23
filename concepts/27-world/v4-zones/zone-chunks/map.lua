-- Travel, camp, quest areas, spawns, resources, walls, hedge, games and chests for one chunk (session K). Run in Edit after terrain.lua, with 05-map-data.lua loaded.
-- Everything is read from data, stands on the ground that is really there, and is replaced as a whole when the script runs again.
-- Rule: nothing gets a tag that would show a prompt unless its visible model exists. What is missing is listed at the end.
local C, M = assert(_G.KC, "run 02-data.lua first"), assert(_G.KM, "run 05-map-data.lua first")
assert(game.PlaceId == C.place or game.PlaceId == 0, "wrong Place: this chunk belongs to " .. C.place)
assert(string.find(workspace:GetAttribute("K_ChunksBuilt") or "", C.name, 1, true), "run terrain.lua for real first")
local CH = game:GetService("ChangeHistoryService") CH:SetWaypoint("K " .. C.name .. " map: before")
local Assets = game.ServerStorage:FindFirstChild("Assets") local Env = Assets and Assets:FindFirstChild("Environment")
local miss, made = {}, {}
local function folder(p, n) local f = p:FindFirstChild(n) if not f then f = Instance.new("Folder") f.Name = n f.Parent = p end return f end
local Map = folder(workspace, "Map")
local function fresh(n) local g = folder(Map, n) local old = g:FindFirstChild(C.name) if old then old:Destroy() end return folder(g, C.name) end
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { workspace.Terrain } rp.IgnoreWater = true
local function gy(x, z) local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -600, 0), rp) return assert(r, "no ground at " .. x .. ", " .. z).Position.Y end
local function find(...) for _, n in { ... } do local t = Env and Env:FindFirstChild(n, true) if t then return t end end return nil end
local function lack(n) miss[n] = (miss[n] or 0) + 1 end
local function count(n) made[n] = (made[n] or 0) + 1 end
local function box(parent, name, pos, size, attrs, tag)
	local p = Instance.new("Part") p.Name = name p.Anchored = true p.CanCollide = false p.CanTouch = false p.CanQuery = false p.CastShadow = false p.Transparency = 1 p.Size = size p.CFrame = CFrame.new(pos)
	for k, v in attrs or {} do p:SetAttribute(k, v) end p.Parent = parent if tag then p:AddTag(tag) count(tag) end return p
end
local function clone(t, parent, x, z, yaw, scale, y)
	local m = t:Clone() m.Parent = parent if scale and scale ~= 1 and m:IsA("Model") then m:ScaleTo(scale) end
	local cf = CFrame.new(x, y or gy(x, z), z) * CFrame.Angles(0, math.rad(yaw or 0), 0) if m:IsA("Model") then m:PivotTo(cf) else m.CFrame = cf end return m
end
-- 1. travel: the way home and the arrival pads, facing into the zone
local tr = fresh("Travel") local px, pz, cx, cz = M.portal[1], M.portal[2], M.portal[3], M.portal[4]
local pt = find(C.base == 4 and "Portal_Forest" or "Portal_Iron")
if pt then
	local out = Vector3.new(px - cx, 0, pz - cz).Unit local p = clone(pt, tr, px, pz) p:PivotTo(CFrame.lookAt(Vector3.new(px, gy(px, pz), pz), Vector3.new(px, gy(px, pz), pz) + out))       -- the hub's convention: the portal looks out of the zone
	p.Name = "Portal_Greenhaven" p:SetAttribute("Place", "Greenhaven") p:SetAttribute("Zone", "Greenhaven") p.ModelStreamingMode = Enum.ModelStreamingMode.Persistent p:AddTag("ZonePortal") count("ZonePortal")
	if not p.PrimaryPart then lack("Portal PrimaryPart (must be PortalSurface)") end
else lack("portal model") end
for _, a in M.arrivals do local y = gy(a[3], a[4]) local p = box(tr, a[1], Vector3.new(a[3], y + 0.5, a[4]), Vector3.new(6, 1, 6), { From = a[2] }, "ZoneArrival") p.CFrame = CFrame.lookAt(p.Position, Vector3.new(cx, y + 0.5, cz)) end
-- 2. camp
local ca = fresh("Camp") local s = M.safe
box(ca, "SafeZone_Camp", Vector3.new(s[1], gy(cx, cz) + 18, s[2]), Vector3.new(s[3], 44, s[4]), nil, "SafeZone")
local cart = find("Cart", "PeddlerCart") if cart then clone(cart, ca, M.shop[1], M.shop[2], 25).Name = "PeddlerCart" box(ca, "ShopCounter", Vector3.new(M.shop[1], gy(M.shop[1], M.shop[2]) + 3, M.shop[2]), Vector3.new(5, 4, 5), { ShopId = "general" }, "Shop") else lack("peddler's cart") end
local fire = find("Campfire") if fire then clone(fire, ca, cx, cz).Name = "Campfire" else lack("campfire") end
for _, n in M.npc do
	local rig = game.ServerStorage:FindFirstChild("K_NPC_" .. n[1])                         -- the dressed character from Greenhaven's archive, copied here by hand first
	if rig then local m = clone(rig, ca, n[2], n[3]) m:PivotTo(CFrame.lookAt(m:GetPivot().Position, Vector3.new(cx, m:GetPivot().Position.Y, cz))) m.Name = "NPC_" .. n[1] local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart root:SetAttribute("NpcId", n[1]) root:AddTag("NPC") count("NPC") else lack("character K_NPC_" .. n[1]) end
end
-- 3. Waystones
local wf, ws = fresh("Waystones"), find("Waystone")
for _, w in M.waystones do
	if ws then local m = clone(ws, wf, w[2], w[3], w[4]) m.Name = "Waystone_" .. w[1] local b = m:FindFirstChild("WaystoneBase", true) or m.PrimaryPart b:SetAttribute("WaystoneId", w[1]) if not b:HasTag("Waystone") then b:AddTag("Waystone") end count("Waystone")
		if not b:FindFirstChild("Arrival") then local at = Instance.new("Attachment") at.Name = "Arrival" at.Parent = b at.WorldPosition = (m:GetPivot() * CFrame.new(0, 3, -12)).Position end
	else lack("Waystone model") end
end
-- 4. quest areas and spawns
local qa = fresh("QuestAreas") for _, a in M.areas do box(qa, a[1], Vector3.new(a[2], gy(a[2], a[3]) + a[5] / 2 - 4, a[3]), Vector3.new(a[4] * 2, a[5], a[4] * 2), { AreaId = a[1] }, "QuestArea") end
local sp = fresh("Spawns") for _, q in M.spawns do box(sp, q[1], Vector3.new(q[3], gy(q[3], q[4]) + 1, q[4]), Vector3.new(2, 1, 2), { MonsterId = q[2], Count = q[5], Radius = q[6], LevelMin = q[7], LevelMax = q[8], RespawnTime = q[9] }, "MonsterSpawn") end
-- 5. herbs, wood, ore
local LOOK = { herb_healing = { "HerbVisual", "HerbPlant", "Herb" }, wood_oak = { "OakA", "OakB", "OakM" }, ore_iron = { "OreIron", "IronOre" }, ore_silver = { "OreSilver", "SilverOre" }, crystal_mana = { "ManaCrystal", "CrystalMana" } }
local nf = fresh("Resources") for i, n in M.nodes do
	local t = find(table.unpack(LOOK[n[1]])) if t then local m = clone(t, nf, n[2], n[3], i * 77) m.Name = "Node_" .. i .. "_" .. n[1]
		local wood = n[1] == "wood_oak" local p = box(nf, "NodeSpot_" .. i, Vector3.new(n[2], gy(n[2], n[3]) + 2, n[3]), wood and Vector3.new(3, 8, 3) or Vector3.new(3, 4, 3), { ResourceId = n[1] }, "ResourceNode") p.CanCollide = wood
	else lack("model for " .. n[1]) end end
-- 6. walls: outer edges stay, Phase walls go when the next chunk is built; the hedge stands in front of them
local wa = fresh("Walls") for _, w in M.walls do
	local a, b = Vector3.new(w[2], 60, w[3]), Vector3.new(w[4], 60, w[5]) local p = box(wa, w[1], (a + b) / 2, Vector3.new(2, 200, (a - b).Magnitude + 2)) p.CanCollide = true p.CFrame = CFrame.lookAt((a + b) / 2, b) count("wall")
end
local th, hf = find("ThornWall", "GuardianThornWall"), fresh("SeamHedge") for _, h in M.hedge do if th then local m = clone(th, hf, h[1], h[2], h[3], h[4]) for _, t in m:GetTags() do m:RemoveTag(t) end for _, d in m:GetDescendants() do for _, t in d:GetTags() do d:RemoveTag(t) end end count("hedge") else lack("thorn wall for the hedge") end end
-- 7. small games and chests: invisible points for session I's code, which makes the prompts
local Games = folder(Map, "Games")
local function game_(id, x, z, radius) local old = Games:FindFirstChild(id) if old then old:Destroy() end local f = folder(Games, id) box(f, "Root", Vector3.new(x, gy(x, z) + 1, z), Vector3.new(1, 1, 1), { GameId = id, Radius = radius }, "MiniGame") return f end
for _, g in M.games do local f = game_(g[1], g[2], g[3], g[4]) for _, q in g[5] do box(f, q[1], Vector3.new(q[2], gy(q[2], q[3]) + 2, q[3]), Vector3.new(1, 1, 1), q[4]) end end
local ct, cid, cl = find("ZoneChest"), M.chests[1], M.chests[2]
if ct and #cl > 0 then
	local f = Games:FindFirstChild(cid) or game_(cid, cl[1][2], cl[1][3], 8) local cp = fresh("Chests")
	for i, c in cl do local old = f:FindFirstChild(c[1]) if old then old:Destroy() end local y = gy(c[2], c[3]) clone(ct, cp, c[2], c[3], i * 53, 1, y).Name = "Prop_" .. c[1] box(f, c[1], Vector3.new(c[2], y + 2, c[3]), Vector3.new(1, 1, 1)) count("chest") end
elseif #cl > 0 then lack("ZoneChest model (then " .. #cl .. " chests)") end
CH:SetWaypoint("K " .. C.name .. " map: after")
local o = {} for k, n in made do table.insert(o, k .. " " .. n) end table.sort(o) local q = {} for k, n in miss do table.insert(q, k .. (n > 1 and " x" .. n or "")) end table.sort(q)
return "made: " .. table.concat(o, ", ") .. "\nmissing: " .. (#q > 0 and table.concat(q, "; ") or "nothing")
