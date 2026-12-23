"""Zone plans v4: shared library (terrain grid, trees, v3 checker + stricter checks, top view, JSON).
Session K, 2026-12-23. Paper only. Place-local studs: +X east, y up, north = -Z.
The v3 checker functions (los, dijkstra, disjoint, check) are H's own code, loaded unchanged from zones_v3.py;
only ground_y and in_wood are replaced, so they read the v4 height grid and the real tree crowns."""
import math, random, os, json, zlib, struct, base64, html, subprocess, heapq
from collections import defaultdict
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
V3 = os.path.join(HERE, "..", "..", "25-town", "portal-hub", "v3-zones", "zones_v3.py")
_src = open(V3).read().split("# ------------------------------------------------------------------ render")[0]
_v3 = {}
exec(compile(_src, "zones_v3.py (checker part)", "exec"), _v3)
ZoneV3, los, dijkstra, disjoint, v3_check, dist_seg = (_v3[k] for k in ("Zone", "los", "dijkstra", "disjoint", "check", "dist_seg"))
WALK, SPRINT, WIND = _v3["WALK"], _v3["SPRINT"], _v3["WIND"]
RIDE = 48
STEP = 5
smooth = lambda t: (lambda u: u * u * (3 - 2 * u))(np.clip(t, 0, 1))

# G's nature kit v2 (measured triangles from slice-stats.txt where they exist, crown radius, height)
TREES = dict(OakS=(4, 12, 1258), OakM=(6, 20, 1406), OakL=(8, 30, 1360), BirchS=(3, 13, 1372), BirchM=(4.2, 20, 1372), BirchL=(5.5, 28, 1372),
             FirS=(3, 14, 1258), FirM=(4.2, 24, 1258), FirL=(5.5, 36, 1258),
             OldOakA=(14, 46, 1800), OldOakB=(12, 41, 1700), SnowFirM=(4.5, 24, 1300), SnowFirL=(6, 36, 1300), DeadOak=(9, 32, 900), PineXL=(8, 50, 1500))
TYPES = dict(portal=("#ffffff", "portal"), camp=("#E9A63A", "camp or safe stop"), waystone=("#35B7C4", "Waystone"), view=("#ffffff", "viewpoint"), quest=("#F2D24B", "quest place"),
             ruin=("#B9A88C", "ruin or old work"), secret=("#A77BD6", "secret"), event=("#F07A3C", "mini event"), resource=("#7FC35A", "resource spot"),
             landmark=("#E8E2D0", "landmark"), boss=("#B3202A", "boss or elite"), play=("#6FA8F0", "play spot"))

def poly_sd(X, Z, pts):
    """Signed distance to a polygon, positive inside."""
    d = np.full(X.shape, 1e9); ins = np.zeros(X.shape, bool); n = len(pts)
    for i in range(n):
        (ax, az), (bx, bz) = pts[i], pts[(i + 1) % n]
        dx, dz = bx - ax, bz - az
        t = np.clip(((X - ax) * dx + (Z - az) * dz) / (dx * dx + dz * dz), 0, 1)
        d = np.minimum(d, np.hypot(X - ax - t * dx, Z - az - t * dz))
        if az != bz:
            c = ((az > Z) != (bz > Z)) & (X < (bx - ax) * (Z - az) / (bz - az) + ax); ins ^= c
    return np.where(ins, d, -d)

def catmull(P, step=5.0):
    """Centripetal Catmull-Rom through (x, z, y) points, sampled about every step studs. Returns samples and node index."""
    if len(P) == 2: Q = [P[0], P[1]]
    Q = [tuple(2 * P[0][k] - P[1][k] for k in range(3))] + list(P) + [tuple(2 * P[-1][k] - P[-2][k] for k in range(3))]
    out = []
    for i in range(1, len(Q) - 2):
        p0, p1, p2, p3 = Q[i - 1], Q[i], Q[i + 1], Q[i + 2]
        dd = lambda a, b: max(1e-3, math.hypot(a[0] - b[0], a[1] - b[1]) ** 0.5)
        t0 = 0; t1 = t0 + dd(p0, p1); t2 = t1 + dd(p1, p2); t3 = t2 + dd(p2, p3)
        n = max(2, int(math.hypot(p1[0] - p2[0], p1[1] - p2[1]) / step))
        for j in range(n):
            t = t1 + (t2 - t1) * j / n; r = []
            for k in (0, 1):
                A1 = (t1 - t) / (t1 - t0) * p0[k] + (t - t0) / (t1 - t0) * p1[k]
                A2 = (t2 - t) / (t2 - t1) * p1[k] + (t - t1) / (t2 - t1) * p2[k]
                A3 = (t3 - t) / (t3 - t2) * p2[k] + (t - t2) / (t3 - t2) * p3[k]
                B1 = (t2 - t) / (t2 - t0) * A1 + (t - t0) / (t2 - t0) * A2
                B2 = (t3 - t) / (t3 - t1) * A2 + (t - t1) / (t3 - t1) * A3
                r.append((t2 - t) / (t2 - t1) * B1 + (t - t1) / (t2 - t1) * B2)
            out.append((r[0], r[1], p1[2] + (p2[2] - p1[2]) * j / n, i - 1))
    out.append((P[-1][0], P[-1][1], P[-1][2], len(P) - 2))
    return out

