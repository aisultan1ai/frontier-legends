"""Greenhaven compass plaza art (sketch renders for the owner): obelisk compass rose inlay, 4 zone rune belts on the
Waystone, signpost with 4 arrow boards (zone + levels), school banners (pole + over-door) and the S-passage arch with
violet lanterns.

    blender --background --factory-startup --python tools/blender/town_compass.py -- concepts/25-town/compass
    blender --background --factory-startup --python tools/blender/town_compass.py -- concepts/25-town/compass \
        --export models/town/compass            # CompassRose, CompassDrum, RuinsArch GLBs + manifests

Rose bearings come from H's hub plan v2 (degrees from north towards east, measured at the obelisk (-230, 230)):
Meadow 56, Forest 90, Ruins 165, Iron Hills 305. They are parameters (ARMS) so a variant-B plaza (0 / 90 / 180 / 270)
is one edit. Blender local x = X - X0, y = -(Z - Z0) (north = +y), z up.

Owner rules: no X, crosses, crescents, spires or halos; runes are rings, diamonds, chevrons and spirals; arrow boards
are one-sided (no crossbar on the post), banners hang from a one-sided arm or along the pole.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_landmarks2 as TL2  # noqa: E402  (parses the same <out_dir> argument)
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

TL, K, L = TL2.TL, TL2.K, TL2.L
bx, cyl, face_prism, T = TL.bx, TL.cyl, TL.face_prism, TL.T
P = K.PAL
rng = K.rng
ZONES = {  # name, levels, colour (bright glow), stone tint for the cobble inlay
    "Meadow": ("Meadow Fields", "Lv 1-5", (240, 200, 90)),
    "Forest": ("Whispering Forest", "Lv 4-10", (46, 196, 120)),
    "Iron": ("Iron Hills", "Lv 7-13", (124, 200, 255)),
    "Ruins": ("Ancient Ruins", "Lv 12-16", (150, 100, 220)),
}
for z, (_, _, c) in ZONES.items():
    k = z.lower()
    P["z_" + k] = K.L.C(*c)
    P["zs_" + k] = K.L.C(*[int(v * 0.78 + 30) for v in c])     # inlay stone: muted, still clearly the zone colour
    P["zd_" + k] = K.L.C(*[int(v * 0.45) for v in c])          # dark border / board trim
P.update({"cream": K.L.C(236, 226, 200), "brass": K.L.C(196, 156, 82), "cobble": K.L.C(150, 142, 126)})
ARMS = {"Meadow": 0.0, "Forest": 90.0, "Ruins": 180.0, "Iron": 270.0}   # variant B / round town: gates on the axes
SIGNPOST_AT = (-13.4, -13.4)   # bearing 225, r 19 (drum foot r 4.9 clears the arcs)
ORDER = ["Meadow", "Forest", "Iron", "Ruins"]  # by level: bottom belt / top board = Meadow
SCHOOLS = {  # school: (cloth colour tag, crest GLB)
    "Shield": ("crimson", "crest-sword.glb"), "Shadows": ("violet", "crest-daggers-v2.glb"),
    "Hunt": ("forest_g", "crest-bow.glb"), "Arcane": ("azure", "crest-staff.glb")}
P.setdefault("forest_g", K.L.C(46, 104, 64))
MODELS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "models"))

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = None
if "--export" in args:  # export GLBs + manifests (models/town/compass) instead of rendering
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
ZS = 3.0 if EXPORT else 1.0   # in-game: inlay layers 3x further apart (no z-fighting at range), still flush-looking
OUT = os.path.abspath(args[0] if args else "concepts/25-town/compass")
os.makedirs(OUT, exist_ok=True)
CRESTS = []   # (glb, location, facing (x, y), height) imported after staging
TEXTS = []    # preview-only labels: (text, location, facing, size, colour)


def d2(b):
    return Vector((math.sin(math.radians(b)), math.cos(math.radians(b)), 0.0))


def floor_poly(name, pts, z0, z1, t):
    return L.prism(name, pts, (0, 0, 0), K.X, K.Y, K.Z, z0, z1, t=t)


def rot_about_z(objs, deg, t=(0, 0, 0)):
    return T(objs, deg, t)


# ====================================================================== rose inlay
def rose(sc, bands=True):
    """Flush cobble inlay around the plinth (dia 17). NO arms through the centre (a plus seen from above breaks the
    no-cross rule): a pale ring, then 4 zone-colour ARC segments on the rim (60 deg each, gaps between them), each with
    a short outward chevron; the avenue colour bands start detached at r 20. Top at +0.07 (walkable, no lip)."""
    objs, glow = [], []
    objs.append(L.annulus("rosering", 9.0, 10.6, (0, 0, 0), K.X, K.Y, K.Z, 0.0, 0.06 * ZS, segs=48, t="sand_lt"))
    objs.append(L.annulus("roseline", 10.6, 11.0, (0, 0, 0), K.X, K.Y, K.Z, 0.0, 0.065 * ZS, segs=48, t="iron"))

    def arc(r0, r1, half, n=12):
        out = [(r1 * math.sin(math.radians(-half + 2 * half * i / n)), r1 * math.cos(math.radians(-half + 2 * half * i / n)))
               for i in range(n + 1)]
        inn = [(r0 * math.sin(math.radians(half - 2 * half * i / n)), r0 * math.cos(math.radians(half - 2 * half * i / n)))
               for i in range(n + 1)]
        return out + inn

    for z, b in ARMS.items():
        k = z.lower()
        a = [floor_poly("arcb", arc(11.0, 14.0, 31.0), 0.0, 0.055 * ZS, "zd_" + k),
             floor_poly("arc", arc(11.3, 13.7, 29.0), 0.0, 0.07 * ZS, "zs_" + k)]
        # outward chevron (a single V pointing away from the centre) just beyond the arc
        chev = [(-2.6, 14.6), (0.0, 17.2), (2.6, 14.6), (2.6, 15.8), (0.0, 18.4), (-2.6, 15.8)]
        a.append(floor_poly("chevb", [(x * 1.12, y + (0.0 if y < 15 else 0.1)) for x, y in chev], 0.0, 0.055 * ZS, "zd_" + k))
        g = [floor_poly("chev", chev, 0.0, 0.085 * ZS, "z_" + k),
             floor_poly("arcgem", [(0, 11.7), (0.9, 12.5), (0, 13.3), (-0.9, 12.5)], 0.0, 0.085 * ZS, "z_" + k)]
        # avenue colour band: detached, starts at r 20 (preview stub; H paves the real band along the avenue)
        if bands:
            a.append(floor_poly("band", [(-2.0, 20.0), (2.0, 20.0), (2.0, 34.0), (-2.0, 34.0)], 0.0, 0.07, "zs_" + k))
        objs += rot_about_z(a, -b)
        sc.add(rot_about_z(g, -b), kind="glow", part="Glow_" + z)   # one Neon part per zone (tinted by Color)
    sc.add(objs, part="RoseInlay")


# ====================================================================== Waystone v2 (rune belts)
def waystone_v2(sc):
    """The approved Waystone, with the 4 middle rune rows replaced by 4 zone-colour rune belts (bottom Meadow ->
    top Ruins, by level) between the gold collars; the floating gold ring moves up to z 26 above the upper collar."""
    st = []
    for i, (r, z) in enumerate(((8.5, 0.0), (7.0, 1.0), (5.5, 2.0))):
        st.append(cyl("step", (0, 0, z), r, 1.0, "plinth" if i == 0 else "stone", segs=32))
        st.append(cyl("lip", (0, 0, z + 0.85), r + 0.12, 0.15, "sand_lt", segs=32))
    sc.add(st)
    studs = []
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        studs.append(cyl("stud", (4.7 * math.cos(a), 4.7 * math.sin(a), 3.0), 0.32, 0.12, "rune", segs=8))
    sc.add(studs, kind="glow")
    sc.add([bx("base", -3.25, -3.25, 3.0, 3.25, 3.25, 7.0, "plinth", bevel=0.15),
            bx("basecap", -3.5, -3.5, 6.6, 3.5, 3.5, 7.0, "sand_lt", bevel=0.08)], part="WaystoneBase")
    z0, z1, w0, w1 = 7.0, 34.0, 4.4, 2.8

    def hw(z):
        return (w0 + (w1 - w0) * (z - z0) / (z1 - z0)) / 2

    def frustum(name, za, zb, grow, t):
        bm = bmesh.new()
        vs = []
        for z in (za, zb):
            h = hw(z) + grow
            vs += [bm.verts.new((sx * h, sy * h, z)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        bmesh.ops.convex_hull(bm, input=vs)
        return L.obj_from_bm(bm, name, t)
    shaft = frustum("shaft", z0, z1, 0.0, "stone")
    K.bevel_ob(shaft, 0.12)
    bm = bmesh.new()
    vs = [bm.verts.new((sx * (w1 / 2 + 0.2), sy * (w1 / 2 + 0.2), z1)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    vs.append(bm.verts.new((0, 0, z1 + 3.2)))
    bmesh.ops.convex_hull(bm, input=vs)
    objs = [shaft, L.obj_from_bm(bm, "cap", "sand_lt")]
    for zc in (11.0, 25.0):
        objs.append(frustum("collar", zc - 0.45, zc + 0.45, 0.22, "gold"))
    sc.add(objs)
    # remaining cyan rune rows (bottom one + top three), as approved
    runes = []
    seq = ["ring", "diamond", "chevron", "spiral"]
    for face in range(4):
        g = []
        for i, zc in enumerate((8.6, 27.4, 30.0, 32.4)):
            h = hw(zc)
            g += TL2.glyph(seq[(i + face) % 4], 0.0, zc, h - 0.05, h + 0.12, s=0.95 if zc < 20 else 0.8)
        runes += T(g, face * 90, (0, 0, 0))
    sc.add(runes, kind="glow", part="Runes")
    # 4 belts: a dark-trimmed band with one glyph per face in the zone colour
    belts, bglow = [], []
    for i, z in enumerate(ORDER):
        k = z.lower()
        zc = 13.4 + i * 3.1
        belts.append(frustum("belt", zc - 0.75, zc + 0.75, 0.14, "zd_" + k))
        belts.append(frustum("beltlip", zc - 0.86, zc - 0.7, 0.2, "gold"))
        belts.append(frustum("beltlip", zc + 0.7, zc + 0.86, 0.2, "gold"))
        for face in range(4):
            h = hw(zc) + 0.14
            g = TL2.glyph(seq[(i + face) % 4], 0.0, zc, h - 0.02, h + 0.1, s=0.62, tag="z_" + k)
            # a thin bright line along the belt each side of the glyph
            for sgn in (-1, 1):
                g.append(face_prism("bline", [(sgn * 0.75, zc - 0.07), (sgn * (h - 0.25), zc - 0.07),
                                              (sgn * (h - 0.25), zc + 0.07), (sgn * 0.75, zc + 0.07)], h - 0.02,
                                    h + 0.06, "z_" + k))
            bglow += T(g, face * 90, (0, 0, 0))
    sc.add(belts, part="RuneBelts")
    sc.add(bglow, kind="glow", part="BeltGlow")
    sc.add([L.annulus("halo", 3.0, 3.4, (0, 0, 26.0), K.X, K.Y, K.Z, -0.18, 0.18, segs=32, t="gold")], part="Ring")
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in ((0, 0, 39.0), (0, 0, 43.4), (1.25, 0, 41.2), (-1.25, 0, 41.2), (0, 1.25, 41.2),
                                    (0, -1.25, 41.2))]
    bmesh.ops.convex_hull(bm, input=vs)
    sc.add([L.obj_from_bm(bm, "crystal", "rune")], kind="glow", part="Crystal")


# ====================================================================== signpost
def signpost_drum(sc, at):
    """Owner's pick (2026-12-16): a ROUND stone drum instead of a post with boards (4 boards around a post read as a
    plus from above). 4 flat plaques face the 4 avenues at eye height (SurfaceGui: zone name + levels; each plaque
    names the zone its avenue leads to, like a milestone). A zone-colour chevron in the foot step points along the
    avenue; a glowing zone diamond over each plaque. Top view is a plain circle."""
    x0, y0 = at
    o, glow = [], []
    o.append(cyl("dfoot", (x0, y0, 0.0), 4.8, 0.6, "plinth", segs=32))
    o.append(cyl("dfootlip", (x0, y0, 0.5), 4.9, 0.12, "sand_lt", segs=32))
    o.append(cyl("drum", (x0, y0, 0.6), 3.4, 6.4, "stone", segs=32))
    o.append(cyl("dband", (x0, y0, 2.4), 3.5, 0.3, "sand_lt", segs=32))
    o.append(cyl("dcollar", (x0, y0, 6.8), 3.62, 0.4, "gold", segs=32))
    o.append(cyl("dcap", (x0, y0, 7.2), 3.7, 0.4, "sand_lt", segs=32))
    o.append(L.lathe("ddome", [(3.3, 0.0), (2.9, 0.7), (1.9, 1.3), (0.8, 1.6), (0.0, 1.65)], 32, t="stone"))
    L.transform(o[-1], Matrix.Translation(Vector((x0, y0, 7.6))))
    o.append(L.blob("dball", (x0, y0, 9.75), 0.55, subdiv=2, rough=0.0, t="brass"))
    for z in ORDER:
        k = z.lower()
        b = ARMS[z]
        g = [bx("pframe", -1.95, 2.7, 3.85, 1.95, 3.62, 6.2, "zd_" + k, bevel=0.06),
             bx("pface", -1.7, 3.0, 4.08, 1.7, 3.7, 5.97, "cream")]
        gl = [face_prism("pgem", [(0, 6.35), (0.38, 6.62), (0, 6.9), (-0.38, 6.62)], 3.45, 3.62, "z_" + k)]
        chev = [(-1.1, 3.65), (0.0, 4.2), (1.1, 3.65), (1.1, 3.95), (0.0, 4.5), (-1.1, 3.95)]
        gl.append(L.prism("dchev", chev, (0, 0, 0), K.X, K.Y, K.Z, 0.6, 0.66, t="z_" + k))
        # local frame: plaque on the +y side; face_prism draws in x-z at depth y -> rotate to the bearing
        o += T(g, -b, (x0, y0, 0))
        sc.add(T(gl, -b, (x0, y0, 0)), kind="glow", part="Glow_" + z)
        d = d2(b)
        sc.spots["Plaque_" + z] = tuple(Vector((x0, y0, 0)) + d * 3.72 + Vector((0, 0, 5.025)))
        TEXTS.append(("%s\n%s" % ZONES[z][:2], Vector((x0, y0, 0)) + d * 3.72 + Vector((0, 0, 5.02)), d, 0.4,
                      ZONES[z][2]))
    sc.add(o, part="Signpost")


# ====================================================================== school banners
def cloth(w, h, col, y0, y1):
    """Swallowtail-free banner: straight sides, chevron bottom (one point), in the x-z plane."""
    return face_prism("cloth", [(-w / 2, 0), (w / 2, 0), (w / 2, -h + 1.1), (0, -h), (-w / 2, -h + 1.1)], y0, y1, col)


def pole_banner(sc, at, facing_b, school):
    """Free-standing pole on a stone foot; the banner hangs from a ONE-sided arm (Gamma shape, no crossbar), its
    faces turned to `facing_b` (bearing the crest looks towards)."""
    x0, y0 = at
    col, glb = SCHOOLS[school]
    o = [bx("bfoot", -0.9, -0.9, 0, 0.9, 0.9, 0.7, "plinth", bevel=0.1), cyl("bpole", (0, 0, 0.7), 0.2, 12.3, "iron",
                                                                              segs=10)]
    o.append(L.blob("bball", (0, 0, 13.3), 0.4, subdiv=2, rough=0.0, t="brass"))
    o.append(bx("barm", 0.0, -0.13, 12.1, 3.9, 0.13, 12.4, "iron"))
    o.append(cyl("bknob", (3.9, 0, 12.25), 0.22, 0.0, "brass", segs=8))
    cl = T([cloth(3.2, 7.6, col, -0.08, 0.08)], 0, (2.15, 0, 12.0))
    trim = T([face_prism("ctrim", [(-1.6, -0.25), (1.6, -0.25), (1.6, 0.0), (-1.6, 0.0)], -0.1, 0.1, "gold")], 0,
             (2.15, 0, 12.0))
    objs = o + cl + trim
    rot = 90.0 - facing_b - 90.0   # cloth plane is x-z, its normal +-y; turn so the normal points along facing_b
    objs = T(objs, rot, (x0, y0, 0))
    sc.add(objs, part="Banner_" + school)
    c = Matrix.Rotation(math.radians(rot), 4, "Z") @ Vector((2.15, 0, 12.0 - 3.6)) + Vector((x0, y0, 0))
    CRESTS.append((glb, c + d2(facing_b) * 0.36, d2(facing_b), 2.6))
    CRESTS.append((glb, c - d2(facing_b) * 0.36, -d2(facing_b), 2.6))


def wall_banner_demo(sc, school, x0):
    """Over-door version on a mock hall front (wall plane y = 0, outside -y): iron rod on two short brackets
    straight out of the wall, cloth hanging in front of the wall above the door arch."""
    col, glb = SCHOOLS[school]
    o = [bx("wall", x0 - 7, 0, 0, x0 + 7, 1.2, 16, "stone"),
         bx("door", x0 - 2.6, -0.05, 0, x0 + 2.6, 0.3, 7.2, "recess")]
    o.append(bx("lintel", x0 - 3.2, -0.25, 7.2, x0 + 3.2, 0.3, 8.2, "sand_lt", bevel=0.06))
    o.append(bx("rod", x0 - 2.1, -1.35, 14.1, x0 + 2.1, -1.1, 14.35, "iron"))
    for sx in (-1.9, 1.9):
        o.append(bx("bracket", x0 + sx - 0.12, -1.35, 14.05, x0 + sx + 0.12, 0.0, 14.4, "iron"))
    o += T([cloth(3.6, 6.4, col, -1.3, -1.16)], 0, (x0, 0, 14.1))
    o.append(face_prism("ctrim", [(x0 - 1.8, 13.8), (x0 + 1.8, 13.8), (x0 + 1.8, 14.05), (x0 - 1.8, 14.05)], -1.34,
                        -1.12, "gold"))
    sc.add(o, part="WallBanner_" + school)
    CRESTS.append((glb, Vector((x0, -1.62, 14.1 - 3.0)), Vector((0, -1, 0)), 2.8))


# ====================================================================== S-passage arch
def lantern(cx, cy, ztop, objs, glow):
    """Hexagonal iron lantern with violet glass, hanging from ztop (rounded cap, no spike)."""
    objs.append(cyl("lchain", (cx, cy, ztop - 0.9), 0.06, 0.9, "iron", segs=6))
    objs.append(cyl("lcap", (cx, cy, ztop - 1.35), 0.62, 0.45, "iron", segs=6, r2=0.3))
    objs.append(cyl("lring", (cx, cy, ztop - 1.45), 0.66, 0.12, "brass", segs=6))
    glow.append(cyl("lglass", (cx, cy, ztop - 3.0), 0.48, 1.55, "z_ruins", segs=6))
    for k in range(6):
        a = math.radians(k * 60 + 30)
        objs.append(cyl("lbar", (cx + 0.52 * math.cos(a), cy + 0.52 * math.sin(a), ztop - 3.0), 0.05, 1.55, "iron",
                        segs=4))
    objs.append(cyl("lbase", (cx, cy, ztop - 3.25), 0.4, 0.25, "iron", segs=6, r2=0.62))


def ruins_arch(sc):
    """Free-standing stone arch over the violet avenue (8 wide): opening 10 x 13 (crown), piers 3 x 3, flat
    cornice; plain keystone with a violet diamond rune; 4 lanterns on one-sided iron arms (2 each face)."""
    objs, glow = [], []
    W2, R, zs, D = 5.0, 5.0, 8.0, 1.6     # half opening, arch radius, springing height, half depth
    for sx in (-1, 1):
        x_in, x_out = sx * W2, sx * (W2 + 3.0)
        objs.append(bx("pier", min(x_in, x_out), -D, 0, max(x_in, x_out), D, zs, "stone", bevel=0.1))
        objs.append(bx("pplinth", min(x_in, x_out) - 0.25, -D - 0.25, 0, max(x_in, x_out) + 0.25, D + 0.25, 1.1,
                       "plinth", bevel=0.08))
        objs.append(bx("impost", min(x_in, x_out) - 0.15, -D - 0.15, zs - 0.4, max(x_in, x_out) + 0.15, D + 0.15,
                       zs, "sand_lt", bevel=0.06))
    # spandrel block with the round opening cut as voussoirs
    top = zs + R + 2.6
    n = 11
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        p = [(R * math.cos(a0), zs + R * math.sin(a0)), ((R + 1.6) * math.cos(a0), zs + (R + 1.6) * math.sin(a0)),
             ((R + 1.6) * math.cos(a1), zs + (R + 1.6) * math.sin(a1)), (R * math.cos(a1), zs + R * math.sin(a1))]
        objs.append(face_prism("vous", p, -D, D, "vous2" if i % 2 else "vous"))
    # spandrels: fill between the voussoir ring and the rectangle (two side pieces)
    for sx in (-1, 1):
        pts = [(sx * (W2 + 3.0), zs), (sx * (R + 1.6), zs)]
        for j in range(9):
            a = math.pi / 2 * j / 8
            pts.append((sx * (R + 1.6) * math.cos(a), zs + (R + 1.6) * math.sin(a)))
        pts += [(0.0, top), (sx * (W2 + 3.0), top)]
        if sx < 0:
            pts = list(reversed(pts))
        objs.append(face_prism("spandrel", pts, -D + 0.1, D - 0.1, "stone"))
    objs.append(bx("cornice", -(W2 + 3.4), -D - 0.35, top, W2 + 3.4, D + 0.35, top + 0.8, "sand_lt", bevel=0.08))
    objs.append(bx("attic", -(W2 + 2.6), -D + 0.1, top + 0.8, W2 + 2.6, D - 0.1, top + 2.2, "stone", bevel=0.08))
    objs.append(bx("coping", -(W2 + 2.9), -D - 0.1, top + 2.2, W2 + 2.9, D + 0.1, top + 2.6, "sand_lt", bevel=0.06))
    objs.append(face_prism("key", [(-0.75, zs + R - 0.1), (0.75, zs + R - 0.1), (1.0, zs + R + 1.9),
                                   (-1.0, zs + R + 1.9)], -D - 0.15, D + 0.15, "sand_lt"))
    for sy in (-1, 1):
        g = TL2.glyph("diamond", 0.0, zs + R + 0.9, -D - 0.27, -D - 0.12, s=0.55, tag="z_ruins")
        glow += g if sy < 0 else T(g, 180, (0, 0, 0))
        # lantern arms: straight out of each pier face (one-sided), lantern hangs at the arm end
        for sx in (-1, 1):
            xa = sx * (W2 + 1.5)
            ya = sy * (D + 1.6)
            objs.append(bx("larm", xa - 0.1, min(sy * D, ya), 6.9, xa + 0.1, max(sy * D, ya), 7.15, "iron"))
            ya0, ya1 = sorted((sy * D, sy * (D + 0.15)))
            objs.append(bx("lplate", xa - 0.35, ya0, 6.5, xa + 0.35, ya1, 7.6, "iron"))
            lantern(xa, ya, 6.9, objs, glow)
            sc.spots["Lantern_%s%s" % ("W" if sx < 0 else "E", "S" if sy < 0 else "N")] = (xa, ya, 6.9 - 3.0 + 0.775)
    for sx in (-1, 1):   # collision: 2 piers + the block above the opening (crown at 13)
        sc.box("Pier" + ("W" if sx < 0 else "E"), sx * W2, -D - 0.25, 0, sx * (W2 + 3.25), D + 0.25, zs)
    sc.box("Top", -(W2 + 3.4), -D - 0.35, zs + R, W2 + 3.4, D + 0.35, top + 2.6)
    sc.add(objs, part="Arch")
    sc.add(glow, kind="glow", part="ArchGlow")


# ====================================================================== staging extras
def import_crest(glb, loc, facing, height):
    path = os.path.join(MODELS, glb)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    if not new:
        return
    for o in new:
        o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    if len(new) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mn, mx = L.bbox([ob])
    c = (mn + mx) / 2
    s = height / max(1e-6, mx.z - mn.z)
    # crest relief faces Blender -Y after import; turn -Y to `facing`, and halve the depth (flat on cloth)
    ang = math.atan2(facing.y, facing.x) + math.pi / 2
    M = (Matrix.Translation(Vector(loc)) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Scale(s, 4)
         @ Matrix.Scale(0.5, 4, Vector((0, 1, 0))) @ Matrix.Translation(-c))
    ob.data.transform(M)
    ob.matrix_world = Matrix.Identity(4)


def add_text(body, loc, facing, size, colour):
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = body
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.space_line = 0.95
    ob = bpy.data.objects.new("txt", cu)
    bpy.context.scene.collection.objects.link(ob)
    ang = math.atan2(facing.y, facing.x) + math.pi / 2   # text faces -Y after the X turn
    ob.rotation_euler = (math.radians(90), 0, ang)
    ob.location = loc
    m = bpy.data.materials.new("txtm")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*TL.srgb_lin(tuple(int(v * 0.55) for v in colour)), 1)
    ob.data.materials.append(m)


def plaza_ground():
    """Cobble disc + the 4 avenue bands leaving the rose (visual context only)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=40, depth=0.04, location=(0, 0, 0.0), vertices=64)
    g = bpy.context.object
    m = bpy.data.materials.new("cob")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*TL.srgb_lin((166, 158, 140)), 1)
    g.data.materials.append(m)


