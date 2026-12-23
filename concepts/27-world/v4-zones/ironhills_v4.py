"""Iron Hills v4: 1400 x 1400 and caves, levels 7-13. Run: python3 ironhills_v4.py"""
import math
from zonelib import *

z = Zone("ironhills", "IRON HILLS: the forge under the snow   (1400 x 1400 and caves, level 7-13)", 1400, 45, ("Forge smoke", 0, -430, 460), 8,
         dict(accent="#8A3A12", rock="#8C8A8C", lo=0, hi=230, contour=20))
z.short = dict(thornback_boar="boars", ridge_goat="goats", cave_spider="spiders", frost_wolf="frost wolves", slagling="slaglings")
z.legend_up = "timber or stone stair, bridge"
def region(i, name, cx, cz, rx, rz, lv, col, ground, ws, lab):
    z.region(i, name, cx, cz, rx, rz, lv, col, 1, ws, "", ""); z.regions[-1].update(ground=ground, lab=lab)
region("A", "Greta's River", 370, 455, 300, 205, "7-8", "#8A5A12", "#A5B56C", "ws_cave", (300, 455))
region("B", "Pine Vale", -400, 455, 290, 210, "8-9", "#2C6B3C", "#7FA06B", "ws_pines", (-390, 405))
region("C", "Ore Ledges", 400, 20, 310, 200, "9-11", "#8F4A2A", "#B99A7C", "ws_watchtower", (430, 5))
region("D", "West Ledges", -410, 0, 300, 180, "9-11", "#3F5F8F", "#A3AEB8", "ws_gorge", (-420, 5))
region("E", "Hot Gorge and Iron Caves", -5, 50, 115, 225, "8-12", "#5B3A86", "#6F6660", "ws_bunkhouse", (-8, 95))
region("F", "Snow Pass", 0, -470, 680, 215, "11-13", "#2F6690", "#E9F0F6", "ws_hills_pass", (-470, -415))
region("G", "The Old Forge", 0, -370, 200, 125, "12-13", "#B0341C", "#D8D2CE", "ws_forge", (0, -455))

T3 = [(-760, -240), (-640, -222), (-545, -218), (-440, -226), (-330, -208), (-215, -222), (-110, -212), (-5, -200), (95, -210), (150, -216), (290, -196), (420, -190), (540, -204), (640, -226), (760, -236), (760, -760), (-760, -760)]
z.poly("east_tier", 62, 9, [(80, -230), (90, -70), (74, 50), (112, 166), (228, 228), (380, 226), (520, 252), (760, 236), (760, -230)], "East Ledges y 62")
z.poly("west_tier", 62, 9, [(-760, 160), (-600, 178), (-500, 200), (-330, 186), (-205, 150), (-120, 92), (-100, -20), (-112, -130), (-92, -230), (-760, -230)], "West Ledges y 62")
z.poly("gorge", 22, 46, [(-96, -230), (84, -230), (84, -40), (-96, -40)], "Hot Gorge y 8-22", rock=False)
z.poly("quarry", 42, 9, [(215, -75), (290, -88), (322, -40), (300, 12), (232, 16), (200, -28)], "Echo Quarry y 42")
z.poly("snow_tier", 132, 10, T3, "Snow Tier y 132")
z.poly("anvil_foot", 212, 34, [(-205, -335), (-110, -302), (0, -294), (120, -303), (212, -342), (240, -430), (200, -520), (90, -556), (-80, -560), (-190, -522), (-236, -430)], "Anvil Mountain")
z.poly("anvil_top", 288, 26, [(-104, -402), (-44, -382), (70, -386), (112, -414), (110, -456), (66, -482), (-68, -484), (-118, -448)], "Anvil Mountain top y 288")
z.poly("camp_knoll", 20, 22, [(575, 470), (640, 450), (660, 500), (620, 545), (570, 525)], "Cairn Knoll y 20", rock=False)

