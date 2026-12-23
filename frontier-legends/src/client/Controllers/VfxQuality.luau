-- Scenery VFX quality tier (PortalVfx, HorizonVfx): "High" | "Med" | "Low", from the device and the player's Roblox
-- graphics quality. No profile field: touch devices are Low; otherwise Automatic or quality 6+ is High, 3-5 Med,
-- 1-2 Low. VfxQuality.Changed fires (tier) when the player moves the graphics slider across a tier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("Signal"))

local VfxQuality = {}
VfxQuality.Changed = Signal.new()

local gameSettings: any = nil
pcall(function()
	gameSettings = UserSettings():GetService("UserGameSettings")
end)

local function compute(): string
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Low"
	end
	local level = 0
	if gameSettings then
		pcall(function()
			level = gameSettings.SavedQualityLevel.Value -- Automatic = 0, QualityLevel1..10 = 1..10
		end)
	end
	if level == 0 or level >= 6 then
		return "High"
	elseif level >= 3 then
		return "Med"
	end
	return "Low"
end

local current = compute()

if gameSettings then
	pcall(function()
		gameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(function()
			local tier = compute()
			if tier ~= current then
				current = tier
				VfxQuality.Changed:Fire(tier)
			end
		end)
	end)
end

function VfxQuality.tier(): string
	return current
end

-- Picks the value for the current tier: VfxQuality.pick(high, med, low).
function VfxQuality.pick<T>(high: T, med: T, low: T): T
	if current == "High" then
		return high
	elseif current == "Med" then
		return med
	end
	return low
end

-- Animation loop rate for the tier (Hz).
function VfxQuality.rate(): number
	return VfxQuality.pick(30, 15, 10)
end

return VfxQuality
