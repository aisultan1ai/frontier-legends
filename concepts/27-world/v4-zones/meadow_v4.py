"""Meadow Fields v4: 1200 x 1200, levels 1-5, grown from the benchmark slice. Session H, 2026-12-23. Paper only.
Same format and checks as K's Forest and Iron Hills (zonelib.py, unchanged). World coordinates of the live Meadow Place:
the portal, camp, bowl, farm, mill and slice stay where they are.   Run: python3 meadow_v4.py   (K_NORENDER=1 = checks only)"""
import math, json, os
from zonelib import *

OAK = (-335, -131)
z = Zone("meadow", "MEADOW FIELDS: the land under the giant oak   (1200 x 1200, level 1-5)", 1200, 36, ("Giant oak", *OAK, 136), 3,
         dict(accent="#3F7A1F", rock="#A39A8A", lo=-20, hi=84, contour=10))
z.short = dict(forest_slime="slimes", meadow_rabbit="rabbits", wild_wolf="wolves", slime_king="Slime King")
z.legend_up = "bridge or steps"
def region(i, name, cx, cz, rx, rz, lv, col, ground, ws, magnet, lab):
    z.region(i, name, cx, cz, rx, rz, lv, col, 1, ws, magnet, ""); z.regions[-1].update(ground=ground, lab=lab)
region("A", "Portal Green", 0, 410, 200, 170, "1-2", "#9A7417", "#A6CF5E", "ws_meadow", "Traveller's Camp", (-112, 462))
region("B", "Slime Bowl", -10, 40, 185, 165, "2-3", "#2F7F3A", "#8CC458", "ws_bowl", "Slime Swarm", (-28, 24))
region("C", "Brookfarm", 390, 230, 210, 300, "1-3", "#B4561F", "#C6CC5C", "ws_farm", "Farmer Wil", (392, 222))
region("D", "Mill Ridge", 60, -360, 220, 220, "4-5", "#7A5A17", "#B4C262", "ws_mill", "Windmill", (60, -395))
region("E", "Oak Hill", -390, -170, 210, 330, "3-4", "#2C6B2A", "#84BE55", "ws_oak", "The giant oak", (-318, -486))
region("F", "Mirror Lake", -390, 370, 210, 200, "2-3", "#1F7385", "#97C96A", "ws_lake", "Fisher's Jetty", (-392, 306))
region("G", "Eagle Cliffs", 440, -360, 170, 220, "4-5", "#8A3A2A", "#A9B86C", "ws_cliffs", "Old Watchtower", (452, -322))

# ------------------------------------------------------------------ levels
z.poly("upland", 35, 9, [(-620, -620), (-150, -620), (-138, -420), (-160, -300), (-176, -205), (-206, -178), (-212, -10), (-216, 60), (-262, 104), (-330, 128), (-420, 120), (-500, 150), (-620, 170)], "West Upland y 35")
z.poly("ridge", 33, 10, [(-150, -620), (296, -620), (300, -470), (286, -330), (262, -226), (206, -186), (120, -170), (20, -166), (-70, -170), (-150, -190), (-180, -300)], "Mill Ridge y 33")
z.poly("cloud", 46, 40, [(-90, -620), (190, -620), (196, -520), (110, -462), (-20, -458), (-96, -520)], "Cloud Meadow y 46", rock=False)
z.poly("knoll", 53, 40, [(22, -276), (60, -296), (100, -276), (106, -244), (74, -218), (36, -222)], "Mill knoll y 53", rock=False)
z.poly("cliffs", 74, 8, [(318, -620), (620, -620), (620, -250), (560, -226), (500, -236), (452, -262), (392, -256), (344, -290), (330, -372), (340, -470)], "Eagle Cliffs y 74")
z.poly("cliff_step", 26, 12, [(330, -238), (420, -226), (520, -200), (620, -196), (620, -100), (520, -96), (420, -112), (340, -140)], "Goat Terrace y 26")
z.poly("slice_floor", 2, 7, [(-360, -49), (-331, -62), (-318, -76), (-305, -108), (-299, -124), (-284, -111), (-262, -114), (-236, -110), (-206, -117), (-206, -17), (-360, -17)], "slice floor y 2")
z.poly("slice_terrace", 16, 7, [(-296, -172), (-206, -172), (-206, -117), (-236, -110), (-262, -114), (-284, -111), (-299, -124), (-292, -152)], "slice terrace y 16")
z.poly("slice_hill", 36, 7, [(-372, -178), (-296, -172), (-292, -152), (-299, -128), (-311, -92), (-318, -76), (-331, -62), (-372, -46)], "Oak hill y 36")
z.poly("bowl", -6, 44, [(-120, -10), (-60, -44), (20, -44), (92, -10), (112, 50), (90, 104), (20, 138), (-60, 142), (-124, 104), (-146, 44)], "Slime Bowl y -6", rock=False)
z.poly("farm", 8, 60, [(170, 70), (290, 40), (430, 60), (520, 140), (500, 280), (400, 330), (250, 310), (165, 220)], "Brookfarm y 8", rock=False)
z.poly("sunhill", 20, 70, [(330, 370), (440, 350), (520, 410), (500, 500), (390, 520), (320, 460)], "Sunflower Hill y 20", rock=False)
z.poly("daisy", 13, 26, [(64, 380), (90, 372), (110, 386), (108, 406), (88, 416), (66, 404)], "Daisy Hill y 13", rock=False)
z.poly("lakebed", -9, 26, [(-490, 330), (-450, 282), (-380, 268), (-320, 290), (-296, 340), (-316, 398), (-380, 430), (-450, 416), (-486, 380)], "Mirror Lake bed", rock=False)