P, B = z.poi, z.bend
# A Greta's River
P("portal", "Portal to Greenhaven", 585, 605, "portal", "Arrive. A line of fire runs down the white mountain ahead.", ht=20)
P("camp", "Greta's Camp", 430, 432, "camp", "Talk to Greta, sell ore, buy potions, warm up at the fire.", ht=20, big=True)
P("ws_cave", "ws_cave", 492, 462, "waystone", "Attune: respawn and fast travel.")
P("liftlow", "Ore Lift", 400, 292, "play", "Ride the ore lift 54 studs up the cliff in ten seconds.", ht=50, big=True)
P("rails", "Old Mine Rails", 262, 372, "quest", "Drive the boars off the cart rails (main quest, 4 boars).", ht=12, big=True)
P("cart", "Runaway Cart", 338, 352, "event", "Event: jump on and brake a loaded cart before the buffers.", ht=8)
P("cave_low", "Lower Cave Mouth", 236, 248, "quest", "Enter the Iron Caves by the timber door (main quest).", ht=22, big=True)
P("wash", "Ore Wash", 356, 585, "resource", "Pan the shallows for silver grains; faster with two players.", ht=8)
P("jetty", "Anglers' Jetty", 205, 612, "play", "Cast a line from the jetty; the old angler tells cave stories.", ht=8)
P("cairn", "Greeting Cairn", 596, 505, "view", "First full view: camp, lift, fire river, forge gate.", ht=8, eye=7)
P("adit", "Boarded Adit", 560, 262, "secret", "Break the boards: a short dig with a silver vein and a chest.")
P("logbridge", "Log Bridge", 86, 520, "landmark", "Balance over the river on one huge pine, or wade below.", ht=8)
P("scale", "Broken Weighbridge", 178, 452, "ruin", "Load rocks until the scale balances: the clerk's drawer opens.", ht=12)
P("trout", "Trout Stones", -30, 560, "resource", "Herbs between flat stones; trout jump past your knees.", ht=5)
P("warmstones", "Warm Stones", 45, 352, "landmark", "The ground gets warm and black here. Steam hides the gorge.", ht=9, big=True)
P("sidings", "Sleeping Wagons", 500, 340, "ruin", "Three rail wagons under moss; one still holds iron ore.", ht=12)
P("r1", "Crooked Signpost", 320, 482, "landmark", "Four arms, one turned the wrong way. Fix it and the ranger thanks you.", ht=9)
P("r3", "River Meadow", 40, 440, "resource", "Pick herbs in the only flower field of the hills.", ht=6)
P("s1", "Coal Tip", 572, 350, "resource", "A black heap by the road: fill a sack for the smith.", ht=10, y=14)
P("s2", "Rust Digger", 640, 285, "ruin", "A rusted steam digger; start it and it opens a wall.", ht=16, y=29)
P("flume", "Timber Flume", 642, 392, "play", "Ride a log down the wooden flume, back to the portal.", ht=14)
P("boat", "Drowned Boat", 86, 574, "secret", "Dive for a boat's strongbox in the river bend.")
# B Pine Vale
P("r5", "Log Stacks", -290, 478, "play", "Knock out one wedge and the log pile rolls through the boars.", ht=9)
P("p3", "Blue Seep", -424, 246, "landmark", "Melt water runs down the cliff in thin blue threads.", ht=12, y=22)
P("p4", "Vale Switchback", -318, 234, "landmark", "The road climbs a cut in the cliff; ice glints between the stones.", ht=12, y=38)
P("crack", "Cracked Cliff", -140, 262, "secret", "Squeeze through a warm crack in the wall: a miner's cache.")
P("lodge", "Trapper's Lodge", -430, 482, "camp", "Trapper buys pelts, sells potions, marks wolf tracks on your map.", ht=22, big=True)
P("ws_pines", "ws_pines", -492, 535, "waystone", "Attune: respawn and fast travel.")
P("spring", "Hot Spring", -588, 418, "play", "Sit in the warm pool: cold wears off and you heal.", ht=8, big=True)
P("falls", "Frozen Waterfall", -562, 212, "landmark", "A 54-stud curtain of blue ice; water still runs inside it.", ht=54, big=True)
P("grotto", "Mana Grotto", -620, 214, "secret", "Slip behind the ice: a blue crystal room.", ht=8)
P("trapline", "Old Trapline", -330, 588, "play", "Spring seven rusty traps without a scratch; keep the iron.", ht=5)
P("sawpit", "Sawpit", -250, 508, "resource", "Fell pines, roll logs into the pit, take planks.", ht=10)
P("icepond", "Ice Pond", -610, 606, "play", "Slide across thin ice; three coins glint under it.", ht=5)
P("ford", "Pine Vale Ford", -166, 442, "landmark", "Ride through the river; the pines close behind you.", ht=9, big=True)
P("sled", "Sled Run End", -262, 322, "play", "Land in the snow bank; beat the best time carved on the post.", ht=8)
P("giantpine", "Grandfather Pine", -566, 372, "landmark", "The oldest pine, 80 tall. Climb the pegs to an eagle nest.", ht=80, big=True)
P("lostcamp", "Snowed-in Tent", -158, 610, "ruin", "Dig out a tent; a letter asks Greta for help.", ht=6)
P("mosshut", "Charcoal Hut", -92, 380, "resource", "Coal sacks behind a round hut; the smith in town pays well.", ht=12)
P("howl", "Howling Rock", -405, 610, "event", "Night event: a veteran boar and its herd come down the rock.", ht=16)
# C Ore Ledges
P("sp2", "Wind Gap", 385, -152, "view", "The serpentine passes a notch: wind pushes, the valley opens.", ht=8, y=87, eye=7)
P("sp4", "Ice Curtain", 208, -185, "landmark", "Icicles as long as spears hang over the road.", ht=22, y=120, big=True)
P("q2", "Tally Wall", 322, 52, "ruin", "Miners' marks on a wall: find the day that is missing.", ht=8)
P("cbe", "Chain Bridge, east", 98, -2, "landmark", "Wind the winch and a basket of ore comes up from the gorge.", ht=26)
P("ledges", "Ore Ledges", 520, 60, "resource", "Rust-red steps full of iron ore; ore vein rush happens here.", ht=14, big=True)
P("tower", "Old Watchtower", 538, -72, "camp", "Scout Brann's fire. Take his quests, climb the tower.", ht=44, big=True)
P("towertop", "Tower Top", 560, -80, "view", "All three tiers at once, and the town far to the east.", ht=6, y=100, deck=True, eye=6)
P("ws_tower", "ws_watchtower", 440, -80, "waystone", "Attune: respawn and fast travel.")
P("lifttop", "Lift Top Station", 392, 198, "quest", "Step off the lift; the wheel house looks over camp.", ht=22, big=True)
P("vein", "Ore Vein Rush", 330, 100, "event", "Zone event: a rich vein opens for three minutes, everyone digs.", ht=8)
P("chute", "Ore Chute", 612, 132, "play", "Slide down the old chute to the lower road.", ht=14)
P("rest", "Miner's Rest", 200, 128, "ruin", "Bunks, a stove and a card game somebody never finished.", ht=14)
P("crane", "Crane Deck", 118, 78, "view", "Lean over the edge: the hot river glows 50 studs below.", ht=24, eye=7)
P("quarryfloor", "Echo Quarry", 262, -36, "play", "Shout or strike: the echo cracks a loose wall with ore behind it.", ht=8, y=42, big=True)
P("powder", "Powder Shed", 318, -108, "event", "Carry one keg to the marked wall, step back, collect the ore.", ht=12)
P("toll", "Old Toll House", 166, -112, "ruin", "Pay one iron ore into the box and the stone bar lifts.", ht=18, big=True)
P("boots", "The Smith's Boots", 652, -20, "ruin", "Two stone boots, each big as a hut. Where is the rest?", ht=22, big=True)
P("pocket", "Silver Pocket", 655, -150, "resource", "A silver vein on a narrow ledge over the drop.", ht=8)
P("goatpath", "Goat Steps", 668, 228, "landmark", "Goats jump the switchbacks; follow one to a salt niche.", ht=10, y=44)
# D West Ledges
P("p5", "Sled Hut", -222, 206, "play", "Take a sled and race the groove down into the vale.", ht=12, y=53)
P("p7", "Chain House", -160, 30, "ruin", "The bridge keeper's house: pull the chain, hear the bridge sing.", ht=18, big=True)
P("i1", "Salt Lick", -560, -40, "resource", "Goats come here for salt; find a shed horn in the grass.", ht=6)
P("webvent", "Web Vent", -312, -182, "secret", "Silk streams from a crack. Cut it and drop into the spider caves.")
P("i3", "Ice Stair", -590, -178, "landmark", "The road climbs 70 studs between walls of blue ice.", ht=26, y=92, big=True)
P("ws_gorge", "ws_gorge", -262, 62, "waystone", "Attune: respawn and fast travel.")
P("chainw", "Chain Bridge, west", -112, -76, "landmark", "Ride a chain bridge 40 studs above the river of metal.", ht=26, big=True)
P("cave_mid", "Middle Cave Mouth", -338, -52, "quest", "The caves come out here, high above the vale.", ht=18, big=True)
P("icicle", "Icicle Gallery", -500, 58, "play", "Run under hanging ice; shoot it down on goats below.", ht=20, big=True)
P("harp", "Wind Harp", -190, -150, "play", "Old chains sing in the wind; strike three notes for the door.", ht=24)
P("frozencart", "Frozen Cart", -412, 128, "ruin", "Melt the cart with a torch: tools and a miner's map.", ht=8)
P("hermit", "Hermit's Shelf", -640, 60, "camp", "A hermit trades horns for potions and knows the forge song.", ht=14, big=True)
P("silver", "Silver Vein", -492, -112, "resource", "Three silver nodes in blue rock, goats on guard.", ht=8)
P("icebridge", "Ice Bridge", -300, 122, "landmark", "A natural arch of ice over a crack in the ledge.", ht=12)
P("valeview", "Vale Seat", -338, 172, "view", "Sit on the edge; Pine Vale is a dark sea 54 studs below.", ht=6, eye=7)
P("eagle", "Eagle Ledge", -648, -92, "secret", "A nest behind a rock fin with a stolen ring in it.")
P("snowpipe", "Cracked Water Pipe", -196, 40, "event", "Turn two valves: melt water hits the gorge and steam blinds slaglings.", ht=9)
# E Hot Gorge and Iron Caves
P("slagfield", "Slag Field", 22, 188, "landmark", "Black glassy crust, orange cracks. Keep moving or burn.", ht=8, big=True)
P("slagpool", "Slag Pool", -34, 128, "resource", "The river ends here. Break cooled slag for forge iron.", ht=8, big=True)
P("doore", "East Cave Door", 60, 34, "landmark", "A stone door in the gorge wall, out of the heat.", ht=16)
P("doorw", "West Cave Door", -86, -8, "landmark", "Cross the river on cold slabs to the western caves.", ht=16)
P("fallfoot", "Foot of the Metalfall", 6, -160, "view", "Stand below a 110-stud fall of liquid metal.", ht=10, eye=6, big=True)
C_ = dict(cave=True)
P("tunnel", "Crystal Tunnels", 176, 172, "landmark", "Mine six iron seams by crystal light; first spiders.", y=4, **C_)
P("crystal", "Crystal Hall", 128, 96, "quest", "The deep hall of two quests: mine, fight, look up.", y=2, **C_)
P("glowlake", "Glow Lake", 236, 62, "resource", "Blind fish glow in black water; mana crystals on the shore.", y=0, **C_)
P("undermine", "Drowned Shaft", 262, 160, "ruin", "Pump the water out to reach a miners' chest.", y=6, **C_)
P("gallery", "Slag Gallery", 118, -66, "view", "Stone windows open on the river of metal.", y=34, eye=6, **C_)
P("ws_bunk", "ws_bunkhouse", -128, -10, "waystone", "Attune: the only stone inside the caves.", y=24, **C_)
P("bunk", "Miners' Bunkhouse", -164, -26, "camp", "Lamps still burn. Safe room before the spider caves.", y=34, **C_)
P("well", "Bottomless Well", -238, 6, "secret", "Drop a stone, count, then trust the ledge below.", y=30, **C_)
P("webs", "Web Shaft", -318, -160, "landmark", "Climb between webs as thick as rope.", y=36, **C_)
P("nest", "Ancient Spider's Nest", -430, -330, "boss", "Ancient Spider, level 10 elite; spiderlings at two thirds and one third.", y=96, ht=20, **C_)
P("cooling", "Cooling Tunnels", -268, -396, "ruin", "Racks of cold blades; slaglings crawl out of the grates.", y=104, **C_)
# F Snow Pass
P("ps", "Frozen Gatehouse", 300, -262, "ruin", "An old customs gate: turn the frozen wheel to raise the bar.", ht=18, y=132)
P("i6", "Snow Door", -390, -276, "landmark", "Two leaning ice blocks: step through and the gate glows ahead.", ht=20, y=132, big=True)
P("o1", "Ice Cutters' Yard", -500, -286, "resource", "Saw clear ice blocks; the innkeeper in town wants them.", ht=10)
P("n3", "Snow Cornice", 512, -494, "view", "Stand on the overhang and jump off before it breaks.", ht=8, eye=7)
P("cabin", "Locked Cabin", -628, -618, "ruin", "The key is frozen in the lake. Inside: a bed, a chest, a song sheet.", ht=14, big=True)
P("hollow", "Slide Hollow", 385, -634, "play", "Slide round an ice bowl and shoot up the far side.", ht=6)
P("ws_ice", "ws_ice_cave", -512, -446, "waystone", "Attune: stone for the west snow and the spider's nest.")
P("pass", "Pass Lookout", 346, -208, "view", "The whole zone below you; Greenhaven's gate lights in the east.", ht=10, eye=8, big=True)
P("ws_pass", "ws_hills_pass", 312, -312, "waystone", "Attune: respawn and fast travel.")
P("outpost", "Pass Outpost", 462, -338, "camp", "Rangers, a fire, potions. They warn of the avalanche slope.", ht=20, big=True)
P("aval", "Avalanche Slope", 430, -520, "event", "Zone event: outrun the snow, then fight what it uncovered.", ht=10, big=True)
P("caravan", "Buried Caravan", 575, -560, "ruin", "Dig out five wagons; one is still locked.", ht=10, big=True)
P("banners", "Frozen Banners", 600, -330, "ruin", "Stiff old flags mark a lost battle; read the four names.", ht=20)
P("archice", "Blue Arch", -585, -318, "landmark", "Ride through an arch of blue ice.", ht=34, big=True)
P("icecave", "Ice Cave Mouth", -560, -470, "landmark", "A frozen throat that leads down to the spider's nest.", ht=24, big=True)
P("lake", "Frozen Lake", -398, -560, "play", "Skate; break three soft spots to free a frozen chest.", ht=6, big=True)
P("bellowtop", "Bellows Shaft", 12, -592, "landmark", "Warm air roars out of the mountain: the back door of the forge.", ht=26, big=True)
P("cairn2", "Climbers' Cairn", 236, -626, "secret", "Add a stone to the cairn and follow the ribbons to a cache.")
P("vents", "Steam Vents", -196, -262, "play", "Hop from vent to vent; the hot air lifts you onto a rock.", ht=16)
P("warmcrack", "Warm Crack", 262, -432, "secret", "Snow melts round a crack in the mountain: crawl in, warm up, find a chest.")
P("wolfden", "White Den", -300, -470, "ruin", "Frost wolves sleep in a broken snow hut.", ht=12)
P("sentinel", "Snow Sentinel", 150, -630, "ruin", "A stone head buried to the eyes. The boots were his.", ht=26)
P("snowfort", "Snow Fort", 590, -455, "play", "Climb the snow walls and throw snowballs at friends.", ht=12)
P("frosttree", "Glass Pines", -480, -625, "resource", "Pines cased in ice; break off frost shards.", ht=30)
P("mammoth", "Mammoth Bones", -180, -622, "ruin", "Walk through a rib cage as long as a street.", ht=22, big=True)
# G The Old Forge
P("gate", "Forge Gate", 48, -286, "landmark", "A stone gate 58 studs high with a red glow behind it.", ht=58, big=True, y=132)
P("court", "Quench Court", 84, -252, "ruin", "Giant tongs and a cracked anvil. Carvings show how he was made.", ht=16)
P("slabbridge", "Slab Bridge", -31, -246, "view", "Snow on both sides, liquid metal rushing under your feet.", ht=6, y=135, deck=True, eye=6)
P("ws_forge", "ws_forge", 142, -278, "waystone", "Attune: the last stone before the forge boss.")
P("hall", "Forge Hall", 0, -414, "boss", "Boss: the Forgekeeper, level 13. Use the snow chutes to crack him.", y=118, ht=30, **C_)
P("mould", "Mould Room", 116, -444, "secret", "A room of sword moulds; one shape is a key.", y=118, **C_)
P("bellows", "Great Bellows", 10, -510, "play", "Jump on the bellows: a blast of air throws you to the balcony.", y=130, **C_)

