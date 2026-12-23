"""Whispering Forest v4: 1500 x 1500, levels 4-10 and deep 16-20. Run: python3 forest_v4.py"""
import math
from zonelib import *

G = (0, -490)                                                                   # Guardian Glade centre
z = Zone("forest", "WHISPERING FOREST: the ring of the Elders   (1500 x 1500, level 4-10, deep 16-20)", 1500, 45, ("Elder crowns", 62, -384, 44 + 190), 4,
         dict(accent="#1F6B4A", rock="#8B8577", lo=-40, hi=64, contour=20))
z.short = dict(wild_wolf="wolves", thornback_boar="boars", glowcap="glowcaps", ravine_stalker="stalkers", blight_thornling="thornlings", blight_brute="brutes")
z.legend_up = "Elder root, walkable, 10-12 wide"
def region(i, name, cx, cz, rx, rz, lv, col, ground, ws, magnet, mood, lab):
    z.region(i, name, cx, cz, rx, rz, lv, col, 1, ws, magnet, mood); z.regions[-1].update(ground=ground, lab=lab)
region("A", "Sunlit Glades", -470, 480, 260, 230, "4-6", "#4C7F1E", "#A9CB6A", "ws_forest", "Kael's Camp", "", (-520, 455))
region("B", "Boar Hollows", 220, 480, 370, 215, "6-9", "#7A5A17", "#93AC58", "ws_hollows", "Forager's Hut", "", (175, 500))
region("C", "Heartwood Ring", 0, 10, 290, 250, "8-10", "#157A58", "#5E9C63", "ws_heartwood", "Ranger Post", "", (-10, 45))
region("D", "Mossy Ravine", -520, -150, 210, 370, "10-12", "#1F6D7C", "#5C9078", "ws_ravine", "Moss Golem", "", (-545, -255))
region("E", "The Blight", 545, -130, 205, 380, "16-18", "#6B3FA0", "#938AA0", "ws_forest_east", "Blight Surge", "", (590, -50))
region("F", "Ring of the Elders", 0, -510, 350, 200, "18-20", "#A3282E", "#4E8A70", "ws_forest_deep", "Forest Guardian", "", (0, -585))

# ------------------------------------------------------------------ levels (top edges)
z.poly("elder_shelf", 44, 9, [(-392, -385), (-330, -335), (-235, -300), (-120, -316), (-20, -298), (120, -320), (235, -302), (330, -332), (420, -372), (432, -500), (420, -760), (-420, -760), (-445, -640), (-425, -500)], "Elder Shelf y 44")
z.poly("high_mist", 34, 9, [(-760, -760), (-405, -760), (-430, -640), (-462, -598), (-560, -585), (-640, -540), (-760, -500)], "High Mist y 34")
z.poly("grey_terrace", 28, 9, [(425, -760), (760, -760), (760, -372), (640, -385), (530, -372), (424, -392)], "Grey Terrace y 28")
z.poly("blight_cliffs", 62, 9, [(452, -352), (530, -372), (640, -385), (760, -372), (760, -30), (690, -48), (628, -40), (560, -82), (512, -150), (462, -232)], "Grey Cliffs y 62")
z.poly("west_rim", 13, 40, [(-760, -500), (-610, -520), (-590, -400), (-590, 80), (-620, 170), (-760, 190)], "West Rim y 13", rock=False)
z.poly("ravine", -34, 9, [(-628, -520), (-560, -572), (-470, -585), (-428, -500), (-396, -380), (-404, -270), (-436, -190), (-408, -80), (-396, 40), (-416, 130), (-446, 190), (-498, 190), (-530, 110), (-548, 0), (-556, -120), (-578, -230), (-572, -360), (-606, -450)], "Mossy Ravine y -34")
z.poly("hollows", -16, 10, [(-60, 352), (60, 338), (190, 352), (320, 345), (420, 392), (446, 490), (412, 590), (290, 648), (120, 655), (-20, 622), (-108, 552), (-128, 450)], "Boar Hollows y -16")
z.poly("knoll", 26, 22, [(-690, 335), (-640, 300), (-585, 320), (-575, 385), (-625, 415), (-690, 400)], "Hunter's Knoll y 26")
z.poly("heart_mound", 14, 46, [(110, 0), (78, 78), (0, 105), (-85, 80), (-112, 0), (-80, -80), (0, -108), (82, -78)], "Heartwood mound y 14", rock=False)
z.poly("bog", -4, 30, [(520, 175), (600, 150), (672, 190), (680, 260), (610, 300), (530, 270)], "Sap Bog y -4", rock=False)

