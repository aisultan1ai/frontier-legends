# Whispering Forest v4: the ring of the Elders

Session K, 2026-12-23. 1500 x 1500 studs, levels 4-10, deep part 16-20. **Paper only: nothing is built, and nothing has been measured in Studio or on a phone.**

- Top view: `forest_v4_top.png` (`-phone.jpg`, `.svg`)
- Data: `forest_v4_layout.json`, heights in `forest_v4_height.npy`
- Generator: `forest_v4.py`. Change numbers there and rerun it; don't edit the JSON or this file by hand (this text lives in the `.template.md`).

## 1. The zone in short

You arrive in bright birch glades in the south-west. Far to the north-east, six glowing tree crowns stand over a dark wood. Everything in the zone leads to them.

- **Kept from v3:** six sub-regions, the ring road round the withered Heartwood, Kael's camp by the portal, the three wards, the Moss Golem dell, the Blight border, the dead-end hollow for the Heartbound Golem, three ways to the Guardian.
- **New:** the ring of giant Elders, a real 38-stud ravine, a sunken hollow, a 40-stud shelf, cliffs at y 62, two rideable loops, 137 named places.
- **No phases.** PLAN-1.0 ships the whole zone. The only lock left is the root wall of the Guardian's glade.

## 2. Heights

| Level | y | Where |
|---|---|---|
| Ravine floor | -34 | Mossy Ravine; rims at 4 and 13 |
| Hollow floor | -16 | Boar Hollows, 20 below its rim |
| Forest floor | 4 | glades, ring, low Blight |
| Terraces | 28-34 | Grey Terrace, High Mist |
| Elder Shelf | 44 | ring of the Elders, 40 above the wood |
| Grey Cliffs | 62 | Stag Court, 58 above the low Blight |
| On the roots | 66-74 | Root Round, Lantern Balcony |
| Crown Deck | 122 | view over the whole zone |

## 3. The wonder: Ring of the Elders

- **Six living Elders**, 164-198 tall, stand 123-149 studs from the centre of the glade. The seventh fell to the east. The Blight began where its crown came down.
- **From far:** crowns and bark seams glow mint green. By the paper sight check they are visible from the portal, from 95 % of route length and from 95 % of a grid over all walkable ground.
- **Walk on it:**
  1. **Long Root**, 11 wide, starts inside the ring road at level 8-10, passes over the road and climbs 66 studs to the Lantern Balcony. A level 8 player can look down on the sleeping Guardian without meeting a level 18 monster on the way.
  2. **Crown Deck**, y 122, by a stair inside the trunk.
  3. **Root Round**, a walk on the roots of four Elders at y 66-70, from the Guardian's Footprints round the north side. Waking the great blossom at the north end makes all six Elders flare.
  4. **Fallen Elder**, a 205-stud hollow trunk you ride through to the East Root Gate.
- **The fight stays as it is.** Flat arena r 58 (the brain uses 48), no trunk nearer than 100 studs, sky open above. Three root gates at r 65-90, all tagged `GuardianGate`, open together after `heart_planting`. The invisible `GladeBounds` ring (r 65) moves here too, because the balcony is above the floor.
- **After the bloom** the Heartwood gets its leaves back and glows too, so the hidden chain changes the skyline for that player.

## 4. Places: 137 in all

14 large (their own set piece), 31 medium (10-30 pieces), 92 small (3-12 pieces, mostly from the shared kit). Numbers match the top view.

### A. Sunlit Glades, level 4-6

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 1 | Portal to Greenhaven | portal | -640, 6, 640 | Arrive. The Elder crowns glow far away to the north-east. |
| 2 | Kael's Camp | camp or safe stop | -530, 6, 552 | Talk to Kael, sell loot, buy potions, rest at the fire. |
| 3 | ws_forest | Waystone | -588, 6, 505 | Attune: respawn and fast travel. |
| 4 | Broken Cart | mini event | -432, 2, 520 | Small game: hold off wolves for a minute at a stranded cart. |
| 5 | Ribbon Tree | quest place | -497, 4, 398 | Hunters' ribbons flutter here. The red ones lead to a hidden stash. |
| 6 | Hunter's Blind | viewpoint | -632, 26, 360 | Climb the knoll; see wolves, bridge, ravine and Elders. |
| 7 | Hunter's Stash | secret | -678, 2, 250 | Follow the red ribbons through the thicket to a chest. |
| 8 | Deer Meadow | landmark | -352, 6, 624 | An open meadow with a salt lick and the first far view of the Elders. |
| 9 | Birch Hall | resource spot | -478, 2, 655 | Pick healing herbs in a white avenue of birches. |
| 10 | Kael's Marker | landmark | -262, 3, 300 | A carved post: glades to the south, the deep wood to the north. |
| 11 | Wolf Den Rocks | ruin or old work | -352, 1, 408 | Clear the wolves from the rocks and open the chest behind them. |
| 12 | Old Stone Bridge | ruin or old work | -322, 2, 372 | Cross the brook; a small chest lies under the arch. |
| 13 | Young Elder | landmark | -205, 6, 540 | The first glowing tree. A chest lies between its roots. |
| 14 | Frog Pond | secret | -194, 5, 662 | Hop the stepping stones to a chest on the islet. |
| 15 | Fox Hollow | secret | -346, 4, 236 | A burrow under an old stump hides a small chest. |
| 16 | Berry Slope | resource spot | -665, 6, 470 | Pick herbs above the camp; good first gathering. |
| 17 | Moss Mill | ruin or old work | -400, 6, 282 | An old water wheel; a chest lies in the dry sluice. |
| 18 | Ravine Mouth | landmark | -470, -8, 262 | The road drops between two mossy walls; the air turns cold. |

