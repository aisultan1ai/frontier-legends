"""Zone plans v2 (reviewer structures) + paper checklist. Place-local studs: +X east, -Z north, y up."""
import math, random, os, html, json
from collections import defaultdict, deque

OUT = "/Users/aisultanaikyn/Desktop/frontier-legends/concepts/25-town/portal-hub/v2"
os.makedirs(OUT, exist_ok=True)
INK = "#3B3226"; FONT = "Georgia, serif"
def esc(s): return html.escape(str(s))

# ------------------------------------------------------------------ data model
class Zone:
    def __init__(s, key, title, sub, size, levels, accent, ground, beacon):
        s.key, s.title, s.sub, s.size, s.levels, s.accent, s.ground = key, title, sub, size, levels, accent, ground
        s.beacon = beacon          # (name, x, z, top_y)
        s.tiers = []               # (label, cx, cz, rx, rz, h, colour)
        s.nodes = {}               # id -> dict(name,x,z,kind)
        s.edges = []               # (a, b, kind) kind: road|trail|secret
        s.spawns = []              # (id, monster, x, z)
        s.areas = []               # (id, x, z, r)
        s.extra = []               # (label, x, z) small scatter notes
        s.boss = None; s.portal = None; s.places = []
        s.rules = {}
    def tier(s, *a): s.tiers.append(a)
    def node(s, nid, name, x, z, kind="place", ht=None, eye=None):
        dflt = {"camp": 15, "view": 12, "place": 12}.get(kind, 12)
        s.nodes[nid] = dict(name=name, x=x, z=z, kind=kind, ht=ht if ht is not None else dflt, eye=eye if eye is not None else 14)
        if kind in ("place", "camp", "boss", "beacon", "view"): s.places.append(nid)
    def edge(s, a, b, kind="trail"): s.edges.append((a, b, kind))
    def ground_y(s, x, z):
        y = 0.0
        for (_, cx, cz, rx, rz, h, _) in s.tiers:
            d = math.hypot((x - cx) / rx, (z - cz) / rz)
            k = max(0.0, min(1.0, (1.0 - d) * 3.0))     # plateau with a slope band (outer third)
            if h >= 0: y = max(y, h * k)
            else: y = min(y, h * k) if y <= 0 else y + h * k
        return y

def los(z, ax, az, ay, bx, bz, by, step=6):
    d = math.hypot(bx - ax, bz - az); n = max(2, int(d / step))
    for i in range(1, n):
        t = i / n; x = ax + (bx - ax) * t; zz = az + (bz - az) * t
        if z.ground_y(x, zz) > ay + (by - ay) * t: return False
    return True

def dist_seg(px, pz, ax, az, bx, bz):
    vx, vz = bx - ax, bz - az; L = vx * vx + vz * vz
    t = 0 if L == 0 else max(0, min(1, ((px - ax) * vx + (pz - az) * vz) / L))
    return math.hypot(px - (ax + vx * t), pz - (az + vz * t))

def edge_len(z, a, b): A, B = z.nodes[a], z.nodes[b]; return math.hypot(A["x"] - B["x"], A["z"] - B["z"])

def edge_disjoint_paths(z, s, t, kinds=("road", "trail", "secret")):
    cap = defaultdict(int); adj = defaultdict(set)
    for a, b, k in z.edges:
        if k in kinds: cap[(a, b)] += 1; cap[(b, a)] += 1; adj[a].add(b); adj[b].add(a)
    flow = 0
    while True:
        prev = {s: None}; q = deque([s])
        while q and t not in prev:
            u = q.popleft()
            for v in adj[u]:
                if v not in prev and cap[(u, v)] > 0: prev[v] = u; q.append(v)
        if t not in prev: return flow
        v = t
        while prev[v] is not None: u = prev[v]; cap[(u, v)] -= 1; cap[(v, u)] += 1; v = u
        flow += 1

def shortest(z, s, t):
    import heapq
    adj = defaultdict(list)
    for a, b, k in z.edges:
        if k != "secret": L = edge_len(z, a, b); adj[a].append((b, L)); adj[b].append((a, L))
    D = {s: 0}; h = [(0, s)]
    while h:
        d, u = heapq.heappop(h)
        if u == t: return d
        if d > D.get(u, 1e18): continue
        for v, L in adj[u]:
            if d + L < D.get(v, 1e18): D[v] = d + L; heapq.heappush(h, (d + L, v))
    return None

