"""Greenhaven modular house kit for FRONTIER: LEGENDS ("Stylized Heroic Fantasy", review 2026-12 §5-6).

Builds every kit piece and writes one GLB per piece plus kit-manifest.json:
    blender --background --factory-startup --python tools/blender/town_kit.py -- <out_dir> [piece ...]

Style: big simple shapes, chunky bevelled beams, flat painted vertex colours (sRGB in COLOR_0, like the forest
props), review palette. Owner rules: timber is only vertical posts, horizontal plates and single CURVED braces
(no diagonals, no X); windows are arched, round or square with ONE vertical mullion (no cross or diamond panes);
iron straps horizontal only; no religious symbols.

Grid (agreed with H's town spec, H-environment.md "Greenhaven art direction" §4, adjusted for the review's
door and roof proportions):
  * bay 8 studs wide;
  * ground floor: stone, 11 tall, wall 1.0 thick, plinth 1.2 tall and 0.3 proud; corner = 1x1 quoin column, so a
    2-bay house is 18 wide;
  * jetty ring: 1 tall, projects 1.0 on every side (sill beam, joist ends, curved knee braces below);
  * upper floor: timber and plaster, 8 tall; the upper corner block is 2x2, so the upper footprint of a 2-bay
    house is 20 x 20;
  * roof: span 20 (outer faces of the upper walls), pitch 57 degrees, eaves 1.8 out with a thick edge;
    ridge 15.4 above the wall plate, i.e. the roof is about 45% of a 2-storey house.

Every piece is modelled with its outer face towards Blender +Y (Roblox -Z after import) and its SNAP POINT at the
Blender origin:
  * wall, jetty and window/door pieces: bottom of the outer wall face, at the bay centre;
  * corners: the outer corner where the two outer faces meet (the corner sits at -X/-Y of it, i.e. it is the
    front-RIGHT corner as built; rotate for the others);
  * roof pieces: on the ridge line, at wall-plate height (top of the upper walls), at the start of the piece;
  * fittings and props: bottom centre (wall-mounted fittings: bottom centre of the wall plate, on the wall face).
kit-manifest.json gives each piece's size and the snap point relative to its bounding-box bottom centre, in Roblox
axes (X right, Y up, Z = back; the asset front is -Z), because Roblox re-centres a MeshPart on its bounding box.
"""

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(args[0] if args else "models/town")
ONLY = set(args[1:])

# ------------------------------------------------------------------ grid
BAY = 8.0
G_H, G_T, PLINTH_H, PLINTH_OUT = 11.0, 1.0, 1.2, 0.3
J_H, J_OUT = 1.0, 1.0
U_H, U_T = 8.0, 0.8
SPAN = 20.0
PITCH = math.radians(57)
EAVE = 1.8
ROOF_T = 0.9
TAN = math.tan(PITCH)
RIDGE = SPAN / 2 * TAN


def hexc(h):
    h = h.lstrip("#")
    return L.C(int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


PAL = {
    "sand": hexc("C9B79C"), "sand_lt": hexc("D8CAB2"), "sand_dk": hexc("B29F83"),
    "plaster": hexc("E8DCC4"), "plaster_dk": hexc("D8C9AC"),
    "plinth": hexc("8C8273"), "plinth_dk": hexc("766D60"),
    "walnut": hexc("5A3E2B"), "oak": hexc("9A6E45"), "oak_lt": hexc("AE8155"),
    "slate": hexc("4A5A78"), "terra": hexc("B0573A"), "moss": hexc("5E7A3A"),
    "iron": L.C(46, 44, 44), "glass": L.C(60, 70, 66), "glow": L.C(255, 186, 96),
    "shadow": hexc("3B3F5C"),
    "cloth": L.C(230, 220, 196), "rust": L.C(160, 84, 56), "teal": L.C(52, 92, 96),
    "burlap": L.C(194, 168, 120), "leaf": hexc("6E9E3F"), "leaf_dk": hexc("3F6B2E"),
    "fl_red": L.C(200, 70, 60), "fl_purple": L.C(150, 110, 200), "fl_white": L.C(240, 236, 220),
    "fl_yellow": L.C(240, 200, 80), "soil": L.C(90, 66, 48), "pot": hexc("B0573A"),
}

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


# ------------------------------------------------------------------ helpers
def bx(name, x0, y0, z0, x1, y1, z1, t, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((x0 + (v.co.x + 0.5) * (x1 - x0), y0 + (v.co.y + 0.5) * (y1 - y0),
                       z0 + (v.co.z + 0.5) * (z1 - z0)))
    ob = L.obj_from_bm(bm, name, t)
    if bevel:
        bevel_ob(ob, bevel)
    return ob


def bevel_ob(ob, w):
    m = ob.modifiers.new("bev", "BEVEL")
    m.width = w
    m.segments = 1
    m.limit_method = "ANGLE"
    L.activate(ob)
    bpy.ops.object.modifier_apply(modifier=m.name)


def cyl(name, c, r, h, t, segs=16, axis="Z", r2=None):
    """Cylinder (or cone frustum with r2) from c along axis by h."""
    prof = [(r, 0.0), (r2 if r2 is not None else r, h)]
    ob = L.lathe(name, prof, segs, t=t)
    if axis == "X":
        L.transform(ob, Matrix.Rotation(math.radians(90), 4, "Y"))
    elif axis == "Y":
        L.transform(ob, Matrix.Rotation(math.radians(-90), 4, "X"))
    L.transform(ob, Matrix.Translation(Vector(c)))
    return ob


def arch_poly(w, z0, spring, n=12, cx=0.0):
    r = w / 2
    pts = [(cx - r, z0), (cx + r, z0), (cx + r, spring)]
    for i in range(1, n):
        a = math.pi * i / n
        pts.append((cx + r * math.cos(a), spring + r * math.sin(a)))
    pts.append((cx - r, spring))
    return pts


def face_prism(name, poly, y0, y1, t):
    """2D polygon in the wall plane (x, z), extruded along Y from y0 to y1."""
    return L.prism(name, poly, (0, 0, 0), X, Z, Y, y0, y1, t=t)


def side_prism(name, poly, x0, x1, t):
    """2D polygon in the side plane (y, z), extruded along X."""
    return L.prism(name, poly, (0, 0, 0), Y, Z, X, x0, x1, t=t)


def curved(p0, p1, ctrl, thick, n=8):
    """Polygon of a curved timber of the given thickness along a quadratic bezier (2D points)."""
    pts = L.bezier(Vector((p0[0], p0[1], 0)), Vector((ctrl[0], ctrl[1], 0)), Vector((p1[0], p1[1], 0)), n)
    left, right = [], []
    for i, p in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, n - 1)]
        d = (b - a).normalized()
        nrm = Vector((-d.y, d.x, 0))
        left.append(tuple((p + nrm * thick / 2)[:2]))
        right.append(tuple((p - nrm * thick / 2)[:2]))
    return left + list(reversed(right))


