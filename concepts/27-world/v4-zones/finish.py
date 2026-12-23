from zonelib import *
import zone_data as D
import places_v1 as V1
from cross_audit import crossings, junctions
def game_check(z, R, zone):
    """Small games: about 8, every kind known to session I, points reachable, few enough awake monsters around a fight."""
    G = z.games; bad = []; near = []
    for q in G:
        x, y, v = q["root"]; awake = sum(m["count"] for m in z.spawn4 if not m["cave"] and math.hypot(m["x"] - x, m["z"] - v) < 80 + m["radius"])
        w = max([k["MaxCount"] for k in q["data"].get("Waves", []) if "MaxCount" in k] or [0]); near.append(f'{q["id"]} {awake + w}') if w else None
        if awake + w > 15: bad.append(f'{q["id"]}: {awake + w} awake')
        P = {p["name"]: p["pos"] for p in q["points"]}
        if q["kind"] == "Slide":
            L = [P["Top"]] + [P[f"Path_{i}"] for i in range(1, len(P) - 1)] + [P["Bottom"]]
            if any(b[1] > a[1] + .5 for a, b in zip(L, L[1:])): bad.append(q["id"] + ": goes uphill")
            if max(math.dist(a, b) for a, b in zip(L, L[1:])) > 13: bad.append(q["id"] + ": gap in the slide")
        if q["kind"] == "Launcher" and min(z.grid(z.path_d, p[0], p[2]) for p in P.values()) < 6 and zone != "forest": bad.append(q["id"] + ": spring on a road")
        if q["kind"] == "Sequence" and sorted(p["Note"] for p in q["points"] if "Note" in p) != list(range(1, q["data"]["Pieces"] + 1)): bad.append(q["id"] + ": notes")
    kinds = sorted({q["kind"] for q in G}); ok = 7 <= len(G) <= 9 and not bad
    R["v4"]["small games for 1.0"] = dict(ok=ok, value=f"{len(G)} games of kinds {', '.join(kinds)}" + ("; " + "; ".join(bad) if bad else ""), want="about 8, slides without gaps, 15 or fewer awake", note="awake at the busiest wave: " + ", ".join(near))
    if not ok: R["fails"].append("small games for 1.0")
def cross_check(z, R):
    """No plus shapes from the air (owner rule): crossings under 65 degrees, no junction with two straight lines through it."""
    c = [q for q in crossings(z) if q[0] >= 65]; j = junctions(z)[0]; top = crossings(z)[:1]
    R["v4"]["no plus shapes: paths, rivers, junctions"] = dict(ok=not c and not j, value=("; ".join(f"{q[1]} {q[0]} deg at {q[2]}" for q in c) + "; ".join(f"junction {q[1]}" for q in j)) or f"none; steepest crossing {top[0][0]} deg, {top[0][1]}", want="every crossing under 65 degrees, junctions T-shaped or offset")
    if c or j: R["fails"].append("no plus shapes: paths, rivers, junctions")
def modes(z):
    c = {}
    for n in z.nodes.values():
        if n.get("v1"): k = n["v1"].split(":")[0]; c[k] = c.get(k, 0) + 1
    return c
def save(z, R, zone, name, doc, loop, num, more):
    more = dict(more, small_games=z.games, chests=dict(game_id="forest_chests" if zone == "forest" else "hills_chests", points=V1.chests(z, zone)))
    bud = budget(z, D); save_npy(z, name.replace("_layout", "_height") + ".npy"); d = save_json(z, R, D, name, zone, bud, dict(loop=loop, more=more)); fill_doc(z, d, R, bud, doc + ".template.md", doc + ".md", num)
    p = os.path.join(HERE, doc + ".md"); t = open(p).read(); c = modes(z); lab = dict(chest="with a chest", resource="gathering spots", scenery="scenery to look at", view="viewpoints", game="small games", zone_event="zone events", camp="camps", waystone="Waystones", quest="quest places", boss="boss or elite places", travel="portal")
    gm = "| Game | Kind | Where | Root x, y, z | What happens |\n| --- | --- | --- | --- | --- |\n" + "".join(f'| `{q["id"]}` | {q["kind"]} | {num[q["place_id"]]}. {z.nodes[q["place_id"]]["name"]} | {q["root"][0]:g}, {q["root"][1]:g}, {q["root"][2]:g} | {z.nodes[q["place_id"]]["do"]} |\n' for q in z.games)
    t = t.replace("<<MODES>>", ", ".join(f"{v} {lab[k]}" for k, v in sorted(c.items(), key=lambda q: -q[1]))).replace("<<GAMES>>", gm.rstrip("\n")).replace("<<CHESTS>>", str(c.get("chest", 0))); assert "<<" not in t; open(p, "w").write(t); print("modes", c)
