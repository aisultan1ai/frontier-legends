# Session E (quests): what the client can rely on

Files: src/shared/Data/Quests.luau (content), src/server/Services/QuestService.luau.

- **Schema extension:** a `Kill` objective may carry `School = "Sword" | "Daggers" | "Bow" | "Staff"`. Only kills made
  with a weapon of that school in the Primary slot count. Used by the 4 "quest 2" school quests. QuestInfo.objectiveText
  could append " with " .. Weapons.Schools[School].Name (the server's Progress toast already says "Defeat Wild Wolf with Sword & Shield 2/4").
- Profile `Quests.Active[id].Progress` is a plain array, one number per objective, all initialised to 0 on accept.
  Counts for Kill/Gather/Collect/Craft/Skin/UseItem; mastery level reached (capped at the goal) for Mastery;
  0/1 for Enhance, Talk, Reach, Travel, Equip. Mastery/Equip/Enhance latch once done. Collect follows the inventory
  (server rechecks every second and at turn-in). This matches QuestInfo.progress.
- `Notify("Quest")` payloads:
  - Accepted: Text = quest Name. Completed: Text = quest Name (sent before the rewards, so LevelUp toasts follow it).
  - Progress: Text = e.g. "Defeat Wild Wolf 3/5", "Bring Slime Gel 2/6", "Sword & Shield Mastery 2/2", "Reach Meadow (done)".
    Max 1/s per quest; a change inside the second is sent when the second ends.
  - Ready: Text = "Ready to turn in: <Name> (<NPC name>)". Not re-sent on rejoin for quests already ready.
    Always arrives after that quest's last Progress: checkReady flushes a throttled Progress first (see below).
- Abandon sends `Notify("Message", { Text = "Quest abandoned: <Name>" })` (no Quest event).
- Errors are `Notify("Message")`: "Move closer to Borin.", "Requires level 4.", "Your quest log is full (10 quests).",
  "Bring 3 × Slime Gel.", "Your inventory is full. Make room for the reward.", "Main quests can't be abandoned.", etc.
- Prompts: NPC prompt named "NpcPrompt" (ActionText "Talk", ObjectText = Npcs[id].Name, attributes Interaction = "Npc",
  NpcId) on the tagged part (Model: PrimaryPart or first BasePart). Board prompt "QuestBoardPrompt" (ActionText
  "Daily Quests", ObjectText "Quest Board", Interaction = "QuestBoard"). HoldDuration 0, distance Balance.Interact.Distance.
- TalkTo(npcId) is honoured within Interact.Distance + 4 of that NPC. Talk progress arrives as a Quests Delta a frame
  later, so an open dialog should re-render on the `Quests` key (QuestDialog already does).
- Daily roll: on profile load, on the board prompt, on AcceptQuest, and every second (day change while online).
  Only quests whose Level ≤ the player's level at roll time are offered. Dailies left active from an earlier day
  stay active and can still be turned in.
- In Studio only, if the map has no part for an NPC id (or no QuestBoard), the proximity check passes with a warning.

## Fix 2026-12-15: "Ready to turn in" before the last progress toast (slice 4 playtest)
- Cause: Progress is throttled to 1/s per quest. A count that moves inside that second (a second wolf killed
  quickly, or a Collect count from loot/gather picked up by the 1 s tick, which can land a hair under 1 s after the
  previous send) was sent later by `task.delay`, while `checkReady` sent "Ready" at once. So "Ready" went out first.
- Fix (QuestService only): the delayed send is now a cancellable thread (`ProgressNotice.Pending: thread?`).
  `checkReady` calls `flushProgress` before "Ready": it cancels the timer and sends the waiting Progress now, on the
  same "Notify" remote, so the client gets Progress then Ready in order. `forgetQuest` (accept/abandon) also cancels a
  waiting send, so a stale count can't arrive after re-accepting. Client toasts are FIFO; no client change needed.

## Slice 6: QuestService in the dungeon place (checked 2026-12-15)
- No hard map needs. Init only stores registry refs to PlayerData, Economy, Inventory, Character and Mastery, which
  are all core services. Start only reads tags (NPC, QuestBoard, QuestArea), so an empty map gives no prompts and no
  Reach. There is no WaitForChild on workspace or on map parts. It never touches Waystone, Gathering, Forge, Shop or
  LoginReward (`Travel` objectives just get no events there).
- Works there: Kill (`ruin_skeleton` / `ruin_warden`), Skin, UseItem, Mastery/Equip/Enhance/Collect state checks,
  the daily roll, Ready toasts.
- `DungeonClear` is ignored for now: it is not an objective kind yet. To use it later, add
  `DungeonClear = "Dungeon"` to EVENT_FIELD/KNOWN_KINDS, plus text and validation.
- Change: the Studio-only "no NPC part -> proximity check skipped" fallback is off when `Places.Current()` is
  "Dungeon", so accept and turn-in are refused there in Studio as they are live ("Move closer to <NPC>.").


## Сердце леса design (step 1: proposal, 2026-12-15; no code yet)
Sources: GDD 2.2, 2.3, 9.2, 9.4, 10.1, 10.2 and 14.2; Data/Quests; QuestService. Status: the owner approved
Q1–Q4 and the map sites (2026-12-15, through the coordinator). The unlock is agreed with B (§3). Q5 waits for B's
boss design. **No code yet:** the chain and the boss start together, after the owner approves B's boss design.

**Owner decisions (2026-12-15):**
- **Q1, trigger:** level 15 or higher **and** the Ruins cleared at least once.
- **Q2, secrecy:** the quest text stays in shared `Data/Quests`; only the reveal conditions go in server-data
  `HiddenQuests`.
- **Q3, golem:** `heartbound_golem` is an awakened form that exists alongside Moss Golem; Moss Golem stays at level
  12 in the forest.
- **Q4, main chain:** main quest 12 (not written yet) gets a light rumour line about "the old oak in the deep wood".
  No marker, and the chain stays hidden.
- **Q5, arena access:** waits for the owner's approval of B's design. B and E agree:
  - the arena is open to everyone as a server event;
  - one shared root wall (`GuardianGate`, B) closes the glade's north opening between appearances for everyone,
    unlocked players
    included;
  - it opens at the 5 min warning and closes only after the boss is gone and the glade and its opening are empty;
  - no chain step happens inside the glade.
- **Q6, Codex entry:** later.
- **Map:** the layout in H-environment.md, "Update after E's reply", approved by the owner and the coordinator
  (final, 2026-12-15: H's build, which the coordinator kept). See §5.

GDD anchors:
- 9.4: the Guardian (level 20) arena opens after this chain. After that, the boss spawns every 45 min while at least
  one player on the server has finished the chain, with a 5 min warning.
- 10.1: hidden quests are not in the log until a trigger condition is met.
- 2.3: a secret's value rests on a condition, not on a riddle, since the place will be on YouTube within days.
- 14.2: hidden-quest conditions live in ServerStorage.

### 1. How it is found
- **The object:** a strange thing in the forest, the **Withered Heartwood**. It is a huge dead grey oak with a faint
  green glow in a hollow at its base, in a secluded grove at (315, -150) behind a hidden cleft in the east hills
  (see §5). The Guardian's Glade is far to the south, at (200, -346). Anyone
  can walk up to it: it is an NPC-tagged part (`npc_heartwood`) with a normal "Talk" prompt.
- **The condition:** the server checks it when the player talks to the oak.
  - Character level 15 or higher.
  - The Ancient Ruins cleared at least once (profile `Dungeon.ancient_ruins.Clears >= 1`).
  - The story: the Warden's fall stirred something under the roots.
- **Condition met:** the first quest is accepted on the spot (no Accept button). The toast reads "Quest accepted: Whispers in the Bark".
- **Condition not met:** a hint Message instead.
  - Level under 15: "The bark is cold. Whatever sleeps here does not hear you."
  - Ruins not cleared yet: "Something stirs far below the roots... but not for you, not yet."
- **No other hints:** no board listing, no NPC rumour, no marker. The oak gets no `!` until it is revealed (needs a
  small change in C, see §4). The ward circles, grove and golem exist for everyone, as ordinary deep-forest content
  for levels 16–18, which the map lacks today.
- **Why this trigger:** it needs exploring, not buying. The condition (level and the Ruins) keeps a YouTube spoiler
  harmless. It reuses the NPC prompt and dialog flow, so the client needs no new interaction.

### 2. Steps (Type = "Hidden", 5 quests)
XP: levels 15 to 20 take 77 000 XP (`XPToNext` 12 000 + 13 600 + 15 300 + 17 100 + 19 000). The chain gives about
20 000 of that (about 25%; the Ruins and grinding give the rest). Gold stays modest (GDD 11).

| # | id / Name | Lv | Giver -> TurnIn | Objectives (existing kinds) | Rewards |
|---|---|---|---|---|---|
| 1 | `heart_whispers` "Whispers in the Bark" | 15 | Heartwood -> Kael | Talk `npc_hunter_kael` | 1 500 XP, 60 g |
| 2 | `heart_rot_beneath` "Rot Beneath the Roots" | 16 | Kael -> Kael | Kill `blight_thornling` x10; Collect `part_blighted_sap` x5 | 3 500 XP, 120 g, `potion_xp` x1 |
| 3 | `heart_old_wards` "The Old Wards" | 17 | Kael -> Heartwood | Reach `area_ward_north`, `area_ward_east`, `area_ward_south` | 3 500 XP, 120 g, `crystal_mana` x3 |
| 4 | `heart_keeper` "The Moss-Bound Keeper" | 18 | Heartwood -> Heartwood | Kill `heartbound_golem` x1 | 5 000 XP, 150 g, `quest_heart_seed` x1 |
| 5 | `heart_planting` "The Heart Takes Root" | 19 | Heartwood -> Heartwood | Collect `quest_heart_seed` x1 (planted at turn-in); Kill `blight_thornling` x15 | 6 500 XP, 250 g, `stone_enhance_1` x3, Gems 10; **its completion unlocks the Forest Guardian** (`UnlockQuest`) |

Each step has `Requires` = the step before it. Steps 2–5 are ordinary quests behind their `Requires`, so the client
already keeps them hidden until the previous step is done.

**Text drafts (Offer / Progress / Complete):**
1. Offer (Heartwood, as a feeling, not a voice): "The glow in the hollow pulses once, like a slow heartbeat. A word
   that is not a word: *seed*. Someone in the forest camp should hear of this." / Progress: "Kael knows these woods
   better than anyone." / Complete (Kael): "The old oak... glowing? My grandmother said a Guardian slept under the
   deep forest, and that the oak was its heart. I thought it was a story for children."
2. Offer: "If the Guardian is waking, so is whatever has been eating at it. There's a blight in the deep woods, grey
   moss and thorny things that weren't there last season. Cut them back and bring me their sap. I want to see it." /
   Progress: "Thornlings, ten. And the sap, five flasks of it." / Complete: "Smells like rot and old iron. This isn't
   natural sickness. Something's feeding on the forest."
3. Offer: "There are stone rings in the forest, older than Greenhaven. Hunters say the game won't graze inside them.
   Visit all three, then go back to your oak. If they mean anything, it'll know." / Progress: "North by the forest
   edge, east among the old trees, south in the deep woods." / Complete (Heartwood): "As you step close, the glow brightens.
   Three rings, three wards. One of them was broken from the inside."
4. Offer: "Under the roots, a shape of moss and stone, its chest split around something that glows. The keeper of the
   seed has turned against the tree it guarded." / Progress: "The golem waits in the mossy hollow." / Complete: "The
   golem crumbles. In your hands is a seed the size of a fist, warm as a living thing."
5. Offer: "The hollow at the base of the oak is shaped for the seed. The blight will not let it go quietly." /
   Progress: "Hold the grove, then return the seed to the heart." / Complete: "Roots drink the seed. Green runs up
   the dead bark like fire. Somewhere beyond the trees, a wall of roots draws back, and something enormous opens its
   eyes."

Level gates: 15 / 16 / 17 / 18 / 19. The arena and boss are level 20 (GDD 9.4: the arena zone is 18–20).

### 3. The unlock (agreed with B, 2026-12-15)
- **B's hand-off, accepted:**
  - `Data/WorldBosses.forest_guardian.UnlockQuest = "heart_planting"` (the coordinator lands it);
  - at every turn-in, QuestService fires `GameEvents.Fire(player, "QuestComplete", questId)`, after Completed and
    SaveNow. It is a new generic kind; the coordinator adds it to the GameEvents header. It is useful beyond the boss
    (Codex, analytics);
  - B's WorldBossService also reads `data.Quests.Completed[UnlockQuest]` on profile load, so a finish in an earlier
    session counts.
- **Dropped:** E's earlier `Unlocks` field, `:HasUnlock` and the "Unlock" kind. B reads `Quests.Completed`, so there
  is no profile schema change.
- **Timing:** the first finish on a server wakes the Guardian 5 min later, with a server-wide warning, as the
  chain's finale. After that it comes back every 45 min while a finisher is online (B, GDD 9.4).
- **Confirmed by B (final, 2026-12-15).** B filters "QuestComplete" for `id == UnlockQuest` and reads
  `Quests.Completed[UnlockQuest]` on Loaded. The golem marker has Radius 8 and AggroRange 24, and gets a leash of 30
  in B's step 2, so it stays in its hollow, about 150 studs from the Heartwood. B writes the golem and thornling
  loot tables in step 2, after the owner approves.
- **Monsters (B):** `blight_thornling` is a separate id from the Guardian's sprouts (kills and Sap must not count
  from sprouts); G may share the mesh. `heartbound_golem`: Count 1, RespawnTime 600, level 18,
  HealthMultiplier ~8, and a small loot table of its own (B). The Heart Seed comes from E's step-4 reward, not
  from loot.
- **Final interaction:** the turn-in of `heart_planting` at `npc_heartwood` (the Heartwood) is the "touch the heart"
  moment. No extra Reach or stump object is needed.

### 4. Data and code it needs
**Shared, by the coordinator:**
- `Data/Quests`, E's own file: 5 entries with `Type = "Hidden"`, plus header doc for it.
- `Data/Npcs`: `npc_heartwood = { Name = "Withered Heartwood", Role = "Ancient oak", Zone = "Deep forest" }`.
- `Data/Items`:
  - `quest_heart_seed`: Name "Heart Seed", Category "Quest" (new; not sellable, Value 0), Rarity Epic;
  - `part_blighted_sap`: "Blighted Sap", Monster Parts, Uncommon, Value 6.
- `Data/Monsters` (B): `blight_thornling` (16–18, Aggressive, packs of 2–3, drops `part_blighted_sap`) and
  `heartbound_golem` (level-18 Mini Boss, 10 min respawn).
- `Systems/GameEvents` header: kind `"QuestComplete"` (questId); B's design lists it too.
- `Data/WorldBosses` (B's design): `forest_guardian.UnlockQuest = "heart_planting"`.
- **No new objective kinds.** The chain uses Talk, Kill, Collect and Reach.

**Server-only (GDD 14.2):**
- `src/server-data/HiddenQuests.luau` (new, E), holding the reveal conditions:
  `heart_whispers = { At = "npc_heartwood", Level = 15, DungeonClears = { ancient_ruins = 1 }, Hints = {...} }`.

**QuestService (E):**
- `Type = "Hidden"` is valid. A hidden quest with a reveal row can't be taken through AcceptQuest; it is
  auto-accepted on TalkTo at its `At` NPC once the conditions hold, otherwise the hint goes out.
- Fire GameEvents "QuestComplete" at every turn-in.
- Main quest 12, when written: a rumour line about the old oak (Q4).
- Hidden quests can be abandoned; the oak offers the quest again.

**Client (C):**
- QuestInfo, QuestDialog and the NPC markers skip `Type = "Hidden"` quests that are not active or completed (no `!`
  over the oak, no Accept button).
- The quest log shows Hidden quests like Side quests once active, perhaps tinted green.
- Optional: the oak looks bloomed to players who have the unlock.

**Leak note:** the quest text in shared `Data/Quests` can be read by exploiters. Only the reveal conditions are
server-only. Moving whole hidden quest definitions server-side needs a new reveal remote and a change in the client's
QuestInfo; see open question Q2.

### 5. Map (final: H's build, kept by the coordinator 2026-12-15; H places the markers)
| Need | Spot (centre) | Tags read by E |
|---|---|---|
| Withered Heartwood (quest NPC) | the secluded grove at **(315, -150)**, behind the hidden cleft in the east hills | `NPC`, `NpcId = "npc_heartwood"`; QuestArea `area_heartwood` around it |
| Ward north | (200, -90) | QuestArea `area_ward_north` |
| Ward east | (265, -175) | QuestArea `area_ward_east` |
| Ward south | (122, -276) | QuestArea `area_ward_south` |
| Blighted Grove | thornling spawns at (305, -212) and (318, -243) | `MonsterSpawn` `blight_thornling` (B) |
| Golem hollow | (80, -340) | `MonsterSpawn` `heartbound_golem` (B) |
| Guardian's Glade | (200, -346); `GuardianGate` across its north opening | B's tags |
- The quest text names no exact spots. It says "north near the forest edge, east among the old trees, south in the
  deep woods" for the wards, "under the south ridge, west of the glade" for the golem, and "far to the south" for the
  root wall.

### Open questions for the owner
- **Q1, trigger:** level 15 **and** one Ruins clear, at the oak. Or level only, so solo players aren't blocked by the dungeon?
- **Q2, secrecy:** quest text in shared data (cheap; only the conditions are hidden), or full hidden definitions
  server-side (extra remote and client work; matches GDD 14.2 exactly)?
- **Q3, Moss Golem:** GDD 9.2 has it as a level-12 mini boss. Should the chain's `heartbound_golem` (level 18) be its
  awakened form beside it, or replace it at level 18?
- **Q4, main chain:** GDD 10.1 says main quests 7–12 lead "to the Forest Guardian". Should main 12 point at the oak
  (a nudge, still behind the same condition), or should the chain stay fully hidden and the main chain end
  elsewhere?
- **Q5, arena access:** open to everyone during the event, and unlocked players only otherwise? (B to propose, owner to approve.)
- **Q6, Codex:** add a "Secrets: Heart of the Forest" entry once the Codex exists (GDD 10.2).

## Serdtse lesa step 2: code (2026-12-15; smoke-checked in Greenhaven Play by the coordinator: hints, reveal, DevSetQuest, heart_planting turn-in, QuestComplete)
- `Data/Quests`: the 5 Hidden quests and the header doc for `Type = "Hidden"`.
- `src/server-data/HiddenQuests.luau` (new): the reveal rule for `heart_whispers`.
- QuestService:
  - AcceptQuest refuses a Hidden quest without Requires;
  - TalkTo at its Giver runs the reveal: it starts the quest, or sends the hint for the first failed rule;
  - the reveal rules are validated at start;
  - GameEvents "QuestComplete" fires at every turn-in, after SaveNow;
  - dev hook `QuestService:DevSetQuest(player, questId, "Active" | "Ready" | "Completed" | "Clear")`.
- Main quest 12 isn't written yet, so the rumour line waits for it.
- Rule for C, sent through the coordinator: a Hidden quest without Requires never shows "!" or an Accept button, and
  is shown only while active or after it is completed.


## Main quests 7-12 design (step 1: proposal for the owner, 2026-12-16; no code)
Sources:
- GDD 2.1, 2.2, 9.2, 10.1;
- CONTRACTS slices 4-8;
- HANDOFF;
- main quests 1-6 in `Data/Quests`.

The GDD gives main quests 7-12 two jobs: lead from the Training Ground toward the Forest Guardian, and teach every
system. It names **no villain**. The next region is Moonwood (Update 1, levels 18-35), and the GDD says a story
"guide quest" opens each new region.

### 1. Arc: "Echoes of the Ancients"
- **Hook from quest 6.** Maren closes it with: "the old ruins beyond the hills are stirring. We will need you again."
- **What is happening.** The Ancients' old constructs are waking up all over Greenhaven, and they are not evil:
  - the tremors have driven the Ancient Spider brood mother out of her nest;
  - moss golems walk the deep forest;
  - a Warden still guards the Ancient Ruins.
- **What the player learns.** Magister Orrin reads the ruin runes. Something below the ruins kept the land asleep,
  and its seal is failing.
- **Climax (quest 10).** The player clears the Ancient Ruins, and the Warden falls.
- **Fallout.** The Warden's fall stops the tremors, but a grey blight starts spreading in the forest (blight
  thornlings, which already exist). Quest 12 fights it back.
- **Ending.** Kael gives the owner-approved rumour about "the old oak in the deep wood" (Q4, no marker). It opens the
  hidden chain for players who go looking. Maren then tells of the "moon roads" north, a text-only teaser for
  Moonwood.
- **Systems each quest teaches:**
  - 7: an elite fight;
  - 8: a mini-boss;
  - 9: the overworld ruins, Waystone ws_ruins, and reading lore;
  - 10: a party and the dungeon;
  - 11: enhancing and the Elemental tier;
  - 12: the late forest, and the way into the hidden chain.

### 2. The quests
All six are Type Main, and each one `Requires` the quest before it (6 -> 7 -> ... -> 12).

**XP budget.** About 28 000 XP in total. That is about 33% of the 84 900 XP needed from level 9 to level 18
(`XPToNext`); the hidden chain, the Ruins, dailies and kills cover the rest. Gold stays modest (GDD 11).

| # | id / Name | Lv | Giver -> TurnIn, where | Objectives (existing kinds unless flagged) | Rewards |
|---|---|---|---|---|---|
| 7 | `main_brood_mother` "The Brood Mother" | 9 | Maren -> Greta, Iron Cave | Reach `area_spider_nest`; Kill `ancient_spider` x1 (elite, **new**); Kill `cave_spider` x8 | 2 200 XP, 100 g, `part_spider_silk` x4, `crystal_mana` x2 |
| 8 | `main_stones_that_walk` "Stones That Walk" | 11 | Greta -> Guildmaster Rhea, deep forest | Kill `moss_golem` x1 (mini-boss lvl 12, **new**); Kill `thornback_boar` x4 | 3 000 XP, 120 g, `stone_enhance_1` x2, `potion_health_small` x3 |
| 9 | `main_gate_of_the_ancients` "Gate of the Ancients" | 12 | Rhea -> Magister Orrin, ruins approach | Reach `area_ruins_approach`; Kill `ruin_skeleton` x8 (new **hub** spawns outside the gate); Talk `trainer_staff` (Orrin reads the rune rubbing) | 3 800 XP, 150 g, `potion_xp` x1 |
| 10 | `main_into_the_ruins` "Into the Ancient Ruins" | 13 | Orrin -> Orrin, the dungeon | **DungeonClear** `ancient_ruins` x1 (**new objective kind**) | 5 000 XP, 200 g, `stone_enhance_1` x3 |
| 11 | `main_an_edge_for_old_stone` "An Edge for Old Stone" | 15 | Orrin -> Borin, the forge | Enhance any weapon to +3; Kill `ruin_skeleton` x15 (hub or dungeon) | 6 000 XP, 250 g, `blueprint_elemental` x1 (Q5) |
| 12 | `main_the_grey_blight` "The Grey Blight" | 17 | Borin -> Elder Maren, via Kael | Kill `blight_thornling` x12; Talk `npc_hunter_kael` (oak rumour, Q4) | 8 000 XP, 300 g, Gems 15, `stone_enhance_1` x3 |

Notes:
- **Levels.** They follow the monster ranges: cave spiders 8-12, Ancient Spider 10, Moss Golem 12, Ruin Skeleton
  12-16, thornlings 16-18. A player leaving quest 6 at level about 9 should reach 12 by quest 9 and 17 by quest 12.
  Levels 17 to 20 then come from the hidden chain, the Guardian, the Ruins and dailies.
- **Quest 10, solo.** The Warden scales to 6 000 HP for one player, so the quest needs no party. The text suggests
  one, and the party UI already exists.
- **Quest 10, the new kind.** GameEvents `"DungeonClear" (dungeonId)` already exists; DungeonService fires it when
  the player opens the chest. QuestService needs only `EVENT_FIELD.DungeonClear = "Dungeon"`, the objective text
  ("Clear the Ancient Ruins"), and validation against `Data/Dungeons`. QuestService already runs in the dungeon place
  (checked in Slice 6), so the event is counted there, and the profile carries it back.
- **Quest 11.** Enhancing to +3 costs 4 stones, every try succeeds, and the stones come from quests 6, 8 and 10.
  Borin forges "an edge for old stone" and hands over an Elemental blueprint. That is a story-guaranteed way into the
  Elemental tier, which today drops only on pity rolls.
- **Quest 12.**
  - Rumour line, in Kael's Complete text: "Old Hesk swears the dead oak deep in the wood glows at night. I don't go
    there."
  - Maren's ending: "the moon roads north are closed for now, but not forever."

**Text drafts (Offer only; Progress and Complete come at code time):**
- 7, Maren: "The ground trembles at night, and Greta says the spiders have gone mad. Something big has climbed out of
  the old nest. See her at the Iron Cave."
- 8, Greta: "The brood mother wasn't the only thing the shaking woke. Rhea's scouts saw a rock walking in the deep
  wood. A rock! Go see the Guildmaster before someone gets flattened."
- 9, Rhea: "My scouts saw lights at the ruins gate and bones that walk. Clear the approach, and bring Magister Orrin
  a rubbing of the runes. He'll want to read them."
- 10, Orrin: "These runes are a warden's oath. Something below keeps watch, and it's failing. Gather friends if you
  can and go down into the Ruins. Whatever guards the deep hall must be stilled."
- 11, Orrin: "The Warden fell, but there are more of these old stones out there, and steel barely scratches them.
  Borin swears he can forge an edge that bites old stone. Earn it."
- 12, Borin: "The tremors stopped, but Kael says the forest is going grey. Thorny things, sap like rot. Help him
  hold the line, then tell the Elder."

### 3. Content each quest needs (reuse first)
| Piece | For | Owner | Model cost | Notes |
|---|---|---|---|---|
| `ancient_spider`, elite, lvl 10, Iron Cave nest | 7 | B data, coordinator lands it | **0**: reuse the cave spider veteran model at about 1.6x | GDD 9.2: x3 HP, Posture (deferred), summons spiderlings, drops Spider Silk and Mana Crystal. Summoning reuses B's Brain helpers (`Spawn` adds); a simple version has no summons. |
| `moss_golem`, mini-boss, lvl 12, deep forest | 8 | B data | **0 extra**: shares the golem model with `heartbound_golem` (Slice 7) | GDD 9.2: x10 HP, ground-slam circle, 10 min respawn, rare Ancient Core (off for now, Slice 7). The heartbound golem is the glowing-rune "veteran" of the same mesh. |
| Hub `ruin_skeleton` spawns, 2 markers, at the ruins approach (outside the gate) | 9, 11 | H markers; B confirms the level (12-13) | **0**: existing skeleton and veteran models | The first 12-16 overworld content in Greenhaven. They must not block the Waystone (-26, -240) or the forecourt where parties gather. |
| QuestArea `area_spider_nest` | 7 | H | 0 | Iron Cave nest chamber (lower tier). |
| QuestArea `area_ruins_approach` | 9 | H | 0 | The forecourt and the path in front of the ruins arch. |
| Moss Golem spawn, 1 marker, deep forest | 8 | H | 0 | Separate from the heartbound golem hollow at (80, -340). Suggested: a mossy clearing in the deep band, at least 40 studs from the boar and wolf spawn edges. |
| Nest props: egg sacs, thick web sheets, bones | 7 | G or coordinator, **Blender** | 0 credits | Simple geometry. |
| Rune tablet at the ruins approach | 9 | **Blender** prop by H or the coordinator, the same pipeline as RuinGateSlab | 0 credits | Story dressing only. Orrin's Talk objective doesn't need it. Geometric runes, no crosses. |
| Objective kind `DungeonClear` | 10 | E (QuestService), C (QuestInfo text) | - | See the note under §2. |
| Dungeon | 10 | I | - | Nothing new. Main 10 is the guide quest the owner asked to come "later with main 7-12". The entry gate stays level 12 only (Q3). |
| NPCs | all | - | - | None new: Maren, Greta, Rhea, Orrin, Borin and Kael already exist. |
- **Rodin credits for main 7-12: 0 new.** This holds if the golem model planned for Slice 7 is shared (one Rodin
  model, about 4 credits, already counted there). Optional upgrade: a unique Ancient Spider model, about 4 credits (Q6).

### 4. Questions for the owner (recommended answers in bold)
1. **Arc.** "Echoes of the Ancients": old constructs waking, the Ruins Warden, then the grey blight, with no named
   villain until Moonwood. **Recommend: yes.** The GDD names none, and a villain fits better with the Moonwood
   update.
2. **Quest 12 and the Guardian.** It doesn't require the Forest Guardian, and it only carries the oak rumour (your
   earlier Q4). **Recommend: yes.** The hidden chain stays hidden.
