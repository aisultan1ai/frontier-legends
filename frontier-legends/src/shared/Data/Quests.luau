--!strict
-- Quest content (GDD 10.1). Designers add rows here, not code: QuestService and the client read this table.
-- Owned by the quest session (exception to the frozen shared files, see docs/CONTRACTS.md "Slice 4").
--
-- Quests[questId] = {
--   Name, Type = "Main" | "Side" | "Daily" | "School" | "Profession",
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
--   Rewards = { XP, Gold, Items = { [id] = n }?, Mastery = { School, XP }?, Gems = n? },
-- }
-- Quests.MainOrder = the main chain in order; Quests.DailyPool = Daily quests the board rolls from each UTC day.
--
-- XP budget (GDD 3.2): reaching level 10 takes 16 500 XP (Balance.XPToNext). All one-time quests here give 8 150 XP
-- (main 3 020, school 1 100, side 2 880, profession 1 150), about half; dailies add 80-550 XP each on top.
-- Area ids placed in Studio: area_meadow, area_forest_edge, area_forest_deep, area_cave_entrance, area_cave_depths,
-- area_viewpoint, area_training.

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
			Offer = "Borin's forge has gone cold for want of slime gel; he swears it quenches steel better than water. The slimes crowd the Meadow Fields. Bring him some.",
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
			Offer = "Kael the hunter sent word: wolves are hunting in packs along the Whispering Forest. Thin them out and find his camp. He'll show you how to take a pelt.",
			Progress = "The packs won't thin themselves. Kael's camp is at the forest edge.",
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
			Offer = "Greta and her miners dig at the Iron Cave, past the forest. She needs a strong arm and sharp eyes. Something down there glows, and the spiders like it.",
			Progress = "Greta's camp is at the cave mouth. Bring her ore and see the deep tunnels for yourself.",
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
			Offer = "Thornback boars tore up our ore carts on the forest road. Drive them off deep in the woods, then tell the Elder the road is safe.",
			Progress = "Watch for the charge. When a thornback lowers its head, get out of the line.",
			Complete = "The road is open again, thanks to you. Greenhaven is growing, and the old ruins beyond the hills are stirring. We will need you again.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_forest_deep" },
			{ Kind = "Kill", Target = "thornback_boar", Count = 4 },
		},
		Rewards = { XP = 1300, Gold = 75, Items = { stone_enhance_1 = 2 } },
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
			Offer = "Half my regulars wake up groaning. Healing herbs from the meadow make a fine morning tonic. Fetch me five?",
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
			Offer = "The Guild needs adventurers who know the land. Walk the Meadow Fields, then climb to the viewpoint and look at what we're up against.",
			Progress = "The meadow first, then the high ground. Take your time and look.",
			Complete = "Now you've seen it: forest, cave, and the hills beyond. Welcome to the Guild's map.",
		},
		Objectives = {
			{ Kind = "Reach", Area = "area_meadow" },
			{ Kind = "Reach", Area = "area_viewpoint" },
		},
		Rewards = { XP = 180, Gold = 20 },
	},
	side_howls_at_night = {
		Name = "Howls at Night",
		Type = "Side",
		Giver = "npc_innkeeper_tom",
		Level = 5,
		Text = {
			Offer = "Nobody sleeps with those wolves howling at the forest edge, and folk who don't sleep don't drink. Bad for business. Six fewer wolves, please.",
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
			Offer = "The old Waystones still answer to those who touch them. Attune the stone at the forest edge, then let it carry you home to Greenhaven.",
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
			Offer = "Feast day is coming and I've promised the whole town a roast. Thornback boars live deep in the forest. Big, mean, and delicious.",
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
			Offer = "Greta's miners won't go past the crystal seam. Cave spiders have webbed the deep tunnels shut. Clear them, and watch for their spit; it slows you down.",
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
			Offer = "NOTICE: Slimes are spreading across the Meadow Fields again. Ten fewer, and the Guild pays.",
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
			Offer = "WANTED: Fresh healing herbs for the town stores. Pick five from the meadow.",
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
			Offer = "BOUNTY: Wolf packs at the forest edge. Six pelts' worth of trouble. Payment on return.",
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
			Offer = "WANTED: Oak from the Whispering Forest for new houses. Cut nine logs.",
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
			Offer = "BOUNTY: Thornback boars are charging carts on the forest road. Four of them.",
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
			Offer = "BOUNTY: Cave spiders are nesting near the Iron Cave seams again. Five of them, and the miners breathe easier.",
			Progress = "Five cave spiders. Mind the webs.",
			Complete = "The tunnels are clear today. Bounty paid.",
		},
		Objectives = {
			{ Kind = "Kill", Target = "cave_spider", Count = 5 },
		},
		Rewards = { XP = 550, Gold = 40 },
	},
}

Quests.MainOrder = {
	"main_first_steps",
	"main_elders_welcome",
	"main_quenching_gel",
	"main_wolves_at_the_edge",
	"main_deep_veins",
	"main_thornback_hunt",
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

return Quests
