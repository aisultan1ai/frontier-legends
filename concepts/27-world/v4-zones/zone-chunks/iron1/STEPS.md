# Iron Hills chunk 1: portal, Greta's Camp, the river

Prepared offline by session K, 2026-12-23. **Not run in Studio yet.** Every script ran start to finish in an offline test bench. Preview: `preview.png`.

**Box:** x -80 to 704, z 176 to 704, 784 x 528 studs. South and east are the real edges of the zone; north and west are temporary. The north side is mostly the Ore Ledges cliff.

**In it:** 22 places, 4 boar packs (level 7-8), 3 chests (numbers 1-3), 4 resource spots with 12 nodes, `ws_cave`, `area_mine_rails`, `area_cave_entrance`.

**The moment:** you step out of the portal, and a thread of fire runs down a white mountain, 1,000 studs away.

## Steps in the Iron Hills window

All shared scripts are in `zone-chunks/`; the data files are in this folder. Each script says what it did in its return value.

1. **By hand first.** Note the Place version. Insert the Assets Package as `ServerStorage.Assets`. Copy the dressed Greta from Greenhaven's archive (`Archive_OldHubZones`, Camps) into `ServerStorage` and name it `K_NPC_npc_miner_greta`.
2. **Load data:** `02-data.lua`, `03-far-data.lua`, `05-map-data.lua`, `06-pieces-data.lua`. They only fill memory. Load them again after a Studio restart.
3. **`00-check.lua`.** Every line must say `ok`. A line with `STOP` ends the build until it is solved. `LOOK` means something is already there: look before going on. If the Place holds an old baseplate or test parts, move them to ServerStorage, never delete.
4. **`01-materials.lua`.** Sets the zone's ground tones.
5. **`far.lua`, dry run, then for real** (`DRY = false`). The rough ground of the whole zone, so the first view has a horizon. Only before the first chunk; it refuses afterwards.
6. **`terrain.lua`, dry run, then for real.** It compares itself with 66 points worked out in Python and writes nothing if one differs. Look from above and from the portal.
7. **`light-iron.lua`.** Light and air. Old values are kept in `ServerStorage.K_OldLighting`.
8. **`map.lua`.** Portal, arrival pads, camp, Waystone, quest areas, spawns, resources, walls, hedge, games, chests. It lists what is missing. Nothing gets a prompt without its visible model.
9. **`pieces.lua`.** Trees, rocks, cliffs, props and the far wonder. Missing models become markers in `ServerStorage.K_Markers`; run it again when G delivers.
10. **`verify.lua`.** Must say `ALL GOOD`.
11. **Play check:** arrive at the portal; forge gate, smoke and the river of metal must be visible; walk every path without jumping; try the hedge and the outer edge in ten places; prompts within reach; monsters alive.
12. **Save.** Report the version. Never publish.

Terrain can't be undone reliably after a save. The way back is the version noted in step 1.

## Good to know

- **The fire is a set of models** (mountain, gate, river of metal, Metalfall, smoke), always loaded, standing on the rough far ground. Without them the first view is only a grey step, so this chunk is not worth showing before group 1 of `CHUNK1-MODELS.md` is there.
- **Quests:** the boar quest at the rails works. `main_deep_veins` can't be finished yet, because its ore and the Crystal Hall come with the cave chunk. Don't open the zone to players with chunk 1 alone.
- **The cave door is boarded** and the Ore Lift stands still. No prompt on either.
- **Temporary sides:** a thorn hedge along the west and the low part of the north side, with the invisible wall behind it. They go with the next chunks: `Map.Walls.iron1.Phase_N`, `Phase_W` and `Map.SeamHedge.iron1`.
- **`ws_cave`** already exists in the data. No new entry needed.