def finish_and_stage(sc, extra=None):
    painted = TL.finish(sc)
    cam = TL.stage(sc, painted)
    if extra:
        extra()
    for glb, loc, facing, h in CRESTS:
        import_crest(glb, loc, facing, h)
    for t in TEXTS:
        add_text(*t)
    tris = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in painted)
    parts = {}
    for ob, _, part in painted:
        parts[part or "Main"] = parts.get(part or "Main", 0) + sum(len(p.vertices) - 2 for p in ob.data.polygons)
    return cam, tris, parts


def build_compass():
    sc = TL2.new_scene((-230, 230), ("S", -40), (-32, -32, 32, 32))
    rose(sc)
    waystone_v2(sc)
    signpost_drum(sc, SIGNPOST_AT)   # on the SW diagonal, in the gap between the Ruins and Iron arcs
    # pole banners dropped (variant B): the school banners hang over the hall doors (build_wallbanners)
    return sc


def build_arch():
    sc = TL2.new_scene((-196, 312), ("E", 30), (-9, -3, 9, 3))
    ruins_arch(sc)
    return sc


def build_wallbanners():
    sc = TL2.new_scene((0, 0), ("S", -12), (-30, -2, 30, 2))
    for i, school in enumerate(("Shield", "Shadows", "Hunt", "Arcane")):
        wall_banner_demo(sc, school, -24 + i * 16)
    return sc


