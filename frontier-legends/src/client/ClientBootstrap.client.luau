-- Client entry point: require every controller, Init all, then Start (GDD 15.2).

local ControllersFolder = script.Parent:WaitForChild("Controllers")

local ORDER = {
	"StateController",
	"InputController",
	"EffectsController",
	"MonsterAnimator",
	"CombatController",
	"InteractionController",
	"ActivityController", -- small games (session I); optional
	"MountController", -- the mount (session I); optional
	"PartyController", -- Slice 6 (session I); optional until it lands
	"SocialController", -- Slice 8 (session J): trade, guild, player menu, social chat; optional until it lands
	"UIController",
	"FirstPersonController",
}

-- Controllers that may not exist yet: skipped (not waited for) when missing.
local OPTIONAL = {
	PartyController = true,
	SocialController = true,
	ActivityController = true,
	MountController = true,
}

local registry = {}
local present = {}
for _, name in ORDER do
	local module = if OPTIONAL[name] then ControllersFolder:FindFirstChild(name) else ControllersFolder:WaitForChild(name)
	if module then
		registry[name] = require(module)
		table.insert(present, name)
	end
end
ORDER = present

for _, name in ORDER do
	local controller = registry[name]
	if controller.Init then
		controller:Init(registry)
	end
end

for _, name in ORDER do
	local controller = registry[name]
	if controller.Start then
		task.spawn(controller.Start, controller)
	end
end
