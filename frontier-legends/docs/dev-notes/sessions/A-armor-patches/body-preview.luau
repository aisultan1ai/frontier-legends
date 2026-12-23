-- Standard body preview (A, 2026-12-23). For whoever renders the default body: run in Studio with the command bar or
-- execute_luau in the PLAY Server context (Players:CreateHumanoidModelFromDescription is server-only). It spawns a
-- dummy in the default look next to the first player and prints its measurements. Nothing is saved: the dummy goes
-- away when Play stops. For a live player, CharacterService:DescribeBody(player) gives the same numbers.
local Players = game:GetService("Players")
local desc = Instance.new("HumanoidDescription")
desc.HeightScale, desc.WidthScale, desc.DepthScale = 1.05, 1.05, 1.0
desc.HeadScale, desc.BodyTypeScale, desc.ProportionScale = 1.0, 0.3, 0
local skin = Color3.fromRGB(204, 150, 112)
desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
desc.TorsoColor = Color3.fromRGB(214, 200, 172)
desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(112, 84, 60), Color3.fromRGB(112, 84, 60)
local dummy = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
dummy.Name = "StandardBodyPreview"
local player = Players:GetPlayers()[1]
local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
dummy:PivotTo((root and root.CFrame or CFrame.new(0, 10, 0)) * CFrame.new(0, 0, -6) * CFrame.Angles(0, math.pi, 0))
dummy.Parent = workspace
local lines = { ("Height %.2f  HipHeight %.2f"):format(dummy:GetExtentsSize().Y, dummy.Humanoid.HipHeight) }
for _, part in dummy:GetChildren() do
	if part:IsA("BasePart") then
		table.insert(lines, ("%s %.2f x %.2f x %.2f"):format(part.Name, part.Size.X, part.Size.Y, part.Size.Z))
	end
end
print(table.concat(lines, "\n"))
