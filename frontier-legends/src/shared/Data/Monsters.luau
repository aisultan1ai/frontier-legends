--!strict
-- Monster definitions the client may see (GDD 9.2). Loot tables live on the server only.
-- Look describes the placeholder shape used until real models arrive.
-- Behavior: "Passive" (fights back only), "Aggressive" (attacks within AggroRange), "Flee" (never attacks, runs from
--   players within FleeRange; Attack = nil).
-- Attack.Kind (default "Melee"): "Melee" = circle in front after WindUp (existing);
--   "Charge" = line telegraph Distance x Width for WindUp, then the monster rushes Distance at ChargeSpeed and hits
--   every player on the line once;
--   "Projectile" = after WindUp shoots at the target (Speed, Range); on hit applies Slow = { Amount, Duration } to
--   the player. Melee range still uses Range; projectile monsters keep their distance at Range * 0.8.
-- Skinnable: after death a carcass stays CarcassTime seconds; contributors can skin it once each (Hunter profession,
--   GDD 6.4): Item x Count (+1 per Balance.Skinning.BonusEvery Hunter levels), Hunter XP. Level = Hunter level needed.
-- Pack: spawn markers of this monster spawn in groups of Pack[1]..Pack[2] around one point (wolves, GDD 9.2).

local Monsters = {
	forest_slime = {
		Name = "Forest Slime",
		Level = { 1, 3 },
		Behavior = "Passive", -- attacks only after being hit
		HealthMultiplier = 1,
		XP = { 15, 15 }, -- at min level, at max level
		MoveSpeed = 8,
		AggroRange = 0,
		Attack = { Damage = 6, Range = 4, WindUp = 0.6, Cooldown = 1.8 },
		Look = { Shape = "Ball", Size = Vector3.new(3, 3, 3), Color = Color3.fromRGB(110, 190, 90), Transparency = 0.2 },
	},
	wild_wolf = {
		Name = "Wild Wolf",
		Level = { 3, 6 },
		Pack = { 2, 3 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 35, 55 },
		MoveSpeed = 16,
		AggroRange = 30,
		Attack = { Damage = 9, Range = 5, WindUp = 0.6, Cooldown = 2.0 }, -- softened: packs of 3 were deadly at L4-7 (slice 4 playtest)
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 1, XP = 12 },
		Look = { Shape = "Block", Size = Vector3.new(2, 2.5, 5), Color = Color3.fromRGB(120, 120, 125), Transparency = 0 },
	},
	thornback_boar = {
		Name = "Thornback Boar",
		Level = { 6, 9 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 70, 95 },
		MoveSpeed = 14,
		AggroRange = 28,
		Attack = { Kind = "Charge", Damage = 24, Range = 16, WindUp = 0.8, Cooldown = 3, Distance = 18, Width = 4, ChargeSpeed = 45 },
		Skinnable = { Item = "part_wolf_pelt", Count = 1, Level = 2, XP = 18 },
		Look = { Shape = "Block", Size = Vector3.new(3, 3, 5.5), Color = Color3.fromRGB(105, 75, 55), Transparency = 0 },
	},
	cave_spider = {
		Name = "Cave Spider",
		Level = { 8, 12 },
		Behavior = "Aggressive",
		HealthMultiplier = 1,
		XP = { 90, 130 },
		MoveSpeed = 15,
		AggroRange = 26,
		Attack = { Kind = "Projectile", Damage = 18, Range = 24, WindUp = 0.6, Cooldown = 2.4, Speed = 60, Slow = { Amount = 0.4, Duration = 2.5 } },
		Look = { Shape = "Block", Size = Vector3.new(4, 1.6, 4), Color = Color3.fromRGB(60, 55, 70), Transparency = 0 },
	},
	meadow_rabbit = {
		Name = "Meadow Rabbit",
		Level = { 1, 1 },
		Behavior = "Flee", -- harmless, gives no XP; needed later for the Rabbit Kingdom secret (GDD 2.3)
		HealthMultiplier = 0.3,
		XP = { 0, 0 },
		MoveSpeed = 18,
		AggroRange = 0,
		FleeRange = 14,
		Attack = nil,
		Look = { Shape = "Ball", Size = Vector3.new(1.6, 1.6, 1.6), Color = Color3.fromRGB(205, 190, 170), Transparency = 0 },
	},
	-- Training Ground (GDD 2.2): never moves (MoveSpeed 0), hits back slowly with a long telegraph so new players
	-- can practise dodge, block and parry. Tiny XP, no loot table.
	training_dummy = {
		Name = "Training Dummy",
		Level = { 1, 1 },
		Behavior = "Passive",
		HealthMultiplier = 2,
		XP = { 2, 2 },
		MasteryCap = 3, -- hitting dummies gives weapon mastery only below this mastery level
		MoveSpeed = 0,
		AggroRange = 0,
		Attack = { Damage = 3, Range = 5, WindUp = 1.0, Cooldown = 2.5 },
		Look = { Shape = "Block", Size = Vector3.new(2.5, 5, 2.5), Color = Color3.fromRGB(150, 110, 70), Transparency = 0 },
	},
}

return Monsters
