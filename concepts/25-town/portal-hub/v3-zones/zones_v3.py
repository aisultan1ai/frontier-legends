"""Zone plans v3: big zones (owner 16.12) — sub-regions, phases, events, stricter paper check.
Place-local studs: +X east, -Z north, y up. Walk 16 studs/s, sprint 26 studs/s (reviewer §6: 24-28)."""
import math, random, os, html, json, zlib, heapq
from collections import defaultdict, deque

OUT = "/Users/aisultanaikyn/Desktop/frontier-legends/concepts/25-town/portal-hub/v3-zones"
os.makedirs(OUT, exist_ok=True)
INK = "#3B3226"; FONT = "Georgia, serif"
def esc(s): return html.escape(str(s))
WALK, SPRINT, WIND = 16, 26, 1.15

class Zone:
    def __init__(s, key, title, sub, w, h, accent, ground, beacon):
        s.key, s.title, s.sub, s.w, s.h, s.accent, s.ground, s.beacon = key, title, sub, w, h, accent, ground, beacon
        s.tiers, s.woods, s.regions, s.nodes, s.edges, s.spawns, s.areas, s.extra, s.events, s.life, s.blockers = [], [], [], {}, [], [], [], [], [], [], []
        s.places = []
    def tier(s, lab, cx, cz, rx, rz, hgt, col): s.tiers.append((lab, cx, cz, rx, rz, hgt, col))
    def wood(s, cx, cz, rx, rz, canopy=34): s.woods.append((cx, cz, rx, rz, canopy))
    def region(s, rid, name, cx, cz, rx, rz, lv, col, phase, ws, magnet, mood): s.regions.append(dict(id=rid, name=name, cx=cx, cz=cz, rx=rx, rz=rz, lv=lv, col=col, phase=phase, ws=ws, magnet=magnet, mood=mood))
    def node(s, nid, name, x, z, kind="place", ht=12, eye=6):
        s.nodes[nid] = dict(name=name, x=x, z=z, kind=kind, ht=ht, eye=eye)
        if kind in ("place", "camp", "beacon", "view", "boss"): s.places.append(nid)
        if kind == "spot": s.nodes[nid]["ht"] = ht
    def path(s, kind, *ids):
        for a, b in zip(ids, ids[1:]): s.edges.append((a, b, kind))
    def spawn(s, sid, mon, x, z, count=3, lv="", boss=False): s.spawns.append(dict(id=sid, mon=mon, x=x, z=z, count=count, lv=lv, boss=boss))
    def ground_y(s, x, z):
        y = 0.0
        for (_, cx, cz, rx, rz, hgt, _) in s.tiers:
            d = math.hypot((x - cx) / rx, (z - cz) / rz)
            k = max(0.0, min(1.0, (1.0 - d) * 3.0))
            y = max(y, hgt * k) if hgt >= 0 else (min(y, hgt * k) if y <= 0 else y + hgt * k)
        return y
    def in_wood(s, x, z):
        for (cx, cz, rx, rz, can) in s.woods:
            if ((x - cx) / rx) ** 2 + ((z - cz) / rz) ** 2 <= 1: return can
        return 0
    def region_of(s, x, z):
        best, bd = None, 9e9
        for r in s.regions:
            d = math.hypot((x - r["cx"]) / r["rx"], (z - r["cz"]) / r["rz"])
            if d < bd: best, bd = r, d
        return best

def los(z, ax, az, ay, bx, bz, by, step=5, see_through=60):
    d = math.hypot(bx - ax, bz - az); n = max(2, int(d / step)); under = 0.0
    for i in range(1, n):
        t = i / n; x = ax + (bx - ax) * t; zz = az + (bz - az) * t; ly = ay + (by - ay) * t; g = z.ground_y(x, zz)
        if g > ly: return False
        can = z.in_wood(x, zz)
        if can and ly < g + can:
            under += d / n
            if under > see_through: return False
    return True

def seglen(z, a, b): A, B = z.nodes[a], z.nodes[b]; return math.hypot(A["x"] - B["x"], A["z"] - B["z"])
def dist_seg(px, pz, ax, az, bx, bz):
    vx, vz = bx - ax, bz - az; L = vx * vx + vz * vz
    t = 0 if L == 0 else max(0, min(1, ((px - ax) * vx + (pz - az) * vz) / L))
    return math.hypot(px - (ax + vx * t), pz - (az + vz * t))

def dijkstra(z, s, kinds=("road", "trail")):
    adj = defaultdict(list)
    for a, b, k in z.edges:
        if k in kinds: L = seglen(z, a, b); adj[a].append((b, L)); adj[b].append((a, L))
    D = {s: 0}; h = [(0, s)]
    while h:
        d, u = heapq.heappop(h)
        if d > D.get(u, 1e18): continue
        for v, L in adj[u]:
            if d + L < D.get(v, 1e18): D[v] = d + L; heapq.heappush(h, (d + L, v))
    return D

def disjoint(z, s, t):
    cap = defaultdict(int); adj = defaultdict(set)
    for a, b, k in z.edges:
        cap[(a, b)] += 1; cap[(b, a)] += 1; adj[a].add(b); adj[b].add(a)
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