def voussoirs(cx, spring, r_in, r_out, y0, y1, n=7, t="vous"):
    out = []
    gap = math.radians(2.5)
    for i in range(n):
        a0 = math.pi * i / n + (gap if i else 0)
        a1 = math.pi * (i + 1) / n - (gap if i < n - 1 else 0)
        k = 4
        outer = [(cx + r_out * math.cos(a0 + (a1 - a0) * j / k), spring + r_out * math.sin(a0 + (a1 - a0) * j / k))
                 for j in range(k + 1)]
        inner = [(cx + r_in * math.cos(a1 - (a1 - a0) * j / k), spring + r_in * math.sin(a1 - (a1 - a0) * j / k))
                 for j in range(k + 1)]
        out.append(face_prism("v%d" % i, outer + inner, y0, y1, t + ("" if i % 2 else "2")))
    return out


rng = random.Random(7)


# ------------------------------------------------------------------ painting
def paint_fn(roof_col=None):
    def fn(c, n, tg):
        base = tg.rstrip("0123456789")
        if base in ("vous", "vous2"):
            col = PAL["sand_lt"] if tg.endswith("2") else PAL["sand"]
        elif base == "stone":
            # big painted patches, warmer and lighter higher up
            f = L.smooth_noise((c.x * 0.22, c.z * 0.3, c.y * 0.22))
            col = L.mix(PAL["sand_dk"], PAL["sand_lt"], 0.5 + 0.55 * f)
        elif base == "accent":
            col = rng.choice((PAL["sand_lt"], PAL["sand_dk"], L.mix(PAL["sand"], PAL["plinth"], 0.3)))
        elif base == "quoin":
            col = PAL["sand_lt"] if int(math.floor(c.z / 1.4)) % 2 == 0 else PAL["sand"]
        elif base == "plinth":
            col = L.mix(PAL["plinth_dk"], PAL["plinth"], 0.5 + 0.5 * L.smooth_noise((c.x * 0.4, c.y * 0.4, 3.0)))
        elif base == "plaster":
            f = L.smooth_noise((c.x * 0.18, c.z * 0.25, c.y * 0.18 + 9))
            col = L.mix(PAL["plaster_dk"], PAL["plaster"], 0.55 + 0.5 * f)
        elif base == "beam":
            col = PAL["walnut"]
        elif base == "oak":
            col = PAL["oak"]
        elif base == "plank":
            col = PAL["oak"] if int(math.floor((c.x + 50) / 0.7)) % 2 else PAL["oak_lt"]
        elif base == "plankv":  # planks along Y (side view)
            col = PAL["oak"] if int(math.floor((c.y + 50) / 0.7)) % 2 else PAL["oak_lt"]
        elif base == "planks_h":
            col = PAL["oak"] if int(math.floor((c.z + 50) / 0.6)) % 2 else PAL["oak_lt"]
        elif base == "roof":
            rc = roof_col or PAL["slate"]
            if abs(n.z) < 0.35:  # thick eave and verge edges
                return L.shade(rc, 0.62)
            band = int(math.floor((c.z + 100) / 1.05)) % 2
            col = L.shade(rc, 1.07 if band else 0.93)
            col = L.shade(col, 1.0 + 0.05 * L.smooth_noise((c.x * 0.3, c.y * 0.3, c.z * 0.3)))
        elif base == "ridge":
            col = L.shade(roof_col or PAL["slate"], 0.72)
        elif base == "iron":
            col = PAL["iron"]
        elif base == "glass":
            col = PAL["glass"]
        elif base == "glow":
            col = PAL["glow"]
        elif base == "canopy":
            col = PAL["leaf"]
            if n.z > 0.45:
                col = L.mix(PAL["leaf"], hexc("9BC255"), min(1.0, (n.z - 0.45) * 2.2))
            elif n.z < -0.2:
                col = L.mix(PAL["leaf"], PAL["leaf_dk"], min(1.0, (-n.z - 0.2) * 2.5))
            return col
        elif base == "recess":  # inside of openings: cool shadow, not black
            col = L.mix(PAL["sand_dk"], PAL["shadow"], 0.45)
        elif base == "precess":
            col = L.mix(PAL["plaster_dk"], PAL["shadow"], 0.4)
        elif base in PAL:
            col = PAL[base]
        else:
            col = (1.0, 0.0, 1.0)
        # gentle cool ambient occlusion low down on big pieces
        if c.z < 0.8 and base in ("stone", "plinth", "plaster"):
            col = L.mix(col, PAL["shadow"], 0.12)
        return col
    return fn


# ------------------------------------------------------------------ ground floor (stone)
def stone_core(cut_polys=(), name="Wall"):
    """8-wide stone wall with plinth and string course. cut_polys: (poly, kind) openings through the wall."""
    w = BAY / 2
    core = bx(name, -w, -G_T, PLINTH_H - 0.01, w, 0, G_H - 0.5, "stone")
    plinth = bx("plinth", -w, -G_T, 0, w, PLINTH_OUT, PLINTH_H, "plinth", bevel=0.12)
    course = bx("course", -w, -G_T, G_H - 0.5, w, 0.18, G_H, "plinth", bevel=0.08)
    for poly in cut_polys:
        for target in (core, plinth):
            L.cut(target, face_prism("cut", poly, -G_T - 0.5, 1.0, "recess"), t="recess")
    return [core, plinth, course]


def accent_stones(objs, avoid):
    """A few slightly proud, differently painted stones: the painted-masonry look without a full block grid."""
    out = []
    tries = 0
    while len(out) < 7 and tries < 200:
        tries += 1
        w, h = rng.uniform(1.4, 2.4), rng.uniform(0.8, 1.1)
        x = rng.uniform(-BAY / 2 + 0.3, BAY / 2 - 0.3 - w)
        z = rng.uniform(PLINTH_H + 0.4, G_H - 1.6 - h)
        if any(not (x + w < a0 - 0.3 or x > a1 + 0.3 or z + h < b0 - 0.3 or z > b1 + 0.3) for a0, b0, a1, b1 in avoid):
            continue
        if any(not (x + w < o[0] - 0.4 or x > o[2] + 0.4 or z + h < o[1] - 0.4 or z > o[3] + 0.4) for o in
               [(s[1], s[2], s[3], s[4]) for s in out]):
            continue
        out.append((None, x, z, x + w, z + h))
    return [bx("acc", x0, -0.2, z0, x1, 0.07, z1, "accent", bevel=0.06) for _, x0, z0, x1, z1 in out]


def piece_stone_wall():
    objs = stone_core()
    objs += accent_stones(objs, [])
    return {"Wall": objs}


DOOR_W, DOOR_SPRING = 4.4, 6.0 + PLINTH_H