# ------------------------------------------------------------------ places
P, B = z.poi, z.bend
# A Sunlit Glades
P("portal", "Portal to Greenhaven", -640, 640, "portal", "Arrive. The Elder crowns glow far away to the north-east.", ht=20)
P("camp", "Kael's Camp", -530, 552, "camp", "Talk to Kael, sell loot, buy potions, rest at the fire.", ht=18, big=True)
P("ws_forest", "ws_forest", -588, 505, "waystone", "Attune: respawn and fast travel.")
P("cart", "Broken Cart", -432, 520, "event", "Event: hold off a wolf pack while the carter fixes the wheel.", ht=10)
P("ribbon", "Ribbon Tree", -497, 398, "quest", "Read the hunters' ribbons: one of them points to the stash.", ht=26, big=True)
P("blind", "Hunter's Blind", -632, 360, "view", "Climb the knoll; see wolves, bridge, ravine and Elders.", ht=18, eye=12)
P("stash", "Hunter's Stash", -678, 250, "secret", "Follow the red ribbons through the thicket to a chest.")
P("deer", "Deer Meadow", -352, 624, "landmark", "Walk slowly and the herd stays; it leads you to a salt lick.", ht=9, big=True)
P("birch", "Birch Hall", -478, 655, "resource", "Pick healing herbs in a white avenue of birches.", ht=22)
P("a2", "Kael's Marker", -262, 300, "landmark", "A carved post: glades to the south, the deep wood to the north.", ht=10)
P("den", "Wolf Den Rocks", -352, 408, "ruin", "Clear the den, skin the pelts, open the den cache.", ht=14, big=True)
P("bridge", "Old Stone Bridge", -322, 372, "ruin", "Cross the brook; a lost satchel lies under the arch.", ht=14, big=True)
P("young", "Young Elder", -205, 540, "landmark", "The first glowing tree: its lights wake as you step on the roots.", ht=60, big=True)
P("pond", "Frog Pond", -194, 662, "play", "Hop the stepping stones to the chest on the islet.", ht=6)
P("fox", "Fox Hollow", -346, 236, "secret", "A fox runs ahead of you; follow it to its burrow and a small cache.")
P("berry", "Berry Slope", -665, 470, "resource", "Pick berries and herbs above the camp; good first gathering.", ht=8)
P("mill", "Moss Mill", -400, 282, "ruin", "Turn the old water wheel: the sluice opens on a drowned chest.", ht=16, big=True)
P("kiln", "Charcoal Kilns", -175, 300, "resource", "Chop oak by three old kilns; one of them still smokes.", ht=12)
# B Boar Hollows
P("ward_s", "South Ward", -165, 420, "quest", "Stand in the old stone ring (hidden chain, level 17).", ht=12, big=True)
P("log", "Hollow Log Run", -118, 612, "play", "Run through a fallen giant log: a short cut under the rim.", ht=14)
P("lowland", "Boar Lowland", 60, 445, "landmark", "Open fighting ground below the rim; lure the charge into rocks.", ht=10, big=True)
P("ws_hollows", "ws_hollows", 345, 502, "waystone", "Attune: respawn and fast travel.")
P("hut", "Forager's Hut", 190, 598, "camp", "Forager buys mushrooms, sells potions, warns about the grey line.", ht=18, big=True)
P("wallow", "Mud Wallow", 262, 452, "event", "Event: a veteran boar comes to bathe; it must hit the stump to stun.", ht=6)
P("truffle", "Truffle Oaks", 352, 548, "resource", "Dig where the piglets sniff: truffles or a buried coin pot.", ht=26)
P("cellar", "Root Cellar", -40, 575, "secret", "A door in the basin wall: one small room, jars, a chest.")
P("beeoak", "Bee Oak", 300, 318, "resource", "Take honey and run: the swarm chases you to the next water.", ht=30)
P("rimlook", "Rim Seat", 92, 318, "view", "Sit on the rim; the whole hollow lies 20 studs below.", ht=6, eye=7)
P("hb", "Drying Racks", 142, 556, "resource", "Hang five caps on the racks; come back for dried ones.", ht=8, y=-16)
P("h5", "Old Dig", 420, 508, "ruin", "Boars dug up a tiled floor; bring tiles to the Forager.", ht=6, y=-8)
P("southroad", "Old South Road", -30, 698, "ruin", "A paved road that ends in a wall of giant trunks. Someone left a note.", ht=10)
P("tollpost", "Forgotten Toll Post", 182, 700, "play", "Three levers, one lockbox: read the worn price list to open it.", ht=14)
P("tinydoor", "Tiny Door", 694, 690, "secret", "Knock on a door the size of your hand. Something knocks back.")
P("mush", "Glowcap Grove", 540, 505, "landmark", "Walk under glowing mushrooms as tall as houses.", ht=34, big=True)
P("caps", "Cap Steps", 618, 600, "play", "Jump from cap to cap, 30 studs up, to a chest and a view.", ht=34)
P("lanternpond", "Lantern Pond", 640, 420, "landmark", "Water lilies light one by one as you walk round the pond.", ht=5, big=True)
P("toadring", "Toadstool Dance", 470, 640, "secret", "Stand among the small caps at night: they hop and drop a gift.")
P("pigwall", "Boar-broken Wall", 455, 400, "ruin", "An old farm wall the boars broke; loot the farmer's lockbox.", ht=9)
P("sunkcart", "Sunk Wagon", 318, 625, "ruin", "Dig out a sunken wagon for iron and a trader's letter.", ht=8)
# C Heartwood Ring
P("heart", "The Heartwood", 0, 0, "quest", "The withered oak, 80 tall. The hidden chain begins and ends here.", ht=80, big=True)
P("ws_heart", "ws_heartwood", -62, 78, "waystone", "Attune: respawn and fast travel.")
P("spring", "Heart Spring", -108, 66, "resource", "Drink to heal; mana crystals grow in the wet rock.", ht=6)
P("ranger", "Ranger Post", 150, 118, "camp", "Rest and buy potions; the map table shows the whole zone.", ht=22, big=True)
P("bloom", "Heartwood Bloom", 88, -62, "event", "Zone event: hold the flower ring while glowcaps rise from the ground.", ht=8)
P("lanterns", "Lantern Stones", -128, -72, "play", "Step on five low stones in the right order: a root lifts from a chest.", ht=6)
P("woodrest", "Woodcutters' Rest", -262, 98, "resource", "Four big oaks to fell, a bench and a sharp axe in a stump.", ht=12)
P("owl", "Owl Tree", 190, -92, "secret", "Climb the root ladder to the owl's nest: shiny things inside.", ht=44)
P("arch", "Fallen-Giant Arch", -92, -214, "landmark", "The road runs under a fallen trunk as wide as a house.", ht=30, big=True)
P("oldgate", "Old Ranger Gate", 262, 66, "ruin", "The last safe gate before the Blight; read the warning list.", ht=20, big=True)
P("rootfoot", "Foot of the Long Root", 118, -138, "landmark", "Step onto an Elder root and walk it up to the crowns.", ht=16, y=8, big=True)
P("swing", "Echo Hollow", 60, 208, "play", "Hit the three hollow trunks: their echo opens a small root door.", ht=16)
P("snail", "Snail Garden", -148, 158, "resource", "Slow giant snails leave gleaming slime; collect it for potions.", ht=8)
P("rN", "Long Root Gate", 30, -226, "landmark", "Ride under an Elder root as thick as a house.", ht=26, big=True)
P("rNW", "Split Boulder", -188, -166, "play", "A root split this rock; squeeze through for a coin pot.", ht=14)
P("rW", "Root Landing", -248, -16, "landmark", "The Great Root Bridge comes to ground beside the road.", ht=14)
P("rSW", "Brook Crossing", -214, 146, "landmark", "The brook slips under the Ring Road between two mossy walls.", ht=10)
P("rS2", "South Signpost", 22, 262, "landmark", "Carved arms name every sub-region and how far it is.", ht=12, big=True)
P("rS3", "Riders' Trough", 146, 206, "camp", "Water the mount, rest on the rail, watch riders pass.", ht=8)
P("rE", "Lantern Row", 284, -14, "landmark", "Lamps on roots wake one after another as you ride by.", ht=12)
P("twin", "Twin Oaks", -42, 300, "resource", "Two old oaks grown together: chop, or climb to a squirrel's hoard.", ht=44)
P("tangle", "Bramble Tangle", 352, 172, "play", "A small bramble maze with a chest in the middle.", ht=8)
P("kingstump", "King Stump", -318, -62, "resource", "A stump as wide as a cottage; count its rings, take its amber.", ht=10)
P("rNE", "Trophy Post", 232, -150, "quest", "Hang a stalker pelt on the post: the rangers leave a reward.", ht=14)
P("ward_n", "North Ward", 262, -238, "quest", "A stone ring in a cove under the Elder cliff (hidden chain).", ht=12, big=True)
# D Mossy Ravine
P("ws_ravine", "ws_ravine", -434, -122, "waystone", "Attune: respawn and fast travel.")
P("fernterr", "Fern Terrace", -338, 172, "resource", "Rare silver ferns on three small steps; bees and butterflies.", ht=8)
P("wr4", "Log Steps", -560, 235, "landmark", "Hewn steps up to the West Rim, green with moss.", ht=8)
P("ladders", "Rope Ladders", -594, -352, "play", "Climb hunters' ladders 45 studs between ravine and rim.", ht=20, y=-10, deck=True)
P("v3", "Fern Narrows", -432, 110, "play", "Ferns brush your head; a crack in the wall hides a pot of coins.", ht=12, y=-33)
P("w1", "Windthrow", -604, -520, "play", "Ride the gap between fallen firs, or climb them to a nest.", ht=16, y=-17)
P("wr3", "Snare Line", -650, 160, "event", "Free three trapped animals before the poachers come back.", ht=6)
P("carved", "Carved Stump", -692, -468, "play", "A board game cut in a stump: finish the hunter's last move.", ht=6)
P("v67", "Green Curtain", -520, -372, "landmark", "Moss hangs from wall to wall like curtains.", ht=20, y=-33)
P("v7", "Drip Stones", -536, -440, "resource", "Drops ring on hollow stones; scrape cave moss for potions.", ht=8, y=-31)
P("fogbell", "Fog Bell", -676, -650, "play", "Ring the old bell on its post: the mist parts for a minute.", ht=16, y=16)
P("mouth", "Ravine Mouth", -470, 262, "landmark", "The road drops between two mossy walls; the air turns cold.", ht=14, big=True, y=-8)
P("sink", "Sinkwater", -466, 148, "resource", "The stream spins into a hole; mana crystals ring the edge.", ht=5)
P("dell", "Moss Dell", -470, 20, "boss", "Moss Golem, level 12, wakes when you step on the moss disc.", ht=12)
P("rootbridge", "Great Root Bridge", -478, -112, "view", "Cross the ravine on a living root, 45 studs above the water.", ht=10, y=14, deck=True, eye=6)
P("steps3", "Three-Step Falls", -530, -190, "landmark", "Climb wet ledges beside the water; stalkers wait below.", ht=14, big=True)
P("stonegiant", "Sleeping Stone Giant", -452, -290, "ruin", "Walk over a dead golem as big as a hill; a gem sits in its palm.", ht=22, big=True)
P("ferncave", "Fern Cave", -420, -436, "secret", "A dry cave behind ferns: glowing moss, a chest, an old bedroll.")
P("mistfalls", "Mist Falls", -512, -548, "landmark", "Water drops 68 studs into the ravine; rainbow at noon.", ht=66, big=True, y=-33)
P("behind", "Behind the Mist", -548, -562, "secret", "Walk behind the falling water to a hidden ledge and chest.", y=-30)
P("tarn", "High Tarn", -505, -652, "view", "A still lake above the falls: the ravine runs away below you.", ht=6, eye=7)
P("rimcamp", "Lost Rim Camp", -655, -335, "ruin", "Torn tent and a diary that names the Sleeping Giant.", ht=10, big=True)
P("hidspring", "Hidden Spring", -688, -190, "secret", "Push through hanging moss: clear water, rare herbs.")
P("birdcliff", "Bird Cliff", -625, 40, "view", "Hundreds of nests; walk to the edge and the flock lifts off.", ht=12, eye=7)
P("hanging", "Hanging Nests", -662, -80, "play", "Shoot down woven nests for feathers and lost trinkets.", ht=26)
P("ledge", "Echo Ledge", -352, -205, "view", "Look straight down 45 studs at stalkers in the mist.", ht=8, eye=7)
# E The Blight
P("ward_e", "East Ward", 352, -38, "quest", "The ring on the green side of the border: The East Ring quest.", ht=12, big=True)
P("ws_east", "ws_forest_east", 338, 40, "waystone", "Attune: the last safe point before level 16.")
P("greyline", "The Grey Line", 418, 34, "landmark", "Grass turns grey in one step. Bone-white posts warn: level 16.", ht=12, big=True)
P("grove", "Blight Grove", 520, 62, "event", "Zone event Blight Surge: cut down four thorn hearts in time.", ht=26, big=True)
P("bog", "Sap Bog", 600, 225, "play", "Cross the sticky bog on dead roots; collect blighted sap.", ht=8, big=True)
P("drowned", "Drowned Shed", 500, 298, "ruin", "A farm the grey swallowed: a letter and a cellar chest.", ht=12)
P("mistdrop", "Mist Drop", 694, 158, "view", "The ground ends: a grey drop with slow lights far below.", ht=5, eye=7)
P("throat", "Thorn Throat", 676, 30, "landmark", "Ride the ramp through arches of giant thorns.", ht=24, big=True, y=18)
P("burnt", "Burnt Ranger Camp", 448, -104, "ruin", "Rangers tried fire. Take their oil and burn one thorn wall.", ht=10)
P("lookout", "Grey Cliff Lookout", 492, -250, "view", "The whole forest: green ring, ravine, hollows and six crowns.", ht=12, eye=7)
P("stag", "Stag Court", 632, -200, "boss", "The Blight Stag, level 18 elite, paces the bare cliff top.", ht=16)
P("posts", "Warning Posts", 424, 168, "landmark", "Tin bells on bone-white posts ring when a thornling is near.", ht=10)
P("t1", "Last Stand", 712, -52, "ruin", "Torn ranger banners and the letters they never sent.", ht=14, y=35)
P("e1", "Fallen Slab", 330, -232, "secret", "Crawl under a slab that fell from the Elder cliff.", ht=8)
P("t5", "Lost Wagon Train", 462, -418, "ruin", "Three grey wagons in a row; search them for supplies.", ht=12, y=38)
P("ws_grey", "ws_grey_terrace", 548, -404, "waystone", "Attune: the stone for the high Blight.")
P("antler", "Antler Field", 484, -676, "ruin", "Gather three shed antlers here and the Blight Stag comes to you.", ht=8)
P("t4", "Grey Saddle", 520, -340, "view", "The road tips over the cliff: Elders ahead, dead land behind.", ht=6, y=58, eye=7)
P("greystair", "Grey Stair", 418, -588, "landmark", "Broken steps between living shelf and dead terrace.", ht=12)
P("weeping", "Weeping Stump", 558, -445, "resource", "Tap purple sap from a stump as wide as a hut.", ht=10)
P("deadwood", "Deadwood Round", 612, -590, "landmark", "Dead trees lean over a bare floor; their shadows move first.", ht=30, big=True)
P("rotwell", "Rot Well", 686, -480, "secret", "Drop into a dry well: one dark room and a cursed chest.")
P("cleanse", "Cleansing Stone", 668, -318, "event", "Hold the stone for 60 s: a patch of grass turns green again.", ht=8)
# F Ring of the Elders
P("rootcut", "Root Cut", -186, -298, "landmark", "The road climbs a gorge; Elder roots cross overhead.", ht=34, big=True, y=23)
P("ws_deep", "ws_forest_deep", -205, -432, "waystone", "Attune: the deep stone, outside the Guardian's ring.")
P("glade", "Guardian Glade", G[0], G[1], "boss", "Forest Guardian, level 20 world boss, inside the ring.", ht=20)
P("gate_s", "South Root Gate", -14, -404, "landmark", "A wall of living roots. It opens after the hidden chain.", ht=22)
P("gate_w", "West Root Gate", -86, -474, "landmark", "Second gate, reached from the ravine and High Tarn.", ht=22)
P("gate_e", "East Root Gate", 86, -494, "landmark", "Third gate, at the end of the Fallen Elder.", ht=22)
P("balcony", "Lantern Balcony", 60, -366, "landmark", "Stand in an Elder at root height and look down on the Guardian.", ht=20, y=74, deck=True, big=True)
P("crown", "Crown Deck", 86, -388, "view", "Climb inside the trunk to y 122: the best view in the forest.", ht=12, y=122, deck=True, eye=6)
P("fallen", "Fallen Elder", 262, -424, "ruin", "Walk inside the trunk of the dead seventh Elder, 200 studs long.", ht=26, big=True)
P("c4", "Elder Court", -36, -346, "landmark", "Stand between two Elders; the ground glows under every step.", ht=10, y=44, big=True)
P("us1", "Blossom Nursery", 160, -362, "resource", "Pick glowing blossoms that fell from the crowns.", ht=6, y=44)
P("f1", "Dead Crown", 380, -410, "play", "Climb the dry branches of the fallen Elder to a chest.", ht=30, y=44)
P("w5", "Fir Gate", -362, -600, "landmark", "Two leaning firs with a sign between them: level 18.", ht=30, y=44)
P("bigbloom", "Fallen Blossom", 186, -694, "resource", "A glowing flower as big as a cart; cut petals for dye and potions.", ht=8)
P("bn", "Brute's Kitchen", -168, -668, "event", "Tip over the bark cauldron: its owner comes running.", ht=8)
P("round_w", "Root Round, west", -146, -548, "play", "Walk Elder to Elder on the roots; wake the lantern blossoms.", ht=14, y=68, deck=True)
P("round_n", "Root Round, north", 6, -628, "play", "Wake the last blossom: all six Elders flare and a chest opens.", ht=14, y=70, deck=True)
P("amber", "Amber Cascade", 206, -610, "resource", "Golden sap runs down a root; chip off amber pieces.", ht=16, big=True)
P("cradle", "Elder's Cradle", 40, -690, "secret", "A seedling glows in a nest of roots behind the ring.")
P("firefly", "Firefly Steps", -330, -470, "landmark", "Fireflies light broad root steps a moment before your foot.", ht=8)
P("prints", "Guardian's Footprints", -226, -520, "ruin", "Follow pools shaped like huge feet to where it sleeps.", ht=4)
P("ghollow", "Golem Hollow", -292, -668, "boss", "Heartbound Golem, level 18. Dead end with a level sign.", ht=14)
P("brutefield", "Broken Pillars", 300, -540, "ruin", "Brutes throw each other at old pillars; use them as cover.", ht=16)
P("moonpool", "Moon Pool", 330, -668, "landmark", "Black water that shows the Elders upside down.", ht=5)

