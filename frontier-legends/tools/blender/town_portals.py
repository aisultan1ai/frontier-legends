"""Greenhaven hub: 4 zone portal gates for the town wall + horizon backdrop silhouettes.

    blender --background --factory-startup --python tools/blender/town_portals.py -- concepts/25-town/portals
    blender --background --factory-startup --python tools/blender/town_portals.py -- concepts/25-town/portals --export models/town/portals

Portal gates (same light stone and painter as the North Gate and the wall kit; they sit in the wall like a wall piece):
  * Meadow  (N): green and gold, wheat sheaves on the pylons, gold keystone, green banners; gold portal.
  * Forest  (E): roots draping over the arch, a leafy canopy on top, glowing emerald orbs; emerald portal.
  * Iron    (W): iron bands and an iron cap with snow, frost-blue ore crystal clusters; frost-blue portal.
  * Ruins   (S): ancient broken arch in older grey stone, glowing runes, fallen blocks; violet portal (zone colour since 2026-12-16).
Every gate: opening 12 wide, crown 14.5, a glowing PortalSurface in the middle of the passage, a LevelPlaque at eye
height on the town side of the left pylon (for a SurfaceGui: zone name + level range).

Owner rules: no X or cross shapes, no portcullis grid, no spires, no religious symbols, no crescents; runes are
rings, diamonds, chevrons and spirals; iron straps horizontal only; wheat stalks only fan upward from the binding.

Axes (Blender): the gate runs along x, the OUTSIDE of the town (towards the zone) is +y (Roblox -Z, LookVector),
z up. Pivot = ground level on the wall centre line, middle of the gate. Wall kit pieces butt onto x = +-13.

Backdrops: low-poly silhouette bands on arcs around the town centre (pivot = town centre on the ground, facing +y =
Roblox -Z), 3 layers each (near / mid / far), split into 2 halves so no part exceeds 2048 studs. No collision.
"""

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_walls as W  # noqa: E402  (library import; parses the same <out_dir> argument)
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

TL2, TL, K, L = W.TL2, W.TL, W.K, W.L
bx, cyl, face_prism, side_prism, T = TL.bx, TL.cyl, TL.face_prism, TL.side_prism, TL.T
P = K.PAL
rng = K.rng

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = None
if "--export" in args:
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
OUT = os.path.abspath(args[0] if args else "concepts/25-town/portals")
os.makedirs(OUT, exist_ok=True)

C = K.L.C
P.update({
    "meadow_banner": C(58, 112, 52), "wheat": C(222, 184, 92), "wheat_dk": C(176, 136, 64), "gold": K.hexc("D4A84B"),
    "root": C(92, 74, 60), "root_dk": C(70, 56, 46), "mossy": C(108, 132, 72), "orb": C(90, 240, 150),
    "leaf_glow": C(90, 240, 150), "iron_dk": C(58, 60, 66), "snow": C(240, 244, 250), "crystal": C(150, 214, 255),
    "crystal_dk": C(96, 160, 220), "rune_teal": C(80, 236, 214), "plaque": C(52, 58, 70),
    "p_meadow": C(255, 214, 112), "p_forest": C(80, 236, 150), "p_iron": C(150, 214, 255), "p_ruins": C(150, 100, 220),
})
THEME_GLOW = {"Meadow": (255, 214, 112), "Forest": (80, 236, 150), "Iron": (150, 214, 255), "Ruins": (150, 100, 220)}  # violet since the 2026-12-16 hub plan

_base_paint = K.paint_fn


def paint_fn2(roof_col=None):
    """Wall-kit painter plus the portal tags (older ruin stone, moss, roots, snow)."""
    base = _base_paint(roof_col)

    def fn(c, n, tg):
        b = tg.rstrip("0123456789")
        if b in ("ruin", "ruinv"):
            f = L.smooth_noise((c.x * 0.3, c.z * 0.35, c.y * 0.3 + 4))
            col = L.mix(C(138, 140, 128), C(184, 182, 166), 0.5 + 0.55 * f)
            if b == "ruinv":
                col = L.shade(col, 1.06 if tg.endswith("2") else 0.96)
            if n.z > 0.6:  # mossy tops
                col = L.mix(col, P["mossy"], 0.55)
            elif c.z < 1.5:
                col = L.mix(col, P["mossy"], 0.25)
            return col
        if b == "root":
            return P["root"] if int(math.floor(c.z / 1.1)) % 2 else P["root_dk"]
        if b == "wheatcol":
            return P["wheat"] if int(math.floor((c.x + c.y) * 3)) % 2 else P["wheat_dk"]
        return base(c, n, tg)
    return fn


K.paint_fn = paint_fn2

# ------------------------------------------------------------------ common gate body
GW, GD = 13.0, 4.0          # half width (x -13..13), half depth (y -4..4)
OW, SPRING = 12.0, 8.5      # opening width, springing height (crown 14.5)
VR_IN, VR_OUT = 6.0, 7.3    # voussoir ring radii


def arch_band(w_in, w_out, z0, spring, n=16):
    """Flat band following an arched opening: jambs up from z0 and the semicircle over them."""
    ri, ro = w_in / 2, w_out / 2
    outer = [(-ro, z0)] + [(ro * math.cos(math.pi - math.pi * i / n), spring + ro * math.sin(math.pi - math.pi * i / n))
                           for i in range(n + 1)] + [(ro, z0)]
    inner = [(ri, z0)] + [(ri * math.cos(math.pi * i / n), spring + ri * math.sin(math.pi * i / n))
                          for i in range(n + 1)] + [(-ri, z0)]
    return outer + inner


