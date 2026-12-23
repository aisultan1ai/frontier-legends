# Session K: full-size plans for Whispering Forest and Iron Hills

2026-12-23. Paper only: no Roblox Place, shared data or other session's file was changed. Nothing is built or measured in Studio.

## Files (`concepts/27-world/v4-zones/`)

| File | What it is |
|---|---|
| `WHISPERING-FOREST-PLAN.md`, `IRON-HILLS-PLAN.md` | the plans: places, monsters, models, light, budget, build order, checks |
| `forest_v4_top.png`, `ironhills_v4_top.png`, `ironhills_v4_caves.png` | top views, each with `.svg` and `-phone.jpg` |
| `forest_v4_layout.json`, `ironhills_v4_layout.json` | all positions, paths, spawns, areas, pieces, checks |
| `forest_v4_height.npy`, `ironhills_v4_height.npy` | ground heights, 5-stud grid, `[z][x]` |
| `forest_v4.py`, `ironhills_v4.py` | generators; edit these, not the JSON |
| `FORGEKEEPER-BRIEF.md` | the boss for session B: arena, attacks, tells, openings, phases, rewards |
| `SMALL-GAMES-FOREST-IRON.md` | 16 small games for session I: points, `ZoneEvents` data, loot; made by `games_doc.py` |
| `places_v1.py` | what each place offers in 1.0, and the small games |
| `cross_audit.py` | finds plus shapes seen from above; part of the checks |
| `chest_numbers.json` | fixed chest numbers. Never change or reuse one |
| `zone-chunks/` | build scripts, data and previews for Studio |
| `zonelib.py`, `finish.py`, `zone_data.py` | shared code; models, moods, new monsters, build order |
| `*-PLAN.template.md` | the plan text; tables are filled in on each run |

`python3 forest_v4.py` runs the checks, pictures, JSON and plan. `K_NORENDER=1` skips the pictures; `K_DIAG=1` lists gaps and empty spots. H's `meadow_v4.py` in the same folder also imports `zonelib.py`, so keep its function signatures.

## Decisions I made

