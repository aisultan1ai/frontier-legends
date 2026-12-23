-- Ground tones for this zone: the Meadow's painted textures in the zone's colours. Slots 23-63 are free for us. Run in Edit; safe to run again.
local MS, T = game:GetService("MaterialService"), workspace.Terrain
local function mv(name, base, tex, studs) local v = MS:FindFirstChild(name) or Instance.new("MaterialVariant") v.Name = name v.BaseMaterial = base v.ColorMap = "rbxassetid://" .. tex v.StudsPerTile = studs v.MaterialPattern = Enum.MaterialPattern.Organic v.Parent = MS end
mv("FL_GroundGrass", Enum.Material.Grass, 103219366624004, 24) mv("FL_GroundLawn", Enum.Material.LeafyGrass, 103219366624004, 24) mv("FL_GroundSoil", Enum.Material.Ground, 76526307257046, 20) mv("FL_GroundRock", Enum.Material.Rock, 80970904371520, 28)
for _, s in {
	{ 23, Enum.Material.LeafyGrass, "FL_GroundLawn", 158, 192, 84 },
	{ 24, Enum.Material.Grass, "FL_GroundGrass", 124, 168, 74 },
	{ 25, Enum.Material.Grass, "FL_GroundGrass", 94, 138, 68 },
	{ 26, Enum.Material.LeafyGrass, "FL_GroundLawn", 178, 186, 98 },
	{ 27, Enum.Material.Ground, "FL_GroundSoil", 206, 172, 118 },
	{ 28, Enum.Material.Ground, "FL_GroundSoil", 230, 208, 156 },
	{ 29, Enum.Material.Rock, "FL_GroundRock", 150, 142, 130 },
	{ 30, Enum.Material.LeafyGrass, "FL_GroundLawn", 126, 172, 76 },
	{ 31, Enum.Material.Grass, "FL_GroundGrass", 154, 186, 84 },
	{ 32, Enum.Material.LeafyGrass, "FL_GroundLawn", 96, 140, 88 },
	{ 34, Enum.Material.Grass, "FL_GroundGrass", 150, 138, 160 },
	{ 35, Enum.Material.LeafyGrass, "FL_GroundLawn", 120, 206, 158 },
	{ 36, Enum.Material.Ground, "FL_GroundSoil", 238, 244, 250 },
	{ 38, Enum.Material.Rock, "FL_GroundRock", 178, 124, 96 },
	{ 39, Enum.Material.Rock, "FL_GroundRock", 128, 140, 158 },
	{ 40, Enum.Material.Rock, "FL_GroundRock", 62, 54, 52 },
	{ 41, Enum.Material.Ground, "FL_GroundSoil", 176, 160, 140 },
} do T:SetMaterialSlot(s[1], s[2], s[3], Color3.fromRGB(s[4], s[5], s[6])) end
return "17 ground tones set"