def arch_band_quads(name, w_in, w_out, z0, spring, y0, y1, tag, n=16):
    """arch_band as convex quads (jambs + one quad per arc step). A single U-shaped polygon triangulated into a fan
    that filled the whole opening in Roblox (C's capture, 2026-12-16)."""
    ri, ro = w_in / 2, w_out / 2
    out = []
    for sx in (-1, 1):
        x0, x1 = sorted((sx * ri, sx * ro))
        out.append(face_prism(name, [(x0, z0), (x1, z0), (x1, spring), (x0, spring)], y0, y1, tag))
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        q = [(ri * math.cos(a0), spring + ri * math.sin(a0)), (ro * math.cos(a0), spring + ro * math.sin(a0)),
             (ro * math.cos(a1), spring + ro * math.sin(a1)), (ri * math.cos(a1), spring + ri * math.sin(a1))]
        out.append(face_prism(name, q, y0, y1, tag))
    return out


def body_std(sc, h):
    """Light-stone gate body: two stone faces with the arched opening, voussoir rings on both faces."""
    for side in ("N", "S"):
        rot, o, Lw = TL.side_frame((-GW, -GD, GW, GD), side)
        objs, _ = TL.stone_wall(Lw, h, GD, [{"u": GW, "kind": "door", "w": OW, "spring": SPRING}])
        sc.add(T(objs, rot, (o[0], o[1], 0)))
    for y0, y1 in ((-GD - 0.35, -GD + 0.05), (GD - 0.05, GD + 0.35)):
        sc.add(K.voussoirs(0, SPRING, VR_IN, VR_OUT, y0, y1, n=9))
    for sx in (-1, 1):  # quoins at the four outer corners
        sc.add(W.quoin_col(sx * GW, -GD, sx, -1, TL.PL_H, h - 0.5) + W.quoin_col(sx * GW, GD, sx, 1, TL.PL_H, h - 0.5))


def portal_parts(sc, theme):
    """Glowing portal surface (middle of the passage), glowing rim bands on both faces, level plaque (town side)."""
    surf = face_prism("portal", TL.K.arch_poly(OW - 0.2, 0.05, SPRING, n=16), -0.12, 0.12, "p_" + theme.lower())
    sc.add([surf], kind="glow", part="PortalSurface")
    rims = []
    for y0, y1 in ((-GD - 0.12, -GD + 0.02), (GD - 0.02, GD + 0.12)):
        rims += arch_band_quads("rim", OW - 0.1, OW + 0.5, 0.0, SPRING, y0, y1, "p_" + theme.lower())
    sc.add(rims, kind="glow")
    # level plaque: town side (-y) of the left pylon (-x), eye height
    u, z0, z1, w = -9.5, 5.4, 8.6, 5.2
    sc.add([bx("pq_frame", u - w / 2 - 0.4, -GD - 0.3, z0 - 0.4, u + w / 2 + 0.4, -GD + 0.05, z1 + 0.4, "sand_lt", bevel=0.08)])
    sc.add([bx("pq_panel", u - w / 2, -GD - 0.42, z0, u + w / 2, -GD - 0.25, z1, "plaque")], part="LevelPlaque")
    sc.spots = {"Portal surface centre (touch trigger)": (0, 0, SPRING / 2 + 2),
                "Town-side approach": (0, -10, 0), "LevelPlaque (SurfaceGui Face = Back, town side)": (u, -GD - 0.42, 7.0)}


def coll_std(sc, h, top_extra=0.0):
    sc.box("PylonW", -GW, -GD, 0, -OW / 2, GD, h + top_extra)
    sc.box("PylonE", OW / 2, -GD, 0, GW, GD, h + top_extra)
    sc.box("Lintel", -OW / 2, -GD, SPRING + OW / 2, OW / 2, GD, h + top_extra)
    sc.box("PortalBack", -OW / 2, 0.15, 0, OW / 2, 0.6, SPRING + OW / 2)  # stops walk-through until the teleport is wired


def on_face(objs, face):
    """Canonical wall-plane decor (outer face y = 0, decor towards +y) onto the gate's outer (+1) or town (-1) face."""
    return T(objs, 0, (0, GD, 0)) if face > 0 else T(objs, 180, (0, -GD, 0))


# ------------------------------------------------------------------ Meadow (N): green and gold, wheat
def wheat_sheaf(cx, cy, z, s=1.0, seed=0):
    r = random.Random(seed)
    o = [cyl("stems", (cx, cy, z), 0.85 * s, 1.7 * s, "wheatcol", segs=10, r2=0.6 * s),
         cyl("bind", (cx, cy, z + 1.25 * s), 0.78 * s, 0.45 * s, "gold", segs=10)]
    n = 13
    for i in range(n):
        a = 2 * math.pi * i / n + r.uniform(-0.15, 0.15)
        tilt = math.radians(r.uniform(6, 24) if i % 3 else r.uniform(0, 6))
        ln = r.uniform(3.0, 3.8) * s
        d = Vector((math.sin(tilt) * math.cos(a), math.sin(tilt) * math.sin(a), math.cos(tilt)))
        b = Vector((cx, cy, z + 1.6 * s)) + Vector((math.cos(a), math.sin(a), 0)) * 0.3 * s
        tip = b + d * ln
        o.append(L.tube("stalk", [b, b + d * ln * 0.5, tip], [0.07 * s, 0.06 * s, 0.05 * s], sides=4, t="wheat"))
        ear = L.blob("ear", tip + d * 0.45 * s, 0.24 * s, scale=(1, 1, 2.4), subdiv=0, rng=r, rough=0.05, t="wheatcol")
        o.append(ear)
    return o