for i, x, v, *y in [("s0", 510, 398, 9), ("fb", 652, 540), ("s3", 640, 200, 45), ("s4", 588, 126, 60), ("k1", 506, -6), ("k2", 496, -72, 63), ("sp1", 458, -128, 72), ("sp3", 290, -166, 104), ("sp5", 164, -238, 131),
                    ("r2", 178, 486), ("r4", -62, 430), ("p1", -520, 430), ("p2", -512, 296, 9), ("p6", -184, 126, 62), 
                    ("q1", 200, 44), ("i0", -430, -40), ("i2", -630, -112, 76), ("i4", -492, -184, 108), ("i5", -420, -206, 122), 
                    ("n1", 392, -292), ("n2", 540, -392), ("n4", 330, -580), ("n5", 118, -596), ("n6", -110, -596), ("n7", -290, -584), ("n8", -500, -540), ("n9", -596, -400), ("m1", -134, -238), ("m2", -290, -262),
                    ("g1", 34, 268), ("g2", 40, 112), ("g3", 38, -60), ("x1", 40, -120)]:
    B(i, x, v, y[0] if y else None)
for i, x, v, y in [("ca", -262, -84, 40), ("cw", -366, -226, 42), ("cm", -526, -434, 110), ("cn", -294, -74, 41), ("cb", -404, -270, 66), ("cc", -140, -412, 112), ("cd", 24, -350, 124), ("ce", 178, -8, 18)]: B(i, x, v, y, cave=True)
W = z.way
W("road", 16, "ground", "portal", "camp", name="Portal Road")
W("road", 16, "ground", "camp", "s0", "s1", "s2", "s3", "s4", "ledges", "k1", "k2", "sp1", "sp2", "sp3", "sp4", "sp5", "court", name="The Serpentine")
W("road", 14, "ground", "camp", "r1", "r2", "r3", "r4", "ford", "r5", "lodge", "p1", "p2", "p3", "p4", "p5", "p6", "p7", "chainw", name="River and Vale Ride")
W("road", 14, "bridge", "chainw", "cbe", name="Chain Bridge"); W("road", 14, "ground", "cbe", "q1", "q2", "ledges", name="Ledge Ride")
W("road", 14, "bridge", "court", "slabbridge", "m1", name="Slab Bridge"); W("road", 14, "ground", "m1", "vents", "m2", "i6", name="Snow Ride south")
W("road", 12, "ground", "p7", "ws_gorge", "cave_mid", "i0", "i1", "i2", "i3", "i4", "i5", "i6", name="Ice Stair Ride")
W("road", 14, "ground", "sp5", "ps", "n1", "outpost", "n2", "n3", "aval", "n4", "n5", "bellowtop", "n6", "n7", "lake", "n8", "icecave", "n9", "archice", "o1", "i6", name="Snow Loop")
T = lambda *a, **k: W("trail", 6, "ground", *a, **k)
T("camp", "ws_cave", "cairn", "portal"); T("camp", "liftlow", "cart", "rails", "cave_low"); T("rails", "scale", "r2"); T("cave_low", "warmstones", "g1", "slagfield", "g2", "doore", "g3", "x1", "fallfoot"); T("s0", "sidings", "s1"); T("sidings", "liftlow")
W("trail", 8, "stair", "liftlow", "lifttop", name="Ore Lift"); T("lifttop", "vein", "q2"); T("goatpath", "s3"); T("s2", "flume", "fb", "portal"); T("jetty", "boat", "trout"); T("n8", "cabin", "frosttree"); T("cairn2", "hollow"); T("icecave", "ws_ice"); W("trail", 8, "stair", "tower", "towertop", name="Tower stair")
T("r1", "wash", "jetty", "logbridge", "trout", "lostcamp", "ford"); T("logbridge", "r3"); T("warmstones", "r4"); T("r4", "mosshut", "slagfield")
T("lodge", "ws_pines", "icepond", "spring", "p1"); T("lodge", "howl", "trapline", "sawpit", "r5"); T("trapline", "lostcamp"); T("p1", "giantpine"); T("p2", "falls"); W("trail", 6, "stair", "p5", "sled", name="Sled Run"); T("sled", "p3"); T("sled", "crack")
T("ws_tower", "sp1"); T("k2", "tower", "boots"); T("tower", "pocket", "boots"); T("k1", "boots"); T("s4", "chute", "s3"); T("q1", "rest", "vein"); T("rest", "crane", "cbe"); T("q1", "quarryfloor", "toll", "cbe"); T("toll", "powder", "ws_tower")
T("p6", "icebridge", "valeview", "frozencart", "icicle", "hermit", "i1"); T("ws_gorge", "icebridge"); T("p7", "snowpipe", "ws_gorge"); T("chainw", "harp", "cave_mid"); T("i0", "silver"); T("hermit", "eagle"); W("trail", 6, "stair", "eagle", "i2", name="Fin steps"); T("cave_mid", "webvent", "harp"); T("icicle", "i0")
T("doore", "slagpool", "slagfield"); W("trail", 8, "stair", "doore", "doorw", name="Cold slabs")
T("ws_pass", "ps", "pass"); T("ws_pass", "warmcrack", "n4"); T("outpost", "banners", "snowfort", "n3"); T("snowfort", "caravan", "aval"); T("n4", "cairn2", "sentinel", "n5"); T("n6", "mammoth", "n7", "wolfden", "m2"); T("lake", "frosttree", "n8"); T("court", "ws_forge"); T("ws_pass", "ws_forge")
K = lambda *a, **k: W("trail", 11, "cave", *a, **k)
K("cave_low", "tunnel", "crystal", "doore", name="Crystal Tunnels"); K("cave_low", "undermine", "glowlake", "crystal"); K("glowlake", "ce", "gallery"); W("trail", 6, "stair", "gallery", "toll", name="Rope Shaft")
K("doorw", "ws_bunk", "bunk", "ca", "cn", "cave_mid", name="West Caves"); K("ca", "webs", "cw", "cb", "nest"); K("nest", "cm", "icecave"); K("nest", "cooling", "cc", "hall", name="Cooling Tunnels"); K("bunk", "well", "ca")
W("trail", 24, "cave", "court", "gate", "cd", "hall", name="Forge Gate Hall"); K("bellowtop", "bellows", "hall", name="Bellows Shaft"); K("hall", "mould")
W("secret", 4, "ground", "falls", "grotto"); W("secret", 4, "ground", "s2", "adit", "sidings")
for i in ("ws_bunk", "tunnel", "crystal", "glowlake", "undermine", "gallery", "bunk", "well", "webs", "nest", "cooling", "ce", "ca", "cb", "cc", "slagfield"): z.nodes[i]["region"] = "E"
for i, g_ in dict(hall="G", mould="G", bellows="G", cd="G", ws_forge="G", slabbridge="G", court="G", gate="G", warmstones="A", trout="B", mosshut="B", sled="B", giantpine="B", valeview="D", crane="C", toll="C", rest="C", chainw="D", p4="B", p3="B", p5="D", crack="B", cbe="C", sp2="C", sp4="F", powder="C", warmcrack="F", i3="D", i6="F", s2="A", s1="A", webvent="D", i1="D", ps="F", boat="A", goatpath="C", towertop="C", bellowtop="F", harp="D", snowpipe="D", logbridge="A", vents="F", ws_pass="F", falls="B", grotto="B", cave_low="A", liftlow="A", adit="A", rails="A", r3="A").items(): z.nodes[i]["region"] = g_

