# Greenhaven v4: round town (plan only, waiting for the owner's OK)

Files: `hub-round-v4.png` (top-down, to scale, 2 px = 1 stud), `hub-round-v4-massing.png` (3D massing), `hub-round-v4.json` (every footprint), `hub_v4.py` (generator and checks).

## Frame
- **Centre:** the obelisk at (−230, 230), unchanged, so ws_town, the spawn ring and Elder Maren stay put. G's horizon ring pivot goes here.
- **Wall:** 20 straight sides, circumradius 231 (G kit: Bend pier 4.4 + 68 wall), side 72.3 studs, posts at the corners.
  - Gates sit in the 4 sides centred on the axes, 228.2 from the obelisk (14 s walk).
  - Gate pivots: N (-230, 1.8), E (-1.8, 230), S (-230, 458.2), W (-458.2, 230).
- **Gates:**
  - N: Meadow, ZonePortal, Place = MeadowFields.
  - E: Forest, ZonePortal, Place = WhisperingForest.
  - W: Iron Hills, ZonePortal, Place = IronHills.
  - S: Ruins, DungeonEntrance, DungeonId = ancient_ruins. PrimaryPart = PortalSurface, so TravelService puts the prompt in the opening. The party gathers within 40 studs. ZoneArrival From = AncientRuins. ws_ruins sits beside the gate.
  - Each gate has a ZoneArrival on the town side, to the side of the passage, facing town.
- **Plaza:** a disc of r 48, with a ring street to r 58.
  - The 4 halls sit on the diagonals with facades at r 60 ("your own hall right by the plaza").
  - The 8 civic buildings stand at the avenue mouths and face the plaza.
- **Avenues:** 16 clear, zone-colour lamps at ±13 every 24 studs, an 8-stud zone-colour band. All 4 checked clear from the plaza to the gates.
- **Training Ground:** NW quadrant, off both axes, next to the Hunt hall. Newbie path: spawn → training → own hall → N gate.
- **Checks:** 0 overlaps (4-stud gaps), 0 avenue hits, everything inside the wall's inner face with a 6-stud walk behind it, nothing on the ring street.
- **Reviewer's 4 fixes:** (1) training is off the N axis; (2) the old MeadowGate is gone with the old wall; (3) the Meadow portal uses the same arch as the others, with ZoneArrival to the side; (4) lamps are in the zone colour.
- **New lots (dashed):**
  - Bank and Alchemist: stand-in kit houses, no tags, since there is no code for them yet.
  - 11 house lots to fill the outer ring (G kit).
  - School colours stay on the halls only.

