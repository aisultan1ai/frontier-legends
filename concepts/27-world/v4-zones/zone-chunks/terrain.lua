-- Terrain, water and ground paint for one zone chunk (session K, after H's terrain.lua). Python twin: chunk_k.py, same maths.
-- Run in Edit after the chunk's 02-data.lua. DRY = true computes, compares itself with the Python test points and writes nothing.
local DRY = true
local C = assert(_G.KC, "run 02-data.lua first")
assert(game.PlaceId == C.place or game.PlaceId == 0, "wrong Place: this chunk belongs to " .. C.place)
local T = workspace.Terrain
local X0, X1, Z0, Z1 = C.box[1], C.box[2], C.box[3], C.box[4]
local sin, floor, sqrt, max, min, abs = math.sin, math.floor, math.sqrt, math.max, math.min, math.abs
local BASE, HF, MAR = C.base, C.size / 2, C.margin
local function sm(t) t = math.clamp(t, 0, 1) return t * t * (3 - 2 * t) end
local function mix(a, b, t) return a + (b - a) * t end
local function hsh(i, k, s) local v = sin(i * 127.1 + k * 311.7 + s * 74.7) * 43758.5453 return v - floor(v) end
local function noise(x, v, s)
	local i, k = floor(x), floor(v) local a, b = x - i, v - k a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
	return mix(mix(hsh(i, k, s), hsh(i + 1, k, s), a), mix(hsh(i, k + 1, s), hsh(i + 1, k + 1, s), a), b) * 2 - 1
end
local function seg(x, z, a, b)
	local dx, dz = b[1] - a[1], b[2] - a[2] local t = math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
	return sqrt((x - a[1] - t * dx) ^ 2 + (z - a[2] - t * dz) ^ 2), t
end
local function dist(x, z, p) return sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2) end
local function polysd(x, z, p)
	local d, c, n = 1e9, false, #p
	for i = 1, n do
		local a, b = p[i], p[i % n + 1] d = min(d, (seg(x, z, a, b)))
		if a[2] ~= b[2] and (a[2] > z) ~= (b[2] > z) and x < (b[1] - a[1]) * (z - a[2]) / (b[2] - a[2]) + a[1] then c = not c end
	end
	return c and d or -d