def gate_meadow(sc):
    h = 19.0
    body_std(sc, h)
    TL2.crenel(sc, (-GW, -GD, GW, GD), h)
    for sx in (-1, 1):  # pedestals rising out of the parapet, gold wheat sheaves on top
        sc.add([bx("ped", sx * 10 - 2.2, -2.2, h, sx * 10 + 2.2, 2.2, h + 3.6, "quoin", bevel=0.1),
                bx("pedcap", sx * 10 - 2.6, -2.6, h + 3.6, sx * 10 + 2.6, 2.6, h + 4.1, "plinth", bevel=0.1)])
        sc.add(wheat_sheaf(sx * 10, 0, h + 4.1, s=1.5, seed=5 + sx))
        for face in (-1, 1):  # green banners with a gold ring emblem on both faces of both pylons
            u = sx * 9.6 * face
            sc.add(on_face(TL2.banner(u, 15.6, "meadow_banner", w=3.4, h=8.0), face))
    for face in (-1, 1):  # gold keystone + sun ring over the arch
        ear = [bx("key", -0.9, 0.0, SPRING + VR_IN - 0.2, 0.9, 0.55, SPRING + VR_OUT + 0.3, "gold", bevel=0.08),
               bx("stem", -0.09, 0.0, 15.9, 0.09, 0.35, 18.4, "gold")]
        for k in range(5):  # grains alternate left / right up the stem, tilted upward (a single wheat ear)
            z, sx_ = 16.3 + 0.42 * k, (-1 if k % 2 == 0 else 1)
            ear.append(face_prism("grain", [(0, z), (sx_ * 0.55, z + 0.3), (sx_ * 0.62, z + 0.75), (sx_ * 0.12, z + 0.5)],
                                  0.05, 0.4, "gold"))
        ear.append(face_prism("tipg", [(0, 18.3), (0.3, 18.75), (0, 19.3), (-0.3, 18.75)], 0.05, 0.4, "gold"))
        sc.add(on_face(ear, face))
    portal_parts(sc, "Meadow")
    coll_std(sc, h + 3.0)
    sc.box("PedW", -12.6, -2.6, h, -7.4, 2.6, h + 9.5)
    sc.box("PedE", 7.4, -2.6, h, 12.6, 2.6, h + 9.5)


# ------------------------------------------------------------------ Forest (E): roots, leaves, emerald glow
def gate_forest(sc):
    h = 18.0
    body_std(sc, h)
    sc.add([bx("coping", -GW - 0.3, -GD - 0.3, h, GW + 0.3, GD + 0.3, h + 0.8, "mossy", bevel=0.12)])
    r = random.Random(31)
    canopy = []
    for i in range(11):  # leafy crown along the top, bulging over both faces
        x = -12 + 24 * i / 10 + r.uniform(-1, 1)
        canopy.append(L.blob("leaf", (x, r.uniform(-1.5, 1.5), h + 2.4 + r.uniform(0, 2.2)), r.uniform(2.8, 3.8),
                             scale=(1.15, 1.1, 0.8), subdiv=1, rng=r, rough=0.16, t="canopy"))
    for sx in (-1, 1):  # canopy spilling down the outer corners
        canopy.append(L.blob("leafc", (sx * 13.4, r.uniform(-1, 1), h - 1.2), 2.6, scale=(0.9, 1.3, 1.1), subdiv=1, rng=r,
                             rough=0.16, t="canopy"))
    sc.add(canopy)
    roots = []
    for face in (-1, 1):
        y = face * (GD + 0.35)
        lanes = [(-GW - 0.3, 0.0), (GW + 0.3, 1.0), (8.6, 2.0)] if face < 0 else [(-GW - 0.3, 3.0), (-8.4, 4.0), (GW + 0.3, 5.0),
                                                                                 (8.8, 6.0)]
        for x, k in lanes:  # roots hug the face, swell where they leave the canopy and flare at the ground
            pts, rad = [], []
            for j in range(11):
                f = j / 10
                sway = 0.9 * math.sin(f * 4.2 + k * 1.7) * (1 - 0.6 * f)
                pts.append((x + sway + (1.2 * f ** 3 * (1 if x > 0 else -1)), y + face * (0.15 * math.sin(f * 6 + k)),
                            h + 1.2 - (h + 1.2) * f))
                rad.append(0.85 - 0.45 * f + (0.5 * (f - 0.8) * 5 if f > 0.8 else 0.0))
            roots.append(L.tube("root", pts, rad, sides=6, t="root"))
            for sd in (-1, 1):  # two small foot roots spreading on the ground
                bx0 = pts[-1][0]
                roots.append(L.tube("foot", [(bx0, y, 0.6), (bx0 + sd * 1.1, y + face * 0.6, 0.25), (bx0 + sd * 1.9, y + face * 1.3, 0.05)],
                                    [0.4, 0.28, 0.12], sides=5, t="root"))
        # one root following the arch over the opening (a single curve, no crossing)
        pts = [(VR_OUT + 0.4) * math.cos(math.pi * j / 14) for j in range(15)]
        arc = [((VR_OUT + 0.45) * math.cos(math.pi * j / 14), y, SPRING + (VR_OUT + 0.45) * math.sin(math.pi * j / 14))
               for j in range(15)]
        roots.append(L.tube("rootarch", arc, [0.32 + 0.12 * math.sin(j * 0.9) for j in range(15)], sides=6, t="root"))
    sc.add(roots)
    glow = []
    for x, z, y in ((-6.5, h + 0.2, -GD - 1.6), (5.8, h + 0.4, -GD - 1.4), (-2.0, h + 0.8, GD + 1.6), (7.5, h + 0.1, GD + 1.5),
                    (-9.6, h - 0.6, -GD - 1.2)):
        glow.append(L.blob("orb", (x, y, z - 2.2), 0.42, subdiv=1, rng=r, rough=0.04, t="orb"))
        roots.append(L.tube("vine", [(x, y, z - 1.75), (x, y, z + 0.6)], [0.06, 0.06], sides=4, t="root"))
    for face in (-1, 1):  # glowing leaf over the arch: pointed leaf with a single midrib slot
        leaf = [(0, 15.4), (0.9, 16.3), (1.05, 17.3), (0.6, 18.1), (0, 18.6), (-0.6, 18.1), (-1.05, 17.3), (-0.9, 16.3)]
        glow += on_face([face_prism("leafem", leaf, 0.05, 0.3, "leaf_glow")], face)
        sc.add(on_face([face_prism("rib", [(-0.08, 15.6), (0.08, 15.6), (0.08, 18.2), (-0.08, 18.2)], 0.3, 0.42, "root")], face))
    sc.add(roots[-5:])
    sc.add(glow, kind="glow")
    portal_parts(sc, "Forest")
    coll_std(sc, h + 0.8)


