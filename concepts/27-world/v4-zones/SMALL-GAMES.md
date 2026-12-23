# Meadow Fields: eight small games and events for 1.0

Brief from session H (map) to session I (code), 2026-12-23. Positions are from the approved plan (`meadow_v4_layout.json`). Heights are the plan's; the marker in the Place is always the truth.

**The rule:** no prompt may appear that does nothing. Until a game's code is in, its place is plain scenery.

## Markers (accepted by session I, 2026-12-23)

- Each game is a Folder `workspace.Map.Games.<GameId>`.
- **Root:** an invisible anchored part `Root`, tag `MiniGame`, attributes `GameId` (string) and `Radius` (studs, the play area). No collision, no touch, no query.
- **Other points:** invisible parts in the same folder, with the names below. H places them and the scenery; code finds them by name and never needs fixed coordinates.
- **Code makes the prompts, glow, sounds and rewards.** H never places a ProximityPrompt.
- StreamingEnabled is on, so clients must wait for these folders. The server always has them.

I checked `src`: the tag `MiniGame` and the folder name `Games` are not used today.

## The games

| Chunk | GameId | Place | Position x, y, z | Radius |
|---|---|---|---|---|
| 2 | `stone_circle` | Old Stone Circle | 112, 0, 302 | 16 |
| 2 | `wishing_well` | Wishing Well | −102, 6, 344 | 8 |
| 2 | `bubble_springs` | Bubble Springs | 6, 0, −62 | 22 |
| later | `lost_lamb` | Lost Lamb | −118, 3, 236 | 14 |
| 4 | `frog_choir` | Frog Choir | −228, 2, 392 | 14 |
| 5 | `flour_chute` | Flour Chute | 190, 31, −210 (top) | 10 |
| 5 | `raided_stores` | Raided Stores | −118, 34, −304 | 26 |
| 7 | `signal_fire` | Signal Fire | 420, 74, −524 | 10 |

### Chunk 2: needed first

**Old Stone Circle.** Seven stones, each hums a note; play them from low to high for a chest.
- Points: `Stone_1` to `Stone_7`, attribute `Note` 1–7 (1 = lowest), each at the stone's inner face, and `Chest` in the middle. The chest is a prop of about 3 × 2.5 × 2 that only glows; loot goes straight to the bag.
- Stones are 4 × 10 × 3 and stand 12 from the centre. The gaps are where the four paths come in. The order of notes round the ring is mixed on purpose.
- Slimes roam 66 studs away and rabbits 64, so fights should not spill in.

**Wishing Well.** Drop a coin for a small blessing that lasts ten minutes.
- Points: `Root` stands at the rim, 3.5 above the ground; `Water` inside the well, for the splash.
- The well is about 8 × 9 × 8. It stands just outside the camp's safe zone.
- Price, blessing and cooldown are yours and the coordinator's to decide. Paid with in-game gold only.

**Bubble Springs.** Step on a spring as it swells and it throws you high.
- Points: `Spring_1` to `Spring_4`, attribute `Size` (radius 5, 4, 4, 4). They lie at (6, −62), (−6, −50), (20, −52) and (14, −74), in shallow round basins.
- Open sky above, soft flat grass around. No monsters within 75 studs.
- Markers lie on the basin floor. Keep 40 studs of open air above them: no tree crowns. Checked by session I in the code: no fall damage, and the speed check ignores upward launches.

### Waits for an animation

**Lost Lamb.** Walk a lamb back to the camp. The coordinator leaves this out until B has a walking lamb: no lamb, no prompt.
- Points for later: `Start_1` to `Start_3` around (−118, 236), `Goal` at the camp (−48, 314), about 105 studs away with one path all the way.
- Rabbits live 51 studs away; there are no wolves near. If the game needs wolves, they must come with the event.

### Later chunks

**Frog Choir.** Five frogs, five notes; repeat their song.
- Points: `Frog_1` to `Frog_5`, on lily pads 6 from the centre of a small pond (radius 9). The player stands on the bank.

