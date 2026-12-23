-- After terrain.lua, for every narrow brook and every ford of a chunk (session H, learned on chunk 2, 2026-12-24).
-- Roblox hides water when the ground mesh swallows it: a brook must be at least 3 cells (12 studs) wide, and its cell from -4 to 0 must hold no ground at all.
-- So fords are 2.5 studs deep, not 1.3: flat bed drawn at -2.0, water at 0.6. Set the box, then run in Edit.
local X0, X1, Z0, Z1 = -208, -144, 128, 268          -- multiples of 4
local T, G = workspace.Terrain, assert(_G.CHG, "run terrain.lua first")
game:GetService("ChangeHistoryService"):SetWaypoint("H fords")
local reg = Region3.new(Vector3.new(X0, -8, Z0), Vector3.new(X1, 8, Z1)) local v = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" }) local s = v.Size
for i = 1, s.X do local x = X0 + 4 * i - 2 for k = 1, s.Z do local z = Z0 + 4 * k - 2 local g = G[x] and G[x][z]
	if g and g[3] < 7 then
		if g[3] < 2.9 then
			local floor = (g[4] > 11 and g[3] < -1) and 0.75 or 1                 -- deeper middle, but never where a ride crosses
			for j = 1, s.Y do local y = -8 + 4 * (j - 1) local sol = y < -4 and floor or 0 v.SolidOccupancy[i][j][k] = sol v.SolidMaterialIndex[i][j][k] = sol > 0 and 28 or 0 v.LiquidOccupancy[i][j][k] = (y < 0 and sol < 1) and 1 or y == 0 and 0.15 or 0 end
		else local d = math.max(math.min(g[1], 3), 1.5 + (g[3] - 2.9) * 0.35)
			for j = 1, s.Y do local y = -8 + 4 * (j - 1) local sol = math.clamp((d - 2 - y) / 4, 0, 1) local m = v.SolidMaterialIndex[i][j][k] v.SolidOccupancy[i][j][k] = sol v.SolidMaterialIndex[i][j][k] = sol > 0 and (g[4] < 7 and 27 or g[3] < 4.8 and 28 or m > 0 and m or 24) or 0 v.LiquidOccupancy[i][j][k] = 0 end
		end
	end
end end
T:WriteVoxelChannels(reg, 4, { SolidMaterialIndex = v.SolidMaterialIndex, SolidOccupancy = v.SolidOccupancy, LiquidOccupancy = v.LiquidOccupancy })