def check(z):
    R = {}; rnd = random.Random(zlib.crc32(z.key.encode()))
    bn, bx, bz, btop = z.beacon
    # 1) 20 spread points: 4 x 5 strata with jitter; beacon % + worst point
    pts = []
    for i in range(4):
        for j in range(5):
            x = -z.w / 2 * .9 + (i + rnd.random()) * z.w * .9 / 4
            zz = -z.h / 2 * .9 + (j + rnd.random()) * z.h * .9 / 5
            pts.append((round(x), round(zz)))
    rows = []
    for (x, zz) in pts:
        ey = z.ground_y(x, zz) + 5
        bv = los(z, x, zz, ey, bx, bz, btop)
        vis = [z.nodes[n]["name"] for n in z.places if z.nodes[n]["kind"] != "beacon" and 15 < math.hypot(z.nodes[n]["x"] - x, z.nodes[n]["z"] - zz) < 380
               and los(z, x, zz, ey, z.nodes[n]["x"], z.nodes[n]["z"], z.ground_y(z.nodes[n]["x"], z.nodes[n]["z"]) + z.nodes[n]["ht"])]
        rows.append(dict(p=(x, zz), beacon=bv, n=len(vis), wood=bool(z.in_wood(x, zz))))
    R["beacon_pct"] = round(100 * sum(r["beacon"] for r in rows) / len(rows))
    worst = min(rows, key=lambda r: (r["beacon"], r["n"])); R["worst"] = worst
    R["two_places_pct"] = round(100 * sum(r["n"] >= 2 for r in rows) / len(rows))
    R["p1_ok"] = R["beacon_pct"] >= 80 and R["two_places_pct"] >= 80
    # 2) places + transitions
    R["places"] = len(z.places)
    C = [(n["x"], n["z"]) for n in z.nodes.values() if n["kind"] != "bend" and n["name"]] + [(sp["x"], sp["z"]) for sp in z.spawns] + [(x, y) for _, x, y in z.events] + [(x, y) for _, x, y in z.blockers]
    X = [(x, y) for _, x, y in z.extra]
    best = (0, None)
    for a, b, k in z.edges:
        if k == "secret": continue
        A, B = z.nodes[a], z.nodes[b]; L = math.hypot(B["x"] - A["x"], B["z"] - A["z"]); n = max(2, int(L / 5)); run = 0
        for i in range(n + 1):
            t = i / n; x = A["x"] + (B["x"] - A["x"]) * t; y = A["z"] + (B["z"] - A["z"]) * t
            if min(math.hypot(x - cx, y - cy) for cx, cy in C) > 70 and min([math.hypot(x - cx, y - cy) for cx, cy in X] or [999]) > 50: run += L / n
            else:
                if run > best[0]: best = (run, (round(x), round(y)))
                run = 0
        if run > best[0]: best = (run, (round(B["x"]), round(B["z"])))
    R["longest_edge"] = (round(best[0]), best[1], "", round(best[0] * WIND / WALK, 1), round(best[0] * WIND / SPRINT, 1))
    # 3) crossing time by route: graph diameter over road+trail
    best = (0, None, None)
    for n in z.nodes:
        D = dijkstra(z, n)
        for m, d in D.items():
            if d > best[0]: best = (d, n, m)
    d, a, b = best
    R["diam"] = (round(d * WIND), z.nodes[a]["name"], z.nodes[b]["name"], round(d * WIND / WALK), round(d * WIND / SPRINT))
    Dp = dijkstra(z, z.portal); pb = Dp.get(z.boss, 0)
    R["portal_boss"] = (round(pb * WIND), round(pb * WIND / WALK), round(pb * WIND / SPRINT))
    R["straight"] = (z.w, round(z.w / WALK), round(z.w / SPRINT))
    # 4) loops: entries per region, routes to boss
    ent = {}
    for r in z.regions:
        outs = set()
        for a, b, k in z.edges:
            ra, rb = z.region_of(z.nodes[a]["x"], z.nodes[a]["z"]), z.region_of(z.nodes[b]["x"], z.nodes[b]["z"])
            if ra is r and rb is not r: outs.add(b)
            if rb is r and ra is not r: outs.add(a)
        ent[r["id"]] = len(outs)
    R["entries"] = ent; R["routes"] = disjoint(z, z.start, z.boss)
    R["p5_ok"] = min(ent.values()) >= 2 and R["routes"] >= 3
    # 5) monsters: distance to roads, totals per region
    roads = [(z.nodes[a], z.nodes[b]) for a, b, k in z.edges if k == "road"]
    dmin = []
    per = defaultdict(int)
    for sp in z.spawns:
        r = z.region_of(sp["x"], sp["z"]); per[r["id"]] += sp["count"]
        if sp["boss"]: continue
        dmin.append((round(min(dist_seg(sp["x"], sp["z"], A["x"], A["z"], B["x"], B["z"]) for A, B in roads)), sp["id"]))
    dmin.sort(); R["road_min"] = dmin[:2]; R["per_region"] = dict(per)
    R["monsters"] = sum(sp["count"] for sp in z.spawns if not sp["boss"])
    R["p6_ok"] = dmin[0][0] >= 30
    # views
    vr = []
    for nid, n in z.nodes.items():
        if n["kind"] != "view": continue
        ey = z.ground_y(n["x"], n["z"]) + n["eye"]
        seen = [z.nodes[m]["name"] for m in z.places if m != nid and los(z, n["x"], n["z"], ey, z.nodes[m]["x"], z.nodes[m]["z"], (btop if z.nodes[m]["kind"] == "beacon" else z.ground_y(z.nodes[m]["x"], z.nodes[m]["z"]) + z.nodes[m]["ht"]))]
        vr.append((n["name"], len(seen)))
    R["views"] = vr
    return R

