--!strict
-- NPCs of Greenhaven (GDD 10). A map part or Model tagged NPC with the string attribute NpcId = a key here gets a
-- "Talk" prompt (QuestService). Role is shown under the name. Quests name their giver by these ids (Data/Quests).

local Npcs = {
	npc_captain_aldric = { Name = "Captain Aldric", Role = "Training Master", Zone = "Training Ground" },
	npc_elder_maren = { Name = "Elder Maren", Role = "Town Elder", Zone = "Plaza" },
	npc_guildmaster_rhea = { Name = "Guildmaster Rhea", Role = "Adventurers' Guild", Zone = "Guild Hall" },
	npc_smith_borin = { Name = "Borin", Role = "Blacksmith", Zone = "Forge" },
	npc_merchant_lina = { Name = "Lina", Role = "General Store", Zone = "Market" },
	npc_innkeeper_tom = { Name = "Tom", Role = "Innkeeper", Zone = "Tavern" },
	npc_hunter_kael = { Name = "Kael", Role = "Hunter", Zone = "Forest camp" },
	npc_miner_greta = { Name = "Greta", Role = "Miner", Zone = "Iron Cave entrance" },
	-- School trainers, one in each school hall (GDD 2.2 "Дома школ", 3.3)
	trainer_sword = { Name = "Ser Bastian", Role = "Sword & Shield Trainer", Zone = "Hall of the Shield", School = "Sword" },
	trainer_daggers = { Name = "Nyx", Role = "Dual Daggers Trainer", Zone = "Hall of Shadows", School = "Daggers" },
	trainer_bow = { Name = "Ilsa", Role = "Bow Trainer", Zone = "Hall of the Hunt", School = "Bow" },
	trainer_staff = { Name = "Magister Orrin", Role = "Staff Trainer", Zone = "Hall of the Arcane", School = "Staff" },
}

return Npcs
