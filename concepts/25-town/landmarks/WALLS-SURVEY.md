# Greenhaven town walls: survey for the wall kit (H, 2026-12-16, Greenhaven v59)

Axes: north = -Z, south = +Z, west = -X, east = +X. Ground is y 2 along the whole wall line.

## Path: one closed loop, 6 corners, all 90°
```
(-360,110) ─────────── North z 110 ──────────────────────── (10,110)
    │   [NorthGate x -266..-194]  [Viewpoint x -166..-102]  [MeadowGate x -69..-31]
    │                                                            │ East annex x 10
  West x -360                                                    │ (z 110..262)
    │                                       (-110,262) ───── South annex z 262 ── (10,262)
    │                                           │ East main x -110 (z 262..360)
(-360,360) ─────────── South main z 360 ── (-110,360)
```
| Run | From → to | Centre-line length | Built wall today | Outside ground (2 / 8 / 12 / 20 studs out) |
|---|---|---|---|---|
| North | x -360 → 10 at z 110 | 370 | 3 pieces: -360..-265.8, -194.2..-118, -102..-63.6, -36.4..6 (the rest is gates and Viewpoint) | flat 2 (Training Ground and Meadow outside) |
| East annex | z 110 → 262 at x 10 | 152 | one piece | flat 2 |
| South annex | x 10 → -110 at z 262 | 120 | one piece | **rises**: 2 / up to 11 / up to 15 / up to 20 (bank south of the School quarter) |
| East main | z 262 → 360 at x -110 | 98 | one piece | **hill**: 2 / 2 / 8–40 / 20–46 |
| South main | x -110 → -360 at z 360 | 250 | one piece | 2 / 2 / 2 / 7 |
| West | z 360 → 110 at x -360 | 250 | one piece | 2 / 2 / 2 / 7 |

- Total loop ≈ **1,240** on the centre line. Built wall ≈ **1,090** (minus the 2 gates and the Viewpoint).
- **Corners:** 5 outer 90° corners at (-360,110), (10,110), (10,262), (-110,360), (-360,360). **1 inner (concave) corner** at (-110,262), where the School annex meets the main town.

## Today's pieces
- **Wall:** 3 thick, y 2..14 (12 tall), Cobblestone "Sand red". **WallCap:** 3.8 × 1 at y 14..15, Slate dark grey. Both CanCollide true; no merlons, no walkway.
- **CornerTower** (9.2 × 21.2 × 9.2) at all 6 corners. **WallTower** (8.2 × 18.2 × 8.2) at mid-run (-360, 235) and (-235, 360).
- **Gates (G's):**
  - **NorthGate** at (-230, 110). Its WallEndW / WallEndE run x -266.3..-193.7; the old wall is trimmed to meet them with 0.5 overlap.
  - **MeadowGate** at (-50, 110). Pylons x -69..-62 and -38..-31; the old wall ends inside the pylons.
- **Viewpoint** (the lookout tower, x -166..-102, z 102..118, top about y 21.6) sits **in** the north wall line. It closes the gap between -118 and -102 and overlaps the wall -166..-118. It must stay; the new wall must butt into it.

## Tags and attributes
- **No tags** on any wall piece. **No code reads the walls** (I grepped src: no TownWalls, Annex or Wall lookups).
- Attribute **`Annex`** = North / East / South on the annex pieces (Wall + WallCap of the north pieces east of the Viewpoint, the east annex and the south annex). Nothing reads it, but keep it on the new annex pieces (a Model attribute is fine).
- The gate models carry Kind/AssetId/AnchorWorld (yours).

## What must stay blocked / gameplay
- The walls aren't a map boundary: the outside (Training Ground north, Meadow, forest) is all playable through the gates. The wall should simply be **solid with no holes** apart from the two gates. Its collision must be continuous, including at corners, towers and the joins to the gates and the Viewpoint.
- **Don't make the wall top climbable from inside:** a player on the ground at y 2 must not reach the walkway. Top of the solid ≥ 14 (y 16 world) as today; a jump reaches about 9.5.
- **Hills outside, the risky spots:** east of x -110 (z 280..360) the ground is 20–46 high 12–20 studs out, and south of the annex up to 20 high. From there a player could jump down onto the walkway or into town. That's harmless (they're already outside and can walk in through a gate). The **low hill variant** should go along these two runs, so its top doesn't look buried or tiny against the bank: its foot sits at y 2 on the inside, the bank is outside.
- **Viewpoint:** from its top (about 21.6) a player can drop onto the wall top and walk along it. That's fine as long as the walkway is enclosed (merlons on the outside face) and nothing on it leads off-map. Prefer merlons on **both** faces, or an inner parapet, so players don't fall into roofs.

## Neighbours: inside clearance from the wall centre line (keep the kit's inner face, buttresses and tower footprints inside this)
| Run | Closest inside | Distance |
|---|---|---|
| North | House_3 8.4, Park flower bed 8.8, a street lamp 9.4 | ≥ 8 |
| East annex | Hall of the Hunt 6.4, Hall of Shadows 7.4 | ≥ 6 |
| South annex | SchoolGarden 6.5 | ≥ 6 |
| East main | **House_6 touching (0.0)**, Workshop 5.0 | House_6 is an old blockout that the town rebuild replaces; I'll trim or park it if it clashes |
| South main | PetStable 3.5, Paddock 3.7, House_2 5.4, Amphitheater pillars 7.5 | ≥ 3.5 |
| West | **PetStable 2.0**, Park flower bed 7.0, Warehouse 7.0, Guild hall 9.6 | ≥ 2 |

- **Outside clearance:** the Training Ground rope fence and props sit right against the north wall (0.0). Keep the outer face of the north run within 1.5 of the centre line, or tell me and I'll move the props.
- So: **inner face ≤ 1.5 from the centre line** on West/South main (PetStable), ≤ 3 elsewhere. Towers can project **outward** freely (except north, where the Training Ground is).

## Kit wish list (matching the light stone of the NorthGate)
- Straight segment: 16 long, about 12 high to the walkway, merlons to about 15, thickness about 3 (match WallEndW/E).
- Short and filler segments: 8 and 4, so runs close exactly without scaling. Run lengths are all whole numbers (see above).
- Outer corner (90°) with the square tower; inner corner (90°, concave) for (-110, 262).
- Round tower for the 2 mid-run positions, or more, every 60–80 on the long runs if the budget allows.
- End cap / butt joint for the Viewpoint, at both sides x -166 and -102.
- Low hill variant for East main and South annex.
- Collision: **one invisible box per segment** (continuous, door-free), plus tower boxes. Visual MeshParts CanCollide false, as with the landmarks.
- Budget: the loop is about 1,090 of wall. At 16 per segment that's about 70 segments plus about 8–10 towers. Instanced, so only the unique meshes count; please keep a segment ≤ 1.5k tris.
