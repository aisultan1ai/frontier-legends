-- Far ground for the whole zone (session K): the plan's height grid at 20 studs, so the first view has a horizon and the wonder stands on something.
-- Plain shapes, no water, no paths. Later chunks overwrite it piece by piece. Run in Edit after 02-data.lua and BEFORE terrain.lua. Never run it again once a second chunk is built.
local DRY = true
local C = assert(_G.KC, "run 02-data.lua first") local F = assert(_G.KFAR, "run 03-far-data.lua first")
assert(game.PlaceId == C.place or game.PlaceId == 0, "wrong Place: this chunk belongs to " .. C.place)
assert(not workspace:GetAttribute("K_ChunksBuilt") or workspace:GetAttribute("K_ChunksBuilt") == "", "a chunk is already built here; far ground would bury it")
local T = workspace.Terrain local N, ST, O = F.n, F.step, -C.size / 2
local ALPHA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
local VAL = {} for i = 1, 64 do VAL[string.byte(ALPHA, i)] = i - 1 end
local function hAt(i, k) local p = (k * N + i) * 2 + 1 return (VAL[string.byte(F.h, p)] * 64 + VAL[string.byte(F.h, p + 1)]) / 8 - 120 end
local function sAt(i, k) return F.slots[VAL[string.byte(F.s, k * N + i + 1)] + 1] end
local function ground(x, z)
	local u, v = math.clamp((x - O) / ST, 0, N - 1.001), math.clamp((z - O) / ST, 0, N - 1.001) local i, k = math.floor(u), math.floor(v) local a, b = u - i, v - k
	return (hAt(i, k) * (1 - a) + hAt(i + 1, k) * a) * (1 - b) + (hAt(i, k + 1) * (1 - a) + hAt(i + 1, k + 1) * a) * b, sAt(math.floor(u + 0.5), math.floor(v + 0.5))
end
local bad = 0 for _, t in F.tests do local h, s = ground(t[1], t[2]) if math.abs(h - t[3]) > 0.1 or s ~= t[4] then bad += 1 end end
assert(bad == 0, "STOP, nothing written: " .. bad .. " of " .. #F.tests .. " test points differ")
if DRY then return "DRY RUN OK, nothing written. " .. #F.tests .. " test points agree" end
game:GetService("ChangeHistoryService"):SetWaypoint("K far ground: before")
local E = math.ceil(C.size / 2 / 4) * 4 local n, t0 = 0, os.clock()
for cx = -E, E - 4, 64 do for cz = -E, E - 4, 64 do
	local x1, z1 = math.min(cx + 64, E), math.min(cz + 64, E) local nx, nz = (x1 - cx) / 4, (z1 - cz) / 4 local H, S, hi, lo = {}, {}, -999, 999
	for i = 1, nx do H[i], S[i] = {}, {} for k = 1, nz do local h, s = ground(cx + 4 * i - 2, cz + 4 * k - 2) H[i][k], S[i][k] = h - C.lift, s hi, lo = math.max(hi, h), math.min(lo, h) end end
	local Y0, Y1 = math.floor(lo / 4) * 4 - 16, math.ceil(hi / 4) * 4 + 4 local ny = (Y1 - Y0) / 4 local M, Q = {}, {}
	for i = 1, nx do M[i], Q[i] = {}, {} for j = 1, ny do M[i][j], Q[i][j] = {}, {} local y = Y0 + 4 * j - 4 for k = 1, nz do local o = math.clamp((H[i][k] - y) / 4, 0, 1) Q[i][j][k] = o M[i][j][k] = o > 0 and S[i][k] or 0 end end end
	T:WriteVoxelChannels(Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(x1, Y1, z1)), 4, { SolidMaterialIndex = M, SolidOccupancy = Q }) n += nx * nz task.wait()
end end
game:GetService("ChangeHistoryService"):SetWaypoint("K far ground: after")
return string.format("WRITTEN %d columns of far ground, %.0f s", n, os.clock() - t0)
