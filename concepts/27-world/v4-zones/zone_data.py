"""Models, moods, monsters, quests, build order for the two v4 zones. Sizes in studs, triangles are targets for G."""
TREE_FAR = 320                                                                  # simple copy of a tree, for trees more than 45 studs from any path or place
SHARED = dict(OakS=1258, OakM=1406, OakL=1360, BirchS=1372, BirchM=1372, BirchL=1372, FirS=1258, FirM=1258, FirL=1258, BoulderA=48, BoulderB=64, BoulderC=130, BoulderD=140, CliffWall=700)
# name: (size w x h x d, max triangles, note)
FOREST_MODELS = {
 "GiantElder": ("124 x 176 x 124, trunk r 13", 16000, "2 variants. Trunk, 5 walkable roots (top 10-12 wide, slope under 25 deg), crown in 6-8 leaf clouds, separate Glow part (Neon) for blossoms and bark seams. Elder_1 also needs a hollow trunk with a stair. Simple collision parts for trunk and roots."),
 "GiantElder_Far": ("124 x 176 x 124", 1800, "same outline for distant viewers; used if SLIM does not keep the glow"),
 "LongRoot": ("3 pieces, about 95 x 14 x 16 each", 1400, "walkable top 11 wide with bark lips 2 high; glow line along one lip"),
 "RootBridge": ("205 long x 16 wide x 14", 2600, "crosses the ravine; plus a 105-long side ramp down to the dell"),
 "RootRound": ("4 pieces, 85-100 long x 12", 1300, "roots that join Elder to Elder at y 66-70"),
 "RootGate": ("26 x 22 x 8", 1200, "woven living roots; sinks into the ground (GuardianGate, OpenOffset 0, -24, 0)"),
 "ElderStump": ("44 x 26 x 44", 2200, "broken base of the seventh Elder"),
 "FallenElderTrunk": ("205 x 34 x 34", 5200, "hollow: inner path 14 wide, 15 high; also walkable on top; bracket fungi as steps"),
 "Heartwood": ("60 x 80 x 60", 7000, "bigger rebuild of the withered oak: hollow at the base, hidden leaf crown for the bloom, Glow part. The current model is about 30 x 45 x 30"),
 "OldOakA": ("28 x 46 x 28", 1800, "main tree of the deep wood"), "OldOakB": ("24 x 41 x 24", 1700, "second shape, leaning"),
 "DeadOak": ("18 x 32 x 18", 900, "Blight tree, no leaves, violet lichen; branches rise in a fan"),
 "GiantGlowcap": ("34 x 34 x 34", 1100, "2 shapes; cap is walkable; Glow part under the cap"),
 "CliffMass": ("44 x 46 x 16", 1400, "mossy cliff block, 3 shapes"), "CliffMassTall": ("44 x 72 x 18", 2000, "2 shapes"),
 "MistFalls": ("16 x 68 x 8", 1600, "three ledges, foam, ledge behind the water"),
 "ThornArch": ("26 x 24 x 10", 900, "5 along the Thorn Throat, plus thorn heart 6 x 9 (400) for the Blight Surge"),
 "StoneGiant": ("70 x 22 x 40", 3200, "sleeping golem under moss, open palm; walkable"),
 "EdgeTrunks": ("55 x 70 x 20", 1500, "wall of old trunks for the south and west edge, 2 shapes, no collision needed behind it"),
 "FallenGiantArch": ("60 x 30 x 16", 1500, "trunk over the ring road, opening 30 wide and 20 high"),
 "ForestSmallKit": ("12 pieces, 3-16 studs", 6000, "all 12 together: lantern on root, warning post, kiln, mill wheel, rope ladder, tent (torn), wagon (grey), nest, bell post, trough, signpost, log tunnel"),
}
IRON_MODELS = {
 "ForgeGate": ("46 x 58 x 18", 6500, "stone and black iron, opening 26 x 40, angular pattern bands, Glow part behind the doors"),
 "ForgeHallKit": ("10 pieces, 12-40 studs", 14000, "all 10 together: pillar, wall bay, floor plate, channel, snow chute with lever (3 used), crucible, giant anvil, bellows, mould rack, chain hoist"),
 "MetalRiver": ("pieces 24 x 2 x 16", 600, "4 shapes: straight, bend, wide, end; crust plates over a glowing sheet with moving texture"),
 "Metalfall": ("18 x 112 x 8", 1800, "three strands and a splash bowl; Glow"),
 "ForgeCulvert": ("22 x 16 x 10", 900, "arch where the river leaves the mountain"),
 "AnvilMountain": ("490 x 160 x 270, 8 pieces", 20000, "broad flat-topped mountain shell above y 132; no spike. Terrain fills behind it"),
 "ChainBridge": ("222 x 30 x 14", 5200, "4 low towers, chains, plank deck, deck collision only"),
 "SlabBridge": ("112 x 6 x 14", 1200, "flat stone slabs on four feet"),
 "OreLift": ("16 x 66 x 16", 2800, "cage 10 x 10, wheel house, rails on the cliff; cage is a separate part"),
 "Watchtower": ("20 x 44 x 20", 3000, "stone foot, timber top, signal fire"),
 "StoneBoots": ("44 x 22 x 26", 1400, "two boots of a broken statue"), "StoneHead": ("26 x 28 x 26", 1300, "head buried to the eyes, plain helmet, no horns"),
 "FrozenFalls": ("40 x 54 x 10", 1800, "ice curtain with a gap behind it"), "IceArch": ("46 x 34 x 14", 900, "blue ice, passage 26 wide"),
 "GrandfatherPine": ("34 x 80 x 34", 3200, "climbing pegs, nest"), "PineXL": ("16 x 50 x 16", 1500, "main tree of the vale"),
 "SnowFirM": ("9 x 24 x 9", 1300, "the shared fir with snow caps"), "SnowFirL": ("12 x 36 x 12", 1300, "same, large"),
 "CliffMassIron": ("48 x 60 x 18", 1500, "3 shapes, rust-red and blue-grey paint sets"), "CliffGrandIron": ("48 x 80 x 20", 2200, "3 shapes; put CliffMassIron on top where the drop is over 78"),
 "MammothRibs": ("70 x 22 x 26", 1500, "ribs lean the same way, so they do not cross"), "IceStairWalls": ("30 x 26 x 10", 900, "2 shapes for the Ice Stair and Snow Door"),
 "CaveKit": ("9 pieces, 16-40 studs", 9000, "all 9 together: tunnel straight, bend, fork, hall wall, hall roof, crystal cluster (Glow), timber frame, stone door, web curtain"),
 "CaveMouthTimber": ("26 x 22 x 12", 1100, "lower cave door"), "CaveMouthRock": ("28 x 20 x 14", 900, "middle and ice cave mouths, 2 paint sets"), "BellowsShaftTop": ("30 x 26 x 30", 1600, "round vent with a broken fan"),
 "SmokeColumn": ("60 wide at the base, 130 at the top x 172 tall", 1200, "soft rolling cloud that leans with the wind, lit orange from below; 5-6 separate puffs so it can drift. Broad and leaning, so it never reads as a spike. Always loaded"),
 "SlagA": ("6 x 3 x 6", 120, "cooled slag plate"), "SlagB": ("5 x 5 x 5", 160, "slag lump with a glowing crack"), "EdgeCliffSnow": ("60 x 80 x 20", 1800, "outer wall north and west, 2 shapes"),
 "IronSmallKit": ("14 pieces, 3-16 studs", 7000, "all 14 together: ore cart, rail, buffer, digger, flume, sled, winch, weighbridge, tent with snow, wagon in snow, banner, log stack, stove, bunk"),
}
KIT_TRIS = dict(SHARED, **{k: v[1] for m in (FOREST_MODELS, IRON_MODELS) for k, v in m.items()})
# region: time feel, fog colour, fog density, tint, light sources, sound, ground
FOREST_MOOD = {
 "A": ("early light through birches", "190,220,170", .26, "warm +6 % saturation", "sun patches, camp fire", "small birds, brook, camp fire", "GrassSun, GrassMeadow, Path"),
 "B": ("warm late sun in a green bowl", "205,205,140", .28, "gold", "sun from the west rim, glowcaps in the south-east", "bees, boar grunts, frogs at the pond", "GrassMeadow, GrassDry on the rim, Mud"),
 "C": ("green-gold half light", "120,175,130", .32, "green, -4 % brightness", "lanterns on roots, Elder glow from the north", "deep wood hum, owl, wind in high leaves", "GrassShade, Moss, Path"),
 "D": ("cold blue-green mist", "120,165,165", .40, "teal, -8 % saturation", "light shafts, glow moss, rainbow at the falls", "falls (loud within 60), drips, stream", "Moss, WetRock, Sand by the stream"),
 "E": ("dead violet dusk", "150,130,165", .36, "violet, -25 % saturation", "purple sap, sick light in the thorns", "low drone, creaking wood, no birds", "GrassGrey, Mud, Rock"),
 "F": ("night-green glow under the crowns", "110,215,160", .30, "mint, +10 % saturation", "Elder blossoms, fireflies, glowing ground", "soft low pad, heartbeat near the glade, leaves", "Moss, GlowMoss, Path"),
}
IRON_MOOD = {
 "A": ("clear cold noon by the river", "185,205,220", .24, "neutral", "camp fire, sun on water", "river, hammer at camp, pines", "GrassMeadow, GrassDry, Gravel, Path"),
 "B": ("dim pine shade", "120,150,145", .34, "cool, -5 % brightness", "lodge windows, warm steam", "wind in pines, far howl, sled creak", "PineNeedles, GrassShade, Snow patches"),
 "C": ("hard sun on red rock", "215,195,175", .22, "warm rock, blue shade", "ore glints, signal fire", "wind gusts, pickaxe echoes, goats", "RedRock, Gravel, Path"),
 "D": ("cold blue shade and ice", "170,195,220", .28, "blue", "ice sparkle", "wind harp, ice cracks", "BlueRock, Snow, Gravel"),
 "E": ("dark with fire below, crystals in the caves", "90,60,50", .42, "orange in the gorge, violet in the caves", "river of metal, crystals, bunkhouse lamps", "deep roar, steam hiss, drips and spider clicks", "Slag, BlackRock"),
 "F": ("bright snow, thin sun", "225,235,245", .30, "white-blue, bloom low", "sun, outpost fire, orange glow by the gate", "wind, snow crunch, distant avalanche", "Snow, Ice, BlueRock"),
 "G": ("furnace light in the dark", "120,50,25", .38, "red-orange", "channels, crucible, forge gate", "bellows breath, chains, hammer beat that speeds up in the fight", "BlackRock, IronPlate"),
}
FOREST_AREAS = [("area_forest_edge", -470, 420, None, 95, "main_wolves_at_the_edge, side_stones_that_remember"), ("area_heartwood", 0, 0, None, 50, "hidden chain"), ("area_ward_north", 262, -238, None, 20, "heart_old_wards"), ("area_ward_east", 352, -38, None, 20, "heart_old_wards, side_the_east_ring"), ("area_ward_south", -165, 420, None, 20, "heart_old_wards"), ("area_forest_deep", 60, 445, None, 40, "TEMPORARY: main_thornback_hunt, until its Iron Hills version lands"), ("area_moss_dell", -478, -8, -34, 40, "main_stones_that_walk (E adds the Reach when this chunk is built)")]
IRON_AREAS = [("area_mine_rails", 262, 372, None, 40, "main_thornback_hunt (decision F1)"), ("area_cave_entrance", 236, 248, None, 25, "main_deep_veins"), ("area_cave_depths", 128, 96, 2, 45, "main_deep_veins, side_webs_in_the_dark"), ("area_spider_nest", -430, -330, 96, 35, "main_brood_mother"), ("area_lift_top", 392, 198, None, 25, "Brann quest b"), ("area_cave_mid", -338, -52, None, 25, "Brann quest b"), ("area_pass_lookout", 346, -208, None, 25, "Brann quest b"), ("area_forge_gate", 48, -270, None, 40, "proposal: forge quest")]
AREA_HEIGHT = dict(area_moss_dell=24, area_cave_depths=24, area_spider_nest=24)      # low parts: other ground or roots lie above them
FOREST_NPC = [("npc_hunter_kael", -530, 552), ("npc_heartwood", 0, 0)]
IRON_NPC = [("npc_miner_greta", 430, 432), ("npc_scout_brann", 538, -72)]
NEW_MONSTERS = {
 "forest": [dict(id="glowcap", name="Glowcap", level=[7, 10], kind="normal", health_multiplier=0.9, move_speed=9, aggro=20),
            dict(id="blight_stag", name="Blight Stag", level=[18, 18], kind="elite", health_multiplier=9, move_speed=18, aggro=28, leash=45)],
 "ironhills": [dict(id="slagling", name="Slagling", level=[10, 13], kind="normal", health_multiplier=1, move_speed=10, aggro=20),
               dict(id="forgekeeper", name="Forgekeeper", level=[13, 13], kind="boss", fixed_health=5000, move_speed=9, arena_radius=46)]}