- **Forest wonder:** six living Elders and one fallen, round the Guardian's glade on a 40-stud shelf. The Long Root lets level 8-10 players walk up and look down on the boss safely.
- **Iron Hills wonder:** a gate in a flat, broad mountain and a river of metal that drops 110 studs into the gorge. H's "Iron Spire" is gone, because spires are not allowed.
- **No phases:** both zones are whole, as in PLAN-1.0. The build tables say what closes the rest while a zone is half built.
- **Waystones:** 7 in the Forest, 8 in Iron Hills. The deep Forest stone is 213 studs from the glade centre (owner's rule: none at the glade).
- **Four new monsters:** Glowcap, Blight Stag, Slagling, Forgekeeper (boss). The two small ones fit existing attack kinds. The stag and the boss need Brains.

## Check results

H's v3 checker runs unchanged on the new height grid and tree crowns. I added stricter checks: slopes, bends, gaps, emptiest spot, drops, level mixing, X shapes, views, cave roofs.

- **Forest:** everything passes. v3's beacon rule passes with no margin: exactly 80 %, and 80-90 % over eight random tree layouts.
- **Iron Hills:** everything passes. The forge smoke is now 172 studs tall (it was 84), so the beacon rule went from 70 % to 85 %, the same in eight random tree layouts, and 92 % over 326 points of open ground.
- **The wonder itself:** seen from 95 % (Forest) and about 75 % (Iron Hills) of all walkable ground.
- **Limits I set or changed:** v3's "15-20 places" rule doesn't fit this size, so I replaced it with distance to the nearest place (at most 120 studs). The Waystone limit is 45 s on foot; I first tried 30 s and it failed.
- **Cave packs** are left out of v3's road rule, because they are under the roads.

## Proposals for other sessions (nothing changed yet)

- **Coordinator:** new `Waystones` entries, `Quests.Areas`, loot and `ZoneEvents` sites; lists are in section 14 of each plan.
- **B:** four new monsters. Who runs the Forgekeeper?
- **C:** lighting that shifts by sub-region; new `Ambient` effects; four simple place types (press in order, timed hold, carry an object, open once).
- **E:** accepted my quest list: text changes, Brann's full quests b and c, thornback F1 with the first Iron Hills chunk, and a Reach for `area_moss_dell`. On E's request (coordinator approved) Iron Hills now has 9 iron nodes in the Crystal Tunnels and Hall, before the lift.
- **E and H, temporary:** `area_forest_deep` (60, 445) at the Boar Lowland for the live `main_thornback_hunt`. Remove it when the Iron Hills version lands. If the Forest goes live in parts, build step 3 (Boar Hollows) must be in it until then.
- **G:** model lists in section 6 of each plan, all Blender. Start with GiantElder, OldOak, CliffMass, ForgeGate, Metalfall.
- **H:** Root Gates need `GuardianGate`, and `GladeBounds` moves with the glade.

## From H after the Meadow plan (2026-12-23)

- Build facts (terrain height minus 2, water 4+ deep, Roblox grass on painted ground) are in section 12 of both plans. Streams are now cut 5 deep; ponds still have to be dug.
- **G can share models** between the Meadow and Iron Hills: the 44-tall watchtower, a tall cliff piece and small camp props, each made once with two colour sets.

## Decisions by the coordinator (2026-12-23)

1. **Models:** Blender, no credits, for the Blight Stag and the Forgekeeper.
2. **Forgekeeper rewards:** Gold and XP like the Warden, his own forge material, an Elemental blueprint with a guarantee; full once a day. Brief sent to B.
3. **Small places:** 8 small games per zone on session I's kinds. The rest is scenery, a chest, a resource or a view. No dead prompts. First ideas stay in the JSON as `later`.
4. **Landmark:** fixed with taller smoke.
5. **Monster count:** the 60 cap counts awake monsters only; about 15 awake at one spot. Highest here: 6 in the Forest, 9 in Iron Hills, 10 during a small game.

6. **Shapes from the air:** no plus shapes. Rivers bend, bridges run diagonally, four-way junctions are offset. Steepest crossing: 58 degrees in the Forest, 60 in Iron Hills (`cross_audit.py`, also part of the checks).

## Chunk 1 of both zones, prepared offline (2026-12-23)

Plans approved; K builds both zones. Order: Forest chunk 1, then Iron Hills chunk 1. **Nothing has run in Studio.** The windows for these zones are closed; the coordinator asks the owner when it is time.

- **Where:** `concepts/27-world/v4-zones/zone-chunks/`. Each of `forest1/` and `iron1/` has `STEPS.md`, `preview.png` and its data files. The scripts are shared: `00-check`, `far`, `terrain`, `light-*`, `map`, `pieces`, `verify`.
- **Method:** H's. Python computes the ground, the Studio script computes it again, compares 66 points and writes nothing if one differs. I added a rough far ground for the whole zone, because the first view needs something under the wonder.
- **Offline test bench:** `node bench/run.js forest1` (or `iron1`) translates the real Luau scripts to JavaScript and runs them in a small fake Studio with voxel terrain. It runs every step dry and for real, once without models and once with stand-ins, and checks that scripts refuse a wrong order or the wrong zone. Both chunks pass. It proves the logic, not Roblox itself: looks, speed and real API behaviour are untested.
- **Regenerate:** `python3 forest_v4.py`, then `python3 zone-chunks/chunk_k.py forest1`, then `python3 zone-chunks/models_doc.py`. Same for `ironhills_v4.py` and `iron1`.
- **Models:** `zone-chunks/CHUNK1-MODELS.md`, one list for both chunks in the order the player sees them. 52 new models.
- **Don't open either zone to players with chunk 1 alone.** Live quests still need later chunks: Boar Hollows in the Forest, the caves in Iron Hills.

## Still needed from others

- **World chests:** done by session I (`Chest` kind): once a day per player, full loot for the first 12 a day. 50 places use it (32 Forest, 18 Iron Hills).
- **Blessings:** one a day in total, shared by the Meadow well and the Hot Spring.
- **Lost Piglet and Hot Spring** stay off until their parts exist.
- **Smoke:** measure its see-through layers on a phone.
- **Zone events** (Bloom, Surge, Ore Rush, Avalanche) wait for B's event service.

## Where it stands, end of 2026-12-23

**Done:** both zone plans approved and passing all paper checks; chunk 1 of the Forest and of Iron Hills written, previewed and run in the offline test bench; model list for G; Forgekeeper brief sent to B; game and chest data checked by session I.

**Not done:** nothing has run in Studio, nothing is measured on a phone, no new model exists yet.

**Next, in this order:**
1. G builds group 1 of `zone-chunks/CHUNK1-MODELS.md` (far Elders, mountain, forge gate, smoke, Metalfall, river of metal, culvert) and the two camps.
2. In a Greenhaven window: copy the dressed Kael and Greta from `Archive_OldHubZones` for the two Places.
3. When the owner agrees to a Whispering Forest window: follow `zone-chunks/forest1/STEPS.md` from step 1. Start with `00-check.lua`; it only reads.
4. Iron Hills chunk 1 the same way, once G's group 1 for it is in.
5. Then prepare chunk 2 of each zone: a new entry in `CFG` in `chunk_k.py`, props in `props.py`, and a run of the test bench.
