-- Client entry point: require every controller, Init all, then Start (GDD 15.2).

local ControllersFolder = script.Parent:WaitForChild("Controllers")

local ORDER = {
	"StateController",
	"InputController",
	"EffectsController",
	"CombatController",
	"InteractionController",
	"UIController",
}

local registry = {}
for _, name in ORDER do
	registry[name] = require(ControllersFolder:WaitForChild(name))
end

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
