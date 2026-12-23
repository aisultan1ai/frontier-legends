--!strict
-- Zone events (design: B-combat-monsters-loot.md "Zone events: design note"; owner decisions 2026-12-16, provisional).
-- Short open events on zone servers that pull the players there to one spot. Data only for now: the runtime
-- (ZoneEventService, B) is built after the zones exist.
--
-- Sites (placed by H): a BasePart tagged SITE_TAG with attributes
--   EventId (string) = a key of ZoneEvents.Events, Radius (number, studs) = the event circle.
-- 2-3 sites per event; each run picks one at random, so the event moves around the zone.
--
-- Per event:
--   Place: the Places key whose zone servers run it. Name: shown in banners and the hub toast.
--   Duration: seconds from Start until it Fades if not completed.
--   Waves: in order; each spawns when the previous one is dead. An entry: MonsterId, Count (base),
--     PerPlayers (+1 monster per this many players within Radius + Settings.EngagePadding), Level ({ min, max }).
--     Final = true marks the wave whose death completes the event.
--   XP: per rewarded player on Completed. Reward: a loot table id in ServerStorage.Data.LootTables.
--   RareDrop: { Id, Chance }, an event-only trophy rolled once per rewarded player, apart from Reward.

local ZoneEvents = {
	Settings = {
		SiteTag = "ZoneEventSite",
		SiteEventAttribute = "EventId",
		SiteRadiusAttribute = "Radius",
		Gap = { 600, 900 }, -- s between events on one server, counted only while a player is in the zone
		Soon = 60, -- s of warning in the zone
		RemoteSoon = 90, -- s of warning when the hub toast goes out, so hub players can arrive
		EngagePadding = 40, -- studs beyond Radius that count players for wave size
		Contribution = { Share = 0.03, MinTime = 30 }, -- damage + support share, and s inside Radius
		HubToastGap = 300, -- s, at most one hub toast per zone in this time
		XPMultiplier = 0.5, -- event monsters give this share of their normal XP (no loot of their own)
	},

	Events = {
		meadow_slime_swarm = {
			Place = "MeadowFields",
			Name = "Slime Swarm",
			Duration = 240,
			Waves = {
				{ MonsterId = "forest_slime", Count = 4, PerPlayers = 2, Level = { 3, 5 } },
				{ MonsterId = "forest_slime", Count = 5, PerPlayers = 2, Level = { 3, 5 } },
				{ MonsterId = "forest_slime", Count = 6, PerPlayers = 2, Level = { 3, 5 } },
				-- The "Swarm Mother": slime_king spawned into the event's Group (not the hollow one).
				{ MonsterId = "slime_king", Count = 1, Level = { 5, 5 }, Final = true },
			},
			XP = 60, -- about 4 slime kills at the zone's level
			Reward = "event_slime_swarm",
			RareDrop = { Id = "trophy_mother_gel", Chance = 0.03 },
		},
	},
}