def report(R):
    for k, v in R["v4"].items(): print("PASS" if v["ok"] else "FAIL", "|", k, "|", v["value"], "|", v.get("note") or "")
    print("fails:", R["fails"], R["density"])
def finish_forest(z, ELDERS, LOOP, BACK, BOSSES, LEVELS, ctop):
    V1.apply(z, "forest"); R = checks(z, BOSSES, ctop, LOOP + BACK, LEVELS); z.games = V1.games(z, "forest"); game_check(z, R, "forest"); cross_check(z, R); report(R); print("trees", len(z.trees), "items", len(z.items))
    G = (0, -490)
    def svg(px, pz, S, P, when):
        o = []
        if when == "under":
            o.append(f'<circle cx="{px(G[0])}" cy="{pz(G[1])}" r="{60*S}" fill="#CFF5D8" fill-opacity=".55" stroke="#2F8F5F" stroke-width="3"/>')
            o.append(f'<path d="M{px(128)} {pz(-440)} L{px(338)} {pz(-386)}" stroke="#4A3620" stroke-width="{34*S}" stroke-linecap="round"/><path d="M{px(128)} {pz(-440)} L{px(338)} {pz(-386)}" stroke="#A98A62" stroke-width="{26*S}" stroke-linecap="round"/><path d="M{px(128)} {pz(-440)} L{px(338)} {pz(-386)}" stroke="#6E5638" stroke-width="{13*S}" stroke-linecap="round"/>')
            o.append(f'<circle cx="{px(128)}" cy="{pz(-442)}" r="{19*S}" fill="#B99A6C" stroke="#4A3620" stroke-width="3"/>')
            for it in z.items:
                if it["kit"] == "GiantGlowcap": o.append(f'<circle cx="{px(it["pos"][0])}" cy="{pz(it["pos"][2])}" r="{17*it["scale"]*S:.1f}" fill="#6FE3D2" fill-opacity=".85" stroke="#16705F" stroke-width="2"/>')
        else:
            for e in ELDERS + [dict(x=-205, z=540, r=21, h=60, id="y")]:
                k = 1 if e["id"] != "y" else .35; x, y = px(e["x"]), pz(e["z"])
                for i in range(5):
                    a = (i * 72 + hash(e["x"]) % 50 + 20 * (i % 2)) * math.pi / 180; L = (52 + 14 * (i % 3)) * k
                    o.append(f'<path d="M{x} {y} q{L*.55*S*math.cos(a+.35):.1f} {L*.55*S*math.sin(a+.35):.1f} {L*S*math.cos(a):.1f} {L*S*math.sin(a):.1f}" stroke="#5E4526" stroke-width="{10*k*S:.1f}" fill="none" stroke-linecap="round"/>')
                o.append(f'<circle cx="{x}" cy="{y}" r="{e["r"]*S:.1f}" fill="#49D79B" fill-opacity=".30" stroke="#0E8F5F" stroke-width="2.5" stroke-dasharray="2 6" stroke-linecap="round"/><circle cx="{x}" cy="{y}" r="{13*k*S:.1f}" fill="#7C5B34" stroke="#2E1D0D" stroke-width="3"/><circle cx="{x}" cy="{y}" r="{6*k*S:.1f}" fill="#BDFBDD"/>')
            o.append(f'<circle cx="{px(0)}" cy="{pz(0)}" r="{34*S}" fill="#6E655B" fill-opacity=".45" stroke="#3A332B" stroke-width="2" stroke-dasharray="4 5"/><circle cx="{px(0)}" cy="{pz(0)}" r="{11*S}" fill="#5A4C3D" stroke="#231B13" stroke-width="3"/>')
        return o
    ids = ["portal", "camp", "cart", "a1", "bridge", "a2", "rSW", "rW", "rNW", "c1", "rootcut", "c2", "c3", "c4", "gate_s", "glade"]
    pts, mk = walk_section(z, ids); sec = dict(title="Heights along the main road: portal to Guardian Glade", pts=pts, range=(-40, 60), fill="#8DB56E", marks=[(*mk["camp"], "camp", 16), (*mk["bridge"], "bridge", 34), (*mk["rSW"], "ring road", 16), (*mk["rootcut"], "Root Cut", 30), (*mk["gate_s"], "gate", 12)])
    num = top_view(z, R, "forest_v4_top", sec, svg, "Six giant glowing Elders stand around the Forest Guardian on a shelf 40 studs above the wood. Their roots are paths. Grid in studs, north up.")
    save(z, R, "forest", "forest_v4_layout", "WHISPERING-FOREST-PLAN", LOOP + BACK, num, dict(elders=ELDERS, guardian=dict(centre=[0, 44, -490], arena_radius=58, bounds_radius=65, gates=["South Root Gate", "West Root Gate", "East Root Gate"])))
    return R
