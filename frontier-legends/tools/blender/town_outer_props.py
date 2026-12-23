"""Greenhaven landscape props (round town v4): the N windmill, the W river bridge and the S ruin arches.

    blender --background --factory-startup --python tools/blender/town_outer_props.py -- concepts/25-town/landscape/props
    blender --background --factory-startup --python tools/blender/town_outer_props.py -- concepts/25-town/landscape/props --export models/town/landscape/props

Same painter / stone as the town kit and the wall (town_kit / town_walls). Owner rules: no X, + or cross shapes (the mill
has 5 solid cloth sails, never 4, and no lattice), no grids, round arches only and with nothing filling them, no spires
(the mill cap is a low blunt cone).

Piece axes (Blender): z up; pivot = ground level, centre of the piece. Roblox front (LookVector, -Z) = Blender +y.
  * Windmill: sails on the +y face (LookVector); yaw it so LookVector points at the town (Landscape.json: yaw 166).
  * Bridge: long axis along x (the W road runs along Roblox X), yaw 0; pivot on the road level at the bank (y 2.5).
  * RuinArches: the row runs along x, yaw 7 at bearing 173; RuinPillar: a loose broken column.
Collision: boxes / slabs for the mill tower, the bridge deck ramps and parapets, the arch piers.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_walls as W  # noqa: E402  (library import; parses the same <out_dir> argument)
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

TL, K, L = W.TL, W.K, W.L
bx, cyl = TL.bx, TL.cyl
rng = K.rng
EXPORT = W.EXPORT
OUT = W.OUT
args = W.args


# ------------------------------------------------------------------ strip solids (convex columns: no fill across openings)
def strip_solid(name, xs, bottom, top, y0, y1, t, tag_fn=None):
    """Solid between y0..y1 whose outline in x-z is bounded by bottom(x) and top(x), sampled at xs. Every column is a
    convex quad, so arches stay open."""
    bm = bmesh.new()
    F, B = [], []
    for x in xs:
        F.append((bm.verts.new((x, y0, bottom(x))), bm.verts.new((x, y0, top(x)))))
        B.append((bm.verts.new((x, y1, bottom(x))), bm.verts.new((x, y1, top(x)))))
    faces = []
    for i in range(len(xs) - 1):
        faces.append(bm.faces.new((F[i][0], F[i + 1][0], F[i + 1][1], F[i][1])))     # front (y0)
        faces.append(bm.faces.new((B[i][0], B[i][1], B[i + 1][1], B[i + 1][0])))     # back (y1)
        faces.append(bm.faces.new((F[i][1], F[i + 1][1], B[i + 1][1], B[i][1])))     # top
        faces.append(bm.faces.new((F[i][0], B[i][0], B[i + 1][0], F[i + 1][0])))     # bottom / intrados
    bm.faces.new((F[0][0], F[0][1], B[0][1], B[0][0]))
    bm.faces.new((F[-1][0], B[-1][0], B[-1][1], F[-1][1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return L.obj_from_bm(bm, name, t)


def arch_ring(name, cx, span, spring, y0, y1, thick, n=13, proud=0.2):
    """Voussoir band round a semicircular intrados (alternating light / dark stones), standing proud of both faces."""
    objs = []
    r0, r1 = span / 2, span / 2 + thick
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        bm = bmesh.new()
        pts = [(cx - r0 * math.cos(a0), spring + r0 * math.sin(a0)), (cx - r0 * math.cos(a1), spring + r0 * math.sin(a1)),
               (cx - r1 * math.cos(a1), spring + r1 * math.sin(a1)), (cx - r1 * math.cos(a0), spring + r1 * math.sin(a0))]
        f = [bm.verts.new((x, y0 - proud, z)) for x, z in pts]
        b = [bm.verts.new((x, y1 + proud, z)) for x, z in pts]
        bm.faces.new(f)
        bm.faces.new(b[::-1])
        for k in range(4):
            bm.faces.new((f[k], f[(k + 1) % 4], b[(k + 1) % 4], b[k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        objs.append(L.obj_from_bm(bm, name, "vous2" if i % 2 else "vous"))
    return objs


# ------------------------------------------------------------------ windmill
def piece_windmill(sc):
    rng.seed(41)
    o = []
    o.append(cyl("plinth", (0, 0, -2.0), 8.6, 3.0, "plinth", segs=16))
    prof = [(7.6, 0.6), (7.2, 8.0), (6.4, 16.0), (5.6, 23.5)]
    o.append(L.lathe("tower", prof, 16, t="stone", cap_bottom=False, cap_top=True))
    o.append(cyl("course1", (0, 0, 8.0), 7.5, 0.7, "plinth", segs=16))
    o.append(cyl("course2", (0, 0, 16.0), 6.7, 0.7, "plinth", segs=16))
    o.append(cyl("eave", (0, 0, 23.3), 6.4, 0.8, "oak", segs=16))
    o.append(L.lathe("cap", [(6.9, 24.0), (5.4, 27.0), (2.6, 30.5), (1.0, 31.6), (0.0, 31.8)], 16, t="roof",
                     cap_bottom=True, cap_top=False))
    # door and two single windows on the town side (+y), as dark recesses
    o.append(bx("door_frame", -2.1, 6.4, 0.0, 2.1, 7.8, 6.2, "quoin", bevel=0.08))
    o.append(bx("door", -1.5, 7.3, 0.2, 1.5, 7.9, 5.6, "plank"))
    for z in (11.0, 18.0):
        o.append(bx("win", -0.7, 6.3 - (z - 11) * 0.11, z, 0.7, 7.3 - (z - 11) * 0.11, z + 2.4, "recess"))
    # hub + 5 sails on the +y face, solid cloth, each on one spar
    hub_y, hub_z = 6.6, 25.0
    o.append(cyl("hub", (0, hub_y - 1.0, hub_z), 1.3, 2.4, "iron", segs=10, axis="Y"))
    o.append(cyl("axle", (0, 3.0, hub_z), 0.7, 4.0, "walnut", segs=8, axis="Y"))
    sails = []
    for k in range(5):
        a = math.radians(14 + 72 * k)
        d = Vector((math.sin(a), 0, math.cos(a)))
        tn = Vector((math.cos(a), 0, -math.sin(a)))
        c = Vector((0, hub_y + 1.0, hub_z))
        bm = bmesh.new()
        sp = [c + d * 1.0 + tn * -0.35, c + d * 22.0 + tn * -0.35, c + d * 22.0 + tn * 0.35, c + d * 1.0 + tn * 0.35]
        f = [bm.verts.new(p) for p in sp]
        b = [bm.verts.new(p + Vector((0, 0.7, 0))) for p in sp]
        bm.faces.new(f)
        bm.faces.new(b[::-1])
        for i in range(4):
            bm.faces.new((f[i], f[(i + 1) % 4], b[(i + 1) % 4], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        sails.append(L.obj_from_bm(bm, "spar", "oak"))
        bm = bmesh.new()
        cl = [c + d * 4.0 + tn * 0.4, c + d * 21.5 + tn * 0.4, c + d * 21.5 + tn * 4.6, c + d * 4.0 + tn * 3.6]
        f = [bm.verts.new(p + Vector((0, 0.2, 0))) for p in cl]
        b = [bm.verts.new(p + Vector((0, 0.5, 0))) for p in cl]
        bm.faces.new(f)
        bm.faces.new(b[::-1])
        for i in range(4):
            bm.faces.new((f[i], f[(i + 1) % 4], b[(i + 1) % 4], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        sails.append(L.obj_from_bm(bm, "sail", "cloth"))
    sc.add(o, roof=K.PAL["terra"])
    sc.add(sails)
    sc.box("Tower", -6.4, -6.4, 0, 6.4, 6.4, 24)
    sc.spots["Door"] = (0, 8.5, 0)


# ------------------------------------------------------------------ bridge
BR_L, BR_W, BR_SPAN = 46.0, 14.0, 24.0


def piece_bridge(sc):
    """Stone road bridge with one segmental arch. Pivot on the road level at the banks (Roblox y 2.5); the river
    surface is 2.5 below the pivot."""
    rng.seed(43)
    half = BR_L / 2

    def deck(x):           # top of the roadway: gentle hump
        return 0.35 + 4.4 * math.cos(math.pi * x / BR_L / 1.05) ** 2

    R = (BR_SPAN / 2) ** 2 / (2 * 5.8) + 5.8 / 2     # segmental arch: rise 5.8 above the springing (z -2.4)
    zc = -2.4 + 5.8 - R

    def intrados(x):
        if abs(x) < BR_SPAN / 2:
            return zc + math.sqrt(max(0.0, R * R - x * x))
        return -5.0

    xs = sorted(set([-half + i * 1.0 for i in range(int(BR_L) + 1)] + [-BR_SPAN / 2, BR_SPAN / 2,
                    -BR_SPAN / 2 - 1e-3, BR_SPAN / 2 + 1e-3]))
    y0, y1 = -BR_W / 2, BR_W / 2
    o = [strip_solid("body", xs, intrados, lambda x: deck(x) - 0.4, y0, y1, "stone")]
    o.append(strip_solid("road", xs, lambda x: deck(x) - 0.45, deck, y0 + 1.0, y1 - 1.0, "plinth"))
    for ya, yb in ((y0 - 0.15, y0 + 1.0), (y1 - 1.0, y1 + 0.15)):
        o.append(strip_solid("parapet", xs, lambda x: deck(x) - 0.4, lambda x: deck(x) + 2.4, ya, yb, "stone"))
        o.append(strip_solid("coping", xs, lambda x: deck(x) + 2.4, lambda x: deck(x) + 2.85, ya - 0.15, yb + 0.15,
                             "quoin"))
    # voussoirs: a band following the segmental intrados on both faces
    a0 = math.asin(BR_SPAN / 2 / R)
    n = 11
    for i in range(n):
        t0, t1 = -a0 + 2 * a0 * i / n, -a0 + 2 * a0 * (i + 1) / n
        pts = [(R * math.sin(t0), zc + R * math.cos(t0)), (R * math.sin(t1), zc + R * math.cos(t1)),
               ((R + 1.3) * math.sin(t1), zc + (R + 1.3) * math.cos(t1)),
               ((R + 1.3) * math.sin(t0), zc + (R + 1.3) * math.cos(t0))]
        for ys, sgn in ((y0, -1), (y1, 1)):
            bm = bmesh.new()
            f = [bm.verts.new((x, ys + sgn * 0.22, z)) for x, z in pts]
            b = [bm.verts.new((x, ys - sgn * 0.05, z)) for x, z in pts]
            bm.faces.new(f)
            bm.faces.new(b[::-1])
            for k in range(4):
                bm.faces.new((f[k], f[(k + 1) % 4], b[(k + 1) % 4], b[k]))
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            o.append(L.obj_from_bm(bm, "vous", "vous2" if i % 2 else "vous"))
    # end posts and wing stones
    for sx in (-1, 1):
        for ys in (y0 - 0.4, y1 - 1.0):
            x = sx * (half - 0.9)
            o.append(bx("post", x - 1.0, ys, deck(x) - 0.5, x + 1.0, ys + 1.4, deck(x) + 3.4, "quoin", bevel=0.1))
        o.append(bx("footing", sx * half - 3.0 * (sx > 0), y0 - 0.6, -5.0, sx * half + 3.0 * (sx < 0), y1 + 0.6, 0.4,
                    "plinth_dk"))
    sc.add(o)
    # collision: two ramps meeting at the crown, plus the parapets
    sc.slab("DeckW", (-half, 0, deck(-half)), (0, 0, deck(0)), "y", y0 + 1.0, y1 - 1.0)
    sc.slab("DeckE", (0, 0, deck(0)), (half, 0, deck(half)), "y", y0 + 1.0, y1 - 1.0)
    sc.box("ParapetS", -half, y0 - 0.15, 0, half, y0 + 1.0, deck(0) + 2.85)
    sc.box("ParapetN", -half, y1 - 1.0, 0, half, y1 + 0.15, deck(0) + 2.85)


# ------------------------------------------------------------------ ruins
RU_SPAN, RU_N, RU_H, RU_D = 21.0, 4, 40.0, 5.6


def piece_ruin_arches(sc):
    """A row of plain round arches (an old aqueduct), 4 bays; the last pier stands broken and its arch is gone."""
    rng.seed(47)
    pier = RU_SPAN * 0.22
    total = RU_N * RU_SPAN + pier
    x0 = -total / 2
    spring = RU_H * 0.6
    y0, y1 = -RU_D / 2, RU_D / 2
    o = []
    piers = [x0 + k * RU_SPAN for k in range(RU_N + 1)]
    broken = {RU_N}                      # last pier: a stump
    for k, px in enumerate(piers):
        h = RU_H if k not in broken else RU_H * 0.42
        o.append(W.gbox("pier", px, y0, -3.0, px + pier, y1, h if k not in broken else h, "stone", nx=1, nz=6))
        o.append(bx("plinth", px - 0.5, y0 - 0.5, -0.5, px + pier + 0.5, y1 + 0.5, 2.2, "plinth", bevel=0.1))
        o.append(bx("impost", px - 0.35, y0 - 0.3, spring - 0.6, px + pier + 0.35, y1 + 0.3, spring, "plinth",
                    bevel=0.06) if k not in broken else None)
        if k in broken:   # jagged top of the stump
            for j in range(3):
                hx = px + pier * (0.15 + 0.3 * j)
                o.append(bx("chunk", hx, y0 + 0.4, h, hx + pier * 0.28, y1 - 0.3, h + rng.uniform(1.0, 3.4), "stone"))
    for k in range(RU_N):
        if k + 1 in broken:
            continue
        a, b = piers[k] + pier, piers[k + 1]
        w = b - a
        cx = (a + b) / 2
        r = w / 2
        top = RU_H if k != RU_N - 2 else RU_H - 4.5      # one bay lost its top course

        def intr(x, cx=cx, r=r):
            return spring + math.sqrt(max(0.0, r * r - (x - cx) ** 2))
        xs = [a + w * i / 24 for i in range(25)]
        o.append(strip_solid("spandrel", xs, intr, lambda x, top=top: top, y0, y1, "stone"))
        o += arch_ring("vous", cx, w, spring, y0, y1, 1.6, n=13)
        o.append(bx("moss", a - 0.2, y0 - 0.05, top - 0.1, b + 0.2, y1 + 0.05, top + 0.35, "moss"))
    o.append(bx("cornice", piers[0] - 0.4, y0 - 0.35, RU_H - 1.2, piers[RU_N - 2] + pier + 0.4, y1 + 0.35, RU_H - 0.5,
                "plinth", bevel=0.06))
    # fallen blocks at the broken end and under the low bay
    for (fx, fy, s) in ((piers[RU_N] + 5.0, 3.5, 2.6), (piers[RU_N] - 7.0, -4.2, 2.0), (piers[RU_N - 1] + 8.0, 5.0, 1.6),
                        (piers[RU_N - 2] - 6.0, -4.6, 1.8)):
        ob = bx("fallen", fx - s, fy - s * 0.7, -0.4, fx + s, fy + s * 0.7, s * 1.1, "stone", bevel=0.15)
        L.transform(ob, Matrix.Translation((fx, fy, 0)) @ Matrix.Rotation(rng.uniform(-0.5, 0.5), 4, "Z")
                    @ Matrix.Translation((-fx, -fy, 0)))
        o.append(ob)
    sc.add([x for x in o if x is not None])
    for k, px in enumerate(piers):
        sc.box("Pier%d" % k, px, y0, 0, px + pier, y1, RU_H if k not in broken else RU_H * 0.42 + 2)


def piece_ruin_pillar(sc):
    rng.seed(53)
    o = [cyl("base", (0, 0, -1.0), 3.6, 2.4, "plinth", segs=12),
         cyl("shaft", (0, 0, 1.4), 2.6, 11.0, "stone", segs=12),
         cyl("drum", (0.3, 0.2, 12.4), 2.6, 2.2, "stone", segs=12),
         bx("chunk", 0.6, -2.0, 14.6, 2.4, 1.0, 16.2, "stone"),
         bx("moss", -2.4, -1.6, 14.55, 1.0, 2.0, 14.75, "moss")]
    ob = bx("fallen_drum", 4.5, -1.5, -0.3, 9.5, 1.5, 2.6, "stone", bevel=0.2)
    o.append(ob)
    sc.add(o)
    sc.box("Pillar", -2.6, -2.6, 0, 2.6, 2.6, 14.6)


PIECES = {"Windmill": piece_windmill, "Bridge": piece_bridge, "RuinArches": piece_ruin_arches,
          "RuinPillar": piece_ruin_pillar}
LINEUP = [("Windmill", -78, 0, 0), ("Bridge", -18, 0, 0), ("RuinArches", 70, 0, 0), ("RuinPillar", 128, 0, 0)]


def place(sc_dst, name, x, y, rot=0.0):
    sc = TL.Scene()
    PIECES[name](sc)
    M = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    for objs, roof, kind, part in sc.groups:
        for ob in objs:
            L.transform(ob, M)
        sc_dst.groups.append((objs, roof, kind, part))


def render():
    W.add_grass_colour()
    K.PAL["moss"] = K.L.C(96, 124, 64)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(31)
    sc = TL.Scene()
    for name, x, y, rot in LINEUP:
        place(sc, name, x, y, rot)
    sc.plan["street"] = ("S", -400.0)       # TL.stage wants a street strip; keep it far out of shot
    painted = TL.finish(sc)
    cam = TL.stage(sc, painted)
    for ob in list(bpy.data.objects):  # drop the stage's street strip
        if ob.type == "MESH" and tuple(round(v) for v in ob.scale) == (300, 18, 1):
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1800, 760
    TL.shoot(cam, (25, 250, 46), (25, 0, 14), os.path.join(OUT, "props-lineup.png"))
    TL.shoot(cam, (-55, 60, 30), (-78, 0, 18), os.path.join(OUT, "props-windmill.png"))
    TL.shoot(cam, (-2, 40, 8), (-18, 0, 0), os.path.join(OUT, "props-bridge.png"))
    TL.shoot(cam, (90, 75, 26), (70, 0, 20), os.path.join(OUT, "props-ruins.png"))
    tri = {}
    for name in PIECES:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        s2 = TL.Scene()
        PIECES[name](s2)
        p2 = TL.finish(s2)
        tri[name] = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in p2)
    print("TRIS", json.dumps(tri))


def export_piece(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(29)
    K.PAL["moss"] = K.L.C(96, 124, 64)
    sc = TL.Scene()
    PIECES[name](sc)
    painted = TL.finish(sc)
    objs = [ob for ob, _, _ in painted]
    ob = L.join(objs, "Stone") if len(objs) > 1 else objs[0]
    ob.name = ob.data.name = "Stone"
    path = os.path.join(out_dir, name + ".glb")
    L.export([ob], path, name)
    mn, mx = L.bbox([ob])
    coll = [{"name": nm, "pos": TL.rbx(c), "right": TL.rbx(ux), "up": TL.rbx(uz),
             "size": [round(sx, 3), round(sz, 3), round(sy, 3)]} for nm, c, (ux, uy, uz), (sx, sy, sz) in sc.coll]
    man = {"model": name, "file": os.path.basename(path),
           "pivot": "ground level, centre; LookVector (-Z) = front (the mill's sails, the bridge's south side)",
           "bbox_min": [round(mn.x, 3), round(mn.z, 3), round(-mx.y, 3)],
           "bbox_max": [round(mx.x, 3), round(mx.z, 3), round(-mn.y, 3)],
           "tris": len(ob.data.polygons), "collision": coll,
           "spots": {k: TL.rbx(Vector(v)) for k, v in sc.spots.items()}}
    json.dump(man, open(os.path.join(out_dir, name + ".json"), "w"), indent=1)
    print("EXPORT", name, man["tris"], "collision", len(coll))


if __name__ == "__main__":
    if EXPORT:
        W.add_grass_colour()
        os.makedirs(EXPORT, exist_ok=True)
        for n in (args[1:] or list(PIECES)):
            export_piece(n, EXPORT)
    else:
        render()