**Flour Chute.** Slide from the ridge down to the meadow.
- Points: `Top` (190, 31, −210), `Bottom` (194, 4, −88), and `Path_1`… on the chute's surface, one about every 10 studs with no gaps. About 125 studs long, 27 down, 8 wide inside.

**Raided Stores.** Wolves raid the mill store; hold the door for a minute.
- Session I builds it as a door-holding event with its own timer, not as a zone event. (An earlier version of this brief said the zone-event system already runs. It does not: today it is data only.)
- Points if you need more: `Door`, `WolfFrom_1` to `WolfFrom_3`, 40 studs out.
- No packs live within 75 studs, so the usual awake limit (about 15) leaves room for waves of 4–6 wolves.

**Signal Fire.** Light it and the town answers with a horn.
- Points: `Fire`, `Horn` (sound comes from the south, towards Greenhaven).
- Wolves live 59 studs away. It is the highest open spot in the zone, so the fire should be visible from far.

## World chests

One folder `Map.Games.meadow_chests` with one `Root` (tag `MiniGame`, `GameId = "meadow_chests"`) and a marker `Chest_<number>` beside each chest prop. Each opens once a day per player.

- **Numbers never change and are never reused.** They are the key in each player's day list. New chests go at the end.
- Positions may still shift a few studs when a place is built. The marker is the truth.
- The prop is about 3 × 2.5 × 2 with a separate part `Lid`, hinged on its back edge (local +Z).

| No. | Place | x, z | Chunk |
|---|---|---|---|
| 1 | Hollow Stump | 52, 189 | 2 |
| 2 | Sunken Ruinlet | 77, 10 | 2 |
| 3 | Drowned Cart | 122, -48 | 2 |
| 4 | Old Border Wall | 34, 565 | 2 |
| 5 | Picnic Oak | 127, 525 | 2 |
| 6 | Oak Falls | -308, -81 | 1 |
| 7 | Oak Hollow | -344, -112 | 1 |
| 8 | Grumpy Scarecrow | 238, 208 | 3 |
| 9 | Rabbit Warren | 472, 304 | 3 |
| 10 | Fox Tracks | 559, 162 | 3 |
| 11 | Sunflower Maze | 500, 479 | 3 |
| 12 | Broken Wagon | 493, 43 | 3 |
| 13 | Willow Isle | -389, 348 | 4 |
| 14 | Otter Cave | -476, 196 | 4 |
| 15 | Sunken Boat | -324, 443 | 4 |
| 16 | Night Camp | -295, 543 | 4 |
| 17 | Smuggler's Grain | 225, -421 | 5 |
| 18 | Lightning Pine | -32, -400 | 5 |
| 19 | Giant's Chair | 160, -543 | 5 |
| 20 | Old Quarry | -522, -428 | 6 |
| 21 | Echo Pit | -401, -464 | 6 |
| 22 | Sleeping Boulder | -249, -295 | 6 |
| 23 | Wayfarer's Cairn | -552, -542 | 6 |
| 24 | Fallen Acorn | -398, -203 | 6 |
| 25 | Eagle's Nest | 559, -505 | 7 |
| 26 | Wind Cave | 356, -162 | 7 |
| 27 | Fallen Captain | 513, -420 | 7 |
| 28 | Rockfall | 565, -116 | 7 |

Chests 6 and 7 belong to the benchmark slice: behind the falls and inside the oak's hollow. Their exact spots are set when G's models stand there.

## Settled with session I

- Code finds points by name; an attribute `Role` set by hand would override the name.
- Every point is anchored. `Root` sits directly in the game's folder.
- **Markers never go inside a Model.** The code treats anything inside a Model as scenery.
- **Props stay close to their marker:** a glow outlines the nearest visible prop within 8 studs, so each stone, frog or chest must be within 8 studs of its own marker and nearer to it than to any other.
- Raided Stores: `WolfFrom_n` is optional. Without it, wolves come from a ring 40 studs from `Door`.
- **A marker is placed only together with its prop,** so no prompt can float over empty ground.
- No lamb model in the assets means no Lost Lamb game and no prompt.
- Their side is described in `docs/dev-notes/sessions/I-activities.md`, section 2.
