-- Meadow chunk terrain, water and ground paint (session H). Python twin: chunkbuild.py, same maths.
-- Run in Edit after 01-data.lua. First run with DRY = true: it computes, compares itself with the Python test points and writes nothing.
local DRY = true
local C = assert(_G.CH, "run 01-data.lua first")
local T = workspace.Terrain
local X0, X1, Z0, Z1 = C.box[1], C.box[2], C.box[3], C.box[4]
local sin, floor, sqrt, max, min, abs = math.sin, math.floor, math.sqrt, math.max, math.min, math.abs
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
-- one column: height, water level (-99 = dry), distances for the paint
local function column(X, Z)
	local H = 3 + 1.7 * sin(X / 61 + Z / 97) + 1.3 * sin(Z / 53 - X / 131) + 0.7 * sin(X / 23 + 1.3) * sin(Z / 29)
	for _, p in C.polys do
		local y, e = p[1], p[2] local w = sm(polysd(X, Z, p[3]) / e + 0.5) local k = abs(y - 3) > 3 and math.clamp(0.25 * (H - 3), -2, 2) or 0
		H = H * (1 - w) + (y + k) * w
	end
	H += 12 * sm((36 - (600 - Z)) / 28.8) + 26 * sm((36 - (Z + 600)) / 28.8) + 20 * sm((36 - (X + 600)) / 28.8) + 12 * sm((36 - (600 - X)) / 28.8)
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
	for _, q in C.bumps do H += q[4] * (1 - sm((dist(X, Z, q) - q[3] * 0.4) / (q[3] * 0.8))) end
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
	return H, (best < 4 and H < L) and L or -99, best, rd, td
end
local function slot(X, Z, H, best, rd, td, slope)
	local a, b, c = noise(X / 15, Z / 15, 20), noise(X / 6.5, Z / 6.5, 30), noise(X / 31, Z / 31, 40)
	local S = a > 0.24 and 31 or a < -0.24 and 30 or 24
	if c < -0.62 and b < 0.3 then S = 26 end
	for _, t in C.trees do if (X - t[1]) ^ 2 + (Z - t[2]) ^ 2 < (t[3] * (0.95 + 0.3 * b)) ^ 2 then S = 25 end end
	if H < -2.5 and a < 0.1 and S == 24 then S = 25 end
	for _, r in C.rings do if dist(X, Z, r) < r[3] + 1 + 2.5 * b then S = a > 0.1 and 23 or 30 end end
	if td < 5.5 + 2 * b or rd < 11 + 2.5 * b then S = 23 end
	for _, p in C.special do if dist(X, Z, p) < p[3] + 3 * b then S = p[4] end end
	if slope > 0.8 then S = 26 end
	if td < 2.8 + 1.1 * b then S = 27 end
	if rd < 6.4 + 2.2 * b then S = 27 end
	if rd < 1.8 + 1.4 * a and b > -0.1 then S = 23 end
	if best < 3.2 + 2.4 * b then S = 28 end
	if slope > 1.25 and best > 6 then S = 29 end
	return S
end
-- compute the whole grid
local G = {} local t0 = os.clock()
for x = X0 + 2, X1 - 2, 4 do
	G[x] = {} for z = Z0 + 2, Z1 - 2, 4 do local h, w, b, r, t = column(x, z) G[x][z] = { h, w, b, r, t } end
	if (x - X0) % 16 == 2 then task.wait() end
end
for x, col in G do for z, g in col do
	local m = 0 for _, o in { { 4, 0 }, { -4, 0 }, { 0, 4 }, { 0, -4 } } do local q = G[x + o[1]] and G[x + o[1]][z + o[2]] if q then m = max(m, abs(q[1] - g[1]) / 4) end end
	g[6] = slot(x, z, g[1], g[3], g[4], g[5], m)
end end
-- compare with Python
local badH, badW, badS, worst = 0, 0, 0, 0
for _, t in C.tests do
	local g = G[t[1]][t[2]] local d = abs(g[1] - t[3]) worst = max(worst, d)
	if d > 0.05 then badH += 1 end if abs(g[2] - t[4]) > 0.05 then badW += 1 end if g[6] ~= t[5] then badS += 1 end
end
local report = string.format("chunk %d: %d test points, height off %d (worst %.3f), water off %d, paint off %d, %.1f s", C.n, #C.tests, badH, worst, badW, badS, os.clock() - t0)
assert(badH == 0 and badW == 0 and badS <= 2, "STOP, not written. " .. report)
_G.CHG = G
if DRY then return "DRY RUN OK, nothing written. " .. report end
-- old ground: heights and paint, for soft edges
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { T } rp.IgnoreWater = true
local OLD = {} for x in G do OLD[x] = {} for z = Z0 + 2, Z1 - 2, 4 do local r = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -400, 0), rp) OLD[x][z] = r and r.Position.Y or G[x][z][1] end end
_G.CHOLD = OLD
local function weight(x, z, best)
	local w = min((z - Z0) / 24, (X1 - x) / 24, (Z1 - z) / 14)
	if C.n == 2 and z < -8 then if x < -192 and not (best < 6 and z < -88) then return 0 end w = min(w, best < 6 and 1 or (x + 192) / 14) else w = min(w, (x - X0) / 12) end
	return sm(w)
end
local Y0, Y1 = -32, 64 local n = 0
for cx = X0, X1 - 1, 32 do for cz = Z0, Z1 - 1, 128 do
	local x1, z1 = min(cx + 32, X1), min(cz + 128, Z1) local reg = Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(x1, Y1, z1))
	local v = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" }) local s = v.Size
	for i = 1, s.X do local x = cx + 4 * i - 2 for k = 1, s.Z do
		local z = cz + 4 * k - 2 local g = G[x][z] local w = weight(x, z, g[3])
		if w > 0.02 then
			local h = mix(OLD[x][z], g[1], w) local S = g[6]
			if w < 0.5 + 0.35 * noise(x / 6.5, z / 6.5, 30) then for j = s.Y, 1, -1 do if v.SolidOccupancy[i][j][k] > 0.05 then S = v.SolidMaterialIndex[i][j][k] break end end end
			for j = 1, s.Y do
				local y = Y0 + 4 * j - 4 local o = math.clamp((h - 2 - y) / 4, 0, 1)                 -- the drawn surface sits 2 above the written height
				v.SolidOccupancy[i][j][k] = o v.SolidMaterialIndex[i][j][k] = o > 0 and S or 0
				v.LiquidOccupancy[i][j][k] = (g[2] > -90 and o < 1 and h < g[2]) and math.clamp((g[2] - y) / 4, 0, 1) or 0                 -- water is drawn exactly at the written height (measured 2026-12-24)
			end n += 1
		end
	end end
	T:WriteVoxelChannels(reg, 4, { SolidMaterialIndex = v.SolidMaterialIndex, SolidOccupancy = v.SolidOccupancy, LiquidOccupancy = v.LiquidOccupancy }) task.wait()
end end
return "WRITTEN " .. n .. " columns. " .. report
