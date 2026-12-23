# Iron Hills v4: the forge under the snow

Session K, 2026-12-23. 1400 x 1400 studs and caves, levels 7-13. **Paper only: nothing is built, and nothing has been measured in Studio or on a phone.**

- Top view: `ironhills_v4_top.png`; caves: `ironhills_v4_caves.png` (each with `-phone.jpg` and `.svg`)
- Data: `ironhills_v4_layout.json`, heights in `ironhills_v4_height.npy`
- Generator: `ironhills_v4.py`. Change numbers there and rerun it; don't edit the JSON or this file by hand (this text lives in the `.template.md`).

## 1. The zone in short

You arrive by a river in green foothills. Ahead stands a broad white mountain with a red gate in its side. A thread of liquid metal runs out of it, crosses the snow, drops down a cliff and goes dark in a black gorge.

- **Kept from v3:** three tiers, the serpentine road, Greta's camp and lift, Brann's watchtower, the caves that tie the tiers together, the spider's nest reached through the caves, the frozen waterfall and the mana grotto.
- **Changed:** the "Iron Spire" is gone, because spires are not allowed. The landmark is now a flat, broad mountain. The gorge is the heart of the map, and the caves open on both of its walls.
- **New:** the forge with a boss, the river of metal, three riding loops, 124 named places.

## 2. Heights

| Level | y | Where |
|---|---|---|
| River and vale | 8 | Greta's River, Pine Vale, mouth of the gorge |
| Gorge floor | 8-22 | walls 40-54 high on both sides |
| Ledges | 62 | East and West Ledges, 54 above the vale |
| Snow | 132 | Snow Pass, 70 above the ledges |
| Mountain top | 288 | Anvil Mountain, not walkable |
| Caves | 0-132 | from Glow Lake up to the Ice Cave Mouth |

## 3. The wonder: the forge and the river of metal

- **Forge Gate:** 58 high, set in the south face at y 132, red light behind it. It faces the portal.
- **River of metal:** leaves the mountain through a culvert beside the gate, crosses 90 studs of snow, drops 110 studs as the **Metalfall**, runs 310 studs along the gorge and ends in the black Slag Field. Steam rises where it meets ice.
- **See it from everywhere:** by the paper sight check, gate or metal is visible from the portal, from about three quarters of route length and about three quarters of all walkable ground. The north snow behind the mountain can't see it; there the smoke column takes over: it stands 172 studs above the mountain, leans with the wind and glows orange from below.
- **Touch it:** ride over it on the Slab Bridge (snow both sides) and the Chain Bridge (40 studs above), stand under the Metalfall, walk the Slag Field, look out of the Slag Gallery.
- **It burns:** touching the metal hurts and throws you to the bank. It never kills in one hit.
- **Inside:** Forge Hall, floor y 118, roof about y 205, arena r 46. Channels of metal in the floor, a giant anvil, three snow chutes in the roof (three, so nothing in the hall forms an X from above).

## 4. Places: 124 in all

7 large (their own set piece), 35 medium (10-30 pieces), 82 small (3-12 pieces, mostly from kits). Numbers match the top view.

### A. Greta's River, level 7-8

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 1 | Portal to Greenhaven | portal | 585, 9, 605 | Arrive. A line of fire runs down the white mountain ahead. |
| 2 | Greta's Camp | camp or safe stop | 430, 9, 432 | Talk to Greta, sell ore, buy potions, warm up at the fire. |
| 3 | ws_cave | Waystone | 492, 7, 462 | Attune: respawn and fast travel. |
| 4 | Ore Lift | landmark | 400, 9, 292 | Climb the timber stair beside the ore lift, 54 studs up the cliff. |
| 5 | Old Mine Rails | quest place | 262, 8, 372 | Drive the boars off the cart rails (main quest, 4 boars). |
| 6 | Runaway Cart | landmark | 338, 8, 352 | A loaded cart rests against the buffers at the end of the rails. |
| 7 | Lower Cave Mouth | quest place | 236, 8, 248 | Enter the Iron Caves by the timber door (main quest). |
| 8 | Ore Wash | resource spot | 356, 8, 585 | Silver grains glint in the shallows. |
| 9 | Anglers' Jetty | viewpoint | 205, 6, 612 | A jetty and a bench over the slow river. |
| 10 | Greeting Cairn | viewpoint | 596, 20, 505 | First full view: camp, lift, fire river, forge gate. |
| 11 | Boarded Adit | secret | 560, 8, 262 | Behind broken boards: a short dig with a chest. |
| 12 | Log Bridge | landmark | 86, 10, 520 | Balance over the river on one huge pine, or wade below. |
| 13 | Broken Weighbridge | ruin or old work | 178, 11, 452 | A rusty weighbridge; the clerk left a chest behind. |
| 14 | Warm Stones | landmark | 45, 6, 352 | The ground gets warm and black here. Steam hides the gorge. |
| 15 | Sleeping Wagons | resource spot | 500, 8, 340 | Three rail wagons under moss; one still holds iron ore. |
| 16 | Crooked Signpost | landmark | 320, 7, 482 | Four arms, and one points the wrong way. |
| 17 | River Meadow | resource spot | 40, 8, 440 | Pick herbs in the only flower field of the hills. |
| 18 | Coal Tip | landmark | 572, 14, 350 | A black coal heap by the road. |
| 19 | Rust Digger | ruin or old work | 640, 29, 285 | A rusted steam digger, its arm frozen over the road. |
| 20 | Timber Flume | landmark | 642, 10, 392 | A long timber flume runs down to the portal. |
| 21 | Drowned Boat | secret | 86, 8, 574 | A sunken boat in the river bend, with a chest in the hull. |