def piece_stone_door():
    poly = arch_poly(DOOR_W, 0.0, DOOR_SPRING, n=14)
    objs = stone_core([poly])
    objs += voussoirs(0, DOOR_SPRING, DOOR_W / 2, DOOR_W / 2 + 0.75, -0.15, 0.12)
    for sx in (-1, 1):  # jamb stones
        for k in range(3):
            z0 = PLINTH_H + k * 2.0
            objs.append(bx("jamb", sx * DOOR_W / 2 - (0.0 if sx > 0 else 0.7) + (0.0 if sx < 0 else 0.0),
                           -0.15, z0, sx * DOOR_W / 2 + (0.7 if sx > 0 else 0.0), 0.1, z0 + 1.8,
                           "vous" if k % 2 else "vous2", bevel=0.06))
    objs += accent_stones(objs, [(-DOOR_W / 2 - 1.2, 0, DOOR_W / 2 + 1.2, G_H)])
    # threshold
    objs.append(bx("sill", -DOOR_W / 2, -G_T, PLINTH_H - 0.15, DOOR_W / 2, 0.2, PLINTH_H, "plinth", bevel=0.05))
    # door leaf: vertical planks, horizontal iron straps, ring handle; separate object so it can be removed
    door = []
    r = DOOR_W / 2 - 0.05
    leaf = face_prism("leaf", arch_poly(2 * r, PLINTH_H, DOOR_SPRING, n=14), -0.75, -0.55, "plank")
    door.append(leaf)
    for zz in (PLINTH_H + 1.2, PLINTH_H + 4.6):
        door.append(bx("strap", -r + 0.3, -0.55, zz, r - 0.3, -0.45, zz + 0.3, "iron"))
    door.append(cyl("ring", (1.2, -0.45, PLINTH_H + 3.2), 0.25, 0.12, "iron", segs=10, axis="Y"))
    return {"Wall": objs, "DoorLeaf": door}


WIN_W, WIN_SILL, WIN_SPRING = 2.8, 3.6, 6.2


def piece_stone_window():
    poly = arch_poly(WIN_W, WIN_SILL, WIN_SPRING, n=12)
    objs = stone_core([poly])
    objs += voussoirs(0, WIN_SPRING, WIN_W / 2, WIN_W / 2 + 0.6, -0.15, 0.1, n=5)
    objs.append(bx("sill", -WIN_W / 2 - 0.4, -0.3, WIN_SILL - 0.4, WIN_W / 2 + 0.4, 0.35, WIN_SILL, "plinth",
                   bevel=0.06))
    objs.append(bx("mullion", -0.17, -0.7, WIN_SILL, 0.17, -0.35, WIN_SPRING + WIN_W / 2, "sand_lt"))
    objs += accent_stones(objs, [(-WIN_W / 2 - 1.0, WIN_SILL - 0.8, WIN_W / 2 + 1.0, G_H)])
    glass = [face_prism("glass", arch_poly(WIN_W, WIN_SILL, WIN_SPRING, n=12), -0.62, -0.55, "glass")]
    return {"Wall": objs, "Glass": glass}


def piece_stone_corner():
    # outer corner at the origin; the column fills x in [-1, 0], y in [-1, 0]
    objs = [bx("core", -G_T, -G_T, PLINTH_H - 0.01, 0, 0, G_H - 0.5, "stone"),
            bx("plinth", -G_T, -G_T, 0, PLINTH_OUT, PLINTH_OUT, PLINTH_H, "plinth", bevel=0.12),
            bx("course", -G_T, -G_T, G_H - 0.5, 0.18, 0.18, G_H, "plinth", bevel=0.08)]
    z = PLINTH_H
    k = 0
    while z < G_H - 0.9:
        h = 1.3
        long_on_front = k % 2 == 0
        lx = 2.0 if long_on_front else 1.25
        ly = 1.25 if long_on_front else 2.0
        objs.append(bx("q", -lx, -ly, z + 0.05, 0.12, 0.12, z + h - 0.05, "quoin", bevel=0.08))
        z += h
        k += 1
    return {"Corner": objs}


# ------------------------------------------------------------------ jetty
def knee(x, t="beam"):
    """Curved knee brace under the jetty, in the side (y, z) plane at x."""
    poly = curved((0.15, -2.0), (J_OUT - 0.1, -0.05), (0.15, -0.05), 0.45)
    return side_prism("knee", poly, x - 0.25, x + 0.25, t)


def piece_jetty_beam():
    w = BAY / 2
    objs = [bx("sill", -w, -G_T, 0, w, J_OUT, J_H, "beam", bevel=0.1)]
    for k in range(4):  # joist ends, proud of the sill beam
        x = -w + 1.0 + k * 2.0
        objs.append(bx("joist", x - 0.35, J_OUT - 0.2, 0.15, x + 0.35, J_OUT + 0.25, 0.85, "oak", bevel=0.08))
    for x in (-w + 0.9, w - 0.9):
        objs.append(knee(x))
    return {"Jetty": objs}


def piece_jetty_corner():
    # corner block for the 2x2 corner region: outer corner at (J_OUT, J_OUT), inner at the ground corner origin
    objs = [bx("block", -G_T, -G_T, 0, J_OUT, J_OUT, J_H, "beam", bevel=0.1)]
    objs.append(bx("dragon", J_OUT - 0.5, J_OUT - 0.5, 0.1, J_OUT + 0.25, J_OUT + 0.25, 0.9, "oak", bevel=0.08))
    return {"Jetty": objs}


# ------------------------------------------------------------------ upper floor (timber and plaster)
POST = 0.75
BRACE = 1.7  # short single knee braces; two long ones facing each other read as a pointed (Gothic) arch
HEAD = 0.7
SOLE = 0.7


def frame(x0, x1, posts, braces):
    """Plaster panel x0..x1 with sole plate, head plate, posts at the given x and curved braces.
    braces: (x_post, direction) - a single curved brace from that post into the panel, under the head plate."""
    objs = [bx("plaster", x0, -U_T, SOLE - 0.01, x1, -0.15, U_H - HEAD + 0.01, "plaster"),
            bx("sole", x0, -U_T, 0, x1, 0.05, SOLE, "beam", bevel=0.08),
            bx("head", x0, -U_T, U_H - HEAD, x1, 0.05, U_H, "beam", bevel=0.08)]
    for px in posts:
        objs.append(bx("post", px - POST / 2, -U_T, SOLE, px + POST / 2, 0.0, U_H - HEAD, "beam", bevel=0.08))
    for px, d in braces:
        x_start = px + d * POST / 2
        top = U_H - HEAD
        poly = curved((x_start, top - BRACE), (x_start + d * BRACE, top), (x_start, top), 0.42)
        objs.append(face_prism("brace", poly, -U_T, -0.02, "beam"))
    return objs


def piece_timber_wall():
    w = BAY / 2
    objs = frame(-w, w, [-w + POST / 2, 0.0, w - POST / 2], [(-w + POST / 2, 1), (w - POST / 2, -1)])
    return {"Wall": objs}


UW_W, UW_SILL, UW_TOP = 3.2, 2.2, 5.9