# ------------------------------------------------------------------ places
P, B = z.poi, z.bend
# A Portal Green
P("portal", "Portal to Greenhaven", 0, 365, "portal", "Arrive. The giant oak stands on its hill to the north-west.", ht=20, y=2)
P("camp", "Traveller's Camp", -48, 314, "camp", "Rest at the fire, buy and sell at the peddler's cart.", ht=14, y=2, big=True)
P("ws_meadow", "ws_meadow", 45, 330, "waystone", "Attune: respawn and fast travel.", y=2)
P("cross", "Crossroads Signpost", 0, 250, "landmark", "Boards at different heights name every sub-region.", ht=12, y=2, big=True)
P("stones", "Old Stone Circle", 112, 302, "ruin", "Seven stones, each hums a note; play them low to high for a chest.", ht=11, big=True)
P("daisy", "Daisy Hill", 88, 394, "play", "Slide down a hill white with daisies.", ht=9)
P("well", "Wishing Well", -102, 344, "play", "Drop a coin for a small blessing that lasts ten minutes.", ht=9)
P("lamb", "Lost Lamb", -118, 236, "event", "Event: walk a lamb back to the camp before the wolves smell it.", ht=5)
P("kite", "Kite Tree", 8, 470, "play", "A kite hangs in a lone birch; climb up and set it free.", ht=26, big=True)
P("hives", "Bee Meadow", -88, 540, "resource", "Six hives in flowers: honey, wax and angry bees.", ht=6)
P("picnic", "Picnic Oak", 132, 520, "resource", "Acorns and mushrooms under a wide old oak; a basket was forgotten.", ht=30, big=True)
P("wall", "Old Border Wall", 28, 560, "ruin", "A low broken wall; read the names of the first settlers.", ht=8)
P("dummy", "Straw Bandits", 172, 402, "play", "Hit five straw men in thirty seconds.", ht=8)
# B Slime Bowl
P("bowl", "Slime Bowl", -40, 60, "quest", "The low green heart of the zone (quest area). Zone event: Slime Swarm.", ht=8, y=-6, big=True)
P("ws_bowl", "ws_bowl", 40, 110, "waystone", "Attune: respawn and fast travel.")
P("ruin", "Sunken Ruinlet", 72, 14, "ruin", "Arches half under grass; turn two stones and the floor opens.", ht=15, big=True)
P("pond", "Reed Pond", -148, 2, "resource", "Healing herbs grow at the edge; a jetty for fishing.", ht=6)
P("king", "Slime King Hollow", -115, -72, "boss", "Slime King, level 5, sits in a mossy dip and calls small slimes.", ht=10, y=1)
P("bridge", "Stone Bridge", -170, 168, "ruin", "The brook runs under two mossy arches; look below for a satchel.", ht=12, y=3, big=True)
P("bubble", "Bubble Springs", 6, -62, "play", "Step on a spring as it swells and it throws you high.", ht=6)
P("stump", "Hollow Stump", 48, 186, "secret", "Crawl through a stump to a tiny room with a chest.", ht=7)
P("trail", "Shining Trail", -66, 172, "resource", "Slimes leave glittering gel on the stones each morning.", ht=4)
P("logs", "Mushroom Logs", 142, 118, "resource", "Rows of mushrooms on fallen trunks, a rabbit behind each one.", ht=5)
P("wfall", "Lace Falls", -190, 66, "landmark", "Thin water runs down the west scarp into a ferny bay.", ht=28)
P("moat", "Drowned Cart", 118, -52, "ruin", "A flour cart lost when the mill bridge fell; its strongbox is locked.", ht=6)
P("gatefront", "Rock Gate", -182, -30, "landmark", "Two rock towers. Step through and the oak fills the sky.", ht=20, y=2, big=True)
P("w7", "Buttercup Dip", 194, -88, "resource", "A yellow hollow full of butterflies and rabbits.", ht=4, y=4)
P("w5", "Clay Bank", -46, -122, "resource", "Dig clean clay for the town potter under the ridge.", ht=5, y=3)
P("ws_oak", "ws_oak", -160, -26, "waystone", "Attune: the stone outside the Rock Gate.", y=2)
# C Brookfarm
P("barn", "Brookfarm", 248, 150, "camp", "Farmer Wil and his quests; safe yard, well, haystacks.", ht=26, y=8, big=True)
P("ws_farm", "ws_farm", 188, 212, "waystone", "Attune: respawn and fast travel.")
P("wheat", "Wheat Sea", 268, 236, "quest", "Rabbits in the wheat: Wil's quest area.", ht=6)
P("scare", "Grumpy Scarecrow", 234, 212, "secret", "Bow to the scarecrow three times. Then look behind you.", ht=12)
P("sluice", "Ditch Sluice", 186, 78, "event", "Event: slimes block the ditch; clear them to water the field.", ht=6)
P("orchard", "Old Orchard", 346, 262, "resource", "Shake the trees for apples; one drops something else.", ht=18, big=True)
P("hay", "Hay Tower", 330, 92, "play", "Climb the bales and dive into the soft pile.", ht=16)
P("duck", "Duck Pond", 410, 128, "resource", "Feed the ducks and they show where the eggs are.", ht=4)
P("bees", "Farm Hives", 446, 214, "resource", "Honey for the tavern's cook.", ht=5)
P("warren", "Rabbit Warren", 468, 300, "secret", "One hole is big enough for you. Carrots, and a map scrap.", ht=5)
P("table", "Harvest Table", 262, 344, "event", "Event: bring five foods to the long table; everyone near gets a buff.", ht=6)
P("pump", "Giant Pumpkin", 190, 340, "landmark", "A pumpkin as big as a hut. Someone cut a door in it.", ht=16, big=True)
P("sun", "Sunflower Hill", 408, 424, "landmark", "Ride through sunflowers taller than you; they turn to watch.", ht=12, big=True)
P("maze", "Sunflower Maze", 500, 474, "play", "Find the middle of the flower maze: chest and a small view tower.", ht=14, big=True)
P("stile", "Forest Stile", 556, 372, "landmark", "Steps over the last wall; the dark forest begins behind it.", ht=8)
P("wagon", "Broken Wagon", 488, 40, "ruin", "Wolves scattered a trader's goods; gather them for a reward.", ht=8)
P("fox", "Fox Tracks", 556, 158, "secret", "Follow small prints through the grass to a buried pouch.", ht=3)
P("plough", "Rusted Plough", 306, 8, "ruin", "An old plough in a half-turned field; dig where it stopped.", ht=6)
P("fence", "Wolf Fence", 412, -44, "landmark", "Clawed posts mark where the wolves begin: level 3.", ht=8, big=True)
P("press", "Cider Press", 326, 508, "ruin", "Load apples, push the bar round three times, drink.", ht=10)
P("brookmouth", "Willow Bend", 226, 462, "landmark", "Willows hang over a quiet turn of the brook.", ht=26, big=True)
P("shrine", "Traveller's Lantern", 556, 262, "play", "Light the lantern at dusk: a glowing path shows a hidden cache.", ht=10)
P("bales", "Bale Run", 416, 548, "play", "Jump over rolling hay bales down the south slope.", ht=8)
P("frost", "Dew Meadow", 552, 548, "resource", "Rare dew herbs in the first light, gone by noon.", ht=4)
P("r2", "Farm Gate", 176, 168, "landmark", "A wide wooden gate, always open; Wil's name is on the board.", ht=12, y=7)
P("r6", "Riders' Trough", 292, -92, "camp", "Water the mount where three rides meet.", ht=8, y=6)
# D Mill Ridge
P("mill", "Windmill", 60, -250, "landmark", "Climb inside to the gallery and watch five sails go by.", ht=52, y=53, big=True)
P("miller", "Miller's Yard", 122, -218, "camp", "Rest, sell, and hear why the bridge fell.", ht=14, y=31, big=True)
P("ws_mill", "ws_mill", -4, -212, "waystone", "Attune: respawn and fast travel.")
P("wash", "Washed-out Bridge", 20, -150, "ruin", "Look up at the broken span; a rope still leads to the ridge.", ht=10, y=3)
P("chute", "Flour Chute", 204, -168, "play", "Slide down the old flour chute from the ridge to the meadow.", ht=20)
P("look", "Mill Lookout", 238, -238, "view", "The whole golden bowl below you, the oak across it.", ht=9, eye=9)
P("rows", "Barley Steps", -76, -226, "resource", "Grain on small terraces; larks fly up as you pass.", ht=5)
P("raid", "Raided Stores", -118, -304, "event", "Event: wolves raid the mill store; hold the door for a minute.", ht=10)
P("whistle", "Whistling Stones", 140, -330, "play", "Turn the holed stones until the wind plays three notes.", ht=14, big=True)
P("cloud", "Cloud Meadow", 48, -506, "landmark", "White cotton grass, and clouds at eye level.", ht=5, big=True)
P("seat", "Giant's Chair", 156, -548, "view", "Climb a stone chair made for someone much bigger.", ht=22, eye=8, big=True)
P("cache", "Smuggler's Grain", 222, -424, "secret", "A trapdoor under old sacks; a dry room with a chest.", ht=4)
P("larch", "Lightning Pine", -36, -404, "ruin", "A split pine still warm inside: take storm resin.", ht=34, big=True)
P("cairn", "Counting Cairn", -78, -552, "play", "Add a stone; every hundredth traveller gets a gift.", ht=8)
P("goats", "Goat Steps", 268, -548, "play", "Hop up goat ledges to a salt lick and a coin pot.", ht=18)
P("g7", "Gorge Edge", 264, -290, "view", "The ride leans over the gorge between ridge and cliffs.", ht=6, y=43, eye=7)
P("foxglove", "Foxglove Hollow", -166, -426, "resource", "Tall pink flowers in a dip; good for potions, bad for goats.", ht=5)
P("snare", "Old Snares", 24, -330, "resource", "Free the hares, take the rope and wire.", ht=4)
# E Oak Hill (the slice and the upland round it)
P("clear", "Slime Clearing", -250, -43, "landmark", "First fight under the oak: slimes on open grass.", ht=5, y=2)
P("ford", "Stepping Stones", -260, -77, "play", "Cross the stream stone by stone; birds fly up.", ht=4, y=2)
P("falls", "Oak Falls", -300, -78, "landmark", "Swim under 35 studs of falling water; look behind it.", ht=34, y=2, big=True)
P("terrace", "Wolf Terrace", -262, -132, "landmark", "Wolves rest in the open; the ground drops away beside them.", ht=5, y=16)
P("oak", "The Giant Oak", -322, -138, "landmark", "The zone's wonder. Walk round its roots and look up.", ht=108, y=36, big=True)
P("hollow", "Oak Hollow", -344, -112, "secret", "The opening in the roots: later the way to the Rabbit Kingdom.", ht=10, y=36)
P("spur", "Oak Viewpoint", -304, -101, "view", "Stand above the falls and see the whole Meadow.", ht=8, y=40, eye=6)
P("wood", "Woodcutter's Camp", -448, -36, "camp", "Rest by the saw pit; sell wood and hides.", ht=14, big=True)
P("spring", "Brook Spring", -462, -124, "resource", "The brook that feeds the falls starts here; drink to heal.", ht=5)
P("acorn", "Fallen Acorn", -404, -206, "play", "An acorn as big as a cart: push it down the slope into the pins.", ht=12, big=True)
P("sunset", "Sunset Seat", -552, -92, "view", "A bench at the western edge; best in the evening.", ht=6, eye=7)
P("sheep", "Sheepfold", -396, -330, "resource", "Shear the sheep, but close the gate behind you.", ht=6)
P("hut", "Shepherd's Hut", -492, -300, "camp", "A dry bed, a kettle, and a dog that finds lost things.", ht=13, big=True)
P("quarry", "Old Quarry", -528, -432, "ruin", "Cut blocks and a stuck crane; one wall hides crystals.", ht=16, big=True)
P("giant", "Sleeping Boulder", -254, -300, "ruin", "From one side it is a rock. From the other, a face.", ht=18, big=True)
P("birch", "Birch Walk", -290, -410, "resource", "White trunks in two rows; bark and herbs.", ht=24)
P("echo", "Echo Pit", -404, -468, "secret", "Shout into the hole. Climb down after the second echo.", ht=4)
P("beacon", "Cold Beacon", -230, -520, "event", "Event: relight the old beacon and keep it burning.", ht=18, big=True)
P("moor", "Heather Moor", -340, -556, "landmark", "Purple heather to the edge of the world.", ht=5, big=True)
P("cross_w", "Wayfarer's Cairn", -556, -546, "ruin", "The last pile of stones before the mountains.", ht=9)
P("log2", "Sawn Giant", -524, 20, "ruin", "A cut trunk with a path through it; count four hundred rings.", ht=14, big=True)
P("ferns", "Fern Steps", -330, 60, "resource", "Ferns on low steps above the bowl; snails and berries.", ht=6)
P("r12", "Lookback Bend", -262, -242, "landmark", "The ride turns and the whole oak stands over the pines.", ht=8, y=35)
P("r13", "Young Oaks", -368, -254, "resource", "Twelve saplings by the road; water one and it remembers you.", ht=12, y=35)
P("windposts", "Wind Posts", -452, -564, "landmark", "Carved posts sing when the wind turns west.", ht=12)
P("bell", "Bell Goat", -540, -192, "play", "Catch the goat with the bell before it reaches the ledge.", ht=4)
P("table2", "Moss Table", -546, 116, "resource", "A flat boulder set like a table: mushrooms, moss and a snail.", ht=6)
P("ws_upland", "ws_upland", -462, -338, "waystone", "Attune: respawn and fast travel.")
P("swing", "Rope Swing", -262, 34, "play", "Swing out over the scarp and let go above the leaf pile.", ht=20)
# F Mirror Lake
P("jetty", "Fisher's Jetty", -268, 322, "camp", "The fisher buys fish, sells bait, and tells tall stories.", ht=11, big=True)
P("ws_lake", "ws_lake", -240, 262, "waystone", "Attune: respawn and fast travel.")
P("isle", "Willow Isle", -392, 344, "secret", "Swim or hop the lilies to a tiny island with a stone chest.", ht=26, y=5, big=True)
P("lilies", "Lily Bay", -470, 432, "resource", "Pick lilies; one of them is asleep and bites.", ht=4)
P("reeds", "Reed Maze", -508, 268, "play", "Paths of planks through tall reeds; three wrong turns, one frog.", ht=9)
P("heron", "Heron Point", -536, 372, "view", "Flat rocks where herons fish; the oak doubles in the water.", ht=6, eye=7)
P("boat", "Sunken Boat", -328, 440, "ruin", "Dive for a lunch box, a boot and a silver bell.", ht=8)
P("frogs", "Frog Choir", -214, 400, "play", "Five frogs, five notes; repeat their song.", ht=4)
P("mirror", "Mirror Stones", -424, 520, "landmark", "Two tall stones: at noon their reflections touch.", ht=16, big=True)
P("cave", "Otter Cave", -472, 196, "secret", "Behind the reeds the bank opens; otters stole something shiny.", ht=5)
P("oldmill", "Toy Boats", -184, 300, "play", "Race a leaf boat down the brook against the clock.", ht=3)
P("camp2", "Night Camp", -300, 540, "ruin", "A cold fire, three bedrolls, one diary.", ht=7)
P("puddle", "Puddle Jump", -198, 498, "play", "Seven puddles, seven jumps, dry boots win.", ht=3)
P("wine", "Berry Bank", -560, 482, "resource", "Blackberries along the south-west wall.", ht=5)
P("lwillow", "Great Willow", -318, 220, "landmark", "Walk behind its curtain of leaves by the lake road.", ht=34, big=True)
P("step", "Lake Steps", -430, 104, "landmark", "The ride drops from the upland and the lake opens in front.", ht=8, y=30, big=True)
P("drum", "Rain Drum", -536, 566, "play", "Hollow logs of different lengths: drum for rain.", ht=8)
# G Eagle Cliffs
P("tower", "Old Watchtower", 448, -404, "view", "Climb to the broken top: the best view in the Meadow.", ht=44, y=74, eye=40, big=True)
P("ws_cliffs", "ws_cliffs", 386, -352, "waystone", "Attune: respawn and fast travel.")
P("nest", "Eagle's Nest", 556, -508, "secret", "Climb the last rock while the eagle is away.", ht=20)
P("rope", "Rope Bridge", 316, -452, "play", "Cross the gorge between ridge and cliffs on old ropes.", ht=6, y=62, deck=True)
P("alpha", "Alpha's Rock", 548, -300, "event", "Event: a veteran wolf answers the horn hanging here.", ht=12, big=True)
P("signal", "Signal Fire", 420, -524, "quest", "Light it and the town answers with a horn.", ht=12, big=True)
P("statue", "Fallen Captain", 508, -424, "ruin", "A broken stone captain; return the sword to his hand.", ht=12)
P("bloom", "Cliff Flowers", 396, -286, "resource", "Blue flowers on the very edge; pick them carefully.", ht=4)
P("chimes", "Wind Chimes", 486, -566, "play", "Shoot five chimes in one gust.", ht=12)
P("seat2", "Edge Bench", 486, -262, "view", "Farm, forest and sunflowers far below your boots.", ht=5, eye=7)
P("terr", "Goat Terrace", 468, -152, "landmark", "A green shelf halfway up; goats judge you.", ht=6, y=26, big=True)
P("cavern", "Wind Cave", 356, -166, "secret", "A cave that breathes. Bring a torch.", ht=6)
P("g6", "Windy Corner", 330, -330, "landmark", "Three bent pines show where the wind lives.", ht=22, y=58)
P("rubble", "Rockfall", 560, -120, "ruin", "A cliff came down here; crystals shine between the blocks.", ht=12)