### B. Pine Vale, level 8-9

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 22 | Trout Stones | resource spot | -30, 5, 560 | Herbs between flat stones in the river. |
| 23 | Log Stacks | landmark | -290, 7, 478 | Pine logs stacked as high as a house. |
| 24 | Blue Seep | landmark | -424, 22, 246 | Melt water runs down the cliff in thin blue threads. |
| 25 | Vale Switchback | landmark | -318, 38, 234 | The road climbs a cut in the cliff; ice glints between the stones. |
| 26 | Cracked Cliff | secret | -140, 9, 262 | Squeeze through a warm crack in the wall to a miner's chest. |
| 27 | Trapper's Lodge | camp or safe stop | -430, 9, 482 | The trapper's fire: sell loot, buy potions, rest. |
| 28 | ws_pines | Waystone | -492, 9, 535 | Attune: respawn and fast travel. |
| 29 | Hot Spring | mini event | -588, 10, 418 | Small game: toss a coin into the warm pool for a small blessing. |
| 30 | Frozen Waterfall | landmark | -562, 9, 212 | A 54-stud curtain of blue ice. |
| 31 | Mana Grotto | resource spot | -620, 7, 214 | Slip behind the ice into a room of blue mana crystals. |
| 32 | Old Trapline | secret | -330, 10, 588 | Old rusty traps between the pines, and a trapper's chest. |
| 33 | Sawpit | landmark | -250, 8, 508 | Pine logs over a deep pit, with a bench beside it. |
| 34 | Ice Pond | secret | -610, 8, 606 | Thin ice, clear as glass. A chest stands on the islet. |
| 35 | Pine Vale Ford | landmark | -166, 10, 442 | Ride through the river; the pines close behind you. |
| 36 | Sled Run End | landmark | -262, 7, 322 | The snow bank at the end of the sled run. |
| 37 | Grandfather Pine | landmark | -566, 8, 372 | The oldest pine, 80 tall, with pegs up to an eagle's nest. |
| 38 | Snowed-in Tent | ruin or old work | -158, 8, 610 | A snowed-in tent; the owner's chest is still there. |
| 39 | Charcoal Hut | landmark | -92, 10, 380 | Coal sacks behind a round hut. |
| 40 | Howling Rock | mini event | -405, 9, 610 | Small game: boars charge the fur store. Hold it for a minute. |

### C. Ore Ledges, level 9-11

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 41 | Wind Gap | viewpoint | 385, 87, -152 | The serpentine passes a notch: wind pushes, the valley opens. |
| 42 | Tally Wall | ruin or old work | 322, 62, 52 | Miners counted the days on this wall. One is missing. |
| 43 | Chain Bridge, east | landmark | 98, 62, -2 | A great winch stands at the east end of the bridge. |
| 44 | Ore Ledges | resource spot | 520, 62, 60 | Rust-red steps full of iron ore. |
| 45 | Old Watchtower | camp or safe stop | 538, 62, -72 | Scout Brann's fire. Take his quests, climb the tower. |
| 46 | Tower Top | mini event | 560, 100, -80 | Small game: light the signal fire; the pass answers. Best view of the zone. |
| 47 | ws_watchtower | Waystone | 440, 62, -80 | Attune: respawn and fast travel. |
| 48 | Lift Top Station | quest place | 392, 62, 198 | The wheel house at the top of the lift looks over camp. |
| 49 | Ore Vein Rush | mini event | 330, 62, 100 | Zone event: a rich vein opens and everyone digs. |
| 50 | Ore Chute | landmark | 612, 61, 132 | An old ore chute drops to the lower road. |
| 51 | Miner's Rest | ruin or old work | 200, 62, 128 | Bunks, a stove and a card game never finished, over a chest. |
| 52 | Crane Deck | viewpoint | 118, 62, 78 | Lean over the edge: the hot river glows 50 studs below. |
| 53 | Echo Quarry | resource spot | 262, 42, -36 | A deep round quarry with iron in its walls. |
| 54 | Powder Shed | landmark | 318, 62, -108 | A powder shed with a big red warning on the door. |
| 55 | Old Toll House | ruin or old work | 166, 63, -112 | A stone toll bar, open. The toll was one iron ore. |
| 56 | The Smith's Boots | ruin or old work | 652, 62, -20 | Two stone boots, each big as a hut. Where is the rest? |
| 57 | Silver Pocket | resource spot | 655, 62, -150 | A silver vein on a narrow ledge over the drop. |
| 58 | Goat Steps | landmark | 668, 44, 228 | Narrow steps where goats jump the switchbacks. |
| 59 | Pass Lookout | viewpoint | 346, 134, -208 | The whole zone below you; Greenhaven's gate lights in the east. |

### D. West Ledges, level 9-11

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 60 | Sled Hut | mini event | -222, 53, 206 | Small game: take a sled down the groove into the vale. |
| 61 | Chain House | mini event | -160, 62, 30 | Small game: five chains hang in the house. Pull them low to high. |
| 62 | Salt Lick | landmark | -560, 62, -40 | Goats come here for salt; shed horns lie in the grass. |
| 63 | Web Vent | secret | -312, 61, -182 | Silk streams out of a crack above the spider caves. |
| 64 | Ice Stair | landmark | -590, 92, -178 | The road climbs 70 studs between walls of blue ice. |
| 65 | ws_gorge | Waystone | -262, 62, 62 | Attune: respawn and fast travel. |
| 66 | Chain Bridge, west | landmark | -112, 58, -76 | Ride a chain bridge 40 studs above the river of metal. |
| 67 | Middle Cave Mouth | quest place | -338, 62, -52 | The caves come out here, high above the vale. |
| 68 | Icicle Gallery | landmark | -500, 61, 58 | Run under rows of hanging ice. |
| 69 | Wind Harp | mini event | -190, 62, -150 | Small game: the wind plays four strings. Repeat the tune. |
| 70 | Frozen Cart | ruin or old work | -412, 62, 128 | A cart frozen into the ledge, its chest still dry. |
| 71 | Hermit's Shelf | camp or safe stop | -640, 62, 60 | A hermit sells potions and rests by a small fire. |
| 72 | Silver Vein | resource spot | -492, 62, -112 | Three silver veins in blue rock, goats on guard. |
| 73 | Ice Bridge | landmark | -300, 62, 122 | A natural arch of ice over a crack in the ledge. |
| 74 | Vale Seat | viewpoint | -338, 62, 172 | Sit on the edge; Pine Vale is a dark sea 54 studs below. |
| 75 | Eagle Ledge | secret | -648, 62, -92 | A nest behind a rock fin; a chest lies under it. |
| 76 | Cracked Water Pipe | landmark | -196, 62, 40 | A cracked water pipe blows steam over the gorge. |