3. **Dungeon gate.** It stays "level 12 only", and main 10 is the story guide into it, not a key. **Recommend:
   yes.** It doesn't block players who skip quests.
4. **Quest 10 needs one Ruins clear,** using the new `DungeonClear` objective kind; solo is possible. **Recommend:
   yes.**
5. **Quest 11 rewards one Elemental blueprint,** once per character. **Recommend: yes.** It is the one guaranteed
   blueprint. The drop paths (veterans 4%, Ruins chest 15%, Guardian 25%, all with pity) stay as they are.
6. **Ancient Spider and Moss Golem** from GDD 9.2 are built now, reusing the spider-veteran and golem models.
   **Recommend: yes, reuse.** A unique Ancient Spider model (about 4 credits) can come later.
7. **Overworld Ruin Skeletons** at the ruins approach, levels 12-13, give Greenhaven its first level 12-16 field
   content. **Recommend: yes.**
8. **XP budget** of about 28 000 for main 7-12, about a third of levels 9 to 18. **Recommend: yes.**
9. **Moonwood teaser** at the end of quest 12. **Recommend: text only for now.** There is no gate prop until Update
   1 is scheduled.
10. **Ancient Core** stays out (Slice 7), and no main quest gives it. **Recommend: yes.** A real use comes with
    Moonwood or Legendary recipes.