TL.MODEL_NAME.update({"rose": "CompassRose", "drum": "CompassDrum", "arch": "RuinsArch"})


def exp_rose():
    sc = TL2.new_scene((-230, 230), ("S", -40), (-19, -19, 19, 19))
    rose(sc, bands=False)          # the avenue colour bands are H's paving
    return sc


def exp_drum():
    sc = TL2.new_scene((-230 + SIGNPOST_AT[0], 230 - SIGNPOST_AT[1]), ("S", -10), (-5, -5, 5, 5))
    signpost_drum(sc, (0.0, 0.0))  # origin = drum centre on the ground; collision = 2 cylinders (Studio setup)
    return sc


def exp_arch():
    sc = TL2.new_scene((-230, 320), ("S", -10), (-9, -3, 9, 3))
    ruins_arch(sc)                 # opening along local Z: yaw 0 straddles a N-S avenue
    return sc


EXPORT_BUILD = {"rose": exp_rose, "drum": exp_drum, "arch": exp_arch}

VIEWS = {
    "compass": [("overview", (34, -52, 30), (0, 2, 6)), ("spawn", (0, -26, 5.2), (0, 0, 14)),
                ("belts", (9, -12, 17), (0, 0, 18.5)), ("signpost", (-13.4, -27, 6.0), (-13.4, -13.4, 5.2)),
                ("signside", (-27, -4, 7.5), (-13.4, -13.4, 4.8)), ("top", (0, -0.01, 95), (0, 0, 0))],
    "arch": [("front", (11, -24, 8), (0, 0, 8)), ("side", (-20, 14, 6), (0, 0, 7.5))],
    "wallbanners": [("front", (0, -64, 10), (0, 0, 9)), ("close", (-9, -14, 11), (-8, 0, 11))],
}
BUILD = {"compass": build_compass, "arch": build_arch, "wallbanners": build_wallbanners}


def main():
    if EXPORT:
        os.makedirs(EXPORT, exist_ok=True)
        for name in (args[1:] or list(EXPORT_BUILD)):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            L.reset(31)
            rng.seed(31)
            sc = EXPORT_BUILD[name]()
            TL.export_building(name, sc, TL.finish(sc), EXPORT)
        return
    which = args[1:] or list(BUILD)
    info = {}
    for name in which:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(31)
        rng.seed(31)
        CRESTS.clear()
        TEXTS.clear()
        sc = BUILD[name]()
        cam, tris, parts = finish_and_stage(sc, plaza_ground if name == "compass" else None)
        info[name] = {"tris": tris, "parts": parts}
        bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1400, 1000
        for v, loc, look in VIEWS[name]:
            if v == "top":
                cam.data.lens = 50
            else:
                cam.data.lens = 28 if name == "compass" and v in ("overview", "spawn") else 35
            TL.shoot(cam, loc, look, os.path.join(OUT, "%s-%s.png" % (name, v)))
    json.dump(info, open(os.path.join(OUT, "compass.json"), "w"), indent=1)
    print("INFO", json.dumps(info))


if __name__ == "__main__":
    main()
