# Meadow Fields v4: the full zone, 1200 × 1200

Paper plan by session H, 2026-12-23. Nothing here is built except the slice terrain.

- `meadow_v4_top.png` (or `-phone.jpg`): the map. Start here.
- `meadow_v4_layout.json`: every place, route, spawn, level edge, tree and water crossing, in the same structure as K's two zones.
- `meadow_v4_height.npy`: ground heights, 5-stud grid.
- `meadow_v4.py`: the generator. It uses K's `zonelib.py` unchanged, so all three zones share one format and the same checks.

## The idea

The giant oak stands on its hill in the west, and the whole zone is laid out so you keep seeing it. On paper it is visible from 99 % of the routes and from the arrival portal.

The zone uses the live Meadow's own coordinates. The portal, camp, bowl, farm, mill and slice stay where they are.

| Sub-region | Level | What it feels like |
|---|---|---|
| A Portal Green | 1–2 | daisies, camp, first steps |
| B Slime Bowl | 2–3 | low green heart, slimes, Slime King |
| C Brookfarm | 1–3 | golden wheat, orchard, sunflower hill |
| D Mill Ridge | 4–5 | windy grain steps, cotton-grass meadow |
| E Oak Hill | 3–4 | the oak, falls, upland, heather |
| F Mirror Lake | 2–3 | still water, reeds, an island |
| G Eagle Cliffs | 4–5 | highest ground, old watchtower |

- **Heights:** bowl and lake below 0, meadow 0–12, goat terrace 26, upland and ridge 33–35, cliffs 74.
- **Riding:** five routes, 14–16 wide. The Grand Ride circles the zone in about 52 s at 48 studs/s. No slope over 14°, no bend tighter than 25 studs.
- **Places:** 133, one about every 91 studs. The longest walk past nothing is 9 s.
- **Monsters:** 108. They sleep when no player is within 80 studs, so at most 15 are awake at any one spot.
- **Waystones:** 8, of which 5 are new. No place is more than 41 s from one.

All 24 paper checks pass. They cover layout only, not beauty, fun or phone speed.

## What the places need

- **100 can open with shapes and systems we already have:** camps, views, landmarks, ruins, Waystones, climbing and hiding spots. Some gathering spots (honey, clay, wool) need new items, or they start as herbs or scenery.
- **8 small games and events for version 1.0** (coordinator, 2026-12-23): Old Stone Circle, Wishing Well, Lost Lamb, Bubble Springs, Flour Chute, Raided Stores, Frog Choir, Signal Fire.
- **25 open as scenery** with a chest, herbs or a view.
- **Rule:** no prompt may appear that does nothing.

## Build order

Each chunk ends as something the owner can walk through and judge.

| # | Chunk | Why now | What opens |
|---|---|---|---|
| 1 | Oak Hill slice | the benchmark; terrain done, waits for G's kit | gate to viewpoint |
| 2 | Portal, camp, bowl, Rock Gate | the first minutes of the game; prepared in `meadow-chunks/chunk2/` | ride from the portal to the oak |
| 3 | Brookfarm, Sunflower Hill | Wil's quests | east half of the Sunflower Ride |
| 4 | Mirror Lake | a new mood; closes the first riding loop | whole Sunflower Ride |
| 5 | Mill Ridge | level 4–5 ground, second landmark | east half of the Grand Ride |
| 6 | West Upland | the land behind the oak | whole Grand Ride |
| 7 | Eagle Cliffs | the last and highest view | Cliff Ride |

Until its neighbour is built, each chunk ends in natural edges: a cliff, water or dense wood, with a wall behind it. Phone speed is measured after chunks 1 and 2, before the rest.

## Phone load, estimated

K's estimate counts everything within 250 studs of the heaviest spot in each sub-region.

- **With plant models everywhere:** 332,000 to 400,000 triangles. About two thirds of that is grass and flower clumps.
- **With Roblox's own grass and one clump in six:** about 136,000 to 196,000. The slice showed that this grass grows on our painted ground, so this is the plan.

These are paper numbers. The cost of Roblox's grass itself is not in them and must be measured on a phone.

## Old Meadow: keep, restyle, remove

- **Keep in place:** portal and arrival pads, camp safe zone, three Waystones, Wil and the barn yard, both quest areas, Slime Swarm sites, 10 herbs, Slime King, windmill.
- **Keep only if it looks right beside G's kit:** peddler cart, stone bridge, standing stones, ruinlet, signpost, reeds, jetty.
- **Remove:** old trees, hedgerow and thorn edges, walls inside the zone, the fallen-bridge and landslide closures, the old wheat ground.
- **Move:** ten spawn markers, by 4 to about 150 studs. Old and new positions are in `reuse.moved` in the JSON. Names and tags stay.

## New models needed

- **One list with sizes:** `MEADOW-MODELS.md`. The small set for chunk 2 comes first.
- **Water crossings:** 18 in all. Those on riding routes need a wide bridge or a shallow ford.

## Decided

- **Monsters:** the 60 cap counts awake monsters only. About 108 in the zone, about 15 at one spot.
- **Waystones:** `ws_oak`, `ws_mill`, `ws_lake`, `ws_cliffs`, `ws_upland` are approved. The coordinator adds each data entry when its chunk is built.
- **Phone:** measured by the owner on a real phone after chunks 1 and 2.