11. **Social systems** (trade and guilds) are taught by an optional side quest from Rhea ("Find a guild or start
    one"), not by the main chain. It needs two new objective kinds, `JoinGuild` and `Trade`. **Recommend: later,**
    after J's playtest; the main chain stays combat and story.

Flow map: `concepts/24-main-quests/main-7-12-flow.png`, with its source in `concepts/24-main-quests/src/`.

## Main 7-12: code (step 2, 2026-12-16; static checks only, not run in Studio)
The owner approved all 11 recommended answers.
- **`Data/Quests`:**
  - `main_brood_mother`, `main_stones_that_walk`, `main_gate_of_the_ancients`, `main_into_the_ruins`,
    `main_an_edge_for_old_stone` and `main_the_grey_blight`, with the full texts, chained by `Requires` from
    `main_thornback_hunt`, and the rewards as in the design table;
  - `MainOrder` extended;
  - header doc for the new kind.
- **The guaranteed blueprint.** Quest 11 gives `blueprint_elemental` x1 as a plain reward item. Main quests complete
  once, so it comes once per character. The pity counters (ElementalPity, RuinsBlueprintPity) are not touched.
- **QuestService, new objective kind `DungeonClear`:**
  - shape: `{ Kind = "DungeonClear", Dungeon = dungeonId, Count = n? }`;
  - it is counted (`EVENT_FIELD.DungeonClear = "Dungeon"`, in COUNTED and KNOWN_KINDS), from GameEvents
    "DungeonClear", which DungeonService fires when the chest opens;
  - toast text: "Clear the <Dungeon Name>";
  - validated against `Data/Dungeons`.
- **QuestService, softer checks:**
  - a Kill or Skin target that is not in `Data/Monsters` now **warns only** and no longer disables the quest. It was
    for `ancient_spider` and `moss_golem` until B landed them.
  - New hub-only start check `checkMapMarkers`: it warns once for each Reach area without a QuestArea part, and for
    each quest NPC without an NPC-tagged part (e.g. `area_spider_nest` and `area_ruins_approach` until H places
    them). It never disables anything.
- **Client:** C added `DungeonClear` to QuestInfo ("Clear the <Dungeon Name>"; Count 1 shows the done tick) on 2026-12-16; static check only.
- **Static check:** the block and end balance of QuestService matches (286 openers / 286 `end`); the brackets in
  Quests and HiddenQuests balance. There is no Luau analyzer on this machine.

## Zones behind portals: quest side (spec I-zones-spec.md §4.1-4.5, 2026-12-16; static checks only)
- **`Data/Npcs.Place`:**
  - Kael and Heartwood: WhisperingForest. Greta: IronHills. Everyone else: Greenhaven (nil also means Greenhaven).
  - The zone camp vendors are not added yet.
- **`Quests.Areas = { [areaId] = PlacesKey }`:**
  - Greenhaven: training, viewpoint.
  - MeadowFields: meadow.
  - WhisperingForest: forest_edge, forest_deep, ward_north/east/south.
  - IronHills: cave_entrance, cave_depths, spider_nest.
- **Main 9 "Gate of the Ancients":**
  - `Reach area_ruins_approach` is dropped. The quest is now 8 `ruin_skeleton` kills (in the dungeon), then Talk to Orrin (owner default).
  - Quest 11's Offer and Progress now say "in the Ruins".
- **Gate names in quest text:** North = Meadow, East = Forest, West = Iron Hills, South = Ruins. About 20 lines changed.
- **QuestService:**
  - `currentPlaceKey()` (with a fallback until `Places.CurrentKey` lands), `npcPlace`, `areaPlace`.
  - `checkMapMarkers` runs in hub and zones, for this Place's areas and NPCs only.
  - The Studio isNear leniency applies only to this Place's NPCs, and to boards in the hub only.
  - validateData skips `Areas`. It warns if a Reach area is not in `Quests.Areas`, or if an area or NPC names an unknown Place; that check runs only once `Places.Get` exists.
- **Hidden chain:** every step and the boss are in WhisperingForest, and the reveal rule uses profile data only, so nothing breaks across Places.
- **Open, asked of I/H on 2026-12-16:**
  - Does the hub keep the viewpoint (`area_viewpoint`)?
  - The compass directions in the ward, golem and finale texts follow the new Forest layout.
  - Where do the Ancient Spider and Moss Golem spawn?

### Zone text edits on hold (H's provisional answers, 2026-12-16; apply only once the zone plans are final)
- **Viewpoint:** the hub keeps the deck (`area_viewpoint`, unchanged). Draft "Lay of the Land":
  - **Offer:** "The Guild needs adventurers who know the land. Walk the Meadow Fields beyond the North gate, then climb the town viewpoint and look at the roads out of Greenhaven."
  - **Complete:** "Now you've seen it: four gates, four roads. Meadow, forest, hills, and the Ruins to the south. Welcome to the Guild's map."
- **Forest Place compass:**
  - camp and return portal on the west edge; Heartwood in the centre; wards at N/E/S around it;
  - glade in the far east, with a root wall across its west approach.
  - Drafts:
    - **Wards Progress:** "North, east and south of the old oak, one ring each."
    - **Golem (heart_keeper) Progress:** "The golem waits in its mossy hollow south of the old oak, in the deep woods."
    - **Finale Complete:** "...Far to the east, the wall of roots before the glade draws back, and something enormous opens its eyes."
  - The current golem text says "west of the glade"; check it against the final glade position.
- **Spawns:** Ancient Spider is in IronHills `area_spider_nest` (the deepest chamber). Moss Golem is in the Forest's forest_deep (centre-south). Quests 7 and 8 already fit, so no text change is needed.

## Zone "magnets" (reviewer, hub-zones consult §5.5), draft 2026-12-16
**Status:** draft only. It goes in together with the held text edits once H's zone plans are final. Coordinates come from H's v2 plans (Place-local, -Z is north).

**Why quests and not vendors:** each zone camp already has the potion and loot vendor (spec §0), so a second shop would split the crowd instead of pulling it together. Quest-givers with a short chain bring every new arrival in the level band to the same spot.

### 1. Meadow: Farmer Wil at the mill farm (required)
- **NPC:** `npc_farmer_wil = { Name = "Farmer Wil", Role = "Farmer", Zone = "Mill Farm", Place = "MeadowFields" }`, at the barn on the farm rise.
- **Area:** new `area_farm_fields` (MeadowFields), the wheat fields where `Spawn_Rabbit_South/North` already are.
- **Quest a.** `side_wheat_thieves`, "Wheat Thieves", Side, level 2, Giver and TurnIn Wil.
  - Requires `main_first_steps` (the North gate is closed before it).
  - Objective: Kill `meadow_rabbit` x8.
  - Reward: 160 XP, 25 g, `potion_health_small` x2.
  - Offer: "Rabbits! Hundreds of them, or it feels like it. They're eating my wheat down to the roots. Chase a few out of the fields, would you?"
  - Progress: "The fields by the barn. They're fast, but they're not clever."
  - Complete: "Ha! That'll teach them, for a week at least. Here, you look like you could use these more than I can."
- **Quest b.** `side_slimes_in_the_ditch`, "Slimes in the Ditch", Side, level 3, Requires a.
  - Objectives: Kill `forest_slime` x6; Gather `herb_healing` x4.
  - Reward: 220 XP, 35 g.
  - Offer: "The slimes have got into the irrigation ditch and they're souring the water. Clear them out, and pick me some healing herb on your way. The cow's been poorly."
  - Progress: "The ditch runs from the barn down to the stream. The herb grows along the banks."
  - Complete: "Clean water and a happy cow. You're welcome at this farm any time. Tell them in town that Wil sent you."
- **Optional:** Wil also gets a `Shop` part (ShopService, not mine) selling only potions at the hub price. **Recommendation: no**, because the camp vendor at the portal already sells them.

### 2. Forest: ward_east as a quest spot (E (250, 10))
The wards are Reach steps in the hidden chain (`heart_old_wards`, level 17), so today only hidden-chain players ever visit them. To make the east ring a shared spot:
- **Kael quest** `side_the_east_ring`, "The East Ring", Side, level 16, Giver and TurnIn Kael.
  - Requires `main_an_edge_for_old_stone` (around level 15, when the deep forest opens for the main story). It is open to everyone; the hidden chain is not required.
  - Objectives: Reach `area_ward_east`; Kill `blight_thornling` x10; Collect `part_blighted_sap` x3.
  - Reward: 3000 XP, 110 g, `crystal_mana` x2.
  - Offer: "There's a ring of old stones in the east hills, and the grey stuff is crawling all over it. Whatever those stones were for, the blight wants them. Go and look, cut back what's there, and bring me some of that sap."
  - Progress: "East from the old oak, up on the rocky shoulder. The thornlings come back fast; don't stand still."
  - Complete: "Rot and old iron again. And the stones were warm, you say? Strange. Keep your eyes open around that oak."
  - The Complete text is a soft nudge toward the hidden chain, without giving it away.
- **Map needs (H and B):**
  - 1 `MonsterSpawn` `blight_thornling` next to the ring (Count 3, R 10) and one more within 40. This adds to the reviewer's "Скверна ≥ 3 spawns" without a new spot.
  - The reviewer's 3rd Forest Waystone sits at the ring, as `ws_forest_east`.
- **Clash with the main story:** Main 12 (`main_the_grey_blight`, level 17) kills thornlings as well. Both quests count from the same spawns, which is fine (more players, one spot).

### 3. Iron Hills: Scout Brann at the old watchtower (mid tier, levels 9-11)
- **NPC:** `npc_scout_brann = { Name = "Scout Brann", Role = "Hill Scout", Zone = "Old watchtower", Place = "IronHills" }`.
- **New areas (IronHills):**
  - `area_pass_lookout` (90, -140), upper tier;
  - `area_cave_mid`, the mid cave entrance (-115, -60).
- **Chain**, 3 Side quests that need `main_deep_veins` (the Iron Hills intro). Each one Requires the previous.
  - **a. `side_a_light_on_the_tower`, "A Light on the Tower", level 9.**
    - Objectives: Gather `ore_iron` x8 (ore ledges, mid tier); Kill `thornback_boar` x4 (the reviewer's new lower-tier boar spawns by the river).
    - Reward: 750 XP, 80 g.
    - Offer: "This tower used to burn a signal fire every night. Then the brazier cracked and the boars ate the watchman's supplies. Bring iron for a new brazier, and teach the boars some manners."
    - Progress: "Ore on the ledges below, boars down by the river."
    - Complete: "There she burns. Greta's camp can see it now, and so can anyone lost in these hills."
  - **b. `side_what_the_tower_sees`, "What the Tower Sees", level 10.**
    - Objectives: Reach `area_pass_lookout`; Reach `area_cave_mid`; Kill `cave_spider` x6.
    - Reward: 1000 XP, 90 g, `potion_health_small` x2.
    - Offer: "From up here I saw lights on the pass and webs over the middle cave mouth. My knees won't take the climb any more. Be my eyes?"
    - Progress: "The lookout on the pass, then the middle cave. Spiders at the cave, mind."
    - Complete: "Webs thick as rope, and the ground shaking under the pass. Something below these hills is awake. Tell Greta, and keep your blade close."
  - **c. `side_the_last_signal`, "The Last Signal", level 11.**
    - Objectives: Kill `frost_wolf` x6 (or `cave_spider` x10 if B has not landed `frost_wolf`); Collect `part_spider_silk` x4.
    - Reward: 1400 XP, 120 g, `stone_enhance_1` x1.
    - Offer: "The rope bridge to the snow line is frayed through. Spider silk will mend it, and nothing's stronger. While you're up there, the white wolves have been stalking my signal runners."
    - Progress: "Silk from the cave spiders, wolves on the upper tier."
    - Complete: "The bridge holds and the runners are safe. You've earned your place at my fire. Whatever is waking under the hills, at least we'll see it coming."
- The rewards sit between `side_webs_in_the_dark` (level 9, 700 XP) and the main quests of the same level, about a third to a half of a main quest.
- **Not a Daily:** spec §0 keeps dailies in the hub.

### Owner questions
1. Should Farmer Wil also have a small potion shop? **Recommendation: no**, the camp vendor already sells potions.
2. Should "The East Ring" be open to everyone at level 16? **Recommendation: yes.** The alternative is to unlock it with `heart_whispers`.
3. Should "The Last Signal" use `frost_wolf` (needs B and a model) or `cave_spider` for now? **Recommendation:** `cave_spider` now, then switch when `frost_wolf` lands.

### Open map point (check before the held text edits go in)
H's v2 Forest plan puts the Guardian Glade at (0, -262), which is **north** of the Heartwood (0, 0). The Heartbound Golem's hollow is at (-235, -200), to the northwest. The provisional answer the coordinator relayed said "Glade in the far east". The held finale and golem texts need the final directions. With v2 as drawn, they would read:
- finale: "Far to the north, the wall of roots before the glade draws back...";
- golem: "...in its mossy hollow in the north-west woods".

### Decisions (coordinator for the owner, 2026-12-16), apply on "final"
- **Owner answers:**
  - Wil has no shop.
  - "The East Ring" is open to everyone at level 16.
  - "The Last Signal" uses `cave_spider` x10 now, then `frost_wolf` x6 once B lands it (B is coding it).
- **The source of truth for the Forest is H's v2 plan:**
  - Glade north of the Heartwood, with a root wall ringing it and 3 gaps (S road, E cliff lookout, W ravine/Golem Hollow).
  - Heartbound Golem in its own hollow in the W ravine.
  - Wards at N, E and S of the oak.
  - The texts stay directional, with no coordinates. **These replace the "east" drafts above.**
- **Final directional texts for the hidden chain:**
  - `heart_old_wards` Progress: "North, east and south of the old oak, one ring each."
  - `heart_keeper` Progress: "The golem waits in its mossy hollow down the west ravine."
  - `heart_planting` Complete: "Roots drink the seed. Green runs up the dead bark like fire. Far to the north, the wall of roots around the glade draws back, and something enormous opens its eyes."
- **The full apply list on "final":**
  - these 3 lines, plus "Lay of the Land" (the viewpoint showing 4 gates and 4 roads);
  - NPCs `npc_farmer_wil` and `npc_scout_brann` (Data/Npcs with Place);
  - areas `area_farm_fields`, `area_pass_lookout` and `area_cave_mid` in `Quests.Areas`;
  - 6 Side quests: `side_wheat_thieves`, `side_slimes_in_the_ditch`, `side_the_east_ring`, `side_a_light_on_the_tower`, `side_what_the_tower_sees` and `side_the_last_signal`.
  - H places the NPC parts and the QuestArea parts. QuestService already warns about any that are missing, so the quests can land before the map.

### Forest v3 changes (H's fixes, relayed 2026-12-16); these override the drafts above
- **Heartbound Golem:** it now sits in a dead-end hollow in Guardian's Reach, on a branch off `ws_glade` with a level 18 sign, beyond the glade to the north-west. The W ravine hollow is now "Fern cave".
  - `heart_keeper` Progress: "The golem waits in its mossy hollow past the glade, at the end of the path from the glade's Waystone."
  - **Replaces** "down the west ravine".
- **ward_east and `ws_forest_east`:** both moved west, onto the green (phase-1, levels 4–10) side of the Blight border.
  - **Wards text:** "North, east and south of the old oak" still holds, as long as the ring stays east of the Heartwood. Check this on "final".
  - **"The East Ring" (level 16), map ask dropped:** no thornling spawns at the ring. That would put level-16+ monsters on the phase-1 side, against the reviewer's 60–80 stud border rule. The quest keeps its objectives (Reach `area_ward_east`; Kill `blight_thornling` x10; Collect `part_blighted_sap` x3), and the kills happen just across the grey border.
  - The ring plus its Waystone becomes the meeting point before players cross into the Blight.
  - **New "The East Ring" Progress:** "The ring stands on the green side of the grey border, east of the old oak. The thornlings are just across it; don't follow them too deep."
  - **New "The East Ring" Offer:** "There's a ring of old stones east of the old oak, right where the grey stuff begins. The blight is pressing up against it like it wants in. Go and look, cut the thornlings back across the border, and bring me some of that sap."
  - **Fallback (not chosen), if the owner wants a phase-1 magnet instead:** make "The East Ring" level 8 (Reach ring; Kill `thornback_boar` x6; 600 XP, 70 g).
- **Archived in-hub zones (QuestAreas, the old Kael and Greta camps):** waiting for the coordinator's list of affected quests.
- **Decided (coordinator, 2026-12-16):** "The East Ring" stays at level 16, as the gateway into the deep Forest stage (16–20). The level-8 fallback is dropped.

## Archived hub zones: quest-to-Place map (paper, 2026-12-16; source: H's v3 zone plans `concepts/25-town/portal-hub/v3-zones/zones_v3.py`, plus the coordinator's v3-fix notes)
**Status:** no Quests.luau edits until "final". Coordinates are Place-local (-Z is north). "Ph1" means the region H ships in phase 1.

### NPC homes
| NPC | Place | Sub-region | Spot |
|---|---|---|---|
| `npc_hunter_kael` | WhisperingForest | A Sunlit Glades (4–6) | Kael's camp, about (-380, 400), next to the portal and `ws_forest` |
| `npc_miner_greta` | IronHills | A Greta's Camp & River (7–8) | Greta's camp and lift bottom, about (300, 400), with `ws_cave` |
| `npc_heartwood` | WhisperingForest | C Heartwood Ring (8–10) | the Heartwood trunk (0, 0), with `ws_heartwood` |
| `npc_farmer_wil` (new) | MeadowFields | C Brookfarm | barn (250, 150) |
| `npc_scout_brann` (new) | IronHills | C Ore Ledges & Watchtower | watchtower (330, -40), with `ws_watchtower` |

### Areas
| Area | Place | Spot (v3) | Used by |
|---|---|---|---|
| `area_meadow` | MeadowFields | Slime Bowl (-40, 60) | main_quenching_gel, side_eyes_on_the_frontier |
| `area_farm_fields` | MeadowFields | Brookfarm fields (260, 230) | Wil quests (draft) |
| `area_forest_edge` | WhisperingForest | Sunlit Glades (-340, 360) | main_wolves_at_the_edge, side_stones_that_remember |
| `area_forest_deep` | WhisperingForest | Moss dell (-300, -40); see flag F2 | main_thornback_hunt |
| `area_ward_north` / `_east` / `_south` | WhisperingForest | (150, -300) / (250, -40) / (-60, 300) | heart_old_wards, side_the_east_ring |
| `area_cave_entrance` | IronHills | cave lower entrance (40, 270) | main_deep_veins |
| `area_cave_depths` | IronHills | crystal tunnels (-100, 130) | main_deep_veins, side_webs_in_the_dark |
| `area_spider_nest` | IronHills | nest (-300, -310) | main_brood_mother |
| `area_cave_mid` / `area_pass_lookout` | IronHills | (-220, -60) / (220, -330); see flag F5 | Brann quest b (draft) |
| `area_training`, `area_viewpoint` | Greenhaven | unchanged | main_first_steps area, side_eyes_on_the_frontier |
| `area_ruins_approach` | Greenhaven | S gate | **no quest uses it any more** (main 9 rework). H can drop it or keep it as decor. |

### The 17 quests
"Route" is the walk a player makes. A hop between Places is a portal via the hub or a cross-Place Waystone.

| Quest (Lv) | Giver → objectives → TurnIn | Places on the route | Verdict |
|---|---|---|---|
| main_quenching_gel (2) | Maren (hub) → Slime Bowl, slimes, gel → Borin (hub) | hub → Meadow → hub | OK |
| main_wolves_at_the_edge (4) | Borin (hub) → Sunlit Glades wolves, skin → Kael (Forest A) | hub → Forest | OK, ends where the next quest starts |
| main_deep_veins (7) | Kael (Forest) → cave entrance, ore, depths → Greta (IH A) | Forest → Iron Hills | OK: one hop, and the story moves you on |
| main_thornback_hunt (8) | Greta (IH) → **Forest** dell + 4 boars → Maren (hub) | IH → Forest → hub | **Flag F1** |
| main_brood_mother (9) | Maren (hub) → IH nest, Ancient Spider, 8 cave spiders → Greta (IH) | hub → IH | OK; see F4 for the route to the nest |
| main_stones_that_walk (11) | Greta (IH) → Forest dell: Moss Golem + 4 boars → Rhea (hub) | IH → Forest → hub | Acceptable: one hop, the turn-in is in the hub, and the text already sends you to "the deep wood past the East gate". **F2:** no boars at the dell. |
| main_the_grey_blight (17) | Borin (hub) → **Blight** 12 thornlings + Talk Kael (Forest A, ~800 studs from the Blight) → Maren (hub) | hub → Forest → hub | OK if F3 is solved. Kael's camp is far, but `ws_forest_east` to `ws_forest` covers it. |
| side_eyes_on_the_frontier (3) | Rhea (hub) → Meadow bowl, then hub viewpoint → Rhea | hub → Meadow → hub | OK (the "Lay of the Land" text is held) |
| side_stones_that_remember (5) | Rhea (hub) → Sunlit Glades, then Waystone home → Rhea | hub → Forest → hub by Waystone | OK. It depends on A's cross-Place Waystone hop firing `Travel ws_town` on arrival (spec §3, `OnHopArrival`). |
| side_webs_in_the_dark (9) | Rhea (hub) → cave depths, 6 spiders → Rhea | hub → IH → hub | OK |
| prof_hunter_first_cuts (4) | Kael → skin 3 wolves → Kael | Forest only | OK |
| prof_miner_ore_and_echoes (7) | Greta → 12 ore → Greta | IH only | OK |
| heart_whispers (15) | Heartwood (Forest C) → Talk/TurnIn Kael (Forest A) | Forest only | OK (`ws_heartwood` to `ws_forest`) |
| heart_rot_beneath (16) | Kael → Blight thornlings + 5 sap → Kael | Forest only | OK if F3 is solved |
| heart_old_wards (17) | Kael → wards N/E/S → Heartwood | Forest only | OK. Directions check out (E (250, -40) is east of the oak, N is NNE, S is S). See F6. |
| heart_keeper (18) | Heartwood → Heartbound Golem (-225, -455), Guardian's Reach → Heartwood | Forest only | OK. The held text ("past the glade, from the glade's Waystone") fits. |
| heart_planting (19) | Heartwood → Blight 15 thornlings, seed → Heartwood | Forest only | OK if F3 is solved. See F6. |

### Flags and proposed fixes
- **F1. main_thornback_hunt makes you leave Greta's zone for another zone (IH → Forest → hub).**
  - The text is about Greta's **ore carts**. In v3, Iron Hills has thornback boars at levels 7–9 by the river and on the **old mine-cart rails** (`Spawn_Boar_Rails` (220, 260)).
  - **Fix (recommended):** keep the quest in Iron Hills.
    - Replace `Reach area_forest_deep` with `Reach area_mine_rails`, a new IronHills area at the old mine-cart rails (160, 300). Keep Kill `thornback_boar` x4.
    - Offer: "Thornback boars tore up our ore carts on the old rails. Drive them off, then tell the Elder the road is safe."
    - The player's level-7–9 stretch then stays in one zone (deep_veins → thornback → brood_mother).
  - `area_forest_deep` is then left with no quest. H can skip it, or keep it for main 8's flavour.
- **F2. The Moss Golem dell has no boars.**
  - The nearest are `Spawn_Boar_RingW` (-110, -70), about 190 studs away. Main 8's "4 boars" means a walk, and B's rule keeps boars 113+ studs from the golem.
  - **Fix (pick one):**
    - (a) Leave it as it is. The ring boars (Lmin 8) are on the way back from the dell.
    - (b) Swap it to 6 `ravine_stalker` once B makes that monster (the Mossy Ravine is 10–12). **Recommendation:** (a) now, (b) when stalkers land.
- **F3. The Blight is phase 2 in v3, but 4 quests need thornlings.**
  - Forest phase 1 is A, B, C, F and the ravine dell; the Blight (E) is phase 2 and closed at launch.
  - Thornlings spawn only in the Blight. That blocks main 12 (`main_the_grey_blight`), `heart_rot_beneath`, `heart_planting` and `side_the_east_ring`. It also blocks the hidden chain's finale, and with it the Guardian unlock.
  - **Fix (recommended):** ship a **Blight edge** slice in phase 1. That is the border strip by `ws_forest_east` and ward_east, with 2 thornling spawns (`Spawn_Thornling_Ward` and `_B`, 6 monsters). The cliff, the dead ring and the brutes stay phase 2.
  - Otherwise, `MainOrder` stops at quest 11 until phase 2, and the hidden chain stops after `heart_whispers`. **Owner/H call.**
- **F4. Iron Hills phase 1 is A, C, E (camp, ledges and watchtower, caves).**
  - The Ancient Spider nest (-300, -310) sits beyond the E box, toward the phase-2 pass and gorge. main_brood_mother (level 9) needs it **in phase 1** and **reachable through the caves** (middle exit, then the spider shaft). It should not be reached over the snowy pass, where frost wolves are level 11–13.
  - **H, please confirm.**
- **F5. Brann's quest b uses `area_pass_lookout` (the F pass) and `area_cave_mid` (the middle exit, on the D side).**
  - If either is phase 2, the quest swaps to `area_cave_depths` plus a new `area_lift_top` (230, 160), both phase 1.
  - Quest c already uses `cave_spider` until the frost wolves' tier F ships.
- **F6. The glade gate vs the root wall.**
  - v3 draws the Glade with a root wall that "opens after 3 wards", plus 3 gaps (S road, E cliff, W).
  - The contract agreed with B (§3 of the Heart chain design) is the **GuardianGate**: the boss fight unlocks for a player who has completed `heart_planting` (`UnlockQuest`). It does not open after the wards.
  - **Fix:** H's root wall should be B's GuardianGate, keyed to `heart_planting`, not to the wards. B and H should agree whether the S, E and W gaps are inside or outside that gate.
- **F7. The relayed v3-fix note says ward_east moved west to the phase-1 side.**
  - `zones_v3.py` still has ward_east at (250, -40), with `Spawn_Thornling_Ward` at (290, -70), about 50 studs away.
  - If the fix moved the ring west, keep the thornling spawn at least 60 studs inside the border. "The East Ring" still works, because the kills are "just across" the border.

### Decisions on F1–F7 (coordinator for the owner, 2026-12-16); apply on "final"
- **F1: yes.** `main_thornback_hunt` stays in Iron Hills.
  - **Objectives:** Reach `area_mine_rails` (new; IronHills, old mine-cart rails, about (160, 300)); Kill `thornback_boar` x4.
  - **Offer:** "Thornback boars tore up our ore carts on the old rails. Drive them off, then tell the Elder the road is safe."
  - **Progress:** "The old cart rails run below the camp, toward the river. The boars charge in straight lines; sidestep them."
  - **Complete:** unchanged ("The road is open again...").
  - `area_forest_deep` no longer has a quest (H may skip it). `Quests.Areas` gets `area_mine_rails = "IronHills"` and loses `area_forest_deep`.
- **F2:** `ravine_stalker` (levels 10–12) is in Data/Monsters. In `main_stones_that_walk`, Kill `thornback_boar` x4 becomes Kill `ravine_stalker` x6.
  - **Offer:** "...Rhea's scouts saw a rock walking in the deep wood past the East gate, and things that stalk in the ravine mist around it. A rock! Deal with it before someone gets flattened, then see the Guildmaster."
  - **Progress:** "The moss golem wanders the dell at the head of the ravine. Stay out of the circle when it slams the ground, and watch the mist for stalkers."
  - **Map:** v3 has `Spawn_Stalker_A` (-380, -90) and `_B` (-280, -230) near the dell, but the ravine floor is phase 2. At least one stalker spawn (A) must ship in phase 1 with the dell. Passed to the coordinator.
- **F3: yes.** The "Blight edge" slice ships in phase 1: the border strip by `ws_forest_east`, with 2 thornling spawns. Main 12, the hidden chain and "The East Ring" are unblocked; no quest change is needed.
- **F4:** confirmed. The nest is in phase 1 and reached only through the caves (2 routes). main_brood_mother is unchanged.
- **F5:** use the fallback. Brann's quest b is Reach `area_cave_depths` + Reach `area_lift_top` (new; IronHills, lift top station, about (230, 160)) + Kill `cave_spider` x6, as long as the pass and the middle exit are phase 2.
  - **Progress (fallback):** "The lift up to the ledges, then down into the crystal tunnels. Spiders in the tunnels, mind."
  - **Offer (fallback):** "From up here I saw lights in the deep tunnels and something moving at the lift top. My knees won't take the climb any more. Be my eyes?"
  - The Areas list gains `area_lift_top`. `area_pass_lookout` and `area_cave_mid` wait for phase 2.
- **F5b:** `frost_wolf` and `ridge_goat` (levels 9–11) are both in Data/Monsters now. Frost wolves live only in the phase-2 tier F.
  - For Brann's quest c, use **`ridge_goat` x6**: `Spawn_Goat_Ledge` (230, -40) is right by the watchtower, in phase-1 C. Keep `cave_spider` as the other count.
  - **Offer:** "...While you're up there, the ridge goats keep butting my signal runners off the ledges."
  - **Progress:** "Silk from the cave spiders, goats on the ledges."
  - Switch to `frost_wolf` when tier F ships.
- **F6:** the code stays authoritative. H's root wall is B's GuardianGate, keyed to `heart_planting`. The story order is "3 wards (`heart_old_wards`), then the keeper, then planting, then the wall opens", so the texts are unchanged.
- **F7:** the coordinator passes it to H.

**Apply list on "final" (adds to the earlier list):**
- `main_thornback_hunt`: objectives and texts (F1).
- `main_stones_that_walk`: objectives and texts (F2).
- `Quests.Areas`:
  - add `area_mine_rails`, `area_lift_top`, `area_farm_fields`;
  - add `area_pass_lookout` and `area_cave_mid` only when they are used;
  - drop `area_forest_deep`.
- Brann quests b and c in their phase-1 forms (F5, F5b).

### Applied: Meadow phase-1 items ("final" for the Meadow only, 2026-12-16; selene and stylua clean; not run in Studio)
- **Data/Npcs:** `npc_farmer_wil` (Farmer Wil, "Farmer", Zone Brookfarm, Place MeadowFields). H puts the part at the barn door, (232, 8, 128) in `meadow_phase1.json`.
- **Quests.Areas:**
  - `area_farm_fields = "MeadowFields"`, the wheat east of the barn, (260, 230) r 55;
  - `area_meadow` noted as the Slime Bowl, (-40, 60) r 120.
- **`side_wheat_thieves`** ("Wheat Thieves", level 2, Requires `main_first_steps`):
  - Objectives: Reach `area_farm_fields`; Kill `meadow_rabbit` x8.
  - Spawns: the rabbits Rabbit_South (300, 190), Rabbit_North (300, 60) and Rabbit_Orchard (260, 300) are east and south of the barn. The wolf moved away to (370, -60).
  - Reward: 160 XP, 25 g, `potion_health_small` x2.
  - The Reach step was added so the tracker points at the field.
- **`side_slimes_in_the_ditch`** ("Slimes in the Ditch", level 3, Requires a):
  - Objectives: Kill `forest_slime` x6 (Spawn_Slime_Field (170, 90) sits on the ditch); Gather `herb_healing` x4 (the herb nodes at (120, 85), (180, 115) and (215, 135) line the ditch).
  - Progress text now: "The ditch runs from the barn down toward the Slime Bowl."
- **Meadow texts:**
  - `main_quenching_gel` Offer: "The slimes crowd the Slime Bowl in the Meadow Fields..."
  - `side_eyes_on_the_frontier` Offer: "Walk down to the Slime Bowl in the Meadow Fields...". The viewpoint half of the "Lay of the Land" rewrite stays held until the hub plan is final.
- **Lint:**
  - selene flagged an `if_same_then_else` in `validateData` (two "unknown School" branches). They are merged into one; the behaviour is the same.
  - stylua reformatted Npcs and QuestService (formatting only).
- **Still on hold:** the Forest, Iron Hills and Brann items, and the hub viewpoint text.
- **Applied 2026-12-16 ("final" for the hub):** `side_eyes_on_the_frontier` ("Lay of the Land") now sends players to the lookout on the north-east wall: a tower deck at about (-96, 47), reached by the stair inside. The Complete text is "four gates, four roads". selene and stylua are clean.

## Hero origin and the first 10 minutes (design only, PLAN-1.0 stage 3, 2026-12-23)
**Status:** a proposal for the owner. No code, no Studio, nothing committed.

**Sources:**
- `docs/PLAN-1.0.md` §1 (Hero) and §6;
- review `2026-12-game-review.md` §4.6 and §4.7 (the first 10 minutes);
- GDD 21.1: no paid power and no paid random rewards;
- the owner's Ascendia Online reference (a chance roll with visible odds). We take the *feel* only: no names, no paid rolls.

### 1. Origins: 7 bloodlines of the Greenhaven frontier
**Rules for every origin:**
- Each origin has 1 visible trait that grows in 4 stages (levels 1, 6, 12 and 18), 1 small passive and 1 active skill on a 5th "Origin" button.
- Rarity buys **looks**, not power: a bigger trait, a nicer reveal, a name colour and a title.
- No origin maps to a real-world people or skin tone. Skin colour is a free choice on the Look screen for every origin.
- No angels, demons, halos, horns, crosses, crescents or six-pointed stars. Light motes are dots and swirls, never star polygons.

| Origin | Rarity, odds | Who they are | Visible trait (stage 1 → 4) | Passive | Active (Origin button) |
|---|---|---|---|---|---|
| **Hearthfolk** | Common, 28 % | settlers who kept the first fires of Greenhaven | warm amber freckle-marks on the cheeks → spreading over the hands → faint ember glow at night → embers drift from the hands when idle | potions heal **+5 %** | **Second Wind**: heal 12 % of max HP over 3 s (CD 60 s) |
| **Stonekin** | Common, 26 % | Iron Hills miners, said to have stone in their blood | grey stone veins on the forearms → shoulders → tiny quartz flecks catch the light → veins glint when hit | **+2 %** max HP | **Stand Firm**: 3 s with no stagger or knockback and −15 % damage taken (CD 45 s) |
| **Reedfolk** | Uncommon, 16 % | Meadow riders and herders | tufted ear tips → longer tufts → ears twitch at sounds → a short tufted tail | **+4 %** move speed **out of combat only** | **Gust Step**: one extra dodge with full i-frames (CD 25 s) |
| **Rootborn** | Uncommon, 15 % | children of the Whispering Forest | bark-line marks on the neck → tiny leaves sprout along them → green-flecked eyes → leaves rustle and shed when sprinting | gathering **+6 %** faster (not combat) | **Bramble Snare**: roots 1 monster for 1.5 s (bosses: slowed instead) (CD 30 s) |
| **Moonmarked** | Rare, 8 % | born on the night the old moon roads glowed (a hook for Moonwood after 1.0) | silver eyes → silver streaks in the hair → a soft silver rim-light at night → pale mist trails the feet | **+2 %** crit chance at night (in-game clock) | **Moonveil**: nearby monsters lose you (drop aggro, radius 20) and you fade for 3 s (CD 60 s) |
| **Emberblood** | Epic, 5 % | a line of the Ancients' forge-keepers (ties to the Iron Hills ancient forge) | thin orange cracks on the fingers → arms → cracks glow with each hit → small heat shimmer around the hands | **5 %** chance on hit to burn for 1 % of the hit per second, for 3 s | **Kindle**: the next 3 hits add a small fire burst at +10 % damage (CD 50 s) |
| **Starwoven** | Legendary, 2 % | the rare child the Waystones are said to "hum for" | tiny light freckles in swirl patterns → hair tips shimmer like aurora → 3 small light motes orbit slowly → the motes trace a ring when the Origin skill is used | **+4 %** chance of a bonus stack from gathering and monster drops (common items only) | **Blink**: a 14-stud teleport in the aimed direction (CD 35 s) |

**Power budget, under about 5 % between any two origins:**
- Each passive and active pair is priced in "% of combat output over a 3-minute fight" and must land at **2–4 %**:
  - Hearthfolk: about 2 % (healing);
  - Stonekin: about 3 % (HP, plus 3 s of mitigation per 45 s);
  - Reedfolk: about 2 % (one extra dodge per 25 s);
  - Rootborn: about 2 % (control);
  - Moonmarked: about 2 % (half the day, plus an escape);
  - Emberblood: about 3.5 % (burn and burst);
  - Starwoven: about 2 % (mobility; drops are economy, not power).
- **B checks this** with the combat sim against a level-10 Sword dummy fight.
- Non-combat perks (speed out of combat, gathering, drops) are capped low so they can never matter in PvE races.
- None of them affects XP, gold income at scale, enhancement odds or rare drops.

### 2. The Fate Draw: free, open odds, a pity guarantee, keep what you have
- **Where:** the "Rite of Origin" at the town obelisk, during the first quest chain. The obelisk "reads your blood".
- **At creation:** **3 free draws**, then the player **picks any one of the 3** they saw. No choice can be lost. There is a "Skip" that takes the first draw.
- **Later draws:**
  - 1 **Fate Token** at levels 5, 10, 15 and 20;
  - 1 from main quest 6 and 1 from main quest 12;
  - 1 on login day 7;
  - free promo codes, at most 1 per code.
  - A player holds at most 5 tokens.
- **Tokens are account-bound and cannot be traded.** They can never be bought with Robux, Gems or Gold, and nothing in the Robux shop gives them or improves the odds.
- **Keep it:** every later draw shows the result next to your current origin, with **Keep mine** and **Take new** buttons. Keep mine is the default and is highlighted. The token is spent, but the drawn origin goes into your **Origin Book**, which records every origin you have seen.
- **Pity, shown on screen:**
  - Rare or better within **10** draws;
  - Epic or better within **30**;
  - Legendary within **60**.
  - The counters carry over and are shown as "Rare+ guaranteed in 4 draws".
- **Duplicates:** drawing an origin you already have unlocks a **trait colour variant**, which is cosmetic. A draw is never wasted.

**Safe for 10–16-year-olds:**
- the odds are always on the panel, as % and as "1 in 50";
- there are no timers, no "rates up today" and no limited banners;
- no slot-machine sounds, no spinning reels and no fake "almost Legendary" near-miss animation. The reveal is one calm light pillar in the rarity colour;
- there is no shop button or Robux price anywhere on the Rite screen;
- the game never asks you to draw. Every quest and every boss is designed for every origin;
- one sentence on the panel: "Every origin is equally strong. Rarer ones just look rarer."

**Roblox rules** (checked 2026-12-23, Creator Docs "Paid random items"):
- The policy covers random items bought **directly or indirectly with Robux**, including currency bought with Robux. Those need full odds, `PolicyService:ArePaidRandomItemsRestricted` gating (for example UK and Brazil under-18s), and no trading of the results.
- Our draws are **earned only by play**, so they are not paid random items. We still show the odds, which follows the spirit of the rule.
- To stay outside the policy forever, these must never be sold for Robux, directly or through a currency: Gems, Gold, tokens, draws, pity resets or odds boosts.
- In the Content Maturity Questionnaire, answer "no paid random items".
- If the owner ever wants a paid draw, the PolicyService gating is mandatory, and the GDD 21.1 rule says no.

### 3. The Look screen: hair, face, skin, height (free Roblox features only)
- **Built from our own assets plus `HumanoidDescription`**, which can be applied in-experience at no cost:
  - BodyColors for the **skin** (10 swatches and a free picker);
  - our own **hair** accessories (12 styles made in Blender by G) with 10 colours;
  - our own **faces** (6 face decals, or the player's own Roblox face);
  - **height** through `BodyHeightScale` 0.95–1.05, plus build width 0.95–1.05.
- **The combat hitbox is fixed on the server**, so height is never power.
- **"Use my Roblox avatar"** toggle: shows your own Roblox look with your origin trait on top. "Hide my Roblox clothes" keeps the school outfit.
- **The origin trait sits on top** of whatever look is chosen, as accessories, decals and small glow parts.
- **When:** right after the first Rite (30 s, skippable: "Change later at the Inn mirror"), and any time at the **Inn mirror** in town, free.

### 4. The first 10 minutes, beat by beat
| Time | Beat | Where | Quest |
|---|---|---|---|
| 0:00–0:08 | camera flight over the Meadow, the forest and Greenhaven at golden hour; the logo; music swells | hub Place (a spline path) | none |
| 0:08 | lands behind the player on the **Pilgrim Road**, a caravan strip outside the town wall; a wolf howls | hub Place, private-feel strip | **NEW `main_on_the_road`** starts by itself |
| 0:15 | **fight**: wolves hit the caravan. The player holds a borrowed "caravan blade" (Sword) with **all 4 Sword skills open**, and hints pop up one per skill | Pilgrim Road | Kill `road_wolf` x4, then the alpha `road_wolf_alpha` x1 |
| 1:30 | the alpha falls: flash, sound, **first level-up (level 2)**, the caravan master gives a chest (2 potions, 20 g). He takes the blade back: "Get your own." | Pilgrim Road | done, auto turn-in |
| 2:00 | **the gate of Greenhaven** at sunset; the camera frames the obelisk and its ring | the Pilgrim Gate, then the plaza | **CHANGED `main_elders_welcome`**: Reach `area_obelisk`, Talk Maren |
| 2:30 | **Rite of Origin** at the obelisk: 3 free draws, keep one, then the Look screen (skippable) | obelisk | `main_elders_welcome` gains the new objective `{ Kind = "Origin" }` |
| 3:00 | "Every settler walks a path." Maren points down the School Lane. The player enters a **hall**, takes a weapon from its rack and gets the starting outfit in the school colour | the 4 halls on the plaza | **CHANGED `main_first_steps`**: Equip any school weapon, then Kill `training_dummy` x3 in that hall's yard; TurnIn = that school's trainer |
| 4:30 | the trainer offers the school quest (`school_<x>_1`, unchanged) and says Borin needs gel | hall | `main_first_steps` done (it is still the North gate key) |
| 5:00 | **North gate portal** to the Meadow (the loading screen shows Meadow art) | Meadow | **CHANGED `main_quenching_gel`** starts by itself (`AutoAccept`), with a target marker on the Slime Bowl |
| 5:30–9:00 | **first hunt**: the Slime Bowl, 6 slimes, 3 gel. The level-3 mark lands around here. Farmer Wil's barn is visible from the bowl | Meadow | (Wil's side quests pull players in) |
| 9:00 | Waystone `ws_bowl` home, then Borin's forge | hub | turn in to Borin |
| 9:30 | **first rare reward**: Borin forges a **guaranteed Rare (blue) weapon of your school** with a slow reveal and a light pillar. "Put a stone to it": **the first enhancement, +1**, which always succeeds | forge | `main_quenching_gel` reward; then **CHANGED `main_wolves_at_the_edge`** starts with `{ Kind = "Enhance", Level = 1 }` |

**Quest changes (exact):**
- **New `main_on_the_road`** (Main, level 1).
  - Giver and TurnIn: `npc_caravan_hale`, new, "Hale, the caravan master", on the Pilgrim Road.
  - `AutoAccept` on the first spawn.
  - Objectives: Kill `road_wolf` x4; Kill `road_wolf_alpha` x1.
  - Reward: 100 XP (exactly level 2), 20 g, `potion_health_small` x2.
- **`main_elders_welcome`:**
  - Giver: Aldric → Hale; Requires `main_on_the_road`.
  - Objectives: Reach `area_obelisk` (new); Talk Maren; **Origin** (new kind: confirmed in the Rite).
  - Texts rewritten for the gate and the obelisk.
- **`main_first_steps` (id kept, because Places.MeadowFields.RequiresQuest and TravelService use it):**
  - Giver: Aldric → Maren; Requires `main_elders_welcome`.
  - Objectives: Equip `School = "Any"` (new value); Kill `training_dummy` x3 (each hall yard gets 3 dummies).
  - TurnIn: `"school_trainer"`, a new token meaning the trainer of the school you equipped.
  - Reward: 120 XP.
- **`main_quenching_gel`:**
  - Requires `main_first_steps`; `AutoAccept = true`.
  - Reward: add `SchoolWeapon = "Rare"`, a new reward type, plus `stone_enhance_1` x1.
- **`main_wolves_at_the_edge`:** add `{ Kind = "Enhance", Level = 1 }` as the first objective.
- **`side_a_keener_edge`** (level 8, "+1 at least"): make it +3, because +1 is now in the first 10 minutes.
- **Captain Aldric:** stays at the Training Ground with an optional "basics" side quest (dodge, block, parry).
- **`MainOrder`:** on_the_road → elders_welcome → first_steps → quenching_gel → wolves …
- The school quests and Wil's quests are unchanged.
- XP check: level 2 at 1:30 (100 XP) and level 3 (+300) by about 9:30, from first_steps 120, elders 60, gel kills and the quest's 200.

**New QuestService features (E builds them):**
- the `AutoAccept` flag;
- the objective kind `Origin` (GameEvents "Origin");
- `Equip` with `School = "Any"`;
- TurnIn `"school_trainer"`;
- the reward `SchoolWeapon`, which goes through A's InventoryService.

### 5. Who needs to do what
| Who | Needs |
|---|---|
| **A (profile)** | Schema v9: `Origin = { Id = "", Book = {}, Tokens = 0, Pity = { Rare = 0, Epic = 0, Legendary = 0 }, Draws = 0, Pending = {} }` and `Look = { Hair, HairColor, Face, Skin, Height, Width, UseAvatar, HideClothes }`. **OriginService:** a server-side draw from `Data/Origins` odds plus pity; `Pending` holds the 3 creation draws until one is picked; token grants (levels, quests, day 7, codes); fully server-authoritative. Tokens are bound and not tradeable. The "school outfit and weapon on the first Equip in a hall" hook. A `SchoolWeapon` reward helper (a Rare of the equipped school). The tutorial spawn moves to the Pilgrim Road (`ZoneArrival From = "Tutorial"`). |
| **B (skills, monsters)** | `Data/Origins`: 7 passives and 7 actives, plus the 5th "Origin" slot in CombatService. The parity check, 2–4 % each, through the combat sim. `road_wolf` (level 1, low HP) and `road_wolf_alpha` (level 2 mini, readable telegraph), both reusing `wild_wolf`, the alpha with rune markings per the level-scaling rule. The loaner "caravan blade" with all 4 Sword skills, as a temporary Loadout override for the prologue that is removed on turn-in. |
| **C (screens)** | The camera-flight intro. Prologue skill hints. The **Rite of Origin** panel (3 cards, a calm reveal, the odds table, pity counters, Keep mine / Take new, the Origin Book). The **Look screen** (also from the Inn mirror). The School hall prompt (rack, outfit preview). The Rare-reward reveal (light pillar, slow-mo). The 5th Origin button (keyboard and mobile). A nameplate title and colour by origin rarity. Toasts for "Fate Token earned". |
| **H (places)** | The Pilgrim Road strip outside the town wall, about 120 studs, with a caravan, a broken cart and the wolf spawn ring, ending at a **side gate** (the Pilgrim Gate, not one of the 4 portal gates). The camera spline from the Meadow to the obelisk. `area_obelisk`. 3 dummies in each of the 4 hall yards, plus a weapon rack inside each hall. The Inn mirror (a part tagged for C's prompt). |
| **3D (G, Blender; no Higgsfield credits, since there are no monsters)** | 7 trait sets × 4 stages: ears and tail meshes; marks as textures or decals; small glow parts and particles. 12 hair meshes, 6 face decals, the 4 school starting outfits (one per colour), the caravan wagon and Hale. The wolves reuse existing models. |
| **E (me)** | The quest edits above, the 5 QuestService features, and all texts. Hale's lines and the Rite text ("The stone remembers every bloodline that ever crossed the frontier..."). |

### 6. Owner questions
1. Are 3 free draws at creation, keeping any one of them, the right start? **Recommendation: yes.** The alternative is 1 draw plus 2 rerolls with no going back.
2. Are the 7 origins and their names OK? Rename any you don't like.
3. Should the Rite happen at the obelisk at 2:30, or before the fight? **Recommendation: at the obelisk**, so the fight comes in the first 15 seconds.
4. Should the prologue blade be the Sword for everyone (the only school with animations now)? **Recommendation: yes**, and the player chooses a school freely at 3:00.
5. Is a guaranteed Rare weapon of your school at 9:30 too generous? **Recommendation: yes, give it.** It is Rare, not Epic, and it is outgrown by level 8.

### Update: our own avatar for everyone (owner decision relayed 2026-12-23; replaces §3 and parts of §1, §2 and §5)
**The decision:** Roblox skins, clothes and body sizes are not used. Everyone wears the game's own avatar body at one size, which A is building now.

**§3 Look screen, now:**
- **Hair:** style and colour.
- **Face:** eyes, brows and mouth as one face pick, with the eye colour as its own layer so origin eyes can tint it.
- **Skin colour.**
- **Removed:** height and width sliders, "Use my Roblox avatar" and "Hide my Roblox clothes". Every body is the same size for every origin.
- Skippable on first open; free at the Inn mirror any time.

**§1 trait rule, tightened:** traits never change the size or the silhouette in a way that could matter to hits. Allowed:
- marks, decals and textures (Hearthfolk, Stonekin, Rootborn, Emberblood, Starwoven);
- eye colour (Moonmarked, Rootborn);
- hair tint (Moonmarked, Starwoven);
- small ears (Reedfolk tufts, kept inside the head's bounds);
- one small tail (Reedfolk stage 4, no collision, short enough that it doesn't stick out past the back of the body);
- a glow or particles with no collision (Hearthfolk embers, Emberblood shimmer, Starwoven motes, Moonmarked mist).

Hitboxes stay server-fixed, as before. Hair meshes need room for the Reedfolk ears: either an ear cutout or "ears over hair" placement (G).

**Starter outfits** (each is a full outfit; armour pieces from GDD 5.x layer on top later):
| When | Outfit | Look |
|---|---|---|
| Prologue (0:08) | **Pilgrim's travel clothes**, the same for everyone | undyed linen shirt, brown trousers, a travel cloak, worn boots; the plain "before" look |
| Sword (red) | **Shieldbearer's Tabard** | red tabard over a mail shirt, one steel shoulder plate, leather belt, steel-toed boots |
| Daggers (violet) | **Shadowstep Leathers** | violet hooded leather jerkin, a wrap scarf across the lower face (can be toggled off), wrist wraps, soft boots |
| Bow (green) | **Ranger's Hood** | green hooded half-cloak, leather bracers, a quiver strap across the chest, laced boots |
| Staff (blue) | **Apprentice's Robe** | blue robe with silver rune trim (neutral runes only), a sash, a shoulder satchel, soft boots |

- The outfit is given on the first Equip in that school's hall (A's hook) and is kept forever, so it can be put back on at the Inn mirror.
- Choosing a second school later gives that school's outfit too.

**Launch counts for 3D (G, Blender):**
| Asset | Count | Notes |
|---|---|---|
| Hair styles | **12** | 6 short or medium, 6 long or tied, all fitting the one head. **Rule:** every style must work with Reedfolk ears. |
| Hair colours | **10** base | black, dark brown, brown, auburn, copper, blond, ash, white, plus 2 soft fantasy tints (slate blue, moss). Origin duplicates unlock extra tints as cosmetics. |
| Faces | **8** | 8 eye/brow/mouth sets, about half soft and half sharp, for every body. The eye-colour layer is separate. |
| Eye colours | **8** base | plus the origin eyes (silver, green-fleck), set by the origin, not picked. |
| Skin tones | **12** | an even spread from very light to very dark, plus 0 fantasy skins. Skin is never tied to an origin. |
| Starter outfits | **5** | Pilgrim plus 4 schools. |
| Origin trait sets | **7 × 4 stages** | as in §1: decals, ears, tail, small glow parts and particles. |

**§2 Fate Draw:** unchanged.

**§5 changes:**
- **A:** `Look = { Hair, HairColor, Face, EyeColor, Skin, Outfit }` (no size fields). The outfit grant on the first hall Equip. The Pilgrim outfit on a new profile.
- **C:** the Look screen without the size and avatar controls, plus an outfit picker at the mirror.
- **G:** the counts above.
- **Removed:** Roblox `HumanoidDescription` scales and BodyColors from the player's own avatar. A's avatar body applies our skin colour itself.

### Approved (coordinator, 2026-12-23), plus the changes the owner asked for
The design above is **approved** with the changes below. The owner reviews names and feel at the end.
- **Owner questions:** the answers follow my recommendations:
  - 3 free draws, keep any;
  - the draw happens at the obelisk, after the fight;
  - a loaner Sword for everyone;
  - the guaranteed Rare at 9:30 stays;
  - the 7 origin names stay for now.
- **Words:** "Rite of Origin" becomes **"Awakening"**. "Pilgrim" becomes **"Traveller"**: the **Traveller Road**, the **Traveller's clothes** and the **Traveller Gate** (the side gate).
- **No hoods:**
  - **Bow:** the **Ranger's Cloak**, a green half-cloak with a raised collar and a feathered cap, plus bracers and a quiver strap.
  - **Daggers:** the **Shadowstep Leathers** lose the hood too. They get a high collar and the toggleable wrap scarf.
  - **Staff:** the **Apprentice's Robe** stays open-faced. It is a short belted coat-robe over trousers, with rune trim on the cuffs, so it reads as a scholar, not a priest or a monk.
- **Pity (reachable):**
  - Rare+ within **5**, Epic+ within **12**, Legendary within **25**.
  - New repeatable token: **1 a week** (UTC week) for the first Ancient Ruins clear **or** the first world-boss kill of the week.
- **Eye colour and skin tone** are free choices for everyone. Only the origin glow and marks are special (Moonmarked silver eyes and Rootborn green flecks become trait glows on top of the chosen eye colour).

**Chance of having drawn each origin by level 20.** This is a simulation of 100 000 players with the pity rules above. Draws by level 20:
- 3 at creation;
- 4 from levels;
- 2 from main quests 6 and 12;
- 1 from login day 7;
- about 0–3 weekly tokens, if level 20 takes about 3 weeks;
- 0–2 codes.

That is about **10 draws as the minimum and about 15 as typical.**

| Origin | Base odds | ≥1 by 10 draws | by 12 | by 15 (typical) | by 18 |
|---|---|---|---|---|---|
| Hearthfolk | 28 % | 94.8 % | 96.8 % | 98.7 % | 99.4 % |
| Stonekin | 26 % | 93.4 % | 95.9 % | 98.1 % | 99.2 % |
| Reedfolk | 16 % | 79.1 % | 84.1 % | 90.1 % | 93.6 % |
| Rootborn | 15 % | 76.7 % | 82.0 % | 88.3 % | 92.4 % |
| Moonmarked | 8 % | 83.1 % | 87.6 % | 93.4 % | 96.0 % |
| Emberblood | 5 % | 62.0 % | 81.0 % | 86.0 % | 91.1 % |
| Starwoven | 2 % | 29.4 % | 38.8 % | 45.8 % | 53.1 % |

- **Every player gets a Rare+ by draw 5** and an Epic+ by draw 12, so both are guaranteed by level 20 for everyone.
- **Legendary by level 20 is about 46 % for a typical player.** It is guaranteed by draw 25, which comes around level 20 plus about 10 more weeks of weekly tokens. That is a long-term goal, but a real one.
- **Effective share of all draws with pity:** Hearthfolk 24.5 %, Stonekin 22.6 %, Reedfolk 13.9 %, Rootborn 13.1 %, Moonmarked 13.0 %, Emberblood 9.2 %, Starwoven 3.7 %.
- **The Awakening panel shows the base odds and the pity counters**, for example "Rare+ guaranteed in 2 draws".

### Code status (2026-12-23; selene and stylua clean; not run in Studio)
- **(a) Profile v9 (Look, Outfits, Origin):** the field shapes went to A (`local_fae03577`) on 2026-12-23 so A can fold them into A's own v9 migration (armour). Waiting for A's answer.
- **(b) `Data/Origins`:**
  - a patch proposal for the coordinator: `E-Data-Origins.luau` in the shared notes folder, to become `src/shared/Data/Origins.luau`;
  - the parity check went to B (`local_93fcd361`), with 5 new mechanics marked `New = true`.
- **(c) Quest changes behind one switch, `Quests.Switches.NewOpening = false` (the default):**
  - **While it is off, nothing changes for players.** Every quest stays as it is.
  - **New quests and NPCs:** `Quests.NewOpening` adds `main_on_the_road` and replaces, by id, `main_elders_welcome`, `main_first_steps`, `main_quenching_gel`, `main_wolves_at_the_edge` and `side_a_keener_edge`. It also has its own MainOrder.
    - `Npcs.npc_caravan_hale` and `Quests.Areas.area_obelisk` are added. They are unused while the switch is off.
  - **QuestService additions:**
    - `AutoAccept` (Main quests only; on load, after each turn-in, and every tick). The opening chain starts each next step by itself.
    - the objective `Origin` (state: profile `Origin.Id ~= ""`; event: GameEvents "Origin");
    - `Equip` with `School = "Any"`;
    - TurnIn `"school_trainer"` (any NPC with a School);
    - `Rewards.SchoolWeapon` (the equipped school, Sword if none, first existing id).
  - **Keeping saved progress:**
    - quest ids are unchanged, so Completed flags survive;
    - Active entries now carry `Sig`, and on load the progress is remapped by matching objectives. Saves from before the switch are read against `Quests.Legacy`, the replaced objective lists;
    - players already past the old opening count `main_on_the_road` as done (grandfathered).
  - **`main_wolves_at_the_edge` is level 2 in the new opening** (it was 4), so the +1 enhancement beat at 9:30 is reachable at about level 3.
  - **Switch-off behaviour checked by reading:** Legacy is empty, no quest has AutoAccept, and `reconcile` only stamps `Sig`.
  - **Turn the switch on only when these exist:**
    - A's OriginService;
    - B's `road_wolf`, `road_wolf_alpha` and the loaner blade;
    - H's Traveller Road, `area_obelisk`, hall racks and dummies;
    - C's text for Equip "Any" and Origin, and the dialog support for the "school_trainer" turn-in;
    - 4 new Rare weapons. Until they exist, the Tier 1 weapon is given instead.
- **Proposed Rare (blue) weapons**, Tier 1, Rarity "Rare", for whoever owns Data/Weapons:
  - `wpn_sword_oathblade` "Greenhaven Oathblade & Buckler";
  - `wpn_daggers_twinfang` "Twinfang Daggers";
  - `wpn_bow_skyreach` "Skyreach Bow";
  - `wpn_staff_lanternwood` "Lantern Staff". This name carries no tree motif, even though "wood" is in the id; it can be renamed `wpn_staff_lantern`.
  - BaseDamage about 20, between Tier 1's 18 and Tier 2's 30, so it is outgrown by about level 8.

### (d) 3D list for launch (G, Blender; no Higgsfield credits)
Sizes are for **our one avatar body**: about 5.2 studs tall, the head about 1.2 studs. Targets are phone-safe triangle counts and textures.
| Asset | Count | Size and budget | Notes |
|---|---|---|---|
| Hair styles | 12 (6 short or medium, 6 long or tied) | inside head bounds + 0.35 studs; ≤ 3k tris each; one 512² texture, greyscale so the colour is tinted in code | every style leaves room for the Reedfolk ears (an ear cutout or an "ears over hair" socket) |
| Hair colours | 10 | colour values, no mesh | tints on the greyscale hair |
| Faces | 8 | 512² decals: eyes, brows, mouth | the eye colour is a separate tint layer; no expressions needed at launch |
| Eye colours | 8 | colour values | the origin eye glows sit on top |
| Skin tones | 12 | colour values on the body | from very light to very dark, never tied to an origin |
| Traveller's clothes | 1 | full outfit ≤ 8k tris; 1024² atlas | linen shirt, brown trousers, a travel cloak (no hood), worn boots |
| School outfits | 4 | each ≤ 8k tris; 1024² atlas | Shieldbearer's Tabard (red), Shadowstep Leathers (violet, high collar and scarf, no hood), Ranger's Cloak (green, raised collar and feathered cap), Apprentice's Robe (blue, open-faced belted coat-robe). Armour layers on top later. |
| Origin traits | 7 sets × 4 stages = 28 | marks and veins: 512² decals; Reedfolk ears ≤ 600 tris, inside head bounds; Reedfolk tail (stage 18) ≤ 1k tris, ≤ 0.8 studs, no collision; glow and particles: 256² textures | no crescents, halos, horns or star polygons; light motes are dots and swirls |
| Hale, the caravan master | 1 NPC | our avatar body plus a caravan coat, hat and belt pouches; ≤ 8k tris | stands on the Traveller Road |
| Caravan wagon | 1, plus 1 broken cart | wagon about 10 × 5 × 6 studs, ≤ 6k tris; cart ≤ 3k | with crates and sacks as props, 1–2k tris each |
| School weapon racks | 4 | about 4 × 6 × 1 studs, ≤ 2k tris | one per hall, in the school colour |
| Road wolves | 0 new | reuse `wild_wolf`; the alpha is scaled and gets rune markings (the monster-level-scaling rule) | no credits needed |

### Rare weapons, opening texts (2026-12-23)
- **Data/Origins** has landed. The profile step is **v10** (A writes OriginService); v9 was armour.
- **Rare weapons patch:** `E-Weapons-Rare.luau` in the shared notes.
  - Four Tier 1 Rare weapons at 20 damage, value 500: `wpn_sword_oathblade`, `wpn_daggers_twinfang`, `wpn_bow_skyreach` and `wpn_staff_lantern` (renamed from `lanternwood`; Quests.NewOpening follows).
  - B is checking names and stats.
  - Each `Asset` falls back to the Tier 1 model until its model exists.
- **Opening texts for C:** `E-Opening-Texts.md` in the shared notes covers Hale's barks, the Awakening cards, the odds panel, the school halls and racks, and the reveal of the first Rare weapon.
  - The odds panel shows the plain base odds (Starwoven 2 %) and the guarantee line, both true.

### Quests against the v4 zone plans (2026-12-23)
These are checks only. **No quest data changes until each chunk is built.**

Sources: H's Meadow plan and K's Forest and Iron Hills plans (`concepts/27-world/v4-zones/*_layout.json`). Each live objective was checked against the spawns, quest areas, NPCs and resource spots in those files.

**Fine as they are** (target present, in the right zone and level band):
- slimes, rabbits, wolves (Meadow and Forest);
- boars (Forest and Iron Hills);
- spiders and the Ancient Spider, with the nest inside `area_spider_nest`;
- the Moss Golem, the thornlings (21, levels 16–18) and the Heartbound Golem;
- `area_meadow`, `area_farm_fields`, `area_forest_edge` (6 wolves inside), the 3 wards, `area_cave_entrance`, `area_cave_depths` and `area_spider_nest`;
- Wil, Kael, Greta and the Heartwood;
- herbs (Meadow and Forest), oak (Forest kilns and woodcutters), and gel and pelts from drops.

**Must move, be added or be reworded, by chunk:**

| # | Chunk | What | Change | Who |
|---|---|---|---|---|
| 1 | Forest, the chunk that removes the old deep wood | `main_thornback_hunt` still Reaches `area_forest_deep`, which is not in v4 | **Land the held F1 rewrite first** (Iron Hills, `area_mine_rails` at (262, 372) r40, which K's plan already has), or keep the old `area_forest_deep` part until then. Drop `area_forest_deep` from Quests.Areas afterwards | E (text and data), coordinator (order) |
| 2 | Iron Hills A + E | `main_deep_veins` Progress says Greta's camp is "at the cave mouth"; in v4 the door is about 270 studs away | New text: "Greta's camp is by the river past the West gate; the cave door is up the old rails from her camp." K's plan asks for the same change | E |
| 3 | Iron Hills E (caves) | `main_deep_veins` Gather ore_iron x6 sits between the cave door and the Crystal Hall, but v4's only iron spot is the Ore Ledges, up the lift (520, 62, 60) | **K/H: put 6 or more `ore_iron` nodes in the Crystal Tunnels and Hall** ("mine, fight, look up"), or I add "Ride the lift to the Ore Ledges" to the text | K/H or E |
| 4 | Iron Hills C | `area_lift_top` is now at (392, 62, 198) r25, not about (230, 160) (my F5 draft) | Use K's position | H (part), E (held Brann text) |
| 5 | Iron Hills, whole zone | K says the whole zone ships, so the F5 fallback is no longer needed | Brann quest b goes back to `area_pass_lookout` (346, 134, -208) + `area_cave_mid` (-338, 62, -52); quest c can use `frost_wolf`. Add `npc_scout_brann` (538, -72) to Npcs when the Brann chain is approved | coordinator decides, then E |
| 6 | Forest D | `main_stones_that_walk` (F2, ravine_stalker x6): K offers `area_moss_dell` (-478, -34, -8) r40 | Add Reach `area_moss_dell` before the golem, and add the area to Quests.Areas (WhisperingForest). The part must be about 24 high, since the dell is sunk | E, H/K (part) |
| 7 | Forest B, C, F | `heart_old_wards` Progress ("north near the forest edge, east among the old trees, south in the deep woods") no longer matches the map | New text: "North under the Elder cliff, east on the green side of the grey border, south in the birches near the Hollow Log." | E |
| 8 | Forest F | `heart_keeper` Progress ("mossy hollow under the south ridge, west of the glade"); the golem is now in Golem Hollow (-292, -668), behind the Fir Gate | New text: "The golem waits at the end of the path behind the Fir Gate." K asks for the same change | E |
| 9 | Meadow C | `side_wheat_thieves` Progress says "east of the barn"; the Wheat Sea (268, 236) is south of Brookfarm (248, 150) | New text: "The wheat south of the barn, and over by the orchard." Also ask H for one rabbit pack inside the Wheat Sea; only the Orchard pack is in `area_farm_fields` today | E, H |
| 10 | Meadow B/C | `side_slimes_in_the_ditch`: the Ditch Sluice (186, 78) fits the story | Ask H for 2–3 `herb_healing` nodes along the ditch banks (the quest Gathers 4 there) | H |

**Owned by others (my list only):**
- Greenhaven, for the new opening: the Traveller Road, `area_obelisk`, Hale's spot and the 4 hall racks.
- The `ws_cave` shown name becomes "Greta's Camp" (K, data owner).

**Hooks for later quests (not needed now):**
- new monsters: glowcap, blight_stag, slagling, forgekeeper;
- places: the Ribbon Tree, the Trophy Post (stalker pelts), the Snowed-in Tent (a letter to Greta), the Signal Fire and `area_forge_gate`;
- the later Meadow NPCs: miller, fisher, woodcutter and shepherd.

### Zone decisions and world lines (coordinator, 2026-12-23)
- **Decisions:**
  1. The Thornback rewrite lands with the first Iron Hills chunk. If the Forest is built first, H keeps a small `area_forest_deep` marker until then.
  2. At least 6 iron ore nodes go in the Crystal Tunnels and Hall, before the lift. K was asked.
  3. Brann gets the full version: quest b uses `area_pass_lookout` + `area_cave_mid`, quest c uses frost wolves. Iron Hills ships complete.
  - Points 4–6 are accepted; the Meadow items went to H.
- **Accepted:** the opening texts and the Rare weapons. The Weapons patch goes to the coordinator once B agrees.
- **World lines:** `E-World-Lines.md` in the shared notes.
  - tavern rumours in 5 stages, keyed to main-chain quest state, plus town barks;
  - the Ruins first-sight scene;
  - the Guardian waking: shorter TEXT strings for B, the first-wake scene, the first kill;
  - HintText and Done lines for I's 8 Meadow games, plus one NPC pointer line each.
- **Proposed new shared file:** `Data/Lines` (Rumors and Scenes, with After/Before quest gating). This needs the coordinator's yes. C would show the lines.
- **A, 2026-12-23: profile v10 and OriginService** (`MIGRATIONS[9]`; the fields are exactly as I sent them; lint only, untested).
  - **Remotes:** `OriginDraw` and `OriginChoose(index)`.
  - **Draws:** only within 12 studs of the `area_obelisk` QuestArea part, so H's part is required.
  - **Quest event:** `GameEvents "Origin"` fires on every confirm.
  - **Tokens:** granted by A from load, QuestComplete and a 15 s tick. QuestService calls nothing.
  - **Quest side, nothing to change:** the Origin objective is a state check (`Origin.Id ~= ""`), with the event only making it tick at once. `Quests.Areas.area_obelisk` already exists.
- **`src/shared/Data/Lines.luau` added** (coordinator's yes, 2026-12-23). It is pure data:
  - Stages;
  - 39 Rumors (tavern stages and small-game pointers);
  - 4 Scenes (Ruins first run, Warden first kill, Guardian first wake and first kill);
  - 3 Moments;
  - proposed WorldBoss texts for B.
  - Patrons are a new speaker, `tavern_patron`, on models tagged `TavernPatron`; every other speaker exists in Data/Npcs.
  - The small-game hints and done lines went into I's `ZoneEvents.Activities` (HintText/DoneText), not into Lines.
- **QuestService `checkLines()`:** warns at start on an unknown Who, quest id, Stage or Dungeon in Lines.
- **The display rules for C** are in `E-Lines-Display.md` in the shared notes: one bubble near the player at a time, no captions in a fight, always skippable.
- selene and stylua are clean and the file is ASCII only. No statement starts with "(".
- **H, 2026-12-23 (Meadow chunk 3):** both of Wil's needs are in the plan.
  - New rabbit pack `Spawn_Rabbit_Wheat` (3 rabbits) at (278, 212), inside `area_farm_fields`. `Spawn_Rabbit_Orchard` moves just outside the area, to (334, 222).
  - 3 new `herb_healing` nodes on the ditch banks, at (206, 101), (230, 104) and (250, 86).
  - The live map stays as it is until chunk 3 is built.
  - With chunk 3, `side_wheat_thieves` Progress becomes "The wheat south of the barn, and over by the orchard." The quest needs no data change: kills count anywhere.
- **K, 2026-12-23 (Iron Hills plan, paper only):** 9 `ore_iron` ResourceNodes before the lift, listed in `resource_nodes` in `ironhills_v4_layout.json`.
  - 6 are along the Crystal Tunnels, all before the edge of `area_cave_depths`, so main_deep_veins still works in order.
  - 3 are in the Crystal Hall.
  - At about 24 ore in total, they also cover the 12-ore and 10-ore quests.
  - `area_moss_dell`, `area_cave_depths` and `area_spider_nest` now have height 24. The cave mouth and `area_cave_entrance` sit at (236, 248).
  - The quests need no change; the main_deep_veins text fix (camp versus cave door) still applies.
- **B, 2026-12-23: parity** (`B-to-E-origins-parity.md`; an analytic model of DPS x effective HP, level 10, 3-minute pack and boss fights).
  - **The draft was out of budget,** at 0.5–14 %:
    - Emberblood was the weakest, at about 0.8 %;
    - Hearthfolk was the strongest, at 8–14 %, with Moonveil at 8 %.
  - **B's values put all seven at 2.1–3.8 %,** with a spread under 2 points:
    - Hearthfolk: potions +0.02; Second Wind 4 % over 3 s, cooldown 90.
    - Reedfolk: Gust Step cooldown 60.
    - Rootborn: Snare Multiplier 0.5.
    - Moonveil: 2 s, cooldown 90.
    - Emberblood: burn 10 % chance, 4 %/s for 3 s; Kindle +25 %, cooldown 40.
    - Blink: cooldown 60.
    - Stonekin: unchanged.
  - **Patch for the coordinator:** `E-Origins-parity.patch` against the landed `src/shared/Data/Origins.luau` (26 changed lines), plus the full file as `E-Data-Origins.luau`. "Fate Token" is renamed to "Awakening token" in the comments. The opening texts are updated: potions 2 %, heal 4 %, Snare "hit and root".
  - **The fifth button** is its own Net action, "Origin", not Skill5. Its cooldown is kept across weapon swaps. B builds the 5 New mechanics; C builds the button; the Definitions change is the coordinator's.
  - **Rare weapons:** B agrees 20 damage, damage only, and the names. They are Bound: Bound is per item, so QuestService now creates the SchoolWeapon reward with `{ Bound = true }`, as with the starters. The Weapons patch is final.
  - **B's note for the owner:** honest 2–4 % actives feel small (Second Wind heals about 9 HP at level 10). To make them feel bigger, raise the budget for all seven together.
- **Coordinator, 2026-12-23:**
  - The 4 Rare weapons are in Weapons.luau (ids match Quests.NewOpening), and the QuestService reward already creates them with `{ Bound = true }`.
  - B now rebalances all seven origins to about 5–7 % and edits Data/Origins directly. My parity patch is superseded: the shared-notes copies are marked SUPERSEDED.
  - The ability lines in `E-Opening-Texts.md` are now templates that read every number from Data/Origins.
  - Lines.luau is in and compiles in Studio.
  - E is idle until the zones or the opening need it.

### The free first mount (I's request, 2026-12-23)
- **`q_first_mount` "A Ride of Your Own":** a Side quest, level 5, requires `main_quenching_gel` (present in both openings).
  - **Giver and turn-in:** the new NPC `npc_stablekeeper_nell` ("Nell", Stable Keeper, Greenhaven, at H's PetStable building).
  - **Objectives:** Reach `area_farm_fields`, Kill `wild_wolf` x5 (the Meadow has wolves at levels 3–5), Gather `herb_healing` x4.
  - **Rewards:** 350 XP and 20 gold. The mount itself comes from I's MountService on `QuestComplete` (`Data/Mounts.UnlockQuest`).
  - **Story:** the stable's youngest mount bolted into the Meadow; chase off the wolves and coax it home with herbs. It "chooses you".
- **The animal's name** is one local, `MOUNT = "Woolhorn"`, at the top of Quests.luau, and the texts concatenate it. Change it there if the coordinator picks another animal.
- **Pointer:** Tom has a rumour line in Lines ("Nell at the stable lost an animal. Ask her."), shown after `main_quenching_gel` and before `q_first_mount`.
- **Needs H:** an NPC part tagged `NPC` with `NpcId = npc_stablekeeper_nell` at the PetStable. Until it exists, Studio's isNear leniency lets testers accept it; live players need the part.
- **I, 2026-12-23:** the quest fits as written. On QuestComplete, MountService grants the mount and sets `MountReady`, so the button appears at once, with the line "Your Woolhorn is ready! Press V to ride." The coordinator picked the Woolhorn, so `MOUNT` stays.