for i, x, v, *y in [("r1", 96, 206, 3), ("r3", 312, 176, 8), ("r4", 366, 96, 7), ("r5", 346, -34, 4), ("r7", 268, -150, 17), ("r8", 190, -210, 31), ("r9", 40, -194, 33), ("r10", -74, -202, 33),
                    ("r11", -160, -246, 34), ("r14", -478, -202, 35), ("r15", -500, -96, 35), ("r17", -452, 40, 35), ("r19", -376, 170, 14), ("r20", -290, 252, 3), ("r21", -86, 210, 2),
                    ("w1", -186, 112, 3), ("w2", -182, 28, 3), ("w4", -160, -114, 3), ("w6", 76, -112, 3),
                    ("g1", 398, -146, 26), ("g2", 532, -150, 29), ("g2b", 588, -192, 44), ("g3", 580, -266, 60), ("g4", 512, -330, 74), ("g5", 352, -410, 72),
                    ("s1", 268, 300, 7), ("s2", 330, 372, 15), ("s3", 446, 480, 19), ("s4", 380, 566, 8), ("s5", 262, 508, 4), ("s6", 150, 462, 3), ("s7", -30, 432, 2), ("s8", -150, 356, 2), ("j1", -218, 318, 3),
                    ("t1", -224, -46, 2), ("t2", -272, -106, 9), ("t3", -276, -122, 16), ("t4", -286, -154, 17), ("t5", -314, -152, 36), ("o1", -372, -150, 36)]:
    B(i, x, v, y[0] if y else None)

