--!strict
-- Quest content (GDD 10.1). Designers add rows here, not code: QuestService and the client read this table.
-- Owned by the quest session (exception to the frozen shared files, see docs/CONTRACTS.md "Slice 4").
--
-- Quests[questId] = {
--   Name, Type = "Main" | "Side" | "Daily" | "School" | "Profession" | "Hidden",
--   Giver = npcId (Data/Npcs) or "board" for Daily quests (a part tagged QuestBoard),
--   TurnIn = npcId? (default Giver), Level = min character level, Requires = { questId }? (all completed first),
--   School = "Sword"? (School quests: given by the trainer of that school), Repeatable = true? (Daily repeat per day),
--   Text = { Offer, Progress, Complete } -- short English lines in the voice of Greenhaven,
--   Objectives = { ... } -- any mix of:
--     { Kind = "Kill", Target = monsterId, Count = n, School = "Sword"? } -- School: only kills with that school's
--                                                                        -- weapon in the Primary slot count
--     { Kind = "Gather", Item = itemId, Count = n }    -- gathered after accepting
--     { Kind = "Collect", Item = itemId, Count = n }   -- held at turn-in, then taken
--     { Kind = "Craft", Item = itemId, Count = n }     -- forged or smelted (ingots count) after accepting
--     { Kind = "Skin", Target = monsterId, Count = n }
--     { Kind = "UseItem", Item = itemId, Count = n }
--     { Kind = "Enhance", Level = n }                  -- any weapon at +n or higher
--     { Kind = "Talk", Npc = npcId }                   -- open that NPC's dialog
--     { Kind = "Reach", Area = areaId }                -- a map part tagged QuestArea with attribute AreaId
--     { Kind = "Travel", Waystone = waystoneId }       -- arrive there by Waystone travel
--     { Kind = "Mastery", School = school, Level = n } -- done as soon as true
--     { Kind = "Equip", School = school }              -- Primary weapon of that school
--     { Kind = "DungeonClear", Dungeon = dungeonId, Count = n? } -- Data/Dungeons id; counts when the player opens
--                                                                -- the run's chest (GameEvents "DungeonClear")
--   Rewards = { XP, Gold, Items = { [id] = n }?, Mastery = { School, XP }?, Gems = n? },
-- }
-- Quests.MainOrder = the main chain in order; Quests.DailyPool = Daily quests the board rolls from each UTC day.
-- Quests.Areas = { [areaId] = Data/Places key } for every Reach area (Slice 9, zones behind portals): the QuestArea part
-- with that AreaId lives in that Place's map. The tracker uses it to say "Whispering Forest - East gate".
-- Quest text names the town gate for each zone: North = Meadow Fields, East = Whispering Forest, West = Iron Hills,
-- South = the Ancient Ruins.
--
-- Hidden quests (GDD 10.1): never on the board and never offered as "available".
--   A Hidden quest with no Requires is the first step of a hidden chain. It can't be taken with AcceptQuest: the server
--   starts it when the player talks to its Giver and meets the reveal rules in ServerStorage.Data.HiddenQuests
--   (server-only, so the conditions don't leak; the text here is public on purpose, owner 2026-12-15).
--   A Hidden quest with Requires is offered normally once its Requires are done (the client already hides
--   prerequisite chains). Clients show a Hidden quest without Requires only while it is active or completed.
--
-- XP budget (GDD 3.2): reaching level 10 takes 16 500 XP (Balance.XPToNext). All one-time quests here give 8 150 XP
-- (main 3 020, school 1 100, side 2 880, profession 1 150), about half; dailies add 80-550 XP each on top.
-- Area ids: see Quests.Areas below (which Place's map holds each QuestArea part).

-- The first mount's name in quest texts (I's Data/Mounts.Kinds[Default].Name). Change it here if the animal changes.
local MOUNT = "Woolhorn"

local Quests: { [string]: any } = {
	-- Main chain 1-6 (Training Ground -> town -> forge and meadow -> forest -> Iron Cave -> boar hunt) ---------------

	main_first_steps = {
		Name = "First Steps",
		Type = "Main",
		Giver = "npc_captain_aldric",
		Level = 1,
		Text = {
			Offer = "Fresh off the road, are you? The frontier eats the careless. Knock down three dummies and show me you know which end of a blade to hold.",
			Progress = "The dummies won't fall over by themselves.",
			Complete = "Not bad. Clumsy, but not bad. You might live through your first week.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "training_dummy", Count = 3 },
		},
		Rewards = { XP = 60, Gold = 10 },
	},
	main_elders_welcome = {
		Name = "The Elder's Welcome",
		Type = "Main",
		Giver = "npc_captain_aldric",
		TurnIn = "npc_elder_maren",
		Level = 1,
		Requires = { "main_first_steps" },
		Text = {
			Offer = "Elder Maren keeps the names of everyone who settles in Greenhaven. Go to the plaza and let her write yours down.",
			Progress = "Elder Maren waits on the plaza.",
			Complete = "Welcome, traveller. Greenhaven is small, but it is ours, and now it is yours as well.",
		},
		Objectives = {
			{ Kind = "Talk", Npc = "npc_elder_maren" },
		},
		Rewards = { XP = 60, Gold = 15 },
	},
	main_quenching_gel = {
		Name = "Gel for the Quench",
		Type = "Main",
		Giver = "npc_elder_maren",
		TurnIn = "npc_smith_borin",
		Level = 2,
		Requires = { "main_elders_welcome" },
		Text = {
			Offer = "Borin's forge has gone cold for want of slime gel; he swears it quenches steel better than water. The slimes crowd the Slime Bowl in the Meadow Fields, out through the North gate. Bring him some.",
			Progress = "Slime gel, three handfuls. Borin is not a patient man.",
			Complete = "Ha! Good gel, nice and sticky. Now the fire can sing again. You've done the town a favour.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_meadow" },
			{ Kind = "Kill", Target = "forest_slime", Count = 6 },
			{ Kind = "Collect", Item = "part_slime_gel", Count = 3 },
		},
		Rewards = { XP = 200, Gold = 25, Items = { potion_health_small = 2 } },
	},
	main_wolves_at_the_edge = {
		Name = "Wolves at the Edge",
		Type = "Main",
		Giver = "npc_smith_borin",
		TurnIn = "npc_hunter_kael",
		Level = 4,
		Requires = { "main_quenching_gel" },
		Text = {
			Offer = "Kael the hunter sent word: wolves are hunting in packs in the Whispering Forest, beyond the East gate. Thin them out and find his camp. He'll show you how to take a pelt.",
			Progress = "The packs won't thin themselves. Kael's camp is just past the East gate, at the forest edge.",
			Complete = "Clean work, and a clean cut on that pelt. The forest respects those who take only what they need.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_forest_edge" },
			{ Kind = "Kill", Target = "wild_wolf", Count = 5 },
			{ Kind = "Skin", Target = "wild_wolf", Count = 1 },
		},
		Rewards = { XP = 500, Gold = 40 },
	},
	main_deep_veins = {
		Name = "Deep Veins",
		Type = "Main",
		Giver = "npc_hunter_kael",
		TurnIn = "npc_miner_greta",
		Level = 7,
		Requires = { "main_wolves_at_the_edge" },
		Text = {
			Offer = "Greta and her miners dig at the Iron Cave, out through the West gate in the Iron Hills. She needs a strong arm and sharp eyes. Something down there glows, and the spiders like it.",
			Progress = "Greta's camp is just past the West gate, at the cave mouth. Bring her ore and see the deep tunnels for yourself.",
			Complete = "Iron, and you came back with all your fingers. Here, take these crystals from the deep seam. Mages pay well, and smiths pay better.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_cave_entrance" },
			{ Kind = "Gather", Item = "ore_iron", Count = 6 },
			{ Kind = "Reach", Area = "area_cave_depths" },
		},
		Rewards = { XP = 900, Gold = 50, Items = { crystal_mana = 2 } },
	},
	main_thornback_hunt = {
		Name = "The Thornback Hunt",
		Type = "Main",
		Giver = "npc_miner_greta",
		TurnIn = "npc_elder_maren",
		Level = 8,
		Requires = { "main_deep_veins" },
		Text = {
			Offer = "Thornback boars tore up our ore carts on the forest road. Drive them off deep in the woods past the East gate, then tell the Elder the road is safe.",
			Progress = "Watch for the charge. When a thornback lowers its head, get out of the line.",
			Complete = "The road is open again, thanks to you. Greenhaven is growing, and the old ruins beyond the hills are stirring. We will need you again.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_forest_deep" },
			{ Kind = "Kill", Target = "thornback_boar", Count = 4 },
		},
		Rewards = { XP = 1300, Gold = 75, Items = { stone_enhance_1 = 2 } },
	},

	-- Main chain 7-12 "Echoes of the Ancients" (owner approved 2026-12-16; E-quests.md "Main quests 7-12 design").
	-- The Ancients' old constructs wake; the Ruins Warden; the grey blight. About 28 000 XP, levels 9 to 17.

	main_brood_mother = {
		Name = "The Brood Mother",
		Type = "Main",
		Giver = "npc_elder_maren",
		TurnIn = "npc_miner_greta",
		Level = 9,
		Requires = { "main_thornback_hunt" },
		Text = {
			Offer = "The ground trembles at night, and Greta says the spiders have gone mad. Something big has climbed out of the old nest. See her at the Iron Cave, through the West gate.",
			Progress = "The nest is in the lower tunnels. The brood mother is bigger than the rest, and she does not fight alone.",
			Complete = "She's dead? Then the tunnels are ours again. Those quakes woke her, mark my words. Old things don't stir for nothing.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_spider_nest" },
			{ Kind = "Kill", Target = "ancient_spider", Count = 1 },
			{ Kind = "Kill", Target = "cave_spider", Count = 8 },
		},
		Rewards = { XP = 2200, Gold = 100, Items = { part_spider_silk = 4, crystal_mana = 2 } },
	},
	main_stones_that_walk = {
		Name = "Stones That Walk",
		Type = "Main",
		Giver = "npc_miner_greta",
		TurnIn = "npc_guildmaster_rhea",
		Level = 11,
		Requires = { "main_brood_mother" },
		Text = {
			Offer = "The brood mother wasn't the only thing the shaking woke. Rhea's scouts saw a rock walking in the deep wood past the East gate. A rock! Deal with it before someone gets flattened, then see the Guildmaster.",
			Progress = "The moss golem wanders the deep forest. Stay out of the circle when it slams the ground.",
			Complete = "A golem of moss and old stone, walking on its own. My scouts saw lights beyond the South gate too. Whatever is waking, it starts there.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "moss_golem", Count = 1 },
			{ Kind = "Kill", Target = "thornback_boar", Count = 4 },
		},
		Rewards = { XP = 3000, Gold = 120, Items = { stone_enhance_1 = 2, potion_health_small = 3 } },
	},
	main_gate_of_the_ancients = {
		Name = "Gate of the Ancients",
		Type = "Main",
		Giver = "npc_guildmaster_rhea",
		TurnIn = "trainer_staff",
		Level = 12,
		Requires = { "main_stones_that_walk" },
		Text = {
			Offer = "My scouts saw lights beyond the South gate and bones that walk in the Ruins' first halls. Go down, put eight of them back to rest, and bring Magister Orrin a rubbing of the runes on the walls. He'll want to read them.",
			Progress = "The South gate leads down into the Ancient Ruins. The skeletons wait in the first halls; mind their shields, they block from the front.",
			Complete = "Let me see... this is a warden's oath. Something below the ruins keeps watch, and has for longer than Greenhaven has stood. And the oath is failing.",
		},
		Objectives = {
			-- Slice 9: the Ruins have no overworld approach any more; the skeletons are the dungeon's (owner, 2026-12-16).
			{ Kind = "Kill", Target = "ruin_skeleton", Count = 8 },
			{ Kind = "Talk", Npc = "trainer_staff" },
		},
		Rewards = { XP = 3800, Gold = 150, Items = { potion_xp = 1 } },
	},
	main_into_the_ruins = {
		Name = "Into the Ancient Ruins",
		Type = "Main",
		Giver = "trainer_staff",
		Level = 13,
		Requires = { "main_gate_of_the_ancients" },
		Text = {
			Offer = "The oath binds a guardian in the deep hall. Its watch has turned to madness, and the land shakes with it. Gather friends if you can and go down into the Ruins. Whatever guards the deep hall must be stilled.",
			Progress = "The Ruins open from the South gate. Fight through the halls to the Warden. A party makes it easier, but it can be done alone.",
			Complete = "The Warden is still, and the shaking has stopped. You did what the old guardians could not. Rest, and then come and see me again.",
		},
		Objectives = {
			{ Kind = "DungeonClear", Dungeon = "ancient_ruins", Count = 1 },
		},
		Rewards = { XP = 5000, Gold = 200, Items = { stone_enhance_1 = 3 } },
	},
	main_an_edge_for_old_stone = {
		Name = "An Edge for Old Stone",
		Type = "Main",
		Giver = "trainer_staff",
		TurnIn = "npc_smith_borin",
		Level = 15,
		Requires = { "main_into_the_ruins" },
		Text = {
			Offer = "The Warden fell, but more of these old stones are out there, and steel barely scratches them. Borin swears he can forge an edge that bites old stone. Earn it: hone your weapon and thin the bones that still walk in the Ruins.",
			Progress = "Bring your weapon to +3 at the forge, and put fifteen more skeletons in the Ruins back to rest.",
			Complete = "Now that's a blade that's been used. Here: an old pattern from my grandfather's chest. Ice or fire, it holds an element in the steel. Bring me silver and crystals and I'll forge it.",
		},
		Objectives = {
			{ Kind = "Enhance", Level = 3 },
			{ Kind = "Kill", Target = "ruin_skeleton", Count = 15 },
		},
		-- The one guaranteed Elemental blueprint per character (owner Q5): Main quests complete once. The drop paths and
		-- their pity counters (ElementalPity, RuinsBlueprintPity) are untouched.
		Rewards = { XP = 6000, Gold = 250, Items = { blueprint_elemental = 1 } },
	},
	main_the_grey_blight = {
		Name = "The Grey Blight",
		Type = "Main",
		Giver = "npc_smith_borin",
		TurnIn = "npc_elder_maren",
		Level = 17,
		Requires = { "main_an_edge_for_old_stone" },
		Text = {
			Offer = "The tremors stopped, but Kael says the forest beyond the East gate is going grey. Thorny things, sap like rot. Help him hold the line, then tell the Elder.",
			Progress = "The blight spreads from the deep forest. Cut the thornlings back, and hear what Kael has to say.",
			Complete = "Kael told me. The blight is held, for now. And he told me the old tale too: old Hesk swears the dead oak deep in the wood glows at night. Bah, stories. As for you, the moon roads to the north are closed for now, but not forever. When they open, Greenhaven will send its best.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "blight_thornling", Count = 12 },
			{ Kind = "Talk", Npc = "npc_hunter_kael" },
		},
		Rewards = { XP = 8000, Gold = 300, Items = { stone_enhance_1 = 3 }, Gems = 15 },
	},

	-- School quests: 2 per trainer (GDD 3.3) ---------------------------------------------------------------------------

	school_sword_1 = {
		Name = "Shield and Steel",
		Type = "School",
		School = "Sword",
		Giver = "trainer_sword",
		Level = 1,
		Text = {
			Offer = "A shield is a promise: nothing gets past you. Take a sword from the rack, carry it into a fight, and come back when your arm starts to learn.",
			Progress = "Keep that shield up. Mastery comes from blows given and blows turned aside.",
			Complete = "Your stance is better already. The Hall of the Shield welcomes you.",
		},
		Objectives = {
			{ Kind = "Equip", School = "Sword" },
			{ Kind = "Mastery", School = "Sword", Level = 2 },
		},
		Rewards = { XP = 75, Gold = 15, Items = { potion_health_small = 1 } },
	},
	school_sword_2 = {
		Name = "Hold the Line",
		Type = "School",
		School = "Sword",
		Giver = "trainer_sword",
		Level = 4,
		Requires = { "school_sword_1" },
		Text = {
			Offer = "Wolves test a line for weakness. Meet them with sword and shield, and let them find none.",
			Progress = "Sword in hand, shield on your arm. Wolves only.",
			Complete = "You held. That is all a shield-bearer is ever asked to do.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "wild_wolf", Count = 4, School = "Sword" },
		},
		Rewards = { XP = 225, Gold = 25, Mastery = { School = "Sword", XP = 300 } },
	},
	school_daggers_1 = {
		Name = "Twin Edges",
		Type = "School",
		School = "Daggers",
		Giver = "trainer_daggers",
		Level = 1,
		Text = {
			Offer = "Two blades, no shield, no hesitation. Take a pair from the rack and learn to keep moving.",
			Progress = "Strike, step, strike. Your hands will learn if you let them.",
			Complete = "Quicker. Quieter. You'll do.",
		},
		Objectives = {
			{ Kind = "Equip", School = "Daggers" },
			{ Kind = "Mastery", School = "Daggers", Level = 2 },
		},
		Rewards = { XP = 75, Gold = 15, Items = { potion_health_small = 1 } },
	},
	school_daggers_2 = {
		Name = "Quick and Quiet",
		Type = "School",
		School = "Daggers",
		Giver = "trainer_daggers",
		Level = 2,
		Requires = { "school_daggers_1" },
		Text = {
			Offer = "Slimes are slow. That makes them good practice for finishing a fight before it starts. Daggers only.",
			Progress = "In and out. Don't let the gel stick to your boots.",
			Complete = "Not one wasted cut. The shadows will make room for you.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "forest_slime", Count = 8, School = "Daggers" },
		},
		Rewards = { XP = 175, Gold = 20, Mastery = { School = "Daggers", XP = 300 } },
	},
	school_bow_1 = {
		Name = "Draw and Loose",
		Type = "School",
		School = "Bow",
		Giver = "trainer_bow",
		Level = 1,
		Text = {
			Offer = "Every hunter starts with a bow that's too stiff and a target that won't hold still. Take one from the rack and shoot.",
			Progress = "Breathe out, then loose. Again.",
			Complete = "Your arrows are finding their mark. The Hall of the Hunt has room for you.",
		},
		Objectives = {
			{ Kind = "Equip", School = "Bow" },
			{ Kind = "Mastery", School = "Bow", Level = 2 },
		},
		Rewards = { XP = 75, Gold = 15, Items = { potion_health_small = 1 } },
	},
	school_bow_2 = {
		Name = "Steady Aim",
		Type = "School",
		School = "Bow",
		Giver = "trainer_bow",
		Level = 4,
		Requires = { "school_bow_1" },
		Text = {
			Offer = "A wolf closes thirty paces in a heartbeat. Drop it before it does. Bow only.",
			Progress = "Keep your distance. A good archer is never where the wolf expects.",
			Complete = "Clean shots. The forest will remember the sound of your string.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "wild_wolf", Count = 4, School = "Bow" },
		},
		Rewards = { XP = 225, Gold = 25, Mastery = { School = "Bow", XP = 300 } },
	},
	school_staff_1 = {
		Name = "The First Spark",
		Type = "School",
		School = "Staff",
		Giver = "trainer_staff",
		Level = 1,
		Text = {
			Offer = "Magic is a muscle like any other, only more likely to set your eyebrows alight. Take a staff from the rack and practise.",
			Progress = "Channel, release, recover. Mind your mana.",
			Complete = "The spark has caught. The Hall of the Arcane will teach you to make it burn.",
		},
		Objectives = {
			{ Kind = "Equip", School = "Staff" },
			{ Kind = "Mastery", School = "Staff", Level = 2 },
		},
		Rewards = { XP = 75, Gold = 15, Items = { potion_health_small = 1 } },
	},
	school_staff_2 = {
		Name = "Kindling",
		Type = "School",
		School = "Staff",
		Giver = "trainer_staff",
		Level = 2,
		Requires = { "school_staff_1" },
		Text = {
			Offer = "The slimes in the meadow make patient targets. Burn through them with your staff, and nothing else.",
			Progress = "Staff only. A mage who reaches for a sword has already lost the argument.",
			Complete = "Well cast. I can smell the singed gel from here.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "forest_slime", Count = 8, School = "Staff" },
		},
		Rewards = { XP = 175, Gold = 20, Mastery = { School = "Staff", XP = 300 } },
	},

	-- Side quests from the townsfolk ------------------------------------------------------------------------------------

	side_try_a_tonic = {
		Name = "Try Before You Buy",
		Type = "Side",
		Giver = "npc_merchant_lina",
		Level = 1,
		Text = {
			Offer = "A healing potion is worth nothing in your bag and everything in your belly. Next time you're bruised, drink one. Here, I'll pay you back for it.",
			Progress = "Take a knock, then take a sip.",
			Complete = "See? Good as new. Tell your friends where you buy them.",
		},
		Objectives = {
			{ Kind = "UseItem", Item = "potion_health_small", Count = 1 },
		},
		Rewards = { XP = 40, Gold = 25 },
	},
	side_tonic_for_the_taproom = {
		Name = "A Tonic for the Taproom",
		Type = "Side",
		Giver = "npc_innkeeper_tom",
		Level = 1,
		Text = {
			Offer = "Half my regulars wake up groaning. Healing herbs from the meadow past the North gate make a fine morning tonic. Fetch me five?",
			Progress = "Five herbs, friend. The groaning hasn't stopped.",
			Complete = "Smells like a meadow after rain. Have a bottle on the house.",
		},
		Objectives = {
			{ Kind = "Collect", Item = "herb_healing", Count = 5 },
		},
		Rewards = { XP = 120, Gold = 30, Items = { potion_health_small = 1 } },
	},
	side_sticky_business = {
		Name = "Sticky Business",
		Type = "Side",
		Giver = "npc_merchant_lina",
		Level = 2,
		Text = {
			Offer = "Slime gel seals jars, greases axles, and fetches a fair price from travelling alchemists. Bring me six and I'll pay better than any trader on the road.",
			Progress = "Six gels, please. Mind you don't get them on the counter.",
			Complete = "Lovely and wobbly. Pleasure doing business.",
		},
		Objectives = {
			{ Kind = "Collect", Item = "part_slime_gel", Count = 6 },
		},
		Rewards = { XP = 150, Gold = 35 },
	},
	side_eyes_on_the_frontier = {
		Name = "Eyes on the Frontier",
		Type = "Side",
		Giver = "npc_guildmaster_rhea",
		Level = 3,
		Text = {
			Offer = "The Guild needs adventurers who know the land. Walk down to the Slime Bowl in the Meadow Fields beyond the North gate, then climb the lookout on the north-east wall and look at the roads out of Greenhaven.",
			Progress = "The Slime Bowl first, then the lookout on the north-east wall; the stair is inside the tower. Take your time and look.",
			Complete = "Now you've seen it: four gates, four roads. Meadow, forest, hills, and the Ruins to the south. Welcome to the Guild's map.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_meadow" },
			{ Kind = "Reach", Area = "area_viewpoint" },
		},
		Rewards = { XP = 180, Gold = 20 },
	},
	-- Brookfarm (Meadow Fields, Farmer Wil): zone "magnet" quests (hub-zones consult 5.5; E-quests.md).
	side_wheat_thieves = {
		Name = "Wheat Thieves",
		Type = "Side",
		Giver = "npc_farmer_wil",
		Level = 2,
		Requires = { "main_first_steps" },
		Text = {
			Offer = "Rabbits! Hundreds of them, or it feels like it. They're eating my wheat down to the roots. Chase a few out of the fields, would you?",
			Progress = "The wheat fields east of the barn, and down by the orchard. They're fast, but they're not clever.",
			Complete = "Ha! That'll teach them, for a week at least. Here, you look like you could use these more than I can.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_farm_fields" },
			{ Kind = "Kill", Target = "meadow_rabbit", Count = 8 },
		},
		Rewards = { XP = 160, Gold = 25, Items = { potion_health_small = 2 } },
	},
	side_slimes_in_the_ditch = {
		Name = "Slimes in the Ditch",
		Type = "Side",
		Giver = "npc_farmer_wil",
		Level = 3,
		Requires = { "side_wheat_thieves" },
		Text = {
			Offer = "The slimes have got into the irrigation ditch and they're souring the water. Clear them out, and pick me some healing herb on your way. The cow's been poorly.",
			Progress = "The ditch runs from the barn down toward the Slime Bowl. The herb grows along its banks.",
			Complete = "Clean water and a happy cow. You're welcome at this farm any time. Tell them in town that Wil sent you.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "forest_slime", Count = 6 },
			{ Kind = "Gather", Item = "herb_healing", Count = 4 },
		},
		Rewards = { XP = 220, Gold = 35 },
	},
	-- The free first mount (session I, docs/dev-notes/sessions/I-mount.md). The id is fixed: Data/Mounts.UnlockQuest;
	-- MountService gives the mount on GameEvents "QuestComplete" for it, so no mount is listed in Rewards.
	q_first_mount = {
		Name = "A Ride of Your Own",
		Type = "Side",
		Giver = "npc_stablekeeper_nell",
		Level = 5,
		Requires = { "main_quenching_gel" },
		Text = {
			Offer = "Wolves spooked my herd last night, and my youngest "
				.. MOUNT
				.. " bolted for the Meadow. Wil saw it by his barn. Chase off the wolves and bring healing herbs; it can't resist them.",
			Progress = "Wolves first, then herbs. A scared "
				.. MOUNT
				.. " won't come near you until the field is quiet.",
			Complete = "It followed you all the way home! It's chosen you, then. It's yours. Press the mount button and it comes running.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_farm_fields" },
			{ Kind = "Kill", Target = "wild_wolf", Count = 5 },
			{ Kind = "Gather", Item = "herb_healing", Count = 4 },
		},
		Rewards = { XP = 350, Gold = 20 },
	},
	side_howls_at_night = {
		Name = "Howls at Night",
		Type = "Side",
		Giver = "npc_innkeeper_tom",
		Level = 5,
		Text = {
			Offer = "Nobody sleeps with those wolves howling past the East gate, and folk who don't sleep don't drink. Bad for business. Six fewer wolves, please.",
			Progress = "I can still hear them. Six, I said.",
			Complete = "Quiet as a cellar. First round's on me tonight.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "wild_wolf", Count = 6 },
		},
		Rewards = { XP = 350, Gold = 45 },
	},
	side_furs_for_winter = {
		Name = "Furs for Winter",
		Type = "Side",
		Giver = "npc_merchant_lina",
		Level = 5,
		Text = {
			Offer = "Winter's coming and every settler wants a wolf-fur collar. Kael can show you how to skin a wolf properly. Bring me three good pelts.",
			Progress = "Three pelts, no holes. Kael at the forest camp knows the knife work.",
			Complete = "Thick and warm. These will sell before the first frost.",
		},
		Objectives = {
			{ Kind = "Collect", Item = "part_wolf_pelt", Count = 3 },
		},
		Rewards = { XP = 320, Gold = 60 },
	},
	side_stones_that_remember = {
		Name = "Stones That Remember",
		Type = "Side",
		Giver = "npc_guildmaster_rhea",
		Level = 5,
		Text = {
			Offer = "The old Waystones still answer to those who touch them. Attune the stone at Kael's camp past the East gate, then let it carry you home to Greenhaven.",
			Progress = "Touch the forest Waystone, then use it to travel back to town.",
			Complete = "Feels strange the first time, doesn't it? The stones remember you now.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_forest_edge" },
			{ Kind = "Travel", Waystone = "ws_town" },
		},
		Rewards = { XP = 220, Gold = 30 },
	},
	side_boar_roast = {
		Name = "Boar Roast",
		Type = "Side",
		Giver = "npc_innkeeper_tom",
		Level = 7,
		Text = {
			Offer = "Feast day is coming and I've promised the whole town a roast. Thornback boars live deep in the forest past the East gate. Big, mean, and delicious.",
			Progress = "Three boars. Step aside when they charge; I need you alive to carry the meat.",
			Complete = "Now that's a feast! Your name goes on the tavern wall.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "thornback_boar", Count = 3 },
		},
		Rewards = { XP = 500, Gold = 60 },
	},
	side_a_keener_edge = {
		Name = "A Keener Edge",
		Type = "Side",
		Giver = "npc_guildmaster_rhea",
		Level = 8,
		Requires = { "main_thornback_hunt" },
		Text = {
			Offer = "A Guild blade should be sharper than the rest. Take an Enhancement Stone to Borin's forge and raise your weapon to +1 at least.",
			Progress = "Any weapon, +1 or better. The forge does the work; you bring the stones and the gold.",
			Complete = "I can see the edge from here. Take another stone, for the next time.",
		},
		Objectives = {
			{ Kind = "Enhance", Level = 1 },
		},
		Rewards = { XP = 300, Gold = 0, Items = { stone_enhance_1 = 1 } },
	},
	side_webs_in_the_dark = {
		Name = "Webs in the Dark",
		Type = "Side",
		Giver = "npc_guildmaster_rhea",
		Level = 9,
		Requires = { "main_deep_veins" },
		Text = {
			Offer = "Greta's miners in the Iron Hills won't go past the crystal seam. Cave spiders have webbed the deep tunnels shut. Clear them, and watch for their spit; it slows you down.",
			Progress = "The deep tunnels, six spiders. Keep moving or the webs will hold you.",
			Complete = "The miners are singing again, badly. The Guild owes you.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_cave_depths" },
			{ Kind = "Kill", Target = "cave_spider", Count = 6 },
		},
		Rewards = { XP = 700, Gold = 90 },
	},

	-- Profession quests: 1 per profession (GDD 6) ------------------------------------------------------------------------

	prof_hunter_first_cuts = {
		Name = "First Cuts",
		Type = "Profession",
		Giver = "npc_hunter_kael",
		Level = 4,
		Text = {
			Offer = "A hunter wastes nothing. When a wolf falls, kneel and skin it before the carcass goes cold. Do it three times and you'll have the knack.",
			Progress = "Kneel by the carcass, steady hands. Three pelts.",
			Complete = "Clean cuts. You're a hunter now, not just someone with a weapon.",
		},
		Objectives = {
			{ Kind = "Skin", Target = "wild_wolf", Count = 3 },
		},
		Rewards = { XP = 300, Gold = 30 },
	},
	prof_miner_ore_and_echoes = {
		Name = "Ore and Echoes",
		Type = "Profession",
		Giver = "npc_miner_greta",
		Level = 7,
		Text = {
			Offer = "Listen to the rock. Good iron rings when you strike it. Swing a pick at the cave's iron seams until your ears learn the sound.",
			Progress = "Twelve ore. Strike where it rings.",
			Complete = "You hear it now, don't you? That's a miner's ear. Keep it.",
		},
		Objectives = {
			{ Kind = "Gather", Item = "ore_iron", Count = 12 },
		},
		Rewards = { XP = 450, Gold = 40 },
	},
	prof_smith_hammer_and_anvil = {
		Name = "Hammer and Anvil",
		Type = "Profession",
		Giver = "npc_smith_borin",
		Level = 7,
		Text = {
			Offer = "Every smith starts at the furnace. Smelt five iron ingots at my forge, two ore to the ingot, and keep the fire steady.",
			Progress = "Five ingots. Ore in, iron out. Don't let the fire die.",
			Complete = "Even bars, no slag. Bring me more of these and we'll make a blade together.",
		},
		Objectives = {
			{ Kind = "Craft", Item = "ingot_iron", Count = 5 },
		},
		Rewards = { XP = 400, Gold = 40 },
	},

	-- Daily quests (the board rolls Balance.Quests.DailyCount of these each UTC day) ------------------------------------

	daily_slime_cull = {
		Name = "Slime Cull",
		Type = "Daily",
		Giver = "board",
		Level = 1,
		Text = {
			Offer = "NOTICE: Slimes are spreading across the Meadow Fields (North gate) again. Ten fewer, and the Guild pays.",
			Progress = "Ten slimes. The meadow is waiting.",
			Complete = "Bounty paid. The meadow thanks you.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "forest_slime", Count = 10 },
		},
		Rewards = { XP = 120, Gold = 15 },
	},
	daily_herb_bundle = {
		Name = "Herb Bundle",
		Type = "Daily",
		Giver = "board",
		Level = 1,
		Text = {
			Offer = "WANTED: Fresh healing herbs for the town stores. Pick five from the meadow (North gate).",
			Progress = "Five herbs, picked fresh after you take the notice.",
			Complete = "The stores are stocked. Payment as promised.",
		},
		Objectives = {
			{ Kind = "Gather", Item = "herb_healing", Count = 5 },
		},
		Rewards = { XP = 100, Gold = 15 },
	},
	daily_gel_supply = {
		Name = "Gel Supply",
		Type = "Daily",
		Giver = "board",
		Level = 1,
		Text = {
			Offer = "ORDER: Five jars of slime gel for the forge and the store. Deliver to this board.",
			Progress = "Five slime gel, delivered here.",
			Complete = "Delivered. The forge and the store send their thanks.",
		},
		Objectives = {
			{ Kind = "Collect", Item = "part_slime_gel", Count = 5 },
		},
		Rewards = { XP = 110, Gold = 20 },
	},
	daily_training_drill = {
		Name = "Drill Day",
		Type = "Daily",
		Giver = "board",
		Level = 1,
		Text = {
			Offer = "By order of Captain Aldric: every able hand drills on the Training Ground today. Eight dummies.",
			Progress = "Eight dummies. The Captain is counting.",
			Complete = "Drill complete. The Captain grunts in approval.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "training_dummy", Count = 8 },
		},
		Rewards = { XP = 80, Gold = 10 },
	},
	daily_wolf_watch = {
		Name = "Wolf Watch",
		Type = "Daily",
		Giver = "board",
		Level = 4,
		Text = {
			Offer = "BOUNTY: Wolf packs in the Whispering Forest (East gate). Six pelts' worth of trouble. Payment on return.",
			Progress = "Six wolves at the forest edge.",
			Complete = "Bounty paid. The edge is quieter tonight.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "wild_wolf", Count = 6 },
		},
		Rewards = { XP = 280, Gold = 25 },
	},
	daily_oak_haul = {
		Name = "Oak Haul",
		Type = "Daily",
		Giver = "board",
		Level = 4,
		Text = {
			Offer = "WANTED: Oak from the Whispering Forest (East gate) for new houses. Cut nine logs.",
			Progress = "Nine oak logs, cut after you take the notice.",
			Complete = "Another roof for Greenhaven. Thank you.",
		},
		Objectives = {
			{ Kind = "Gather", Item = "wood_oak", Count = 9 },
		},
		Rewards = { XP = 220, Gold = 20 },
	},
	daily_pelt_order = {
		Name = "Pelt Order",
		Type = "Daily",
		Giver = "board",
		Level = 4,
		Text = {
			Offer = "ORDER from Kael's camp: three wolves skinned, clean cuts only.",
			Progress = "Skin three wolves.",
			Complete = "Kael approves of the work. Payment left at the board.",
		},
		Objectives = {
			{ Kind = "Skin", Target = "wild_wolf", Count = 3 },
		},
		Rewards = { XP = 250, Gold = 25 },
	},
	daily_boar_bounty = {
		Name = "Boar Bounty",
		Type = "Daily",
		Giver = "board",
		Level = 7,
		Text = {
			Offer = "BOUNTY: Thornback boars are charging carts on the forest road (East gate). Four of them.",
			Progress = "Four thornbacks in the deep forest. Sidestep the charge.",
			Complete = "The road is safe for another day. Bounty paid.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "thornback_boar", Count = 4 },
		},
		Rewards = { XP = 450, Gold = 35 },
	},
	daily_iron_quota = {
		Name = "Iron Quota",
		Type = "Daily",
		Giver = "board",
		Level = 7,
		Text = {
			Offer = "ORDER from Greta's camp: the day's quota is ten iron ore. Every hand helps.",
			Progress = "Ten iron ore, mined after you take the notice.",
			Complete = "Quota met. Greta tips her helmet to you.",
		},
		Objectives = {
			{ Kind = "Gather", Item = "ore_iron", Count = 10 },
		},
		Rewards = { XP = 400, Gold = 30 },
	},
	daily_spider_sweep = {
		Name = "Spider Sweep",
		Type = "Daily",
		Giver = "board",
		Level = 8,
		Text = {
			Offer = "BOUNTY: Cave spiders are nesting near the Iron Cave seams (West gate) again. Five of them, and the miners breathe easier.",
			Progress = "Five cave spiders. Mind the webs.",
			Complete = "The tunnels are clear today. Bounty paid.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "cave_spider", Count = 5 },
		},
		Rewards = { XP = 550, Gold = 40 },
	},

	-- Hidden chain "Heart of the Forest" (Serdtse lesa, levels 15-19). Unlocks the Forest Guardian world boss:
	-- Data/WorldBosses.forest_guardian.UnlockQuest = "heart_planting". Revealed at the Withered Heartwood
	-- (server-data HiddenQuests: level 15 and one Ancient Ruins clear). Design: E-quests.md "Serdtse lesa design".
	-- XP: about 20 000 of the 77 000 that levels 15-20 take.

	heart_whispers = {
		Name = "Whispers in the Bark",
		Type = "Hidden",
		Giver = "npc_heartwood",
		TurnIn = "npc_hunter_kael",
		Level = 15,
		Text = {
			Offer = "The glow in the hollow pulses once, like a slow heartbeat. A word that is not a word: seed. Someone at the forest camp should hear of this.",
			Progress = "Kael knows these woods better than anyone.",
			Complete = "The old oak... glowing? My grandmother said a Guardian slept under the deep forest, and that the oak was its heart. I thought it was a story for children.",
		},
		Objectives = {
			{ Kind = "Talk", Npc = "npc_hunter_kael" },
		},
		Rewards = { XP = 1500, Gold = 60 },
	},
	heart_rot_beneath = {
		Name = "Rot Beneath the Roots",
		Type = "Hidden",
		Giver = "npc_hunter_kael",
		Level = 16,
		Requires = { "heart_whispers" },
		Text = {
			Offer = "If the Guardian is waking, so is whatever has been eating at it. There's a blight in the deep woods, grey moss and thorny things that weren't there last season. Cut them back and bring me their sap. I want to see it.",
			Progress = "Thornlings, ten. And the sap, five flasks of it.",
			Complete = "Smells like rot and old iron. This isn't a natural sickness. Something is feeding on the forest.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "blight_thornling", Count = 10 },
			{ Kind = "Collect", Item = "part_blighted_sap", Count = 5 },
		},
		Rewards = { XP = 3500, Gold = 120, Items = { potion_xp = 1 } },
	},
	heart_old_wards = {
		Name = "The Old Wards",
		Type = "Hidden",
		Giver = "npc_hunter_kael",
		TurnIn = "npc_heartwood",
		Level = 17,
		Requires = { "heart_rot_beneath" },
		Text = {
			Offer = "There are stone rings in the forest, older than Greenhaven. Hunters say the game won't graze inside them. Visit all three, then go back to your oak. If they mean anything, it will know.",
			Progress = "North near the forest edge, east among the old trees, south in the deep woods.",
			Complete = "As you step close, the glow brightens. Three rings, three wards. One of them was broken from the inside.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_ward_north" },
			{ Kind = "Reach", Area = "area_ward_east" },
			{ Kind = "Reach", Area = "area_ward_south" },
		},
		Rewards = { XP = 3500, Gold = 120, Items = { crystal_mana = 3 } },
	},
	heart_keeper = {
		Name = "The Moss-Bound Keeper",
		Type = "Hidden",
		Giver = "npc_heartwood",
		Level = 18,
		Requires = { "heart_old_wards" },
		Text = {
			Offer = "Under the roots, a shape of moss and stone, its chest split around something that glows. The keeper of the seed has turned against the tree it guarded.",
			Progress = "The golem waits in its mossy hollow under the south ridge, west of the glade.",
			Complete = "The golem crumbles. In your hands is a seed the size of a fist, warm as a living thing.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "heartbound_golem", Count = 1 },
		},
		Rewards = { XP = 5000, Gold = 150, Items = { quest_heart_seed = 1 } },
	},
	heart_planting = {
		Name = "The Heart Takes Root",
		Type = "Hidden",
		Giver = "npc_heartwood",
		Level = 19,
		Requires = { "heart_keeper" },
		Text = {
			Offer = "The hollow at the base of the oak is shaped for the seed. The blight will not let it go quietly.",
			Progress = "Thin the blight, then bring the seed back to the heart.",
			Complete = "Roots drink the seed. Green runs up the dead bark like fire. Far to the south, a wall of roots draws back, and something enormous opens its eyes.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "blight_thornling", Count = 15 },
			{ Kind = "Collect", Item = "quest_heart_seed", Count = 1 }, -- planted (taken) at turn-in
		},
		Rewards = { XP = 6500, Gold = 250, Items = { stone_enhance_1 = 3 }, Gems = 10 },
	},
}

