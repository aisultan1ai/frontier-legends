# Meadow Fields, phase 1: terrain bands, features and props (from G)

Built to `MEADOW-HEIGHTMAP-SPEC.md` and `meadow_phase1.json` (the 16:14 version). Everything is Blender or numpy, so it cost 0 credits. Nothing is committed and nothing is uploaded yet: the props wait for the owner's OK on the renders.

## 1. Files

| What | Where |
|---|---|
| Band scripts (5) | `models/meadow/landscape/band_1..5.luau` |
| Features JSON (placements, trees, checks, checksums) | `models/meadow/landscape/Meadow.json` |
| Raw arrays (h, water depth, material) | `models/meadow/landscape/_data/` |
| Prop GLBs and manifests (12 pieces) | `models/meadow/props/*.glb` and `*.json` |
| Review renders, map | `concepts/25-town/portal-hub/v3-zones/meadow-phase1/G-landscape/`, `../G-props/` |
| Generators | `frontier-legends/tools/blender/meadow_landscape.py`, `meadow_pack.py`, `meadow_render.py`, `meadow_props.py` |

## 2. Band format (as the spec asks)

- **Grid:** ±700 at 4-stud cells, 350 × 350. Row 0 is the north edge (z −700); col 0 is x −700.
- **Header:** `X0, Z0, Y0, NY, COLS, ROW0, ROWS = -700, -700, -16, 30, 350, 70·(b−1), 70`.
- **Cell:** 3 base64 chars (`A–Z a–z 0–9 + /`, MSB first) = 18 bits:
  - height index, 8 bits; top y = −16 + h·0.5;
  - water depth, 5 bits, 0.5 steps (0 = dry; surface = top + depth);
  - material, 3 bits, using the hub ids (Grass 0, LeafyGrass 1, Ground 2, Sand 3, Mud 4, Rock 5, Cobblestone 6, Salt 7);
  - 2 spare bits, always 0.
- **Checksums:** SUM is the sum of the 18-bit codes. WSUM is Σ (index from 1) · code, mod 1 000 000 007. Every script recomputes both and asserts before writing.

  | Band | SUM | WSUM |
  |---|---|---|
  | band_1 | 3108398080 | 827243088 |
  | band_2 | 2507635504 | 778867200 |
  | band_3 | 1918724864 | 757513843 |
  | band_4 | 1971198000 | 223320973 |
  | band_5 | 2562211840 | 325157141 |

- **What each script does:** it writes ground up to the top (a partial top voxel by occupancy), then Water up to the surface, then Air up to y 104, using `ReadVoxels`/`WriteVoxels` at resolution 4. Bands are independent and safe to re-run.
- **Water and voxels:** every water bed sits on a 4-stud voxel line, so no voxel has to hold both ground and water.
  - Stream pools, falls to pond: 27 → 23 → 15 → 11 → 7 → 3 → −1 (the bridge pool) → −5 (the pond).
  - Pond: −5 over a bed at −8.
  - The ditch and the gully brook are 2 deep (v2, 2026-12-16: 1 deep read as dry in Studio; only bands 2 and 3 changed). The marsh at the ditch mouth stays 1 deep.

## 3. Checks (from `Meadow.json` → `features.checks`)

- **Markers:** all 30 marker positions (portal, arrivals, Waystones, camp, NPCs, 11 spawns, 10 herbs) sit within ±0.25 of their JSON y, and all are dry.
- **Heights:**

  | Feature | y |
  |---|---|
  | Bowl floor | −6.0 (centre (−40, 60) and the whole inner ellipse) |
  | Farm plateau, barn pad | 8 |
  | West Hills | 30 |
  | Mill Ridge crest | about 53 |
  | Mill knoll (flat r 25) | 52 |
  | Slime King hollow | 0.9 (flat r 30, rim 2–3 higher) |
  | Pond bed | −8 |
  | Road gully | −12 |

- **Bowl slopes:** the ramp is 2.8° median and 15° at p95. The only steeper cells are the West scarp's foot at x ≈ −240 and the King hollow rim, both on purpose.
- **Edges:** the ±700 square is not visible from inside the play area (renders `meadow-edge-S/E/W/N-knoll`). The outer crest rises to about 66–97, as grass, and is covered by trees.
- **Event sites:** I did not flatten these, because they are areas on the terrain. **Please set the part y to the ground:**

  | Site | JSON y | Ground y | Ground range in its radius |
  |---|---|---|---|
  | SlimeSwarm_Bowl | −4.6 | **−6.0** | −6 to −6 |
  | SlimeSwarm_Ruin | 3.4 | **1.3** | −4.0 to 2.3 (on the bowl rim ramp) |
  | SlimeSwarm_Bridge | 2.1 | **−0.2** | −5.9 to 1.9 (the stream cuts through its west edge) |