### B. Boar Hollows, level 6-9

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 19 | South Ward | quest place | -165, 4, 420 | Stand in the old stone ring (hidden chain, level 17). |
| 20 | Hollow Log Run | landmark | -118, 3, 612 | Run through a fallen giant log: a short cut under the rim. |
| 21 | Boar Lowland | landmark | 60, -16, 445 | Open fighting ground below the rim; lure the charge into rocks. |
| 22 | ws_hollows | Waystone | 345, -16, 502 | Attune: respawn and fast travel. |
| 23 | Forager's Hut | camp or safe stop | 190, -15, 598 | Forager buys mushrooms, sells potions, warns about the grey line. |
| 24 | Mud Wallow | landmark | 262, -16, 452 | A wide mud pool where boars rest, with a stump to fight around. |
| 25 | Truffle Oaks | mini event | 352, -16, 548 | Small game: lead a lost piglet to the Forager. Watch for its mother. |
| 26 | Root Cellar | secret | -40, -17, 575 | A door in the basin wall: one small room, jars, a chest. |
| 27 | Bee Oak | resource spot | 300, 4, 318 | A split oak hums with bees; healing herbs grow below. |
| 28 | Rim Seat | viewpoint | 92, 2, 318 | Sit on the rim; the whole hollow lies 20 studs below. |
| 29 | Drying Racks | resource spot | 142, -16, 556 | Racks of drying mushrooms, with herbs growing underneath. |
| 30 | Old Dig | ruin or old work | 420, -8, 508 | Boars dug up an old tiled floor. A chest lies in the pit. |
| 31 | Old South Road | ruin or old work | -30, 6, 698 | A paved road that ends in a wall of giant trunks. |
| 32 | Forgotten Toll Post | secret | 182, 2, 700 | A forgotten toll house with a chest behind the counter. |
| 33 | Tiny Door | secret | 694, 5, 690 | A door the size of your hand, in a root. Who lives there? |
| 34 | Glowcap Grove | landmark | 540, 5, 505 | Walk under glowing mushrooms as tall as houses. |
| 35 | Cap Steps | mini event | 618, 4, 600 | Small game: bounce from cap to cap up to a view, 40 studs high. |
| 36 | Lantern Pond | landmark | 640, 5, 420 | Glowing water lilies on a still pond, and a bench. |
| 37 | Toadstool Dance | secret | 470, 7, 640 | A ring of small glowing caps with a chest in the middle. |
| 38 | Boar-broken Wall | ruin or old work | 455, 2, 400 | An old farm wall the boars broke, and the farmer's chest. |
| 39 | Sunk Wagon | ruin or old work | 318, -16, 625 | A wagon sunk to its axles, its chest just above the mud. |

### C. Heartwood Ring, level 8-10

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 40 | Charcoal Kilns | resource spot | -175, 5, 300 | Chop oak by three old kilns; one of them still smokes. |
| 41 | The Heartwood | quest place | 0, 14, 0 | The withered oak, 80 tall. The hidden chain begins and ends here. |
| 42 | ws_heartwood | Waystone | -62, 12, 78 | Attune: respawn and fast travel. |
| 43 | Heart Spring | resource spot | -108, 4, 66 | The brook starts here; mana crystals grow in the wet rock. |
| 44 | Ranger Post | camp or safe stop | 150, 5, 118 | Rest and buy potions at the rangers' tower. |
| 45 | Heartwood Bloom | mini event | 88, 9, -62 | Zone event: glowcaps rise round a ring of flowers. |
| 46 | Lantern Stones | mini event | -128, 3, -72 | Small game: five humming stones. Play them from low to high. |
| 47 | Woodcutters' Rest | resource spot | -262, 3, 98 | Four big oaks to fell, a bench and an axe in a stump. |
| 48 | Owl Tree | secret | 190, 6, -92 | Climb the root ladder to a chest in the owl's nest. |
| 49 | Fallen-Giant Arch | landmark | -92, 5, -214 | The road runs under a fallen trunk as wide as a house. |
| 50 | Old Ranger Gate | ruin or old work | 262, 2, 66 | The last safe gate before the Blight, with a warning sign. |
| 51 | Foot of the Long Root | landmark | 118, 8, -138 | Step onto an Elder root and walk it up to the crowns. |
| 52 | Echo Hollow | mini event | 60, 3, 208 | Small game: four hollow trunks play a tune. Repeat it. |
| 53 | Snail Garden | resource spot | -148, 1, 158 | Empty snail shells as big as barrels, herbs between them. |
| 54 | Long Root Gate | landmark | 30, 3, -226 | Ride under an Elder root as thick as a house. |
| 55 | Split Boulder | secret | -188, 4, -166 | A root split this rock. A chest waits in the crack. |
| 56 | Root Landing | landmark | -248, 7, -16 | The Great Root Bridge comes to ground beside the road. |
| 57 | Brook Crossing | landmark | -214, 2, 146 | The brook slips under the Ring Road between two mossy walls. |
| 58 | South Signpost | landmark | 22, 3, 262 | Carved arms name every sub-region and how far it is. |
| 59 | Riders' Trough | camp or safe stop | 146, 3, 206 | Rest on the rail and watch riders pass on the Ring Road. |
| 60 | Lantern Row | landmark | 284, 1, -14 | A row of lamps on roots marks the way at night. |
| 61 | Twin Oaks | resource spot | -42, 5, 300 | Two old oaks grown together: chop one of the big branches. |
| 62 | Bramble Tangle | secret | 352, 6, 172 | A small bramble maze with a chest in the middle. |
| 63 | King Stump | resource spot | -318, 6, -62 | A stump as wide as a cottage, young oaks all round it. |
| 64 | Trophy Post | quest place | 232, 6, -150 | The rangers' trophy post, and a sign for the paths north. |
| 65 | North Ward | quest place | 262, 6, -238 | A stone ring in a cove under the Elder cliff (hidden chain). |
| 66 | Fern Terrace | resource spot | -338, 5, 172 | Silver ferns on three small steps; herbs between them. |
| 67 | Echo Ledge | viewpoint | -352, 2, -205 | Look straight down 45 studs at stalkers in the mist. |
| 68 | East Ward | quest place | 352, 6, -38 | The ring on the green side of the border: The East Ring quest. |
| 69 | ws_forest_east | Waystone | 338, 2, 40 | Attune: the last safe point before level 16. |

