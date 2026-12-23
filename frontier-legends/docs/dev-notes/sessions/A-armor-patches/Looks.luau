--!strict
-- Data/Looks (draft by A, 2026-12-23; for the coordinator to land at src/shared/Data/Looks.luau). The game's own
-- avatar: one standard body for everyone, plus the Look choices (profile Look = ids into these tables). C and G own
-- the lists from here on; CharacterService only reads them. Free or our own assets only: every hair and outfit is a
-- code-built stand-in until G's model exists (Model = name under ServerStorage.Assets.Hair), every face is the
-- built-in Roblox face until our decals exist (Texture = face decal, Eyes = eye layer tinted by EyeColor).

local Looks = {}

-- The standard body (HumanoidDescription fields; body part ids 0 = the default R15 block parts). Same for everyone,
-- every origin, forever: hitboxes, grips, animations and armour models are made for exactly this body.
Looks.Body = {
	Scales = {
		HeightScale = 1.05,
		WidthScale = 1.05,
		DepthScale = 1.0,
		HeadScale = 1.0,
		BodyTypeScale = 0.3,
		ProportionScale = 0,
	},
	Parts = { Head = 0, Torso = 0, LeftArm = 0, RightArm = 0, LeftLeg = 0, RightLeg = 0 },
}

-- New profiles and repairs. Must match the PlayerDataService v9 template.
Looks.Default = {
	Hair = "hair_01",
	HairColor = "hc_brown",
	Face = "face_01",
	EyeColor = "eye_brown",
	Skin = "skin_06",
	Outfit = "outfit_traveller",
}

-- 12 styles (E: 6 short or medium, 6 long or tied; all leave room for Reedfolk ears). StandIn = Short, Long or Tied.
Looks.Hair = {
	hair_01 = { Name = "Crop", StandIn = "Short", Order = 1 },
	hair_02 = { Name = "Swept", StandIn = "Short", Order = 2 },
	hair_03 = { Name = "Tousled", StandIn = "Short", Order = 3 },
	hair_04 = { Name = "Undercut", StandIn = "Short", Order = 4 },
	hair_05 = { Name = "Shoulder", StandIn = "Long", Order = 5 },
	hair_06 = { Name = "Fringe", StandIn = "Short", Order = 6 },
	hair_07 = { Name = "Long", StandIn = "Long", Order = 7 },
	hair_08 = { Name = "Braid", StandIn = "Tied", Order = 8 },
	hair_09 = { Name = "Topknot", StandIn = "Tied", Order = 9 },
	hair_10 = { Name = "Tail", StandIn = "Tied", Order = 10 },
	hair_11 = { Name = "Mane", StandIn = "Long", Order = 11 },
	hair_12 = { Name = "Twin braids", StandIn = "Tied", Order = 12 },
}

Looks.HairColor = {
	hc_black = { Name = "Black", Color = Color3.fromRGB(30, 26, 24), Order = 1 },
	hc_darkbrown = { Name = "Dark brown", Color = Color3.fromRGB(58, 38, 26), Order = 2 },
	hc_brown = { Name = "Brown", Color = Color3.fromRGB(96, 64, 40), Order = 3 },
	hc_auburn = { Name = "Auburn", Color = Color3.fromRGB(128, 54, 34), Order = 4 },
	hc_copper = { Name = "Copper", Color = Color3.fromRGB(176, 92, 48), Order = 5 },
	hc_blond = { Name = "Blond", Color = Color3.fromRGB(214, 176, 112), Order = 6 },
	hc_ash = { Name = "Ash", Color = Color3.fromRGB(150, 140, 128), Order = 7 },
	hc_white = { Name = "White", Color = Color3.fromRGB(226, 222, 214), Order = 8 },
	hc_slate = { Name = "Slate blue", Color = Color3.fromRGB(82, 98, 132), Order = 9 },
	hc_moss = { Name = "Moss", Color = Color3.fromRGB(86, 110, 70), Order = 10 },
}

-- 8 faces. Until our decals exist they all use the built-in Roblox face (FaceId 0 / no Texture).
Looks.Face = {
	face_01 = { Name = "Steady", Order = 1 },
	face_02 = { Name = "Bright", Order = 2 },
	face_03 = { Name = "Stern", Order = 3 },
	face_04 = { Name = "Calm", Order = 4 },
	face_05 = { Name = "Keen", Order = 5 },
	face_06 = { Name = "Gentle", Order = 6 },
	face_07 = { Name = "Fierce", Order = 7 },
	face_08 = { Name = "Wry", Order = 8 },
}

