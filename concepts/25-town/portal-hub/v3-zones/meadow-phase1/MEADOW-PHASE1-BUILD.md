# Meadow Fields, phase 1: build list (H, 2026-12-16, paper only)

- **Place:** MeadowFields, PlaceId 139481899045341.
- **Source:** the v3 plan in `../zones_v3.py`, the reviewer's fixes (hub-zones consult §8), E's quest-to-Place table, B's zone monsters and events, and the coordinator's notes.
- **Coordinates:** Place-local, studs; −Z is north.
- **Height datum:** the same as the hub. Base ground top is y 2, with solid voxels below y 0.
- **Marker data:** every marker with exact numbers is in `meadow_phase1.json`, next to this file. Studio slots read it from there.

## 1. What ships in phase 1
- **Phase 1 = A + B + C, levels 1–3, with one level-5 elite.** D (Mill Ridge) and E (West Hills) are phase 2. They stay visible behind in-world closures.

| Region | Centre | Lv | Waystone | Magnet | Feel |
|---|---|---|---|---|---|
| A Portal Green | (0, 290) | 1–2 | `ws_meadow` (45, 330) | camp: fire, peddler cart (Shop `general`), crossroads signpost | sunny lawn, flowers |
| B Slime Bowl | (−40, 60) | 2–3 | `ws_bowl` (40, 110) | Slime Swarm event, Slime King hollow on the NW rim | green lowland, stream, reeds |
| C Brookfarm | (240, 140) | 1–3 | `ws_farm` (190, 210) | Farmer Wil at the barn (250, 150) | golden fields, orchard |

- **Phase-1 check** (re-run on the v3 graph, phase-1 nodes only, secrets excluded): 17 places and nodes are reachable from the portal.
  - The trails form **3 independent loops**:
    - cross → stones → farm → wheat → ruin → bowl → cross;
    - cross → peddler → bridge → bowl;
    - bridge → pond → bowl.
  - Dead ends are only short spurs: the portal, the Waystones, the orchard, the Slime King hollow, and the mill road ending at the washed-out bridge.
  - The reviewer's worry was that the 3 routes only meet at the phase-2 mill. That no longer applies: in phase 1 they meet in the bowl.
- **Bug found in v3:** `ground_y` never actually sank the bowl, because the west-hills tier overwrote the negative value. Heights below and in the JSON are corrected: the bowl floor is −6.

## 2. Travel, camp and safety
- **`Portal_Greenhaven`** at (0, 2, 365): tag `ZonePortal`, `Place = "Greenhaven"`.
  - Same gate model as the hub's Meadow gate (Portal_Meadow). Persistent, PrimaryPart = PortalSurface, LookVector north.
  - It stands in front of the south hedgerow and wall.
- **Arrivals:** `ZoneArrival` pads with `From = "Greenhaven"` at (18, 340) and `From = "*"` at (−18, 340).
  - Each is invisible, non-colliding, 6×1×6, facing north.
  - The first view should be the crossroads with the windmill on the ridge behind it.
- **Camp:**
  - `ws_meadow` (45, 330).
  - Peddler cart (−70, 300): tag `Shop`, `ShopId = "general"`. This is the only shop id in Data.
  - Campfire (−30, 320), with a PointLight that casts no shadows.
  - `SafeZone_Camp`: centre (−10, 20, 320), size 150×40×110. No spawn is inside it; the nearest, Slime_Green, is about 100 away.

## 3. Monsters: 11 markers, 41 monsters
All markers are tag `MonsterSpawn`.