# ------------------------------------------------------------------ ways
for i, x, v, *y in [("a1", -372, 462), ("rS1", -110, 232), ("rSE", 226, 142), 
                    ("c1", -206, -232, 12), ("c2", -140, -346, 37), ("c3", -88, -348, 43), ("us2", 56, -334, 44), ("h1", 42, 304, 2), ("h2", 48, 352, -9), ("h3", 158, 470, -16), ("h4", 330, 470, -16), 
                    ("b1", 640, 330), ("b2", 560, 345), ("b3", 596, 118), ("t2", 690, -132, 54), ("t3", 560, -262, 62), ("t4x", 0, 0), 
                    ("f2", 170, -478, 44), ("v1", -442, 335, 4), ("v2", -480, 204, -19), ("v4", -424, -60, -34), ("v5", -446, -170, -34), ("v6", -520, -300, -34), ("v6b", -500, -246, -34), ("lb", -566, -330, -26), ("db1", -298, 612), ("db2", -246, 512), ("rNb", 146, -210), ("lr1b", 14, -238, 36), ("v7x", -536, -440, -31),
                    ("w2", -676, -580, 3), ("w3", -628, -684, 26), ("rb1", -450, -30, -10), ("w4", -434, -668, 38), ("w6", -288, -540, 44),
                    ("wr1", -640, -230), ("wr2", -600, -186), ("e2", 400, -190), ("s1", -270, 440), ("n1", 196, -552), ("m1", 470, 560),
                    ("lr1", 58, -198, 22), ("lr2", 14, -298, 56), ("u4", -66, -606, 70), ("u5", 74, -612, 70), ("u6", 134, -546, 68)]:
    B(i, x, v, y[0] if y else None, deck=i in ("rb1", "lr1", "lr1b", "lr2", "u4", "u5", "u6"))
