# Chunk 2: portal, camp, bowl, Rock Gate

**Built 2026-12-24, Place version 22.** Results: `docs/dev-notes/sessions/H-environment.md`. After step 4 also run `../fords.lua`. Preview of the ground: `preview.png`.

**Nature kit v3 placed 2026-12-24, Place version 26.** Scripts in order: `05b-park-interim.lua`, `06`, `07`, `08`, `09`. Rows come from `place_kit_c2.py`. Shots: `shots-kit/`.

**Box:** x −208…176, z −152…592. It joins the slice in the west and the old farm in the east.

## Steps in the Meadow window

**Order in the window:** C finishes and says so, then G imports one test oak, then this chunk.

1. **`00-check.lua`.** The Place must be in Edit, with nothing unsaved from C or G. The script compares tags and parts with v19. It also re-measures how high terrain is drawn, because the owner has since switched on Expanded Terrain. Look at the slice again too: grass, water edges, colours. Note any difference.
2. **`00-park.lua`, dry run.** Read the keep and park lists. Correct names if something needed is about to be parked, then run it for real.
3. **`01-data.lua`, then `../terrain.lua`, dry run.** The script compares itself with 60 points worked out in Python. If the ground or water differs anywhere, it stops and writes nothing.
   *Done on 2026-12-24: tags and parts match v19, Expanded Terrain changes nothing, all 60 points match (worst 0.005), nothing written.*
4. **`../terrain.lua` for real.** Look at it from above and from the portal.
5. **`03-snap-walls-spawns.lua`.** Quest objects, Waystones, camp and spawns follow the new ground. It prints every old and new position.
5b. **`03b-slice-water.lua`** raises the slice's pool and stream from −1.4 to the designed 0.6, level with the new brook.
6. **`04-game-markers.lua`**, one game at a time and only when its props stand there: seven stones, the well, the spring mounds. Otherwise session I's code would show a prompt over empty ground. The same goes for `05-chests.lua`.
7. **Open the stream cleft** between the slice and the new brook, and check that the water joins.
8. **Play check:** arrive at the real portal, walk to the oak, all tags found, prompts within reach, quest areas and spawns alive, no way out of the walls.
9. **Save.** Report the version and moved positions. Never publish.

Terrain can't be undone reliably after a save. The way back is the Place version noted before step 2.

## What moves

- **Spawns:** Slime Green, West, East, North, Field and Rabbit Green move by 4 to 65 studs. New: Slime South, Rabbit Daisy.
- **Herbs:** three shift 10 to 19 studs, out of the new brook.
- **South wall:** from z 420 to z 588, between x −206 and 176.
- **Stays exactly in place on the map:** portal, arrival pads, camp, both Waystones, quest area, Slime Swarm sites, Slime King. Only their height follows the ground.

## Small games in this chunk (version 1.0)

Old Stone Circle, Wishing Well, Bubble Springs. Session I writes the code from `../../SMALL-GAMES.md`; until then the places stand as scenery with **no prompt**. The Lost Lamb is left out until B has a lamb that can walk.

## New Waystone for the data

| id | name | position | level |
|---|---|---|---|
| `ws_oak` | Oak Hill | (−160, about 2, −26) | 3–4 |

I'll confirm the final height after the build. The stone is placed only when the data entry exists.

## Props and small games (coordinator, 2026-12-24)
`10-props-import.lua` (templates), then `11-props-place.lua`: stone circle stones, Wishing Well, Bubble Springs, chests 1-5, landmarks. Old signpost and circle stones are parked in `ServerStorage.H_Chunk2Parked`. Saved in v28.
