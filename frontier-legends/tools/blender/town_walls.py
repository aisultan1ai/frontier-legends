"""Greenhaven town wall kit: light stone to match the new North and Meadow gates.

    blender --background --factory-startup --python tools/blender/town_walls.py -- concepts/25-town/walls
    blender --background --factory-startup --python tools/blender/town_walls.py -- concepts/25-town/walls --export models/town/walls

Same painter and stone as the gates (town_landmarks / town_landmarks2): sand stone with painted patches, darker plinth,
light quoins and merlons. Built cheap on purpose, since the wall is long: the faces are plain boxes with a few
subdivisions for the painted patches, and the accent stones have no bevel.

Owner rules: no X or cross shapes, no portcullis grid, arrow slits are single vertical slits only, no spires (tower
roofs are low pyramids with no finial, the round tower has a flat crenellated top).

Piece axes (Blender): the wall runs along x, the OUTSIDE of the town faces +y (Roblox -Z, LookVector), z is up.
Pivot = ground level on the wall's centre line, at the middle of the piece. Wall pieces carry a 3-stud footing below
the ground so they can sit on uneven ground without a gap.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_landmarks2 as TL2  # noqa: E402  (library import; parses the same <out_dir> argument)
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

TL, K, L = TL2.TL, TL2.K, TL2.L
bx, cyl, face_prism, T = TL.bx, TL.cyl, TL.face_prism, TL.T
rng = K.rng
P = K.PAL

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = None
if "--export" in args:
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
OUT = os.path.abspath(args[0] if args else "concepts/25-town/walls")
os.makedirs(OUT, exist_ok=True)

H, TH = 12.0, 3.0            # wall top (walkway level) and thickness, same as the gate WallEnds
PL_H, PL_OUT = TL.PL_H, TL.PL_OUT
PAR_B, MER_H, MER_W = 1.1, 1.9, 1.5   # parapet base, merlon height (top at 15), merlon width
PITCH = 16.0 / 6.0           # merlon rhythm of the gate WallEnds: 6 per 16 studs
FOOT = 3.0                   # footing below ground


# ------------------------------------------------------------------ cheap building blocks
def gbox(name, x0, y0, z0, x1, y1, z1, t, nx=1, ny=1, nz=1):
    """Box with its faces cut into a coarse grid (for the painted stone patches); no bevel."""
    bm = bmesh.new()
    xs = [x0 + (x1 - x0) * i / nx for i in range(nx + 1)]
    ys = [y0 + (y1 - y0) * i / ny for i in range(ny + 1)]
    zs = [z0 + (z1 - z0) * i / nz for i in range(nz + 1)]
    vid = {}

    def v(p):
        k = tuple(round(c, 5) for c in p)
        if k not in vid:
            vid[k] = bm.verts.new(p)
        return vid[k]

    def quad_grid(us, vs, f):
        for i in range(len(us) - 1):
            for j in range(len(vs) - 1):
                bm.faces.new([v(f(us[i], vs[j])), v(f(us[i + 1], vs[j])), v(f(us[i + 1], vs[j + 1])),
                              v(f(us[i], vs[j + 1]))])

    quad_grid(xs, zs, lambda a, b: (a, y0, b))
    quad_grid(xs, zs, lambda a, b: (a, y1, b))
    quad_grid(ys, zs, lambda a, b: (x0, a, b))
    quad_grid(ys, zs, lambda a, b: (x1, a, b))
    quad_grid(xs, ys, lambda a, b: (a, b, z0))
    quad_grid(xs, ys, lambda a, b: (a, b, z1))
    return L.obj_from_bm(bm, name, t)


def accents(x0, x1, z0, z1, y, side, n, avoid=()):
    """Proud accent stones on one face (side +1 = +y face at y, -1 = -y face). Plain boxes, no bevel."""
    out, placed, tries = [], [], 0
    while len(placed) < n and tries < n * 40:
        tries += 1
        w, h = rng.uniform(1.4, 2.4), rng.uniform(0.8, 1.1)
        x = rng.uniform(x0 + 0.4, x1 - 0.4 - w)
        z = rng.uniform(z0 + 0.4, z1 - 0.4 - h)
        r = (x, z, x + w, z + h)
        if any(not (r[2] < a[0] - 0.4 or r[0] > a[2] + 0.4 or r[3] < a[1] - 0.4 or r[1] > a[3] + 0.4)
               for a in list(placed) + list(avoid)):
            continue
        placed.append(r)
    for a in placed:
        ya, yb = (y - 0.02, y + 0.12) if side > 0 else (y - 0.12, y + 0.02)
        out.append(bx("acc", a[0], ya, a[1], a[2], yb, a[3], "accent"))
    return out


def quoin_col(x, y, sx, sy, z0, z1, step=1.3):
    """Alternating corner stones up one vertical edge at (x, y); the body lies towards (-sx, -sy). No bevel."""
    out, z, k = [], z0, 0
    while z < z1 - 0.6:
        a, b = (1.9, 1.2) if k % 2 == 0 else (1.2, 1.9)
        xa, xb = sorted((x + sx * 0.12, x - sx * a))
        ya, yb = sorted((y + sy * 0.12, y - sy * b))
        out.append(bx("q", xa, ya, z + 0.05, xb, yb, min(z1, z + step) - 0.05, "quoin"))
        z += step
        k += 1
    return out


def merlons(x0, x1, ya, yb, z, pitch=PITCH, w=MER_W):
    n = max(1, int(round((x1 - x0) / pitch)))
    p = (x1 - x0) / n
    return [bx("merlon", x0 + (i + 0.5) * p - w / 2, ya, z, x0 + (i + 0.5) * p + w / 2, yb, z + MER_H, "quoin",
               bevel=0.08) for i in range(n)]


def slit(x, y, side, zc, h=2.6, w=0.5, axis="x"):
    """Single vertical arrow slit (dark recess, light sill and head). No cross arms."""
    d = 0.06 * side
    if axis == "x":  # on a face normal to y
        return [bx("slit", x - w / 2, y - 0.02 if side > 0 else y - 0.1, zc - h / 2, x + w / 2,
                   y + 0.1 if side > 0 else y + 0.02, zc + h / 2, "recess"),
                bx("sill", x - 0.6, min(y, y + d * 3), zc - h / 2 - 0.35, x + 0.6, max(y, y + d * 3), zc - h / 2,
                   "sand_lt"),
                bx("head", x - 0.6, min(y, y + d * 3), zc + h / 2, x + 0.6, max(y, y + d * 3), zc + h / 2 + 0.35,
                   "sand_lt")]
    return [bx("slit", x - 0.1 if side < 0 else x - 0.02, y - w / 2, zc - h / 2,
               x + 0.02 if side < 0 else x + 0.1, y + w / 2, zc + h / 2, "recess")]


# ------------------------------------------------------------------ wall pieces
def wall_run(Lw, h=H, t=TH, crenel=True, inner=True, seed=0):
    """Straight wall, centred on x = 0: footing, plinth, painted core, string course, walkway, outer parapet with
    merlons, low inner parapet. Returns objs."""
    rng.seed(1000 + seed)
    x0, x1 = -Lw / 2, Lw / 2
    y0, y1 = -t / 2, t / 2
    nx = max(1, int(round(Lw / 4)))
    o = [bx("foot", x0, y0 - 0.1, -FOOT, x1, y1 + 0.1, 0.02, "plinth_dk"),
         bx("plinth", x0, y0 - PL_OUT, 0, x1, y1 + PL_OUT, PL_H, "plinth", bevel=0.12),
         gbox("stone", x0, y0, PL_H - 0.01, x1, y1, h - 0.5, "stone", nx=nx, nz=3),
         bx("course", x0, y0 - 0.18, h - 0.5, x1, y1 + 0.18, h, "plinth", bevel=0.08)]
    n_acc = int(Lw * h / 20)
    o += accents(x0, x1, PL_H, h - 0.8, y1, +1, n_acc)
    o += accents(x0, x1, PL_H, h - 0.8, y0, -1, max(1, n_acc - 2))
    if crenel:  # walkway between two crenellated parapets (merlons on both faces: players can drop on from the Viewpoint)
        o.append(bx("walk", x0, y0 + 0.7, h - 0.02, x1, y1 - 0.7, h + 0.1, "plinth"))
        o.append(bx("parapet", x0, y1 - 0.7, h, x1, y1 + 0.25, h + PAR_B, "stone", bevel=0.06))
        o += merlons(x0, x1, y1 - 0.7, y1 + 0.25, h + PAR_B)
        if inner:
            o.append(bx("iparapet", x0, y0 - 0.25, h, x1, y0 + 0.7, h + PAR_B, "stone", bevel=0.06))
            o += merlons(x0, x1, y0 - 0.25, y0 + 0.7, h + PAR_B)
    else:
        o.append(bx("coping", x0, y0 - 0.3, h, x1, y1 + 0.3, h + 0.6, "quoin", bevel=0.1))
    return o


def piece_segment(Lw):
    def build(sc):
        sc.add(wall_run(Lw, seed=int(Lw)))
        sc.box("Wall", -Lw / 2, -TH / 2, 0, Lw / 2, TH / 2, H + PAR_B + MER_H)
    return build


def piece_low(sc, Lw=16.0):
    """Low wall for hillsides: 6 tall, plain coping, no merlons."""
    sc.add(wall_run(Lw, h=6.0, crenel=False, seed=7))
    sc.box("Wall", -Lw / 2, -TH / 2, 0, Lw / 2, TH / 2, 6.6)


def piece_step(sc, Lw=8.0):
    """Step-down from the full wall (left, -x) to the low wall (right, +x): 12 -> 9 -> 6, each step capped."""
    rng.seed(77)
    a = Lw / 3
    sc.add(T(wall_run(a, seed=71), 0, (-Lw / 2 + a / 2, 0, 0)))
    for i, h in ((1, 9.0), (2, 6.0)):
        sc.add(T(wall_run(a, h=h, crenel=False, seed=72 + i), 0, (-Lw / 2 + a * (i + 0.5), 0, 0)))
    sc.add([bx("stepq", -Lw / 2 + a - 0.6, -TH / 2 - 0.3, H, -Lw / 2 + a + 0.25, TH / 2 + 0.3, H + PAR_B + MER_H,
               "quoin", bevel=0.08)])
    sc.box("High", -Lw / 2, -TH / 2, 0, -Lw / 2 + a, TH / 2, H + PAR_B + MER_H)
    sc.box("Mid", -Lw / 2 + a, -TH / 2, 0, -Lw / 2 + 2 * a, TH / 2, 9.6)
    sc.box("Low", -Lw / 2 + 2 * a, -TH / 2, 0, Lw / 2, TH / 2, 6.6)


def pier(w, d, h, crown=True, quo=True, seed=0):
    """Square stone pier centred on the origin (corner / bend / end block), with quoins and a merlon crown."""
    rng.seed(2000 + seed)
    x0, x1, y0, y1 = -w / 2, w / 2, -d / 2, d / 2
    o = [bx("foot", x0, y0, -FOOT, x1, y1, 0.02, "plinth_dk"),
         bx("plinth", x0 - PL_OUT, y0 - PL_OUT, 0, x1 + PL_OUT, y1 + PL_OUT, PL_H, "plinth", bevel=0.12),
         gbox("stone", x0, y0, PL_H - 0.01, x1, y1, h - 0.5, "stone", nz=3),
         bx("course", x0 - 0.2, y0 - 0.2, h - 0.5, x1 + 0.2, y1 + 0.2, h, "plinth", bevel=0.08)]
    if quo:
        for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
            o += quoin_col(sx * w / 2, sy * d / 2, sx, sy, PL_H, h - 0.5)
    if crown:
        o.append(bx("cap", x0 - 0.25, y0 - 0.25, h, x1 + 0.25, y1 + 0.25, h + PAR_B, "stone", bevel=0.06))
        for (cx, cy) in ((x0 + 0.5, y0 + 0.5), (x1 - 0.5, y0 + 0.5), (x0 + 0.5, y1 - 0.5), (x1 - 0.5, y1 - 0.5)):
            o.append(bx("merlon", cx - 0.75, cy - 0.75, h + PAR_B, cx + 0.75, cy + 0.75, h + PAR_B + MER_H + 0.3,
                        "quoin", bevel=0.08))
    return o


def piece_corner(sc):
    """90-degree corner block, 5 x 5: the two walls butt onto any two adjacent faces."""
    sc.add(pier(5.0, 5.0, H + 0.6, seed=1))
    sc.box("Pier", -2.5, -2.5, 0, 2.5, 2.5, H + 0.6 + PAR_B + MER_H)


def piece_bend(sc):
    """Bend / joint pier, 4.4 along the wall x 4.6 deep: hides the seam where the wall turns up to about 30 degrees,
    and where a new segment meets a gate WallEnd."""
    sc.add(pier(4.4, 4.6, H + 0.6, seed=2))
    sc.box("Pier", -2.2, -2.3, 0, 2.2, 2.3, H + 0.6 + PAR_B + MER_H)


def piece_endcap(sc):
    """Free wall end (into a hill, a cliff or a gap): a 2.5-long buttressed end with quoins and one merlon block.
    Its -x face butts onto the last segment."""
    rng.seed(3000)
    o = [bx("foot", -1.25, -1.6, -FOOT, 1.25, 1.6, 0.02, "plinth_dk"),
         bx("plinth", -1.25, -TH / 2 - PL_OUT, 0, 1.25 + PL_OUT, TH / 2 + PL_OUT, PL_H, "plinth", bevel=0.12),
         gbox("stone", -1.25, -TH / 2, PL_H - 0.01, 1.25, TH / 2, H - 0.5, "stone", nz=3),
         bx("course", -1.25, -TH / 2 - 0.18, H - 0.5, 1.25 + 0.18, TH / 2 + 0.18, H, "plinth", bevel=0.08),
         bx("cap", -1.25, -TH / 2 - 0.2, H, 1.45, TH / 2 + 0.2, H + PAR_B, "stone", bevel=0.06),
         bx("merlon", -0.6, -TH / 2 - 0.1, H + PAR_B, 1.3, TH / 2 + 0.1, H + PAR_B + MER_H, "quoin", bevel=0.08)]
    for sy in (1, -1):
        o += quoin_col(1.25, sy * TH / 2, 1, sy, PL_H, H - 0.5)
    # sloped buttress on the end face (a plain wedge, no symbol)
    bm = bmesh.new()
    pts = [(1.25, -1.2, 0), (1.25, 1.2, 0), (3.2, -1.2, 0), (3.2, 1.2, 0), (1.25, -1.2, 7.5), (1.25, 1.2, 7.5),
           (3.2, -1.2, 1.6), (3.2, 1.2, 1.6)]
    vs = [bm.verts.new(p) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)
    o.append(L.obj_from_bm(bm, "butt", "sand_dk"))
    sc.add(o)
    sc.box("End", -1.25, -TH / 2, 0, 1.25, TH / 2, H + PAR_B + MER_H)
    sc.box("Buttress", 1.25, -1.2, 0, 3.2, 1.2, 4.5)


def tower_body_sq(w, h, seed=0):
    rng.seed(4000 + seed)
    x0, x1, y0, y1 = -w / 2, w / 2, -w / 2, w / 2
    o = [bx("foot", x0, y0, -FOOT, x1, y1, 0.02, "plinth_dk"),
         bx("plinth", x0 - PL_OUT, y0 - PL_OUT, 0, x1 + PL_OUT, y1 + PL_OUT, PL_H, "plinth", bevel=0.12),
         gbox("stone", x0, y0, PL_H - 0.01, x1, y1, h - 0.5, "stone", nx=2, ny=2, nz=5),
         bx("course", x0 - 0.18, y0 - 0.18, H - 0.25, x1 + 0.18, y1 + 0.18, H + 0.25, "plinth", bevel=0.08),
         bx("course", x0 - 0.2, y0 - 0.2, h - 0.5, x1 + 0.2, y1 + 0.2, h, "plinth", bevel=0.08)]
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        o += quoin_col(sx * w / 2, sy * w / 2, sx, sy, PL_H, h - 0.5)
    # single vertical slits: two levels on the outer face, one on each side face
    for zc in (6.5, 15.5):
        o += slit(0, y1, +1, zc)
    for sx in (-1, 1):
        o += T(slit(0, 0, +1, 15.5), -90 * sx, (sx * w / 2, 0, 0))
    return o


def piece_tower_square(sc, w=9.0, h=20.0):
    """Square wall tower 9 x 9, 20 tall: crenellated walk at 20, low slate pyramid roof (no finial), single slits."""
    o = tower_body_sq(w, h)
    x0, x1 = -w / 2, w / 2
    o.append(bx("parapet", x0 - 0.25, x0 - 0.25, h, x1 + 0.25, x1 + 0.25, h + PAR_B, "stone", bevel=0.06))
    for rot in (0, 90, 180, 270):
        o += T(merlons(x0 - 0.25, x1 + 0.25, x1 - 0.65, x1 + 0.25, h + PAR_B, pitch=w / 3), rot, (0, 0, 0))
    sc.add(o)
    roof = pyramid(w - 2.4, h + PAR_B, math.radians(40))
    sc.add(roof, roof=P["slate"])
    sc.box("Tower", x0, x0, 0, x1, x1, h + PAR_B + MER_H)


def pyramid(w, z, pitch, eave=0.4, thick=0.6):
    e = w / 2 + eave
    rise = (w / 2) * math.tan(pitch)
    ze = -eave * math.tan(pitch)
    pts = [(-e, -e, ze), (e, -e, ze), (e, e, ze), (-e, e, ze), (0, 0, rise)]
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p) + Vector((0, 0, thick))) for p in pts] + [bm.verts.new(Vector(p)) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)
    ob = L.obj_from_bm(bm, "pyr", "roof")
    TL.band([ob], ze, rise + 2)
    return T([ob], 0, (0, 0, z))


def piece_tower_round(sc, r=4.6, h=20.0, segs=16):
    """Round wall tower, radius 4.6, 20 tall, flat crenellated top (no roof, no spire), single slits."""
    rng.seed(5000)
    o = [L.lathe("foot", [(r, -FOOT), (r, 0.02)], segs, t="plinth_dk", cap_bottom=False),
         L.lathe("plinth", [(r + PL_OUT, 0), (r + PL_OUT, PL_H), (r, PL_H + 0.01)], segs, t="plinth", cap_bottom=False,
                 cap_top=False)]
    prof = [(r, PL_H)] + [(r, PL_H + (h - 0.5 - PL_H) * k / 5) for k in range(1, 6)]
    o.append(L.lathe("stone", prof, segs, t="stone", cap_bottom=False))
    for z0, z1, rr in ((H - 0.25, H + 0.25, r + 0.18), (h - 0.5, h, r + 0.2)):
        o.append(L.lathe("course", [(rr, z0), (rr, z1)], segs, t="plinth"))
    o.append(L.lathe("parapet", [(r + 0.25, h), (r + 0.25, h + PAR_B), (r - 0.7, h + PAR_B)], segs, t="stone",
                     cap_bottom=False))
    o.append(cyl("floor", (0, 0, h), r - 0.6, 0.25, "plinth", segs=segs))
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        m = bx("merlon", -0.75, -0.45, h + PAR_B, 0.75, 0.45, h + PAR_B + MER_H, "quoin", bevel=0.08)
        L.transform(m, Matrix.Translation((math.cos(a) * (r - 0.2), math.sin(a) * (r - 0.2), 0))
                    @ Matrix.Rotation(a + math.pi / 2, 4, "Z"))
        o.append(m)
    # accent stones around the drum
    for k in range(14):
        a = rng.uniform(0, 2 * math.pi)
        z = rng.uniform(PL_H + 0.5, h - 1.8)
        st = bx("acc", -0.9, -0.06, z, 0.9, 0.08, z + rng.uniform(0.8, 1.1), "accent")
        L.transform(st, Matrix.Translation((math.cos(a) * r, math.sin(a) * r, 0)) @ Matrix.Rotation(a - math.pi / 2,
                                                                                                    4, "Z"))
        o.append(st)
    for a_deg, zc in ((90, 6.5), (90, 15.5), (30, 15.5), (150, 15.5)):
        a = math.radians(a_deg)
        for piece in slit(0, 0, +1, zc):
            L.transform(piece, Matrix.Translation((math.cos(a) * r, math.sin(a) * r, 0))
                        @ Matrix.Rotation(a - math.pi / 2, 4, "Z"))
            o.append(piece)
    sc.add(o)
    TL2.cyl_coll(sc, "Tower", 0, 0, r, 0, h + PAR_B + MER_H)


# ------------------------------------------------------------------ decor (mount on the wall face, origin on the face)
def piece_banner(sc):
    """Banner mount: iron rod + town-green cloth with a gold ring-and-diamond emblem. Origin: top centre on the face,
    hangs on the +y side (outer face of the wall)."""
    sc.add(TL2.banner(0.0, 0.0, "banner", w=3.0, h=7.0))
    sc.add([bx("arm", sx * 1.6 - 0.1, 0.0, -0.3, sx * 1.6 + 0.1, 0.45, 0.3, "iron") for sx in (-1, 1)])


def piece_lamp(sc):
    """Lamp bracket from the town kit (iron arm + lantern). Origin: bottom of the wall plate, lamp on the +y side."""
    g = K.piece_wall_lamp()
    sc.add(g["Lamp"])
    sc.add(g["Glow"], kind="glow")


def piece_ivy(sc, w=4.5, h=6.0):
    """Ivy patch: flat leafy clumps hugging the wall face (+y side), a few trailing strands. Origin: bottom centre."""
    rng.seed(6000)
    o = []
    for i in range(9):
        x = rng.uniform(-w / 2 + 0.6, w / 2 - 0.6)
        z = rng.uniform(0.8, h - 0.6) if i else h - 0.8
        s = rng.uniform(0.7, 1.15)
        o.append(L.blob("ivy", (x, 0.25, z), s, scale=(1.2, 0.45, 1.0), subdiv=1, rng=rng, rough=0.2,
                        t="leaf" if i % 3 else "leaf_dk"))
    for i in range(3):
        x = rng.uniform(-w / 2 + 0.6, w / 2 - 0.6)
        for j in range(3):
            o.append(L.blob("trail", (x + rng.uniform(-0.2, 0.2), 0.2, h * 0.35 - j * 0.85), 0.38,
                            scale=(1, 0.5, 1.2), subdiv=1, rng=rng, rough=0.2, t="leaf_dk"))
    sc.add(o)


def piece_berm(sc, Lw=16.0, out=9.0, top=7.0):
    """Earth bank against the OUTER face (+y) for the hill runs: grass slope from about 7 high at the wall down to the
    ground 9 out. Same pivot as a wall segment, so it goes on the same CFrame. Visual only (no collision)."""
    bm = bmesh.new()
    y0 = TH / 2 + PL_OUT
    prof = [(y0, top), (y0 + out * 0.25, top * 0.86), (y0 + out * 0.5, top * 0.58), (y0 + out * 0.75, top * 0.27),
            (y0 + out, 0.0)]
    nx = 4
    rows = []
    for i in range(nx + 1):
        x = -Lw / 2 + Lw * i / nx
        row = [bm.verts.new((x, y0 - 0.05, -1.0))]
        for j, (y, z) in enumerate(prof):
            jit = 0.0 if j in (0, len(prof) - 1) or i in (0, nx) else rng.uniform(-0.35, 0.35)
            row.append(bm.verts.new((x, y, z + jit)))
        row.append(bm.verts.new((x, y0 + out, -1.0)))
        rows.append(row)
    for i in range(nx):
        A, B = rows[i], rows[i + 1]
        for j in range(len(A) - 1):
            bm.faces.new((A[j], A[j + 1], B[j + 1], B[j]))
        bm.faces.new((A[-1], A[0], B[0], B[-1]))
    for row in (rows[0], rows[-1]):
        bm.faces.new(row)
    o = [L.obj_from_bm(bm, "berm", "grass")]
    for k in range(5):  # a few tufts and stones on the slope
        x, f = rng.uniform(-Lw / 2 + 1, Lw / 2 - 1), rng.uniform(0.2, 0.8)
        y = y0 + out * f
        z = top * (1 - f) ** 1.15
        o.append(L.blob("tuft", (x, y, z + 0.3), 0.6, scale=(1.2, 1.0, 0.6), subdiv=1, rng=rng, rough=0.2,
                        t="leaf_dk" if k % 2 else "leaf"))
    sc.add(o)


# ------------------------------------------------------------------ interior floors (thin: top 0.2 above the street)
FL_TOP = 0.2


def piece_planks(sc, w=8.0, d=8.0):
    """Plank floor tile, w along x, d along y; planks run along y with staggered butt joints over a dark base.
    Origin: centre, ground level; top at 0.2. One thin collision box."""
    rng.seed(int(w * 10 + d))
    o = [bx("base", -w / 2, -d / 2, 0.0, w / 2, d / 2, FL_TOP - 0.06, "walnut")]
    n = int(round(w / 0.8))
    pw = w / n
    for i in range(n):
        x = -w / 2 + i * pw
        cut = rng.uniform(-d / 2 + 1.5, d / 2 - 1.5)
        for ya, yb in ((-d / 2, cut - 0.03), (cut + 0.03, d / 2)):
            o.append(bx("plank", x + 0.03, ya, FL_TOP - 0.07, x + pw - 0.03, yb, FL_TOP - rng.uniform(0.0, 0.015),
                        rng.choice(("oak", "oak", "oak_lt", "stool"))))
    sc.add(o)
    sc.box("Floor", -w / 2, -d / 2, 0, w / 2, d / 2, FL_TOP)


def piece_flags(sc, w=8.0, d=8.0):
    """Stone-flag floor tile (forge hearth area): irregular flags over a dark joint bed; top at 0.2."""
    rng.seed(88)
    o = [bx("bed", -w / 2, -d / 2, 0.0, w / 2, d / 2, FL_TOP - 0.06, "plinth_dk")]
    ys = [-d / 2, -d / 2 + 2.1, -d / 2 + 4.0, -d / 2 + 6.1, d / 2]
    for j in range(len(ys) - 1):
        xs = [-w / 2]
        while xs[-1] < w / 2 - 1.6:
            xs.append(min(w / 2, xs[-1] + rng.uniform(1.4, 2.6)))
        xs[-1] = w / 2
        for i in range(len(xs) - 1):
            o.append(bx("flag", xs[i] + 0.06, ys[j] + 0.06, FL_TOP - 0.08, xs[i + 1] - 0.06, ys[j + 1] - 0.06,
                        FL_TOP - rng.uniform(0.0, 0.02), rng.choice(("sand", "sand_dk", "sand_lt", "plinth"))))
    sc.add(o)
    sc.box("Floor", -w / 2, -d / 2, 0, w / 2, d / 2, FL_TOP)


def piece_threshold(sc, w=4.0):
    """Door threshold: a plank ramp 0 -> 0.2 over 0.8, rising towards +y (into the room). No collision."""
    bm = bmesh.new()
    pts = [(-w / 2, -0.4, 0), (w / 2, -0.4, 0), (-w / 2, 0.4, 0), (w / 2, 0.4, 0), (-w / 2, 0.4, FL_TOP),
           (w / 2, 0.4, FL_TOP), (-w / 2, -0.4, 0.02), (w / 2, -0.4, 0.02)]
    vs = [bm.verts.new(p) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)
    sc.add([L.obj_from_bm(bm, "sill", "oak_lt")])


PIECES = {
    "Segment16": piece_segment(16.0),
    "Segment8": piece_segment(8.0),
    "Segment4": piece_segment(4.0),
    "Berm16": piece_berm,
    "Corner": piece_corner,
    "Bend": piece_bend,
    "EndCap": piece_endcap,
    "StepDown": piece_step,
    "Low16": piece_low,
    "TowerSquare": piece_tower_square,
    "TowerRound": piece_tower_round,
    "Banner": piece_banner,
    "LampBracket": piece_lamp,
    "Ivy": piece_ivy,
    "FloorPlank8": piece_planks,
    "FloorPlank4": lambda sc: piece_planks(sc, 4.0, 8.0),
    "StoneFlag8": piece_flags,
    "Threshold4": piece_threshold,
}


# ------------------------------------------------------------------ helpers for placing pieces in the preview
def place(sc_dst, name, x, y, rot=0.0):
    sc = TL.Scene()
    PIECES[name](sc)
    M = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    for objs, roof, kind, part in sc.groups:
        for ob in objs:
            L.transform(ob, M)
        sc_dst.groups.append((objs, roof, kind, part))
    return sc


def tris_of(painted):
    return sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in painted)


def piece_tris():
    """Build each piece alone and count its triangles (as exported)."""
    out = {}
    for name in PIECES:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(29)
        sc = TL.Scene()
        PIECES[name](sc)
        out[name] = tris_of(TL.finish(sc))
    return out


def hill(cx, cy, rx, ry, hz):
    ob = L.blob("hill", (cx, cy, -hz * 0.35), 1.0, scale=(rx, ry, hz), subdiv=3, rng=rng, rough=0.04, t="grass")
    return ob


def stretch_scene():
    """Sample stretch: North Gate in the middle (outside = +y). East: bend pier at the gate join, 2 segments, square
    tower, segment, corner, the wall turning south. West: bend pier, segment, round tower, segment, step-down, low
    wall into a hill, end cap. Decor on both faces."""
    sc = TL2.north_gate()
    sc.plan["street"] = ("S", -400)
    # east run
    xs = 36.0
    place(sc, "Bend", xs + 2.2, 0)
    x = xs + 4.4
    for _ in range(2):
        place(sc, "Segment16", x + 8, 0)
        x += 16
    place(sc, "TowerSquare", x + 4.5 - 1.0, 0)
    x += 9 - 2.0
    place(sc, "Segment16", x + 8, 0)
    x += 16
    place(sc, "Corner", x + 2.5, 0)
    cx = x + 2.5
    place(sc, "Segment16", cx, -2.5 - 8, -90)
    place(sc, "Segment16", cx, -2.5 - 24, -90)
    place(sc, "Berm16", cx, -2.5 - 24, -90)
    # west run
    x = -xs
    place(sc, "Bend", x - 2.2, 0)
    x -= 4.4
    place(sc, "Segment16", x - 8, 0)
    x -= 16
    place(sc, "TowerRound", x - 4.6 + 1.0, 0)
    x -= 9.2 - 2.0
    place(sc, "Segment16", x - 8, 0)
    x -= 16
    place(sc, "StepDown", x - 4, 0, 180)
    x -= 8
    place(sc, "Low16", x - 8, 0)
    x -= 16
    place(sc, "EndCap", x - 1.25, 0, 180)
    sc.add([hill(x - 10, 0, 18, 16, 11), hill(x + 6, -10, 12, 8, 5)])
    # decor: banners on the outer face near the gate, ivy, lamps on the town side
    for bxp in (36 + 4.4 + 8, -36 - 4.4 - 8):
        b = TL.Scene()
        piece_banner(b)
        for objs, roof, kind, part in b.groups:
            T(objs, 0, (bxp, TH / 2 + 0.25, 11.0))
            sc.groups.append((objs, roof, kind, part))
    for ix, iy, rot in ((36 + 4.4 + 16 + 11, TH / 2 + 0.12, 0), (-36 - 4.4 - 16 - 7.2 - 6, TH / 2 + 0.12, 0),
                        (cx + TH / 2 + 0.12, -2.5 - 12, -90)):
        b = TL.Scene()
        piece_ivy(b)
        for objs, roof, kind, part in b.groups:
            T(objs, rot, (ix, iy, PL_H))
            sc.groups.append((objs, roof, kind, part))
    for lx in (36 + 4.4 + 8, 36 + 4.4 + 24, -36 - 4.4 - 8):
        b = TL.Scene()
        piece_lamp(b)
        for objs, roof, kind, part in b.groups:
            T(objs, 180, (lx, -TH / 2 - PL_OUT * 0 - 0.02, 6.5))
            sc.groups.append((objs, roof, kind, part))
    sc.add([bx("road", -9, -40, 0.0, 9, 40, 0.08, "plinth")])
    return sc


def lineup_scene():
    sc = TL.Scene()
    sc.plan["street"] = ("S", -400)
    widths = [("Segment16", 16), ("Segment8", 8), ("Segment4", 4), ("Corner", 5), ("Bend", 4.4), ("EndCap", 4.5),
              ("StepDown", 8), ("Low16", 16), ("TowerSquare", 9), ("TowerRound", 9.2)]
    x = 0.0
    for name, w in widths:
        place(sc, name, 40 - (x + w / 2), 0)
        x += w + 3.0
    LINEUP_X[:] = [40 - v for v in _centres(widths)]
    place(sc, "Berm16", 40 - (0 + 8), 0)
    for name, x, z in (("Banner", 132, 12.5), ("LampBracket", 139, 4.0), ("Ivy", 145, 1.0)):
        b = TL.Scene()
        PIECES[name](b)
        sc.add([bx("board", 40 - x - 2.8, -0.6, 0, 40 - x + 2.8, 0.0, 13.5, "stone")])
        for objs, roof, kind, part in b.groups:
            T(objs, 0, (40 - x, 0.0, z))
            sc.groups.append((objs, roof, kind, part))
    return sc


LINEUP_X = []


def _centres(widths):
    out, x = [], 0.0
    for _, w in widths:
        out.append(x + w / 2)
        x += w + 3.0
    return out


def floors_scene():
    """A sample room 24 x 12 (cut-away walls): plank tiles, a stone-flag hearth corner, a door threshold."""
    sc = TL.Scene()
    sc.plan["street"] = ("S", -400)
    for x in (-8, 0):
        place(sc, "FloorPlank8", x, -2)
        place(sc, "FloorPlank4", x, 4, 90)
    place(sc, "StoneFlag8", 8, -2)
    place(sc, "FloorPlank4", 8, 4, 90)
    place(sc, "Threshold4", -2, -6.4)
    walls = [bx("wb", -12.6, 6, 0, 12.6, 6.6, 7, "stone"), bx("wl", -12.6, -6.6, 0, -12, 6, 7, "stone"),
             bx("wr", 12, -6.6, 0, 12.6, 6, 7, "stone"), bx("wf1", -12.6, -6.6, 0, -4, -6, 1.2, "stone"),
             bx("wf2", 0, -6.6, 0, 12.6, -6, 1.2, "stone"),
             bx("hearth", 8.5, 2.6, 0.2, 11.9, 5.9, 1.4, "plinth", bevel=0.1),
             bx("hood", 8.8, 4.2, 1.4, 11.9, 5.9, 6.8, "sand_dk", bevel=0.1)]
    sc.add(walls)
    sc.add([bx("coals", 9.2, 3.0, 1.4, 11.4, 4.0, 1.6, "ember")], kind="glow")
    sc.markers += [("npc", "npc", -6, 2), ("npc", "player", -2, -9)]
    return sc


def tiles_scene():
    """The four floor pieces side by side, close up."""
    sc = TL.Scene()
    sc.plan["street"] = ("S", -400)
    place(sc, "FloorPlank8", -10, 0)
    place(sc, "FloorPlank4", -2, 0)
    place(sc, "StoneFlag8", 6, 0)
    place(sc, "Threshold4", 14, -2)
    return sc


def add_grass_colour():
    P["grass"] = K.L.C(108, 140, 72)


VIEWS = {
    "stretch": [("wide", (-10, 205, 92), (-10, 0, 4)), ("gate-join", (62, 40, 16), (40, 0, 9)),
                ("tower-corner", (124, 52, 22), (96, -8, 10)), ("hill-end", (-112, 46, 18), (-96, 0, 5)),
                ("inside", (20, -46, 40), (44, 0, 10))],
    "lineup": [("front", (-33, 165, 36), (-33, 0, 8))],
    "floors": [("room", (-4, -30, 20), (1, 0, 0)), ("room-low", (-14, -16, 6), (2, 2, 0))],
    "tiles": [("close", (1.5, -24, 17), (1.5, 0, -1))],
}


def render():
    add_grass_colour()
    info = {"pieces": piece_tris()}
    for name, build in (("stretch", stretch_scene), ("lineup", lineup_scene), ("floors", floors_scene), ("tiles", tiles_scene)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(23)
        rng.seed(23)
        sc = build()
        painted = TL.finish(sc)
        info[name + "_tris"] = tris_of(painted)
        cam = TL.stage(sc, painted)
        for ob in list(bpy.data.objects):  # drop the stage's street strip (shows as a line on the horizon)
            if ob.type == "MESH" and tuple(round(v) for v in ob.scale) == (300, 18, 1):
                bpy.data.objects.remove(ob, do_unlink=True)
        bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1600, 900
        for vname, loc, look in VIEWS[name]:
            TL.shoot(cam, loc, look, os.path.join(OUT, "%s-%s.png" % (name, vname)))
        if name == "lineup":  # where each piece lands in the image, for the sheet labels
            from bpy_extras.object_utils import world_to_camera_view
            bpy.context.view_layer.update()
            info["lineup_u"] = [round(world_to_camera_view(bpy.context.scene, cam, Vector((x, 0, 0))).x, 4)
                                for x in LINEUP_X + [40 - 132, 40 - 139, 40 - 145]]
    info["lineup_x"] = LINEUP_X
    json.dump(info, open(os.path.join(OUT, "walls.json"), "w"), indent=1)
    print("INFO", json.dumps(info))


# ------------------------------------------------------------------ export
def export_piece(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(29)
    sc = TL.Scene()
    PIECES[name](sc)
    painted = TL.finish(sc)
    groups = {}
    for ob, kind, part in painted:
        key = "Glow" if kind == "glow" else ("Roof" if ob.data.materials and ob.data.materials[0].name.startswith(
            "tag_roof") else "Stone")
        groups.setdefault(key, []).append(ob)
    final = []
    for key, objs in groups.items():
        ob = L.join(objs, key) if len(objs) > 1 else objs[0]
        ob.name = ob.data.name = key
        final.append(ob)
    path = os.path.join(out_dir, "Wall_%s.glb" % name)
    L.export(final, path, name)
    parts = {}
    for ob in final:
        mn, mx = L.bbox([ob])
        parts[ob.name] = {"tris": len(ob.data.polygons), "centre": TL.rbx((mn + mx) / 2),
                          "size": [round(mx.x - mn.x, 3), round(mx.z - mn.z, 3), round(mx.y - mn.y, 3)]}
    mn, mx = L.bbox(final)
    coll = [{"name": nm, "pos": TL.rbx(c), "right": TL.rbx(ux), "up": TL.rbx(uz),
             "size": [round(sx, 3), round(sz, 3), round(sy, 3)]} for nm, c, (ux, uy, uz), (sx, sy, sz) in sc.coll]
    man = {"model": "Wall_" + name, "file": os.path.basename(path),
           "pivot": "ground level, wall centre line, middle of the piece; outside = -Z (LookVector)",
           "bbox_min": [round(mn.x, 3), round(mn.z, 3), round(-mx.y, 3)],
           "bbox_max": [round(mx.x, 3), round(mx.z, 3), round(-mn.y, 3)],
           "tris": sum(p["tris"] for p in parts.values()), "parts": parts, "collision": coll}
    json.dump(man, open(os.path.join(out_dir, "Wall_%s.json" % name), "w"), indent=1)
    print("EXPORT", name, man["tris"], "collision", len(coll))


if __name__ == "__main__":
    if EXPORT:
        add_grass_colour()
        os.makedirs(EXPORT, exist_ok=True)
        floors = ("FloorPlank8", "FloorPlank4", "StoneFlag8", "Threshold4")
        names = args[1:] or [n for n in PIECES if n not in floors]  # floors only when named
        for n in names:
            export_piece(n, EXPORT)
    else:
        render()