### E. Hot Gorge and Iron Caves, level 8-12

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 77 | Slag Field | landmark | 22, 9, 188 | Black glassy crust with orange cracks, warm underfoot. |
| 78 | Slag Pool | landmark | -34, 10, 128 | The river of metal ends here and turns black. |
| 79 | East Cave Door | landmark | 60, 9, 34 | A stone door in the gorge wall, out of the heat. |
| 80 | West Cave Door | landmark | -86, 7, -8 | Cross the river on cold slabs to the western caves. |
| 81 | Foot of the Metalfall | viewpoint | 6, 22, -160 | Stand below a 110-stud fall of liquid metal. |
| 82 | Crystal Tunnels | resource spot (cave) | 176, 4, 172 | Mine six iron seams by crystal light; first spiders. |
| 83 | Crystal Hall | quest place (cave) | 128, 2, 96 | The deep hall of two quests: mine, fight, look up. |
| 84 | Glow Lake | resource spot (cave) | 236, 0, 62 | Black water that glows, mana crystals on the shore. |
| 85 | Drowned Shaft | ruin or old work (cave) | 262, 6, 160 | A half-drowned shaft with a miners' chest on a ledge. |
| 86 | Slag Gallery | viewpoint (cave) | 118, 34, -66 | Stone windows open on the river of metal. |
| 87 | ws_bunkhouse | Waystone (cave) | -128, 24, -10 | Attune: the only stone inside the caves. |
| 88 | Miners' Bunkhouse | camp or safe stop (cave) | -164, 34, -26 | Lamps still burn. Safe room before the spider caves. |
| 89 | Bottomless Well | secret (cave) | -238, 30, 6 | Trust the ledge below the rim: a chest stands on it. |
| 90 | Web Shaft | landmark (cave) | -318, 36, -160 | Climb between webs as thick as rope. |
| 91 | Ancient Spider's Nest | boss or elite (cave) | -430, 96, -330 | Ancient Spider, level 10 elite; spiderlings at two thirds and one third. |
| 92 | Cooling Tunnels | ruin or old work (cave) | -268, 104, -396 | Racks of cold blades; slaglings crawl out of the grates. |

### F. Snow Pass, level 11-13

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 93 | Ice Curtain | landmark | 208, 120, -185 | Icicles as long as spears hang over the road. |
| 94 | Frozen Gatehouse | ruin or old work | 300, 132, -262 | An old customs gate with a frozen wheel. |
| 95 | Snow Door | landmark | -390, 132, -276 | Step between two ice blocks and the gate glows ahead. |
| 96 | Ice Cutters' Yard | landmark | -500, 132, -286 | Blocks of clear ice, cut and stacked. |
| 97 | Snow Cornice | viewpoint | 512, 132, -494 | Stand on a snow overhang above the slope. |
| 98 | Locked Cabin | ruin or old work | -628, 132, -618 | A lonely cabin with a bed and a chest. |
| 99 | Slide Hollow | landmark | 385, 132, -634 | A round bowl of ice under the north wall. |
| 100 | ws_ice_cave | Waystone | -512, 132, -446 | Attune: stone for the west snow and the spider's nest. |
| 101 | ws_hills_pass | Waystone | 312, 132, -312 | Attune: respawn and fast travel. |
| 102 | Pass Outpost | camp or safe stop | 462, 132, -338 | Rangers, a fire, potions and a sign for the Snow Loop. |
| 103 | Avalanche Slope | mini event | 430, 132, -520 | Zone event: snow slides down, and wolves come with it. |
| 104 | Buried Caravan | mini event | 575, 132, -560 | Small game: guard the dig while frost wolves close in. |
| 105 | Frozen Banners | ruin or old work | 600, 132, -330 | Stiff old flags mark a lost battle. |
| 106 | Blue Arch | landmark | -585, 132, -318 | Ride through an arch of blue ice. |
| 107 | Ice Cave Mouth | landmark | -560, 132, -470 | A frozen throat that leads down to the spider's nest. |
| 108 | Frozen Lake | secret | -398, 131, -560 | Walk out over clear ice to a chest frozen in the middle. |
| 109 | Bellows Shaft | landmark | 12, 134, -592 | Warm air roars out of the mountain: the back door of the forge. |
| 110 | Climbers' Cairn | secret | 236, 132, -626 | Ribbons lead from the cairn to a climbers' chest. |
| 111 | Steam Vents | mini event | -196, 132, -262 | Small game: stand on a vent as it swells and fly. |
| 112 | Warm Crack | secret | 262, 132, -432 | Snow melts round a crack in the mountain; a chest is inside. |
| 113 | White Den | ruin or old work | -300, 132, -470 | Frost wolves sleep in a broken snow hut, on top of a chest. |
| 114 | Snow Sentinel | ruin or old work | 150, 132, -630 | A stone head buried to the eyes. The boots were his. |
| 115 | Snow Fort | landmark | 590, 131, -455 | A snow fort with walls to climb. |
| 116 | Glass Pines | landmark | -480, 131, -625 | Pines cased in ice ring in the wind. |
| 117 | Mammoth Bones | ruin or old work | -180, 132, -622 | Walk through a rib cage as long as a street. |

### G. The Old Forge, level 12-13

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 118 | Forge Gate | landmark | 48, 132, -286 | A stone gate 58 studs high with a red glow behind it. |
| 119 | Quench Court | ruin or old work | 84, 132, -252 | Giant tongs and a cracked anvil. Carvings show how he was made. |
| 120 | Slab Bridge | viewpoint | -31, 135, -246 | Snow on both sides, liquid metal rushing under your feet. |
| 121 | ws_forge | Waystone | 142, 132, -278 | Attune: the last stone before the forge boss. |
| 122 | Forge Hall | boss or elite (cave) | 0, 118, -414 | Boss: the Forgekeeper, level 13. Drop snow on him to crack him. |
| 123 | Mould Room | secret (cave) | 116, 118, -444 | A room of sword moulds and a smith's chest. |
| 124 | Great Bellows | landmark (cave) | 10, 130, -510 | Bellows as big as a house breathe warm air down the shaft. |

**In 1.0** (coordinator, 2026-12-23): 52 scenery to look at, 18 with a chest, 11 gathering spots, 11 viewpoints, 8 Waystones, 8 small games, 6 camps, 5 quest places, 2 zone events, 2 boss or elite places, 1 portal. No prompt may appear that does nothing.