class Zone(ZoneV3):
    def __init__(s, key, title, size, margin, beacon, base, colors, seed=20261223):
        super().__init__(key, title, "", size, size, colors["accent"], "#ddd", beacon)
        s.size, s.margin, s.base, s.colors = size, margin, base, colors
        s.R = random.Random(seed + zlib.crc32(key.encode()))
        s.n = size // STEP + 1
        ax = -size / 2 + np.arange(s.n) * STEP
        s.X, s.Z = np.meshgrid(ax, ax)
        s.polys, s.pads, s.chains, s.water, s.woods4, s.corridors, s.trees, s.items, s.count = [], [], [], [], [], [], [], [], {}
        s.spawn4, s.gates, s.views4, s.edges4, s.ambient, s.solid, s.fx, s.keepouts = [], [], [], {}, [], [], [], []
        s.H = None
    # ---- authoring
    def poly(s, name, y, edge, pts, label=None, rock=True): s.polys.append(dict(name=name, y=y, edge=edge, pts=pts, label=label or name, rock=rock))
    def pad(s, x, z, r, y=None, blend=12): s.pads.append([x, z, r, y, blend])
    def poi(s, nid, name, x, z, typ, do, ht=10, y=None, deck=False, big=False, eye=6, note=None, cave=False):
        kind = {"camp": "camp", "view": "view", "waystone": "ws", "portal": "portal", "secret": "secret", "boss": "boss"}.get(typ, "place" if big else "spot")
        if cave: kind = "cave"
        s.node(nid, name, x, z, kind, ht=ht, eye=eye)
        s.nodes[nid].update(type=typ, do=do, y=y, deck=deck, big=big, note=note, cave=cave)
    def bend(s, nid, x, z, y=None, deck=False, cave=False):
        s.node(nid, "", x, z, "bend"); s.nodes[nid].update(type="bend", do="", y=y, deck=deck, big=False, note=None, cave=cave)
    def way(s, kind, width, surface, *ids, name=None):
        """kind road = riding route (v3 'road'); trail = on foot; secret. surface: ground, root, bridge, cave."""
        s.path(kind, *ids); s.chains.append(dict(kind=kind, width=width, surface=surface, ids=ids, name=name))
    def mob(s, sid, monster, x, z, count, lv, r=12, boss=False, y=None, cave=False, note=None):
        s.spawn(sid, monster, x, z, count, lv, boss)
        s.spawn4.append(dict(id=sid, monster=monster, x=x, z=z, count=count, level=lv, radius=r, elite=boss, y=y, cave=cave, note=note))
    def stream(s, name, pts, width, depth, kind="water", drops=()): s.water.append(dict(name=name, pts=pts, width=width, depth=depth, kind=kind, drops=drops))
    # ---- terrain
    def build(s, rim):
        X, Z = s.X, s.Z
        H = np.full(X.shape, float(s.base))
        H += 1.7 * np.sin(X / 61 + Z / 97) + 1.3 * np.sin(Z / 53 - X / 131) + 0.7 * np.sin(X / 23 + 1.3) * np.sin(Z / 29)
        for p in s.polys:
            w = smooth(poly_sd(X, Z, p["pts"]) / p["edge"] + 0.5)
            keep = 0.25 * (H - s.base) if abs(p["y"] - s.base) > 3 else 0
            H = H * (1 - w) + (p["y"] + np.clip(keep, -2, 2)) * w
        half = s.size / 2
        for side, rise in rim.items():                                         # outer rim: the natural edge of the zone
            d = {"N": Z + half, "S": half - Z, "W": X + half, "E": half - X}[side]
            H = H + rise * smooth((s.margin - d) / (s.margin * 0.8))
        s.H = H
        for p in s.pads:
            if p[3] is None: p[3] = round(float(s.ground_y(p[0], p[1])), 1)
            d = np.hypot(X - p[0], Z - p[1]); w = 1 - smooth((d - p[2]) / p[4]); H = H * (1 - w) + p[3] * w; s.H = H
        for nid, n in s.nodes.items():
            if n["y"] is None: n["y"] = round(float(s.ground_y(n["x"], n["z"])), 1)
        for c in s.chains:
            c["pts"] = catmull([(s.nodes[i]["x"], s.nodes[i]["z"], s.nodes[i]["y"]) for i in c["ids"]])
        bd = np.full(X.shape, 1e9); by = np.zeros(X.shape); bw = np.zeros(X.shape)
        for c in s.chains:
            if c["surface"] in ("root", "bridge", "cave", "stair"): continue
            hw = c["width"] / 2
            for (ax, az, ay, _), (bx, bz, bby, _) in zip(c["pts"], c["pts"][1:]):
                i0, i1 = int((min(ax, bx) - 60 + half) / STEP), int((max(ax, bx) + 60 + half) / STEP) + 1
                j0, j1 = int((min(az, bz) - 60 + half) / STEP), int((max(az, bz) + 60 + half) / STEP) + 1
                sl = (slice(max(0, j0), max(0, j1)), slice(max(0, i0), max(0, i1)))
                dx, dz = bx - ax, bz - az; L = dx * dx + dz * dz or 1
                t = np.clip(((X[sl] - ax) * dx + (Z[sl] - az) * dz) / L, 0, 1)
                d = np.maximum(0, np.hypot(X[sl] - ax - t * dx, Z[sl] - az - t * dz) - hw)
                m = d < bd[sl]
                bd[sl] = np.where(m, d, bd[sl]); by[sl] = np.where(m, ay + (bby - ay) * t, by[sl])
        sh = 5 + 0.55 * np.abs(by - H)
        w = 1 - smooth((bd - 1.5) / sh); H = np.where(bd < 60, H * (1 - w) + by * w, H)
        s.H = H; s.path_d = bd
        s.wmask = np.zeros(X.shape, int)
        for q in s.water:
            q["y"] = []
            best = np.full(X.shape, 1e9)
            for (ax, az, *_), (bx, bz, *_) in zip(q["pts"], q["pts"][1:]):
                dx, dz = bx - ax, bz - az; t = np.clip(((X - ax) * dx + (Z - az) * dz) / (dx * dx + dz * dz), 0, 1)
                best = np.minimum(best, np.hypot(X - ax - t * dx, Z - az - t * dz))
            w = 1 - smooth((best - q["width"] / 2 + 1) / 5)
            H = H - q["depth"] * w * (s.path_d > 1); s.wmask[best < q["width"] / 2] = 2 if q["kind"] == "metal" else 1
        for q in s.fx:
            if q["kind"] == "pond": s.wmask[np.hypot(X - q["x"], Z - q["z"]) < q["r"]] = 1
        s.H = H
        gz, gx = np.gradient(H, STEP); s.slope = np.degrees(np.arctan(np.hypot(gx, gz)))
        s.canopy = np.zeros(X.shape)
    def grid(s, A, x, z):
        u, v = (x + s.size / 2) / STEP, (z + s.size / 2) / STEP
        i, j = min(max(int(u), 0), s.n - 2), min(max(int(v), 0), s.n - 2); a, b = u - i, v - j
        return float((A[j, i] * (1 - a) + A[j, i + 1] * a) * (1 - b) + (A[j + 1, i] * (1 - a) + A[j + 1, i + 1] * a) * b)
    def near(s, A, x, z):
        return A[min(max(int(round((z + s.size / 2) / STEP)), 0), s.n - 1), min(max(int(round((x + s.size / 2) / STEP)), 0), s.n - 1)]
    def ground_y(s, x, z): return s.grid(s.H, x, z)
    def in_wood(s, x, z): return s.near(s.canopy, x, z)
    # ---- pieces
    def put(s, kit, x, z, y=None, yaw=None, scale=1.0, group="", **kw):
        s.count[kit] = s.count.get(kit, 0) + 1
        it = dict(id=f"{kit}_{s.count[kit]:04d}", kit=kit, pos=[round(x, 1), round(s.ground_y(x, z) if y is None else y, 1), round(z, 1)],
                  yaw=round(s.R.uniform(0, 360)) if yaw is None else round(yaw, 1), scale=round(scale, 2), group=group, **kw)
        s.items.append(it); return it
    def wood(s, group, cx, cz, rx, rz, gap, kits): s.woods4.append(dict(group=group, cx=cx, cz=cz, rx=rx, rz=rz, gap=gap, kits=kits))
    def plant(s):
        """Trees: jittered spacing, never on paths, pads, water, steep ground or in the kept view lines."""
        cell = defaultdict(list); half = s.size / 2 - 8
        for w in s.woods4:
            names = [k for k, n in w["kits"].items() for _ in range(n)]
            tries = int(4.2 * math.pi * w["rx"] * w["rz"] / w["gap"] ** 2)
            for _ in range(tries):
                t, r = s.R.uniform(0, 2 * math.pi), math.sqrt(s.R.random())
                x, z = w["cx"] + w["rx"] * r * math.cos(t), w["cz"] + w["rz"] * r * math.sin(t)
                if abs(x) > half or abs(z) > half: continue
                k = s.R.choice(names); sc = s.R.uniform(0.9, 1.15); c, h, _t = TREES[k]; c *= sc; h *= sc
                if s.near(s.path_d, x, z) < 3 + c * 0.75 or s.near(s.slope, x, z) > 32 or s.near(s.wmask, x, z): continue
                if any(math.hypot(x - p[0], z - p[1]) < p[2] + c * 0.7 for p in s.pads): continue
                if any(math.hypot(x - k_[0], z - k_[1]) < k_[2] + c for k_ in s.keepouts): continue
                if any(dist_seg(x, z, *a, *b) < wd + c for a, b, wd in s.corridors): continue
                g = (int(x // 40), int(z // 40))
                if any(math.hypot(x - q[0], z - q[1]) < (w["gap"] * 0.82 + q[2] * 0) for i in (-1, 0, 1) for j in (-1, 0, 1) for q in cell[(g[0] + i, g[1] + j)]): continue
                cell[g].append((x, z, c)); s.trees.append((x, z, c, h, k)); s.put(k, x, z, scale=sc, group=w["group"])
        for x, z, c, h, k in s.trees: s.crown(x, z, c, h)
    def crown(s, x, z, c, h):
        i0, j0 = int((x + s.size / 2) / STEP), int((z + s.size / 2) / STEP); m = int(c / STEP) + 1
        sl = (slice(max(0, j0 - m), j0 + m + 2), slice(max(0, i0 - m), i0 + m + 2))
        hit = np.hypot(s.X[sl] - x, s.Z[sl] - z) <= c; s.canopy[sl] = np.where(hit, np.maximum(s.canopy[sl], h), s.canopy[sl])
    def cliffs(s, poly_names, mods):
        """Cliff modules along the drop of each named level edge. mods: [(max height, kit, module width)]; face = local -Z = downhill."""
        for p in s.polys:
            if p["name"] not in poly_names: continue
            pts = p["pts"]
            for i in range(len(pts)):
                (ax, az), (bx, bz) = pts[i], pts[(i + 1) % len(pts)]; L = math.hypot(bx - ax, bz - az); t = 0.0
                while t < L - 4:
                    x, z = ax + (bx - ax) * (t + 9) / L, az + (bz - az) * (t + 9) / L
                    if abs(x) > s.size / 2 - s.margin or abs(z) > s.size / 2 - s.margin: t += 18; continue
                    nx, nz = -(bz - az) / L, (bx - ax) / L; e = p["edge"] * 0.6 + 4
                    a, b = s.ground_y(x + nx * e, z + nz * e), s.ground_y(x - nx * e, z - nz * e)
                    if a > b: nx, nz, a, b = -nx, -nz, b, a
                    if b - a < 9 or s.near(s.path_d, x, z) < 7 or s.near(s.wmask, x, z): t += 9; continue
                    mx, kit, wd = next(m for m in mods if b - a <= m[0])
                    x, z = ax + (bx - ax) * min(1, (t + wd / 2) / L), az + (bz - az) * min(1, (t + wd / 2) / L)
                    s.put(kit, x + nx * 2, z + nz * 2, y=a - 2, yaw=math.degrees(math.atan2(-nx, -nz)) + s.R.uniform(-6, 6), scale=s.R.uniform(1.04, 1.16), group="cliff_" + p["name"], drop=round(b - a))
                    t += wd
    def edge_run(s, side, kit, wd):
        """Big modules along one outer edge, just outside the playable line; gaps only where water leaves."""
        h = s.size / 2 - s.margin * 0.55; n = int(s.size / wd)
        for i in range(n):
            q = -s.size / 2 + (i + 0.5) * s.size / n; x, v, yaw = {"N": (q, -h, 180), "S": (q, h, 0), "W": (-h, q, -90), "E": (h, q, 90)}[side]
            if s.near(s.wmask, x, v): continue
            s.put(kit, x, v, yaw=yaw + s.R.uniform(-6, 6), scale=s.R.uniform(1.0, 1.15), group="edge_" + side)
    def scatter(s, group, kits, n, x, z, r, gap=6, smin=0.7, smax=1.3, path=4):
        done = []; k = 0
        for _ in range(n * 40):
            if k >= n: break
            t, q = s.R.uniform(0, 6.283), r * math.sqrt(s.R.random()); px, pz = x + q * math.cos(t), z + q * math.sin(t)
            if abs(px) > s.size / 2 - 10 or abs(pz) > s.size / 2 - 10 or s.near(s.path_d, px, pz) < path or s.near(s.slope, px, pz) > 40: continue
            if any(math.hypot(px - a, pz - b) < gap for a, b in done): continue
            if any(sp["radius"] + 3 > math.hypot(px - sp["x"], pz - sp["z"]) for sp in s.spawn4 if not sp["cave"]): continue
            s.put(s.R.choice(kits), px, pz, scale=s.R.uniform(smin, smax), group=group); done.append((px, pz)); k += 1

# ================================================================== checks
def reg(z, x, zz): return z.region_of(x, zz)["id"]

def checks(z, bosses, wonder, ride_loop, levels):
    """v3 checks first (H's code), then the stricter v4 ones. wonder = list of (name, x, z, y) points."""
    used = {i for a, b, _ in z.edges for i in (a, b)}
    loose = [i for i, n in z.nodes.items() if i not in used]
    full, extra0 = dict(z.nodes), list(z.extra)
    z.extra = extra0 + [(z.nodes[i]["name"], z.nodes[i]["x"], z.nodes[i]["z"]) for i in loose]
    z.places = [p for p in z.places if not z.nodes[p]["cave"]]; pl0 = list(z.places)
    z.nodes = {i: n for i, n in full.items() if i in used}; z.places = [p for p in pl0 if p in used]
    sp0 = z.spawns; cv = {q["id"] for q in z.spawn4 if q["cave"]}; z.spawns = [q for q in sp0 if q["id"] not in cv]   # cave packs are under the roads, not beside them
    R = dict(v3=v3_check(z)); z.spawns = sp0; z.nodes = full; z.places = pl0; z.extra = extra0
    C, fails = {}, []
    def rec(name, ok, value, want, note=None):
        C[name] = dict(ok=bool(ok), value=value, want=want, **({"note": note} if note else {}))
        if not ok: fails.append(name)
    v = R["v3"]
    rec("v3: beacon seen from 20 spread points", v["beacon_pct"] >= 80, f'{v["beacon_pct"]} %', ">= 80 %")
    rec("v3: two or more places seen", v["two_places_pct"] >= 80, f'{v["two_places_pct"]} %', ">= 80 %", f'worst point {v["worst"]["p"]}: {v["worst"]["n"]} places, beacon {"yes" if v["worst"]["beacon"] else "no"}')
    rec("v3: longest empty run on a route", v["longest_edge"][0] <= 160, f'{v["longest_edge"][0]} studs = {v["longest_edge"][3]} s walk', "<= 160 studs (10 s)")
    rec("v3: entries per sub-region", min(v["entries"].values()) >= 2, v["entries"], ">= 2 each")
    rec("v3: monsters away from riding routes", v["road_min"][0][0] >= 30, [f"{b} {a}" for a, b in v["road_min"]], ">= 30 studs")
    # routes to every boss
    rt = {n: disjoint(z, z.start, b) for b, n, _ in bosses}
    rec("routes to each boss (edge-disjoint)", all(rt[n] >= w for _, n, w in bosses), rt, {n: w for _, n, w in bosses})
    # named content: nodes + spawns + events
    con = [(n["x"], n["z"], n["name"]) for n in z.nodes.values() if n["name"]] + [(q["x"], q["z"], q["id"]) for q in z.spawn4]
    surf = [(n["x"], n["z"], n["name"]) for n in z.nodes.values() if n["name"] and not n["cave"]] + [(q["x"], q["z"], q["id"]) for q in z.spawn4 if not q["cave"]]
    gap = (0, "", None); gaps = []
    for c in z.chains:
        last = 0.0; d = 0.0; P = c["pts"]; cc = con if c["surface"] == "cave" else surf
        for a, b in zip(P, P[1:]):
            d += math.hypot(a[0] - b[0], a[1] - b[1])
            if any(abs(b[0] - q[0]) < 45 and abs(b[1] - q[1]) < 45 and math.hypot(b[0] - q[0], b[1] - q[1]) < 45 for q in cc): last = d
            if d - last > 125: gaps.append((round(d - last), round(b[0]), round(b[1])))
            if d - last > gap[0]: gap = (d - last, " > ".join(c["ids"][:2]), (round(b[0]), round(b[1])))
    gs = gap[0] / WALK
    rec("longest walk with nothing named within 45 studs", gs <= 10, f"{gap[0]:.0f} studs = {gs:.1f} s walk, near {gap[2]}", "<= 10 s, so content comes every 10-15 s")
    half = z.size / 2 - z.margin - 5
    m = (np.abs(z.X) < half) & (np.abs(z.Z) < half) & (z.slope < 45)
    for q in z.solid: m &= poly_sd(z.X, z.Z, q) < 0
    D = np.full(z.X.shape, 1e9)
    for x, zz, _ in surf: D = np.minimum(D, np.hypot(z.X - x, z.Z - zz))
    D = np.where(m, D, 0); j, i = np.unravel_index(D.argmax(), D.shape)
    rec("emptiest walkable spot", D.max() <= 120, f"{D.max():.0f} studs from anything named, at ({z.X[j,i]:.0f}, {z.Z[j,i]:.0f})", "<= 120 studs", f"95 % of walkable ground is within {np.percentile(D[m], 95):.0f} studs")
    C["emptiest walkable spot"]["at"] = [float(z.X[j, i]), float(z.Z[j, i])]
    if os.environ.get("K_DIAG"):
        best = {}
        for g_ in sorted(gaps, reverse=True):
            if all(math.hypot(g_[1] - k_[0], g_[2] - k_[1]) > 150 for k_ in best): best[g_[1:]] = g_[0]
        print("GAPS", best); E_ = D.copy(); out_ = []
        for _ in range(14):
            j_, i_ = np.unravel_index(E_.argmax(), E_.shape); out_.append((round(float(E_[j_, i_])), int(z.X[j_, i_]), int(z.Z[j_, i_]))); E_[np.hypot(z.X - z.X[j_, i_], z.Z - z.Z[j_, i_]) < 110] = 0
        print("EMPTY", out_); rn = random.Random(zlib.crc32(z.key.encode())); bb = []
        for i in range(4):
            for j in range(5):
                x = round(-z.w / 2 * .9 + (i + rn.random()) * z.w * .9 / 4); y = round(-z.h / 2 * .9 + (j + rn.random()) * z.h * .9 / 5); e_ = z.ground_y(x, y) + 5
                if not los(z, x, y, e_, *z.beacon[1:]): bb.append((x, y, any(los(z, x, y, e_, a, b, c) for _, a, b, c in wonder)))
        print("NO BEACON (x, z, sees any wonder point)", bb)
    # wonder seen from routes
    tot = seen = 0; blind = 0; run = 0; at = None; per = defaultdict(lambda: [0, 0])
    for c in z.chains:
        if c["surface"] == "cave": continue
        run = 0
        for q in c["pts"][::4]:
            ey = (q[2] if c["surface"] in ("root", "bridge") else z.ground_y(q[0], q[1])) + 5
            ok = any(los(z, q[0], q[1], ey, wx, wz, wy) for _, wx, wz, wy in wonder)
            tot += 1; seen += ok; r = reg(z, q[0], q[1]); per[r][0] += ok; per[r][1] += 1
            run = 0 if ok else run + 20
            if run > blind: blind, at = run, (round(q[0]), round(q[1]))
    rec("wonder seen while on the routes", seen / tot >= 0.6, f"{100*seen/tot:.0f} % of route length", ">= 60 %", "by sub-region: " + ", ".join(f"{k} {100*a/b:.0f} %" for k, (a, b) in sorted(per.items())) + f"; longest stretch without it about {blind} studs near {at}")
    gp = [(x, y) for x in range(int(-half), int(half), 70) for y in range(int(-half), int(half), 70) if z.near(m, x, y)]
    gs_ = sum(any(los(z, x, y, z.ground_y(x, y) + 5, a, b, c) for _, a, b, c in wonder) for x, y in gp)
    rec("wonder seen from all walkable ground", gs_ / len(gp) >= 0.5, f"{100*gs_/len(gp):.0f} % of {len(gp)} grid points, on and off the paths", ">= 50 %")
    p = z.nodes[z.portal]; pv = [n for n, x, zz, y in wonder if los(z, p["x"], p["z"], p["y"] + 5, x, zz, y)]
    rec("wonder seen from the arrival portal", bool(pv), pv or "no", "at least one")
    # slopes, bends, widths
    st = {}
    for kind, lim in (("road", 14), ("trail", 26), ("secret", 35)):
        w = (0, "", None)
        for c in z.chains:
            if c["kind"] != kind or c["surface"] == "stair": continue
            P = c["pts"]; k = 3
            for a, b in zip(P, P[k:]):
                L = math.hypot(a[0] - b[0], a[1] - b[1])
                if L > 6: w = max(w, (math.degrees(math.atan2(abs(a[2] - b[2]), L)), f"{c['ids'][a[3]]} > {c['ids'][min(a[3]+1, len(c['ids'])-1)]}", (round(a[0]), round(a[1]))))
        st[kind] = (w[0] <= lim, f"{w[0]:.0f} deg on {w[1]}", f"<= {lim} deg")
    rec("steepest riding route", *st["road"]); rec("steepest foot trail", *st["trail"])
    br = (1e9, None, "")
    for c in z.chains:
        if c["kind"] != "road": continue
        P = c["pts"]
        for a, b, d in zip(P, P[4:], P[8:]):
            A, B, Cc = math.hypot(a[0]-b[0], a[1]-b[1]), math.hypot(b[0]-d[0], b[1]-d[1]), math.hypot(a[0]-d[0], a[1]-d[1])
            ar = abs((b[0]-a[0])*(d[1]-a[1]) - (b[1]-a[1])*(d[0]-a[0])) / 2
            if ar > 1 and A * B * Cc / (4 * ar) < br[0]: br = (A * B * Cc / (4 * ar), (round(b[0]), round(b[1])), " > ".join(c["ids"][:2]))
    rec("tightest bend on a riding route", br[0] >= 25, f"radius {br[0]:.0f} at {br[1]}", ">= 25 studs", "at 48 studs/s a rider needs room to turn")
    rd = {(a, b) for a, b, k in z.edges if k == "road"} | {(b, a) for a, b, k in z.edges if k == "road"}
    miss = [f"{a}-{b}" for a, b in zip(ride_loop, ride_loop[1:]) if (a, b) not in rd]
    L = sum(math.hypot(z.nodes[a]["x"] - z.nodes[b]["x"], z.nodes[a]["z"] - z.nodes[b]["z"]) for a, b in zip(ride_loop, ride_loop[1:])) * 1.05
    rs = sorted({reg(z, z.nodes[i]["x"], z.nodes[i]["z"]) for i in ride_loop})
    rec("riding loop is closed", not miss and ride_loop[0] == ride_loop[-1], f"{L:.0f} studs = {L/RIDE:.0f} s ridden, {L/WALK:.0f} s walked; sub-regions {''.join(rs)}", "all on riding routes", ", ".join(miss) or None)
    # heights and drops
    gy, gx = np.gradient(z.H, STEP); dr = {}
    inside = (np.abs(z.X) < half) & (np.abs(z.Z) < half)
    for lim in (15, 30, 50):
        q = 3; lo = np.stack([np.roll(np.roll(z.H, a, 0), b, 1) for a in (-q, 0, q) for b in (-q, 0, q)])
        dr[lim] = int(((z.H - lo.min(0) > lim) & (np.stack([np.roll(np.roll(z.H, a, 0), b, 1) for a in (-1, 0, 1) for b in (-1, 0, 1)]).max(0) - z.H < 2.5) & (z.slope < 60) & inside).sum() * STEP * STEP / 15)
    area = {n: round(100 * float(((z.H >= a) & (z.H < b) & inside).sum()) / float(inside.sum())) for n, a, b in levels}
    rec("height levels", sum(v_ >= 5 for v_ in area.values()) >= 3, {k: f"{v_} %" for k, v_ in area.items()}, "3 or more levels with 5 %+ of the ground each")
    rec("real drops", dr[30] >= 800, {f"drop over {k} within 15-21 studs": f"about {v_} studs of edge" for k, v_ in dr.items()}, "800+ studs of 30-stud edge")
    # monsters
    bad = []; flat = []
    for q in z.spawn4:
        if q["cave"]: continue
        w = np.hypot(z.X - q["x"], z.Z - q["z"]) < q["radius"]; dh = float(z.H[w].max() - z.H[w].min())
        if dh > 6: flat.append(f'{q["id"]} {dh:.0f}')
        for n in z.nodes.values():
            if n["type"] in ("camp", "waystone", "portal") and math.hypot(n["x"] - q["x"], n["z"] - q["z"]) < q["radius"] + 45: bad.append(f'{q["id"]} is {math.hypot(n["x"]-q["x"], n["z"]-q["z"]):.0f} from {n["name"]}')
    rec("combat ground is flat", not flat, flat or "all within 6 studs of height", "<= 6 studs over the ring")
    rec("no monsters by camps and Waystones", not bad, bad or "none within 45 studs of the ring", "45 studs clear")
    lvl = lambda q: tuple(float(t) for t in str(q["level"]).split("-"))
    mix = []
    for a in range(len(z.spawn4)):
        for b in range(a):
            p, q = z.spawn4[a], z.spawn4[b]; la, lb = lvl(p), lvl(q)
            if max(la[0], lb[0]) - min(la[-1], lb[-1]) >= 5 and not (p["cave"] or q["cave"]):
                d = math.hypot(p["x"] - q["x"], p["z"] - q["z"]); dy = abs(z.ground_y(p["x"], p["z"]) - z.ground_y(q["x"], q["z"]))
                if d < 160 and dy < 25: mix.append(f'{p["id"]} / {q["id"]} {d:.0f}')
    rec("low and high level packs kept apart", not mix, mix or "160+ studs or a 25-stud cliff between them", "level gap 5+")
    per = defaultdict(int); tm = defaultdict(int)
    for q in z.spawn4: per[reg(z, q["x"], q["z"])] += q["count"]; tm[q["monster"]] += q["count"]
    C["monsters"] = dict(ok=True, value=dict(total=sum(per.values()), per_region=dict(sorted(per.items())), per_type=dict(tm)), want="report")
    # X shapes: two paths crossing, or a junction that reads as a cross
    xs = []
    for nid in z.nodes:
        arms = [math.degrees(math.atan2(z.nodes[o]["z"] - z.nodes[nid]["z"], z.nodes[o]["x"] - z.nodes[nid]["x"])) % 360 for a, b, k in z.edges for o in ([b] if a == nid else [a] if b == nid else [])]
        if len(arms) >= 4:
            op = [(p, q) for i_, p in enumerate(arms) for q in arms[:i_] if abs(abs(p - q) - 180) < 22 or abs(abs(p - q) - 180) > 338]
            for i_, p in enumerate(op):
                for q in op[:i_]:
                    if not set(p) & set(q) and min(abs(p[0] - q[0]) % 180, 180 - abs(p[0] - q[0]) % 180) > 50: xs.append(f"junction {nid}")
    ov = []
    seg = [(c, a, b) for c in z.chains for a, b in zip(c["pts"][::2], c["pts"][2::2])]
    for i_, (c, a, b) in enumerate(seg):
        for e, p, q in seg[:i_]:
            if c is e or max(a[0], b[0]) < min(p[0], q[0]) or max(p[0], q[0]) < min(a[0], b[0]) or max(a[1], b[1]) < min(p[1], q[1]) or max(p[1], q[1]) < min(a[1], b[1]): continue
            o = lambda u, v_, w: (v_[0] - u[0]) * (w[1] - u[1]) - (v_[1] - u[1]) * (w[0] - u[0])
            if o(a, b, p) * o(a, b, q) < 0 and o(p, q, a) * o(p, q, b) < 0:
                if any(math.hypot(a[0] - z.nodes[k]["x"], a[1] - z.nodes[k]["z"]) < 36 for k in set(c["ids"]) & set(e["ids"])): continue
                w = f"({a[0]:.0f}, {a[1]:.0f}) {c['ids'][0]}.. and {e['ids'][0]}.."
                if "cave" in (c["surface"], e["surface"]) or abs(a[2] - p[2]) > 12: ov.append(w)
                else: xs.append(w)
    rec("no X or cross shapes from above", not xs, xs or "none", "no four-arm crossings, no crossing paths on one level", ("over and under, not an X on the ground: " + "; ".join(sorted(set(ov)))) if ov else None)
    # Waystones, times
    ws = [i for i, n in z.nodes.items() if n["type"] == "waystone"]; far = (0, "")
    DD = [dijkstra(z, w) for w in ws]
    for i, n in z.nodes.items():
        if n["name"] and i in used:
            d = min(q.get(i, 9e9) for q in DD)
            if d < 9e9: far = max(far, (d * 1.08, n["name"]))
    rec("walk from any place to a Waystone", far[0] / WALK <= 45, f"{far[0]:.0f} studs = {far[0]/WALK:.0f} s walk, {far[0]/SPRINT:.0f} s sprint, from {far[1]}", "<= 45 s walk (reviewer: never 60 s back)")
    D0 = dijkstra(z, z.portal); T = {}
    for b, n, _ in bosses:
        if b in D0: T[n] = dict(studs=round(D0[b] * 1.08), walk_s=round(D0[b] * 1.08 / WALK), sprint_s=round(D0[b] * 1.08 / SPRINT), ride_s=round(D0[b] * 1.08 / RIDE))
    C["portal to each boss"] = dict(ok=True, value=T, want="report")
    C["zone crossing"] = dict(ok=True, value=dict(longest_route=v["diam"][1] + " to " + v["diam"][2], studs=v["diam"][0], walk_s=v["diam"][3], sprint_s=v["diam"][4], ride_s=round(v["diam"][0] / RIDE)), want="report")
    vv = []
    for w in z.views4:
        ok = [t for t in w["sees"] if los(z, w["eye"][0], w["eye"][2], w["eye"][1], *next((x, zz, y) for n, x, zz, y in z.targets if n == t))]
        w["confirmed"] = ok; vv.append(f'{w["id"]}: {len(ok)}/{len(w["sees"])}' + ("" if len(ok) == len(w["sees"]) else " misses " + ", ".join(t for t in w["sees"] if t not in ok)))
    rec("camera views see what they promise", all(len(w["confirmed"]) == len(w["sees"]) for w in z.views4), vv, "every named target")
    R["v4"] = C; R["fails"] = fails; R["density"] = dict(places=len([n for n in z.nodes.values() if n["name"]]), studs_between=round(math.sqrt((2 * half) ** 2 / len(surf))))
    return R

# ================================================================== output
def png(rgb):
    h, w, _ = rgb.shape; raw = b"".join(b"\0" + rgb[i].tobytes() for i in range(h))
    ch = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 7)) + ch(b"IEND", b"")

