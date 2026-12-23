"""Ground, water and paint for one build chunk of Whispering Forest or Iron Hills (session K), after H's method in chunkbuild.py.
Python twin of terrain.lua in this folder: the same maths, so the preview shows what Studio will build and the test points catch any slip.
Run: python3 chunk_k.py forest1   or   python3 chunk_k.py iron1"""
import sys, os, math, json, base64, importlib
sys.dont_write_bytecode = True
DIR = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.dirname(DIR), DIR]
import numpy as np
from zonelib import *
import places_v1 as V1
import props as PR
NAME = sys.argv[1]; OUT = os.path.join(DIR, NAME)
CFG = dict(
 forest1=dict(module="forest_v4", zone="forest", json="forest_v4_layout.json", title="Forest chunk 1: portal, Kael's Camp, Sunlit Glades", box=(-752, -128, 208, 752), base=4, size=1500, margin=45, rim=dict(N=74, S=16, W=30, E=-70), soft=dict(N=24, S=0, W=0, E=24), Y=(-48, 80),
   level={"Glade Brook": 1.0}, high=(999, 24, 0), rock=29, bank=9999, tone=(24, 31, 30, 23, 26, 25), soil=27,
   special=[("portal", 15, 27), ("camp", 18, 27), ("ws_forest", 7, 23), ("young", 17, 35), ("den", 12, 25), ("birch", 26, 31), ("deer", 24, 23), ("mouth", 16, 32)], islets=[(-226, 661, 6, 2.4)]),
 iron1=dict(module="ironhills_v4", zone="iron", json="ironhills_v4_layout.json", title="Iron Hills chunk 1: portal, Greta's Camp, the river", box=(-80, 704, 176, 704), base=8, size=1400, margin=45, rim=dict(N=70, W=60, S=34, E=-45), soft=dict(N=24, S=0, W=24, E=0), Y=(-48, 96),
   level={"Vale river": 4.6}, high=(44, 38, 300), rock=38, bank=600, tone=(24, 26, 30, 23, 26, 25), soil=41,
   special=[("portal", 15, 41), ("camp", 18, 41), ("ws_cave", 7, 23), ("rails", 14, 41), ("cave_low", 13, 41), ("liftlow", 13, 41), ("s1", 9, 40), ("r3", 24, 31), ("warmstones", 34, 40), ("slagfield", 60, 40)], islets=[]))[NAME]
MOD = importlib.import_module(CFG["module"]); z = MOD.z; V1.apply(z, CFG["zone"]); J = json.load(open(os.path.join(DIR, "..", CFG["json"])))
X0, X1, Z0, Z1 = CFG["box"]; BASE, SIZE, MAR, RIM = CFG["base"], CFG["size"], CFG["margin"], CFG["rim"]; HF = SIZE / 2
sm = lambda t: (lambda u: u * u * (3 - 2 * u))(np.clip(t, 0, 1)); mix = lambda a, b, t: a + (b - a) * t
def hsh(i, k, s): v = np.sin(i * 127.1 + k * 311.7 + s * 74.7) * 43758.5453; return v - np.floor(v)
def noise(x, v, s):
    i, k = np.floor(x), np.floor(v); a, b = x - i, v - k; a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
    return (mix(mix(hsh(i, k, s), hsh(i + 1, k, s), a), mix(hsh(i, k + 1, s), hsh(i + 1, k + 1, s), a), b)) * 2 - 1
def seg(X, Z, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]; t = np.clip(((X - a[0]) * dx + (Z - a[1]) * dz) / (dx * dx + dz * dz), 0, 1); return np.hypot(X - a[0] - t * dx, Z - a[1] - t * dz), t
near = lambda x, v, m=70: X0 - m < x < X1 + m and Z0 - m < v < Z1 + m
hit = lambda pts, m: not (max(p[0] for p in pts) < X0 - m or min(p[0] for p in pts) > X1 + m or max(p[1] for p in pts) < Z0 - m or min(p[1] for p in pts) > Z1 + m)
clean = lambda v: round(float(v), 2)
polys = [(p["y"], p["edge"], [tuple(q) for q in p["pts"]]) for p in z.polys if hit(p["pts"], 70)]
pads = [tuple(clean(q) for q in p) for p in z.pads if near(p[0], p[1], 40)]
KIND = dict(road=1, trail=2, secret=2); ways = []
for c in z.chains:
    if c["surface"] in ("root", "bridge", "cave", "stair"): continue
    P = c["pts"]; Q = P[::3] + ([P[-1]] if (len(P) - 1) % 3 else []); run = []
    for i, q in enumerate(Q):
        ok = near(q[0], q[1], 45) or (i and near(*Q[i - 1][:2], 45)) or (i + 1 < len(Q) and near(*Q[i + 1][:2], 45))
        if ok and not (run and (round(q[0]), round(q[1])) == run[-1][:2]): run.append((round(q[0]), round(q[1]), round(q[2], 1)))
        if not ok or i == len(Q) - 1:
            if len(run) > 1: ways.append((KIND[c["kind"]], c["width"] / 2, run))
            run = []