### D. Mossy Ravine, level 10-12

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 70 | ws_ravine | Waystone | -434, -34, -122 | Attune: respawn and fast travel. |
| 71 | Log Steps | landmark | -560, 5, 235 | Hewn steps up to the West Rim, green with moss. |
| 72 | Rope Ladders | landmark | -594, -10, -352 | Rope ladders climb 45 studs between ravine and rim. |
| 73 | Fern Narrows | secret | -432, -33, 110 | Ferns brush your head; a crack in the wall hides a chest. |
| 74 | Windthrow | secret | -604, -17, -520 | Ride between fallen firs, or climb them to a chest in a nest. |
| 75 | Snare Line | secret | -650, 13, 160 | Old snares hang between the trees by a poacher's chest. |
| 76 | Carved Stump | landmark | -692, 13, -468 | A board game cut in a stump, left half played. |
| 77 | Green Curtain | landmark | -520, -33, -372 | Moss hangs from wall to wall like curtains. |
| 78 | Drip Stones | resource spot | -536, -31, -440 | Drops ring on hollow stones; healing moss grows here. |
| 79 | Fog Bell | viewpoint | -676, 16, -650 | An old bell on a post in the mist, high above the ravine. |
| 80 | Sinkwater | resource spot | -466, -34, 148 | The stream spins into a hole; mana crystals ring the edge. |
| 81 | Moss Dell | boss or elite | -470, -34, 20 | Moss Golem, level 12, wakes when you step on the moss disc. |
| 82 | Great Root Bridge | viewpoint | -478, 14, -112 | Cross the ravine on a living root, 45 studs above the water. |
| 83 | Three-Step Falls | landmark | -530, -33, -190 | Climb wet ledges beside the water; stalkers wait below. |
| 84 | Sleeping Stone Giant | ruin or old work | -452, -34, -290 | Walk over a dead golem as big as a hill; a chest sits in its palm. |
| 85 | Fern Cave | secret | -420, -33, -436 | A dry cave behind ferns: glowing moss, a chest, an old bedroll. |
| 86 | Mist Falls | landmark | -512, -33, -548 | Water drops 68 studs into the ravine; rainbow at noon. |
| 87 | Behind the Mist | secret | -548, -30, -562 | Walk behind the falling water to a hidden ledge and chest. |
| 88 | High Tarn | viewpoint | -505, 33, -652 | A still lake above the falls: the ravine runs away below you. |
| 89 | Lost Rim Camp | ruin or old work | -655, 12, -335 | A torn tent and cold ashes, with the Sleeping Giant below. |
| 90 | Hidden Spring | resource spot | -688, 13, -190 | Push through hanging moss: clear water and rare herbs. |
| 91 | Bird Cliff | viewpoint | -625, 13, 40 | Hundreds of nests, and the ravine at your feet. |
| 92 | Hanging Nests | secret | -662, 13, -80 | Woven nests hang in the trees above a lost chest. |

### E. The Blight, level 16-18

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 93 | The Grey Line | landmark | 418, 5, 34 | Grass turns grey in one step. Bone-white posts warn: level 16. |
| 94 | Blight Grove | mini event | 520, 3, 62 | Zone event Blight Surge: thornlings pour out of the grove. |
| 95 | Sap Bog | secret | 600, -4, 225 | Cross the sticky bog on dead roots to a chest. |
| 96 | Drowned Shed | ruin or old work | 500, 4, 298 | A farm the grey swallowed, with a chest in the cellar. |
| 97 | Mist Drop | viewpoint | 694, 4, 158 | The ground ends: a grey drop with slow lights far below. |
| 98 | Thorn Throat | landmark | 676, 18, 30 | Ride the ramp through arches of giant thorns. |
| 99 | Burnt Ranger Camp | ruin or old work | 448, 5, -104 | Rangers tried fire here. A burnt tent, a chest and no rangers. |
| 100 | Grey Cliff Lookout | viewpoint | 492, 62, -250 | The whole forest: green ring, ravine, hollows and six crowns. |
| 101 | Stag Court | boss or elite | 632, 62, -200 | The Blight Stag, level 18 elite, paces the bare cliff top. |
| 102 | Warning Posts | landmark | 424, 5, 168 | Bone-white posts and a sign: level 16 ahead. |
| 103 | Last Stand | ruin or old work | 712, 35, -52 | Torn ranger banners at the place where they stopped. |
| 104 | Fallen Slab | secret | 330, 3, -232 | Crawl under a slab that fell from the Elder cliff. |
| 105 | Lost Wagon Train | ruin or old work | 462, 38, -418 | Three grey wagons in a row; one chest is still closed. |
| 106 | ws_grey_terrace | Waystone | 548, 28, -404 | Attune: the stone for the high Blight. |
| 107 | Antler Field | ruin or old work | 484, 28, -676 | Shed antlers of the Blight Stag, taller than you. |
| 108 | Grey Saddle | viewpoint | 520, 58, -340 | The road tips over the cliff: Elders ahead, dead land behind. |
| 109 | Weeping Stump | landmark | 558, 28, -445 | Purple sap runs from a stump as wide as a hut. |
| 110 | Deadwood Round | landmark | 612, 28, -590 | Dead trees lean over a bare round floor. |
| 111 | Rot Well | secret | 686, 28, -480 | Drop into a dry well: one dark room and a cursed chest. |
| 112 | Cleansing Stone | mini event | 668, 63, -318 | Small game: defend the white stone for a minute against thornlings. |
| 113 | Dead Crown | secret | 380, 44, -410 | Climb the dry branches of the fallen Elder to a chest. |

### F. Ring of the Elders, level 18-20

