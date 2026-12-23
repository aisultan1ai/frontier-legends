--!strict
-- World bosses on the hub (GDD 9.1, 9.4). WorldBossService (server, hub only) schedules, scales and rewards them;
-- the boss's own Brain (Systems/Brains) runs the fight. Design: B-combat-monsters-loot.md "Forest Guardian design".
-- Owner decisions (2026-12-15):
--   everyone on the server may fight and loot (personal loot, contribution rules);
--   first awakening Announce s after the first UnlockQuest finish on a server, then every Interval s;
--   health is PerParticipant x participants at engage, and during phase 1 it is topped up for players who join
--   (TopUpInPhase1, keeping the health fraction), within Min/MaxParticipants;
--   full loot once per UTC day, reduced after; no Waystone at the glade; one shared gate for everyone.
-- Times are seconds, distances studs, HealPerSecond a fraction of MaxHealth.

local WorldBosses = {
	forest_guardian = {
		MonsterId = "forest_guardian",
		UnlockQuest = "heart_planting", -- the last quest of "Сердце леса" (E), turned in at npc_heartwood
		Interval = 2700, -- 45 min between the end of one appearance and the next
		Announce = 300, -- server-wide warning 5 min before
		AnnounceAgain = 60, -- and again 1 min before
		IdleDespawn = 600, -- no engage for 10 min: it sinks back (Fled)
		FightLimit = 900, -- 15 min after engage: it sinks back with no loot (Fled)
		ResetDelay = 15, -- no living player in the arena for 15 s: full reset
		EngageDwell = 2, -- s inside the fight circle that counts as engage
		Health = { PerParticipant = 30000, MinParticipants = 2, MaxParticipants = 10, TopUpInPhase1 = true },
		Contribution = { DamageShare = 0.01, MinArenaTime = 30 },
		XP = 4000,
		Phases = { 0.70, 0.35 },
		Intro = { Time = 3, Title = "Forest Guardian", Subtitle = "Heart of the Whispering Wood" },
		Enrage = { After = 480, Speed = 1.15 }, -- 8 min
		RootSlam = { Length = 40, Width = 6, WindUp = 1.2, Damage = 70 },
		ThornVolley = { Range = 26, Angle = 70, WindUp = 1.0, Damage = 45 },
		Sprouts = {
			MonsterId = "guardian_sprout",
			Base = 3,
			PerParticipants = 3,
			Max = 6,
			Level = 18,
			HealPerSecond = 0.002,
			Telegraph = 1.5,
			AtHealth = { 1.0, 0.70, 0.35 },
		},
		RootPrison = {
			Every = 20,
			WindUp = 1.0,
			Radius = 3.5,
			Duration = 8,
			Monster = "guardian_root",
			CrushDamage = 90,
			Struggle = { Taps = 6, TapGap = 0.3, HoldGap = 0.5 }, -- the prisoner's own way out (remote RootStruggle)
		},
		SporeRing = {
			Every = 16,
			WindUp = 1.0,
			StartRadius = 4,
			EndRadius = 48,
			Speed = 14,
			Width = 3,
			Damage = 50,
			Slow = { Amount = 0.4, Duration = 2 },
		},
		ThornWall = {
			Radius = 28,
			Warning = 5,
			RaiseTime = 4,
			DamagePerSecond = 25,
			Step2 = { AtHealth = 0.15, Radius = 24 },
		},
		Wrath = {
			Every = 24,
			WindUp = 3.0,
			SafeBase = 3,
			SafePerParticipants = 4,
			SafeMax = 5,
			SafeRadius = 4.5,
			Damage = 220,
			ExposedTime = 5,
			ExposedBonus = 0.5,
		},
		Rewards = {
			Full = "boss_forest_guardian_full",
			Reduced = "boss_forest_guardian_reduced",
			Blueprint = { Item = "blueprint_elemental", Chance = 0.25, PityKills = 4, Counter = "GuardianBlueprintPity" },
		},
	},
}

return WorldBosses