## 4. Features JSON

- **`features.trees`:** 429 trees, each `{x, y, z, yaw, scale, kind}` with kind ForestFir, ForestOak or TreeTown.
  - The 4 woods, the E fir line (x 382–470) and the backdrop hills.
  - TreeTown clumps at the farm and the camp.
  - No tree within 20 of a spawn, event site or marker, 12 of a road or 9 of a trail, or on water.
- **`features.placements`:** 71 placements, each `{model, pos, yaw, scale?, note?}`.
  - **Yaw:** `CFrame.Angles(0, rad(yaw), 0)`, applied after the usual 180° GLB staging turn, so the model's front faces bearing −yaw.

  | Model | Count | Where / note |
  |---|---|---|
  | Windmill ×1.5 | 1 | (60, 52, −250), sails face S |
  | Bridge (town) | 1 | (−170, 1.5, 170), yaw 0: the deck runs E–W across the bottom of the stream's hairpin (18 studs of water at z 170; the arch is 24) |
  | WashedOutBridge | 1 | (20, 1.0, −150), yaw 0 |
  | Barn | 1 | (250, 8, 150), yaw 135: the door faces SW |
  | RuneStone | 7 | ring of radius 16 round (110, 300), each rune facing the centre |
  | Signpost | 1 | (4, y, 270) on the junction's south edge, **always yaw 0**: a one-sided fan of 3 boards baked to bearings 320 / 20 / 75 (peddler, bowl and mill, stones and farm) |
  | Scarecrow | 1 | (200, 250), Wil's marker |
  | Haystack | 3 | around (290, 110) |
  | Beehives | 1 | (330, 200) |
  | Well | 1 | (180, 300) |
  | FishingJetty | 1 | (−170, −20), runs out to the pond |
  | Bench (town kit) | 1 | (−10, 330) |
  | RuinPillar + FieldWall | 1 + 1 | the ruined-wall spot (120, 60) |
  | SlimeBurrow | 3 | one at each event-site centre |
  | Hedgerow / FieldWall | 40 / 6 | the S line at z 400, with a gap for the portal road |

## 5. Props (`models/meadow/props`)

| Piece | Tris | Collision | Notes |
|---|---|---|---|
| WashedOutBridge | 452 | 2 abutments, S stub | broken plank stubs, snapped N trestle posts, a fallen beam on the bed; all timber vertical or horizontal |
| Barn | 392 | body + roof | red boards, white trim, closed plank doors with horizontal rails only (no X brace), hayloft, ridge vent (no weather vane) |
| RuneStone | 196 | 1 | carved ring + chevron, pale cyan |
| FieldWall | 588 | 1 | 16 × 1.8 × 3, uneven capstones |
| Hedgerow | 320 | 1 | 16 × 3.6 × 5 |
| SlimeBurrow | 220 | none (walkable) | mud ring mound, dark hole, slime on the rim |
| Haystack | 126 | 1 | |
| Beehives | 406 | 1 | 3 banded skeps on a plank shelf |
| Well | 288 | ring + 2 posts | two posts, a horizontal beam, a gabled roof, a bucket |
| Signpost | 88 | post | one-sided fan: 3 arrow boards inside 115°, stepped 0.9 in height, slight droop; no board crosses the post |
| Scarecrow | 298 | pole | sack head, hat, coat, **drooping** arms (no crossbar) |
| FishingJetty | 288 | deck | pivot at the shore end |

Each manifest JSON has `bbox_min`/`bbox_max` (Roblox-local) and the collision boxes. Stage them like the hub props: MeshPart "Stone", collision folder, then turn π about Y.


## Prop asset ids (uploaded 2026-12-16, owner OK)

Staged in Greenhaven `ServerStorage.Assets.Environment.Meadow` (Model: MeshPart "Stone" Color white + Collision folder, WorldPivot origin, attributes AssetId/Tris/Kind). Place with `CFrame.new(pos) * CFrame.Angles(0, math.rad(yaw), 0)`, yaw from Meadow.json.

| Prop | Asset id |
|---|---|
| WashedOutBridge | 127632977517743 |
| Barn | 130189982891385 |
| RuneStone | 136987702055460 |
| FieldWall | 130484106844797 |
| Hedgerow | 105313548046318 |
| SlimeBurrow | 102048534354880 |
| Haystack | 80639721670331 |
| Beehives | 104485947029048 |
| Well | 111924638149628 |
| Signpost | 86700714770342 |
| Scarecrow | 115263467947925 |
| FishingJetty | 87595580889353 |
