"""What each place offers in 1.0 (coordinator, 2026-12-23): about 8 small games a zone, the rest is scenery with a chest, a resource or a view.
No prompt may appear that does nothing. The first idea for a place stays in the JSON as `later`."""
import math
H, W, S, I, M = "herb_healing", "wood_oak", "ore_silver", "ore_iron", "crystal_mana"
# id: (mode, text). Modes: game:<id>, zone_event, chest, resource:<item>, view, scenery. Places not listed keep their text; mode comes from the type.
FOREST = dict(
 pond=("chest", "Hop the stepping stones to a chest on the islet."), log=("scenery", "Run through a fallen giant log: a short cut under the rim."), ladders=("scenery", "Rope ladders climb 45 studs between ravine and rim."), f1=("chest", "Climb the dry branches of the fallen Elder to a chest."),
 fallen=("scenery", "Ride through the hollow trunk of the dead seventh Elder, 200 studs long."), sunkcart=("chest", "A wagon sunk to its axles, its chest just above the mud."), bridge=("chest", "Cross the brook; a small chest lies under the arch."), den=("chest", "Clear the wolves from the rocks and open the chest behind them."), pigwall=("chest", "An old farm wall the boars broke, and the farmer's chest."), drowned=("chest", "A farm the grey swallowed, with a chest in the cellar."), owl=("chest", "Climb the root ladder to a chest in the owl's nest."),
 cart=("game:forest_broken_cart", "Small game: hold off wolves for a minute at a stranded cart."), lanterns=("game:forest_lantern_stones", "Small game: five humming stones. Play them from low to high."),
 swing=("game:forest_echo_trunks", "Small game: four hollow trunks play a tune. Repeat it."), caps=("game:forest_cap_steps", "Small game: bounce from cap to cap up to a view, 40 studs high."),
 balcony=("game:forest_root_slide", "Look down on the Guardian, then slide down the Long Root (small game)."), truffle=("game:forest_lost_piglet", "Small game: lead a lost piglet to the Forager. Watch for its mother."),
 cleanse=("game:forest_cleansing_stone", "Small game: defend the white stone for a minute against thornlings."), round_n=("game:forest_elder_lights", "Small game: wake the great blossom and all six Elders flare."),
 bloom=("zone_event", "Zone event: glowcaps rise round a ring of flowers."), grove=("zone_event", "Zone event Blight Surge: thornlings pour out of the grove."),
 ribbon=("scenery", "Hunters' ribbons flutter here. The red ones lead to a hidden stash."), deer=("scenery", "An open meadow with a salt lick and the first far view of the Elders."), young=("chest", "The first glowing tree. A chest lies between its roots."),
 fox=("chest", "A burrow under an old stump hides a small chest."), mill=("chest", "An old water wheel; a chest lies in the dry sluice."), wallow=("scenery", "A wide mud pool where boars rest, with a stump to fight around."),
 beeoak=("resource:" + H, "A split oak hums with bees; healing herbs grow below."), hb=("resource:" + H, "Racks of drying mushrooms, with herbs growing underneath."), h5=("chest", "Boars dug up an old tiled floor. A chest lies in the pit."),
 southroad=("scenery", "A paved road that ends in a wall of giant trunks."), tollpost=("chest", "A forgotten toll house with a chest behind the counter."), tinydoor=("scenery", "A door the size of your hand, in a root. Who lives there?"),
 lanternpond=("view", "Glowing water lilies on a still pond, and a bench."), toadring=("chest", "A ring of small glowing caps with a chest in the middle."), kiln=("resource:" + W, "Chop oak by three old kilns; one of them still smokes."),
 spring=("resource:" + M, "The brook starts here; mana crystals grow in the wet rock."), snail=("resource:" + H, "Empty snail shells as big as barrels, herbs between them."), woodrest=("resource:" + W, "Four big oaks to fell, a bench and an axe in a stump."),
 ranger=("camp", "Rest and buy potions at the rangers' tower."), oldgate=("scenery", "The last safe gate before the Blight, with a warning sign."), rNW=("chest", "A root split this rock. A chest waits in the crack."), rE=("scenery", "A row of lamps on roots marks the way at night."),
 twin=("resource:" + W, "Two old oaks grown together: chop one of the big branches."), tangle=("chest", "A small bramble maze with a chest in the middle."), kingstump=("resource:" + W, "A stump as wide as a cottage, young oaks all round it."), rNE=("scenery", "The rangers' trophy post, and a sign for the paths north."),
 rS3=("camp", "Rest on the rail and watch riders pass on the Ring Road."), fernterr=("resource:" + H, "Silver ferns on three small steps; herbs between them."), v3=("chest", "Ferns brush your head; a crack in the wall hides a chest."), w1=("chest", "Ride between fallen firs, or climb them to a chest in a nest."),
 wr3=("chest", "Old snares hang between the trees by a poacher's chest."), carved=("scenery", "A board game cut in a stump, left half played."), v7=("resource:" + H, "Drops ring on hollow stones; healing moss grows here."), fogbell=("view", "An old bell on a post in the mist, high above the ravine."),
 sink=("resource:" + M, "The stream spins into a hole; mana crystals ring the edge."), stonegiant=("chest", "Walk over a dead golem as big as a hill; a chest sits in its palm."), rimcamp=("scenery", "A torn tent and cold ashes, with the Sleeping Giant below."), hidspring=("resource:" + H, "Push through hanging moss: clear water and rare herbs."),
 hanging=("chest", "Woven nests hang in the trees above a lost chest."), bog=("chest", "Cross the sticky bog on dead roots to a chest."), burnt=("chest", "Rangers tried fire here. A burnt tent, a chest and no rangers."), posts=("scenery", "Bone-white posts and a sign: level 16 ahead."), t1=("scenery", "Torn ranger banners at the place where they stopped."),
 t5=("chest", "Three grey wagons in a row; one chest is still closed."), antler=("scenery", "Shed antlers of the Blight Stag, taller than you."), weeping=("scenery", "Purple sap runs from a stump as wide as a hut."), deadwood=("scenery", "Dead trees lean over a bare round floor."),
 c4=("scenery", "Stand between two Elders on glowing ground."), us1=("resource:" + H, "Herbs grow among glowing blossoms fallen from the crowns."), bigbloom=("resource:" + H, "A fallen flower as big as a cart, herbs in its light."), bn=("chest", "A bark cauldron in the brutes' camp, and their chest."),
 round_w=("view", "Walk from Elder to Elder on the roots, high over the shelf."), amber=("scenery", "Golden sap runs down a root as wide as a road."), cradle=("chest", "A seedling glows in a nest of roots, next to a chest."), firefly=("scenery", "Fireflies drift over broad root steps."), prints=("scenery", "Pools shaped like huge feet lead toward the glade."),
 brutefield=("scenery", "Old pillars to fight around; brutes roam between them."), birch=("resource:" + H, "Pick healing herbs in a white avenue of birches."), berry=("resource:" + H, "Pick herbs above the camp; good first gathering."), birdcliff=("view", "Hundreds of nests, and the ravine at your feet."))