| No. | Place | Type | x, y, z | What the player does |
| --- | --- | --- | --- | --- |
| 114 | Grey Stair | landmark | 418, 44, -588 | Broken steps between living shelf and dead terrace. |
| 115 | Root Cut | landmark | -186, 23, -298 | The road climbs a gorge; Elder roots cross overhead. |
| 116 | ws_forest_deep | Waystone | -205, 44, -432 | Attune: the deep stone, outside the Guardian's ring. |
| 117 | Guardian Glade | boss or elite | 0, 44, -490 | Forest Guardian, level 20 world boss, inside the ring. |
| 118 | South Root Gate | landmark | -14, 44, -404 | A wall of living roots. It opens after the hidden chain. |
| 119 | West Root Gate | landmark | -86, 44, -474 | Second gate, reached from the ravine and High Tarn. |
| 120 | East Root Gate | landmark | 86, 44, -494 | Third gate, at the end of the Fallen Elder. |
| 121 | Lantern Balcony | mini event | 60, 74, -366 | Look down on the Guardian, then slide down the Long Root (small game). |
| 122 | Crown Deck | viewpoint | 86, 122, -388 | Climb inside the trunk to y 122: the best view in the forest. |
| 123 | Fallen Elder | ruin or old work | 262, 44, -424 | Ride through the hollow trunk of the dead seventh Elder, 200 studs long. |
| 124 | Elder Court | landmark | -36, 44, -346 | Stand between two Elders on glowing ground. |
| 125 | Blossom Nursery | resource spot | 160, 44, -362 | Herbs grow among glowing blossoms fallen from the crowns. |
| 126 | Fir Gate | landmark | -362, 44, -600 | Two leaning firs with a sign between them: level 18. |
| 127 | Fallen Blossom | resource spot | 186, 44, -694 | A fallen flower as big as a cart, herbs in its light. |
| 128 | Brute's Kitchen | secret | -168, 44, -668 | A bark cauldron in the brutes' camp, and their chest. |
| 129 | Root Round, west | viewpoint | -146, 68, -548 | Walk from Elder to Elder on the roots, high over the shelf. |
| 130 | Root Round, north | mini event | 6, 70, -628 | Small game: wake the great blossom and all six Elders flare. |
| 131 | Amber Cascade | landmark | 206, 44, -610 | Golden sap runs down a root as wide as a road. |
| 132 | Elder's Cradle | secret | 40, 44, -690 | A seedling glows in a nest of roots, next to a chest. |
| 133 | Firefly Steps | landmark | -330, 44, -470 | Fireflies drift over broad root steps. |
| 134 | Guardian's Footprints | ruin or old work | -226, 43, -520 | Pools shaped like huge feet lead toward the glade. |
| 135 | Golem Hollow | boss or elite | -292, 44, -668 | Heartbound Golem, level 18. Dead end with a level sign. |
| 136 | Broken Pillars | ruin or old work | 300, 44, -540 | Old pillars to fight around; brutes roam between them. |
| 137 | Moon Pool | landmark | 330, 43, -668 | Black water that shows the Elders upside down. |

**In 1.0** (coordinator, 2026-12-23): 46 scenery to look at, 32 with a chest, 16 gathering spots, 13 viewpoints, 8 small games, 7 Waystones, 4 camps, 4 quest places, 4 boss or elite places, 2 zone events, 1 portal. No prompt may appear that does nothing.

**Small games.** All use session I's existing kinds, so they need map points and data, not new code. Points and data are in `small_games` in the JSON and in `SMALL-GAMES-FOREST-IRON.md`.

| Game | Kind | Where | Root x, y, z | What happens |
| --- | --- | --- | --- | --- |
| `forest_lantern_stones` | Sequence | 46. Lantern Stones | -128, 2.6, -72 | Small game: five humming stones. Play them from low to high. |
| `forest_echo_trunks` | Sequence | 52. Echo Hollow | 60, 3.2, 208 | Small game: four hollow trunks play a tune. Repeat it. |
| `forest_cap_steps` | Launcher | 35. Cap Steps | 618, 3.5, 600 | Small game: bounce from cap to cap up to a view, 40 studs high. |
| `forest_root_slide` | Slide | 121. Lantern Balcony | 60, 74, -366 | Look down on the Guardian, then slide down the Long Root (small game). |
| `forest_broken_cart` | Defend | 4. Broken Cart | -432, 2.5, 520 | Small game: hold off wolves for a minute at a stranded cart. |
| `forest_lost_piglet` | Escort | 25. Truffle Oaks | 352, -16.1, 548 | Small game: lead a lost piglet to the Forager. Watch for its mother. |
| `forest_cleansing_stone` | Defend | 112. Cleansing Stone | 668, 62.6, -318 | Small game: defend the white stone for a minute against thornlings. |
| `forest_elder_lights` | Beacon | 130. Root Round, north | 6, 70, -628 | Small game: wake the great blossom and all six Elders flare. |

**Chests:** 32 places are planned with a chest, and session I adds a small `Chest` kind for them (approved 2026-12-23): each opens once a day per player, with a daily cap of 12 full rewards. The code is in; markers and fixed numbers are in `chests` in the JSON.

The first, bigger idea for a place is kept in the JSON as `later`.

## 5. Monsters

104 in all; by sub-region: A: 15, B: 24, C: 12, D: 19, E: 22, F: 12.