FOREST_EDGES = dict(S="wall of old trunks (EdgeTrunks) on a 16-stud bank", W="wall of old trunks on a 30-stud bank, moss cliffs behind the ravine rim", N="cliff 74 above the shelf, firs on top", E="the ground ends: a 70-stud drop into grey mist, dead thorns on the lip; closed by a thorn hedge, open only at the Mist Drop rail")
IRON_EDGES = dict(S="wooded bank 34 high with pines", W="rock and ice wall 60 high", N="glacier wall 70 high", E="foothills fall 45 away toward Greenhaven; broken fence and boulders on the lip")
FOREST_BUILD = [("1", "Horizon, light, all six Elders, portal and A Sunlit Glades", "the Elders stand from the first day, so every later view is right", "log jam and thorn wall at the Old Stone Bridge"),
 ("2", "C Heartwood Ring with ring road, Long Root, Lantern Balcony and Crown Deck", "levels 8-10 can already walk the wonder", "Root Cut: roots block the gorge; Old Ranger Gate shut"),
 ("3", "B Boar Hollows and Glowcap Grove", "fills levels 6-9, first new monster", "Farm Ride: fallen oak at the Drowned Shed"),
 ("4", "D Mossy Ravine and High Tarn", "Moss Golem, second way north", "Fir Gate: leaning firs across the road"),
 ("5", "E The Blight", "levels 16-18, Blight Stag", "Lost Wagon Train blocks the saddle"),
 ("6", "F Ring of the Elders: shelf floor, glade, Root Round, Golem Hollow", "last, with the world boss moved in and tested", "none, zone complete")]
IRON_BUILD = [("1", "Mountain, forge gate front, whole river of metal, portal and A Greta's River", "the fire line must be right in the first view", "rockslide on the Serpentine at Coal Tip; boards on the cave door"),
 ("2", "C Ore Ledges with lift, watchtower and quarry", "levels 9-11 and Brann", "Ice Curtain has fallen across the road"),
 ("3", "E Hot Gorge and Iron Caves up to the nest", "main quests need them", "nest roof fallen toward the Cooling Tunnels"),
 ("4", "B Pine Vale", "second level 8-9 area, winter mood", "log jam at the Vale Ford until built"),
 ("5", "D West Ledges and Chain Bridge", "closes the lower riding loop", "bridge deck pulled up, Chain House keeps the chain"),
 ("6", "F Snow Pass", "frost wolves, snow loop", "gate doors shut, slabs of the Slab Bridge missing"),
 ("7", "G The Old Forge", "boss last, when his model and fight exist", "none, zone complete")]