def hexrgb(c): return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], float)

def relief(z, ss=3):
    """Shaded ground: sub-region colour by blend, light by height, rock on steep ground, light from the north-west."""
    n = (z.n - 1) * ss + 1; u = np.arange(n) / ss; i = np.minimum(u.astype(int), z.n - 2); f = u - i
    up = lambda A: (lambda B: B[:, i] * (1 - f) + B[:, i + 1] * f)(A[i] * (1 - f)[:, None] + A[i + 1] * f[:, None])
    H, X, Z = up(z.H), up(z.X), up(z.Z); gz, gx = np.gradient(H, STEP / ss); sl = np.degrees(np.arctan(np.hypot(gx, gz)))
    W = []; cols = []
    for r in z.regions:
        d = np.hypot((X - r["cx"]) / r["rx"], (Z - r["cz"]) / r["rz"]); W.append(np.exp(-(d ** 2) * 1.7) + 1e-6); cols.append(hexrgb(r["ground"]))
    W = np.array(W); W /= W.sum(0); C = sum(W[k][..., None] * cols[k] for k in range(len(cols)))
    if z.colors.get("tint"): C = z.colors["tint"](X, Z, H, C)
    t = np.clip((H - z.colors["lo"]) / (z.colors["hi"] - z.colors["lo"]), 0, 1); C = C * (0.80 + 0.34 * t)[..., None]
    rock = smooth((sl - 30) / 14)[..., None] * 0.9; C = C * (1 - rock) + hexrgb(z.colors["rock"]) * rock
    shade = np.clip(1.02 + (gx * -0.42 + gz * -0.42) * -1 * 0.9, 0.62, 1.3); C = C * shade[..., None]
    step = z.colors.get("contour", 20); k = np.floor(H / step); line = (np.roll(k, 1, 0) != k) | (np.roll(k, 1, 1) != k); line &= sl < 30
    C = np.where(line[..., None], C * 0.9, C)
    return np.clip(C, 0, 255).astype(np.uint8)