rings = [(q["x"], q["z"], q["radius"]) for q in z.spawn4 if not q["cave"] and near(q["x"], q["z"], 20)]
trees = [(round(t[0]), round(t[1]), round(t[2], 1)) for t in z.trees if near(t[0], t[1], 10)]
special = [(z.nodes[i]["x"], z.nodes[i]["z"], r, s) for i, r, s in CFG["special"]]
islets = CFG["islets"]
def warp(X, Z): return X + 3.2 * noise(X / 23, Z / 23, 5), Z + 3.2 * noise(X / 23, Z / 23, 6)
def ground(X, Z):
    H = BASE + 1.7 * np.sin(X / 61 + Z / 97) + 1.3 * np.sin(Z / 53 - X / 131) + 0.7 * np.sin(X / 23 + 1.3) * np.sin(Z / 29)
    for y, e, pts in polys:
        w = sm(poly_sd(X, Z, pts) / e + 0.5); k = np.clip(0.25 * (H - BASE), -2, 2) if abs(y - BASE) > 3 else 0; H = H * (1 - w) + (y + k) * w
    for d, k in ((Z + HF, "N"), (HF - Z, "S"), (X + HF, "W"), (HF - X, "E")): H = H + RIM[k] * sm((MAR - d) / (MAR * 0.8))
    for x, v, r, y, b in pads: w = 1 - sm((np.hypot(X - x, Z - v) - r) / b); H = H * (1 - w) + y * w
    bd = np.full(X.shape, 1e9); by = np.zeros(X.shape); rd = bd.copy(); td = bd.copy(); Xw, Zw = warp(X, Z)
    for k_, hw, P in ways:
        for a, b in zip(P, P[1:]):
            d, t = seg(*((X, Z) if k_ == 1 else (Xw, Zw)), a, b)
            if k_ == 1: rd = np.minimum(rd, d)
            else: td = np.minimum(td, d)
            d = np.maximum(0, d - hw); m = d < bd; bd = np.where(m, d, bd); by = np.where(m, a[2] + (b[2] - a[2]) * t, by)
    w = 1 - sm((bd - 1.5) / (5 + 0.55 * np.abs(by - H))); H = np.where(bd < 60, H * (1 - w) + by * w, H)
    calm = np.minimum(bd - 1, 99.0)
    for x, v, r in rings: calm = np.minimum(calm, np.hypot(X - x, Z - v) - r)
    for x, v, r, y, b in pads: calm = np.minimum(calm, np.hypot(X - x, Z - v) - r)
    return H + sm(calm / 9) * (1.1 * noise(X / 17, Z / 17, 1) + 0.6 * noise(X / 8, Z / 8, 2)), bd, rd, td
streams = []
for w in z.water:
    if w["kind"] != "water" or w["name"] not in CFG["level"]: continue
    L = CFG["level"][w["name"]]; P = w["pts"]; Q = [(float(p[0]), float(p[1]), L) for p in P]
    keep = [q for i, q in enumerate(Q) if any(near(*Q[j][:2], 30) for j in (max(0, i - 1), i, min(len(Q) - 1, i + 1)))]
    if len(keep) > 1: streams.append((w["name"], max(4.0, w["width"] / 2), keep))
ponds = [(q["x"], q["z"], q["r"], list(CFG["level"].values())[0]) for q in z.fx if q["kind"] == "pond" and near(q["x"], q["z"], 0)]
def full(X, Z):
    H, bd, rd, td = ground(X, Z); best = np.full(X.shape, 1e9); L = np.zeros(X.shape); dam = np.full(X.shape, -99.0); Xw, Zw = warp(X, Z)
    for _, hw, P in streams:
        for a, b in zip(P, P[1:]): d, t = seg(Xw, Zw, a, b); d = d - hw; q = np.where(t < 0.5, a[2], b[2]); m = d < best; best = np.where(m, d, best); L = np.where(m, q, L); dam = np.where(d < 14, np.maximum(dam, q + 1.4 - np.maximum(0, d - 8) * 0.6), dam)
    for x, v, r, l in ponds: d = np.hypot(X - x, Z - v) * (1 + 0.12 * noise(X / 11, Z / 11, 3)) - r + 3; m = d < best; best = np.where(m, d, best); L = np.where(m, l, L); dam = np.where(d < 14, np.maximum(dam, l + 1.4 - np.maximum(0, d - 8) * 0.6), dam)
    bank = np.maximum(H, dam); bed = np.where(rd < 9, L - 1.3, L - 4.4)
    H = np.where(best < 4, np.where(best < 0, bed, mix(bed, np.maximum(bank, L + 0.9), sm(best / 4))), bank)
    for x, v, r, top in islets: w = 1 - sm((np.hypot(X - x, Z - v) - r * 0.6) / (r * 0.8)); H = H * (1 - w) + np.maximum(H, top) * w
    W = np.where((best < 4) & (H < L), L, -99.0); return H, W, best, bd, rd, td