def checklist(z):
    R = {}; half = z.size / 2; rnd = random.Random(7 + len(z.key))
    bn, bx, bz, btop = z.beacon
    # 1. five random points: beacon + >=2 places visible (terrain LoS; trees placed in clumps w/ sightline gaps)
    pts = []
    while len(pts) < 5:
        x, zz = rnd.uniform(-half * .85, half * .85), rnd.uniform(-half * .85, half * .85)
        pts.append((round(x), round(zz)))
    rows = []
    for (x, zz) in pts:
        ey = z.ground_y(x, zz) + 5
        bvis = los(z, x, zz, ey, bx, bz, btop)
        vis = []
        for nid in z.places:
            n = z.nodes[nid]
            if n["kind"] == "beacon": continue
            d = math.hypot(n["x"] - x, n["z"] - zz)
            if 20 < d < 320 and los(z, x, zz, ey, n["x"], n["z"], z.ground_y(n["x"], n["z"]) + n["ht"]): vis.append((d, n["name"]))
        vis.sort()
        rows.append(dict(p=(x, zz), beacon=bvis, places=[v[1] for v in vis[:3]], n=len(vis)))
    R["points"] = rows
    R["p1_ok"] = all(r["beacon"] and r["n"] >= 2 for r in rows)
    # 2. three different routes portal -> boss
    R["routes"] = edge_disjoint_paths(z, z.start, z.boss)
    R["p2_ok"] = R["routes"] >= 3
    # 3. crossing time
    sp = shortest(z, z.portal, z.boss)
    R["portal_boss_studs"] = round(sp); R["portal_boss_s"] = round(sp * 1.2 / 16)     # x1.2 winding
    R["cross_s"] = round(z.size * 1.25 / 16)
    R["p3_ok"] = 40 <= R["cross_s"] <= 60
    # 4. no monster group on a road (>= 20 studs from road centre lines)
    roads = [(z.nodes[a], z.nodes[b]) for a, b, k in z.edges if k == "road"]
    worst = []
    for sid, mon, x, zz in z.spawns:
        if mon.startswith("BOSS:"): continue
        d = min(dist_seg(x, zz, A["x"], A["z"], B["x"], B["z"]) for A, B in roads)
        worst.append((round(d), sid))
    worst.sort(); R["spawn_road_min"] = worst[:3]
    R["p4_ok"] = worst[0][0] >= 20
    # 5. viewpoint frames
    vrows = []
    for nid, n in z.nodes.items():
        if n["kind"] != "view": continue
        ey = z.ground_y(n["x"], n["z"]) + n["eye"]; seen = []
        for mid in z.places:
            m = z.nodes[mid]
            if mid == nid: continue
            top = btop if m["kind"] == "beacon" else z.ground_y(m["x"], m["z"]) + m["ht"]
            if los(z, n["x"], n["z"], ey, m["x"], m["z"], top): seen.append(m["name"])
        vrows.append(dict(view=n["name"], seen=seen, backdrop=n.get("backdrop", "")))
        n["seen"] = seen
    R["views"] = vrows
    R["p5_ok"] = all(len(v["seen"]) >= 3 for v in vrows) and len(vrows) >= 2
    return R

