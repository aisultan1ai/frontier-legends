"""Greenhaven landmarks, batch 2 (preview renders): General Store + market stalls, rune-obelisk Waystone, town gates
(North Gate, Meadow Gate, wall segment + tower), School quarter (4 halls).

    blender --background --factory-startup --python tools/blender/town_landmarks2.py -- <out_dir> [name ...]

Reuses the batch-1 builders in town_landmarks.py (same palette, painter and owner rules: timber only vertical /
horizontal / single curved braces; windows arched, round or square with one mullion; no X, no crosses, no spires, no
religious symbols; runes are rings, diamonds, chevrons and spirals). Coordinates follow H's FOOTPRINTS.md: each item
has a world anchor (X0, Z0); Blender local x = X - X0, y = -(Z - Z0), z = height above the ground.

Writes <out_dir>/<name>-<view>.png and merges plan data into <out_dir>/plans2.json.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_landmarks as TL  # noqa: E402  (library import; its own main() does not run)
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

K, L = TL.K, TL.L
bx, cyl, face_prism, side_prism, curved, T = TL.bx, TL.cyl, TL.face_prism, TL.side_prism, TL.curved, TL.T
rng = K.rng
P = K.PAL
P.update({"rune": K.hexc("6FE3FF"), "crimson": K.L.C(150, 44, 44), "crimson_dk": K.L.C(112, 32, 34),
          "azure": K.L.C(48, 92, 160), "violet": K.L.C(92, 62, 132), "violet_glow": K.L.C(190, 140, 255),
          "dusk": K.L.C(84, 80, 102), "fruit_g": K.L.C(140, 180, 60), "steel": K.L.C(150, 156, 164),
          "teal_roof": K.hexc("3E6E7A"), "night_roof": K.hexc("3A3F52")})

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = None
if "--export" in args:  # export GLBs + manifests (models/town/landmarks) instead of rendering
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
OUT = os.path.abspath(args[0] if args else "concepts/25-town/landmarks2")
WHICH = args[1:]
os.makedirs(OUT, exist_ok=True)


def new_scene(anchor, street, envelope):
    sc = TL.Scene()
    sc.plan.update(anchor=anchor, street=street, envelope=envelope)
    return sc


def crenel(sc, rect, z, t=0.9, h=1.9, mw=1.5, gap=1.2, base=1.1):
    """Parapet + merlons around a rectangle's outer edge (battlements; plain blocks, no symbols)."""
    x0, y0, x1, y1 = rect
    objs = []
    for side in ("N", "S", "E", "W"):
        rot, o, Lw = TL.side_frame(rect, side, inset=t if side in ("E", "W") else 0.0)
        seg = [bx("parapet", 0, -t, z, Lw, 0.25, z + base, "stone", bevel=0.06)]
        n = max(1, int((Lw + gap) // (mw + gap)))
        pitch = Lw / n
        for i in range(n):
            u = (i + 0.5) * pitch
            seg.append(bx("merlon", u - mw / 2, -t, z + base, u + mw / 2, 0.25, z + base + h, "quoin", bevel=0.08))
        objs += T(seg, rot, (o[0], o[1], 0))
    sc.add(objs)


def plaque(u, cz, w=4.4, h=4.4):
    """Recessed stone frame over a door where H mounts the school crest / CrestPlaque (canonical wall plane)."""
    o = [bx("pframe", u - w / 2 - 0.45, -0.1, cz - h / 2 - 0.45, u + w / 2 + 0.45, 0.35, cz + h / 2 + 0.45, "sand_lt",
            bevel=0.1)]
    o.append(bx("ppanel", u - w / 2, 0.3, cz - h / 2, u + w / 2, 0.38, cz + h / 2, "plinth"))
    return o


def dome(c, r, z0, segs=20, t="roof", hz=1.0):
    prof = [(r * math.cos(a), hz * r * math.sin(a)) for a in [i * math.pi / 2 / 8 for i in range(9)]]
    prof[-1] = (0.0, hz * r)
    ob = L.lathe("dome", prof, segs, t=t)
    T([ob], 0, (c[0], c[1], z0))
    return ob


def spiral_poly(cx, cz, r0, r1, turns, thick, n=40):
    pts = []
    for i in range(n + 1):
        f = i / n
        a = f * turns * 2 * math.pi
        r = r0 + (r1 - r0) * f
        pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    left, right = [], []
    for i, p in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, n)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nrm = Vector((-d.y, d.x))
        left.append((p[0] + nrm.x * thick / 2, p[1] + nrm.y * thick / 2))
        right.append((p[0] - nrm.x * thick / 2, p[1] - nrm.y * thick / 2))
    return left + list(reversed(right))


def glyph(kind, cx, cz, y0, y1, s=1.0, tag="rune"):
    """Rune glyph in the x-z plane, extruded y0..y1: ring, diamond, chevron (pointing down) or spiral."""
    if kind == "ring":
        return [L.annulus("g_ring", 0.5 * s, 0.78 * s, (cx, 0, cz), K.X, K.Z, K.Y, y0, y1, segs=20, t=tag)]
    if kind == "diamond":
        outer = [(cx, cz - 0.95 * s), (cx + 0.62 * s, cz), (cx, cz + 0.95 * s), (cx - 0.62 * s, cz)]
        return [face_prism("g_dia", outer, y0, y1, tag)]
    if kind == "chevron":
        p = [(cx - 0.9 * s, cz + 0.55 * s), (cx, cz - 0.35 * s), (cx + 0.9 * s, cz + 0.55 * s),
             (cx + 0.9 * s, cz + 0.95 * s), (cx, cz + 0.05 * s), (cx - 0.9 * s, cz + 0.95 * s)]
        return [face_prism("g_chev", p, y0, y1, tag)]
    return [face_prism("g_spiral", spiral_poly(cx, cz, 0.08 * s, 0.9 * s, 2.3, 0.15 * s, n=64), y0, y1, tag)]


def banner(u, ztop, col="banner", w=3.0, h=7.5, emblem="ring"):
    """Wall banner in the canonical wall plane (cloth with a chevron bottom, gold emblem)."""
    o = [bx("rod", u - w / 2 - 0.3, 0.05, ztop - 0.15, u + w / 2 + 0.3, 0.3, ztop + 0.15, "iron")]
    o.append(face_prism("cloth", [(u - w / 2, ztop), (u + w / 2, ztop), (u + w / 2, ztop - h + 1.2), (u, ztop - h),
                                  (u - w / 2, ztop - h + 1.2)], 0.1, 0.25, col))
    ec = ztop - h * 0.42
    if emblem == "target":
        for r0, r1, tg in ((0.0, 0.35, "gold"), (0.6, 0.85, "gold"), (1.1, 1.3, "gold")):
            if r0 == 0.0:
                o.append(cyl("bull", (u, 0.3, ec), r1, 0.12, tg, segs=14, axis="Y"))
            else:
                o.append(L.annulus("tr", r0, r1, (u, 0.25, ec), K.X, K.Z, K.Y, 0.0, 0.1, segs=20, t=tg))
    elif emblem == "shield":
        o.append(cyl("sh", (u, 0.25, ec), 1.1, 0.12, "steel", segs=16, axis="Y"))
        o.append(L.annulus("shr", 0.95, 1.2, (u, 0.3, ec), K.X, K.Z, K.Y, 0.0, 0.1, segs=16, t="gold"))
        o.append(cyl("boss", (u, 0.35, ec), 0.35, 0.15, "gold", segs=10, axis="Y"))
    else:
        o.append(L.annulus("er", 0.75, 1.05, (u, 0.25, ec), K.X, K.Z, K.Y, 0.0, 0.08, segs=20, t="gold"))
        o.append(face_prism("ed", [(u, ec - 0.6), (u + 0.4, ec), (u, ec + 0.6), (u - 0.4, ec)], 0.25, 0.36, "gold"))
    return o


def on_side(sc, rect, side, objs, inset=0.0, z=0.0, kind="solid", part=None):
    rot, o, Lw = TL.side_frame(rect, side, inset)
    sc.add(T(objs, rot, (o[0], o[1], z)), kind=kind, part=part)


def tag_since(sc, i0, part):
    """Give every group added since index i0 the named part (for builders that call sc.add themselves)."""
    sc.groups[i0:] = [(o, r, k, part) for o, r, k, _ in sc.groups[i0:]]


def cyl_coll(sc, name, cx, cy, r, z0, z1):
    """Vertical cylinder collider: Roblox cylinders run along the part's X axis, so X is pointed up.
    The name ends in 'Cyl' so the Studio setup sets Shape = Cylinder."""
    sc.coll.append((name + "Cyl", Vector((cx, cy, (z0 + z1) / 2)),
                    (Vector((0, 0, 1)), Vector((1, 0, 0)), Vector((0, 1, 0))), (z1 - z0, 2 * r, 2 * r)))


def hall_coll(sc, rect, t, h, door=None, prefix="Wall"):
    """Four wall boxes of a rect (outer faces on the rect), with a door gap (side, centre, width, top) left open."""
    x0, y0, x1, y1 = rect
    walls = {"N": (x0, y1 - t, x1, y1), "S": (x0, y0, x1, y0 + t), "E": (x1 - t, y0, x1, y1),
             "W": (x0, y0, x0 + t, y1)}
    for side, (a0, b0, a1, b1) in walls.items():
        if not door or door[0] != side:
            sc.box(prefix + side, a0, b0, 0, a1, b1, h)
            continue
        _, c, w, top = door
        if side in ("N", "S"):
            sc.box(prefix + side + "_W", a0, b0, 0, c - w / 2, b1, h)
            sc.box(prefix + side + "_E", c + w / 2, b0, 0, a1, b1, h)
            sc.box(prefix + side + "_Lintel", c - w / 2, b0, top, c + w / 2, b1, h)
        else:
            sc.box(prefix + side + "_S", a0, b0, 0, a1, c - w / 2, h)
            sc.box(prefix + side + "_N", a0, c + w / 2, 0, a1, b1, h)
            sc.box(prefix + side + "_Lintel", a0, c - w / 2, top, a1, c + w / 2, h)


# ====================================================================== General Store + market stalls
def coin_sack_board(cx, y, ztop):
    """Hanging board in the x-z plane: a burlap sack with three gold coins (shop sign)."""
    o = [bx("board", cx - 2.1, y - 0.14, ztop - 3.0, cx + 2.1, y + 0.14, ztop, "walnut", bevel=0.08),
         bx("rim", cx - 2.2, y - 0.18, ztop - 0.25, cx + 2.2, y + 0.18, ztop + 0.05, "iron")]
    for sy in (-1, 1):
        yy = y + sy * 0.2
        o.append(L.blob("sack", (cx - 0.55, yy, ztop - 1.75), 0.75, scale=(1.0, 0.35, 1.05), subdiv=1, rng=rng,
                        rough=0.06, t="burlap"))
        for dx, dz in ((0.75, -2.3), (1.3, -2.0), (1.0, -1.45)):
            o.append(cyl("coin", (cx + dx, yy - 0.05 * sy, ztop + dz), 0.36, 0.1, "gold", segs=12, axis="Y"))
    return o


def produce_pile(cx, cy, z, w, d, tag, n=7, r=0.32):
    o = []
    for i in range(n):
        o.append(L.blob("fruit", (cx + rng.uniform(-w / 2, w / 2), cy + rng.uniform(-d / 2, d / 2), z + r * 0.8), r,
                        subdiv=1, rng=rng, rough=0.08, t=tag))
    return o


def crate_open(cx, cy, z, tag, rot=0.0):
    o = [bx("tray", -0.9, -0.6, 0, 0.9, 0.6, 0.6, "plank", bevel=0.04)]
    o += produce_pile(0, 0, 0.45, 1.4, 0.8, tag, n=6, r=0.3)
    return T(o, rot, (cx, cy, z))


def store():
    """General Store. Anchor (-168, 205). Envelope x -182..-154, z 192..214 -> local x -14..14, y -9..13.
    Open to the south (street, -y); back wall at y 7 (z 198); counter along y -2.5 (z 207.5)."""
    sc = new_scene((-168, 205), ("S", -9), (-14, -9, 14, 13))
    sc.plan["rects"] += [("Store hall (open south)", (-12, -5, 12, 8.2))]
    # floor + back wall + low side walls
    sc.add([bx("floor", -12.4, -5.4, 0, 12.4, 8.2, 0.35, "plinth", bevel=0.08)])
    back = (-12, 7, 12, 8.2)
    objs, glass = TL.stone_wall(24, 10.0, 1.2, [{"u": 12, "kind": "round", "w": 2.6, "cz": 7.6}])
    sc.add(T(objs, 0, (-12, 8.2, 0)))
    sc.add(T(glass, 0, (-12, 8.2, 0)), kind="glass")
    for x0_ in (-12, 10.8):
        sc.add([bx("sidewall", x0_, -1.0, 0, x0_ + 1.2, 7.0, 4.2, "stone"),
                bx("sidecap", x0_ - 0.15, -1.15, 4.2, x0_ + 1.35, 7.0, 4.6, "plinth", bevel=0.06)])
    sc.add(TL.quoins(-12, 8.2, 10.0, 0, -1, 1) + TL.quoins(12, 8.2, 10.0, 0, 1, 1))
    PLATE = 10.0
    fr = []
    for x in (-11.4, -4.2, 4.2, 11.4):
        fr.append(bx("post", x - 0.6, -5.0, 0.35, x + 0.6, -3.8, PLATE - 1.2, "beam", bevel=0.1))
        fr.append(bx("pad", x - 0.85, -5.25, 0, x + 0.85, -3.55, 0.7, "plinth", bevel=0.08))
    for x in (-11.4, 11.4):
        fr.append(bx("spost", x - 0.6, -1.6, 4.6, x + 0.6, -0.4, PLATE - 1.2, "beam", bevel=0.1))
    fr += [bx("frontbeam", -12.3, -5.1, PLATE - 1.2, 12.3, -3.7, PLATE, "beam", bevel=0.1),
           bx("sideW", -12.3, -5.1, PLATE - 1.2, -10.9, 8.2, PLATE, "beam", bevel=0.1),
           bx("sideE", 10.9, -5.1, PLATE - 1.2, 12.3, 8.2, PLATE, "beam", bevel=0.1)]
    for x, d in ((-10.8, 1), (-4.8, -1), (-3.6, 1), (3.6, -1), (4.8, 1), (10.8, -1)):
        poly = curved((x, PLATE - 1.2 - 1.9), (x + d * 1.9, PLATE - 1.2), (x, PLATE - 1.2), 0.45)
        fr.append(face_prism("brace", poly, -5.0, -3.8, "beam"))
    sc.add(fr)
    rect = (-12.3, -5.1, 12.3, 8.2)
    rise = TL.gable_roof(sc, rect, "y", math.radians(45), PLATE, P["terra"], eave=1.4, over=(2.6, 1.2))
    span = rect[2] - rect[0]
    g, gg = TL.gable_infill(span, rise, collar_frac=0.3, win_r=1.0, studs=False)
    bpy.data.objects.remove(g.pop(), do_unlink=True)
    T(g + gg, 180, (0, rect[1], PLATE))
    sc.add(g)
    sc.add(gg, kind="glass")
    # striped awning in front of the posts (high enough over the customer strip)
    aw = []
    for i in range(12):
        x0_ = -12.0 + i * 2.0
        tg = "cloth" if i % 2 == 0 else "rust"
        aw.append(L.prism("aw", [(-5.0, 8.9), (-8.2, 7.4), (-8.2, 7.6), (-5.0, 9.1)], (0, 0, 0), K.Y, K.Z, K.X,
                          x0_, x0_ + 2.0, t=tg))
        aw.append(L.prism("aw_v", [(-8.2, 7.6), (-8.25, 7.6), (-8.25, 6.7), (-8.2, 6.7)], (0, 0, 0), K.Y, K.Z, K.X,
                          x0_, x0_ + 2.0, t=tg))
    sc.add(aw)
    # counter (decorative) + Ledger (gameplay part: tag Shop, ShopId=general goes on it)
    sc.add([bx("counter", -7, -3.3, 0.35, 7, -1.7, 3.6, "planks_h", bevel=0.05),
            bx("ctop", -7.2, -3.45, 3.6, 7.2, -1.55, 4.0, "walnut", bevel=0.05),
            bx("cfoot", -7.1, -3.4, 0.35, 7.1, -1.6, 0.8, "beam")], part="Counter")
    led = [bx("stand", -6.5, -2.9, 4.0, -5.3, -2.1, 4.25, "beam"),
           face_prism("pageL", [(-6.6, 4.25), (-5.9, 4.35), (-5.9, 4.45), (-6.6, 4.4)], -2.95, -2.05, "cloth"),
           face_prism("pageR", [(-5.9, 4.35), (-5.2, 4.25), (-5.2, 4.4), (-5.9, 4.45)], -2.95, -2.05, "cloth"),
           bx("cover", -6.7, -3.0, 4.2, -5.1, -2.0, 4.27, "rust")]
    sc.add(led, part="Ledger")
    sc.add(produce_pile(2.0, -2.5, 4.0, 2.2, 0.9, "fl_red", n=6, r=0.3) +
           produce_pile(4.6, -2.5, 4.0, 2.0, 0.9, "fl_yellow", n=5, r=0.3))
    # shelves with goods on the back wall
    sh = []
    for z in (2.6, 5.0, 7.4):
        sh.append(bx("shelf", -10.4, 5.6, z, 10.4, 7.0, z + 0.25, "oak", bevel=0.04))
        x = -10.0
        while x < 9.6:
            k = rng.random()
            if k < 0.4:
                sh.append(cyl("jar", (x + 0.4, 6.3, z + 0.25), 0.42, 1.0, "pot", segs=10, r2=0.3))
                x += 1.0
            elif k < 0.7:
                sh.append(cyl("bolt", (x, 6.3, z + 0.7), 0.42, 1.6, rng.choice(("cloth", "teal", "rust")), segs=10,
                              axis="X"))
                x += 1.8
            else:
                sh.append(bx("box", x, 5.8, z + 0.25, x + 1.2, 6.8, z + 1.2, "plank", bevel=0.04))
                x += 1.4
    for x in (-10.4, 10.0):
        sh.append(bx("upright", x, 5.6, 0.35, x + 0.4, 7.0, 8.0, "beam"))
    sc.add(sh)
    # sign under the front gable apex + stock around the stall
    br = [bx("arm", -0.2, -6.4, 15.2, 0.2, -5.0, 15.6, "iron")]
    for xx in (-1.6, 1.6):
        br.append(bx("chain", xx - 0.05, -6.05, 14.3, xx + 0.05, -5.95, 15.2, "iron"))
    sc.add(br + coin_sack_board(0.0, -6.0, 14.3))
    TL.kit(sc, "Barrel", -13.0, -2.0, 0, 15)
    TL.kit(sc, "Barrel", -13.2, 1.2, 0, 0)
    TL.kit(sc, "Crate", -13.0, 4.6, 0, 8)
    TL.kit(sc, "Sacks", 13.0, 2.0, 0, 90)
    TL.kit(sc, "Crate", 13.1, 5.4, 0, -10)
    sc.add(crate_open(-12.9, -4.2, 0, "fl_red", 85) + crate_open(12.9, -4.2, 0, "fruit_g", -95))  # z 211-216 kept clear
    sc.plan["doors"].append(("open front", (-12, -5), (12, -5)))
    sc.plan["npcs"].append(("Lina", 7.8, -0.2))
    sc.plan["tags"].append(("Ledger [Shop]", -5.9, -2.5))
    TL.figure(sc, 7.8, -0.2, "Lina")
    sc.markers.append(("tag", "Ledger", -5.9, -2.5))
    # collision (H spec): back + side walls, front posts, floor plinth, counter, shelves, stock, roof slabs
    sc.box("BackWall", -12, 7, 0, 12, 8.2, PLATE)
    sc.box("SideW", -12, -1, 0, -10.8, 7, 4.6)
    sc.box("SideE", 10.8, -1, 0, 12, 7, 4.6)
    for i, x in enumerate((-11.4, -4.2, 4.2, 11.4)):
        sc.box("Post%d" % (i + 1), x - 0.6, -5.0, 0, x + 0.6, -3.8, PLATE)
    sc.box("Floor", -12.4, -5.4, 0, 12.4, 8.2, 0.35)
    sc.box("Counter", -7.2, -3.45, 0, 7.2, -1.55, 4.0)
    sc.box("Shelves", -10.4, 5.6, 0, 10.4, 7.0, 8.0)
    sc.box("StockW", -14.2, -3.2, 0, -12.0, 5.6, 3.0)
    sc.box("StockE", 12.0, 0.8, 0, 14.2, 6.4, 2.6)
    sc.roof_slabs("Roof", rect, "y", math.radians(45), PLATE, 1.4, (2.6, 1.2))
    sc.spots = {"Lina (npc_merchant_lina)": (7.8, -0.2, 0.35),
                "Ledger top (tag Shop, ShopId=general)": (-5.9, -2.5, 4.27),
                "Counter top": (0.0, -2.5, 4.0)}
    return sc


def stall(cx, cy, variant):
    """Market stall, 6 x 4, front to -y. A: striped cloth canopy; B: timber lean-to with terracotta roof."""
    o, roofs = [], []
    for x in (-2.8, 2.8):
        for y, h in ((-1.8, 7.0 if variant == "A" else 6.2), (1.8, 7.0 if variant == "A" else 8.0)):
            o.append(bx("post", x - 0.3, y - 0.3, 0, x + 0.3, y + 0.3, h, "beam", bevel=0.06))
    o += [bx("counter", -3.0, -2.3, 0, 3.0, -1.4, 3.2, "planks_h", bevel=0.05),
          bx("ctop", -3.2, -2.5, 3.2, 3.2, -1.2, 3.5, "oak", bevel=0.04),
          bx("back", -3.0, 1.6, 0.5, 3.0, 1.9, 3.2, "plank")]
    if variant == "A":
        for i in range(6):
            x0_ = -3.4 + i * 6.8 / 6
            tg = "cloth" if i % 2 == 0 else "teal"
            for sgn in (-1, 1):
                poly = [(0.0, 8.0), (sgn * 2.8, 6.6), (sgn * 2.8, 6.78), (0.0, 8.18)]
                if sgn < 0:
                    poly = list(reversed(poly))
                o.append(L.prism("can", poly, (0, 0, 0), K.Y, K.Z, K.X, x0_, x0_ + 6.8 / 6, t=tg))
        o.append(bx("ridge", -3.5, -0.1, 7.9, 3.5, 0.1, 8.3, "beam"))
        o += produce_pile(-1.5, -1.85, 3.5, 2.0, 0.8, "fl_red", n=6, r=0.3)
        o += produce_pile(0.6, -1.85, 3.5, 1.4, 0.8, "fruit_g", n=4, r=0.3)
        o += produce_pile(2.2, -1.85, 3.5, 1.0, 0.8, "fl_yellow", n=3, r=0.3)
    else:
        rf = L.prism("lean", [(-2.6, 6.2), (2.4, 8.0), (2.4, 8.5), (-2.6, 6.7)], (0, 0, 0), K.Y, K.Z, K.X, -3.6, 3.6,
                     t="roof")
        TL.band([rf], 5.5, 9.0, 0.9)
        roofs.append(rf)
        for x in (-1.8, 0.0, 1.8):
            o.append(cyl("pot", (x, -1.85, 3.5), 0.45, 1.0, "pot", segs=10, r2=0.32))
        o.append(cyl("bolt", (-2.4, 1.2, 4.2), 0.42, 1.8, "rust", segs=10, axis="X"))
        o.append(cyl("bolt", (0.0, 1.2, 4.2), 0.42, 1.8, "teal", segs=10, axis="X"))
        o.append(bx("shelf", -3.0, 1.0, 3.7, 3.0, 1.6, 3.9, "oak"))
    return T(o, 0, (cx, cy, 0)), T(roofs, 0, (cx, cy, 0))


def stall_kit(variant):
    """One market stall as a kit piece: origin = stall centre on the ground, front (counter) = Roblox +Z."""
    sc = new_scene((0, 0), ("S", -4), (-3.6, -2.6, 3.6, 2.2))
    o, r = stall(0, 0, variant)
    sc.add(o)
    if r:
        sc.add(r, roof=P["terra"])
    sc.box("Counter", -3.2, -2.5, 0, 3.2, -1.2, 3.5)
    sc.box("Back", -3.0, 1.6, 0, 3.0, 1.9, 3.2)
    for x in (-2.8, 2.8):
        for y in (-1.8, 1.8):
            sc.box("Post%s%s" % ("W" if x < 0 else "E", "S" if y < 0 else "N"), x - 0.3, y - 0.3, 0, x + 0.3, y + 0.3,
                   3.2)
    sc.spots = {"Vendor spot (behind the counter)": (0.0, 0.2, 0.0), "Counter top": (0.0, -1.85, 3.5)}
    return sc


def stalls():
    sc = new_scene((-168, 154), ("S", -6), (-20, -14, 20, 14))
    for i, (x, v) in enumerate(((-10, "A"), (0, "B"), (10, "A"))):
        o, r = stall(x, 0, v)
        sc.add(o)
        if r:
            sc.add(r, roof=P["terra"])
    TL.kit(sc, "Cart", 16, 3, 0, -80)
    TL.kit(sc, "Barrel", -16, 1, 0, 0)
    TL.kit(sc, "Crate", -16, 4, 0, 10)
    sc.plan["rects"] += [("Stall A", (-13, -2, -7, 2)), ("Stall B", (-3, -2, 3, 2)), ("Stall A", (7, -2, 13, 2))]
    return sc


# ====================================================================== Waystone obelisk
def waystone():
    """Plaza centre anchor (-230, 230). 3-step round plinth (dia 17, steps 1.0), base block 6.5 x 4 x 6.5 (the part
    H tags Waystone / ws_town), tapering obelisk with glowing runes, gold collar bands, floating ring and crystal."""
    sc = new_scene((-230, 230), ("S", -26), (-9, -9, 9, 9))
    st = []
    for i, (r, z) in enumerate(((8.5, 0.0), (7.0, 1.0), (5.5, 2.0))):
        st.append(cyl("step", (0, 0, z), r, 1.0, "plinth" if i == 0 else "stone", segs=32))
        st.append(cyl("lip", (0, 0, z + 0.85), r + 0.12, 0.15, "sand_lt", segs=32))
    sc.add(st)
    studs = []
    for k in range(8):  # rune studs on the top step
        a = k * math.pi / 4 + math.pi / 8
        studs.append(cyl("stud", (4.7 * math.cos(a), 4.7 * math.sin(a), 3.0), 0.32, 0.12, "rune", segs=8))
    sc.add(studs, kind="glow")
    base = [bx("base", -3.25, -3.25, 3.0, 3.25, 3.25, 7.0, "plinth", bevel=0.15),
            bx("basecap", -3.5, -3.5, 6.6, 3.5, 3.5, 7.0, "sand_lt", bevel=0.08)]
    sc.add(base, part="WaystoneBase")
    # shaft: square frustum
    z0, z1, w0, w1 = 7.0, 34.0, 4.4, 2.8
    bm = bmesh.new()
    vs = [bm.verts.new((sx * w0 / 2, sy * w0 / 2, z0)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    vs += [bm.verts.new((sx * w1 / 2, sy * w1 / 2, z1)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bmesh.ops.convex_hull(bm, input=vs)
    shaft = L.obj_from_bm(bm, "shaft", "stone")
    K.bevel_ob(shaft, 0.12)
    bm = bmesh.new()
    vs = [bm.verts.new((sx * (w1 / 2 + 0.2), sy * (w1 / 2 + 0.2), z1)) for sx, sy in ((-1, -1), (1, -1), (1, 1),
                                                                                         (-1, 1))]
    vs.append(bm.verts.new((0, 0, z1 + 3.2)))
    bmesh.ops.convex_hull(bm, input=vs)
    cap = L.obj_from_bm(bm, "cap", "sand_lt")
    shaft_objs = [shaft, cap]

    def hw(z):
        return (w0 + (w1 - w0) * (z - z0) / (z1 - z0)) / 2
    for zc in (11.0, 25.0):
        h = hw(zc) + 0.22
        shaft_objs.append(bx("collar", -h, -h, zc - 0.45, h, h, zc + 0.45, "gold", bevel=0.06))
    sc.add(shaft_objs)
    runes = []
    seq = ["ring", "diamond", "chevron", "spiral"]
    zs = [8.6, 13.4, 16.0, 18.6, 21.2, 27.4, 30.0, 32.4]
    for face in range(4):
        g = []
        for i, zc in enumerate(zs):
            s = 0.95 if zc < 20 else 0.8
            h = hw(zc)
            g += glyph(seq[(i + face) % 4], 0.0, zc, h - 0.05, h + 0.12, s=s)
        runes += T(g, face * 90, (0, 0, 0))
    sc.add(runes, kind="glow", part="Runes")
    # floating ring and crystal
    fl = [L.annulus("halo", 3.1, 3.5, (0, 0, 20.0), K.X, K.Y, K.Z, -0.18, 0.18, segs=32, t="gold")]
    sc.add(fl, part="Ring")
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in ((0, 0, 39.0), (0, 0, 43.4), (1.25, 0, 41.2), (-1.25, 0, 41.2), (0, 1.25, 41.2),
                                    (0, -1.25, 41.2))]
    bmesh.ops.convex_hull(bm, input=vs)
    sc.add([L.obj_from_bm(bm, "crystal", "rune")], kind="glow", part="Crystal")
    sc.plan["rects"] += [("Plinth dia 17", (-8.5, -8.5, 8.5, 8.5)), ("WaystoneBase [Waystone]", (-3.25, -3.25, 3.25,
                                                                                                  3.25))]
    sc.plan["tags"].append(("Base block [Waystone ws_town]", 0, 0))
    sc.markers.append(("npc", "player", 0, -7.6))
    for i, (r, z) in enumerate(((8.5, 0.0), (7.0, 1.0), (5.5, 2.0))):
        cyl_coll(sc, "Step%d" % (i + 1), 0, 0, r, z, z + 1.0)
    sc.box("WaystoneBase", -3.25, -3.25, 3.0, 3.25, 3.25, 7.0)
    sc.box("Shaft", -1.8, -1.8, 7.0, 1.8, 1.8, 34.0)
    sc.spots = {"WaystoneBase bottom centre (tag Waystone, WaystoneId=ws_town)": (0, 0, 3.0),
                "Crystal centre (static)": (0, 0, 41.2), "Bottom step edge, south": (0, -8.5, 1.0)}
    return sc


# ====================================================================== Gates + walls
def gate_leaf(w, h, open_deg, hinge, side):
    """Timber gate leaf: vertical planks, three HORIZONTAL iron straps, swung open around its hinge."""
    o = [bx("leaf", 0, -0.3, 0, w, 0.3, h, "plankv" if False else "plank", bevel=0.05)]
    for z in (1.2, h / 2, h - 1.4):
        o.append(bx("strap", 0.1, -0.38, z - 0.3, w - 0.1, 0.38, z + 0.3, "iron"))
    o.append(bx("ring", w - 1.2, 0.38, h / 2 - 1.2, w - 0.9, 0.5, h / 2 - 0.4, "iron"))
    rot = (90 + open_deg) if side < 0 else (90 - open_deg)
    return T(o, 0 if side > 0 else 180, (0, 0, 0)), rot


def north_gate():
    """North Gate, anchor (-230, 110), outside = north = +y. Opening 22 today; new arch 18 wide (clear >= 16),
    crown 18 (>= 14). Twin square towers, crenellated walk, open timber leaves, guild emblem over the arch."""
    sc = new_scene((-230, 110), ("N", 4), (-24, -6, 24, 6))
    body = (-11, -3.5, 11, 3.5)
    t = 1.6
    # gate wall (north + south faces with the arch), solid core
    for side in ("N", "S"):
        rot, o, Lw = TL.side_frame(body, side)
        objs, _ = TL.stone_wall(Lw, 22.0, 3.5, [{"u": 11.0, "kind": "door", "w": 18.0, "spring": 9.0}])
        sc.add(T(objs, rot, (o[0], o[1], 0)))
    sc.add([bx("vault", -9, -3.4, 18.0, 9, 3.4, 18.4, "recess")])
    crenel(sc, body, 22.0)
    # emblem panel over the arch (outer face)
    em = [bx("panel", -3.2, 0.0, 18.6, 3.2, 0.4, 21.6, "sand_lt", bevel=0.1)]
    em += [L.annulus("er", 0.8, 1.15, (0, 0.4, 20.1), K.X, K.Z, K.Y, 0.0, 0.15, segs=20, t="gold"),
           face_prism("ed", [(0, 19.45), (0.45, 20.1), (0, 20.75), (-0.45, 20.1)], 0.4, 0.55, "gold")]
    for sx in (-1, 1):
        em.append(face_prism("chev", [(sx * 1.5, 19.3), (sx * 2.6, 20.1), (sx * 1.5, 20.9), (sx * 1.9, 20.1)],
                             0.4, 0.55, "gold"))
    sc.add(T(em, 0, (0, 3.5, 0)))
    # towers
    for sx in (-1, 1):
        tw = (11, -5, 20, 5) if sx > 0 else (-20, -5, -11, 5)
        TL.stone_storey(sc, tw, 26.0, t, {
            "N": [{"u": 4.5, "kind": "arch", "w": 1.8, "sill": z, "spring": z + 2.6} for z in (10.0, 18.0)],
            "S": [{"u": 4.5, "kind": "arch", "w": 1.8, "sill": 18.0, "spring": 20.6}],
            "E" if sx > 0 else "W": [{"u": 5.0, "kind": "arch", "w": 1.8, "sill": 14.0, "spring": 16.6}]})
        crenel(sc, tw, 26.0)
        TL.pyramid_roof(sc, (tw[0] + 1.2, tw[1] + 1.2, tw[2] - 1.2, tw[3] - 1.2), 28.2, math.radians(38),
                        P["slate"], eave=0.4)
        on_side(sc, tw, "N", banner(4.5, 9.0, "banner", w=3.4, h=7.0))
    # open gate leaves inside the passage (against the jambs, swung inward)
    i0 = len(sc.groups)
    for sx in (-1, 1):
        lf = [bx("leaf", 0, -0.35, 0.2, 8.6, 0.35, 12.5, "plank", bevel=0.05)]
        for z in (1.6, 6.4, 11.0):
            lf.append(bx("strap", 0.2, -0.45, z - 0.35, 8.4, 0.45, z + 0.35, "iron"))
        T(lf, -90, (0, 0, 0))  # leaf now runs along -y from the hinge
        sc.add(T(lf, 0, (sx * 8.4, 3.3, 0)))
    tag_since(sc, i0, "GateLeaves")
    if not EXPORT:
        sc.add([bx("road", -9, -12, 0.0, 9, 12, 0.08, "plinth")])
    # wall segments either side (wall-kit ends, separate parts so H can trim them): 12 tall + merlons to ~15
    for sx in (-1, 1):
        seg = (20, -1.5, 36, 1.5) if sx > 0 else (-36, -1.5, -20, 1.5)
        i0 = len(sc.groups)
        TL.stone_storey(sc, seg, 12.0, 1.5, {})
        crenel(sc, seg, 12.0)
        tag_since(sc, i0, "WallEndE" if sx > 0 else "WallEndW")
        sc.box("WallEndE" if sx > 0 else "WallEndW", seg[0], seg[1], 0, seg[2], seg[3], 15.0)
    sc.plan["rects"] += [("Gate body", body), ("Tower", (11, -5, 20, 5)), ("Tower", (-20, -5, -11, 5)),
                         ("Wall seg", (20, -1.5, 36, 1.5)), ("Wall seg", (-36, -1.5, -20, 1.5))]
    sc.plan["doors"].append(("arch 18 (clear 16+)", (-9, 3.5), (9, 3.5)))
    sc.markers.append(("npc", "player", 0, 6))
    sc.box("PierW", -11, -3.5, 0, -9, 3.5, 25.0)
    sc.box("PierE", 9, -3.5, 0, 11, 3.5, 25.0)
    sc.box("Lintel", -9, -3.5, 18.0, 9, 3.5, 25.0)
    sc.box("TowerW", -20, -5, 0, -11, 5, 29.0)
    sc.box("TowerE", 11, -5, 0, 20, 5, 29.0)
    sc.spots = {"Passage centre (clear 16.1 between the open leaves, 18 high)": (0, 0, 0),
                "Outside approach (north)": (0, 10, 0)}
    return sc


def meadow_gate():
    """Meadow Gate, anchor (-50, 110). Opening 24 wide (clear >= 16), 15 clear under a timber gatehouse bridge with a
    moss gable roof, carried by two stone pylons. Lighter, rural counterpart of the North Gate."""
    sc = new_scene((-50, 110), ("N", 4), (-22, -6, 22, 6))
    for sx in (-1, 1):
        py = (12, -4, 19, 4) if sx > 0 else (-19, -4, -12, 4)
        TL.stone_storey(sc, py, 19.0, 1.4, {"N": [{"u": 3.5, "kind": "round", "w": 1.8, "cz": 12.0}]})
        sc.add([bx("pcap", py[0] - 0.4, py[1] - 0.4, 19.0, py[2] + 0.4, py[3] + 0.4, 19.7, "plinth", bevel=0.1)])
        on_side(sc, py, "N", banner(3.5, 9.5, "banner", w=3.0, h=6.5))
    br = (-12.4, -3.6, 12.4, 3.6)
    sc.add([bx("bbeamN", -12.6, 3.0, 15.0, 12.6, 4.0, 16.4, "beam", bevel=0.1),
            bx("bbeamS", -12.6, -4.0, 15.0, 12.6, -3.0, 16.4, "beam", bevel=0.1),
            bx("bfloor", -12.6, -3.6, 15.6, 12.6, 3.6, 16.4, "plank")])
    for sx in (-1, 1):
        for y in (3.5, -3.5):
            poly = curved((sx * 12.0, 15.0 - 3.2), (sx * 8.8, 15.0), (sx * 12.0, 15.0), 0.55)
            sc.add([face_prism("kbr", poly, y - 0.35, y + 0.35, "beam")])
    TL.timber_storey(sc, (-12.4, -3.6, 12.4, 3.6), 6.0, 0.8, {"N": [6.2, 12.4, 18.6], "S": [6.2, 18.6]}, z0=16.4)
    rise = TL.gable_roof(sc, (-12.4, -3.6, 12.4, 3.6), "x", math.radians(48), 22.4, P["moss"], eave=1.4,
                         over=(1.6, 1.6))
    TL.add_gable(sc, (-12.4, -3.6, 12.4, 3.6), "E", rise, 22.4, win_r=0.8, studs=False)
    TL.add_gable(sc, (-12.4, -3.6, 12.4, 3.6), "W", rise, 22.4, win_r=0.8, studs=False)
    if not EXPORT:  # H dresses the road and planters
        sc.add([bx("road", -11, -12, 0.0, 11, 12, 0.08, "plinth")])
        TL.kit(sc, "Planter", -21.5, 6.0, 0)
        TL.kit(sc, "Planter", 21.5, 6.0, 0)
    sc.box("PylonW", -19, -4, 0, -12, 4, 19.7)
    sc.box("PylonE", 12, -4, 0, 19, 4, 19.7)
    sc.box("Bridge", -12.6, -4, 15.0, 12.6, 4, 22.4)
    sc.roof_slabs("Roof", (-12.4, -3.6, 12.4, 3.6), "x", math.radians(48), 22.4, 1.4, (1.6, 1.6))
    sc.spots = {"Passage centre (opening 24, clear 15)": (0, 0, 0), "Outside approach (north)": (0, 10, 0)}
    sc.plan["rects"] += [("Pylon", (-19, -4, -12, 4)), ("Pylon", (12, -4, 19, 4)), ("Gatehouse bridge", br)]
    sc.plan["doors"].append(("opening 24, clear h 15", (-12, 4), (12, 4)))
    sc.markers.append(("npc", "player", 0, 6))
    return sc


# ====================================================================== School quarter
def school_common(sc, rect, door_side, door_u, door_w, spring, wall_h, roof_col, style, n_win=3):
    """Hall shell: stone (or stone plinth + timber/plank/dusk infill), ridge across the door so the door is on a gable
    end; crest plaque in the gable over the door. Returns (plate, rise)."""
    x0, y0, x1, y1 = rect
    t = 1.4
    long_sides = ("N", "S")
    side_len = {"N": x1 - x0, "S": x1 - x0, "E": y1 - y0 - 2 * t, "W": y1 - y0 - 2 * t}
    if style == "stone":
        ops = {}
        for s_ in ("N", "S", "E", "W"):
            Lw = side_len[s_]
            k = n_win if s_ in long_sides else 2
            ops[s_] = [{"u": Lw * (i + 1) / (k + 1), "kind": "arch", "w": 2.8, "sill": 4.5, "spring": 9.0}
                       for i in range(k)]
        ops[door_side] = [{"u": door_u, "kind": "door", "w": door_w, "spring": spring}] + [
            {"u": u, "kind": "arch", "w": 2.6, "sill": 4.5, "spring": 8.6}
            for u in (door_u - door_w / 2 - 4.0, door_u + door_w / 2 + 4.0) if 2.5 < u < side_len[door_side] - 2.5]
        TL.stone_storey(sc, rect, wall_h, t, ops)
    else:
        # stone ground storey (door + small arched windows), then a full timber / plank / dusk upper storey of 8
        z_t = spring + door_w / 2 + 1.6
        ops = {door_side: [{"u": door_u, "kind": "door", "w": door_w, "spring": spring}]}
        for s_ in ("N", "S"):
            Lw = side_len[s_]
            ops[s_] = [{"u": Lw * (i + 1) / (n_win + 1), "kind": "arch", "w": 2.4, "sill": 4.0, "spring": 7.4}
                       for i in range(n_win)]
        TL.stone_storey(sc, rect, z_t, t, ops)
        wall_h = z_t + 8.0
        wins = {}
        for s_ in ("N", "S", "E", "W"):
            Lw = side_len[s_] if s_ in long_sides else (y1 - y0)
            k = n_win if s_ in long_sides else 2
            wins[s_] = [Lw * (i + 1) / (k + 1) for i in range(k)]
        tag = {"timber": "plaster", "plank": "planks_h", "dusk": "dusk"}[style]
        TL.timber_storey(sc, rect, wall_h - z_t, 1.0, wins, z0=z_t, plaster_tag=tag, wsill=1.6)
    plate = wall_h
    axis = "x" if door_side in ("E", "W") else "y"
    return plate, axis


def hall_roof(sc, rect, axis, pitch, plate, roof_col, door_side, plaque_z=3.0, win_r=1.2):
    """Gable roof; the far gable gets a round window, the door gable a crest plaque (plaque_z None: window too)."""
    rise = TL.gable_roof(sc, rect, axis, pitch, plate, roof_col, eave=1.6, over=(1.6, 1.6))
    other = {"E": "W", "W": "E", "N": "S", "S": "N"}[door_side]
    TL.add_gable(sc, rect, other, rise, plate, win_r=win_r, studs=True)
    if plaque_z is None:
        TL.add_gable(sc, rect, door_side, rise, plate, win_r=win_r, studs=True)
        return rise
    rot, o, Lw = TL.side_frame(rect, door_side)
    g, gg = TL.gable_infill(Lw, rise, win_r=0.01, collar_frac=0.62, studs=False)
    for ob in gg + [ob for ob in g if ob.name.startswith("ring")]:
        if ob in g:
            g.remove(ob)
        bpy.data.objects.remove(ob, do_unlink=True)
    T(g, 0, (Lw / 2, 0, 0))
    sc.add(T(g, rot, (o[0], o[1], plate)))
    on_side(sc, rect, door_side, plaque(Lw / 2, plate + plaque_z), z=0, part="CrestPlaque")
    sc.plaque_side = door_side
    return rise


def school_shield():
    """Hall of the Shield (Sword). Anchor (-84, 188); door east, x -70 (local 14), z 183.6..192.4 (8.8 wide)."""
    sc = new_scene((-84, 188), ("E", 17.5), (-17.5, -18.5, 17.5, 18.5))
    rect = (-16, -15, 14, 15)
    plate, axis = school_common(sc, rect, "E", TL.u_of(rect, "E", 1.4, 14, 0), 8.8, 6.4, 14.0, P["slate"], "stone")
    # gate-keep over the door: square crenellated tower straddling the east wall
    kp = (8, -6, 17, 6)
    TL.stone_storey(sc, kp, 22.0, 1.4, {
        "E": [{"u": TL.u_of(kp, "E", 1.4, 17, 0), "kind": "door", "w": 8.8, "spring": 6.4}],
        "W": [{"u": TL.u_of(kp, "W", 1.4, 8, 0), "kind": "door", "w": 8.8, "spring": 6.4}],
        "N": [{"u": 4.5, "kind": "arch", "w": 2.0, "sill": 15.0, "spring": 18.0}],
        "S": [{"u": 4.5, "kind": "arch", "w": 2.0, "sill": 15.0, "spring": 18.0}]})
    crenel(sc, kp, 22.0)
    # big round shield emblem on the keep (steel face, gold rim, boss, rim rivets in a ring)
    sh = [cyl("shield", (0, -0.1, 0), 3.0, 0.5, "steel", segs=28, axis="Y"),
          L.annulus("rim", 2.7, 3.2, (0, 0.4, 0), K.X, K.Z, K.Y, 0.0, 0.2, segs=28, t="gold"),
          cyl("boss", (0, 0.4, 0), 0.9, 0.5, "gold", segs=14, axis="Y"),
          L.annulus("band", 1.5, 1.8, (0, 0.4, 0), K.X, K.Z, K.Y, 0.0, 0.12, segs=24, t="crimson")]
    for k in range(10):
        a = k * 2 * math.pi / 10
        sh.append(cyl("rivet", (2.45 * math.cos(a), 0.4, 2.45 * math.sin(a)), 0.2, 0.18, "gold", segs=6, axis="Y"))
    T(sh, 0, (0, 0, 18.6))
    on_side(sc, kp, "E", T(sh, 0, (TL.u_of(kp, "E", 0, 17, 0), 0, 0)))
    for wy in (-9.0, 9.0):
        on_side(sc, rect, "E", banner(TL.u_of(rect, "E", 0, 14, wy), 12.5, "crimson", w=2.8, h=7.0,
                                      emblem="shield"))
    rise = hall_roof(sc, rect, axis, math.radians(42), plate, P["slate"], "E", plaque_z=None)
    on_side(sc, kp, "E", plaque(TL.u_of(kp, "E", 0, 17, 0), 13.4, w=3.6, h=2.4), part="CrestPlaque")
    sc.plaque_side = "E"
    hall_coll(sc, rect, 1.4, plate, ("E", 0.0, 8.8, 10.8))
    hall_coll(sc, kp, 1.4, 25.0, None, prefix="Keep")
    sc.coll = [c for c in sc.coll if c[0] not in ("KeepE", "KeepW")]
    for side, x0_ in (("E", 15.6), ("W", 8.0)):
        sc.box("Keep%s_S" % side, x0_, -6, 0, x0_ + 1.4, -4.4, 25.0)
        sc.box("Keep%s_N" % side, x0_, 4.4, 0, x0_ + 1.4, 6, 25.0)
        sc.box("Keep%s_Lintel" % side, x0_, -4.4, 10.8, x0_ + 1.4, 4.4, 25.0)
    sc.roof_slabs("Roof", rect, "x", math.radians(42), plate, 1.6, (1.6, 1.6))
    sc.spots = {"Ser Bastian (trainer)": (-10.5, 0, 0), "WeaponRack spot": (-4, 12.6, 0)}
    sc.plan["rects"] += [("Hall", rect), ("Gate keep", kp)]
    sc.plan["doors"].append(("door 8.8", (17, -4.4), (17, 4.4)))
    sc.plan["npcs"].append(("Ser Bastian", -10.5, 0))
    sc.plan["tags"].append(("WeaponRack", -4, 12.6))
    TL.figure(sc, -10.5, 0, "Bastian")
    sc.markers.append(("tag", "Rack", -4, 12.6))
    return sc


def school_arcane():
    """Hall of the Arcane (Staff). Anchor (-81.8, 140); door east x -68.6 (local 13.2), z 136.2..143.8 (7.6)."""
    sc = new_scene((-81.8, 140), ("E", 22.2), (-22.2, -14.5, 22.2, 14.5))
    rect = (-20, -12, 13.2, 12)
    plate, axis = school_common(sc, rect, "E", TL.u_of(rect, "E", 1.4, 13.2, 0), 7.6, 7.2, 14.0, P["teal_roof"],
                                "stone")
    rise = hall_roof(sc, rect, axis, math.radians(45), plate, P["teal_roof"], "E", plaque_z=3.2, win_r=1.0)
    # observatory drum (round tower) at the SW corner with a dome and a glowing rune band; no spire
    c = (-14.0, -9.0)
    drum = [cyl("drum", (c[0], c[1], 0), 5.2, 24.0, "stone", segs=28),
            cyl("drumbase", (c[0], c[1], 0), 5.6, 1.3, "plinth", segs=28),
            cyl("cornice", (c[0], c[1], 24.0), 5.8, 0.8, "sand_lt", segs=28)]
    for z in (6.0, 12.0, 18.0):
        drum.append(cyl("course", (c[0], c[1], z), 5.35, 0.35, "plinth", segs=28))
    sc.add(drum)
    sc.add([cyl("runeband", (c[0], c[1], 20.6), 5.32, 0.7, "rune", segs=28)], kind="glow")
    win = []
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        g = [face_prism("w", K.arch_poly(1.6, 13.4, 16.2, n=8), 5.0, 5.4, "glass")]
        win += T(g, math.degrees(a) - 90, (c[0], c[1], 0))
    sc.add(win, kind="glass")
    sc.add([dome((c[0], c[1]), 5.6, 24.8, t="roof", hz=0.55)], roof=P["teal_roof"])
    # squat round dome, orb resting low on a gold ring (no finial / pointed top - H review)
    sc.add([L.annulus("orbit", 0.7, 1.3, (c[0], c[1], 27.85), K.X, K.Y, K.Z, -0.12, 0.12, segs=20, t="gold")])
    sc.add([L.blob("orb", (c[0], c[1], 28.45), 0.75, subdiv=2, rng=rng, rough=0.0, t="rune")], kind="glow")
    # rune ring over the door + azure banners
    rr = glyph("ring", 0.0, 0.0, 0.0, 0.2, s=1.2) + glyph("spiral", 0.0, 0.0, 0.0, 0.25, s=0.6)
    on_side(sc, rect, "E", T(rr, 0, (TL.u_of(rect, "E", 0, 13.2, 0), 0, 12.75)), kind="glow")
    for wy in (-7.5, 7.5):
        on_side(sc, rect, "E", banner(TL.u_of(rect, "E", 0, 13.2, wy), 12.5, "azure", w=2.6, h=6.8))
    sc.plan["rects"] += [("Hall", rect), ("Observatory drum", (c[0] - 5.2, c[1] - 5.2, c[0] + 5.2, c[1] + 5.2))]
    hall_coll(sc, rect, 1.4, plate, ("E", 0.0, 7.6, 11.0))
    cyl_coll(sc, "Drum", c[0], c[1], 5.6, 0.0, 25.6)
    sc.roof_slabs("Roof", rect, "x", math.radians(45), plate, 1.6, (1.6, 1.6))
    sc.spots = {"Magister Orrin (trainer)": (-9.8, 0, 0), "WeaponRack spot": (-1.2, 9.8, 0)}
    sc.plan["doors"].append(("door 7.6", (13.2, -3.8), (13.2, 3.8)))
    sc.plan["npcs"].append(("Magister Orrin", -9.8, 0))
    sc.plan["tags"].append(("WeaponRack", -1.2, 9.8))
    TL.figure(sc, -9.8, 0, "Orrin")
    sc.markers.append(("tag", "Rack", -1.2, 9.8))
    return sc


def school_shadows():
    """Hall of Shadows (Daggers). Anchor (-15.4, 139); door west x -30.2 (local -14.8), z 135.6..142.4 (6.8)."""
    sc = new_scene((-15.4, 139), ("W", -17.6), (-17.6, -12, 17.6, 12))
    rect = (-14.8, -10.5, 16.0, 10.5)
    plate, axis = school_common(sc, rect, "W", TL.u_of(rect, "W", 1.4, -14.8, 0), 6.8, 6.4, 15.0,
                                P["night_roof"], "dusk", n_win=4)
    rise = hall_roof(sc, rect, axis, math.radians(55), plate, P["night_roof"], "W", plaque_z=3.6, win_r=1.0)
    # lantern cupola on the ridge: square, violet-lit openings, squat low roof (not a spire)
    cz = plate + rise - 0.6
    cu = (-2.5, -2.5, 2.5, 2.5)
    cup = [bx("cbase", -2.8, -2.8, cz, 2.8, 2.8, cz + 1.0, "beam", bevel=0.08)]
    for x, y in ((-2.2, -2.2), (2.2, -2.2), (2.2, 2.2), (-2.2, 2.2)):
        cup.append(bx("cpost", x - 0.45, y - 0.45, cz + 1.0, x + 0.45, y + 0.45, cz + 4.6, "beam"))
    cup.append(bx("chead", -2.8, -2.8, cz + 4.6, 2.8, 2.8, cz + 5.2, "beam", bevel=0.08))
    sc.add(cup)
    sc.add([bx("clight", -1.8, -1.8, cz + 1.0, 1.8, 1.8, cz + 4.6, "violet_glow")], kind="glow")
    TL.pyramid_roof(sc, cu, cz + 5.2, math.radians(30), P["night_roof"], eave=0.8)
    # hanging lanterns by the door + violet banners with a diamond-in-ring emblem
    for wy in (-5.2, 5.2):
        TL.kit(sc, "WallLamp", -14.85, wy, 6.0, 90)
        on_side(sc, rect, "W", banner(TL.u_of(rect, "W", 0, -14.8, wy * 1.45), 13.0, "violet", w=2.4, h=7.0))
    sc.plan["rects"] += [("Hall", rect)]
    hall_coll(sc, rect, 1.4, plate, ("W", 0.0, 6.8, 9.8))
    sc.roof_slabs("Roof", rect, "x", math.radians(55), plate, 1.6, (1.6, 1.6))
    sc.spots = {"Nyx (trainer)": (10.9, 0, 0), "WeaponRack spot": (5.4, 7.6, 0)}
    sc.plan["doors"].append(("door 6.8", (-14.8, -3.4), (-14.8, 3.4)))
    sc.plan["npcs"].append(("Nyx", 10.9, 0))
    sc.plan["tags"].append(("WeaponRack", 5.4, 7.6))
    TL.figure(sc, 10.9, 0, "Nyx")
    sc.markers.append(("tag", "Rack", 5.4, 7.6))
    return sc


def school_hunt():
    """Hall of the Hunt (Bow). Anchor (-16.4, 187); door west x -30.2 (local -13.8), z 182.6..191.4 (8.8)."""
    sc = new_scene((-16.4, 187), ("W", -19.4), (-19.4, -19, 19.4, 19))
    rect = (-13.8, -15, 18.0, 15)
    plate, axis = school_common(sc, rect, "W", TL.u_of(rect, "W", 1.4, -13.8, 0), 8.8, 6.4, 14.0, P["moss"],
                                "plank", n_win=4)
    rise = hall_roof(sc, rect, axis, math.radians(48), plate, P["moss"], "W", plaque_z=3.8, win_r=1.0)
    # antler trophy on the west gable (branching tines, no crossing), target emblem banners, archery target outside
    an = []
    for sx in (-1, 1):
        main_ = curved((sx * 0.6, 0.0), (sx * 3.4, 3.4), (sx * 3.2, 0.6), 0.36, n=10)
        an.append(face_prism("beam_a", main_, 0.3, 0.6, "burlap"))
        for f, ln in ((0.35, 1.1), (0.65, 1.0)):
            px, pz = sx * (0.6 + 2.8 * f), 3.4 * f * f + 0.2
            an.append(face_prism("tine", curved((px, pz), (px + sx * 0.2, pz + ln), (px + sx * 0.4, pz + ln * 0.4),
                                                0.26, n=6), 0.3, 0.6, "burlap"))
    an.append(bx("mount", -1.0, 0.0, -0.8, 1.0, 0.35, 0.6, "walnut", bevel=0.08))
    on_side(sc, rect, "W", T(an, 0, (TL.u_of(rect, "W", 0, -13.8, 0), 0, plate + rise * 0.62)))
    for wy in (-9.0, 9.0):
        on_side(sc, rect, "W", banner(TL.u_of(rect, "W", 0, -13.8, wy), 12.0, "banner", w=2.6, h=6.8,
                                      emblem="target"))
    tgt = [cyl("bale", (0, 0, 3.0), 2.4, 0.9, "burlap", segs=20, axis="Y")]
    for r0, r1, tg in ((0.0, 0.5, "fl_red"), (0.9, 1.3, "fl_red"), (1.7, 2.1, "fl_red")):
        if r0 == 0.0:
            tgt.append(cyl("bull", (0, 0.9, 3.0), r1, 0.08, tg, segs=16, axis="Y"))
        else:
            tgt.append(L.annulus("ring", r0, r1, (0, 0.9, 3.0), K.X, K.Z, K.Y, 0.0, 0.08, segs=24, t=tg))
    for sx in (-1, 1):
        tgt.append(bx("leg", sx * 1.4 - 0.2, -0.9, 0, sx * 1.4 + 0.2, -0.5, 4.6, "beam"))
    sc.add(T(tgt, 90, (-17.5, -12.0, 0)))
    TL.kit(sc, "Barrel", -16.0, 12.5, 0)
    sc.plan["rects"] += [("Hall", rect)]
    hall_coll(sc, rect, 1.4, plate, ("W", 0.0, 8.8, 10.8))
    sc.roof_slabs("Roof", rect, "x", math.radians(48), plate, 1.6, (1.6, 1.6))
    sc.box("Target", -18.6, -14.6, 0, -16.4, -9.4, 5.4)
    sc.box("Barrel", -17.0, 11.5, 0, -15.0, 13.5, 3.0)
    sc.spots = {"Ilsa (trainer)": (11.4, -3.5, 0), "WeaponRack spot": (2.4, -14.8, 0)}
    sc.plan["doors"].append(("door 8.8", (-13.8, -4.4), (-13.8, 4.4)))
    sc.plan["npcs"].append(("Ilsa", 11.4, -3.5))
    sc.plan["tags"].append(("WeaponRack", 2.4, -14.8))
    TL.figure(sc, 11.4, -3.5, "Ilsa")
    sc.markers.append(("tag", "Rack", 2.4, -14.8))
    return sc


BUILD = {"store": store, "stalls": stalls, "stall_a": lambda: stall_kit("A"), "stall_b": lambda: stall_kit("B"), "waystone": waystone, "north_gate": north_gate,
         "meadow_gate": meadow_gate, "school_shield": school_shield, "school_arcane": school_arcane,
         "school_shadows": school_shadows, "school_hunt": school_hunt}
VIEWS = {
    "store": [("front", (26, -44, 16), (0, 0, 9)), ("back", (-30, 40, 24), (0, 2, 9))],
    "stalls": [("front", (18, -36, 14), (0, 0, 4))],
    "waystone": [("front", (26, -46, 16), (0, 0, 19)), ("close", (11, -16, 9), (0, 0, 14))],
    "north_gate": [("front", (34, 62, 22), (0, 0, 14)), ("back", (-30, -56, 20), (0, 0, 14))],
    "meadow_gate": [("front", (30, 56, 18), (0, 0, 13))],
    "school_shield": [("front", (64, -34, 26), (2, 0, 12))],
    "school_arcane": [("front", (60, -40, 26), (0, -2, 13))],
    "school_shadows": [("front", (-74, -44, 34), (0, 0, 19))],
    "school_hunt": [("front", (-80, -46, 32), (2, 0, 17))],
}


TL.MODEL_NAME.update({"store": "GeneralStore", "stall_a": "MarketStallA", "stall_b": "MarketStallB",
                      "waystone": "Waystone", "north_gate": "NorthGate", "meadow_gate": "MeadowGate",
                      "school_shield": "HallOfTheShield", "school_arcane": "HallOfTheArcane",
                      "school_shadows": "HallOfShadows", "school_hunt": "HallOfTheHunt"})
EXPORT_SET = ["store", "stall_a", "stall_b", "waystone", "north_gate", "meadow_gate", "school_shield",
              "school_arcane", "school_shadows", "school_hunt"]
# door-side outward normal: Blender (local) and Roblox (model local, after the 180 deg import fix)
OUTWARD = {"N": ((0, 1), [0, 0, -1]), "S": ((0, -1), [0, 0, 1]), "E": ((1, 0), [1, 0, 0]), "W": ((-1, 0), [-1, 0, 0])}
TURN_TO_MINUS_Y = {"N": 180, "S": 0, "E": -90, "W": 90}


def orient_plaque(sc, painted):
    """CrestPlaque: turn its mesh about its own centre so that its face points along Blender -y, which is the MeshPart's
    LookVector after import; the Studio setup then turns the part back to face outward (LookVector = outward)."""
    obs = [ob for ob, _, part in painted if part == "CrestPlaque"]
    if not obs:
        return None
    mn, mx = L.bbox(obs)
    c = (mn + mx) / 2
    M = (Matrix.Translation(c) @ Matrix.Rotation(math.radians(TURN_TO_MINUS_Y[sc.plaque_side]), 4, "Z")
         @ Matrix.Translation(-c))
    for ob in obs:
        L.transform(ob, M)
    return {"centre": TL.rbx(c), "look": OUTWARD[sc.plaque_side][1], "side": sc.plaque_side}


def export(name, sc, painted):
    plaque = orient_plaque(sc, painted)
    TL.export_building(name, sc, painted, EXPORT)
    mpath = os.path.join(EXPORT, "Landmark_%s.json" % TL.MODEL_NAME[name])
    man = json.load(open(mpath))
    if plaque:
        man["crest_plaque"] = plaque
    if name.startswith("stall"):
        man["kit"] = True
        man["note"] = "kit piece: origin = stall centre on the ground, counter faces +Z; place and rotate freely"
    json.dump(man, open(mpath, "w"), indent=1)


def main():
    if EXPORT:
        os.makedirs(EXPORT, exist_ok=True)
        for name in (WHICH or EXPORT_SET):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            L.reset(23)
            rng.seed(23)
            sc = BUILD[name]()
            export(name, sc, TL.finish(sc))
        return
    plans_path = os.path.join(OUT, "plans2.json")
    plans = json.load(open(plans_path)) if os.path.exists(plans_path) else {}
    for name in (WHICH or [n for n in BUILD if not n.startswith("stall_")]):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(23)
        rng.seed(23)
        sc = BUILD[name]()
        painted = TL.finish(sc)
        tris = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in painted)
        sc.plan["tris_preview"] = tris
        plans[name] = sc.plan
        cam = TL.stage(sc, painted)
        for vname, loc, look in VIEWS[name]:
            TL.shoot(cam, loc, look, os.path.join(OUT, "%s-%s.png" % (name, vname)))
        print("DONE", name, "objects", len(painted), "tris", tris)
    json.dump(plans, open(plans_path, "w"), indent=1)


if __name__ == "__main__":
    main()
