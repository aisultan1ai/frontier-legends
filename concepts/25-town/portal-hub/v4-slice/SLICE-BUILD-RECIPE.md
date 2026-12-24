# Meadow benchmark slice: layout and build recipe

Stage 1 of `docs/PLAN-1.0.md`. Paper only: nothing here has been built or measured in Studio yet.

- `meadow_slice_layout.json`: every position, yaw and scale, plus terrain shapes, views and spawn markers.
- `meadow_slice_height.npy`: terrain heights on a 2-stud grid, slice plus its outer banks.
- `meadow_slice_top.png` / `.svg`: top view with heights.
- `slice_layout.py`: the generator. Change numbers there and rerun it; don't hand-edit the JSON.

## 1. Where it goes

Meadow Place, x −360…−210, z −170…−20, just west of the old west wall (x −206). The old zone plan already had the waterfall and the hero oak on this side (West Hills).

- It is outside the old play area, so quests, camp and spawns there keep working while we build.
- The way in is the old rockslide closure at (−198, −30). We open it as a 22-wide rock gate, and the oak and falls are revealed as you walk through.
- It can grow west, north and south into the 1200 × 1200 zone. The east side joins the old Meadow.
- From the portal (0, 365) the gate is about 450 studs away in a straight line. The owner's test starts at the gate instead: see section 10.

## 2. Shape

| Level | Height | What is there |
|---|---|---|
| Meadow | y 2 | gate, slime clearing, stream, pool |
| Terrace | y 16 | wolf ground against a pine wood |
| Hill | y 36 | giant oak, 90 tall, alone on open grass |
| Viewpoint | y 41 | rock spur beside the falls |

- **Drops:** 14 from the terrace to the meadow, 20 from the hill to the terrace, about 35 at the falls.
- **Walk:** gate → slime clearing → ford → ramp → wolves → stone steps → oak → viewpoint, about 250 studs.
- **Water:** hill brook (enters from the west bank) → falls → pool → stream → out through a cleft in the east bank at (−210, −100). In the slice it ends there, behind boulders.
- **Combat ground:** slime ring r 18, wolf ring r 15. Short light grass only, no trees or rocks inside.
- **Edges:** rock banks on every open side, so nobody meets an invisible wall. They are temporary.

## 3. What gets parked or replaced

Move old pieces to `ServerStorage.H_SliceParked`, never delete. Check this list by raycast and tag scan before touching anything.

| Existing | Action |
|---|---|
| `Closures.Rockslide` (x −221…−169, z −50…−9) and its broken signpost | park; the gate goes here |
| `EdgeBarriers.West_Hedge`, its fill, and `Crest` bushes, z −116…−8 | park; gate and rock bank replace them |
| NW corner bushes and thorn end near (−200, −145) | keep; they close the old corner |
| `EdgeBelt` trees and horizon-skirt props inside x −400…−206, z −205…+10 | park; G's backdrop trees replace them |
| `PhaseWall_West` (x −206) | split in two, leaving z −48…−17 open; add new walls just behind the slice's rock banks |
| `MeadowHorizon` | keep as the far plane until G's new horizon |
| `Waterfall_W` (−200, 13, 64), log jam, thorn hedge | untouched, outside the slice |
| Everything tagged | untouched; no known tagged part is inside the square, confirm by scan |

New markers, same tags and attributes as the old ones: `MonsterSpawn` slimes (−250, 2, −43), count 5, radius 14, level 2–3; wolves (−243, 16, −140), count 3, radius 11, level 3–4. Approved by the coordinator on 2026-12-23: the Meadow goes from about 41 to 49 monsters, under the 60 cap.

## 4. Build order

1. **Backup.** Note the Place version, set a waypoint, run the tag scan.
2. **Park** the pieces above.
3. **Terrain.** Clear and rebuild the square in chunks from the JSON shapes. Cut the gate passage at y 2 from x −206 to about x −172, where the old ground drops. Terrain sits 1–2 behind the cliff faces and is never the visible cliff.
4. **Paint** (section 5).
5. **Cliffs and hero pieces**, then snap everything else to the ground by raycast. JSON heights are level heights, so pieces near ramps and banks need the snap.
6. **Trees, rocks, bushes, then grass and flowers.** Collision only on trunks, boulders, cliffs, steps and the oak. None on bushes, grass, flowers, reeds or backdrop.
7. **Walls and markers**, then light, wind and life.
8. **Check** (section 8), then the owner tests in the game.

