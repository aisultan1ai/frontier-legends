"""Nature kit v3 on Meadow chunk 2 (session H, 2026-12-24). Rows for 06-08-kit-place-*.lua, same row format as the slice.

    python place_kit_c2.py            writes 06-, 07-, 08-kit-place-*.lua and kit-preview.png

Row: x,z,yaw,scale (snaps to the terrain) or, for a name with *, x,z,yaw,y,sx,sy,sz,sink (sink -1: y is final).
Yaw holds the 180 degrees the GLB import needs. Trees, boulders and the upper cliffs come from meadow_v4_layout.json;
bushes, flowers, grass, reeds and the edge woods are sampled here round the paths, with everything the game uses kept free.
"""
import collections, json, math, os, random
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); V4 = os.path.join(HERE, "..", ".."); ROOT = os.path.abspath(os.path.join(V4, "..", "..", ".."))
Z = json.load(open(os.path.join(V4, "meadow_v4_layout.json"), encoding="utf-8"))
M = json.load(open(os.path.join(ROOT, "models", "nature-v3", "kit", "manifest.json"), encoding="utf-8"))
G = np.load(os.path.join(HERE, "preview.npz")); H, W, S = G["H"], G["W"], G["S"]
R = random.Random(2412)
def dims(p): ps = M[p]["parts"]; return [max(q["min"][a] + q["size"][a] for q in ps) - min(q["min"][a] for q in ps) for a in range(3)]
D = {k: dims(k) for k in M if "parts" in M[k]}
TREE_H = {"OakS": 12, "OakM": 20, "OakL": 30, "BirchS": 13, "BirchM": 20, "BirchL": 28, "FirM": 24, "FirL": 36}
BOULDER = {"BoulderA": ("BoulderC", (7, 6, 6)), "BoulderB": ("BoulderB", (6, 4, 5)), "BoulderC": ("BoulderA", (3, 2, 3)), "BoulderD": ("BoulderD", (8, 3, 7))}

# ---- what must stay free: (x, z, radius)
SPAWN = [(m["x"], m["z"], m["radius"] + 3) for m in Z["monsters"] if -215 < m["x"] < 185 and -160 < m["z"] < 600]
EVENT = [(e["x"], e["z"], e["radius"]) for e in Z["event_sites"]]
PROPS = [(0, 365, 17), (0, 340, 26), (18, 340, 6), (-18, 340, 6), (-48, 314, 24), (-30, 320, 8), (-10, 330, 6), (-69, 300, 10), (-76, 308, 8),   # portal, arrival, camp
    (45, 330, 13), (40, 110, 13), (-160, -26, 12), (-196, -31, 9),                                                                    # Waystones, H_DevStart
    (-174, 160, 25), (5, 268, 7), (0, 250, 10), (180, 300, 7), (-164, -14, 9), (112, 302, 21), (20, -146, 14), (72, 18, 19),          # bridge, signpost, well, jetty, stone circle, ruin
    (-203, 146, 13), (-149, -144, 7), (157, -146, 15), (-96, 298, 4), (-96, 288, 4), (-96, 308, 4), (-92, 338, 4), (-92, 330, 4), (-92, 347, 4), (-90, 279, 4), (-90, 288, 4), (-90, 270, 4),
    (-12, 351, 3), (14, 319, 3), (-14, 289, 3), (28, 342, 4), (-64, 342, 4), (-84, 310, 4), (-150, 262, 6), (182, 127, 4), (-200, 147, 7), (25, -150, 8), (13, -149, 7),
    (-102, 344, 11), (6, -62, 15), (48, 186, 8), (52, 189, 5), (142, 118, 10), (118, -52, 10), (122, -48, 5), (28, 560, 9), (34, 565, 5), (77, 10, 5), (127, 525, 5), (172, 402, 12), (-198, 498, 9), (-184, 300, 7), (-46, -122, 8)]