# ------------------------------------------------------------------ render
def render(z, R, side, fname):
    W, H = 1760, 1200
    mw = 880; sc = mw / max(z.w, z.h); ox, oy = 30 + 70 * sc, 96 + 70 * sc
    def Q(x, zz): return (ox + (x + z.w / 2) * sc + (mw - z.w * sc) / 2, oy + (zz + z.h / 2) * sc + (mw - z.h * sc) / 2)
    E = []
    def add(s): E.append(s)
    def text(x, y, t, size=12, c=INK, a="start", w="normal", it=False, halo=False):
        st = ' font-style="italic"' if it else ""
        hl = ' stroke="#F6EEDC" stroke-width="3" paint-order="stroke"' if halo else ""
        add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="{FONT}" font-size="{size}" fill="{c}" text-anchor="{a}" font-weight="{w}"{st}{hl}>{esc(t)}</text>')
    add(f'<rect width="{W}" height="{H}" fill="#F6EEDC"/>')
    text(30, 40, z.title, 25, z.accent, w="bold"); text(30, 68, z.sub, 14, it=True)
    m = 70 * sc; a = Q(-z.w / 2, -z.h / 2)
    add(f'<rect x="{a[0]-m:.1f}" y="{a[1]-m:.1f}" width="{z.w*sc+2*m:.1f}" height="{z.h*sc+2*m:.1f}" rx="14" fill="none" stroke="{INK}" stroke-opacity=".35" stroke-dasharray="3,6"/>')
    text(a[0] - m + 8, a[1] - m + 14, "70-stud reserve for a future sub-region", 10, "#7a6e5c", it=True)
    add(f'<rect x="{a[0]:.1f}" y="{a[1]:.1f}" width="{z.w*sc:.1f}" height="{z.h*sc:.1f}" rx="10" fill="{z.ground}" stroke="{INK}" stroke-width="2"/>')
    for (lab, cx, cz, rx, rz, hgt, col) in sorted(z.tiers, key=lambda t: t[5]):
        c = Q(cx, cz)
        add(f'<ellipse cx="{c[0]:.1f}" cy="{c[1]:.1f}" rx="{rx*sc:.1f}" ry="{rz*sc:.1f}" fill="{col}" opacity=".5"/>')
        add(f'<ellipse cx="{c[0]:.1f}" cy="{c[1]:.1f}" rx="{rx*sc*.67:.1f}" ry="{rz*sc*.67:.1f}" fill="{col}" opacity=".45"/>')
    for (cx, cz, rx, rz, can) in z.woods:
        c = Q(cx, cz); add(f'<ellipse cx="{c[0]:.1f}" cy="{c[1]:.1f}" rx="{rx*sc:.1f}" ry="{rz*sc:.1f}" fill="#4E7A3E" opacity=".22"/>')
    for r in z.regions:
        c = Q(r["cx"], r["cz"]); dash = "" if r["phase"] == 1 else ' stroke-dasharray="10,6"'
        add(f'<ellipse cx="{c[0]:.1f}" cy="{c[1]:.1f}" rx="{r["rx"]*sc:.1f}" ry="{r["rz"]*sc:.1f}" fill="{r["col"]}" fill-opacity=".13" stroke="{r["col"]}" stroke-width="2.5"{dash}/>')
    # grid
    for g in range(-int(z.w / 2) // 100 * 100, int(z.w / 2) + 1, 100):
        x0, y0 = Q(g, z.h / 2); text(x0, y0 + 14, str(g), 9, "#7a6e5c", "middle")
    for g in range(-int(z.h / 2) // 100 * 100, int(z.h / 2) + 1, 100):
        x0, y0 = Q(-z.w / 2, g); text(x0 - 5, y0 + 3, str(g), 9, "#7a6e5c", "end")
    sty = {"road": ("#9C7A45", 6.5, ""), "trail": ("#A88A5C", 2.6, ' stroke-dasharray="7,5"'), "secret": ("#7A5C9E", 2.2, ' stroke-dasharray="2,5"')}
    for a_, b_, k in z.edges:
        A, B = Q(z.nodes[a_]["x"], z.nodes[a_]["z"]), Q(z.nodes[b_]["x"], z.nodes[b_]["z"])
        c, w_, d = sty[k]; add(f'<line x1="{A[0]:.1f}" y1="{A[1]:.1f}" x2="{B[0]:.1f}" y2="{B[1]:.1f}" stroke="{c}" stroke-width="{w_}" stroke-linecap="round"{d}/>')
    for (lab, pts) in z.life:
        P2 = " ".join(f"{Q(x, zz)[0]:.1f},{Q(x, zz)[1]:.1f}" for x, zz in pts)
        add(f'<polyline points="{P2}" fill="none" stroke="#2F7FA0" stroke-width="1.4" stroke-dasharray="1,4" stroke-linecap="round"/>')
        c = Q(*pts[len(pts) // 2]); text(c[0] + 4, c[1] - 4, lab, 8.5, "#2F7FA0", it=True, halo=True)
    for lab, x, zz in z.extra:
        c = Q(x, zz); add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="2.4" fill="#6E8B4E"/>'); text(c[0] + 4, c[1] + 3, lab, 8, "#4f5f3a", halo=True)
    for nm, x, zz in z.blockers:
        c = Q(x, zz); add(f'<rect x="{c[0]-8:.1f}" y="{c[1]-8:.1f}" width="16" height="16" fill="#E9D3C9" stroke="#8A3B2A" stroke-width="2" transform="rotate(45 {c[0]:.1f} {c[1]:.1f})"/>')
        text(c[0] + 12, c[1] + 4, nm, 9.5, "#8A3B2A", w="bold", halo=True)
    for nm, x, zz in z.events:
        c = Q(x, zz); pts = " ".join(f"{c[0]+r*math.cos(math.radians(a2-90)):.1f},{c[1]+r*math.sin(math.radians(a2-90)):.1f}" for i, a2 in enumerate(range(0, 360, 36)) for r in [(13 if i % 2 == 0 else 6)])
        add(f'<polygon points="{pts}" fill="#F2B33D" stroke="#8A5A10" stroke-width="1.2"/>'); text(c[0], c[1] + 24, nm, 9.5, "#8A5A10", "middle", "bold", halo=True)
    for aid, x, zz, r in z.areas:
        c = Q(x, zz); add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="{r*sc:.1f}" fill="none" stroke="{z.accent}" stroke-opacity=".6" stroke-dasharray="2,3"/>')
        text(c[0], c[1] + r * sc + 10, aid, 8.5, z.accent, "middle", it=True, halo=True)
    for sp in z.spawns:
        c = Q(sp["x"], sp["z"])
        if sp["boss"]:
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="10" fill="#7A1F1F" stroke="#FFD27A" stroke-width="3"/>'); text(c[0] + 13, c[1] + 4, f'{sp["mon"]} {sp["lv"]}', 10, "#7A1F1F", w="bold", halo=True)
        else:
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="5" fill="#B23A3A" stroke="#fff"/>'); text(c[0] + 7, c[1] + 3, f'{sp["mon"]}×{sp["count"]}', 8.5, "#7a2a2a", halo=True)
    for nid, n in z.nodes.items():
        c = Q(n["x"], n["z"]); k = n["kind"]
        if k == "beacon":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="20" fill="#F3D27A" opacity=".6"/><circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="12" fill="#fff" stroke="{INK}" stroke-width="2"/>'); text(c[0], c[1] + 32, n["name"], 12.5, INK, "middle", "bold", halo=True)
        elif k == "view":
            add(f'<polygon points="{c[0]},{c[1]-10} {c[0]+9},{c[1]+6} {c[0]-9},{c[1]+6}" fill="#fff" stroke="{INK}" stroke-width="2"/>'); text(c[0], c[1] + 19, n["name"], 10.5, INK, "middle", "bold", halo=True)
        elif k == "ws":
            add(f'<polygon points="{c[0]},{c[1]-9} {c[0]+7},{c[1]} {c[0]},{c[1]+9} {c[0]-7},{c[1]}" fill="#4FC3C7" stroke="{INK}" stroke-width="1.5"/>'); text(c[0] + 10, c[1] + 4, n["name"], 10, INK, w="bold", halo=True)
        elif k == "secret":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="7" fill="#B79BD8" stroke="#5B3F80" stroke-width="2"/>'); text(c[0], c[1] - 11, n["name"], 10, "#5B3F80", "middle", "bold", halo=True)
        elif k == "camp":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="8" fill="#E0A82E" stroke="{INK}" stroke-width="1.5"/>'); text(c[0], c[1] + 20, n["name"], 10.5, INK, "middle", "bold", halo=True)
        elif k == "portal":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="11" fill="#fff" stroke="{z.accent}" stroke-width="4"/>'); text(c[0], c[1] + 24, n["name"], 11, z.accent, "middle", "bold", halo=True)
        elif k in ("bend",):
            pass
        elif k == "spot":
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="3.6" fill="#fff" stroke="{INK}" stroke-width="1.2"/>'); text(c[0] + 6, c[1] + 3, n["name"], 8.8, "#5a4e3c", it=True, halo=True)
        else:
            add(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="6" fill="#fff" stroke="{INK}" stroke-width="1.5"/>'); text(c[0], c[1] - 10, n["name"], 10, INK, "middle", halo=True)
    for r in z.regions:
        c = Q(*r.get("lab", (r["cx"], r["cz"] - r["rz"] * .78)))
        text(c[0], c[1], f'{r["id"]} · {r["name"]} · lv {r["lv"]}', 12.5, r["col"], "middle", "bold", halo=True)
    cx_, cy_ = Q(z.w / 2, -z.h / 2); cx_ -= 26; cy_ += 30
    add(f'<polygon points="{cx_},{cy_-16} {cx_+6},{cy_} {cx_-6},{cy_}" fill="{INK}"/>'); text(cx_, cy_ + 14, "N", 12, INK, "middle", "bold")
    # side panel
    px = 1090; add(f'<rect x="{px-14}" y="96" width="680" height="1080" rx="8" fill="#fff" stroke="{z.accent}" stroke-width="2" opacity=".96"/>')
    y = 120
    text(px, y, "Sub-regions (Waystone · magnet · mood):", 13.5, z.accent, w="bold"); y += 19
    for r in z.regions:
        ph = "phase 1" if r["phase"] == 1 else "phase 2"
        text(px, y, f'{r["id"]} {r["name"]} · lv {r["lv"]} · {ph}', 11.5, r["col"], w="bold"); y += 15
        text(px + 14, y, f'{r["ws"]} · {r["magnet"]} · {r["mood"]}', 10.5); y += 17
    y += 4
    for line in side:
        b = line.startswith("■")
        text(px, y, line.lstrip("■ "), 13 if b else 11.2, z.accent if b else INK, w="bold" if b else "normal"); y += 19 if b else 15.5
    y += 6; text(px, y, "Paper check (reviewer §6 list + §5 fixes):", 13.5, z.accent, w="bold"); y += 18
    ok = lambda v: "✔" if v else "✖"
    wp = R["worst"]
    lines = [f"{ok(R['p1_ok'])} Beacon seen from {R['beacon_pct']}% of 20 points; ≥2 places from {R['two_places_pct']}%; worst ({wp['p'][0]},{wp['p'][1]}): beacon {'yes' if wp['beacon'] else 'no'}, {wp['n']} places",
             f"{ok(15 <= R['places'] <= 20)} {R['places']} places (+ small spots) · longest empty run on a route {R['longest_edge'][0]} st = {R['longest_edge'][3]} s walk / {R['longest_edge'][4]} s sprint",
             f"✔ Across by route: {R['diam'][0]} st, {R['diam'][3]} s walk / {R['diam'][4]} s sprint ({R['diam'][1]} → {R['diam'][2]})",
             f"   straight across {R['straight'][0]} st = {R['straight'][1]} s / {R['straight'][2]} s · portal → boss {R['portal_boss'][0]} st = {R['portal_boss'][1]} s / {R['portal_boss'][2]} s",
             f"{ok(R['p5_ok'])} Entries per sub-region: " + ", ".join(f"{k} {v}" for k, v in R['entries'].items()) + f" · routes to boss: {R['routes']}",
             f"{ok(R['p6_ok'])} {R['monsters']} monsters; nearest to a road: " + ", ".join(f"{s} {d} st" for d, s in R['road_min']) + " (min 30)",
             "   per sub-region: " + ", ".join(f"{k} {v}" for k, v in sorted(R['per_region'].items())),
             "✔ Viewpoints: " + ", ".join(f"{n} sees {c}" for n, c in R['views'])]
    for l in lines: text(px, y, l, 10.6); y += 16
    text(30, H - 12, "Legend: ═ road · ╌ trail · ··· secret · ◆ Waystone · ▲ viewpoint · gold ring = beacon · orange = camp/magnet · ★ zone event · red = spawn (monster × count) · ringed = boss/elite · red diamond = in-world closure · blue dots = life routes · green blobs = woods (block sight past 60 studs) · solid region = phase 1, dashed = phase 2 · grid 100 studs, −Z north.", 10.5, it=True)
    open(os.path.join(OUT, fname + ".svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">' + "".join(E) + "</svg>")

ZONES = []
# ================================================================== MEADOW 800 x 800
m = Zone("meadow", "N · MEADOW FIELDS — “the golden bowl”, big  (Place 139481899045341 · lv 1–5)",
         "800 × 800 · 5 sub-regions · beacon: windmill on the ridge (top y ≈ 120) · 3 routes from the crossroads meet at the mill", 800, 800, "#9A7417", "#F3E6BC",
         ("Windmill (beacon)", 60, -250, 50 + 70))
m.tier("bowl", -40, 60, 190, 150, -8, "#E9D9A0"); m.tier("west hills", -290, -60, 110, 260, 28, "#D9C79A")
m.tier("mill ridge", 60, -270, 270, 100, 50, "#D3C08F"); m.tier("farm rise", 240, 150, 130, 120, 6, "#EADBA8")
m.wood(-330, 230, 60, 90, 26); m.wood(330, -40, 50, 110, 30); m.wood(-200, -300, 70, 50, 30); m.wood(120, 330, 70, 40, 24)
REG = [("A", "Portal Green", 0, 290, 150, 100, "1–2", "#C08A1A", 1, "ws_meadow", "Crossroads + peddler cart", "sunny lawn, flowers"),
       ("B", "Slime Bowl", -40, 60, 190, 140, "2–3", "#4E9A3A", 1, "ws_bowl", "Slime Surge event", "green lowland, stream, reeds"),
       ("C", "Brookfarm", 240, 140, 140, 150, "1–3", "#C0662A", 1, "ws_farm", "Farmer Wil (npc_farmer_wil)", "golden fields, orchard"),
       ("D", "Mill Ridge", 60, -250, 230, 110, "4–5", "#8A6A2A", 2, "ws_mill", "Miller + Slime King", "windy ridge, big view"),
       ("E", "West Hills", -280, -80, 110, 230, "3–5", "#3F7E8A", 2, "ws_hills", "Woodcutter's camp", "cool hills, waterfall, oak")]
for r in REG: m.region(*r)
N = m.node
N("portal", "Portal → Greenhaven", 0, 365, "portal"); N("ws_meadow", "ws_meadow", 45, 330, "ws")
N("cross", "Crossroads signpost", 0, 260, ht=10); N("peddler", "Peddler's cart", -70, 300, "camp", ht=12); N("stones", "Old stone circle", 110, 300, ht=10)
N("b1", "", 30, 180, "bend"); N("bridge", "Stone bridge", -170, 170, ht=12); N("bowl", "Slime bowl", -40, 60, ht=10); N("ws_bowl", "ws_bowl", 40, 110, "ws")
N("ruin", "Sunken ruinlet", 70, 20, ht=14); N("pond", "Reed pond", -150, 0, ht=8)
N("farm", "Brookfarm barn", 250, 150, "camp", ht=24); N("ws_farm", "ws_farm", 190, 210, "ws"); N("orchard", "Old orchard", 310, 250, ht=16)
N("wheat", "Wheat sea", 220, -60, ht=8); N("b2", "", 20, -90, "bend")
N("mill", "Windmill (beacon)", 60, -250, "beacon"); N("ws_mill", "ws_mill", 0, -215, "ws"); N("miller", "Miller's yard", 110, -220, "camp", ht=14)
N("view_mill", "Mill lookout", 230, -260, "view", eye=12); N("king", "Slime King hollow", -110, -80, ht=12)
N("falls", "Waterfall terrace", -300, 70, ht=34); N("wood", "Woodcutter's camp", -250, -40, "camp", ht=14); N("ws_hills", "ws_hills", -215, -90, "ws")
N("oak", "Hero oak", -300, -230, ht=48); N("view_oak", "Oak crest lookout", -190, -180, "view", eye=12)
N("grotto", "Grotto (chest)", -350, 80, "secret"); N("hole", "Rabbit hole", -335, -270, "secret"); N("rk", "Rabbit Kingdom (hidden pocket)", -355, -335, "secret")
N("chest", "Ridge chest", 300, -320, "secret")
m.path("road", "portal", "cross", "b1", "bowl", "b2", "mill")
m.path("trail", "ws_meadow", "cross"); m.path("trail", "cross", "peddler"); m.path("trail", "cross", "stones", "farm"); m.path("trail", "peddler", "bridge")
m.path("trail", "bridge", "bowl"); m.path("trail", "bridge", "falls", "wood", "oak", "mill"); m.path("trail", "bridge", "pond", "bowl")
m.path("trail", "ws_bowl", "b1"); m.path("trail", "bowl", "ruin", "wheat"); m.path("trail", "farm", "ws_farm"); m.path("trail", "farm", "orchard")
m.path("trail", "farm", "wheat", "miller", "mill"); m.path("trail", "mill", "ws_mill"); m.path("trail", "miller", "view_mill")
m.path("trail", "oak", "view_oak", "king", "bowl"); m.path("trail", "wood", "ws_hills"); m.path("trail", "wood", "pond")
m.path("secret", "falls", "grotto"); m.path("secret", "oak", "hole", "rk"); m.path("secret", "view_mill", "chest")
S = m.spawn
S("Spawn_Slime_Green", "slime", 80, 250, 5); S("Spawn_Slime_West", "slime", -100, 90, 5); S("Spawn_Slime_East", "slime", 40, 50, 5); S("Spawn_Slime_North", "slime", -60, -10, 5)
S("Spawn_Slime_Field", "slime", 170, 90, 5)
S("Spawn_Rabbit_Green", "rabbit", -80, 220, 3); S("Spawn_Rabbit_South", "rabbit", 300, 190, 3); S("Spawn_Rabbit_North", "rabbit", 300, 60, 3); S("Spawn_Rabbit_Orchard", "rabbit", 260, 300, 3)
S("Spawn_Wolf_Ridge", "wolf", 170, -170, 3); S("Spawn_Wolf_Fence", "wolf", 320, 20, 3); S("Spawn_Wolf_Hills", "wolf", -300, -110, 3); S("Spawn_Wolf_Falls", "wolf", -330, 10, 3)
S("Spawn_SlimeKing", "Slime King", -115, -70, 1, "lv 5 · 300 s", True)
m.areas += [("area_meadow", -40, 60, 120), ("area_farm_fields", 260, 230, 55), ("area_mill", 60, -250, 50)]
m.events += [("Slime Surge (bowl)", -20, 20), ("Wolves raid the mill", 140, -200)]
m.blockers += [("Washed-out mill bridge", 20, -150), ("Flooded ford (West Hills)", -230, 120)]
m.life += [("deer + butterflies", [(-180, 260), (-120, 330), (-20, 340)]), ("farm cart route", [(250, 150), (200, 60), (130, -60), (110, -220)]), ("white rabbit (night)", [(-260, -170), (-300, -230), (-335, -270)])]
m.extra += [("herbs", -200, 120), ("herbs", -60, 150), ("haystacks", 290, 110), ("scarecrow", 200, 250), ("beehives", 330, 200), ("well", 180, 300), ("carrots", -250, -200), ("carrots", -300, -160),
            ("rabbit tracks", -280, -200), ("bench", -10, 330), ("fishing jetty", -170, -20), ("ruined wall", 120, 60), ("flowers", 60, 300), ("sheep", 150, 180)]
m.boss = "mill"; m.portal = "portal"; m.start = "cross"
ZONES.append((m, [
    "■ Shape: the golden bowl, scaled ×1.5; same reading as v2.",
    "Heights: bowl y −8 · farm rise +6 · west hills +28 · mill ridge +50.",
    "Main road bends twice (portal → crossroads → bowl rim → mill).",
    "3 routes from the crossroads meet at the mill: W falls/oak, centre bowl, E farm/wheat.",
    "■ Phase 1 = A + B + C (lv 1–3). Phase 2 = D + E (lv 3–5).",
    "Closures in-world: washed-out mill bridge (Miller waves from the far",
    "side, quest hook), flooded ford to the West Hills. Mill stays visible.",
    "■ Edges: hedgerows + stone walls S, forest line E (Whispering",
    "Forest backdrop), cliffs + falls W, ridge back-slope N.",
    "■ Secrets: waterfall grotto · Rabbit Kingdom (hero oak → hole →",
    "hidden pocket, white rabbit at night) · ridge chest.",
    "■ Monsters ×2: slimes 5 pts × 5, rabbits 4 × 3, wolves 4 × 3 (ridge,",
    "hills), Slime King elite lv 5 (RespawnTime 300). E: Wil at the barn.",
]))

# ================================================================== FOREST 1100 x 1100
f = Zone("forest", "E · WHISPERING FOREST — “ring around the Heartwood”, big  (Place 119046862395163 · lv 4–10 · deep 16–20)",
         "1100 × 1100 · 6 sub-regions · beacon: Heartwood (top y ≈ 190) · wide ring road around it · light edge → dark depth → Blight → Guardian", 1100, 1100, "#2F6B3F", "#D3E2CC",
         ("Heartwood (beacon)", 0, 0, 12 + 180))
f.tier("ravine", -330, -150, 90, 260, -22, "#B9C9B4"); f.tier("Heartwood mound", 0, 0, 100, 100, 12, "#C6DABA")
f.tier("blight cliffs", 330, -120, 120, 130, 55, "#C4BCC9"); f.tier("Guardian rise", 0, -420, 150, 90, 18, "#C2D3B5"); f.tier("boar hollows", 60, 330, 160, 110, -6, "#C9D8BE")
for (cx, cz, rx, rz) in [(-200, 420, 90, 60), (-420, 100, 70, 150), (180, 200, 80, 60), (-150, -60, 60, 80), (160, -200, 70, 60), (420, 260, 80, 140), (-60, -280, 80, 40), (300, 420, 90, 50), (-380, -420, 80, 60)]:
    f.wood(cx, cz, rx, rz, 38)
REG = [("A", "Sunlit Glades", -340, 360, 190, 160, "4–6", "#6FA83A", 1, "ws_forest", "Kael's camp", "light, birch, deer"),
       ("B", "Boar Hollows", 80, 340, 200, 130, "6–9", "#8A7A3A", 1, "ws_hollows", "Forager's hut + mushroom grove", "warm dusk, mushrooms"),
       ("C", "Heartwood Ring", 0, 0, 220, 200, "8–10", "#2F8F5F", 1, "ws_heartwood", "Heartwood shrine (druid)", "green-gold glow"),
       ("D", "Mossy Ravine", -330, -130, 150, 260, "10–12", "#3F7E8A", 2, "ws_ravine", "Moss Golem + spring shrine", "mist, ferns, stream"),
       ("E", "The Blight", 390, -80, 140, 240, "16–18", "#7B5C9A", 2, "ws_forest_east (border)", "Blight Surge event", "violet-grey grass, dead trees"),
       ("F", "Guardian's Reach", 0, -400, 240, 130, "18–20", "#9A3A3A", 2, "ws_glade", "Forest Guardian (world)", "ancient roots, fireflies")]
for r in REG: f.region(*r)
f.regions[3]["lab"] = (-330, 115)
N = f.node
N("portal", "Portal → Greenhaven", -470, 470, "portal"); N("camp", "Kael's camp", -380, 400, "camp", ht=16); N("ws_forest", "ws_forest", -440, 380, "ws")
N("deer", "Deer meadow", -260, 470, "spot", ht=8); N("blind", "Hunter's blind", -470, 250, "view", eye=14, ht=16); N("oldbridge", "Old stone bridge", -230, 290, "spot", ht=12)
N("rSW", "", -170, 150, "bend"); N("rS", "", 0, 210, "bend"); N("rSE", "", 170, 140, "bend"); N("rE", "", 220, -20, "bend"); N("rNE", "", 150, -170, "bend"); N("rN", "", 0, -220, "bend"); N("rNW", "", -160, -150, "bend"); N("rW", "", -220, 10, "bend")
N("lowland", "Boar lowland", 60, 340, ht=10); N("hut", "Forager's hut", 160, 420, "camp", ht=14); N("ws_hollows", "ws_hollows", 0, 400, "ws"); N("mush", "Glow-mushroom grove", 280, 360, ht=20)
N("ward_s", "ward_south", -60, 300, ht=12)
N("heart", "Heartwood (beacon)", 0, 0, "beacon"); N("ws_heart", "ws_heartwood", 70, 60, "ws"); N("shrine_h", "Heartwood shrine", -50, 70, "camp", ht=14)
N("dell", "Moss dell", -300, -40, ht=12); N("ravine", "Ravine stream", -330, -170, "spot", ht=10); N("rootbridge", "Root bridge (tier 2)", -200, -90, "view", eye=36, ht=20); N("ws_ravine", "ws_ravine", -260, 60, "ws")
N("hollow", "Fern cave", -330, -330, "spot", ht=24); N("ghollow", "Golem Hollow (dead end, lv 18 sign)", -210, -440, ht=24)
f.path("trail", "ws_glade", "ghollow"); N("spring", "Spring shrine", -420, -230, "secret")
N("blight", "Blight grove", 330, 60, ht=24); N("ward_e", "ward_east", 250, -40, ht=14); N("ws_east", "ws_forest_east", 240, 25, "ws"); N("cliff", "Blight cliff lookout", 330, -140, "view", eye=16, ht=24); N("deadring", "Dead-tree circle", 420, -250, "spot", ht=20)
N("glade", "Guardian Glade", 0, -430, ht=30); N("ws_glade", "ws_glade", -90, -330, "ws"); N("ward_n", "ward_north", 150, -300, ht=12)
N("gapS", "root wall · S gap", 0, -350); N("gapE", "root wall · E gap", 100, -400); N("gapW", "root wall · W gap", -110, -410)
f.path("road", "portal", "camp", "oldbridge", "rSW", "rS", "rSE", "rE", "rNE", "rN", "rNW", "rW", "rSW")
f.path("road", "rN", "gapS", "glade"); f.path("trail", "heart", "rS"); f.path("trail", "heart", "rN"); f.path("trail", "heart", "rW"); f.path("trail", "heart", "rE")
f.path("trail", "ws_forest", "camp"); f.path("trail", "camp", "deer", "lowland"); f.path("trail", "camp", "blind"); f.path("trail", "blind", "ws_ravine")
f.path("trail", "oldbridge", "ward_s", "lowland", "hut", "mush"); f.path("trail", "lowland", "ws_hollows"); f.path("trail", "rS", "ward_s"); f.path("trail", "mush", "rSE")
f.path("trail", "heart", "ws_heart"); f.path("trail", "heart", "shrine_h")
f.path("trail", "rW", "ws_ravine", "dell", "ravine", "hollow", "gapW", "glade"); f.path("trail", "rW", "rootbridge", "ravine")
f.path("trail", "rE", "ws_east", "blight", "ward_e", "cliff", "deadring"); f.path("trail", "cliff", "rNE"); f.path("trail", "cliff", "ward_n", "gapE", "glade"); f.path("trail", "rNE", "ward_n")
f.path("trail", "rNW", "ws_glade", "gapW")
f.path("secret", "ravine", "spring", "hollow")
S = f.spawn
S("Spawn_Wolf_Edge", "wolf", -290, 410, 3, "Lmin 4"); S("Spawn_Wolf_Clearing", "wolf", -440, 310, 3, "Lmin 4"); S("Spawn_Wolf_South", "wolf", -320, 230, 3, "Lmin 4"); S("Spawn_Wolf_Deer", "wolf", -180, 470, 3, "Lmin 4")
S("Spawn_Boar_West", "boar", -20, 360, 3); S("Spawn_Boar_Hollow", "boar", 100, 280, 3); S("Spawn_Boar_East", "boar", 210, 300, 3); S("Spawn_Boar_Hut", "boar", 110, 470, 3)
S("Spawn_Boar_Ring", "boar", -70, 95, 3, "Lmin 8"); S("Spawn_Boar_RingE", "boar", 110, -100, 3, "Lmin 8")
S("Spawn_Stalker_A", "ravine_stalker", -380, -90, 3); S("Spawn_Stalker_B", "ravine_stalker", -280, -230, 3)
S("Spawn_Thornling_A", "thornling", 400, 40, 3); S("Spawn_Thornling_B", "thornling", 300, 130, 3); S("Spawn_Thornling_Ward", "thornling", 290, -70, 3); S("Spawn_Thornling_Cliff", "thornling", 400, -180, 3); S("Spawn_Thornling_Ring", "thornling", 450, -300, 3)
S("Spawn_Boar_RingNE", "boar", 120, 70, 3, "Lmin 8"); S("Spawn_Boar_RingW", "boar", -110, -70, 3, "Lmin 8"); S("Spawn_Stalker_C", "ravine_stalker", -410, -300, 3); S("Spawn_Brute_E", "blight_brute", 170, -440, 2); S("Spawn_Brute_W", "blight_brute", -130, -520, 2)
S("Spawn_MossGolem", "Moss Golem", -300, -10, 1, "lv 12", True); S("Spawn_Golem", "Heartbound Golem", -225, -455, 1, "lv 18", True); S("Spawn_ForestGuardian", "Forest Guardian", 0, -445, 1, "lv 20 world", True)
f.areas += [("area_forest_edge", -340, 360, 90), ("area_forest_deep", -300, -40, 60), ("area_heartwood", 0, 0, 50), ("area_ward_north", 150, -300, 20), ("area_ward_east", 250, -40, 22), ("area_ward_south", -60, 300, 20), ("GuardianGlade", 0, -430, 60)]
f.events += [("Blight Surge", 360, 20), ("Heartwood Bloom", 40, -40)]
f.blockers += [("Collapsed root bridge", -230, -40), ("Thorn wall + lv 16 sign", 225, 95), ("Root wall (opens after 3 wards)", -40, -300)]
f.life += [("deer herd", [(-260, 470), (-200, 520), (-120, 500)]), ("patrol: Kael's ranger", [(-380, 400), (-230, 290), (-170, 150), (0, 210), (60, 340)]), ("traveller to the shrine", [(-170, 150), (-50, 70)])]
f.extra += [("oak node", -150, 380), ("oak node", -250, 200), ("oak node", 20, 280), ("oak node", 200, 240), ("oak node", -120, -20), ("oak node", 120, 80), ("oak node", -60, -160), ("oak node", 230, 400), ("oak node", -400, 200), ("oak node", -350, 40),
            ("herbs", -120, 460), ("mushrooms", 250, 420), ("fallen log", -100, 260), ("fireflies", -40, -380), ("standing stones", 120, 200), ("blight sign lv 16+", 250, 60), ("blight sign lv 16+", 230, -120), ("bird nests", -420, 0)]
N("ranger", "Ranger post", 95, 190, "camp", ht=14); N("trunk", "Fallen-giant arch", -95, -200, "spot", ht=22); N("owl", "Owl tree", 80, -215, "spot", ht=40); N("birdcliff", "Bird cliff", -370, 165, "spot", ht=26); N("charcoal", "Charcoal clearing", -85, 185, "spot", ht=10)
f.path("trail", "rSW", "charcoal", "rS")
f.path("trail", "rS", "ranger", "rSE"); f.path("trail", "rNW", "trunk", "rN"); f.path("trail", "rN", "owl", "rNE"); f.path("trail", "blind", "birdcliff", "ws_ravine")
f.extra += [("lantern stones", 0, -115), ("lantern stones", 115, -5), ("lantern stones", -115, 5), ("lantern stones", 0, 110), ("root steps", -110, -270), ("blight sign", 170, -150),
            ("thorn bramble", 200, -255), ("hollow log", -200, -400), ("glow moss", 330, -10), ("bramble", 210, -20)]
f.boss = "glade"; f.portal = "portal"; f.start = "camp"
ZONES.append((f, [
    "■ Shape: a wide ring road (r ≈ 200) around the Heartwood, spokes in;",
    "the road from the portal bends past Kael's camp and the old bridge.",
    "■ Two stages: A–C lv 4–10 (phase 1), D lv 10–12, E–F deep 16–20.",
    "Portal sign + PlaceConfig: “4–10 · deep 16–20”. Blight border",
    "visible: violet-grey grass, dead trees, lv 16+ signs on every trail.",
    "Boar → mushroom trail runs 95+ studs from the nearest thornling.",
    "■ 3 routes to the Guardian: road via ring N + S gap · Blight cliff +",
    "ward_north + E gap · ws_glade + W gap (+ phase 2: ravine + fern cave).",
    "■ B rules: Moss Golem lv 12 in the dell (W, flat r 14), outside the",
    "Blight, 610+ studs from thornlings, 113+ from boars, 330+ from wolves.",
    "Heartbound Golem: dead-end hollow in F (−225,−455). Brutes 40+ outside the arena.",
    "■ Closures: collapsed root bridge (ravine), thorn wall at the Blight",
    "border, root wall at the Glade (opens after 3 wards: E's finale).",
    "■ Edges: old-growth thicket + giant trunks S/W, ravine cliffs NW,",
    "Blight bog E, rock wall + mountains behind the Glade N.",
    "■ Phase 1 = A B C F + ravine dell (Moss Golem, quest 8); phase 2 = ravine floor + Blight.",
]))

# ================================================================== IRON HILLS 1000 x 1100
h = Zone("ironhills", "W · IRON HILLS — “climb in three tiers”, big  (Place 122570930330717 · lv 7–13)",
         "1000 × 1100 + caves · 6 sub-regions · beacon: Iron Spire (top y ≈ 290) · up outside on the serpentine, down inside the caves", 1000, 1100, "#3E5A8C", "#DDE3EA",
         ("Iron Spire (beacon)", 0, -280, 130 + 160))
h.tier("tier 1 river + pines", -40, 330, 440, 170, 8, "#D2DACB"); h.tier("tier 2 west ledges", -280, 20, 170, 150, 55, "#C9CDD3"); h.tier("tier 2 east ledges", 250, 30, 200, 160, 55, "#C9CDD3")
h.tier("tier 3 snow", 0, -320, 420, 170, 130, "#E9EEF5")
for (cx, cz, rx, rz) in [(-280, 380, 120, 70), (100, 450, 70, 40), (-420, 250, 50, 70), (330, 320, 60, 40)]:
    h.wood(cx, cz, rx, rz, 30)
REG = [("A", "Greta's Camp & River", 250, 380, 190, 130, "7–8", "#B0743A", 1, "ws_cave", "Greta's camp + lift", "warm camp smoke, river"),
       ("B", "Pine Vale", -280, 370, 190, 130, "8–9", "#4E7A3E", 2, "ws_pines", "Trapper's lodge", "dark pines, mist"),
       ("C", "Ore Ledges & Watchtower", 260, 20, 200, 170, "9–11", "#8A7E6A", 1, "ws_watchtower", "Scout Brann (npc_scout_brann)", "rust-red rock, ore glints"),
       ("D", "Gorge & West Ledges", -270, 10, 180, 160, "9–11", "#5A6A8A", 2, "ws_gorge", "Rope bridge + mana grotto", "cold blue rock, frozen falls"),
       ("E", "Iron Caves", -20, 120, 150, 210, "8–12", "#6A4E7A", 1, "(cave: ws_cave)", "Ancient Spider nest", "dark, crystal glow"),
       ("F", "Snowy Pass & Spire", 0, -330, 300, 150, "11–13", "#6A8AB0", 2, "ws_pass", "Pass outpost + avalanche event", "snow, wind, best view")]
for r in REG: h.region(*r)
h.regions[2]["lab"] = (330, -175)
N = h.node
N("portal", "Portal → Greenhaven", 440, 490, "portal"); N("camp", "Greta's camp + lift", 300, 400, "camp", ht=26); N("ws_cave", "ws_cave", 360, 350, "ws")
N("river", "Mountain river", 80, 440, ht=10); N("mine", "Old mine cart rails", 160, 300, "spot", ht=14); N("cave_low", "Cave · lower entrance", 40, 270, ht=20)
N("ford", "Pine Vale ford", -150, 430, ht=10); N("lodge", "Trapper's lodge", -300, 360, "camp", ht=16); N("ws_pines", "ws_pines", -380, 420, "ws"); N("falls", "Frozen waterfall", -400, 150, ht=44)
N("s1", "", 380, 220, "bend"); N("s2", "", 200, 140, "bend"); N("ledges", "Ore ledges", 320, 40, ht=16); N("tower", "Old watchtower (Brann)", 330, -40, "view", ht=38, eye=36)
N("ws_tower", "ws_watchtower", 280, -90, "ws"); N("lifttop", "Lift top station", 230, 160, ht=20)
N("rope", "Rope bridge over the gorge", -40, -40, ht=22); N("gorge", "Gorge floor", -30, 60, "spot", ht=12); N("cave_mid", "Cave · middle exit", -220, -60, ht=18); N("ws_gorge", "ws_gorge", -300, 60, "ws")
N("icestep", "Ice-step climb", -230, -200, "spot", ht=20); N("grotto", "Mana grotto", -450, 110, "secret")
N("s3", "", 150, -170, "bend"); N("spire", "Iron Spire (beacon)", 0, -280, "beacon"); N("pass", "Snowy pass lookout", 220, -330, "view", eye=14); N("ws_pass", "ws_pass", 120, -300, "ws")
N("outpost", "Pass outpost", 300, -420, "camp", ht=16); N("lake", "Frozen lake", -150, -400, ht=8); N("nest", "Ancient Spider nest", -300, -300, ht=26)
N("tunnel", "Crystal tunnels (cave)", -110, 140, ht=6)
h.path("road", "portal", "camp", "s1", "ledges", "s2", "lifttop"); h.path("road", "ledges", "tower", "s3", "pass", "spire")
h.path("trail", "ws_cave", "camp"); h.path("trail", "camp", "lifttop"); h.path("trail", "camp", "mine", "cave_low"); h.path("trail", "camp", "river", "ford", "lodge", "ws_pines"); h.path("trail", "lodge", "falls")
h.path("trail", "river", "cave_low", "tunnel", "cave_mid"); h.path("trail", "tunnel", "gorge", "rope"); h.path("trail", "falls", "ws_gorge", "cave_mid", "icestep", "nest")
h.path("trail", "ws_tower", "tower"); h.path("trail", "ws_pass", "pass"); h.path("trail", "pass", "outpost"); h.path("trail", "spire", "lake", "nest"); h.path("trail", "gorge", "icestep")
h.path("trail", "ford", "cave_low"); h.path("secret", "falls", "grotto")
S = h.spawn
S("Spawn_Boar_River", "boar", 140, 470, 3, "L 7–9"); S("Spawn_Boar_Rails", "boar", 220, 260, 3, "L 7–9"); S("Spawn_Boar_Bank", "boar", 0, 380, 3, "L 7–9")
S("Spawn_Boar_Pines", "boar", -230, 450, 3, "L 7–9"); S("Spawn_Boar_Lodge", "boar", -380, 300, 3, "L 7–9")
S("Spawn_Goat_East", "goat", 420, 100, 3); S("Spawn_Goat_Ledge", "goat", 230, -40, 3); S("Spawn_Goat_West", "goat", -330, -40, 3); S("Spawn_Goat_Falls", "goat", -380, 40, 3)
S("Spawn_Spider_Tunnel", "spider", -60, 200, 3); S("Spawn_Spider_Alcove", "spider", -150, 60, 3); S("Spawn_Spider_Deep", "spider", -150, 200, 3); S("Spawn_Spider_Mid", "spider", -170, -20, 3)
S("Spawn_FrostWolf_A", "frost wolf", -100, -330, 3); S("Spawn_FrostWolf_B", "frost wolf", 230, -230, 3); S("Spawn_FrostWolf_C", "frost wolf", 40, -430, 3); S("Spawn_FrostWolf_D", "frost wolf", -230, -470, 3)
S("Spawn_Spider_Entrance", "spider", -10, 200, 3)
S("Spawn_AncientSpider", "Ancient Spider", -310, -320, 1, "lv 10", True)
h.areas += [("area_cave_entrance", 40, 270, 25), ("area_cave_depths", -100, 130, 70), ("area_cave_mid", -220, -60, 25), ("area_spider_nest", -300, -310, 35), ("area_pass_lookout", 220, -330, 30)]
h.events += [("Avalanche + frost pack", 120, -400), ("Ore vein rush", 300, 80)]
h.blockers += [("Log jam at the ford", -80, 440), ("Collapsed rope bridge (repair)", -40, -10), ("Rockfall on the serpentine top", 170, -210)]
h.life += [("mountain goats (ambient)", [(420, 160), (460, 40), (430, -100)]), ("ore cart + miner", [(300, 400), (160, 300), (40, 270)]), ("eagles over the gorge", [(-100, 0), (0, 40), (100, -20)])]
h.extra += [("iron ore", 290, 80), ("iron ore", 360, 0), ("iron ore", 200, 40), ("iron ore", 60, 230), ("iron ore", 250, -100), ("silver ore", -240, -120), ("silver ore", -260, -250), ("mana crystal", -430, 120),
            ("mana crystal", -130, 120), ("mana crystal", -200, 20), ("pines", -180, 330), ("cairn", 100, -150), ("snow drifts", -50, -350), ("old banner", 380, -10), ("hot spring", -330, 230)]
N("rest", "Miner's rest", 90, 60, "spot", ht=14); N("toll", "Old toll-gate ruin", 120, -130, "spot", ht=18); N("shaft", "Spider shaft (cave)", -260, -180, ht=6)
N("icecave", "Ice-cave mouth", -380, -470, ht=24); N("cairn", "Summit cairn", 120, -500, ht=16)
h.path("road", "s2", "rest", "rope"); h.path("road", "rope", "toll", "s3"); h.path("trail", "tower", "toll")
h.path("trail", "cave_mid", "shaft", "nest"); h.path("trail", "cave_mid", "nest"); h.path("trail", "tunnel", "shaft"); h.path("trail", "lake", "icecave", "nest"); h.path("trail", "outpost", "cairn", "spire")
h.extra += [("ore chute", 360, 140), ("ice bridge", -160, -120), ("wind-bent pines", 230, -130), ("rail switch", 370, 260), ("snow-buried cart", -260, -440), ("frozen banners", 20, -470)]
h.boss = "nest"; h.portal = "portal"; h.start = "camp"
ZONES.append((h, [
    "■ Shape: 3 tiers — river/pines y +8 (A, B) · ledges y +55 (C, D) · snow",
    "y +130 (F). The serpentine road climbs C → watchtower → pass → Spire;",
    "the caves (E) tie the tiers: 3 entrances (lower, middle, nest).",
    "Lift: bottom at Greta's camp (300,400), top station on the east ledges (230,160).",
    "■ Phase 1 = A + C + E (lv 7–12). Phase 2 = B + D + F.",
    "Closures: log jam at the ford (B), collapsed rope bridge (D, a",
    "carpenter repairs it), rockfall above the serpentine (F).",
    "■ §5 fixes: tier 1 now has 5 boar points (L 7–9); frost wolves ×3",
    "up top; 3rd Waystone at the watchtower with Scout Brann.",
    "■ Ancient Spider (−310,−320) in area_spider_nest, floor flat r 14,",
    "nearest cave spider 270+ studs.",
    "■ Edges: sheer cliffs + scree N/W, glacier backdrop; river gorge S;",
    "foothills E fall away toward Greenhaven (town pillars in view).",
    "■ Secret: mana grotto behind the frozen falls; hot spring (B).",
]))

summary = {}
for z, side in ZONES:
    R = check(z); summary[z.key] = R
    render(z, R, side, f"zone-{z.key}-v3")
    print(z.key, "beacon%", R["beacon_pct"], "2pl%", R["two_places_pct"], "worst", R["worst"], "places", R["places"], "longest", R["longest_edge"])
    print("   diam", R["diam"], "portal-boss", R["portal_boss"], "entries", R["entries"], "routes", R["routes"])
    print("   monsters", R["monsters"], "per", R["per_region"], "road_min", R["road_min"], "views", R["views"])
json.dump(summary, open(os.path.join(OUT, "checklist-v3.json"), "w"), indent=1, default=str)