MAIN, LIGHT, LAWN, SUN, DRY, SHADE = CFG["tone"]; SOIL, ROCK, HIGH = CFG["soil"], CFG["rock"], CFG["high"]
def paint(X, Z, H, best, rd, td, slope):
    a, b, c = noise(X / 15, Z / 15, 20), noise(X / 6.5, Z / 6.5, 30), noise(X / 31, Z / 31, 40)
    S = np.where(a > 0.24, LIGHT, np.where(a < -0.24, LAWN, MAIN)); S = np.where((c < -0.62) & (b < 0.3), DRY, S)
    for x, v, r in trees: S = np.where((X - x) ** 2 + (Z - v) ** 2 < (r * (0.95 + 0.3 * b)) ** 2, SHADE, S)
    S = np.where((H > HIGH[0]) & (Z < HIGH[2]), np.where(a > 0.3, 41, HIGH[1]), S)
    for x, v, r in rings: S = np.where(np.hypot(X - x, Z - v) < r + 1 + 2.5 * b, np.where(a > 0.1, SUN, LAWN), S)
    S = np.where((td < 5.5 + 2 * b) | (rd < 11 + 2.5 * b), SUN, S)
    for x, v, r, s in special: S = np.where(np.hypot(X - x, Z - v) < r + 3 * b + 0.2 * r * a, s, S)
    S = np.where(slope > 0.8, DRY, S); S = np.where(td < 2.8 + 1.1 * b, SOIL, S); S = np.where(rd < 6.4 + 2.2 * b, SOIL, S)
    S = np.where((rd < 1.8 + 1.4 * a) & (b > -0.1), SUN, S)
    S = np.where(best < 3.2 + 2.4 * b, 28, S); return np.where((slope > 1.25) & (best > 6), np.where(Z > CFG["bank"], DRY, ROCK), S)
SLOT = {23: ("L", "Lawn", 158, 192, 84), 24: ("G", "Grass", 124, 168, 74), 25: ("G", "Grass", 94, 138, 68), 26: ("L", "Lawn", 178, 186, 98), 27: ("D", "Soil", 206, 172, 118), 28: ("D", "Soil", 230, 208, 156), 29: ("R", "Rock", 150, 142, 130), 30: ("L", "Lawn", 126, 172, 76), 31: ("G", "Grass", 154, 186, 84),
        32: ("L", "Lawn", 96, 140, 88), 33: ("D", "Soil", 122, 98, 72), 34: ("G", "Grass", 150, 138, 160), 35: ("L", "Lawn", 120, 206, 158), 36: ("D", "Soil", 238, 244, 250), 37: ("R", "Rock", 190, 222, 236), 38: ("R", "Rock", 178, 124, 96), 39: ("R", "Rock", 128, 140, 158), 40: ("R", "Rock", 62, 54, 52), 41: ("D", "Soil", 176, 160, 140), 42: ("D", "Soil", 128, 112, 78)}
if CFG["zone"] == "iron": SLOT.update({23: ("L", "Lawn", 146, 174, 98), 24: ("G", "Grass", 112, 150, 84), 25: ("G", "Grass", 82, 116, 74), 26: ("L", "Lawn", 170, 168, 106), 30: ("L", "Lawn", 120, 152, 92), 31: ("G", "Grass", 140, 168, 98)})   # cooler, drier greens
def grid():
    gx, gz = np.arange(X0 + 2, X1, 4.0), np.arange(Z0 + 2, Z1, 4.0); X, Z = np.meshgrid(gx, gz); H, W, best, bd, rd, td = full(X, Z); P = np.pad(H, 1, mode="edge")
    slope = np.max([abs(P[1:-1, 2:] - H), abs(P[1:-1, :-2] - H), abs(P[2:, 1:-1] - H), abs(P[:-2, 1:-1] - H)], 0) / 4; return gx, gz, X, Z, H, W, best, bd, rd, td, slope, paint(X, Z, H, best, rd, td, slope)