HERB = [(-160, 148, 5), (-146, 116, 5), (-132, 44, 5), (-120, -20, 5), (-60, 150, 5), (-40, 170, 5), (60, 70, 5), (120, 85, 5), (180, 115, 5)]
ALL = SPAWN + EVENT + PROPS + HERB
WAYS = [(w["width"] / 2 if w["kind"] == "ride" else 3.0, [(p[0], p[2]) for p in w["line"]]) for w in Z["ways"] if w.get("name") != "Rope climb"]
WAYS = [(h, P) for h, P in WAYS if any(-230 < x < 200 and -170 < z < 610 for x, z in P)]
def seg(x, z, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]; t = max(0, min(1, ((x - a[0]) * dx + (z - a[1]) * dz) / max(1e-9, dx * dx + dz * dz)))
    return math.hypot(x - a[0] - t * dx, z - a[1] - t * dz)
def road(x, z): return min(seg(x, z, a, b) - h for h, P in WAYS for a, b in zip(P, P[1:]))       # studs outside the nearest path edge
def cell(x, z): return int(np.clip((z + 152) // 4, 0, 185)), int(np.clip((x + 208) // 4, 0, 95))
def wet(x, z, r=0):
    j, i = cell(x, z); k = int(math.ceil(r / 4)); return bool((W[max(0, j - k):j + k + 1, max(0, i - k):i + k + 1] > -90).any())
def steep(x, z): j, i = cell(x, z); a = H[max(0, j - 1):j + 2, max(0, i - 1):i + 2]; return (a.max() - a.min()) / 8
def free(x, z, r, zones=ALL): return all(math.hypot(x - a, z - b) >= q + r for a, b, q in zones)
def sight(x, z, r):                                                                               # arrival view to the giant oak stays open
    d = -(x * 335 + (z - 352) * 483) / 588.0; off = abs(x * 483 - (z - 352) * 335) / 588.0; return not (0 < d < 330 and off < 15 + r)

rows, solid, tris, dropped = [], [], 0, collections.Counter()
def put(piece, x, z, s, yaw=None, r=0.0, full=None):
    global tris
    yaw = R.uniform(0, 360) if yaw is None else yaw; rows.append((piece, round(x, 1), round(z, 1), round(yaw) % 360, s, full)); tris += M[piece]["tris"]
    if r: solid.append((x, z, r))
def gap(x, z, r): return all(math.hypot(x - a, z - b) >= r + q for a, b, q in solid)
def tree(kind, x, z, sc=1.0, far=False, force=False):
    s = TREE_H[kind] / D[kind][1] * sc; crown = max(D[kind][0], D[kind][2]) * s / 2; trunk = 1.2 + 1.2 * s
    if not force and (road(x, z) < 4 + trunk or not free(x, z, min(crown * 0.55, 6)) or wet(x, z, 5) or not sight(x, z, crown * 0.7) or not gap(x, z, 3)): dropped[kind] += 1; return False
    p = kind + "_far" if far and kind + "_far" in M else kind; put(p, x, z, TREE_H[kind] / D[kind][1] * sc if not far else TREE_H[kind] / D[p][1] * sc, r=trunk + 1.5); return True
def boulder(kind, x, z, sc, yaw=None):
    p, (w, h, d) = BOULDER[kind]; r = max(w, d) * sc / 2
    if road(x, z) < r + 1.5 or not free(x, z, r + 1) or wet(x, z) or not gap(x, z, r * 0.7): dropped[kind] += 1; return False
    s = (w / D[p][0] * sc, h / D[p][1] * sc, d / D[p][2] * sc); put(p, x, z, None, yaw, r, (0, *s, 0.22 * h * sc)); return True
def bush(kind, x, z, s, edge=False):
    r = max(D[kind][0], D[kind][2]) * s / 2
    if not edge and (road(x, z) < r * 0.8 + 1 or not free(x, z, r * 0.8) or wet(x, z, 2) or not gap(x, z, r * 0.55) or not sight(x, z, 0)): dropped[kind] += 1; return False
    put(kind, x, z, s, r=r * 0.6); return True
def plant(kind, x, z, s, zones=ALL):
    if road(x, z) < 1.6 or not free(x, z, 1.2, zones) or S[cell(x, z)] == 27 or steep(x, z) > 0.8 or not gap(x, z, 0.3): return False
    if (kind == "Reeds") != wet(x, z): return False
    put(kind, x, z, s); return True

# ---- 1. trees of the plan, then a few set pieces
inbox = lambda p, m=0: -203 + m < p[0] < 173 - m and -138 < p[2] < 587
for it in Z["items"]:
    if it["kit"] in TREE_H and inbox(it["pos"]): tree(it["kit"], it["pos"][0], it["pos"][2], it["scale"])
tree("BirchL", 13, 476, 1.05); tree("OakL", 134, 519, 1.2, force=True)                             # Kite Tree, Picnic Oak
for k, x, z, s in [("BirchL", 160, 306, 1), ("OakM", 168, 326, 1.05), ("BirchM", 153, 322, 1), ("OakM", 150, 292, 1), ("BirchM", 166, 290, .95), ("OakL", 88, 326, .95), ("BirchM", 98, 337, .95), ("OakM", 62, 352, .95), ("BirchL", 70, 338, .9),
                   ("BirchM", -84, 366, 1), ("OakM", -110, 372, 1), ("OakL", -112, 306, 1), ("BirchM", -108, 286, 1), ("OakM", -92, 124, .95), ("OakS", 104, 38, 1.1), ("OakM", 66, 148, 1), ("BirchM", 46, 372, .9), ("BirchL", -168, 262, 1)]: tree(k, x, z, s)

# ---- 2. rocks of the plan
for it in Z["items"]:
    if it["kit"] in BOULDER and it["pos"][0] > -203 and inbox(it["pos"]): boulder(it["kit"], it["pos"][0], it["pos"][2], it["scale"] * 1.15, it["yaw"])

# ---- 3. rock faces: west scarp beside the Rock Gate, outer faces of the two gate banks and of the wolf bank. Two steps, each with its own turf.
def cliff(kind, x, z, face, y0, top, w, d):                                                       # face: compass yaw of the front, -90 looks east
    put(kind, x, z, None, face + 180, 3, (y0, w / D[kind][0], (top - y0) / D[kind][1], d / D[kind][2], -1))
def step(xf, zs, y0, tops, kinds, w=17.5, d=9):
    for n, z in enumerate(zs): cliff(kinds[n % len(kinds)], xf + R.uniform(-1.1, 1.1), z, -90 + R.uniform(-9, 9), y0, tops[n % len(tops)] + R.uniform(-.8, .8), w * R.uniform(.96, 1.06), d)
step(-190.5, [-146, -131, -117], 0, [15, 17, 14], ["CliffWallB", "CliffWall"])
step(-196.5, [-150, -136, -122.5], 8, [28.6, 29.4, 29], ["CliffTall", "CliffWall", "CliffTall"])
step(-198.5, [-79.5, -66, -53.5], 0, [16.6, 17.6, 15.2], ["CliffWall", "CliffWallB"], 15.5, 9)
step(-199.5, [-13.5, 2, 17, 32, 47], 0, [11.5, 13.5, 15.5, 14.5, 12.5], ["CliffWallB", "CliffWall"])
step(-208.5, [-6, 9, 25, 40, 55], 8, [22, 31, 33.4, 32.6, 32.8], ["CliffWall", "CliffTall", "CliffTall"], 17.5, 11)
for x, z, s in [(-184, -138, 1), (-185.5, -108, .9), (-191.5, -87, .8), (-191, -60, .9), (-193.5, -6, .9), (-194, 24, .8), (-194.5, 54, 1.1)]:
    boulder(R.choice(["BoulderA", "BoulderB"]), x, z, s); boulder("BoulderC", x + R.uniform(1, 3), z + R.choice([-5, 5]), 1)

# ---- 4. living edges in place of the old hedges: thick bushes, trees behind, some rock
def edge(points, rowgap):
    for x, z in points:
        k = R.choice(["BushRound", "BushRound", "BushFlower", "BushLow"]); bush(k, x + R.uniform(-1.2, 1.2), z + R.uniform(-1, 1), {"BushRound": .92, "BushFlower": 1.05, "BushLow": .78}[k] * R.uniform(.9, 1.15), edge=True)
clearw = lambda z: abs(z - 146) > 12
edge([(-201.5, z) for z in np.arange(66, 420, 9.2) if clearw(z)], 9); edge([(-208, z) for z in np.arange(70, 420, 17) if clearw(z)], 17)
edge([(-203.5, z) for z in np.arange(424, 580, 8.6)], 9); edge([(173.5, z) for z in np.arange(424, 580, 8.6)], 9)
edge([(x, 580 + 2.5 * math.sin(x / 13)) for x in np.arange(-196, 172, 11.5)], 11)
for z in np.arange(72, 420, 24):
    if clearw(z): tree(R.choice(["BirchM", "OakM", "FirM", "OakS"]), -207.5 + R.uniform(-2, 2), z + R.uniform(-4, 4), R.uniform(.85, 1.05), force=True)
for z in np.arange(432, 584, 21): tree(R.choice(["OakM", "BirchM", "OakL"]), -209 + R.uniform(-2, 1), z, R.uniform(.9, 1.05), force=True); tree(R.choice(["OakM", "BirchM", "OakL"]), 179 + R.uniform(-1, 2), z + 6, R.uniform(.9, 1.05), force=True)
for n, x in enumerate(np.arange(-200, 178, 15.5)): tree(["OakL", "FirL", "BirchL", "OakM", "FirM"][n % 5], x + R.uniform(-4, 4), 597 + R.uniform(-3, 6), R.uniform(.95, 1.15), far=True, force=True)

# ---- 5. bushes at the feet of trees and rocks
for x, z, r in list(solid):
    if -198 < x < 168 and -138 < z < 572 and R.random() < .42:
        a = R.uniform(0, 6.28); k = R.choice(["BushRound", "BushFlower", "BushLow"]); bush(k, x + math.cos(a) * (r + 3.5), z + math.sin(a) * (r + 3.5), {"BushRound": .6, "BushFlower": .72, "BushLow": .36}[k] * R.uniform(.88, 1.15))

# ---- 6. flowers in drifts, grass at rocks and path edges, reeds in the shallows
FL = {"FlowersDaisy": .9, "FlowersButtercup": 1.35, "FlowersBlue": 1.45, "FlowersPink": 1.45}
def drift(kind, x, z, n, rad, zones=ALL):
    for _ in range(n * 4):
        if n <= 0: break
        a, q = R.uniform(0, 6.28), rad * math.sqrt(R.random())
        if plant(kind, x + math.cos(a) * q * 1.35, z + math.sin(a) * q, FL[kind] * R.uniform(.85, 1.2), zones): n -= 1
drift("FlowersDaisy", 88, 394, 34, 19); drift("FlowersDaisy", 62, 384, 8, 7); drift("FlowersButtercup", -100, 548, 9, 9); drift("FlowersPink", -76, 531, 9, 8); drift("FlowersBlue", -96, 530, 9, 7)
for k, x, z, n, r in [("FlowersDaisy", 16, 382, 8, 5), ("FlowersPink", -20, 372, 6, 4), ("FlowersBlue", 27, 318, 6, 4), ("FlowersDaisy", -30, 292, 7, 5), ("FlowersButtercup", 18, 290, 6, 4), ("FlowersPink", 64, 326, 6, 4), ("FlowersDaisy", 13, 276, 6, 4), ("FlowersBlue", -170, -44, 6, 4), ("FlowersDaisy", -168, -20, 6, 4)]: drift(k, x, z, n, r)
centres = []
for _ in range(6000):
    x, z = R.uniform(-192, 168), R.uniform(-134, 570); q = road(x, z)
    if len(centres) >= 40: break
    if 2.5 < q < 11 and free(x, z, 3) and not wet(x, z, 4) and all(math.hypot(x - a, z - b) > 34 for a, b in centres): centres.append((x, z)); drift(R.choice(list(FL)), x, z, R.randint(4, 7), R.uniform(3, 4.5))
g = 0
for x, z, r in R.sample(solid, len(solid)):
    if g >= 95: break
    if -196 < x < 168 and -138 < z < 570 and R.random() < .6:
        for _ in range(2):
            a = R.uniform(0, 6.28); k = R.choice(["GrassA", "GrassA", "GrassB", "GrassC"]); g += plant(k, x + math.cos(a) * (r + 1.4), z + math.sin(a) * (r + 1.4), {"GrassA": 1.5, "GrassB": 1.3, "GrassC": .85}[k] * R.uniform(.85, 1.15))
shore = [(x, z) for j in range(1, 185) for i in range(1, 95) if W[j, i] > -90 and (W[j - 1:j + 2, i - 1:i + 2] < -90).any() for x, z in [(-206 + 4 * i, -150 + 4 * j)]]
R.shuffle(shore); n = 0; used = []
for x, z in shore:
    if n >= 48: break
    if road(x, z) > 5 and free(x, z, 1.5) and all(math.hypot(x - a, z - b) > 17 for a, b in used):
        used.append((x, z)); n += sum(plant("Reeds", x + R.uniform(-1.8, 1.8), z + R.uniform(-1.8, 1.8), R.uniform(.85, 1.1)) for _ in range(4))

# ---- 7. second pass after the first look (08-kit-place-3.lua): rock where bare terrain still showed, more daisies
FIRST = len(rows)
def face(kind, x, z, f, y0, top, w, d=8): cliff(kind, x, z, f + R.uniform(-4, 4), y0, top, w, d)
for k, z, y0, top in [("CliffWallB", -139, 4, 22.4), ("CliffWall", -124, 4, 21.6), ("CliffWallB", -111.5, 2, 19.2)]: face(k, -193.4, z, -90, y0, top, 16.5, 9)       # wolf bank, middle step
face("CliffWall", -189.5, -160.5, -90, 0, 16.2, 17); face("CliffTall", -196.3, -164.5, -90, 8, 28.4, 17.5, 10)
for k, z, top in [("CliffWallB", 63, 13), ("CliffWall", 77.5, 10.8)]: face(k, -205.8, z, -90, 0, top, 16.5)                                                        # west scarp runs out into the green slope
for k, z, top in [("CliffWall", 206, 15.2), ("CliffWallB", 221, 18), ("CliffWall", 236.5, 17), ("CliffWallB", 251.5, 18.4)]: face(k, -204.4 if z == 206 else -206.6, z, -90, -5, top, 17.5, 10)  # bare bank over the brook
face("CliffWall", -248.7, -109.6, 180, 0, 15.8, 13.5, 7); face("CliffWallB", -223, -109.8, 180, 0, 15.6, 12.5, 7)                                                   # slice, north bank gaps
face("CliffWallB", -210.6, -86, 90, 0, 14.6, 13, 7); face("CliffWall", -210.6, -76.5, 90, 0, 16.6, 13, 7)                                                           # slice, inner side of the gate bank
face("CliffWall", -211, -121, 90, 13, 28.6, 16); face("CliffWallB", -206.5, -113.2, 180, 10, 27.4, 13, 7); face("CliffWallB", -211, -136, 90, 13, 28.2, 16); face("CliffWall", -211, -150, 90, 13, 28.8, 16)
FL["FlowersDaisy"] = 1.55; drift("FlowersDaisy", 88, 394, 30, 18); FL["FlowersDaisy"] = 1.3
NEAR = [q for q in ALL if q != (0, 340, 26)] + [(0, 340, 13)]
for k, x, z, n, r in [("FlowersDaisy", 25, 331, 8, 4), ("FlowersDaisy", -25, 338, 7, 4), ("FlowersButtercup", 19, 353, 6, 3), ("FlowersBlue", -23, 353, 6, 3), ("FlowersPink", 17, 304, 6, 3.5)]: drift(k, x, z, n, r, NEAR)
rows.append(("CliffWallB", -211, -68.5, 272, None, (0, .6, 1.16, .71, -1))); tris += M["CliffWallB"]["tris"]

rows = [(r[0], 135, 530, *r[3:]) if r[0] == "OakL" and r[1:3] == (134, 519) else r for r in rows]      # the trunk stood on the trail

# ---- output
def pack(rs):
    by = collections.OrderedDict()
    for p, x, z, yaw, s, full in rs:
        by.setdefault(p + ("*" if full else ""), []).append(f"{x:g},{z:g},{yaw}," + (",".join([f"{full[0]:g}", *(f"{round(v * 100)}" for v in full[1:4]), f"{round(full[4], 2):g}"]) if full else f"{round(s * 100)}"))
    t = "\n".join(k + "|" + ";".join(v) for k, v in by.items()); vals = [float(v) for l in t.split("\n") for r in l.split("|")[1].split(";") for v in r.split(",")]
    return t, round(sum(vals), 2), len(rs)
GROW = """-- first: the daisies of 07 were lost in the grass, so they grow by half (once)
for _,p in workspace.Map.Dressing.C2_Nature.Plant:GetChildren() do if p.Name=="FlowersDaisy" and not p:GetAttribute("Grown") then local cf=p:GetPivot() p.Size*=1.5 p.PivotOffset=CFrame.new(p.PivotOffset.Position*1.5) p:PivotTo(cf) p:SetAttribute("Grown",true) end end
"""
if __name__ == "__main__":
    big = [r for r in rows[:FIRST] if r[0].startswith(("Cliff", "Oak", "Birch", "Fir", "Boulder"))]; small = [r for r in rows[:FIRST] if r not in big]
    code = open(os.path.join(HERE, "kit-place.template.lua"), encoding="utf-8").read()
    for name, rs in (("06-kit-place-1.lua", big), ("07-kit-place-2.lua", small), ("08-kit-place-3.lua", rows[FIRST:])):
        t, total, n = pack(rs); pre = GROW if name[:2] == "08" else ""; open(os.path.join(HERE, name), "w", encoding="utf-8", newline="\n").write(pre + code.replace("@DATA@", t).replace("@SUM@", f"{total:g}" if total == int(total) else repr(total)).replace("@COUNT@", str(n)))
    print(len(rows), "pieces,", tris, "triangles; dropped", dict(dropped)); print(collections.Counter(r[0] for r in rows)); print("reeds", n, "flower drifts", len(centres))
    from PIL import Image, ImageDraw
    k = 3; im = Image.new("RGB", (410 * k, 770 * k), (128, 170, 84)); d = ImageDraw.Draw(im); q = lambda x, z: ((x + 222) * k, (z + 156) * k)
    for j, i in np.argwhere(W > -90): a = q(-208 + 4 * i, -152 + 4 * j); d.rectangle([*a, a[0] + 4 * k, a[1] + 4 * k], fill=(50, 130, 190))
    for h, P in WAYS: d.line([q(*p) for p in P], fill=(205, 175, 125), width=int(h * 2 * k))
    for a, b, r in ALL: d.ellipse([*q(a - r, b - r), *q(a + r, b + r)], outline=(180, 40, 40), width=2)
    for p, x, z, yaw, s, full in rows:
        sc = s or full[1]; r = max(D[p][0], D[p][2]) * sc / 2; c = {"C": (110, 110, 118), "O": (30, 95, 40), "F": (20, 80, 70), "R": (90, 110, 20), "G": (170, 215, 60)}.get(p[0], (0, 0, 0))
        if p.startswith("Birch"): c = (75, 140, 45)
        if p.startswith("Bush"): c = (50, 120, 60)
        if p.startswith("Boulder"): c = (150, 150, 150)
        if p.startswith("Flowers"): c = {"D": (255, 255, 255), "u": (250, 220, 40), "l": (110, 120, 240), "P": (245, 130, 190)}["u" if "Butter" in p else "l" if "Blue" in p else p[7]]; r = 1.2
        d.ellipse([*q(x - r, z - r), *q(x + r, z + r)], fill=c)
    im.save(os.path.join(HERE, "kit-preview.png"))