W = z.way
W("road", 16, "ground", "portal", "camp", "cart", "a1", "bridge", "a2", "rSW", name="Forest Road")
W("road", 16, "ground", "rSW", "rS1", "rS2", "rS3", "rSE", "oldgate", "rE", "rNE", "rNb", "rN", "arch", "rNW", "rW", "rSW", name="Ring Road")
W("road", 14, "ground", "rNW", "c1", "rootcut", "c2", "c3", "c4", "us2", "us1", "fallen", name="Root Cut Road")
W("road", 12, "ground", "c4", "gate_s", name="South Gate spur")
W("road", 14, "ground", "rS2", "h1", "h2", "lowland", "h3", "wallow", "h4", "h5", "mush", name="Hollows Ride")
W("road", 14, "ground", "mush", "b2", "drowned", "posts", "greyline", name="Farm Ride")
W("road", 12, "ground", "fallen", "f2", "gate_e", name="East Gate spur")
W("road", 14, "ground", "oldgate", "ws_east", "greyline", "grove", "b3", "throat", "t1", "t2", "stag", "t3", "t4", "t5", "f1", "fallen", name="Grey Ride")
W("road", 12, "ground", "a1", "v1", "mouth", "v2", "v3", "v4", "ws_ravine", "v5", "v6b", "v6", "v67", "v7", "w1", "w2", "fogbell", "w3", "tarn", "w4", "w5", "w6", "ws_deep", "gate_w", name="Ravine Ride")
W("road", 12, "ground", "ws_deep", "c2", name="Deep Link")
W("trail", 6, "ground", "gate_s", "glade"); W("trail", 6, "ground", "gate_w", "glade"); W("trail", 6, "ground", "gate_e", "glade")
W("trail", 6, "ground", "camp", "ws_forest", "berry", "blind", "ribbon", "a1"); W("trail", 6, "ground", "portal", "birch", "deer", "db1", "db2", "young", "s1", "a2")
W("trail", 6, "ground", "young", "pond", "log", "hb", "hut"); W("trail", 6, "ground", "a1", "den", "mill", "v1")
W("trail", 6, "ground", "a2", "kiln", "ward_s", "lowland"); W("trail", 6, "ground", "kiln", "rS1"); W("trail", 6, "ground", "rS1", "twin", "h1"); W("trail", 6, "ground", "oldgate", "tangle", "beeoak"); W("trail", 6, "ground", "pond", "southroad", "tollpost", "sunkcart"); W("secret", 4, "ground", "caps", "tinydoor"); W("trail", 6, "ground", "mill", "fox", "fernterr", "woodrest", "rW")
W("trail", 6, "ground", "h3", "hb"); W("trail", 6, "ground", "hut", "sunkcart", "truffle", "ws_hollows", "h4"); W("trail", 6, "ground", "rS3", "rimlook", "beeoak", "pigwall", "mush")
W("trail", 6, "ground", "mush", "caps", "m1", "h5"); W("trail", 6, "ground", "mush", "lanternpond", "b1", "bog", "b3"); W("trail", 6, "ground", "bog", "mistdrop", "throat"); W("trail", 6, "ground", "h5", "pigwall")
W("trail", 6, "ground", "rSW", "spring", "ws_heart", "heart"); W("trail", 6, "ground", "heart", "ranger", "rSE"); W("trail", 6, "ground", "heart", "bloom", "owl", "rE")
W("trail", 6, "ground", "spring", "lanterns", "arch"); W("trail", 6, "ground", "rSW", "snail", "swing", "rS3"); W("trail", 6, "ground", "bloom", "rootfoot")
W("trail", 11, "root", "rootfoot", "lr1", "lr1b", "lr2", "balcony", name="Long Root"); W("trail", 8, "stair", "balcony", "crown", name="Trunk stair")
W("trail", 9, "root", "rootbridge", "rb1", "dell", name="Root ramp")
W("trail", 6, "ground", "rNE", "ward_n", "e1", "e2", "burnt", "ward_e"); W("trail", 6, "ground", "rE", "ward_e", "ws_east")
W("trail", 6, "ground", "lookout", "t3"); W("trail", 7, "stair", "e2", "lookout", name="Cliff steps"); W("trail", 7, "stair", "burnt", "stag", name="Ranger ladder steps"); W("trail", 6, "ground", "t5", "ws_grey", "weeping", "deadwood", "antler", "moonpool", "amber", "n1", "gate_e"); W("trail", 6, "ground", "deadwood", "cleanse", "t4")
W("trail", 6, "ground", "v2", "sink", "dell", "v4"); W("trail", 6, "ground", "v5", "steps3", "v6b"); W("trail", 6, "ground", "v5", "stonegiant", "ferncave", "v67"); W("trail", 6, "ground", "v7", "mistfalls")
W("trail", 12, "root", "rW", "rootbridge", "wr2", name="Great Root Bridge"); W("trail", 6, "ground", "rW", "kingstump", "ledge", "rNW")
W("trail", 6, "ground", "blind", "wr4", "wr3", "birdcliff", "hanging", "wr2", "wr1", "rimcamp", "carved", "w1"); W("trail", 6, "ground", "wr4", "mouth")
W("trail", 6, "ground", "w5", "firefly", "w6"); W("trail", 6, "ground", "bn", "prints", "ws_deep"); W("trail", 6, "ground", "w5", "ghollow")
W("trail", 6, "ground", "fallen", "brutefield", "amber"); W("trail", 6, "stair", "brutefield", "greystair", "antler", name="Grey Stair"); W("trail", 6, "stair", "rimcamp", "ladders", "lb", "v6b", name="Rope Ladders")
W("trail", 10, "root", "prints", "round_w", "u4", "round_n", "u5", "u6", "gate_e", name="Root Round")
W("secret", 4, "ground", "blind", "stash", "wr4"); W("secret", 4, "ground", "lowland", "cellar", "log"); W("secret", 4, "ground", "mistfalls", "behind"); W("secret", 4, "ground", "wr1", "hidspring", "hanging")
W("secret", 4, "ground", "m1", "toadring"); W("secret", 4, "ground", "deadwood", "rotwell"); W("trail", 6, "ground", "moonpool", "bigbloom", "cradle", "bn", "ghollow")