# ------------------------------------------------------------------ Iron Hills (W): iron, ore crystals, frost blue
def crystal(base, d, r, ln, tag="crystal"):
    """Hexagonal ore crystal with a pointed tip, growing from base along d."""
    ob = L.lathe("cry", [(r, 0.0), (r * 1.05, ln), (0.0, ln + r * 1.7)], 6, t=tag)
    d = Vector(d).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    L.transform(ob, Matrix.Translation(Vector(base)) @ q.to_matrix().to_4x4())
    return ob


def crystal_cluster(cx, cy, z, s, seed, out=1):
    r = random.Random(seed)
    o = []
    for i in range(5):
        a = r.uniform(0, 2 * math.pi)
        tilt = math.radians(0 if i == 0 else r.uniform(18, 38))
        d = (math.sin(tilt) * math.cos(a) + 0.25 * out * (i > 0), math.sin(tilt) * math.sin(a), math.cos(tilt))
        o.append(crystal((cx + r.uniform(-0.5, 0.5) * s, cy + r.uniform(-0.5, 0.5) * s, z - 0.3), d,
                         (0.55 if i == 0 else r.uniform(0.3, 0.45)) * s, (3.6 if i == 0 else r.uniform(1.6, 2.6)) * s))
    return o


def gate_iron(sc):
    h = 20.0
    body_std(sc, h)
    # battered stone skirts at both ends (wider base), iron bands around the pylons, iron cap with snow
    for sx in (-1, 1):
        sc.add([side_prism("skirt", [(-GD - 0.6, 0), (GD + 0.6, 0), (GD + 0.2, 4.5), (-GD - 0.2, 4.5)],
                           sx * GW, sx * (GW + 1.4), "plinth")])
        for z in (4.6, 10.6, 16.6):
            sc.add([bx("band", min(sx * (GW + 0.25), sx * (OW / 2 - 0.15)), -GD - 0.25, z,
                       max(sx * (GW + 0.25), sx * (OW / 2 - 0.15)), GD + 0.25, z + 0.55, "iron")])
    sc.add([bx("cap", -GW - 0.6, -GD - 0.6, h, GW + 0.6, GD + 0.6, h + 1.1, "iron_dk", bevel=0.1),
            bx("cap2", -GW + 1.2, -GD + 0.4, h + 1.1, GW - 1.2, GD - 0.4, h + 2.2, "iron_dk", bevel=0.1),
            bx("snow", -GW - 0.4, -GD - 0.4, h + 1.1, GW + 0.4, GD + 0.4, h + 1.32, "snow"),
            bx("snow2", -GW + 1.4, -GD + 0.6, h + 2.2, GW - 1.4, GD - 0.6, h + 2.45, "snow")])
    for face in (-1, 1):  # iron keystone plate with a frost crystal diamond
        sc.add(on_face([bx("keyp", -1.4, 0.0, SPRING + VR_IN - 0.3, 1.4, 0.5, SPRING + VR_OUT + 1.0, "iron_dk", bevel=0.08)], face))
        sc.add(on_face([face_prism("dia", [(0, 14.4), (0.8, 15.5), (0, 16.6), (-0.8, 15.5)], 0.5, 0.75, "crystal")], face),
               kind="glow")
    glow = []
    for sx in (-1, 1):
        glow += crystal_cluster(sx * 10.5, 0, h + 2.2, 1.6, 40 + sx, out=sx)
        for face in (-1, 1):
            glow += crystal_cluster(sx * (GW + 0.8), face * (GD + 0.6), 0.2, 0.85, 50 + sx * 3 + face, out=sx)
    sc.add(glow, kind="glow")
    portal_parts(sc, "Iron")
    coll_std(sc, h + 2.2)
    sc.box("SkirtW", -GW - 1.4, -GD - 0.6, 0, -GW, GD + 0.6, 4.5)
    sc.box("SkirtE", GW, -GD - 0.6, 0, GW + 1.4, GD + 0.6, 4.5)


