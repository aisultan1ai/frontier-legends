-- Meadow slice: two fixes from the block walk test (2026-12-24). Edit, safe to run again.
-- Parts only: do NOT use Terrain:WriteVoxels here, it drops the custom ground materials (the grass turned yellow).
-- 1. Ford: a gravel shelf under the stepping stones (the bed was 4.6 deep there, over Mounts.MaxWade = 3).
-- 2. Viewpoint: two stone steps up to the spur (its edge was a 3-stud step that needed a jump).
local slice = workspace.Map.Slice
local old = slice:FindFirstChild("WalkFixes")
if old then old:Destroy() end
local folder = Instance.new("Folder")
folder.Name = "WalkFixes"

local a, b = Vector3.new(-265.5, 0, -80.4), Vector3.new(-254.5, 0, -73.4)
local mid = (a + b) / 2
local base = CFrame.lookAt(mid, b)
local function shelf(top: number, size: Vector3)
	local p = Instance.new("Part")
	p.Name = "FordShelf"
	p.Anchored = true
	p.CastShadow = false
	p.Material = Enum.Material.Ground
	p.Color = Color3.fromRGB(128, 116, 92)
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = base * CFrame.new(0, top - size.Y / 2, 0)
	p.Parent = folder
end
shelf(-1.5, Vector3.new(13, 3, 18)) -- riders wade about 2 studs
shelf(0, Vector3.new(4.5, 2, 17)) -- under the stones

local stone
for _, d in slice.Nature.Boulders:GetDescendants() do
	if d:IsA("MeshPart") and d.Name == "BoulderD" then stone = d break end
end
local edge = Vector3.new(-305.9, 0, -103.5)
local dir = Vector3.new(7.6, 0, 10.6).Unit
for i, s in { { 1.3, 40.3 }, { 3.9, 39.3 } } do
	local size = Vector3.new(6.5, 3, 3.6)
	local c = edge - dir * s[1] + Vector3.new(0, s[2] - size.Y / 2, 0)
	local p = stone:Clone()
	p.Name = "SpurStep"
	p.Size = size
	p.CFrame = CFrame.lookAt(c, c + dir)
	p.CollisionFidelity = Enum.CollisionFidelity.Box
	p.Parent = folder
end
folder.Parent = slice
return #folder:GetChildren()
