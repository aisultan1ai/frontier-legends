-- Before anything (session K): is this the right Place, what is in it, does terrain behave as measured, and which models are still missing?
-- Reads only, except one throwaway terrain strip far outside the map, which it removes. Run in Edit after 02-data.lua, 05-map-data.lua and 06-pieces-data.lua.
local C, M, P = assert(_G.KC, "run 02-data.lua first"), assert(_G.KM, "run 05-map-data.lua first"), assert(_G.KP, "run 06-pieces-data.lua first")
local CS, T, o = game:GetService("CollectionService"), workspace.Terrain, {}
table.insert(o, (game.PlaceId == C.place and "ok   " or "STOP wrong Place: ") .. "PlaceId " .. game.PlaceId .. " (wanted " .. C.place .. ")")
table.insert(o, (game:GetService("RunService"):IsRunning() and "STOP " or "ok   ") .. "Studio is in Edit")
local top = {} for _, c in workspace:GetChildren() do if c ~= T and not c:IsA("Camera") then table.insert(top, c.ClassName .. " " .. c.Name) end end table.insert(o, "Workspace holds: " .. (#top > 0 and table.concat(top, ", ") or "nothing"))
for _, t in { "ZonePortal", "ZoneArrival", "Waystone", "NPC", "Shop", "ResourceNode", "QuestArea", "MonsterSpawn", "SafeZone", "MiniGame" } do
	local n = 0 for _, i in CS:GetTagged(t) do if i:IsDescendantOf(workspace) then n += 1 end end if n > 0 then table.insert(o, "LOOK " .. t .. " already " .. n) end
end
table.insert(o, "chunks built before: " .. tostring(workspace:GetAttribute("K_ChunksBuilt")) .. ", streaming " .. tostring(workspace.StreamingEnabled))
local A = game.ServerStorage:FindFirstChild("Assets") local Env = A and A:FindFirstChild("Environment")
table.insert(o, Env and "ok   ServerStorage.Assets is here" or "STOP no ServerStorage.Assets: insert the Assets Package first")
if Env then
	local miss, have = {}, 0
	for k, list in P do if Env:FindFirstChild(k, true) then have += 1 else table.insert(miss, k .. " x" .. #list) end end table.sort(miss)
	table.insert(o, "models ready " .. have .. ", missing: " .. (#miss > 0 and table.concat(miss, ", ") or "none"))
end
-- rule measured by H: drawn surface = written height + 2
local base = Vector3.new(1600, 0, 1600) local reg = Region3.new(base, base + Vector3.new(96, 32, 16)) local v = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy" }) local z = v.Size
local function fill(f) for i = 1, z.X do for j = 1, z.Y do for k = 1, z.Z do local q = f(i, j) v.SolidOccupancy[i][j][k] = q v.SolidMaterialIndex[i][j][k] = q > 0 and 24 or 0 end end end T:WriteVoxelChannels(reg, 4, { SolidMaterialIndex = v.SolidMaterialIndex, SolidOccupancy = v.SolidOccupancy }) end
fill(function(i, j) return math.clamp((12 + math.floor((i - 1) / 4) * 0.5 - (j - 1) * 4) / 4, 0, 1) end) task.wait(1)
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { T }
local m, sum, cnt = {}, 0, 0 for g = 0, 5 do local r = workspace:Raycast(base + Vector3.new(g * 16 + 8, 60, 8), Vector3.new(0, -80, 0), rp) if r then local d = r.Position.Y - (12 + g * 0.5) sum += d cnt += 1 table.insert(m, string.format("%+.2f", d)) end end
fill(function() return 0 end)
local lift = cnt > 0 and sum / cnt or -99
table.insert(o, (math.abs(lift - C.lift) < 0.15 and "ok   " or "STOP set lift in 02-data.lua: ") .. "surface minus written height " .. table.concat(m, " ") .. " (the scripts expect " .. C.lift .. ")")
return table.concat(o, "\n")