# ------------------------------------------------------------------ Ruins (S): ancient carved stone, teal runes
def gate_ruins(sc):
    r = random.Random(77)
    blocks = []
    # pylons in older stone, broken tops (left taller), plinths
    blocks += [W.gbox("pyW", -GW, -GD, 0, -OW / 2, GD, 19.5, "ruin", nx=3, ny=3, nz=6),
               W.gbox("pyE", OW / 2, -GD, 0, GW, GD, 15.8, "ruin", nx=3, ny=3, nz=5),
               bx("brkW1", -GW, -GD, 19.5, -9.6, GD, 23.4, "ruin"), bx("brkW2", -9.6, -GD, 19.5, -7.6, 1.2, 21.6, "ruin"),
               bx("brkW3", -GW, -1.0, 23.4, -11.0, GD, 24.6, "ruin"),
               bx("brkE1", 9.2, -GD, 15.8, GW, GD, 17.6, "ruin"), bx("brkE2", 6.0, -0.6, 15.8, 9.2, GD, 16.7, "ruin")]
    for sx in (-1, 1):
        blocks.append(bx("plinth", sx * GW + (0.4 if sx > 0 else -0.4), -GD - 0.4, 0, sx * OW / 2, GD + 0.4, 1.3, "plinth",
                         bevel=0.1))
    for z in (6.2, 12.4):  # carved string courses on the pylons (stop where the pylon is broken)
        for x0, x1, ztop in ((-GW - 0.2, -OW / 2, 19.5), (OW / 2, GW + 0.2, 15.8)):
            if z < ztop:
                blocks.append(bx("course", x0, -GD - 0.25, z, x1, GD + 0.25, z + 0.6, "ruinv", bevel=0.06))
    # spandrel over the arch with a broken top edge
    top = [(-OW / 2, 18.6), (-3.4, 18.6), (-3.4, 17.6), (-1.0, 17.6), (-1.0, 18.2), (1.6, 18.2), (1.6, 16.8), (3.8, 16.8),
           (3.8, 16.2), (OW / 2, 16.2)]  # broken in flat steps
    arc = [(OW / 2 * math.cos(math.pi * j / 16), SPRING + OW / 2 * math.sin(math.pi * j / 16)) for j in range(17)]
    blocks.append(face_prism("spandrel", top + arc, -GD + 0.1, GD - 0.1, "ruin"))
    for y0, y1 in ((-GD - 0.35, -GD + 0.1), (GD - 0.1, GD + 0.35)):
        blocks += K.voussoirs(0, SPRING, VR_IN, VR_OUT, y0, y1, n=9, t="ruinv")
    # fallen blocks and a broken column stub
    for x, y, rz, s in ((-16.5, -6.5, 18, 1.4), (-15.0, 5.2, -30, 1.1), (15.8, -5.8, 40, 1.6), (17.4, -2.6, 8, 0.9),
                        (14.2, 6.4, -12, 1.2)):
        b = bx("fallen", -s, -s * 0.7, 0, s, s * 0.7, s * 1.2, "ruin", bevel=0.08)
        L.transform(b, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rz), 4, "Z")
                    @ Matrix.Rotation(math.radians(r.uniform(-8, 8)), 4, "Y"))
        blocks.append(b)
    blocks.append(cyl("stub", (-17.0, -1.0, 0), 1.1, 5.2, "ruin", segs=10))
    sc.add(blocks)
    W.place(sc, "Ivy", 10.6, GD, 0)
    W.place(sc, "Ivy", -11.4, GD, 0)
    W.place(sc, "Ivy", 11.0, -GD, 180)
    # teal runes: one glyph on each voussoir of both faces, two on the pylon faces, two floating shards over the crown
    runes = []
    kinds = ("ring", "diamond", "chevron", "spiral")
    for face in (-1, 1):
        for i in range(9):
            a = math.pi * (i + 0.5) / 9
            cx, cz = (VR_IN + VR_OUT) / 2 * math.cos(a), SPRING + (VR_IN + VR_OUT) / 2 * math.sin(a)
            runes += on_face(TL2.glyph(kinds[i % 4], cx, cz, 0.3, 0.45, s=0.42, tag="rune_teal"), face)
        for x, z, kd in ((-9.5 * face, 11.5, "spiral"), (9.5 * face, 6.0, "ring")):
            if face < 0 and x < 0 and z < 9:  # keep the plaque spot on the town side clear
                continue
            runes += on_face(TL2.glyph(kd, x, z, 0.0, 0.2, s=1.1, tag="rune_teal"), face)
    for x, z, s in ((-1.6, 21.0, 0.9), (1.8, 20.0, 0.6)):
        runes.append(face_prism("shard", [(x, z - 1.2 * s), (x + 0.6 * s, z), (x, z + 1.2 * s), (x - 0.6 * s, z)], -0.4 * s,
                                0.4 * s, "rune_teal"))
    sc.add(runes, kind="glow")
    portal_parts(sc, "Ruins")
    sc.box("PylonW", -GW, -GD, 0, -OW / 2, GD, 23.4)
    sc.box("PylonE", OW / 2, -GD, 0, GW, GD, 17.6)
    sc.box("Lintel", -OW / 2, -GD, SPRING + OW / 2, OW / 2, GD, 18.2)
    sc.box("PortalBack", -OW / 2, 0.15, 0, OW / 2, 0.6, SPRING + OW / 2)
    sc.box("Stub", -18.1, -2.1, 0, -15.9, 0.1, 5.2)


GATES = {"Meadow": gate_meadow, "Forest": gate_forest, "Iron": gate_iron, "Ruins": gate_ruins}


# ------------------------------------------------------------------ backdrops
R_LAYERS = ((720, 120, "near"), (1050, 220, "mid"), (1450, 360, "far"))   # radius, peak height, name
SKY = (176, 204, 228)
ARC = 92.0  # degrees per direction