for i, g_ in dict(tangle="C", kingstump="C", fernterr="C", drowned="E", posts="E", kiln="C", w5="F", mistdrop="E", ward_e="C", ws_east="C", greystair="F", rNW="C", rSW="C", a2="A", v67="D", rW="C", wr4="D", stash="A", twin="C", antler="E", ledge="C").items(): z.nodes[i]["region"] = g_
# ------------------------------------------------------------------ monsters
M = z.mob
M("Wolf_Ribbon", "wild_wolf", -562, 408, 3, "4-5", 14); M("Wolf_Birch", "wild_wolf", -415, 590, 3, "4-5", 14); M("Wolf_Den", "wild_wolf", -478, 352, 3, "5-6", 14); M("Wolf_Brook", "wild_wolf", -245, 372, 3, "5-6", 14); M("Wolf_Young", "wild_wolf", -328, 548, 3, "4-6", 14)
M("Boar_West", "thornback_boar", -22, 484, 3, "6-7", 15); M("Boar_Low", "thornback_boar", 70, 510, 3, "6-8", 15); M("Boar_Mid", "thornback_boar", 200, 400, 3, "6-8", 15); M("Boar_East", "thornback_boar", 390, 455, 3, "7-9", 14); M("Boar_South", "thornback_boar", 260, 545, 3, "7-9", 15)
M("Glowcap_Grove", "glowcap", 582, 462, 3, "7-9", 14); M("Glowcap_Caps", "glowcap", 560, 640, 3, "7-9", 14)
M("Glowcap_Heart", "glowcap", -60, 150, 3, "8-10", 14); M("Glowcap_East", "glowcap", 172, 10, 3, "8-10", 14); M("Glowcap_North", "glowcap", -20, -88, 3, "8-10", 13)
M("Boar_RingS", "thornback_boar", 130, 268, 3, "8-9", 14); M("Boar_RingW", "thornback_boar", -166, 0, 3, "8-9", 14)
M("Stalker_Mouth", "ravine_stalker", -505, 92, 3, "10-11", 13); M("Stalker_Falls", "ravine_stalker", -446, -236, 3, "10-12", 13); M("Stalker_Deep", "ravine_stalker", -474, -378, 3, "11-12", 14); M("Stalker_Pool", "ravine_stalker", -478, -486, 3, "11-12", 13); M("Stalker_Rim", "ravine_stalker", -672, -255, 3, "10-12", 14); M("Stalker_RimS", "ravine_stalker", -690, 60, 3, "10-11", 14)
M("Thornling_Line", "blight_thornling", 505, 156, 3, "16-17", 13); M("Thornling_Grove", "blight_thornling", 560, 20, 3, "16-17", 13); M("Thornling_Bog", "blight_thornling", 650, 290, 3, "16-17", 13); M("Thornling_Camp", "blight_thornling", 500, -62, 3, "16-17", 13)
M("Thornling_Cliff", "blight_thornling", 600, -325, 3, "17-18", 13); M("Thornling_Weep", "blight_thornling", 505, -490, 3, "17-18", 14); M("Thornling_Dead", "blight_thornling", 668, -640, 3, "17-18", 14)
M("Brute_West", "blight_brute", -352, -540, 2, "18-19", 13); M("Brute_South", "blight_brute", -268, -372, 2, "18-19", 13); M("Brute_Fallen", "blight_brute", 240, -352, 2, "18-20", 13); M("Brute_Pillars", "blight_brute", 262, -575, 2, "18-20", 13); M("Brute_North", "blight_brute", -110, -692, 2, "19-20", 12)
M("MossGolem", "moss_golem", -478, -8, 1, "12-12", 22, True, note="elite, flat floor r 26"); M("BlightStag", "blight_stag", 632, -215, 1, "18-18", 30, True, note="new elite, walks a loop"); M("HeartboundGolem", "heartbound_golem", -300, -690, 1, "18-18", 24, True); M("ForestGuardian", "forest_guardian", G[0], G[1] - 8, 1, "20-20", 58, True, note="world boss, arena r 58")