Quests.MainOrder = {
	"main_first_steps",
	"main_elders_welcome",
	"main_quenching_gel",
	"main_wolves_at_the_edge",
	"main_deep_veins",
	"main_thornback_hunt",
	"main_brood_mother",
	"main_stones_that_walk",
	"main_gate_of_the_ancients",
	"main_into_the_ruins",
	"main_an_edge_for_old_stone",
	"main_the_grey_blight",
}

Quests.Areas = {
	area_training = "Greenhaven",
	area_obelisk = "Greenhaven", -- the town obelisk (the Awakening); used by the new opening only
	area_viewpoint = "Greenhaven", -- the lookout deck on the north-east town wall (round town v4)
	area_meadow = "MeadowFields", -- the Slime Bowl (v3 sub-region B)
	area_farm_fields = "MeadowFields", -- Brookfarm wheat, east of Farmer Wil's barn (sub-region C)
	area_forest_edge = "WhisperingForest",
	area_forest_deep = "WhisperingForest",
	area_ward_north = "WhisperingForest",
	area_ward_east = "WhisperingForest",
	area_ward_south = "WhisperingForest",
	area_cave_entrance = "IronHills",
	area_cave_depths = "IronHills",
	area_spider_nest = "IronHills",
}

Quests.DailyPool = {
	"daily_slime_cull",
	"daily_herb_bundle",
	"daily_gel_supply",
	"daily_training_drill",
	"daily_wolf_watch",
	"daily_oak_haul",
	"daily_pelt_order",
	"daily_boar_bounty",
	"daily_iron_quota",
	"daily_spider_sweep",
}

