"""Meadow Fields fill pass (phase 1 review section 10): small props, washed-out bridge v2, plain standing stone.

    blender --background --factory-startup --python tools/blender/meadow_props2.py -- concepts/25-town/portal-hub/v3-zones/meadow-phase1/G-fill
    blender --background --factory-startup --python tools/blender/meadow_props2.py -- <out> --export models/meadow/fill [Piece ...]

Same painter / export as meadow_props (one MeshPart "Stone" per piece, JSON manifest with bbox, tris, collision).
Pivot = ground centre; Blender +y = the piece's front.

Owner rules kept: no X / + / cross shapes (also from above), timber only vertical or horizontal (broken pieces may
sag or dangle, never cross), no X-braced fences, the thorn stems all arch the same way and never cross each other,
reed and grass fans have 7+ irregular blades (never a 4-point star).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meadow_props as MP  # noqa: E402  (library: palette, helpers; registers its own pieces, cleared below)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

P, TL, K, L = MP.P, MP.TL, MP.K, MP.L
bx, cyl, xf, slab = MP.bx, MP.cyl, MP.xf, MP.slab


def palette():
    MP.palette()
    K.PAL.update(reed=L.C(122, 150, 70), reed_dk=L.C(92, 120, 56), reed_lt=L.C(168, 176, 92),
                 cattail=L.C(110, 74, 46), thorn=L.C(70, 52, 44), thorn_dk=L.C(48, 36, 32),
                 bramble=L.C(58, 92, 52), berry=L.C(150, 46, 70), lichen=L.C(176, 182, 120),
                 awning=L.C(214, 196, 150), awning_s=L.C(70, 128, 112), lamp=L.C(255, 214, 140),
                 # V3 bridge: the Meadow terrain Rock (112, 108, 100) family, not the pale field stone
                 bstone=L.C(112, 106, 96), bstone_dk=L.C(94, 89, 81), bstone_lt=L.C(126, 120, 108),
                 bstone_wet=L.C(70, 68, 62), oak_dk=L.C(86, 60, 40))


def cone(name, base, d, r, length, tag, sides=4):
    """Small pointed spike from base along direction d (thorns)."""
    d = Vector(d).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    bm = bmesh.new()
    ring = [bm.verts.new(Vector(base) + (u * math.cos(2 * math.pi * k / sides) + v * math.sin(2 * math.pi * k / sides))
                         * r) for k in range(sides)]
    tip = bm.verts.new(Vector(base) + d * length)
    for k in range(sides):
        bm.faces.new((ring[k], ring[(k + 1) % sides], tip))
    bm.faces.new(ring[::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return L.obj_from_bm(bm, name, tag)


def quad_slab(name, pts, thick, tag):
    """Flat 4-corner panel (pts counter-clockwise from above) with thickness along -z."""
    bm = bmesh.new()
    top = [bm.verts.new(Vector(p)) for p in pts]
    bot = [bm.verts.new(Vector(p) - Vector((0, 0, thick))) for p in pts]
    bm.faces.new(top)
    bm.faces.new(bot[::-1])
    for i in range(4):
        bm.faces.new((top[i], bot[i], bot[(i + 1) % 4], top[(i + 1) % 4]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return L.obj_from_bm(bm, name, tag)


def blade(name, x, y, h, w, lean, bearing, tag):
    """Tapered flat reed blade (a thin 3-point prism) leaning `lean` degrees towards `bearing`."""
    ob = slab(name, [(-w, 0.0), (w, 0.0), (w * 0.25, h * 0.7), (0.0, h)], -0.06, 0.06, tag)
    return xf(ob, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(bearing), 4, "Z")
              @ Matrix.Rotation(math.radians(lean), 4, "X"))


# ------------------------------------------------------------------ reeds
def piece_reed_clump(sc):
    """Pond-edge reed clump about 5 across, 4-6 tall: 13 irregular blades and 4 cattail heads. Walk-through."""
    r = random.Random(201)
    o = []
    for k in range(13):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(0.0, 1.8)
        o.append(blade("reed", d * math.cos(a), d * math.sin(a), r.uniform(3.2, 5.6), r.uniform(0.14, 0.24),
                       r.uniform(4, 16), r.uniform(0, 360), ("reed", "reed_dk", "reed_lt")[k % 3]))
    for k in range(4):
        a = 2 * math.pi * k / 4 + r.uniform(0.2, 0.9)
        x, y, h = 0.9 * math.cos(a), 0.9 * math.sin(a), r.uniform(4.6, 6.0)
        o.append(cyl("stalk", (x, y, -0.3), 0.06, h, "reed_dk", segs=4))
        o.append(cyl("head", (x, y, h - 1.6), 0.22, 1.1, "cattail", segs=6))
    o.append(L.blob("base", (0, 0, -0.2), 1.4, scale=(1.3, 1.1, 0.35), subdiv=1, rng=r, rough=0.15, t="reed_dk"))
    sc.add(o)


# ------------------------------------------------------------------ boulders (4 variants)
def boulder(sc, seed, size, scale, moss=True, split=False):
    r = random.Random(seed)
    o = [L.blob("rock", (0, 0, size * scale[2] * 0.55), size, scale=scale, subdiv=2, rng=r, rough=0.16,
                t="fstone")]
    if split:   # a second, smaller block leaning against it
        o.append(L.blob("rock2", (size * 0.95, -size * 0.2, size * 0.38), size * 0.55, scale=(1.1, 0.9, 0.8),
                        subdiv=1, rng=r, rough=0.2, t="fstone_dk"))
    if moss:
        o.append(L.blob("moss", (r.uniform(-0.2, 0.2) * size, 0, size * scale[2] * 1.18), size * 0.62,
                        scale=(1.25, 1.1, 0.28), subdiv=1, rng=r, rough=0.1, t="moss"))
    for _ in range(3):
        a = r.uniform(0, 2 * math.pi)
        o.append(L.blob("lichen", (math.cos(a) * size * 0.9, math.sin(a) * size * 0.9, size * scale[2] * 0.7),
                        size * 0.2, scale=(1, 1, 0.3), subdiv=1, rng=r, rough=0.1, t="lichen"))
    sc.add(o)
    hw, hd, hh = size * scale[0] * 0.8, size * scale[1] * 0.8, size * scale[2] * 1.3
    sc.box("Rock", -hw, -hd, 0, hw + (size * 0.9 if split else 0), hd, hh)


def piece_boulder_a(sc):
    boulder(sc, 211, 2.2, (1.2, 1.0, 0.8))


def piece_boulder_b(sc):
    boulder(sc, 213, 3.6, (1.3, 1.0, 0.7))


def piece_boulder_c(sc):
    boulder(sc, 217, 3.0, (0.9, 0.8, 1.25), moss=False, split=True)


def piece_boulder_d(sc):
    """Low flat rock slab (sit / step on it)."""
    boulder(sc, 219, 4.2, (1.4, 1.0, 0.35))


# ------------------------------------------------------------------ flower patch (low, cheap)
def piece_flower_patch(sc):
    """About 8 x 6, under 1.2 tall: a low grass mat with 22 small flower heads in 4 colours. Walk-through."""
    r = random.Random(223)
    o = [L.blob("mat", (0, 0, -0.15), 3.4, scale=(1.2, 0.9, 0.12), subdiv=1, rng=r, rough=0.12, t="leaf")]
    cols = ("fl_yellow", "fl_white", "fl_purple", "fl_red")
    for k in range(22):
        a, d = r.uniform(0, 2 * math.pi), r.uniform(0.2, 1.0) ** 0.5
        x, y = 3.8 * d * math.cos(a), 2.8 * d * math.sin(a)
        o.append(L.blob("fl", (x, y, r.uniform(0.5, 0.95)), r.uniform(0.22, 0.34), scale=(1, 1, 0.6), subdiv=0,
                        rng=r, rough=0.0, t=cols[k % 4] if k % 5 else "fl_yellow"))
    sc.add(o)


# ------------------------------------------------------------------ bushes (3 variants)
def bush(sc, seed, lumps, berries=0, flowers=0):
    r = random.Random(seed)
    o = []
    for k, (x, y, z, rad) in enumerate(lumps):
        o.append(L.blob("bush", (x, y, z), rad, scale=(1.0, 0.95, 0.85), subdiv=2, rng=r, rough=0.14,
                        t=("hedge", "hedge_lt", "leaf_dk")[k % 3]))
    xs = [l[0] for l in lumps]
    span = max(xs) - min(xs) + 2 * max(l[3] for l in lumps)
    for tag, n in (("berry", berries), ("fl_white", flowers)):
        for _ in range(n):
            x, y, z, rad = r.choice(lumps)
            a, e = r.uniform(0, 2 * math.pi), r.uniform(0.15, 1.1)
            p = Vector((x, y, z)) + Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))) * \
                rad * 0.98
            o.append(L.blob("dot", tuple(p), 0.22, subdiv=0, rng=r, rough=0.0, t=tag))
    sc.add(o)
    top = max(l[2] + l[3] for l in lumps)
    sc.box("Bush", -span / 2 * 0.7, -1.6, 0, span / 2 * 0.7, 1.6, top * 0.85)


def piece_bush_a(sc):
    bush(sc, 231, [(0, 0, 1.6, 2.0), (1.6, 0.4, 1.2, 1.5), (-1.5, -0.3, 1.1, 1.4)])


def piece_bush_b(sc):
    """Berry bush."""
    bush(sc, 233, [(0, 0, 2.0, 2.4), (2.0, -0.3, 1.4, 1.7), (-1.9, 0.5, 1.5, 1.6), (0.4, 1.3, 1.0, 1.3)], berries=14)


def piece_bush_c(sc):
    """Small round flowering shrub."""
    bush(sc, 237, [(0, 0, 1.2, 1.5), (0.9, 0.3, 0.9, 1.0)], flowers=10)


# ------------------------------------------------------------------ market awning (camp stall)
def piece_market_awning(sc):
    """Camp stall 8 wide x 5 deep: four upright posts, horizontal top rails, a cloth canopy sloping to the front (+y)
    with alternating stripes along the slope and a scalloped valance, a plank counter with crates and sacks."""
    r = random.Random(241)
    o = []
    for x in (-3.9, 3.9):
        o.append(bx("post", x - 0.25, 2.0 - 0.25, 0, x + 0.25, 2.0 + 0.25, 6.6, "beam"))
        o.append(bx("post", x - 0.25, -2.2 - 0.25, 0, x + 0.25, -2.2 + 0.25, 8.0, "beam"))
    o.append(bx("rail", -4.2, 1.75, 6.4, 4.2, 2.25, 6.75, "beam"))
    o.append(bx("rail", -4.2, -2.45, 7.8, 4.2, -1.95, 8.15, "beam"))
    # canopy: sloping strips (stripes run down the slope), one strip per 1.0 of width
    k = 0
    x = -4.4
    while x < 4.39:
        w = min(1.1, 4.4 - x)
        o.append(quad_slab("canvas", [(x, -2.6, 8.35), (x + w, -2.6, 8.35), (x + w, 2.9, 6.85), (x, 2.9, 6.85)],
                           0.15, "awning" if k % 2 else "awning_s"))
        # valance scallop at the front edge
        o.append(cyl("scallop", (x + w / 2, 2.85, 5.95), w * 0.5, 0.1, "awning_s" if k % 2 else "awning", segs=8,
                     axis="Y"))
        x += w
        k += 1
    # counter
    o.append(bx("counter", -3.6, 1.2, 2.6, 3.6, 2.6, 3.0, "oak_lt", bevel=0.04))
    o.append(bx("front", -3.5, 2.3, 0, 3.5, 2.55, 2.6, "oak"))
    for x in (-2.4, 0.0, 2.4):
        o.append(bx("crate", x - 0.7, 1.3, 3.0, x + 0.7, 2.4, 3.8, "plank", bevel=0.03))
    o.append(L.blob("apples", (-2.4, 1.85, 3.85), 0.55, scale=(1.1, 0.8, 0.45), subdiv=1, rng=r, rough=0.2,
                    t="berry"))
    o.append(L.blob("greens", (0.0, 1.85, 3.85), 0.55, scale=(1.1, 0.8, 0.5), subdiv=1, rng=r, rough=0.2, t="leaf"))
    o.append(L.blob("loaves", (2.4, 1.85, 3.85), 0.55, scale=(1.1, 0.8, 0.45), subdiv=1, rng=r, rough=0.1,
                    t="straw"))
    for x in (-4.8, 4.9):
        o.append(L.blob("sack", (x, 1.0, 0.7), 0.8, scale=(0.9, 0.9, 1.1), subdiv=1, rng=r, rough=0.1, t="burlap"))
    o.append(bx("barrel_stand", -1.2, -1.6, 0, 1.2, -0.4, 1.6, "oak"))
    sc.add(o)
    sc.box("Counter", -3.6, 1.2, 0, 3.6, 2.6, 3.0)
    for x in (-3.9, 3.9):
        for y in (2.0, -2.2):
            sc.box("Post", x - 0.25, y - 0.25, 0, x + 0.25, y + 0.25, 6.6)
    sc.box("Canopy", -4.4, -2.6, 6.0, 4.4, 2.9, 8.4)
    sc.spots["Vendor"] = (0.0, -0.6, 0.0)


# ------------------------------------------------------------------ rustic lamp post (one-sided arm)
def piece_lamp_post(sc):
    """Timber lamp post 9 tall with a single horizontal arm to the front (+y) and a hanging lantern (warm glass).
    One arm only, so it never reads as a cross. Collision: the post. Spot "Light" at the lantern."""
    o = [bx("foot", -0.7, -0.7, -0.4, 0.7, 0.7, 0.6, "fstone", bevel=0.08),
         bx("post", -0.3, -0.3, 0.6, 0.3, 0.3, 9.0, "beam"),
         bx("arm", -0.2, -0.2, 8.2, 0.2, 2.4, 8.55, "beam"),
         bx("chain", -0.04, 2.0, 7.2, 0.04, 2.08, 8.2, "iron"),
         cyl("lcap", (0, 2.04, 6.9), 0.5, 0.35, "iron", segs=6, r2=0.18),
         cyl("lbase", (0, 2.04, 5.4), 0.38, 0.22, "iron", segs=6)]
    sc.add(o)
    sc.add([cyl("lglass", (0, 2.04, 5.62), 0.42, 1.28, "lamp", segs=6)], kind="glow")
    sc.box("Post", -0.7, -0.7, 0, 0.7, 0.7, 9.0)
    sc.spots["Light"] = (0.0, 2.04, 6.2)


# ------------------------------------------------------------------ fences (2 variants, 16 long)
def piece_fence_rail(sc):
    """Post-and-rail fence 16 long: five upright posts, two horizontal rails, all square timber."""
    r = random.Random(251)
    o = []
    for k in range(5):
        x = -8.0 + k * 4.0
        o.append(bx("post", x - 0.3, -0.3, -0.5, x + 0.3, 0.3, 4.2 + r.uniform(-0.2, 0.2), "beam"))
    for z in (1.6, 3.2):
        o.append(bx("rail", -8.2, -0.45, z, 8.2, -0.15, z + 0.4, "oak" if z < 2 else "oak_lt"))
    sc.add(o)
    sc.box("Fence", -8.2, -0.45, 0, 8.2, 0.3, 4.2)


def piece_fence_wattle(sc):
    """Woven wattle hurdle 16 long, 3.6 tall: a solid woven panel (courses touching, no gaps, so it never reads as a
    grid) with the stake tips showing above and below; courses bulge in and out alternately."""
    r = random.Random(253)
    o = []
    for k in range(9):
        x = -8.0 + k * 2.0
        o.append(cyl("stake", (x, 0, -0.5), 0.14, 4.4 + r.uniform(-0.2, 0.3), "walnut", segs=5))
    for i in range(6):
        z = 0.35 + i * 0.52
        for k in range(8):
            x0 = -8.0 + k * 2.0
            s_ = 1 if (k + i) % 2 else -1
            o.append(bx("weave", x0 - 0.04, s_ * 0.06 - 0.2, z, x0 + 2.04, s_ * 0.06 + 0.2, z + 0.52,
                        ("oak", "oak_lt", "straw_dk")[(k * 2 + i) % 3]))
    sc.add(o)
    sc.box("Fence", -8.1, -0.3, 0, 8.1, 0.3, 3.5)


# ------------------------------------------------------------------ thorn wall (taller than a player)
def piece_thorn_wall(sc):
    """Bramble wall 16 long, about 9 tall, 6 deep: a dark leafy mass (two tiers of lumps) with thick thorny canes that
    spring from the top and arch outwards and down to the ground on alternating sides. Canes never cross each other;
    thorns point outwards; a few berries."""
    r = random.Random(261)
    o = []
    for k, x in enumerate((-6.0, -2.0, 2.0, 6.0)):
        o.append(L.blob("core", (x + r.uniform(-0.4, 0.4), 0, 3.6), 3.3, scale=(0.95, 0.75, 1.1), subdiv=2, rng=r,
                        rough=0.16, t="bramble" if k % 2 else "hedge"))
    for k, x in enumerate((-4.2, 0.0, 4.2)):
        o.append(L.blob("crown", (x + r.uniform(-0.5, 0.5), r.uniform(-0.3, 0.3), 6.9), 2.4, scale=(1.1, 0.8, 0.9),
                        subdiv=2, rng=r, rough=0.18, t="hedge" if k % 2 else "bramble"))
    # canes: hooked brambles, each rising from the ground and curling over towards +x, 3 wide, 3.5 apart on each side,
    # so one cane's hook never reaches the next cane (no crossings in any view)
    canes = []
    for k in range(8):
        s_ = 1 if k % 2 else -1
        x0 = -7.6 + (k // 2) * 3.5 + (1.75 if s_ > 0 else 0.0) + r.uniform(-0.15, 0.15)
        top = r.uniform(7.4, 8.8)
        yb = s_ * r.uniform(2.6, 3.0)
        pts = [Vector((x0, yb, -0.3)), Vector((x0 + 0.3, yb * 1.02, top * 0.55)), Vector((x0 + 1.0, yb * 0.98, top)),
               Vector((x0 + 2.2, yb * 1.04, top - 0.4)), Vector((x0 + 2.9, yb * 1.1, top - 2.0))]
        canes.append(pts)
        o.append(L.tube("cane", pts, [0.4, 0.34, 0.28, 0.22, 0.14], sides=6, rng=r, start="cap", end="point",
                        t="thorn"))
    for pts in canes:
        for j in range(len(pts) - 1):
            for _ in range(3):
                p = pts[j].lerp(pts[j + 1], r.uniform(0.1, 0.9))
                d = Vector((r.uniform(-0.3, 0.3), math.copysign(1, p.y) * r.uniform(0.6, 1.0), r.uniform(-0.2, 0.7)))
                o.append(cone("thorn", p + d.normalized() * 0.18, d, 0.12, 0.85, "thorn_dk"))
    for _ in range(12):
        x, z = r.uniform(-7, 7), r.uniform(1.5, 7.5)
        o.append(L.blob("berry", (x, math.copysign(2.5, r.uniform(-1, 1)), z), 0.25, subdiv=0, rng=r, rough=0.0,
                        t="berry"))
    sc.add(o)
    sc.box("Wall", -8.0, -2.6, 0, 8.0, 2.6, 8.6)


# ------------------------------------------------------------------ washed-out bridge v2 (two broken spans)
def piece_washed_out_bridge_v2(sc):
    """Two-span timber bridge over the 20-wide, 12-deep gully (road along y, pivot at road level over the gully
    centre, same placement as v1). A stone pier stands mid-gully; both spans are broken: the south span ends short of
    the pier, the north span is torn open in the middle. Loose planks hang straight down from the torn ends, one
    stringer has dropped and leans from the north stub to the bed. Abutments both banks."""
    r = random.Random(271)
    o = []
    for s in (-1, 1):
        o.append(bx("abut", -7.5, s * 10, -13, 7.5, s * 17, 0.2, "fstone", bevel=0.15))
        o.append(bx("cap", -7.9, s * 10 - 0.3 * s, 0.2, 7.9, s * 17, 0.8, "fstone_lt", bevel=0.1))
    o.append(bx("pier", -5.5, -1.2, -13, 5.5, 1.2, -1.0, "fstone_dk", bevel=0.15))
    o.append(bx("piercap", -6.0, -1.5, -1.0, 6.0, 1.5, -0.4, "fstone", bevel=0.1))

    def deck(ya, yb, ragged_end):
        """Stringers and planks from ya to yb (ya < yb); the end at ragged_end ('a' or 'b') is broken unevenly."""
        out = []
        for x in (-4.0, 4.0):
            out.append(bx("stringer", x - 0.45, ya, -0.9, x + 0.45, yb, 0.0, "beam"))
        for k in range(5):
            cut = r.uniform(0.0, 1.6)
            y0, y1 = (ya + cut, yb) if ragged_end == "a" else (ya, yb - cut)
            out.append(bx("plank", -5.0 + k * 2.0, y0, 0.0, -3.1 + k * 2.0, y1, 0.45, "oak" if k % 2 else "oak_lt"))
        return out

    o += deck(-10.4, -3.0, "b")          # south span, broken short of the pier
    o += deck(-1.2, 2.6, "b")            # north span, stub on the pier
    o += deck(6.4, 10.4, "a")            # north span, stub on the north abutment
    # hanging planks: dangling almost straight down from the torn ends, a few degrees off true
    for y_end, s in ((-3.0, 1), (2.6, 1)):
        for k, x in enumerate((-4.05, -0.05, 2.0)):
            ln = r.uniform(2.4, 4.2)
            pl = bx("hang", x - 0.95, -0.22, -ln, x + 0.95, 0.22, 0.0, "oak_lt" if k % 2 else "oak")
            M = Matrix.Translation((0, y_end + s * 0.25, 0.3)) @ Matrix.Rotation(math.radians(s * r.uniform(4, 9)),
                                                                                 4, "X")
            o.append(xf(pl, M))
    # dropped stringer: one end still on the north stub, the other on the gully bed (no other timber crosses it)
    drop = bx("dropped", -0.45, 0.0, -0.45, 0.45, 11.5, 0.45, "beam")
    o.append(xf(drop, Matrix.Translation((0.0, 6.6, -0.9)) @ Matrix.Rotation(math.radians(180 + 48), 4, "X")))
    # rubble and loose planks on the bed
    for k in range(5):
        o.append(L.blob("rubble", (r.uniform(-5, 5), r.uniform(-8, 8), -12.4), r.uniform(0.6, 1.2),
                        scale=(1.2, 1.0, 0.6), subdiv=1, rng=r, rough=0.2, t="fstone_dk"))
    for px, py, a in ((-3.5, -6.0, 75), (3.0, 5.0, -20)):
        o.append(xf(bx("loose", -1.0, -0.45, -12.2, 1.0, 0.45, -11.85, "oak_lt"),
                    Matrix.Translation((px, py, 0)) @ Matrix.Rotation(math.radians(a), 4, "Z")))
    sc.add(o)
    for s in (-1, 1):
        sc.box("Abut", -7.9, min(s * 10, s * 17), -13, 7.9, max(s * 10, s * 17), 0.8)
    sc.box("SouthSpan", -5.0, -10.4, -0.9, 5.0, -3.0, 0.45)
    sc.box("PierStub", -6.0, -1.5, -13, 6.0, 2.6, 0.45)
    sc.box("NorthStub", -5.0, 6.4, -0.9, 5.0, 10.4, 0.45)


def piece_washed_out_bridge_v3(sc):
    """Short washed-out bridge for the real Meadow gully (~12 wide water, 16 bank to bank; low south bank on the camp
    side = Blender -y = Roblox +Z, cliff foot on the north). Pivot = old road level over the stream: place at world
    (20, 4.0, -146), yaw 0. Two coursed stone abutments in the bank rock colour (not pale), the one timber span still
    hinged on the south abutment and dropped into the water at its north end, a torn stub on the north abutment with
    two planks hanging straight down from it, rubble and a loose plank on the bed."""
    r = random.Random(331)
    o = []

    def abutment(y0, y1, z0, z1, wet):
        """Coursed block: horizontal courses of alternating tone, slightly jittered; moss cap, wet band at the foot."""
        # courses of separate blocks in running bond (joints staggered course to course, never lining up)
        out, z, k = [], z0, 0
        tones = ("bstone", "bstone_dk", "bstone_lt")
        while z < z1 - 0.05:
            h = min(r.uniform(1.0, 1.35), z1 - z)
            x = -5.4 - (0.9 if k % 2 else 0.0)
            while x < 5.4 - 0.3:
                xe = min(x + r.uniform(2.0, 3.0), 5.4)
                xa = max(x, -5.4)
                inset = r.uniform(0.0, 0.14)
                ya, yb = (y0, y1 + inset) if y1 < 0 else (y0 - inset, y1)      # the stream-facing face juts a little
                out.append(bx("block", xa + 0.05, ya, z + 0.04, xe - 0.05, yb, z + h - 0.04,
                              r.choice(tones) if z > wet else "bstone_wet", bevel=0.1))
                x = xe
            out.append(bx("bed", -5.3, y0 + 0.15, z, 5.3, y1 - 0.15, z + h, "bstone_dk"))   # mortar core
            z, k = z + h, k + 1
        back = y0 + 1.4 if y1 < 0 else y1 - 1.4                     # thin moss on the bank side, clear of the span
        out.append(L.blob("moss", (r.uniform(-2.0, 2.0), back, z1 + 0.02), 1.5, scale=(1.7, 0.7, 0.08),
                          subdiv=1, rng=r, rough=0.12, t="moss"))
        return out

    o += abutment(-13.0, -6.5, -6.0, 0.3, -3.9)      # south (camp) abutment, stands out of the gentle bank
    o += abutment(4.8, 10.0, -7.0, 1.2, -3.9)        # north abutment, set into the cliff foot
    # the span: hinged on the south abutment, north end dropped into the stream (stringers + planks, a few missing)
    # deck still lying on the south abutment (seen from the camp), then the span snaps down at the abutment edge
    for x in (-2.7, 2.7):
        o.append(bx("stringer", x - 0.4, -12.6, 0.3, x + 0.4, -6.6, 0.75, "beam"))
    y = -12.6
    while y < -6.8:
        w = r.uniform(0.85, 1.05)
        o.append(bx("plank", -3.4 + r.uniform(0, 0.2), y, 0.75, 3.4 - r.uniform(0, 0.2), min(y + w, -6.6), 1.1,
                    r.choice(("oak", "oak_lt", "oak_dk"))))
        y += w + 0.12
    ln, ang = 10.2, math.radians(30)
    hinge = Matrix.Translation((0, -6.6, 0.75)) @ Matrix.Rotation(-ang, 4, "X")
    span = []
    for x in (-2.7, 2.7):
        span.append(bx("stringer", x - 0.4, 0.0, -0.8, x + 0.4, ln, 0.0, "beam"))
    y = 0.2
    while y < ln - 0.4:
        w = r.uniform(0.85, 1.05)
        if r.random() > 0.18:                         # some planks gone
            cut = r.uniform(0.0, 0.9) if y > ln - 2.5 else 0.0
            span.append(bx("plank", -3.4 + cut * (r.random() > 0.5), y, 0.0, 3.4 - cut * (r.random() > 0.5),
                           y + w, 0.38, r.choice(("oak", "oak_lt", "oak_dk"))))
        y += w + 0.12
    o += [xf(ob, hinge) for ob in span]
    # north stub: stringer ends torn short, planks hanging straight down from its edge
    for x in (-2.7, 2.7):
        o.append(bx("stub", x - 0.4, 3.6 + r.uniform(-0.3, 0.3), 0.4, x + 0.4, 6.0, 1.2, "beam"))
    o.append(bx("stubdeck", -3.4, 4.4, 1.2, 3.4, 6.0, 1.58, "oak"))
    for x, h in ((-1.6, 3.6), (1.3, 2.7)):
        o.append(bx("hang", x - 0.5, 4.0, 1.2 - h, x + 0.5, 4.38, 1.2, "oak_lt"))
    # rubble and a loose plank in the stream
    for k in range(4):
        o.append(L.blob("rubble", (r.uniform(-4, 4), r.uniform(-4.5, 4.0), -5.4), r.uniform(0.5, 0.9),
                        scale=(1.2, 1.0, 0.6), subdiv=1, rng=r, rough=0.2, t="bstone_wet"))
    o.append(xf(bx("loose", -1.6, -0.45, -4.3, 1.6, 0.45, -3.95, "oak_lt"),
                Matrix.Translation((3.2, -2.0, 0)) @ Matrix.Rotation(math.radians(25), 4, "Z")))
    sc.add(o)
    sc.box("SouthAbut", -5.4, -13.0, -6.0, 5.4, -6.5, 0.3)
    sc.box("SouthDeck", -3.4, -12.6, 0.3, 3.4, -6.6, 1.1)
    sc.box("NorthAbut", -5.4, 4.8, -7.0, 5.4, 10.0, 1.58)
    end = hinge @ Vector((0, ln, 0.38))
    sc.slab("Span", (0, -6.6, 0.75 + 0.38), (0, end.y, end.z), "x", -3.4, 3.4, thick=0.9)


# ------------------------------------------------------------------ plain standing stone
def piece_standing_stone(sc):
    """Plain weathered menhir about 9 tall (no carving), lichen patches and a moss collar. Ring 7 of them, turned
    and scaled 0.85-1.15 so no two read alike."""
    r = random.Random(281)
    poly = [(-1.6, -0.8), (1.7, -0.8), (1.5, 3.8), (1.15, 7.4), (0.35, 9.2), (-0.7, 9.0), (-1.35, 6.4)]
    o = [slab("stone", poly, -0.95, 0.95, "fstone")]
    o.append(slab("face", [(x * 0.9 - 0.05, z * 0.97) for x, z in poly], 0.94, 1.08, "fstone_lt"))
    o.append(slab("back", [(x * 0.9 + 0.05, z * 0.97) for x, z in poly], -1.08, -0.94, "fstone_dk"))
    for _ in range(4):
        x, z, s = r.uniform(-0.9, 0.9), r.uniform(1.5, 7.5), r.choice((-1, 1))
        o.append(L.blob("lichen", (x, s * 1.05, z), r.uniform(0.35, 0.6), scale=(1, 0.25, 1), subdiv=1, rng=r,
                        rough=0.1, t="lichen"))
    o.append(L.blob("moss", (0.1, 0.0, 0.0), 2.0, scale=(1.2, 0.95, 0.3), subdiv=1, rng=r, rough=0.15, t="moss"))
    sc.add(o)
    sc.box("Stone", -1.6, -1.0, 0, 1.7, 1.0, 9.0)


P.PIECES.clear()
P.PIECES.update({
    "ReedClump": piece_reed_clump, "MeadowBoulderA": piece_boulder_a, "MeadowBoulderB": piece_boulder_b,
    "MeadowBoulderC": piece_boulder_c, "MeadowBoulderD": piece_boulder_d, "FlowerPatch": piece_flower_patch,
    "BushA": piece_bush_a, "BushB": piece_bush_b, "BushC": piece_bush_c, "MarketAwning": piece_market_awning,
    "MeadowLampPost": piece_lamp_post, "FenceRail": piece_fence_rail, "FenceWattle": piece_fence_wattle,
    "ThornWall": piece_thorn_wall, "WashedOutBridgeV2": piece_washed_out_bridge_v2,
    "WashedOutBridgeV3": piece_washed_out_bridge_v3,
    "StandingStone": piece_standing_stone})
LINEUP = [("WashedOutBridgeV2", -34, 0, 0), ("ThornWall", -8, 14, 0), ("FenceRail", 14, 16, 0),
          ("FenceWattle", 34, 16, 0), ("MarketAwning", 0, -4, 0), ("MeadowLampPost", 9, -2, 0),
          ("StandingStone", 16, 2, 0), ("StandingStone", 20, 4, 140), ("MeadowBoulderA", 26, -2, 0),
          ("MeadowBoulderB", 34, 4, 0), ("MeadowBoulderC", 44, -2, 0), ("MeadowBoulderD", 52, 6, 0),
          ("BushA", 26, -12, 0), ("BushB", 34, -12, 0), ("BushC", 41, -12, 0), ("ReedClump", 48, -12, 0),
          ("ReedClump", 51, -10, 70), ("FlowerPatch", 14, -12, 0)]


def render():
    import bpy
    palette()
    L.reset(31)
    sc = TL.Scene()
    for name, x, y, rot in LINEUP:
        s1 = TL.Scene()
        P.PIECES[name](s1)
        z = 13.5 if name == "WashedOutBridgeV2" else 0.0     # lift the bridge above the preview ground
        M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
        for objs, roof, kind, part in s1.groups:
            for ob in objs:
                L.transform(ob, M)
            sc.groups.append((objs, roof, kind, part))
    sc.plan["street"] = ("S", -400.0)
    painted = TL.finish(sc)
    cam = TL.stage(sc, painted)
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and tuple(round(v) for v in ob.scale) == (300, 18, 1):
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1800, 900
    TL.shoot(cam, (8, 88, 40), (8, 0, 3), os.path.join(P.OUT, "fill-lineup.png"))
    TL.shoot(cam, (8, 24, 10), (3, -2, 4), os.path.join(P.OUT, "fill-camp.png"))
    TL.shoot(cam, (-8, 14.5, 46), (-8, 14, 2), os.path.join(P.OUT, "fill-thorn-top.png"))
    TL.shoot(cam, (-2, 36, 8), (-8, 14, 5), os.path.join(P.OUT, "fill-thorn-front.png"))
    TL.shoot(cam, (-12, 14, 18), (-34, 0, 8), os.path.join(P.OUT, "fill-bridge.png"))
    TL.shoot(cam, (-6, 1, 10), (-34, 0, 9), os.path.join(P.OUT, "fill-bridge-side.png"))
    TL.shoot(cam, (40, -40, 14), (40, -6, 2), os.path.join(P.OUT, "fill-nature.png"))
    TL.shoot(cam, (24, 34, 12), (24, 16, 2), os.path.join(P.OUT, "fill-fences.png"))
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