| Marker | MonsterId | Pos (x, z) | Count | Radius | Respawn | Level override |
|---|---|---|---|---|---|---|
| Spawn_Slime_Green | forest_slime | (80, 250) | 5 | 16 | 20 | 1–2 |
| Spawn_Slime_West | forest_slime | (−100, 90) | 5 | 16 | 20 | 2–3 |
| Spawn_Slime_East | forest_slime | (40, 50) | 5 | 16 | 20 | 2–3 |
| Spawn_Slime_North | forest_slime | (−60, −10) | 5 | 16 | 20 | 2–3 |
| Spawn_Slime_Field | forest_slime | (170, 90) | 5 | 16 | 20 | 1–3 |
| Spawn_Rabbit_Green | meadow_rabbit | (−80, 220) | 3 | 14 | 15 | — |
| Spawn_Rabbit_South | meadow_rabbit | (300, 190) | 3 | 14 | 15 | — |
| Spawn_Rabbit_North | meadow_rabbit | (300, 60) | 3 | 14 | 15 | — |
| Spawn_Rabbit_Orchard | meadow_rabbit | (260, 300) | 3 | 14 | 15 | — |
| Spawn_Wolf_Fence | wild_wolf | **(370, −60)** | 3 | 12 | 20 | **3–4** |
| Spawn_SlimeKing | slime_king | (−115, −70) | 1 | 4 | 300 | (lv 5 from data) |

- **Change from v3: Spawn_Wolf_Fence.** v3 had it at (320, 20), only about 45 studs from Rabbit_North, where Wil's level-2 rabbit quest sends players. A level-3–6 wolf pack there would catch new players.
  - It moves into the east forest line at (370, −60), about 140 from the rabbits and the wheat.
  - It gets `LevelMin 3, LevelMax 4`, so it reads as "the edge is dangerous", not "the farm is dangerous".
- **Slime King on the bowl rim:** the hollow at (−115, −70), y ≈ 1, is a dip on the NW rim with a flat ring of radius 30 and a few rocks.
  - It is about 80 from Slime_North, with no other pack inside 70.
  - In phase 1 it's a spur off the bowl, because the trail on to the oak lookout is closed.
- **Short grass where packs roam:**
  - Every spawn ring out to Radius + 15 is LeafyGrass (no tall blades), and so is every event site.
  - Tall `Grass` only at the edges and on hedgerows, the West Hills and the ridge back-slope, kept 25+ studs from any ring.
  - `Terrain.GrassLength = 0.5` for this Place (the hub keeps its own value).

## 4. Quests, NPC, gathering, events
- **`area_meadow`** (−40, 60), radius 120. Used by main_quenching_gel and side_eyes_on_the_frontier. This is the same AreaId as the archived hub area.
- **`area_farm_fields`** (260, 230), radius 55. Used by Wil's quests. ⚠ Its `Quests.Areas` entry hasn't landed yet.
- **Farmer Wil:** tag `NPC`, `NpcId = "npc_farmer_wil"`, at the barn door (232, 128).
  - ⚠ The Data/Npcs entry is still E's draft. I build the stand and leave it untagged until the entry lands.
- **`herb_healing` × 10:** tag `ResourceNode`, the same as the 10 archived hub herbs.
  - They stand along the stream banks (bridge to pond), along the farm's irrigation ditch (barn to bowl) and by the bridge meadow.
  - This matches Wil's quest b: "the ditch runs from the barn down to the stream".
- **Slime Swarm (B):** 3 `ZoneEventSite` parts, `EventId = "meadow_slime_swarm"`. **Placed in M1.**
  - Sites: (−25, 40), (130, 20) and (−110, 170), radius 35 each, moved so the nearest pack is 58+ away.
  - All are 250+ from the camp. They are flat, dry and short-grass.


## 5. Phase walls and closures (in-world, removable)
- **Phase walls:**
  - The default Humanoid MaxSlopeAngle (89°) lets players walk up almost any terrain slope. A visible reason alone won't hold them, so each closure also gets an invisible collider.
  - The colliders are 60-tall parts along the polyline (−205, 400) → (−205, −150) → (400, −150), in the folder `PhaseWalls`.
  - Phase 2 deletes that one folder.

| Closure | Where | Cuts | Dressing |
|---|---|---|---|
| Washed-out mill bridge | (20, −150) | road b2 → mill | a gully, a broken bridge, and the Miller waving from the far side (decor, untagged; the hook for the phase-2 quest) |
| Flooded ford | (−230, 120) | bridge → falls | fast water and a log jam |
| Rockslide | (−205, −30) | pond → woodcutter | boulders across the trail |
| Thorn hedge | (−140, −145) | Slime King hollow → oak lookout | bramble and a broken fence |
| Landslide on the cart track | (160, −150) | wheat → miller | slumped earth, a cart on its side |

