# Meadow Fields: heightmap and features spec for G (H, 2026-12-16)

This uses the same pipeline as the hub landscape: band scripts plus a features JSON. H loads it through the packed-PNG loader and checks the checksums.
- **Coordinates:** Place-local; −Z is north, +X is east.
- **Heights:** absolute terrain top y, on the hub datum (base ground top is y 2).
- **Markers:** every marker lives in `meadow_phase1.json`. Keep the ground at those points within ±1 of the listed y, and keep them dry.

## 1. Grid and format
- **Extent:** X and Z from −700 to +700.
  - The playable area is ±400. The edge margin is 400–470. Beyond that is backdrop only.
- **Grid:** cells of 4 studs, so 350 × 350.
  - 5 bands of 70 rows each: `band_1..5.luau`, with the same header style as the hub (`X0, Z0, Y0, NY, COLS, ROW0, ROWS`).
- **Y0 = −16**, with heights in 0.5 steps.
- **Water:** the hub's single `WATER_Y` won't work here, because the stream falls from the West Hills down to the bowl pond.
  - Please use **3 base64 chars (18 bits) per cell**:
    - height index: 8 bits, `Y0 + h·0.5`;
    - water depth: 5 bits, 0.5 steps, where 0 means dry and the water surface is at height + depth;
    - material: 3 bits;
    - 2 bits spare.
  - Give me the checksum per band, as before.
- **Materials:** the hub MAT list, unchanged. 0 Grass, 1 LeafyGrass, 2 Ground, 3 Sand, 4 Mud, 5 Rock, 6 Cobblestone, 7 Salt (gold wheat; H sets its colour).

## 2. Shapes and heights (absolute top y)
| Feature | Where | Height | Notes |
|---|---|---|---|
| Portal Green and the crossroads | around (0, 300) | 2 | gentle ±1 rolls; flat (±0.5) within 40 of the portal and camp |
| Slime Bowl | ellipse centre (−40, 60), rx 190, rz 140 | floor **−6**, rim 2 | slopes ≤ 15°, walkable from every side; the floor has three flat event sites (see JSON) |
| Reed pond | (−150, 0), about 50 × 35 | bed −8, water to −5 | Sand and Mud shore |
| Stream | falls (−300, 70) → ford (−230, 120) → under the stone bridge (−170, 170) → (−160, 90) → pond | water 8–14 wide, ≤ 3 deep | stepped surface; a cascade is fine where it leaves the hills |
| Irrigation ditch | barn (250, 150) → (150, 110) → (60, 70) → joins the stream in the bowl | 4 wide, 1–1.5 deep | Mud bed; herbs on the banks |
| Farm rise | (240, 150), about 130 × 120 | plateau **8** | barn pad 50 × 40 flat at 8; the orchard steps down to 2 |
| Wheat sea | around (220, −60) | 2–4 waves | Salt |
| Slime King hollow | (−115, −70) | about 1 | a flat ring of radius 30, 2–3 below the surrounding rim |
| West Hills | x < −205 | plateau **30** | a **Rock scarp** along x ≈ −205 from z −150 to 230, 20+ tall and 55–70°; notches at the ford, the rockslide (−205, −30) and the thorn hedge (−140, −145) |
| Mill Ridge | crest along z ≈ −270, x −150 to 300 | crest **52** | front scarp at z −150 to −170 (east of x −200); **road gully** at (20, −150), 20 wide and 12 deep, with a stream (for the washed-out bridge); mill knoll flat at (60, −250), radius 25 |
| Wolf edge | (370, −60) | 2 | a clearing of radius 25 inside the E fir line |

## 3. Edges and backdrop (players never reach past 470)
- **S (z 400 → 700):** a hedgerow and low stone wall line at z 400, behind the portal. Fields rise gently to +20 at z 700.
- **E (x 380 → 700):** a dense fir line at x 380–470, then forested hills up to +40. It reads as the Whispering Forest.
- **W (x −400 → −700):** cliffs and the falls in the hills, rising to +60.
- **N (z −320 → −700):** the ridge back-slope down to about 10, then distant hills up to +60.
- Please hide the square edge at ±700 with a falloff or hills; it showed in the hub's top-down shot.

## 4. Material paint rules (readability: packs must be visible)
- **LeafyGrass** (no blades): the playable meadow base, every spawn ring out to Radius + 15, every event site, and inside the QuestAreas.
- **Grass** (tall blades): **only** the edge margin, hedgerow strips, the West Hills, the ridge back-slope and decorative patches. Keep them 25+ studs from any spawn ring.
- **Ground** (plus about 20 % Mud ruts): roads 10 wide (portal → cross → bowl rim → b2 → gully), trails 6 wide (see the v3 graph), the barnyard and the camp.
- **Salt:** the wheat sea and the Brookfarm fields.
- **Sand / Mud:** stream banks, the pond shore, the ford, the ditch.
- **Rock:** scarps, the gully walls, the Slime King hollow rocks.
- **Cobblestone:** the portal apron, the camp hearth ring, the bridge approaches, the ruinlet floor.

## 5. Features JSON (as for the hub)
- **Trees:** about 350 ForestFir and ForestOak, as `{x, z, yaw, scale, kind}`.
  - They fill the v3 woods: (−330, 230) 60 × 90, (330, −40) 50 × 110, (−200, −300) 70 × 50, (120, 330) 70 × 40.
  - Plus the E fir line and backdrop. TreeTown clumps go at the farm and camp.
  - No trees within 20 of a spawn ring, an event site, a road or a marker.
- **Placements:**
  - Windmill ×1.5 at (60, −250), sails facing S.
  - Bridge at (−170, 170) across the stream.
  - **New models (Blender, 0 credits):**
    - the washed-out bridge at (20, −150);
    - the Brookfarm barn at (250, 150), door facing SW;
    - small rune stones ×7 for the circle at (110, 300);
    - a low field-wall segment and a hedgerow segment;
    - the burrow for B's Slime Swarm;
    - haystack, beehive and well.
- **No-cross rule:** no straight-armed scarecrow, no signpost with boards at 90° to the post, no X-braced fences (use rail fences). Wil's field marker is a sack-head pole with drooping arms.
