"""Meadow benchmark slice (PLAN-1.0 stage 1) built from H's layout v2 with nature_kit v2 models.

Reads concepts/25-town/portal-hub/v4-slice/meadow_slice_layout.json (604 pieces, views, shapes) and
meadow_slice_height.npy (terrain, 2-stud grid). Every piece is a linked duplicate of one kit mesh (what would be
exported), fitted to H's target size; the ground is a painted vertex-colour mesh in H's seven tones (recipe
section 5); light follows recipe section 6. Render-only extras: far ground, a tree belt, far hills, slimes and
wolves from models/ for life, blocky 5.2-stud figures for scale.

Roblox -> Blender: x = x, y = -z, z = y; yaw rotates about +Z by the same angle; local front -Z -> +Y.

    blender --background --factory-startup --python tools/blender/nature_slice_h.py -- <outdir> [views...]
views: V1 V2 V3 V4 V5 above top (default all). Writes slice-h-stats.txt.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _forest_lib as L  # noqa: E402
import nature_kit as K  # noqa: E402
import nature_slice as S  # noqa: E402  (look helpers only)

C = K.C
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
LAY = os.path.join(ROOT, "concepts", "25-town", "portal-hub", "v4-slice")
D = json.load(open(os.path.join(LAY, "meadow_slice_layout.json")))
HG = np.load(os.path.join(LAY, "meadow_slice_height.npy")).astype(float)
X0, Z0, STEP = D["height_grid"]["x0"], D["height_grid"]["z0"], D["height_grid"]["step"]
NZ, NX = HG.shape
X1, Z1 = X0 + STEP * (NX - 1), Z0 + STEP * (NZ - 1)
SH = D["shapes"]
WATER = D["levels"]["water"]

# H's kit names -> nature_kit meshes
MAP = {"TreeOakS": "OakS", "TreeOakM": "OakM", "TreeOakL": "OakL",
       "TreeBirchS": "BirchS", "TreeBirchM": "BirchM", "TreeBirchL": "BirchL",
       "TreePineS": "FirS", "TreePineM": "FirM", "TreePineL": "FirL",
       "BushRound": "BushRound", "BushBerry": "BushFlower", "BushLow": "BushLow",
       "BoulderA": "BoulderC", "BoulderB": "BoulderB", "BoulderC": "BoulderA", "BoulderD": "BoulderD",
       "GrassShort": "GrassC", "GrassTall": "GrassA", "GrassSeed": "GrassB",
       "FlowerWhite": "FlowersDaisy", "FlowerYellow": "FlowersButtercup", "FlowerBlue": "FlowersBlue",
       "FlowerPink": "FlowersPink", "Reeds": "Reeds",
       "CliffTall": "CliffTall", "CliffWallA": "CliffWall", "CliffWallB": "CliffWallB",
       "CliffCorner": "CliffCorner", "CliffSpur": "CliffSpur", "Waterfall": "Waterfall", "GiantOak": "GiantOak"}
UNIFORM = ("Tree", "Bush", "Grass", "Flower", "Reeds", "GiantOak")
MOVES = {"TreeOakL_001": (-226.0, -21.0),    # G: opens the sky over the path in view 1 so the giant oak reads
         "TreePineL_003": (-284.0, -138.0)}   # G: was 10 studs from the view 3 eye, a dark blob over half the frame
YAWS = {"GiantOak_001": -80.0}                # G: opening turned 24 deg towards the steps; at -104 a buttress root
                                              # hid it from view 5
EXTRA = [("GrassShort", -301, -98, 20, 1.0), ("GrassShort", -305, -101.5, 140, 1.1), ("GrassTall", -303, -103.5, 70, 0.9),
         ("FlowerYellow", -300.5, -101, 10, 1.0), ("FlowerYellow", -304.5, -97.5, 200, 1.1),
         ("FlowerWhite", -302, -100, 90, 0.9)]   # G: on the spur top (y 41), the view 4 foreground
CLIFF_TOP = {"cliff_hill_south": 36.0, "cliff_hill_falls": 36.0, "cliff_hill_terrace": 36.0,
             "cliff_terrace": 16.0, "gateway": 18.0}
FALL_OUT = 5.5          # waterfall pivot sits this far in front of H's lip point (clear of the cliff face)
LIP_Z = 35.5
SUN_DIR, SUN_E = (0.70, -0.29, 0.64), 3.5   # nature_slice_v3 lowers and warms this
PREFIX = "slice-h-"


def rb2(x, z):
    return Vector((x, -z))


def smooth(e0, e1, x):
    return S.smooth(e0, e1, x)


def front(yaw_deg):
    a = math.radians(yaw_deg)
    return Vector((-math.sin(a), math.cos(a)))


# ------------------------------------------------------------------------------------------------ terrain

def grid_h(x, z):
    fx = min(max((x - X0) / STEP, 0.0), NX - 1.001)
    fz = min(max((z - Z0) / STEP, 0.0), NZ - 1.001)
    i, j = int(fx), int(fz)
    tx, tz = fx - i, fz - j
    a = HG[j, i] * (1 - tx) + HG[j, i + 1] * tx
    b = HG[j + 1, i] * (1 - tx) + HG[j + 1, i + 1] * tx
    return a * (1 - tz) + b * tz


SX0, SX1 = D["bounds"]["x"]
SZ0, SZ1 = D["bounds"]["z"]


def height(bx, by):
    """Inside the slice: H's grid. Outside: H's bank heights reached over a 7-stud slope (instead of the 2-stud
    terrain step), then rolling hills rising away -- except east, where the ground falls to the old Meadow."""
    x, z = bx, -by
    cx, cz = min(max(x, SX0 + 1), SX1 - 1), min(max(z, SZ0 + 1), SZ1 - 1)
    d = math.hypot(x - cx, z - cz)
    if d < 1e-6:
        h = grid_h(x, z)
    else:
        hin, hb = grid_h(cx, cz), grid_h(x, z)
        h = hin + (hb - hin) * smooth(0.0, 12.0, d)
        if x > X1 + 4:
            far = 3.0 + 1.2 * noise.noise(Vector((x / 60.0, z / 60.0, 1.7)))
            h = h + (far - h) * smooth(X1 + 4, X1 + 50, x)
        else:
            h += (6.0 + 16.0 * (0.5 + 0.5 * noise.noise(Vector((x / 120.0, z / 120.0, 2.9))))) * smooth(12, 90, d)
    return h + 0.22 * noise.noise(Vector((bx / 7.0, by / 7.0, 5.5)))


def normal_at(x, y, e=0.7):
    dx = height(x + e, y) - height(x - e, y)
    dy = height(x, y + e) - height(x, y - e)
    return Vector((-dx, -dy, 2 * e)).normalized()


TONE = {k: C(*v) for k, v in {"sun": (158, 196, 84), "meadow": (122, 172, 72), "shade": (82, 134, 70),
                               "dry": (190, 188, 98), "path": (206, 172, 118), "sand": (230, 208, 156),
                               "rock": (142, 134, 122)}.items()}
PATH = [rb2(*p) for p in SH["path"]["pts"]]
STREAM = [rb2(*p) for p in SH["stream"]["pts"]]
BROOK = [rb2(*p) for p in SH["hill_brook"]["pts"]]
POOL_C = rb2(SH["pool"]["x"], SH["pool"]["z"])
POOL_R = SH["pool"]["r"]
RINGS = [(rb2(v["x"], v["z"]), v["r"]) for k, v in D["combat"].items() if isinstance(v, dict)]
TREES = []          # (centre, crown radius) for GrassShade, filled by build()
CELL = {}           # spatial hash for TREES


def tree_shade(p):
    k = (int(p.x // 16), int(p.y // 16))
    w = 0.0
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for c, r in CELL.get((k[0] + dx, k[1] + dy), ()):
                d = (p - c).length
                if d < r:
                    w = max(w, smooth(r, r * 0.45, d))
    return w


def ground_colour(x, y, n):
    p = Vector((x, y))
    z = height(x, y)
    g = noise.noise(Vector((x / 15.0, y / 15.0, 3.3))) + 0.3 * noise.noise(Vector((x / 4.5, y / 4.5, 8.1)))
    col = TONE["meadow"]
    col = L.mix(col, TONE["sun"], 0.8 * smooth(0.15, 0.45, g))
    col = L.mix(col, TONE["shade"], 0.45 * smooth(-0.25, -0.55, g))
    rag = 1.8 * noise.noise(Vector((x / 5.0, y / 5.0, 6.6)))
    for c, r in RINGS:                           # combat rings: short sunny grass
        col = L.mix(col, TONE["sun"], smooth(r + 3 + rag, r - 1 + rag, (p - c).length))
    # cliff feet (shade) and lips (dry): compare with the ground 5 studs around
    hs = [height(x + 5 * math.cos(a), y + 5 * math.sin(a)) for a in (0, 1.05, 2.1, 3.14, 4.19, 5.24)]
    col = L.mix(col, TONE["shade"], 0.7 * smooth(4.0, 9.0, max(hs) - z))
    col = L.mix(col, TONE["dry"], 0.75 * smooth(4.0, 9.0, z - min(hs)) * smooth(0.7, 0.9, n.z))
    col = L.mix(col, TONE["shade"], 0.8 * tree_shade(p))
    # water edges: sand at the pool rim and stream banks, wet mud below the water line
    dp = (p - POOL_C).length
    ds = S.poly_dist(p, STREAM)[0]
    db = S.poly_dist(p, BROOK)[0]
    if z < 3.2 and (dp < POOL_R + 4.5 or ds < SH["stream"]["width"] / 2 + 2.6):
        col = L.mix(col, TONE["sand"], smooth(3.2, 2.3, z + 0.6 * noise.noise(Vector((x / 3.0, y / 3.0, 1.1)))))
    if db < 3.6 and z > 30:
        col = L.mix(col, L.mix(TONE["sand"], TONE["shade"], 0.4), smooth(3.6, 2.4, db))
    if z < WATER + 0.3:
        col = L.mix(col, C(150, 140, 108), smooth(WATER + 0.3, WATER - 1.0, z))
    # path, 5 wide with a soft uneven edge and sunny grass beside it
    dpth = S.poly_dist(p, PATH)[0]
    pw = 2.5 + 0.6 * noise.noise(Vector((x / 8.0, y / 8.0, 4.4)))
    col = L.mix(col, TONE["sun"], 0.6 * smooth(pw + 3.5, pw + 1.0, dpth))
    col = L.mix(col, L.shade(TONE["path"], 0.94 + 0.1 * noise.noise(Vector((x / 3.0, y / 3.0, 2.0)))),
                smooth(pw + 0.7, pw - 0.5, dpth))
    inside = SX0 - 1 < x < SX1 + 1 and SZ0 - 1 < -y < SZ1 + 1
    if n.z < 0.72 and inside:                    # only under cliff meshes; outer banks stay grassy
        col = L.mix(col, TONE["rock"], smooth(0.72, 0.5, n.z))
    return L.shade(col, 0.9 + 0.16 * max(0.0, n.dot(K.SUN)))


FIELDS = [C(214, 196, 120), C(150, 186, 80), C(188, 196, 96), C(120, 166, 70)]


def far_colour(x, y):
    col = L.mix(TONE["meadow"], TONE["sun"], 0.5 + 0.5 * noise.noise(Vector((x / 40.0, y / 40.0, 9.1))))
    if x > X1 + 30:             # the old Meadow: a patchwork of fields in long plots
        a = math.radians(18)
        u, v = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
        k = int(u // 70) * 7 + int(v // 46) * 3
        f = FIELDS[k % 4]
        edge = min(u % 70, 70 - u % 70, v % 46, 46 - v % 46)
        col = L.mix(col, f, smooth(X1 + 30, X1 + 70, x) * smooth(1.5, 5.0, edge))
    return col


def ground_mesh(x0, x1, y0, y1, step, name, clip=None, paint=True):
    bm = bmesh.new()
    nx, ny = int(round((x1 - x0) / step)), int(round((y1 - y0) / step))
    vs = {}
    for j in range(ny + 1):
        for i in range(nx + 1):
            x, y = x0 + i * step, y0 + j * step
            vs[(i, j)] = bm.verts.new((x, y, height(x, y)))
    for j in range(ny):
        for i in range(nx):
            cx, cy = x0 + (i + 0.5) * step, y0 + (j + 0.5) * step
            if clip and clip[0] < cx < clip[1] and clip[2] < cy < clip[3]:
                continue
            bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    ob = K.new_obj(name, bm)
    if paint:
        K.paint_vertices(ob, lambda co, n: ground_colour(co.x, co.y, normal_at(co.x, co.y)))
    else:
        K.paint_vertices(ob, lambda co, n: L.shade(far_colour(co.x, co.y),
                                                  0.9 + 0.16 * max(0.0, normal_at(co.x, co.y, 3.0).dot(K.SUN))))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def water_mesh(lip):
    bm = bmesh.new()
    step = 2.0
    for j in range(NZ):
        for i in range(NX):
            x, y = X0 + (i + 0.5) * step, -(Z0 + (j + 0.5) * step)
            if height(x, y) > WATER + 1.6:
                continue
            q = Vector((x, y))
            if (q - POOL_C).length > POOL_R + 4 and S.poly_dist(q, STREAM)[0] > SH["stream"]["width"] / 2 + 4:
                continue
            h = step / 2 + 0.05
            vs = [bm.verts.new((x + dx, y + dy, WATER)) for dx, dy in ((-h, -h), (h, -h), (h, h), (-h, h))]
            bm.faces.new(vs)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.2)
    # hill brook: a ribbon at its water level, carried on to the waterfall lip
    pts = S.catmull(BROOK + [lip], 6)
    rows = []
    zw = SH["hill_brook"]["water"]
    for i, a in enumerate(pts):
        b, c = pts[min(i + 1, len(pts) - 1)], pts[max(i - 1, 0)]
        d = b - c
        side = Vector((-d.y, d.x)).normalized() * (SH["hill_brook"]["width"] / 2 + 0.3 * math.sin(i * 0.9))
        rows.append((bm.verts.new((a.x - side.x, a.y - side.y, zw)), bm.verts.new((a.x + side.x, a.y + side.y, zw))))
    for (a0, a1), (b0, b1) in zip(rows, rows[1:]):
        bm.faces.new((a0, a1, b1, b0))
    return K.new_obj("Water", bm)


# ------------------------------------------------------------------------------------------------ pieces

class Kit:
    def __init__(self):
        self.src = {}
        self.dims = {}
        self.mat = K.render_material()

    def mesh(self, name):
        if name not in self.src:
            if name == "Waterfall":
                ob = K.waterfall(LIP_Z - 0.1, 9.0, 101)
            elif name == "GiantOak":
                ob = K.giant_oak(7, 90.0)
            else:
                ob = K.KIT[name]()
            ob.data.materials.clear()
            ob.data.materials.append(self.mat)
            ob.location = (0, 0, -5000)
            vs = [v.co for v in ob.data.vertices]
            mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
            mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
            self.src[name] = ob
            self.dims[name] = mx - mn
        return self.src[name]


def target(kit):
    w, h, d = (float(v) for v in D["kit"][kit]["size"].split("x"))
    return w, h, d


def cliff_top(it):
    note = it.get("note", "")
    if "rises about" in note:          # edge banks: "rises about N above y L"
        ws = note.split()
        n = float(ws[ws.index("about") + 1])
        lvl = float(ws[ws.index("y") + 1].rstrip(";"))
        return lvl + n
    if it["kit"] == "CliffSpur":
        return it["pos"][1]
    return CLIFF_TOP.get(it["group"], it["pos"][1] + 16.0)


def build(kit, insts):
    rng = random.Random(3)
    lip = None
    for it in D["items"]:
        k = it["kit"]
        name = MAP[k]
        src = kit.mesh(name)
        dm = kit.dims[name]
        w, h, d = target(k)
        sc = it.get("scale", 1.0)
        x, y = MOVES.get(it["id"], (it["pos"][0], it["pos"][2]))
        y = -y
        yaw = math.radians(YAWS.get(it["id"], it["yaw"]))
        ground = height(x, y)
        if k == "GiantOak":
            f = front(YAWS.get(it["id"], it["yaw"]))
            glow = bpy.data.lights.new("hollow_glow", "POINT")
            glow.energy, glow.color, glow.shadow_soft_size = 2600.0, (1.0, 0.62, 0.30), 1.0
            glow.use_shadow = False
            lo = bpy.data.objects.new("hollow_glow", glow)
            lo.location = (x + f.x * 5.0, y + f.y * 5.0, ground + 4.0)
            bpy.context.scene.collection.objects.link(lo)
        if k == "Waterfall":
            f = front(it["yaw"])
            p = Vector((x, y)) + f * FALL_OUT
            lip = p + f * 0.4
            loc, s3 = (p.x, p.y, WATER - 0.4), (1, 1, 1)
        elif k == "GiantOak":
            s = h / dm.z * sc
            loc, s3 = (x, y, ground - 1.0), (s, s, s)
        elif k.startswith("Cliff"):
            top = cliff_top(it) + 0.4
            if it["id"] == "CliffTall_004":         # behind the falls: lowered so the brook spills over it
                top = LIP_Z - 0.6
            base = it["pos"][1] if k != "CliffSpur" else top - h * sc
            loc = (x, y, base)
            s3 = (w / dm.x * sc, d / dm.y * sc, (top - base) / dm.z)
        elif k.startswith("Boulder"):
            s3 = (w / dm.x * sc, d / dm.y * sc, h / dm.z * sc)
            z = it["pos"][1] if it["group"] == "ford" else ground - 0.22 * h * sc
            loc = (x, y, z)
        else:
            s = h / dm.z * sc
            sink = 0.4 if k.startswith("Tree") else (0.3 if k.startswith("Bush") else 0.06)
            loc, s3 = (x, y, ground - sink), (s, s, s)
            if k.startswith("Tree") and it["group"] != "backdrop":
                TREES.append((Vector((x, y)), 0.5 * w * sc * 0.9))
        ob = bpy.data.objects.new(k, src.data)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = loc
        ob.rotation_euler = (0, 0, yaw)
        ob.scale = s3
        insts.append((k, name, ob, it["group"] != "backdrop"))
    for k, ex, ez, eyaw, esc in EXTRA:
        name = MAP[k]
        src = kit.mesh(name)
        s = target(k)[1] / kit.dims[name].z * esc
        ob = bpy.data.objects.new(k, src.data)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = (ex, -ez, D["levels"]["viewpoint"] + 0.25)
        ob.rotation_euler = (0, 0, math.radians(eyaw))
        ob.scale = (s, s, s)
        insts.append((k, name, ob, True))
    for c, r in TREES:
        CELL.setdefault((int(c.x // 16), int(c.y // 16)), []).append((c, r))
    return lip


def backdrop(kit):
    """Render only: far ground ring, a belt of kit trees in groves (open fields to the east), far hills."""
    clip = (X0 + 2, X1 - 2, -Z1 + 2, -Z0 - 2)
    far = ground_mesh(X0 - 640, X1 + 640, -Z1 - 640, -Z0 + 640, 12.0, "FarGround", clip=clip, paint=False)
    far.data.materials.append(kit.mat)
    cx, cy = (X0 + X1) / 2, -(Z0 + Z1) / 2
    rng = random.Random(99)
    names = ("FirL", "FirM", "OakL", "BirchL", "FirL", "OakM")
    made = tries = 0
    while made < 260 and tries < 6000:
        tries += 1
        a = rng.uniform(0, 2 * math.pi)
        r = 115 + 300 * rng.random() ** 0.8
        p = Vector((cx + math.cos(a) * r, cy + math.sin(a) * r))
        if X0 - 16 < p.x < X1 + 16 and -Z1 - 16 < p.y < -Z0 + 16:
            continue
        east = p.x > X1 + 10
        if noise.noise(Vector((p.x / 70.0, p.y / 70.0, 7.7))) < (0.18 if east else 0.0):
            continue
        made += 1
        nm = rng.choice(("OakL", "OakM", "BirchL")) if east else rng.choice(names)
        src = kit.mesh(nm)
        ob = bpy.data.objects.new(nm, src.data)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = (p.x, p.y, height(p.x, p.y) - 0.6)
        ob.rotation_euler = (0, 0, rng.uniform(0, 6.28))
        s = rng.uniform(1.0, 1.5)
        ob.scale = (s, s, s)
    balls = []
    for k in range(28):
        a = 2 * math.pi * k / 28 + rng.uniform(-0.05, 0.05)
        if math.cos(a) > 0.55:          # keep the east horizon low: the Meadow fields run that way
            continue
        r = rng.uniform(640, 780)
        balls.append(((cx + math.cos(a) * r, cy + math.sin(a) * r, rng.uniform(-40, 10)), rng.uniform(200, 290)))
    mt = K.cloud(balls, 6000, res=26.0, lump=12.0, lump_freq=0.01, seed=4)
    K.paint_vertices(mt, lambda co, n: L.mix(C(96, 132, 88), C(150, 170, 120), max(0.0, min(1.0, co.z / 160.0)))
                     if n.z > 0.2 else C(90, 110, 100))
    mt.data.materials.append(kit.mat)


def import_glb(fname, tall):
    path = os.path.join(ROOT, "models", fname)
    if not os.path.exists(path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    if not meshes:
        return None
    for o in new:
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    parts = []
    for o in meshes:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(deps))
        me.transform(o.matrix_world)
        parts.append(me)
    vs = [v.co for me in parts for v in me.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    s = tall / max(mx.z - mn.z, 1e-3)
    base = Matrix.Diagonal((s, s, s, 1)) @ Matrix.Translation(Vector((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z)))
    for me in parts:
        me.transform(base)
    for o in new:
        bpy.data.objects.remove(o)
    return parts


def put(parts, x, y, yaw, s=1.0, name="Life"):
    for me in parts:
        c = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(c)
        c.location = (x, y, height(x, y) - 0.15)
        c.rotation_euler = (0, 0, yaw)
        c.scale = (s, s, s)


def life():
    sm = import_glb("slime.glb", 3.6)
    if sm:
        rng = random.Random(5)
        c, _ = RINGS[0]
        for k in range(5):
            a = 2 * math.pi * k / 5 + rng.uniform(-0.4, 0.4)
            r = rng.uniform(4, 13)
            put(sm, c.x + math.cos(a) * r, c.y + math.sin(a) * r, rng.uniform(0, 6.28), rng.uniform(0.85, 1.15))
    wf = import_glb("wolf.glb", 4.2)
    if wf:
        rng = random.Random(8)
        c, _ = RINGS[1]
        for k in range(3):
            a = 2 * math.pi * k / 3 + rng.uniform(-0.3, 0.3)
            r = rng.uniform(4, 9)
            put(wf, c.x + math.cos(a) * r, c.y + math.sin(a) * r, rng.uniform(0, 6.28), rng.uniform(0.95, 1.1))


def figure(x, z, yaw_deg):
    """Blocky 5.2-stud figure at Roblox (x, z), facing Roblox yaw (front -Z)."""
    f = K.scale_figure()
    f.data.materials.clear()
    f.data.materials.append(K.render_material())
    bx, by = x, -z
    f.location = (bx, by, height(bx, by) - 0.05)
    f.rotation_euler = (0, 0, math.radians(yaw_deg))
    return f


def look(scene, eye, tgt, fov_v):
    cam = K.camera(scene, eye, tgt)
    cam.data.sensor_fit = "VERTICAL"
    cam.data.sensor_height = 24.0
    cam.data.lens = 12.0 / math.tan(math.radians(fov_v) / 2)
    cam.data.clip_start = 0.3
    cam.data.clip_end = 4000
    return cam


def rbv(p):
    return Vector((p[0], -p[2], p[1]))


# figures per view: Roblox (x, z, yaw) -- yaw 90 faces west
FIGS = {"V1_gate_reveal": [(-229, -60, 60)], "V2_pool": [(-286, -58, 46)], "V3_wolf_edge": [(-254, -132, -53)],
        "V4_viewpoint": [(-261, -79, 120), (-244, -48, 30)], "V5_oak_roots": [(-318.3, -137.1, 130)],
        "above": [(-261, -79, 120), (-312, -113, 0)], "top": []}


def run(out_dir, views):
    L.reset(5)
    scene = bpy.context.scene
    kit = Kit()
    insts = []
    lip = build(kit, insts)
    g = ground_mesh(X0, X1, -Z1, -Z0, 1.0, "SliceGround")
    g.data.materials.append(kit.mat)
    wm = water_mesh(lip)
    wm.data.materials.append(S.water_mat())
    backdrop(kit)
    life()
    S.haze_material(kit.mat, dist=900.0, start=80.0)
    S.world_and_sun(scene)
    sun = scene.objects["sun"]
    d = Vector(SUN_DIR).normalized()          # ~9 am, from the east-south-east (recipe 6)
    sun.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    sun.data.energy = SUN_E
    os.makedirs(out_dir, exist_ok=True)

    # stats per H kit name: our mesh, tris, count, H's max
    rows, uniq, tot, tot_h = [], 0, 0, 0
    cnt = {}
    for k, name, ob, inside in insts:
        cnt[k] = cnt.get(k, 0) + 1
    seen = set()
    for k in sorted(cnt):
        name = MAP[k]
        t = K.tris(kit.src[name])
        if name not in seen:
            uniq += t
            seen.add(name)
        mx = D["kit"][k]["max_tris"]
        tot += t * cnt[k]
        tot_h += mx * cnt[k]
        rows.append("%-13s -> %-17s tris %6d  (H max %5d)%s  x%4d = %7d" % (
            k, name, t, mx, " OVER" if t > mx else "     ", cnt[k], t * cnt[k]))
    gt = len(g.data.polygons)
    rows.append("GiantOak size (x, y, z before 90/h scale): %.1f x %.1f x %.1f" % tuple(kit.dims["GiantOak"]))
    rows.append("unique kit tris: %d" % uniq)
    rows.append("slice + backdrop pieces (%d): %d tris (H's budget at full max: %d)" % (len(insts), tot, tot_h))
    rows.append("render ground mesh (1-stud grid, terrain in game): %d tris" % gt)
    with open(os.path.join(out_dir, PREFIX + "stats.txt"), "w") as fh:
        fh.write("\n".join(rows) + "\n")
    print("\n".join("STAT " + r for r in rows))

    vmap = {v["id"].split("_")[0]: v for v in D["views"]}
    for v in views:
        figs = []
        scene.render.resolution_x, scene.render.resolution_y = 1920, 1080
        cam_ortho = False
        if v in vmap:
            vd = vmap[v]
            vid = vd["id"]
            for fx, fz, fy in FIGS.get(vid, []):
                figs.append(figure(fx, fz, fy))
            look(scene, rbv(vd["eye"]), rbv(vd["target"]), vd["fov"])
            fname = PREFIX + "%s.png" % vid
        elif v == "above":
            for fx, fz, fy in FIGS["above"]:
                figs.append(figure(fx, fz, fy))
            look(scene, Vector((-128, -38, 215)), Vector((-300, 108, 32)), 40)
            fname = PREFIX + "above.png"
        elif v == "top":
            scene.render.resolution_x, scene.render.resolution_y = 1600, 1600
            cam = look(scene, Vector((-285, 95, 600)), Vector((-285, 95.01, 0)), 30)
            cam.data.type = "ORTHO"
            cam.data.ortho_scale = 156
            cam_ortho = True
            fname = PREFIX + "top.png"
        else:
            continue
        scene.render.filepath = os.path.join(out_dir, fname)
        bpy.ops.render.render(write_still=True)
        for f in figs:
            bpy.data.objects.remove(f)
        if cam_ortho:
            scene.camera.data.type = "PERSP"


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(args[0]) if args else os.path.join(ROOT, "concepts", "26-nature-kit-v2", "h-layout")
    run(out, args[1:] or ["V1", "V2", "V3", "V4", "V5", "above", "top"])