# ================================================================== everything that stands on the ground
RND = random.Random(41); PLACE = dict(forest=119046862395163, iron=122570930330717)[CFG["zone"]]
gy = lambda x, v: round(float(full(np.array([float(x)]), np.array([float(v)]))[0][0]), 1)
inn = lambda x, v, m=12: X0 + m < x < X1 - m and Z0 + m < v < Z1 - m
IN = [p for p in J["places"] if inn(p["pos"][0], p["pos"][2]) and not p["in_cave"] and p["id"] not in ("lifttop", "goatpath", "slagfield")]
def content():
    """Travel, camp, quest, monsters, resources, walls, games, chests: read from the layout file, heights from the chunk's own ground."""
    N = J["nodes"]; M = {}; px, _, pz = N["portal"]; cx, _, cz = N["camp"]; d = math.hypot(cx - px, cz - pz); ux, uz = (cx - px) / d, (cz - pz) / d
    M["portal"] = [px, pz, cx, cz]; M["arrivals"] = [["ZoneArrival_Greenhaven", "Greenhaven", round(px + ux * 25 - uz * 10, 1), round(pz + uz * 25 + ux * 10, 1)], ["ZoneArrival_Any", "*", round(px + ux * 25 + uz * 10, 1), round(pz + uz * 25 - ux * 10, 1)]]
    M["camp"] = [cx, cz]; M["waystones"] = [[w["id"], w["pos"][0], w["pos"][2], round(math.degrees(math.atan2(-(cx - w["pos"][0]), -(cz - w["pos"][2])))) ] for w in J["waystones"] if inn(w["pos"][0], w["pos"][2])]
    M["npc"] = [[n["id"], round(cx + 9, 1), round(cz - 7, 1)] for n in J["npcs"] if inn(n["x"], n["z"]) and math.hypot(n["x"] - cx, n["z"] - cz) < 40]; M["shop"] = [round(cx - 13, 1), round(cz + 4, 1)]
    x0, x1, z0, z1 = min(px, cx) - 34, max(px, cx) + 34, min(pz, cz) - 34, max(pz, cz) + 34; M["safe"] = [round((x0 + x1) / 2), round((z0 + z1) / 2), round(x1 - x0), round(z1 - z0)]
    M["areas"] = [[a["id"], a["x"], a["z"], a["radius"], a.get("height", 40)] for a in J["quest_areas"] if inn(a["x"], a["z"]) and a["id"] not in ("area_lift_top", "area_cave_depths")]
    M["spawns"] = [["Spawn_" + m["id"], m["monster"], m["x"], m["z"], m["count"], m["radius"], *[int(q) for q in m["level"].split("-")], 600 if m["elite"] else 20] for m in J["monsters"] if not m["in_cave"] and inn(m["x"], m["z"])]
    nodes = []
    for p in IN:
        if not p.get("in_1_0", "").startswith("resource:"): continue
        x, _, v = p["pos"]; got = 0
        for k in range(200):
            a, r = RND.uniform(0, 6.28), RND.uniform(6, 17); qx, qz = round(x + r * math.cos(a), 1), round(v + r * math.sin(a), 1); h, w, b, bd, rd, td = (float(q[0]) for q in full(np.array([qx]), np.array([qz])))
            if not inn(qx, qz, 20) or rd < 11 or td < 5 or b < 5 or any(math.hypot(qx - n[1], qz - n[2]) < 7 for n in nodes) or any(math.hypot(qx - t[0], qz - t[1]) < 4 for t in trees): continue
            nodes.append([p["in_1_0"][9:], qx, qz]); got += 1
            if got == 3: break
    M["nodes"] = nodes
    e = HF - 38; F_ = CFG["soft"]; inner = dict(N=F_["N"] > 0, S=F_["S"] > 0, W=F_["W"] > 0, E=F_["E"] > 0)
    lim = dict(N=Z0 + 6 if inner["N"] else -e, S=Z1 - 6 if inner["S"] else e, W=X0 + 6 if inner["W"] else -e, E=X1 - 6 if inner["E"] else e); n, s_, w, e_ = lim["N"], lim["S"], lim["W"], lim["E"]
    M["walls"] = [[("Phase" if inner[k] else "Edge") + "_" + k, *q] for k, q in (("N", (w, n, e_, n)), ("S", (w, s_, e_, s_)), ("W", (w, n, w, s_)), ("E", (e_, n, e_, s_)))]
    clos = []                                                                       # where a path leaves the chunk on an inner side: a thorn wall across it
    for c in z.chains:
        if c["surface"] != "ground": continue
        for a, b in zip(c["pts"], c["pts"][1:]):
            for k, ax, lv in (("N", 1, n + 7), ("S", 1, s_ - 7), ("W", 0, w + 7), ("E", 0, e_ - 7)):
                if inner[k] and (a[ax] - lv) * (b[ax] - lv) <= 0 and a[ax] != b[ax]:
                    t = (lv - a[ax]) / (b[ax] - a[ax]); q = [a[i] + (b[i] - a[i]) * t for i in (0, 1)]
                    if w - 2 < q[0] < e_ + 2 and n - 2 < q[1] < s_ + 2 and all(math.hypot(q[0] - r[0], q[1] - r[1]) > 9 for r in clos): clos.append([round(q[0]), round(q[1]), round(math.degrees(math.atan2(-(b[0] - a[0]), -(b[1] - a[1])))), c["width"]])
    M["closures"] = clos; hedge = []                                                  # a hedge along the whole inner side, so nobody meets an invisible wall
    for k, (a, b) in dict(N=((w, n), (e_, n)), S=((w, s_), (e_, s_)), W=((w, n), (w, s_)), E=((e_, n), (e_, s_))).items():
        if not inner[k]: continue
        L = math.dist(a, b); m = round(L / 14)
        for i in range(m):
            t = (i + .5) / m; x, v = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t; h, wet, *_r = (float(q[0]) for q in full(np.array([x]), np.array([v])))
            if h < CFG["high"][0] and h > -30: hedge.append([round(x, 1), round(v, 1), (0 if k in "NS" else 90) + RND.randrange(-8, 9), round(RND.uniform(1.0, 1.25), 2)])
    M["hedge"] = hedge
    M["games"] = [[g["id"], g["root"][0], g["root"][2], g["radius"], [[p["name"], p["pos"][0], p["pos"][2], {k: p[k] for k in ("Note", "Size") if k in p}] for p in g["points"]]] for g in J["small_games"] if inn(g["root"][0], g["root"][2])]
    M["chests"] = [J["chests"]["game_id"], [[c["name"], c["pos"][0], c["pos"][2]] for c in J["chests"]["points"] if not c["in_cave"] and inn(c["pos"][0], c["pos"][2])]]
    return M