## Moves (old → new centre, yaw = the way the front faces, 0 = north)
| Item | Kind | Old | New | Front yaw | Moved | Note |
|---|---|---|---|---|---|---|
| HallOfShadows | hall | (-14.8, 139) | (-175.2, 175.2) | 225° | 164 | door W → faces plaza |
| HallOfTheArcane | hall | (-85.2, 140.6) | (-174.5, 285.5) | 315° | 170 | door E → faces plaza |
| HallOfTheShield | hall | (-83.9, 188) | (-285.2, 285.2) | 45° | 224 | door E → faces plaza |
| HallOfTheHunt | hall | (-15.7, 187) | (-286.2, 173.8) | 135° | 271 | door W → faces plaza |
| Tavern | civic | (-158.9, 264.5) | (-181.0, 119.9) | 204° | 146 | Tom moves with it |
| Forge | civic | (-164.1, 332.2) | (-126.3, 183.8) | 246° | 153 | Borin + Anvil move with it |
| GeneralStore | civic | (-167.9, 204.2) | (-138.2, 267.1) | 292° | 70 | Shop: Lina + Ledger (Shop tag) |
| Bank | new | — | (-193.3, 320.9) | 338° | new | NEW lot · stand-in kit house, no tags yet |
| Alchemist | new | — | (-266.6, 325.2) | 21° | new | NEW lot · stand-in kit house, no tags yet |
| Amphitheater | civic | (-230, 332.4) | (-341.5, 284.4) | 64° | 121 | the Stage |
| QuestBoardKiosk | civic | (-255, 190) | (-309.4, 199.5) | 111° | 55 | QuestBoard + GuildBoard under a small roof |
| AdventurersGuild | civic | (-323.9, 227.2) | (-284.3, 108.0) | 156° | 126 | rotated: E door faces plaza; Rhea + Registrar move with it |
| TrainingGround | yard | (-250.5, 76) | (-366.8, 151.0) | 30° | 138 | one transform for the folder: ring, dummies, racks, archery, Aldric |
| GuildHouse_1 | house | (-325, 188.8) | (-263.3, 40.9) | 170° | 160 | guild quarter |
| GuildHouse_2 | house | (-325, 271.2) | (-328.0, 60.3) | 150° | 211 | guild quarter |
| GuildHouse_3 | house | (-290, 188.8) | (-361.8, 73.0) | 140° | 136 | guild quarter |
| House_North1 | house | (-258, 128) | (-421.7, 189.2) | 102° | 175 |  |
| House_A | house | (-206, 179.2) | (-193.6, 58.8) | 192° | 121 |  |
| House_F | house | (-204, 279.8) | (-120.4, 67.5) | 214° | 228 |  |
| House_Tavern1 | house | (-127, 272) | (-153.2, 39.9) | 202° | 234 |  |
| CraftYard | yard | (-166, 349.4) | (-87.5, 166.5) | 156° | 199 | CraftYardProps behind the Forge |
| Viewpoint | view | (-133.9, 110) | (-85.0, 85.0) | 135° | 55 | on the wall walk, looks out over the land |
| House_Craft1 | house | (-125.5, 334) | (-37.0, 196.0) | 260° | 164 |  |
| House_Market1 | house | (-124, 200) | (-37.0, 264.0) | 280° | 108 |  |
| MarketSquare | yard | — | (-102.8, 309.5) | 32° | new | 6 MarketStalls + TradingCorner round a well |
| SchoolGarden | yard | (-50, 251.5) | (-111.7, 371.0) | 50° | 134 | 100 → 62, rest as hedges |
| House_B | house | (-180, 179.2) | (-150.0, 368.6) | 330° | 192 |  |
| House_C | house | (-152, 179.2) | (-182.6, 420.2) | 346° | 243 |  |
| House_D | house | (-253.6, 174) | (-274.1, 383.8) | 16° | 211 |  |
| PetStable | civic | (-345, 347) | (-315.4, 390.7) | 28° | 53 |  |
| Paddock | yard | (-314, 345) | (-351.0, 390.5) | 127° | 59 |  |
| Park | yard | (-315, 142.7) | (-366.7, 353.1) | 138° | 217 | trees regrouped 84×96 → 60×50 |
| House_South1 | house | (-302, 320) | (-404.9, 327.0) | 61° | 103 |  |
| House_SouthWest1 | house | (-340, 318) | (-293.3, 425.0) | 18° | 117 |  |
| House_South2 | house | (-277, 320) | (-419.1, 295.1) | 71° | 144 |  |
| House_South3 | house | (-276, 345) | (-392.4, 264.5) | 78° | 142 |  |
| House_E | house | (-256, 279.8) | (-198.5, 366.4) | 347° | 104 |  |
| Lot_1 | lot | — | (-162.4, 70.8) | 203° | new | NEW house lot (G kit) |
| Lot_2 | lot | — | (-117.0, 128.3) | 228° | new | NEW house lot (G kit) |
| Lot_3 | lot | — | (-72.9, 199.5) | 259° | new | NEW house lot (G kit) |
| Lot_4 | lot | — | (-83.3, 261.2) | 282° | new | NEW house lot (G kit) |
| Lot_5 | lot | — | (-37.4, 300.1) | 290° | new | NEW house lot (G kit) |
| Lot_6 | lot | — | (-68.5, 356.2) | 308° | new | NEW house lot (G kit) |
| Lot_7 | lot | — | (-146.6, 417.3) | 336° | new | NEW house lot (G kit) |
| Lot_8 | lot | — | (-302.7, 361.2) | 29° | new | NEW house lot (G kit) |
| Lot_9 | lot | — | (-432.5, 262.1) | 81° | new | NEW house lot (G kit) |
| Lot_10 | lot | — | (-388.0, 199.3) | 101° | new | NEW house lot (G kit) |
| Lot_11 | lot | — | (-296.7, 36.2) | 161° | new | NEW house lot (G kit) |
| Lot_12 | lot | — | (-56.2, 121.4) | 238° | new | NEW house lot (G kit) |

