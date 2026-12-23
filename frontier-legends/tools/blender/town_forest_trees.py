"""Greenhaven landscape forest trees (round town v4): ForestFir and ForestOak, about 700 copies in all
(Landscape.json features.trees), so each is ONE MeshPart of about 150-300 tris.

    blender --background --factory-startup --python tools/blender/town_forest_trees.py -- concepts/25-town/landscape/trees
    blender --background --factory-startup --python tools/blender/town_forest_trees.py -- concepts/25-town/landscape/trees --export models/town/landscape/props

Sizes match the stand-ins the landscape v1 renders were approved with (scale 0.85-1.34 is applied per copy):
  * ForestFir: about 41 tall, three stacked drooping tiers (8-sided, each turned a little), short trunk.
  * ForestOak: about 30 tall, 25 across, a leaning trunk with two limbs and three lumpy crown lobes.
Pivot = ground centre; the trunk sinks 1 stud below the pivot so slopes don't show a gap. Collision: one trunk box
(the canopy never collides).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_outer_props as P  # noqa: E402  (library import: same painter, scene, export and argument handling)
from mathutils import Vector  # noqa: E402

TL, K, L, W = P.TL, P.K, P.L, P.W
cyl = TL.cyl

FIR, FIR_LT, FIR_DK = L.C(58, 104, 62), L.C(84, 134, 70), L.C(36, 70, 50)


def piece_forest_fir(sc):
    r = random.Random(61)
    o = [cyl("trunk", (0, 0, -1.0), 1.1, 9.0, "beam", segs=6)]
    for k, (rr, hh, z0) in enumerate(((10.5, 20.0, 6.0), (8.5, 18.0, 16.0), (6.0, 15.0, 26.0))):
        ph = r.uniform(0, math.pi / 4)
        # underside: from the trunk out to the drooping rim (dark), then the slope up to the tip (lit)
        o.append(L.lathe("under%d" % k, [(0.9, z0 + 1.6), (rr, z0)], 8, phase=ph, cap_bottom=False, cap_top=False,
                         t="fir_dk"))
        o.append(L.lathe("tier%d" % k, [(rr, z0), (rr * 0.62, z0 + hh * 0.3), (0.0, z0 + hh)], 8, phase=ph,
                         cap_bottom=False, cap_top=False, t="fir_lt" if k == 2 else "fir"))
    sc.add(o)
    sc.box("Trunk", -1.0, -1.0, -1.0, 1.0, 1.0, 9.0)


def piece_forest_oak(sc):
    r = random.Random(67)
    o = [L.tube("trunk", [Vector((0, 0, -1.0)), Vector((0.4, 0.2, 6.0)), Vector((0.2, 0.6, 12.5))],
                [1.9, 1.35, 1.0], sides=6, rng=r, noise_r=0.05, start="cap", end="cap", t="beam")]
    for a, b in (((0.3, 0.4, 10.0), (4.2, 1.2, 15.0)), ((0.3, 0.5, 10.5), (-3.8, -0.6, 15.5))):
        o.append(L.tube("limb", [Vector(a), Vector(b)], [0.75, 0.45], sides=5, rng=r, start="cap", end="cap", t="beam"))
    for c, rad in (((0.4, 0.6, 21.0), 8.6), ((5.2, -1.0, 17.2), 6.4), ((-5.0, 1.6, 17.6), 6.6)):
        o.append(L.blob("lobe", c, rad, scale=(1.0, 1.0, 0.82), subdiv=2, rng=r, rough=0.1, t="canopy"))
    sc.add(o)
    sc.box("Trunk", -1.3, -1.3, -1.0, 1.3, 1.3, 11.0)


def wheat_row(name, x, y0, y1, r):
    """One wheat row along y: a soft, gently wavy gold mound (sunk 0.8) with two staggered fringes of thin,
    irregular, leaning ears on top."""
    import bmesh
    bm = bmesh.new()
    sec = [(-1.7, -0.8), (-1.55, 0.9), (-0.9, 1.7), (0.0, 1.95), (0.9, 1.7), (1.55, 0.9), (1.7, -0.8)]
    rows = []
    nseg = 4
    for j in range(nseg + 1):
        y = y0 + (y1 - y0) * j / nseg
        k = 1.0 if j in (0, nseg) else 1.0 + r.uniform(-0.12, 0.14)
        rows.append([bm.verts.new((x + dx * (0.92 if j in (0, nseg) else 1.0), y, z if z < 0 else z * k))
                     for dx, z in sec])
    m = len(sec)
    for j in range(nseg):
        for k in range(m - 1):
            bm.faces.new((rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    out = [L.obj_from_bm(bm, name, "wheat")]
    for f, off in enumerate((-0.55, 0.55)):
        # ears: one flat sawtooth face, doubled back-to-back (opposite windings) so it shows from both sides
        bm = bmesh.new()
        n = 9
        pts = [(y0 + 0.4, 1.3)]
        for k in range(n):
            yc = y0 + 0.4 + (y1 - y0 - 0.8) * (k + 0.5 + 0.5 * f + r.uniform(-0.2, 0.2)) / (n + 0.5)
            w = r.uniform(0.3, 0.45)
            pts += [(yc - w, 1.55), (yc + r.uniform(-0.35, 0.35), r.uniform(2.5, 3.3)), (yc + w, 1.55)]
        pts += [(y1 - 0.4, 1.3)]
        vs = [bm.verts.new((x + off, y, z)) for y, z in pts]
        vs2 = [bm.verts.new((x + off, y, z)) for y, z in pts]
        bm.faces.new(vs)
        bm.faces.new(vs2[::-1])
        import bpy
        me = bpy.data.meshes.new(name + "_ears%d" % f)
        bm.to_mesh(me)                      # no normal recalculation: the two faces must stay opposite
        bm.free()
        ob = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(ob)
        L.tag(ob, "wheat_lt")
        out.append(ob)
    return out


def piece_wheat_patch(sc):
    """16 (x) by 13 (y = north) of standing wheat: 4 rows running north, 4 apart. No collision. Laid 8 to a field
    plot (the 32 x 52 plot interiors), tilted to the ground in Studio."""
    r = random.Random(71)
    o = []
    for k, x in enumerate((-6.0, -2.0, 2.0, 6.0)):
        o += wheat_row("row%d" % k, x, -6.5, 6.5, r)
    sc.add(o)


P.PIECES.clear()
P.PIECES.update({"ForestFir": piece_forest_fir, "ForestOak": piece_forest_oak, "WheatPatch": piece_wheat_patch})


def palette():
    W.add_grass_colour()
    K.PAL.update(fir=FIR, fir_lt=FIR_LT, fir_dk=FIR_DK, wheat=L.C(214, 172, 78), wheat_lt=L.C(238, 206, 112))


def render():
    palette()
    L.reset(31)
    sc = TL.Scene()
    for name, x, y in (("ForestFir", -16, 0), ("ForestOak", 16, 0), ("ForestFir", -40, 26), ("ForestOak", 44, 30),
                       ("WheatPatch", -8, -30), ("WheatPatch", 8, -30), ("WheatPatch", -8, -17), ("WheatPatch", 8, -17)):
        P.place(sc, name, x, y, 0)
    sc.plan["street"] = ("S", -400.0)
    painted = TL.finish(sc)
    cam = TL.stage(sc, painted)
    import bpy
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and tuple(round(v) for v in ob.scale) == (300, 18, 1):
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1600, 900
    TL.shoot(cam, (0, 110, 26), (0, 0, 18), os.path.join(P.OUT, "trees-lineup.png"))
    TL.shoot(cam, (30, 70, 80), (0, 10, 10), os.path.join(P.OUT, "trees-above.png"))
    TL.shoot(cam, (22, -2, 12), (0, -24, 1), os.path.join(P.OUT, "wheat-close.png"))
    TL.shoot(cam, (-24, -46, 10), (0, -24, 1), os.path.join(P.OUT, "wheat-back.png"))
    for name in P.PIECES:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        s2 = TL.Scene()
        P.PIECES[name](s2)
        p2 = TL.finish(s2)
        print("TRIS", name, sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in p2))


if __name__ == "__main__":
    if P.EXPORT:
        palette()
        os.makedirs(P.EXPORT, exist_ok=True)
        for n in (P.args[1:] or list(P.PIECES)):
            P.export_piece(n, P.EXPORT)
    else:
        render()