_at = lambda a, r: [round(r * math.cos(math.radians(a)), 1), 118, round(-420 + r * math.sin(math.radians(a)), 1)]
FORGE = dict(chutes=[dict(name=f"Chute_{i+1}", pos=_at(a, 27), radius=7) for i, a in enumerate((52, 214, 318))], levers=[dict(name=f"Lever_{i+1}", pos=_at(a, 43)) for i, a in enumerate((28, 238, 342))], plates=[dict(name=f"Plate_{i+1}", pos=_at(a, 30), radius=9) for i, a in enumerate((130, 252, 8))])
def cave_roof(z, R):
    """Rock left above each cave floor. Mouths are open, so samples within 45 studs of a surface door are skipped."""
    doors = [n for i, n in z.nodes.items() if not n["cave"] and any(i in c["ids"] for c in z.chains if c["surface"] == "cave")]; low = (999, "", None)
    for c in z.chains:
        if c["surface"] != "cave": continue
        for q in c["pts"]:
            if min(math.hypot(q[0] - d["x"], q[1] - d["z"]) for d in doors) > 45: low = min(low, (z.ground_y(q[0], q[1]) - q[2], " > ".join(c["ids"][:3]), (round(q[0]), round(q[1]))))
    hall = min(z.ground_y(0 + 50 * math.cos(a), -416 + 50 * math.sin(a)) for a in [k * math.pi / 8 for k in range(16)]) - 118; nest = min(z.ground_y(-436 + 30 * math.cos(a), -333 + 30 * math.sin(a)) for a in [k * math.pi / 8 for k in range(16)]) - z.nodes["nest"]["y"]
    ok = low[0] >= 20 and hall >= 85 and nest >= 32
    R["v4"]["rock above the cave floors"] = dict(ok=ok, value=f"tunnels at least {low[0]:.0f} (at {low[2]}), nest {nest:.0f}, Forge Hall {hall:.0f}", want="tunnels 20+, nest 32+, Forge Hall 85+")
    if not ok: R["fails"].append("rock above the cave floors")
def ore_check(z, R):
    """Iron before the lift: on the cave path, outside the last quest area, clear of monster rings, under rock."""
    b = [q for q in z.ore if math.hypot(q["x"] - 128, q["z"] - 96) > 45]; bad = []
    for i, q in enumerate(z.ore, 1):
        if any(s["cave"] and math.hypot(q["x"] - s["x"], q["z"] - s["z"]) < s["radius"] + 2 for s in z.spawn4): bad.append(f"{i} in a monster ring")
        if z.ground_y(q["x"], q["z"]) - q["y"] < 20: bad.append(f"{i} has too little rock above")
        if min(math.hypot(q["x"] - p["x"], q["z"] - p["z"]) for p in z.ore if p is not q) < 10: bad.append(f"{i} too close to another")
    ok = len(b) >= 6 and not bad; R["v4"]["iron ore on the cave path, before the lift"] = dict(ok=ok, value=f"{len(z.ore)} nodes, {len(b)} of them before area_cave_depths" + ("; " + ", ".join(bad) if bad else ""), want="6 or more, clear of monster rings")
    if not ok: R["fails"].append("iron ore on the cave path, before the lift")