# ------------------------------------------------------------------ ways
W = z.way
W("road", 16, "ground", "portal", "cross", name="Portal Road")
W("road", 16, "ground", "cross", "r1", "r2", "barn", "r3", "r4", "r5", "r6", "r7", "r8", "miller", "r9", "r10", "r11", "r12", "r13", "r14", "r15", "wood", "r17", "step", "r19", "r20", "ws_lake", "bridge", "r21", "cross", name="Grand Ride")
W("road", 14, "ground", "bridge", "w1", "w2", "gatefront", "w4", "w5", "w6", "w7", "r6", name="Gate Ride")
W("road", 14, "ground", "r6", "g1", "terr", "g2", "g2b", "g3", "g4", "tower", "g5", "g6", "g7", "r8", name="Cliff Ride")
W("road", 14, "ground", "r2", "ws_farm", "s1", "s2", "sun", "s3", "s4", "s5", "s6", "s7", "s8", "j1", "ws_lake", name="Sunflower Ride")
T = lambda *a: W("trail", 6, "ground", *a)
T("portal", "ws_meadow", "stones", "r1"); T("portal", "camp", "cross"); T("camp", "well", "s8"); T("cross", "lamb", "r21"); T("kite", "hives", "wall", "picnic", "s5"); T("s7", "kite", "wall"); T("ws_meadow", "daisy", "s6"); T("stones", "dummy", "s6"); T("stones", "pump", "table", "s1")
T("cross", "stump", "ws_bowl", "bowl", "pond", "w2"); T("r21", "trail", "bowl"); T("ws_bowl", "ruin", "bubble", "w5"); T("bowl", "king", "w4"); T("king", "pond"); T("bubble", "king"); T("ruin", "logs", "moat", "w6"); T("w1", "wfall", "w2"); T("w2", "ws_oak"); T("w6", "wash")
T("logs", "sluice", "barn"); T("barn", "wheat", "orchard", "warren", "stile", "maze", "s3"); T("ws_farm", "scare", "wheat"); T("r3", "duck", "bees", "warren"); T("r4", "hay", "barn"); T("r4", "duck", "fox", "shrine", "warren"); T("r5", "plough", "sluice"); T("r5", "fence", "wagon", "fox"); T("fence", "rubble", "g2"); T("s4", "bales", "frost", "maze"); T("s4", "press", "s5"); T("s5", "brookmouth", "s6"); T("table", "brookmouth")
T("miller", "mill", "ws_mill", "r9"); T("r10", "rows", "ws_mill"); T("r11", "raid", "snare", "whistle", "g7"); T("r8", "look"); T("look", "g7"); T("miller", "whistle", "cache", "rope"); T("raid", "larch", "cairn", "cloud", "seat", "goats", "cache"); T("larch", "snare"); W("trail", 6, "stair", "wash", "r9", name="Rope climb"); W("trail", 6, "stair", "chute", "w7", name="Flour Chute"); W("trail", 6, "stair", "chute", "r8", name="Chute steps")
W("trail", 6, "bridge", "rope", "g5", name="Rope Bridge")
T("gatefront", "t1", "clear", "ford", "t2", "t3", "terrace", "t4"); W("trail", 7, "stair", "t4", "t5", name="Oak Steps"); T("t5", "oak", "spur"); T("ford", "falls"); T("oak", "hollow", "o1", "r14"); T("t5", "o1"); T("o1", "acorn", "r13"); T("wood", "spring", "r14"); T("r15", "sunset", "log2", "table2", "r17"); T("wood", "swing", "ferns", "step")
T("r13", "sheep", "ws_upland", "hut", "bell", "sunset"); T("sheep", "birch", "giant", "r12"); T("birch", "foxglove", "raid"); T("hut", "quarry", "echo", "birch", "beacon", "cairn"); T("quarry", "cross_w", "windposts", "moor", "beacon"); T("echo", "moor")
T("jetty", "boat", "camp2", "mirror", "lilies", "heron", "reeds", "cave", "r19"); T("r20", "lwillow", "r19"); T("bridge", "oldmill", "j1"); T("frogs", "boat"); T("j1", "jetty"); T("hives", "puddle", "camp2"); T("lilies", "wine", "heron"); T("mirror", "drum", "wine"); T("puddle", "frogs")
T("g6", "bloom"); T("g6", "ws_cliffs", "tower"); T("tower", "statue", "nest", "chimes", "signal", "g5"); T("g4", "alpha"); T("g4", "seat2"); T("statue", "alpha"); T("g1", "cavern", "r7")
S = lambda *a: W("secret", 4, "ground", *a)
S("boat", "isle")
for i, r_ in dict(w7="C", g6="G", r12="E", puddle="F", foxglove="E", w5="B", r6="C", ws_upland="E", gatefront="E", ws_oak="E", clear="E", wfall="B", pump="C", dummy="A", brookmouth="C", picnic="A", step="F", ferns="F", swing="E", lwillow="F", frogs="F", oldmill="F", lamb="A", chute="D", look="D", fence="C", rubble="G", cavern="G", rope="G", goats="D", giant="E", beacon="E", cairn="D", log2="E", bridge="B", well="A", trail="B", raid="D", wash="D", moat="B").items(): z.nodes[i]["region"] = r_

# ------------------------------------------------------------------ monsters: about 105 in the zone; at most about 15 awake at one spot (they sleep beyond 80 studs)
M = z.mob
for i, x, v, lv, r in [("Spawn_Slime_Green", 60, 262, "1-2", 14), ("Spawn_Slime_West", -104, 84, "2-3", 16), ("Spawn_Slime_East", 22, 48, "2-3", 16), ("Spawn_Slime_North", -62, -14, "2-3", 16), ("Spawn_Slime_Field", 158, 26, "1-3", 14), ("Spawn_Slice_Slime", -250, -43, "2-3", 14),
                       ("Spawn_Slime_Lake", -350, 482, "2-3", 14), ("Spawn_Slime_Reeds", -512, 310, "2-3", 13), ("Spawn_Slime_Willow", 182, 428, "1-2", 14), ("Spawn_Slime_South", -28, 516, "1-2", 14)]: M(i, "forest_slime", x, v, 5, lv, r)
