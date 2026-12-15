-- Server entry point: require every service, call Init on all of them, then Start (GDD 15.1).
-- A service gets the registry in Init and only talks to other services through their methods.

local Players = game:GetService("Players")

Players.CharacterAutoLoads = false -- characters spawn only after the profile has loaded

local PlaceConfig = require(script.Parent.PlaceConfig)
local ServicesFolder = script.Parent.Services

local registry = {}
for _, name in PlaceConfig.Services do
	registry[name] = require(ServicesFolder:WaitForChild(name))
end

for _, name in PlaceConfig.Services do
	local service = registry[name]
	if service.Init then
		service:Init(registry)
	end
end

for _, name in PlaceConfig.Services do
	local service = registry[name]
	if service.Start then
		task.spawn(service.Start, service)
	end
end

print(("[FRONTIER] %s server started with %d services"):format(PlaceConfig.PlaceName, #PlaceConfig.Services))
