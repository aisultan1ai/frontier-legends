-- Greenhaven landscape: water for the river and lake beds (only needed after the Terrain Editor Import route;
-- the band scripts fill the water themselves). Air -> Water below y 0 inside 64-stud tiles over the beds.
-- Outside the beds the ground never dips below y 0.5, so nothing else floods.
local BOXES = {
	{-880, -164, -816, -100},
	{-816, -164, -752, -100},
	{-880, -100, -816, -36},
	{-816, -100, -752, -36},
	{-816, -36, -752, 28},
	{-752, -36, -688, 28},
	{-752, 28, -688, 92},
	{-688, 28, -624, 92},
	{-688, 92, -624, 156},
	{-624, 92, -560, 156},
	{-624, 156, -560, 220},
	{-560, 156, -496, 220},
	{-560, 220, -496, 284},
	{-496, 220, -432, 284},
	{-560, 284, -496, 348},
	{-496, 284, -432, 348},
	{-496, 348, -432, 412},
	{-496, 412, -432, 476},
	{-432, 412, -368, 476},
	{-48, 412, 16, 476},
	{16, 412, 80, 476},
	{-496, 476, -432, 540},
	{-432, 476, -368, 540},
	{-48, 476, 16, 540},
	{16, 476, 80, 540},
	{80, 476, 144, 540},
	{-560, 540, -496, 604},
	{-496, 540, -432, 604},
	{-432, 540, -368, 604},
	{-48, 540, 16, 604},
	{16, 540, 80, 604},
	{80, 540, 144, 604},
	{-624, 604, -560, 668},
	{-560, 604, -496, 668},
	{-496, 604, -432, 668},
	{16, 604, 80, 668},
	{80, 604, 144, 668},
	{-752, 668, -688, 732},
	{-688, 668, -624, 732},
	{-624, 668, -560, 732},
	{-560, 668, -496, 732},
	{-752, 732, -688, 796},
	{-688, 732, -624, 796}
}
for _, b in BOXES do
	local r = Region3.new(Vector3.new(b[1], -8, b[2]), Vector3.new(b[3], 0, b[4]))
	workspace.Terrain:ReplaceMaterial(r:ExpandToGrid(4), 4, Enum.Material.Air, Enum.Material.Water)
end
print("Greenhaven landscape: water filled in", #BOXES, "tiles")