## 5. Ground: our own painted materials

Roblox terrain now takes custom materials cell by cell: up to 62; slots 23–63 are free without touching the built-in ones; painted with `SetMaterialSlot` and `WriteVoxelChannels` ([docs](https://create.roblox.com/docs/parts/custom-terrain-materials)). So the slice gets its own ground without recolouring the old Meadow.

| Slot name | Colour (start value) | Where |
|---|---|---|
| GrassSun | 158, 196, 84 | combat rings, path edges |
| GrassMeadow | 122, 172, 72 | base of the meadow and hill |
| GrassShade | 82, 134, 70 | under trees, cliff feet |
| GrassDry | 190, 188, 98 | cliff lips, terrace edge, spur |
| Path | 206, 172, 118 | 5 wide, soft uneven edge |
| Sand | 230, 208, 156 | pool rim, inner stream bends |
| Rock | 142, 134, 122 | only under cliff meshes |

- **Textures:** G paints one square, tileable colour map per material: broad soft brush shapes, 2–3 close tones, no noise and no photo source. Very low-contrast normal map or none. The docs give no maximum size; start at 1024.
- **Blending:** patches of 8–20 studs with ragged borders, never stripes or a checkerboard. Test `StudsPerTile` at 16, 24 and 32 from the viewpoint, where tiling shows most.
- **Animated terrain grass** appears only on the built-in Grass material, which the old Meadow uses for wheat. So grass blades in the slice are G's clumps.
- **First test, before any building:** one 40 × 40 patch with all seven materials, checked in Play. If custom slots misbehave, the fallback is overriding seven built-in materials the old Meadow doesn't use.

## 6. Light: clear morning

Starting values, to tune against G's render. They are place-wide, so save the old ones first.

- **Sun:** `ClockTime` about 9, from the east-south-east, so the falls and cliff faces are lit when you enter by the gate. Check the angle with `GeographicLatitude`.
- **Brightness** 2.6; `OutdoorAmbient` (128, 140, 160); shadows cool, never black.
- **Atmosphere:** density 0.28, pale blue, slight haze, so the far plane fades in clear steps.
- **Colour:** saturation +0.08, contrast +0.05. Light bloom. No blur in play.
- **Sky:** clear blue with a few clouds. The sunset sky goes.

## 7. Life

- **Wind:** `GlobalWind` about (6, 0, 3). It moves terrain grass, clouds and particles. The docs don't say it moves mesh plants, so clumps and trees need a small client sway: C's code, only near the camera, off on the Low tier.
- **Butterflies:** 3 groups at the white, blue and pink drifts. **Birds:** 1 flock of 5–7 circling the oak, 2 birds that take off by the ford. **Leaves** falling under the oak. All client-side and pooled, by C.
- **Water:** mist at the foot of the falls, ripples, foam.
- **Sound:** falls (loud within 40 studs), stream, birds, wind on the hill. C owns sounds, sway, butterflies, birds and leaves. H places the boxes in `ambient` (JSON). Tags `Sway` and `Ambient` follow C's contract; the falls use the existing `HorizonVfx` Waterfall effect, which has its own sound, so they get no `Ambient` sound box.
- **Oak hollow:** a warm glow with one plain PointLight, no shadows, placed by H; no tag needed. No prompt until the secret exists.

## 8. Phone cost

Target from the plan: at least 30 fps on a real phone.

- **Budget:** 604 placed pieces, at most 174,180 triangles if every piece uses its full budget. One mesh per kit piece, shared by all copies; one shared texture atlas for plants if G can.
- **Streaming:** the oak, falls and cliffs stay loaded; plants stream. Clumps cast no shadows.
- **Measure** at the 5 views and along the walk, before and after:
  1. Studio emulator: draw calls, triangles and memory, from the Stats panels and MicroProfiler.
  2. The owner's phone: 60 seconds at view 4 (heaviest) and 60 seconds fighting slimes. Note fps, memory and heat.
- **If it falls under 30:** cut in this order: backdrop trees, grass clumps by half, sway, clump draw distance, texture size. Never the oak, falls or cliffs.
- A Studio number is not a phone number. The slice isn't accepted until the phone test is done.

## 9. Ready for the owner when

- Each of the 5 views has a close, middle and far plane, and matches G's approved render.
- No bare patch wider than 15 studs outside the combat rings.
- Walk test passes: gate to viewpoint without jumping, out of the pool on two sides, no visible gap at any edge.
- Tag scan matches the old one plus the new spawns, with no scripts in the map.
- The phone test holds 30 fps.

The question for the owner is "is this beautiful?", not "is anything broken?".

## 10. Starting the owner's test at the gate

Studio's "Play Here" doesn't work in our game: `CharacterService` moves each new character to the arrival spot right after it loads. The coordinator added a Studio-only rule to `TravelService:GetEntranceCFrame` instead (2026-12-23, not run in Studio yet).

1. Add one pad `H_DevStart` at (−196, 2, −32), facing west: tag `ZoneArrival`, attribute `From = "DevStart"`. The real pads stay as they are.
2. Leave `DevArrivalFrom` unset. If the Place already has a value, note it and tell the coordinator.
3. In the first Play, check that the character starts on this pad.

A live server never picks this pad, because "DevStart" is not a Places key. The tag count shows one extra `ZoneArrival` while it exists.

**Remove once the slice is accepted:** `H_DevStart`.

## 11. Changes for the pass with G's kit

From the coordinator's review of v18. Do these together with placing the models.

1. **Banks no longer read as a trench.**
   - Vary the bank height from 8 to 24 instead of about 16 all along.
   - South bank: two grassy spurs run down into the meadow near x −332 and x −268, with trees and a thicket at the top, plus one fan of rubble near x −300.
   - East bank: lower to about 9 between z −88 and z −66, so the old Meadow shows over it.
   - West and north: break the line with three groups of trees standing in front of the rock, and boulders at the foot.
   - No straight run of bare rock longer than about 30 studs.
2. **Warmer rock:** terrain tint from (150, 142, 130) to about (166, 151, 128). Match it to G's cliff colour in the same light.
3. **Wolf ground opens to a view (V3).**
   - Lower the north-east bank (x −208…−190, z −150…−120) from 28 to just under the terrace, so the ground ends in a real edge with the windmill and ridge behind it.
   - The jump down there becomes a one-way short cut into the old Meadow. The wall piece `PhaseWall_West_N` must be shortened to match, and the landing checked in Play.
   - Turn camera V3 towards the windmill.
4. **Grass models only as accents** at water, rocks and path edges: about 60 instead of 234.
5. **Giant oak:** try 1.25 scale. Move C's bird flock up with it and add the falling-leaves box.
6. **Falls:** when G's mesh is in, set `WaterSheet` to false on `Falls_Vfx`.
7. **Recheck** the three "no asset content" warnings.

## 12. Setting up G's kit parts after import (G's import test, 2026-12-24)

- **Leaf and needle crowns** (`_Crown`): add a `SurfaceAppearance` with `ColorMap` = the part's `TextureID` and `AlphaMode` = Transparency; keep the part's `Transparency` at 0. Without it the leaf cards show as solid squares.
- **Bark and rock:** keep the plain `TextureID`, no `SurfaceAppearance`, or the vertex shading is lost.
- **Every part:** `Color` = white (the importer leaves grey), no shadow-casting on small pieces, collision as in G's manifest.
- **Every model:** `WorldPivot` = the asset origin (trunk base or bottom centre). Placement uses this pivot, so check one piece of each kind first.
- Custom normals survive the import.
- Order: import each piece once, set it up, check it, then clone it from the placement file.
- **Material** (found in Studio, 2026-12-24): `Fabric` on every part without a `SurfaceAppearance`. Plastic and SmoothPlastic give a white glare in the low sun.
- **Collision:** `PreciseConvexDecomposition` on the giant oak, the spur and the oak trunks, so branches and roots don't make invisible walls.
- **Done in the slice on 2026-12-24** with `place_kit.py` and `studio/14`–`16`.