FONT = "Helvetica"
def shade_text(o, x, y, t, sz=12, col="#231E17", a="middle", w="bold", hal=3.4):
    b = f'<text x="{x:.1f}" y="{y:.1f}" font-size="{sz}" font-weight="{w}" text-anchor="{a}"'; t = html.escape(str(t))
    o.append(f'{b} fill="#FFFDF5" stroke="#FFFDF5" stroke-width="{hal}" stroke-linejoin="round">{t}</text>{b} fill="{col}">{t}</text>')

def badge(o, x, y, num, typ, r=9.5):
    c = TYPES[typ][0]; dark = typ in ("boss", "secret", "event", "waystone")
    if typ == "view": o.append(f'<polygon points="{x},{y-r-3} {x+r+3},{y+r-1} {x-r-3},{y+r-1}" fill="{c}" stroke="#231E17" stroke-width="1.7"/>'); y += 2
    elif typ == "waystone": o.append(f'<polygon points="{x},{y-r-3} {x+r+2},{y} {x},{y+r+3} {x-r-2},{y}" fill="{c}" stroke="#231E17" stroke-width="1.5"/>')
    else: o.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}" stroke="#231E17" stroke-width="1.5"/>')
    o.append(f'<text x="{x}" y="{y+3.6}" font-size="{10 if num < 100 else 8.5}" font-weight="bold" text-anchor="middle" fill="{"#fff" if dark else "#231E17"}">{num}</text>')

