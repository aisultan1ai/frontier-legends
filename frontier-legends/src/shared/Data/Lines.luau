--!strict
-- World lines (E, 2026-12-23; E-quests.md "Zone decisions and world lines"). Pure data: tavern rumours, town barks,
-- short caption scenes and moments. Every player-facing string lives in these tables (for translation).
-- Shown by the client (C): speech bubbles over NPCs and patrons, captions at the bottom of the screen. Display rules
-- (one bubble near the player at a time, no captions in a fight, always skippable): see Lines.Settings and the C note
-- in the shared notes (E-Lines-Display.md).
--
-- Gating uses only quest state the profile already replicates (Quests.Completed):
--   After  = quest id that must be Completed;  Before = quest id that must NOT be Completed.
--   Stage  = a key of Lines.Stages, which holds an After / Before pair; a row's own After / Before override it.
-- Who: an id from Data/Npcs, or Lines.PATRON ("tavern_patron", NEW: no NPC data; any model tagged "TavernPatron" in
-- the Greenhaven tavern, placed by H). QuestService checks every id here at start and warns on unknown ones.
-- Bark texts are at most 60 characters, captions at most 90.

local Lines = {}

Lines.PATRON = "tavern_patron"

Lines.Settings = {
	BubbleRange = 14, -- studs from the player to the speaker
	BubbleSeconds = 4, -- how long a bubble stays
	BubbleCooldown = 25, -- s between bubbles from the same speaker
	BubbleGap = 6, -- s between any two bubbles for one player
	CaptionSeconds = 2.5, -- per caption line
	CombatQuiet = 5, -- s after the last hit dealt or taken before a caption may show
	PatronTag = "TavernPatron",
}

-- Story stages along the main chain.
Lines.Stages = {
	Arrival = { Before = "main_deep_veins" },
	Tremors = { After = "main_deep_veins", Before = "main_into_the_ruins" },
	Blight = { After = "main_into_the_ruins", Before = "main_the_grey_blight" },
	Holding = { After = "main_the_grey_blight", Before = "heart_planting" },
	Guardian = { After = "heart_planting" },
}

-- Speech bubbles. The client picks one matching row at random for a speaker in range, never the same twice in a row.
Lines.Rumors = {
	-- Arrival
	{ Who = "npc_innkeeper_tom", Stage = "Arrival", Text = "New face! Sit, the stew is hot." },
	{ Who = "npc_innkeeper_tom", Stage = "Arrival", Text = "Slimes in the bowl again. Wil swears at them daily." },
	{ Who = "tavern_patron", Stage = "Arrival", Text = "Saw a wolf the size of a cart near the forest." },
	{ Who = "tavern_patron", Stage = "Arrival", Text = "The old stone in the plaza hummed last night." },
	{ Who = "tavern_patron", Stage = "Arrival", Text = "Borin burnt his eyebrows off. Again." },
	-- Tremors
	{ Who = "npc_innkeeper_tom", Stage = "Tremors", Text = "Felt that? Third quake this week." },
	{ Who = "npc_innkeeper_tom", Stage = "Tremors", Text = "Greta's miners won't go deep any more." },
	{ Who = "tavern_patron", Stage = "Tremors", Text = "My cups walked off the shelf on their own." },
	{ Who = "tavern_patron", Stage = "Tremors", Text = "Lights past the South gate. Old lights." },
	{ Who = "tavern_patron", Stage = "Tremors", Text = "They say the Ruins were sealed for a reason." },
	{ Who = "npc_smith_borin", Stage = "Tremors", Text = "Quakes crack my moulds. Bad for business." },
	{ Who = "npc_elder_maren", Stage = "Tremors", Text = "The old stone has never hummed like this." },
	-- Blight
	{ Who = "npc_innkeeper_tom", Stage = "Blight", Text = "Kael came in grey to the elbows. Wouldn't say why." },
	{ Who = "npc_innkeeper_tom", Stage = "Blight", Text = "Forest herbs taste of ash this season." },
	{ Who = "tavern_patron", Stage = "Blight", Text = "The trees past the East gate are going grey." },
	{ Who = "tavern_patron", Stage = "Blight", Text = "Grey moss, thorns that move. I'm not going back." },
	{ Who = "tavern_patron", Stage = "Blight", Text = "My cousin's goat ate grey moss. It bit me." },
	{ Who = "tavern_patron", Stage = "Blight", Text = "Something under the forest is sick." },
	{ Who = "npc_smith_borin", Stage = "Blight", Text = "Grey sap rusts steel overnight. Keep it clean." },
	{ Who = "npc_merchant_lina", Stage = "Blight", Text = "No forest herbs this week. Meadow ones only." },
	-- Holding
	{ Who = "npc_innkeeper_tom", Stage = "Holding", Text = "You held the line? Drinks are on the house. One." },
	{ Who = "npc_innkeeper_tom", Stage = "Holding", Text = "Kael says the old oak in the forest glows at night." },
	{ Who = "tavern_patron", Stage = "Holding", Text = "The blight stopped. It didn't leave." },
	{ Who = "tavern_patron", Stage = "Holding", Text = "Hunters hear a heartbeat in the deep wood." },
	-- Guardian
	{ Who = "npc_innkeeper_tom", Stage = "Guardian", Text = "When the horn blows, the whole town runs east." },
	{ Who = "npc_innkeeper_tom", Stage = "Guardian", Text = "Bring friends to the glade. Lots of friends." },
	{ Who = "tavern_patron", Stage = "Guardian", Text = "The forest has a guardian. And it's awake." },
	{ Who = "tavern_patron", Stage = "Guardian", Text = "It swung a root as long as this street." },
	{ Who = "tavern_patron", Stage = "Guardian", Text = "Took ten of us. I hid behind six of them." },
	{ Who = "npc_merchant_lina", Stage = "Guardian", Text = "Guardian bark? I'll pay double for it." },
	{ Who = "npc_elder_maren", Stage = "Guardian", Text = "The forest is answering us. Listen to it." },
	-- Pointer to the first mount quest (q_first_mount)
	{
		Who = "npc_innkeeper_tom",
		After = "main_quenching_gel",
		Before = "q_first_mount",
		Text = "Nell at the stable lost an animal. Ask her.",
	},
	-- Pointers to the Meadow small games (any stage once the Meadow is open)
	{ Who = "npc_farmer_wil", After = "main_first_steps", Text = "The old stones hum if you hit them right." },
	{ Who = "npc_innkeeper_tom", After = "main_first_steps", Text = "Toss a coin in the camp well. Works for me." },
	{ Who = "tavern_patron", After = "main_first_steps", Text = "The springs in the bowl threw my hat to the moon." },
	{ Who = "npc_farmer_wil", After = "main_first_steps", Text = "Lost a lamb again. Bring her home if you see her?" },
	{ Who = "tavern_patron", After = "main_first_steps", Text = "There's a pond where the frogs sing in tune." },
	{ Who = "tavern_patron", After = "main_first_steps", Text = "Kids slide down the mill chute. So do I." },
	{ Who = "npc_farmer_wil", After = "main_first_steps", Text = "Wolves keep raiding the mill store up the ridge." },
	{ Who = "npc_elder_maren", After = "main_first_steps", Text = "Light the old signal on the cliffs. We'll answer." },
}

