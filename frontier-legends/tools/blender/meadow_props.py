"""Meadow Fields props (zone Place, phase 1), per MEADOW-HEIGHTMAP-SPEC.md section 5 and the meadow extras.

    blender --background --factory-startup --python tools/blender/meadow_props.py -- concepts/25-town/portal-hub/v3-zones/meadow-phase1/G-props
    blender --background --factory-startup --python tools/blender/meadow_props.py -- <out> --export models/meadow/props [Piece ...]

Same painter, scene and export as town_outer_props (one MeshPart "Stone" per piece, JSON manifest with bbox, tris
and collision boxes). Pivot = ground centre unless noted; Blender +y = the piece's front = Roblox LookVector after
the usual 180-degree staging turn.

Owner rules kept: no X / + / cross shapes (also top-down), no X-braced doors or fences, timber only vertical or
horizontal, runes are rings and chevrons only, signpost boards at uneven bearings (never 90 or 180 apart), the
scarecrow is a sack-head pole with drooping arms (no straight crossbar), no hoods.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_outer_props as P  # noqa: E402  (library import: painter, scene, export, argument handling)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

TL, K, L, W = P.TL, P.K, P.L, P.W
bx, cyl = K.bx, K.cyl


def palette():
    W.add_grass_colour()
    K.PAL.update(
        fstone=L.C(150, 148, 138), fstone_lt=L.C(178, 174, 162), fstone_dk=L.C(116, 116, 110),
        straw=L.C(210, 174, 98), straw_dk=L.C(166, 128, 70), wheat=L.C(214, 172, 78), wheat_lt=L.C(238, 206, 112),
        slime=L.C(112, 198, 94), slime_dk=L.C(64, 138, 70), mud=L.C(104, 84, 62),
        hedge=L.C(72, 114, 54), hedge_lt=L.C(98, 142, 66), rune=L.C(120, 214, 222),
        barn=L.C(152, 60, 46), barn_dk=L.C(118, 46, 38), trim=L.C(232, 222, 200), water=L.C(70, 128, 170),
        moss=L.C(96, 124, 64), fir=L.C(58, 104, 62))


def xf(ob, M):
    L.transform(ob, M)
    return ob


def slab(name, poly_xz, y0, y1, t):
    return K.face_prism(name, poly_xz, y0, y1, t)


# ------------------------------------------------------------------ washed-out bridge (gully closure at (20, -150))
def piece_washed_out_bridge(sc):
    """Timber road bridge over the 20-wide, 12-deep gully, its middle washed away. Road along y (N-S, yaw 0); pivot at
    road level over the gully centre. Stone abutments both banks, deck stubs of uneven planks, trestle posts (the north
    ones snapped short), a fallen beam and loose planks on the gully bed. Everything vertical or horizontal."""
    r = random.Random(81)
    o = []
    for s in (-1, 1):
        o.append(bx("abut", -7.5, s * 10, -13, 7.5, s * 17, 0.2, "fstone", bevel=0.15))
        o.append(bx("cap", -7.9, s * 10 - 0.3 * s, 0.2, 7.9, s * 17, 0.8, "fstone_lt", bevel=0.1))
        # stringers out over the gap, and deck planks across the road broken off at uneven lengths
        reach = 5.0 if s < 0 else 3.5
        for x in (-4.0, 4.0):
            ya, yb = s * 10.5, s * (10 - reach)
            o.append(bx("stringer", x - 0.45, min(ya, yb), -0.9, x + 0.45, max(ya, yb), 0.0, "beam"))
        for k in range(5):
            ln = r.uniform(0.45, 1.0) * reach
            ya, yb = s * 10.3, s * (10 - ln)
            o.append(bx("plank", -5.0 + k * 2.0, min(ya, yb), 0.0, -3.1 + k * 2.0, max(ya, yb), 0.45,
                        "oak" if k % 2 else "oak_lt"))
        # trestle posts in the gully: south ones whole, north ones snapped
        top = -0.9 if s < 0 else -6.5
        for x in (-4.0, 4.0):
            o.append(bx("post", x - 0.5, s * 7.5 - 0.5, -12.5, x + 0.5, s * 7.5 + 0.5, top, "beam"))
        if s < 0:
            o.append(bx("tie", -4.5, -8.0, -7.2, 4.5, -7.0, -6.4, "beam"))     # horizontal tie between the posts
    # fallen beam and planks on the bed
    o.append(xf(bx("fallen", -5.5, -0.5, -12.2, 5.5, 0.5, -11.2, "beam"), Matrix.Rotation(math.radians(24), 4, "Z")))
    for k, (px, py, a) in enumerate(((-3.0, 3.0, 70), (2.5, -2.0, -15), (4.5, 4.0, 40))):
        o.append(xf(bx("loose", -1.0, -0.45, -12.2, 1.0, 0.45, -11.85, "oak_lt"),
                    Matrix.Translation((px, py, 0)) @ Matrix.Rotation(math.radians(a), 4, "Z")))
    sc.add(o)
    for s in (-1, 1):
        sc.box("Abutment%s" % ("S" if s < 0 else "N"), -7.5, min(s * 10, s * 17), -13, 7.5, max(s * 10, s * 17), 0.8)
    sc.box("StubS", -5.0, -10.0, -0.9, 5.0, -6.0, 0.45)


# ------------------------------------------------------------------ Brookfarm barn
BARN_W, BARN_L, BARN_H, BARN_R = 24.0, 36.0, 13.0, 22.0


def piece_barn(sc):
    """Red board barn, 24 x 36, ridge along y, the big door in the +y gable (front; yaw it to face SW). White trim on
    the corners, the door frame and the eaves; plain closed plank door leaves (no X braces), a hayloft opening above."""
    w, l, h, rh = BARN_W / 2, BARN_L / 2, BARN_H, BARN_R
    o = [bx("plinth", -w - 0.5, -l - 0.5, -1.2, w + 0.5, l + 0.5, 1.0, "plinth", bevel=0.1)]
    dw, dh = 6.0, 11.0
    # side walls and back
    o.append(bx("wall_e", w - 1.0, -l, 1.0, w, l, h, "barn"))
    o.append(bx("wall_w", -w, -l, 1.0, -w + 1.0, l, h, "barn"))
    o.append(bx("wall_b", -w, -l, 1.0, w, -l + 1.0, h, "barn"))
    # front wall round the door
    o.append(bx("front_l", -w, l - 1.0, 1.0, -dw, l, h, "barn"))
    o.append(bx("front_r", dw, l - 1.0, 1.0, w, l, h, "barn"))
    o.append(bx("front_top", -dw, l - 1.0, dh + 1.0, dw, l, h, "barn"))
    # gables (front with hayloft recess, back plain)
    gab = [(-w, h), (w, h), (0.0, rh)]
    o.append(slab("gable_b", gab, -l, -l + 1.0, "barn"))
    o.append(slab("gable_f", gab, l - 1.0, l, "barn"))
    o.append(bx("loft", -2.6, l - 0.2, h + 1.5, 2.6, l + 0.15, h + 5.5, "recess"))
    o.append(bx("loft_trim_l", -3.2, l - 0.1, h + 1.0, -2.6, l + 0.3, h + 6.0, "trim"))
    o.append(bx("loft_trim_r", 2.6, l - 0.1, h + 1.0, 3.2, l + 0.3, h + 6.0, "trim"))
    o.append(bx("loft_trim_t", -3.2, l - 0.1, h + 5.5, 3.2, l + 0.3, h + 6.0, "trim"))
    o.append(bx("loft_trim_b", -3.2, l - 0.1, h + 1.0, 3.2, l + 0.3, h + 1.5, "trim"))
    # door: two closed leaves, a dark seam, white frame
    o.append(bx("leaf_l", -dw, l - 0.7, 1.0, -0.1, l - 0.3, dh + 1.0, "plank"))
    o.append(bx("leaf_r", 0.1, l - 0.7, 1.0, dw, l - 0.3, dh + 1.0, "plank"))
    o.append(bx("seam", -0.1, l - 0.75, 1.0, 0.1, l - 0.5, dh + 1.0, "recess"))
    for x0, x1 in ((-dw - 0.8, -dw), (dw, dw + 0.8)):
        o.append(bx("door_trim", x0, l - 0.1, 1.0, x1, l + 0.3, dh + 1.8, "trim"))
    o.append(bx("door_head", -dw - 0.8, l - 0.1, dh + 1.0, dw + 0.8, l + 0.3, dh + 1.8, "trim"))
    for k in (-1, 1):   # leaf rails: horizontal only
        o.append(bx("rail", -dw + 0.4, l - 0.35, 4.5 + (k + 1) * 2.5, dw - 0.4, l - 0.15, 5.1 + (k + 1) * 2.5, "oak_lt"))
    # corner trim
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(bx("corner", sx * w - 0.35, sy * l - 0.35, 1.0, sx * w + 0.35, sy * l + 0.35, h, "trim"))
    # roof: two thick slabs along y with overhang
    ov, t = 2.0, 0.8
    run = w + ov
    drop = (rh - h) / w * ov
    for s in (-1, 1):
        poly = [(0.0, rh + t), (s * run, h - drop + t), (s * run, h - drop), (0.0, rh)]
        if s < 0:
            poly = poly[::-1]
        o.append(L.prism("roof", poly, (0, 0, 0), K.X, K.Z, K.Y, -l - 1.5, l + 1.5, t="roof"))
    o.append(bx("ridge", -0.6, -l - 1.5, rh + 0.4, 0.6, l + 1.5, rh + 1.2, "ridge"))
    # a weather vane would read as a cross: none. A small square vent on the ridge instead.
    o.append(bx("vent", -1.6, -2.5, rh + 0.6, 1.6, 2.5, rh + 3.2, "barn_dk"))
    o.append(L.prism("vent_roof", [(-2.3, rh + 3.0), (2.3, rh + 3.0), (0.0, rh + 4.6)], (0, 0, 0), K.X, K.Z, K.Y,
                     -3.0, 3.0, t="roof"))
    sc.add(o, roof=L.C(70, 72, 78))
    sc.box("Body", -w, -l, -1.2, w, l, h)
    sc.box("Roof", -w + 3, -l, h, w - 3, l, (h + rh) / 2 + 1)
    sc.spots["Door"] = (0, l + 3.0, 0)


# ------------------------------------------------------------------ rune stone (7 for the circle at (110, 300))
def piece_rune_stone(sc):
    """Weathered standing stone, about 7 tall; a carved ring with a chevron below it on the front (+y), pale cyan."""
    r = random.Random(83)
    poly = [(-1.4, -0.8), (1.5, -0.8), (1.3, 5.4), (0.5, 7.1), (-0.6, 7.3), (-1.2, 6.2)]
    o = [slab("stone", poly, -0.75, 0.75, "fstone")]
    o.append(slab("stone_back", [(x * 0.92, z) for x, z in poly[1:5]] + [(1.0, -0.8)], -0.9, -0.74, "fstone_dk"))
    # ring rune: 10 segments of an annulus on the front face
    cz, r0, r1, n = 4.4, 0.55, 0.85, 10
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        pts = [(r0 * math.cos(a0), cz + r0 * math.sin(a0)), (r1 * math.cos(a0), cz + r1 * math.sin(a0)),
               (r1 * math.cos(a1), cz + r1 * math.sin(a1)), (r0 * math.cos(a1), cz + r0 * math.sin(a1))]
        o.append(slab("ring", pts, 0.74, 0.86, "rune"))
    # chevron pointing down under the ring
    chev = [(-0.8, 3.2), (-0.55, 3.45), (0.0, 2.85), (0.55, 3.45), (0.8, 3.2), (0.0, 2.45)]
    o.append(slab("chevron", chev, 0.74, 0.86, "rune"))
    o.append(L.blob("moss", (0.2, 0.2, -0.1), 1.6, scale=(1.3, 0.9, 0.35), subdiv=1, rng=r, rough=0.15, t="moss"))
    sc.add(o)
    sc.box("Stone", -1.4, -0.75, 0, 1.5, 0.75, 7.0)


# ------------------------------------------------------------------ field wall + hedgerow (16-stud segments)
def piece_field_wall(sc):
    """Low dry-stone field wall, 16 long (x), 1.8 wide, 3 tall, with uneven upright capstones."""
    r = random.Random(85)
    o = [bx("body", -8.0, -0.9, -0.6, 8.0, 0.9, 2.5, "fstone_dk", bevel=0.2)]
    x = -8.0
    k = 0
    while x < 7.9:
        wdt = min(8.0 - x, r.uniform(1.1, 2.1))
        o.append(bx("cap", x + 0.05, -0.75, 2.4, x + wdt - 0.05, 0.75, 2.4 + r.uniform(0.6, 1.1),
                    "fstone" if k % 2 else "fstone_lt", bevel=0.08))
        x += wdt
        k += 1
    for _ in range(5):
        cx, cz = r.uniform(-7, 7), r.uniform(0.2, 1.8)
        s = r.choice((-1, 1))
        o.append(bx("face", cx - 0.6, s * 0.9 - 0.12, cz - 0.4, cx + 0.6, s * 0.9 + 0.12, cz + 0.4, "fstone_lt"))
    sc.add(o)
    sc.box("Wall", -8.0, -0.9, -0.6, 8.0, 0.9, 3.2)


def piece_hedgerow(sc):
    """Hedgerow segment, 16 long (x), about 4 wide and 5.5 tall: four leafy lumps in a row."""
    r = random.Random(87)
    o = []
    for k, x in enumerate((-6.0, -2.0, 2.0, 6.0)):
        o.append(L.blob("lump", (x + r.uniform(-0.3, 0.3), r.uniform(-0.2, 0.2), 2.4), 2.9,
                        scale=(1.0, 0.75, 1.0), subdiv=2, rng=r, rough=0.12, t="hedge" if k % 2 else "hedge_lt"))
    sc.add(o)
    sc.box("Hedge", -8.0, -1.8, -0.5, 8.0, 1.8, 5.0)


# ------------------------------------------------------------------ slime swarm burrow
def piece_slime_burrow(sc):
    """Mud ring mound (about 14 across) round a dark hole, green slime pooled on the rim. Walkable: no collision."""
    r = random.Random(89)
    o = [L.lathe("mound", [(7.0, -0.4), (5.6, 1.4), (3.6, 2.3), (2.6, 1.6), (2.1, -0.2)], 12,
                 jitter=None, phase=0.2, cap_bottom=False, cap_top=False, t="mud")]
    o.append(cyl("hole", (0, 0, -0.3), 2.2, 0.35, "shadow", segs=12))
    for k in range(4):
        a = r.uniform(0, 2 * math.pi) if k else 0.6
        rr = r.uniform(3.4, 4.6)
        o.append(L.blob("goo", (rr * math.cos(a), rr * math.sin(a), 1.9 - (rr - 3.4) * 0.5), r.uniform(0.8, 1.3),
                        scale=(1.4, 1.1, 0.4), subdiv=1, rng=r, rough=0.1, t="slime" if k % 2 else "slime_dk"))
    sc.add(o)


# ------------------------------------------------------------------ farm extras
def piece_haystack(sc):
    r = random.Random(91)
    o = [L.lathe("stack", [(4.2, -0.4), (4.5, 1.6), (4.1, 4.0), (2.9, 6.0), (1.1, 7.1), (0.0, 7.3)], 10,
                 phase=r.uniform(0, 1), cap_bottom=False, cap_top=False, t="straw"),
         cyl("band", (0, 0, 3.0), 4.42, 0.5, "straw_dk", segs=10, r2=4.25)]
    sc.add(o)
    sc.box("Stack", -3.8, -3.8, 0, 3.8, 3.8, 6.0)


def skep(name, x, y, z, r):
    """Banded straw skep (bee hive) on a base at (x, y, z)."""
    o = []
    rings = [(1.5, 0.0), (1.7, 0.9), (1.65, 1.8), (1.35, 2.7), (0.8, 3.4), (0.0, 3.6)]
    for k in range(len(rings) - 1):
        o.append(L.lathe(name, [(rings[k][0], z + rings[k][1]), (rings[k + 1][0], z + rings[k + 1][1])], 10,
                         phase=0.0, cap_bottom=False, cap_top=False, t="straw" if k % 2 == 0 else "straw_dk"))
    for ob in o:
        L.transform(ob, Matrix.Translation((x, y, 0)))
    o.append(bx("door", x - 0.4, y + 1.35, z, x + 0.4, y + 1.75, z + 0.5, "shadow"))
    return o


def piece_beehives(sc):
    """Three skeps on a plank shelf with stone feet."""
    o = [bx("foot", -4.4, -0.8, -0.5, -3.2, 0.8, 1.6, "fstone", bevel=0.1),
         bx("foot", 3.2, -0.8, -0.5, 4.4, 0.8, 1.6, "fstone", bevel=0.1),
         bx("shelf", -5.0, -1.1, 1.6, 5.0, 1.1, 2.0, "oak")]
    for x in (-3.3, 0.0, 3.3):
        o += skep("skep", x, 0.0, 2.0, None)
    sc.add(o)
    sc.box("Hives", -5.0, -1.1, 0, 5.0, 1.1, 5.6)


def piece_well(sc):
    """Round stone well with two posts, a horizontal beam, a small gabled roof and a hanging bucket."""
    o = [L.lathe("ring", [(2.5, -0.4), (2.5, 2.9), (3.3, 2.9), (3.3, -0.4)], 14, phase=0.1, cap_bottom=False,
                 cap_top=False, t="fstone"),
         cyl("water", (0, 0, 0.6), 2.5, 0.2, "water", segs=14),
         cyl("coping", (0, 0, 2.9), 3.45, 0.45, "fstone_lt", segs=14)]
    for x in (-2.95, 2.95):
        o.append(bx("post", x - 0.35, -0.35, 2.9, x + 0.35, 0.35, 8.0, "beam"))
    o.append(cyl("beam", (-3.3, 0, 6.6), 0.32, 6.6, "walnut", segs=8, axis="X"))
    o.append(L.prism("roof", [(-2.9, 7.7), (2.9, 7.7), (0.0, 9.6)], (0, 0, 0), K.Y, K.Z, K.X, -3.7, 3.7, t="roof"))
    o.append(cyl("rope", (0, 0, 4.6), 0.07, 2.0, "burlap", segs=4))
    o.append(cyl("bucket", (0, 0, 3.6), 0.6, 1.0, "oak", segs=8, r2=0.7))
    sc.add(o, roof=K.PAL["terra"])
    sc.box("Ring", -3.3, -3.3, -0.4, 3.3, 3.3, 3.3)
    for x in (-2.95, 2.95):
        sc.box("Post", x - 0.35, -0.35, 3.3, x + 0.35, 0.35, 8.0)


# ------------------------------------------------------------------ signpost at the crossroads (0, 260)
# one-sided fan (coordinator): every board on the north side of the post, inside a 115-degree fan, stepped in height,
# so no board crosses the post in any view and nothing reads as a cross or a spoked star. The portal is behind the post.
SIGN_BOARDS = [(320.0, 6.7, "to the Peddler and the Bridge"), (20.0, 5.8, "to the Bowl and the Mill"),
               (75.0, 4.9, "to the Stones and Brookfarm")]


def piece_signpost(sc):
    """Post with three arrow boards in a one-sided fan (bearings 320, 20, 75: all on the north side, 115 degrees
    across), stepped 0.9 apart in height, each drooping a few degrees. No board crosses the post and none points back
    past it. Place at yaw 0 on the junction's south edge (bearings from north, -Z, clockwise)."""
    o = [cyl("post", (0, 0, -1.0), 0.38, 9.0, "beam", segs=6), cyl("cap", (0, 0, 8.0), 0.5, 0.4, "walnut", segs=6)]
    arrow = [(-0.45, 0.35), (-0.45, 3.4), (0.0, 4.05), (0.45, 3.4), (0.45, 0.35)]   # (z offset, along)
    for k, (bearing, z, _) in enumerate(SIGN_BOARDS):
        bm = bmesh.new()
        f = [bm.verts.new((-0.09, a, z + dz)) for dz, a in arrow]
        b = [bm.verts.new((0.09, a, z + dz)) for dz, a in arrow]
        bm.faces.new(f)
        bm.faces.new(b[::-1])
        for i in range(len(arrow)):
            bm.faces.new((f[i], f[(i + 1) % len(arrow)], b[(i + 1) % len(arrow)], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ob = L.obj_from_bm(bm, "board", "oak_lt" if k % 2 else "oak")
        droop = Matrix.Translation((0, 0, z)) @ Matrix.Rotation(math.radians(-3 - k), 4, "X") @ \
            Matrix.Translation((0, 0, -z))
        L.transform(ob, Matrix.Rotation(-math.radians(bearing), 4, "Z") @ droop)
        o.append(ob)
    sc.add(o)
    sc.box("Post", -0.4, -0.4, 0, 0.4, 0.4, 8.4)


# ------------------------------------------------------------------ scarecrow (sack-head pole, drooping arms)
def piece_scarecrow(sc):
    r = random.Random(93)
    o = [cyl("pole", (0, 0, -1.0), 0.28, 9.6, "beam", segs=6),
         L.lathe("coat", [(1.9, 4.2), (1.5, 6.2), (1.2, 7.5), (0.5, 7.8)], 7, phase=0.3, cap_bottom=True,
                 cap_top=True, t="rust"),
         L.blob("head", (0, 0, 8.6), 1.0, scale=(0.95, 0.9, 1.15), subdiv=1, rng=r, rough=0.08, t="burlap"),
         cyl("neck", (0, 0, 7.6), 0.55, 0.4, "straw_dk", segs=6),
         L.lathe("hat", [(2.0, 9.3), (1.95, 9.45), (0.95, 9.6), (0.85, 10.8), (0.0, 10.9)], 10, phase=0.0,
                 cap_bottom=True, cap_top=False, t="walnut")]
    for s in (-1, 1):
        o.append(L.tube("arm", [Vector((s * 1.0, 0, 7.3)), Vector((s * 1.8, 0.2, 6.3)), Vector((s * 2.15, 0.4, 4.7))],
                        [0.45, 0.4, 0.34], sides=6, rng=r, start="cap", end="cap", t="rust"))
        o.append(cyl("tuft", (s * 2.2, 0.4, 3.5), 0.15, 1.2, "straw", segs=5, r2=0.45))
    o.append(bx("patch", -0.5, 1.45, 5.0, 0.3, 1.75, 5.8, "teal"))
    sc.add(o)
    sc.box("Pole", -0.6, -0.6, 0, 0.6, 0.6, 9.0)


# ------------------------------------------------------------------ fishing jetty (pond, (-170, -20))
def piece_fishing_jetty(sc):
    """Plank jetty 4 wide, 16 long, running out along +y from the shore (pivot at the shore end, ground level);
    planks across the deck, two stringers, six vertical posts down into the pond."""
    o = []
    y = 0.0
    k = 0
    while y < 15.9:
        o.append(bx("plank", -2.0, y, 0.9, 2.0, y + 0.85, 1.3, "oak" if k % 2 else "oak_lt"))
        y += 1.0
        k += 1
    for x in (-1.6, 1.6):
        o.append(bx("stringer", x - 0.3, 0.0, 0.3, x + 0.3, 16.0, 0.9, "beam"))
    for yy in (5.0, 10.5, 15.5):
        for x in (-1.9, 1.9):
            o.append(bx("post", x - 0.35, yy - 0.35, -5.0, x + 0.35, yy + 0.35, 1.9, "beam"))
    sc.add(o)
    sc.box("Deck", -2.0, 0.0, 0.3, 2.0, 16.0, 1.3)


P.PIECES.clear()
P.PIECES.update({"WashedOutBridge": piece_washed_out_bridge, "Barn": piece_barn, "RuneStone": piece_rune_stone,
                 "FieldWall": piece_field_wall, "Hedgerow": piece_hedgerow, "SlimeBurrow": piece_slime_burrow,
                 "Haystack": piece_haystack, "Beehives": piece_beehives, "Well": piece_well,
                 "Signpost": piece_signpost, "Scarecrow": piece_scarecrow, "FishingJetty": piece_fishing_jetty})
LINEUP = [("Barn", -60, 0, 0), ("WashedOutBridge", -20, -6, 0), ("RuneStone", 0, 10, 0), ("RuneStone", 5, 12, 200),
          ("FieldWall", 20, 22, 0), ("Hedgerow", 40, 22, 0), ("SlimeBurrow", 20, 4, 0), ("Haystack", 38, 4, 0),
          ("Beehives", 52, 6, 0), ("Well", 64, 6, 0), ("Signpost", 4, -6, 0), ("Scarecrow", 12, -8, 0),
          ("FishingJetty", 76, 0, 0)]


def render():
    import bpy
    palette()
    L.reset(31)
    sc = TL.Scene()
    for name, x, y, rot in LINEUP:
        P.place(sc, name, x, y, rot)
    sc.plan["street"] = ("S", -400.0)
    painted = TL.finish(sc)
    cam = TL.stage(sc, painted)
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and tuple(round(v) for v in ob.scale) == (300, 18, 1):
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1800, 800
    TL.shoot(cam, (10, 120, 40), (10, 0, 6), os.path.join(P.OUT, "meadow-props-lineup.png"))
    TL.shoot(cam, (-30, 60, 24), (-60, 0, 10), os.path.join(P.OUT, "meadow-props-barn.png"))
    TL.shoot(cam, (-2, 30, 10), (-20, -6, -4), os.path.join(P.OUT, "meadow-props-bridge.png"))
    TL.shoot(cam, (14, 26, 9), (8, 2, 4), os.path.join(P.OUT, "meadow-props-close.png"))
    TL.shoot(cam, (4, -5.9, 60), (4, -6, 0), os.path.join(P.OUT, "meadow-props-sign-top.png"))
    TL.shoot(cam, (4, -30, 6), (4, -6, 5), os.path.join(P.OUT, "meadow-props-sign-side.png"))
    TL.shoot(cam, (-20, -6, 6), (4, -6, 5), os.path.join(P.OUT, "meadow-props-sign-west.png"))
    TL.shoot(cam, (60, 30, 12), (60, 4, 3), os.path.join(P.OUT, "meadow-props-farm.png"))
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