def piece_timber_window():
    w = BAY / 2
    objs = frame(-w, w, [-w + POST / 2, w - POST / 2], [(-w + POST / 2, 1), (w - POST / 2, -1)])
    cutp = [(-UW_W / 2, UW_SILL), (UW_W / 2, UW_SILL), (UW_W / 2, UW_TOP), (-UW_W / 2, UW_TOP)]
    L.cut(objs[0], face_prism("cut", cutp, -U_T - 0.5, 0.5, "precess"), t="precess")
    # chunky frame: sill, lintel, jambs; one vertical mullion
    f = 0.35
    objs += [bx("fsill", -UW_W / 2 - 0.45, -U_T, UW_SILL - 0.4, UW_W / 2 + 0.45, 0.3, UW_SILL, "beam", bevel=0.06),
             bx("flint", -UW_W / 2 - 0.3, -U_T, UW_TOP, UW_W / 2 + 0.3, 0.05, UW_TOP + 0.45, "beam", bevel=0.06),
             bx("fjl", -UW_W / 2 - f, -U_T, UW_SILL, -UW_W / 2, 0.02, UW_TOP, "beam"),
             bx("fjr", UW_W / 2, -U_T, UW_SILL, UW_W / 2 + f, 0.02, UW_TOP, "beam"),
             bx("mull", -0.14, -0.55, UW_SILL, 0.14, -0.25, UW_TOP, "beam")]
    # open shutters, vertical planks, one horizontal batten each
    for sx in (-1, 1):
        x0 = sx * (UW_W / 2 + f + 0.05)
        x1 = sx * (UW_W / 2 + f + 0.05 + 1.55)
        a, b = min(x0, x1), max(x0, x1)
        objs.append(bx("shutter", a, 0.0, UW_SILL + 0.1, b, 0.18, UW_TOP - 0.1, "plank", bevel=0.04))
        objs.append(bx("batten", a + 0.1, 0.18, UW_SILL + 1.6, b - 0.1, 0.28, UW_SILL + 2.0, "oak"))
    glass = [bx("glass", -UW_W / 2, -0.5, UW_SILL, UW_W / 2, -0.42, UW_TOP, "glass")]
    return {"Wall": objs, "Glass": glass}


def piece_timber_corner():
    # 2x2 upper corner block; the outer corner at the origin, block in x [-2, 0], y [-2, 0]
    c = 2.0
    objs = [bx("plaster", -c, -c, SOLE - 0.01, -0.15, -0.15, U_H - HEAD + 0.01, "plaster"),
            bx("sole", -c, -c, 0, 0.05, 0.05, SOLE, "beam", bevel=0.08),
            bx("head", -c, -c, U_H - HEAD, 0.05, 0.05, U_H, "beam", bevel=0.08),
            bx("post", -1.0, -1.0, SOLE, 0.05, 0.05, U_H - HEAD, "beam", bevel=0.1)]
    return {"Corner": objs}


# ------------------------------------------------------------------ roofs
def roof_slab_pts(s, y0, y1):
    """Top-surface quad for one roof side s (+1 = +X) from y0 to y1."""
    xe = s * (SPAN / 2 + EAVE)
    ze = -EAVE * TAN
    return xe, ze


def roof_side(name, s, y0, y1):
    xe = s * (SPAN / 2 + EAVE)
    ze = -EAVE * TAN
    t = ROOF_T / math.cos(PITCH)  # vertical thickness for a slab ROOF_T thick
    poly = [(xe, ze), (0.0, RIDGE), (0.0, RIDGE + t), (xe, ze + t)]
    if s < 0:
        poly = list(reversed(poly))
    return L.prism(name, poly, (0, 0, 0), X, Z, Y, y0, y1, t="roof")


def band(objs, step=1.05):
    """Cut the roof surfaces into horizontal bands so the painter can alternate shingle courses."""
    for ob in objs:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        z = -EAVE * TAN + step
        while z < RIDGE + 2:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4,
                                   plane_co=(0, 0, z), plane_no=(0, 0, 1))
            z += step
        bm.to_mesh(ob.data)
        bm.free()


def ridge_beam(y0, y1):
    t = ROOF_T / math.cos(PITCH)
    return bx("ridge", -0.55, y0, RIDGE + t - 0.35, 0.55, y1, RIDGE + t + 0.45, "ridge", bevel=0.12)


def piece_roof_bay():
    objs = [roof_side("l", -1, 0.0, BAY), roof_side("r", 1, 0.0, BAY)]
    band(objs)
    objs.append(ridge_beam(0.0, BAY))
    return {"Roof": objs}


GABLE_OVER = 1.8


def piece_roof_gable_end():
    """Gable end of a roof: covers the 2-stud upper corner block (y -2..0) and the overhang past the gable wall
    (y 0..1.8), with thick barge boards along both slopes. Snap: ridge line at wall-plate height, on the gable wall
    face (y = 0); the roof bays continue from y = -2 inwards."""
    objs = [roof_side("l", -1, -2.0, GABLE_OVER), roof_side("r", 1, -2.0, GABLE_OVER)]
    band(objs)
    objs.append(ridge_beam(-2.0, GABLE_OVER + 0.3))
    t = ROOF_T / math.cos(PITCH)
    for s in (-1, 1):  # barge board: a thick plank following the slope at the outer end
        xe = s * (SPAN / 2 + EAVE)
        ze = -EAVE * TAN
        poly = [(xe, ze - 0.5), (0.0, RIDGE - 0.5), (0.0, RIDGE + t + 0.15), (xe, ze + t + 0.15)]
        if s < 0:
            poly = list(reversed(poly))
        objs.append(L.prism("barge", poly, (0, 0, 0), X, Z, Y, GABLE_OVER - 0.05, GABLE_OVER + 0.35, t="beam"))
    return {"Roof": objs}


def piece_roof_hip_end():
    """Hip end: the ridge ends at y = 0 and three slopes fall to the eaves (end wall at y = SPAN/2)."""
    t = ROOF_T / math.cos(PITCH)
    xe = SPAN / 2 + EAVE
    ze = -EAVE * TAN
    ye = SPAN / 2 + EAVE
    top = [(-xe, 0.0, ze), (xe, 0.0, ze), (xe, ye, ze), (-xe, ye, ze), (0.0, 0.0, RIDGE)]
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p) + Vector((0, 0, t))) for p in top] + [bm.verts.new(Vector(p)) for p in top]
    bmesh.ops.convex_hull(bm, input=vs)
    ob = L.obj_from_bm(bm, "hip", "roof")
    objs = [ob]
    band(objs)
    objs.append(ridge_beam(-0.3, 0.55))
    return {"Roof": objs}