# ------------------------------------------------------------------ render
def render(z, R, side, fname):
    W, H = 1700, 1080; half = z.size / 2
    mw = 960; sc = mw / z.size; ox, oy = 40, 100
    def Q(x, zz): return (ox + (x + half) * sc, oy + (zz + half) * sc)
    E = []
    def add(s): E.append(s)
    def text(x, y, t, size=13, c=INK, a="start", w="normal", it=False):
        st = ' font-style="italic"' if it else ""
        add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="{FONT}" font-size="{size}" fill="{c}" text-anchor="{a}" font-weight="{w}"{st}>{esc(t)}</text>')
    add(f'<rect width="{W}" height="{H}" fill="#F6EEDC"/>')
    text(40, 46, z.title, 28, z.accent, w="bold"); text(40, 76, z.sub, 15, it=True)
    a = Q(-half, -half); add(f'<rect x="{a[0]}" y="{a[1]}" width="{mw}" height="{mw}" rx="10" fill="{z.ground}" stroke="{INK}" stroke-width="2"/>')
    # tiers
    for (lab, cx, cz, rx, rz, h, col) in sorted(z.tiers, key=lambda t: t[5]):
        c = Q(cx, cz)
        add(f'<ellipse cx="{c[0]:.1f}" cy="{c[1]:.1f}" rx="{rx*sc:.1f}" ry="{rz*sc:.1f}" fill="{col}" opacity=".55" stroke="{INK}" stroke-opacity=".25" stroke-dasharray="4,4"/>')
        add(f'<ellipse cx="{c[0]:.1f}" cy="{c[1]:.1f}" rx="{rx*sc*.67:.1f}" ry="{rz*sc*.67:.1f}" fill="{col}" opacity=".45"/>')
        text(c[0], c[1] - rz * sc * .67 + 16, f"{lab} (y {h:+d})", 11, "#5a4e3c", "middle", it=True)
    # grid
    for g in range(-int(half) // 100 * 100, int(half) + 1, 100):
        x0, y0 = Q(g, -half); x1, y1 = Q(g, half)
        add(f'<line x1="{x0}" y1="{y0}" x2="{x1}" y2="{y1}" stroke="#000" stroke-opacity=".06"/>')
        x0, y0 = Q(-half, g); x1, y1 = Q(half, g)
        add(f'<line x1="{x0}" y1="{y0}" x2="{x1}" y2="{y1}" stroke="#000" stroke-opacity=".06"/>')
        tx, ty = Q(g, half); text(tx, ty + 16, str(g), 10, "#7a6e5c", "middle")
        tx, ty = Q(-half, g); text(tx - 6, ty + 4, str(g), 10, "#7a6e5c", "end")
    # areas
    for aid, x, zz, r in z.areas:
        c = Q(x, zz); add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="{r*sc:.1f}" fill="{z.accent}" opacity=".10" stroke="{z.accent}" stroke-opacity=".5" stroke-dasharray="2,3"/>')
        text(c[0], c[1] + r * sc - 4, aid, 10, z.accent, "middle", it=True)
    # edges
    sty = {"road": ("#9C7A45", 7, ""), "trail": ("#A88A5C", 3, ' stroke-dasharray="8,6"'), "secret": ("#7A5C9E", 2.5, ' stroke-dasharray="2,5"')}
    for a_, b_, k in z.edges:
        A, B = Q(z.nodes[a_]["x"], z.nodes[a_]["z"]), Q(z.nodes[b_]["x"], z.nodes[b_]["z"])
        c, w, d = sty[k]; add(f'<line x1="{A[0]:.1f}" y1="{A[1]:.1f}" x2="{B[0]:.1f}" y2="{B[1]:.1f}" stroke="{c}" stroke-width="{w}" stroke-linecap="round"{d}/>')
    # scatter
    for lab, x, zz in z.extra:
        c = Q(x, zz); add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="3" fill="#6E8B4E"/>'); text(c[0] + 6, c[1] + 3, lab, 9, "#4f5f3a")
    # spawns
    for sid, mon, x, zz in z.spawns:
        c = Q(x, zz)
        if mon.startswith("BOSS:"):
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="11" fill="#7A1F1F" stroke="#FFD27A" stroke-width="3"/>'); text(c[0] + 14, c[1] + 4, f"{sid} ({mon[5:]})", 11, "#7A1F1F", w="bold")
        else:
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="5.5" fill="#B23A3A" stroke="#fff" stroke-width="1"/>'); text(c[0] + 8, c[1] + 3, sid.replace("Spawn_", ""), 9.5, "#7a2a2a")
    # nodes
    for nid, n in z.nodes.items():
        c = Q(n["x"], n["z"]); k = n["kind"]
        if k == "beacon":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="22" fill="#F3D27A" opacity=".6"/><circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="13" fill="#fff" stroke="{INK}" stroke-width="2"/>')
            text(c[0], c[1] + 36, n["name"], 13, INK, "middle", "bold")
        elif k == "view":
            add(f'<polygon points="{c[0]},{c[1]-11} {c[0]+10},{c[1]+7} {c[0]-10},{c[1]+7}" fill="#fff" stroke="{INK}" stroke-width="2"/>'); text(c[0], c[1] + 22, n["name"], 11.5, INK, "middle", "bold")
        elif k == "ws":
            add(f'<polygon points="{c[0]},{c[1]-10} {c[0]+8},{c[1]} {c[0]},{c[1]+10} {c[0]-8},{c[1]}" fill="#4FC3C7" stroke="{INK}" stroke-width="1.5"/>'); text(c[0] + 11, c[1] + 4, n["name"], 11, INK, w="bold")
        elif k == "secret":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="8" fill="#B79BD8" stroke="#5B3F80" stroke-width="2"/>'); text(c[0] + (12 if n["x"] < -half * .6 else 0), c[1] - 13 if n["x"] >= -half * .6 else c[1] + 4, n["name"], 11, "#5B3F80", "start" if n["x"] < -half * .6 else "middle", "bold")
        elif k == "camp":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="9" fill="#E0A82E" stroke="{INK}" stroke-width="1.5"/>'); text(c[0], c[1] + 22, n["name"], 11.5, INK, "middle", "bold")
        elif k == "portal":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="12" fill="#fff" stroke="{z.accent}" stroke-width="4"/>'); text(c[0], c[1] + 26, n["name"], 11.5, z.accent, "middle", "bold")
        elif k == "boss":
            pass
        else:
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="7" fill="#fff" stroke="{INK}" stroke-width="1.5"/>'); text(c[0], c[1] - 11, n["name"], 11, INK, "middle")
    # compass
    cx_, cy_ = Q(half, -half); cx_ -= 30; cy_ += 34
    add(f'<polygon points="{cx_},{cy_-18} {cx_+7},{cy_} {cx_-7},{cy_}" fill="{INK}"/>'); text(cx_, cy_ + 16, "N", 13, INK, "middle", "bold")
    # side panel
    px = 1030; add(f'<rect x="{px-14}" y="100" width="660" height="{mw}" rx="8" fill="#fff" stroke="{z.accent}" stroke-width="2" opacity=".95"/>')
    y = 128
    for line in side:
        b = line.endswith(":") or line.startswith("■")
        col = z.accent if line.startswith("■") else INK
        text(px, y, line.lstrip("■ "), 14 if b else 12.5, col, w="bold" if b else "normal"); y += 21 if b else 18
    # checklist
    y += 6; text(px, y, "Paper checklist (reviewer's 5 points):", 14, z.accent, w="bold"); y += 20
    ok = lambda v: "✔" if v else "✖"
    p = R["points"]
    nb = sum(1 for r in p if r['beacon']); lo = min(r['n'] for r in p); hi = max(r['n'] for r in p)
    text(px, y, f"{ok(R['p1_ok'])} 1. 5 random points: beacon seen {nb}/5, other places seen {lo}–{hi} (need ≥2)", 11.5); y += 18
    text(px + 18, y, "points " + " ".join(f"({q['p'][0]},{q['p'][1]})" for q in p), 10.5, "#6a5e4c"); y += 18
    text(px, y, f"{ok(R['p2_ok'])} 2. Separate routes (no shared stretch) {z.nodes[z.start]['name']} → {z.nodes[z.boss]['name']}: {R['routes']}", 11.5); y += 18
    text(px, y, f"{ok(R['p3_ok'])} 3. Cross the zone ≈ {R['cross_s']} s; portal → boss shortest ≈ {R['portal_boss_studs']} studs ≈ {R['portal_boss_s']} s", 11.5); y += 18
    text(px, y, f"{ok(R['p4_ok'])} 4. Nearest spawns to a road: " + ", ".join(f"{s.replace('Spawn_','')} {d}" for d, s in R['spawn_road_min']) + " studs (min 20)", 11.5); y += 18
    for v in R["views"]:
        text(px, y, f"{ok(len(v['seen'])>=3)} 5. {v['view']}: sees {len(v['seen'])} places incl. " + ", ".join(v["seen"][:3]), 11.5); y += 16
        text(px + 18, y, "+ backdrop: " + v["backdrop"], 10.5, "#6a5e4c"); y += 18
    text(40, H - 18, "Legend: ═ road (wide, signposted) · ╌ trail · ··· secret passage · ◆ Waystone · ▲ viewpoint · gold ring = beacon · orange = camp · red dot = spawn (tagged id) · gold-ringed = boss · shaded ellipse = tier (y offset) · dashed circle = quest area. Grid 100 studs, Place-local, −Z = north.", 11.5, it=True)
    open(os.path.join(OUT, fname + ".svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">' + "".join(E) + "</svg>")

ZONES = []
# ================================================================== MEADOW
m = Zone("meadow", "N · MEADOW FIELDS — “the golden bowl”  (Place 139481899045341 · lv 1–5)",
         "520 × 520 studs · 3 heights: bowl lowland, west hills, mill ridge · 3 looping routes from the fork, all meeting at the mill", 520, "1–5", "#9A7417", "#F3E6BC",
         ("Windmill hill (beacon)", 40, -150, 45 + 62))
m.tier("bowl lowland", 0, 40, 120, 95, -6, "#E9D9A0")
m.tier("west hills", -175, -40, 85, 200, 24, "#D9C79A")
m.tier("mill ridge", 50, -175, 190, 70, 45, "#D3C08F")
m.tier("farm rise", 165, 120, 85, 70, 6, "#EADBA8")
m.node("portal", "Portal → Greenhaven", 0, 235, "portal")
m.node("fork", "Fork + signpost", 0, 170)
m.node("ws_meadow", "ws_meadow", 34, 192, "ws")
m.node("bridge", "Stream + stone bridge", -110, 100)
m.node("bowl", "Slime bowl (lowland)", 0, 40)
m.node("farm", "Farm, barn + haystacks", 160, 110, "camp", ht=22)
m.node("wheat", "Wheat sea", 135, -45)
m.node("mill", "Windmill hill (beacon)", 40, -150, "beacon")
m.node("ws_mill", "ws_mill", 0, -120, "ws")
m.node("view_mill", "Mill lookout", 120, -135, "view", eye=14); m.nodes["view_mill"]["backdrop"] = "dark forest edge (E) + snow peaks (W horizon)"
m.node("oak", "Hero oak", -175, -150, ht=45)
m.node("falls", "Waterfall terrace", -185, 15, ht=30)
m.node("view_oak", "Oak crest lookout", -128, -95, "view", eye=14); m.nodes["view_oak"]["backdrop"] = "back over the bowl to Greenhaven's 4 light pillars"
m.node("king_p", "Slime King hollow", -75, -55)
m.node("grotto", "Grotto behind the falls", -222, 42, "secret")
m.node("hole", "Rabbit hole → Rabbit Kingdom", -212, -196, "secret")
m.node("rk", "Rabbit Kingdom pocket (hidden, ~70×70, y 8)", -228, -238, "secret")
for a_, b_, k in [("portal", "fork", "road"), ("fork", "bowl", "road"), ("bowl", "mill", "road"), ("ws_meadow", "fork", "trail"), ("ws_mill", "mill", "trail"),
                  ("fork", "bridge", "trail"), ("bridge", "falls", "trail"), ("falls", "oak", "trail"), ("oak", "mill", "trail"), ("oak", "view_oak", "trail"),
                  ("bridge", "bowl", "trail"), ("fork", "farm", "trail"), ("farm", "wheat", "trail"), ("wheat", "mill", "trail"), ("mill", "view_mill", "trail"),
                  ("oak", "king_p", "trail"), ("king_p", "bowl", "trail"), ("farm", "bowl", "trail"), ("falls", "grotto", "secret"), ("oak", "hole", "secret"), ("hole", "rk", "secret")]:
    m.edge(a_, b_, k)
m.spawns += [("Spawn_Slime_West", "forest_slime", -55, 75), ("Spawn_Slime_East", "forest_slime", 60, 70), ("Spawn_Slime_North", "forest_slime", -40, -10),
             ("Spawn_Rabbit_South", "meadow_rabbit", 205, 160), ("Spawn_Rabbit_North", "meadow_rabbit", 100, 35), ("Spawn_SlimeKing (new elite)", "BOSS:elite slime king", -75, -55)]
m.areas += [("area_meadow", 0, 40, 85), ("area_mill (new)", 40, -150, 45)]
m.extra += [("herbs", -140, 130), ("herbs", -85, 60), ("herbs", -150, 60), ("chest", 110, -110), ("ruinlet", -40, 120), ("herbs", 75, 135), ("rabbit tracks", -150, -120), ("carrots", -120, -95), ("carrots", -190, -170), ("haystacks", 200, 90), ("butterflies", 60, -40)]
m.boss = "mill"; m.portal = "portal"; m.start = "fork"
ZONES.append((m, ["■ Structure: golden bowl, mill as the beacon (top ≈ y 107)",
    "From the fork 3 routes — stream/falls (W), through the bowl (centre),",
    "farm/wheat (E) — all meet at the mill. Top trail oak ⇄ mill closes the ring.",
    "Heights: bowl y −6 (stream, slimes) · west hills y +24 (falls, oak) ·",
    "mill ridge y +45 (mill, 2 lookouts). Edges: hedgerows, stream gully,",
    "forest line to E, the ridge to N — invisible wall hides behind them.",
    "■ Moved from the hub (same tags / ids):",
    "Spawn_Slime_West/East/North (forest_slime) in the bowl, off the road;",
    "Spawn_Rabbit_South/North (meadow_rabbit) in the farm fields;",
    "Herbs → stream banks; Signpost_Crossroads → the fork; Sign_Meadow → portal;",
    "area_meadow = the bowl (r 85).",
    "■ New: windmill (G, Blender), ws_meadow + ws_mill, Slime King elite (B),",
    "stone bridge, waterfall terrace, farm with farmer NPC (E, optional).",
    "■ Secrets (3): grotto behind the falls (chest) · Rabbit Kingdom: hero oak",
    "hollow, white rabbit at night, faint tracks + 2 carrot patches; pocket",
    "valley inside the west hill, not visible from any path or lookout.",
    "■ Density: 10 places + beacon + 2 lookouts + 3 secrets; small things",
    "(herbs, chest, ruinlet, haystacks) every 40–60 studs between routes.",
    ]))

# ================================================================== FOREST
f = Zone("forest", "E · WHISPERING FOREST + GUARDIAN — “ring around the Heartwood”  (Place 119046862395163 · lv 4–10)",
         "640 × 640 studs · 3 tiers: ravine (y −20), forest floor, roots & cliffs (y +30…+55) · moods: light edge → dark depth → blight", 640, "4–10", "#2F6B3F", "#D3E2CC",
         ("Heartwood (beacon)", 0, 0, 10 + 140))
f.tier("ravine + stream", -175, -110, 70, 175, -20, "#B9C9B4")
f.tier("Heartwood mound", 0, 0, 70, 70, 10, "#C6DABA")
f.tier("canopy cliffs", 195, -110, 85, 95, 55, "#BCC6B0")
f.tier("Guardian rise", 0, -255, 95, 55, 15, "#C2D3B5")
f.tier("boar lowland", 60, 185, 90, 60, -4, "#C9D8BE")
f.node("portal", "Portal → Greenhaven", -260, 270, "portal")
f.node("camp", "Kael's camp", -200, 215, "camp")
f.node("ws_forest", "ws_forest", -245, 170, "ws")
f.node("glades", "Light glades (wolves)", -120, 125)
f.node("lowland", "Boar lowland", 60, 175)
f.node("mush", "Glow-mushroom grove", 215, 235, ht=20)
f.node("blight", "Blight grove (thornlings)", 205, 75, ht=25)
f.node("heart", "Heartwood (beacon)", 0, 0, "beacon")
f.node("ws_heart", "ws_heartwood", 62, -48, "ws")
f.node("dell", "Moss dell", 105, -25)
f.node("bridge", "Root bridge (tier 2)", -112, -18, "view", eye=32); f.nodes["bridge"]["backdrop"] = "down the ravine + Heartwood glow"
f.node("ravine", "Ravine stream (low)", -170, -110)
f.node("hollow", "Golem Hollow", -205, -170, ht=25)
f.node("shrine", "Spring shrine", -130, -245, "secret")
f.node("cliff", "Cliff lookout over canopy", 140, -110, "view", eye=16); f.nodes["cliff"]["backdrop"] = "whole canopy, Heartwood, snow peaks W, hub pillars SW"
f.node("glade", "Guardian Glade", 0, -262, "place", ht=30)
f.node("roots_s", "root wall · S gap", 0, -205); f.node("roots_e", "root wall · E gap", 70, -245); f.node("roots_w", "root wall · W gap", -75, -235)
f.node("ward_s", "ward_south", -25, 170); f.node("ward_e", "ward_east", 250, 10); f.node("ward_n", "ward_north", 85, -165)
for a_, b_, k in [("portal", "camp", "road"), ("camp", "glades", "road"), ("glades", "heart", "road"), ("heart", "roots_s", "road"), ("roots_s", "glade", "road"),
                  ("ws_forest", "camp", "trail"), ("heart", "ws_heart", "trail"),
                  ("glades", "ward_s", "trail"), ("ward_s", "lowland", "trail"), ("lowland", "mush", "trail"), ("mush", "blight", "trail"), ("blight", "ward_e", "trail"),
                  ("ward_e", "cliff", "trail"), ("cliff", "roots_e", "trail"), ("roots_e", "glade", "trail"), ("blight", "dell", "trail"), ("dell", "heart", "trail"),
                  ("dell", "ward_n", "trail"), ("ward_n", "roots_e", "trail"),
                  ("glades", "bridge", "trail"), ("bridge", "heart", "trail"), ("bridge", "ravine", "trail"), ("ravine", "hollow", "trail"), ("hollow", "roots_w", "trail"), ("roots_w", "glade", "trail"),
                  ("ravine", "shrine", "secret"), ("shrine", "roots_w", "secret"), ("lowland", "heart", "trail")]:
    f.edge(a_, b_, k)
f.spawns += [("Spawn_Wolf_Edge", "wild_wolf", -210, 120), ("Spawn_Wolf_Clearing", "wild_wolf", -95, 160), ("Spawn_Wolf_South", "wild_wolf", -150, 80),
             ("Spawn_Boar_West", "thornback_boar", 15, 215), ("Spawn_Boar_Hollow", "thornback_boar", 85, 215), ("Spawn_Boar_East", "thornback_boar", 135, 165),
             ("Spawn_Thornling_A", "blight_thornling", 180, 40), ("Spawn_Thornling_B", "blight_thornling", 240, 105),
             ("Spawn_MossGolem", "moss_golem", 110, -40),
             ("Spawn_Golem", "BOSS:heartbound_golem", -235, -200), ("Spawn_ForestGuardian", "BOSS:Forest Guardian (world)", 0, -270)]
f.areas += [("area_forest_edge", -130, 130, 70), ("area_forest_deep", 85, -40, 70), ("area_heartwood", 0, 0, 40),
            ("area_ward_north", 85, -165, 18), ("area_ward_east", 250, 10, 18), ("area_ward_south", -25, 170, 18), ("GuardianGlade", 0, -262, 48)]
f.extra += [("oak node", -70, 90), ("oak node", -180, 60), ("oak node", -40, 200), ("oak node", 30, 110), ("oak node", 140, -60), ("oak node", 40, -100), ("oak node", -60, -80), ("oak node", 160, 140), ("oak node", -200, 120), ("oak node", 110, 60), ("fireflies", -10, -225), ("deer", -60, 250)]
f.boss = "glade"; f.portal = "portal"; f.start = "glades"
ZONES.append((f, ["■ Structure: ring road around the Heartwood (beacon, top ≈ y 150,",
    "4× town-tree height, glows through the canopy). Moods by depth:",
    "light glades (wolves, SW) → dark depth (boars, Moss Golem) → blight (E).",
    "■ 3 routes to the Guardian: road via Heartwood (S gap) · trail via",
    "blight + cliff lookout (E gap) · ravine via Golem Hollow (W gap).",
    "Wall of roots = a ring around the Glade with these 3 gaps, sealed",
    "until the 3 wards are cleansed (E's finale). Secret: ravine → spring",
    "shrine → W gap (hidden passage behind roots).",
    "■ B's rules: Forest Guardian = world boss in the Glade (0,−270).",
    "Heartbound Golem in its own Golem Hollow (−235,−200), 240 studs from",
    "the Glade, ravine floor flat r ≥ 14. Moss Golem (110,−40) in the Moss",
    "dell: flat r 14, nearest boar 207 / wolf 286 / thornling 106 studs.",
    "■ E: wards at true compass — N (85,−165), E (250,10), S (−25,170).",
    "Viewpoint quest-able: cliff lookout + root bridge (tier 2).",
    "■ Moved (same ids): OakNodes ×10, 3 wolves, 3 boars, 2 thornlings,",
    "Moss Golem, Golem, GuardianGlade, Heartwood, wards, ws_forest,",
    "HunterCamp = Kael's camp. New: ws_heartwood, Forest Guardian spawn.",
    ]))

# ================================================================== IRON HILLS
h = Zone("ironhills", "W · IRON HILLS — “climb in three tiers”  (Place 122570930330717 · lv 7–13)",
         "560 × 600 studs (+ caves under the ridge) · up outside on the serpentine, down inside the cave — two loops", 600, "7–13", "#3E5A8C", "#DDE3EA",
         ("Iron Spire (beacon)", 0, -160, 90 + 160))
h.tier("tier 1 · river + pines", -40, 190, 230, 95, 8, "#D2DACB")
h.tier("tier 2 · west ledges", -165, 5, 105, 95, 45, "#C9CDD3")
h.tier("tier 2 · east ledges", 140, 15, 125, 95, 45, "#C9CDD3")
h.tier("tier 3 · snow", 0, -185, 230, 95, 90, "#E9EEF5")
h.node("portal", "Portal → Greenhaven", 205, 270, "portal")
h.node("camp", "Greta's camp + lift", 85, 205, "camp", ht=25)
h.node("ws_cave", "ws_cave", 150, 160, "ws")
h.node("river", "Mountain river, pines", -130, 235)
h.node("cave_low", "Cave · lower entrance", -20, 120, ht=20)
h.node("falls", "Frozen waterfall", -175, 45, ht=40)
h.node("ledges", "Ore ledges (serpentine)", 105, 30, ht=15)
h.node("rope", "Rope bridge over the gorge", -20, -15, ht=20)
h.node("tower", "Old watchtower", 195, -5, "view", ht=35, eye=34); h.nodes["tower"]["backdrop"] = "valley, camp, Greenhaven pillars far E"
h.node("cave_mid", "Cave · middle exit", -115, -60, ht=18)
h.node("spire", "Iron Spire (beacon)", 0, -160, "beacon")
h.node("pass", "Snowy pass lookout", 90, -140, "view", eye=14); h.nodes["pass"]["backdrop"] = "best view in the game: valley, town + 4 pillars, forest"
h.node("ws_pass", "ws_pass", 55, -150, "ws")
h.node("nest", "Ancient Spider nest", -175, -215, ht=25)
h.node("grotto", "Mana grotto", -235, -30, "secret")
h.node("gorge", "Gorge floor (under the bridge)", -25, 40, ht=12)
h.node("icewall", "Ice-step climb", -80, -150, ht=20)
for a_, b_, k in [("portal", "camp", "road"), ("camp", "ledges", "road"), ("ledges", "rope", "road"), ("rope", "spire", "road"), ("spire", "pass", "road"),
                  ("ws_cave", "camp", "trail"), ("ws_pass", "pass", "trail"),
                  ("camp", "river", "trail"), ("river", "falls", "trail"), ("falls", "cave_mid", "trail"), ("cave_mid", "nest", "trail"), ("nest", "spire", "trail"),
                  ("camp", "cave_low", "trail"), ("cave_low", "cave_mid", "trail"), ("ledges", "tower", "trail"), ("tower", "pass", "trail"),
                  ("falls", "grotto", "secret"), ("ledges", "camp", "trail"), ("cave_low", "gorge", "trail"), ("gorge", "rope", "trail"), ("gorge", "icewall", "trail"), ("icewall", "nest", "trail")]:
    h.edge(a_, b_, k)
h.spawns += [("Spawn_Spider_Tunnel", "cave_spider", -45, 75), ("Spawn_Spider_Alcove", "cave_spider", -95, -15),
             ("Spawn_AncientSpider", "BOSS:ancient_spider", -175, -225), ("Spawn_IceWolf (new)", "frost_wolf", -60, -110), ("Spawn_Goat (new)", "ridge_goat", 180, 60)]
h.areas += [("area_cave_entrance", -20, 120, 22), ("area_cave_depths", -75, 30, 55), ("area_spider_nest", -175, -215, 32)]
h.extra += [("iron ore", 80, 10), ("iron ore", 130, 50), ("iron ore", 150, 0), ("iron ore", -30, 95), ("iron ore", 40, 60), ("silver ore", -120, -95), ("silver ore", -150, -150), ("mana crystal", -235, -40), ("mana crystal", -215, -15), ("mana crystal", -100, -40), ("ore cart rails", 30, 150), ("pines", -200, 200), ("pines", 20, 250)]
h.boss = "nest"; h.portal = "portal"; h.start = "camp"
ZONES.append((h, ["■ Structure: 3 tiers — 1 camp, river, pines (lv 7–9) · 2 serpentine,",
    "ore ledges, rope bridge, old watchtower (9–11) · 3 snow, pass, nest (11–13).",
    "Beacon: the Iron Spire, a rock peak with glowing ore veins (top ≈ y 210).",
    "■ Two loops: climb outside (serpentine → rope bridge → spire), come",
    "down inside: the cave has 3 entrances (lower by the camp, middle exit",
    "on tier 2, the nest on tier 3) so the dungeon ties the tiers together.",
    "Tier 2 is split by the gorge: west + east ledges, rope bridge over it;",
    "the gorge floor is the 3rd route (gorge → ice-step climb → nest) and",
    "the sightline from tier 1 up to the Spire. Lift at the camp = short way down.",
    "■ B's rules: Ancient Spider (−175,−225) in area_spider_nest, chamber",
    "floor flat r ≥ 14; nearest cave-spider marker 223 studs (min 30).",
    "Cave spiders: tunnel (−45,75) + alcove (−95,−15), inside the cave.",
    "■ Moved (same ids): IronCave contents (ores ×5 iron, ×2 silver, mana",
    "×3, torches incl. the 3 shadow torches), spider spawns, Ancient Spider,",
    "MiningCamp = Greta's camp, ws_cave, area_cave_entrance/_depths/_spider_nest.",
    "New: ws_pass, Iron Spire (G, Blender), watchtower, rope bridge, lift.",
    "■ Secret: mana grotto behind the frozen waterfall (crystals).",
    "■ Pass lookout = the best view: whole valley, Greenhaven + 4 light",
    "pillars, the forest; ‘I want to go there’.",
    ]))

summary = {}
for z, side in ZONES:
    R = checklist(z); summary[z.key] = R
    render(z, R, side, f"zone-{z.key}-v2")
json.dump(summary, open(os.path.join(OUT, "checklist.json"), "w"), indent=1, default=str)
for k, R in summary.items():
    print(k, "P1", R["p1_ok"], [(r["p"], r["beacon"], r["n"]) for r in R["points"]])
    print("   P2", R["routes"], "P3", R["cross_s"], R["portal_boss_studs"], R["portal_boss_s"], "P4", R["spawn_road_min"])
    for v in R["views"]: print("   P5", v["view"], len(v["seen"]), v["seen"])