-- Caption scenes: shown once per profile (the client remembers Seen locally; a repeat is harmless). Trigger names
-- are for the code that starts them; Lines only holds the words.
--   DungeonFirstRun  first run start in Dungeon (DungeonService / client arrival)
--   DungeonBossFirst first kill of the dungeon's boss
--   WorldBossFirstWake  the first awakening on a server after UnlockQuest (WorldBossService Announce); players in
--                       the boss's Place get the captions, others only the normal toast
--   WorldBossFirstKill  this player's first kill of that boss
Lines.Scenes = {
	ruins_first_sight = {
		Trigger = "DungeonFirstRun",
		Dungeon = "ancient_ruins",
		Captions = {
			"Stone halls, older than Greenhaven. Older than anyone.",
			"Lamps that no hand has lit in a thousand years... are lit.",
			"Something below knows you are here.",
		},
	},
	ruins_warden_first_kill = {
		Trigger = "DungeonBossFirst",
		Dungeon = "ancient_ruins",
		Captions = {
			"The Warden falls. Deeper doors stay shut... for now.",
		},
	},
	guardian_first_wake = {
		Trigger = "WorldBossFirstWake",
		Boss = "forest_guardian",
		Captions = {
			"The Heartwood's seed takes root. The whole forest breathes in.",
			"Under the glade, something very old opens its eyes.",
			"The Forest Guardian is waking. It will not be gentle.",
		},
		Elsewhere = "A horn from the east. The Guardian walks.",
	},
	guardian_first_kill = {
		Trigger = "WorldBossFirstKill",
		Boss = "forest_guardian",
		Captions = {
			"The Guardian kneels, then rises slowly. It does not attack again. Today.",
		},
	},
}

-- One-off NPC lines tied to a moment (bubble over the NPC, same display rules as rumours).
Lines.Moments = {
	{
		Who = "trainer_staff",
		Active = "main_gate_of_the_ancients",
		Text = "Mind the shields. The dead still remember drills.",
	},
	{ Who = "npc_heartwood", After = "heart_planting", Text = "You gave it a heart. Now it must learn its friends." },
	{ Who = "npc_hunter_kael", BossUp = "forest_guardian", Text = "Hear that? Go. I'll keep the fire lit." },
}

-- Small games: their HintText / DoneText (E's lines) live in I's Data/ZoneEvents.Activities, beside the other
-- game texts, so they are not repeated here.

-- Proposed shorter world-boss messages for B (WorldBossService TEXT keeps its own until B adopts these).
Lines.WorldBoss = {
	forest_guardian = {
		Soon = "The ground shakes. %s stirs in the glade.",
		SoonAgain = "%s wakes in 1 minute! Gather at the glade.",
		Awake = "%s is awake! To the glade!",
		Defeated = "%s kneels. The forest rests.",
		Reset = "The glade is empty. %s heals.",
		Wall = "Thorns rise! Stay inside the ring!",
		Enrage = "%s is enraged! Its attacks quicken!",
	},
}

return Lines