end
-- one column: height, water level (-99 = dry), distance to water, to rides, to trails
local function column(X, Z)
	local H = BASE + 1.7 * sin(X / 61 + Z / 97) + 1.3 * sin(Z / 53 - X / 131) + 0.7 * sin(X / 23 + 1.3) * sin(Z / 29)
	for _, p in C.polys do
		local y, e = p[1], p[2] local w = sm(polysd(X, Z, p[3]) / e + 0.5) local k = abs(y - BASE) > 3 and math.clamp(0.25 * (H - BASE), -2, 2) or 0
		H = H * (1 - w) + (y + k) * w
	end
	H += C.rim[1] * sm((MAR - (Z + HF)) / (MAR * 0.8)) + C.rim[2] * sm((MAR - (HF - Z)) / (MAR * 0.8)) + C.rim[3] * sm((MAR - (X + HF)) / (MAR * 0.8)) + C.rim[4] * sm((MAR - (HF - X)) / (MAR * 0.8))
	for _, p in C.pads do local w = 1 - sm((dist(X, Z, p) - p[3]) / p[5]) H = H * (1 - w) + p[4] * w end
	local Xw, Zw = X + 3.2 * noise(X / 23, Z / 23, 5), Z + 3.2 * noise(X / 23, Z / 23, 6)
	local bd, by, rd, td = 1e9, 0, 1e9, 1e9
	for _, w in C.ways do
		local road, hw, P = w[1] == 1, w[2], w[3] local x, z = road and X or Xw, road and Z or Zw
		for i = 1, #P - 1 do
			local a, b = P[i], P[i + 1] local d, t = seg(x, z, a, b)
			if road then rd = min(rd, d) else td = min(td, d) end
			d = max(0, d - hw) if d < bd then bd, by = d, a[3] + (b[3] - a[3]) * t end
		end
	end
	if bd < 60 then local w = 1 - sm((bd - 1.5) / (5 + 0.55 * abs(by - H))) H = H * (1 - w) + by * w end
	local calm = min(bd - 1, 99)
	for _, r in C.rings do calm = min(calm, dist(X, Z, r) - r[3]) end
	for _, p in C.pads do calm = min(calm, dist(X, Z, p) - p[3]) end
	H += sm(calm / 9) * (1.1 * noise(X / 17, Z / 17, 1) + 0.6 * noise(X / 8, Z / 8, 2))
	local best, L, dam = 1e9, 0, -99
	for _, s in C.streams do
		local hw, P = s[1], s[2]
		for i = 1, #P - 1 do
			local d, t = seg(Xw, Zw, P[i], P[i + 1]) d -= hw local q = t < 0.5 and P[i][3] or P[i + 1][3]
			if d < best then best, L = d, q end
			if d < 14 then dam = max(dam, q + 1.4 - max(0, d - 8) * 0.6) end
		end
	end
	for _, p in C.ponds do
		local d = dist(X, Z, p) * (1 + 0.12 * noise(X / 11, Z / 11, 3)) - p[3] + 3
		if d < best then best, L = d, p[4] end
		if d < 14 then dam = max(dam, p[4] + 1.4 - max(0, d - 8) * 0.6) end
	end
	local bank, bed = max(H, dam), rd < 9 and L - 1.3 or L - 4.4
	H = best < 4 and (best < 0 and bed or mix(bed, max(bank, L + 0.9), sm(best / 4))) or bank
	for _, q in C.islets do local w = 1 - sm((dist(X, Z, q) - q[3] * 0.6) / (q[3] * 0.8)) H = H * (1 - w) + max(H, q[4]) * w end
	return H, (best < 4 and H < L) and L or -99, best, rd, td
end
local MAIN, LIGHT, LAWN, SUN, DRY_, SHADE = C.tone[1], C.tone[2], C.tone[3], C.tone[4], C.tone[5], C.tone[6]
local function slot(X, Z, H, best, rd, td, slope)
	local a, b, c = noise(X / 15, Z / 15, 20), noise(X / 6.5, Z / 6.5, 30), noise(X / 31, Z / 31, 40)
	local S = a > 0.24 and LIGHT or a < -0.24 and LAWN or MAIN
	if c < -0.62 and b < 0.3 then S = DRY_ end
	for _, t in C.trees do if (X - t[1]) ^ 2 + (Z - t[2]) ^ 2 < (t[3] * (0.95 + 0.3 * b)) ^ 2 then S = SHADE end end
	if H > C.high[1] and Z < C.high[3] then S = a > 0.3 and 41 or C.high[2] end
	for _, r in C.rings do if dist(X, Z, r) < r[3] + 1 + 2.5 * b then S = a > 0.1 and SUN or LAWN end end
	if td < 5.5 + 2 * b or rd < 11 + 2.5 * b then S = SUN end
	for _, p in C.special do if dist(X, Z, p) < p[3] + 3 * b + 0.2 * p[3] * a then S = p[4] end end
	if slope > 0.8 then S = DRY_ end
	if td < 2.8 + 1.1 * b then S = C.soil end
	if rd < 6.4 + 2.2 * b then S = C.soil end
	if rd < 1.8 + 1.4 * a and b > -0.1 then S = SUN end
	if best < 3.2 + 2.4 * b then S = 28 end
	if slope > 1.25 and best > 6 then S = Z > C.bank and DRY_ or C.rock end
	return S
end
local G = {} local t0 = os.clock()
for x = X0 + 2, X1 - 2, 4 do
	G[x] = {} for z = Z0 + 2, Z1 - 2, 4 do local h, w, b, r, t = column(x, z) G[x][z] = { h, w, b, r, t } end
	if (x - X0) % 16 == 2 then task.wait() end