# ------------------------------------------------------------------ water, pads, view lines
z.stream("Ravine stream", [(-512, -560), (-505, -500), (-552, -400), (-558, -310), (-560, -240), (-548, -186), (-506, -104), (-514, -44), (-520, 40), (-490, 120), (-466, 148)], 9, 5)
z.stream("High Mist brook", [(-470, -640), (-498, -615), (-512, -590)], 8, 5)
z.stream("Glade Brook", [(-108, 74), (-158, 62), (-202, 90), (-250, 166), (-292, 238), (-318, 306), (-324, 350), (-318, 420), (-282, 500), (-262, 590), (-226, 650), (-238, 749)], 9, 5)
z.fx += [dict(kind="pond", x=-505, z=-640, r=30), dict(kind="pond", x=-222, z=660, r=24), dict(kind="pond", x=640, z=420, r=32), dict(kind="pond", x=-466, z=148, r=12), dict(kind="pond", x=338, z=-676, r=24, col="#27333E"), dict(kind="pond", x=600, z=225, r=34, col="#6E5488"), dict(kind="pond", x=262, z=452, r=14, col="#6B5233")]
for x, v, r, y in [(*G, 60, 44), (-530, 552, 30, 6), (-640, 640, 24, 6), (190, 598, 22, -15), (150, 118, 20, 5), (-478, -8, 24, -34), (632, -210, 40, 62), (-300, -688, 28, 44), (0, 0, 18, 14), (-205, 540, 16, 6), (262, -238, 16, 6), (352, -38, 16, 6), (-165, 420, 16, 4)]: z.pad(x, v, r, y)
for q in z.spawn4:
    if not q["elite"]: z.pad(q["x"], q["z"], q["radius"], None, 8)
ELDERS = [dict(id="Elder_1", x=62, z=-384, h=198, r=62, name="Lantern Elder"), dict(id="Elder_2", x=-98, z=-404, h=164, r=58), dict(id="Elder_3", x=-134, z=-528, h=182, r=60), dict(id="Elder_4", x=-54, z=-612, h=168, r=58),
          dict(id="Elder_5", x=66, z=-618, h=186, r=60), dict(id="Elder_6", x=134, z=-556, h=170, r=56)]
