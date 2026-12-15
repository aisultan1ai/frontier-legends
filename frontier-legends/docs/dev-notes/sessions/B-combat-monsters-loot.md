# Session B (combat, monsters, loot): wire-level details for C and the coordinator

Files: src/server/Systems/DamageCalculator.luau, src/server/Services/{CombatService,MonsterService,LootService}.luau,
src/server-data/LootTables.luau.

What the client sees from the server (session C):
- `Effect("Swing", ...)` goes to nearby players EXCEPT the attacker (the attacker already did its own local `:Slash`).
  `Combo` = 1..3 for Attack, always 1 for Heavy and Skill.
- `Effect("Hit")` and `Effect("PlayerHit")` go to everyone nearby, the attacker or victim included (damage numbers).
  PlayerHit Result: "Hit" | "Blocked" | "GuardBreak" | "Dodged" | "Parried"; Amount is 0 for Dodged and Parried.
- `Effect("Telegraph")`: Position is on the ground (bottom of the monster), a disc in front of the monster.
  No cancel event: when a Shield Bash or a parry interrupts a wind-up, the disc just runs out.
- `Notify("Loot", { Gold = n, Items = { { Id = "part_slime_gel", Count = 2 } } })`: keyed fields Id and Count, not a {id, count} array.
  Only sent when something was given. Gold = 0 is possible when only items dropped.
- `Correction(action, reason)`: reasons as in CONTRACTS.md. Attack spam faster than AttackInterval gives "Cooldown";
  attacking during Heavy or a skill's recovery gives "Busy". Server timers allow Balance.LatencyGrace early.
  BlockEnd is never rejected. Replayed or old seq numbers are dropped with no Correction.
- Monster models: `workspace.Runtime.Monsters`, root part `HumanoidRootPart` (anchored, no Humanoid), two "Eye" parts.
  Attributes MonsterId, Level, Health, MaxHealth. On death the model is unparented (pooled) and re-parented on respawn.
- Guard break stun is server-only: there is no attribute or event for "stunned" yet, and WalkSpeed is not changed.

## Slice 2 (GatheringService, ForgeService)
- Gather prompts are named "GatherPrompt" and are parented to the node part (for a Model, its PrimaryPart or first BasePart).
  The prompt itself also carries attributes Interaction = "Gather" and NodeId, so the client can map prompt -> node directly.
- NodeState(nodeId, readyIn) is also re-sent when a player triggers a node that is still empty (resync).
- Forge prompt is named "ForgePrompt", HoldDuration 0, Interaction = "Forge".
- ForgeResult Text examples: "Smelted 3 × Iron Ingot", "Crafted Iron Sword & Shield (Fine)", "Iron Sword & Shield is now +4",
  "Enhancement to +7 failed. Iron Sword & Shield stays +6; the next try is 5% more likely",
  "Dismantled Iron Sword & Shield: 1 × Iron Ingot". Enhance sends Level = the item's level after the try (unchanged on fail).
- Errors are Notify("Message"), e.g. "Move closer to the Forge", "Need 6 × Iron Ingot (have 2)", "Requires Blacksmith level 10",
  "Need 450 Gold", "Inventory is full", "Unequip it first".

## Slice 3 (all schools, projectiles)
- Effect("Projectile") goes to nearby players except the owner; Effect("ProjectileEnd") goes to everyone nearby (owner included)
  with { Id, Owner = userId, Position, Kind, Explode? }. Ids are server-side integers; the owner's local shot has no server Id,
  so the client should match ProjectileEnd to its own oldest in-flight shot of the same Kind (Owner == LocalPlayer.UserId).
  Multi Shot sends 5 separate Projectile/ProjectileEnd pairs.
- Effect radius for projectiles is 160 studs (melee effects stay 120).
- Effect("Dash") excludes the dasher. Effect("Buff") goes to everyone nearby, the caster included.
- Player attributes StanceUntil / SmokeUntil / CounterUntil hold workspace:GetServerTimeNow() end times; reset to 0 on respawn
  and when a Counter is consumed.
- Swing Kind = "Skill" is sent for Melee, Projectile and Heal skills; Dash, Buff and Counter send Dash/Buff instead.
- Mastery XP: fractions carry over per school, MasteryService:AddXP gets whole numbers only.

## Slice 4 (session B): wire-level notes
- `Effect("TelegraphLine", { Position, Direction, Length, Width, Duration })` (boar Charge wind-up), sent to players within 120 studs:
  - Position = START of the line, on the ground under the monster's center (not the middle of the rectangle).
  - Direction = flat unit vector (Y = 0). The rectangle runs from Position to Position + Direction * Length; Width is the full width.
  - Length = Attack.Distance + half the body length (18 + 2.75 for the boar). Duration = Attack.WindUp (0.8 s). Then the boar rushes at 45 studs/s.
- Monster projectiles: `Effect("Projectile", { Id, Owner = 0, Kind = "Web", Origin, Direction, Speed, Range })` goes to EVERY nearby player
  (Owner 0 = no player owner, so nobody predicts it locally). `ProjectileEnd` as before (Kind "Web", reason not sent).
  Direction is 3D (aimed at the target's root), Speed = 60, Range ≈ 30 studs.
- The spider's web slows: CombatService.DamagePlayer(opts.Slow) -> CharacterService:ApplySlow(player, 0.4, 2.5) on "Hit" or "Blocked"
  (not on Dodged/Parried/Countered). The player attributes SlowAmount/SlowUntil are session A's.
- Carcasses: `workspace.Runtime.Carcasses`, one Part per carcass (attribute MonsterId), with a ProximityPrompt
  ActionText "Skin", ObjectText = monster name, HoldDuration 1.2, MaxActivationDistance 10, RequiresLineOfSight false,
  prompt attribute `Interaction = "Skin"` (server-only; the client needs nothing). Removed after 20 s or once every contributor skinned.
  Success: `Notify("Loot", { Gold = 0, Items = {{ Id = "part_wolf_pelt", Count }} })`. Refusals: `Notify("Message", { Text })`.
- Monster attribute States are not replicated; the rabbit just runs (no new effect). Wolves spawn in packs of 2–3 and aggro together.
- GameEvents fired by B: Kill(monsterId) per contributor on death; Skin(monsterId); Gather(resourceId, count);
  Craft(outputId, count) for crafts AND smelts; Enhance(itemId, newLevel) on success only.