end
for x, col in G do for z, g in col do
	local m = 0 for _, o in { { 4, 0 }, { -4, 0 }, { 0, 4 }, { 0, -4 } } do local q = G[x + o[1]] and G[x + o[1]][z + o[2]] if q then m = max(m, abs(q[1] - g[1]) / 4) end end
	g[6] = slot(x, z, g[1], g[3], g[4], g[5], m)
end end
local badH, badW, badS, worst = 0, 0, 0, 0
for _, t in C.tests do
	local g = G[t[1]][t[2]] local d = abs(g[1] - t[3]) worst = max(worst, d)
	if d > 0.05 then badH += 1 end if abs(g[2] - t[4]) > 0.05 then badW += 1 end if g[6] ~= t[5] then badS += 1 end
end
local report = string.format("%s: %d test points, height off %d (worst %.3f), water off %d, paint off %d, %.1f s", C.name, #C.tests, badH, worst, badW, badS, os.clock() - t0)
assert(badH == 0 and badW == 0 and badS <= 2, "STOP, nothing written. " .. report)
_G.KCG = G
if DRY then return "DRY RUN OK, nothing written. " .. report end
game:GetService("ChangeHistoryService"):SetWaypoint("K " .. C.name .. " terrain: before")
-- the ground that is there now (far ground or an older chunk), for soft joins on the inner sides
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { T } rp.IgnoreWater = true
local function old(x, z, own) local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -600, 0), rp) return r and r.Position.Y or own end
local SN, SS, SW, SE = C.soft[1], C.soft[2], C.soft[3], C.soft[4]
local function weight(x, z)
	local w = 1 if SN > 0 then w = min(w, (z - Z0) / SN) end if SS > 0 then w = min(w, (Z1 - z) / SS) end if SW > 0 then w = min(w, (x - X0) / SW) end if SE > 0 then w = min(w, (X1 - x) / SE) end return sm(w)
end
local Y0, Y1 = C.Y[1], C.Y[2] local n = 0
for cx = X0, X1 - 1, 32 do for cz = Z0, Z1 - 1, 128 do
	local x1, z1 = min(cx + 32, X1), min(cz + 128, Z1) local reg = Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(x1, Y1, z1))
	local v = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" }) local s = v.Size
	for i = 1, s.X do local x = cx + 4 * i - 2 for k = 1, s.Z do
		local z = cz + 4 * k - 2 local g = G[x][z] local w = weight(x, z)
		-- Water must stay whole at a join, so wet cells and their banks always take the planned height.
		if g[3] < 14 then w = 1 end
		if w > 0.02 then
			local h = w < 1 and mix(old(x, z, g[1]), g[1], w) or g[1] local S = g[6]
			for j = 1, s.Y do
				local y = Y0 + 4 * j - 4 local o = math.clamp((h - C.lift - y) / 4, 0, 1)      -- the drawn surface sits C.lift above the written height
				v.SolidOccupancy[i][j][k] = o v.SolidMaterialIndex[i][j][k] = o > 0 and S or 0
				v.LiquidOccupancy[i][j][k] = (g[2] > -90 and o < 1 and h < g[2]) and math.clamp((g[2] - C.lift - y) / 4, 0, 1) or 0
			end n += 1
		end
	end end
	T:WriteVoxelChannels(reg, 4, { SolidMaterialIndex = v.SolidMaterialIndex, SolidOccupancy = v.SolidOccupancy, LiquidOccupancy = v.LiquidOccupancy }) task.wait()
end end
local done = workspace:GetAttribute("K_ChunksBuilt") or "" if not string.find(done, C.name, 1, true) then workspace:SetAttribute("K_ChunksBuilt", done .. C.name .. " ") end
game:GetService("ChangeHistoryService"):SetWaypoint("K " .. C.name .. " terrain: after")
return "WRITTEN " .. n .. " columns. " .. report
