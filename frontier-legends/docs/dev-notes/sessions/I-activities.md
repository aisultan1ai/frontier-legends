# Session I: small games and events (Activities), PLAN-1.0

Task from the coordinator, 2026-12-23: the eight small games for Meadow v4 (`concepts/27-world/v4-zones/MEADOW-V4-PLAN.md`), reusable in the Forest and Iron Hills.

Status (2026-12-23): code written, independent review done and fixed, and all five shared patches (§3) applied with the coordinator's OK. Selene on src/shared, src/server and src/client: 0 errors. The 4 remaining warnings are not in these files. Nothing has run in Studio and nothing is committed.

## 1. Shape

- **Extends `Data/ZoneEvents`** (B's zone-events file) with `ZoneEvents.Activities` and `ZoneEvents.ActivitySettings`. Wave entries use B's format (`MonsterId`, `Count`, `PerPlayers`, `Level`), plus `At` (seconds into the event).
- **`ActivityService`** (server, zones; mine): one service for every Kind. A new game of an existing Kind needs only a data entry and tagged map parts.
- **`ActivityController`** (client; mine): notes, songs, glows, the slide, spring physics, the horn, the Defend bar, the lamb's walk animation.
- **No new remotes.**
  - Server: ProximityPrompts handled on the server, plus Notify kind `Activity`, which Toasts ignore.
  - Shared state: attributes on the root.
- **Rewards are decided on the server:**
  - `Reward = { Table?, XP?, Gold? }`, at most once per UTC day per player and game (`Counters["Act_<id>"]`).
  - Small and never needed for progress.
  - GameEvents `"Activity"` (id) fires for E's dailies.
- **Several players at once:** Sequence and Echo progress is per player. Defend and Beacon are shared and server-wide per site. Escort is one escort per lamb.
- **Touch and gamepad:** every input is a ProximityPrompt or stepping onto a pad.
- **No prompt that does nothing:**
  - A game whose data, parts or hook is missing gets no prompt; Studio logs one warning.
  - A paid Offering hides on the client once today's blessing is used.
  - Shared events disable their prompt on the server while running or cooling down.

## 2. Kinds and map markers (H's proposal, accepted: `concepts/27-world/v4-zones/SMALL-GAMES.md`)

- Each game is a Folder `workspace.Map.Games.<GameId>`.
- The Folder holds an invisible part **`Root`** with tag **`MiniGame`** and attributes `GameId` (a key in `ZoneEvents.Activities`) and `Radius`.
- The other points are invisible parts in the same folder. The code finds them **by name**. On the server it also writes `Role` and `Index` attributes onto each point (replicated), and the client reads those.
- A `Role` attribute set by hand overrides the name. The name-to-role map can be changed in `ActivitySettings.Points`.
- Ids are H's GameIds. A game in another zone gets its own id, e.g. `forest_frog_choir`.

| Kind | Game | Points | Notes |
|---|---|---|---|
| Sequence `Ascending` | stone_circle | `Stone_1..7` (`Note` 1..7, 1 = lowest; default Note = the number), `Chest` | Each stone gets a prompt. Playing low to high glows the chest and sends the loot to the bag (per player, daily). The chest never needs opening. |
| Sequence `Echo` | frog_choir | `Frog_1..5` | The first press plays a 4–5 note song on the frogs; repeat it. |
| Offering | wishing_well | `Root` (the prompt, on the rim), `Water` (splash) | 10 gold for a 10-minute XP boost. Off until A's `AddXPBoost` exists. |
| Launcher | bubble_springs | `Spring_1..4` with `Size` = radius | Each swells on a shared clock; standing on it while it swells throws you up. No prompt. |
| Slide | flour_chute | `Top`, `Path_1..n` (on the chute surface, ~10 studs apart), `Bottom` | The prompt is at `Top`. |
| Defend | raided_stores | `Door` (prompt and centre), `WolfFrom_1..3` | Uses `Radius` from the Root. 60 s, three waves. |
| Beacon | signal_fire | `Fire` (prompt and the code's own flame), `Horn` | Lit for 5 min. The horn sounds 4 s later. |
| Escort | lost_lamb | `Start_1..3` (one picked at random), `Goal` | Wolves come from a ring 40 studs out. **Off** until `ServerStorage.Assets.Activities.Lamb` exists (no stand-in). |

Place the prompt points (stones, frogs, well rim, Top, Door, Fire) where players stand or within reach (10 studs), not inside rocks.

## 3. Shared patches (coordinator)

### 3.1 `Data/ZoneEvents.luau` (applied 2026-12-23)
The live data is the source of truth: `ZoneEvents.ActivitySettings` and the 8 Meadow games, plus `meadow_chests`, `forest_chests` and `hills_chests`. K's 16 Forest and Iron Hills games land chunk by chunk with the map (`concepts/27-world/v4-zones/SMALL-GAMES-FOREST-IRON.md`).

### 3.2 `server-data/LootTables.luau`: add next to `event_slime_swarm`
```lua
	-- Small games (ActivityService), one roll per player per day.
	act_stone_circle = { Gold = { 10, 20 }, Drops = {
		{ Id = "herb_healing", Chance = 1, Count = { 1, 2 } },
		{ Id = "potion_health_small", Chance = 0.5, Count = { 1, 1 } },
	} },
	act_frog_choir = { Gold = { 5, 10 }, Drops = { { Id = "potion_health_small", Chance = 0.4, Count = { 1, 1 } } } },
	act_lost_lamb = { Gold = { 8, 14 }, Drops = { { Id = "herb_healing", Chance = 0.6, Count = { 1, 2 } } } },
	act_raided_stores = { Gold = { 15, 25 }, Drops = {
		{ Id = "potion_health_small", Chance = 0.6, Count = { 1, 2 } },
		{ Id = "part_wolf_fang", Chance = 1, Count = { 1, 2 } },
	} },
```

### 3.3 `PlaceConfig.luau`
- In the `Zone` list, after `"QuestService"`: `"ActivityService", -- small games (session I; Data/ZoneEvents.Activities)`.
- In `OPTIONAL`: `ActivityService = true,`.

### 3.4 `ClientBootstrap.client.luau`
- In `ORDER`, after `"InteractionController"`: `"ActivityController", -- small games (session I); optional`.
- In `OPTIONAL`: `ActivityController = true`.

### 3.5 `CONTRACTS.md`: a new section
```markdown
# Small games and events (Activities; PLAN-1.0, 2026-12-23)
Design: docs/dev-notes/sessions/I-activities.md.
- **Data:** `ZoneEvents.ActivitySettings` and `ZoneEvents.Activities` (per id: `Place`, `Kind` = Sequence | Offering | Launcher | Slide | Defend | Beacon | Escort, `Name`, Kind fields, `Daily`, `Reward = { Table?, XP?, Gold? }`). Loot tables `act_*`.
- **Map:** `workspace.Map.Games.<GameId>`: a part `Root` tagged `MiniGame` with `GameId` and `Radius`, plus named points (Stone_n, Chest, Water, Spring_n with Size, Top, Path_n, Bottom, Door, WolfFrom_n, Fire, Horn, Start_n, Goal). The server writes `Role` and `Index` on the points. A game with missing points is off and has no prompt.
- **Net:** no new remotes. The server handles ProximityPrompts (attributes `Interaction = "Activity"`, `ActivityId`). Notify kind `Activity` carries `{ Event = Note | Wrong | Solved | Song | Blessed | Slide | Beacon | Defend | Escort, Id, ... }`; Toasts ignore it.
- **Attributes (replicated):** player `ActivityDay` and `ActivityDone` (today's used rewards, "id1,id2"). Root `ActivityOn`; Defend `State`, `EndsAt`, `Integrity`, `IntegrityMax`; Beacon `LitUntil`; Escort `State`, `LambUser`. Points get `Role` and `Index`; pads get `Offset`.
- **Profile:** `Counters["Act_<id>"]` = the UTC day of the last reward (no schema change).
- **GameEvents:** `"Activity"` (activityId) on every reward.
- **Hooks:** `CharacterService:AddXPBoost(player, seconds, source) -> boolean` (A, for the well). `CharacterService:MarkTeleport` (during the slide). `MonsterService:Spawn`, `Despawn`, `Died` and `GetMonstersInRadius` (B, existing).
- **Owners:** I owns `ActivityService` and `ActivityController`. H owns the map roots. C owns the SoundLibrary entries `NoteStone`, `NoteFrog`, `Splash`, `FireLight` and `Horn`.
```

## 4. Asks for other sessions
- **A** (done 2026-12-23, lint only): `CharacterService:AddXPBoost(player, seconds, source) -> boolean`.
  - Coordinator's decision: it **extends** the potion's `ActiveEffects.XPBoost` (no second +50 %) within the 60-minute cap. If the cap would waste any seconds, it returns false and the coin is refunded.
  - It returns false, with A's own message, when the cap would cut more than 60 s; the coin is then refunded.
- **B:**
  - No new hook. I use `Spawn` with `Level`, `XPMultiplier`, `NoLoot`, `Group = "act_<id>"`, `Aggro` and `Leash`, plus `Despawn`, `Died` and `GetMonstersInRadius`.
  - Please tell me if pooled models break `table.find(spawned, model)` after a respawn of the same model.
- **C:** 5 SoundLibrary entries: `NoteStone` (a clear stone chime, one pitch), `NoteFrog` (a single croak), `Splash` (a bubble pop), `FireLight` (a fire whoosh) and `Horn` (a distant horn). A missing entry stays silent.
- **E:** dailies can count GameEvents `"Activity"`.
- **G/B:** the lamb model at `ServerStorage.Assets.Activities.Lamb`, an AnimationController rig, and a walk animation id for `WalkAnimation`.
- **H:** the markers from §2, as in H's brief (SMALL-GAMES.md).

## 5. Play checks (Studio, once the windows are free)
1. Set `DevPlaceMode = "Zone"` and `DevZone = "MeadowFields"`, with H's markers in `workspace.Map.Games`.
2. **Stones:** play 1..7 for a chest, loot and XP. Play again: no second reward, and the "today's reward" message shows. A wrong stone resets. Two players at once each have their own run.
3. **Frogs:** the first press plays a song with glows and notes; repeating it rewards you. The prompt text changes from Listen to Sing.
4. **Well:** pay 10 gold for a 10-minute XP boost; afterwards the prompt is hidden. Without A's hook there is no prompt at all.
5. **Springs:** standing on a swelling pad throws you up. It works on touch and gamepad. Several pads take turns.
6. **Chute:** slide from top to bottom with no speed-check warning in the output, and you can't slide in combat.
7. **Stores:** start, wolves come in 3 waves, the bar shows; win with store left and get the reward with ≥ 20 s inside and ≥ 1 hit. A loss despawns the wolves. The prompt is gone during the 10-minute cooldown.
8. **Fire:** a 1.5 s hold lights it, the flames come on, and the horn sounds 4 s later. Players nearby are rewarded too. Unlit again after 5 min.
9. **Lamb** (once the model exists): it follows you; after 25 s wolves come; a wolf touching the lamb fails it; reaching the pen wins.
10. With a game's parts missing there is no prompt and one Studio warning. `ActivityService:DevResetDaily(player)` resets the day's rewards.

## 6. Review fixes (independent review, 2026-12-23)
1. **Scenery names:** only BaseParts and Attachments outside any Model in the game folder count as points, so a door or hearth model named `Door` or `Fire` is scenery. A single role with two points gives one Studio warning.
2. **Echo:** the frog prompts are off locally while the song plays. Your own right notes keep "Sing" up as long as the server keeps the song.
3. **Signal fire:** its sound plays at the fire, or not at all when the fire isn't streamed in. Only the horn is 2D.
4. **Lamb:**
   - Only the root part is anchored, so the walk animation can move the limbs.
   - The pivot height is taken from the bounding box.
   - The ground cast respects CanCollide and ignores characters and `workspace.Runtime`.
   - The walk animation plays on the server, so every player sees it.
   - A new start point is picked for every run.
5. **Stuck runs:** the Defend and Escort loops run in a pcall; an error ends the run (Lost) and despawns the wolves.
6. **Daily state:** now in the player attributes `ActivityDay` and `ActivityDone` instead of a Notify, so no race at login. The client clears it after UTC midnight.
7. **Ring spawns** use the same filtered ground cast.
8. **Glows** outline the nearest visible prop within 8 studs of an invisible marker.
9. **Defend** works without WolfFrom points (ring) and uses the Root's `Radius`.
10. **Slide:**
    - A rooted player gets a message.
    - The client stops sliding if something else moves the player.
    - Any slide reward comes at the bottom.
11. **Lamb timeout and bystanders:** a time-out tells the player why. Bystanders of the fire or the stores who already had today's reward get no "come back tomorrow" line.

## 7. World chests and the one daily blessing (coordinator, 2026-12-23)
- **Kind `Chest`:** one entry per zone (`meadow_chests`, `forest_chests`, `hills_chests`) holds every chest of that zone. The points are named `Chest_1..n` and can sit anywhere in `workspace.Map.Games.<zone>_chests`, with one `Root` part anywhere in that folder.
  - Each chest has a 0.6 s hold prompt and opens once a day per player. The server checks the distance and the day list.
  - The first 12 chests a day, across all zones, roll `chest_<zone>`: a little gold, materials, and sometimes a potion. After that a chest gives only `ChestToken` (2 gold) and a friendly line.
  - The opened look is per player: the client hides that player's prompt and swings a `Lid` part in the prop open (hinge on the lid's local +Z edge).
- **One blessing a day:** every Offering (the Wishing Well, the Hot Spring) shares one daily slot, `ActBless`. Whichever comes first counts. The others hide their prompt, and on approach the caption says where today's blessing came from.
- **Profile:** four small keys that hold one day only, reset at UTC midnight: `ActDay`, `ActDone`, `ActBless`, `ActChests` (e.g. "m3,m7,f12").
- **Extras for K's games:**
  - `Note_n` works as a neutral piece name.
  - `Power` on a Spring point sets that pad's launch power (Cap Steps).
  - Beacon `Flame = "Light"` gives a glow with no fire; `Glow = "<PartName>"` turns those parts under `workspace.Map` Neon while lit (Elder Lights).
  - `SoundFallback` covers an empty sound entry (frogs use NoteStone until NoteFrog exists).

### Next session, first (added by the coordinator, 2026-12-24)
- **Stone circle:** a full correct run never registered in the Meadow Play test. The stones stand about 6 studs apart and each prompt reaches 10, so a neighbour's prompt can win. Shorten the reach, then play the stones, the well and the springs through.
- **Mounts:** set `MaxWade` to 3 (the stream crossings are about 2.5 studs deep). The model's `Rig` attribute becomes `"Woolhorn"`, with a separate attribute that marks it as a mount. No AnimationController or Animator in the model (I-mount.md §10 still lists it).
