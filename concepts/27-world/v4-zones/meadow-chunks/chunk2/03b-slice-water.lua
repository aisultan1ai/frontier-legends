-- Chunk 2, step 3b: raise the slice's pool and stream to the designed 0.6. Water is drawn exactly at the written height; the slice was built with 2 too little.
local T = workspace.Terrain local n = 0
game:GetService("ChangeHistoryService"):SetWaypoint("H slice water: before")
for cx = -320, -209, 32 do
	local reg = Region3.new(Vector3.new(cx, -12, -120), Vector3.new(math.min(cx + 32, -208), 8, -52)) local v = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" }) local s = v.Size
	for i = 1, s.X do for k = 1, s.Z do
		local top for j = s.Y, 1, -1 do if v.LiquidOccupancy[i][j][k] > 0 then top = j break end end
		if top then for j = 1, s.Y do local y = -12 + 4 * (j - 1) if j >= top - 1 and v.SolidOccupancy[i][j][k] < 1 then v.LiquidOccupancy[i][j][k] = math.clamp((0.6 - y) / 4, 0, 1) end end n += 1 end
	end end
	T:WriteVoxelChannels(reg, 4, { SolidMaterialIndex = v.SolidMaterialIndex, SolidOccupancy = v.SolidOccupancy, LiquidOccupancy = v.LiquidOccupancy })
end
game:GetService("ChangeHistoryService"):SetWaypoint("H slice water: after")
return n .. " water columns raised to 0.6"
