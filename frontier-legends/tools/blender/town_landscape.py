"""Greenhaven surrounding landscape (round town v4): heightmap + material map for H's slot C, plus a Blender preview.

    blender --background --factory-startup --python tools/blender/town_landscape.py -- concepts/25-town/landscape
    env LS_DATA=models/town/landscape  -> also write the terrain data (heights, materials, features)
    env LS_VIEWS=gate-N,overview       -> render only these views (LS_VIEWS=none: no renders)

Square 1300 x 1300 studs centred on the obelisk (-230, 230): X -880..420, Z -420..880, 2 studs per sample (650 x 650).
Heights are local studs above the town ground (Roblox y 2). Inside r 236 the town is left alone (writer skips it).
  * every side rolls gently out to r 620 and rises to meet G's horizon near ring (raycast against Horizon_*.glb), then
    runs under it (min(ring - 1.5)), so the ring's hills grow out of the terrain;
  * N: golden field strips round the N road, a 5-sail mill on a knoll (bearing 14, r 452);
  * E: a dark forest wall from r ~318 (tree list in features; the road runs into it);
  * W: the river 30-60 outside the wall from the NW hills round W-SW and away SW, a stone bridge on the W road;
  * S: a low rise in haze with a row of round ruin arches across the view (bearing 180, r ~455);
  * SE: a lake (bearing 138, r ~410);
  * roads 16 wide ~100 studs out of each gate (cobbles for the first 18), trails on to the mill and the ruins;
  * within 60 of a gate nothing above 25 (checked), no dips at the wall foot.
Water: the beds are carved (river / lake level = local -2, Roblox y 0); fill them with Air -> Water below y 0.
"""

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_horizon as HZ  # noqa: E402  (library import; parses the same <out_dir> argument)
import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector, noise  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

TL, K, L = HZ.TL, HZ.K, HZ.L
OUT = HZ.OUT
ROOT = HZ.ROOT
DATA = os.environ.get("LS_DATA")
VIEWS_ONLY = os.environ.get("LS_VIEWS")

CX, CZ = -230.0, 230.0
assert (HZ.CX, HZ.CZ) == (CX, CZ), "town_horizon must be centred on the obelisk"
HALF = 650.0
STEP = 2.0
N = int(2 * HALF / STEP)            # 650
H_MIN, H_MAX = -10.0, 118.0         # local studs -> Roblox y -8 .. 120 (region centre y 56, size 128)
WATER = -2.0                        # local water level (Roblox y 0)
TOWN_R = 236.0                      # writer leaves r < TOWN_R alone
GATES = {"N": 0.0, "E": 90.0, "S": 180.0, "W": 270.0}
GATE_R = 228.2

# Roblox terrain materials: id, colormap key colour (Studio's index), preview colour (Greenhaven look)
MATS = {
    "Grass": (0, (106, 127, 63), (112, 146, 70)),
    "LeafyGrass": (1, (115, 132, 74), (92, 128, 64)),
    "Ground": (2, (102, 92, 59), (128, 108, 78)),
    "Sand": (3, (143, 126, 95), (196, 178, 136)),
    "Mud": (4, (58, 46, 36), (82, 70, 56)),
    "Rock": (5, (102, 108, 111), (122, 124, 122)),
    "Cobblestone": (6, (132, 123, 90), (150, 140, 118)),
    "Salt": (7, (198, 189, 181), (222, 186, 92)),     # recoloured gold: the wheat fields (MaterialColors Salt)
}
MAT_BY_ID = {v[0]: k for k, v in MATS.items()}
WHEAT = (222, 186, 92)

rng = random.Random(23)


def ss(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def adiff(b, b0):
    return (b - b0 + 180.0) % 360.0 - 180.0


def polar(b, r):
    """bearing (deg, clockwise from north) + radius -> local (lx, lz); north = -Z."""
    a = math.radians(b)
    return (r * math.sin(a), -r * math.cos(a))


def table(b, pts):
    """Periodic linear interpolation of (bearing, value) pairs."""
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return np.interp(b % 360.0, xs, ys)


def catmull(ctrl, per=12):
    pts = [ctrl[0]] + ctrl + [ctrl[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = (np.array(pts[i + k]) for k in (-1, 0, 1, 2))
        for s in np.linspace(0, 1, per, endpoint=False):
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s * s
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * s ** 3))
    out.append(np.array(ctrl[-1]))
    return np.array(out)


def poly_dist(X, Z, P):
    """Distance of every sample to polyline P (n x 2) and the arc-length of the nearest point."""
    d = np.full(X.shape, 1e9)
    s = np.zeros(X.shape)
    acc = 0.0
    for i in range(len(P) - 1):
        a, b = P[i], P[i + 1]
        ab = b - a
        L2 = float(ab @ ab) or 1e-9
        t = np.clip(((X - a[0]) * ab[0] + (Z - a[1]) * ab[1]) / L2, 0, 1)
        px, pz = a[0] + t * ab[0], a[1] + t * ab[1]
        di = np.hypot(X - px, Z - pz)
        m = di < d
        d[m] = di[m]
        s[m] = acc + t[m] * math.sqrt(L2)
        acc += math.sqrt(L2)
    return d, s, acc


def box_blur(a, rad):
    k = 2 * rad + 1
    p = np.pad(a, rad, mode="edge")
    c = np.cumsum(np.cumsum(p, 0), 1)
    c = np.pad(c, ((1, 0), (1, 0)))
    return (c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]) / (k * k)