def top_view(z, R, fname, section, extra_svg, sub, scale=1.12, labels=True, notes=()):
    S = scale; M = 54; mw = z.size * S; PW = 1190; W = int(mw + 2 * M + PW); H = int(mw + 2 * M + 330)
    px = lambda x: round(M + (x + z.size / 2) * S, 1); pz = lambda v: round(M + 34 + (v + z.size / 2) * S, 1)
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="{FONT}">', f'<rect width="{W}" height="{H}" fill="#F6F1E4"/>',
         f'<text x="{M}" y="40" font-size="28" font-weight="bold" fill="{z.colors["accent"]}">{html.escape(z.title)}</text>', f'<text x="{M}" y="64" font-size="15" fill="#4b4335">{html.escape(sub)}</text>',
         f'<image x="{px(-z.size/2)}" y="{pz(-z.size/2)}" width="{mw}" height="{mw}" xlink:href="data:image/png;base64,{base64.b64encode(png(relief(z))).decode()}"/>']
    P = lambda pts: " ".join(f"{px(q[0])},{pz(q[1])}" for q in pts)
    for q in z.fx:
        if q["kind"] == "pond": o.append(f'<circle cx="{px(q["x"])}" cy="{pz(q["z"])}" r="{q["r"]*S:.1f}" fill="{q.get("col", "#58AECF")}" stroke="#E7E0C0" stroke-width="2"/>')
    for q in z.water:
        col = ("#FF8A1E", "#FFE08A") if q["kind"] == "metal" else ("#4FA6CB", "#BFE6F2")
        if q["kind"] == "metal": o.append(f'<polyline points="{P(q["pts"])}" fill="none" stroke="#5A2A12" stroke-width="{(q["width"]+7)*S:.1f}" stroke-linejoin="round" stroke-linecap="round"/>')
        o.append(f'<polyline points="{P(q["pts"])}" fill="none" stroke="{col[0]}" stroke-width="{q["width"]*S:.1f}" stroke-linejoin="round" stroke-linecap="round"/><polyline points="{P(q["pts"])}" fill="none" stroke="{col[1]}" stroke-opacity=".7" stroke-width="{q["width"]*S*.3:.1f}" stroke-linejoin="round"/>')
    order = sorted(z.chains, key=lambda c: {"cave": 0, "ground": 1, "stair": 2, "bridge": 3, "root": 4}[c["surface"]])
    for c in order:
        if c["surface"] == "cave": o.append(f'<polyline points="{P(c["pts"])}" fill="none" stroke="#3B2A55" stroke-opacity=".75" stroke-width="{c["width"]*S*.55:.1f}" stroke-dasharray="3 7" stroke-linecap="round"/>'); continue
        if c["surface"] == "root": continue
        k = c["kind"]; col = {"road": "#DDBB82", "trail": "#D7BE8E", "secret": "#8E63BE"}[k]; w = c["width"] * S; dash = ' stroke-dasharray="2 8"' if k == "secret" else ""
        if k == "road": o.append(f'<polyline points="{P(c["pts"])}" fill="none" stroke="#7A5B2F" stroke-opacity=".55" stroke-width="{w+3.5:.1f}" stroke-linejoin="round" stroke-linecap="round"/>')
        o.append(f'<polyline points="{P(c["pts"])}" fill="none" stroke="{col}" stroke-width="{w if k != "secret" else 4:.1f}" stroke-linejoin="round" stroke-linecap="round"{dash}/>')
        if c["surface"] in ("bridge", "stair"): o.append(f'<polyline points="{P(c["pts"])}" fill="none" stroke="#5B4326" stroke-width="{w+3:.1f}"/><polyline points="{P(c["pts"])}" fill="none" stroke="#C99B5F" stroke-width="{w-1:.1f}" stroke-dasharray="5 2"/>')
    TC = {"Oak": "#3E7A3A", "Birch": "#A9C75C", "Fir": "#235C49"}; TC.update(z.colors.get("trees", {}))
    for x, v, c, h, k in z.trees:
        fam = "Oak" if "Oak" in k else "Snow" if k.startswith("Snow") else "Fir" if k == "PineXL" else k[:-1]; col = z.colors["tree_fn"](x, v, fam) if z.colors.get("tree_fn") else TC[fam]
        o.append(f'<circle cx="{px(x)}" cy="{pz(v)}" r="{c*S:.1f}" fill="{col}" fill-opacity=".88" stroke="#17301f" stroke-opacity=".4" stroke-width=".8"/>')
    for it in z.items:
        if it["kit"].startswith("Boulder") or it["kit"].startswith("Slag"): o.append(f'<circle cx="{px(it["pos"][0])}" cy="{pz(it["pos"][2])}" r="{3*it["scale"]*S:.1f}" fill="#8D8A84" stroke="#333" stroke-opacity=".5" stroke-width=".7"/>')
    o += extra_svg(px, pz, S, P, "under")
    for c in order:
        if c["surface"] == "root": o.append(f'<polyline points="{P(c["pts"])}" fill="none" stroke="#3A2513" stroke-width="{c["width"]*S+4:.1f}" stroke-linejoin="round" stroke-linecap="round"/><polyline points="{P(c["pts"])}" fill="none" stroke="#8A6238" stroke-width="{c["width"]*S:.1f}" stroke-linejoin="round" stroke-linecap="round"/><polyline points="{P(c["pts"])}" fill="none" stroke="#8FF0C0" stroke-width="2" stroke-dasharray="1 9" stroke-linecap="round"/>')
    o += extra_svg(px, pz, S, P, "over")
    if labels:
        for q in z.spawn4:
            x, y = px(q["x"]), pz(q["z"]); el = q["elite"]
            dsh = "3 3" if q["cave"] else "6 4"
            o.append(f'<circle cx="{x}" cy="{y}" r="{q["radius"]*S:.1f}" fill="#C2362E" fill-opacity="{.30 if el else .13}" stroke="#B0291F" stroke-width="{2.6 if el else 1.6}" stroke-dasharray="{dsh}"/>')
            if not el: shade_text(o, x, y + 3.5, f'{z.short.get(q["monster"], q["monster"])} x{q["count"]}', 9.5, "#8E1C14", hal=2.8)
            if not el: shade_text(o, x, y + 14, f'lv {q["level"]}', 8.5, "#8E1C14", hal=2.4)
        num = {}; k = 0
        for r in z.regions:
            for nid, n in z.nodes.items():
                if n["name"] and nid not in num and (n.get("region") or reg(z, n["x"], n["z"])) == r["id"]: k += 1; num[nid] = k
        for i, n in num.items():
            nd = z.nodes[i]; x, y = px(nd["x"]), pz(nd["z"]); badge(o, x, y, n, nd["type"])
            if nd["big"] or nd["type"] in ("camp", "portal", "boss", "view"):
                shade_text(o, x + nd.get("lx", 0), y + nd.get("ly", 24), nd["name"], 12)
        for r in z.regions:
            x, y = px(r["lab"][0]), pz(r["lab"][1]); shade_text(o, x, y, f'{r["id"]}  {r["name"]}', 23, r["col"], hal=5); shade_text(o, x, y + 18, f'level {r["lv"]}', 14, r["col"], hal=4)
        for i, w in enumerate(z.views4, 1):
            ex, ez, tx, tz = w["eye"][0], w["eye"][2], w["target"][0], w["target"][2]; d = math.hypot(tx - ex, tz - ez); ux, uz = (tx - ex) / d, (tz - ez) / d; q = 44
            o.append(f'<path d="M{px(ex)} {pz(ez)} L{px(ex+ux*q-uz*q*.5)} {pz(ez+uz*q+ux*q*.5)} L{px(ex+ux*q+uz*q*.5)} {pz(ez+uz*q-ux*q*.5)} Z" fill="#8A3FA8" fill-opacity=".38"/><circle cx="{px(ex+ux*q*.62)}" cy="{pz(ez+uz*q*.62)}" r="8" fill="#8A3FA8"/><text x="{px(ex+ux*q*.62)}" y="{pz(ez+uz*q*.62)+4}" font-size="11" font-weight="bold" fill="#fff" text-anchor="middle">{i}</text>')
    for g in range(-z.size // 2, z.size // 2 + 1, 100 if z.size % 200 == 0 else 150):
        o.append(f'<text x="{px(g)}" y="{pz(z.size/2)+15}" font-size="10.5" text-anchor="middle" fill="#6B604F">{g}</text><text x="{px(-z.size/2)-5}" y="{pz(g)+4}" font-size="10.5" text-anchor="end" fill="#6B604F">{g}</text>')
    o.append(f'<rect x="{px(-z.size/2)}" y="{pz(-z.size/2)}" width="{mw}" height="{mw}" fill="none" stroke="#3A3226" stroke-width="2.5"/>')
    nx, ny = px(z.size / 2) - 34, pz(-z.size / 2) + 46
    o.append(f'<polygon points="{nx},{ny-26} {nx+9},{ny} {nx-9},{ny}" fill="#fff" stroke="#231E17" stroke-width="2"/>'); shade_text(o, nx, ny + 16, "N", 15)
    bx, by = px(-z.size / 2) + 18, pz(z.size / 2) - 18
    o.append(f'<path d="M{bx} {by} h{160*S} m0 -5 v10 m-{160*S} -10 v10" stroke="#fff" stroke-width="5" fill="none"/><path d="M{bx} {by} h{160*S} m0 -5 v10 m-{160*S} -10 v10" stroke="#231E17" stroke-width="2" fill="none"/>'); shade_text(o, bx + 80 * S, by - 8, "160 studs = 10 s walk, 3 s ride", 11)
    # right panel: every named place and what the player does there
    lx, ly = px(z.size / 2) + 26, pz(-z.size / 2) + 4
    if labels:
        o.append(f'<text x="{lx}" y="{ly+8}" font-size="17" font-weight="bold" fill="#3A3226">Places: what the player does there</text>'); y = y0 = ly + 32; last = None; lh = 17.4; half_ = (len(num) + 2.4 * len(z.regions)) / 2 * lh; col2 = False; ymax = y
        for i, n in num.items():
            nd = z.nodes[i]; rr = nd.get("region") or reg(z, nd["x"], nd["z"])
            if rr != last:
                if not col2 and y - y0 > half_ - 150: col2 = True; ymax = y; y = y0; lx += 575
                r = next(q for q in z.regions if q["id"] == rr); y += 5
                o.append(f'<text x="{lx}" y="{y+4}" font-size="13.5" font-weight="bold" fill="{r["col"]}">{rr}  {html.escape(r["name"])}, level {r["lv"]}</text>'); y += lh; last = rr
            badge(o, lx + 9, y, n, nd["type"], 7.6)
            o.append(f'<text x="{lx+25}" y="{y+4.2}" font-size="11.6" fill="#2B251C"><tspan fill="#7A3B10">{html.escape(nd["name"])}.</tspan> {html.escape(nd["do"])}</text>'); y += lh
        ly = max(y, ymax); lx = px(z.size / 2) + 26
    # bottom: legend and height section
    by = pz(z.size / 2) + 52
    o.append(f'<text x="{M}" y="{by}" font-size="17" font-weight="bold" fill="#3A3226">Legend</text>')
    k = 0
    for t, (c, lab) in TYPES.items():
        x, y = M + 10 + (k % 3) * 175, by + 24 + (k // 3) * 24; badge(o, x, y, 1, t, 7.6); o.append(f'<text x="{x+17}" y="{y+4}" font-size="12.5" fill="#3A3226">{lab}</text>'); k += 1
    ex = by + 24 + 4 * 24
    for j, (st_, lab) in enumerate((('stroke="#DDBB82" stroke-width="13"', "riding route, 12-16 wide"), ('stroke="#D7BE8E" stroke-width="6"', "foot trail, 6 wide"), ('stroke="#8A6238" stroke-width="10"', z.legend_up), ('stroke="#3B2A55" stroke-width="5" stroke-dasharray="3 6"', "cave way" if z.key != "forest" else "hidden way"), ('stroke="#C2362E" stroke-width="3" stroke-dasharray="6 4"', "monster ring: name x count, level"))):
        x, y = M + (j % 2) * 262, ex + (j // 2) * 24; o.append(f'<line x1="{x}" y1="{y}" x2="{x+34}" y2="{y}" {st_}/><text x="{x+42}" y="{y+4}" font-size="12.5" fill="#3A3226">{lab}</text>')
    sx, sy, sw = M + 590, by, mw - 610
    o.append(f'<text x="{sx}" y="{sy}" font-size="17" font-weight="bold" fill="#3A3226">{html.escape(section["title"])}</text>')
    pts = section["pts"]; tot = pts[-1][0] or 1; ymin, ymax = section["range"]; hh = 175; Y = lambda q: sy + 36 + hh - (q - ymin) / (ymax - ymin) * hh; Xs = lambda q: sx + q / tot * sw
    o.append(f'<polygon points="{Xs(0):.1f},{Y(ymin):.1f} ' + " ".join(f"{Xs(a):.1f},{Y(b):.1f}" for a, b, *_ in pts) + f' {Xs(tot):.1f},{Y(ymin):.1f}" fill="{section["fill"]}" stroke="#3A3226" stroke-width="1.8"/>')
    for a, b, t, up in section["marks"]: o.append(f'<line x1="{Xs(a):.1f}" y1="{Y(b):.1f}" x2="{Xs(a):.1f}" y2="{Y(b)-up:.1f}" stroke="#3A3226" stroke-width="1"/>'); shade_text(o, Xs(a), Y(b) - up - 4, t, 11)
    ny = max(ly + 26, 0)
    for t in notes: o.append(f'<text x="{lx}" y="{ny:.0f}" font-size="{15 if t.startswith("#") else 12.4}" font-weight="{"bold" if t.startswith("#") else "normal"}" fill="#3A3226">{html.escape(t.lstrip("# "))}</text>'); ny += 24 if t.startswith("#") else 17.5
    o.append("</svg>"); p = os.path.join(HERE, fname)
    open(p + ".svg", "w").write("\n".join(o)); shot(p, W, H); return num if labels else None

def shot(p, W, H, zoom=1.3):
    """SVG to PNG and a phone JPG with macOS sips (about 3 s)."""
    if os.environ.get("K_NORENDER"): return
    t = open(p + ".svg").read().replace(f'width="{W}" height="{H}" viewBox', f'width="{int(W*zoom)}" height="{int(H*zoom)}" viewBox', 1)
    tmp = p + ".tmp.svg"; open(tmp, "w").write(t); q = dict(stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90)
    subprocess.run(["sips", "-s", "format", "png", tmp, "--out", p + ".png"], **q); os.remove(tmp)
    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "75", "-Z", "2000", p + ".png", "--out", p + "-phone.jpg"], **q)

def walk_section(z, ids):
    """Ground height along a list of graph nodes."""
    out, d, marks = [], 0.0, {}
    for a, b in zip(ids, ids[1:]):
        c = next(c for c in z.chains if any({a, b} == {p, q} for p, q in zip(c["ids"], c["ids"][1:])))
        k = next(i for i, (p, q) in enumerate(zip(c["ids"], c["ids"][1:])) if {a, b} == {p, q})
        P = [q for q in c["pts"] if q[3] == k]; nb = z.nodes[c["ids"][k + 1]]; P.append((nb["x"], nb["z"], nb["y"], k))
        if c["ids"][k] != a: P = P[::-1]
        marks[a] = (d, P[0][2])
        for p, q in zip(P, P[1:]): out.append((round(d, 1), round(p[2], 1))); d += math.hypot(p[0] - q[0], p[1] - q[1])
        marks[b] = (d, P[-1][2])
    out.append((round(d, 1), marks[ids[-1]][1])); return out, marks

def save_npy(z, fname):
    A = z.H.astype("<f4"); np.save(os.path.join(HERE, fname), A)

# ================================================================== phone estimate, JSON, tables
def budget(z, D):
    """Heaviest 250-stud circle per sub-region. Trees far from any path use the simple copy. Understory is an estimate from a density rule."""
    P = np.array([(n["x"], n["z"]) for n in z.nodes.values() if n["name"] and not n["cave"]])
    pd = np.full(z.X.shape, 1e9)
    for x, v in P: pd = np.minimum(pd, np.hypot(z.X - x, z.Z - v))
    near = (z.path_d < 18) | (pd < 30); mid = ((z.path_d < 60) | (pd < 60)) & ~near; ok = (z.slope < 35) & (z.wmask == 0)
    dens = np.where(near, 1 / 60, np.where(mid, 1 / 220, 0)) * ok * STEP * STEP
    rows = []
    for it in z.items:
        x, _, v = it["pos"]; t = D.KIT_TRIS.get(it["kit"], 0); tree = it["kit"] in TREES
        far = tree and z.near(z.path_d, x, v) > 45 and z.near(pd, x, v) > 45
        if far: it["far"] = True; t = D.TREE_FAR
        rows.append((x, v, t, tree))
    A = np.array([(a, b, c, d) for a, b, c, d in rows], float); per = {}
    for c in z.chains:
        if c["surface"] == "cave": continue
        for q in c["pts"][::12]:
            r = reg(z, q[0], q[1]); w = np.hypot(A[:, 0] - q[0], A[:, 1] - q[1]) < 250; u = float(dens[np.hypot(z.X - q[0], z.Z - q[1]) < 250].sum())
            m = sum(s["count"] for s in z.spawn4 if not s["cave"] and math.hypot(s["x"] - q[0], s["z"] - q[1]) < 250)
            t = float(A[w, 2].sum()) + u * 110
            if r not in per or t > per[r]["tris"]: per[r] = dict(at=[round(q[0]), round(q[1])], tris=round(t), model_pieces=int(w.sum()), trees=int(A[w, 3].sum()), plant_clumps=round(u), monsters=m)
    return dict(per_region=dict(sorted(per.items())), total_pieces=len(z.items), total_plant_clumps=round(float(dens.sum())), rule="1 clump per 60 sq studs within 18 of a path or 30 of a place, 1 per 220 out to 60, none beyond (ground paint and trees only); 110 triangles per clump")

def save_json(z, R, D, fname, zone, bud, extra):
    F = zone == "forest"
    ways = [dict(name=c["name"], kind={"road": "ride", "trail": "foot", "secret": "hidden"}[c["kind"]], surface=c["surface"], width=c["width"], nodes=list(c["ids"]), line=[[round(q[0], 1), round(q[2], 1), round(q[1], 1)] for q in c["pts"][::2]] + ([[round(c["pts"][-1][0], 1), round(c["pts"][-1][2], 1), round(c["pts"][-1][1], 1)]] if len(c["pts"]) % 2 == 0 else [])) for c in z.chains]
    places = [dict(id=i, name=n["name"], type=n["type"], region=n.get("region") or reg(z, n["x"], n["z"]), pos=[n["x"], n["y"], n["z"]], action=n["do"], height=n["ht"], in_cave=n["cave"], raised=n["deck"], **({"in_1_0": n["v1"]} if n.get("v1") else {}), **({"later": n["later"]} if n.get("later") else {}), effort="large" if n["type"] == "boss" or i in z.large else "medium" if n["big"] or n["type"] == "camp" else "small") for i, n in z.nodes.items() if n["name"]]
    mood = D.FOREST_MOOD if F else D.IRON_MOOD
    d = dict(name="Whispering Forest" if F else "Iron Hills", version=4, date="2026-12-23", author="session K", status="paper only, not built or measured in Studio", place="WhisperingForest (119046862395163)" if F else "IronHills (122570930330717)",
        bounds=dict(x=[-z.size // 2, z.size // 2], z=[-z.size // 2, z.size // 2]), playable_margin=z.margin, units="studs; y up; north = -Z; yaw = CFrame.Angles(0, yaw, 0), front = local -Z; pos = [x, y, z]", blender="x = x, y = -z, z = y; rotate about Z by yaw",
        height_grid=dict(file=fname.replace("_layout", "_height") + ".npy", x0=-z.size // 2, z0=-z.size // 2, step=STEP, shape="[z index][x index], float32, y in studs; caves and raised roots are not in the grid"),
        levels=[dict(name=p["label"], y=p["y"], edge_width=p["edge"], cliff=p["rock"], outline=p["pts"]) for p in z.polys], pads=[dict(x=p[0], z=p[1], r=p[2], y=p[3]) for p in z.pads],
        water=[dict(name=q["name"], kind=q["kind"], width=q["width"], depth=q["depth"], line=q["pts"]) for q in z.water] + [dict(name="pond", kind="pond", x=q["x"], z=q["z"], r=q["r"]) for q in z.fx],
        regions=[dict(id=r["id"], name=r["name"], level=r["lv"], centre=[r["cx"], r["cz"]], radii=[r["rx"], r["rz"]], waystone=r["ws"], mood=dict(zip(("feel", "fog_rgb", "fog_density", "tint", "lights", "sound", "ground_paint"), mood[r["id"]]))) for r in z.regions],
        nodes={i: [n["x"], n["y"], n["z"]] for i, n in z.nodes.items()}, ways=ways, places=places, waystones=[dict(id=n["name"], pos=[n["x"], n["y"], n["z"]]) for n in z.nodes.values() if n["type"] == "waystone"],
        quest_areas=[dict(id=a, x=x, z=v, y=y if y is not None else round(z.ground_y(x, v), 1), radius=r, used_by=u, **({"height": getattr(D, "AREA_HEIGHT", {})[a]} if a in getattr(D, "AREA_HEIGHT", {}) else {})) for a, x, v, y, r, u in (D.FOREST_AREAS if F else D.IRON_AREAS)], npcs=[dict(id=a, x=x, z=v) for a, x, v in (D.FOREST_NPC if F else D.IRON_NPC)],
        monsters=[dict(tag="MonsterSpawn", id=q["id"], monster=q["monster"], x=q["x"], z=q["z"], y=q["y"] if q["y"] is not None else round(z.ground_y(q["x"], q["z"]), 1), radius=q["radius"], count=q["count"], level=q["level"], elite=q["elite"], in_cave=q["cave"], **({"note": q["note"]} if q["note"] else {})) for q in z.spawn4], new_monsters=D.NEW_MONSTERS[zone],
        edges=D.FOREST_EDGES if F else D.IRON_EDGES, views=z.views4, ride_loop=extra["loop"], woods=z.woods4, understory=bud["rule"], phone=bud, models={k: dict(size=v[0], max_tris=v[1], note=v[2], placed=z.count.get(k, 0)) for k, v in (D.FOREST_MODELS if F else D.IRON_MODELS).items()},
        build_order=[dict(step=a, what=b, why=c, closed_by=e) for a, b, c, e in (D.FOREST_BUILD if F else D.IRON_BUILD)], checks=R["v4"], failed=R["fails"], counts=dict(sorted(z.count.items())), total=len(z.items), items=z.items)
    d.update(extra.get("more", {}))
    s = "{\n" + ",\n".join(f" {json.dumps(k)}: " + (json.dumps(v, default=float) if not (isinstance(v, list) and v and isinstance(v[0], dict)) else "[\n  " + ",\n  ".join(json.dumps(q, default=float) for q in v) + "\n ]") for k, v in d.items()) + "\n}\n"
    json.loads(s); open(os.path.join(HERE, fname + ".json"), "w").write(s); return d

def fill_doc(z, d, R, bud, src, out, num):
    t = open(os.path.join(HERE, src)).read(); row = lambda *a: "| " + " | ".join(str(q) for q in a) + " |\n"
    pl = ""
    for r in d["regions"]:
        pl += f'\n### {r["id"]}. {r["name"]}, level {r["level"]}\n\n' + row("No.", "Place", "Type", "x, y, z", "What the player does") + row(*["---"] * 5)
        for p in d["places"]:
            if p["region"] == r["id"]: pl += row(num[p["id"]], p["name"], TYPES[p["type"]][1] + (" (cave)" if p["in_cave"] else ""), f'{p["pos"][0]}, {p["pos"][1]:.0f}, {p["pos"][2]}', p["action"])
    mn = row("Spawn", "Monster", "Count", "Level", "x, y, z", "Ring", "Sub-region") + row(*["---"] * 7) + "".join(row(q["id"], q["monster"], q["count"], q["level"].replace("12-12", "12").replace("18-18", "18").replace("20-20", "20").replace("10-10", "10").replace("13-13", "13"), f'{q["x"]}, {q["y"]:.0f}, {q["z"]}' + (" cave" if q["in_cave"] else ""), q["radius"], "E" if q["in_cave"] and q["monster"] == "cave_spider" else reg(z, q["x"], q["z"])) for q in d["monsters"])
    ck = row("Check", "Result", "Value", "Target", "Note") + row(*["---"] * 5)
    f = lambda v: ", ".join(f"{a}: {b}" for a, b in v.items()) if isinstance(v, dict) else "; ".join(map(str, v)) if isinstance(v, list) else str(v)
    for k, v in R["v4"].items():
        if v["want"] == "report": continue
        ck += row(k, "pass" if v["ok"] else "**FAIL**", f(v["value"]), f(v["want"]), v.get("note") or "")
    md = row("Model", "Size (studs)", "Max triangles", "Placed", "Notes") + row(*["---"] * 5) + "".join(row(k, v["size"], f'{v["max_tris"]:,}', v["placed"] or "", v["note"]) for k, v in d["models"].items())
    mo = row("Sub-region", "Feel", "Fog RGB, density", "Tint", "Lights", "Sound", "Ground paint") + row(*["---"] * 7) + "".join(row(f'{r["id"]} {r["name"]}', r["mood"]["feel"], f'{r["mood"]["fog_rgb"]}, {r["mood"]["fog_density"]}', r["mood"]["tint"], r["mood"]["lights"], r["mood"]["sound"], r["mood"]["ground_paint"]) for r in d["regions"])
    bu = row("Sub-region", "Heaviest spot", "Triangles within 250 studs", "Models", "of them trees", "Plant clumps", "Monsters") + row(*["---"] * 7) + "".join(row(k, f'{v["at"][0]}, {v["at"][1]}', f'{v["tris"]:,}', v["model_pieces"], v["trees"], v["plant_clumps"], v["monsters"]) for k, v in bud["per_region"].items())
    bo = row("Step", "Build", "Why now", "What closes the rest until then") + row(*["---"] * 4) + "".join(row(b["step"], b["what"], b["why"], b["closed_by"]) for b in d["build_order"])
    ar = row("Area", "x, y, z", "Radius", "Used by") + row(*["---"] * 4) + "".join(row(a["id"], f'{a["x"]}, {a["y"]:.0f}, {a["z"]}', a["radius"], a["used_by"]) for a in d["quest_areas"])
    ws = ", ".join(f'`{w["id"]}` ({w["pos"][0]}, {w["pos"][2]})' for w in d["waystones"])
    vw = row("View", "Eye", "Close", "Middle", "Far", "Confirmed in sight") + row(*["---"] * 6) + "".join(row(v["id"], ", ".join(f"{q:.0f}" for q in v["eye"]), v["close"], v["middle"], v["far"], ", ".join(v["confirmed"])) for v in d["views"])
    v4 = R["v4"]; tm = "".join(f'- **Portal to {k}:** {v["studs"]} studs, {v["walk_s"]} s walking, {v["sprint_s"]} s sprinting, {v["ride_s"]} s riding.\n' for k, v in v4["portal to each boss"]["value"].items()); c = v4["zone crossing"]["value"]
    tm += f'- **Longest crossing** ({c["longest_route"]}): {c["studs"]} studs, {c["walk_s"]} s walking, {c["sprint_s"]} s sprinting, {c["ride_s"]} s riding.\n- **Riding loop:** {v4["riding loop is closed"]["value"]}.\n'
    m = v4["monsters"]["value"]; tot = f'{m["total"]} in all; by sub-region: {f(m["per_region"])}.'
    for k, v in dict(PLACES=pl, MONSTERS=mn, CHECKS=ck, MODELS=md, MOOD=mo, BUDGET=bu, BUILD=bo, AREAS=ar, WAYSTONES=ws, VIEWS=vw, TIMES=tm, MONSTER_TOTAL=tot, NPLACES=len(d["places"]), NSMALL=sum(p["effort"] == "small" for p in d["places"]), NMED=sum(p["effort"] == "medium" for p in d["places"]), NLARGE=sum(p["effort"] == "large" for p in d["places"]), NPIECES=f'{d["total"]:,}', NTREES=f"{len(z.trees):,}", NCLUMPS=f'{bud["total_plant_clumps"]:,}').items(): t = t.replace("{{" + k + "}}", str(v).rstrip("\n") if isinstance(v, str) else str(v))
    assert "{{" not in t, t[t.index("{{"):][:40]
    open(os.path.join(HERE, out), "w").write(t)
