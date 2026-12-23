"""Greenhaven landmark buildings (preview renders): Forge, Adventurers' Guild hall, Tavern.

    blender --background --factory-startup --python tools/blender/town_landmarks.py -- <out_dir> [forge guild tavern]

Same style and painter as the house kit (town_kit.py): big simple shapes, painted vertex colours, owner rules
(timber only vertical / horizontal / single short curved braces; windows arched, round or square with ONE vertical
mullion; no X, no religious symbols, no spires). Built from parametric versions of the kit parts (any wall length,
storey height and roof span) plus unique hero pieces (forge chimney and hearth, guild tower and balcony, tavern porch
and tankard sign).

Coordinates follow H's FOOTPRINTS.md (concepts/25-town/landmarks/): each landmark has a world anchor (X0, Z0);
Blender local x = X - X0, y = -(Z - Z0) (so +y is north = Roblox -Z), z = height above the ground. The gameplay spots
(NPCs, tagged parts, door openings) are drawn as markers in the renders and written to <out_dir>/plans.json for the
plan insets on the sheet.

Writes <out_dir>/<name>-front.png, <name>-back.png and plans.json.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_kit as K  # noqa: E402  (library import: town_kit only builds when run as a script)
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

L = K.L
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(args[0] if args else "concepts/25-town/landmarks")
EXPORT = None
if "--export" in args:  # export GLBs + manifest instead of rendering
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
WHICH = args[1:] or ["forge", "guild", "tavern"]
os.makedirs(OUT, exist_ok=True)

P = K.PAL
P.update({"water": K.L.C(70, 120, 128), "coal": K.L.C(40, 38, 40), "ember": K.L.C(255, 140, 50),
          "gold": K.hexc("D4A84B"), "banner": K.L.C(46, 96, 62), "banner_dk": K.L.C(34, 74, 48),
          "foam": K.L.C(244, 236, 214), "stool": K.hexc("9A6E45")})
bx, cyl, face_prism, side_prism, curved = K.bx, K.cyl, K.face_prism, K.side_prism, K.curved
rng = K.rng


# ------------------------------------------------------------------ scene bookkeeping
class Scene:
    def __init__(self):
        self.groups = []      # (objs, roof_colour, kind) kind: solid | glass | glow
        self.markers = []     # (kind, label, x, y, z) kind: npc | tag | door
        self.plan = {"rects": [], "doors": [], "npcs": [], "tags": [], "envelope": None, "street": None}

        self.coll = []        # (name, centre, (ux, uy, uz), (sx, sy, sz)) in Blender local axes
        self.spots = {}       # name -> (x, y, z) Blender local; gameplay spots for H

    def add(self, objs, roof=None, kind="solid", part=None):
        objs = [o for o in objs if o is not None]
        if objs:
            self.groups.append((objs, roof, kind, part))
        return objs

    def box(self, name, x0, y0, z0, x1, y1, z1):
        """Axis-aligned collision box."""
        self.coll.append((name, Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)),
                          (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))),
                          (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0))))

    def slab(self, name, a, b, width_axis, w0, w1, thick=1.0):
        """Sloped collision slab whose top face runs from a to b (3D points with the width coordinate ignored) and
        spans w0..w1 along width_axis ('x' or 'y')."""
        a, b = Vector(a), Vector(b)
        if width_axis == "x":
            a.x = b.x = 0.0
        else:
            a.y = b.y = 0.0
        self._slab_pts(name, a, b, width_axis, w0, w1, thick)

    def roof_slabs(self, prefix, rect, axis, pitch, plate, eave, over, thick=1.0):
        """Two sloped slabs matching gable_roof()."""
        x0, y0, x1, y1 = rect
        if axis == "y":
            half = (x1 - x0) / 2
            cx = (x0 + x1) / 2
            rise = half * math.tan(pitch)
            ze = plate - eave * math.tan(pitch)
            top = plate + rise
            for sgn, nm in ((1, "E"), (-1, "W")):
                a = Vector((cx, 0, top))
                b = Vector((cx + sgn * (half + eave), 0, ze))
                self._slab_pts(prefix + nm, a, b, "y", y0 - over[0], y1 + over[1], thick)
        else:
            half = (y1 - y0) / 2
            cy = (y0 + y1) / 2
            rise = half * math.tan(pitch)
            ze = plate - eave * math.tan(pitch)
            top = plate + rise
            for sgn, nm in ((1, "N"), (-1, "S")):
                a = Vector((0, cy, top))
                b = Vector((0, cy + sgn * (half + eave), ze))
                self._slab_pts(prefix + nm, a, b, "x", x0 - over[0], x1 + over[1], thick)

    def _slab_pts(self, name, a, b, width_axis, w0, w1, thick):
        wv = Vector((1, 0, 0)) if width_axis == "x" else Vector((0, 1, 0))
        d = (b - a).normalized()
        ux, uy = d, wv
        uz = ux.cross(uy)
        if uz.z < 0:
            uy = -uy
            uz = ux.cross(uy)
        mid = (a + b) / 2 + wv * ((w0 + w1) / 2) - uz * (thick / 2)
        self.coll.append((name, mid, (ux, uy, uz), ((b - a).length, abs(w1 - w0), thick)))


def T(objs, rot=0.0, t=(0, 0, 0)):
    M = Matrix.Translation(Vector(t)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    for o in objs:
        L.transform(o, M)
    return objs


# side of a rect -> (rotation, origin, length); canonical wall runs along +x from the origin, outer face y = 0,
# wall body towards -y. E/W walls are inset by t at both ends so that the corners don't overlap.
def side_frame(rect, side, inset=0.0):
    x0, y0, x1, y1 = rect
    if side == "N":
        return 0, (x0, y1), x1 - x0
    if side == "S":
        return 180, (x1, y0), x1 - x0
    if side == "E":
        return -90, (x1, y1 - inset), (y1 - y0) - 2 * inset
    return 90, (x0, y0 + inset), (y1 - y0) - 2 * inset


def u_of(rect, side, inset, wx, wy):
    """Canonical u of a world point on that side (for placing openings from footprint numbers)."""
    rot, (ox, oy), _ = side_frame(rect, side, inset)
    if side == "N":
        return wx - ox
    if side == "S":
        return ox - wx
    if side == "E":
        return oy - wy
    return wy - oy


# ------------------------------------------------------------------ stone storey
PL_H, PL_OUT = 1.2, 0.3


def stone_wall(Lw, h, t, openings, z0=0.0, plinth=True, course=True):
    """Canonical stone wall. openings: dicts with u, kind (door | arch | round | rect), w, and
    sill / spring (arch, door), top (rect), cz (round). Returns (objs, glass)."""
    core = bx("stone", 0, -t, z0 + (PL_H - 0.01 if plinth else 0), Lw, 0, z0 + h - (0.5 if course else 0), "stone")
    objs, glass = [core], []
    pl = bx("plinth", 0, -t, z0, Lw, PL_OUT, z0 + PL_H, "plinth", bevel=0.12) if plinth else None
    if pl:
        objs.append(pl)
    if course:
        objs.append(bx("course", 0, -t, z0 + h - 0.5, Lw, 0.18, z0 + h, "plinth", bevel=0.08))
    avoid = []
    for op in openings:
        u, k, w = op["u"], op["kind"], op["w"]
        if k in ("door", "arch"):
            sill = 0.0 if k == "door" else op["sill"]
            spring = op["spring"]
            poly = K.arch_poly(w, z0 + sill - (0.5 if k == "door" else 0), z0 + spring, n=14, cx=u)
            top = spring + w / 2
            for tgt in [core] + ([pl] if pl and k == "door" else []):
                L.cut(tgt, face_prism("cut", poly, -t - 0.5, 1.0, "recess"), t="recess")
            ring = max(0.6, min(1.1, w * 0.09))
            objs += [o for o in K.voussoirs(u, z0 + spring, w / 2, w / 2 + ring, -0.15, 0.12,
                                                                    n=7 if w > 5 else 5)]
            if k == "door":
                for sx in (-1, 1):
                    for j in range(int(spring // 2.1)):
                        zz = z0 + PL_H + j * 2.1
                        xa = u + sx * w / 2
                        objs.append(bx("jamb", min(xa, xa + sx * 0.75), -0.15, zz, max(xa, xa + sx * 0.75), 0.1,
                                       zz + 1.9, "vous" if j % 2 else "vous2", bevel=0.06))
                objs.append(bx("sill", u - w / 2, -t, z0, u + w / 2, 0.2, z0 + 0.15, "plinth"))
            else:
                objs.append(bx("sill", u - w / 2 - 0.4, -0.3, z0 + sill - 0.4, u + w / 2 + 0.4, 0.35, z0 + sill,
                               "plinth", bevel=0.06))
                objs.append(bx("mull", u - 0.17, -0.7, z0 + sill, u + 0.17, -0.35, z0 + top, "sand_lt"))
                glass.append(face_prism("glass", K.arch_poly(w, z0 + sill, z0 + spring, n=12, cx=u), -0.62, -0.55,
                                        "glass"))
            avoid.append((u - w / 2 - ring - 0.6, sill - 0.6, u + w / 2 + ring + 0.6, top + ring + 0.6))
        elif k == "round":
            r, cz = op["w"] / 2, op["cz"]
            L.cut(core, cyl("cut", (u, -t - 0.5, z0 + cz), r, t + 1.5, "recess", segs=20, axis="Y"), t="recess")
            objs.append(L.annulus("ring", r, r + 0.55, (u, 0, z0 + cz), K.X, K.Z, K.Y, -0.2, 0.15, segs=20,
                                  t="vous"))
            glass.append(cyl("glass", (u, -0.6, z0 + cz), r, 0.08, "glass", segs=20, axis="Y"))
            avoid.append((u - r - 1.2, cz - r - 1.2, u + r + 1.2, cz + r + 1.2))
    # a few proud accent stones (painted-masonry look)
    n_acc = int(Lw * h / 14)
    tries = 0
    placed = []
    while len(placed) < n_acc and tries < n_acc * 30:
        tries += 1
        w2, h2 = rng.uniform(1.4, 2.4), rng.uniform(0.8, 1.1)
        x = rng.uniform(0.4, Lw - 0.4 - w2)
        z = rng.uniform(PL_H + 0.4, h - 1.4 - h2)
        bad = any(not (x + w2 < a0 or x > a1 or z + h2 < b0 or z > b1) for a0, b0, a1, b1 in avoid)
        bad = bad or any(not (x + w2 < p0 - 0.4 or x > p1 + 0.4 or z + h2 < q0 - 0.4 or z > q1 + 0.4)
                         for p0, q0, p1, q1 in placed)
        if not bad:
            placed.append((x, z, x + w2, z + h2))
    for x0_, z0_, x1_, z1_ in placed:
        objs.append(bx("acc", x0_, -0.2, z0 + z0_, x1_, 0.07, z0 + z1_, "accent", bevel=0.06))
    return objs, glass


def quoins(cx, cy, h, z0=0.0, sx=1, sy=1, step=1.3):
    """Corner quoins at outer corner (cx, cy); the building lies towards (-sx, -sy)."""
    objs = []
    z = z0 + PL_H
    k = 0
    while z < z0 + h - 0.9:
        a, b = (2.0, 1.25) if k % 2 == 0 else (1.25, 2.0)
        xa, xb = sorted((cx + sx * 0.12, cx - sx * a))
        ya, yb = sorted((cy + sy * 0.12, cy - sy * b))
        objs.append(bx("q", xa, ya, z + 0.05, xb, yb, z + step - 0.05, "quoin", bevel=0.08))
        z += step
        k += 1
    xa, xb = sorted((cx + sx * PL_OUT, cx - sx * 2.0))
    ya, yb = sorted((cy + sy * PL_OUT, cy - sy * 2.0))
    objs.append(bx("plc", xa, ya, z0, xb, yb, z0 + PL_H, "plinth", bevel=0.12))
    return objs


def stone_storey(sc, rect, h, t, openings_by_side, z0=0.0, plinth=True):
    for side in ("N", "S", "E", "W"):
        rot, o, Lw = side_frame(rect, side, inset=t if side in ("E", "W") else 0.0)
        objs, glass = stone_wall(Lw, h, t, openings_by_side.get(side, []), z0=z0, plinth=plinth)
        sc.add(T(objs, rot, (o[0], o[1], 0)))
        sc.add(T(glass, rot, (o[0], o[1], 0)), kind="glass")
    x0, y0, x1, y1 = rect
    for cx, cy, sx, sy in ((x1, y1, 1, 1), (x0, y1, -1, 1), (x0, y0, -1, -1), (x1, y0, 1, -1)):
        sc.add(quoins(cx, cy, h, z0, sx, sy))


# ------------------------------------------------------------------ timber storey
POST, SOLE, HEAD, BRACE = 0.75, 0.7, 0.7, 1.7


def timber_wall(Lw, h, t, wins, ww=3.2, wsill=2.2, wtop=None, z0=0.0, boxes=(), plaster_tag="plaster"):
    """Canonical timber-and-plaster wall: sole, head, mid rail, posts (<= 4.5 apart), single short knee braces at
    the end posts, square windows with ONE mullion and open plank shutters. Returns (objs, glass, box_spots)."""
    wtop = wtop or min(h - HEAD - 0.6, wsill + 3.7)
    objs = [bx("plaster", 0, -t, z0 + SOLE - 0.01, Lw, -0.15, z0 + h - HEAD + 0.01, plaster_tag),
            bx("sole", 0, -t, z0, Lw, 0.05, z0 + SOLE, "beam", bevel=0.08),
            bx("head", 0, -t, z0 + h - HEAD, Lw, 0.05, z0 + h, "beam", bevel=0.08)]
    glass = []
    f = 0.35
    spans = [(u - ww / 2 - f - 1.65, u + ww / 2 + f + 1.65) for u in wins]  # incl. shutters
    posts = [POST / 2, Lw - POST / 2]
    for u in wins:
        posts += [u - ww / 2 - f - POST / 2 - 1.7, u + ww / 2 + f + POST / 2 + 1.7]
    posts = sorted(p for p in posts if POST / 2 - 0.01 <= p <= Lw - POST / 2 + 0.01)
    filled = []
    for a, b in zip(posts, posts[1:]):
        filled.append(a)
        inside_win = any(s0 < (a + b) / 2 < s1 for s0, s1 in spans)
        gap = b - a
        if gap > 5.2 and not inside_win:
            n = int(gap // 4.5)
            for i in range(1, n + 1):
                filled.append(a + gap * i / (n + 1))
    filled.append(posts[-1])
    posts = [p for p in filled if not any(s0 + 0.1 < p < s1 - 0.1 for s0, s1 in spans)]
    for p in posts:
        objs.append(bx("post", p - POST / 2, -t, z0 + SOLE, p + POST / 2, 0.0, z0 + h - HEAD, "beam", bevel=0.08))
    # mid rail, broken at windows
    rz = z0 + h * 0.4
    cuts = sorted(spans)
    a = 0.0
    for s0, s1 in cuts + [(Lw, Lw)]:
        if s0 - a > 0.8:
            objs.append(bx("rail", a, -t, rz, min(s0, Lw), 0.0, rz + 0.5, "beam", bevel=0.06))
        a = max(a, s1)
    # single short braces from the two end posts, if there is room
    top = z0 + h - HEAD
    for p, d in ((POST, 1), (Lw - POST, -1)):
        if not any(s0 - 0.3 < p + d * BRACE < s1 + 0.3 or s0 - 0.3 < p < s1 + 0.3 for s0, s1 in spans):
            poly = curved((p, top - BRACE), (p + d * BRACE, top), (p, top), 0.42)
            objs.append(face_prism("brace", poly, -t, -0.02, "beam"))
    spots = []
    for u in wins:
        cutp = [(u - ww / 2, z0 + wsill), (u + ww / 2, z0 + wsill), (u + ww / 2, z0 + wtop), (u - ww / 2, z0 + wtop)]
        L.cut(objs[0], face_prism("cut", cutp, -t - 0.5, 0.5, "precess"), t="precess")
        objs += [bx("fsill", u - ww / 2 - 0.45, -t, z0 + wsill - 0.4, u + ww / 2 + 0.45, 0.3, z0 + wsill, "beam"),
                 bx("flint", u - ww / 2 - 0.3, -t, z0 + wtop, u + ww / 2 + 0.3, 0.05, z0 + wtop + 0.45, "beam"),
                 bx("fjl", u - ww / 2 - f, -t, z0 + wsill, u - ww / 2, 0.02, z0 + wtop, "beam"),
                 bx("fjr", u + ww / 2, -t, z0 + wsill, u + ww / 2 + f, 0.02, z0 + wtop, "beam"),
                 bx("mull", u - 0.14, -0.55, z0 + wsill, u + 0.14, -0.25, z0 + wtop, "beam")]
        for sx in (-1, 1):
            xa, xb = sorted((u + sx * (ww / 2 + f + 0.05), u + sx * (ww / 2 + f + 0.05 + 1.55)))
            objs.append(bx("shutter", xa, 0.0, z0 + wsill + 0.1, xb, 0.18, z0 + wtop - 0.1, "plank", bevel=0.04))
            objs.append(bx("batten", xa + 0.1, 0.18, z0 + wsill + 1.4, xb - 0.1, 0.28, z0 + wsill + 1.8, "oak"))
        glass.append(bx("glass", u - ww / 2, -0.5, z0 + wsill, u + ww / 2, -0.42, z0 + wtop, "glass"))
        if u in boxes:
            spots.append((u, z0 + wsill - 0.4))
    return objs, glass, spots


def window_box(u, z):
    g = K.piece_window_box()["Box"]
    return T(g, 0, (u, 0.3, z - 0.9))


def timber_storey(sc, rect, h, t, wins_by_side, z0, boxes_by_side=None, **kw):
    boxes_by_side = boxes_by_side or {}
    x0, y0, x1, y1 = rect
    for side in ("N", "S", "E", "W"):
        rot, o, Lw = side_frame(rect, side, inset=t if side in ("E", "W") else 0.0)
        objs, glass, spots = timber_wall(Lw, h, t, wins_by_side.get(side, []), z0=z0,
                                         boxes=boxes_by_side.get(side, ()), **kw)
        for u, z in spots:
            objs += window_box(u, z)
        sc.add(T(objs, rot, (o[0], o[1], 0)))
        sc.add(T(glass, rot, (o[0], o[1], 0)), kind="glass")
    for cx, cy, sx, sy in ((x1, y1, 1, 1), (x0, y1, -1, 1), (x0, y0, -1, -1), (x1, y0, 1, -1)):
        xa, xb = sorted((cx + sx * 0.12, cx - sx * 1.1))
        ya, yb = sorted((cy + sy * 0.12, cy - sy * 1.1))
        sc.add([bx("cpost", xa, ya, z0, xb, yb, z0 + h, "beam", bevel=0.1)])


def jetty_ring(sc, rect_in, out, z0, t):
    """Jetty: sill beams projecting `out` beyond the ground walls, joist ends and curved knee braces below."""
    x0, y0, x1, y1 = rect_in
    for side in ("N", "S", "E", "W"):
        rot, o, Lw = side_frame(rect_in, side)
        objs = [bx("sill", -out if side in ("E", "W") else -out, -t, z0, Lw + out, out, z0 + 1.0, "beam",
                   bevel=0.1)]
        n = int(Lw // 2.2)
        for k in range(n):
            x = (k + 0.5) * Lw / n
            objs.append(bx("joist", x - 0.35, out - 0.2, z0 + 0.15, x + 0.35, out + 0.25, z0 + 0.85, "oak", bevel=0.08))
        nb = max(2, int(Lw // 8) + 1)
        for k in range(nb):
            x = 0.9 + k * (Lw - 1.8) / (nb - 1)
            poly = curved((0.15, z0 - 2.0), (out - 0.1, z0 - 0.05), (0.15, z0 - 0.05), 0.45)
            objs.append(side_prism("knee", poly, x - 0.25, x + 0.25, "beam"))
        sc.add(T(objs, rot, (o[0], o[1], 0)))


# ------------------------------------------------------------------ roofs
def band(objs, z0, z1, step=1.05):
    for ob in objs:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        z = z0 + step
        while z < z1:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4,
                                   plane_co=(0, 0, z), plane_no=(0, 0, 1))
            z += step
        bm.to_mesh(ob.data)
        bm.free()


def roof_canon(span, ya, yb, pitch, eave=1.8, thick=0.9, barge=(True, True), ridge=True):
    """Gable roof with the ridge along y at x = 0, wall plate at z = 0, from y = ya to yb (incl. overhangs)."""
    tan = math.tan(pitch)
    rise = span / 2 * tan
    tv = thick / math.cos(pitch)
    xe, ze = span / 2 + eave, -eave * tan
    objs = []
    for s in (-1, 1):
        poly = [(s * xe, ze), (0.0, rise), (0.0, rise + tv), (s * xe, ze + tv)]
        if s < 0:
            poly = list(reversed(poly))
        objs.append(L.prism("slope", poly, (0, 0, 0), K.X, K.Z, K.Y, ya, yb, t="roof"))
    band(objs, ze, rise + 2)
    if ridge:
        objs.append(bx("ridge", -0.6, ya - 0.1, rise + tv - 0.35, 0.6, yb + 0.1, rise + tv + 0.5, "ridge", bevel=0.12))
    for end, on in ((ya, barge[0]), (yb, barge[1])):
        if not on:
            continue
        d = 1 if end == yb else -1
        for s in (-1, 1):
            poly = [(s * xe, ze - 0.5), (0.0, rise - 0.5), (0.0, rise + tv + 0.15), (s * xe, ze + tv + 0.15)]
            if s < 0:
                poly = list(reversed(poly))
            y0_, y1_ = sorted((end - d * 0.05, end + d * 0.4))
            objs.append(L.prism("barge", poly, (0, 0, 0), K.X, K.Z, K.Y, y0_, y1_, t="beam"))
    return objs, rise


def gable_roof(sc, rect, axis, pitch, plate, roof_col, eave=1.8, over=(1.8, 1.8), barge=(True, True), thick=0.9):
    """axis = direction of the ridge ('y' or 'x'). Returns the ridge rise above the plate."""
    x0, y0, x1, y1 = rect
    if axis == "y":
        objs, rise = roof_canon(x1 - x0, y0 - over[0], y1 + over[1], pitch, eave, thick, barge)
        T(objs, 0, ((x0 + x1) / 2, 0, plate))
    else:
        objs, rise = roof_canon(y1 - y0, -(x1 + over[1]), -(x0 - over[0]), pitch, eave, thick, barge)
        T(objs, 90, (0, (y0 + y1) / 2, plate))  # rotate +90: canonical +y -> -x
    sc.add(objs, roof=roof_col)
    return rise


def gable_infill(span, rise, t=0.85, win_r=1.2, collar_frac=0.38, studs=True):
    """Plaster gable triangle in the canonical wall plane (outer face y = 0, base at z = 0, centred on x = 0):
    collar plate, two vertical studs, round window. Returns (objs, glass)."""
    h = rise - 0.2
    pl = face_prism("plaster", [(-span / 2, 0.0), (span / 2, 0.0), (0.0, h)], -t, -0.15, "plaster")
    objs, glass = [pl], []
    cz = h * collar_frac
    cw = span / 2 * (1 - (cz + 0.7) / h)
    objs.append(bx("collar", -cw, -t, cz, cw, 0.05, cz + 0.7, "beam", bevel=0.08))
    for sx in ((-1, 1) if studs else ()):
        x = sx * span * 0.16
        top = h * (1 - abs(x) / (span / 2)) - 0.4
        objs.append(bx("stud", x - 0.38, -t, cz + 0.7, x + 0.38, 0.0, top, "beam", bevel=0.07))
    oz = cz + 0.7 + (h - cz) * 0.42
    L.cut(pl, cyl("ocut", (0, -1.5, oz), win_r, 2.0, "precess", segs=20, axis="Y"), t="precess")
    objs.append(L.annulus("ring", win_r, win_r + 0.45, (0, 0, oz), K.X, K.Z, K.Y, -t, 0.1, segs=20, t="beam"))
    glass.append(cyl("glass", (0, -0.55, oz), win_r, 0.08, "glass", segs=20, axis="Y"))
    objs.append(bx("sole", -span / 2, -t, 0, span / 2, 0.05, 0.7, "beam", bevel=0.08))
    return objs, glass


def add_gable(sc, side_rect, side, rise, plate, **kw):
    """Gable infill on the given side of a rect (the side must be a gable end of its roof)."""
    rot, o, Lw = side_frame(side_rect, side)
    objs, glass = gable_infill(Lw, rise, **kw)
    T(objs + glass, 0, (Lw / 2, 0, 0))
    sc.add(T(objs, rot, (o[0], o[1], plate)))
    sc.add(T(glass, rot, (o[0], o[1], plate)), kind="glass")


def pyramid_roof(sc, rect, plate, pitch, roof_col, eave=1.4, thick=0.8):
    x0, y0, x1, y1 = rect
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    half = (x1 - x0) / 2
    tan = math.tan(pitch)
    rise = half * tan
    e = half + eave
    ze = -eave * tan
    tv = thick / math.cos(pitch)
    pts = [(-e, -e, ze), (e, -e, ze), (e, e, ze), (-e, e, ze), (0, 0, rise)]
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p) + Vector((0, 0, tv))) for p in pts] + [bm.verts.new(Vector(p)) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)
    ob = L.obj_from_bm(bm, "pyr", "roof")
    band([ob], ze, rise + 2)
    T([ob], 0, (cx, cy, plate))
    cap = cyl("finial", (cx, cy, plate + rise + tv - 0.4), 0.5, 1.4, "ridge", segs=8, r2=0.25)
    sc.add([ob, cap], roof=roof_col)
    return rise + tv


def chimney(sc, x, y, z_base, h, w0=2.6, w1=2.2, glow_top=False):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        tt = v.co.z + 0.5
        s = w0 + (w1 - w0) * tt
        v.co = Vector((x + v.co.x * s, y + v.co.y * s, z_base + tt * h))
    st = L.obj_from_bm(bm, "stack", "stone")
    K.bevel_ob(st, 0.12)
    objs = [st]
    z = z_base + 1.5
    while z < z_base + h - 1.5:
        ww = w0 + (w1 - w0) * (z - z_base) / h
        objs.append(bx("band", x - ww / 2 - 0.12, y - ww / 2 - 0.12, z, x + ww / 2 + 0.12, y + ww / 2 + 0.12, z + 0.35,
                       "plinth", bevel=0.05))
        z += 2.8
    c = w1 / 2 + 0.45
    objs.append(bx("cap", x - c, y - c, z_base + h, x + c, y + c, z_base + h + 0.6, "plinth", bevel=0.1))
    glow = []
    if glow_top:  # ember-lit chimney mouth: a raised rim around a glowing core
        objs.append(bx("rimN", x - c, y + c - 0.5, z_base + h + 0.6, x + c, y + c, z_base + h + 1.4, "plinth"))
        objs.append(bx("rimS", x - c, y - c, z_base + h + 0.6, x + c, y - c + 0.5, z_base + h + 1.4, "plinth"))
        objs.append(bx("rimE", x + c - 0.5, y - c, z_base + h + 0.6, x + c, y + c, z_base + h + 1.4, "plinth"))
        objs.append(bx("rimW", x - c, y - c, z_base + h + 0.6, x - c + 0.5, y + c, z_base + h + 1.4, "plinth"))
        glow.append(bx("mouth", x - c + 0.5, y - c + 0.5, z_base + h + 0.6, x + c - 0.5, y + c - 0.5,
                       z_base + h + 1.1, "ember"))
    else:
        for dx in (-0.55, 0.6):
            objs.append(cyl("pot", (x + dx, y, z_base + h + 0.6), 0.42, 1.1, "pot", segs=10, r2=0.34))
    sc.add(objs)
    sc.add(glow, kind="glow")


# ------------------------------------------------------------------ kit pieces placed directly (no GLB import)
def kit(sc, piece, x, y, z, rot=0.0, roof=None):
    groups = (K.PIECES[piece]() if piece in K.PIECES else None)
    for gname, parts in groups.items():
        kind = "glass" if gname == "Glass" else "glow" if gname == "Glow" else "solid"
        sc.add(T(parts, rot, (x, y, z)), roof=roof, kind=kind)


def kit_house(sc, cx, cy, roof_name, roof_col, front=("StoneWallDoor", "StoneWallWindow"), rot=0.0):
    """Standard 2x2-bay kit house centred at (cx, cy), front (gable) facing +y rotated by rot."""
    R = Matrix.Rotation(math.radians(rot), 4, "Z")

    def at(px, py, pz, prot, piece, roof=None):
        v = R @ Vector((px, py, 0))
        kit(sc, piece, cx + v.x, cy + v.y, pz, prot + rot, roof)
    B, HG, GH, HU, UZ, PLATE = 8, 9, 11, 10, 12, 20
    sides = {"front": (0, lambda c, h: (c, h)), "back": (180, lambda c, h: (-c, -h)),
             "right": (-90, lambda c, h: (h, -c)), "left": (90, lambda c, h: (-h, c))}
    ground = {"front": list(front), "back": ["StoneWall", "StoneWallWindow"], "right": ["StoneWallWindow", "StoneWall"],
              "left": ["StoneWall", "StoneWallWindow"]}
    upper = {"front": ["TimberWallWindow", "TimberWallWindow"], "back": ["TimberWall", "TimberWallWindow"],
             "right": ["TimberWallWindow", "TimberWall"], "left": ["TimberWall", "TimberWallWindow"]}
    for side, (srot, f) in sides.items():
        for i, c in enumerate((-B / 2, B / 2)):
            at(*f(c, HG), 0, srot, ground[side][i])
            at(*f(c, HG), GH, srot, "JettyBeam")
            at(*f(c, HU), UZ, srot, upper[side][i])
    for crot, (px, py) in ((0, (1, 1)), (90, (-1, 1)), (180, (-1, -1)), (-90, (1, -1))):
        at(px * HG, py * HG, 0, crot, "StoneCorner")
        at(px * HG, py * HG, GH, crot, "JettyCorner")
        at(px * HU, py * HU, UZ, crot, "TimberCorner")
    at(0, HU, PLATE, 0, "GableInfill")
    at(0, -HU, PLATE, 180, "GableInfill")
    at(0, HU, PLATE, 0, "RoofGableEnd_" + roof_name, roof_col)
    at(0, -HU, PLATE, 180, "RoofGableEnd_" + roof_name, roof_col)
    at(0, -B, PLATE, 0, "RoofBay_" + roof_name, roof_col)
    at(0, 0, PLATE, 0, "RoofBay_" + roof_name, roof_col)


# ------------------------------------------------------------------ props
def anvil(x, y):
    o = [bx("stump", x - 0.9, y - 0.9, 0, x + 0.9, y + 0.9, 2.3, "oak", bevel=0.15),
         bx("foot", x - 0.8, y - 0.55, 2.3, x + 0.8, y + 0.55, 2.7, "iron", bevel=0.06),
         bx("waist", x - 0.45, y - 0.35, 2.7, x + 0.45, y + 0.35, 3.3, "iron"),
         bx("face", x - 1.2, y - 0.6, 3.3, x + 1.0, y + 0.6, 4.0, "iron", bevel=0.06)]
    horn = cyl("horn", (x + 1.0, y, 3.72), 0.5, 1.2, "iron", segs=8, axis="X", r2=0.06)
    o.append(horn)
    return o


def tool_rack(x, y, rot):
    """Rack of vertical spears and long axes: two posts, two horizontal rails. No crossing shapes."""
    o = [bx("rp1", -2.2, -0.3, 0, -1.8, 0.3, 4.8, "beam"), bx("rp2", 1.8, -0.3, 0, 2.2, 0.3, 4.8, "beam"),
         bx("rr1", -2.2, -0.35, 1.0, 2.2, 0.35, 1.4, "oak"), bx("rr2", -2.2, -0.35, 3.6, 2.2, 0.35, 4.0, "oak")]
    for i, xx in enumerate((-1.2, -0.4, 0.4, 1.2)):
        o.append(cyl("shaft", (xx, 0.0, 0.6), 0.09, 5.4, "oak", segs=6))
        if i % 2 == 0:  # spear: leaf blade
            o.append(L.lathe("blade", [(0.0, 0.0), (0.22, 0.4), (0.0, 1.2)], 4, t="iron"))
            T([o[-1]], 0, (xx, 0.0, 6.0))
        else:  # long axe: a single-bit head on one side
            o.append(face_prism("axe", [(0.0, 0.0), (0.8, -0.3), (0.9, 0.9), (0.0, 0.6)], -0.08, 0.08, "iron"))
            T([o[-1]], 0, (xx + 0.08, 0.0, 4.9))
    return T(o, rot, (x, y, 0))


def grindstone(x, y):
    o = [bx("frameL", -1.0, -0.15, 0, -0.75, 0.15, 2.4, "beam"), bx("frameR", 0.75, -0.15, 0, 1.0, 0.15, 2.4, "beam"),
         bx("base", -1.2, -0.6, 0, 1.2, 0.6, 0.35, "beam"),
         cyl("stone", (-0.6, 0, 2.0), 1.3, 1.2, "sand", segs=16, axis="X"),
         cyl("axle", (-1.1, 0, 2.0), 0.12, 2.2, "iron", segs=6, axis="X")]
    return T(o, 0, (x, y, 0))


def quench_trough(x, y):
    o = [bx("tr", -1.8, -0.8, 0, 1.8, 0.8, 1.6, "plinth", bevel=0.1)]
    L.cut(o[0], bx("in", -1.5, -0.5, 0.4, 1.5, 0.5, 2.0, "recess"), t="recess")
    w = [bx("water", -1.5, -0.5, 1.25, 1.5, 0.5, 1.32, "water")]
    return T(o, 0, (x, y, 0)), T(w, 0, (x, y, 0))


def coal_bin(x, y):
    o = [bx("bin", -1.3, -0.9, 0, 1.3, 0.9, 1.4, "planks_h", bevel=0.05)]
    L.cut(o[0], bx("in", -1.1, -0.7, 0.3, 1.1, 0.7, 2.0, "recess"), t="recess")
    for i in range(7):
        o.append(L.blob("coal", (rng.uniform(-0.8, 0.8), rng.uniform(-0.45, 0.45), 1.35), rng.uniform(0.35, 0.5),
                        subdiv=1, rng=rng, rough=0.2, t="coal"))
    return T(o, 0, (x, y, 0))


def hanging_sign_post(x, y, board_shape, rot=0.0, h=9.0, arm=3.6):
    """Tall iron-bound timber post with an arm and a hanging board; board_shape(cx, cz) -> (objs, glow)."""
    o = [bx("post", -0.45, -0.45, 0, 0.45, 0.45, h, "beam", bevel=0.08),
         bx("foot", -0.9, -0.9, 0, 0.9, 0.9, 0.8, "plinth", bevel=0.1),
         bx("arm", -0.2, 0.0, h - 0.9, 0.2, arm, h - 0.45, "iron")]
    poly = curved((0.3, h - 3.0), (2.0, h - 0.9), (0.3, h - 0.9), 0.18)
    o.append(side_prism("bracket", poly, -0.09, 0.09, "iron"))
    for yy in (arm * 0.3, arm * 0.9):
        o.append(bx("chain", -0.05, yy - 0.05, h - 2.2, 0.05, yy + 0.05, h - 0.9, "iron"))
    b = board_shape(arm * 0.6, h - 2.2)
    return T(o + b, rot, (x, y, 0))


def anvil_board(cy, ztop):
    """Hanging board (in the y-z plane) with a raised gold anvil silhouette on both faces."""
    o = [bx("board", -0.14, cy - 1.7, ztop - 3.2, 0.14, cy + 1.7, ztop, "walnut", bevel=0.08),
         bx("rim", -0.18, cy - 1.8, ztop - 0.25, 0.18, cy + 1.8, ztop + 0.05, "iron")]
    sil = [(-1.25, 0.0), (1.05, 0.0), (1.05, 0.45), (1.55, 0.6), (0.7, 0.75), (0.55, 1.05), (-0.95, 1.05),
           (-1.25, 0.8), (-0.55, 0.6), (-0.45, 0.25), (-0.85, 0.2)]
    sil = [(cy + a, ztop - 2.6 + b * 1.3) for a, b in sil]
    for x0_, x1_ in ((0.14, 0.24), (-0.24, -0.14)):
        o.append(side_prism("anvil_sil", sil, x0_, x1_, "gold"))
    return o


def tankard_sign(cy, ztop):
    """A big hanging tankard (oak staves, iron hoops, cream foam, C-handle) instead of a flat board."""
    zc = ztop - 2.0
    o = [L.lathe("mug", [(0.95, 0.0), (1.05, 0.15), (1.05, 2.2), (0.98, 2.35)], 12, t="stave"),
         cyl("hoop1", (0, 0, 0.3), 1.1, 0.25, "iron", segs=12), cyl("hoop2", (0, 0, 1.8), 1.1, 0.25, "iron", segs=12)]
    o.append(L.blob("foam", (0.0, 0.0, 2.45), 1.05, scale=(1.0, 1.0, 0.45), subdiv=2, rng=rng, rough=0.08,
                    t="foam"))
    handle = curved((1.0, 0.5), (1.0, 1.9), (2.1, 1.2), 0.32, n=10)
    o.append(L.prism("handle", handle, (0, 0, 0), K.X, K.Z, K.Y, -0.18, 0.18, t="oak"))
    return T(o, 90, (0.0, cy, zc - 1.0))


def banner_cloth(u, ztop, w=3.2, h=8.0):
    """Long wall banner on an iron rod: emerald cloth with a pointed (chevron) bottom, gold ring + diamond emblem."""
    o = [bx("rod", u - w / 2 - 0.3, 0.05, ztop - 0.15, u + w / 2 + 0.3, 0.3, ztop + 0.15, "iron")]
    poly = [(u - w / 2, ztop), (u + w / 2, ztop), (u + w / 2, ztop - h + 1.2), (u, ztop - h), (u - w / 2, ztop - h + 1.2)]
    o.append(face_prism("cloth", poly, 0.1, 0.25, "banner"))
    ec = ztop - h * 0.42
    o.append(L.annulus("emb_ring", 0.85, 1.15, (u, 0.25, ec), K.X, K.Z, K.Y, 0.0, 0.08, segs=20, t="gold"))
    o.append(face_prism("emb_dia", [(u, ec - 0.65), (u + 0.45, ec), (u, ec + 0.65), (u - 0.45, ec)], 0.25, 0.34,
                        "gold"))
    for k in range(3):  # chevrons under the emblem
        zc = ztop - h * 0.68 - k * 0.55
        o.append(face_prism("chev", [(u - 1.0, zc + 0.45), (u, zc), (u + 1.0, zc + 0.45), (u + 1.0, zc + 0.75),
                                     (u, zc + 0.3), (u - 1.0, zc + 0.75)], 0.25, 0.32, "gold"))
    return o


def emblem_disc(u, cz, r=1.8):
    """Stone keystone emblem: a gold ring with a diamond and four short rays at the diagonal-free cardinal points
    turned into a 'sun ring' of 8 dots (no cross, no religious symbol)."""
    o = [cyl("disc", (u, -0.1, cz), r, 0.4, "sand_lt", segs=24, axis="Y"),
         L.annulus("ring", r * 0.55, r * 0.75, (u, 0.25, cz), K.X, K.Z, K.Y, 0.0, 0.12, segs=24, t="gold"),
         face_prism("dia", [(u, cz - 0.6), (u + 0.4, cz), (u, cz + 0.6), (u - 0.4, cz)], 0.25, 0.4, "gold")]
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        o.append(cyl("dot", (u + r * 0.88 * math.cos(a), 0.25, cz + r * 0.88 * math.sin(a)), 0.13, 0.15, "gold",
                     segs=6, axis="Y"))
    return o


def figure(sc, x, y, label):
    sc.markers.append(("npc", label, x, y))


# ------------------------------------------------------------------ landmarks
def anvil_emblem(cx, cz, r=2.3):
    """Gable emblem in the wall plane: walnut disc, iron rim, gold anvil silhouette (no cross, no hammer X)."""
    o = [cyl("disc", (cx, -0.2, cz), r, 0.45, "walnut", segs=24, axis="Y"),
         L.annulus("rim", r - 0.25, r + 0.1, (cx, 0.25, cz), K.X, K.Z, K.Y, 0.0, 0.12, segs=24, t="iron")]
    sil = [(-1.25, 0.0), (1.05, 0.0), (1.05, 0.45), (1.55, 0.6), (0.7, 0.75), (0.55, 1.05), (-0.95, 1.05),
           (-1.25, 0.8), (-0.55, 0.6), (-0.45, 0.25), (-0.85, 0.2)]
    k = r / 1.9
    o.append(face_prism("anvil", [(cx + a * k, cz - 0.75 * k + b * k * 1.1) for a, b in sil], 0.2, 0.42, "gold"))
    return o


def forge():
    """World anchor (-164, 332). Envelope x -186..-142, z 318..346 -> local x -22..22, y -14..14; street north."""
    sc = Scene()
    sc.plan.update(envelope=(-22, -14, 22, 14), street=("N", 14), anchor=(-164, 332))
    hall = (-18, -12, 4, 2)
    sc.plan["rects"] += [("Smithy hall (open front)", hall), ("Anvil canopy", (-17, 2, 3, 12)),
                         ("Chimney", (-22, -9, -18, -3)), ("Store wing", (4, -10, 19, 2))]
    PLATE = 12.0
    t = 1.2
    # stone walls W, S, E to the plate; the front (north) is open on two posts
    for side, ops in (("S", [{"u": 11, "kind": "round", "w": 2.4, "cz": 8.6}]),
                      ("W", [{"u": 11.5, "kind": "arch", "w": 2.6, "sill": 4.0, "spring": 7.6}]),
                      ("E", [{"u": 3.0, "kind": "door", "w": 4.6, "spring": 5.8}])):
        rot, o, Lw = side_frame(hall, side, inset=t if side in ("E", "W") else 0)
        if side in ("E", "W"):
            Lw += t  # run to the open front edge
            o = (o[0], o[1] + (t if side == "E" else 0))
        objs, glass = stone_wall(Lw, PLATE - 0.6, t, ops)
        sc.add(T(objs, rot, (o[0], o[1], 0)))
        sc.add(T(glass, rot, (o[0], o[1], 0)), kind="glass")
    x0, y0, x1, y1 = hall
    for cx, cy, sx, sy in ((x0, y0, -1, -1), (x1, y0, 1, -1)):
        sc.add(quoins(cx, cy, PLATE - 0.6, 0, sx, sy))
    fr = []
    for x in (-10.2, -3.6):
        fr.append(bx("post", x - 0.75, y1 - 1.5, 0, x + 0.75, y1, PLATE - 1.4, "beam", bevel=0.12))
        fr.append(bx("pad", x - 1.05, y1 - 1.8, 0, x + 1.05, y1 + 0.3, 0.8, "plinth", bevel=0.1))
    fr.append(bx("frontbeam", x0, y1 - 1.5, PLATE - 1.4, x1, y1, PLATE, "beam", bevel=0.1))
    for x, d in ((x0 + 1.2, 1), (-10.95, -1), (-9.45, 1), (-4.35, -1), (-2.85, 1), (x1 - 1.2, -1)):
        poly = curved((x, PLATE - 1.4 - 2.2), (x + d * 2.2, PLATE - 1.4), (x, PLATE - 1.4), 0.5)
        fr.append(face_prism("brace", poly, y1 - 1.4, y1 - 0.1, "beam"))
    sc.add(fr)
    rise = gable_roof(sc, hall, "y", math.radians(52), PLATE, P["slate"], eave=1.6, over=(1.4, 1.6))
    span = x1 - x0
    g_objs, g_glass = gable_infill(span, rise, collar_frac=0.3, win_r=0.8, studs=False)
    bpy.data.objects.remove(g_objs.pop(), do_unlink=True)  # the front beam is the sole plate
    T(g_objs + g_glass, 0, ((x0 + x1) / 2, y1, PLATE))
    sc.add(g_objs)
    sc.add(g_glass, kind="glass")
    add_gable(sc, hall, "S", rise, PLATE, win_r=1.0)
    em = anvil_emblem((x0 + x1) / 2, PLATE + rise * 0.3 + 0.7 + (rise * 0.7) * 0.42 - 0.4 - 4.2, r=2.1)
    sc.add(T(em, 0, (0, y1 + 0.02, 0)))
    # hearth against the west wall, firebox facing east, hood, and the hero chimney outside the wall
    hearth = bx("hearth", -16.9, -9.5, 0, -12.6, -2.5, 4.0, "stone")
    fire = K.arch_poly(3.2, 0.9, 2.1, n=10, cx=0.0)
    cutter = side_prism("cut", [(y_ - 6.0, z_) for y_, z_ in fire], -13.6, -12.0, "recess")
    L.cut(hearth, cutter, t="recess")
    sc.add([hearth, bx("ledge", -17.0, -9.8, 4.0, -12.3, -2.2, 4.5, "plinth", bevel=0.08)])
    bm = bmesh.new()
    lo = [(-17.0, -9.8), (-12.3, -9.8), (-12.3, -2.2), (-17.0, -2.2)]
    hi = [(-17.0, -8.0), (-15.2, -8.0), (-15.2, -4.0), (-17.0, -4.0)]
    vs = [bm.verts.new((x, y, 4.5)) for x, y in lo] + [bm.verts.new((x, y, 10.6)) for x, y in hi]
    bmesh.ops.convex_hull(bm, input=vs)
    sc.add([L.obj_from_bm(bm, "hood", "stone")])
    sc.add([bx("coals", -15.6, -7.4, 0.9, -13.0, -4.6, 1.5, "ember")], kind="glow")
    chimney(sc, -20.2, -6.0, 0.0, 36.0, w0=4.6, w1=3.4, glow_top=True)
    sc.add([bx("breast", -18.6, -8.0, 0, -17.6, -4.0, 14.0, "stone")])
    # anvil canopy toward the street: lean-to on posts, single knee braces
    cz_hi, cz_lo, cy0, cy1 = PLATE - 1.6, 8.4, y1, 12.6
    ca = []
    for x in (-16.4, -7.0, 2.4):
        ca.append(bx("cpost", x - 0.5, 11.0, 0, x + 0.5, 12.0, cz_lo - 0.5, "beam", bevel=0.1))
        ca.append(bx("cpad", x - 0.8, 10.7, 0, x + 0.8, 12.3, 0.6, "plinth", bevel=0.08))
    ca.append(bx("cbeam", -17.0, 10.9, cz_lo - 0.9, 3.0, 12.1, cz_lo - 0.1, "beam", bevel=0.08))
    for x, d in ((-15.9, 1), (-7.5, -1), (-6.5, 1), (1.9, -1)):
        poly = curved((x, cz_lo - 0.9 - 1.8), (x + d * 1.8, cz_lo - 0.9), (x, cz_lo - 0.9), 0.4)
        ca.append(face_prism("cbr", poly, 11.1, 11.9, "beam"))
    sc.add(ca)
    croof = L.prism("croof", [(cy0, cz_hi), (cy1, cz_lo - 0.4), (cy1, cz_lo + 0.3), (cy0, cz_hi + 0.7)], (0, 0, 0),
                    K.Y, K.Z, K.X, -17.6, 3.6, t="roof")
    band([croof], cz_lo - 1, cz_hi + 1, 0.9)
    sc.add([croof], roof=P["terra"])
    # store wing (east): low stone, moss lean-to falling to the east, door + window to the street
    wing = (4, -10, 19, 2)
    WH = 8.0
    N_u = u_of(wing, "N", 0, 0, 0)
    for side in ("N", "S", "E"):
        rot, o, Lw = side_frame(wing, side, inset=t if side == "E" else 0)
        ops = []
        if side == "N":
            ops = [{"u": 5.0, "kind": "door", "w": 4.6, "spring": 5.2},
                   {"u": 11.0, "kind": "arch", "w": 2.8, "sill": 3.0, "spring": 5.6}]
        objs, glass = stone_wall(Lw, WH, 1.0, ops)
        sc.add(T(objs, rot, (o[0], o[1], 0)))
        sc.add(T(glass, rot, (o[0], o[1], 0)), kind="glass")
    for cx, cy, sx, sy in ((19, 2, 1, 1), (19, -10, 1, -1)):
        sc.add(quoins(cx, cy, WH, 0, sx, sy))
    wr = L.prism("wroof", [(3.6, WH + 3.2), (20.6, WH - 0.4), (20.6, WH + 0.3), (3.6, WH + 3.9)], (0, 0, 0),
                 K.X, K.Z, K.Y, -11.2, 3.2, t="roof")
    band([wr], WH - 1, WH + 5, 0.9)
    sc.add([wr], roof=P["slate"])
    sc.add([face_prism("wgN", [(4, WH), (19, WH), (19, WH + 0.2), (4, WH + 3.4)], -1.0, -0.2, "stone")])
    T([sc.groups[-1][0][0]], 0, (0, 2, 0))
    sc.add([face_prism("wgS", [(4, WH), (19, WH), (19, WH + 0.2), (4, WH + 3.4)], 0.2, 1.0, "stone")])
    T([sc.groups[-1][0][0]], 0, (0, -10, 0))
    kit(sc, "Awning", 15.0, 2.1, 7.2)
    kit(sc, "WallLamp", 6.0, 2.05, 6.4)
    # props: anvil (tagged Forge part goes here), quench trough, coal, grindstone, weapon rack, sign post, stock
    sc.add(anvil(-7, 2), part="Anvil")
    tro, wat = quench_trough(-3.0, -3.5)
    sc.add(tro)
    sc.add(wat)
    sc.add(coal_bin(-9.5, -10.0))
    sc.add(grindstone(-14.8, 8.4))
    sc.add(tool_rack(0.4, 8.6, 0), part="ToolRack")  # export name "ToolRack", NO WeaponRack tag (that tag hands out school weapons)
    sc.add(hanging_sign_post(-20.6, 12.4, anvil_board, rot=-90, h=10.0, arm=4.0))
    kit(sc, "Barrel", 20.6, 4.6, 0)
    kit(sc, "Crate", 20.8, 7.4, 0, 12)
    kit(sc, "Crate", 20.8, 7.4, 2.4, 40)
    kit(sc, "Barrel", -1.2, -9.0, 0, 30)
    sc.plan["doors"] += [("open front", (x0, y1), (x1, y1)), ("wing door", (6.7, 2), (11.3, 2))]
    sc.plan["npcs"].append(("Borin", -12, 6))
    sc.plan["tags"].append(("Anvil [Forge]", -7, 2))
    figure(sc, -12, 6, "Borin")
    sc.markers.append(("tag", "Anvil", -7, 2))
    # collision (H's spec): walls with door gaps, posts, roofs as sloped slabs, chimney, hearth, trough, anvil
    W_ = PLATE - 0.6
    sc.box("WallS", -18, -12, 0, 4, -10.8, W_)
    sc.box("WallW", -18, -12, 0, -16.8, 2, W_)
    sc.box("WallE_S", 2.8, -12, 0, 4, -3.3, W_)
    sc.box("WallE_N", 2.8, 1.3, 0, 4, 2, W_)
    sc.box("WallE_Lintel", 2.8, -3.3, 8.1, 4, 1.3, W_)
    for i, x in enumerate((-10.2, -3.6)):
        sc.box("Post%d" % (i + 1), x - 0.75, 0.5, 0, x + 0.75, 2, PLATE)
    sc.roof_slabs("Roof", hall, "y", math.radians(52), PLATE, 1.6, (1.4, 1.6))
    sc.slab("CanopyRoof", (0, 2, 11.1), (0, 12.6, 8.7), "x", -17.6, 3.6, 0.8)
    for i, x in enumerate((-16.4, -7.0, 2.4)):
        sc.box("CanopyPost%d" % (i + 1), x - 0.5, 11, 0, x + 0.5, 12, 7.9)
    sc.box("Chimney", -22.5, -8.3, 0, -17.9, -3.7, 36.6)
    sc.box("Hearth", -17, -9.8, 0, -12.3, -2.2, 4.5)
    sc.box("Trough", -4.8, -4.3, 0, -1.2, -2.7, 1.6)
    sc.box("Anvil", -8.2, 1.1, 0, -5.0, 2.9, 4.0)
    sc.box("WingN_W", 4, 1, 0, 6.7, 2, 8)
    sc.box("WingN_E", 11.3, 1, 0, 19, 2, 8)
    sc.box("WingN_Lintel", 6.7, 1, 7.5, 11.3, 2, 8)
    sc.box("WingS", 4, -10, 0, 19, -9, 8)
    sc.box("WingE", 18, -10, 0, 19, 2, 8)
    sc.slab("WingRoof", (3.6, 0, 11.9), (20.6, 0, 8.3), "y", -11.2, 3.2, 0.8)
    sc.spots = {"Borin (npc_smith_borin)": (-12, 6, 0), "Anvil part (tag Forge)": (-7, 2, 0)}
    return sc


def guild():
    """World anchor (-328, 224). Envelope x -358..-298, z 192..256 -> local x -30..30, y -32..32; front = east."""
    sc = Scene()
    sc.plan.update(envelope=(-30, -32, 30, 32), street=("E", 30), anchor=(-328, 224))
    hall = (-14, -26, 28, 14)
    sc.plan["rects"] += [("Hall (3 storeys)", hall), ("Tower", (-22, 8, -10, 20))]
    t = 1.5
    GH = 16.0
    E_u = lambda wy: u_of(hall, "E", t, 28, wy)  # noqa: E731
    stone_storey(sc, hall, GH, t, {
        "E": [{"u": E_u(-6), "kind": "door", "w": 12.0, "spring": 6.0},
              {"u": E_u(8), "kind": "arch", "w": 3.4, "sill": 4.5, "spring": 9.5},
              {"u": E_u(-20), "kind": "arch", "w": 3.4, "sill": 4.5, "spring": 9.5}],
        "N": [{"u": u, "kind": "arch", "w": 3.6, "sill": 4.5, "spring": 10.0} for u in (12, 22, 32)],
        "S": [{"u": u, "kind": "arch", "w": 3.6, "sill": 4.5, "spring": 10.0} for u in (6, 16, 26, 36)],
        "W": [{"u": u, "kind": "arch", "w": 3.4, "sill": 4.5, "spring": 9.5} for u in (12, 28)],
    })
    # emblem over the door, banners either side, wall lamps
    rot, o, Lw = side_frame(hall, "E", inset=t)
    deco = emblem_disc(E_u(-6), 14.25, r=1.15)
    for wy in (2.8, -14.8):
        deco += banner_cloth(E_u(wy), 14.2, w=3.0, h=8.5)
    sc.add(T(deco, rot, (o[0], o[1], 0)))
    UZ, UH = GH, 10.0
    timber_storey(sc, hall, UH, 1.0, {
        "E": [E_u(8), E_u(-20)],
        "N": [12, 22, 32], "S": [6, 16, 26, 36], "W": [12, 28]}, z0=UZ,
        boxes_by_side={"N": (22,), "S": (16, 26)})
    # balcony door + balcony over the entrance (timber deck on curved brackets, vertical-board balustrade)
    bal = []
    bal.append(bx("deck", 28, -11.5, UZ - 0.2, 31.8, -0.5, UZ + 0.5, "plankv", bevel=0.05))
    for wy in (-10.8, -1.2):
        poly = curved((0.15, UZ - 3.0), (3.6, UZ - 0.2), (0.15, UZ - 0.2), 0.5)
        k = side_prism("bk", [(y_, z_) for y_, z_ in poly], -0.3, 0.3, "beam")
        T([k], -90, (28, wy, 0))
        bal.append(k)
    for wy in [-11.3 + i * 0.75 for i in range(15)]:
        bal.append(bx("bal", 31.35, wy - 0.18, UZ + 0.5, 31.7, wy + 0.18, UZ + 3.3, "oak"))
    for wx in [28.4 + i * 0.75 for i in range(4)]:
        for wy in (-11.4, -0.6):
            bal.append(bx("bals", wx - 0.18, wy - 0.17, UZ + 0.5, wx + 0.18, wy + 0.17, UZ + 3.3, "oak"))
    bal += [bx("rail", 31.2, -11.6, UZ + 3.3, 31.85, -0.4, UZ + 3.8, "beam"),
            bx("railN", 28, -0.8, UZ + 3.3, 31.85, -0.3, UZ + 3.8, "beam"),
            bx("railS", 28, -11.7, UZ + 3.3, 31.85, -11.2, UZ + 3.8, "beam")]
    # tall balcony doorway in the upper wall (dark recess + frame)
    bal += [bx("bdoor", 27.2, -8.2, UZ + 0.5, 28.06, -3.8, UZ + 7.5, "recess"),
            bx("bdf1", 27.9, -8.7, UZ + 0.5, 28.2, -8.2, UZ + 8.0, "beam"),
            bx("bdf2", 27.9, -3.8, UZ + 0.5, 28.2, -3.3, UZ + 8.0, "beam"),
            bx("bdf3", 27.9, -8.7, UZ + 7.5, 28.2, -3.3, UZ + 8.1, "beam")]
    sc.add(bal)
    PLATE = UZ + UH
    rise = gable_roof(sc, hall, "x", math.radians(45), PLATE, P["slate"], eave=2.0, over=(1.8, 2.2))
    add_gable(sc, hall, "E", rise, PLATE, win_r=2.4, collar_frac=0.3)
    add_gable(sc, hall, "W", rise, PLATE, win_r=2.0, collar_frac=0.3)
    chimney(sc, 14, -16.5, PLATE + 6.0, 16.0, w0=3.0, w1=2.6)
    # tower (NW): stone to 34, open timber lookout, squat pyramid roof, pennant pole
    tw = (-22, 8, -10, 20)
    TH = 50.0
    stone_storey(sc, tw, TH, 1.3, {
        "N": [{"u": 6, "kind": "arch", "w": 2.2, "sill": u, "spring": u + 3.4} for u in (8.0, 20.0, 32.0, 42.0)],
        "W": [{"u": 6, "kind": "arch", "w": 2.2, "sill": u, "spring": u + 3.4} for u in (8.0, 20.0, 32.0, 42.0)],
        "E": [{"u": 3.2, "kind": "arch", "w": 2.2, "sill": 40.0, "spring": 43.4}],
        "S": [{"u": 6, "kind": "round", "w": 2.6, "cz": 40.0}],
    })
    lk = []
    LZ, LH = TH, 7.0
    for x, y in ((-21.4, 19.4), (-10.6, 19.4), (-10.6, 8.6), (-21.4, 8.6), (-16, 19.4), (-16, 8.6), (-21.4, 14),
                 (-10.6, 14)):
        lk.append(bx("lp", x - 0.55, y - 0.55, LZ, x + 0.55, y + 0.55, LZ + LH, "beam", bevel=0.08))
    lk += [bx("lfloor", -22.4, 7.6, LZ - 0.3, -9.6, 20.4, LZ + 0.4, "beam", bevel=0.1),
           bx("lhead", -22.3, 7.7, LZ + LH - 0.8, -9.7, 20.3, LZ + LH, "beam", bevel=0.1)]
    for (xa, ya, xb, yb) in ((-22, 19.6, -10, 20.1), (-22, 7.9, -10, 8.4), (-22.1, 8, -21.6, 20), (-10.4, 8, -9.9, 20)):
        lk.append(bx("lrail", xa, ya, LZ + 2.6, xb, yb, LZ + 3.1, "beam"))
        n = int(max(xb - xa, yb - ya) / 0.8)
        for i in range(1, n):
            if xb - xa > yb - ya:
                xx = xa + (xb - xa) * i / n
                lk.append(bx("lb", xx - 0.15, ya, LZ + 0.4, xx + 0.15, yb, LZ + 2.6, "oak"))
            else:
                yy = ya + (yb - ya) * i / n
                lk.append(bx("lb", xa, yy - 0.15, LZ + 0.4, xb, yy + 0.15, LZ + 2.6, "oak"))
    sc.add(lk)
    top = pyramid_roof(sc, (-22, 8, -10, 20), LZ + LH, math.radians(36), P["slate"], eave=1.6)
    pole_z = LZ + LH + top
    sc.add([cyl("pole", (-16, 14, pole_z - 0.5), 0.15, 6.5, "iron", segs=6),
            face_prism("pennant", [(0.0, 0.0), (3.6, -0.7), (0.0, -1.6)], -0.06, 0.06, "banner")])
    T([sc.groups[-1][0][-1]], 0, (-15.85, 14, pole_z + 5.6))
    # forecourt hint: steps-free threshold, two planters by the door
    if not EXPORT:  # preview dressing only; H dresses the forecourt
        kit(sc, "Planter", 31.5, 3.5, 0)
        kit(sc, "Planter", 31.5, -15.5, 0)
    sc.plan["doors"].append(("door 12", (28, 0), (28, -12)))
    sc.plan["npcs"].append(("Rhea", 23, 5))
    sc.plan["tags"].append(("Registrar desk", 24.8, 2.1))
    figure(sc, 23, 5, "Rhea")
    sc.markers.append(("tag", "Desk", 24.8, 2.1))
    # registrar desk: separate named part (H moves the GuildRegistrar tag onto it); top 3.2 x 2.4 at z 4.5
    dk = [bx("dbase", 23.0, 0.7, 0, 26.5, 3.5, 0.45, "beam", bevel=0.06),
          bx("dbody", 23.3, 1.0, 0.45, 26.4, 3.2, 4.1, "planks_h", bevel=0.05),
          bx("dtrim", 23.25, 0.95, 3.6, 26.45, 3.25, 3.8, "gold"),
          bx("dtop", 23.2, 0.9, 4.1, 26.5, 3.3, 4.5, "walnut", bevel=0.06),
          bx("book", 24.1, 1.5, 4.5, 25.4, 2.5, 4.75, "rust", bevel=0.03),
          bx("pages", 24.15, 1.55, 4.75, 25.35, 2.45, 4.82, "cloth"),
          cyl("ink", (25.9, 2.8, 4.5), 0.22, 0.4, "iron", segs=8)]
    sc.add(dk, part="RegistrarDesk")
    sc.box("WallN", -14, 12.5, 0, 28, 14, PLATE)
    sc.box("WallS", -14, -26, 0, 28, -24.5, PLATE)
    sc.box("WallW", -14, -26, 0, -12.5, 14, PLATE)
    sc.box("WallE_S", 26.5, -26, 0, 28, -12, PLATE)
    sc.box("WallE_N", 26.5, 0, 0, 28, 14, PLATE)
    sc.box("WallE_Lintel", 26.5, -12, 12, 28, 0, PLATE)
    sc.box("Tower", -22, 8, 0, -10, 20, LZ + LH)
    sc.roof_slabs("Roof", hall, "x", math.radians(45), PLATE, 2.0, (1.8, 2.2))
    sc.box("Chimney", 12.5, -18, PLATE + 6, 15.5, -15, PLATE + 22.6)
    sc.box("RegistrarDesk", 23.0, 0.7, 0, 26.5, 3.5, 4.5)
    sc.spots = {"Rhea (npc_guildmaster_rhea)": (23, 5, 0), "RegistrarDesk top (tag GuildRegistrar)": (24.85, 2.1, 4.5),
                "Door opening centre (12 wide)": (28, -6, 0)}
    return sc


def tavern():
    """World anchor (-160, 268). Envelope x -184..-136, z 248..288 -> local x -24..24, y -20..20; street north."""
    sc = Scene()
    sc.plan.update(envelope=(-24, -20, 24, 20), street=("N", 20), anchor=(-160, 268))
    rect = (-18, -14, 20, 16)
    sc.plan["rects"] += [("Tavern", rect), ("Porch", (-16, 16, 18, 20.2))]
    t = 1.2
    GH = 13.0
    N_u = lambda wx: u_of(rect, "N", 0, wx, 16)  # noqa: E731
    stone_storey(sc, rect, GH, t, {
        "N": [{"u": N_u(1.0), "kind": "door", "w": 9.0, "spring": 7.0}] +
             [{"u": N_u(x), "kind": "arch", "w": 3.2, "sill": 3.6, "spring": 7.2} for x in (-13.5, -8.5, 10.5, 15.5)],
        "S": [{"u": u, "kind": "arch", "w": 3.2, "sill": 3.6, "spring": 7.2} for u in (8, 19, 30)],
        "E": [{"u": u, "kind": "arch", "w": 3.2, "sill": 3.6, "spring": 7.2} for u in (8, 20)],
        "W": [{"u": u, "kind": "arch", "w": 3.2, "sill": 3.6, "spring": 7.2} for u in (10, 22)],
    })
    JO = 1.0
    jetty_ring(sc, rect, JO, GH, t)
    up = (rect[0] - JO, rect[1] - JO, rect[2] + JO, rect[3] + JO)
    UZ, UH = GH + 1.0, 9.0
    Nu = lambda wx: u_of(up, "N", 0, wx, up[3])  # noqa: E731
    timber_storey(sc, up, UH, 1.0, {
        "N": [Nu(x) for x in (-13.5, 1, 15.5)], "S": [6, 15, 25, 34], "E": [9, 23], "W": [9, 23]}, z0=UZ,
        boxes_by_side={"N": (Nu(-13.5), Nu(15.5))})
    PLATE = UZ + UH
    rise = gable_roof(sc, up, "x", math.radians(50), PLATE, P["terra"], eave=2.0, over=(1.8, 1.8))
    add_gable(sc, up, "E", rise, PLATE)
    add_gable(sc, up, "W", rise, PLATE)
    # front cross-gable over the door (ridge along y), with its own gable and the round window
    cg = (-6.5, 2.0, 8.5, up[3])
    crise = gable_roof(sc, cg, "y", math.radians(52), PLATE, P["terra"], eave=1.6, over=(0.0, 2.0),
                       barge=(False, True))
    add_gable(sc, cg, "N", crise, PLATE, win_r=1.6, collar_frac=0.34)
    # hero sign: iron bracket on the upper front, a big hanging tankard above the porch roof
    sx_, arm_z = -6.0, UZ + 7.0
    brk = [bx("plate", sx_ - 0.4, up[3], arm_z - 4.0, sx_ + 0.4, up[3] + 0.25, arm_z + 0.4, "iron"),
           bx("arm", sx_ - 0.2, up[3], arm_z, sx_ + 0.2, up[3] + 6.0, arm_z + 0.4, "iron")]
    poly = curved((up[3] + 0.2, arm_z - 3.2), (up[3] + 4.2, arm_z), (up[3] + 0.2, arm_z), 0.22)
    brk.append(side_prism("scroll", poly, sx_ - 0.1, sx_ + 0.1, "iron"))
    for yy in (up[3] + 3.2, up[3] + 5.2):
        brk.append(bx("chain", sx_ - 0.05, yy - 0.05, arm_z - 1.4, sx_ + 0.05, yy + 0.05, arm_z, "iron"))
    tk = tankard_sign(0.0, 0.0)
    for o in tk:
        L.transform(o, Matrix.Scale(1.7, 4))
    T(tk, 0, (sx_, up[3] + 4.2, arm_z - 0.6))
    sc.add(brk + tk)
    # porch: deck, posts, lean-to roof under the jetty, vertical-board railing (open at the door)
    po = [bx("deck", -16.4, 16, 0, 18.4, 20.2, 0.6, "plank", bevel=0.05)]
    pz_top = 11.2
    pxs = (-16.0, -10.0, -4.6, 6.6, 12.0, 18.0)
    for x in pxs:
        po.append(bx("ppost", x - 0.45, 19.3, 0.6, x + 0.45, 20.2, pz_top - 0.6, "beam", bevel=0.08))
    po.append(bx("pbeam", -16.6, 19.2, pz_top - 0.9, 18.6, 20.3, pz_top - 0.1, "beam", bevel=0.08))
    for x in pxs:
        for d in (-1, 1):
            if (x == pxs[0] and d < 0) or (x == pxs[-1] and d > 0):
                continue
            poly = curved((x + d * 0.45, pz_top - 2.4), (x + d * 2.0, pz_top - 0.9), (x + d * 0.45, pz_top - 0.9), 0.36)
            po.append(face_prism("pbr", poly, 19.4, 20.1, "beam"))
    for a, b in ((-16.0, -4.6), (6.6, 18.0)):
        po.append(bx("prail", a, 19.45, 3.0, b, 20.05, 3.4, "beam"))
        n = int((b - a) / 0.7)
        for i in range(1, n):
            xx = a + (b - a) * i / n
            po.append(bx("pboard", xx - 0.2, 19.55, 0.6, xx + 0.2, 19.95, 3.0, "oak"))
    sc.add(po)
    pr = L.prism("porchroof", [(16.6, 13.2), (21.4, 10.9), (21.4, 11.5), (16.6, 13.8)], (0, 0, 0), K.Y, K.Z, K.X,
                 -17.2, 19.2, t="roof")
    band([pr], 10.0, 14.0, 0.9)
    sc.add([pr], roof=P["terra"])
    # keg tables with stools on the porch, lamps, chimneys, clutter
    for x in (-12.6, 14.6):
        kit(sc, "Barrel", x, 17.9, 0.6)
        for d in (-1.9, 1.9):
            sc.add([cyl("stool", (x + d, 17.9, 0.6), 0.55, 1.9, "stool", segs=8),
                    cyl("seat", (x + d, 17.9, 2.4), 0.75, 0.3, "oak", segs=8)])
    for x in (-5.6, 7.6):
        kit(sc, "WallLamp", x, 16.05, 7.2)
    if not EXPORT:  # H places street lamps
        kit(sc, "StreetLamp", -21.5, 19.0, 0, 0)
    chimney(sc, -11.0, -6.0, PLATE + 6.5, 16.0, w0=3.0, w1=2.6)
    chimney(sc, 13.0, -6.5, PLATE + 6.0, 15.0, w0=2.8, w1=2.4)
    kit(sc, "Barrel", 21.5, 8.0, 0, 20)
    kit(sc, "Barrel", 21.8, 4.9, 0, 0)
    kit(sc, "Crate", 21.3, 1.5, 0, 8)
    kit(sc, "Sacks", 21.6, -2.0, 0, 90)
    # bar counter inside (decorative; H keeps the real one): along y -9, x -12..14
    sc.add([bx("bar", -12, -10, 0, 14, -8, 4.4, "planks_h", bevel=0.05),
            bx("bartop", -12.3, -10.2, 4.4, 14.3, -7.7, 4.8, "walnut", bevel=0.05),
            bx("barfoot", -12.1, -8.15, 0, 14.1, -7.85, 0.6, "beam")], part="BarCounter")
    sc.plan["doors"].append(("door 9", (-3.5, 16), (5.5, 16)))
    sc.plan["tags"].append(("Tankard sign", -6, 21.2))
    sc.plan["npcs"].append(("Tom", -15, -9.5))
    sc.plan["tags"].append(("Bar counter", 1, -9))
    figure(sc, -15, -9.5, "Tom")
    sc.box("WallN_W", -18, 14.8, 0, -3.5, 16, GH)
    sc.box("WallN_E", 5.5, 14.8, 0, 20, 16, GH)
    sc.box("WallN_Lintel", -3.5, 14.8, 11.5, 5.5, 16, GH)
    sc.box("WallS", -18, -14, 0, 20, -12.8, GH)
    sc.box("WallE", 18.8, -14, 0, 20, 16, GH)
    sc.box("WallW", -18, -14, 0, -16.8, 16, GH)
    sc.box("UpperN", -19, 16, GH, 21, 17, PLATE)
    sc.box("UpperS", -19, -15, GH, 21, -14, PLATE)
    sc.box("UpperE", 20, -15, GH, 21, 17, PLATE)
    sc.box("UpperW", -19, -15, GH, -18, 17, PLATE)
    sc.roof_slabs("Roof", up, "x", math.radians(50), PLATE, 2.0, (1.8, 1.8))
    sc.box("PorchDeck", -16.4, 16, 0, 18.4, 20.2, 0.6)
    for i, x in enumerate(pxs):
        sc.box("PorchPost%d" % (i + 1), x - 0.45, 19.3, 0.6, x + 0.45, 20.2, pz_top - 0.6)
    sc.slab("PorchRoof", (0, 16.6, 13.8), (0, 21.4, 11.5), "x", -17.2, 19.2, 0.6)
    sc.box("RailW", -16.0, 19.45, 0.6, -4.6, 20.05, 3.4)
    sc.box("RailE", 6.6, 19.45, 0.6, 18.0, 20.05, 3.4)
    sc.box("BarCounter", -12.3, -10.2, 0, 14.3, -7.7, 4.8)
    sc.spots = {"Tom (npc_innkeeper_tom)": (-15, -9.5, 0), "BarCounter top centre": (1, -8.95, 4.8),
                "Door opening centre (9 wide)": (1, 16, 0)}
    return sc


# ------------------------------------------------------------------ paint + render
def finish(sc):
    out = []
    for objs, roof, kind, part in sc.groups:
        fn = K.stave_patch(K.paint_fn(roof))
        for ob in objs:
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            bm.to_mesh(ob.data)
            bm.free()
            L.paint(ob, fn, rng, var=0.03)
            out.append((ob, kind, part))
    return out


def vc_material(name, emit=0.0, gloss=False, tint=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    gam = nt.nodes.new("ShaderNodeGamma")
    gam.inputs[1].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gam.inputs[0])
    nt.links.new(gam.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.25 if gloss else 0.9
    if emit:
        if tint:
            bsdf.inputs["Emission Color"].default_value = tint
        else:
            nt.links.new(gam.outputs[0], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


def srgb_lin(c):
    return tuple(((x / 255) / 12.92 if x / 255 <= 0.04045 else ((x / 255 + 0.055) / 1.055) ** 2.4) for x in c)


def stage(sc, painted):
    mats = {"solid": vc_material("kit"), "glow": vc_material("glow", emit=4.0),
            "glass": vc_material("glass", emit=0.6, gloss=True, tint=(1.0, 0.62, 0.28, 1.0))}
    for ob, kind, _ in painted:
        ob.data.materials.clear()
        ob.data.materials.append(mats[kind])
    scene = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, 0))
    g = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((150, 140, 118)), 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    g.data.materials.append(gm)
    side, edge = sc.plan["street"]
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0.02))
    st = bpy.context.object
    if side in ("N", "S"):
        st.location = (0, edge + (9 if side == "N" else -9), 0.02)
        st.scale = (300, 18, 1)
    else:
        st.location = (edge + (9 if side == "E" else -9), 0, 0.02)
        st.scale = (18, 300, 1)
    sm = bpy.data.materials.new("street")
    sm.use_nodes = True
    sm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((178, 168, 150)), 1)
    st.data.materials.append(sm)
    # markers: avatar-height figures for NPC spots (green), orange discs for tagged parts
    fm = bpy.data.materials.new("npc")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((46, 120, 70)), 1)
    tm = bpy.data.materials.new("tagm")
    tm.use_nodes = True
    tm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((240, 150, 40)), 1)
    tm.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (*srgb_lin((240, 150, 40)), 1)
    tm.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 1.5
    for kind, label, x, y in sc.markers:
        if kind == "npc":
            bpy.ops.mesh.primitive_cylinder_add(radius=0.9, depth=3.6, location=(x, y, 1.8))
            a = bpy.context.object
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.8, location=(x, y, 4.5))
            b = bpy.context.object
            for o in (a, b):
                o.data.materials.append(fm)
        else:
            bpy.ops.mesh.primitive_cylinder_add(radius=1.6, depth=0.12, location=(x, y, 0.08))
            bpy.context.object.data.materials.append(tm)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 4.0
    sun.color = (1.0, 0.92, 0.8)
    sun.angle = math.radians(3)
    so = bpy.data.objects.new("sun", sun)
    scene.collection.objects.link(so)
    so.rotation_euler = (math.radians(50), math.radians(10), math.radians(140))
    w = bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb_lin((168, 196, 222)), 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.95
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 1000
    scene.view_settings.view_transform = "Standard"
    try:
        scene.eevee.taa_render_samples = 48
    except AttributeError:
        pass
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def shoot(cam, loc, look, path):
    cam.location = loc
    d = Vector(look) - Vector(loc)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDER", path)


MODEL_NAME = {"forge": "Forge", "guild": "AdventurersGuild", "tavern": "Tavern"}
TAG_PART = {"Roof": ("roof", "ridge"),
            "Stone": ("stone", "accent", "quoin", "plinth", "vous", "recess", "sand_lt", "sand", "course"),
            "Plaster": ("plaster", "precess")}
MAX_TRIS = 15000


def rbx(v):  # Blender local -> Roblox local (x, z, -y)
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def export_building(name, sc, painted, out_dir):
    """Join painted objects into MeshParts (named gameplay parts kept apart, max MAX_TRIS each), export one GLB, and
    write <Name>.json with part centres, collision boxes and spots in Roblox local axes (origin = anchor, ground)."""
    groups = {}
    for ob, kind, part in painted:
        key = part
        if not key:
            if kind in ("glass", "glow"):
                key = kind.capitalize()
            else:
                tg = ob.data.materials[0].name[4:].rstrip("0123456789") if ob.data.materials else ""
                key = next((k for k, tags in TAG_PART.items() if tg in tags), "Timber" if tg in (
                    "beam", "oak", "plank", "plankv", "planks_h", "stave", "stool", "walnut", "oak_lt") else "Trim")
        groups.setdefault(key, []).append(ob)
    final = []
    for key, objs in groups.items():
        chunks, cur, n = [], [], 0
        for ob in objs:
            t = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            if cur and n + t > MAX_TRIS:
                chunks.append(cur)
                cur, n = [], 0
            cur.append(ob)
            n += t
        chunks.append(cur)
        for i, ch in enumerate(chunks):
            nm = key if i == 0 else "%s%d" % (key, i + 1)
            ob = L.join(ch, nm) if len(ch) > 1 else ch[0]
            ob.name = nm
            ob.data.name = nm
            final.append(ob)
    mname = MODEL_NAME[name]
    path = os.path.join(out_dir, "Landmark_%s.glb" % mname)
    L.export(final, path, mname)
    parts = {}
    for ob in final:
        mn, mx = L.bbox([ob])
        parts[ob.name] = {"tris": len(ob.data.polygons), "centre": rbx((mn + mx) / 2),
                          "size": [round(mx.x - mn.x, 3), round(mx.z - mn.z, 3), round(mx.y - mn.y, 3)]}
    mn, mx = L.bbox(final)
    coll = []
    for nm, c, (ux, uy, uz), (sx, sy, sz) in sc.coll:
        coll.append({"name": nm, "pos": rbx(c), "right": rbx(ux), "up": rbx(uz),
                     "size": [round(sx, 3), round(sz, 3), round(sy, 3)]})
    man = {"model": mname, "file": os.path.basename(path), "anchor_world_xz": list(sc.plan["anchor"]),
           "bbox_min": [round(mn.x, 3), round(mn.z, 3), round(-mx.y, 3)],
           "bbox_max": [round(mx.x, 3), round(mx.z, 3), round(-mn.y, 3)],
           "tris": sum(p["tris"] for p in parts.values()), "parts": parts, "collision": coll,
           "spots": {k: rbx(v) for k, v in sc.spots.items()}}
    json.dump(man, open(os.path.join(out_dir, "Landmark_%s.json" % mname), "w"), indent=1)
    print("EXPORT", mname, man["tris"], {k: v["tris"] for k, v in parts.items()}, "collision", len(coll))


BUILD = {"forge": forge, "guild": guild, "tavern": tavern}
VIEWS = {  # (front cam, look), (back cam, look)
    "forge": (((34, 62, 20), (-3, 0, 15)), ((-58, -56, 34), (0, 0, 16))),
    "guild": (((104, -66, 36), (4, -4, 25)), ((-84, 82, 50), (-6, 2, 27))),
    "tavern": (((58, 82, 26), (-1, 1, 17)), ((-66, -68, 40), (0, 0, 18))),
}
def main():
    plans_path = os.path.join(OUT, "plans.json")
    plans = json.load(open(plans_path)) if os.path.exists(plans_path) else {}
    for name in WHICH:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(17)
        rng.seed(17)
        sc = BUILD[name]()
        painted = finish(sc)
        tris = 0
        for ob, _, _ in painted:
            tris += sum(len(p.vertices) - 2 for p in ob.data.polygons)
        sc.plan["tris_preview"] = tris
        if EXPORT:
            os.makedirs(EXPORT, exist_ok=True)
            export_building(name, sc, painted, EXPORT)
            continue
        plans[name] = sc.plan
        cam = stage(sc, painted)
        (f, fl), (b, bl) = VIEWS[name]
        shoot(cam, f, fl, os.path.join(OUT, name + "-front.png"))
        shoot(cam, b, bl, os.path.join(OUT, name + "-back.png"))
        print("DONE", name, "objects", len(painted), "tris", tris)
    json.dump(plans, open(plans_path, "w"), indent=1)


if __name__ == "__main__":
    main()