**Small games.** All use session I's existing kinds, so they need map points and data, not new code. Points and data are in `small_games` in the JSON and in `SMALL-GAMES-FOREST-IRON.md`.

| Game | Kind | Where | Root x, y, z | What happens |
| --- | --- | --- | --- | --- |
| `hills_chain_song` | Sequence | 61. Chain House | -160, 62.1, 30 | Small game: five chains hang in the house. Pull them low to high. |
| `hills_wind_harp` | Sequence | 69. Wind Harp | -190, 62, -150 | Small game: the wind plays four strings. Repeat the tune. |
| `hills_steam_vents` | Launcher | 111. Steam Vents | -196, 132.3, -262 | Small game: stand on a vent as it swells and fly. |
| `hills_sled_run` | Slide | 60. Sled Hut | -222, 53, 206 | Small game: take a sled down the groove into the vale. |
| `hills_howling_rock` | Defend | 40. Howling Rock | -405, 8.9, 610 | Small game: boars charge the fur store. Hold it for a minute. |
| `hills_buried_caravan` | Defend | 104. Buried Caravan | 575, 131.5, -560 | Small game: guard the dig while frost wolves close in. |
| `hills_tower_fire` | Beacon | 46. Tower Top | 560, 100, -80 | Small game: light the signal fire; the pass answers. Best view of the zone. |
| `hills_hot_spring` | Offering | 29. Hot Spring | -573, 9.6, 418 | Small game: toss a coin into the warm pool for a small blessing. |

**Chests:** 18 places are planned with a chest, and session I adds a small `Chest` kind for them (approved 2026-12-23): each opens once a day per player, with a daily cap of 12 full rewards. The code is in; markers and fixed numbers are in `chests` in the JSON.

The first, bigger idea for a place is kept in the JSON as `later`.

A small story runs through the ruins: the Smith's Boots on the ledges, the Snow Sentinel's head behind the mountain and the carvings in Quench Court are one broken statue. It shows who built the Forgekeeper.

## 5. Monsters

95 in all; by sub-region: A: 12, B: 15, C: 17, D: 14, E: 6, F: 28, G: 3.

| Spawn | Monster | Count | Level | x, y, z | Ring | Sub-region |
| --- | --- | --- | --- | --- | --- | --- |
| Boar_Rails | thornback_boar | 3 | 7-8 | 268, 8, 322 | 14 | A |
| Boar_River | thornback_boar | 3 | 7-8 | 280, 8, 540 | 14 | A |
| Boar_Bank | thornback_boar | 3 | 7-8 | 118, 8, 392 | 14 | A |
| Boar_South | thornback_boar | 3 | 7-8 | 470, 11, 590 | 14 | A |
| Boar_Pines | thornback_boar | 3 | 8-9 | -338, 5, 420 | 14 | B |
| Boar_Rock | thornback_boar | 3 | 8-9 | -455, 7, 620 | 14 | B |
| Boar_Saw | thornback_boar | 3 | 8-9 | -215, 8, 565 | 14 | B |
| Boar_Vale | thornback_boar | 3 | 8-9 | -430, 8, 335 | 14 | B |
| Boar_West | thornback_boar | 3 | 8-9 | -620, 9, 510 | 14 | B |
| Goat_Ledge | ridge_goat | 2 | 9-10 | 418, 62, 122 | 14 | C |
| Goat_Quarry | ridge_goat | 2 | 9-11 | 372, 62, -40 | 14 | C |
| Goat_Boots | ridge_goat | 2 | 9-11 | 640, 62, 48 | 14 | C |
| Goat_Tower | ridge_goat | 2 | 10-11 | 610, 62, -140 | 13 | C |
| Goat_Vale | ridge_goat | 2 | 9-10 | -410, 62, 60 | 14 | D |
| Goat_Icicle | ridge_goat | 2 | 9-11 | -572, 62, 112 | 14 | D |
| Goat_Silver | ridge_goat | 2 | 10-11 | -440, 62, -128 | 13 | D |
| Goat_West | ridge_goat | 2 | 10-11 | -600, 62, 0 | 13 | D |
| Slag_Field | slagling | 3 | 10-11 | 58, 10, 158 | 12 | E |
| Slag_Gorge | slagling | 3 | 11-12 | 54, 22, -100 | 12 | E |
| Slag_Cooling | slagling | 3 | 12-13 | -210, 106, -412 cave | 12 | F |
| Slag_Hall | slagling | 3 | 12-13 | 22, 124, -340 cave | 12 | G |
| Slag_Bellows | slagling | 2 | 12-13 | 6, 136, -546 cave | 10 | F |
| Spider_Tunnel | cave_spider | 3 | 8-9 | 160, 4, 140 cave | 13 | E |
| Spider_Lake | cave_spider | 3 | 8-9 | 262, 2, 100 cave | 13 | E |
| Spider_Gallery | cave_spider | 3 | 9-10 | 190, 16, 8 cave | 13 | E |
| Spider_West | cave_spider | 3 | 9-11 | -226, 38, -60 cave | 13 | E |
| Spider_Webs | cave_spider | 3 | 10-12 | -348, 40, -204 cave | 13 | E |
| Frost_Pass | frost_wolf | 3 | 11-12 | 380, 133, -400 | 15 | F |
| Frost_East | frost_wolf | 3 | 11-12 | 545, 132, -270 | 15 | F |
| Frost_Caravan | frost_wolf | 3 | 12-13 | 510, 132, -595 | 15 | F |
| Frost_Arch | frost_wolf | 3 | 11-12 | -520, 132, -370 | 15 | F |
| Frost_Den | frost_wolf | 3 | 11-13 | -330, 132, -410 | 15 | F |
| Frost_Lake | frost_wolf | 3 | 12-13 | -300, 132, -640 | 13 | F |
| Frost_North | frost_wolf | 3 | 12-13 | 270, 132, -540 | 14 | F |
| AncientSpider | ancient_spider | 1 | 10 | -442, 96, -336 cave | 26 | F |
| Forgekeeper | forgekeeper | 1 | 13 | 0, 118, -420 cave | 46 | F |

