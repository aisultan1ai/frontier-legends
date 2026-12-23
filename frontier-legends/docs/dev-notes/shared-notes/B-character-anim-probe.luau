-- Client DataModel, during Play: plays each Sword clip on the local character and samples the sword tip in
-- root-local coordinates (x right, y up, z back) at key times. Read-only apart from the local pose.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local character = player.Character
local root = character and character:FindFirstChild("HumanoidRootPart")
local controllers = player.PlayerScripts:FindFirstChild("Client", true) and player.PlayerScripts.Client.Controllers
local Effects = require(controllers.EffectsController)

local sword
for _, d in character:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("WeaponKind") == "Sword" then
		sword = d
	end
end
if not sword then
	return "no sword model on the character"
end
local length = 4.2
local out = {}
local function sample(label)
	local tip = sword:GetPivot() * CFrame.new(0, length, 0)
	local p = root.CFrame:PointToObjectSpace(tip.Position)
	table.insert(out, ("%s tip x=%.1f y=%.1f z=%.1f"):format(label, p.X, p.Y, p.Z))
end
for _, spec in { { "Attack", 1 }, { "Attack", 2 }, { "Attack", 3 }, { "Heavy", 1 } } do
	local start = os.clock()
	Effects:Slash(character, spec[1], spec[2], "Sword")
	for _, at in { 0.15, 0.25, 0.34 } do
		while os.clock() - start < at do
			RunService.PostSimulation:Wait()
		end
		sample(spec[1] .. spec[2] .. " t=" .. at)
	end
	task.wait(0.8)
end
return table.concat(out, "\n")
