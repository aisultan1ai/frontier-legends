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

## Models phase: monster movement animation and the carcass model (session B, 2026-12-15)
- New client module `src/client/Controllers/MonsterAnimator.luau` (Init/Start like the other controllers; no registry use).
  - Procedural gait on the static Rodin meshes: each RenderStepped, for monsters tagged `Monster` within 150 studs of the
    camera, it overrides `Visual:PivotTo` from the root's CFrame plus an offset: wolf/boar trot (bob, pitch and roll sway,
    scaled by speed), rabbit hops, spider skitter, slime bounce (offset only, no ScaleTo), idle breathing, smooth turning
    with a lean into turns, a lunge on `Telegraph` (melee wind-up) and a head-down brace on `TelegraphLine` (boar charge).
  - Amplitudes come from the root's Size (Look.Size x Scale); veterans step ~10% slower. Skips training_dummy and models
    with no Visual. State is dropped on untag / leaving the DataModel (pooling); the Visual is put back on its neutral
    pose when a monster goes out of range.
  - The server is unchanged: it still moves the whole model (root + Visual) with PivotTo, so the Visual is right without
    the client (far monsters, carcass clone). The client's override is local and drawn last; it uses the live root
    position (no positional smoothing), so a replicated server pose can differ from the drawn one only by the gait
    offset and the turn smoothing. If flicker ever shows: move only the root on the server (rec.Root.CFrame, plus the
    placeholder eyes) and let the client place the Visual for every monster.
- Carcass model: the code that the place runs (checked by byte size, 59611 before this change) already had the model
  carcass, and an in-memory dry run on live wolves built a correctly placed side-lying corpse; wolf kills in the owner's
  play session logged no "carcass model failed" warning. So the block seen in the Task 13 smoke check was most likely
  the invisible block part (it always exists as the prompt holder; with the model it has Transparency 1 and a child).
  Hardened anyway: the clone is named `Corpse`, is a ModelStreamingMode.Atomic unit (StreamingEnabled is on), a nil clone
  errors into the block fallback, and the carcass part has attribute `CarcassModel` = true (model) / false (block).

### Coordinator fix after the slice 5b smoke check (place v18)
- MonsterAnimator first used `Visual:PivotTo` on the client. The nested model's WorldPivot is not kept in step with the part CFrames the server replicates, so monsters the server had moved drifted: meshes ended 20-75 studs above their roots.
- Now each Visual part's offset from the neutral pose (root bottom centre) is captured once per Visual, and the parts are placed directly (`capture` / `place`). Never PivotTo a replicated nested model from the client.
- Checked in Play: after 20 s of wandering, 17 nearby monsters had their mesh within 0.56 studs of the root. The console was clean.

## Slice 5c: Elemental blueprint drop and the Tier-3 forge check (session B, 2026-12-15)
- **Veteran flag:** `MonsterService.die` reads the model attribute `Veteran` once (set in `applyVisual` at activate) and
  passes it to every contributor's `rewardPlayer` -> `LootService:Roll(player, monsterId, level, { Veteran = true })`.
  The 4th argument is optional (old callers unchanged). Only wild_wolf / thornback_boar / cave_spider at their top level
  (6 / 9 / 12) are veterans, and only when the `<id>_veteran` asset exists. Slimes, rabbits and the dummy never are.
- **Roll:** each contributor rolls on their own (same as the normal table). `Roll` no longer returns early for a veteran
  without a loot table (boar and spider have none), so they still roll the blueprint. The blueprint is added with
  `InventoryService:AddStack` and joins the same single `Notify("Loot")` as the normal drops.
- **Pity:** `data.Counters.ElementalPity` (created lazily). Per veteran kill: drop if `pity >= PityKills` or
  `rng < VeteranChance`. No drop: +1. Drop given: reset to 0 and `SaveNow`. Drop won but the inventory is full:
  the counter is set to at least `PityKills` (the next veteran kill drops it for sure) plus a Message
  "Inventory is full: no room for the Elemental Blueprint". With PityKills = 40, the 41st dry kill is guaranteed.
- **Persistence:** checked in PlayerDataService: `write` stores the whole `Data` table, `reconcile` only adds missing
  template keys and migrations never delete, so an unknown top-level `Counters` survives save, load and reconcile.
  It is not replicated with a Delta (the client does not need it), but the Snapshot contains it.
- **ForgeService:** nothing assumed tiers 0-2, no change needed. Craft checks Blacksmith 15, consumes the blueprint as a
  normal input, fee `floor(2500 * 0.1) = 250`. Quality at Blacksmith 15-19 is guaranteed Standard, 20 is Fine (delta 5);
  upgrade chance 0.20 (the Epic blueprint counts as "uncommon or rarer"). Enhance is tier-agnostic. Dismantle returns
  `floor(input * 0.3)`, so never the blueprint (no blueprint farming); about 1 of each other input.

## Slice 6: dungeon API in MonsterService, the Ruin Warden Brain, RollTable (session B, 2026-12-15)
Files: `MonsterService`, `CombatService` (dealDamage only), `LootService`, `server-data/LootTables`, new
`src/server/Systems/Brains/RuinWarden.luau`. Nothing loaded or run in Studio.

