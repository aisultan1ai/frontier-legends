# Chunk 1 of both zones: one model list

For G, from session K, 2026-12-23. **Sorted by what the player sees first.** It covers Forest chunk 1 (portal, Kael's Camp, Sunlit Glades) and Iron Hills chunk 1 (portal, Greta's Camp, the river). Counts come from the build data, so the list and the scripts match.

- **52 new models**, 92,150 triangles in all if each uses its full limit. All Blender, no credits.
- Front faces local -Z, pivot at ground centre, no photo textures. The name in the table is the name the script looks for in `ServerStorage.Assets.Environment`.
- **Shapes:** no crosses or X shapes, also from above: poles don't cross at the top, wheel spokes are uneven, braces run one way.
- The scripts already work without these models: each missing one becomes a marker, and running `pieces.lua` again puts it in.

**If time is short,** do group 1 and the two camps first. They decide the first minute in both zones.


## 1. First look from the portal

| Model | Size (studs) | Max triangles | Forest | Iron Hills | State | Notes |
|---|---|---|---|---|---|---|
| `GiantElder_Far` | 124 x 176 x 124 | 1,800 | 6 |  | new | **the first thing you see.** Six crowns glow above the wood, 1240-1440 studs away. Always loaded, so keep it light. Glow part named `ElderGlow` |
| `AnvilMountain` | 490 x 160 x 270 | 20,000 |  | 1 | new | 8 pieces; broad flat top, never a spike. Always loaded |
| `ForgeGate` | 46 x 58 x 18 | 6,500 |  | 1 | new | red glow behind the doors; opening 26 x 40 |
| `SmokeColumn` | 130 x 172 x 130 | 1,200 |  | 1 | new | broad, leans with the wind, orange from below; this is the landmark for the whole map |
| `Metalfall` | 18 x 112 x 8 | 1,800 |  | 1 | new | three strands and a splash bowl, glowing |
| `MetalRiver` | 16 x 2 x 24 | 600 |  | 22 | new | 4 shapes; crust plates over a glowing moving sheet |
| `ForgeCulvert` | 22 x 16 x 10 | 900 |  | 1 | new | arch where the river leaves the mountain |

## 2. First minute: portal and camp

| Model | Size (studs) | Max triangles | Forest | Iron Hills | State | Notes |
|---|---|---|---|---|---|---|
| `Portal_Forest` | as in the hub | 7,380 | 1 |  | ready, check the look | the way home |
| `Portal_Iron` | as in the hub | 7,308 |  | 1 | ready, check the look | the way home |
| `Waystone` | as today | as it is | 1 | 1 | ready, check the look | one per zone here |
| `KaelTent` | 18 x 12 x 16 | 1,200 | 1 |  | new | patched hides over bent poles, open front; poles never cross at the top |
| `GretaHut` | 20 x 15 x 16 | 2,200 |  | 1 | new | stone foot, timber walls, chimney with smoke |
| `Campfire` | 6 x 4 x 6 | 300 | 1 | 1 | ready, check the look | existing one if it fits the kit |
| `Cart` | as today | as it is | 1 | 1 | ready, check the look | the peddler's cart from the town kit |
| `HideRack` | 8 x 7 x 3 | 260 | 1 |  | new | wolf pelts drying |
| `OreCrates` | 8 x 5 x 6 | 260 |  | 1 | new | crates and a sack of ore |
| `LogSeat` | 8 x 2 x 2.5 | 80 | 2 | 2 | new | split log |
| `K_NPC_npc_hunter_kael` | character | as it is | 1 |  | ready, check the look | Kael, from Greenhaven's archive |
| `K_NPC_npc_miner_greta` | character | as it is |  | 1 | ready, check the look | Greta, from Greenhaven's archive |

## 3. Everywhere on the way: trees, rocks, cliffs

| Model | Size (studs) | Max triangles | Forest | Iron Hills | State | Notes |
|---|---|---|---|---|---|---|
| `OldOakA` | 28 x 46 x 28 | 1,800 |  |  | new | main tree of the deep wood; chunk 1 only shows its simple copies behind the hedge |
| `OldOakB` | 24 x 41 x 24 | 1,700 | 18 |  | new | second shape, leaning |
| `PineXL` | 16 x 50 x 16 | 1,500 |  | 3 | new | main tree of the pine side |
| `GiantElder` | 124 x 176 x 124 | 16,000 | 1 |  | new | in this chunk only as the Young Elder at 0.35 size; the full model carries the whole zone |
| `CliffMassIron` | 48 x 60 x 18 | 1,500 |  | 13 | new | 3 shapes, rust-red; the Ore Ledges wall behind camp |
| `CliffMass` | 44 x 46 x 16 | 1,400 | 1 |  | new | mossy block, 3 shapes |
| `CliffWall` | 17 x 20 x 6 | 700 | 19 |  | in G's nature kit | mossy colour set |
| `SlagA` | 6 x 3 x 6 | 120 |  | 2 | new | cooled slag plate |
| `SlagB` | 5 x 5 x 5 | 160 |  | 2 | new | slag lump with a glowing crack |
| `HerbVisual` | as today | as it is | 6 | 6 | ready, check the look | healing herb |
| `OakA` | as today | as it is | 3 |  | ready, check the look | tree to chop |
| `OreIron` | 6 x 5 x 5 | 260 |  | 3 | new | rust-red vein in grey stone |
| `OreSilver` | 6 x 5 x 5 | 260 |  | 3 | new | same rock, bright vein |
| `ZoneChest` | 5 x 4 x 4 | 500 | 7 | 3 | new | separate part named `Lid`; used 50 times in both zones |
| Oak, Birch, Fir (S, M, L), Boulder A-D | in the kit | in the kit | 215 | 140 | in G's nature kit | Iron Hills needs a cooler colour set |
| Simple copies: the same names with `_Far` | same outline | 320 | 117 | 77 | new | trees more than 45 studs from any path, and the belt behind the hedges |