def pieces():
    """Models: this chunk's own, a belt of simple trees just outside its inner sides, and what stands far away but belongs in the first view."""
    P = {}; add = lambda k, x, y, v, yaw, s: P.setdefault(k, []).append([round(x, 1), round(y, 1), round(v, 1), round(yaw) % 360, round(s, 2)])
    CL = ("Cliff", "Edge"); FIRST = dict(forest=("GiantElder",), iron=("ForgeGate", "ForgeCulvert", "Metalfall", "SmokeColumn", "Watchtower", "ChainBridge", "GrandfatherPine"))[CFG["zone"]]
    for it in J["items"]:
        x, y, v = it["pos"]; k = it["kit"]; ins = X0 < x < X1 and Z0 < v < Z1
        if ins:
            if k in ("Boat",): continue
            add(k + ("_Far" if it.get("far") and k in TREES else ""), x, y if k.startswith(CL) or it["group"] in ("hero", "elders") else gy(x, v), v, it["yaw"], it["scale"])
        elif k in TREES and near(x, v, 70): add(k + "_Far", x, y, v, it["yaw"], it["scale"])
        elif k in FIRST: add(k + "_Far" if k == "GiantElder" else k, x, y, v, it["yaw"], it["scale"])
    for i, L_ in (PR.FOREST1 if CFG["zone"] == "forest" else PR.IRON1).items():
        n = z.nodes[i]
        for kit, dx, dz, s in L_:
            x, v = n["x"] + dx, n["z"] + dz
            if kit in PR.ALONG: c = next(c for c in z.chains if i in c["ids"] and c["surface"] == "ground"); q = c["pts"]; k = next(j for j, p in enumerate(q) if math.hypot(p[0] - n["x"], p[1] - n["z"]) < 2); a, b = q[max(0, k - 3)], q[min(len(q) - 1, k + 3)]; yaw = math.degrees(math.atan2(-(b[0] - a[0]), -(b[1] - a[1])))
            elif kit in PR.YAW: yaw = PR.YAW[kit]
            else: yaw = math.degrees(math.atan2(dx, dz)) if dx or dz else 30                  # front (-Z) looks at the place marker
            y = n["y"] - .5 if kit == "OldStoneBridge" else CFG["level"]["Vale river"] + 1 if kit == "LogBridge" else CFG["level"]["Vale river"] - 1.5 if kit == "SunkenBoat" else gy(x, v); add(kit, x, y, v, yaw, s)
    if CFG["zone"] == "iron":
        add("AnvilMountain", 0, 130, -430, 0, 1)
        for w in z.water:
            if w["kind"] == "metal":
                for a, b in zip(w["pts"], w["pts"][1:]):
                    L = math.dist(a, b); m = max(1, round(L / 22))
                    for i in range(m): t = (i + .5) / m; x, v = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t; add("MetalRiver", x, 131 if v < -205 else z.ground_y(x, v) + 1.5, v, math.degrees(math.atan2(-(b[0] - a[0]), -(b[1] - a[1]))), L / m / 22)
    return P
def lua(v):
    if isinstance(v, dict): return "{" + ",".join(f"{k}={lua(q)}" for k, q in v.items()) + "}"
    if isinstance(v, (list, tuple)): return "{" + ",".join(lua(q) for q in v) + "}"
    if isinstance(v, str): return json.dumps(v)
    return "%g" % round(float(v), 2) if abs(v) < 1e6 else str(int(v))
def write(name, lines): open(os.path.join(OUT, name), "w").write("\n".join(lines) + "\n")