# ------------------------------------------------------------------------------------------------ layout
RIVER_CTRL = [polar(b, r) for b, r in (
    (300, 700), (293, 560), (286, 425), (280, 330), (273, 290), (262, 281), (250, 278), (238, 279),
    (227, 287), (218, 312), (213, 370), (214, 460), (219, 580), (222, 720))]
LAKE = dict(c=polar(138, 410), a=82.0, b=58.0, rot=math.radians(48))
MILL = dict(b=14.0, r=452.0)
RUINS = dict(b=173.0, r=468.0, span=21.0, n=4, H=40.0, broken=(3,))
FIELDS = dict(b0=-44.0, b1=44.0, r0=286.0, r1=585.0)
FOREST = dict(b0=48.0, b1=132.0, r0=318.0)


def roads():
    """name -> (polyline, half width). Main roads straight out of the gates, trails on to the mill / ruins."""
    out = {}
    for g, b in GATES.items():
        r_end = {"N": 330, "E": 345, "S": 330, "W": 330}[g]
        out["road_" + g] = (np.array([polar(b, GATE_R - 2), polar(b, r_end)]), 8.0)
    out["trail_mill"] = (catmull([polar(0, 326), polar(4, 380), polar(10, 420), polar(MILL["b"], MILL["r"] - 14)], 10), 4.0)
    out["trail_ruins"] = (catmull([polar(180, 326), polar(178, 380), polar(RUINS["b"] + 2, RUINS["r"] - 14)], 10), 4.5)
    return out


# ------------------------------------------------------------------------------------------------ ring
def ring_table():
    """Raycast the horizon near ring (the Land parts of Horizon_*.glb; Hero trees / peaks would spike it): height at (bearing, r) for r 560..940."""
    d = os.path.join(ROOT, "models/town/horizon")
    tris, verts = [], []
    for f in sorted(os.listdir(d)):
        if not (f.startswith("Horizon_") and f.endswith(".glb")):
            continue
        bpy.ops.import_scene.gltf(filepath=os.path.join(d, f))
        for ob in list(bpy.context.selected_objects):
            if ob.type == "MESH" and ob.name.split(".")[0] == "Land":
                me = ob.data
                M = ob.matrix_world
                base = len(verts)
                verts += [M @ v.co for v in me.vertices]
                tris += [[base + i for i in p.vertices] for p in me.polygons]
        for ob in list(bpy.context.selected_objects):
            bpy.data.objects.remove(ob, do_unlink=True)
    bvh = BVHTree.FromPolygons(verts, tris)
    bs = np.arange(0, 361, 2.0)
    rs = np.arange(560, 951, 10.0)
    T = np.full((len(bs), len(rs)), np.nan)
    for i, b in enumerate(bs):
        for j, r in enumerate(rs):
            lx, lz = polar(b, r)
            hit = bvh.ray_cast(Vector((lx, -lz, 4000)), Vector((0, 0, -1)), 8000)
            if hit[0] is not None:
                T[i, j] = hit[0].z
    return bs, rs, T


def ring_lookup(bs, rs, T, B, R):
    bi = np.clip(B / 2.0, 0, len(bs) - 1.001)
    ri = np.clip((R - rs[0]) / 10.0, 0, len(rs) - 1.001)
    i0, j0 = bi.astype(int), ri.astype(int)
    fb, fr = bi - i0, ri - j0
    v = (T[i0, j0] * (1 - fb) * (1 - fr) + T[i0 + 1, j0] * fb * (1 - fr) + T[i0, j0 + 1] * (1 - fb) * fr
         + T[i0 + 1, j0 + 1] * fb * fr)
    return v


# ------------------------------------------------------------------------------------------------ fields
def nz_grid(X, Z, s, seed):
    f = np.vectorize(lambda x, z: noise.noise(Vector((x / s + seed, z / s - seed, seed * 0.37))), otypes=[float])
    return f(X, Z)