def piece_gable_infill():
    """Timber-and-plaster gable triangle on the gable wall plane (outer face at y=0), base 20 at wall-plate
    height (z=0), with a collar plate, two vertical studs above it and a round window. No diagonals: the roof's
    barge boards cover the sloping edges."""
    h = RIDGE - 0.2
    tri = [(-SPAN / 2, 0.0), (SPAN / 2, 0.0), (0.0, h)]
    plaster = face_prism("plaster", tri, -U_T, -0.15, "plaster")
    objs = [plaster]
    collar_z = 5.2
    # collar plate clipped to the triangle
    cw = SPAN / 2 * (1 - (collar_z + 0.7) / h)
    objs.append(bx("collar", -cw, -U_T, collar_z, cw, 0.05, collar_z + 0.7, "beam", bevel=0.08))
    for sx in (-1, 1):  # two studs above the collar, ending under the slope
        x = sx * 3.2
        top = h * (1 - abs(x) / (SPAN / 2)) - 0.4
        objs.append(bx("stud", x - 0.35, -U_T, collar_z + 0.7, x + 0.35, 0.0, top, "beam", bevel=0.07))
    # round window
    oz, orr = collar_z + 4.2, 1.15
    L.cut(plaster, cyl("ocut", (0, -1.5, oz), orr, 2.0, "precess", segs=20, axis="Y"), t="precess")
    ring = L.annulus("ring", orr, orr + 0.4, (0, 0, oz), X, Z, Y, -U_T, 0.08, segs=20, t="beam")
    objs.append(ring)
    glass = [cyl("glass", (0, -0.55, oz), orr, 0.08, "glass", segs=20, axis="Y")]
    # sole plate along the bottom
    objs.append(bx("sole", -SPAN / 2, -U_T, 0, SPAN / 2, 0.05, 0.7, "beam", bevel=0.08))
    return {"Wall": objs, "Glass": glass}


def piece_dormer():
    """Small gabled dormer, front at +Y. Its base is cut to the main roof slope (the main roof falls to +Y here:
    place it on a roof side turned so its front faces down-slope). Origin: bottom of its front face centre."""
    w, d, hw = 4.0, 5.0, 4.4
    pitch_l = PITCH
    rise = w / 2 * math.tan(pitch_l) * 0.75
    objs = []
    body = bx("body", -w / 2, -d, -3.0, w / 2, 0, hw, "plaster")
    objs.append(body)
    objs += [bx("pl", -w / 2 - 0.3, -d, -3.0, -w / 2 + 0.4, 0.05, hw, "beam", bevel=0.06),
             bx("pr", w / 2 - 0.4, -d, -3.0, w / 2 + 0.3, 0.05, hw, "beam", bevel=0.06),
             bx("head", -w / 2 - 0.3, -d, hw - 0.6, w / 2 + 0.3, 0.05, hw, "beam", bevel=0.06)]
    # arched window
    ww = 1.8
    L.cut(body, face_prism("cut", arch_poly(ww, 0.6, 2.4, n=10), -1.5, 0.5, "precess"), t="precess")
    objs.append(bx("sill", -ww / 2 - 0.3, -0.3, 0.3, ww / 2 + 0.3, 0.3, 0.6, "beam"))
    glass = [face_prism("glass", arch_poly(ww, 0.6, 2.4, n=10), -0.55, -0.48, "glass")]
    # little gable roof along Y
    t = 0.6 / math.cos(pitch_l)
    for s in (-1, 1):
        xe = s * (w / 2 + 0.9)
        poly = [(xe, hw - 0.9 * math.tan(pitch_l) * 0.75), (0.0, hw + rise), (0.0, hw + rise + t),
                (xe, hw - 0.9 * math.tan(pitch_l) * 0.75 + t)]
        if s < 0:
            poly = list(reversed(poly))
        objs.append(L.prism("dr", poly, (0, 0, 0), X, Z, Y, -d - 0.5, 1.0, t="roof"))
    # cut everything below the main roof slope (falls towards +Y at the main pitch through the origin)
    cutter = bx("slope", -6, -12, -12, 6, 6, 0, "roof")
    L.transform(cutter, Matrix.Rotation(-PITCH, 4, "X"))
    for o in objs + glass:
        if o.name.startswith("glass"):
            continue
        cc = cutter.copy()
        cc.data = cutter.data.copy()
        bpy.context.scene.collection.objects.link(cc)
        L.cut(o, cc)
    bpy.data.objects.remove(cutter, do_unlink=True)
    return {"Dormer": objs, "Glass": glass}


# ------------------------------------------------------------------ fittings
def piece_chimney(h):
    objs = []
    w0, w1 = 2.5, 2.2
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        t = v.co.z + 0.5
        s = w0 + (w1 - w0) * t
        v.co = Vector((v.co.x * s, v.co.y * s, t * h))
    st = L.obj_from_bm(bm, "stack", "stone")
    bevel_ob(st, 0.12)
    objs.append(st)
    z = 1.0
    k = 0
    while z < h - 1.5:  # a few painted bands of bigger stones (horizontal only)
        objs.append(bx("band", -w1 / 2 - 0.12, -w1 / 2 - 0.12, z, w1 / 2 + 0.12, w1 / 2 + 0.12, z + 0.35,
                       "plinth", bevel=0.05))
        z += 2.6
        k += 1
    objs.append(bx("cap", -1.6, -1.6, h, 1.6, 1.6, h + 0.55, "plinth", bevel=0.1))
    for x in (-0.5, 0.55):
        objs.append(cyl("pot", (x, 0.1, h + 0.55), 0.42, 1.1, "pot", segs=10, r2=0.34))
    return {"Chimney": objs}


def piece_awning():
    """Wall-mounted cloth awning, 6 wide, 3 out, falling 1.5; scalloped front edge; stripes run down the slope.
    Origin: bottom centre of its wall rail, on the wall face."""
    w, out, drop = 6.0, 3.0, 1.5
    objs = [bx("rail", -w / 2 - 0.2, 0.0, -0.3, w / 2 + 0.2, 0.45, 0.35, "beam", bevel=0.06)]
    n = 8
    sw = w / n
    for i in range(n):
        x0 = -w / 2 + i * sw
        poly = [(0.1, 0.1), (out, -drop), (out, -drop + 0.15), (0.1, 0.25)]
        o = side_prism("cloth%d" % i, poly, x0, x0 + sw, "cloth" if i % 2 == 0 else "rust")
        objs.append(o)
        # scallop under the front edge
        sc = [(x0 + sw * j / 6, -drop - 0.55 * math.sin(math.pi * j / 6)) for j in range(7)]
        sc = [(x0, -drop + 0.05)] + sc + [(x0 + sw, -drop + 0.05)]
        objs.append(L.prism("scallop", sc, (0, 0, 0), X, Z, Y, out - 0.06, out + 0.06,
                            t="cloth" if i % 2 == 0 else "rust"))
    for sx in (-1, 1):  # curved iron arms under the awning (single curves, no diagonals)
        poly = curved((0.05, -2.2), (out - 0.1, -drop + 0.05), (0.05, -drop + 0.05), 0.16)
        objs.append(side_prism("arm", poly, sx * (w / 2 - 0.15) - 0.08, sx * (w / 2 - 0.15) + 0.08, "iron"))
    return {"Awning": objs}


def scroll(cx, cz, r0, turns, y0, y1, thick=0.12, n=30):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        a = t * turns * 2 * math.pi
        r = r0 * (1 - 0.75 * t)
        pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    left, right = [], []
    for i, p in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, n - 1)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nr = (-d.y, d.x)
        left.append((p[0] + nr[0] * thick / 2, p[1] + nr[1] * thick / 2))
        right.append((p[0] - nr[0] * thick / 2, p[1] - nr[1] * thick / 2))
    return side_prism("scroll", left + list(reversed(right)), y0, y1, "iron")


