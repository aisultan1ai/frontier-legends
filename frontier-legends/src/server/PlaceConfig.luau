-- Per-Place settings. Ancient Ruins and later regions get their own copy.

return {
	PlaceName = "Greenhaven",
	-- Init and Start run in this order.
	Services = {
		"PlayerDataService",
		"EconomyService",
		"InventoryService",
		"ProfessionService",
		"MasteryService",
		"CharacterService",
		"CombatService",
		"LootService",
		"MonsterService",
		"GatheringService",
		"ForgeService",
		"ShopService",
		"WaystoneService",
		"LoginRewardService",
		"QuestService",
	},
	-- With no MonsterSpawn markers in the map, spawn a few test monsters near the origin.
	DevSpawnsIfEmpty = true,
}