Zone events: **Ore Vein Rush** (level 9-11) and **Avalanche** (11-13). B's zone-event service is not written yet; until it is, both places are scenery.

### New monster: Slagling, level 10-13

- **Why:** the gorge and forge need something born from the metal. Goats and wolves don't belong there.
- **Silhouette:** a low lump of black crust with orange cracks, two short arms, no neck. Glows brighter before it attacks. About 3.5 x 3 x 3.5 studs.
- **Attacks:**
  1. *Slag spit*: slow glowing glob, range 22 (existing `Projectile` kind).
  2. *Belly flop*: disc of radius 5 (existing `Slam` kind).
  3. *Cooling burst* (optional code): when killed it swells for 1 s, then pops; step back or take a small hit.
- **Model:** Blender, about 1,200 triangles, no credits.

### New boss: the Forgekeeper, level 13

- **Why:** the zone climbs toward the forge, so its last fight has to be there. It also prepares players for the Ruin Warden at 15.
- **Silhouette:** a stooped iron giant 16 tall. One arm ends in a square hammer head as big as a hut door, the other in a ladle. A furnace burns in the chest behind a grate, and that is his weak spot. Flat helmet, no horns, no crest.
- **Attacks:**
  1. *Hammer fall*: 1.2 s wind-up, disc of radius 10, then a straight shock line 30 long.
  2. *Ladle pour*: sweeps the ladle and leaves a hot strip 30 x 6 for 6 s. The floor gets smaller, so players keep moving.
  3. *Bellows blast*: opens the chest and blows a wide cone that pushes players toward the channels.