def build_fields():
    c = (np.arange(N) + 0.5) * STEP - HALF
    X, Z = np.meshgrid(c, c)                       # [row = Z (north at the top), col = X]
    R = np.hypot(X, Z)
    B = np.degrees(np.arctan2(X, -Z)) % 360.0
    print("LS noise ...")
    n1 = nz_grid(X, Z, 150.0, 3.1)
    n2 = nz_grid(X, Z, 58.0, 8.4)
    n3 = nz_grid(X, Z, 26.0, 1.7)

    amp = table(B, [(0, 9), (45, 14), (90, 9), (135, 5), (180, 6), (225, 7), (270, 8), (315, 15), (360, 9)])
    rise = table(B, [(0, 13), (45, 20), (90, 12), (135, 3), (180, 7), (225, 6), (270, 9), (315, 24), (360, 13)])
    # open the view beyond each gate: calmer foreground in a +-20 deg cone out to r 430
    calm = np.ones_like(R)
    for b in GATES.values():
        calm = np.minimum(calm, 1 - 0.6 * (1 - ss(10, 22, np.abs(adiff(B, b)))) * (1 - ss(380, 470, R)))
    roll = amp * calm * (0.62 * n1 + 0.28 * n2 + 0.1 * n3) * 1.6
    h = ss(TOWN_R - 2, 330, R) * (roll + rise * ss(270, 620, R))

    def bump(b, r, height, rad):
        lx, lz = polar(b, r)
        return height * np.exp(-((X - lx) ** 2 + (Z - lz) ** 2) / (2 * rad * rad))

    h += bump(MILL["b"], MILL["r"], 9.0, 34.0)              # the mill knoll
    h += bump(RUINS["b"], RUINS["r"] + 10, 4.0, 80.0)       # low rise under the arches
    h = np.where(R < 330, np.maximum(h, 0.3 * ss(TOWN_R, 260, R)), h)

    # ---- edge: blend towards the ring's height and run under it
    bs, rs, T = ring_table()
    ring = ring_lookup(bs, rs, T, B, R)
    ring690 = ring_lookup(bs, rs, T, B, np.full_like(R, 690.0))
    target = np.clip(np.nan_to_num(ring690, nan=20.0) - 5.0, -1.0, 60.0)
    w = ss(540, 660, R)
    h = h * (1 - w) + np.maximum(h, target) * w
    # run under the ring only where its surface is clearly above ground; where its inner lip is still buried the
    # terrain simply covers it (clamping there would dig a trench in front of the ring)
    ok = ~np.isnan(ring) & (ring > 2.0) & (R > 660)
    h = np.where(ok, np.minimum(h, ring - 1.5), h)

    # ---- roads (follow the blurred terrain, level at the gates)
    hb = box_blur(h, 8)
    RD = roads()
    road_d = np.full_like(R, 1e9)
    road_w = np.zeros_like(R)
    for name, (P, hw) in RD.items():
        d, s, _ = poly_dist(X, Z, P)
        wgt = 1 - ss(hw, hw + 7, d)
        level = hb * ss(TOWN_R, 300, R)
        h = h * (1 - wgt) + level * wgt
        m = d - hw < road_d - road_w
        road_d = np.where(m, d, road_d)
        road_w = np.where(m, hw, road_w)

    # ---- river: carved bed, gentle banks (water level WATER)
    P = catmull(RIVER_CTRL, 12)
    dr, sr, total = poly_dist(X, Z, P)
    hw_r = 11.0 + 4.0 * ss(500, 900, sr) + 3.0 * (1 - ss(0, 260, sr))     # wider where it leaves the hills / town
    bed = WATER - 5.0 * (1 - np.clip(dr / hw_r, 0, 1) ** 2)
    bank = WATER + 0.5 + (dr - hw_r) * 0.38
    h = np.where(dr < hw_r, bed, np.minimum(h, bank))
    # ---- lake
    lx, lz = LAKE["c"]
    u, v = X - lx, Z - lz
    cr, sn = math.cos(LAKE["rot"]), math.sin(LAKE["rot"])
    uu, vv = u * cr + v * sn, -u * sn + v * cr
    wob = 1 + 0.12 * n2
    q = np.sqrt((uu / (LAKE["a"] * wob)) ** 2 + (vv / (LAKE["b"] * wob)) ** 2)
    dl = (q - 1) * min(LAKE["a"], LAKE["b"])
    h = np.where(dl < 0, WATER - 7.0 * ss(0, 0.8, 1 - q), np.minimum(h, WATER + 0.5 + dl * 0.3))
    water = (dr < hw_r) | (dl < 0)

    # bridge abutments: lift the bank a little either side of the crossing
    west = P[(P[:, 0] < -240) & (P[:, 0] > -330)]
    bxz = west[np.argmin(np.abs(west[:, 1]))]
    db = np.hypot(X - bxz[0], Z - bxz[1])
    h = np.where((db < 34) & ~water & (road_d < 10), np.maximum(h, 0.6), h)

    # outside the water never below the waterline + 0.5 (so Air -> Water below y 0 only fills the beds)
    h = np.where(water, h, np.maximum(h, WATER + 0.5))
    h = np.where(R < TOWN_R, 0.0, h)
    h = np.clip(h, H_MIN + 0.5, H_MAX - 0.5)

    # ---- materials
    gy, gx = np.gradient(h, STEP)
    slope = np.hypot(gx, gy)
    mat = np.zeros(h.shape, np.uint8)                          # Grass
    mat[n2 > 0.22] = MATS["LeafyGrass"][0]
    # E forest floor
    fw = (np.abs(adiff(B, 90)) < 42 + 6 * n1) & (R > FOREST["r0"] - 10 + 12 * n2)
    mat[fw & (n3 > -0.1)] = MATS["LeafyGrass"][0]
    mat[fw & (n2 > 0.45)] = MATS["Mud"][0]
    mat[fw & (n3 < -0.35)] = MATS["Ground"][0]
    # S ruin field: dusty ground and rock
    # irregular blobs, kept 16 studs off the roads (a dirt band across a road would read as a + from the gate)
    sf = (np.abs(adiff(B, 180)) < 34 + 6 * n1) & (R > 300) & (road_d - road_w > 16)
    mat[sf & (n2 + 0.5 * n3 > 0.28)] = MATS["Ground"][0]
    mat[sf & (n3 > 0.45)] = MATS["Rock"][0]
    rx, rz = polar(RUINS["b"], RUINS["r"])
    near_ruin = (np.hypot(X - rx, Z - rz) < 70) & (np.abs((X - rx)) < 62)
    mat[near_ruin & (n3 > 0.1)] = MATS["Cobblestone"][0]
    # N fields: strip plots in the N road's frame (u east, v north), hedgerows of grass between them
    fz = (adiff(B, 0) > FIELDS["b0"]) & (adiff(B, 0) < FIELDS["b1"]) & (R > FIELDS["r0"]) & (R < FIELDS["r1"])
    U, V = X + 0.0, -Z
    pu, pv = 38.0, 58.0
    # staggered like brickwork, so the hedgerows meet in T-junctions, never a + crossing
    iv = np.floor((V - 300) / pv)
    Us = U + 19 + (iv % 2) * pu / 2
    iu = np.floor(Us / pu)
    fu, fv = Us - iu * pu, (V - 300) - iv * pv
    inside = (fu > 3) & (fu < pu - 3) & (fv > 3) & (fv < pv - 3)
    kind = (np.abs(np.sin(iu * 12.9898 + iv * 78.233) * 43758.5453) % 1.0)
    millx, millz = polar(MILL["b"], MILL["r"])
    off_knoll = np.hypot(X - millx, Z - millz) > 40
    plot = fz & inside & (slope < 0.28) & off_knoll & (road_d - road_w > 5)
    mat[plot & (kind < 0.58)] = MATS["Salt"][0]
    mat[plot & (kind >= 0.58) & (kind < 0.78)] = MATS["LeafyGrass"][0]
    mat[plot & (kind >= 0.78)] = MATS["Ground"][0]
    # slopes, roads, water edges
    mat[(slope > 0.62) & (R < 650)] = MATS["Rock"][0]
    on_road = road_d < road_w
    mat[on_road] = MATS["Ground"][0]
    mat[on_road & (R < GATE_R + 18)] = MATS["Cobblestone"][0]
    shore = ~water & (h < WATER + 1.6) & ((dr < hw_r + 5) | (dl < 5))
    mat[shore] = MATS["Sand"][0]
    mat[water] = MATS["Mud"][0]
    mat[R < TOWN_R] = MATS["Grass"][0]

    return dict(bridge=(float(bxz[0]), 0.0), X=X, Z=Z, R=R, B=B, h=h, mat=mat, water=water, road_d=road_d, road_w=road_w,
                river=P, river_hw=hw_r, n1=n1, n2=n2, n3=n3, roads=RD)


