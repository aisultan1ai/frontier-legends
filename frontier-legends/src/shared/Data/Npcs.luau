--!strict
-- NPCs of Greenhaven (GDD 10). A map part or Model tagged NPC with the string attribute NpcId = a key here gets a
-- "Talk" prompt (QuestService). Role is shown under the name. Quests name their giver by these ids (Data/Quests).
-- Place = the Data/Places key of the Place whose map holds the NPC (Slice 9, zones behind portals); nil = Greenhaven.
-- Clients use it to say "Whispering Forest - East gate" when a quest NPC is in another Place.

local Npcs = {
	npc_captain_aldric = {
		Name = "Captain Aldric",
		Role = "Training Master",
		Zone = "Training Ground",
		Place = "Greenhaven",
	},
	npc_elder_maren = { Name = "Elder Maren", Role = "Town Elder", Zone = "Plaza", Place = "Greenhaven" },
	npc_guildmaster_rhea = {
		Name = "Guildmaster Rhea",
		Role = "Adventurers' Guild",
		Zone = "Guild Hall",
		Place = "Greenhaven",
	},
	npc_smith_borin = { Name = "Borin", Role = "Blacksmith", Zone = "Forge", Place = "Greenhaven" },
	npc_merchant_lina = { Name = "Lina", Role = "General Store", Zone = "Market", Place = "Greenhaven" },
	npc_innkeeper_tom = { Name = "Tom", Role = "Innkeeper", Zone = "Tavern", Place = "Greenhaven" },
	-- Greenhaven's stable (H's PetStable building): gives the free first mount quest (q_first_mount).
	npc_stablekeeper_nell = { Name = "Nell", Role = "Stable Keeper", Zone = "Stable", Place = "Greenhaven" },
	npc_hunter_kael = { Name = "Kael", Role = "Hunter", Zone = "Forest camp", Place = "WhisperingForest" },
	npc_miner_greta = { Name = "Greta", Role = "Miner", Zone = "Iron Cave entrance", Place = "IronHills" },
	-- The caravan master on the Traveller Road outside the town wall (new opening, Quests.Switches.NewOpening).
	npc_caravan_hale = { Name = "Hale", Role = "Caravan Master", Zone = "Traveller Road", Place = "Greenhaven" },
	-- Meadow Fields, Brookfarm (v3 sub-region C): stands at the barn door; gives the Brookfarm side quests.
	npc_farmer_wil = { Name = "Farmer Wil", Role = "Farmer", Zone = "Brookfarm", Place = "MeadowFields" },
	-- A dead oak in the deep forest; starts the hidden chain "Сердце леса" (reveal rules: server-data HiddenQuests).
	npc_heartwood = {
		Name = "Withered Heartwood",
		Role = "Ancient oak",
		Zone = "Deep forest",
		Place = "WhisperingForest",
	},
	-- School trainers, one in each school hall (GDD 2.2 "Дома школ", 3.3)
	trainer_sword = {
		Name = "Ser Bastian",
		Role = "Sword & Shield Trainer",
		Zone = "Hall of the Shield",
		School = "Sword",
		Place = "Greenhaven",
	},
	trainer_daggers = {
		Name = "Nyx",
		Role = "Dual Daggers Trainer",
		Zone = "Hall of Shadows",
		School = "Daggers",
		Place = "Greenhaven",
	},
	trainer_bow = {
		Name = "Ilsa",
		Role = "Bow Trainer",
		Zone = "Hall of the Hunt",
		School = "Bow",
		Place = "Greenhaven",
	},
	trainer_staff = {
		Name = "Magister Orrin",
		Role = "Staff Trainer",
		Zone = "Hall of the Arcane",
		School = "Staff",
		Place = "Greenhaven",
	},
}

return Npcs