-- Small games (ActivityService, session I; docs/dev-notes/sessions/I-activities.md). Map: workspace.Map.Games.<GameId>
-- with a Root part tagged ActivitySettings.Tag (GameId = a key below) and named points (see the doc).
-- Reward = { Table?, XP?, Gold? } once per UTC day when Daily. Sound names are SoundLibrary.Sfx entries.
-- Texts (E, E-World-Lines.md §4): HintText (entering the Root's Radius, once a session), DoneText (own success),
-- WrongText, StartText, SmelledText, WonText, LostText, HornText.
ZoneEvents.ActivitySettings = {
	Tag = "MiniGame", -- on each game's Root part (H: workspace.Map.Games.<GameId>.Root)
	IdAttribute = "GameId",
	Range = 10, -- prompt distance
	NoteTimeout = 8, -- s between stones before the run resets
	SongGap = 0.7, -- s between an Echo song's notes
	SongTimeout = 30, -- s to repeat a song
	ChestDailyCap = 12, -- world chests a day (all zones together) with real loot; after that only ChestToken
	ChestToken = { Gold = 2 },
}

ZoneEvents.Activities = {
	stone_circle = {
		HintText = "Seven stones, seven notes. Low to high.", -- E: first visit this session
		DoneText = "The circle sings. Something clicks open.", -- E: on success
		Place = "MeadowFields", Kind = "Sequence", Order = "Ascending", Name = "Old Stone Circle",
		Pieces = 7, Prompt = "Strike", Sound = "NoteStone",
		Pitches = { 0.75, 0.84, 0.94, 1.0, 1.12, 1.26, 1.41 }, -- a major scale, lowest first
		WrongText = "The stones fall silent. Start again from the lowest.",
		Color = Color3.fromRGB(255, 214, 140),
		Daily = true, Reward = { Table = "act_stone_circle", XP = 60 },
	},
	wishing_well = {
		HintText = "Old coins glint at the bottom. Toss one in?", -- E: first visit this session
		DoneText = "A warm wish settles on you. (+XP for 10 min)", -- E: on success
		Place = "MeadowFields", Kind = "Offering", Name = "Wishing Well",
		Prompt = "Toss a coin", Cost = 10, Sound = "Loot",
		Blessing = { Kind = "XPBoost", Seconds = 600 }, -- the Potion of Insight's +50 %, for 10 minutes
		Color = Color3.fromRGB(255, 226, 120),
		Daily = true,
	},
	lost_lamb = {
		HintText = "Baa... A lamb is stuck far from the camp.", -- E: first visit this session
		Place = "MeadowFields", Kind = "Escort", Name = "Lost Lamb",
		Prompt = "Lead home", Model = "Lamb", WalkAnimation = nil, -- off until ServerStorage.Assets.Activities.Lamb exists
		Speed = 16, FollowDistance = 5, LeashRadius = 40, PenRadius = 10, SmellAfter = 25, CatchRadius = 5,
		TimeLimit = 180, Cooldown = 60,
		Waves = { { MonsterId = "wild_wolf", Count = 2, Level = { 2, 3 } } },
		StartText = "The lamb follows you. Bring it to the camp pen.",
		SmelledText = "The wolves have smelled the lamb! Hurry.",
		WonText = "The lamb is safe in its pen.",
		Daily = true, Reward = { Table = "act_lost_lamb", XP = 50 },
	},
	bubble_springs = {
		HintText = "The ground gurgles. Stand on a swelling spring!", -- E: first visit this session
		DoneText = "Whee!", -- E: on success
		Place = "MeadowFields", Kind = "Launcher", Name = "Bubble Springs",
		Period = 4, Swell = 1.2, Power = 85, Sound = "Splash",
		Color = Color3.fromRGB(170, 220, 255),
	},
	flour_chute = {
		HintText = "The mill's old flour chute. It looks fast.", -- E: first visit this session
		DoneText = "Again? Again.", -- E: on success
		Place = "MeadowFields", Kind = "Slide", Name = "Flour Chute",
		Prompt = "Slide down", Speed = 55,
	},
	raided_stores = {
		HintText = "Claw marks on the store door. Wolves come here.", -- E: first visit this session
		Place = "MeadowFields", Kind = "Defend", Name = "Raided Stores",
		Prompt = "Defend the stores", Duration = 60, Integrity = 100, DrainPerMonster = 1.2, -- Radius: the Root marker's
		Cooldown = 600, MinTime = 20, XPMultiplier = 0.5,
		-- Count is for one player; each extra player near the door adds PerExtraPlayer wolves, up to MaxCount.
		Waves = {
			{ MonsterId = "wild_wolf", Count = 1, PerExtraPlayer = 1, MaxCount = 5, Level = { 4, 5 }, At = 0 },
			{ MonsterId = "wild_wolf", Count = 2, PerExtraPlayer = 1, MaxCount = 6, Level = { 4, 5 }, At = 20 },
			{ MonsterId = "wild_wolf", Count = 2, PerExtraPlayer = 1.5, MaxCount = 6, Level = { 4, 5 }, At = 40 },
		},
		StartText = "Wolves at the mill store! Hold the door for a minute.",
		WonText = "The wolves flee. The stores are safe.",
		LostText = "The wolves got into the stores.",
		Daily = true, Reward = { Table = "act_raided_stores", XP = 120 },
	},
	frog_choir = {
		HintText = "The frogs are practising. Can you keep up?", -- E: first visit this session
		DoneText = "The choir bows. Well, they blink.", -- E: on success
		Place = "MeadowFields", Kind = "Sequence", Order = "Echo", Name = "Frog Choir",
		Pieces = 5, Length = { 4, 5 }, Gap = 0.7, StartPrompt = "Listen", Prompt = "Sing", Sound = "NoteFrog", SoundFallback = "NoteStone",
		Pitches = { 0.8, 0.9, 1.0, 1.12, 1.26 },
		WrongText = "The frogs croak in protest. Listen again.",
		Color = Color3.fromRGB(150, 230, 120),
		Daily = true, Reward = { Table = "act_frog_choir", XP = 40 },
	},
	-- World chests: one entry per zone holds all its chests (points Chest_1..n anywhere in the folder). Each opens
	-- once a day per player; Short + the number is the chest's key in the day's profile list.
	meadow_chests = {
		Place = "MeadowFields", Kind = "Chest", Name = "Chest", Short = "m", Prompt = "Open", Hold = 0.6,
		Reward = { Table = "chest_meadow" },
	},
	forest_chests = {
		Place = "WhisperingForest", Kind = "Chest", Name = "Chest", Short = "f", Prompt = "Open", Hold = 0.6,
		Reward = { Table = "chest_forest" },
	},
	hills_chests = {
		Place = "IronHills", Kind = "Chest", Name = "Chest", Short = "h", Prompt = "Open", Hold = 0.6,
		Reward = { Table = "chest_hills" },
	},
	signal_fire = {
		HintText = "A beacon, ready to light. Towns once answered.", -- E: first visit this session
		Place = "MeadowFields", Kind = "Beacon", Name = "Signal Fire",
		Prompt = "Light the signal", Hold = 1.5, LitTime = 300, Radius = 30, HornDelay = 4,
		Sound = "FireLight", HornSound = "Horn", HornText = "Far away, Greenhaven's horn answers.",
		Daily = true, Reward = { Gold = 15, XP = 40 },
	},
}

return ZoneEvents
