# Forest chunk 1: portal, Kael's Camp, Sunlit Glades

Prepared offline by session K, 2026-12-23. **Not run in Studio yet.** Every script ran start to finish in an offline test bench. Preview: `preview.png`.

**Box:** x -752 to -128, z 208 to 752, 624 x 544 studs. South and west are the real edges of the zone; north and east are temporary.

**In it:** 21 places, 5 wolf packs (level 4-6), 7 chests (numbers 1-7), one small game (Broken Cart), 3 herb or wood spots with 9 nodes, `ws_forest`, `area_forest_edge`, `area_ward_south`.

**The moment:** you step out of the portal, and six glowing crowns stand above the wood, more than 1,200 studs away.

## Steps in the Whispering Forest window

All shared scripts are in `zone-chunks/`; the data files are in this folder. Each script says what it did in its return value.

1. **By hand first.** Note the Place version. Insert the Assets Package as `ServerStorage.Assets`. Copy the dressed Kael from Greenhaven's archive (`Archive_OldHubZones`, Camps) into `ServerStorage` and name it `K_NPC_npc_hunter_kael`.
2. **Load data:** `02-data.lua`, `03-far-data.lua`, `05-map-data.lua`, `06-pieces-data.lua`. They only fill memory. Load them again after a Studio restart.
3. **`00-check.lua`.** Every line must say `ok`. A line with `STOP` ends the build until it is solved. `LOOK` means something is already there: look before going on. If the Place holds an old baseplate or test parts, move them to ServerStorage, never delete.
4. **`01-materials.lua`.** Sets the zone's ground tones.
5. **`far.lua`, dry run, then for real** (`DRY = false`). The rough ground of the whole zone, so the first view has a horizon. Only before the first chunk; it refuses afterwards.
6. **`terrain.lua`, dry run, then for real.** It compares itself with 66 points worked out in Python and writes nothing if one differs. Look from above and from the portal.
7. **`light-forest.lua`.** Light and air. Old values are kept in `ServerStorage.K_OldLighting`.
8. **`map.lua`.** Portal, arrival pads, camp, Waystone, quest areas, spawns, resources, walls, hedge, games, chests. It lists what is missing. Nothing gets a prompt without its visible model.
9. **`pieces.lua`.** Trees, rocks, cliffs, props and the far wonder. Missing models become markers in `ServerStorage.K_Markers`; run it again when G delivers.
10. **`verify.lua`.** Must say `ALL GOOD`.
11. **Play check:** arrive at the portal; the six Elder crowns must be visible over the trees; walk every path without jumping; try the hedge and the outer edge in ten places; prompts within reach; monsters alive.
12. **Save.** Report the version. Never publish.

Terrain can't be undone reliably after a save. The way back is the version noted in step 1.

## Good to know

- **The Elders** are far copies in this chunk (`GiantElder_Far`, always loaded). The full models come with chunk 2 and the Elder Shelf.
- **Old Stone Bridge:** until the model is there, the brook is shallow under the road, so the way stays open.
- **Temporary sides:** a thorn hedge stands along the whole north and east side, with the invisible wall behind it. Both go when the next chunks come: delete `Map.Walls.forest1.Phase_N` and `Phase_E`, and `Map.SeamHedge.forest1`.
- **`area_forest_deep`** (live thornback quest) is not in this chunk; it comes with the Boar Hollows. Don't open the Forest to players with chunk 1 alone while that quest still points here.
- **`ws_forest`** already exists in the data. No new entry needed.