for i, x, v, lv, r in [("Spawn_Rabbit_Green", -74, 262, "1-2", 12), ("Spawn_Rabbit_South", 398, 306, "1-2", 14), ("Spawn_Rabbit_North", 274, 56, "1-2", 14), ("Spawn_Rabbit_Orchard", 334, 222, "1-2", 13), ("Spawn_Rabbit_Wheat", 278, 212, "1-2", 14), ("Spawn_Rabbit_Daisy", 134, 362, "1-1", 12), ("Spawn_Rabbit_Dew", 508, 540, "1-2", 14), ("Spawn_Rabbit_Moor", -290, -520, "1-2", 14), ("Spawn_Rabbit_Cotton", 96, -476, "1-2", 14), ("Spawn_Rabbit_Camp", -252, 474, "1-2", 13)]: M(i, "meadow_rabbit", x, v, 3, lv, r)
for i, x, v, lv, r in [("Spawn_Wolf_Fence", 444, 4, "3-4", 14), ("Spawn_Slice_Wolf", -243, -140, "3-4", 13), ("Spawn_Wolf_Ridge", -46, -470, "4-5", 14), ("Spawn_Wolf_Upland", -424, -404, "4-5", 14), ("Spawn_Wolf_Cliffs", 570, -372, "4-5", 14), ("Spawn_Wolf_Stile", 528, 92, "3-4", 14), ("Spawn_Wolf_Quarry", -496, -494, "4-5", 14), ("Spawn_Wolf_Gorge", 170, -428, "4-5", 14), ("Spawn_Wolf_Signal", 472, -496, "4-5", 14)]: M(i, "wild_wolf", x, v, 3, lv, r)
M("Spawn_SlimeKing", "slime_king", -115, -70, 1, "5-5", 14, True, note="respawn 300 s")
# Healing herbs: the ten live ones (three shifted out of the new brook) and three for Wil's ditch quest (session E, 2026-12-23)
HERBS = [(-190, 142), (-146, 116), (-132, 44), (-120, -20), (-60, 150), (-40, 170), (60, 70), (120, 85), (180, 115), (215, 135)] + [(206, 101), (230, 104), (250, 86)]
# World chests (session I, 2026-12-23). The number is the key in every player's day list: NEVER renumber or reuse one; add new chests at the end.
CHESTS = {1: ("stump", 4, 3), 2: ("ruin", 5, -4), 3: ("moat", 4, 4), 4: ("wall", 6, 5), 5: ("picnic", -5, 5), 6: ("falls", -8, -3), 7: ("hollow", 0, 0), 8: ("scare", 4, -4), 9: ("warren", 4, 4), 10: ("fox", 3, 4), 11: ("maze", 0, 5), 12: ("wagon", 5, 3),
          13: ("isle", 3, 4), 14: ("cave", -4, 0), 15: ("boat", 4, 3), 16: ("camp2", 5, 3), 17: ("cache", 3, 3), 18: ("larch", 4, 4), 19: ("seat", 4, 5), 20: ("quarry", 6, 4), 21: ("echo", 3, 4), 22: ("giant", 5, 5), 23: ("cross_w", 4, 4), 24: ("acorn", 6, 3),
          25: ("nest", 3, 3), 26: ("cavern", 0, 4), 27: ("statue", 5, 4), 28: ("rubble", 5, 4)}
def chests(): return [dict(number=k, name=f"Chest_{k}", place=i, at=z.nodes[i]["name"], x=z.nodes[i]["x"] + a, z=z.nodes[i]["z"] + b, chunk=next((c["n"] for c in CHUNKS if c["box"][0] <= z.nodes[i]["x"] <= c["box"][1] and c["box"][2] <= z.nodes[i]["z"] <= c["box"][3]), 0)) for k, (i, a, b) in CHESTS.items()]
def awake_peak():
    """Most monsters that can be awake for one player standing anywhere (sleep distance 80, plus half a ring)."""
    return max((sum(q["count"] for q in z.spawn4 if math.hypot(q["x"] - x, q["z"] - v) < 80 + q["radius"] / 2), x, v) for x in range(-560, 561, 10) for v in range(-560, 561, 10))

# ------------------------------------------------------------------ water, pads, kept view lines
z.stream("Hill Brook", [(-468, -120), (-420, -110), (-364, -104), (-333, -95), (-316, -84)], 6, 3)
z.stream("Oak Stream", [(-296, -78), (-274, -66), (-262, -76), (-246, -90), (-228, -96), (-206, -100), (-184, -97), (-156, -84), (-146, -54), (-148, -20)], 8, 4)
z.stream("Bowl Brook", [(-157, 16), (-163, 60), (-164, 110), (-176, 160), (-196, 206), (-206, 258), (-236, 292), (-300, 320)], 8, 4)
z.stream("Farm Ditch", [(420, 128), (330, 122), (262, 98), (186, 88), (120, 70), (96, 40)], 5, 3)
z.stream("Willow Brook", [(606, 322), (548, 318), (500, 330), (420, 356), (300, 396), (236, 446), (196, 500), (190, 620)], 7, 3)
z.fx += [dict(kind="pond", x=-300, z=-78, r=13), dict(kind="pond", x=-148, z=0, r=20), dict(kind="pond", x=422, z=126, r=17), dict(kind="pond", x=-228, z=392, r=9)]      # last one: Frog Choir
LAKE = [(round(-392 + (92 + 7 * math.sin(3 * a) + 4 * math.sin(5 * a + 1)) * math.cos(a), 1), round(348 + (76 + 6 * math.sin(3 * a + 2)) * math.sin(a), 1)) for a in [i * math.pi / 24 for i in range(48)]]
z.pad(-392, 344, 16, 5, 14)
for x, v, r, y in [(0, 365, 26, 2), (-48, 314, 30, 2), (0, 250, 18, 2), (-115, -70, 26, 1), (248, 150, 34, 8), (122, -218, 18, 31), (60, -250, 20, 53), (-335, -131, 26, 36), (-448, -36, 20, 33), (448, -404, 24, 74), (-268, 322, 14, 3), (-492, -300, 16, 34), (-250, -43, 18, 2), (-243, -140, 15, 16)]: z.pad(x, v, r, y)
for q in z.spawn4:
    if not q["elite"] and "Slice" not in q["id"]: z.pad(q["x"], q["z"], q["radius"], None, 8)