def piece_sign_bracket():
    """Wrought-iron hanging-sign bracket sticking out from the wall (+Y), with a blank board ("Board") for an icon.
    Origin: bottom centre of the wall plate."""
    objs = [bx("plate", -0.35, 0.0, 0.0, 0.35, 0.2, 4.8, "iron"),
            bx("bar", -0.1, 0.0, 2.8, 0.1, 3.6, 3.05, "iron")]
    # spiral scroll under the bar (in the y-z plane)
    poly_pts = []
    n = 34
    for i in range(n):
        t = i / (n - 1)
        a = math.pi * 0.5 + t * 1.6 * 2 * math.pi
        r = 0.85 * (1 - 0.7 * t)
        poly_pts.append((1.1 + r * math.cos(a), 3.95 + r * math.sin(a)))
    left, right = [], []
    for i, p in enumerate(poly_pts):
        a = poly_pts[max(i - 1, 0)]
        b = poly_pts[min(i + 1, n - 1)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        left.append((p[0] - d.y * 0.07, p[1] + d.x * 0.07))
        right.append((p[0] + d.y * 0.07, p[1] - d.x * 0.07))
    objs.append(side_prism("scroll", left + list(reversed(right)), -0.07, 0.07, "iron"))
    for y in (1.2, 3.0):  # short hangers
        objs.append(bx("hang", -0.05, y - 0.05, 2.2, 0.05, y + 0.05, 2.8, "iron"))
    board = [bx("board", -0.12, 0.8, -0.2, 0.12, 3.4, 2.2, "oak", bevel=0.08),
             bx("rim", -0.16, 0.7, 2.05, 0.16, 3.5, 2.25, "beam")]
    return {"Bracket": objs, "Board": board}


def lantern(cx, cy, z, s=1.0):
    """Square lantern: corner posts only (no crossing bars), pyramid cap, amber glow core."""
    objs = [bx("base", cx - 0.55 * s, cy - 0.55 * s, z, cx + 0.55 * s, cy + 0.55 * s, z + 0.2 * s, "iron")]
    for dx in (-1, 1):
        for dy in (-1, 1):
            objs.append(bx("lp", cx + dx * 0.45 * s - 0.07 * s, cy + dy * 0.45 * s - 0.07 * s, z + 0.2 * s,
                           cx + dx * 0.45 * s + 0.07 * s, cy + dy * 0.45 * s + 0.07 * s, z + 1.35 * s, "iron"))
    capm = L.lathe("cap", [(0.75 * s, 0), (0.0, 0.55 * s)], 4, phase=math.pi / 4, t="iron")
    L.transform(capm, Matrix.Translation((cx, cy, z + 1.35 * s)))
    objs.append(capm)
    objs.append(bx("ring", cx - 0.08 * s, cy - 0.08 * s, z + 1.85 * s, cx + 0.08 * s, cy + 0.08 * s,
                   z + 2.1 * s, "iron"))
    glass = [bx("panes", cx - 0.42 * s, cy - 0.42 * s, z + 0.2 * s, cx + 0.42 * s, cy + 0.42 * s, z + 1.35 * s,
                "glow")]
    return objs, glass


def piece_wall_lamp():
    objs = [bx("plate", -0.4, 0.0, 0.0, 0.4, 0.18, 1.4, "iron")]
    arm = curved((0.1, 0.4), (1.45, 1.9), (0.1, 1.9), 0.16)
    objs.append(side_prism("arm", arm, -0.08, 0.08, "iron"))
    lo, glow = lantern(0.0, 1.45, -0.2, s=0.85)
    objs += lo
    return {"Lamp": objs, "Glow": glow}


def piece_street_lamp():
    objs = [cyl("base", (0, 0, 0), 0.75, 0.8, "plinth", segs=8, r2=0.6),
            cyl("post", (0, 0, 0.8), 0.22, 9.0, "iron", segs=8, r2=0.17),
            cyl("collar", (0, 0, 9.4), 0.32, 0.3, "iron", segs=8)]
    arm = curved((0.0, 9.2), (1.9, 10.2), (0.0, 10.2), 0.16)
    objs.append(L.prism("arm", arm, (0, 0, 0), Y, Z, X, -0.08, 0.08, t="iron"))
    objs.append(bx("hang", -0.05, 1.85, 9.0, 0.05, 1.95, 10.2, "iron"))
    lo, glow = lantern(0.0, 1.9, 7.1)
    objs += lo
    return {"Lamp": objs, "Glow": glow}


def piece_window_box():
    """Planter for under a window (3.6 wide), flowers on top. Origin: bottom centre of its back face (the wall)."""
    objs = [bx("box", -1.8, 0.0, 0.0, 1.8, 1.0, 0.9, "beam", bevel=0.08),
            bx("soil", -1.65, 0.1, 0.9, 1.65, 0.9, 1.0, "soil")]
    cols = ["fl_red", "fl_purple", "fl_white", "fl_yellow"]
    for i in range(7):
        x = -1.4 + i * 0.47 + rng.uniform(-0.08, 0.08)
        objs.append(L.blob("leaf", (x, 0.5, 1.15), 0.42, scale=(1.0, 0.9, 0.8), subdiv=1, rng=rng, rough=0.15,
                           t="leaf" if i % 2 else "leaf_dk"))
        objs.append(L.blob("fl", (x + 0.1, 0.55 + rng.uniform(-0.15, 0.15), 1.5), 0.24, subdiv=1, rng=rng,
                           rough=0.2, t=cols[i % 4]))
    return {"Box": objs}


def piece_steps():
    """Three stone steps up to the plinth (1.2), 5.4 wide, 1.0 deep each. Origin: top step's back edge centre
    at ground level (put it against the wall face under a door)."""
    objs = []
    for k in range(3):
        objs.append(bx("step", -2.7 + k * 0.15, k * 1.0, 0.0, 2.7 - k * 0.15, (k + 1) * 1.0 - 0.0,
                       PLINTH_H - k * 0.4, "plinth" if k % 2 else "sand_dk", bevel=0.1))
    # flip so the steps go down away from the wall (+Y)
    return {"Steps": objs}


# ------------------------------------------------------------------ clutter (about 1.3x real size)
def piece_barrel():
    h, r0, r1 = 3.4, 1.05, 1.3
    prof = [(r0, 0.0), (r1 * 0.95, h * 0.25), (r1, h * 0.5), (r1 * 0.95, h * 0.75), (r0, h)]
    staves = L.lathe("staves", prof, 14, t="stave")
    objs = [staves]
    for zz in (0.35, h - 0.65, h * 0.5 - 0.15):
        rr = r0 + (r1 - r0) * (1 - abs(zz + 0.15 - h / 2) / (h / 2)) + 0.06
        objs.append(cyl("hoop", (0, 0, zz), rr, 0.3, "iron", segs=14))
    objs.append(cyl("lid", (0, 0, h - 0.12), r0 - 0.1, 0.1, "oak", segs=14))
    return {"Barrel": objs}


def piece_crate():
    s = 2.4
    objs = [bx("box", -s / 2 + 0.05, -s / 2 + 0.05, 0.05, s / 2 - 0.05, s / 2 - 0.05, s - 0.05, "planks_h")]
    e = 0.3
    for dx in (-1, 1):  # vertical corner battens
        for dy in (-1, 1):
            objs.append(bx("cb", dx * s / 2 - (e if dx > 0 else 0), dy * s / 2 - (e if dy > 0 else 0), 0,
                           dx * s / 2 + (0 if dx > 0 else e), dy * s / 2 + (0 if dy > 0 else e), s, "beam",
                           bevel=0.04))
    for zz in (0.0, s / 2 - e / 2, s - e):  # top, middle and bottom rims (horizontal)
        objs.append(bx("rim", -s / 2, -s / 2, zz, s / 2, s / 2, zz + e, "beam", bevel=0.04))
    return {"Crate": objs}


def piece_sacks():
    objs = []
    for (x, y, sz, rot) in ((-0.8, 0.0, 1.0, 0.2), (0.85, 0.15, 0.95, -0.3), (0.0, -0.95, 0.9, 0.6)):
        b = L.blob("sack", (0, 0, 0.85 * sz), 1.0 * sz, scale=(1.0, 0.85, 0.9), subdiv=2, rng=rng, rough=0.05,
                   t="burlap")
        neck = L.blob("tuft", (0.15 * sz, 0, 1.75 * sz), 0.5 * sz, scale=(1.2, 0.9, 0.55), subdiv=1, rng=rng,
                      rough=0.1, t="burlap")  # gathered top, flopped to one side
        tie = cyl("tie", (0, 0, 1.78 * sz), 0.5 * sz, 0.14 * sz, "rust", segs=6)
        for o in (b, neck, tie):
            L.transform(o, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(rot, 4, "Z"))
            objs.append(o)
    return {"Sacks": objs}


def piece_cart():
    """Hand cart: plank bed with low plank sides (horizontal boards), two solid plank wheels (no spokes),
    two straight handles to the front (+Y)."""
    objs = [bx("bed", -1.9, -2.6, 1.9, 1.9, 2.0, 2.3, "plankv", bevel=0.05)]
    for sx in (-1, 1):
        objs.append(bx("side", sx * 1.9 - 0.15, -2.6, 2.3, sx * 1.9 + 0.15, 2.0, 3.3, "planks_h", bevel=0.04))
    objs.append(bx("back", -1.9, -2.75, 2.3, 1.9, -2.45, 3.3, "planks_h", bevel=0.04))
    for sx in (-1, 1):
        wheel = cyl("wheel", (sx * 2.15, -0.6, 1.5), 1.5, 0.35, "oak", segs=16, axis="X")
        L.transform(wheel, Matrix.Translation((0.175 * sx - 0.175, 0, 0)))
        objs.append(wheel)
        rim = L.annulus("rim", 1.32, 1.52, (sx * 2.15 + (0.02 if sx > 0 else -0.37), -0.6, 1.5), Y, Z, X, 0.0,
                        0.39, segs=16, t="iron")
        objs.append(rim)
        objs.append(cyl("hub", (sx * 2.3 - 0.25, -0.6, 1.5), 0.35, 0.5, "iron", segs=8, axis="X"))
        objs.append(bx("handle", sx * 1.55 - 0.13, 2.0, 2.0, sx * 1.55 + 0.13, 4.6, 2.25, "beam", bevel=0.04))
    objs.append(bx("axle", -2.2, -0.75, 1.35, 2.2, -0.45, 1.65, "iron"))
    objs.append(bx("leg", -0.15, 1.6, 0.0, 0.15, 1.9, 1.9, "beam"))
    return {"Cart": objs}


def piece_planter():
    """Free-standing stone planter (4 x 4) with a flower mound; for plazas and street edges."""
    objs = [bx("box", -2.0, -2.0, 0.0, 2.0, 2.0, 1.6, "plinth", bevel=0.15),
            bx("rim", -2.2, -2.2, 1.6, 2.2, 2.2, 2.0, "sand_lt", bevel=0.1),
            bx("soil", -1.85, -1.85, 1.9, 1.85, 1.85, 2.05, "soil")]
    cols = ["fl_red", "fl_white", "fl_purple", "fl_yellow"]
    pts = [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0), (0.0, 0.0)]
    for i, (x, y) in enumerate(pts):
        objs.append(L.blob("leaf", (x, y, 2.45), 0.85 if i < 4 else 1.0, scale=(1, 1, 0.75), subdiv=1, rng=rng,
                           rough=0.12, t="leaf" if i % 2 else "leaf_dk"))
    for i in range(9):
        a = i * 2.4
        r = 0.4 + 1.1 * ((i * 37) % 10) / 10
        objs.append(L.blob("fl", (r * math.cos(a), r * math.sin(a), 2.95 + 0.15 * (i % 2)), 0.28, subdiv=1,
                           rng=rng, rough=0.2, t=cols[i % 4]))
    return {"Planter": objs}