if __name__ == "__main__":
    gx, gz, X, Z, H, W, best, bd, rd, td, slope, S = grid(); bad = []
    leak = sum(1 for j in range(1, len(gz) - 1) for i in range(1, len(gx) - 1) if W[j, i] > -90 and H[j, i] < W[j, i] for dj, di in ((0, 1), (0, -1), (1, 0), (-1, 0)) if W[j + dj, i + di] < -90 and H[j + dj, i + di] < W[j, i] - .05)
    if leak: bad.append(f"{leak} leaks")
    if H.max() + 6 > CFG["Y"][1] or H.min() - 6 < CFG["Y"][0]: bad.append(f"ground {H.min():.0f}..{H.max():.0f} outside the written range {CFG['Y']}")
    M = content(); P = pieces(); at = lambda A, x, v: float(A[int(np.clip((v - Z0) // 4, 0, len(gz) - 1)), int(np.clip((x - X0) // 4, 0, len(gx) - 1))])
    things = [("portal", *M["portal"][:2]), ("camp", *M["camp"]), ("shop", *M["shop"])] + [(a[0], a[2], a[3]) for a in M["arrivals"]] + [(w[0], w[1], w[2]) for w in M["waystones"]] + [(n[0], n[1], n[2]) for n in M["npc"]] + [(s[0], s[2], s[3]) for s in M["spawns"]] + [(f"{n[0]} node", n[1], n[2]) for n in M["nodes"]] + [(c[0], c[1], c[2]) for c in M["chests"][1]] + [(g[0], g[1], g[2]) for g in M["games"]]
    for n, x, v in things:
        w_ = (" in water" if at(W, x, v) > -90 and n[:5] != "Chest" else "") + (" steep" if at(slope, x, v) > 0.7 and n[:5] != "Chest" else "")
        if w_: bad.append(f"{n} ({x}, {v}){w_}")
    for s in M["spawns"]:
        m = np.hypot(X - s[2], Z - s[3]) < s[5]
        if H[m].max() - H[m].min() > 4: bad.append(f"{s[0]} ring uneven {H[m].max()-H[m].min():.1f}")
    for k in ("camp", "portal"):
        x, v = M[k][:2]; m = np.hypot(X - x, Z - v) < 18
        if H[m].max() - H[m].min() > 2.5: bad.append(f"{k} ground uneven {H[m].max()-H[m].min():.1f}")
    for c in z.chains:
        if c["surface"] != "ground": continue
        A = np.array([(q[0], q[1]) for q in c["pts"] if X0 + 4 < q[0] < X1 - 4 and Z0 + 4 < q[1] < Z1 - 4])
        if len(A) < 4: continue
        h, _, b_, *_r = full(A[:, 0], A[:, 1])
        for i in range(len(A) - 2):
            d = math.dist(A[i], A[i + 2])
            if d > 4 and min(b_[i:i + 3]) > 6 and math.degrees(math.atan(abs(h[i + 2] - h[i]) / d)) > (18 if c["kind"] == "road" else 30): bad.append(f"steep path {c['ids'][0]}.. at {A[i+1].round()}"); break
    print(NAME, "grid", X.shape, "ground %.1f..%.1f" % (H.min(), H.max()), "| wet cells", int((W > -90).sum()), "| places", len(IN), "spawns", len(M["spawns"]), "nodes", len(M["nodes"]), "closures", len(M["closures"]), "| pieces", sum(map(len, P.values())), "of", len(P), "kinds"); print("  problems:", bad or "none")
    # ---- data for Studio
    rnd = random.Random(7); cells = [(rnd.randrange(len(gz)), rnd.randrange(len(gx))) for _ in range(50)] + [(j, i) for j, i in rnd.sample([tuple(q) for q in np.argwhere(W > -90)], 16)]
    tests = [(float(gx[i]), float(gz[j]), float(H[j, i]), float(W[j, i]), int(S[j, i])) for j, i in cells]; C_ = CFG
    write("02-data.lua", [f"-- {C_['title']}: ground data. Generated by chunk_k.py; do not edit. Run in Edit first; every other step reads it.", "_G.KC={", f'name="{NAME}",place={PLACE},base={BASE},size={SIZE},margin={MAR},lift=2,', f"box={lua([X0, X1, Z0, Z1])},rim={lua([RIM[k] for k in 'NSWE'])},soft={lua([C_['soft'][k] for k in 'NSWE'])},Y={lua(C_['Y'])},", f"high={lua(HIGH)},rock={ROCK},bank={C_['bank']},soil={SOIL},tone={lua(C_['tone'])},",
        f"polys={lua(polys)},", f"pads={lua(pads)},", f"ways={lua(ways)},", f"rings={lua(rings)},", f"special={lua(special)},", f"streams={lua([(hw, q) for _, hw, q in streams])},", f"ponds={lua(ponds)},", f"islets={lua(islets)},", f"trees={lua(trees)},", f"tests={lua(tests)}}}", 'return "ground data in: " .. _G.KC.name'])
    f = lambda v: "{" + ",".join(f"{v[k]}" if isinstance(v[k], str) else f"{v[k]}" for k in range(len(v))) + "}"
    slots = sorted({int(q) for q in np.unique(S)} | {24, 25, 28, 29, 35, 36, 38, 39, 40, 41, 34}); base = dict(L="LeafyGrass", G="Grass", D="Ground", R="Rock")
    write("01-materials.lua", ["-- Ground tones for this zone: the Meadow's painted textures in the zone's colours. Slots 23-63 are free for us. Run in Edit; safe to run again.", 'local MS, T = game:GetService("MaterialService"), workspace.Terrain', "local function mv(name, base, tex, studs) local v = MS:FindFirstChild(name) or Instance.new(\"MaterialVariant\") v.Name = name v.BaseMaterial = base v.ColorMap = \"rbxassetid://\" .. tex v.StudsPerTile = studs v.MaterialPattern = Enum.MaterialPattern.Organic v.Parent = MS end",
        'mv("FL_GroundGrass", Enum.Material.Grass, 103219366624004, 24) mv("FL_GroundLawn", Enum.Material.LeafyGrass, 103219366624004, 24) mv("FL_GroundSoil", Enum.Material.Ground, 76526307257046, 20) mv("FL_GroundRock", Enum.Material.Rock, 80970904371520, 28)',
        "for _, s in {"] + ["\t{ %d, Enum.Material.%s, \"FL_Ground%s\", %d, %d, %d }," % (k, base[SLOT[k][0]], SLOT[k][1], *SLOT[k][2:]) for k in slots] + ["} do T:SetMaterialSlot(s[1], s[2], s[3], Color3.fromRGB(s[4], s[5], s[6])) end", f'return "{len(slots)} ground tones set"'])
    AL = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"; n = SIZE // 20 + 1; ax = -SIZE / 2 + np.arange(n) * 20.0; FH = np.array([[z.ground_y(x, v) for x in ax] for v in ax]); q = np.clip(np.round((FH + 120) * 8), 0, 4095).astype(int)
    SL = [24, 25, ROCK, 36, 34, 35, 38, 39, 40, 41]; gzz, gxx = np.gradient(FH, 20); sl = np.hypot(gxx, gzz); FX, FZ = np.meshgrid(ax, ax)
    if C_["zone"] == "forest": sidx = np.where(((FX - 575) / 200) ** 2 + ((FZ + 130) / 395) ** 2 < 1, 4, np.where(np.hypot(FX, FZ + 490) < 120, 5, 1)); sidx = np.where(sl > 1.1, 2, sidx)
    else: sidx = np.where(FH > 112, 3, np.where(FH > 44, np.where(FX > 0, 6, 7), np.where((abs(FX) < 95) & (FZ < 250), 8, np.where(FX < -120, 1, 0)))); sidx = np.where((sl > 1.1), np.where(FX > 0, 6, 7), sidx)
    dec = lambda j, i: q[j, i] / 8 - 120
    def far_at(x, v): u, w = np.clip((x + SIZE / 2) / 20, 0, n - 1.001), np.clip((v + SIZE / 2) / 20, 0, n - 1.001); i, j = int(u), int(w); a, b = u - i, w - j; return (dec(j, i) * (1 - a) + dec(j, i + 1) * a) * (1 - b) + (dec(j + 1, i) * (1 - a) + dec(j + 1, i + 1) * a) * b, SL[sidx[int(w + .5), int(u + .5)]]
    ft = [(x, v, *far_at(x, v)) for x, v in [(rnd.randrange(-SIZE // 8, SIZE // 8) * 4 + 2, rnd.randrange(-SIZE // 8, SIZE // 8) * 4 + 2) for _ in range(40)]]
    write("03-far-data.lua", ["-- Heights of the whole zone at 20 studs, two characters each, and one ground tone per point. Generated by chunk_k.py.", "_G.KFAR={", f"n={n},step=20,slots={lua(SL)},", 'h="' + "".join(AL[k // 64] + AL[k % 64] for k in q.ravel()) + '",', 's="' + "".join(AL[k] for k in sidx.ravel()) + '",', f"tests={lua(ft)}}}", 'return "far data in"'])
    write("05-map-data.lua", ["-- Travel, camp, quest areas, spawns, resources, walls, games, chests. Generated by chunk_k.py from the zone plan; do not edit.", "_G.KM={"] + [f"{k}={lua(v)}," for k, v in M.items()] + ["}", 'return "map data in"'])
    write("06-pieces-data.lua", ["-- Models by name: x, y, z, yaw, scale. Generated by chunk_k.py; do not edit.", "_G.KP={"] + [f"{k}={lua(v)}," for k, v in sorted(P.items())] + ["}", 'return "pieces data in"'])
    json.dump({k: len(v) for k, v in sorted(P.items())}, open(os.path.join(OUT, "pieces-count.json"), "w"), indent=1); np.savez_compressed(os.path.join(OUT, "preview.npz"), H=H, W=W, S=S)
    # ---- preview
    img = np.zeros(S.shape + (3,)); [img.__setitem__(S == k, v[2:]) for k, v in SLOT.items()]; g1, g2 = np.gradient(H, 4); img *= np.clip(1.0 + (g2 * 0.5 + g1 * 0.35) * 0.9, 0.6, 1.3)[..., None]; img[(W > -90) & (H < W)] = (52, 140, 172); k = 8
    big = np.kron(np.clip(img, 0, 255).astype(np.uint8), np.ones((k, k, 1), np.uint8)); w_, h_ = big.shape[1], big.shape[0]; ppx = lambda x: (x - X0) * k / 4 + 10; ppz = lambda v: (v - Z0) * k / 4 + 50
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w_+20}" height="{h_+90}" viewBox="0 0 {w_+20} {h_+90}" font-family="Helvetica"><rect width="{w_+20}" height="{h_+90}" fill="#F6F1E4"/><text x="10" y="32" font-size="22" font-weight="bold" fill="#3A3226">{html.escape(C_["title"])}</text>', f'<image x="10" y="50" width="{w_}" height="{h_}" xlink:href="data:image/png;base64,{base64.b64encode(png(big)).decode()}"/>']
    for kit, L_ in P.items():
        for x, y, v, yaw, s in L_:
            b = kit.replace("_Far", "")
            if not (X0 < x < X1 and Z0 < v < Z1): continue
            if b in TREES: o.append(f'<circle cx="{ppx(x):.0f}" cy="{ppz(v):.0f}" r="{TREES[b][0]*s*2:.1f}" fill="{"#8DB455" if "Birch" in b else "#24604A" if "Fir" in b or "Pine" in b else "#2E6B34"}" fill-opacity="{.45 if kit.endswith("_Far") else .75}" stroke="#17301f" stroke-opacity=".5"/>')
            elif b.startswith(("Cliff", "Edge")): ww = (17 if b == "CliffWall" else 50) * s; o.append(f'<g transform="translate({ppx(x):.0f},{ppz(v):.0f}) rotate({-yaw})"><rect x="{-ww:.0f}" y="-6" width="{2*ww:.0f}" height="12" rx="5" fill="{"#4A3B2A" if "Edge" in b else "#6E6459"}" fill-opacity=".85"/></g>')
            elif b in PR.MODELS and PR.MODELS[b][0] in (1, 3): o.append(f'<rect x="{ppx(x)-6:.0f}" y="{ppz(v)-6:.0f}" width="12" height="12" rx="2" transform="rotate({-yaw} {ppx(x):.0f} {ppz(v):.0f})" fill="#C98B4B" stroke="#231E17" stroke-width="1.3"/>')
            elif b.startswith("Boulder"): o.append(f'<circle cx="{ppx(x):.0f}" cy="{ppz(v):.0f}" r="{5*s:.1f}" fill="#8D8A84" stroke="#333" stroke-width=".8"/>')
    for s in M["spawns"]: o.append(f'<circle cx="{ppx(s[2])}" cy="{ppz(s[3])}" r="{s[5]*2}" fill="none" stroke="#B0291F" stroke-width="2.4" stroke-dasharray="6 4"/>'); shade_text(o, ppx(s[2]), ppz(s[3]) + 4, z.short.get(s[1]) + f" x{s[4]}, lv {s[6]}-{s[7]}", 12, "#8E1C14")
    for r, x, v in M["nodes"]: o.append(f'<rect x="{ppx(x)-4}" y="{ppz(v)-4}" width="8" height="8" fill="#E9F06A" stroke="#231E17"/>')
    for n_, x0, v0, x1, v1 in M["walls"]: o.append(f'<line x1="{ppx(x0)}" y1="{ppz(v0)}" x2="{ppx(x1)}" y2="{ppz(v1)}" stroke="{"#C2362E" if n_[:5] == "Phase" else "#231E17"}" stroke-width="3" stroke-dasharray="{"12 8" if n_[:5] == "Phase" else "none"}"/>')
    for x, v, a, sc in M["hedge"]: o.append(f'<g transform="translate({ppx(x):.0f},{ppz(v):.0f}) rotate({-a})"><rect x="{-15*sc:.0f}" y="-5" width="{30*sc:.0f}" height="10" rx="5" fill="#5B2F3A" stroke="#fff" stroke-width=".8"/></g>')
    for x, v, a, wd in M["closures"]: o.append(f'<circle cx="{ppx(x)}" cy="{ppz(v)}" r="11" fill="#7A2F2A" stroke="#fff" stroke-width="2"/>')
    CH = {(c[1], c[2]): c[0][6:] for c in M["chests"][1]}
    for p in IN:
        x, _, v = p["pos"]; o.append(f'<circle cx="{ppx(x)}" cy="{ppz(v)}" r="7" fill="{TYPES[p["type"]][0]}" stroke="#231E17" stroke-width="1.6"/>'); shade_text(o, ppx(x), ppz(v) + 22, p["name"] + (f"  (chest {CH[(x, v)]})" if (x, v) in CH else ""), 13)
    o.append(f'<text x="10" y="{h_+76}" font-size="14" fill="#3A3226">Red dashes: temporary walls to later chunks. Dark red bars: a thorn hedge along them; dots mark closed paths. Yellow: herbs, wood, ore. Orange: props. {X1-X0} x {Z1-Z0} studs, north up.</text></svg>'); pth = os.path.join(OUT, "preview"); open(pth + ".svg", "w").write("\n".join(o)); shot(pth, w_ + 20, h_ + 90, zoom=1.0)