def ridge_profile(kind, n, seed, layer):
    """Heights 0..1 along the arc for a silhouette kind."""
    r = random.Random(seed)
    hs = []
    if kind == "mountains":
        peaks = [(r.uniform(0, 1), r.uniform(0.45, 1.0), r.uniform(0.04, 0.09)) for _ in range(10 + 4 * layer)]
        for i in range(n):
            f = i / (n - 1)
            v = max([pk * max(0.0, 1 - abs(f - c) / w) for c, pk, w in peaks] + [0.18])
            hs.append(min(1.0, v + r.uniform(-0.03, 0.03)))
    elif kind == "hills":
        ph = [r.uniform(0, 6.28) for _ in range(3)]
        for i in range(n):
            f = i / (n - 1)
            hs.append(0.42 + 0.22 * math.sin(f * 9 + ph[0]) + 0.14 * math.sin(f * 23 + ph[1]) + 0.06 * math.sin(f * 51 + ph[2]))
    elif kind == "canopy":  # rounded crowns: bumps of varied width
        x, bumps = 0.0, []
        while x < 1.0:
            w = r.uniform(0.012, 0.03)
            bumps.append((x + w, w, r.uniform(0.55, 0.95)))
            x += 2 * w * r.uniform(0.75, 0.95)
        for i in range(n):
            f = i / (n - 1)
            v = 0.35
            for c, w, hgt in bumps:
                d = (f - c) / w
                if abs(d) < 1:
                    v = max(v, hgt * math.sqrt(1 - d * d))
            hs.append(v)
    else:  # ruins: low misty hills
        ph = [r.uniform(0, 6.28) for _ in range(2)]
        for i in range(n):
            f = i / (n - 1)
            hs.append(0.25 + 0.12 * math.sin(f * 7 + ph[0]) + 0.06 * math.sin(f * 19 + ph[1]))
    return hs


def band_mesh(name, R, a0, a1, heights, hmax, tag, base=-20.0):
    """Vertical silhouette band on an arc of radius R from angle a0 to a1 (radians, 0 = +y), one quad per step,
    with a top row so the profile has a little depth (front + top + back faces)."""
    bm = bmesh.new()
    n = len(heights)
    rows = []
    for i, hgt in enumerate(heights):
        a = a0 + (a1 - a0) * i / (n - 1)
        d = Vector((math.sin(a), math.cos(a), 0))
        z = hgt * hmax
        depth = 0.04 * R
        zm = base + (z - base) * 0.72
        rows.append((bm.verts.new(d * R + Vector((0, 0, base))), bm.verts.new(d * R + Vector((0, 0, zm))),
                     bm.verts.new(d * R + Vector((0, 0, z))), bm.verts.new(d * (R + depth) + Vector((0, 0, z))),
                     bm.verts.new(d * (R + depth) + Vector((0, 0, base)))))
    for i in range(n - 1):
        a, b = rows[i], rows[i + 1]
        bm.faces.new((a[0], b[0], b[1], a[1]))     # front, lower (towards the town)
        bm.faces.new((a[1], b[1], b[2], a[2]))     # front, upper
        bm.faces.new((a[2], b[2], b[3], a[3]))     # top
        bm.faces.new((a[3], b[3], b[4], a[4]))     # back
    bm.faces.new((rows[0][0], rows[0][1], rows[0][2], rows[0][3], rows[0][4]))
    bm.faces.new((rows[-1][4], rows[-1][3], rows[-1][2], rows[-1][1], rows[-1][0]))
    return L.obj_from_bm(bm, name, tag)


def tower_sil(R, a, hgt, w, seed, tag):
    """Ruined tower silhouette: tapered drum with a broken top (no spire), at radius R and angle a."""
    r = random.Random(seed)
    prof = [(w, -10.0), (w * 0.92, hgt * 0.7), (w * 0.88, hgt * 0.84), (w * 0.86, hgt)]
    ob = L.lathe("tower", prof, 10, t=tag)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    drops = [r.choice((0.0, 0.0, 0.12, 0.25)) * hgt for _ in range(3)]  # broken top in three flat chunks
    for v in bm.verts:
        if v.co.z > hgt - 1:
            sector = int(((math.atan2(v.co.y, v.co.x) + math.pi) / (2 * math.pi)) * 3) % 3
            v.co.z = hgt - drops[sector]
    bm.to_mesh(ob.data)
    bm.free()
    d = Vector((math.sin(a), math.cos(a), 0))
    L.transform(ob, Matrix.Translation(d * R))
    return ob


def tree_sil(R, a, hgt, w, seed, tag_t, tag_c):
    """Giant tree: tall trunk + layered crown blobs."""
    r = random.Random(seed)
    d = Vector((math.sin(a), math.cos(a), 0))
    p = d * R
    o = [cyl("trunk", (p.x, p.y, -10), hgt * 0.035, hgt * 0.8, tag_t, segs=6, r2=hgt * 0.02)]
    for k in range(4):
        rr = hgt * (0.2 - 0.03 * k)
        o.append(L.blob("crown", (p.x + r.uniform(-1, 1) * hgt * 0.12, p.y, hgt * (0.7 + 0.1 * k)), rr,
                        scale=(1.35, 1.0, 0.75), subdiv=1, rng=r, rough=0.18, t=tag_c))
    return o


BD = {  # direction -> kind, colours per layer (near, mid, far), extras
    "W": {"kind": "mountains", "cols": [(96, 112, 120), (122, 138, 154), (150, 166, 186)], "snow": True},
    "E": {"kind": "canopy", "cols": [(58, 98, 64), (84, 122, 96), (118, 152, 140)]},
    "N": {"kind": "hills", "cols": [(196, 170, 92), (192, 178, 120), (178, 184, 170)]},
    "S": {"kind": "ruins", "cols": [(120, 132, 128), (146, 158, 160), (170, 184, 192)]},
}
YAW = {"N": 0.0, "E": -90.0, "S": 180.0, "W": 90.0}  # Roblox yaw to turn a +y-facing (Roblox -Z) backdrop to its side