def piece_bench():
    """Plank bench (seat for 2-3 avatars): stone feet, horizontal seat and back planks, no diagonals."""
    objs = []
    for x in (-2.6, 2.6):
        objs.append(bx("foot", x - 0.45, -0.9, 0.0, x + 0.45, 0.7, 2.0, "plinth", bevel=0.12))
        objs.append(bx("back_post", x - 0.25, -1.0, 2.0, x + 0.25, -0.55, 4.2, "beam", bevel=0.06))
    for k, y0 in enumerate((-0.95, -0.25, 0.45)):
        objs.append(bx("seat", -3.4, y0, 2.0, 3.4, y0 + 0.6, 2.4, "oak" if k % 2 else "oak_lt", bevel=0.06))
    for z0 in (2.9, 3.6):
        objs.append(bx("back", -3.4, -1.15, z0, 3.4, -0.75, z0 + 0.5, "oak_lt", bevel=0.06))
    return {"Bench": objs}


def piece_tree_town():
    """Town tree, about 14 tall and 12 across: chunky curved walnut trunk with 3 short limbs and 5 cloud-puff canopy
    lobes. Canopy (no collision) and Trunk (collider) are separate objects."""
    trunk = [L.tube("trunk", [Vector((0, 0, -0.2)), Vector((0.2, 0.1, 2.5)), Vector((-0.1, 0.3, 5.0)),
                              Vector((0.3, 0.0, 7.2))], [1.25, 0.95, 0.8, 0.65], sides=9, rng=rng, noise_r=0.06,
                     start="cap", end="cap", t="beam")]
    flare = L.lathe("flare", [(1.75, 0.0), (1.2, 0.7), (0.9, 1.4)], 9, t="beam")
    trunk.append(flare)
    limbs = [((0.3, 0.0, 6.5), (2.6, 0.6, 8.8)), ((0.0, 0.2, 6.0), (-2.4, 1.0, 8.4)),
             ((0.2, 0.1, 6.8), (0.4, -2.4, 9.0))]
    for a, b in limbs:
        trunk.append(L.tube("limb", [Vector(a), Vector(b)], [0.5, 0.32], sides=7, rng=rng, start="cap", end="cap",
                            t="beam"))
    lobes = [((0.2, 0.0, 10.4), 3.6), ((3.0, 0.8, 9.0), 2.8), ((-2.8, 1.2, 9.0), 2.8), ((0.4, -2.8, 9.2), 2.7),
             ((-0.6, 2.6, 11.2), 2.6)]
    canopy = [L.blob("lobe", c, r, scale=(1.05, 1.05, 0.85), subdiv=3, rng=rng, rough=0.04, t="canopy")
              for c, r in lobes]
    return {"Trunk": trunk, "Canopy": canopy}