| Spawn | Monster | Count | Level | x, y, z | Ring | Sub-region |
| --- | --- | --- | --- | --- | --- | --- |
| Wolf_Ribbon | wild_wolf | 3 | 4-5 | -562, 6, 408 | 14 | A |
| Wolf_Birch | wild_wolf | 3 | 4-5 | -415, 5, 590 | 14 | A |
| Wolf_Den | wild_wolf | 3 | 5-6 | -478, 5, 352 | 14 | A |
| Wolf_Brook | wild_wolf | 3 | 5-6 | -245, 4, 372 | 14 | A |
| Wolf_Young | wild_wolf | 3 | 4-6 | -328, 5, 548 | 14 | A |
| Boar_West | thornback_boar | 3 | 6-7 | -22, -16, 484 | 15 | B |
| Boar_Low | thornback_boar | 3 | 6-8 | 70, -16, 510 | 15 | B |
| Boar_Mid | thornback_boar | 3 | 6-8 | 200, -16, 400 | 15 | B |
| Boar_East | thornback_boar | 3 | 7-9 | 390, -17, 455 | 14 | B |
| Boar_South | thornback_boar | 3 | 7-9 | 260, -16, 545 | 15 | B |
| Glowcap_Grove | glowcap | 3 | 7-9 | 582, 4, 462 | 14 | B |
| Glowcap_Caps | glowcap | 3 | 7-9 | 560, 5, 640 | 14 | B |
| Glowcap_Heart | glowcap | 3 | 8-10 | -60, 5, 150 | 14 | C |
| Glowcap_East | glowcap | 3 | 8-10 | 172, 3, 10 | 14 | C |
| Glowcap_North | glowcap | 3 | 8-10 | -20, 12, -88 | 13 | C |
| Boar_RingS | thornback_boar | 3 | 8-9 | 130, 1, 268 | 14 | B |
| Boar_RingW | thornback_boar | 3 | 8-9 | -166, 4, 0 | 14 | C |
| Stalker_Mouth | ravine_stalker | 3 | 10-11 | -505, -39, 92 | 13 | D |
| Stalker_Falls | ravine_stalker | 3 | 10-12 | -446, -34, -236 | 13 | D |
| Stalker_Deep | ravine_stalker | 3 | 11-12 | -474, -34, -378 | 14 | D |
| Stalker_Pool | ravine_stalker | 3 | 11-12 | -478, -34, -486 | 13 | D |
| Stalker_Rim | ravine_stalker | 3 | 10-12 | -672, 13, -255 | 14 | D |
| Stalker_RimS | ravine_stalker | 3 | 10-11 | -690, 14, 60 | 14 | D |
| Thornling_Line | blight_thornling | 3 | 16-17 | 505, 3, 156 | 13 | E |
| Thornling_Grove | blight_thornling | 3 | 16-17 | 560, 5, 20 | 13 | E |
| Thornling_Bog | blight_thornling | 3 | 16-17 | 650, 6, 290 | 13 | E |
| Thornling_Camp | blight_thornling | 3 | 16-17 | 500, 7, -62 | 13 | E |
| Thornling_Cliff | blight_thornling | 3 | 17-18 | 600, 61, -325 | 13 | E |
| Thornling_Weep | blight_thornling | 3 | 17-18 | 505, 28, -490 | 14 | E |
| Thornling_Dead | blight_thornling | 3 | 17-18 | 668, 28, -640 | 14 | E |
| Brute_West | blight_brute | 2 | 18-19 | -352, 44, -540 | 13 | F |
| Brute_South | blight_brute | 2 | 18-19 | -268, 44, -372 | 13 | F |
| Brute_Fallen | blight_brute | 2 | 18-20 | 240, 44, -352 | 13 | F |
| Brute_Pillars | blight_brute | 2 | 18-20 | 262, 44, -575 | 13 | F |
| Brute_North | blight_brute | 2 | 19-20 | -110, 44, -692 | 12 | F |
| MossGolem | moss_golem | 1 | 12 | -478, -34, -8 | 22 | D |
| BlightStag | blight_stag | 1 | 18 | 632, 62, -215 | 30 | E |
| HeartboundGolem | heartbound_golem | 1 | 18 | -300, 44, -690 | 24 | F |
| ForestGuardian | forest_guardian | 1 | 20 | 0, 44, -498 | 58 | F |

Zone events: **Heartwood Bloom** (level 8-10) and **Blight Surge** (16-18), run at different times. B's zone-event service is not written yet; until it is, both places are scenery.

### New monster 1: Glowcap, level 7-10

- **Why:** boars end at level 9 and stalkers start at 10. The Heartwood Ring has nothing of its own.
- **Silhouette:** knee-high stump on two stubby feet under a cap wider than it is tall; the cap glows teal. Reads at once next to boars. About 3 x 4 x 3 studs.
- **Attacks:**
  1. *Spore puff*: slow round cloud at range 20 that slows by 30 % (existing `Projectile` kind).
  2. *Cap bash*: hop and flatten, small disc of radius 5 (existing `Slam` kind).
  3. *Root down* (optional code): under 30 % health it pulls its feet in and heals until hit.
- **Model:** Blender, about 1,500 triangles, no credits.

### New monster 2: Blight Stag, level 18 elite

- **Why:** the Blight has only melee thornlings and brutes and no reason to climb the cliffs.
- **Silhouette:** very tall thin stag, 11 to the shoulder, antlers like dead branches with violet lights, moss hanging from the neck. Antlers rise in a fan, uneven left and right.
- **Attacks:**
  1. *Charge*: line telegraph 40 long, ends in a skid that leaves him open for 2 s.
  2. *Antler sweep*: wide cone in front.
  3. *Blight stomp*: ring that grows to radius 20; jump or dodge through it.
- Walks a loop on the bare cliff top, so he shows against the sky from below. Two of the three attacks need a small Brain.
- **Model:** Blender, no credits (decided).

## 6. Models for G, beyond the shared kit

Blender only, no credits. Triangles are targets.

| Model | Size (studs) | Max triangles | Placed | Notes |
| --- | --- | --- | --- | --- |
| GiantElder | 124 x 176 x 124, trunk r 13 | 16,000 | 7 | 2 variants. Trunk, 5 walkable roots (top 10-12 wide, slope under 25 deg), crown in 6-8 leaf clouds, separate Glow part (Neon) for blossoms and bark seams. Elder_1 also needs a hollow trunk with a stair. Simple collision parts for trunk and roots. |
| GiantElder_Far | 124 x 176 x 124 | 1,800 |  | same outline for distant viewers; used if SLIM does not keep the glow |
| LongRoot | 3 pieces, about 95 x 14 x 16 each | 1,400 | 1 | walkable top 11 wide with bark lips 2 high; glow line along one lip |
| RootBridge | 205 long x 16 wide x 14 | 2,600 | 1 | crosses the ravine; plus a 105-long side ramp down to the dell |
| RootRound | 4 pieces, 85-100 long x 12 | 1,300 |  | roots that join Elder to Elder at y 66-70 |
| RootGate | 26 x 22 x 8 | 1,200 | 3 | woven living roots; sinks into the ground (GuardianGate, OpenOffset 0, -24, 0) |
| ElderStump | 44 x 26 x 44 | 2,200 | 1 | broken base of the seventh Elder |
| FallenElderTrunk | 205 x 34 x 34 | 5,200 | 1 | hollow: inner path 14 wide, 15 high; also walkable on top; bracket fungi as steps |
| Heartwood | 60 x 80 x 60 | 7,000 | 1 | bigger rebuild of the withered oak: hollow at the base, hidden leaf crown for the bloom, Glow part. The current model is about 30 x 45 x 30 |
| OldOakA | 28 x 46 x 28 | 1,800 | 154 | main tree of the deep wood |
| OldOakB | 24 x 41 x 24 | 1,700 | 204 | second shape, leaning |
| DeadOak | 18 x 32 x 18 | 900 | 147 | Blight tree, no leaves, violet lichen; branches rise in a fan |
| GiantGlowcap | 34 x 34 x 34 | 1,100 | 12 | 2 shapes; cap is walkable; Glow part under the cap |
| CliffMass | 44 x 46 x 16 | 1,400 | 91 | mossy cliff block, 3 shapes |
| CliffMassTall | 44 x 72 x 18 | 2,000 | 51 | 2 shapes |
| MistFalls | 16 x 68 x 8 | 1,600 | 1 | three ledges, foam, ledge behind the water |
| ThornArch | 26 x 24 x 10 | 900 | 5 | 5 along the Thorn Throat, plus thorn heart 6 x 9 (400) for the Blight Surge |
| StoneGiant | 70 x 22 x 40 | 3,200 | 1 | sleeping golem under moss, open palm; walkable |
| EdgeTrunks | 55 x 70 x 20 | 1,500 | 56 | wall of old trunks for the south and west edge, 2 shapes, no collision needed behind it |
| FallenGiantArch | 60 x 30 x 16 | 1,500 | 1 | trunk over the ring road, opening 30 wide and 20 high |
| ForestSmallKit | 12 pieces, 3-16 studs | 6,000 |  | all 12 together: lantern on root, warning post, kiln, mill wheel, rope ladder, tent (torn), wagon (grey), nest, bell post, trough, signpost, log tunnel |