**MonsterService API (used by I's DungeonService)**
- `MonsterService.Died: Signal(model, monsterId, contributors: { Player })`: every kill, map monsters included.
  Fired after the model is unparented and before it is pooled (a handler's `:Spawn` never gets the same model back).
  Not fired by `:Despawn`.
- `:Spawn(id, cframe | Vector3, opts?) -> Model?`; opts `Level`, `MaxHealth`, `Leash`, `Respawn` (default false),
  `RespawnTime`, `XPMultiplier` (0 = no XP), `NoLoot`, `Aggro: Player`, `Group` (one Group aggros together, like a
  wolf pack), `Radius` (idle wander; default 0 = stands). The monster stands on the ground under the point (short
  ray from 3 studs above: dungeon ceilings) and faces the cframe's look. Pooled per id: a dead non-respawning
  monster waits for the next `:Spawn` of its id.
- `:Despawn(model) -> boolean`: no rewards, no Died. `:Spawn` monsters go to the pool; map monsters respawn later.
- `:Reset(model) -> boolean`: full health, back to its spawn point and facing, aggro / contributors / statuses /
  attacks cleared, a fresh Brain (whose Cleanup despawned the old adds).
- `:SetMaxHealth(model, hp) -> boolean` (extra): sets and fills max health, for scaling a boss at engage.
- `:ApplyDamage` now returns `(died, dealt)`; dealt is after the Guard, 0 when ignored (untargetable).
  `opts.From` = the attacker's position (CombatService passes the player's root).
- Model attributes: `Boss` (true), `Group`, `UntargetableUntil` (server time); the Warden Brain adds `Phase`,
  `ExposedUntil` and `BrainSpawnsAdds` (DungeonService then leaves the adds to the Brain).

**Data fields**
- `Guard`: front block in `ApplyDamage` when `opts.From` lies within `Angle` degrees of the facing: damage x
  (1 - Reduction) and `Effect("GuardBlock", { Position })` (front of the body). Down during WindUp / Charge / Stun,
  for `OpenAfterStrike` s after its own attack, and for max(stun, `BreakTime`) after any stun. Hits with Stagger,
  Stun or BreaksBlock land in full (the Shield Bash that breaks it is not halved). Burn ticks are never guarded.
- `Boss`: ignores Stun / Stagger / Slow (ApplyStatus and ApplyDamage opts), Taunt and the parry stun (`parryStun`);
  no leash (`rec.Leash = math.huge`, unless `:Spawn` passes one). DropAggro only clears its target (no return home).
- `FixedHealth`: max health unless `:Spawn` passes `MaxHealth`.
- `Brain`: `require(Systems.Brains[name]).new(body)`; `brain:Think(now, targets)` replaces `think` every AI tick
  while alive and not in WindUp / Charge / Stunned (MonsterService ends stuns itself); `brain:Cleanup()` on death,
  Despawn, Reset and Destroying. Brain monsters never sleep. A missing or failing Brain falls back to the generic AI.

**Body (the Brain's handle; reuse it for the Forest Guardian)**
State: `IsAlive, IsBusy, Position, GroundPosition, Look, Home, HalfLength, Health, MaxHealth, Target, SetTarget`.
Movement: `Face(point, instant?)` (turn rate as normal), `IsFacing`, `MoveTo(point, stop?, speed?)`, `Stop`,
`IsMoving`. Attacks: `CircleStrike{ Radius, WindUp, Damage, Center | Forward, Ticks, TickInterval, OnDone(completed) }`
(Telegraph disc; with Ticks > 1 a second Telegraph covers the tick window), `LineCharge{ Toward | Direction, Length,
Width, WindUp, Damage, Speed, OnDone }` (TelegraphLine + the boar rush code, now `runCharge`), `Telegraph(pos, r, t)`.
Self: `ApplyStatus(kind, params)` with no immunity check (the Exposed stun), `SetUntargetable(s)` (no damage, no
statuses, root CanQuery off so hitboxes and projectiles miss), `IsUntargetable`, `SetAttribute`. Others: `Spawn`,
`Despawn`, `IsMonsterAlive`.

**Ruin Warden Brain** (numbers from `Dungeons.ancient_ruins.Boss`)
- Arena-bound: targets are players inside the `BossArena` part nearest its home (fallback 60 studs from home);
  with none it walks home and keeps its health (wipes are DungeonService's, through `:Reset`).
- Phase 1: Slam (disc Radius 9 centred 4.5 ahead, WindUp 1.0, 45), Slam, Rush (at the farthest player; 30 x 6,
  WindUp 1.2, 60, speed 55), 2.5 s (Attack.Cooldown) between attacks. Kiting out of Slam reach for 4 s brings the
  Rush early.
- 50 %: phase 2 and Call of the Ruins: 2 s untargetable, Telegraph r3 at each add point (BossAdds parts within 150
  studs, shuffled, reused with an offset; else a ring of 12), after 1.5 s `ruin_skeleton` L13 x min(5, 1 + players),
  XP 0, NoLoot, Leash HallLeash, Group "ruin_warden_adds", each aggroed on a player in the arena.
  25 %: a second Call only if fewer than 2 adds are alive.
- Phase 2: Whirlwind first 6 s after the Call, then every 18 s: Telegraph r14, 1.5 s, 3 ticks x 30 every 0.5 s;
  if it ran to the end: Stun 4 s + Mark 0.5 for 4 s on itself (Exposed), attribute ExposedUntil.
- Tuning not in Data yet (constants at the top of the Brain): roar 2 s, add telegraph 1.5 s, tick 0.5 s, kite 4 s.

**Loot**: `LootService:RollTable(player, tableId) -> { Gold, Items }?` (one Notify("Loot"); the caller checks room
first). The wolf's 3 % `stone_enhance_1` row is removed. I's tables (`ruin_skeleton`, both chests) reviewed: they
match the owner's answers (no Ancient Core row). DungeonService rolls the chest itself (with the blueprint pity),
so it does not need RollTable today.

# Forest Guardian design (session B, step 1: proposal only, 2026-12-15)
Status: **proposal, waiting for the coordinator and the owner**. No code or Studio changes.
Sources: GDD 2.2 (Forest Guardian Arena, levels 18-20), 9.1 (World Boss = a server event), **9.4** (the boss itself:
45-minute timer gated by the hidden chain, 3 phases, HP 30 000 x participants, contribution rules, personal loot),
5.4 (Posture), 6.1 (`part_guardian_bark`, `artifact_ancient_core`), 8.1 (Guardian Sprout pet), 10.1 ("Сердце леса"
is one of the 3 hidden chains). CONTRACTS Slice 5c moved the GDD's "Guardian T2+" weapon slot to the Elemental
tier, so the boss drops the Elemental blueprint instead of a Guardian blueprint.
This follows GDD 9.4 closely. Where it adds something (the sprout heal link, the numbers, the caps), it says so.

## 0. Decisions in one table
| Topic | Proposal |
|---|---|
| Where | Greenhaven (the hub place), the deep Whispering Forest, the **Guardian's Glade** (H, owner-approved): a sunken bowl in the south ridge at (200, y 2, -355), floor r 48, entered only by a gorge behind the Heartwood |
| Who unlocks it | The hidden chain "Сердце леса" (E). Its last quest id is `WorldBosses.forest_guardian.UnlockQuest` |
| When it appears | Per **server**: a timer runs while at least one player on the server has finished the chain. The first finish on a server wakes it 5 min later, as the chain's finale. After that, 45 min after the previous appearance ends. 5-min warning to the whole server |
| Who may fight and loot | Everyone on the server, chain or not: GDD 9.4 makes it a server event. Loot is personal, rolled per qualified participant |
| HP | 30 000 x participants on the glade floor at engage, min 2 (60 000), max 10 (300 000); about 4 min at ~120 DPS per player |
| Fight | 3 phases (GDD 9.4): Root Slam, Thorn Volley, sprouts that heal it -> Root Prison, Spore Ring -> Thorn Wall, Wrath of the Forest with safe spots, then Exposed (stand-in for a Posture Break) |
| Leash | Bound to the glade floor (`WorldBossArena`). No living player inside for 15 s: back to full HP and phase 1 |
| Rewards | Full loot on the first qualified kill of the UTC day, reduced after. Elemental blueprint 25 %, guaranteed on the 4th full kill without one |
| Code | New `WorldBossService` (hub only) + `Brains/ForestGuardian`, both B. Small hooks in MonsterService, CombatService, LootService (B), CharacterService (A, root), QuestService (E) |

## 1. Spawning
**Per server, gated by the chain (GDD 9.4).** The world boss is a server event, not a personal instance:
- `WorldBossService` (hub place only) keeps `unlocked = any player on this server has Quests.Completed[UnlockQuest]`.
  It checks on `PlayerDataService.Loaded` and listens for the chain's completion (hand-off with E, below).
- **First awakening:** when a player finishes the chain and no Guardian is up or scheduled, the next appearance is set
  to `now + Announce` (5 min). The finale of the secret is "the forest wakes", and the whole server gets the warning.
- **Cadence:** the next appearance is `Interval` (45 min) after the previous one ends (killed, fled or timed out), so
  appearances never overlap. While no unlocked player is on the server the timer pauses. It resumes, not restarts,
  when one joins. A fresh server with an unlocked player joining starts at `Interval - Announce` from that join, so
  the first warning comes after 40 min. This stops server hopping for an instant boss.
- **Announcements** (`Notify("WorldBoss", { Event, Text, BossId, Position })` to every player):
  `Soon` at T-5 min and T-1 min, `Awake` at spawn, `Defeated`, `Fled` (timed out or idle), `Reset` (wipe).
- **Spawn:** `MonsterService:Spawn("forest_guardian", WorldBossSpawn cframe, { Respawn = false, XPMultiplier = 0,
  NoLoot = true, Group = "forest_guardian" })`. XP and loot go through WorldBossService, because they need the
  contribution rules. The boss stands dormant (no attacks, rooted at home) until engage.
- **Engage:** the first player who damages it, or who stays 2 s inside the fight circle while it is up. At engage:
  `participants = clamp(living players inside WorldBossArena, MinParticipants, MaxParticipants)`, then
  `MonsterService:SetMaxHealth(boss, PerParticipant x participants)`. HP is not raised for late joiners (GDD: "on the
  start"). Open question 3 offers a phase-1 top-up instead.
- **Despawn:** `IdleDespawn` (10 min) with no engage -> it sinks back (`Fled`). `FightLimit` (15 min after engage)
  -> it sinks back with no loot (`Fled`). Both use `MonsterService:Despawn`, so there are no rewards and no Died.
- **Several players and parties:** there is no tagging and no competition. Every qualified player gets their own
  rolls, and parties do not matter. Damage, healing and blocks are summed per player.
- **Leash:** the Brain only targets living players inside `WorldBossArena` and never leaves it (`Leash` = arena).
  With no living player inside for `ResetDelay` (15 s): `MonsterService:Reset` (full HP, phase 1, the adds and roots
  despawned, the thorn wall lowered), contributions cleared, engage again from scratch, `Notify Reset`. Arrows from
  outside still hurt it, but a player outside builds no arena time (below), so cheesing from range earns nothing.

**Contribution (GDD 9.4), checked at the kill:**
- `damage + support >= DamageShare (1 %) x boss MaxHealth`, **and**
- `arenaTime >= MinArenaTime` (30 s alive inside `WorldBossArena`, sampled at 1 Hz by WorldBossService, summed over
  the whole fight, reset only on a wipe), **and** still on the server. Dead at the kill is fine.
- `damage` = MonsterService's per-player contributor sums. They need a small change: `Died` gets a 4th argument
  `amounts: { [Player]: number }` (the damage map before it is cleared). This is backward compatible for I.
- `support` (new, B, in CombatService): Staff heals on other players inside the arena count the HP restored. Blocks
  and parries of the Guardian's attacks count the damage prevented. Both go through a new
  `MonsterService:AddSupport(model, player, amount)`. Self-heals don't count.
- Each qualified player gets: boss XP (`XP`, 4 000), `GameEvents Kill forest_guardian` (MonsterService already fires
  Kill for every damage contributor; WorldBossService fires it for support-only qualifiers), and the loot below.
  A player who didn't qualify gets `Notify Message "Not enough contribution for a reward"`.

## 2. Fight
Telegraphs all last 0.8-1.5 s (GDD 9.4 rule), except Wrath, which is 3 s because it is arena-wide. Damage is checked
against level-20 players: about 330 HP, and Defense ~25 takes ~20 % off.

| Phase | HP | Attack | Telegraph | Numbers | Notes |
|---|---|---|---|---|---|
| 1 | 100-70 % | **Root Slam**: roots erupt along a line, the boss stays put | `TelegraphLine` 40 x 6, 1.2 s | 70 | at the current target; new helper `LineStrike` (no movement) |
| 1 | | **Thorn Volley**: a cone of thorns | new `TelegraphCone` 26 studs, 70 deg, 1.0 s | 45 | at the target; new helper `ConeStrike` |
| 1 | | **Stomp** (fallback melee) | `Telegraph` disc r 9 ahead, 1.0 s | 55 | the existing `CircleStrike`, when a target is in reach |
| 1 | at engage | **Sprouts**: 3 (+1 per 3 participants beyond 2, max 6) `guardian_sprout` rise at sprout points | `Telegraph` r 3, 1.5 s | sprout 600 HP, hits 22 | **Sap link** (added): each living sprout heals the boss 0.2 % MaxHealth/s, shown as `Tether` sprout -> boss. Kill them first. XP 0, no loot |
| 1 | | Pattern | | 2.5 s gap | Root Slam, Thorn Volley, Stomp if in reach, repeat |
| ->2 | 70 % | roar (2 s untargetable, `SetUntargetable`) + a new sprout wave | | | |
| 2 | 70-35 % | **Root Prison** every 20 s: one random player in the arena (never the current target when there are 2+) | `Telegraph` r 3.5 on them, 1.0 s | rooted 8 s, then **Crush** 90 (unblockable) | Dodge out of the disc to avoid it. If caught: A's `ApplyRoot` (no moving, no dodging; attacks and skills still work) and a `guardian_root` monster (900 HP, no attack) spawns on them. Anyone, the prisoner included, can break it, which ends the root early. Solo play stays possible |
| 2 | | **Spore Ring** every 16 s: a ring expands from the boss | new `RingWave` start r 4 -> r 45 at 14 studs/s, band 3, 1.0 s wind-up | 50 + Slow 0.4 for 2 s | Hit once when the band reaches you; i-frames at that moment = Dodged, so you dodge *through* it. Blockable |
| 2 | | Root Slam / Thorn Volley / Stomp | as phase 1 | | |
| ->3 | 35 % | roar + **Thorn Wall** rises | 5 s warning (`Notify WorldBoss Event "Wall"`, the wall parts rise over 4 s) | outside r 28: 25/s, unavoidable | The arena "shrinks": H's `GuardianThornWall` ring parts rise (CanCollide false, so nobody is trapped outside) |
| 3 | 35-0 % | **Wrath of the Forest** every 24 s | 3.0 s: the boss channels; 3 (+1 per 4 participants, max 5) **glowing-leaf safe spots** r 4.5 inside the wall, new `SafeZone` effect | 220, unblockable and undodgeable outside a safe spot | Then **Exposed** 5 s: Stun + Mark 0.5 on itself, the same shape as the Warden's Exposed (Posture Break stand-in) |
| 3 | | Root Slam / Thorn Volley / Stomp, plus a last sprout wave at 35 % | | | |

Pacing check (2 players, ~120 DPS each, 60 000 HP): about 4 min plus the sprout and Exposed swings. At 10 players
(300 000 HP, 1 200 DPS) also about 4 min. The heal link is real at any size: 3 sprouts at 0.2 %/s each heal 360 HP/s
on 60 000, more than two players deal, so the sprouts must die.

**New Body helpers (B, in MonsterService, reusable):**
- `LineStrike{ Toward | Direction, Length, Width, WindUp, Damage, OnDone }`: TelegraphLine plus the charge-hit
  rectangle check, with no movement.
- `ConeStrike{ Toward | Direction, Range, Angle, WindUp, Damage, OnDone }` plus `Effect "TelegraphCone"
  { Position, Direction, Range, Angle, Duration }`.
- `RingWave{ StartRadius, EndRadius, Speed, Width, WindUp, Damage, Slow?, OnDone }` plus `Effect "RingWave"
  { Position, StartRadius, EndRadius, Speed, Width, Delay }`. The server checks each player once when the band
  reaches them.
- `Heal(amount)` (capped at MaxHealth; shows a green number through `Effect "Hit" { Heal = true }`) and
  `Tether(fromModel, toModel, duration)` -> `Effect "Tether" { From, To, Duration, Kind = "Sap" }`.
- `DamageArea{ Center, Radius, Inside: boolean, Damage, Unblockable, Unavoidable }`: one-shot area hit (Wrath
  outside the safe spots, the thorn-wall tick).
- `PlayersInside(predicate)` / `RandomTarget(except?)` helpers. CombatService `DamagePlayer` gets
  `opts.Unblockable` (block and parry ignored; `Unavoidable` already skips i-frames).
WorldBossService owns the thorn wall (tween of the tagged parts) and the `Notify` banners, and the Brain calls it
through a callback table passed in `Spawn` opts. Alternatively the Brain reads the tags itself, as the Warden does
with BossAdds. B decides this in code; nothing outside B depends on it.

## 3. Rewards
Personal, one roll per qualified participant (GDD 9.4), through `LootService:RollTable` plus a pity roll:
- **Full** (the first qualified Guardian kill of the player's UTC day): `boss_forest_guardian_full`
  - Gold 400-600; `part_guardian_bark` x2-3 (guaranteed, GDD); `stone_enhance_1` x2-3; `potion_xp` 30 %;
  - **Elemental blueprint**: an extra roll, 25 %, guaranteed on the 4th full kill without one
    (`Counters.GuardianBlueprintPity`, created lazily like `ElementalPity`; reconcile keeps it, as checked for 5c).
    Sources then: veteran kills (4 %, pity 40), the Ruins full chest (15 %, pity 7), the Guardian (25 %, pity 4).
  - `artifact_ancient_core`: GDD "rare", but the owner kept it out of the Ruins chest until it has a use. Same here
    until then (open question 5).
- **Reduced** (later kills the same day): `boss_forest_guardian_reduced`: Gold 80-120, `part_guardian_bark` x1.
- **Cap:** daily, per player: `WorldBosses.forest_guardian = { LastFullDay, Kills, BestTime }` in the profile.
  Lazy, or profile v5 by A (open question for A). It is set in the same synchronous block as the grant, then SaveNow
  (GDD 17.3), as DungeonService does. Room check first: if the player lacks free slots for the possible stacks, the
  loot waits for 5 min as "owed" in memory and is granted when room appears (Message "Free N slots for the Guardian's
  reward"). After that it is lost: there is no chest to come back to, unlike the Ruins.
- **Unique drop:** GDD lists the **Guardian Sprout** pet (Epic, rare). Pets don't exist yet, so it is deferred
  (open question 4). **Guardian Bark** has no use since the Guardian weapon line became the Elemental tier. It
  stockpiles for the next tier (Legendary) recipes (open question 4).
- XP: 4 000 per qualified player. Level 20 is the cap, so this matters mostly before 20. Weapon mastery comes from
  hits, as usual.

## 4. Server pieces and owners
| Owner | Work |
|---|---|
| **Coordinator** (shared) | `Data/Monsters`: `forest_guardian`, `guardian_sprout`, `guardian_root` (below). New `Data/WorldBosses`. `Items.part_guardian_bark` (Monster Parts, Rare, Value 60) if missing. `PlaceConfig` Hub adds `WorldBossService`. CONTRACTS: Effects `TelegraphCone`, `RingWave`, `SafeZone`, `Tether`, `Hit.Heal`; Notify kind `WorldBoss`; the GameEvents kind `QuestComplete (questId)` |
| **B** | `WorldBossService` (new): schedule, announce, engage, scaling, arena time, wipe, contribution, rewards, the daily cap, the thorn wall. `Brains/ForestGuardian`. The Body helpers above. MonsterService `Died` 4th arg and `AddSupport`. CombatService `Unblockable`, support hooks, no Dodge while rooted. LootTables: 2 Guardian tables. LootService: expose the pity roll (`RollPity`) |
| **A** | `CharacterService:ApplyRoot(player, seconds)` / `:ClearRoot(player)`: WalkSpeed 0, no jump, attribute `RootUntil` (server time), cleared on death and respawn. The profile key `WorldBosses` (lazy is fine; confirm) |
| **E** | The "Сердце леса" chain. Its last quest id goes into `WorldBosses.forest_guardian.UnlockQuest`. QuestService fires `GameEvents.Fire(player, "QuestComplete", questId)` on every turn-in (useful beyond this boss). WorldBossService also reads `Quests.Completed` on load |
| **C** | Boss bar for the world boss: the same component as I's dungeon boss bar (reads Health, MaxHealth, Phase from the model), shown when within ~120 studs of `WorldBossSpawn` or while engaged. `Notify WorldBoss` banners with the 5-min countdown. Effects: TelegraphCone, RingWave, SafeZone (a green glowing-leaf disc, clearly "stand here", not "danger"), Tether (a green sap beam), green heal numbers. A "Rooted: break the roots!" state from `RootUntil` |
| **H** | The glade, the gorge and their tags (below) |
| **G** | One boss model (below). The sprouts and roots stay placeholders, or cheap models later |

**Data to land (coordinator):**
```lua
-- Data/Monsters
forest_guardian = {
	Name = "Forest Guardian", Level = { 20, 20 }, Behavior = "Aggressive", Boss = true, Brain = "ForestGuardian",
	FixedHealth = 60000, -- WorldBossService sets 30 000 x participants at engage
	HealthMultiplier = 1, XP = { 0, 0 }, -- XP goes through WorldBossService (contribution rules)
	MoveSpeed = 10, AggroRange = 50,
	Attack = { Damage = 55, Range = 10, WindUp = 1.0, Cooldown = 2.5 }, -- Stomp; the Brain adds the rest
	Look = { Shape = "Block", Size = Vector3.new(12, 18, 10), Color = Color3.fromRGB(85, 110, 60), Transparency = 0 },
},
guardian_sprout = { -- summoned only; heals the Guardian while alive (Sap link)
	Name = "Guardian Sprout", Level = { 18, 18 }, Behavior = "Aggressive", HealthMultiplier = 1, XP = { 0, 0 },
	MoveSpeed = 11, AggroRange = 40, Attack = { Damage = 22, Range = 5, WindUp = 0.7, Cooldown = 2.0 },
	Look = { Shape = "Block", Size = Vector3.new(2.5, 4, 2.5), Color = Color3.fromRGB(120, 170, 70), Transparency = 0 },
},
guardian_root = { -- Root Prison: holds one player until broken
	Name = "Binding Roots", Level = { 20, 20 }, Behavior = "Passive", FixedHealth = 900, HealthMultiplier = 1,
	XP = { 0, 0 }, MoveSpeed = 0, AggroRange = 0, Attack = nil,
	Look = { Shape = "Block", Size = Vector3.new(4, 5, 4), Color = Color3.fromRGB(90, 70, 45), Transparency = 0 },
},

-- Data/WorldBosses (new)
forest_guardian = {
	MonsterId = "forest_guardian",
	UnlockQuest = "heart_planting", -- E: the 5th and last quest of "Сердце леса" (L19), turned in at npc_heartwood
	Interval = 2700, Announce = 300, AnnounceAgain = 60, -- 45 min cadence, warnings at 5 and 1 min
	IdleDespawn = 600, FightLimit = 900, ResetDelay = 15, EngageDwell = 2,
	Health = { PerParticipant = 30000, MinParticipants = 2, MaxParticipants = 10 },
	Contribution = { DamageShare = 0.01, MinArenaTime = 30 },
	XP = 4000,
	Phases = { 0.70, 0.35 },
	RootSlam = { Length = 40, Width = 6, WindUp = 1.2, Damage = 70 },
	ThornVolley = { Range = 26, Angle = 70, WindUp = 1.0, Damage = 45 },
	Sprouts = { MonsterId = "guardian_sprout", Base = 3, PerParticipants = 3, Max = 6, Level = 18,
		HealPerSecond = 0.002, Telegraph = 1.5, AtHealth = { 1.0, 0.70, 0.35 } },
	RootPrison = { Every = 20, WindUp = 1.0, Radius = 3.5, Duration = 8, Monster = "guardian_root", CrushDamage = 90 },
	SporeRing = { Every = 16, WindUp = 1.0, StartRadius = 4, EndRadius = 48, Speed = 14, Width = 3, Damage = 50,
		Slow = { Amount = 0.4, Duration = 2 } },
	ThornWall = { Radius = 28, Warning = 5, RaiseTime = 4, DamagePerSecond = 25 },
	Wrath = { Every = 24, WindUp = 3.0, SafeBase = 3, SafePerParticipants = 4, SafeMax = 5, SafeRadius = 4.5,
		Damage = 220, ExposedTime = 5, ExposedBonus = 0.5 },
	Rewards = {
		Full = "boss_forest_guardian_full", Reduced = "boss_forest_guardian_reduced",
		Blueprint = { Item = "blueprint_elemental", Chance = 0.25, PityKills = 4, Counter = "GuardianBlueprintPity" },
	},
},
```

## 5. The glade (for H) and the model (for G)
**Site (final: H's build, the coordinator's call, 2026-12-15):** the Guardian's Glade, a terrain bowl in the south
ridge, centre **(200, y 2, -346)**: flat floor r 58, terraced rock walls, one **28-wide opening north** to the trail.
Nothing collidable within r 48.7 (8 big elders at r 53-56 and old stones between them). Every MonsterSpawn is at
least 110 from the centre. The Heartwood (`npc_heartwood`, `heart_planting` turn-in) is a secluded grove at
(315, -150), far from the glade: the 5-min warning covers the walk.
- **Arena:** `WorldBossArena` r 50, 40 tall (the clear floor plus a little), so players hugging the clear edge count.
  Area attacks (thorn wall, Wrath) reach r 60, so the elder band r 50-58 is no hiding place.
- **Floor:** flat, non-collidable decor under ~1 stud only, no cover; about 30 studs of clear air over the floor.
  Players on the terraces are outside the arena: no arena time, so no reward.
- **Gate rule:** `GuardianGate` across the north opening. It opens at the 5-min warning and stays open through the
  fight; it closes only when the boss is gone AND no living player is within r 62 of the centre (checked every 5 s).
  Closed for everyone between appearances; no per-player gate. (Owner: one shared gate.)
- **Golem hollow** (E's `heartbound_golem`): (80, y 2, -340), floor r 33, a 12-wide gorge from (96, -278). Marker
  `Radius = 8`, AggroRange 24 -> it notices players at most 32 from the centre, inside the floor; `Leash = 30` -> it
  chases at most 38 from the centre, 5 studs into the gorge mouth (the gorge is ~64 long). OK as landed.
- **Thornling spawns:** (305, -212) and (318, -243), R 10.
- **Tags** (sent to H; H places empty markers only after the coordinator confirms):

| Tag | What | Attributes | Use |
|---|---|---|---|
| `WorldBossSpawn` | 1 small invisible part (CanCollide / CanQuery / CanTouch false) ~14 studs south of the centre, ~(200, 2, -360), LookVector north toward the opening | `BossId = "forest_guardian"` | Boss home and facing |
| `WorldBossArena` | 1 vertical Cylinder (r 50, 40 tall, bottom at floor level), Anchored, Transparency 1, CanCollide / CanQuery / CanTouch false | `BossId` | Targets, arena time, engage, wipe |
| `GuardianSproutPoint` | 6 small invisible parts on the floor at r 18-30, none on the opening axis | none | Sprouts rise here (fallback: a ring) |
| `GuardianThornWall` | 12-16 thorn segments forming a ring at r 28-30, built in the **raised** pose, CanCollide false | none | Server lowers them 14 studs at Start and raises them in phase 3 |
| `GuardianGate` | root-wall parts across the 28-wide north opening (~(200, -288)), CanCollide true, built **closed** | `OpenOffset` (Vector3, e.g. (0, -16, 0)) | WorldBossService tweens them open and closed |
| (decor) | H's elders at r 53-56; one behind `WorldBossSpawn`, where the Guardian rises from; geometric glowing runes only, no crosses | none | Dormant look between appearances |

**Model for G** (one Rodin Fast model, ~3 credits plus a 1-credit reference): **Forest Guardian**, a walking
ancient tree-giant.
- Body: a thick mossy trunk, broad shoulders of root and bark, long arms ending in root-claws, a crown of
  antler-like branches with leaves.
- A glowing amber-green core in the chest, behind bark ribs. The runes are spirals, rings and chevrons; **no crosses
  or religious symbols**.
- Stylized realism like the veterans. Regal and ancient, not cute.
- Size **12 W x 18 H x 10 D** studs at scale 1 (`Look.Size`). Pivot at the bottom centre, facing -Z, about 10K tris.
- Asset name `Monsters/forest_guardian`.
- Optional later: `guardian_sprout` (a knee-high sapling creature, 2.5 x 4 x 2.5) and a root-cage prop for
  `guardian_root`.

## 6. Open questions for the owner
1. **Who may fight and loot:** everyone on the server (GDD 9.4, "an event for the whole server"), or only players
   who finished "Сердце леса"? The proposal: everyone.
2. **First awakening:** 5 min after the first chain finish on a server (a finale), then every 45 min. OK?
3. **HP for late joiners:** fixed at engage (GDD), or a top-up of +30 000 per extra participant during phase 1
   (keeping the health %)? The proposal: fixed at engage, max 10 participants.
4. **Unique drops:** the Guardian Sprout pet is deferred until pets exist, and Guardian Bark is for the next weapon
   tier. Or should Bark buy something now (a cosmetic, a title, a shop trade)?
5. **Ancient Core:** keep it out until it has a use (as in the Ruins), or drop it rarely now?
6. **Daily cap:** full loot once per UTC day, reduced after. OK, or weekly full plus daily reduced?
7. **A Waystone at the glade?** It is ~310 studs from ws_forest (more along the trail). The proposal: no, the
   walk through the forest is part of the event and the 5-min warning covers it; but a Waystone at the Heartwood
   is reasonable if the owner wants it.
8. **Gate:** one shared root wall that opens for everyone only around each appearance (B + E proposal), or should
   chain finishers be able to enter between appearances (nothing to do there without the boss)?

## Forest Guardian: settled with H and E (2026-12-15, still step 1, no code)
- **Site:** final = H's build at (200, -346), floor r 58, north opening (part 5 above); earlier spots are void.
- **Unlock (final, the coordinator confirmed):** `Data/WorldBosses.forest_guardian.UnlockQuest = "heart_planting"`.
  QuestService fires `GameEvents.Fire(player, "QuestComplete", questId)` on every turn-in, after Completed is set
  and SaveNow; WorldBossService filters `id == UnlockQuest` and on Loaded reads `data.Quests.Completed[UnlockQuest]`.
  There is no "Unlock" kind and no HasUnlock (that idea crossed in messages and was dropped).
- **E's chain monsters (data by the coordinator, loot by B, spawns by H):**
  - `blight_thornling` (L16-18, Aggressive packs of 2-3, drops `part_blighted_sap`, a small loot table by B).
    Separate id from `guardian_sprout`, so sprout kills never count for E's steps; G may reuse one mesh.
    Spawns (H): (110, -295) and (140, -305), R 10.
  - `heartbound_golem` (L18 mini boss, alongside the L12 Moss Golem: owner decision). One MonsterSpawn at
    (325, -200), `Count = 1`, `RespawnTime = 600` (already supported), HealthMultiplier ~8.
    Loot table by B: Gold, `part_blighted_sap` x2-3, a chance at `crystal_mana` or `stone_enhance_1`.
  - **Golem reach:** the hollow is r ~25 with its ramp at ~(292, -200), 33 from the marker. To keep it in its hollow,
    marker `Radius = 8`, `AggroRange = 24` (max 32 from the centre, inside the ramp), and a leash of 30 instead of
    the default 45 (max 38 from the centre, a few studs past the ramp top). The Heartwood is ~150 away. A per-monster
    leash needs a `Leash` field in `Data/Monsters` (coordinator) read by MonsterService's `createMonster` (B, one
    line) in step 2; until then the default 45 lets it chase ~20 studs into the forest.

## Slice 7 step 2: Forest Guardian code (2026-12-15; static checks only, not run in Studio, not committed)
**New files**
- `src/server/Services/WorldBossService.luau` (hub only, listed in PlaceConfig as OPTIONAL): schedule, warnings,
  shared gate, engage and scaling, phase-1 top-up, wipe reset, idle and fight timeouts, contribution, daily
  Full/Reduced loot with the blueprint pity roll, owed loot for 5 min, XP, `GetWorldBoss` record (LastFullDay, Kills,
  BestTime). Header comment = the full rules.
- `src/server/Systems/Brains/ForestGuardian.luau`: dormant -> phase 1 (Root Slam line, Thorn Volley cone, Stomp,
  sprouts with the Sap heal + Tether) -> 70 % roar, phase 2 (+ Root Prison with a breakable `guardian_root`, Spore
  Ring) -> 35 % roar, phase 3 (+ Thorn Wall damage outside r 28 after the 5 s warning, Wrath with safe spots, then
  Exposed). Hooks from WorldBossService via `body:Options()`.

**Changed**
- MonsterService:
  - `Died` now fires `(model, id, contributors, damage, support)`.
  - `AddSupport(model, player, amount)` and `CreditAllySupport(healer, ally, amount)`.
  - `SetMaxHealth(model, hp, keepFraction?)`.
  - `defLeash(def)` reads `def.Leash`.
  - A monster with no Attack never walks after its target.
  - `setUntargetable` of 1e6 s or more holds until it is cleared.
  - Spawn takes `opts.BrainOpts`.
  - Body gets Options, LineStrike, ConeStrike, RingWave, DamageArea, DamagePlayer, Heal, Tether, SafeZones and ResetTo.
- CombatService: DamagePlayer gets `opts.Unblockable` (skips Counter, parry and block). Damage prevented from a
  monster (Counter, parry, block) goes to `AddSupport` on that monster. Staff heals on another player go to
  `CreditAllySupport`. Dodge is refused while the player attribute `RootUntil` is in the future (Correction reason
  "Rooted").
- LootService: `RollPity`, and `RollTable(player, id, { Pity })`. LootTables: thornling, golem, Guardian full/reduced.

**Model attributes / net (agreed with C):**
- Boss: `WorldBoss`, `Engaged`, `Phase`, `ExposedUntil`.
- `Notify("WorldBoss", { Event, Text, BossId, Position, At? })`, with Event = Soon (At), Awake, Defeated, Fled, Reset, Wall.
- Effects: TelegraphCone, RingWave, SafeZone { Positions }, Tether, Hit { Heal = true }.

**Studio playtest (Greenhaven, Play):**
- `local W = require(game.ServerScriptService.Services.WorldBossService)` returns a fresh copy with no Init. Use a
  temporary Script under ServerScriptService that requires the same module (the live one), as with the dungeon.
- `W:DevAppearNow()` rises it now. Stand in the arena 2 s to engage.
- `W:DevSetBossHealth(0.69)` for phase 2, `0.34` for phase 3, `0.01` then one hit for the rewards.
- `W:DevUnlock(player)` (5-min finale countdown).
- `workspace:SetAttribute("DevWorldBossInterval", 120)` for a short cadence.
- `W:DevResetDaily(player)`, `W:DevEndAppearance()`, `W:DevState()`.
- Needs H's markers. Without `WorldBossSpawn` it warns once and never appears. Without `WorldBossArena` the arena is
  r 50 around the spawn.

**Not covered / known limits:**
- Blocking a sprout's hit counts as support on that sprout, not on the boss.
- `guardian_root` resets to full health if its attacker leaves beyond 80 studs (generic Return).
- DevSetBossHealth does nothing while the boss is dormant or roaring.
- No Luau analyzer here: only the ASCII, line-length and block-balance checks were run.

**Playtest fixes (2026-12-15, after the coordinator's Greenhaven pass):**
- Phase latch: MonsterService keeps `LowestFraction` (lowest Health / MaxHealth since the last fill; heals never raise
  it; `fillHealth` resets it on spawn, Reset, SetMaxHealth without keepFraction, and a generic return home). New
  `body:LowestHealthFraction()`; ForestGuardian's phase and sprout-wave thresholds use it, so damage that crosses
  70 % / 35 % switches the phase even if the sprouts heal the boss back above it first.
- Banners start with a capital letter ("The Forest Guardian has awakened ...").
- Sprouts: `Sprouts.Max` now caps the sprouts alive at once (a wave spawns min(wave size, Max - alive), none when
  full). Playtest had 9 alive after the phase-3 wave (6 left + 3 new), healing ~1080/s on 60 000.
- "Phase 3 miss" report (coordinator, 2026-12-15): not a latch bug. The 0.34 `DevSetBossHealth` landed inside the
  phase-2 roar (2 s untargetable, which starts only after the attack wind-up in progress, up to 1.2 s later), so
  ApplyDamage returned 0 and HP stayed at 69 %; 6 sprouts (720/s) then healed it to full. Fix (dev hook only):
  `DevSetBossHealth` now waits up to 5 s for the roar or dormant hold to end, prints old -> new HP, warns when it
  could not apply, and returns the damage dealt. Gameplay unchanged: player hits during a roar are ignored by design.

# Main quests 7-12: Ancient Spider, Moss Golem, hub Ruin Skeletons (2026-12-16; static checks only, not committed)
**Code (B files):**
- MonsterService, generic and data-driven, so no Brain is needed:
  - **Marker `LevelMin` / `LevelMax`** (numbers, clamped to def.Level) override the level range for one MonsterSpawn
    (packs inherit it).
  - **`def.Asset`** (a name or a list of names in `Assets.Monsters`) and **`def.AssetScale`**: a monster with no model
    of its own borrows one, scaled by AssetScale. Its own `Assets.Monsters.<id>` (or `<id>_veteran`) always wins,
    so a later model is used with no code change. The borrowed model never makes it a Veteran.
  - **`Attack.Kind = "Slam"`**: a melee disc of `Attack.Radius` centred on the monster (default: its reach), with the
    usual Telegraph and wind-up.
  - **`def.Summon`** = `{ MonsterId, Count = { lo, hi }, AtHealth = { fractions }, Level?, Telegraph?, Radius?,
    MaxAlive?, XPMultiplier? }`. Each threshold fires once per fill, latched on the lowest health fraction: telegraph
    discs, then the adds rise around the summoner and attack its target, with NoLoot and their XP times XPMultiplier.
    A summoner that returns home, sleeps or respawns despawns its adds; when it dies they stay.
  - **`def.Elite = true`** sets the model attribute `Elite` (for C's nameplate).
- LootTables: `ancient_spider` (Gold 25-40, Spider Silk x2-3 100 %, Mana Crystal 60 %) and `moss_golem` (Gold 40-60,
  Mana Crystal 40 %, Enhancement Stone I 25 %; no Ancient Core).

**Data for the coordinator to land (`Data/Monsters`):**
```lua
ancient_spider = { -- elite brood mother (GDD 9.2), Iron Cave nest; borrows the cave spider veteran model
	Name = "Ancient Spider",
	Level = { 10, 10 },
	Behavior = "Aggressive",
	Elite = true,
	HealthMultiplier = 3, -- 1 080 HP
	XP = { 450, 450 },
	MoveSpeed = 13,
	AggroRange = 30,
	Leash = 35,
	Attack = { Kind = "Projectile", Damage = 26, Range = 24, WindUp = 0.7, Cooldown = 2.2, Speed = 60,
		Slow = { Amount = 0.45, Duration = 2.5 } },
	Summon = { MonsterId = "cave_spider", Count = { 2, 3 }, AtHealth = { 0.66, 0.33 }, Level = 8, Telegraph = 1.2,
		Radius = 4, MaxAlive = 5, XPMultiplier = 0.5 }, -- spiderlings count for "Kill cave_spider"
	Look = { Shape = "Block", Size = Vector3.new(6.4, 2.56, 6.4), Color = Color3.fromRGB(45, 40, 55), Transparency = 0 },
	Asset = "cave_spider_veteran", -- until Assets.Monsters.ancient_spider exists
	AssetScale = 1.6, -- the borrowed model is sized for cave_spider (4 x 1.6 x 4)
},
moss_golem = { -- mini boss (GDD 9.2), deep forest, one spawn with a 10 min respawn; no Ancient Core yet
	Name = "Moss Golem",
	Level = { 12, 12 },
	Behavior = "Aggressive",
	HealthMultiplier = 10, -- 4 200 HP
	XP = { 1000, 1000 },
	MoveSpeed = 9,
	AggroRange = 22,
	Leash = 30,
	Attack = { Kind = "Slam", Damage = 38, Range = 6, Radius = 9, WindUp = 1.3, Cooldown = 3.2 }, -- ground slam
	Look = { Shape = "Block", Size = Vector3.new(6, 9, 5), Color = Color3.fromRGB(95, 120, 80), Transparency = 0 },
},
-- heartbound_golem: add  Asset = { "moss_golem_veteran", "moss_golem" },  (the shared golem model)
```
Also add to the Monsters header: Attack.Kind "Slam" (Radius), Elite, Summon, Asset / AssetScale; and to CONTRACTS the
MonsterSpawn attributes LevelMin / LevelMax.

**Models (G):** one golem model named **`moss_golem`**, 6 x 9 x 5 at scale 1, pivot bottom centre, facing -Z.
Optional `moss_golem_veteran` with glowing runes for the heartbound golem. Both golems pick it up with no code change.

**Markers (H), all tag `MonsterSpawn`:**
| Monster | Where | Attributes | Clearances |
|---|---|---|---|
| Ancient Spider | Iron Cave nest chamber (lower tier) | `MonsterId = "ancient_spider"`, `Count = 1`, `Radius = 3`, `RespawnTime = 300` | Floor flat and clear for r 14 (spiderlings rise about 7 from her); 30+ from other spider marker edges |
| Moss Golem | a mossy clearing in the deep band | `MonsterId = "moss_golem"`, `Count = 1`, `Radius = 4`, `RespawnTime = 600` | Flat and clear for r 14 (the slam is r 10); 40+ from boar and wolf spawn edges; not near the heartbound hollow (80, -340) |
| Ruin Skeleton x2 | the ruins approach, outside the forecourt | `MonsterId = "ruin_skeleton"`, `Count = 3`, `Radius = 10`, `RespawnTime = 45`, `LevelMin = 12`, `LevelMax = 13` | Centres 55+ from the Waystone (-20, -240) and 45+ from the forecourt (x -32..2, z -246..-272): aggro 30 + R 10. Suggested: west of the road at about (-62, -200) and east at about (50, -250); H checks the terrain |

**Not covered:** `cave_spider` has no loot table yet (Items says Spider Silk is "Cave Spider (later)"). Quest 7
rewards silk, so it isn't needed, but a 40 % silk drop would fit if the owner wants it.
- Landed and tested by the coordinator (Greenhaven v51). The coordinator's own fix in MonsterService, to keep:
  `pickHome` rays from `SPAWN_NEAR_ABOVE` (8) above the marker first and falls back to the old 100-high ray, so
  markers under a roof (the Iron Cave nest) don't spawn on the hill above.

# Combat juice pack, server side (2026-12-16; static checks only, not committed)
Review: `docs/reviews/2026-12-game-review.md` plan item 3. C does the client (VFX, hit-stop, camera, sound).
All payloads are additive in the existing Effect kinds; the proposal was sent to C, who may ask for renames.

**Effect "Hit"** (CombatService, a player hits a monster). Old: Position, Amount, Crit, AttackerId, Burn. New:
Model, MonsterId, Boss?, Elite?, Kind ("Basic" | "Heavy" | "Skill" | "Counter" | "Chain" | "Burn"), School,
SkillId?, Element ("Fire" | "Frost" | nil: data `Element`, else Burn = Fire, Slow = Frost), Heavy (Kind Heavy or a
staggering hit), Killing, Guarded (a skeleton's Guard reduced it), Stunned (seconds), Knockback (Vector3 offset the
server pushes the monster by). Burn ticks now show after they apply (none while a boss is untargetable) and carry
Model, Kind "Burn", Element "Fire", Killing.

**Effect "PlayerHit"** (CombatService:DamagePlayer, a monster hits a player). Old: Character, Amount, Result. New:
Source (monster model), MonsterId, Heavy (every boss hit, Slam, RingWave, DamageArea), Unblockable, Killing,
Knockback (Vector3 velocity in studs/s for the player's own client to apply; only on Hit / GuardBreak). New
DamagePlayer opts: Heavy, Knockback (strength). Sources: Slam 38, RingWave 30, DamageArea 42 (params.Knockback
overrides; 0 = none).

**Effect "MonsterDied"** (fired in die() before loot, the carcass and the model leaving the workspace). Old:
Position. New: Model, MonsterId, Boss?, Elite?, Scale, Size (hitbox), KillerId (0 = no player blow), Kind, Element,
Crit of the killing blow. It reaches clients just before the killing "Hit" (Killing = true) in the same frame.

**Monster reactions (MonsterService):** crits push a normal monster 2.5 studs, heavy hits 4 (a heavy crit 5.25),
over 0.15 s, away from the attacker, scaled down for big bodies (wolf-sized = full, min 25 %), halved for elites,
times optional `def.Knockback`; never bosses, MoveSpeed 0 monsters or a monster mid-charge. A push never cancels a
telegraphed wind-up (the strike still lands where it was shown). Flinch is client-only. ApplyDamage returns a third
value `{ Guarded?, Stunned?, Knockback? }`.

**No server hit-stop (proposal):** pausing monster attack timers on heavy hits would make every fight easier,
and stacking hits would chain the pauses. Hit-stop stays a client effect (the attacker's animation and the monster's
local visual).

**For the coordinator (data):** suggest `Knockback = 0` on `moss_golem` (a mini boss shouldn't slide on crits);
`Element` on skills is optional (derived otherwise).

**Renamed to C's request (C's message crossed with my proposal):** "Hit" uses `Target` (not Model), `Kind` is
"Attack" | "Heavy" | "Skill" (Counter and Chain show as "Skill"), `Blocked` (not Guarded); `Element` falls back to
the weapon's elemental tier (data Element, else a Frost / Inferno look = "Frost" / "Fire"). Burn ticks keep their
old fields plus Target and Killing. "PlayerHit" uses `Attacker` (not Source). "Swing" gains `School`.

# World boss across Places (Slice 9 zones, I-zones-spec.md section 5; 2026-12-16; static checks only, not committed)
WorldBossService has two modes, decided at Init:
- **Host:** this Place's `Data/Places` entry has "WorldBossService" in `Extra` (WhisperingForest), or Places has no
  Slice 9 API yet (`Places.Get` missing: every server that loads it hosts, as before). The fight is unchanged. It also
  publishes MessagingService `WorldBoss` `{ V = 1, Boss, PlaceKey, JobId, Event, At?, Engaged?, Players, Max }` on
  Soon / Awake / Defeated / Fled, plus a 60 s heartbeat while Soon or Awake.
- **Relay:** any other server that loads it, i.e. the hub. It doesn't spawn anything. It subscribes to `WorldBoss` and
  keeps, per boss, the best server: Awake before Soon, then the soonest `At`; never a full one; servers silent for
  150 s are dropped. It sends Notify `WorldBoss` `{ Event = Soon|Awake|Ended, Text, BossId, At?, Engaged?,
  Remote = true, PlaceKey, Toast }` when the best server or its event changes, and to each player when their profile
  loads (Toast false). `Toast = true` at most once per 5 min per boss.
  - Remote `WorldBossGo(bossId)` (5 s per-player cooldown) calls
    `TravelService:JoinPlaceServer(player, PlaceKey, JobId, { Kind = "Join", Fallback = "Public" })` and shows a
    refusal's reason as a Message.
- Studio: messaging is in memory (GuildService style). Dev hooks `DevRelay(payload)` (feed the relay by hand) and
  `DevMode()`.

**Needs from others:**
- **Coordinator:** add to `Net/Definitions`:
  `WorldBossGo = { Direction = "ToServer", Rate = 1, Validate = function(bossId) return Validate.shortString(bossId, 32) end }`.
  Keep WorldBossService (OPTIONAL) in the **hub** list too: it relays there. This differs from spec 9.2 "minus
  WorldBossService".
- **I:** JoinPlaceServer; proposed `info.Fallback = "Public"` (a GameFull or gone server sends the player to a public
  server of the same Place).
- **C:** the Go button and banner rules (banner only when Toast; Go follows every Remote notify; hide on Ended).

**Studio test:**
- Relay: hub mode, then
  `DevRelay({ Boss = "forest_guardian", PlaceKey = "WhisperingForest", JobId = "x", Event = "Awake", Players = 3, Max = 16 })`.
  Then the same payload with `Event = "Defeated"`, which sends Ended.
- Host: `DevPlaceMode = "Zone"`, `DevZone = "WhisperingForest"`, once the Places patch is in.
- I confirmed (2026-12-16): the hub keeps WorldBossService as Relay (spec 9.2 updated). JoinPlaceServer supports
  `Fallback = "Public"` (retries a failed teleport on a public server of the same Place; TravelService messages the
  player if that fails too). Sync refusals come back as `reason`, which Go shows. In Studio it returns false with
  "Travelling to another place does not work in Studio.", so Go shows that.

# Zone monsters and population (review 2026-12 hub-zones section 5; 2026-12-16; not committed)
The coordinator approved the plan and let B land the shared data too: Monsters, Items, Balance, CONTRACTS.
- **Data/Monsters:**
  - `slime_king`: Meadow elite, lv 5, HP x4, Slam r7 with Knockback 28. Summons 2-3 `forest_slime` (lv 2) at
    60 % / 30 %. Borrows `forest_slime` at 2.2x. `Knockback = 0`.
  - `frost_wolf`: lv 11-13, pack 2-3, its bite slows 0.3 for 2 s. Borrows `wild_wolf` with
    `AssetTint` (190, 220, 255).
  - `ridge_goat`: lv 9-11, pack 1-2, aggro 18. A Charge headbutt with `Attack.Knockback = 35`. Placeholder block
    until G's model.
  - The header documents AssetTint, Attack.Knockback, Knockback and Population.
- **Items:** `part_goat_horn` (Monster Parts, Uncommon, value 10). ItemDisplay has no per-item entries (only
  category and rarity colours), so there was nothing to add there.
- **Balance:** `Balance.Monster.Population = { From = 10, Step = 4, PerStep = 1, MaxBonus = 2 }`.
- **LootTables:**
  - `slime_king`: gold 10-20, gel x3-5, small potion 50 %.
  - `frost_wolf`: gold 9-14, fang 60 %, pelt 15 %.
  - `ridge_goat`: gold 7-11, goat horn 25 %.
- **MonsterService:**
  - AssetTint on borrowed visuals (SurfaceAppearance.Color, else part Color).
  - Attack.Knockback on melee, Slam and generic Charge hits.
  - Population scaling:
    - Zone mode only. Eligible markers have Count >= 2 and are not Boss, Elite or MoveSpeed 0.
    - Checked every 30 s. Extras join packs below their maximum, otherwise they start a new pack at the first
      pack's spot.
    - An extra retires at its next respawn while the marker has more extras than the current bonus.
    - Studio: workspace `DevPopulationPlayers` fakes the player count.
- **CONTRACTS:** the MonsterSpawn line (population) and the Slice 9 B row.
- **Checks:**
  - selene: 0 errors. The 1 warning is an old `root` shadow in CombatService startDash.
  - Studio edit-mode check: the 3 entries, Population and the goat horn load; every loot item exists.
- **Not yet run:** a Play test (H and C share that Studio).

## Big zones: MonsterService load (2026-12-16)
The owner asked for zones of roughly 800-1100 studs a side, with 40-60 markers and a few hundred monsters.
- **AI tick:**
  - Every ThinkInterval (0.15 s) it loops all records.
  - Sleeping monsters (no player within SleepDistance 80) only run a wake check, once a second.
  - Only awake monsters think and move (raycasts, PivotTo). So the cost follows how many monsters are near
    players, not the zone size.
- **Fixes applied:**
  - Wake checks are spread: random first check within 1 s instead of every monster on the same tick.
  - Status ticks (Burn, Taunt) run only on monsters that have one; the old code ran a pcall per monster per tick.
  - Start builds the markers over several frames (6 per frame) in a spawned task, so a 300-monster zone doesn't
    hitch the first frame or hold up other services' Start.
- **Streaming:** monster models are already `ModelStreamingMode.Atomic`, and sleeping monsters never move, so they
  cost nothing on the network.
- **Follow-up if measured (not done):** a moving monster's PivotTo replicates every part of its Visual each frame.
  The client MonsterAnimator already re-poses the Visual within 150 studs. If network stats in a full zone show
  monster replication as heavy, the server could move only the root and let the client carry the Visual.
  Measure first.

## Shared kill credit (checked 2026-12-16): already in place
`die()` gives every player in `Contributors` (any damage, still in the server) all of the following, with no split
and no minimum:
- full XP;
- GameEvents "Kill", so quest progress counts for each of them;
- their own loot roll (personal loot);
- the right to skin the carcass.
Gaps:
- Support-only players (heals, blocks) earn credit only on world bosses (the contribution rule). On normal
  monsters a pure healer gets nothing until they land a hit.
- Fix if wanted: count `Support` like damage in `die()` (a few lines).

## Zone events: design note (no code yet; for after the zones are built)
**Goal:** every 10-15 min per zone server, a short open event (3-5 min) that pulls the 3-16 players there to one
spot. The pattern is the world boss's: announce, a marker, contribution, personal rewards.

**Service and data:**
- **`ZoneEventService`** (B) runs in Zone Places only.
- **`Data/ZoneEvents`**: per Places key, a list of events
  `{ Id, Name, Duration, Sites = tag, Waves = {...}, Reward = lootTableId, XP }`.
- **Sites:** parts tagged `ZoneEventSite`, with `EventId` and `Radius`, placed by H, 2-3 per event so it moves around.

**Schedule:**
- Per server: a random 10-15 min gap, counted only while a player is in the zone. One event at a time.
- None while the world boss is Soon or Awake in the same Place (WorldBossService exposes `IsBusy()`).

**Flow:**
1. **Soon (60 s):** Notify `ZoneEvent` `{ Event = "Soon", EventId, Text, Position, Radius, At }`. C shows a banner
   plus a map and compass marker, the same pattern as the world-boss banner.
2. **Start:** waves through `MonsterService:Spawn` (Group per event, NoLoot, XPMultiplier 0.5).
   - Wave size: base + 1 per 2 players within Radius + 40 (the boss engage idea).
   - Progress goes out as `{ Event = "Progress", Wave, Waves, Left }`.
3. **End:**
   - `Completed`: the last wave dies.
   - `Faded`: Duration runs out, and the event monsters despawn.
   - **Rewards on Completed:** each player with damage + support >= 3 % of the event's total and 30 s inside Radius
     gets XP plus a roll on the event's loot table. Taken from the Died signal plus a support tally, like the boss.
   - GameEvents `ZoneEvent (id)` fires for E's dailies.

**The three events:**

| Zone | Event | Waves | Ends |
|---|---|---|---|
| Meadow | **Slime Swarm**: slimes pour out of a burrow | 3 waves of `forest_slime` (lv 3-5 via Level), then a "Swarm Mother" = `slime_king` spawned with a Group (not the hollow one) | the Mother dies |
| Forest (early half) | **Blight Surge**: the Blight bleeds into the early forest | corrupted wolves and boars (the same ids at lv 8-10, with a purple `AssetTint` through a Spawn opt) and 4 `blight_root` nodes (a new no-attack monster, like `guardian_root`) | all roots destroyed |
| Iron Hills | **Rockslide Ambush**: rocks fall on the pass, then raiders | 3 rounds of telegraphed falling rocks (DamageArea circles, dodgeable), then frost wolves and ridge goats from both ends | the ambushers die |

**Needs:**
- H: event sites.
- C: banner, marker and progress line (Notify `ZoneEvent`).
- E: dailies on `ZoneEvent`.
- G: a burrow and rock props (Blender, 0 credits).
- Coordinator: `Data/ZoneEvents`, Net (Notify kind only, no new remote), loot tables `event_*`.

**Decisions (2026-12-16, via the coordinator; provisional until the owner sees them; 3 %, trophies and 90 s confirmed):**
1. **Reward:** the normal Completed reward (XP plus a roll on `event_*`), plus a small chance of a rare drop that only
   this event gives. It is cosmetic or a trophy material, never a power spike.
   - **Data:** each event gets `RareDrop = { Id, Chance }` in `Data/ZoneEvents`, rolled once per rewarded player,
     separately from the loot table. Chance starts at 3 %, tuned later.
   - **Pity:** none for now. If players feel it never drops, add a soft pity: +1 % per completed event without it,
     kept in the profile.
   - **Items** (new, `Category = "Trophy"`, not sellable for much, used for cosmetics or display later):
     - Slime Swarm: `trophy_mother_gel`, a glowing gel core;
     - Blight Surge: `trophy_blight_heart`, a withered heart from a root;
     - Rockslide Ambush: `trophy_raider_horn`, a carved ram horn.
     G draws the icons. What trophies unlock (a cosmetic, a title, a hub display) is a later design step.
2. **Hub announcement:** yes. Greenhaven shows a toast with a "Go" button that travels to that zone.
   - **How:** the zone server publishes on the world-boss relay topic (MessagingService):
     `{ Kind = "ZoneEvent", PlaceKey, JobId, EventId, Event = "Soon"|"Start"|"Ended", At }`.
   - **Hub:** a small relay part in ZoneEventService (hub mode, same as WorldBossService's Relay) fires Notify
     `ZoneEvent` `{ Event, EventId, Text, PlaceKey, At, Remote = true, Toast = true }`.
   - **Go:** the button sends the existing `WorldBossGo`-style request, which calls
     `TravelService:JoinPlaceServer(player, PlaceKey, JobId, { Kind = "Join", Fallback = "Public" })`.
     The player lands in the server that has the event, or any server of that zone if it is full.
     **Decided:** a `Kind` field on `WorldBossGo` ("WorldBoss" | "ZoneEvent", default "WorldBoss"), not a second
     remote, so there is one Go path and one rate limit.
   - **Timing:** for remote players, Soon becomes 90 s (was 60) so a hub player can arrive before the first wave.
     Hub toasts are rate-limited to one per zone per 5 min, and none while that zone has no players.
   - **C:** reuses the world-boss toast with the Go button; only the text and icon change.

- **Healer credit (approved and done 2026-12-16):** players in a monster's `Support` who never hit it now share the
  kill. They get full XP, the "Kill" event, their own loot roll and skin rights, and they're in Died's fighter list.
  - When: they must be within `SUPPORT_RANGE` (60 studs) of a normal monster when it dies. Any distance counts
    on a boss, where the world-boss or dungeon rules decide.
  - What counts as support:
    - blocks, parries and Counters against that monster (CombatService already credited these on any monster);
    - heals on an ally who is fighting it (has hit it, supported on it, or is its target).
  - `CreditAllySupport` now covers normal monsters too, but only while they're awake and within 60 studs of the
    healer; bosses still count from anywhere.
  - Support is cleared when a monster resets, so only help during this fight counts.

## Sprint suppression hooks (2026-12-16; sprint works in combat, owner)
CombatService calls `CharacterService:SuppressSprint(player, seconds)` (A's function). The call is guarded, so it
does nothing until A lands it. Semantics: the later end wins, `math.huge` holds, 0 clears.
- **Attack:** clears a held block, then AttackInterval.
- **Heavy:** clears a block or Bow aim hold, then max(heavy.Busy, HitDelay).
- **Skill:** clears a block, then max(skill.Busy, HitDelay) for Melee, Dash, Projectile and Heal. Buff and Counter
  don't suppress.
- **BlockStart:** hold. Cleared on BlockEnd, and on anything that drops the block: a dodge, a guard break, the
  weapon swap (`SetBusy`), or a new character.
- **Dodge:** no suppression (it is movement).
- **Bow aimed charge:** new Action names `AimStart` (hold, only for a school whose Heavy has AimSpeed) and `AimEnd`
  (clear; firing the Heavy clears too).
  - Needs "AimStart" and "AimEnd" in `Net/Definitions` ACTIONS (coordinator).
  - C's CombatController must send them with the usual seq.
- **Checks:** selene 0 errors; the 1 warning is the old `root` shadow in startDash.

## Big-zone plans v3: gaps filled (2026-12-16; landed by B, not committed)
- **`ravine_stalker`** (Forest, Mossy Ravine, lv 10-12; replaces the boar placeholder with LevelMin 9):
  - Pack 1-2, aggro 22.
  - Attack: a short lunge (Charge, Distance 12, speed 55).
  - Borrows `wild_wolf` x1.1 with a moss tint. Skinnable pelt (Hunter 3).
  - Loot: gold 8-12, fang 50 %, pelt 15 %.
- **`blight_brute`** (Forest, Guardian's Reach, lv 18-20):
  - Pack 1-2, HP x1.6, leash 30, takes half knockback.
  - Attack: Slam, radius 6, Knockback 30.
  - Borrows `blight_thornling` x1.5 with a dark violet tint.
  - Loot: gold 14-20, sap x1-2 70 %.
  - Markers must sit 40+ studs outside the Guardian arena wall, so they never wander into the fight.
- **Iron Hills:** one more `frost_wolf` point (Count 3) brings it to x2.
- A landed `SuppressSprint`, so the hooks are live. Dash skills now call `CharacterService:MarkTeleport(player)` at
  the start and again after the settle and clamp, so the 10-12 stud dash doesn't feed SpeedFlags. Dodge stays
  unsuppressed (a roll can flow into a run); A suggested suppressing it, and that's C's call for the roll feel.

## Wolves and goat x1.25 (owner, 2026-12-16; landed, not Play-tested)
- New def field `VisualScale`: the model scale on top of the level scale and AssetScale.
- `wild_wolf`, `frost_wolf`, `ravine_stalker` and `ridge_goat` are all x1.25:
  - Look.Size grows, so the hitbox, reach, nameplate (adornee extents) and animator stride follow.
  - VisualScale 1.25 on each.
  - Melee Range 5 -> 6.
  - Charges: stalker Range/Distance 12 -> 15, Width 4.4; goat Range 18, Distance 20, Width 5.
- Speeds are unchanged.
- Packs: PACK_RADIUS 5 is tight for 3 wolves 6.25 long but they only wander inside it. Check in Play.
- **Play look (2026-12-16, Greenhaven, H's window):** all four spawned at x1.25.
  - Sizes: wolf 3.1 tall and 6.3 long next to the 7-tall player; goat 4.0 tall.
  - Screenshots: `concepts/07-monsters/wolves-goat-x125-ingame.jpg` and `-low.jpg`.
  - The hub's tall grass hides much of a wolf.
- **Bug found and fixed:** a monster that only borrows a model (`def.Asset`: frost_wolf, ravine_stalker,
  slime_king, blight_brute) kept its visible placeholder block and eyes over the model, because `buildModel` checked
  only `findAsset(id)`. It now also counts `borrowedAsset(def)`, which moved above `buildModel`. Checked in Play:
  root hidden, no eyes. blight_brute still shows the block, because no thornling model exists.
- **Note:** `blight_thornling` has no model in Assets.Monsters, so `blight_brute` shows as its placeholder block.

## Data/ZoneEvents: Meadow entry landed (2026-12-16; data only, runtime later, not committed)
- **`src/shared/Data/ZoneEvents.luau`:**
  - `Settings`:
    - sites: tag `ZoneEventSite`, attributes `EventId` and `Radius`;
    - timing: Gap 600-900, Soon 60, RemoteSoon 90, HubToastGap 300;
    - fight: EngagePadding 40, Contribution 3 % / 30 s, XPMultiplier 0.5.
  - `Events.meadow_slime_swarm`: Place MeadowFields, Duration 240.
    - Waves: forest_slime 4/5/6 (+1 per 2 players, lv 3-5), then slime_king as the Swarm Mother (Final).
    - Reward: XP 60 plus the `event_slime_swarm` loot table.
    - RareDrop: `trophy_mother_gel` at 3 %.
- **`Items.trophy_mother_gel`** "Mother Gel Core": Epic, Value 25. Its Category is "Monster Parts" until C adds a
  Trophy tab, because the inventory tabs are a fixed list.
- **`LootTables.event_slime_swarm`:** gold 15-25, gel x3-5, small potion 60 %.
- **H** has the exact tag and attribute names.
- **Checks:** selene 0/0. The Studio require check is skipped: Studio was in Play for another session.
- **Sites placed by H** (Meadow v3, `workspace.Map.EventSites`, Radius 35 each):
  - SlimeSwarm_Bowl at (-25, -4.6, 40);
  - SlimeSwarm_Ruin at (130, 3.4, 20);
  - SlimeSwarm_Bridge at (-110, 2.1, 170).
  The nearest regular spawn is 58-81 studs from a centre, which leaves 23-46 studs clear past each circle. The
  runtime should still keep event monsters in their own Group and leash them to the site.
- **For the runtime:** `forest_slime` is Passive (AggroRange 0), so regular slimes near a site never join in, and
  H's margins are plenty. But event slimes must fight back, so the runtime needs a Spawn opt
  `Behavior = "Aggressive"` (plus an AggroRange) for event waves.

## Wild wolf brightness (2026-12-16)
- AssetTint can't brighten: SurfaceAppearance.Color is clamped to white, so a multiplier only darkens.
- The grey MeshPart.Color (163, 162, 165) on wild_wolf does nothing visible. Tested in Play: the same wolf at the
  same spot looks identical with grey and with white. A part's Color doesn't reach a mesh with a SurfaceAppearance
  (G's dark landscape case must have been meshes without one). The code change was reverted; MonsterService is
  unchanged.
- Fix route: G re-exports a lighter ColorMap for wild_wolf and wild_wolf_veteran. frost_wolf and ravine_stalker
  inherit it through their tints; retune those if they wash out.
- **G's wolf fur v2 is in:**
  - ColorMap ids: wild_wolf 119425781513277, veteran 103555568788282. The old ids are kept in each
    SurfaceAppearance's `OldColorMap` attribute.
  - About +20 % brighter and warmer (R x1.035, B x0.935), with a darker saddle and a lighter belly.
- **Tints retuned to offset the warm shift**, so the borrowers keep their hue:
  - frost_wolf 190,220,255 -> 172,206,255 (R and G scaled by the blue/red and blue/green change);
  - ravine_stalker 120,160,100 -> 116,160,107.
  Not seen in Play yet.

## Player attack animation, step 1: Sword & Shield (session B, 2026-12-16; code done, NOT yet tested in Studio)
- New `src/client/Controllers/CharacterAnimator.luau`: procedural R15 clips in code (keyframes of joint rotations,
  eased), applied in PreSimulation as `joint.Transform = offset * joint.Transform` on top of the default Animate
  tracks. Joints found by name, Motor6D or AnimationConstraint (Avatar Joint Upgrade, mandatory Feb 2027); C0/C1
  untouched. A joint the Animator skipped keeps its own base (no stacking). Throttled Animators are skipped; other
  characters are posed within 200/120/60 studs (VfxQuality High/Med/Low), your own always.
- Clips: Attack1 forehand shallow diagonal down R->L, Attack2 level backhand L->R, Attack3 wide level forehand R->L
  with a long step, Heavy1 Shield Bash shove. Each clip is time-scaled so its authored Impact lands on the data
  (Weapons.Schools[school].HitDelay / Heavy.HitDelay); Sword plays at scale 1. Combo chaining crossfades 0.06 s.
- Hooks (coordinator-approved, marked `-- CharacterAnimator hook`) in EffectsController:Slash: PlaySwing on the press,
  then the arc + swish are delayed to ImpactDelay - 0.03 s (the arc sweeps in 0.05 s). Swings with no clip (other
  schools, skills) still draw at once. Sword arcs: SWORD_STEPS = { {20, true}, {0, false}, {8, true} } (roll, sweep
  right-to-left): small same-side rolls so consecutive arcs fan out and never cross into an X or a cross (owner rule).
  No ClientBootstrap line needed (EffectsController requires the module; it self-starts). CombatController unchanged.
- Next session: a Greenhaven Play window from H; run the probe (side-session notes `B-character-anim-probe.luau`, client
  DataModel) to read the sword tip at wind-up / impact / follow-through vs the arcs, tune the poses, capture a clip for
  the owner. Then: other schools, dodge/hit reaction (Dodge hook allowed), monster limb attacks (static meshes: whole-
  body only unless rigged models come).

## Wolf rig, Plan 1.0 Stage 1 (session B, 2026-12-23; offline in Blender, NOT tested in Studio)
- `tools/blender/wolf_rig.py` builds a 22-bone skeleton on `models/wolf.glb`:
  - Root (non-deforming), Hips, Spine, Chest, Neck, Head, Jaw, Tail1-3, and 3 bones per leg.
  - Weights are computed by distance to each bone segment with region rules (legs never cross the midline; the jaw
    is only the lower jaw), with at most 4 influences, so it is Roblox-legal.
- `tools/blender/wolf_anim.py` authors Idle, Walk, Run, Bite, Hit and Death:
  - the Bite snap is at frame 18 = 0.60 s = Attack.WindUp;
  - the Root is lifted automatically so the paws never sink.
  - Modes: `deform`, `sheets`, `video`, `blend`, `export`.
- Output in `models/wolf-rig/`: renders (contact sheets, MP4s), `wolf_animated.blend`, and `export/` (the rigged FBX
  plus one FBX per clip, Root at the origin).
- Mesh problems:
  - triangle soup with fur cards (it bends OK);
  - sealed mouth, no teeth;
  - a fur sheet stretches at the tail root at extreme angles;
  - 10K tris each, so a LOD is needed for 20 wolves;
  - the veteran mesh needs its own bone fit.
- Recommendation: pose Bones from client code (no animation uploads; the timing comes from the data), with uploaded
  Animation assets as the fallback. The cost numbers are guesses.
- MonsterAnimator switch: a rigged branch chosen once per Visual by `Rig` attribute + Bone. The static path is
  unchanged; the death clip plays on the server's Corpse clone.
- Full write-up: side-session notes `B-wolf-rig-stage1.md`.
- First Studio step: a 30-minute spike (local FBX import, Bone.Transform from a LocalScript, ScaleTo, timing 20
  wolves), after the Sword swing test.

## Posture and school synergies (Plan 1.0, 2026-12-23; code + selene only, NOT run in Studio, not committed)
GDD 5.3-5.4 (Posture), 5.6 (Stun on bosses -> Posture), 4.6 (synergies).

### Posture (MonsterService)
- **Who has it:** monsters with `Boss` or `Elite` (forest_guardian, ruin_warden, heartbound_golem, slime_king,
  ancient_spider). `def.Posture = false` opts a monster out; `def.PostureMax` overrides the default size.
- **What fills it:**
  - Parries: every parry path calls `parryStun`, and Brain attacks go through `body:DamagePlayer`.
  - Heavy hits (`opts.Heavy`: Heavy attacks and Stagger skills).
  - Stuns, converted at PerStunSecond: from ApplyDamage `opts.Stun` and from `ApplyStatus("Stun")`.
  - Staggers.
  - Weak-point hits: `opts.WeakPoint`, or a hit from behind (dot of facing and direction to the attacker
    < BehindDot).
- **Stuns no longer land on these monsters:** elites used to be stunned by players and bosses ignored stuns; both
  now take Posture instead, as the GDD says. Slow still works on elites (bosses still ignore it). Knockback is
  unchanged for elites (x0.5).
- **Bar size:** EliteMax or BossMax, x(1 + PerExtraFighter per fighter past the first), capped at MaxScale.
  Fighters are counted from Contributors.
- **Break:** the same `Stun` + `Mark` the Brains use for Exposed (BreakTime 4 s, +50 % damage taken).
  - Sets `ExposedUntil`, so the Exposed HUD shows it.
  - Effect "PostureBreak" goes to nearby players.
  - The bar locks for BreakTime + LockAfterBreak.
  - No fill while Exposed (a Break or a Brain's), untargetable (roars) or locked.
- **Decay and reset:** the bar drains DecayPerSecond after DecayDelay s without a fill (4 Hz loop in Start).
  `clearPosture` runs on fill/reset/death and ends only an ExposedUntil that a Break set.
- **Normal monsters:** a parry now also stuns them, as the GDD says. That was already true through `parryStun`.
- **API:** `MonsterService:GetPosture(model)` returns 0..1. ApplyDamage's react gains `Posture`, `Break` and
  `WeakPoint`.
- **Off until shared data lands:** without `Balance.Posture` the feature is off, and behaviour is as before.

### Synergies (MasteryService, CombatService, PlayerDataService)
- **Profile:** `Synergy` (an id, "" = none). Schema v8, migration [7] sets "".
- **MasteryService:**
  - `IsSynergyUnlocked`, `GetSynergy` (re-checks the unlock on every call), `SetSynergy(player, id)`.
  - SetSynergy is refused while `IsInCombat`; reasons are Unknown / Locked / InCombat / NoProfile.
  - The remote `SetSynergy(id)` is pcall-bound and does nothing until it's defined.
  - Results go out as Notify "Synergy" `{ Id, Ok, Reason }`.
  - A MasteryUp Notify gains `Synergies = { ids }` when that level unlocks one.
  - Player attribute `Synergy` = the active id.
- **CombatService:** ctx carries Synergy and SynergyDef; `getSynergy` is used in DamagePlayer.
  - **Duelist:** a parry or perfect dodge sets `DuelistUntil` (attribute, server time) for Window s. The next
    hit is ForceCrit and clears it.
  - **Vanguard:** Defense x(1 + DefenseBonus); `opts.Ranged` hits x(1 - RangedReduction). Monster projectile
    shots now pass `Ranged = true`.
  - **Spellblade:** each Basic hit restores ManaPerHit x max Mana.
  - **Ranger:** an accepted dodge cuts every skill cooldown by DodgeCooldownCut s.
  - **Shadowcaster:** a skill cast within Window s of a dodge gets +CritChance on its hits, until its
    Busy/Duration + 1.5 s.
  - **Arcane Archer:** every hit marks the target for MarkDuration s, per player. An elemental hit (skill
    Element, or a Frost/Inferno weapon) on a target you marked deals x(1 + ElementBonus).
  - Effect "Hit" gains `Synergy` = the id that changed the hit, plus `Posture`, `Break` and `WeakPoint`.
- **Off until shared data lands:** without `Skills.Synergies` there are no synergies.

### Shared patch for the coordinator (exact)
`src/shared/Data/Balance.luau`, after `Balance.Block`:
```lua
-- Posture (GDD 5.3-5.4): elites and bosses. Fill amounts are bar points; the bar is EliteMax / BossMax, grown by
-- PerExtraFighter per fighter past the first (up to MaxScale). Break = BreakTime s stunned + BreakBonus damage taken.
Balance.Posture = {
	EliteMax = 100,
	BossMax = 300,
	PerExtraFighter = 0.35,
	MaxScale = 3,
	Parry = 25,
	Heavy = 10,
	Stagger = 8,
	WeakPoint = 4, -- per hit from behind
	PerStunSecond = 12, -- a 1.5 s skill stun = 18
	BehindDot = -0.5, -- the back third
	DecayDelay = 3,
	DecayPerSecond = 8,
	BreakTime = 4,
	BreakBonus = 0.5,
	LockAfterBreak = 6,
}
```
`src/shared/Data/Skills.luau`, before `return Skills`:
```lua
-- School synergies (GDD 4.6): unlocked at Mastery in both Schools, one active (profile Synergy), any weapon.
Skills.Synergies = {
	Duelist = { Name = "Duelist", Schools = { "Sword", "Daggers" }, Mastery = 10, Window = 5,
		Text = "A parry or perfect dodge makes your next hit critical." },
	Vanguard = { Name = "Vanguard", Schools = { "Sword", "Bow" }, Mastery = 10, DefenseBonus = 0.08,
		RangedReduction = 0.1, Text = "+8% Defense, -10% damage from ranged attacks." },
	Spellblade = { Name = "Spellblade", Schools = { "Sword", "Staff" }, Mastery = 10, ManaPerHit = 0.02,
		Text = "Basic attacks restore 2% Mana." },
	Ranger = { Name = "Ranger", Schools = { "Daggers", "Bow" }, Mastery = 10, DodgeCooldownCut = 1,
		Text = "Dodging cuts skill cooldowns by 1 s." },
	Shadowcaster = { Name = "Shadowcaster", Schools = { "Daggers", "Staff" }, Mastery = 10, Window = 1.5,
		CritChance = 0.15, Text = "A skill right after a dodge: +15% crit chance." },
	ArcaneArcher = { Name = "Arcane Archer", Schools = { "Bow", "Staff" }, Mastery = 10, MarkDuration = 5,
		ElementBonus = 0.05, Text = "Your hits mark the target: +5% elemental damage to it." },
}
Skills.SynergyOrder = { "Duelist", "Vanguard", "Spellblade", "Ranger", "Shadowcaster", "ArcaneArcher" }
```
`src/shared/Net/Definitions.luau`, a ToServer remote:
```lua
	SetSynergy = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(id)
			return type(id) == "string" and #id <= 32
		end,
	},
```
`docs/CONTRACTS.md`:
- Profile `Synergy` (string id, "" = none), schema v8.
- Remote `SetSynergy(id)`, answered with Notify "Synergy" `{ Id, Ok, Reason }`.
- Notify "MasteryUp" adds `Synergies`.
- Effect "PostureBreak" `{ Target, MonsterId, Boss, Position, Duration, Bonus }`.
- Effect "Hit" adds `Posture`, `Break`, `WeakPoint` and `Synergy`.
- Model attribute `Posture` (0..1); `ExposedUntil` is also set by a Posture Break.
- Player attributes `Synergy` and `DuelistUntil`.
- DamagePlayer opts `Ranged`; ApplyDamage opts `WeakPoint`.

### Play checks (all untested)
1. Ruin Warden: parry its slam 4 times (25 each against 300 for one player). Its `Posture` attribute should climb
   0.08 -> 0.33, then drain 3 s after the last parry.
2. A Break on an elite (slime_king, or ancient_spider at 100): about 4 parries. Check it stops attacking for 4 s,
   takes +50 % (the Mark), ExposedUntil is set and "PostureBreak" fires, then no fill for 10 s.
3. A Break on the Forest Guardian mid-Wrath or mid-roar: no fill while untargetable. Check that a Break during
   a channel doesn't leave its Brain stuck (stunMonster bumps Token like the Brain's own Exposed).
4. A Shield Bash Stagger on an elite: no stun; Posture rises by 8 + 10.
5. Daggers behind a boss: `WeakPoint = true` in Hit.
6. Synergies (Studio: give a test profile Mastery 10 in two schools):
   - SetSynergy works; in combat it's refused; a rejoin keeps it.
   - Duelist: a parry then a hit gives a crit.
   - Ranger: a dodge takes 1 s off the cooldowns.
   - Vanguard: a cave spider web does 10 % less.
   - Spellblade: Mana rises on basic hits.
   - Arcane Archer: a second Frost hit does +5 %.
   - Shadowcaster: a dodge and then a skill crits more often.
7. Migration: an old v7 profile loads as v8 with Synergy "".

## Monster Specials (Plan 1.0, approved 2026-12-23; code + data, selene only, NOT run in Studio, not committed)
- **MonsterService, `def.Special`:** a second attack beside `def.Attack`, using the same kinds.
  - The attack functions (strike, startCharge, fireShot, beginChargeWindUp, beginShotWindUp, beginWindUp) now
    take the attack table as a parameter instead of reading `def.Attack`.
  - `think` picks the Special when `specialReady`: off its own Cooldown, NextAttackAt passed, the target within
    Range + HalfLength and beyond MinRange, and no packmate using its Special.
  - After a Special the monster recovers for `def.Attack.Cooldown` (`recoverTime`), so the attack rate doesn't
    double.
- **One per pack:** `Pack.SpecialUntil` covers the wind-up, the charge travel and a 2 s gap. Dungeon Groups are
  Packs too, so it holds for room skeletons.
- **Wind-up payload:** every Telegraph and TelegraphLine from a monster now carries:
  - `Source` (the model);
  - `AttackKind` ("Melee" | "Slam" | "Charge" | "Projectile");
  - `Special` = its Name (Specials only).
  A Special projectile also fires a TelegraphLine aim line, which the plain spider web never had.
- **Projectile extras:** ShotRadius, and ProjectileKind (the client style). Frost Breath uses the existing
  IceSpear; "Thorn" falls back to Arrow until C adds a style.
- **Data (Data/Monsters):** every wind-up is >= 0.8 s and differs from the monster's basic attack.

| Monster | Special | Kind | Damage (basic) | Wind-up | Cooldown | Notes |
|---|---|---|---|---|---|---|
| forest_slime | Belly Flop | Slam r4 | 3 (6) | 1.0 | 9 | teaching attack, knockback 10 |
| wild_wolf | Pounce | Charge 9 | 9 (9) | 0.9 | 8 | MinRange 4, one per pack |
| frost_wolf | Frost Breath | Projectile 10 | 14 (16) | 1.0 | 8 | IceSpear, Slow 35 % 2.5 s |
| blight_thornling | Thorn Spit | Projectile 18 | 18 (24) | 1.0 | 6 | MinRange 6 |
| ruin_skeleton | Shield Rush | Charge 10 | 20 (20) | 1.0 | 8 | knockback 25; Guard opens after it |
| heartbound_golem | Heartquake | Slam r10 | 60 (50) | 1.4 | 10 | knockback 38 |

- **heartbound_golem also gets `Summon`:** 2 `blight_thornling` at Level 16, once at 50 % HP, MaxAlive 2, XP x0.5.
  They count for the thornling quests, like the spiderlings do.
- **Not changed:** guardian_sprout (per the coordinator).
- **Play checks:**
  1. A wolf pack: only one wolf pounces at a time.
  2. Pounce, Shield Rush and Thorn Spit can be dodged and parried. A parried Pounce stuns the wolf; a parried
     Rush on a skeleton stuns it.
  3. A Belly Flop on a level 1 player does about 3.
  4. Heartquake knocks back and the thornlings arrive at 50 %.
  5. The Frost Breath projectile is visible.

## Posture hold during boss channels; golems Elite (2026-12-23; selene clean, NOT run in Studio)
- **Problem:** the coordinator asked whether a Break in the middle of a Forest Guardian Wrath channel could
  leave the boss stuck. It can't get stuck, since the channel's delay always runs. But the Wrath would still go
  off during the "broken" stun, and the Wrath end would stack its own Exposed on top.
- **Fix in MonsterService:** `body:HoldPostureBreak(seconds)`.
  - While a hold is on, a full bar stays full (`PostureBreakPending`), and decayPosture breaks it once the hold
    ends.
  - If the channel ended in the Brain's own Exposed window, the bar just empties and locks
    (LockAfterBreak), so there are no stacked openings.
  - The Forest Guardian Wrath holds for WindUp + 0.1 s; the Ruin Warden Whirlwind holds for
    WindUp + Ticks × 0.5 + 0.1 s.
  - `damagePlayerFrom` (Brain hits) returns nil while a Posture Break is running, so a Break landed during an
    ordinary Brain telegraph cancels that hit (GDD 5.4).
- **Data/Monsters:** `Elite = true` on moss_golem and heartbound_golem. Elite only affects:
  - Posture (EliteMax 100);
  - the Elite model attribute and nameplate badge;
  - the Elite field in the Died payload and the CombatService hit payload;
  - knockback ×KNOCK_ELITE;
  - exclusion from busy-server extras (they spawn as Count 1 anyway).
  HP, XP and loot are unchanged.
- **Play checks:**
  1. Fill the Guardian's Posture during Wrath: no Break until the hit, then the Exposed only.
  2. A golem shows the elite badge and a Posture bar; parries fill it.
- **Boss review proposals** (no code): shared notes `B-boss-review.md`.

## Boss feel pass (Plan 1.0, approved 2026-12-23; selene clean, NOT run in Studio, not committed)
Proposals: shared notes `B-boss-review.md`. Every item works before the shared patch lands: the Brains carry local
defaults and Data overrides them. The one exception is RootStruggle, which waits for its remote.

**MonsterService**
- **Boss intro:** `body:PlayIntro(seconds, title, subtitle)`.
  - It plays once per monster life: `rec.IntroSeen` is kept through :Reset, so a retry after a wipe skips the card.
  - The boss is untargetable for the duration, and Effect "BossIntro" `{Target, MonsterId, Title, Subtitle, Duration}`
    goes to players within 220 studs.
  - The Brains set Busy, so there are no attacks, sprouts or roots during the card.
- **Boss death:** for `def.Boss` monsters, die() clones the model into a still "DeathShow" copy (no tags, no
  attributes except DeathShow = id, nothing collides).
  - It fires Effect "BossDefeated" `{Model = copy, MonsterId, Name, Position, Duration = 2.5}` and destroys the copy
    after 3 s.
  - The real model is pooled at once. Loot, XP, Died and quest credit stay instant.
- **Raised Shield:** `body:RaiseShield(seconds, reduction, angle)`, `body:DropShield()`, `body:IsShielded()`.
  - guardedAmount treats it like a Guard: front hits deal (1 − reduction); side and back hits, Stagger, Stun and
    BreaksBlock land in full.
  - Model attribute ShieldUntil (server time). GuardBlock gains `Shield = true`.
- **The weak attack after a Break:** breakPosture sets `rec.WeakNext`, and the next attack of any kind takes
  1.5 × the wind-up and 0.5 × the damage.
  - Brain moves get it through brainWeak; normal attacks get a clone of the attack table (`.Base` = the original).
  - Payloads carry `Weak = true`.
- **Brain telegraphs:**
  - Every Telegraph, TelegraphLine, TelegraphCone, RingWave and SafeZone from a Brain move now carries
    `Source`, `Attack` (the move name), `Sound` (a SoundLibrary key) and `Weak`.
  - body:Telegraph and body:SafeZones take optional (name, sound).
  - circleStrike takes OnParry(tick) and ParryPosture (a multiple of Posture.Parry).
- **Other body and service additions:**
  - `body:Moment(kind, payload)` fires a boss Effect with Target and MonsterId added.
  - `body:TelegraphRing(pos, inner, outer, duration, name)` fires Effect "TelegraphRing".
  - damageArea gains `params.Filter(pos)`.
  - `MonsterService:GetContribution(model, player)` returns damage and support.
  - Spawn opt `NoSpecial`.

**Ruin Warden**
- **Intro:** the first player in the arena starts the 3 s card.
- **Pattern:** Slam, then Bash Combo, then Rush.
  - Bash Combo: 30 damage after 0.8 s, then 25 damage after 0.5 s. A parried second swipe adds 2.5 × Posture.Parry.
- **Raised Shield:** first after 8 s, then every 16 s, while the target is in reach. It lasts 3 s and cuts front
  damage by 70 % within 60°.
- **Whirlwind:** a parried tick adds 1 s to Exposed.
- **Last Stand:** once, at 15 % HP, with a 1.2 s tell. It hits within r 6 and from r 16 to the arena edge (filtered by
  InArena) for 80, unblockable but dodgeable. Posture Breaks wait for it.
- **Soft enrage:** 7 min after engage, gaps and timers run ×1.15 faster; wind-ups are unchanged. It sets the attribute
  Enraged and fires Effect "BossEnrage" `{Text}`.
- **Adds:** summoned skeletons spawn with `NoSpecial`.

**Forest Guardian**
- **Intro:** on engage.
- **Soft enrage:** 8 min ×1.15, plus Announce "Enrage".
- **Root Prison escape:** the prisoner sends RootStruggle "Tap", or "Hold" / "Release".
  - The server accepts one tap per 0.3 s; a hold counts one per 0.5 s. 6 accepted taps free them.
  - Player attribute RootStruggle 0..1 is set while rooted.
  - Allies can still break the roots.
- **Second wall step:** at 15 % (the lowest HP so far), Announce "Wall2". WorldBossService slides the 14 wall
  slabs inward by 28 − 24 = 4 studs over RaiseTime, and the wall hurts from r 24 after the 5 s Warning.
  - Wrath safe spots then stay inside r 24.
  - The radius is clamped to at least 24.
- **Glade check (from H's notes, not seen in Studio):**
  - WorldBossArena is r 50; the wall slabs sit at r 29; the floor is clear to r 48.7.
  - At r 24 there are about 1 800 sq studs for at most 10 participants (Health.MaxParticipants), and the 5 Wrath
    spots (r 4.5, 3 apart) fit within r 17.5.
- **Lint:** fixed the two older findings in ForestGuardian.luau.

**WorldBossService**
- setThornWall accepts `inward`.
- New TEXT entries: Wall2, Enrage.
- **Participation tick:** once per fight a player is told when they qualify (≥ DamageShare of MaxHealth in damage +
  support, and ≥ MinArenaTime in the arena), with Notify "BossParticipation" `{BossId, Qualified = true}`.

### Shared patch (coordinator)
1. `src/shared/Net/Definitions.luau`, next to SetSynergy:
```lua
	-- RootStruggle(action): the Forest Guardian Root Prison escape, "Tap" | "Hold" | "Release" (ForestGuardian Brain).
	RootStruggle = {
		Direction = "ToServer",
		Rate = 8,
		Validate = function(action)
			return action == "Tap" or action == "Hold" or action == "Release"
		end,
	},
```
2. `Data/Dungeons.luau`, ancient_ruins.Boss. Add `ParryBonus = 1` to Whirlwind, and add:
```lua
			Intro = { Time = 3, Title = "Ruin Warden", Subtitle = "Keeper of the Sealed Hall" },
			BashCombo = { Radius = 7, WindUp = 0.8, Damage = 30, SecondWindUp = 0.5, SecondDamage = 25, ParryPosture = 2.5 },
			Shield = { Time = 3, Reduction = 0.7, Angle = 60, Every = 16, First = 8 },
			LastStand = { AtHealth = 0.15, WindUp = 1.2, InnerRadius = 6, SafeWidth = 10, Damage = 80 },
			Enrage = { After = 420, Speed = 1.15 }, -- 7 min
```
3. `Data/WorldBosses.luau`, forest_guardian. Add `Struggle = { Taps = 6, TapGap = 0.3, HoldGap = 0.5 }` to
   RootPrison and `Step2 = { AtHealth = 0.15, Radius = 24 }` to ThornWall, and add:
```lua
		Intro = { Time = 3, Title = "Forest Guardian", Subtitle = "Heart of the Whispering Wood" },
		Enrage = { After = 480, Speed = 1.15 }, -- 8 min
```
4. CONTRACTS, a "Boss feel (Plan 1.0)" section:
   - Effects "BossIntro", "BossDefeated", "BossEnrage", "BossStance" `{Target, MonsterId, Attack, Sound, Duration}`,
     "TelegraphRing" `{Position, InnerRadius, OuterRadius, Duration, Source, Attack}`;
   - the Source, Attack, Sound and Weak fields on telegraphs;
   - GuardBlock.Shield;
   - model attributes ShieldUntil, Enraged; player attribute RootStruggle;
   - Notify "BossParticipation";
   - the RootStruggle remote;
   - Spawn opt NoSpecial; MonsterService:GetContribution.

**Sound keys** (the `Sound` field; SoundLibrary entries are C's):
- Warden: WardenSlam, WardenBash, WardenRush, WardenWhirlwind, WardenShieldUp, WardenLastStand.
- Guardian: GuardianRootSlam, GuardianVolley, GuardianStomp, GuardianSporeRing, GuardianWrath, GuardianPrison,
  GuardianSprouts.

**Play checks**
1. Intro: no damage during the card, and it is skipped after a wipe.
2. Defeat: the fallen copy shows for 2.5 s, and loot arrives at once.
3. Bash Combo: parrying the second swipe gives a big Posture jump.
4. Raised Shield: front hits show the GuardBlock spark and deal 30 %; back hits deal full damage.
5. Last Stand: the band between r 6 and r 16 is safe.
6. Whirlwind: a parried tick gives 5 s of Exposed.
7. Root Prison solo: tapping or holding frees the player before the Crush (8 s).
8. Wall step: the slabs slide in, there is damage outside r 24 after 5 s, and the Wrath spots are inside.
9. The participation Notify arrives once per fight.
10. Enrage: lower After in Studio to check it.
11. The first attack after a Break is slow and shows Weak.
12. Warden adds never Shield Rush.

## Wolf rig, second pass (session B, 2026-12-23; offline, NOT tested in Studio)
- **Mouth** (`tools/blender/wolf_mouth.py`):
  - the lips are cut along the seam;
  - a mouth inside the muzzle: roof, floor, cheek walls, tongue, 22 teeth;
  - colours come from patches of the wolf's own colour map (no new texture);
  - the closed head looks as before.
- **Bite:** a deep crouch with bared teeth from frame 6, a long lunge with the jaw at 40 degrees, the snap at 0.60 s
  (= WindUp), the hind paws planted.
- **Low-poly copy:** 3.5K triangles (`build_lod`, `export/wolf_rigged_lod.fbx`).
- **MonsterAnimator rigged path** (behind `Rig` + Bone `Root` + `Client/MonsterRigs/<Rig>`; the static path is
  unchanged):
  - idle, walk or run by speed;
  - Bite on Telegraph;
  - Hit on top;
  - Death on a local actor that stands in for the hidden Corpse;
  - poses every frame near the camera, 15 a second farther out, rest beyond 150 studs.
  - Clip data: `src/client/MonsterRigs/Wolf.luau`, generated by `wolf_anim.py -- clips`.
  - The maths was checked offline against Blender (0.0006 studs).
- **CharacterAnimator:** Heavy or Skill hits after the first no longer restart the clip (C's finding). Their arcs keep
  the server's timing.
- **Veteran:** rigged through a shape warp onto the standard wolf (`wolf_warp.py`, `WOLF_PROFILE=wolf_veteran`).
- The weight rules are tightened in both wolves: the tail fur between the hocks goes to the tail, and the chest and
  belly midline stay off the legs.
- Full write-up: side-session notes `B-wolf-rig-stage1.md` (the "Follow-up" section).
- Studio, in order: the Sword swing test, then the bone test. For the bone test: import `wolf_rigged.fbx` locally,
  check the `Bone.Transform` order, ScaleTo on bones, and the cost of 20 wolves.

## Greenhaven Play results (2026-12-23)
Round town, runtime stand-in arena, test scripts lived only in Play. Nothing saved.
- Posture/Break on moss_golem: PASS (10 heavy hits -> Break, Exposed 4 s, no fill in lock). Weak attack after Break: PASS (WindUp x1.5, Weak flag).
- Synergies: SetSynergy reasons Locked/Unknown/Ok/InCombat PASS; Duelist PASS; Vanguard ranged PASS; Spellblade plausible; Ranger, Shadowcaster, Arcane Archer not run.
- Specials: skeleton Shield Rush, frost wolf Frost Breath, thornling Thorn Spit, golem Heartquake + summon at 50 %: PASS, one Special per pack at a time.
- Warden (stand-in BossArena): intro (3 s untargetable), Slam/Bash1/Bash2/Rush, Raised Shield, Call adds with NoSpecial, Whirlwind, Last Stand ring, enrage (After 6 s test value), Reset, fallen copy: PASS.
- Guardian (hooks faked): intro, Prison/Ring/Volley/Stomp/RootSlam, phase 2, Wall + Wall2 with inward 4, enrage, Wrath safe zone, fallen copy, adds cleaned: PASS. Tap escape: PASS (2.85 s).
  Hold escape: failed in the test, but a command-bar require had made a second ReplicatedStorage.Remotes folder, so a retest is needed.
- Fixed: the circleStrike tick Telegraph now has Source/Attack/Sound plus Ticking = true; the Warden Call add marks are named CallOfTheRuins / WardenCall.
- Test lesson: never require Shared.Net from the command bar or from a second Script during Play, because it builds a duplicate Remotes folder.
- Blocked: Data/Weapons.luau:169 fails to compile in Roblox ("Ambiguous syntax", a statement starts with "(" after assert). This blocks the v7->v8 migration and rejoin test and the Hold retest.
  Edit-mode DataStore writes are refused ("Access forbidden"), so the migration test has to run from a Play server Script.
- Left for the real places: Guardian glade wall slabs and the Step2 slide, Wrath safe spots at r 24, Root Prison crush in the arena, WorldBossService participation Notify, the Warden in DungeonService (wipe -> Reset intro skip, Last Stand filter, chest), the Phase visual, the BossIntro/BossDefeated client cards.

## Ancient Ruins Warden run + three synergies (2026-12-23)
These ran in the real arena (studio b30a726d) and all pass:
- intro;
- Slam / Bash1 / Bash2 / Rush and Raised Shield;
- wipe -> Reset to 6000 HP, with no intro on the retry;
- the Call adds;
- Whirlwind: the first tick parried, then Exposed 5.0 s;
- Last Stand telegraph and ring;
- Cleared -> BossDefeated with the fallen copy;
- the chest pays out (gold +323, Loot, Fate Tokens);
- the exit prompt is enabled (the teleport can't run in Studio).

Synergies:
- Ranger: a recast at 6.3 s of a 7 s cooldown is accepted only with the synergy.
- Shadowcaster: hits after a dodge carry Synergy = Shadowcaster.
- Arcane Archer: the 2nd and later Frost hits carry ArcaneArcher.

Test lessons:
- Destroying a test Script kills its heal loop.
- Bows need line of sight at 1.5 studs above the root.
- Arcane Archer needs both Bow and Staff at 10.

## Origins: values 5-7 % + the Origin action (2026-12-23, coordinator's go)
- Data/Origins.luau is retuned and its budget comment updated. The model is in my scratchpad as origins_sim.py; all seven average 5.8-6.3 %.
- Net Definitions ACTIONS gains "Origin".
- CombatService:
  - castOrigin, with its own cooldown state.OriginReadyAt and the attribute OriginReadyAt.
  - Kinds: Heal (Over = heal over time), Buff (NoStagger; NextHits = Kindle), Dodge (a free dodge sharing applyDodge), Projectile (Range/Root/BossSlow), Dash (Multiplier 0 = no damage).
  - The NightCrit and BurnOnHit passives.
  - Stand Firm skips knockback and the guard-break stun.
- MonsterService ApplyStatus "Root": normal monsters are stunned for the duration and get the RootUntil attribute; elites and bosses get a Slow (BossSlow) instead.
- Not built: the MaxHealth, OutOfCombatSpeed and PotionHealing passives (not my files); GatherSpeed and BonusCommonDrop (mine, later).
- Not yet run in Play: no Play slot was free.
- **CONTRACTS patch** (coordinator):
  - Effect "OriginCast" { Character, Id, Kind }.
  - Effect "Hit" gains Kindle?: true.
  - Effect "Heal" gains Character?, Duration?.
  - Effect "Buff" Kind "Kindle".
  - Player attributes OriginReadyAt, NoStaggerUntil, KindleHits.
  - Monster attribute RootUntil.
  - Correction reasons for "Origin": Locked, Cooldown, Busy, Rooted.
  - Projectile Kind "Bramble".
  - Dash Kind "origin_blink".

## Wolf rig: Studio results (session B, 2026-12-23, Greenhaven Play only, nothing saved)
- **The bone route works.** Test import: Open Cloud Model 81035831782116.
  - Confirmed: the Transform order, ScaleTo on bones, and the LOD switch.
  - Bite on Telegraph lands at the end of the wind-up (jaw 38-40 degrees).
  - The death actor hands over to the carcass, with the Corpse hidden, the Skin prompt OK and the flash shown.
  - Cost: 0.10-0.13 ms per rigged wolf posed (desktop). `MonsterAnimator:RigStats()` reports it.
- **Fixed after the Studio run:**
  - MonsterDied arrives after the model has gone (it is an unreliable remote), so the death checks camera distance
    instead of Active.
  - When the carcass comes first, the new actor claims it.
  - MonsterId is a kind, not a unique id.
  - The importer's shared RootPart skeleton is handled.
  - Rigged wind-ups match by `payload.Source`, and Specials play a clip of the same name when the rig has one.
- **CharacterAnimator:** the sword clip's wrist moved -45 degrees (the measured grip), and the impact yaw was tuned.
  The blade is level at the arc's height and crosses the front centre at the impact.
- Full write-up: side-session notes `B-wolf-rig-stage1.md` ("Studio tests").

## End of night 2026-12-23: origin mechanics, status
**Done and Play-tested** in Greenhaven with the test origin set on the server; the profile was restored to Origin "" afterwards:
- No origin: the Origin action is refused with Correction "Locked". A second cast inside the cooldown is refused with "Cooldown".
- Second Wind (heal over time): healed 34 HP at max 148 (target 30, plus natural regen).
- Stand Firm: a 40 hit dropped from 38 to 29 damage, the knockback was removed, and NoStaggerUntil was set.
- Gust Step: works at 0 stamina; the next hit returned "Dodged".
- Bramble Snare:
  - on a slime: a hit with SkillId origin_bramble_snare, then RootUntil set;
  - on the elite moss_golem: no root, a Slow instead.
- Moonveil: Smoke (SmokeUntil set).
- Kindle: KindleHits 4, then exactly 4 hits with Kindle = true, then the attribute cleared.
- Blink: the cast is accepted and OriginReadyAt is set. The movement itself needs C's client part.
- Passives:
  - BurnOnHit set BurnUntil on the slime.
  - GatherSpeed and BonusCommonDrop are built (GatheringService, LootService).
- CONTRACTS: my section "Plan 1.0: origin combat (session B)" is added.
- Dev hook: CombatService:DevResetOrigin(player), Studio only.

**Untested:**
- NightCrit (a statistical check).
- GatherSpeed and BonusCommonDrop in Play.
- Blink's movement and Gust Step's motion on the client (C's work).
- Moonveil actually dropping a monster's aggro, which is MonsterService:DropAggro, already used by the Daggers Smoke.
- Several origin players at once.

**Seen:** a client error at UIController:485 ("attempt to call a Instance value", `self.Toasts:Hint`) when a Correction arrives. It's C's file; I've reported it to C.

**Not mine:** the MaxHealth, OutOfCombatSpeed and PotionHealing passives; the coordinator asked A.

**Next, in order:**
1. The Forgekeeper boss (K's brief: concepts/27-world/v4-zones/FORGEKEEPER-BRIEF.md).
2. The zone monsters Glowcap, Slagling and Blight Stag (section 5 of WHISPERING-FOREST-PLAN.md and IRON-HILLS-PLAN.md).
3. A Play check of the untested origin items once C's button is in.
4. Spellblade, cleanly.
- **2026-12-23 (late):** both rigged wolves are wired into Greenhaven `Assets.Monsters` and saved as place v87.
  - Assets: wild_wolf 81035831782116, veteran 129722453434333.
  - Both were checked in Play: posed, LOD hidden, veteran picked at level 6.
  - The Meadow gets them when the owner runs Publish to Package on Greenhaven's Assets (package 104853456848585).
  - Clips: `models/wolf-rig/renders/studio-2026-12-23/`.

### Two small origin fixes, first next session (added by the coordinator, 2026-12-24)
- **Both points below fixed by the coordinator on 2026-12-24, not run yet.**
- **KindleHits:** the attribute keeps its old value until the next hit after the buff expires. Clear it at KindleUntil. (C hides it after Duration, so players see no difference.)
- **Moonveil:** it reuses SmokeUntil, which mixes with the Daggers Smoke. Give it its own `VeilUntil`. (C already ignores SmokeUntil for Moonveil.)