def finish_iron(z, LOOP, BOSSES, LEVELS, wonder):
    V1.apply(z, "iron"); R = checks(z, BOSSES, wonder, LOOP, LEVELS); z.games = V1.games(z, "iron"); cave_roof(z, R); ore_check(z, R); game_check(z, R, "iron"); cross_check(z, R); report(R); print("trees", len(z.trees), "items", len(z.items))
    def svg(px, pz, S, P, when):
        o = []
        if when == "under":
            o.append(f'<ellipse cx="{px(0)}" cy="{pz(-432)}" rx="{120*S}" ry="{48*S}" fill="#6E6A6C" fill-opacity=".30"/>')
        else:
            o.append(f'<circle cx="{px(0)}" cy="{pz(-420)}" r="{46*S}" fill="#FF7A1F" fill-opacity=".28" stroke="#7A2208" stroke-width="3" stroke-dasharray="7 4"/>')
            o.append(f'<path d="M{px(24)} {pz(-296)} h{48*S} v{14*S} h-{11*S} v-{7*S} h-{26*S} v{7*S} h-{11*S} Z" fill="#4A3B36" stroke="#1E1512" stroke-width="2"/><rect x="{px(36)}" y="{pz(-289)}" width="{24*S}" height="{8*S}" fill="#FFB03B"/>')
            o.append(f'<path d="M{px(-55)} {pz(-208)} h{18*S} v{18*S} h-{18*S} Z" fill="#FFC861" stroke="#A33A08" stroke-width="2.5"/>')
        return o
    ids = ["portal", "camp", "s0", "s1", "s2", "s3", "s4", "ledges", "k1", "k2", "sp1", "sp2", "sp3", "sp4", "sp5", "court"]
    pts, mk = walk_section(z, ids)
    sec = dict(title="Heights along the Serpentine: portal to the forge", pts=pts, range=(-10, 160), fill="#B9A98F", marks=[(*mk["camp"], "camp 9", 18), (*mk["ledges"], "ledges 62", 22), (*mk["k2"], "watchtower", 40), (*mk["sp3"], "serpentine", 24), (*mk["court"], "gate 132", 10)])
    num = top_view(z, R, "ironhills_v4_top", sec, svg, "A river of liquid metal leaves the forge gate, crosses the snow, falls 110 studs and ends in a black slag field. Grid in studs, north up.")
    caves_view(z)
    save(z, R, "ironhills", "ironhills_v4_layout", "IRON-HILLS-PLAN", LOOP, num, dict(resource_nodes=[dict(id=f"Ore_Iron_{i:02d}", tag="ResourceNode", attributes=dict(ResourceId="ore_iron"), pos=[q["x"], q["y"], q["z"]], where=q["where"], in_cave=True) for i, q in enumerate(z.ore, 1)], forge=dict(chutes=FORGE["chutes"], levers=FORGE["levers"], safe_plates=FORGE["plates"], hall_centre=[0, 118, -420], arena_radius=46, floor_y=118, ceiling_y=205, doors=["Forge Gate (south)", "Cooling Tunnels (west)", "Bellows Shaft (north)"])))
    return R