- Trees more than 45 studs from any path or place use a simple copy of about 320 triangles. The JSON marks them `far: true`.
- No crossing branches or roots in any model; fans and curves only.

## 7. Light, colour and sound

One base for the Place: green half-dark, sun low in the south-west, soft shadows, light bloom. Each sub-region shifts it over about 60 studs. Roblox lighting is per Place, so the shift has to run on the client (new small job for C). Start values:

| Sub-region | Feel | Fog RGB, density | Tint | Lights | Sound | Ground paint |
| --- | --- | --- | --- | --- | --- | --- |
| A Sunlit Glades | early light through birches | 190,220,170, 0.26 | warm +6 % saturation | sun patches, camp fire | small birds, brook, camp fire | GrassSun, GrassMeadow, Path |
| B Boar Hollows | warm late sun in a green bowl | 205,205,140, 0.28 | gold | sun from the west rim, glowcaps in the south-east | bees, boar grunts, frogs at the pond | GrassMeadow, GrassDry on the rim, Mud |
| C Heartwood Ring | green-gold half light | 120,175,130, 0.32 | green, -4 % brightness | lanterns on roots, Elder glow from the north | deep wood hum, owl, wind in high leaves | GrassShade, Moss, Path |
| D Mossy Ravine | cold blue-green mist | 120,165,165, 0.4 | teal, -8 % saturation | light shafts, glow moss, rainbow at the falls | falls (loud within 60), drips, stream | Moss, WetRock, Sand by the stream |
| E The Blight | dead violet dusk | 150,130,165, 0.36 | violet, -25 % saturation | purple sap, sick light in the thorns | low drone, creaking wood, no birds | GrassGrey, Mud, Rock |
| F Ring of the Elders | night-green glow under the crowns | 110,215,160, 0.3 | mint, +10 % saturation | Elder blossoms, fireflies, glowing ground | soft low pad, heartbeat near the glade, leaves | Moss, GlowMoss, Path |

- Fog must never hide the Elders. If density 0.40 in the ravine does, lower it there first.
- C's `Ambient` tag already has Butterflies, BirdFlock, BirdsTakeoff, Leaves and Sound. New effects wanted: `Fireflies`, `Spores`, `Mist`, `GlowPulse`.

## 8. Phone budget

1,877 placed pieces (1,303 of them trees) and about 18,581 plant clumps by the density rule. Heaviest circle of 250 studs in each sub-region, **calculated, not measured**:

| Sub-region | Heaviest spot | Triangles within 250 studs | Models | of them trees | Plant clumps | Monsters |
| --- | --- | --- | --- | --- | --- | --- |
| A | -425, 433 | 432,818 | 177 | 135 | 2045 | 15 |
| B | 23, 498 | 436,669 | 200 | 133 | 1832 | 12 |
| C | -175, 300 | 414,293 | 152 | 114 | 2131 | 9 |
| D | -480, 204 | 390,853 | 201 | 126 | 1815 | 10 |
| E | 375, -410 | 353,796 | 179 | 122 | 1571 | 10 |
| F | 96, -492 | 416,149 | 116 | 69 | 1829 | 5 |