z.corridors += [((-640, 640), (-440, 360), 14), ((-530, 552), (-300, 220), 12), ((0, 0), (20, -300), 16), ((-322, 372), (-120, 0), 12), ((60, 445), (30, 100), 12), ((540, 505), (330, 150), 12), ((640, 420), (420, 100), 10), ((22, 262), (14, 60), 14),
                ((-470, 262), (-330, 60), 10), ((-625, 40), (-420, -120), 14), ((-650, 160), (-450, 0), 12), ((520, 62), (330, -130), 12), ((150, 118), (90, -120), 12), ((-505, -652), (-250, -560), 12), ((-352, 624), (-250, 330), 10)]
z.corridors += [((92, 318), (352, 548), 10), ((262, -238), (430, -246), 10)]
z.keepouts += [(60, 445, 42), (262, -238, 26), (G[0], G[1], 150), (0, 0, 62), (262, -424, 40), (330, -400, 34), (190, -450, 34), (-205, 540, 26)] + [(e["x"], e["z"], 26) for e in ELDERS]
WD = z.wood
WD("glades", -470, 480, 285, 270, 31, dict(OakM=2, OakS=1, BirchL=3, BirchM=4, BirchS=2)); WD("birch_hall", -470, 665, 90, 45, 15, dict(BirchL=3, BirchM=3)); WD("sw_thicket", -600, 250, 140, 90, 21, dict(OldOakB=3, OakL=2, BirchL=1))
WD("rim_wood", 100, 330, 420, 60, 21, dict(OldOakB=3, OakL=2, BirchM=1)); WD("hollow_oaks", 170, 510, 300, 160, 43, dict(OldOakA=2, OldOakB=2, OakM=1)); WD("south_wood", 130, 700, 560, 60, 20, dict(OldOakA=3, OldOakB=2, OakM=1, FirL=1))
WD("mush_wood", 560, 530, 170, 190, 40, dict(OakL=2, FirM=1, OakM=2)); WD("ring_in", 0, 0, 230, 210, 38, dict(OldOakA=2, OldOakB=2, OakM=2)); WD("ring_w", -330, 40, 85, 230, 36, dict(OldOakA=3, OldOakB=2, OakM=1, FirL=1)); WD("ring_e", 330, 200, 120, 130, 36, dict(OldOakA=3, OldOakB=2, OakM=1))
WD("ring_n", 0, -262, 360, 44, 26, dict(OldOakA=2, OldOakB=2, FirL=2)); WD("ring_ne", 340, -150, 90, 150, 26, dict(OldOakA=3, OldOakB=2, FirL=1)); WD("ravine_floor", -500, -180, 90, 370, 34, dict(FirM=2, BirchS=1, OakS=1)); WD("west_rim", -670, -150, 85, 370, 23, dict(FirL=3, FirM=3, OakL=1))
WD("high_mist", -590, -660, 180, 85, 22, dict(FirL=4, FirM=2)); WD("shelf_w", -310, -500, 130, 190, 24, dict(OldOakB=1, FirL=4)); WD("shelf_e", 310, -550, 130, 190, 23, dict(OldOakB=1, FirL=3)); WD("shelf_n", 0, -705, 380, 40, 20, dict(FirL=4, OakL=1))
WD("blight_low", 560, 130, 170, 220, 28, dict(DeadOak=4, OakS=1)); WD("blight_top", 620, -190, 120, 170, 40, dict(DeadOak=1)); WD("blight_n", 590, -560, 160, 170, 27, dict(DeadOak=1)); WD("se_wood", 690, 420, 60, 300, 26, dict(OldOakA=2, OldOakB=2, FirL=1)); WD("mid_s", -120, 330, 170, 130, 26, dict(OldOakB=3, OakL=2, OakM=1, BirchM=1)); WD("se_corner", 660, 670, 120, 80, 21, dict(OldOakA=2, OldOakB=2, FirL=1))
blighted = lambda x, v: math.hypot((x - 575) / 200, (v + 130) / 395) < 1 and x > 415 + 12 * math.sin(v / 40)
z.colors["tree_fn"] = lambda x, v, fam: {"Oak": "#75648C", "Birch": "#8E84A0", "Fir": "#584A70"}[fam] if blighted(x, v) else {"Oak": "#3D7B41", "Birch": "#A9C75C", "Fir": "#1F5B4C"}[fam]
def tint(X, Z, H, C):
    d = np.hypot((X - 575) / 200, (Z + 130) / 395); w = smooth((1.02 - d) * 9)[..., None] * smooth((X - 408) / 20)[..., None]; C = C * (1 - w) + np.array([150, 138, 160.0]) * w
    g = smooth(1.5 - np.hypot(X - G[0], Z - G[1]) / 120)[..., None] * 0.55; return C * (1 - g) + np.array([120, 214, 160.0]) * g
z.colors["tint"] = tint

z.boss, z.portal, z.start = "glade", "portal", "camp"
z.build(dict(N=74, S=16, W=30, E=-70)); z.plant()
for e in ELDERS: z.crown(e["x"], e["z"], 12, e["h"])
for e in ELDERS: z.put("GiantElder", e["x"], e["z"], y=43, scale=e["h"] / 176, group="elders", crown_r=e["r"], height=e["h"], note="trunk r 13; five walkable roots; hollow with a stair only in Elder_1")
z.put("GiantElder", -205, 540, y=5, scale=0.35, group="young_elder", height=60); z.put("ElderStump", 128, -442, y=43, group="elders", yaw=-105); z.put("FallenElderTrunk", 236, -412, y=43, yaw=-98, group="elders", length=205, note="hollow, inner path 14 wide and 15 high; also walkable on top")
z.put("Heartwood", 0, 0, y=13, scale=1, group="hero", height=80); z.put("LongRoot", 30, -240, y=8, group="roots", note="three segments along the Long Root way, 11 wide, bark lips 2 high"); z.put("RootBridge", -478, -112, y=14, group="roots", length=205)
z.put("RootGate", -14, -424, y=44, yaw=0, group="gates", tag="GuardianGate"); z.put("RootGate", -68, -480, y=44, yaw=90, group="gates", tag="GuardianGate"); z.put("RootGate", 68, -492, y=44, yaw=-90, group="gates", tag="GuardianGate")
z.put("MistFalls", -512, -580, y=34, yaw=180, group="water", drop=68)
z.cliffs(["elder_shelf", "ravine", "blight_cliffs", "grey_terrace", "high_mist", "hollows", "knoll"], [(24, "CliffWall", 17), (46, "CliffMass", 44), (999, "CliffMassTall", 44)])
for n, k, x, v, r in [("den_rocks", ["BoulderA", "BoulderB", "BoulderD"], -352, 408, 22), ("dell_rim", ["BoulderA", "BoulderC"], -478, -8, 40), ("hollow_rocks", ["BoulderA", "BoulderD"], 60, 445, 60), ("stag_rocks", ["BoulderA", "BoulderB"], 632, -210, 62), ("shelf_rocks", ["BoulderA", "BoulderB"], 0, -500, 210), ("ravine_rocks", ["BoulderA", "BoulderB", "BoulderD"], -500, -300, 90),
                      ("ravine_rocks_s", ["BoulderA", "BoulderB", "BoulderD"], -480, 20, 110), ("ring_rocks", ["BoulderA", "BoulderB"], 0, 0, 240), ("glade_rocks", ["BoulderB", "BoulderD"], -470, 480, 230), ("blight_rocks", ["BoulderA", "BoulderB"], 560, 120, 160), ("tarn_rocks", ["BoulderA", "BoulderD"], -505, -640, 60)]:
    z.scatter(n, k, 14 if r < 100 else 26, x, v, r, gap=9)