-- New opening (Plan 1.0 stage 3; E-quests.md "Hero origin and the first 10 minutes"). OFF by default: while it is
-- off, every quest above is the live one and nothing below changes anything. ON (set NewOpening = true) replaces the
-- quests in NewOpening.Quests by id, adds main_on_the_road, and uses NewOpening.MainOrder. Ids stay the same, so
-- Completed flags survive; QuestService remaps saved objective progress by objective (Quests.Legacy keeps the
-- replaced objective lists) and counts main_on_the_road as done for anyone already past the old opening.
-- Turn it on only together with: A's OriginService (GameEvents "Origin", profile Origin.Id), B's road_wolf /
-- road_wolf_alpha and the loaner blade, H's Traveller Road + area_obelisk + hall racks and dummies, and C's
-- "school_trainer" turn-in and Equip "Any" text.
Quests.Switches = { NewOpening = false }

Quests.NewOpening = {
	MainOrder = {
		"main_on_the_road",
		"main_elders_welcome",
		"main_first_steps",
		"main_quenching_gel",
		"main_wolves_at_the_edge",
		"main_deep_veins",
		"main_thornback_hunt",
		"main_brood_mother",
		"main_stones_that_walk",
		"main_gate_of_the_ancients",
		"main_into_the_ruins",
		"main_an_edge_for_old_stone",
		"main_the_grey_blight",
	},
	Quests = {
		main_on_the_road = {
			Name = "On the Road",
			Type = "Main",
			Giver = "npc_caravan_hale",
			Level = 1,
			AutoAccept = true, -- starts on the first spawn on the Traveller Road
			Text = {
				Offer = "Wolves! Off the road, traveller, and take this blade. Keep them off the wagons and I'll see you right in Greenhaven.",
				Progress = "Keep them off the wagons! Try everything that blade can do.",
				Complete = "Not bad for a traveller. I'll need that blade back, mind; it's caravan property. Greenhaven is just through that gate. Ask for Elder Maren.",
			},
			Objectives = {
				{ Kind = "Kill", Target = "road_wolf", Count = 4 },
				{ Kind = "Kill", Target = "road_wolf_alpha", Count = 1 },
			},
			Rewards = { XP = 100, Gold = 20, Items = { potion_health_small = 2 } }, -- 100 XP = exactly level 2
		},
		main_elders_welcome = {
			Name = "The Elder's Welcome",
			Type = "Main",
			Giver = "npc_caravan_hale",
			TurnIn = "npc_elder_maren",
			Level = 1,
			Requires = { "main_on_the_road" },
			AutoAccept = true, -- starts when the step before it is turned in
			Text = {
				Offer = "Through the gate and up to the plaza. Elder Maren keeps the names of everyone who settles here, and the old stone there will want a look at you too. Don't worry. It looks at everyone.",
				Progress = "The obelisk stands in the middle of the plaza. Touch the stone; Maren is never far from it.",
				Complete = "The stone has woken something in you, I can see it. Welcome to Greenhaven, traveller. Now, every settler here walks a path.",
			},
			Objectives = {
				{ Kind = "Reach", Area = "area_obelisk" },
				{ Kind = "Origin" }, -- the Awakening at the obelisk (OriginService)
				{ Kind = "Talk", Npc = "npc_elder_maren" },
			},
			Rewards = { XP = 60, Gold = 15 },
		},
		main_first_steps = { -- id kept: Places.MeadowFields.RequiresQuest (the North gate) and TravelService use it
			Name = "Choosing a Path",
			Type = "Main",
			Giver = "npc_elder_maren",
			TurnIn = "school_trainer", -- any school trainer (QuestService)
			Level = 1,
			Requires = { "main_elders_welcome" },
			AutoAccept = true, -- starts when the step before it is turned in
			Text = {
				Offer = "Four halls stand around this plaza: the Shield, the Shadows, the Hunt and the Arcane. Walk the School Lane, pick the one that calls to you, and take a weapon from its rack. Then show its trainer you can use it.",
				Progress = "Take a weapon from a hall's rack, then knock down three dummies in its yard. Any hall will do; you can learn the others later.",
				Complete = "Good. That's a start. Wear the colours with pride, and come back to me when you want to learn more. Borin at the forge has been asking for help, by the way.",
			},
			Objectives = {
				{ Kind = "Equip", School = "Any" },
				{ Kind = "Kill", Target = "training_dummy", Count = 3 },
			},
			Rewards = { XP = 120, Gold = 10 },
		},
		main_quenching_gel = {
			Name = "Gel for the Quench",
			Type = "Main",
			Giver = "npc_elder_maren",
			TurnIn = "npc_smith_borin",
			Level = 2,
			Requires = { "main_first_steps" },
			AutoAccept = true, -- starts as soon as the school is chosen
			Text = {
				Offer = "Borin's forge has gone cold for want of slime gel; he swears it quenches steel better than water. The slimes crowd the Slime Bowl in the Meadow Fields, out through the North gate. Bring him some.",
				Progress = "Slime gel, three handfuls. The Slime Bowl is just past the North gate. Borin is not a patient man.",
				Complete = "Ha! Good gel, nice and sticky. Now the fire can sing again. Here: the first blade quenched in it, made for your school. Put a stone to it before you go.",
			},
			Objectives = {
				{ Kind = "Reach", Area = "area_meadow" },
				{ Kind = "Kill", Target = "forest_slime", Count = 6 },
				{ Kind = "Collect", Item = "part_slime_gel", Count = 3 },
			},
			-- SchoolWeapon: one Rare weapon of the school the player has equipped at turn-in (no weapon: Sword).
			-- Each list is tried in order; the first id that exists in Data/Weapons is given. The Rare ids are
			-- proposed to the coordinator (E-quests.md); until they land, the Tier 1 weapon is given instead.
			Rewards = {
				XP = 200,
				Gold = 25,
				Items = { potion_health_small = 2, stone_enhance_1 = 1 },
				SchoolWeapon = {
					Sword = { "wpn_sword_oathblade", "wpn_sword_iron" },
					Daggers = { "wpn_daggers_twinfang", "wpn_daggers_iron" },
					Bow = { "wpn_bow_skyreach", "wpn_bow_oak" },
					Staff = { "wpn_staff_lantern", "wpn_staff_apprentice" },
				},
			},
		},
		main_wolves_at_the_edge = {
			Name = "Wolves at the Edge",
			Type = "Main",
			Giver = "npc_smith_borin",
			TurnIn = "npc_hunter_kael",
			Level = 2,
			Requires = { "main_quenching_gel" },
			Text = {
				Offer = "First, put that stone to your new blade here at my forge: +1 never fails. Then Kael the hunter needs you: wolves are hunting in packs in the Whispering Forest, beyond the East gate. Thin them out and find his camp.",
				Progress = "Raise your weapon to +1 at the forge, then the wolves. Kael's camp is just past the East gate, at the forest edge.",
				Complete = "Clean work, and a clean cut on that pelt. The forest respects those who take only what they need.",
			},
			Objectives = {
				{ Kind = "Enhance", Level = 1 },
				{ Kind = "Reach", Area = "area_forest_edge" },
				{ Kind = "Kill", Target = "wild_wolf", Count = 5 },
				{ Kind = "Skin", Target = "wild_wolf", Count = 1 },
			},
			Rewards = { XP = 500, Gold = 40 },
		},
		side_a_keener_edge = {
			Name = "A Keener Edge",
			Type = "Side",
			Giver = "npc_guildmaster_rhea",
			Level = 8,
			Requires = { "main_thornback_hunt" },
			Text = {
				Offer = "A Guild blade should be sharper than the rest. Take your Enhancement Stones to Borin's forge and raise your weapon to +3.",
				Progress = "Any weapon, +3 or better. The forge does the work; you bring the stones and the gold.",
				Complete = "I can see the edge from here. Take another stone, for the next time.",
			},
			Objectives = {
				{ Kind = "Enhance", Level = 3 },
			},
			Rewards = { XP = 300, Gold = 0, Items = { stone_enhance_1 = 1 } },
		},
	},
}

-- The replaced quests' objective lists from before the switch (QuestService remaps saved progress from them).
Quests.Legacy = {}
if Quests.Switches.NewOpening then
	local all: any = Quests
	for questId, def in Quests.NewOpening.Quests do
		local old = all[questId]
		if type(old) == "table" and type(old.Objectives) == "table" then
			Quests.Legacy[questId] = old.Objectives
		end
		all[questId] = def
	end
	all.MainOrder = Quests.NewOpening.MainOrder
end

return Quests
