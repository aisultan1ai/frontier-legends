--!strict
-- Waystones (GDD 2.2, 3.4). A map part tagged Waystone with the string attribute WaystoneId = a key here.
-- Touching or using one activates it for the player; travel between active Waystones is free; you respawn at the
-- last Waystone you activated or used. ws_town is active for everyone from the start.

local Waystones = {
	ws_town = { Name = "Greenhaven Town", Order = 1 },
	ws_forest = { Name = "Forest Edge", Order = 2 },
	ws_cave = { Name = "Iron Cave Entrance", Order = 3 },
}

Waystones.Default = "ws_town"

return Waystones