z.corridors += [((0, 365), OAK, 20), ((0, 250), OAK, 16), ((-182, -30), OAK, 16), ((248, 150), OAK, 12), ((0, 365), (60, -250), 14), ((408, 424), (0, 60), 12), ((-536, 372), OAK, 16), ((-268, 322), OAK, 12), ((448, -404), (0, 0), 14), ((238, -238), OAK, 14), ((-450, 104), (-400, 360), 14), ((112, 302), OAK, 10), ((48, -506), OAK, 12)]
z.keepouts += [(6, -62, 42), (*OAK, 52), (-40, 60, 100), (60, -250, 44), (268, 236, 52), (408, 424, 64), (500, 474, 36), (-250, -43, 22), (-243, -140, 18), (48, -506, 40), (-340, -556, 40), (448, -404, 30), (0, 365, 34)]
WD = z.wood
WD("south_wood_w", -250, 566, 330, 34, 19, dict(OakM=3, OakL=2, BirchM=2)); WD("south_wood_e", 300, 572, 290, 30, 19, dict(OakM=3, OakL=2, BirchM=2)); WD("east_wood", 572, 60, 34, 520, 19, dict(FirL=3, FirM=2, OakL=2)); WD("west_wood", -574, 100, 32, 500, 20, dict(OakL=3, OakM=2, FirL=1)); WD("north_wood", 0, -580, 600, 26, 18, dict(FirL=3, FirM=3))
WD("green_groves", 20, 420, 190, 120, 44, dict(OakM=2, BirchL=2, BirchM=2)); WD("camp_grove", -170, 330, 60, 70, 26, dict(OakL=2, OakM=2, BirchM=2)); WD("bowl_rim", 0, 60, 190, 170, 50, dict(OakS=2, BirchM=2, OakM=1)); WD("bowl_grove", 150, 10, 44, 60, 24, dict(OakL=2, BirchM=2))
WD("orchard_rows", 352, 268, 44, 40, 18, dict(OakS=1)); WD("farm_break", 470, 170, 60, 150, 32, dict(OakM=2, BirchL=2)); WD("willow_bend", 226, 440, 70, 60, 27, dict(BirchL=2, OakM=2)); WD("maze_wood", 540, 440, 40, 110, 26, dict(OakM=2, BirchM=2))
WD("lake_w", -530, 330, 50, 160, 26, dict(OakM=2, BirchL=3, BirchM=2)); WD("lake_n", -400, 210, 120, 40, 26, dict(OakM=2, BirchM=3)); WD("lake_s", -380, 490, 150, 50, 28, dict(BirchL=3, OakL=1, BirchM=2))
WD("slice_oaks", -318, -36, 38, 18, 13, dict(OakM=2, OakL=1, BirchM=1)); WD("slice_pines", -240, -160, 40, 12, 10, dict(FirL=2, FirM=2)); WD("oak_back", -400, -140, 30, 60, 22, dict(BirchM=2, OakM=1)); WD("upland_wood", -480, -170, 90, 110, 27, dict(OakL=2, FirL=1, BirchL=1)); WD("upland_n", -400, -400, 170, 130, 40, dict(FirL=2, FirM=2, BirchL=2)); WD("birch_walk", -290, -412, 60, 26, 13, dict(BirchL=3, BirchM=2)); WD("wood_camp", -470, 30, 90, 70, 26, dict(OakL=3, OakM=2))
WD("ridge_pines", -60, -380, 100, 120, 34, dict(FirL=3, FirM=2)); WD("ridge_e", 200, -400, 80, 130, 34, dict(FirL=2, FirM=2, OakM=1)); WD("cliff_pines", 480, -420, 130, 160, 38, dict(FirL=3, FirM=3)); WD("terrace_pines", 470, -160, 130, 36, 25, dict(FirL=2, FirM=3)); WD("mid_east", 260, -30, 90, 60, 36, dict(OakM=2, BirchM=2))

z.boss, z.portal, z.start = "king", "portal", "cross"
z.build(dict(N=26, S=12, W=20, E=12))
for q in (LAKE,): z.wmask[(poly_sd(z.X, z.Z, q) > 0) & (np.hypot(z.X + 392, z.Z - 344) > 22)] = 1
z.plant()
z.put("GiantOak", *OAK, y=35, yaw=-80, scale=1.25, group="hero", height=112, note="try at 1.25 scale"); z.put("Windmill2", 60, -250, y=53, scale=1.5, group="hero", tag="Spin on Sails"); z.put("Waterfall", -313.5, -84, y=36, yaw=-113, group="water", drop=35); z.put("Barn", 250, 150, y=8, group="reuse"); z.put("Watchtower", 448, -404, y=74, group="new_build", height=44)
z.put("LaceFalls", -206, 66, y=32, yaw=-90, group="water", drop=28); z.put("RopeBridge", 324, -444, y=62, group="new_build", length=60)
z.cliffs(["upland", "ridge", "cliffs", "cliff_step", "slice_floor", "slice_terrace", "slice_hill"], [(24, "CliffWall", 17), (46, "CliffTall", 17), (999, "CliffMassTall", 44)])
for n, k, x, v, r in [("king_rocks", ["BoulderA", "BoulderB"], -115, -70, 34), ("bowl_rocks", ["BoulderB", "BoulderD"], -20, 60, 150), ("gate_rubble", ["BoulderA", "BoulderB", "BoulderC"], -196, -60, 50), ("scarp_rubble", ["BoulderA", "BoulderB", "BoulderD"], -196, 60, 60), ("cliff_foot", ["BoulderA", "BoulderB", "BoulderD"], 420, -200, 130), ("cliff_top", ["BoulderA", "BoulderB"], 470, -420, 140), ("ridge_rocks", ["BoulderB", "BoulderD"], 60, -360, 190), ("upland_rocks", ["BoulderA", "BoulderD"], -400, -320, 190), ("lake_rocks", ["BoulderB", "BoulderD"], -390, 350, 130), ("quarry", ["BoulderA", "BoulderB"], -528, -432, 40)]:
    z.scatter(n, k, 12 if r < 70 else 24, x, v, r, gap=9)

# ------------------------------------------------------------------ views, loop, checks
wonder = [("Giant oak, crown", *OAK, 136), ("Giant oak, west crown", -365, -131, 112), ("Giant oak, south crown", -335, -101, 112), ("Giant oak, east crown", -305, -131, 112)]
z.targets = [("Giant oak", *OAK, 132), ("Windmill sails", 60, -250, 100)] + [(n["name"], n["x"], n["z"], n["y"] + n["ht"]) for n in z.nodes.values() if n["name"]]
V = lambda i, n, eye, up, tgt, sees, close, mid, far: z.views4.append(dict(id=i, node=n, eye=[eye[0], round((z.ground_y(*eye) if up is None else up) + 6, 1), eye[1]], target=tgt, fov=70, sees=sees, close=close, middle=mid, far=far))
V("V1 Arrival", "portal", (0, 352), None, [-200, 60, 60], ["Giant oak", "Crossroads Signpost"], "daisies, camp smoke", "signpost and the road's first bend", "the giant oak on its hill")
V("V2 Rock Gate", "gatefront", (-168, -30), None, [-322, 50, -110], ["Giant oak"], "rock towers, flowers", "slime clearing, falls", "the oak above everything")
V("V3 Oak Viewpoint", "spur", (-303, -99), 40, [0, 0, 60], ["Slime Bowl", "Windmill sails", "Crossroads Signpost"], "flowers on the rock edge", "stream, clearing, gate", "bowl, mill and farm")
V("V4 Sunflower Hill", "sun", (420, 436), None, [120, 10, 100], ["Windmill sails", "Brookfarm"], "sunflower heads", "farm and wheat", "mill on the ridge, oak on the left")
V("V5 Lake", "heron", (-540, 376), None, [-392, 40, 200], ["Willow Isle", "Giant oak"], "flat rocks, reeds", "island and its reflection", "the oak doubled in the water")
V("V6 Watchtower", "tower", (446, -400), 112, [0, 0, 20], ["Windmill sails", "Slime Bowl", "Giant oak", "Brookfarm", "Sunflower Hill"], "broken battlement", "ridge and mill", "the whole Meadow")
LOOP = ["cross", "r1", "r2", "barn", "r3", "r4", "r5", "r6", "r7", "r8", "miller", "r9", "r10", "r11", "r12", "r13", "r14", "r15", "wood", "r17", "step", "r19", "r20", "ws_lake", "bridge", "r21", "cross"]
BOSSES = [("king", "Slime King", 3), ("oak", "Giant oak (wonder)", 2), ("tower", "Old Watchtower", 2)]
LEVELS = [("bowl and lake, below 0", -40, 0), ("meadow, 0 to 12", 0, 12), ("terraces, 12 to 26", 12, 26), ("upland and ridge, 26 to 50", 26, 50), ("Eagle Cliffs, above 60", 60, 200)]