# ------------------------------------------------------------------------------------------------ features
def features(F):
    """Prop spots for H (world coordinates, y = terrain height). Trees: E forest wall + a few clumps."""
    X, Z, h, R, B = F["X"], F["Z"], F["h"], F["R"], F["B"]

    def at(lx, lz):
        i = int(np.clip((lx + HALF) / STEP, 0, N - 1))
        j = int(np.clip((lz + HALF) / STEP, 0, N - 1))
        return float(h[j, i]), i, j

    def world(lx, lz, y=None):
        hy = at(lx, lz)[0] if y is None else y
        return [round(lx + CX, 2), round(hy + 2.0, 2), round(lz + CZ, 2)]

    trees = []
    R_ = random.Random(77)

    def try_tree(lx, lz, kind, scale):
        hy, i, j = at(lx, lz)
        if F["water"][j, i] or F["road_d"][j, i] < F["road_w"][j, i] + 6 or math.hypot(lx, lz) > 640:
            return
        if F["mat"][j, i] in (MATS["Salt"][0], MATS["Sand"][0]):
            return
        trees.append({"kind": kind, "pos": world(lx, lz), "yaw": round(R_.uniform(0, 360), 1),
                      "scale": round(scale, 2)})

    # forest wall: dense front band, sparser behind, an opening where the E road enters
    for r0, r1, sp in ((FOREST["r0"], 430, 13.0), (430, 640, 21.0)):
        r = r0
        while r < r1:
            circ = math.radians(FOREST["b1"] - FOREST["b0"] + 8) * r
            n = int(circ / sp)
            for k in range(n):
                b = FOREST["b0"] - 4 + (FOREST["b1"] - FOREST["b0"] + 8) * (k + R_.uniform(0.1, 0.9)) / n
                rr = r + R_.uniform(-sp * 0.35, sp * 0.35)
                edge = FOREST["r0"] + 10 * noise.noise(Vector((b / 9.0, 0.3, 1.1)))
                if rr < edge:
                    continue
                edge_b = abs(adiff(b, 90))
                if edge_b > 42 + 5 * noise.noise(Vector((rr / 40.0, 2.2, 0.4))):
                    continue
                if abs(adiff(b, 90)) < 3.2 and rr < 372:      # the road runs into the trees
                    continue
                lx, lz = polar(b, rr)
                try_tree(lx, lz, "ForestFir" if R_.random() < 0.7 else "ForestOak", R_.uniform(0.85, 1.3))
            r += sp
    n_forest = len(trees)
    # clumps: NW hills, round the lake, along the river below the NW hills, NE knolls
    for b, r, n, spread in ((318, 470, 9, 30), (336, 540, 7, 26), (292, 520, 6, 24), (150, 470, 6, 22),
                            (122, 360, 5, 18), (40, 520, 8, 30), (58, 420, 5, 20), (246, 430, 7, 26),
                            (205, 520, 5, 22), (226, 600, 6, 26)):
        cx, cz = polar(b, r)
        for _ in range(n):
            a = R_.uniform(0, 2 * math.pi)
            d = spread * math.sqrt(R_.random())
            try_tree(cx + d * math.cos(a), cz + d * math.sin(a), "TreeTown", R_.uniform(0.9, 1.35))

    mx, mz = polar(MILL["b"], MILL["r"])
    mill_y = at(mx, mz)[0]
    bx, bz = F["bridge"]
    rx, rz = polar(RUINS["b"], RUINS["r"])
    return {
        "mill": {"pos": world(mx, mz), "yaw": round(-MILL["b"] + 180, 1), "model": "Windmill",
                 "note": "5-sail windmill (no 4-sail cross), sails face the town; G models it"},
        "bridge": {"pos": world(bx, bz, WATER + 2.0 + 2.5), "yaw": 0.0, "model": "Bridge", "length": 46, "width": 14,
                   "note": "pivot = road level at the banks (y 2.5); long axis along the W road (X); crown deck y 7.2"},
        "ruin_arches": {"pos": world(rx, rz), "yaw": round(-(RUINS["b"] - 180), 1), "model": "RuinArches", "n": RUINS["n"], "span": RUINS["span"],
                        "height": RUINS["H"], "broken": list(RUINS["broken"]),
                        "note": "row of round arches across the S view, one broken"},
        "lake": {"centre": world(*LAKE["c"], WATER), "a": LAKE["a"], "b": LAKE["b"],
                 "rot_deg": round(math.degrees(LAKE["rot"]), 1)},
        "river": [world(float(p[0]), float(p[1]), WATER) for p in F["river"][::3]],
        "water_level_y": WATER + 2.0,
        "trees": trees, "tree_counts": {"forest": n_forest, "clumps": len(trees) - n_forest},
        "mill_knoll_y": round(mill_y + 2.0, 1),
    }


