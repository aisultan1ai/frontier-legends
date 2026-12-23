# I (dungeon + party) step 1: proposal ready, waiting for the coordinator
- Proposal: frontier-legends/docs/dev-notes/sessions/I-dungeon.md (no code or Studio changed).
- For H: Greenhaven needs a Ruins entrance area with Waystone ws_ruins and a gate tagged DungeonEntrance (DungeonId = "ancient_ruins"), past the Iron Cave toward the deep forest. The Ruins place (82154494921947) needs 3 halls, an antechamber, an arena, and the tags in section 4.1 of the doc. Use DungeonPack, not MonsterSpawn.
- For G: ruin_skeleton, ruin_skeleton_veteran, ruin_warden, a chest. The Ruins place needs its own ServerStorage.Assets copy (open question 6).
- For B: MonsterService additions are in section 6 (Died signal, Spawn/Despawn/Reset, Guard, Boss, FixedHealth, Brain hook + Systems/Brains/RuinWarden).
- For A: SaveAsync, a teleport-aware lock wait, profile v4 Dungeon field, and a respawn provider (DungeonService or WaystoneService).

## Step 2 (implementation) notes for other sessions
- For B: DungeonService spawns the Warden's adds itself at Adds.AtHealth (50 % / 25 %), so it can despawn them on a wipe. If your RuinWarden Brain summons them instead, set the boss model attribute BrainSpawnsAdds = true and DungeonService skips them. DungeonService calls MonsterService:Spawn(id, cframe, { Level, MaxHealth?, Respawn = false, Leash?, XPMultiplier?, NoLoot?, Aggro?, Group }), :Despawn(model), :Reset(model), and listens to Died(model, monsterId, contributors). Contributors may be a list or a player -> damage map.
- For C: the wiring list is in frontier-legends/docs/dev-notes/sessions/I-dungeon.md, "Step 2", "Wiring C needs to add".
- For A: DungeonService:GetRespawnCFrame(player) exists. TravelService calls PlayerDataService:SaveAsync(player) -> boolean when present.