- These numbers leave out monsters. A wolf is about 10,000 triangles today, so 10-15 monsters add 100-150 thousand. B's simpler distant copies matter more than any tree.
- **Targets:** up to 450 thousand triangles placed within 250 studs; on the Low tier plants only within 80 studs, no plant shadows, one shadow light at most.
- **Streaming:** default target radius is 1024 studs ([docs](https://create.roblox.com/docs/workspace/streaming)). The Elders stand 1,240-1,440 studs from the portal, so the six Elders stay always loaded (`Persistent`). The docs reserve that for rare cases; keep it to these and the Heartwood. Test SLIM for everything else.
- If a phone drops under 30 fps, cut in this order: plants beyond 60 studs, simple trees by a third, fireflies and spores, ravine mist. Never the Elders, cliffs or paths.
- Measure at the portal, South Signpost, Glowcap Grove, Lantern Balcony and Crown Deck.

## 9. Travel

- **Portal to Forest Guardian:** 1587 studs, 99 s walking, 61 s sprinting, 33 s riding.
- **Portal to Moss Golem:** 859 studs, 54 s walking, 33 s sprinting, 18 s riding.
- **Portal to Blight Stag:** 1774 studs, 111 s walking, 68 s sprinting, 37 s riding.
- **Portal to Heartbound Golem (dead end on purpose):** 1785 studs, 112 s walking, 69 s sprinting, 37 s riding.
- **Longest crossing** (Mist Falls to Mist Drop): 2645 studs, 165 s walking, 102 s sprinting, 55 s riding.
- **Riding loop:** 5511 studs = 115 s ridden, 344 s walked; sub-regions ABCDEF.
- Riding routes are 12-16 wide, at most 14 degrees steep, with bends of radius 25 or more. The Root Round, stairs and cave are on foot.
- **Waystones (7):** `ws_forest` (-588, 505), `ws_hollows` (345, 502), `ws_heartwood` (-62, 78), `ws_ravine` (-434, -122), `ws_forest_east` (338, 40), `ws_grey_terrace` (548, -404), `ws_forest_deep` (-205, -432). `ws_forest_deep` is 213 studs from the glade centre, which respects the owner's rule of no Waystone at the glade.

## 10. Edges

- **South and west:** walls of old trunks. The Old South Road visibly ends in them.
- **North:** cliff 74 above the shelf.
- **East:** the ground ends in a 70-stud drop into grey mist, behind a dead thorn hedge. The Mist Drop has a rail and a view.

## 11. Views to judge it by

| View | Eye | Close | Middle | Far | Confirmed in sight |
| --- | --- | --- | --- | --- | --- |
| V1 Arrival | -640, 12, 640 | birch trunks, white flowers, camp smoke | Kael's Camp on the bend | six glowing crowns above the dark wood | Elder_1, Elder_2, Kael's Camp |
| V2 First roots | -232, 11, 566 | root loops, blue bell flowers | Young Elder, 60 tall | the big crowns repeat it in the distance | Young Elder |
| V3 Rim Seat | 92, 8, 322 | rim grass and a bench stone | boars on the hollow floor | south wood wall | Boar Lowland, Mud Wallow, Truffle Oaks |
| V4 Ring to the Elders | 22, 9, 250 | road and lantern stones | the dead Heartwood, black against the glow | living Elders behind it | Elder_1, The Heartwood |
| V5 Root Bridge | -478, 20, -112 | moss lip of the root | ravine floor 48 below | Mist Falls | Mist Falls, Three-Step Falls |
| V6 Lantern Balcony | 52, 80, -398 | blossom lanterns in the bark | Guardian asleep in the ring | ring of trunks and light | Guardian Glade, Elder_4, Elder_3 |
| V7 Crown Deck | 86, 128, -388 | leaves lit from below | ring road and Heartwood | every sub-region, and the town horizon | The Heartwood, Glowcap Grove, Boar Lowland, Kael's Camp, Grey Cliff Lookout, Great Root Bridge |
| V8 Grey Cliff | 484, 67, -246 | dead branches | the grey line in the grass | Elders at eye level | Elder_6, The Heartwood, Fallen Elder, Elder_1 |

## 12. Build order

| Step | Build | Why now | What closes the rest until then |
| --- | --- | --- | --- |
| 1 | Horizon, light, all six Elders, portal and A Sunlit Glades | the Elders stand from the first day, so every later view is right | log jam and thorn wall at the Old Stone Bridge |
| 2 | C Heartwood Ring with ring road, Long Root, Lantern Balcony and Crown Deck | levels 8-10 can already walk the wonder | Root Cut: roots block the gorge; Old Ranger Gate shut |
| 3 | B Boar Hollows and Glowcap Grove | fills levels 6-9, first new monster | Farm Ride: fallen oak at the Drowned Shed |
| 4 | D Mossy Ravine and High Tarn | Moss Golem, second way north | Fir Gate: leaning firs across the road |
| 5 | E The Blight | levels 16-18, Blight Stag | Lost Wagon Train blocks the saddle |
| 6 | F Ring of the Elders: shelf floor, glade, Root Round, Golem Hollow | last, with the world boss moved in and tested | none, zone complete |

Each step is finished to the slice's quality before the next starts. The Elders come first because every other view depends on them.

**Build facts from H (measured in the Meadow Place, 2026-12-23):**

- The terrain surface ends up 2 studs above the height you write, so write the grid height minus 2.
- Water needs a full 4-stud cell of depth, or it disappears. Streams here are cut 5 deep. **Ponds are only marked in the JSON, not cut into the height grid:** dig them 5 deep.
- Roblox's wind-blown grass grows on our painted ground if the slot's base material is Grass, and takes its colour. H plans about one plant clump in six because of it. The clump numbers in section 8 are therefore an upper limit for grassy ground. The phone cost of that grass is not measured, and moss, mud and rock on other base materials get none.

## 13. Quest markers

| Area | x, y, z | Radius | Used by |
| --- | --- | --- | --- |
| area_forest_edge | -470, 3, 420 | 95 | main_wolves_at_the_edge, side_stones_that_remember |
| area_heartwood | 0, 14, 0 | 50 | hidden chain |
| area_ward_north | 262, 6, -238 | 20 | heart_old_wards |
| area_ward_east | 352, 6, -38 | 20 | heart_old_wards, side_the_east_ring |
| area_ward_south | -165, 4, 420 | 20 | heart_old_wards |
| area_forest_deep | 60, -16, 445 | 40 | TEMPORARY: main_thornback_hunt, until its Iron Hills version lands |
| area_moss_dell | -478, -34, -8 | 40 | main_stones_that_walk (E adds the Reach when this chunk is built) |

NPCs: Kael (-530, 552), Heartwood (0, 0). The `area_moss_dell` part must be about 24 high, because the Great Root Bridge passes above.

**Temporary area:** `area_forest_deep` sits at the Boar Lowland, among boars of level 6-8, because the live `main_thornback_hunt` still sends players to the Forest. It is needed only if the Forest is built before Iron Hills opens. Remove it once that quest's Iron Hills version (`area_mine_rails`) lands. Because of it, the Boar Lowland and its boars must be open for as long as the live quest points here.

## 14. Data and code changes I need (proposals only)

1. **Waystones:** add `ws_hollows`, `ws_heartwood`, `ws_ravine`, `ws_forest_east`, `ws_grey_terrace`; keep `ws_forest` and `ws_forest_deep`.
2. **Monsters:** `glowcap`, `blight_stag` with loot tables.
3. **`heart_keeper` text (E accepted, will change it):** "...at the end of the path behind the Fir Gate" instead of "from the glade's Waystone".
4. **`main_stones_that_walk`:** decision F2 (6 ravine stalkers) fits, and E adds a Reach for `area_moss_dell` when this part is built; Moss Dell has stalkers on both sides.
5. **`side_the_east_ring`:** nearest thornling pack is 150 studs east of the ring, on the grey side.
6. **ZoneEvents:** `forest_heartwood_bloom` (88, -62), `forest_blight_surge` (520, 62), and a second site for each.
7. **MonsterService:** no change needed. The coordinator accepted the Forest total (relayed by H, 2026-12-23): the cap of 60 counts awake monsters only, and packs sleep when no player is within 80 studs. Rule for all zones: about 15 awake at any one spot. This plan wakes at most 6 (by the Ribbon Tree), before event waves, summons and extra monsters on full servers.
8. **Client:** sub-region lighting shift.
9. **World chests:** session I's new `Chest` kind (section 4).

## 15. Checks

H's v3 checker runs unchanged (lines marked v3), on the new height grid and the real tree crowns. The rest are new and stricter.

| Check | Result | Value | Target | Note |
| --- | --- | --- | --- | --- |
| v3: beacon seen from 20 spread points | pass | 85 % | >= 80 % |  |
| v3: two or more places seen | pass | 100 % | >= 80 % | worst point (378, 432): 2 places, beacon no |
| v3: longest empty run on a route | pass | 89 studs = 6.4 s walk | <= 160 studs (10 s) |  |
| v3: entries per sub-region | pass | A: 7, B: 8, C: 15, D: 8, E: 9, F: 5 | >= 2 each |  |
| v3: monsters away from riding routes | pass | Glowcap_Grove 36; Boar_East 37 | >= 30 studs |  |
| routes to each boss (edge-disjoint) | pass | Forest Guardian: 3, Moss Golem: 3, Blight Stag: 3, Heartbound Golem (dead end on purpose): 2 | Forest Guardian: 3, Moss Golem: 3, Blight Stag: 3, Heartbound Golem (dead end on purpose): 1 |  |
| longest walk with nothing named within 45 studs | pass | 141 studs = 8.8 s walk, near (124, -527) | <= 10 s, so content comes every 10-15 s |  |
| emptiest walkable spot | pass | 115 studs from anything named, at (75, 650) | <= 120 studs | 95 % of walkable ground is within 81 studs |
| wonder seen while on the routes | pass | 96 % of route length | >= 60 % | by sub-region: A 100 %, B 96 %, C 100 %, D 84 %, E 97 %, F 100 %; longest stretch without it about 300 studs near (-448, -174) |
| wonder seen from all walkable ground | pass | 95 % of 346 grid points, on and off the paths | >= 50 % |  |
| wonder seen from the arrival portal | pass | Elder_1; Elder_2; Elder_3; Elder_4; Elder_5; Elder_6 | at least one |  |
| steepest riding route | pass | 14 deg on w1 > w2 | <= 14 deg |  |
| steepest foot trail | pass | 24 deg on rb1 > dell | <= 26 deg |  |
| tightest bend on a riding route | pass | radius 26 at (596, 118) | >= 25 studs | at 48 studs/s a rider needs room to turn |
| riding loop is closed | pass | 5511 studs = 115 s ridden, 344 s walked; sub-regions ABCDEF | all on riding routes |  |
| height levels | pass | ravine floor, below -20: 6 %, hollow floor, -20 to -5: 8 %, forest floor, -5 to 20: 60 %, terraces, 20 to 40: 7 %, Elder Shelf, 40 to 55: 16 %, Grey Cliffs, above 55: 3 % | 3 or more levels with 5 %+ of the ground each |  |
| real drops | pass | drop over 15 within 15-21 studs: about 4690 studs of edge, drop over 30 within 15-21 studs: about 2181 studs of edge, drop over 50 within 15-21 studs: about 348 studs of edge | 800+ studs of 30-stud edge |  |
| combat ground is flat | pass | all within 6 studs of height | <= 6 studs over the ring |  |
| no monsters by camps and Waystones | pass | none within 45 studs of the ring | 45 studs clear |  |
| low and high level packs kept apart | pass | 160+ studs or a 25-stud cliff between them | level gap 5+ |  |
| no X or cross shapes from above | pass | none | no four-arm crossings, no crossing paths on one level | over and under, not an X on the ground: (-423, -86) rW.. and a1..; (-453, -17) v2.. and rootbridge..; (23, -226) rootfoot.. and rSW..; (31, -328) rootfoot.. and rNW.. |
| walk from any place to a Waystone | pass | 708 studs = 44 s walk, 27 s sprint, from Frog Pond | <= 45 s walk (reviewer: never 60 s back) |  |
| camera views see what they promise | pass | V1 Arrival: 3/3; V2 First roots: 1/1; V3 Rim Seat: 3/3; V4 Ring to the Elders: 2/2; V5 Root Bridge: 2/2; V6 Lantern Balcony: 3/3; V7 Crown Deck: 6/6; V8 Grey Cliff: 4/4 | every named target |  |
| small games for 1.0 | pass | 8 games of kinds Beacon, Defend, Escort, Launcher, Sequence, Slide | about 8, slides without gaps, 15 or fewer awake | awake at the busiest wave: forest_broken_cart 9, forest_cleansing_stone 10 |
| no plus shapes: paths, rivers, junctions | pass | none; steepest crossing 58 deg, Great Root Bridge / Ravine Ride | every crossing under 65 degrees, junctions T-shaped or offset |  |

**One narrow pass.** The v3 rule looks for a single beacon point, the top of Elder 1, from 20 points, and wants 80 %. This layout gets exactly 80 %. An earlier version got 75 %, and only the random tree positions had changed. Eight different tree layouts gave 80-90 % for Elder 1 and 85-90 % for any Elder. So it holds, but with no margin: keep the view lines in the generator free of trees when building. The blind points are deep under trees or under the Mist Falls cliff.

**What these checks can't show:** whether it is beautiful, real frame rate, fog, and whether G's crowns are thicker than my circles. The sight checks allow up to 60 studs of leaves in the way, the same as v3.