def checks(F):
    X, Z, h = F["X"], F["Z"], F["h"]
    out = {}
    for g, b in GATES.items():
        gx, gz = polar(b, GATE_R)
        d = np.hypot(X - gx, Z - gz)
        m = (d < 60) & (F["R"] >= TOWN_R)
        out["gate_%s_max_h_60" % g] = round(float(h[m].max()), 2)
    wall = (F["R"] > TOWN_R) & (F["R"] < 250) & ~F["water"]
    out["wall_foot_min_max"] = [round(float(h[wall].min()), 2), round(float(h[wall].max()), 2)]
    rb = F["R"][F["water"] & (F["R"] < 340)]
    out["river_nearest_r"] = round(float(rb.min()), 1) if rb.size else None
    out["h_range"] = [round(float(h.min()), 2), round(float(h.max()), 2)]
    for g in GATES:
        assert out["gate_%s_max_h_60" % g] <= 25.0, out
    return out


# ------------------------------------------------------------------------------------------------ data
def save_arrays(F, feats, chk, path):
    os.makedirs(path, exist_ok=True)
    h = F["h"]
    q16 = np.round((h - H_MIN) / (H_MAX - H_MIN) * 65535).astype(np.uint16)
    np.save(os.path.join(path, "_h16.npy"), q16)
    np.save(os.path.join(path, "_mat.npy"), F["mat"])
    np.save(os.path.join(path, "_water.npy"), F["water"])
    meta = {
        "about": "Greenhaven surrounding landscape (round town v4), G 2026-12-16. Source: tools/blender/town_landscape.py",
        "region": {"centre": [CX, (H_MIN + H_MAX) / 2 + 2.0, CZ], "size": [2 * HALF, H_MAX - H_MIN, 2 * HALF],
                   "x": [CX - HALF, CX + HALF], "z": [CZ - HALF, CZ + HALF], "y": [H_MIN + 2.0, H_MAX + 2.0]},
        "image": {"pixels": N, "studs_per_pixel": STEP, "top": "north (-Z)", "left": "west (-X)",
                  "heightmap": "heightmap16.png (16-bit grey), heightmap8.png (8-bit grey): black = y %.0f, white = y %.0f"
                               % (H_MIN + 2, H_MAX + 2)},
        "town_skip_r": TOWN_R,
        "water": {"level_y": WATER + 2.0, "how": "beds are carved; after writing, Air -> Water below y 0 in the river / lake boxes"},
        "materials": {k: {"id": v[0], "colormap_rgb": list(v[1])} for k, v in MATS.items()},
        "material_colors": {"Salt": list(WHEAT), "note": "Salt is the wheat: set Terrain.MaterialColors Salt to this gold"},
        "checks": chk,
        "features": feats,
    }
    json.dump(meta, open(os.path.join(path, "Landscape.json"), "w"), indent=1)
    print("LS DATA", path)


