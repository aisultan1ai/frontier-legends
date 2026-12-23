"""Benchmark slice (PLAN-1.0 stage 1): a 150 x 150 stud piece of the Meadow composed from nature_kit v2 models.

Every tree, bush, rock, cliff, grass, flower, reed, the waterfall and the giant oak in the slice is a linked
duplicate of one kit mesh (exactly what would be exported), so the render shows the real models. Ground is a
painted vertex-colour mesh (4 grass shades, path, sand, rock). Outside the slice: a render-only backdrop (far
hills and a ring of the same kit trees) for depth.

Layout (Blender: +x east, +y north, z up; slice x, y in -75..75):
  low   stream valley, water surface z 2.0, from the waterfall pool south-west then east off the slice
  mid   meadow terrace z ~5, the arrival path comes in from the south edge, fords the stream on stepping stones
  high  plateau z 26 in the north-east, stratified cliffs on its south-west face, a creek runs to the lip and
        falls 24 studs into the pool; the path ramps up the gentle east side to the giant oak at the centre,
        whose root opening faces south towards the valley.

    blender --background --factory-startup --python tools/blender/nature_slice.py -- <outdir> [views...]
views: arrival ford oak high (default all). Also writes slice-stats.txt (unique / scene triangle counts).
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import nature_kit as K  # noqa: E402

C = K.C
HALF = 75.0
WATER_Z = 2.0
PLAT_C = Vector((22.0, 40.0))
PLAT_R = 34.0
PLAT_Z = 26.0
MEADOW_Z = 5.0
OAK_POS = Vector((22.0, 43.0))
OAK_OPEN = -100.0                     # degrees from +x: the root opening faces south (slightly west)
FALL_ANG = math.radians(238.0)        # where the waterfall leaves the plateau (south-south-west face)
CLIFF_FROM, CLIFF_TO = math.radians(168.0), math.radians(300.0)

U_FALL = Vector((math.cos(FALL_ANG), math.sin(FALL_ANG)))
LIP = PLAT_C + U_FALL * (PLAT_R + 2.0)
POOL = PLAT_C + U_FALL * (PLAT_R + 12.0)
STREAM = [POOL, POOL + Vector((-8, -9)), Vector((-22, -18)), Vector((-12, -30)), Vector((8, -29)),
          Vector((34, -33)), Vector((60, -30)), Vector((95, -36))]
CREEK = [PLAT_C + Vector((-12, 30)), PLAT_C + Vector((-20, 16)), PLAT_C + Vector((-19, 2)),
         PLAT_C + U_FALL * (PLAT_R - 10), PLAT_C + U_FALL * (PLAT_R + 2.2)]
CREEK_S = None
PATH = [Vector((6, -95)), Vector((6, -62)), Vector((-1, -44)), Vector((-3, -30)), Vector((4, -18)),
        Vector((22, -8)), Vector((44, 2)), Vector((58, 16)), Vector((54, 28)), Vector((40, 22)),
        Vector((26, 18))]
FORD = 3                              # PATH index where it crosses the stream


def _init_creek():
    global CREEK_S
    CREEK_S = catmull(CREEK, 8)


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length, t


def poly_dist(p, pts):
    best = (1e9, 0, 0.0)
    for i in range(len(pts) - 1):
        d, t = seg_dist(p, pts[i], pts[i + 1])
        if d < best[0]:
            best = (d, i, t)
    return best


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def ang_in(a, a0, a1):
    a = (a - a0) % (2 * math.pi)
    return a <= (a1 - a0) % (2 * math.pi)


def edge_r(ang):
    return PLAT_R + 2.8 * noise.noise(Vector((math.cos(ang) * 1.4, math.sin(ang) * 1.4, 2.2)))


def catmull(pts, per=6):
    out = []
    P = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(per):
            t = k / per
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                              (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(pts[-1])
    return out


def cliff_weight(ang):
    """1 on the cliff face sector, 0 on the gentle ramp side, blended over 18 degrees."""
    def dist_out(a):
        if ang_in(a, CLIFF_FROM, CLIFF_TO):
            return 0.0
        d0 = abs(((a - CLIFF_FROM + math.pi) % (2 * math.pi)) - math.pi)
        d1 = abs(((a - CLIFF_TO + math.pi) % (2 * math.pi)) - math.pi)
        return min(d0, d1)
    return 1.0 - smooth(0.0, math.radians(18), dist_out(ang))


def height(x, y):
    p = Vector((x, y))
    z = MEADOW_Z + 1.4 * noise.noise(Vector((x / 46.0, y / 46.0, 0.3))) + 0.5 * noise.noise(Vector((x / 14.0, y / 14.0, 1.7)))
    # far rolling land outside the slice rises gently (bowl), so the slice sits in a valley
    r = max(abs(x), abs(y))
    z += 10.0 * smooth(HALF + 10, HALF + 160, r) + 6.0 * smooth(HALF + 120, HALF + 420, r)
    # plateau: steep step on the cliff sector, a long gentle ramp elsewhere
    d = (p - PLAT_C).length
    ang = math.atan2(y - PLAT_C.y, x - PLAT_C.x)
    w = cliff_weight(ang)
    er = edge_r(ang)
    band = 3.5 * w + 30.0 * (1 - w)
    rise = (PLAT_Z - MEADOW_Z) * (1 - smooth(er, er + band, d))
    dome = 2.2 * max(0.0, 1 - (d / er) ** 2)
    plat = MEADOW_Z + rise + dome + 0.8 * noise.noise(Vector((x / 16.0, y / 16.0, 5.0)))
    z = max(z, plat) if d < er + band else z
    # creek channel on the plateau
    dc, _, _ = poly_dist(p, CREEK_S)
    if d < er + 1.0:
        z -= 1.4 * (1 - smooth(1.2, 3.8, dc))
    # stream valley + pool
    ds, i, t = poly_dist(p, STREAM)
    width = 3.6 + 1.4 * noise.noise(Vector((x / 18.0, y / 18.0, 9.0)))
    bed = 0.6
    if d > PLAT_R + 4:
        bank = smooth(width, width + 9.0, ds)
        z = bed + (z - bed) * bank
        dp = (p - POOL).length
        z = bed + (z - bed) * smooth(7.5, 14.0, dp) if dp < 14.0 else z
    # path: flatten a little, sink slightly
    dpth, _, _ = poly_dist(p, PATH)
    if dpth < 4.0 and ds > width + 2:
        z -= 0.25 * (1 - smooth(1.5, 4.0, dpth))
    return z


_init_creek()


def normal_at(x, y, e=0.6):
    dx = height(x + e, y) - height(x - e, y)
    dy = height(x, y + e) - height(x, y - e)
    return Vector((-dx, -dy, 2 * e)).normalized()


GRASS = [C(78, 124, 54), C(98, 146, 60), C(120, 162, 66), C(148, 178, 78)]


def ground_colour(x, y, n):
    p = Vector((x, y))
    z = height(x, y)
    g = 0.5 + 0.5 * noise.noise(Vector((x / 22.0, y / 22.0, 3.3))) + 0.18 * noise.noise(Vector((x / 6.0, y / 6.0, 8.1)))
    g = max(0.0, min(0.999, g))
    k = int(g * 3.999)
    f = g * 4 - k
    col = L.mix(GRASS[min(k, 3)], GRASS[min(k + 1, 3)], smooth(0.35, 0.65, f))
    col = L.shade(col, 0.88 + 0.18 * max(0.0, n.dot(K.SUN)))
    # rock on steep ground
    if n.z < 0.78:
        col = L.mix(col, C(98, 92, 90), smooth(0.78, 0.5, n.z))
    # wet sand / mud by the water
    if z < WATER_Z + 1.1:
        col = L.mix(col, C(190, 172, 132), smooth(WATER_Z + 1.1, WATER_Z + 0.3, z))
    if z < WATER_Z - 0.2:
        col = L.mix(col, C(110, 106, 88), smooth(WATER_Z - 0.2, WATER_Z - 1.2, z))
    # path
    dpth, _, _ = poly_dist(p, PATH)
    pw = 2.1 + 0.5 * noise.noise(Vector((x / 9.0, y / 9.0, 4.4)))
    if dpth < pw + 1.4:
        col = L.mix(col, L.shade(C(180, 150, 104), 0.92 + 0.12 * noise.noise(Vector((x / 3.0, y / 3.0, 2.0)))),
                    1 - smooth(pw - 0.4, pw + 1.4, dpth))
    return col


def ground_mesh(x0, x1, y0, y1, step, name, clip_inner=None):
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
            if clip_inner and abs(cx) < clip_inner and abs(cy) < clip_inner:
                continue
            bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    ob = K.new_obj(name, bm)
    K.paint_vertices(ob, lambda co, n: ground_colour(co.x, co.y, normal_at(co.x, co.y)))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def water_mesh():
    """Water surface: one flat sheet at WATER_Z over the valley + the creek ribbon on the plateau."""
    bm = bmesh.new()
    step = 2.5
    n = int(2 * (HALF + 20) / step)
    for j in range(n):
        for i in range(n):
            x, y = -HALF - 20 + (i + 0.5) * step, -HALF - 20 + (j + 0.5) * step
            if height(x, y) > WATER_Z + 1.5:
                continue
            h = step / 2 + 0.05
            vs = [bm.verts.new((x + dx, y + dy, WATER_Z)) for dx, dy in ((-h, -h), (h, -h), (h, h), (-h, h))]
            bm.faces.new(vs)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.2)
    # creek on the plateau
    pts = catmull(CREEK, 8)
    rows = []
    for i, a in enumerate(pts):
        b = pts[min(i + 1, len(pts) - 1)]
        c = pts[max(i - 1, 0)]
        d = (b - c)
        side = Vector((-d.y, d.x)).normalized() * (1.5 + 0.3 * math.sin(i * 0.9))
        za = min(height(a.x, a.y) + 0.45, PLAT_Z + 1.2)
        rows.append((bm.verts.new((a.x - side.x, a.y - side.y, za)), bm.verts.new((a.x + side.x, a.y + side.y, za))))
    for (a0, a1), (b0, b1) in zip(rows, rows[1:]):
        bm.faces.new((a0, a1, b1, b0))
    ob = K.new_obj("Water", bm)
    return ob


# ------------------------------------------------------------------------------------------------ scene

class Slice:
    def __init__(self, seed=5):
        self.rng = random.Random(seed)
        self.kit = {}
        self.inst = []              # (name, obj)
        self.mat = K.render_material()

    def mesh(self, name):
        if name not in self.kit:
            if name == "Waterfall":
                ob = K.waterfall((PLAT_Z - 0.6) - (WATER_Z - 0.4), 12.5, 101)
            elif name == "GiantOak":
                ob = K.giant_oak(7, OAK_OPEN)
            else:
                ob = K.KIT[name]()
            ob.data.materials.clear()
            ob.data.materials.append(self.mat)
            ob.location = (0, 0, -5000)
            self.kit[name] = ob
        return self.kit[name]

    def place(self, name, x, y, yaw=None, s=1.0, z=None, sink=0.3, sz=None, inside=True):
        src = self.mesh(name)
        ob = bpy.data.objects.new(name + "_i", src.data)
        bpy.context.scene.collection.objects.link(ob)
        yaw = self.rng.uniform(0, 2 * math.pi) if yaw is None else yaw
        zz = height(x, y) - sink if z is None else z
        ob.location = (x, y, zz)
        ob.rotation_euler = (0, 0, yaw)
        ob.scale = (s, s, s if sz is None else sz)
        self.inst.append((name, ob, inside))
        return ob

    def free(self, p, path=5.0, stream=6.5, oak=33.0, cliff=True, plateau=None):
        if abs(p.x) > HALF - 1 or abs(p.y) > HALF - 1:
            return False
        if poly_dist(p, PATH)[0] < path:
            return False
        if height(p.x, p.y) < WATER_Z + 0.6 or poly_dist(p, STREAM)[0] < stream:
            return False
        if (p - OAK_POS).length < oak:
            return False
        d = (p - PLAT_C).length
        if cliff and PLAT_R - 2 < d < PLAT_R + 9 and cliff_weight(math.atan2(p.y - PLAT_C.y, p.x - PLAT_C.x)) > 0.2:
            return False
        if poly_dist(p, CREEK_S)[0] < 4.0 and d < PLAT_R + 4:
            return False
        if plateau is not None and (d < PLAT_R) != plateau:
            return False
        if normal_at(p.x, p.y).z < 0.86:
            return False
        return True


def build(sl):
    rng = sl.rng
    # --- giant oak
    sl.place("GiantOak", OAK_POS.x, OAK_POS.y, yaw=0.0, sink=0.8)
    # --- cliffs along the plateau's south-west face
    span = CLIFF_TO - CLIFF_FROM
    n = 13
    angs = [CLIFF_FROM + span * (k + 0.5) / n for k in range(n)]
    angs = [a for a in angs if abs(a - FALL_ANG) > 0.36]          # notch for the falls
    angs += [FALL_ANG - 0.40, FALL_ANG + 0.40]
    for k, a in enumerate(sorted(angs)):
        a += rng.uniform(-0.02, 0.02)
        u = Vector((math.cos(a), math.sin(a)))
        rc = edge_r(a) + 1.8 + rng.uniform(-1.2, 1.4)
        p = PLAT_C + u * rc
        face = PLAT_C + u * (PLAT_R + 7.5)
        base = min(height(face.x, face.y), MEADOW_Z + 1.0) - 1.5
        top = PLAT_Z + 0.9
        kind = "CliffTall" if k % 4 != 1 else "CliffLedge"
        model_h = 26.4 if kind == "CliffTall" else 14.3
        sz = (top - base) / model_h
        sl.place(kind, p.x, p.y, yaw=a - math.pi / 2 + rng.uniform(-0.12, 0.12),
                 s=(1.12 if kind == "CliffTall" else 1.2) * rng.uniform(0.95, 1.08), sz=sz, z=base)
    for a in (CLIFF_FROM - 0.06, CLIFF_TO + 0.06):            # spurs where the face turns into the ramp
        u = Vector((math.cos(a), math.sin(a)))
        p = PLAT_C + u * (PLAT_R + 4)
        sl.place("CliffSpur", p.x, p.y, yaw=a - math.pi / 2, s=1.2, sz=1.1)
    # --- waterfall in front of the face, with talus and wet rocks
    lipz = WATER_Z - 0.4
    wf = sl.place("Waterfall", LIP.x, LIP.y, yaw=FALL_ANG - math.pi / 2, z=lipz)
    for k in range(14):                                         # talus boulders at the cliff foot
        a = CLIFF_FROM + span * rng.random()
        if abs(a - FALL_ANG) < 0.16:
            continue
        u = Vector((math.cos(a), math.sin(a)))
        p = PLAT_C + u * (PLAT_R + rng.uniform(7.5, 11))
        if height(p.x, p.y) < WATER_Z + 0.3:
            continue
        sl.place(rng.choice(("BoulderB", "BoulderC", "BoulderA")), p.x, p.y, s=rng.uniform(0.8, 1.3), sink=0.5)
    # --- stepping stones across the ford
    a, b = PATH[FORD - 1], PATH[FORD + 1]
    for k in range(7):
        t = (k + 0.5) / 7
        p = a + (b - a) * t
        if height(p.x, p.y) < WATER_Z + 0.8:
            sl.place("BoulderB", p.x + rng.uniform(-0.4, 0.4), p.y, s=0.62, sz=0.55, z=WATER_Z - 1.4)
    # --- trees: framing groves + a few meadow singles + depth behind the oak
    groves = [  # (centre, radius, count, species weights)
        (Vector((-62, 40)), 16, 9, ("FirL", "FirM", "FirM", "FirS", "BirchM")),
        (Vector((-60, -10)), 14, 6, ("FirM", "FirL", "BirchL", "BirchM")),
        (Vector((-50, -58)), 14, 6, ("OakL", "OakM", "BirchM", "FirM")),
        (Vector((62, -58)), 13, 5, ("OakL", "OakM", "BirchL")),
        (Vector((66, -6)), 10, 4, ("BirchL", "BirchM", "OakM")),
        (Vector((-24, 62)), 12, 6, ("FirL", "FirM", "BirchL", "FirS")),
        (Vector((40, 66)), 12, 5, ("FirL", "FirM", "BirchM")),
        (Vector((-30, -12)), 7, 3, ("BirchM", "BirchS", "BirchL")),
    ]
    trees = []
    for c, r, cnt, sp in groves:
        tries = 0
        made = 0
        while made < cnt and tries < 200:
            tries += 1
            p = c + Vector((rng.gauss(0, r * 0.5), rng.gauss(0, r * 0.5)))
            if not sl.free(p, path=6, stream=7, oak=36):
                continue
            if any((p - q).length < 7.5 for q in trees):
                continue
            sl.place(rng.choice(sp), p.x, p.y, s=rng.uniform(0.9, 1.15), sink=0.4)
            trees.append(p)
            made += 1
    for p in (Vector((-32, -44)), Vector((30, -46)), Vector((44, -20)), Vector((-40, 14)), Vector((16, 4))):
        if sl.free(p, path=6, stream=7, oak=36):
            sl.place(rng.choice(("OakM", "OakL", "OakS")), p.x, p.y, s=rng.uniform(0.95, 1.15), sink=0.4)
            trees.append(p)
    # --- bushes at tree feet, cliff foot, path sides
    for q in list(trees):
        for k in range(rng.randint(0, 2)):
            p = q + Vector((rng.uniform(-6, 6), rng.uniform(-6, 6)))
            if sl.free(p, path=3.5, stream=5):
                sl.place(rng.choice(("BushRound", "BushLow", "BushFlower")), p.x, p.y, s=rng.uniform(0.8, 1.2))
    for k in range(12):
        a = CLIFF_FROM + span * rng.random()
        u = Vector((math.cos(a), math.sin(a)))
        p = PLAT_C + u * (PLAT_R + rng.uniform(9, 13))
        if sl.free(p, path=3.5, stream=5, cliff=False):
            sl.place(rng.choice(("BushRound", "BushLow")), p.x, p.y, s=rng.uniform(0.9, 1.3))
    for k in range(14):
        i = rng.randrange(len(PATH) - 1)
        p = PATH[i] + (PATH[i + 1] - PATH[i]) * rng.random()
        d = PATH[i + 1] - PATH[i]
        side = Vector((-d.y, d.x)).normalized() * rng.choice((-1, 1)) * rng.uniform(4.5, 7)
        p = p + side
        if sl.free(p, path=3.8, stream=5):
            sl.place(rng.choice(("BushFlower", "BushRound", "BushLow")), p.x, p.y, s=rng.uniform(0.8, 1.1))
    # --- boulder groups
    for c in (Vector((-38, -38)), Vector((24, -60)), Vector((52, -14)), Vector((-46, 24)), Vector((-24, -62)),
              Vector((56, 52))):
        if sl.free(c, path=5, stream=5, plateau=None):
            sl.place(rng.choice(("BoulderC", "BoulderD")), c.x, c.y, s=rng.uniform(0.9, 1.2), sink=0.6)
            for k in range(rng.randint(2, 3)):
                p = c + Vector((rng.uniform(-6, 6), rng.uniform(-6, 6)))
                if sl.free(p, path=3, stream=4):
                    sl.place(rng.choice(("BoulderA", "BoulderB")), p.x, p.y, s=rng.uniform(0.8, 1.3), sink=0.3)
    # --- reeds along the stream banks
    for k in range(60):
        i = rng.randrange(len(STREAM) - 1)
        p = STREAM[i] + (STREAM[i + 1] - STREAM[i]) * rng.random()
        d = STREAM[i + 1] - STREAM[i]
        side = Vector((-d.y, d.x)).normalized() * rng.choice((-1, 1))
        for off in (3.5, 4.5, 5.5, 6.5):
            q = p + side * (off + rng.uniform(-0.5, 0.5))
            z = height(q.x, q.y)
            if WATER_Z - 0.6 < z < WATER_Z + 1.0 and abs(q.x) < HALF and abs(q.y) < HALF:
                sl.place("Reeds", q.x, q.y, s=rng.uniform(0.75, 1.2), sink=0.2)
                break
    # --- flower drifts (one species per drift, gaussian), daisies near the path
    drifts = [("FlowersDaisy", Vector((-12, -46)), 7, 22), ("FlowersButtercup", Vector((24, -40)), 8, 24),
              ("FlowersLavender", Vector((-34, -50)), 6, 16), ("FlowersPoppy", Vector((36, -16)), 6, 14),
              ("FlowersDaisy", Vector((14, -6)), 6, 16), ("FlowersButtercup", Vector((-44, 4)), 7, 16),
              ("FlowersLavender", Vector((48, 28)), 6, 14), ("FlowersDaisy", Vector((10, 50)), 6, 14),
              ("FlowersPoppy", Vector((-16, -14)), 5, 10), ("FlowersButtercup", Vector((32, 34)), 6, 12)]
    for name, c, r, cnt in drifts:
        for k in range(cnt):
            p = c + Vector((rng.gauss(0, r * 0.55), rng.gauss(0, r * 0.55)))
            if sl.free(p, path=2.8, stream=5, oak=24, cliff=True):
                sl.place(name, p.x, p.y, s=rng.uniform(0.85, 1.25), sink=0.1)
    # --- grass clumps: density follows a noise field, thicker at edges and around rocks
    made = 0
    tries = 0
    while made < 1100 and tries < 9000:
        tries += 1
        p = Vector((rng.uniform(-HALF, HALF), rng.uniform(-HALF, HALF)))
        dens = 0.55 + 0.45 * noise.noise(Vector((p.x / 18.0, p.y / 18.0, 6.6)))
        if rng.random() > dens:
            continue
        if not sl.free(p, path=2.6, stream=4.2, oak=20, cliff=True):
            continue
        sl.place(rng.choice(("GrassA", "GrassA", "GrassB", "GrassC")), p.x, p.y, s=rng.uniform(0.8, 1.35), sink=0.1)
        made += 1
    # --- slimes (B's monster model) for life and scale
    return wf


def backdrop(sl):
    """Render-only: far land ring and a forest belt of kit trees outside the slice."""
    far = ground_mesh(-520, 520, -520, 520, 13.0, "FarGround", clip_inner=HALF)
    far.data.materials.append(sl.mat)
    rng = random.Random(99)
    names = ("FirL", "FirM", "OakL", "BirchL", "FirL", "OakM")
    made = 0
    while made < 230:
        a = rng.uniform(0, 2 * math.pi)
        r = HALF + 30 + 260 * rng.random() ** 0.7
        p = Vector((math.cos(a) * r, math.sin(a) * r))
        if max(abs(p.x), abs(p.y)) < HALF + 24:
            continue
        if noise.noise(Vector((p.x / 70.0, p.y / 70.0, 7.7))) < 0.05:      # groves with open meadow between
            continue
        made += 1
        if poly_dist(p, STREAM)[0] < 10 or poly_dist(p, PATH)[0] < 8:
            continue
        o = sl.place(rng.choice(names), p.x, p.y, s=rng.uniform(1.0, 1.6), sink=0.6, inside=False)
    # far mountains: big soft lumps beyond the forest
    balls = []
    for k in range(26):
        a = 2 * math.pi * k / 26 + rng.uniform(-0.05, 0.05)
        r = rng.uniform(560, 700)
        balls.append(((math.cos(a) * r, math.sin(a) * r, rng.uniform(-40, 10)), rng.uniform(200, 290)))
    mt = K.cloud(balls, 6000, res=26.0, lump=12.0, lump_freq=0.01, seed=4)
    K.paint_vertices(mt, lambda co, n: L.mix(C(96, 132, 88), C(150, 170, 120), max(0.0, min(1.0, co.z / 160.0)))
                     if n.z > 0.2 else C(90, 110, 100))
    mt.data.materials.append(sl.mat)


def import_slime():
    """B's slime monster (render only, for life and scale), normalised to ~3.6 studs tall."""
    path = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "models", "slime.glb"))
    if not os.path.exists(path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    if not meshes:
        return None
    mn, mx = L.bbox(meshes)
    s = 3.6 / max(mx.z - mn.z, 1e-3)
    base = Matrix.Diagonal((s, s, s, 1)) @ Matrix.Translation(Vector((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z)))
    parts = [(o.data, base @ o.matrix_world) for o in meshes]
    for o in meshes:
        o.hide_render = True
        o.location.z -= 5000
    return parts


def put_slime(parts, x, y, yaw, s=1.0):
    M = Matrix.Translation(Vector((x, y, height(x, y) - 0.15))) @ Matrix.Rotation(yaw, 4, "Z") @ \
        Matrix.Diagonal((s, s, s, 1))
    for data, mw in parts:
        c = bpy.data.objects.new("Slime", data)
        bpy.context.scene.collection.objects.link(c)
        c.matrix_world = M @ mw


# ------------------------------------------------------------------------------------------------ look

def haze_material(mat, fog=(0.70, 0.79, 0.86), dist=900.0, start=70.0):
    nt = mat.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    cam = nt.nodes.new("ShaderNodeCameraData")
    m0 = nt.nodes.new("ShaderNodeMath")
    m0.operation = "SUBTRACT"
    m0.use_clamp = True
    m0.inputs[1].default_value = start
    nt.links.new(cam.outputs["View Distance"], m0.inputs[0])
    m1 = nt.nodes.new("ShaderNodeMath")
    m1.operation = "DIVIDE"
    m1.inputs[1].default_value = -dist
    nt.links.new(m0.outputs[0], m1.inputs[0])
    m2 = nt.nodes.new("ShaderNodeMath")
    m2.operation = "EXPONENT"
    nt.links.new(m1.outputs[0], m2.inputs[0])
    m3 = nt.nodes.new("ShaderNodeMath")
    m3.operation = "SUBTRACT"
    m3.inputs[0].default_value = 1.0
    nt.links.new(m2.outputs[0], m3.inputs[1])
    m4 = nt.nodes.new("ShaderNodeMath")
    m4.operation = "MULTIPLY"
    m4.inputs[1].default_value = 0.8
    nt.links.new(m3.outputs[0], m4.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = (*fog, 1)
    em.inputs[1].default_value = 1.0
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(m4.outputs[0], mix.inputs[0])
    nt.links.new(bsdf.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])


def water_mat():
    m = bpy.data.materials.new("slice_water")
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (0.06, 0.25, 0.30, 1)
    b.inputs["Roughness"].default_value = 0.12
    return m


def world_and_sun(scene):
    scene.render.engine = "BLENDER_EEVEE"
    w = bpy.data.worlds.new("sky")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.80, 0.85, 0.88, 1)
    ramp.color_ramp.elements[1].position = 0.45
    ramp.color_ramp.elements[1].color = (0.30, 0.52, 0.86, 1)
    nt.links.new(sep.outputs["Z"], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.85
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.6
    sun.data.color = (1.0, 0.93, 0.80)
    sun.data.angle = math.radians(2.5)
    d = Vector((0.55, -0.62, 0.56)).normalized()            # morning sun from the south-east, ~34 deg up
    sun.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    try:
        scene.eevee.taa_render_samples = 64
    except AttributeError:
        pass


def look(scene, eye, target, lens):
    cam = K.camera(scene, eye, target, lens=lens)
    cam.data.clip_start = 0.3
    cam.data.clip_end = 4000
    return cam


def figure_at(x, y, yaw):
    f = K.scale_figure()
    f.data.materials.clear()
    f.data.materials.append(K.render_material())
    f.location = (x, y, max(height(x, y) - 0.05, WATER_Z + 0.55))     # on a stepping stone at the ford
    f.rotation_euler = (0, 0, yaw)
    return f


def run(out_dir, views):
    L.reset(5)
    scene = bpy.context.scene
    sl = Slice()
    build(sl)
    g = ground_mesh(-HALF - 20, HALF + 20, -HALF - 20, HALF + 20, 1.25, "SliceGround")
    g.data.materials.append(sl.mat)
    wm = water_mesh()
    wm.data.materials.append(water_mat())
    backdrop(sl)
    sm = import_slime()
    if sm:
        for x, y, yaw in ((-9, -42, 0.4), (14, -40, 2.8), (24, -20, 4.0), (-12, -22, 1.0), (-14, -50, 3.3)):
            put_slime(sm, x, y, yaw, s=random.Random(int(x * 7 + y)).uniform(0.85, 1.15))
    haze_material(sl.mat)
    world_and_sun(scene)
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1080
    os.makedirs(out_dir, exist_ok=True)

    # stats: unique kit meshes and placed instances inside the slice (backdrop excluded)
    lines = []
    uniq = 0
    scene_tris = 0
    counts = {}
    for name, ob, inside in sl.inst:
        if inside:
            counts[name] = counts.get(name, 0) + 1
    for name in sorted(counts):
        t = K.tris(sl.kit[name])
        uniq += t
        scene_tris += t * counts[name]
        lines.append("%-18s tris %6d  x%4d  = %8d" % (name, t, counts[name], t * counts[name]))
    gt = sum(len(p.vertices) - 2 for p in g.data.polygons)
    lines.append("ground (170 x 170 painted mesh, 1.25 grid)  tris %d" % gt)
    lines.append("unique kit tris in slice: %d" % uniq)
    lines.append("scene tris in slice (instances, no ground): %d" % scene_tris)
    with open(os.path.join(out_dir, "slice-stats.txt"), "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("\n".join("STAT " + s for s in lines))

    fig_yaw = 0.0
    shots = {
        # arrival: on the path at the south edge, looking north over the valley to the waterfall, cliffs and oak
        "arrival": (Vector((4.5, -55)), math.radians(95), Vector((3, -72)), 8.5, Vector((4, 4, 15)), 22),
        # the ford: by the stepping stones, looking at the waterfall and pool
        "ford": (Vector((-3.2, -31)), math.radians(95), Vector((-2, -49)), 7.5, Vector((2, 8, 13)), 24),
        # the oak: on the plateau in front of the root opening, looking up at the crown
        "oak": (Vector((21, 24)), math.radians(80), Vector((23, 7.5)), 4.5, Vector((22, 43, 50)), 15),
    }
    for v in views:
        figs = []
        if v in shots:
            fp, fy, eye2, eh, tgt, lens = shots[v]
            figs.append(figure_at(fp.x, fp.y, fy))
            eye = Vector((eye2.x, eye2.y, height(eye2.x, eye2.y) + eh))
            look(scene, eye, tgt, lens)
        elif v == "high":
            figs.append(figure_at(4.5, -50, math.radians(100)))
            figs.append(figure_at(19, 20, math.radians(80)))
            look(scene, Vector((-104, -172, 140)), Vector((12, 16, 40)), 26)
        else:
            continue
        scene.render.filepath = os.path.join(out_dir, "slice-%s.png" % v)
        bpy.ops.render.render(write_still=True)
        for f in figs:
            bpy.data.objects.remove(f)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(args[0]) if args else os.path.abspath("concepts/26-nature-kit-v2")
    run(out, args[1:] or ["arrival", "ford", "oak", "high"])