# Build order: each chunk is a finished piece the owner can walk through.
CHUNKS = [dict(n=1, name="Oak Hill slice", box=[-372, -206, -178, -8], why="The benchmark. Terrain is built; waits for G's kit.", opens="gate to viewpoint", regions="E", closed_by="rock banks round the slice"),
          dict(n=2, name="First minutes: portal, camp, bowl, Rock Gate", box=[-208, 176, -152, 592], why="What every new player sees first. Joins the slice to the portal.", opens="Portal Road, Gate Ride to the oak", regions="A B", closed_by="old Meadow outside the box until chunks 3 and 4"),
          dict(n=3, name="Brookfarm and Sunflower Hill", box=[170, 600, -60, 600], why="Wil's quests, golden fields; second quest stop.", opens="Sunflower Ride, east half", regions="C", closed_by="fallen willow across the ride at Willow Bend"),
          dict(n=4, name="Mirror Lake", box=[-600, -206, 110, 600], why="The new mood of the zone: water. Also finishes the south edge.", opens="Sunflower Ride closes: first full riding loop", regions="F A", closed_by="rockfall on the Lake Steps"),
          dict(n=5, name="Mill Ridge", box=[-160, 310, -600, -130], why="Level 4-5 ground and the second landmark.", opens="east half of the Grand Ride", regions="D", closed_by="landslide west of Barley Steps; rope bridge cut"),
          dict(n=6, name="West Upland", box=[-600, -150, -600, 110], why="The land behind the oak; closes the big ride.", opens="Grand Ride closes: about 2,500 studs", regions="E", closed_by="fallen pines at Windy Corner and Goat Terrace"),
          dict(n=7, name="Eagle Cliffs", box=[310, 600, -600, -60], why="Highest ground and the last view; needs the watchtower and rope bridge.", opens="Cliff Ride", regions="G", closed_by="none, zone complete")]
REUSE = dict(keep_in_place=["Portal_Greenhaven, both ZoneArrival pads, SafeZone_Camp", "ws_meadow, ws_bowl, ws_farm", "Wil and the barn yard", "area_meadow (-40, 60) r 120 and area_farm_fields (260, 230) r 55", "3 Slime Swarm event sites, 10 herbs (two shift a few studs out of the new brook), Slime King", "windmill at (60, -250)"],
             restyle=["peddler cart, stone bridge, standing stones, ruinlet, signpost, reeds and jetty: keep if they pass next to G's new kit, else G redraws them"],
             remove=["old ForestFir, ForestOak and TreeTown trees", "all hedgerows, thorn walls and bush rows used as edges", "PhaseWalls inside the zone, washed-out-bridge and landslide closures", "wheat painted with the old grass", "old MeadowHorizon if it clashes with the new kit"],
             moved=["Spawn_Slime_Green (80, 250) to (60, 262)", "Spawn_Slime_West (-100, 90) to (-104, 84)", "Spawn_Slime_East (40, 50) to (22, 48)", "Spawn_Slime_North (-60, -10) to (-62, -14)", "Spawn_Slime_Field (170, 90) to (158, 26)", "Spawn_Rabbit_Green (-80, 220) to (-74, 262)", "Spawn_Rabbit_South (300, 190) to (398, 306)", "Spawn_Rabbit_North (300, 60) to (274, 56)", "Spawn_Rabbit_Orchard (260, 300) to (334, 222)", "Spawn_Wolf_Fence (370, -60) to (444, 4)"],
             new_data=["Waystones: ws_oak, ws_mill, ws_lake, ws_cliffs, ws_upland", "NPCs later: Miller, fisher, woodcutter, shepherd", "small games: session I writes them (SMALL-GAMES.md); the Slime Swarm is data only, its service is not written yet"])

# What each place needs at launch. Rule: no prompt may appear that does nothing.
V1_GAMES = ("stones", "well", "lamb", "bubble", "chute", "raid", "frogs", "signal")            # coordinator, 2026-12-23: small games and events for version 1.0
CODE = ("play", "event", "secret")
READY = {"hollow", "isle", "cave", "cavern", "moat", "swing", "ford", "maze", "reeds", "goats", "hay"}      # fun from shape alone: climb, jump, hide, swim
def need(i, q):
    if i in V1_GAMES: return "small game for 1.0"
    if i == "bowl" or q["type"] not in CODE + ("quest",): return "ready"
    if i in READY or i == "wheat": return "ready"
    return "small game for 1.0" if i in V1_GAMES else "scenery at 1.0: chest, herbs or a view, no prompt"
def crossings():
    """Where a route meets water: each needs a bridge, ford or stones."""
    out = []; o = lambda u, v, w: (v[0] - u[0]) * (w[1] - u[1]) - (v[1] - u[1]) * (w[0] - u[0])
    for c in z.chains:
        for w in z.water:
            for a, b in zip(c["pts"], c["pts"][1:]):
                for p, q in zip(w["pts"], w["pts"][1:]):
                    if o(a, b, p) * o(a, b, q) < 0 and o(p, q, a) * o(p, q, b) < 0 and all(math.hypot(a[0] - k["x"], a[1] - k["z"]) > 18 for k in out):
                        out.append(dict(x=round(a[0]), z=round(a[1]), water=w["name"], route=c["name"] or " > ".join(c["ids"][:2]), kind="bridge or shallow ford, 16 wide" if c["kind"] == "road" else "stones or plank"))
    return out

def svg(px, pz, S, P_, when):
    o = []
    if when == "under":
        o.append(f'<polygon points="{P_(LAKE)}" fill="#58AECF" stroke="#E9DDB2" stroke-width="{5*S:.1f}"/><ellipse cx="{px(-392)}" cy="{pz(344)}" rx="{21*S}" ry="{17*S}" fill="#8CC458" stroke="#E9DDB2" stroke-width="{4*S:.1f}"/>')
        import random as _r; q = _r.Random(5)
        for cx, cz, rx, rz, col, n, s in [(408, 424, 78, 58, "#F4C22B", 230, 2.6), (500, 474, 32, 28, "#F4C22B", 90, 2.6), (268, 236, 50, 46, "#E3C65A", 150, 2.2), (-76, -226, 40, 14, "#E3C65A", 60, 2.0), (-340, -556, 74, 24, "#A97BC2", 110, 2.4), (48, -506, 60, 32, "#FFFFFF", 90, 2.0), (88, 394, 30, 24, "#FFFFFF", 50, 1.9)]:
            for _ in range(n):
                a, r = q.uniform(0, 6.283), math.sqrt(q.random()); x, v = cx + rx * r * math.cos(a), cz + rz * r * math.sin(a)
                if z.near(z.path_d, x, v) > 3: o.append(f'<circle cx="{px(x)}" cy="{pz(v)}" r="{s*S:.1f}" fill="{col}" stroke="#6b5a1a" stroke-opacity=".35" stroke-width=".6"/>')
    else:
        x, y = px(OAK[0]), pz(OAK[1]); o.append(f'<circle cx="{x}" cy="{y}" r="{44*S}" fill="#2F7A2C" fill-opacity=".42" stroke="#1C4F1B" stroke-width="3" stroke-dasharray="3 6" stroke-linecap="round"/><circle cx="{x}" cy="{y}" r="{11*S}" fill="#7A5232" stroke="#3A2513" stroke-width="3"/>')
        x, y = px(60), pz(-250); o.append(f'<circle cx="{x}" cy="{y}" r="{10*S}" fill="#F3EAD6" stroke="#5A3A22" stroke-width="3"/>' + "".join(f'<path d="M{x} {y} l{24*S*math.cos(math.radians(a)):.1f} {24*S*math.sin(math.radians(a)):.1f}" stroke="#8A5A34" stroke-width="4"/>' for a in range(-90, 270, 72)))
        o.append(f'<path d="M{px(-313)} {pz(-92)} L{px(-309)} {pz(-77)}" stroke="#E8F7FF" stroke-width="{7*S:.1f}"/><path d="M{px(-207)} {pz(58)} L{px(-207)} {pz(74)}" stroke="#E8F7FF" stroke-width="{5*S:.1f}"/>')
        o.append(f'<rect x="{px(-372)}" y="{pz(-178)}" width="{166*S:.1f}" height="{170*S:.1f}" fill="none" stroke="#B3202A" stroke-width="2.5" stroke-dasharray="10 6"/>'); shade_text(o, px(-289), pz(-184), "benchmark slice (built)", 11, "#B3202A")
        o.append(f'<rect x="{px(438)}" y="{pz(-414)}" width="{20*S}" height="{20*S}" fill="#B9A88C" stroke="#3A2F22" stroke-width="3"/>')
    return o