# ------------------------------------------------------------------------------------------------ preview
def preview_terrain(F):
    """Terrain mesh at 4 studs, vertex colours from the materials (hazed a little with distance)."""
    h, mat = F["h"][::2, ::2], F["mat"][::2, ::2]
    n2 = F["n3"][::2, ::2]
    n = h.shape[0]
    c = (np.arange(n) * 2 + 0.5) * STEP - HALF
    bm = bmesh.new()
    vs = [[bm.verts.new((c[i], -c[j], h[j, i])) for i in range(n)] for j in range(n)]
    col_layer = bm.loops.layers.float_color.new("Col")
    pal = {v[0]: np.array(v[2]) / 255.0 for v in MATS.values()}
    for j in range(n - 1):
        for i in range(n - 1):
            f = bm.faces.new((vs[j][i], vs[j + 1][i], vs[j + 1][i + 1], vs[j][i + 1]))
            col = pal[int(mat[j, i])] * (1 + 0.06 * float(n2[j, i]))
            dist = math.hypot(c[i], c[j])
            t = min(1.0, max(0.0, (dist - 300) / 900)) * 0.3
            col = col * (1 - t) + np.array((170, 185, 205)) / 255.0 * t
            for lp in f.loops:
                lp[col_layer] = (*np.clip(col, 0, 1), 1.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("terrain")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        if p.normal.z < 0:
            p.flip()
    ob = bpy.data.objects.new("terrain", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(TL.vc_material("terrain_m"))
    return ob


def preview_water(F):
    W = F["water"]
    n = W.shape[0]
    bm = bmesh.new()
    c = (np.arange(n) + 0.5) * STEP - HALF
    for j in range(0, n - 1):
        for i in range(0, n - 1):
            if W[j, i] or W[j + 1, i] or W[j, i + 1] or W[j + 1, i + 1]:
                v = [bm.verts.new((c[ii], -c[jj], WATER)) for ii, jj in ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))]
                bm.faces.new(v)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.01)
    me = bpy.data.meshes.new("water")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("water", me)
    bpy.context.scene.collection.objects.link(ob)
    m = bpy.data.materials.new("water_m")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*TL.srgb_lin((58, 118, 140)), 1)
    b.inputs["Roughness"].default_value = 0.08
    ob.data.materials.append(m)


def mat_rgb(name, rgb, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*TL.srgb_lin(rgb), 1)
    b.inputs["Roughness"].default_value = rough
    return m


def rb(p):
    """world [X, Y, Z] -> Blender preview coordinates."""
    return Vector((p[0] - CX, -(p[2] - CZ), p[1] - 2.0))


