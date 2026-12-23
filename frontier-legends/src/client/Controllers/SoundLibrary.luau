-- Every audio asset id in one place (owner request): swap ids here, nothing else changes.
-- All ids are free, licensed Roblox Creator Store audio from Roblox's partner libraries only:
--   SFX: "ProSoundEffects" (Pro Sound Effects). Music and stings: "APMOfficial" (APM Music), "DistrokidOfficial".
-- No user uploads (those are often rips from other games). Picked by name and description through the Studio asset
-- search on 2026-12-16: nobody has listened to them yet. Ear-check in Studio and swap what sounds wrong.
-- Entry: { Ids = { assetId, ... } (one is picked at random), Volume, Pitch = { min, max }?, Region = { start, end }?
-- (seconds: plays only that slice of a longer file), MaxDistance? (3D sounds, studs) }.
-- An entry with an empty Ids list is silent (a slot still waiting for a sound; marked TODO).

local SoundLibrary = {}

local function id(n: number): string
	return "rbxassetid://" .. tostring(n)
end

SoundLibrary.Sfx = {
	-- Swings (EffectsController:Slash and the Bow/Staff attacks).
	SwingSword = { Ids = { id(9119710968) }, Volume = 0.45, Pitch = { 0.82, 0.92 } }, -- Swish Thin 5
	SwingDaggers = { Ids = { id(9119710806) }, Volume = 0.4, Pitch = { 1.15, 1.3 } }, -- Swish Thin 1
	SwingHeavy = { Ids = { id(9126229255) }, Volume = 0.55, Pitch = { 0.8, 0.9 }, Region = { 0, 0.7 } }, -- Whoosh By Fast
	BowRelease = { Ids = { id(9113166206), id(9113166218) }, Volume = 0.45, Pitch = { 1.0, 1.1 }, Region = { 0, 0.9 } },
	StaffCast = { Ids = { id(9126229255) }, Volume = 0.35, Pitch = { 1.35, 1.5 }, Region = { 0, 0.6 } }, -- TODO: a magic whoosh

	-- Hits on monsters (Effect "Hit").
	Hit = { Ids = { id(9113525643) }, Volume = 0.5, Pitch = { 1.25, 1.45 }, Region = { 0, 0.35 } }, -- Body Impact 4 (sliced)
	HitArrow = { Ids = { id(9113162983) }, Volume = 0.5, Pitch = { 1.0, 1.1 }, Region = { 0.9, 1.9 } }, -- Arrow In And Hit 4
	HitHeavy = { Ids = { id(9125669419), id(9125669515) }, Volume = 0.5, Pitch = { 0.8, 0.9 }, Region = { 0, 0.8 } },
	Crit = { Ids = { id(9125669419), id(9125669267) }, Volume = 0.5, Pitch = { 1.15, 1.25 }, Region = { 0, 0.8 } },
	GuardBlocked = { Ids = { id(9116542304), id(9116541944) }, Volume = 0.5, Pitch = { 0.95, 1.05 }, Region = { 0, 0.6 } },

	-- A Posture Break (elites and bosses): the parry's ringing clash, much lower and longer.
	PostureBreak = { Ids = { id(9119747138) }, Volume = 0.8, Pitch = { 0.6, 0.66 }, MaxDistance = 140 },

	-- The local player defending (Effect "PlayerHit").
	Parry = { Ids = { id(9119747138) }, Volume = 0.6, Pitch = { 1.05, 1.15 } }, -- Sword Impact 202, a ringing clash
	Block = { Ids = { id(9116668848), id(9116669675) }, Volume = 0.5, Pitch = { 0.9, 1.0 }, Region = { 0, 0.6 } },
	Hurt = { Ids = { id(9113525643) }, Volume = 0.5, Pitch = { 0.9, 1.0 }, Region = { 0, 0.4 } }, -- Body Impact 4
	Dodge = { Ids = { id(9126229255) }, Volume = 0.4, Pitch = { 1.15, 1.25 }, Region = { 0, 0.6 } },

	-- Monsters.
	MonsterDeath = { Ids = {}, Volume = 0.5 }, -- TODO: no licensed creature death found yet
	BossDeath = { Ids = { id(9125669515) }, Volume = 0.7, Pitch = { 0.55, 0.6 } }, -- TODO: a roar (none in the partner libraries)
	BossFall = { Ids = { id(9119042093) }, Volume = 0.9, Pitch = { 0.6, 0.66 }, MaxDistance = 180 }, -- Shale Break 12 (2 s)

	-- Boss moves, played when the wind-up starts (payload.Sound). Each move has its own sound, so a player can learn
	-- them by ear: metal and stone for the Warden, wood and earth for the Guardian.
	WardenSlam = { Ids = { id(9125669419) }, Volume = 0.7, Pitch = { 0.6, 0.65 }, MaxDistance = 160 },
	WardenBash = { Ids = { id(9116542304) }, Volume = 0.7, Pitch = { 0.7, 0.75 }, Region = { 0, 0.6 }, MaxDistance = 160 },
	WardenRush = { Ids = { id(9126229255) }, Volume = 0.8, Pitch = { 0.5, 0.55 }, MaxDistance = 160 },
	WardenWhirlwind = { Ids = { id(9126229255) }, Volume = 0.8, Pitch = { 0.36, 0.4 }, MaxDistance = 160 },
	WardenShieldUp = { Ids = { id(9119747138) }, Volume = 0.7, Pitch = { 0.78, 0.82 }, MaxDistance = 160 },
	WardenLastStand = { Ids = { id(9119042093) }, Volume = 0.9, Pitch = { 0.8, 0.84 }, MaxDistance = 200 },
	WardenCall = { Ids = { id(9113888382) }, Volume = 0.8, Pitch = { 0.5, 0.54 }, MaxDistance = 180 },
	ShieldClang = { Ids = { id(9119747138) }, Volume = 0.6, Pitch = { 0.88, 0.96 }, Region = { 0, 0.9 }, MaxDistance = 120 },
	GuardianRootSlam = { Ids = { id(9120817644) }, Volume = 0.8, Pitch = { 0.6, 0.66 }, MaxDistance = 180 }, -- Wood Crack 3
	GuardianVolley = { Ids = { id(9120965080) }, Volume = 0.7, Pitch = { 1.1, 1.2 }, MaxDistance = 180 }, -- Wood Splinter 1
	GuardianStomp = { Ids = { id(9125669515) }, Volume = 0.8, Pitch = { 0.5, 0.54 }, MaxDistance = 180 },
	GuardianSporeRing = { Ids = { id(9112780561) }, Volume = 0.6, Pitch = { 0.7, 0.7 }, Region = { 0, 1.4 }, MaxDistance = 180 },
	GuardianWrath = { Ids = { id(9119042093) }, Volume = 0.9, Pitch = { 0.45, 0.5 }, MaxDistance = 220 },
	GuardianPrison = { Ids = { id(9120817644) }, Volume = 0.8, Pitch = { 0.42, 0.46 }, MaxDistance = 180 },
	GuardianSprouts = { Ids = { id(9120965080) }, Volume = 0.6, Pitch = { 0.7, 0.76 }, MaxDistance = 180 },

	-- Nature (AmbientLife).
	BirdTakeoff = { Ids = { id(9113444620) }, Volume = 0.4, Pitch = { 1.1, 1.3 }, MaxDistance = 70 }, -- Pigeon Two 1 (2.1 s)

	-- Meadow small games (I's client sets the pitch of the Note* sounds per stone or frog).
	NoteStone = { Ids = { id(9126072040) }, Volume = 0.5 }, -- Synth Sparkle Tone 1 (one bell note, 1.5 s)
	NoteFrog = { Ids = {}, Volume = 0.5 }, -- TODO: no frog in the partner libraries (only user uploads)
	Splash = { Ids = { id(9125702987) }, Volume = 0.5 }, -- Mud Puddle Splash 16 (1.9 s)
	FireLight = { Ids = { id(9112780561) }, Volume = 0.5, Region = { 0, 1.4 } }, -- Fire Whoosh 1: a 49 s loop, slice only
	Horn = { Ids = { id(9113888382) }, Volume = 0.6, Pitch = { 0.7, 0.7 } }, -- Conch Shell 2 (1.7 s), until a real horn

	-- Mounts (MountController, I).
	Hoof = { Ids = { id(9113525643) }, Volume = 0.16, Pitch = { 1.5, 1.8 }, Region = { 0, 0.18 }, MaxDistance = 60 }, -- a short body thud until a real hoof step turns up
	MountCall = { Ids = { id(9113442509) }, Volume = 0.5, Pitch = { 0.98, 1.06 }, MaxDistance = 80 }, -- Billy Goat 1 (1.1 s)

	-- The Awakening (2D): one low, slow bell note as the light climbs the stone, a slightly higher one at the end.
	-- Never a jingle, and the same for every rarity.
	AwakenLight = { Ids = { id(9126072040) }, Volume = 0.4, Pitch = { 0.5, 0.5 } }, -- Synth Sparkle Tone 1
	AwakenDone = { Ids = { id(9126072040) }, Volume = 0.4, Pitch = { 0.75, 0.75 } },

	-- UI and rewards (2D).
	Click = { Ids = { id(9113885761) }, Volume = 0.35, Pitch = { 1.0, 1.08 } }, -- Computer Track Ball 57 (0.1 s)
	PanelOpen = { Ids = { id(9119710806) }, Volume = 0.18, Pitch = { 1.5, 1.6 } }, -- Swish Thin 1, soft and high
	Loot = { Ids = { id(9113849100) }, Volume = 0.4, Pitch = { 1.05, 1.2 }, Region = { 0, 0.7 } }, -- Coins In Pocket 1
	RareLoot = { Ids = { id(94590027038118) }, Volume = 0.45, Pitch = { 1.1, 1.1 } }, -- Victorious Journey Sting (APM)
	LevelUp = { Ids = { id(94590027038118) }, Volume = 0.55 },
	QuestComplete = { Ids = { id(94590027038118) }, Volume = 0.45, Pitch = { 1.06, 1.06 } },
}

-- Zone music (SoundController picks the track; 2 s crossfade). Looped.
SoundLibrary.Music = {
	Town = { Id = id(1837143003), Volume = 0.35 }, -- "Rois et Seigneurs" (APM): medieval court
	Meadow = { Id = id(85969208619178), Volume = 0.3 }, -- "Follow Your Own Path" (DistroKid)
	Forest = { Id = id(91587908006120), Volume = 0.3 }, -- "Drift beneath" (DistroKid): mysterious
	Ruins = { Id = id(96727522170625), Volume = 0.3 }, -- "strange hallway" (DistroKid): cave and Ruins
	Boss = { Id = id(9043602056), Volume = 0.4 }, -- "Ghost Ship (a 60)" (APM): fantasy action orchestral
}

-- Nature loops (AmbientLife; an `Ambient` box with Effect = "Sound", Sound = the key). All ProSoundEffects, searched on
-- 2026-12-23, not listened to yet. Near: full volume within, Far: silent beyond (studs). DayOnly: rests at night.
SoundLibrary.Ambient = {
	Waterfall = { Id = id(9120550276), Volume = 0.6, Near = 40, Far = 170 }, -- Waterfall Cu 2, 55.6 s (as in HorizonVfx)
	Stream = { Id = id(9119646356), Volume = 0.35, Near = 10, Far = 60 }, -- Stream Bed 2, 41.7 s (not marked as a loop)
	Birds = { Id = id(9112831292), Volume = 1.1, Near = 30, Far = 140, DayOnly = true }, -- Morning Birds 1, 36 s loop
	-- TODO: the partner libraries have no clean wind. This one is wind through vines with light insects and very distant
	-- traffic (Farmland Presence 1, 36 s loop); quiet on purpose.
	-- Both Birds and Wind are very quiet files (measured in Play), hence the volumes above 1.
	Wind = { Id = id(9112777807), Volume = 1.2, Near = 30, Far = 120 },
}

return SoundLibrary