IRON = dict(
 boots=("scenery", "Two stone boots, each big as a hut. Where is the rest?"), court=("scenery", "Giant tongs and a cracked anvil. Carvings show how he was made."), banners=("scenery", "Stiff old flags mark a lost battle."), sentinel=("scenery", "A stone head buried to the eyes. The boots were his."), mammoth=("scenery", "Walk through a rib cage as long as a street."), grotto=("resource:" + M, "Slip behind the ice into a room of blue mana crystals."),
 p7=("game:hills_chain_song", "Small game: five chains hang in the house. Pull them low to high."), harp=("game:hills_wind_harp", "Small game: the wind plays four strings. Repeat the tune."), vents=("game:hills_steam_vents", "Small game: stand on a vent as it swells and fly."),
 p5=("game:hills_sled_run", "Small game: take a sled down the groove into the vale."), howl=("game:hills_howling_rock", "Small game: boars charge the fur store. Hold it for a minute."), caravan=("game:hills_buried_caravan", "Small game: guard the dig while frost wolves close in."),
 towertop=("game:hills_tower_fire", "Small game: light the signal fire; the pass answers. Best view of the zone."), spring=("game:hills_hot_spring", "Small game: toss a coin into the warm pool for a small blessing."),
 vein=("zone_event", "Zone event: a rich vein opens and everyone digs."), aval=("zone_event", "Zone event: snow slides down, and wolves come with it."),
 liftlow=("scenery", "Climb the timber stair beside the ore lift, 54 studs up the cliff."), lifttop=("quest", "The wheel house at the top of the lift looks over camp."), cart=("scenery", "A loaded cart rests against the buffers at the end of the rails."), wash=("resource:" + S, "Silver grains glint in the shallows."), jetty=("view", "A jetty and a bench over the slow river."),
 adit=("chest", "Behind broken boards: a short dig with a chest."), scale=("chest", "A rusty weighbridge; the clerk left a chest behind."), sidings=("resource:" + I, "Three rail wagons under moss; one still holds iron ore."), r1=("scenery", "Four arms, and one points the wrong way."), s1=("scenery", "A black coal heap by the road."),
 s2=("scenery", "A rusted steam digger, its arm frozen over the road."), flume=("scenery", "A long timber flume runs down to the portal."), boat=("chest", "A sunken boat in the river bend, with a chest in the hull."), r5=("scenery", "Pine logs stacked as high as a house."), crack=("chest", "Squeeze through a warm crack in the wall to a miner's chest."),
 trapline=("chest", "Old rusty traps between the pines, and a trapper's chest."), sawpit=("scenery", "Pine logs over a deep pit, with a bench beside it."), icepond=("chest", "Thin ice, clear as glass. A chest stands on the islet."), sled=("scenery", "The snow bank at the end of the sled run."), lostcamp=("chest", "A snowed-in tent; the owner's chest is still there."),
 mosshut=("scenery", "Coal sacks behind a round hut."), sp4=("scenery", "Icicles as long as spears hang over the road."), q2=("scenery", "Miners counted the days on this wall. One is missing."), cbe=("scenery", "A great winch stands at the east end of the bridge."), chute=("scenery", "An old ore chute drops to the lower road."),
 rest=("chest", "Bunks, a stove and a card game never finished, over a chest."), quarryfloor=("resource:" + I, "A deep round quarry with iron in its walls."), powder=("scenery", "A powder shed with a big red warning on the door."), toll=("scenery", "A stone toll bar, open. The toll was one iron ore."),
 goatpath=("scenery", "Narrow steps where goats jump the switchbacks."), i1=("scenery", "Goats come here for salt; shed horns lie in the grass."), webvent=("scenery", "Silk streams out of a crack above the spider caves."), icicle=("scenery", "Run under rows of hanging ice."), frozencart=("chest", "A cart frozen into the ledge, its chest still dry."),
 hermit=("camp", "A hermit sells potions and rests by a small fire."), eagle=("chest", "A nest behind a rock fin; a chest lies under it."), snowpipe=("scenery", "A cracked water pipe blows steam over the gorge."), slagpool=("scenery", "The river of metal ends here and turns black."), glowlake=("resource:" + M, "Black water that glows, mana crystals on the shore."),
 undermine=("chest", "A half-drowned shaft with a miners' chest on a ledge."), well=("chest", "Trust the ledge below the rim: a chest stands on it."), i6=("scenery", "Step between two ice blocks and the gate glows ahead."), ps=("scenery", "An old customs gate with a frozen wheel."), o1=("scenery", "Blocks of clear ice, cut and stacked."),
 n3=("view", "Stand on a snow overhang above the slope."), cabin=("chest", "A lonely cabin with a bed and a chest."), hollow=("scenery", "A round bowl of ice under the north wall."), lake=("chest", "Walk out over clear ice to a chest frozen in the middle."), cairn2=("chest", "Ribbons lead from the cairn to a climbers' chest."),
 warmcrack=("chest", "Snow melts round a crack in the mountain; a chest is inside."), wolfden=("chest", "Frost wolves sleep in a broken snow hut, on top of a chest."), snowfort=("scenery", "A snow fort with walls to climb."), frosttree=("scenery", "Pines cased in ice ring in the wind."), mould=("chest", "A room of sword moulds and a smith's chest."),
 bellows=("scenery", "Bellows as big as a house breathe warm air down the shaft."), ledges=("resource:" + I, "Rust-red steps full of iron ore."), pocket=("resource:" + S, "A silver vein on a narrow ledge over the drop."), silver=("resource:" + S, "Three silver veins in blue rock, goats on guard."), trout=("resource:" + H, "Herbs between flat stones in the river."),
 r3=("resource:" + H, "Pick herbs in the only flower field of the hills."), cooling=("scenery", "Racks of cold blades; slaglings crawl out of the grates."), tunnel=("resource:" + I, "Mine six iron seams by crystal light; first spiders."), slagfield=("scenery", "Black glassy crust with orange cracks, warm underfoot."), outpost=("camp", "Rangers, a fire, potions and a sign for the Snow Loop."),
 lodge=("camp", "The trapper's fire: sell loot, buy potions, rest."), hall=("boss", "Boss: the Forgekeeper, level 13. Drop snow on him to crack him."), giantpine=("view", "The oldest pine, 80 tall, with pegs up to an eagle's nest."), falls=("scenery", "A 54-stud curtain of blue ice."))