## Also moves or changes
- **Moving with their buildings** (one transform each):
  - Tom; Borin and the Anvil; Lina and the Ledger (Shop tag); Rhea and the Registrar desk.
  - The hall NPCs and racks; the GuildBoard and 6 GuildBanners.
  - The QuestBoard (out of the Plaza model into the kiosk); the CraftYardProps.
  - The whole TrainingGround folder: ring, dummies, 4 racks, archery, Captain Aldric (-246, 89).
- **Dressing:** 6 MarketStalls and the TradingCorner regroup into the Market square. Park trees regroup to 60×50.
- **Taken down:**
  - The old L-shaped TownWalls, NorthGate, MeadowGate, TowerRound_9 and _12. They get backed up to `ServerStorage.H_Backup_v3` first, never `ServerStorage.Assets`.
  - The old StreetLamps (about 60, relaid in zone colours) and both Sign_Town* signs (they go to the gates).
- **SafeZone:** resized to cover the circle (460 × 460).
- **Terrain:**
  - Inside the circle: flatten to y 2 (the Training Ground hill at x < −245 goes). Paint the plaza, ring street, avenues, lanes and forecourts; grass elsewhere; repaint the old footprints.
  - Outside: G's sculpted landscape from the wall to r 620, blending into the horizon ring. Roads run about 90 studs out of each gate. The W road crosses the river by a bridge.

## Honest time (my side, in Studio)
| Slot | Work | Time |
|---|---|---|
| A | Backup, terrain flatten and paint, all moves (scripted transforms from this table), door and interior checks, dressing re-scatter | about 2.5–3 h |
| B | Round wall and 4 gates from G's kit, portals, beacons, ZoneArrival, ws_ruins, about 56 zone lamps, signs, SafeZone; Play pass on every prompt; save | about 2–2.5 h |
| C | Landscape: import G's heightmap, blend at the wall, roads out, tree clumps; screenshots from the wall walk and Viewpoint; phone FPS sanity check | about 1.5 h after G delivers |

That's about 6–7 hours of my work in 3 Studio slots. Each slot needs Studio to itself (no other Play). Slots A and B can follow each other the same day; C waits for G.

**G's part:**
- Wall pieces for 72-stud sides (or say if 24 sides of 60.1 studs fits the kit better).
- 4 gate arches.
- 11 houses for the new lots, plus Bank and Alchemist buildings.
- The surrounding heightmap.

**To check before slot A** (Studio was busy, so not done yet): the old in-hub zone folders (MeadowFields, WhisperingForest, IronCave, Camps, QuestAreas, AncientRuinsEntrance) lie outside or under the new circle. They need archiving or removal, and quests on the hub may still point at QuestAreas.

## Reviewer §9 fixes (owner approved v4 with these, 16.12)
1. **A distinct view beyond each gate** (G's heightmap): N golden fields and a mill silhouette · E a dark forest wall · W a river with a bridge and snow peaks · S ruin arches in haze.
2. **River:** outside the wall, 30–60 studs beyond it. It runs W–SW, and the bridge sits on the W road about 40–60 studs past the W gate. It never enters the town.
3. **Quarter lanes:** 1–2 paved lanes per quarter, from the ring street out to a 6-stud path along the inner wall foot, plus small paths to every door. No house stands on bare lawn. Painted in slot B.
4. Raising the obelisk is dropped (no spires). The Guild stays at 68.
- **Minor:** a direct path from the plaza to the Training Ground between the Hunt hall and the quest kiosk, with a sign.
- **Old in-hub zones:** archived to `ServerStorage.Archive_OldHubZones` with their tags stripped. Each item records its old tags in the attribute `ArchivedTags`, so nothing in code finds them. The DungeonEntrance and ws_ruins are kept and moved to the S gate.