# ------------------------------------------------------------------ the same JSON as K's zones (zonelib.save_json), Meadow data in K's shape
MODELS = {
 "GiantOak": ("81 x 112 x 81 at 1.25 scale", 11000, "the zone's wonder; trunk and roots with collision, opening 8 x 13"), "Waterfall": ("9 x 35 x 4", 1150, "Oak Falls, G's mesh"), "LaceFalls": ("6 x 28 x 3", 700, "thin falls down the west scarp"),
 "Watchtower": ("20 x 44 x 20", 3000, "broken stone top the player can climb to; the Iron Hills plan needs one too: share the base"), "RopeBridge": ("60 x 8 x 6", 1200, "deck collision only"), "Windmill2": ("exists", 4000, "keep if it matches the new kit"), "Barn": ("exists", 2500, "keep if it matches the new kit"),
 "CliffTall": ("17 x 38 x 7", 900, "shared kit"), "CliffMassTall": ("44 x 72 x 18", 2000, "shared with the Forest, warm paint set"), "Willow": ("26 x 34 x 26", 1400, "Great Willow, Willow Bend, Willow Isle"), "Sunflower": ("2 x 8 x 2", 120, "clumps of three; about 300 in two fields"),
 "GiantPumpkin": ("18 x 16 x 18", 700, "with a small door"), "GiantAcorn": ("12 x 12 x 12", 400, "can roll"), "GiantChair": ("16 x 22 x 14", 500, "stone seat you climb"), "ShepherdHut": ("16 x 13 x 14", 1800, "also the base for the woodcutter's and fisher's shelters"),
 "MeadowSmallKit": ("14 pieces, 2-12 studs", 6000, "all 14 together: lily pads, hay bales, hives, scarecrow, trough, cart (broken), tent (torn), boat (sunken), signpost, wind posts, crane, beacon, bell post, stile")}
MOOD = {"A": ("clear early morning", "214,224,230", .22, "warm +4 % saturation", "camp fire, sun on daisies", "larks, camp fire, brook", "GrassSun, GrassMeadow, Path"), "B": ("fresh green in a bowl", "205,226,205", .25, "green", "sun on wet stones", "frogs, brook, slimes", "GrassMeadow, GrassShade, Sand by the brook"),
        "C": ("golden and warm", "236,222,178", .22, "gold, +6 % saturation", "sun through wheat", "bees, chickens, wind in grain", "GrassSun, GrassDry, Soil"), "D": ("wide and windy", "216,228,238", .20, "neutral, a little pale", "open sky", "mill sails, wind, larks", "GrassDry, GrassMeadow, Path"),
        "E": ("the wonder: calm and grand", "206,224,214", .24, "neutral", "light through the oak crown", "falls (loud within 40), leaves, birds", "all seven slice materials"), "F": ("still and silver-blue", "196,220,232", .30, "cool, -3 % saturation", "glints on water", "water, reeds, herons, frogs", "GrassShade, Sand, GrassMeadow"),
        "G": ("high, thin, bright", "210,222,236", .26, "cool white", "sun on pale rock", "strong wind, eagle", "GrassDry, Rock, Path")}
EDGES = dict(N="cliff and fir wall, about 26 above the ridge and upland", S="wooded bank, low and soft: Greenhaven lies behind it", W="oak wood on a rising bank", E="last stone wall and the dark fir edge of the Whispering Forest")
AREAS = [("area_meadow", -40, 60, None, 120, "main slime quest, Guild map quest (place name: Slime Bowl)"), ("area_farm_fields", 260, 230, None, 55, "Farmer Wil's rabbit quest")]
def export(R):
    import zone_data as K
    from types import SimpleNamespace
    z.large = {"oak", "mill", "barn", "tower", "sun", "isle", "falls", "bowl", "gatefront"}
    D = SimpleNamespace(TREE_FAR=K.TREE_FAR, KIT_TRIS=dict(K.KIT_TRIS, **{k: v[1] for k, v in MODELS.items()}), IRON_MOOD=MOOD, IRON_AREAS=AREAS, IRON_NPC=[("npc_farmer_wil", 232, 128)], IRON_EDGES=EDGES, IRON_MODELS=MODELS, NEW_MONSTERS=dict(meadow=[]),
                        IRON_BUILD=[(str(c["n"]), c["name"], c["why"], c["closed_by"]) for c in CHUNKS])
    bud = budget(z, D); save_npy(z, "meadow_v4_height.npy")
    more = dict(name="Meadow Fields", author="session H", status="paper only; only the Oak Hill slice terrain is built", place="MeadowFields (139481899045341)", frame="live coordinates of the Meadow Place", lake=dict(name="Mirror Lake", outline=LAKE, water_y=1),
                chests=chests(), resource_nodes=[dict(tag="ResourceNode", ResourceId="herb_healing", x=x, z=v, y=round(z.ground_y(x, v), 1)) for x, v in HERBS], event_sites=[dict(EventId="meadow_slime_swarm", x=x, z=v, radius=35) for x, v in ((-25, 40), (130, 20), (-110, 170))], water_crossings=crossings(), chunks=CHUNKS, reuse=REUSE, place_needs={i: need(i, q) for i, q in z.nodes.items() if q["name"]})
    save_json(z, R, D, "meadow_v4_layout", "meadow", bud, dict(loop=LOOP, more=more)); return bud

if __name__ == "__main__":
    from finish import report
    R = checks(z, BOSSES, wonder, LOOP, LEVELS); pk = awake_peak(); R["v4"]["monsters awake at one spot"] = dict(ok=pk[0] <= 16, value=f"{pk[0]} at ({pk[1]}, {pk[2]})", want="about 15"); report(R); print("trees", len(z.trees), "items", len(z.items))
    if not os.environ.get("K_NORENDER"):
        pts, mk = walk_section(z, LOOP)
        sec = dict(title="Heights along the Grand Ride: once round the Meadow", pts=pts, range=(-10, 60), fill="#8FBF62", marks=[(*mk["barn"], "Brookfarm", 14), (*mk["miller"], "Miller's Yard", 14), (*mk["r12"], "behind the oak", 14), (*mk["wood"], "Woodcutter", 14), (*mk["step"], "Lake Steps", 14), (*mk["bridge"], "Stone Bridge", 14)])
        top_view(z, R, "meadow_v4_top", sec, svg, "The oak stands on its hill in the west; everything else is laid out so you keep seeing it. Portal, camp, farm, mill and slice stay where they are. Grid in studs, north up.")
        bud = export(R); print("budget", bud)
        from collections import Counter
        print("needs", Counter(need(i, q) for i, q in z.nodes.items() if q["name"]), "types", dict(Counter(q["type"] for q in z.nodes.values() if q["name"]))); print("crossings", len(crossings()), [(c["x"], c["z"], c["water"]) for c in crossings()])
        for c in CHUNKS:
            b = c["box"]; ins = lambda x, v: b[0] <= x <= b[1] and b[2] <= v <= b[3]
            print(c["n"], c["name"], "places", sum(ins(q["x"], q["z"]) for q in z.nodes.values() if q["name"]), "trees", sum(ins(t[0], t[1]) for t in z.trees), "area k", round((b[1] - b[0]) * (b[3] - b[2]) / 1000))