DEFAULT = dict(portal="travel", camp="camp", waystone="waystone", view="view", quest="quest", boss="boss", secret="chest", ruin="chest", landmark="scenery", resource="resource:" + H)

def ring(n, r, start=20): return [(r * math.cos(math.radians(start + i * 360 / n)), r * math.sin(math.radians(start + i * 360 / n))) for i in range(n)]
def apply(z, zone):
    """Set text and mode of every place; keep the first idea as `later`."""
    T = FOREST if zone == "forest" else IRON
    for i, n in z.nodes.items():
        if not n.get("name"): continue
        mode, text = T.get(i, (DEFAULT.get(n["type"]), None)); assert mode, (i, n["type"])
        if text and text != n["do"]: n["later"] = n["do"]; n["do"] = text
        n["v1"] = mode
        if i == "round_n": n["type"] = "event"
        elif mode.startswith("game:"): n["type"] = "event"
        elif n["type"] in ("play", "event") and mode == "chest": n["type"] = "secret"
        elif n["type"] in ("play", "event", "resource") and mode in ("scenery", "view"): n["type"] = "view" if mode == "view" else "landmark"
        elif mode.startswith("resource"): n["type"] = "resource"

def games(z, zone):
    """The small games: root, points (names session I's code looks for) and data in the shape of ZoneEvents.Activities."""
    g = lambda x, v: round(z.ground_y(x, v), 1); N = z.nodes; out = []
    def add(gid, node, kind, radius, points, data, note="", y=None):
        n = N[node]; assert n["v1"] == "game:" + gid, gid
        out.append(dict(id=gid, place_id=node, kind=kind, root=[n["x"], n["y"] if y is None else y, n["z"]], radius=radius, points=points, data=dict(Place="WhisperingForest" if zone == "forest" else "IronHills", Kind=kind, **data), note=note))
    def notes(node, name, count, r, order, start=20):
        n = N[node]; return [dict(name=f"{name}_{i+1}", pos=[round(n["x"] + a, 1), g(n["x"] + a, n["z"] + b), round(n["z"] + b, 1)], Note=order[i]) for i, (a, b) in enumerate(ring(count, r, start))]
    def defend(node, r=36):
        """Three directions wolves can really come from: dry, not steep, well apart."""
        n = N[node]; c = []
        for k in range(24):
            a = math.radians(k * 15); x, v = n["x"] + r * math.cos(a), n["z"] + r * math.sin(a)
            mid = [abs(g(n["x"] + r * t * math.cos(a), n["z"] + r * t * math.sin(a)) - g(n["x"] + r * (t - .2) * math.cos(a), n["z"] + r * (t - .2) * math.sin(a))) for t in (.2, .4, .6, .8, 1)]
            if not z.near(z.wmask, x, v): c.append((max(mid), k * 15, x, v))
        pick = []
        for s, a, x, v in sorted(c):
            if s <= 5 and all(min(abs(a - p[1]), 360 - abs(a - p[1])) >= 60 for p in pick): pick.append((s, a, x, v))
            if len(pick) == 3: break
        assert len(pick) == 3, (node, c)
        return [dict(name="Door", pos=[n["x"], n["y"], n["z"]])] + [dict(name=f"WolfFrom_{i+1}", pos=[round(x, 1), g(x, v), round(v, 1)]) for i, (_, _, x, v) in enumerate(pick)]
    def slide(line, top, bottom):
        L = [0]; [L.append(L[-1] + math.dist(a, b)) for a, b in zip(line, line[1:])]; P = []; k = max(3, round(L[-1] / 10))
        for i in range(k + 1):
            d = L[-1] * i / k; j = max(q for q in range(len(L)) if L[q] <= d + 1e-6); j = min(j, len(line) - 2); t = (d - L[j]) / (L[j + 1] - L[j]); P.append([round(line[j][q] + (line[j + 1][q] - line[j][q]) * t, 1) for q in range(3)])
        return [dict(name="Top", pos=P[0])] + [dict(name=f"Path_{i}", pos=p) for i, p in enumerate(P[1:-1], 1)] + [dict(name="Bottom", pos=P[-1])]
    waves = lambda mon, lv, n=1: [dict(MonsterId=mon, Count=n, PerExtraPlayer=1, MaxCount=5, Level=lv, At=0), dict(MonsterId=mon, Count=n + 1, PerExtraPlayer=1, MaxCount=6, Level=lv, At=20), dict(MonsterId=mon, Count=n + 1, PerExtraPlayer=1.5, MaxCount=6, Level=lv, At=40)]
    dfn = lambda **k: dict(Duration=60, Integrity=100, DrainPerMonster=1.2, Cooldown=600, MinTime=20, XPMultiplier=0.5, Daily=True, **k)
    if zone == "forest":
        n = N["lanterns"]
        add("forest_lantern_stones", "lanterns", "Sequence", 14, notes("lanterns", "Stone", 5, 8, [3, 1, 5, 2, 4]) + [dict(name="Chest", pos=[n["x"], n["y"], n["z"]])], dict(Order="Ascending", Name="Lantern Stones", Pieces=5, Prompt="Touch", Sound="NoteStone", Pitches=[0.75, 0.84, 0.94, 1.12, 1.26], HintText="Five stones hum in the moss. Low to high.", DoneText="The lanterns wake, one after another.", WrongText="The lanterns go dark. Start from the lowest.", Daily=True, Reward=dict(Table="act_forest_lantern_stones", XP=320)))
        add("forest_echo_trunks", "swing", "Sequence", 14, notes("swing", "Note", 4, 8, [1, 2, 3, 4]), dict(Order="Echo", Name="Echo Trunks", Pieces=4, Length=[3, 4], Gap=0.7, StartPrompt="Listen", Prompt="Knock", Sound="NoteStone", Pitches=[0.63, 0.75, 0.84, 1.0], HintText="Knock on wood. The wood knocks back.", DoneText="The hollow hums along.", WrongText="A dull thud. Listen again.", Daily=True, Reward=dict(Table="act_forest_echo_trunks", XP=250)))
        kit = {(round(q["pos"][0]), round(q["pos"][2])): q for q in z.items if q["kit"] == "GiantGlowcap"}
        steps = [dict(name="Spring_1", pos=[590, g(590, 621), 621], Size=4)] + [dict(name=f"Spring_{k}", pos=[x, round(kit[(x, v)]["pos"][1] + 34 * kit[(x, v)]["scale"], 1), v], Size=round(12 * kit[(x, v)]["scale"], 1)) for k, (x, v) in enumerate([(585, 610), (598, 588), (618, 600), (632, 625)], 2)]
        for a, b in zip(steps, steps[1:]):                                          # one bounce at walking speed must reach the next cap (Roblox gravity 196.2)
            rise = b["pos"][1] - a["pos"][1]; q = 100 ** 2 - 2 * 196.2 * rise; assert q > 0, (a, b)
            reach = 16 * (100 + math.sqrt(q)) / 196.2; gap = math.hypot(a["pos"][0] - b["pos"][0], a["pos"][2] - b["pos"][2]) - a["Size"] * .7 - b["Size"] * .8; assert gap <= reach, (a["name"], b["name"], gap, reach)
        add("forest_cap_steps", "caps", "Launcher", 45, steps, dict(Name="Cap Steps", Period=4, Swell=1.2, Power=100, Sound="Splash", HintText="The caps are breathing. Hop on!", DoneText="Boing."), "In climbing order: starter spring on the ground, then caps 18, 24, 31 and 41 high. On paper every bounce reaches the next cap at walking speed; test it in Play.")
        P = next(c for c in z.chains if c["name"] == "Long Root")["pts"][::-1]
        add("forest_root_slide", "balcony", "Slide", 12, slide([(p[0], p[2], p[1]) for p in P], None, None), dict(Name="Long Root Slide", Prompt="Slide down", Speed=55, HintText="Worn smooth. Someone does this every day.", DoneText="All the way to the bottom."), "A smooth groove along one side of the root; walkers keep the other side.")
        add("forest_broken_cart", "cart", "Defend", 26, defend("cart"), dfn(Name="Broken Cart", Prompt="Help the carter", Waves=waves("wild_wolf", [4, 5]), HintText="A cart with three wheels, and wolves nearby.", StartText="Wolves! Keep them off the cart for a minute.", WonText="The wheel is on. The carter waves his hat.", LostText="The wolves scattered the load.", Reward=dict(Table="act_forest_broken_cart", XP=150)))
        add("forest_lost_piglet", "truffle", "Escort", 14, [dict(name=f"Start_{i+1}", pos=[x, g(x, v), v]) for i, (x, v) in enumerate([(362, 566), (330, 572), (366, 534)])] + [dict(name="Goal", pos=[214, g(214, 590), 590])], dict(Name="Lost Piglet", Prompt="Lead home", Model="Piglet", Speed=16, FollowDistance=5, LeashRadius=40, PenRadius=10, SmellAfter=25, CatchRadius=5, TimeLimit=180, Cooldown=60, Waves=[dict(MonsterId="thornback_boar", Count=1, Level=[7, 8])], HintText="Oink? A piglet, all alone.", StartText="The piglet trots after you. Bring it to the Forager.", SmelledText="Its mother has heard it. Hurry!", WonText="The piglet is safe behind the fence.", Daily=True, Reward=dict(Table="act_forest_lost_piglet", XP=260)), "Off until ServerStorage.Assets.Activities.Piglet exists (a small copy of the boar with a walk). No model, no prompt, like the lamb.")
        add("forest_cleansing_stone", "cleanse", "Defend", 26, defend("cleanse"), dfn(Name="Cleansing Stone", Prompt="Wake the stone", Waves=waves("blight_thornling", [17, 18]), HintText="One white stone. The grey stops here.", StartText="The stone burns bright. Guard it for a minute!", WonText="A patch of green spreads round the stone.", LostText="The light goes out.", Reward=dict(Table="act_forest_cleansing_stone", XP=700)))
        n = N["round_n"]
        add("forest_elder_lights", "round_n", "Beacon", 16, [dict(name="Fire", pos=[n["x"], n["y"], n["z"]]), dict(name="Horn", pos=[0, 44, -490])], dict(Name="Elder Lights", Prompt="Wake the blossom", Hold=1.5, LitTime=300, Radius=30, HornDelay=4, Sound="FireLight", HornSound="Horn", HornText="Six crowns answer with light.", Flame="Light", Glow="ElderGlow", HintText="A great blossom, still closed.", Daily=True, Reward=dict(Gold=40, XP=300)), "While lit, every part named ElderGlow under workspace.Map glows (session I). The Elder models need such a part.")
    else:
        n = N["p7"]
        add("hills_chain_song", "p7", "Sequence", 14, notes("p7", "Stone", 5, 7, [4, 2, 5, 1, 3]) + [dict(name="Chest", pos=[n["x"], n["y"], n["z"]])], dict(Order="Ascending", Name="Chain Song", Pieces=5, Prompt="Pull", Sound="NoteStone", Pitches=[0.5, 0.63, 0.75, 0.84, 1.0], HintText="Five chains, five voices. Deepest first.", DoneText="The whole bridge sings back.", WrongText="The chains rattle. Start with the deepest.", Daily=True, Reward=dict(Table="act_hills_chain_song", XP=350)))
        add("hills_wind_harp", "harp", "Sequence", 14, notes("harp", "Note", 4, 7, [1, 2, 3, 4]), dict(Order="Echo", Name="Wind Harp", Pieces=4, Length=[4, 5], Gap=0.7, StartPrompt="Listen", Prompt="Pluck", Sound="NoteStone", Pitches=[0.84, 1.0, 1.12, 1.41], HintText="Old chains, tuned by the wind.", DoneText="The wind holds its breath.", WrongText="The wind takes the note away. Listen again.", Daily=True, Reward=dict(Table="act_hills_wind_harp", XP=350)))
        add("hills_steam_vents", "vents", "Launcher", 34, [dict(name=f"Spring_{i+1}", pos=[x, g(x, v), v], Size=s) for i, (x, v, s) in enumerate([(-206, -282, 5), (-188, -290, 4), (-172, -283, 4), (-192, -304, 5)])], dict(Name="Steam Vents", Period=4, Swell=1.2, Power=95, Sound="Splash", HintText="The snow is warm here. Stand on a swelling vent!", DoneText="Up you go."), "North of the road, so riders are never thrown.")
        t, b = N["p5"], N["sled"]
        add("hills_sled_run", "p5", "Slide", 10, slide([(t["x"] - 3, t["y"], t["z"] + 10), (-236, 34, 246), (-250, 19, 282), (b["x"], b["y"] + 1, b["z"] - 6)], None, None), dict(Name="Sled Run", Prompt="Ride the sled", Speed=55, HintText="A sled, a slope, and no brakes.", DoneText="Snow everywhere."), "The groove starts below the road, so sleds never cross riders.")
        add("hills_howling_rock", "howl", "Defend", 26, defend("howl"), dfn(Name="Howling Rock", Prompt="Guard the furs", Waves=waves("thornback_boar", [8, 9]), HintText="Furs drying in the wind. The boars hate them.", StartText="Boars! Keep them off the furs for a minute.", WonText="The herd turns back into the pines.", LostText="The boars trampled the racks.", Reward=dict(Table="act_hills_howling_rock", XP=280)))
        add("hills_buried_caravan", "caravan", "Defend", 26, defend("caravan"), dfn(Name="Buried Caravan", Prompt="Guard the dig", Waves=waves("frost_wolf", [12, 13]), HintText="A ranger digs. White shapes circle.", StartText="Frost wolves! Guard the dig for a minute.", WonText="The last wagon is free.", LostText="The wolves drove the ranger off.", Reward=dict(Table="act_hills_buried_caravan", XP=500)))
        n = N["towertop"]
        add("hills_tower_fire", "towertop", "Beacon", 12, [dict(name="Fire", pos=[n["x"], n["y"], n["z"]]), dict(name="Horn", pos=[462, 134, -338])], dict(Name="Tower Fire", Prompt="Light the fire", Hold=1.5, LitTime=300, Radius=30, HornDelay=4, Sound="FireLight", HornSound="Horn", HornText="A horn answers from the snow.", HintText="Brann keeps the wood dry. Light it.", Daily=True, Reward=dict(Gold=40, XP=250)), "Brann's quest about the tower fire must be done first, or its text changed (E).")
        n = N["spring"]
        add("hills_hot_spring", "spring", "Offering", 8, [dict(name="Water", pos=[n["x"], n["y"] - 2, n["z"]])], dict(Name="Hot Spring", Prompt="Toss a coin", Cost=40, Sound="Loot", Blessing=dict(Kind="XPBoost", Seconds=600), HintText="Warm water, old coins.", DoneText="Warmth settles in your bones. (+XP for 10 min)", Daily=True), "Works now. One XP blessing a day in total, shared with the Meadow well.", y=n["y"])
        out[-1]["root"][0] += 15
    want = {n["v1"][5:] for n in N.values() if n.get("v1", "").startswith("game:")}; assert want == {q["id"] for q in out}, want ^ {q["id"] for q in out}
    return out