z.put("StoneGiant", -452, -290, yaw=20, group="hero"); z.put("FallenGiantArch", -92, -214, yaw=10, group="hero"); z.edge_run("S", "EdgeTrunks", 53); z.edge_run("W", "EdgeTrunks", 53); z.edge_run("N", "CliffMassTall", 43)
for i, (x, v) in enumerate([(612, 104), (640, 82), (664, 52), (684, 18), (702, -20)]): z.put("ThornArch", x, v, yaw=-50 + i * 12, group="thorn_throat")
for x, v, s in [(540, 505, 1.2), (570, 540, 1.0), (512, 536, .8), (600, 500, 1.1), (618, 600, .9), (598, 588, .7), (640, 590, .55), (560, 475, .7), (520, 470, .6), (632, 625, 1.2), (490, 560, .7), (585, 610, .5)]: z.put("GiantGlowcap", x, v, scale=s, group="glowcap_grove")

# ------------------------------------------------------------------ views and checks
el = {e["id"]: e for e in ELDERS}; ctop = [(e["id"], e["x"], e["z"], 44 + e["h"] - 14) for e in ELDERS]
z.targets = ctop + [(n["name"], n["x"], n["z"], n["y"] + n["ht"]) for n in z.nodes.values() if n["name"]]
V = lambda i, n, eye, up, tgt, sees, close, mid, far: z.views4.append(dict(id=i, node=n, eye=[eye[0], round((z.ground_y(*eye) if up is None else up) + 6, 1), eye[1]], target=tgt, fov=70, sees=sees, close=close, middle=mid, far=far))
V("V1 Arrival", "portal", (-640, 640), None, [0, 120, -490], ["Elder_1", "Elder_2", "Kael's Camp"], "birch trunks, white flowers, camp smoke", "Kael's Camp on the bend", "seven... six glowing crowns above the dark wood")
V("V2 First roots", "young", (-232, 566), None, [-205, 34, 540], ["Young Elder"], "root loops, blue bell flowers", "Young Elder, 60 tall", "the big crowns repeat it in the distance")
V("V3 Rim Seat", "rimlook", (92, 322), None, [180, -10, 540], ["Boar Lowland", "Mud Wallow", "Truffle Oaks"], "rim grass and a bench stone", "boars on the hollow floor", "south wood wall")
V("V4 Ring to the Elders", "ring", (22, 250), None, [20, 90, -400], ["Elder_1", "The Heartwood"], "road and lantern stones", "the dead Heartwood, black against the glow", "living Elders behind it")
V("V5 Root Bridge", "rootbridge", (-478, -112), 14, [-512, 10, -560], ["Mist Falls", "Three-Step Falls"], "moss lip of the root", "ravine floor 48 below", "Mist Falls")
V("V6 Lantern Balcony", "balcony", (52, -398), 74, [0, 44, -490], ["Guardian Glade", "Elder_4", "Elder_3"], "blossom lanterns in the bark", "Guardian asleep in the ring", "ring of trunks and light")
V("V7 Crown Deck", "crown", (86, -388), 122, [0, 0, 60], ["The Heartwood", "Glowcap Grove", "Boar Lowland", "Kael's Camp", "Grey Cliff Lookout", "Great Root Bridge"], "leaves lit from below", "ring road and Heartwood", "every sub-region, and the town horizon")
V("V8 Grey Cliff", "lookout", (484, -246), None, [0, 80, -300], ["Elder_6", "The Heartwood", "Fallen Elder", "Elder_1"], "dead branches", "the grey line in the grass", "Elders at eye level")
z.views4[0]["far"] = "six glowing crowns above the dark wood"
z.large = {"balcony", "crown", "round_w", "round_n", "fallen", "rootbridge", "rootfoot", "heart", "mistfalls", "stonegiant"}
LOOP = ["rSW", "rS1", "rS2", "h1", "h2", "lowland", "h3", "wallow", "h4", "h5", "mush", "b2", "drowned", "posts", "greyline", "grove", "b3", "throat", "t1", "t2", "stag", "t3", "t4", "t5", "f1", "fallen"]
BACK = ["us1", "us2", "c4", "c3", "c2", "ws_deep", "w6", "w5", "w4", "tarn", "w3", "fogbell", "w2", "w1", "v7", "v67", "v6", "v6b", "v5", "ws_ravine", "v4", "v3", "v2", "mouth", "v1", "a1", "bridge", "a2", "rSW"]
BOSSES = [("glade", "Forest Guardian", 3), ("dell", "Moss Golem", 3), ("stag", "Blight Stag", 3), ("ghollow", "Heartbound Golem (dead end on purpose)", 1)]
LEVELS = [("ravine floor, below -20", -60, -20), ("hollow floor, -20 to -5", -20, -5), ("forest floor, -5 to 20", -5, 20), ("terraces, 20 to 40", 20, 40), ("Elder Shelf, 40 to 55", 40, 55), ("Grey Cliffs, above 55", 55, 200)]
if __name__ == "__main__":
    from finish import finish_forest
    finish_forest(z, ELDERS, LOOP, BACK, BOSSES, LEVELS, ctop)