M = z.mob
M("Boar_Rails", "thornback_boar", 268, 322, 3, "7-8", 14); M("Boar_River", "thornback_boar", 280, 540, 3, "7-8", 14); M("Boar_Bank", "thornback_boar", 118, 392, 3, "7-8", 14); M("Boar_South", "thornback_boar", 470, 590, 3, "7-8", 14)
M("Boar_Pines", "thornback_boar", -338, 420, 3, "8-9", 14); M("Boar_Rock", "thornback_boar", -455, 620, 3, "8-9", 14); M("Boar_Saw", "thornback_boar", -215, 565, 3, "8-9", 14); M("Boar_Vale", "thornback_boar", -430, 335, 3, "8-9", 14); M("Boar_West", "thornback_boar", -620, 510, 3, "8-9", 14)
M("Goat_Ledge", "ridge_goat", 418, 122, 2, "9-10", 14); M("Goat_Quarry", "ridge_goat", 372, -40, 2, "9-11", 14); M("Goat_Boots", "ridge_goat", 640, 48, 2, "9-11", 14); M("Goat_Tower", "ridge_goat", 610, -140, 2, "10-11", 13)
M("Goat_Vale", "ridge_goat", -410, 60, 2, "9-10", 14); M("Goat_Icicle", "ridge_goat", -572, 112, 2, "9-11", 14); M("Goat_Silver", "ridge_goat", -440, -128, 2, "10-11", 13); M("Goat_West", "ridge_goat", -600, 0, 2, "10-11", 13)
M("Slag_Field", "slagling", 58, 158, 3, "10-11", 12); M("Slag_Gorge", "slagling", 54, -100, 3, "11-12", 12)
M("Slag_Cooling", "slagling", -210, -412, 3, "12-13", 12, y=106, cave=True); M("Slag_Hall", "slagling", 22, -340, 3, "12-13", 12, y=124, cave=True); M("Slag_Bellows", "slagling", 6, -546, 2, "12-13", 10, y=136, cave=True)
M("Spider_Tunnel", "cave_spider", 160, 140, 3, "8-9", 13, y=4, cave=True); M("Spider_Lake", "cave_spider", 262, 100, 3, "8-9", 13, y=2, cave=True); M("Spider_Gallery", "cave_spider", 190, 8, 3, "9-10", 13, y=16, cave=True)
M("Spider_West", "cave_spider", -226, -60, 3, "9-11", 13, y=38, cave=True); M("Spider_Webs", "cave_spider", -348, -204, 3, "10-12", 13, y=40, cave=True)
M("Frost_Pass", "frost_wolf", 380, -400, 3, "11-12", 15); M("Frost_East", "frost_wolf", 545, -270, 3, "11-12", 15); M("Frost_Caravan", "frost_wolf", 510, -595, 3, "12-13", 15); M("Frost_Arch", "frost_wolf", -520, -370, 3, "11-12", 15); M("Frost_Den", "frost_wolf", -330, -410, 3, "11-13", 15); M("Frost_Lake", "frost_wolf", -300, -640, 3, "12-13", 13); M("Frost_North", "frost_wolf", 270, -540, 3, "12-13", 14)
M("AncientSpider", "ancient_spider", -442, -336, 1, "10-10", 26, True, y=96, cave=True, note="elite, floor flat r 26"); M("Forgekeeper", "forgekeeper", 0, -420, 1, "13-13", 46, True, y=118, cave=True, note="new boss, arena r 46, ceiling 80+")