def backdrop(direction, layer_i, half):
    """One half of one layer: list of objects, tag base 'bd_<dir><layer>'."""
    R, hmax, lname = R_LAYERS[layer_i]
    spec = BD[direction]
    a_half = math.radians(ARC / 2)
    a0, a1 = (-a_half, 0.0) if half == 0 else (0.0, a_half)
    n = 90 if spec["kind"] in ("canopy",) else 60
    hs_full = ridge_profile(spec["kind"], 2 * n - 1, hash((direction, layer_i)) & 0xffff, layer_i)
    hs = hs_full[:n] if half == 0 else hs_full[n - 1:]
    tag = "bd_%s%d" % (direction, layer_i)
    if spec["kind"] == "ruins":
        hmax *= 0.6
    objs = [band_mesh("band", R, a0, a1, hs, hmax, tag)]
    r = random.Random(hash((direction, layer_i, half)) & 0xffff)
    if spec["kind"] == "ruins":
        for k in range(2):
            a = a0 + (a1 - a0) * (0.25 + 0.5 * k) + r.uniform(-0.08, 0.08)
            objs.append(tower_sil(R - 10, a, hmax * r.uniform(1.3, 2.0), R * r.uniform(0.028, 0.04), r.randint(0, 999),
                                  tag + "t"))
            for sd in (-1, 1):  # broken curtain-wall stubs either side of the tower
                da = sd * r.uniform(0.03, 0.05)
                hw = hmax * r.uniform(0.55, 0.85)
                objs.append(band_mesh("wallstub", R - 12, a + da - 0.012, a + da + 0.012,
                                      [r.uniform(0.7, 1.0) for _ in range(4)], hw, tag + "t"))
    if spec["kind"] == "canopy" and layer_i < 2:
        for k in range(2):
            a = r.uniform(a0 + 0.05, a1 - 0.05)
            objs += tree_sil(R - 15, a, hmax * r.uniform(1.25, 1.55), 0, r.randint(0, 999), tag + "k", tag)
    return objs


def backdrop_paint(direction):
    spec = BD[direction]

    def fn(c, n, tg):
        layer = int(tg[4]) if tg.startswith("bd_") and len(tg) > 4 and tg[4].isdigit() else 0
        col = C(*spec["cols"][layer])
        hmax = R_LAYERS[layer][1]
        if spec.get("snow"):
            if c.z > hmax * 0.5:
                col = L.mix(col, C(236, 242, 248), 0.88 - 0.12 * layer)
            elif c.z > hmax * 0.36:
                col = L.mix(col, C(220, 230, 240), 0.35)
        if tg.endswith("k"):
            col = L.mix(C(70, 58, 50), col, 0.35 + 0.2 * layer)
        if tg.endswith("t"):
            col = L.shade(col, 0.9)
        if spec["kind"] == "hills" and layer == 0:
            col = L.mix(col, C(150, 150, 70), 0.1 + 0.2 * L.smooth_noise((c.x * 0.01, c.y * 0.01, 1)))
        return col
    return fn


# ------------------------------------------------------------------ scenes
def gate_scene(name, x=0.0, with_walls=True):
    sc = TL.Scene()
    GATES[name](sc)
    if with_walls:
        for sx in (-1, 1):
            W.place(sc, "Segment8", sx * (GW + 4), 0)
    if x:
        for objs, roof, kind, part in sc.groups:
            for ob in objs:
                L.transform(ob, Matrix.Translation((x, 0, 0)))
    return sc


def lineup_scene():
    sc = TL.Scene()
    sc.plan["street"] = ("S", -400)
    for i, name in enumerate(GATES):
        g = gate_scene(name, -78 + 52 * i)
        sc.groups += g.groups
    return sc


def tris_of(painted):
    return sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in painted)


def gate_tris(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(29)
    sc = TL.Scene()
    GATES[name](sc)
    painted = TL.finish(sc)
    return tris_of(painted)


def soften():
    """Glow at a strength that keeps the theme colour readable in the preview (Neon in game)."""
    m = bpy.data.materials.get("glow")
    if m:
        m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 1.1


def drop_street():
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and tuple(round(v) for v in ob.scale) in ((300, 18, 1), (18, 300, 1)):
            bpy.data.objects.remove(ob, do_unlink=True)


def render_gates(info):
    for name in GATES:
        info.setdefault("gate_tris", {})[name] = gate_tris(name)
    # each gate from the town side, with a dusk-ish sky so the glow reads
    for name in GATES:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(29)
        sc = gate_scene(name)
        sc.plan["street"] = ("S", -400)
        painted = TL.finish(sc)
        cam = TL.stage(sc, painted)
        drop_street()
        soften()
        bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1100, 1100
        sun = bpy.data.objects["sun"]
        sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-30))
        TL.shoot(cam, (-18, -36, 10), (0, 0, 11.5), os.path.join(OUT, "gate-%s.png" % name.lower()))
        sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(140))
        TL.shoot(cam, (14, 30, 12), (0, 0, 11), os.path.join(OUT, "gate-%s-out.png" % name.lower()))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(29)
    sc = lineup_scene()
    painted = TL.finish(sc)
    cam = TL.stage(sc, painted)
    drop_street()
    soften()
    bpy.data.objects["sun"].rotation_euler = (math.radians(50), math.radians(10), math.radians(-30))
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1800, 600
    TL.shoot(cam, (0, -235, 30), (0, 0, 12), os.path.join(OUT, "gates-lineup.png"))