CHEST_AT = dict(pond=(-226, 2.4, 661))                                          # the chest stands away from the place marker: on the islet
def chests(z, zone):
    """Chest places with numbers that never change once given: they are the key in the player's day list (session I). Kept in chest_numbers.json, which only ever grows."""
    import json, os
    f = os.path.join(os.path.dirname(os.path.abspath(__file__)), "chest_numbers.json"); A = json.load(open(f)) if os.path.exists(f) else {}
    B = A.setdefault("forest_chests" if zone == "forest" else "hills_chests", {}); new = [i for i, n in z.nodes.items() if n.get("v1") == "chest" and i not in B]
    for i in new: B[i] = max(B.values(), default=0) + 1
    if new: json.dump(A, open(f, "w"), indent=1)
    return [dict(name=f"Chest_{B[i]}", place_id=i, pos=list(CHEST_AT.get(i, (n["x"], n["y"], n["z"]))), in_cave=n["cave"]) for i, n in sorted(z.nodes.items(), key=lambda q: B.get(q[0], 0)) if n.get("v1") == "chest"]

def lua(v, ind=1):
    """Python value to a Luau literal."""
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, str): return '"' + v.replace('"', '\\"') + '"'
    if isinstance(v, (list, tuple)): return "{ " + ", ".join(lua(q) for q in v) + " }"
    return "{ " + ", ".join(f"{k} = {lua(q)}" for k, q in v.items()) + " }"
LOOT = dict(forest_lantern_stones=([25, 40], [("herb_healing", 1, 1, 2), ("crystal_mana", .5, 1, 1)]), forest_echo_trunks=([20, 35], [("wood_oak", 1, 2, 3)]), forest_broken_cart=([18, 28], [("potion_health_small", .6, 1, 2), ("part_wolf_fang", 1, 1, 2)]), forest_lost_piglet=([20, 35], [("herb_healing", .8, 1, 2)]), forest_cleansing_stone=([60, 90], [("part_blighted_sap", 1, 1, 2), ("crystal_mana", .5, 1, 2)]),
            hills_chain_song=([30, 45], [("ore_iron", 1, 2, 4), ("ore_silver", .5, 1, 1)]), hills_wind_harp=([30, 45], [("crystal_mana", .7, 1, 1)]), hills_howling_rock=([25, 40], [("part_wolf_pelt", 1, 1, 2), ("potion_health_small", .6, 1, 2)]), hills_buried_caravan=([45, 70], [("ore_silver", 1, 1, 2), ("potion_health_small", .8, 1, 2)]))