- The mill, the falls and the hero oak all stay visible over the walls, as pulls for phase 2.

## 6. Landmarks and dressing (models: see the heightmap spec §4)
- **Windmill beacon:** Landscape.Windmill ×1.5 on the ridge knoll (60, −250), top at about y 120, sails facing the portal.
- **Stone bridge:** Landscape.Bridge at (−170, 170).
- **Washed-out bridge:** new, at (20, −150).
- **Brookfarm:** barn (new, or a kit-house stand-in) at (250, 150), plus orchard, haystacks, beehives, well, fences and the ditch.
- **Old stone circle:** at (110, 300), 7 small rune stones (neutral runes).
- **Sunken ruinlet:** at (70, 20).
- **Crossroads signpost:** at (0, 260). One post, with boards at different heights and angles.
- **Rule check:** no cross or X shapes. The signpost boards are never at 90° to the post, and there is **no classic scarecrow** with straight arms. Wil's field marker is a sack-head on a post with drooping arms, or a ribbon pole.
- **Trees:** about 350, using G's ForestFir and ForestOak (1 part each, no collision). They fill the four v3 woods and a dense fir line along the E edge. TreeTown clumps go at the farm and the camp.
- **Phone budget:** about 1,500 parts in total (terrain is free). No shadow-casting lights; CastShadow off on far trees. Landmarks are Persistent; the rest streams.

## 7. What must land before or with the Studio slots
| Who | What | Blocks |
|---|---|---|
| Owner | Open Place 139481899045341 in Studio and click Rojo Connect. Also put `ServerStorage.Assets` into this Place as the **Package** (spec §10). Without it I have no portal, kit, trees or landscape models there. | everything |
| Coordinator / A | `Data/Waystones`: `ws_bowl` and `ws_farm` with `Place = "MeadowFields"`, or a decision to ship phase 1 with `ws_meadow` only. The stones would then be built, but left untagged. | Waystone tags |
| Coordinator / E | `Data/Npcs` `npc_farmer_wil`, `Quests.Areas` `area_farm_fields`, and Wil's 2 quests | Wil tag, area |
| B | the `Data/ZoneEvents` Meadow EventId | event sites |
| G | the heightmap bands plus features (heightmap spec), and the washed-out bridge and barn models | terrain, slot M1 |

## 8. Slot plan (Studio, Meadow Place; I save each slot, never publish, never commit)
1. **M1: ground, about 2 h.**
   - Copy the hub's Lighting, Atmosphere and Sky values (properties only), so the zone looks like the same world.
   - Write G's bands through the packed-PNG loader. It's the same format as the hub, with an extra water-depth field.
   - Set Salt MaterialColors (gold wheat) and `GrassLength 0.5`.
   - Build `PhaseWalls`.
   - Check heights at every marker (±1).
   - Save.
2. **M2: gameplay, about 2 h.**
   - Place the portal, arrivals, SafeZone, camp, Waystones, 11 spawns, 2 QuestAreas, 10 herbs, 3 event sites and the Wil stand, all from `meadow_phase1.json`.
   - Play pass, server side: every tag found, prompts reachable, spawns alive and the right levels, the return portal opens, death respawns at the camp.
   - `DevPlaceMode = "Zone"` and `DevArrivalFrom = "Greenhaven"` for the arrival test.
   - Save.
3. **M3: dressing, about 2 h.**
   - Trees, landmarks, closure dressing, farm props and hedgerows.
   - Client FPS check, honest numbers.
   - Screenshots: arrival view, crossroads, bowl, Slime King hollow, Brookfarm, each closure, and a top-down view.
   - Save, then send to the coordinator for review.
4. **Phase 2 (later):** delete `PhaseWalls` and build the D and E markers: mill, ws_mill, ws_hills, wolves on the ridge and hills, the Miller, and the hero oak and Rabbit Kingdom secrets.