z.stream("Vale river", [(-560, 236), (-558, 276), (-506, 350), (-440, 380), (-360, 382), (-262, 388), (-190, 424), (-120, 470), (-40, 524), (80, 566), (190, 590), (300, 640), (322, 699)], 14, 5)
z.stream("River of metal, snow", [(8, -293), (4, -280), (-14, -262), (-40, -238), (-46, -222), (-46, -208)], 13, 5, "metal"); z.stream("River of metal, gorge", [(-46, -188), (-52, -146), (-42, -98), (-14, -44), (14, 4), (22, 36), (4, 84), (-34, 128)], 14, 3, "metal")
z.fx += [dict(kind="pond", x=-398, z=-560, r=46, col="#BFE4F2"), dict(kind="pond", x=-588, z=418, r=16, col="#7FD6D8"), dict(kind="pond", x=-610, z=606, r=26, col="#CDE9F2"), dict(kind="pond", x=-560, z=236, r=22)]
for x, v, r, y in [(430, 432, 30, 9), (585, 605, 24, 9), (-430, 482, 24, 9), (538, -72, 16, 62), (462, -338, 24, 132), (84, -252, 26, 132), (-640, 60, 16, 62), (-398, -560, 50, 131), (12, -592, 14, 134)]: z.pad(x, v, r, y)
for q in z.spawn4:
    if not q["cave"]: z.pad(q["x"], q["z"], q["radius"], None, 8)