def render_backdrops(info):
    for d in ("N", "E", "S", "W"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(41)
        objs = []
        for li in range(3):
            for half in (0, 1):
                objs += backdrop(d, li, half)
        fn = backdrop_paint(d)
        tris = 0
        for ob in objs:
            L.paint(ob, fn, rng, var=0.02)
            tris += sum(len(p.vertices) - 2 for p in ob.data.polygons)
        info.setdefault("backdrop_tris", {})[d] = tris
        m = TL.vc_material("bd")
        for ob in objs:
            ob.data.materials.clear()
            ob.data.materials.append(m)
        scene = bpy.context.scene
        bpy.ops.mesh.primitive_circle_add(vertices=64, radius=700, fill_type="TRIFAN", location=(0, 0, 0))
        g = bpy.context.object
        gm = bpy.data.materials.new("ground")
        gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*TL.srgb_lin((126, 150, 84)), 1)
        gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
        g.data.materials.append(gm)
        sun = bpy.data.lights.new("sun", "SUN")
        sun.energy = 3.5
        so = bpy.data.objects.new("sun", sun)
        scene.collection.objects.link(so)
        so.rotation_euler = (math.radians(55), 0, math.radians(200))
        w = bpy.data.worlds.new("w")
        scene.world = w
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs["Color"].default_value = (*TL.srgb_lin(SKY), 1)
        scene.render.engine = "BLENDER_EEVEE"
        scene.view_settings.view_transform = "Standard"
        scene.render.resolution_x, scene.render.resolution_y = 1800, 640
        cd = bpy.data.cameras.new("cam")
        cd.lens = 18
        cd.clip_end = 5000
        cam = bpy.data.objects.new("cam", cd)
        scene.collection.objects.link(cam)
        scene.camera = cam
        TL.shoot(cam, (0, -40, 16), (0, 600, 150), os.path.join(OUT, "backdrop-%s.png" % d))


def render():
    W.add_grass_colour()
    info = {}
    if "backdrops" not in sys.argv:
        render_gates(info)
    if "gates" not in sys.argv:
        render_backdrops(info)
    json.dump(info, open(os.path.join(OUT, "portals.json"), "w"), indent=1)
    print("INFO", json.dumps(info))


# ------------------------------------------------------------------ export
def export_gate(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(29)
    sc = TL.Scene()
    GATES[name](sc)
    painted = TL.finish(sc)
    groups = {}
    for ob, kind, part in painted:
        key = part or ("Glow" if kind == "glow" else "Stone")
        groups.setdefault(key, []).append(ob)
    final = []
    for key, objs in groups.items():
        ob = L.join(objs, key) if len(objs) > 1 else objs[0]
        ob.name = ob.data.name = key
        final.append(ob)
    path = os.path.join(out_dir, "Portal_%s.glb" % name)
    L.export(final, path, name)
    parts = {}
    for ob in final:
        mn, mx = L.bbox([ob])
        parts[ob.name] = {"tris": len(ob.data.polygons), "centre": TL.rbx((mn + mx) / 2),
                          "size": [round(mx.x - mn.x, 3), round(mx.z - mn.z, 3), round(mx.y - mn.y, 3)]}
    mn, mx = L.bbox(final)
    coll = [{"name": nm, "pos": TL.rbx(c), "right": TL.rbx(ux), "up": TL.rbx(uz),
             "size": [round(sx, 3), round(sz, 3), round(sy, 3)]} for nm, c, (ux, uy, uz), (sx, sy, sz) in sc.coll]
    man = {"model": "Portal_" + name, "file": os.path.basename(path), "glow": THEME_GLOW[name],
           "pivot": "ground level, wall centre line, middle of the gate; outside (zone side) = -Z (LookVector)",
           "bbox_min": [round(mn.x, 3), round(mn.z, 3), round(-mx.y, 3)],
           "bbox_max": [round(mx.x, 3), round(mx.z, 3), round(-mn.y, 3)],
           "tris": sum(p["tris"] for p in parts.values()), "parts": parts, "collision": coll,
           "spots": {k: TL.rbx(v) for k, v in sc.spots.items()}}
    json.dump(man, open(os.path.join(out_dir, "Portal_%s.json" % name), "w"), indent=1)
    print("EXPORT", name, man["tris"], "collision", len(coll))


def export_backdrop(direction, out_dir):
    for li in range(3):
        for half in (0, 1):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            L.reset(41)
            objs = backdrop(direction, li, half)
            fn = backdrop_paint(direction)
            for ob in objs:
                L.paint(ob, fn, rng, var=0.02)
            ob = L.join(objs, "Backdrop") if len(objs) > 1 else objs[0]
            nm = "Backdrop_%s_%s%s" % (direction, R_LAYERS[li][2].capitalize(), "AB"[half])
            ob.name = ob.data.name = nm
            L.export([ob], os.path.join(out_dir, nm + ".glb"), nm)
            mn, mx = L.bbox([ob])
            print("EXPORT", nm, len(ob.data.polygons), [round(v, 1) for v in (mx - mn)])


if __name__ == "__main__":
    if EXPORT:
        os.makedirs(EXPORT, exist_ok=True)
        W.add_grass_colour()
        names = args[1:] or list(GATES) + ["bd_" + d for d in "NESW"]
        for n in names:
            if n.startswith("bd_"):
                export_backdrop(n[3:], EXPORT)
            else:
                export_gate(n, EXPORT)
    else:
        render()