def preview_props(feats):
    """Stand-ins (not final art): trees, mill, bridge, ruin arches."""
    m_fir = mat_rgb("fir", (34, 62, 44))
    m_oak = mat_rgb("oak", (52, 82, 46))
    m_town = mat_rgb("treetown", (86, 126, 62))
    m_trunk = mat_rgb("trunk", (78, 58, 42))
    m_stone = mat_rgb("stone", (176, 166, 146))
    m_ruin = mat_rgb("ruin", (150, 142, 132))
    m_wood = mat_rgb("millwood", (120, 92, 64))
    m_roof = mat_rgb("millroof", (128, 72, 56))
    m_sail = mat_rgb("sail", (226, 216, 196))
    objs = {"fir": [], "oak": [], "town": [], "trunk": [], "stone": [], "ruin": [], "wood": [], "roof": [], "sail": []}

    def mats_of(k):
        return {"fir": m_fir, "oak": m_oak, "town": m_town, "trunk": m_trunk}.get(k, m_stone)

    def cone(loc, r, hgt, segs=7):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=0, depth=hgt)
        bmesh.ops.translate(bm, verts=bm.verts[:], vec=Vector(loc) + Vector((0, 0, hgt / 2)))
        me = bpy.data.meshes.new("c")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("c", me)
        bpy.context.scene.collection.objects.link(ob)
        return ob

    def cyl(loc, r, hgt, segs=6, r2=None):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=hgt)
        bmesh.ops.translate(bm, verts=bm.verts[:], vec=Vector(loc) + Vector((0, 0, hgt / 2)))
        me = bpy.data.meshes.new("y")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("y", me)
        bpy.context.scene.collection.objects.link(ob)
        return ob

    R_ = random.Random(5)
    for t in feats["trees"]:
        p = rb(t["pos"])
        s = t["scale"]
        if t["kind"] == "ForestFir":
            objs["trunk"].append(cyl(p - Vector((0, 0, 1)), 1.1 * s, 8 * s))
            for k, (rr, hh, z0) in enumerate(((10.5, 20, 6), (8.5, 18, 16), (6.0, 15, 26))):
                objs["fir"].append(cone(p + Vector((0, 0, z0 * s)), rr * s, hh * s))
        else:
            objs["trunk"].append(cyl(p - Vector((0, 0, 1)), 1.3 * s, 14 * s))
            key = "oak" if t["kind"] == "ForestOak" else "town"
            for k in range(3):
                off = Vector((R_.uniform(-4, 4), R_.uniform(-4, 4), R_.uniform(14, 22))) * s
                objs[key].append(L.blob("b", p + off, 8.5 * s, scale=(1, 1, 0.85), subdiv=1, rng=R_, rough=0.15))
    props_dir = os.path.join(ROOT, "models/town/landscape/props")
    real = os.path.exists(os.path.join(props_dir, "Windmill.glb"))
    if real:   # the modelled props (town_outer_props.py) instead of the stand-ins
        for k, lst in objs.items():
            if lst:
                ob = L.join(lst, "prop_" + k) if len(lst) > 1 else lst[0]
                ob.data.materials.clear()
                ob.data.materials.append(mats_of(k))
        vm = TL.vc_material("props_m")
        for name, key in (("Windmill", "mill"), ("Bridge", "bridge"), ("RuinArches", "ruin_arches")):
            bpy.ops.import_scene.gltf(filepath=os.path.join(props_dir, name + ".glb"))
            M = Matrix.Translation(rb(feats[key]["pos"])) @ Matrix.Rotation(math.radians(feats[key]["yaw"]), 4, "Z")
            for ob in list(bpy.context.selected_objects):
                if ob.type == "MESH":
                    if ob.data.color_attributes and ob.data.color_attributes[0].name != "Col":
                        ob.data.color_attributes[0].name = "Col"
                    ob.data.materials.clear()
                    ob.data.materials.append(vm)
                if ob.parent is None:
                    ob.matrix_world = M @ ob.matrix_world
        rp = rb(feats["ruin_arches"]["pos"])
        for (dx, dy) in ((-62, -8), (64, 6)):
            bpy.ops.import_scene.gltf(filepath=os.path.join(props_dir, "RuinPillar.glb"))
            for ob in list(bpy.context.selected_objects):
                if ob.type == "MESH":
                    if ob.data.color_attributes and ob.data.color_attributes[0].name != "Col":
                        ob.data.color_attributes[0].name = "Col"
                    ob.data.materials.clear()
                    ob.data.materials.append(vm)
                if ob.parent is None:
                    ob.matrix_world = Matrix.Translation(rp + Vector((dx, dy, 0))) @ ob.matrix_world
        return
    # mill: tapered tower, cap, 5 sails facing the town
    mp = rb(feats["mill"]["pos"])
    objs["wood"].append(cyl(mp - Vector((0, 0, 2)), 7.5, 30, 8, 5.2))
    objs["roof"].append(cone(mp + Vector((0, 0, 27.5)), 6.8, 9, 8))
    face = Vector((-mp.x, -mp.y, 0)).normalized()
    hub = mp + Vector((0, 0, 24)) + face * 6.5
    side = Vector((face.y, -face.x, 0))
    for k in range(5):
        a = math.radians(90 + 72 * k + 10)
        d = side * math.cos(a) + Vector((0, 0, 1)) * math.sin(a)
        n_ = d.cross(face).normalized()
        bm = bmesh.new()
        q = [hub + d * 2 + n_ * 0.4, hub + d * 21 + n_ * 0.4, hub + d * 21 + n_ * 3.6, hub + d * 2 + n_ * 3.6]
        bm.faces.new([bm.verts.new(v) for v in q])
        me = bpy.data.meshes.new("sail")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("sail", me)
        bpy.context.scene.collection.objects.link(ob)
        objs["sail"].append(ob)
    # bridge: deck, parapets, one round arch (box stand-in along X)
    bp = rb(feats["bridge"]["pos"])
    deck = feats["bridge"]["deck_y"] - 2.0
    for (x0, y0, z0, x1, y1, z1) in ((-21, -7, deck - 2.2, 21, 7, deck), (-21, -7, deck, 21, -5.8, deck + 3),
                                     (-21, 5.8, deck + 0, 21, 7, deck + 3), (-24, -8, -3, -15, 8, deck - 1),
                                     (15, -8, -3, 24, 8, deck - 1)):
        objs["stone"].append(TL.bx("br", bp.x + x0, bp.y + y0, z0, bp.x + x1, bp.y + y1, z1, "stone"))
    # ruin arches across the S view
    rp = rb(feats["ruin_arches"]["pos"])
    n0 = len(HZ.OBJS)
    HZ.aqueduct(RUINS["b"], rp.length, RUINS["span"], RUINS["H"], RUINS["n"], RUINS["broken"], 3)
    for ob, _, _ in HZ.OBJS[n0:]:
        L.transform(ob, Matrix.Translation((0, 0, rp.z)))
        objs["ruin"].append(ob)
    for (dx, hh) in ((-58, 19), (61, 12), (-74, 9)):
        objs["ruin"].append(cyl(rp + Vector((dx, R_.uniform(-14, 10), -2)), 3.2, hh, 8))
    mats = {"fir": m_fir, "oak": m_oak, "town": m_town, "trunk": m_trunk, "stone": m_stone, "ruin": m_ruin,
            "wood": m_wood, "roof": m_roof, "sail": m_sail}
    for k, lst in objs.items():
        if not lst:
            continue
        ob = L.join(lst, "prop_" + k) if len(lst) > 1 else lst[0]
        ob.data.materials.clear()
        ob.data.materials.append(mats[k])


