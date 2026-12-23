--!strict
-- Waystones (GDD 2.2, 3.4). A map part tagged Waystone with the string attribute WaystoneId = a key here.
-- Touching or using one activates it for the player; travel between active Waystones is free; you respawn at the
-- last Waystone you activated or used. ws_town is active for everyone from the start.
-- Place = the Data/Places key whose map holds the stone (Slice 9; nil = Greenhaven). Travel to a stone in another
-- Place is a teleport (WaystoneService -> TravelService:TeleportToPlace). Zones have one stone per sub-region (owner, 2026-12: big zones); entries are added as each phase is built.

local Waystones = {
	ws_town = { Name = "Greenhaven Town", Order = 1, Place = "Greenhaven" },
	ws_ruins = { Name = "Ancient Ruins", Order = 2, Place = "Greenhaven" }, -- at the South gate, by the dungeon entrance
	ws_meadow = { Name = "Meadow Fields", Order = 3, Place = "MeadowFields" }, -- Portal Green camp
	ws_bowl = { Name = "Slime Bowl", Order = 4, Place = "MeadowFields" }, -- Meadow v3 sub-region B
	ws_farm = { Name = "Brookfarm", Order = 5, Place = "MeadowFields" }, -- Meadow v3 sub-region C, by Farmer Wil's barn
	ws_forest = { Name = "Forest Edge", Order = 6, Place = "WhisperingForest" }, -- Kael's camp
	ws_forest_deep = { Name = "Deep Forest", Order = 7, Place = "WhisperingForest" },
	ws_cave = { Name = "Iron Cave Entrance", Order = 8, Place = "IronHills" }, -- Greta's camp
	ws_hills_pass = { Name = "Hills Pass", Order = 9, Place = "IronHills" },
}

Waystones.Default = "ws_town"

return Waystones
