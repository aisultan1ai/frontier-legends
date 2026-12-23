-- SUPERSEDED (2026-12-23): B rebalances Data/Origins itself (about 5-7 %). Do not apply; kept for reference.
--!strict
-- Hero origins (E, 2026-12-23). Parity: B's values (B-to-E-origins-parity.md, 2026-12-23): every origin lands at
-- 2.1-3.8 % in a level-10 pack fight and a boss fight, spread < 2 points.
-- Design: docs/dev-notes/sessions/E-quests.md "Hero origin and the first 10 minutes" (+ the own-avatar update and
-- the coordinator's approval changes).
--
-- Origins (PLAN-1.0 "Hero"): the hero's bloodline, drawn at the Awakening (the town obelisk) and later with
-- Awakening tokens. Rarity buys looks (trait size, reveal, title, name colour), never power: every Passive + Active pair is
-- budgeted at 2-4 % of combat output over a 3-minute fight (B checks with the combat sim; any two origins < 5 %).
-- Traits never change the body's size or silhouette (one body size for everyone; server hitboxes are fixed).
--
-- Fields:
--   Name, Rarity ("Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"), Weight (draw odds in %, sums to 100),
--   Title (shown under the name), Blurb (one line for the Awakening card),
--   Trait = { Stages = { [level] = visual key } }: the trait's look by character level (1, 6, 12, 18). The keys are
--     asset names for G/C (decals, small meshes, particles); the client picks the highest stage <= level.
--   Passive = { Kind, Value, ... }:
--     "PotionHealing"  potions heal Value more (0.05 = +5 %)
--     "MaxHealth"      max health * (1 + Value)
--     "OutOfCombatSpeed" walk speed * (1 + Value) while not in combat
--     "GatherSpeed"    gathering time * (1 - Value)
--     "NightCrit"      + Value crit chance while the in-game clock is night (Lighting ClockTime < 6 or >= 18)
--     "BurnOnHit"      Chance per hit to burn for Percent of the hit's damage per second over Duration seconds
--     "BonusCommonDrop" + Value chance of one extra stack from gathering and monster drops (Common items only)
--   Active = the "Origin" action (its own Net action, not Skill5; B 2026-12-23): same for every school and weapon,
--     cooldown kept across weapon swaps. Kind follows Data/Skills where it can ("Heal", "Buff", "Dash"); New = true marks
--     a mechanic CombatService does not have yet (B).
--
-- Draw: odds and pity are server-side (OriginService). Free only: tokens come from play and can never be bought
-- with Robux, Gems or Gold, directly or indirectly (Roblox "paid random items" policy stays out of scope; GDD 21.1).

local Origins = {}

Origins.List = {
	hearthfolk = {
		Name = "Hearthfolk",
		Rarity = "Common",
		Weight = 28,
		Title = "of the First Fires",
		Blurb = "Settlers who kept Greenhaven's first fires burning.",
		Trait = {
			Stages = { [1] = "hearth_marks_1", [6] = "hearth_marks_2", [12] = "hearth_glow", [18] = "hearth_embers" },
		},
		Passive = { Kind = "PotionHealing", Value = 0.02 },
		Active = {
			Id = "origin_second_wind",
			Name = "Second Wind",
			Kind = "Heal",
			HealPercent = 0.04, -- of max health
			Over = 3, -- seconds (heal over time; New: Skills "Heal" is instant today)
			New = true,
			Cooldown = 90,
		},
	},
	stonekin = {
		Name = "Stonekin",
		Rarity = "Common",
		Weight = 26,
		Title = "of the Deep Veins",
		Blurb = "Iron Hills miners, said to carry stone in their blood.",
		Trait = {
			Stages = { [1] = "stone_veins_1", [6] = "stone_veins_2", [12] = "stone_quartz", [18] = "stone_glint" },
		},
		Passive = { Kind = "MaxHealth", Value = 0.02 },
		Active = {
			Id = "origin_stand_firm",
			Name = "Stand Firm",
			Kind = "Buff",
			Duration = 3,
			DamageTakenMultiplier = 0.85,
			NoStagger = true, -- New: no stagger or knockback while active
			New = true,
			Cooldown = 45,
		},
	},
	reedfolk = {
		Name = "Reedfolk",
		Rarity = "Uncommon",
		Weight = 16,
		Title = "of the Open Meadow",
		Blurb = "Meadow riders and herders, quick on their feet.",
		-- Ears stay inside the head's bounds; the stage-18 tail has no collision and stays inside the back silhouette.
		Trait = { Stages = { [1] = "reed_ears_1", [6] = "reed_ears_2", [12] = "reed_ears_twitch", [18] = "reed_tail" } },
		Passive = { Kind = "OutOfCombatSpeed", Value = 0.04 },
		Active = {
			Id = "origin_gust_step",
			Name = "Gust Step",
			Kind = "Dodge", -- New: one extra dodge with the normal dodge's distance and i-frames, no stamina
			New = true,
			Cooldown = 60,
		},
	},
	rootborn = {
		Name = "Rootborn",
		Rarity = "Uncommon",
		Weight = 15,
		Title = "of the Whispering Wood",
		Blurb = "Children of the forest, at home among the roots.",
		Trait = { Stages = { [1] = "root_bark_1", [6] = "root_leaves", [12] = "root_eyes", [18] = "root_shed" } },
		Passive = { Kind = "GatherSpeed", Value = 0.06 },
		Active = {
			Id = "origin_bramble_snare",
			Name = "Bramble Snare",
			Kind = "Projectile",
			Count = 1,
			Range = 30,
			Root = 1.5, -- New status: the monster can't move for 1.5 s; Bosses get Slow instead
			BossSlow = 0.3,
			Multiplier = 0.5, -- half a normal hit
			New = true,
			Cooldown = 30,
		},
	},
	moonmarked = {
		Name = "Moonmarked",
		Rarity = "Rare",
		Weight = 8,
		Title = "of the Moon Roads",
		Blurb = "Born on the night the old moon roads glowed.",
		-- No crescent shapes (owner rule: nothing religious). Silver eyes, hair streaks, rim light, mist.
		Trait = { Stages = { [1] = "moon_eyes", [6] = "moon_streaks", [12] = "moon_rimlight", [18] = "moon_mist" } },
		Passive = { Kind = "NightCrit", Value = 0.02 },
		Active = {
			Id = "origin_moonveil",
			Name = "Moonveil",
			Kind = "Buff",
			Duration = 2,
			DropAggro = 20, -- radius (Skills "Buff" already supports DropAggro)
			Fade = true, -- client: the character fades; New for the visuals only
			Cooldown = 90,
		},
	},
	emberblood = {
		Name = "Emberblood",
		Rarity = "Epic",
		Weight = 5,
		Title = "of the Ancient Forge",
		Blurb = "Descendants of the forge-keepers of the Ancients.",
		Trait = {
			Stages = { [1] = "ember_cracks_1", [6] = "ember_cracks_2", [12] = "ember_pulse", [18] = "ember_shimmer" },
		},
		Passive = { Kind = "BurnOnHit", Chance = 0.10, Percent = 0.04, Duration = 3 },
		Active = {
			Id = "origin_kindle",
			Name = "Kindle",
			Kind = "Buff",
			NextHits = 3, -- New: the next 3 hits add a fire burst
			BonusMultiplier = 0.25,
			Duration = 8, -- the buff ends after 8 s if unused
			New = true,
			Cooldown = 40,
		},
	},
	starwoven = {
		Name = "Starwoven",
		Rarity = "Legendary",
		Weight = 2,
		Title = "whom the Waystones hum for",
		Blurb = "The rare child the old Waystones are said to hum for.",
		-- Light freckles in swirls, aurora hair tips, 3 orbiting motes (dots, never star polygons).
		Trait = { Stages = { [1] = "star_freckles", [6] = "star_hairtips", [12] = "star_motes", [18] = "star_ring" } },
		Passive = { Kind = "BonusCommonDrop", Value = 0.04 },
		Active = {
			Id = "origin_blink",
			Name = "Blink",
			Kind = "Dash",
			Distance = 14,
			Duration = 0.05, -- effectively a teleport; server validates the landing spot like a dodge
			Multiplier = 0,
			Cooldown = 60, -- no i-frames, unlike Gust Step
		},
	},
}

-- Draw order on the Awakening card and in the Origin Book (Common first).
Origins.Order = { "hearthfolk", "stonekin", "reedfolk", "rootborn", "moonmarked", "emberblood", "starwoven" }

-- Rarity rank for pity: a draw of rank >= N resets every counter <= N.
Origins.RarityRank = { Common = 0, Uncommon = 0, Rare = 1, Epic = 2, Legendary = 3 }

Origins.Draw = {
	CreationDraws = 3, -- free at the first Awakening; the player keeps any one of the three
	MaxTokens = 5,
	-- Pity (coordinator 2026-12-23): the Nth draw without that rarity or better is forced to it. When forced, the
	-- origin is picked by Weight among the origins of that rank or higher.
	Pity = { Rare = 5, Epic = 12, Legendary = 25 },
	-- Awakening token sources. Key = the profile Origin.Granted key, so each is paid once.
	Tokens = {
		Levels = { 5, 10, 15, 20 }, -- key "level<N>"
		Quests = { "main_thornback_hunt", "main_the_grey_blight" }, -- key "quest:<id>" (main 6 and main 12)
		LoginDay = 7, -- key "login7"
		-- One a week (UTC week = os.time() // 604800): the first Ancient Ruins clear OR world-boss kill of the week.
		Weekly = { Sources = { "DungeonClear", "WorldBossKill" } }, -- key "week:<n>"
		-- Free promo codes: key "code:<codeId>", at most one token per code.
	},
	-- Rolling the origin you already have: +1 Book count; counts 2, 4, 6 unlock trait colour variants 1-3.
	VariantAt = { 2, 4, 6 },
}

return Origins
