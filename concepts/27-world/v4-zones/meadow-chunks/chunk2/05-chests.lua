-- Chunk 2, step 6b: world chests 1-5 for session I. Runs only when the chest model is in the assets, and places prop and marker together. Numbers never change.
local Map, SS = workspace.Map, game.ServerStorage
local src = SS.Assets:FindFirstChild("WorldChest", true)
assert(src, "No WorldChest model in the assets yet: nothing placed, so no prompt can appear.")
game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 chests: before")
local rp = RaycastParams.new() rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { workspace.Terrain } rp.IgnoreWater = true
local function gy(x, z) local r = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -400, 0), rp) return r and r.Position.Y or 0 end
local G = Map:FindFirstChild("Games") or Instance.new("Folder") G.Name = "Games" G.Parent = Map
local F = G:FindFirstChild("meadow_chests") or Instance.new("Folder") F.Name = "meadow_chests" F.Parent = G
local function mark(n, cf) local p = Instance.new("Part") p.Name = n p.Anchored = true p.CanCollide = false p.CanTouch = false p.CanQuery = false p.CastShadow = false p.Transparency = 1 p.Size = Vector3.new(1, 1, 1) p.CFrame = cf p.Parent = F return p end
local out = {}
for _, c in { { 1, 52, 189, -120 }, { 2, 77, 10, 40 }, { 3, 122, -48, -150 }, { 4, 34, 565, 20 }, { 5, 127, 525, 130 } } do
	local n, x, z, yaw = c[1], c[2], c[3], c[4]
	if not F:FindFirstChild("Chest_" .. n) then
		local cf = CFrame.new(x, gy(x, z), z) * CFrame.Angles(0, math.rad(yaw), 0)
		local m = src:Clone() m.Name = "WorldChest_" .. n m:PivotTo(cf) m.Parent = F
		mark("Chest_" .. n, cf * CFrame.new(0, 1.5, -2)) table.insert(out, "Chest_" .. n .. " " .. tostring(cf.Position))
	end
end
if not F:FindFirstChild("Root") then local r = mark("Root", CFrame.new(-48, gy(-48, 314) + 1, 314)) r:SetAttribute("GameId", "meadow_chests") r:SetAttribute("Radius", 8) r:AddTag("MiniGame") end
game:GetService("ChangeHistoryService"):SetWaypoint("H chunk 2 chests: after")
return table.concat(out, "\n")