def caves_view(z):
    """Second picture: caves and forge only, with floor heights."""
    S = 1.5; x0, x1, y0, y1 = -640, 340, -640, 330; W, H = int((x1 - x0) * S + 60), int((y1 - y0) * S + 120); px = lambda x: 30 + (x - x0) * S; pz = lambda v: 80 + (v - y0) * S
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="{FONT}">', f'<rect width="{W}" height="{H}" fill="#2B2730"/>', '<text x="30" y="36" font-size="25" font-weight="bold" fill="#FFD9A0">IRON HILLS: caves and forge, plan with floor heights</text>', '<text x="30" y="60" font-size="14.5" fill="#D9CFC4">Same map coordinates as the top view, north up. Numbers after y are floor heights. Pale outlines are the ground levels above.</text>']
    P = lambda pts: " ".join(f"{px(q[0]):.1f},{pz(q[1]):.1f}" for q in pts); clip = lambda pts: [(min(max(a, x0), x1), min(max(b, y0), y1)) for a, b in pts]
    for p in z.polys:
        if p["name"] in ("east_tier", "west_tier", "snow_tier", "anvil_foot"): o.append(f'<polygon points="{P(clip(p["pts"]))}" fill="none" stroke="#8E8795" stroke-opacity=".6" stroke-width="2" stroke-dasharray="9 7"/>')
    for q in z.water:
        if q["kind"] == "metal": o.append(f'<polyline points="{P(q["pts"])}" fill="none" stroke="#FF8A1E" stroke-width="{q["width"]*S}" stroke-linejoin="round"/>')
    R_ = dict(hall=58, nest=42, crystal=34, glowlake=36, bunk=20, cooling=26, undermine=20, gallery=20, mould=20, bellows=22, webs=20, tunnel=18, well=14, ws_bunk=14); C_ = [c for c in z.chains if c["surface"] == "cave"]
    for w, col in ((8, "#14111A"), (0, "#8C7F98")):
        for c in C_: o.append(f'<polyline points="{P(c["pts"])}" fill="none" stroke="{col}" stroke-width="{(c["width"]+w)*S*1.15:.1f}" stroke-linejoin="round" stroke-linecap="round"/>')
        for i, r in R_.items():
            n = z.nodes[i]; f_ = dict(hall="#B5532C", mould="#A9663F", bellows="#A9663F", nest="#6A5A86", glowlake="#4F7F96", crystal="#8A6FC0").get(i, col)
            o.append(f'<circle cx="{px(n["x"])}" cy="{pz(n["z"])}" r="{(r+w/2)*S}" fill="{col if w else f_}"/>')
    for q in z.spawn4:
        if q["cave"]: o.append(f'<circle cx="{px(q["x"])}" cy="{pz(q["z"])}" r="{q["radius"]*S}" fill="#E0503F" fill-opacity=".22" stroke="#FF8D7A" stroke-width="2" stroke-dasharray="6 4"/>')
    for q in z.ore: x, y = px(q["x"]), pz(q["z"]); o.append(f'<rect x="{x-5:.1f}" y="{y-5:.1f}" width="10" height="10" rx="2" fill="#E08A4A" stroke="#231E17" stroke-width="1.6"/>')
    def lab(x, v, t, sz=13.5, dy=0, col="#231E17"): shade_text(o, px(x), pz(v) + dy, t, sz, col)
    for q in z.spawn4:
        if q["cave"] and not q["elite"]: lab(q["x"], q["z"], f'{z.short.get(q["monster"])} x{q["count"]}, lv {q["level"]}', 11, 26, "#8E1C14")
    for n in z.nodes.values():
        if n["cave"] and n["name"]: lab(n["x"], n["z"], f'{n["name"]}  y {n["y"]:.0f}', 13.5, -13)
    for i in ("cave_low", "doore", "doorw", "cave_mid", "icecave", "bellowtop", "gate", "toll"):
        n = z.nodes[i]; o.append(f'<rect x="{px(n["x"])-8}" y="{pz(n["z"])-8}" width="16" height="16" fill="#FFE08A" stroke="#231E17" stroke-width="2"/>'); lab(n["x"], n["z"], f'{n["name"]}  y {n["y"]:.0f}', 13.5, 24, "#7A3B10")
    o.append(f'<text x="30" y="{H-14}" font-size="14" fill="#D9CFC4">Yellow squares: doors to the surface. Small orange squares: iron ore. Forge ways in: gate (south), Cooling Tunnels (west), Bellows Shaft (north). Nest ways in: Web Shaft, Ice Cave Mouth, Cooling Tunnels.</text></svg>')
    p = os.path.join(HERE, "ironhills_v4_caves"); open(p + ".svg", "w").write("\n".join(o)); shot(p, W, H)
