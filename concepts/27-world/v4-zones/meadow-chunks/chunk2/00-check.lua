-- Chunk 2, before anything: is the Place clean, and does terrain still behave as measured on 2026-12-23 (before Expanded Terrain)?
local CS, T, o = game:GetService("CollectionService"), workspace.Terrain, {}
local WANT = { ZonePortal = 1, ZoneArrival = 3, Waystone = 3, NPC = 1, Shop = 1, ResourceNode = 10, QuestArea = 2, MonsterSpawn = 13, SafeZone = 1, ZoneEventSite = 3, Spin = 1, Ambient = 10, HorizonVfx = 1 }
for t, n in WANT do local c = 0 for _, i in CS:GetTagged(t) do if i:IsDescendantOf(workspace) then c += 1 end end table.insert(o, (c == n and "ok   " or "DIFF ") .. t .. " " .. c .. " (v19: " .. n .. ")") end
table.sort(o)
local parts, scripts = 0, 0 for _, d in workspace:GetDescendants() do if d:IsA("BasePart") then parts += 1 elseif d:IsA("LuaSourceContainer") then scripts += 1 end end
table.insert(o, "parts " .. parts .. " (v19: about 2917), scripts in the map " .. scripts .. " (0)")
local s = {} for _, c in game.ServerStorage:GetChildren() do table.insert(s, c.Name) end table.insert(o, "ServerStorage: " .. table.concat(s, ", "))
local slots = {} for i = 23, 31 do table.insert(slots, i .. "=" .. tostring(T:GetMaterialSlot(i))) end table.insert(o, "ground slots " .. table.concat(slots, " "))
-- terrain rule: surface = written height + 2. Measured on a throwaway strip far outside the map, then removed.
local base = Vector3.new(1400, 0, 1400) local reg = Region3.new(base, base + Vector3.new(96, 32, 16)) local v = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy" }) local z = v.Size
local function fill(f) for i = 1, z.X do for j = 1, z.Y do for k = 1, z.Z do local q = f(i, j) v.SolidOccupancy[i][j][k] = q v.SolidMaterialIndex[i][j][k] = q > 0 and 24 or 0 end end end T:WriteVoxelChannels(reg, 4, { SolidMaterialIndex = v.SolidMaterialIndex, SolidOccupancy = v.SolidOccupancy }) end
fill(function(i, j) return math.clamp((12 + math.floor((i - 1) / 4) * 0.5 - (j - 1) * 4) / 4, 0, 1) end) task.wait(1)
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { T }
local m = {} for g = 0, 5 do local r = workspace:Raycast(base + Vector3.new(g * 16 + 8, 60, 8), Vector3.new(0, -80, 0), rp) table.insert(m, r and string.format("%+.2f", r.Position.Y - (12 + g * 0.5)) or "none") end
fill(function() return 0 end)
table.insert(o, "surface minus written height: " .. table.concat(m, " ") .. "  (was +2.00; if it differs, change 'h - 2' in terrain.lua; water has no offset)")
return table.concat(o, "\n")