## 4. The named places, in walking order

| Model | Size (studs) | Max triangles | Forest | Iron Hills | State | Notes |
|---|---|---|---|---|---|---|
| `BrokenCart` | 12 x 6 x 8 | 600 | 1 |  | in the Meadow list | three wheels; same model as the Meadow's |
| `RibbonTree` | 20 x 26 x 20 | 1,500 | 1 |  | new | old oak hung with coloured ribbons, some red |
| `DenRock` | 26 x 14 x 20 | 700 | 1 |  | new | two leaning rocks with a dark gap |
| `OldStoneBridge` | 18 x 14 x 44 | 1,800 | 1 |  | new | one arch, moss; deck 14 wide, collides |
| `MossMill` | 18 x 16 x 14 | 1,800 | 1 |  | new | small ruined mill, water wheel at the side; plain spokes, no cross |
| `BlindTower` | 12 x 18 x 12 | 1,100 | 1 |  | new | hunter's platform with a ramp |
| `BrushArch` | 10 x 8 x 6 | 400 | 1 |  | new | bent branches hiding a gap |
| `SaltLick` | 4 x 3 x 4 | 90 | 1 |  | new | pale stone on a stump |
| `HollowStump` | 9 x 7 x 9 | 400 | 1 |  | in the Meadow list | fox burrow below |
| `CarvedPost` | 3 x 10 x 3 | 220 | 1 |  | new | Kael's marks |
| `Kiln` | 10 x 9 x 10 | 400 | 3 |  | new | earth dome, one smokes |
| `LilyPads` | 8 x 1 x 8 | 160 | 3 |  | in the Meadow list |  |
| `LogSteps` | 8 x 6 x 14 | 300 | 1 |  | new | half logs set in the slope |
| `WardStone` | 3 x 8 x 2 | 200 | 5 |  | ready, check the look | Blender model from December |
| `Signpost` | 5 x 12 x 2 | 260 |  | 1 | in the Meadow list | boards at different heights, never a cross |
| `OreLift` | 16 x 66 x 16 | 2,800 |  | 1 | new | stands still in 1.0 |
| `LiftStair` | 10 x 56 x 24 | 1,400 |  | 1 | new | timber stair up the cliff; the way up in chunk 2 |
| `CaveMouthTimber` | 26 x 22 x 12 | 1,100 |  | 1 | new | boarded until the cave chunk |
| `RailTrack` | 18 x 1 x 6 | 180 |  | 4 | new | straight piece |
| `OreCart` | 7 x 5 x 5 | 420 |  | 1 | new | loaded |
| `RailBuffer` | 6 x 4 x 3 | 120 |  | 1 | new |  |
| `RailWagon` | 14 x 8 x 7 | 700 |  | 3 | new | under moss |
| `CoalHeap` | 14 x 7 x 12 | 200 |  | 1 | new |  |
| `SteamDigger` | 26 x 20 x 14 | 2,200 |  | 1 | new | rusted, arm over the road |
| `FlumePiece` | 4 x 7 x 30 | 260 |  | 8 | new | timber trough on single slanted legs |
| `BoardedAdit` | 12 x 12 x 6 | 350 |  | 1 | new | one board missing |
| `Weighbridge` | 16 x 8 x 10 | 700 |  | 1 | new |  |
| `Cairn` | 5 x 7 x 5 | 160 |  | 1 | new | stacked stones |
| `Jetty` | 8 x 5 x 22 | 500 |  | 1 | new |  |
| `LogBridge` | 5 x 5 x 40 | 400 |  | 1 | new | one huge pine, flattened on top; collides |
| `SunkenBoat` | 7 x 4 x 16 | 450 |  | 1 | new | half full of water |

## 5. Edges and temporary seams

| Model | Size (studs) | Max triangles | Forest | Iron Hills | State | Notes |
|---|---|---|---|---|---|---|
| `EdgeTrunks` | 55 x 70 x 20 | 1,500 | 22 |  | new | wall of old trunks, 2 shapes; the outer edge south and west |
| `ThornWall` | as today | as it is | 77 | 50 | ready, check the look | hedge along the sides where later chunks begin; goes away with them |
| `Watchtower` | 20 x 44 x 20 | 3,000 |  | 1 | shared with the Meadow | seen on the ledge; one model, two colour sets |
| `ChainBridge` | 222 x 30 x 14 | 5,200 |  | 1 | new | seen from afar, can wait for chunk 5 |
| `GrandfatherPine` | 34 x 80 x 34 | 3,200 |  | 1 | new | seen over the vale, can wait for chunk 4 |