- **Your answer:** three levers drop snow from the roof chutes. If he stands under one, he hisses, his crust cracks and he is **Exposed** for 5 s. Each chute refills in 40 s.
- **Phase 2, at 50 %:** the channels overflow. Three raised plates stay safe, two slaglings crawl out, the hammer beat in the music gets faster.
- **Size of fight:** 1-6 players, 5,000 health solo and 75 % more for each extra player (the Warden's formula). Respawn 10 minutes. Leash is the hall itself.
- **Rewards** (coordinator, 2026-12-23): Gold and XP like the Ruin Warden, a forge material of his own for upgrades, and an Elemental blueprint chance with a guarantee. Full once a day, reduced after.
- **Model:** Blender, no credits (decided). Plates and boxes suit it.
- **Full brief for session B:** `FORGEKEEPER-BRIEF.md`.

## 6. Models for G, beyond the shared kit

Blender only, no credits. Triangles are targets.

| Model | Size (studs) | Max triangles | Placed | Notes |
| --- | --- | --- | --- | --- |
| ForgeGate | 46 x 58 x 18 | 6,500 | 1 | stone and black iron, opening 26 x 40, angular pattern bands, Glow part behind the doors |
| ForgeHallKit | 10 pieces, 12-40 studs | 14,000 |  | all 10 together: pillar, wall bay, floor plate, channel, snow chute with lever (3 used), crucible, giant anvil, bellows, mould rack, chain hoist |
| MetalRiver | pieces 24 x 2 x 16 | 600 |  | 4 shapes: straight, bend, wide, end; crust plates over a glowing sheet with moving texture |
| Metalfall | 18 x 112 x 8 | 1,800 | 1 | three strands and a splash bowl; Glow |
| ForgeCulvert | 22 x 16 x 10 | 900 | 1 | arch where the river leaves the mountain |
| AnvilMountain | 490 x 160 x 270, 8 pieces | 20,000 |  | broad flat-topped mountain shell above y 132; no spike. Terrain fills behind it |
| ChainBridge | 222 x 30 x 14 | 5,200 | 1 | 4 low towers, chains, plank deck, deck collision only |
| SlabBridge | 112 x 6 x 14 | 1,200 | 1 | flat stone slabs on four feet |
| OreLift | 16 x 66 x 16 | 2,800 | 1 | cage 10 x 10, wheel house, rails on the cliff; cage is a separate part |
| Watchtower | 20 x 44 x 20 | 3,000 | 1 | stone foot, timber top, signal fire |
| StoneBoots | 44 x 22 x 26 | 1,400 | 1 | two boots of a broken statue |
| StoneHead | 26 x 28 x 26 | 1,300 | 1 | head buried to the eyes, plain helmet, no horns |
| FrozenFalls | 40 x 54 x 10 | 1,800 | 1 | ice curtain with a gap behind it |
| IceArch | 46 x 34 x 14 | 900 | 1 | blue ice, passage 26 wide |
| GrandfatherPine | 34 x 80 x 34 | 3,200 | 1 | climbing pegs, nest |
| PineXL | 16 x 50 x 16 | 1,500 | 96 | main tree of the vale |
| SnowFirM | 9 x 24 x 9 | 1,300 | 175 | the shared fir with snow caps |
| SnowFirL | 12 x 36 x 12 | 1,300 | 89 | same, large |
| CliffMassIron | 48 x 60 x 18 | 1,500 | 57 | 3 shapes, rust-red and blue-grey paint sets |
| CliffGrandIron | 48 x 80 x 20 | 2,200 | 27 | 3 shapes; put CliffMassIron on top where the drop is over 78 |
| MammothRibs | 70 x 22 x 26 | 1,500 | 1 | ribs lean the same way, so they do not cross |
| IceStairWalls | 30 x 26 x 10 | 900 |  | 2 shapes for the Ice Stair and Snow Door |
| CaveKit | 9 pieces, 16-40 studs | 9,000 |  | all 9 together: tunnel straight, bend, fork, hall wall, hall roof, crystal cluster (Glow), timber frame, stone door, web curtain |
| CaveMouthTimber | 26 x 22 x 12 | 1,100 | 1 | lower cave door |
| CaveMouthRock | 28 x 20 x 14 | 900 | 2 | middle and ice cave mouths, 2 paint sets |
| BellowsShaftTop | 30 x 26 x 30 | 1,600 | 1 | round vent with a broken fan |
| SmokeColumn | 60 wide at the base, 130 at the top x 172 tall | 1,200 | 1 | soft rolling cloud that leans with the wind, lit orange from below; 5-6 separate puffs so it can drift. Broad and leaning, so it never reads as a spike. Always loaded |
| SlagA | 6 x 3 x 6 | 120 | 16 | cooled slag plate |
| SlagB | 5 x 5 x 5 | 160 | 18 | slag lump with a glowing crack |
| EdgeCliffSnow | 60 x 80 x 20 | 1,800 | 48 | outer wall north and west, 2 shapes |
| IronSmallKit | 14 pieces, 3-16 studs | 7,000 |  | all 14 together: ore cart, rail, buffer, digger, flume, sled, winch, weighbridge, tent with snow, wagon in snow, banner, log stack, stove, bunk |

- Trees more than 45 studs from any path or place use a simple copy of about 320 triangles. The JSON marks them `far: true`.
- No spikes on the mountain, no crossed beams on bridges, lift or tower: braces run one way only.

## 7. Light, colour and sound

One base for the Place: cold clear day, sun from the south-east so the gate face and Metalfall are lit on arrival. Each sub-region shifts it over about 60 studs, on the client (new small job for C). Start values:

| Sub-region | Feel | Fog RGB, density | Tint | Lights | Sound | Ground paint |
| --- | --- | --- | --- | --- | --- | --- |
| A Greta's River | clear cold noon by the river | 185,205,220, 0.24 | neutral | camp fire, sun on water | river, hammer at camp, pines | GrassMeadow, GrassDry, Gravel, Path |
| B Pine Vale | dim pine shade | 120,150,145, 0.34 | cool, -5 % brightness | lodge windows, warm steam | wind in pines, far howl, sled creak | PineNeedles, GrassShade, Snow patches |
| C Ore Ledges | hard sun on red rock | 215,195,175, 0.22 | warm rock, blue shade | ore glints, signal fire | wind gusts, pickaxe echoes, goats | RedRock, Gravel, Path |
| D West Ledges | cold blue shade and ice | 170,195,220, 0.28 | blue | ice sparkle | wind harp, ice cracks | BlueRock, Snow, Gravel |
| E Hot Gorge and Iron Caves | dark with fire below, crystals in the caves | 90,60,50, 0.42 | orange in the gorge, violet in the caves | river of metal, crystals, bunkhouse lamps | deep roar, steam hiss, drips and spider clicks | Slag, BlackRock |
| F Snow Pass | bright snow, thin sun | 225,235,245, 0.3 | white-blue, bloom low | sun, outpost fire, orange glow by the gate | wind, snow crunch, distant avalanche | Snow, Ice, BlueRock |
| G The Old Forge | furnace light in the dark | 120,50,25, 0.38 | red-orange | channels, crucible, forge gate | bellows breath, chains, hammer beat that speeds up in the fight | BlackRock, IronPlate |

- Orange belongs to the metal only. Keep other lights pale or blue so it stays the strongest colour.
- New effects wanted for C's `Ambient` tag: `Snowfall`, `Steam`, `Embers`, `HeatHaze`.

## 8. Phone budget

1,165 placed pieces (763 of them trees) and about 14,775 plant clumps by the density rule. On snow and slag most clumps become drifts, pebbles or crust plates. Heaviest circle of 250 studs in each sub-region, **calculated, not measured**. Caves and the Forge Hall inside are not in it:

| Sub-region | Heaviest spot | Triangles within 250 studs | Models | of them trees | Plant clumps | Monsters |
| --- | --- | --- | --- | --- | --- | --- |
| A | 211, 415 | 305,888 | 112 | 65 | 1929 | 9 |
| B | -402, 486 | 433,747 | 243 | 218 | 1646 | 15 |
| C | 256, -51 | 304,986 | 95 | 32 | 1984 | 7 |
| D | -338, -52 | 334,952 | 126 | 64 | 1957 | 4 |
| E | 60, -15 | 275,488 | 107 | 14 | 1675 | 6 |
| F | -403, -235 | 305,631 | 141 | 79 | 1658 | 8 |
| G | -36, -246 | 192,906 | 55 | 11 | 1049 | 3 |

- These numbers leave out monsters (about 10,000 triangles each today).
- **Targets:** up to 450 thousand triangles placed within 250 studs; caves up to 200 thousand; one shadow light at most in the Forge Hall.
- **River of metal:** one glowing sheet with a moving texture plus crust plates. No real lights along it, except four wide ones without shadows at gate, bridge, Metalfall and Slag Pool.
- **Streaming:** default target radius is 1024 studs ([docs](https://create.roblox.com/docs/workspace/streaming)). The gate is 1,040 studs from the portal, so the mountain, gate, river and Metalfall stay always loaded. Keep it to those.
- If a phone drops under 30 fps, cut in this order: snowfall particles, plants beyond 60 studs, simple trees by a third, heat haze.
- Measure at the portal, Warm Stones, Chain Bridge, Tower Top, Slab Bridge and in the Forge Hall fight.

## 9. Travel

- **Portal to Forgekeeper:** 1527 studs, 95 s walking, 59 s sprinting, 32 s riding.
- **Portal to Ancient Spider:** 1720 studs, 107 s walking, 66 s sprinting, 36 s riding.
- **Longest crossing** (Buried Caravan to Ice Pond): 3104 studs, 194 s walking, 119 s sprinting, 65 s riding.
- **Riding loop:** 4337 studs = 90 s ridden, 271 s walked; sub-regions ABCDFG.
- Riding routes are 12-16 wide, at most 14 degrees steep, with bends of radius 25 or more. Both bridges are rideable. Caves are on foot, 11 wide, ceiling 14 or more.
- **Loops:** River and Vale up to the Chain Bridge and back by the Serpentine; the whole lower loop over the Slab Bridge and Ice Stair (the one in the table); the Snow Loop round the mountain.
- **Shortcut:** the Ore Lift skips the lower half of the Serpentine.
- **Waystones (8):** `ws_cave` (492, 462), `ws_pines` (-492, 535), `ws_watchtower` (440, -80), `ws_gorge` (-262, 62), `ws_bunkhouse` (-128, -10), `ws_ice_cave` (-512, -446), `ws_hills_pass` (312, -312), `ws_forge` (142, -278).
- **Ways to the Forgekeeper:** gate (south), caves and Cooling Tunnels (west), Snow Loop and Bellows Shaft (north).
- **Ways to the Ancient Spider:** Web Shaft from the west caves, Ice Cave Mouth from the snow, Cooling Tunnels from the forge. The first keeps level 9-10 players away from frost wolves.

## 10. Edges

- **North and west:** glacier and rock walls 60-70 high.
- **South:** wooded bank.
- **East:** foothills fall 45 studs toward Greenhaven, with a broken fence and boulders on the lip. The Pass Lookout sees the town lights.

## 11. Views to judge it by

| View | Eye | Close | Middle | Far | Confirmed in sight |
| --- | --- | --- | --- | --- | --- |
| V1 Arrival | 585, 15, 605 | pines and white stones | camp smoke and the ore lift on the cliff | Anvil Mountain, red gate, a thread of fire | Forge Gate, Greta's Camp, Ore Lift |
| V2 Warm Stones | 40, 12, 340 | steam and black glass | slag field with orange cracks | the Metalfall between two cliffs | Metalfall, Metalfall lip |
| V3 Vale Seat | -338, 68, 178 | icicles on the lip | dark pine sea, lodge smoke | south ridge | Trapper's Lodge, Grandfather Pine |
| V4 Chain Bridge | 0, 68, -36 | chains and planks | river of metal below | Metalfall and the gate above it | Metalfall, Metalfall lip, Forge Gate |
| V5 Tower Top | 560, 106, -80 | parapet and signal fire | ledges, quarry, chain bridge | gate and gorge | Forge Gate, Ore Ledges, Chain Bridge, west, Lift Top Station |
| V6 Pass Lookout | 346, 140, -200 | snow lip and a wind-bent pine | ledges and tower below | river, camp and the lights of Greenhaven | Old Watchtower, Greta's Camp, Lift Top Station |
| V7 Slab Bridge | -31, 141, -246 | snow edge over glowing metal | Quench Court with giant tongs | Forge Gate, 58 high | Forge Gate, River of metal in the snow |
| V8 Snow west | -390, 138, -276 | blue ice blocks | steam columns in the snow | gate glow on the snow | Forge Gate, Steam Vents |

## 12. Build order

| Step | Build | Why now | What closes the rest until then |
| --- | --- | --- | --- |
| 1 | Mountain, forge gate front, whole river of metal, portal and A Greta's River | the fire line must be right in the first view | rockslide on the Serpentine at Coal Tip; boards on the cave door |
| 2 | C Ore Ledges with lift, watchtower and quarry | levels 9-11 and Brann | Ice Curtain has fallen across the road |
| 3 | E Hot Gorge and Iron Caves up to the nest | main quests need them | nest roof fallen toward the Cooling Tunnels |
| 4 | B Pine Vale | second level 8-9 area, winter mood | log jam at the Vale Ford until built |
| 5 | D West Ledges and Chain Bridge | closes the lower riding loop | bridge deck pulled up, Chain House keeps the chain |
| 6 | F Snow Pass | frost wolves, snow loop | gate doors shut, slabs of the Slab Bridge missing |
| 7 | G The Old Forge | boss last, when his model and fight exist | none, zone complete |

**Build facts from H (measured in the Meadow Place, 2026-12-23):**

- The terrain surface ends up 2 studs above the height you write, so write the grid height minus 2.
- Water needs a full 4-stud cell of depth, or it disappears. Streams here are cut 5 deep. **Ponds are only marked in the JSON, not cut into the height grid:** dig them 5 deep.
- Roblox's wind-blown grass grows on our painted ground if the slot's base material is Grass, and takes its colour. H plans about one plant clump in six because of it. The clump numbers in section 8 are therefore an upper limit for grassy ground. The phone cost of that grass is not measured, and snow, slag and rock on other base materials get none.

## 13. Quest markers

| Area | x, y, z | Radius | Used by |
| --- | --- | --- | --- |
| area_mine_rails | 262, 8, 372 | 40 | main_thornback_hunt (decision F1) |
| area_cave_entrance | 236, 8, 248 | 25 | main_deep_veins |
| area_cave_depths | 128, 2, 96 | 45 | main_deep_veins, side_webs_in_the_dark |
| area_spider_nest | -430, 96, -330 | 35 | main_brood_mother |
| area_lift_top | 392, 62, 198 | 25 | Brann quest b |
| area_cave_mid | -338, 62, -52 | 25 | Brann quest b |
| area_pass_lookout | 346, 134, -208 | 25 | Brann quest b |
| area_forge_gate | 48, 132, -270 | 40 | proposal: forge quest |

NPCs: Greta (430, 432), Scout Brann (538, -72). `area_cave_depths` and `area_spider_nest` lie under walkable ground, so their parts must be about 24 high, not tall columns.

**Iron ore on the cave path:** nine `ore_iron` nodes before the lift, six along the Crystal Tunnels and three in the Crystal Hall (`resource_nodes` in the JSON). `main_deep_veins` asks for 6 ore between the cave door and the Crystal Hall. A node gives 4 ore with today's data, so the six tunnel nodes hold 24. The Ore Ledges stay the big iron spot. Other ore and wood spots are named places only; their nodes are still to be placed.

## 14. Data and code changes I need (proposals only)

1. **Waystones:** add `ws_pines`, `ws_watchtower`, `ws_gorge`, `ws_bunkhouse`, `ws_ice_cave`, `ws_forge`; keep `ws_cave` and `ws_hills_pass`. Rename the shown name of `ws_cave` to "Greta's Camp".
2. **Monsters:** `slagling`, `forgekeeper` with loot, and a Brain for the boss.
3. **Who runs the boss:** B, from `FORGEKEEPER-BRIEF.md`. He is not on the Guardian's 45-minute schedule.
4. **Quest text (E accepted, will change it):** Greta's camp is now about 270 studs from the cave door. "Greta's camp is just past the West gate, at the cave mouth" should become "...the cave door is up the rails from her camp".
5. **Brann's quests (E accepted):** quest b uses `area_pass_lookout` and `area_cave_mid`, and quest c uses frost wolves.
6. **ZoneEvents:** `hills_ore_rush` (330, 100), `hills_avalanche` (430, -520), and a second site for each.
7. **New code:** damage from liquid metal; snow chutes with levers (part of the boss Brain); session I's `Chest` kind. The lift is a timber stair in 1.0, because a moving lift has no code. Sleds use the existing Slide kind.
8. **MonsterService:** no change needed. The coordinator accepted the Forest total (relayed by H, 2026-12-23): the cap of 60 counts awake monsters only, and packs sleep when no player is within 80 studs. Rule for all zones: about 15 awake at any one spot. This plan wakes at most 9 (in the caves under the East Ledges), before event waves, summons and extra monsters on full servers.

## 15. Checks

H's v3 checker runs unchanged (lines marked v3), on the new height grid and the real tree crowns. The rest are new and stricter. Cave packs are left out of the v3 road rule, because they are under the roads, not beside them.

| Check | Result | Value | Target | Note |
| --- | --- | --- | --- | --- |
| v3: beacon seen from 20 spread points | pass | 85 % | >= 80 % |  |
| v3: two or more places seen | pass | 100 % | >= 80 % | worst point (300, 241): 5 places, beacon no |
| v3: longest empty run on a route | pass | 86 studs = 6.2 s walk | <= 160 studs (10 s) |  |
| v3: entries per sub-region | pass | A: 7, B: 7, C: 7, D: 8, E: 8, F: 7, G: 3 | >= 2 each |  |
| v3: monsters away from riding routes | pass | Frost_North 44; Boar_River 57 | >= 30 studs |  |
| routes to each boss (edge-disjoint) | pass | Forgekeeper: 3, Ancient Spider: 3 | Forgekeeper: 3, Ancient Spider: 3 |  |
| longest walk with nothing named within 45 studs | pass | 160 studs = 10.0 s walk, near (-405, -231) | <= 10 s, so content comes every 10-15 s |  |
| emptiest walkable spot | pass | 117 studs from anything named, at (120, 260) | <= 120 studs | 95 % of walkable ground is within 81 studs |
| wonder seen while on the routes | pass | 72 % of route length | >= 60 % | by sub-region: A 61 %, B 76 %, C 88 %, D 95 %, E 100 %, F 47 %, G 100 %; longest stretch without it about 1060 studs near (-508, -534) |
| wonder seen from all walkable ground | pass | 77 % of 290 grid points, on and off the paths | >= 50 % |  |
| wonder seen from the arrival portal | pass | Forge Gate; Metalfall lip | at least one |  |
| steepest riding route | pass | 13 deg on i2 > i3 | <= 14 deg |  |
| steepest foot trail | pass | 26 deg on cm > icecave | <= 26 deg |  |
| tightest bend on a riding route | pass | radius 32 at (-262, 62) | >= 25 studs | at 48 studs/s a rider needs room to turn |
| riding loop is closed | pass | 4337 studs = 90 s ridden, 271 s walked; sub-regions ABCDFG | all on riding routes |  |
| height levels | pass | river and vale, below 30: 39 %, climbs, 30 to 50: 1 %, ledges, 50 to 80: 25 %, climbs, 80 to 120: 2 %, snow, 120 to 150: 27 %, Anvil Mountain, above 150: 7 % | 3 or more levels with 5 %+ of the ground each |  |
| real drops | pass | drop over 15 within 15-21 studs: about 4940 studs of edge, drop over 30 within 15-21 studs: about 2823 studs of edge, drop over 50 within 15-21 studs: about 1506 studs of edge | 800+ studs of 30-stud edge |  |
| combat ground is flat | pass | all within 6 studs of height | <= 6 studs over the ring |  |
| no monsters by camps and Waystones | pass | none within 45 studs of the ring | 45 studs clear |  |
| low and high level packs kept apart | pass | 160+ studs or a 25-stud cliff between them | level gap 5+ |  |
| no X or cross shapes from above | pass | none | no four-arm crossings, no crossing paths on one level | over and under, not an X on the ground: (-138, -13) doorw.. and camp..; (-275, -101) ca.. and chainw..; (-305, -384) nest.. and n6..; (-318, -160) ca.. and cave_mid..; (-395, -257) ca.. and p7..; (-406, -274) ca.. and sp5..; (126, -59) glowlake.. and q1..; (133, -80) gallery.. and q1..; (138, 92) cave_low.. and rest..; (203, 64) cave_low.. and q1..; (217, 38) glowlake.. and q1..; (230, 54) glowlake.. and cbe..; (261, 127) cave_low.. and q1..; (49, -16) cave_low.. and chainw.. |
| walk from any place to a Waystone | pass | 649 studs = 41 s walk, 25 s sprint, from Trout Stones | <= 45 s walk (reviewer: never 60 s back) |  |
| camera views see what they promise | pass | V1 Arrival: 3/3; V2 Warm Stones: 2/2; V3 Vale Seat: 2/2; V4 Chain Bridge: 3/3; V5 Tower Top: 4/4; V6 Pass Lookout: 3/3; V7 Slab Bridge: 2/2; V8 Snow west: 2/2 | every named target |  |
| rock above the cave floors | pass | tunnels at least 21 (at (-294, -74)), nest 36, Forge Hall 96 | tunnels 20+, nest 32+, Forge Hall 85+ |  |
| iron ore on the cave path, before the lift | pass | 9 nodes, 6 of them before area_cave_depths | 6 or more, clear of monster rings |  |
| small games for 1.0 | pass | 8 games of kinds Beacon, Defend, Launcher, Offering, Sequence, Slide | about 8, slides without gaps, 15 or fewer awake | awake at the busiest wave: hills_howling_rock 9, hills_buried_caravan 9 |
| no plus shapes: paths, rivers, junctions | pass | none; steepest crossing 60 deg, Cold slabs / River of metal, gorge | every crossing under 65 degrees, junctions T-shaped or offset |  |

**The landmark, fixed.** The smoke used to end 84 studs above the mountain and was seen from 70 % of H's 20 points. It is now 172 studs tall. That gives 85 % of the 20 points and 92 % of 326 points across all open ground, and eight different tree layouts all gave the same result. The Meadow reaches 99 %. The remaining blind spots are close under a cliff or under the mountain itself. What it costs: one more always-loaded model of about 1,200 triangles, and some see-through overdraw that must be measured on the phone.

**What these checks can't show:** whether it is beautiful, real frame rate, how heat and snow look side by side, and cave ceilings (the caves are lines and circles, not a volume). The Forge Hall fits inside the mountain on paper: its roof at about y 205 is under the y 212 foot of the mountain.