def piece_tree_town_cloud():
    """Town tree, 'cloud canopy' variant (review §5): the same trunk, and a canopy of soft round leaf clumps (a big
    crown dome, a ring of six lower puffs, two top puffs) with no roughness, smooth-shaded so it reads as one soft
    cloud. About 15 tall, 13 across. Canopy (no collision) and Trunk (collider) are separate objects."""
    groups = piece_tree_town()
    for ob in groups["Canopy"]:
        bpy.data.objects.remove(ob, do_unlink=True)
    lobes = [((0.0, 0.0, 10.6), 4.0, 0.82)]
    for i in range(6):
        a = math.radians(i * 60 + 15)
        r = 3.9 + (0.35 if i % 2 else 0.0)
        lobes.append(((r * math.cos(a), r * math.sin(a), 9.2 + (0.5 if i % 2 else 0.0)), 2.55 + (0.2 if i % 2 else 0),
                      0.86))
    lobes += [((1.3, -0.8, 13.0), 2.4, 0.85), ((-1.2, 1.1, 12.8), 2.3, 0.85)]
    # crown and top puffs at subdiv 3, the six ring puffs at subdiv 2 (smooth normals hide it): ~1.9k tris total
    groups["Canopy"] = [L.blob("lobe", c, r, scale=(1.0, 1.0, sz), subdiv=2 if 1 <= i <= 6 else 3, rng=rng,
                               rough=0.0, t="canopy") for i, (c, r, sz) in enumerate(lobes)]
    return groups


# ------------------------------------------------------------------ registry and export
PIECES = {
    "StoneWall": piece_stone_wall,
    "StoneWallDoor": piece_stone_door,
    "StoneWallWindow": piece_stone_window,
    "StoneCorner": piece_stone_corner,
    "JettyBeam": piece_jetty_beam,
    "JettyCorner": piece_jetty_corner,
    "TimberWall": piece_timber_wall,
    "TimberWallWindow": piece_timber_window,
    "TimberCorner": piece_timber_corner,
    "GableInfill": piece_gable_infill,
    "Dormer": piece_dormer,
    "ChimneyTall": lambda: piece_chimney(9.0),
    "ChimneyShort": lambda: piece_chimney(6.0),
    "Awning": piece_awning,
    "SignBracket": piece_sign_bracket,
    "WallLamp": piece_wall_lamp,
    "StreetLamp": piece_street_lamp,
    "WindowBox": piece_window_box,
    "Steps": piece_steps,
    "Barrel": piece_barrel,
    "Crate": piece_crate,
    "Sacks": piece_sacks,
    "Cart": piece_cart,
    "Planter": piece_planter,
    "Bench": piece_bench,
    "TreeTown": piece_tree_town,
    "TreeTownCloud": piece_tree_town_cloud,
}
ROOF_COLOURS = {"Slate": "slate", "Terracotta": "terra", "Moss": "moss"}
for cname in ROOF_COLOURS:
    PIECES["RoofBay_" + cname] = piece_roof_bay
    PIECES["RoofGableEnd_" + cname] = piece_roof_gable_end
    PIECES["RoofHipEnd_" + cname] = piece_roof_hip_end


def stave_patch(fn):
    def g(c, n, tg):
        if tg == "stave":
            a = math.atan2(c.y, c.x)
            return PAL["oak"] if int(math.floor((a + math.pi) / (2 * math.pi / 14) + 0.5)) % 2 else PAL["oak_lt"]
        return fn(c, n, tg)
    return g


def build(name):
    L.reset(11)
    rng.seed(hash(name) & 0xffff)
    groups = PIECES[name]()
    roof_col = None
    for cname, key in ROOF_COLOURS.items():
        if name.endswith("_" + cname):
            roof_col = PAL[key]
    fn = stave_patch(paint_fn(roof_col))
    objs = []
    for gname, parts in groups.items():
        ob = L.join(parts, gname) if len(parts) > 1 else parts[0]
        ob.name = gname
        bm = bmesh.new()  # prisms in the side plane wind the other way: make every island face outwards
        bm.from_mesh(ob.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(ob.data)
        bm.free()
        L.paint(ob, fn, rng, var=0.0 if gname == "Canopy" else 0.035)
        if gname == "Canopy":  # soft cloud puffs, not facets: smooth normals + colour per vertex (no face steps)
            me = ob.data
            attr = me.color_attributes["Col"]
            for pl in me.polygons:
                pl.use_smooth = True
                for li, vi in zip(pl.loop_indices, pl.vertices):
                    v = me.vertices[vi]
                    c = fn(v.co.copy(), v.normal.copy(), "canopy")
                    attr.data[li].color = (c[0], c[1], c[2], 1.0)
        objs.append(ob)
    mn, mx = L.bbox(objs)
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    for o in objs:  # bottom-centre pivot, like the forest props; the snap point goes to the manifest
        L.transform(o, Matrix.Translation((-cx, -cy, -mn.z)))
    path = os.path.join(OUT_DIR, name + ".glb")
    L.export(objs, path, name, smooth=("Canopy",))
    return {
        "file": name + ".glb",
        "objects": [o.name for o in objs],
        "size": [round(mx.x - mn.x, 3), round(mx.z - mn.z, 3), round(mx.y - mn.y, 3)],
        # snap point (Blender origin) relative to the bbox bottom centre, in Roblox axes (front = -Z)
        "snap_from_bbox_bottom_centre": [round(-cx, 3), round(-mn.z, 3), round(cy, 3)],
        "tris": sum(len(o.data.polygons) for o in objs),
    }


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    man_path = os.path.join(OUT_DIR, "kit-manifest.json")
    manifest = json.load(open(man_path)) if os.path.exists(man_path) else {}
    manifest["_grid"] = {"bay": BAY, "ground_h": G_H, "ground_t": G_T, "plinth_h": PLINTH_H, "plinth_out": PLINTH_OUT,
                         "jetty_h": J_H, "jetty_out": J_OUT, "upper_h": U_H, "upper_t": U_T, "roof_span": SPAN,
                         "roof_pitch_deg": round(math.degrees(PITCH), 1), "eave": EAVE, "ridge_above_plate":
                         round(RIDGE, 3), "door_opening": [DOOR_W, DOOR_SPRING + DOOR_W / 2 - PLINTH_H]}
    for name in PIECES:
        if ONLY and name not in ONLY:
            continue
        manifest[name] = build(name)
    json.dump(manifest, open(man_path, "w"), indent=1)
    print("MANIFEST", man_path, len(manifest) - 1)


if __name__ == "__main__":
    main()