Looks.EyeColor = {
	eye_brown = { Name = "Brown", Color = Color3.fromRGB(92, 62, 38), Order = 1 },
	eye_dark = { Name = "Dark", Color = Color3.fromRGB(44, 32, 26), Order = 2 },
	eye_hazel = { Name = "Hazel", Color = Color3.fromRGB(132, 104, 56), Order = 3 },
	eye_green = { Name = "Green", Color = Color3.fromRGB(70, 122, 70), Order = 4 },
	eye_blue = { Name = "Blue", Color = Color3.fromRGB(70, 112, 170), Order = 5 },
	eye_grey = { Name = "Grey", Color = Color3.fromRGB(128, 136, 144), Order = 6 },
	eye_amber = { Name = "Amber", Color = Color3.fromRGB(192, 132, 40), Order = 7 },
	eye_violet = { Name = "Violet", Color = Color3.fromRGB(120, 86, 160), Order = 8 },
}

-- 12 tones, very light to very dark. Never tied to an origin.
Looks.Skin = {
	skin_01 = { Name = "Porcelain", Color = Color3.fromRGB(250, 224, 206), Order = 1 },
	skin_02 = { Name = "Fair", Color = Color3.fromRGB(240, 206, 180), Order = 2 },
	skin_03 = { Name = "Light", Color = Color3.fromRGB(232, 190, 158), Order = 3 },
	skin_04 = { Name = "Rose", Color = Color3.fromRGB(224, 176, 146), Order = 4 },
	skin_05 = { Name = "Sand", Color = Color3.fromRGB(214, 164, 124), Order = 5 },
	skin_06 = { Name = "Warm", Color = Color3.fromRGB(204, 150, 112), Order = 6 },
	skin_07 = { Name = "Olive", Color = Color3.fromRGB(184, 136, 96), Order = 7 },
	skin_08 = { Name = "Tan", Color = Color3.fromRGB(164, 114, 78), Order = 8 },
	skin_09 = { Name = "Bronze", Color = Color3.fromRGB(140, 94, 62), Order = 9 },
	skin_10 = { Name = "Umber", Color = Color3.fromRGB(112, 74, 50), Order = 10 },
	skin_11 = { Name = "Deep", Color = Color3.fromRGB(86, 56, 40), Order = 11 },
	skin_12 = { Name = "Ebony", Color = Color3.fromRGB(62, 42, 32), Order = 12 },
}

-- Outfits: the look under the armour. Torso / Legs / Arms = body colours (Arms nil = skin), Trim and Accent colour
-- the stand-in parts (Traveller, Tabard, Leathers, Cloak, Robe). Shirt / Pants = optional our-own classic clothing ids.
Looks.Outfit = {
	outfit_traveller = {
		Name = "Traveller's clothes",
		Torso = Color3.fromRGB(214, 200, 172),
		Legs = Color3.fromRGB(112, 84, 60),
		Trim = Color3.fromRGB(86, 62, 44),
		Accent = Color3.fromRGB(150, 120, 80),
		StandIn = "Traveller",
		Order = 1,
	},
	outfit_sword = {
		Name = "Shieldbearer's Tabard",
		School = "Sword",
		Torso = Color3.fromRGB(150, 154, 162), -- mail shirt
		Arms = Color3.fromRGB(150, 154, 162),
		Legs = Color3.fromRGB(70, 56, 46),
		Trim = Color3.fromRGB(86, 62, 44),
		Accent = Color3.fromRGB(200, 65, 58),
		StandIn = "Tabard",
		Order = 2,
	},
	outfit_daggers = {
		Name = "Shadowstep Leathers",
		School = "Daggers",
		Torso = Color3.fromRGB(86, 60, 120),
		Legs = Color3.fromRGB(48, 42, 56),
		Trim = Color3.fromRGB(40, 34, 44),
		Accent = Color3.fromRGB(122, 79, 181),
		StandIn = "Leathers",
		Order = 3,
	},
	outfit_bow = {
		Name = "Ranger's Cloak",
		School = "Bow",
		Torso = Color3.fromRGB(112, 92, 64),
		Legs = Color3.fromRGB(78, 70, 54),
		Trim = Color3.fromRGB(86, 62, 44),
		Accent = Color3.fromRGB(78, 154, 74),
		StandIn = "Cloak",
		Order = 4,
	},
	outfit_staff = {
		Name = "Apprentice's Robe",
		School = "Staff",
		Torso = Color3.fromRGB(44, 72, 132),
		Arms = Color3.fromRGB(44, 72, 132),
		Legs = Color3.fromRGB(58, 56, 66),
		Trim = Color3.fromRGB(196, 200, 210), -- silver rune trim
		Accent = Color3.fromRGB(60, 120, 200),
		StandIn = "Robe",
		Order = 5,
	},
}

-- The outfit a school's weapon rack grants on the first visit.
Looks.SchoolOutfit = {
	Sword = "outfit_sword",
	Daggers = "outfit_daggers",
	Bow = "outfit_bow",
	Staff = "outfit_staff",
}

return Looks