def preview_horizon():
    d = os.path.join(ROOT, "models/town/horizon")
    land = TL.vc_material("hz_land")
    glow = TL.vc_material("hz_glow", emit=0.9)
    mist = TL.vc_material("hz_mist")
    mist.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.5
    try:
        mist.surface_render_method = "BLENDED"
    except AttributeError:
        mist.blend_method = "BLEND"
    for f in sorted(os.listdir(d)):
        if not f.endswith(".glb"):
            continue
        bpy.ops.import_scene.gltf(filepath=os.path.join(d, f))
        for ob in list(bpy.context.selected_objects):
            if ob.type != "MESH":
                continue
            me = ob.data
            if me.color_attributes and me.color_attributes[0].name != "Col":
                me.color_attributes[0].name = "Col"
            nm = ob.name.split(".")[0]
            ob.data.materials.clear()
            ob.data.materials.append(mist if nm in ("Mist", "Smoke") else glow if "Glow" in nm or nm == "RuneGlyphs" else land)
            ob.visible_shadow = nm not in ("Mist", "Smoke")


def preview_wall_and_gates():
    HZ.wall_ring()
    plan = json.load(open(os.path.join(ROOT, "concepts/25-town/walls/wall_plan_v3.json")))["pieces"]
    m = TL.vc_material("gate_m")
    g = TL.vc_material("gate_glow", emit=3.0)
    for q in plan:
        if not q["piece"].startswith("Portal_"):
            continue
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models/town/portals", q["piece"] + ".glb"))
        X, Y, Z = q["pos"]
        M = Matrix.Translation((X - CX, -(Z - CZ), Y - 2)) @ Matrix.Rotation(math.radians(q["yaw"]), 4, "Z")
        for ob in list(bpy.context.selected_objects):
            if ob.type == "MESH":
                if ob.data.color_attributes and ob.data.color_attributes[0].name != "Col":
                    ob.data.color_attributes[0].name = "Col"
                ob.data.materials.clear()
                ob.data.materials.append(g if ob.name.split(".")[0] in ("Glow", "PortalSurface") else m)
            if ob.parent is None:
                ob.matrix_world = M @ ob.matrix_world
    # the obelisk stand-in, for scale from the overview
    ob = TL.bx("obelisk", -3, -3, 0, 3, 3, 46, "stone")
    ob.data.materials.clear()
    ob.data.materials.append(mat_rgb("ob", (190, 182, 168)))


VIEWS = [  # name, eye (Roblox X, Y, Z), heading (deg from north towards east) or look-at (X, Y, Z), pitch
    ("gate-N", (-230, 26, -10), 0, -3),
    ("gate-E", (10, 26, 230), 90, -3),
    ("gate-S", (-230, 26, 470), 180, -3),
    ("gate-W", (-470, 26, 230), 270, -3),
    ("viewpoint-NE", (-85, 27, 85), 45, -3),
    ("overview", (330, 560, 980), (-230, 0, 230), 0),
]


def render(F, feats, extra=None, views=None, prefix="landscape"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(41)
    preview_terrain(F)
    preview_water(F)
    preview_props(feats)
    preview_horizon()
    preview_wall_and_gates()
    if extra:
        extra()
    HZ.world_and_light(False)
    scene = bpy.context.scene
    cd = bpy.data.cameras.new("cam")
    cd.clip_start = 0.5
    cd.clip_end = 9000
    cd.lens = 24
    cam = bpy.data.objects.new("cam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    try:
        scene.eevee.use_shadows = True
    except AttributeError:
        pass
    only = None if not VIEWS_ONLY else VIEWS_ONLY.split(",")
    for name, eye, hd, pitch in (views or VIEWS):
        if only and name not in only:
            continue
        loc = HZ.rb(*eye)
        look = HZ.rb(*hd) if isinstance(hd, tuple) else HZ.cam_dir(loc, hd, pitch)
        TL.shoot(cam, loc, look, os.path.join(OUT, "%s-%s.png" % (prefix, name)))


def main():
    F = build_fields()
    chk = checks(F)
    print("LS CHECKS", json.dumps(chk))
    feats = features(F)
    print("LS FEATURES", json.dumps(feats["tree_counts"]), "mill", feats["mill"]["pos"], "bridge", feats["bridge"]["pos"])
    save_arrays(F, feats, chk, os.path.join(OUT, "_data") if not DATA else os.path.abspath(DATA))
    if VIEWS_ONLY != "none":
        render(F, feats)


if __name__ == "__main__":
    main()