z.solid += [[(-215, -335), (-110, -292), (120, -292), (222, -342), (250, -430), (205, -530), (90, -566), (-80, -570), (-200, -530), (-246, -430)]]
z.corridors += [((585, 605), (120, -100), 16), ((585, 605), (430, 432), 20), ((430, 432), (90, 100), 14), ((-430, 482), (-60, 60), 12), ((-166, 442), (0, 150), 16), ((178, 486), (20, 200), 14), ((618, 500), (300, 250), 12), ((-338, 172), (-400, 460), 12), ((346, -208), (100, -262), 14), ((346, -200), (548, -72), 12), ((-196, -262), (40, -262), 14), ((462, -338), (200, -290), 12), ((45, 352), (0, 150), 14)]
z.keepouts += [(48, -270, 80), (-566, 372, 16), (612, 132, 16)]
WD = z.wood; F1, S1 = dict(FirL=4, FirM=3, FirS=1), dict(SnowFirL=2, SnowFirM=3)
WD("vale", -420, 460, 285, 200, 21, dict(PineXL=3, FirL=3, FirM=2)); WD("vale_south", -250, 620, 260, 60, 20, dict(PineXL=2, FirL=2, FirM=1)); WD("river_east", 380, 520, 290, 150, 36, dict(FirL=2, FirM=2, BirchM=2, BirchS=1)); WD("south_edge", 300, 665, 300, 30, 19, F1); WD("mid_bank", 40, 430, 190, 90, 31, dict(FirM=3, FirL=2, BirchS=1)); WD("east_edge", 662, 400, 30, 240, 19, F1)
WD("ledge_east", 420, 40, 270, 180, 44, dict(FirM=2, FirS=2)); WD("ledge_west", -400, 20, 280, 160, 40, dict(FirM=2, FirS=2, SnowFirM=1)); WD("snow_east", 450, -440, 230, 180, 34, S1); WD("snow_west", -440, -440, 230, 190, 33, S1); WD("snow_north", 0, -640, 640, 24, 22, S1); WD("snow_rim", 0, -236, 620, 16, 30, S1)
def tint(X, Z, H, C):
    w = smooth((H - 92) / 26)[..., None]; C = C * (1 - w) + np.array([236, 243, 249.0]) * w
    ice = (smooth((H - 48) / 10) * (1 - smooth((H - 80) / 10)) * smooth((-X - 60) / 120) * 0.5 * (0.6 + 0.4 * np.sin(X / 19) * np.sin(Z / 23)))[..., None]; C = C * (1 - ice) + np.array([226, 236, 244.0]) * ice
    d = np.full(X.shape, 1e9)
    for q in z.water:
        if q["kind"] == "metal":
            for (ax, az), (bx, bz) in zip(q["pts"], q["pts"][1:]):
                t = np.clip(((X - ax) * (bx - ax) + (Z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2), 0, 1); d = np.minimum(d, np.hypot(X - ax - t * (bx - ax), Z - az - t * (bz - az)))
    g = np.exp(-d / 26)[..., None] * 0.75; C = C * (1 - g) + np.array([255, 128, 40.0]) * g
    s = smooth(1.6 - np.hypot((X - 0) / 60, (Z - 130) / 75))[..., None] * 0.5 * (1 - w); return C * (1 - s) + np.array([58, 50, 48.0]) * s
z.colors["tint"] = tint; z.colors["tree_fn"] = lambda x, v, fam: {"Snow": "#B9D3DC", "Fir": "#2A5E48", "Birch": "#B5C968", "Oak": "#3D7B41"}[fam]

z.boss, z.portal, z.start = "hall", "portal", "camp"
z.build(dict(N=70, W=60, S=34, E=-45)); z.plant()
for k, x, v, y, yaw, kw in [("ForgeGate", 48, -288, 132, 180, dict(note="58 high, 46 wide, opening 26 x 40; front to the south")), ("ForgeCulvert", 8, -295, 128, 180, {}), ("Metalfall", -46, -198, 132, 180, dict(drop=110)), ("ChainBridge", -7, -39, 62, 107, dict(length=222, width=14)), ("SlabBridge", -31, -246, 135, 94, dict(length=112)),
                            ("OreLift", 398, 250, 8, 180, dict(rise=54)), ("Watchtower", 560, -84, 62, 240, {}), ("StoneBoots", 652, -20, 62, 250, {}), ("StoneHead", 150, -640, 132, 200, {}), ("FrozenFalls", -562, 196, 62, 180, dict(drop=54)), ("GrandfatherPine", -566, 372, 9, 0, {}), ("IceArch", -585, -318, 132, 60, {}), ("MammothRibs", -180, -622, 132, 80, {}), ("BellowsShaftTop", 12, -578, 134, 0, {}), ("SmokeColumn", 0, -430, 288, 0, dict(height=172)), ("CaveMouthTimber", 236, 232, 8, 180, {}), ("CaveMouthRock", -338, -66, 62, 180, {}), ("CaveMouthRock", -560, -455, 132, 180, {})]:
    z.put(k, x, v, y=y, yaw=yaw, group="hero", **kw)
z.cliffs(["east_tier", "west_tier", "snow_tier", "quarry"], [(24, "CliffWall", 17), (58, "CliffMassIron", 48), (999, "CliffGrandIron", 48)])
for n, k, x, v, r, c in [("rails_rocks", ["BoulderA", "BoulderB"], 270, 380, 90, 14), ("river_rocks", ["BoulderB", "BoulderD"], 200, 580, 200, 26), ("vale_rocks", ["BoulderA", "BoulderB"], -420, 470, 220, 24), ("ledge_e_rocks", ["BoulderA", "BoulderD"], 420, 30, 230, 34), ("ledge_w_rocks", ["BoulderA", "BoulderD"], -400, 20, 230, 34), ("gorge_slag", ["SlagA", "SlagB"], 0, 60, 120, 34), ("snow_e_rocks", ["BoulderA", "BoulderB"], 470, -430, 190, 26), ("snow_w_rocks", ["BoulderA", "BoulderB"], -450, -430, 190, 26)]:
    z.scatter(n, k, c, x, v, r, gap=9)
z.edge_run("N", "EdgeCliffSnow", 58); z.edge_run("W", "EdgeCliffSnow", 58)

# iron on the cave path, before the lift: main_deep_veins needs 6 ore between the cave door and area_cave_depths (asked by E, approved by the coordinator)
z.ore = []
_c = next(c for c in z.chains if c["name"] == "Crystal Tunnels")["pts"]; _d = 0.0; _want = [50, 62, 74, 86, 98, 110]
for _a, _b in zip(_c, _c[1:]):
    _l = math.hypot(_b[0] - _a[0], _b[1] - _a[1])
    while _want and _d + _l >= _want[0]:
        t = (_want.pop(0) - _d) / _l; s_ = -1 if len(z.ore) % 2 else 1; ux, uz = (_b[0] - _a[0]) / _l, (_b[1] - _a[1]) / _l; off = 6.5 if math.hypot(_a[0] - 176, _a[1] - 172) > 14 else 14
        z.ore.append(dict(x=round(_a[0] + (_b[0] - _a[0]) * t - uz * off * s_, 1), y=round(_a[2] + (_b[2] - _a[2]) * t, 1), z=round(_a[1] + (_b[1] - _a[1]) * t + ux * off * s_, 1), where="Crystal Tunnels"))
    _d += _l
z.ore += [dict(x=x, y=2, z=v, where="Crystal Hall") for x, v in ((103, 110), (112, 123), (124, 67))]

wonder = [("Forge Gate", 48, -284, 184), ("Metalfall lip", -46, -204, 136), ("Metalfall", -46, -192, 84), ("River of metal in the snow", -14, -262, 134)]
z.targets = wonder + [("Forge smoke", 0, -430, 460)] + [(n["name"], n["x"], n["z"], n["y"] + n["ht"]) for n in z.nodes.values() if n["name"] and n["name"] != "Forge Gate"]
V = lambda i, n, eye, up, tgt, sees, close, mid, far: z.views4.append(dict(id=i, node=n, eye=[eye[0], round((z.ground_y(*eye) if up is None else up) + 6, 1), eye[1]], target=tgt, fov=70, sees=sees, close=close, middle=mid, far=far))
V("V1 Arrival", "portal", (585, 605), None, [20, 150, -290], ["Forge Gate", "Greta's Camp", "Ore Lift"], "pines and white stones", "camp smoke and the ore lift on the cliff", "Anvil Mountain, red gate, a thread of fire")
V("V2 Warm Stones", "warmstones", (40, 340), None, [-40, 60, -190], ["Metalfall", "Metalfall lip"], "steam and black glass", "slag field with orange cracks", "the Metalfall between two cliffs")
V("V3 Vale Seat", "valeview", (-338, 178), None, [-440, 30, 470], ["Trapper's Lodge", "Grandfather Pine"], "icicles on the lip", "dark pine sea, lodge smoke", "south ridge")
V("V4 Chain Bridge", "bridge", (0, -36), 62, [-40, 100, -200], ["Metalfall", "Metalfall lip", "Forge Gate"], "chains and planks", "river of metal below", "Metalfall and the gate above it")
V("V5 Tower Top", "towertop", (560, -80), 100, [0, 120, -120], ["Forge Gate", "Ore Ledges", "Chain Bridge, west", "Lift Top Station"], "parapet and signal fire", "ledges, quarry, chain bridge", "gate and gorge")
V("V6 Pass Lookout", "pass", (346, -200), None, [430, 20, 430], ["Old Watchtower", "Greta's Camp", "Lift Top Station"], "snow lip and a wind-bent pine", "ledges and tower below", "river, camp and the lights of Greenhaven")
V("V7 Slab Bridge", "slabbridge", (-31, -246), 135, [48, 160, -290], ["Forge Gate", "River of metal in the snow"], "snow edge over glowing metal", "Quench Court with giant tongs", "Forge Gate, 58 high")
V("V8 Snow west", "i6", (-390, -276), None, [40, 170, -290], ["Forge Gate", "Steam Vents"], "blue ice blocks", "steam columns in the snow", "gate glow on the snow")
z.large = {"gate", "chainw", "liftlow", "fallfoot", "towertop"}
LOOP = ["camp", "s0", "s1", "s2", "s3", "s4", "ledges", "k1", "k2", "sp1", "sp2", "sp3", "sp4", "sp5", "court", "slabbridge", "m1", "vents", "m2", "i6", "i5", "i4", "i3", "i2", "i1", "i0", "cave_mid", "ws_gorge", "p7", "p6", "p5", "p4", "p3", "p2", "p1", "lodge", "r5", "ford", "r4", "r3", "r2", "r1", "camp"]
BOSSES = [("hall", "Forgekeeper", 3), ("nest", "Ancient Spider", 3)]
LEVELS = [("river and vale, below 30", -60, 30), ("climbs, 30 to 50", 30, 50), ("ledges, 50 to 80", 50, 80), ("climbs, 80 to 120", 80, 120), ("snow, 120 to 150", 120, 150), ("Anvil Mountain, above 150", 150, 400)]
if __name__ == "__main__":
    from finish import finish_iron
    finish_iron(z, LOOP, BOSSES, LEVELS, wonder)
