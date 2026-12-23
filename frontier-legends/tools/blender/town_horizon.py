"""Greenhaven hub horizon v2: a monumental 360-degree backdrop with one hero landmark per side.

    blender --background --factory-startup --python tools/blender/town_horizon.py -- concepts/25-town/portals
    blender --background --factory-startup --python tools/blender/town_horizon.py -- concepts/25-town/portals --export models/town/horizon

Sides (they tease the zones behind the four portals):
  * W  Frost / Iron Hills: foothills, a snow range and one giant hero peak (1300 tall) with a glacier, a waterfall
       ribbon and a pale flat-topped citadel on its shoulder.
  * E  Forest / Moonwood: layered canopy with mist between the layers, five colossal trees 3-5x the canopy, the
       middle one (the Moonwood) with a glowing crown.
  * N  Meadow / Sky Island: rolling golden hills, a far blue mountain line and two floating islands with waterfalls.
  * S  Ruins / Ironpeak: misty hills, colossal broken towers and a ruined aqueduct, and far behind a volcano with an
       orange crater glow and a leaning smoke plume.
Depth: three continuous rings (near 620-980, mid 950-1500, far 1600-2500) whose profile and colours blend from
side to side, plus mist bands between them; colours are hazed towards #7D8FB0 and then the sky with distance.

Axes: Blender x = Roblox X - CX, y = -(Roblox Z - CZ), z = Roblox Y - 2 (town ground). Town centre (CX, CZ) =
(-230, 230), the obelisk of the round town (v4; until 2026-12-16 it was (-175, 236)). North (Roblox -Z) = +y. Angles a are measured from north towards east.
Export: one GLB per 45-degree sector (Horizon_<N|NE|...>.glb), MeshParts Land / Far / Hero / Glow / Mist / Smoke / Water,
all positioned relative to the town centre (pivot (CX, 2, CZ), yaw 0). No collision.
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
from mathutils import Matrix, Vector, noise  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

TL, K, L = W.TL, W.K, W.L
C = L.C

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = None
if "--export" in args:
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
OUT = os.path.abspath(args[0] if args else "concepts/25-town/portals")
os.makedirs(OUT, exist_ok=True)
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))

CX, CZ = -230.0, 230.0   # the obelisk (round town v4, 2026-12-16; was (-175, 236))
SKY_HZ = (206, 218, 230)        # sky colour at the horizon
DECAY = (125, 143, 176)         # #7D8FB0, Atmosphere Decay in Greenhaven
SUN = Vector((-0.45, -0.62, 0.64)).normalized()   # towards the sun (afternoon, south-west)
SIDES = {"N": 0.0, "E": 90.0, "S": 180.0, "W": 270.0}
SECTORS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
RINGS = [  # R0, R1, nv, angular step (deg)
    (620.0, 980.0, 7, 1.0),
    (950.0, 1500.0, 9, 1.25),
    (1600.0, 2500.0, 9, 1.5),
]
SNOW = (240, 244, 250)

OBJS = []  # (object, part, sector)
WATER_TOP = {}


def ss(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def ang(x, y):
    return math.degrees(math.atan2(x, y)) % 360.0


def sector_of(x, y):
    return SECTORS[int(((ang(x, y) + 22.5) % 360) // 45)]


def side_weights(a):
    w = {}
    for s, a0 in SIDES.items():
        d = math.radians((a - a0 + 180) % 360 - 180)
        w[s] = max(0.0, math.cos(d)) ** 2
    tot = sum(w.values()) or 1.0
    return {s: v / tot for s, v in w.items()}


def nz(x, y, s, seed=0.0):
    return noise.noise(Vector((x / s + seed, y / s - seed, seed * 0.37)))


def ridged(x, y, s, seed=0.0):
    v = 1 - abs(nz(x, y, s, seed))
    v2 = 1 - abs(nz(x, y, s * 0.45, seed + 7.1))
    return (0.7 * v * v + 0.3 * v2 * v2)


def add(ob, part="Land", sector=None):
    if sector is None:
        mn, mx = L.bbox([ob])
        c = (mn + mx) / 2
        sector = sector_of(c.x, c.y)
    OBJS.append((ob, part, sector))
    return ob


# ------------------------------------------------------------------ VFX anchors (C's contract: tag HorizonVfx)
VFX = []      # anchors, exported to Horizon.json -> invisible anchored Parts in the sector / island models
ISLANDS = {}  # name -> dict(centre, z, rad, fall_top, fall_bottom)


def tangent(a_deg):
    a = math.radians(a_deg)
    return Vector((math.cos(a), -math.sin(a), 0))


def radial(a_deg):
    a = math.radians(a_deg)
    return Vector((math.sin(a), math.cos(a), 0))


def anchor(name, effect, side, centre, size, right=None, up=None, color=None, model=None, atts=None, light=None,
           note=""):
    """size = (X, Y, Z) studs of the Roblox part; right / up = Blender vectors for the part's X / Y axes."""
    right = (right or Vector((1, 0, 0))).normalized()
    up = (up or Vector((0, 0, 1))).normalized()
    up = (up - right * up.dot(right)).normalized()
    VFX.append({"name": name, "effect": effect, "side": side, "centre": Vector(centre), "size": size,
                "right": right, "up": up, "color": color, "model": model or "Horizon_" + sector_of(centre[0], centre[1]),
                "atts": atts or {}, "light": light, "note": note})


def vfx_manifest():
    out = []
    for v in VFX:
        e = {k: v[k] for k in ("name", "effect", "side", "color", "model", "light", "note")}
        e.update(pos=TL.rbx(v["centre"]), right=TL.rbx(v["right"]), up=TL.rbx(v["up"]),
                 size=[round(x, 1) for x in v["size"]],
                 attachments={k: TL.rbx(Vector(p)) for k, p in v["atts"].items()})
        out.append(e)
    return out


# ------------------------------------------------------------------ rings
def side_height(side, layer, x, y, rn):
    win = ss(0.0, 0.55 if layer == 0 else 0.38, rn) * (1 - ss(0.72, 1.0, rn))
    if side == "W":
        mass = 0.55 + 0.45 * nz(x, y, 900, 3.3)
        h = [70 + 120 * ridged(x, y, 260, 1.1) * mass,
             150 + 380 * ridged(x, y, 330, 2.2) * mass,
             260 + 560 * ridged(x, y, 420, 4.4) * (0.6 + 0.4 * mass)][layer]
    elif side == "N":
        h = [45 + 55 * (0.5 + 0.5 * nz(x, y, 260, 5.5)) + 18 * nz(x, y, 90, 1.7),
             90 + 90 * (0.5 + 0.5 * nz(x, y, 380, 6.6)) + 24 * nz(x, y, 120, 2.9),
             170 + 330 * ridged(x, y, 380, 8.8) * (0.6 + 0.4 * nz(x, y, 1000, 1.3))][layer]
    elif side == "E":
        h = [34 + 14 * nz(x, y, 120, 3.1),
             62 + 20 * nz(x, y, 160, 3.7),
             190 + 70 * max(0.0, nz(x, y, 70, 9.1)) + 40 * nz(x, y, 300, 2.3)][layer]
    else:  # S
        h = [34 + 46 * (0.5 + 0.5 * nz(x, y, 240, 4.1)),
             60 + 80 * (0.5 + 0.5 * nz(x, y, 320, 4.9)),
             150 + 340 * ridged(x, y, 360, 6.1) * (0.55 + 0.45 * nz(x, y, 900, 2.6))][layer]
    return -30 + (h + 30) * win


def ring_height(layer, x, y):
    R0, R1 = RINGS[layer][:2]
    r = math.hypot(x, y)
    rn = (r - R0) / (R1 - R0)
    w = side_weights(ang(x, y))
    return sum(v * side_height(s, layer, x, y, rn) for s, v in w.items() if v > 0)


def polar_patch(name, a0, a1, R0, R1, nu, nv, hfun, tag):
    bm = bmesh.new()
    grid = []
    for i in range(nu + 1):
        a = math.radians(a0 + (a1 - a0) * i / nu)
        row = []
        for j in range(nv + 1):
            r = R0 + (R1 - R0) * j / nv
            x, y = r * math.sin(a), r * math.cos(a)
            row.append(bm.verts.new((x, y, hfun(x, y))))
        grid.append(row)
    for i in range(nu):
        for j in range(nv):
            a, b, c, d = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
            if (i + j) % 2:
                bm.faces.new((a, b, c))
                bm.faces.new((a, c, d))
            else:
                bm.faces.new((a, b, d))
                bm.faces.new((b, c, d))
    ob = L.obj_from_bm(bm, name, tag)
    for p in ob.data.polygons:   # all faces up (towards the sky / the town)
        if p.normal.z < 0:
            p.flip()
    return ob


def build_rings():
    for k, sec in enumerate(SECTORS):
        a0, a1 = k * 45 - 22.5, k * 45 + 22.5
        for layer, (R0, R1, nv, step) in enumerate(RINGS):
            nu = int(round(45 / step))
            ob = polar_patch("ring", a0, a1, R0, R1, nu, nv, lambda x, y, la=layer: ring_height(la, x, y),
                             "ring%d" % layer)
            add(ob, "Far" if layer == 2 else "Land", sec)


def mist_bands():
    for k, sec in enumerate(SECTORS):
        a0, a1 = k * 45 - 22.5, k * 45 + 22.5
        for R, hm in ((990.0, 95.0), (1560.0, 150.0)):
            bm = bmesh.new()
            n = 18
            rows = []
            for i in range(n + 1):
                a = math.radians(a0 + (a1 - a0) * i / n)
                d = Vector((math.sin(a), math.cos(a), 0))
                w = side_weights(math.degrees(a))
                h = hm * (0.55 + 0.6 * w["E"] + 0.5 * w["S"])
                rows.append((bm.verts.new(d * R + Vector((0, 0, -20))), bm.verts.new(d * (R + 30) + Vector((0, 0, h)))))
            for i in range(n):
                bm.faces.new((rows[i][0], rows[i + 1][0], rows[i + 1][1], rows[i][1]))
            add(L.obj_from_bm(bm, "mist", "mist"), "Mist", sec)


# ------------------------------------------------------------------ W: hero peak, glacier, waterfall, citadel
HERO_W = Vector((-1950.0, 80.0))
HW_H, HW_R = 1300.0, 960.0
SHOULDER = Vector((-1880.0, 520.0))   # north shoulder plateau (towards the town's view from the NW)


def hero_w_height(x, y):
    """Asymmetric horn with a steep face towards the town (east), two lower summits either side of it (so the
    silhouette is a jagged crown, not a cone), ridged buttresses, and a flat-topped north shoulder for the citadel."""
    p = Vector((x, y)) - HERO_W
    th = math.atan2(p.y, p.x)
    reach = HW_R * (0.46 + 0.36 * (1 - math.cos(th)) / 2)
    ridge = 1 + 0.16 * (abs(math.cos(2.5 * th + 0.4)) - 0.5) * 2
    rho = p.length / (reach * ridge)
    hgt = HW_H * max(0.0, 1 - rho) ** 1.12
    for (ox, oy), hf, rf, ex in (((0, -360), 0.72, 0.4, 1.15), ((-40, 300), 0.64, 0.36, 1.1), ((-220, -640), 0.48, 0.38, 1.1), ((-300, 560), 0.42, 0.34, 1.1)):
        q = Vector((x, y)) - (HERO_W + Vector((ox, oy)))
        hgt = max(hgt, hf * HW_H * max(0.0, 1 - q.length / (HW_R * rf)) ** ex)
    hgt += 110 * ridged(x, y, 210, 12.0) * min(1.0, rho * 2.5) * max(0.0, 1 - rho * 0.8)
    s_ = (Vector((x, y)) - SHOULDER).length / 420
    shoulder = min(520.0, 720 * max(0.0, 1 - s_) ** 0.9)
    return max(hgt, shoulder) - 40


HERO_N = radial(20) * 2350
HN_H, HN_R = 1180.0, 880.0


def hero_n_height(x, y):
    """Second snow giant, due NNE (bearing 20), in front of the skybox mountain: a broad jagged massif with a horn
    summit and two shoulders across the view."""
    p = Vector((x, y)) - HERO_N.to_2d()
    to_town = -HERO_N.to_2d().normalized()
    cth = p.normalized().dot(to_town) if p.length > 1 else 0.0
    reach = HN_R * (0.5 + 0.32 * (1 - cth) / 2)
    th = math.atan2(p.y, p.x)
    ridge = 1 + 0.15 * (abs(math.cos(3 * th + 1.1)) - 0.5) * 2
    rho = p.length / (reach * ridge)
    hgt = HN_H * max(0.0, 1 - rho) ** 1.15
    t = tangent(20).to_2d()
    for off, hf, rf in ((-380, 0.66, 0.38), (360, 0.58, 0.36), (640, 0.4, 0.32)):
        q = Vector((x, y)) - (HERO_N.to_2d() + t * off)
        hgt = max(hgt, hf * HN_H * max(0.0, 1 - q.length / (HN_R * rf)) ** 1.1)
    hgt += 100 * ridged(x, y, 200, 21.0) * min(1.0, rho * 2.5) * max(0.0, 1 - rho * 0.8)
    return hgt - 40


def polar_around(name, centre, rad, nr, ns, hfun, tag):
    bm = bmesh.new()
    top = bm.verts.new((centre.x, centre.y, hfun(centre.x, centre.y)))
    rings = []
    for j in range(1, nr + 1):
        rr = rad * (j / nr) ** 1.15
        row = []
        for i in range(ns):
            th = 2 * math.pi * i / ns + (0.5 * j % 1) * 0.0
            x, y = centre.x + rr * math.cos(th), centre.y + rr * math.sin(th)
            row.append(bm.verts.new((x, y, hfun(x, y))))
        rings.append(row)
    for i in range(ns):
        bm.faces.new((top, rings[0][i], rings[0][(i + 1) % ns]))
    for j in range(nr - 1):
        for i in range(ns):
            a, b = rings[j][i], rings[j][(i + 1) % ns]
            c, d = rings[j + 1][(i + 1) % ns], rings[j + 1][i]
            if (i + j) % 2:
                bm.faces.new((a, d, c))
                bm.faces.new((a, c, b))
            else:
                bm.faces.new((a, d, b))
                bm.faces.new((d, c, b))
    ob = L.obj_from_bm(bm, name, tag)
    for p in ob.data.polygons:
        if p.normal.z < 0:
            p.flip()
    return ob


def citadel():
    """Pale fortress on the shoulder: curtain wall, a keep and two round towers, flat crenellated tops."""
    z0 = 520.0 - 40 - 6
    cx, cy = SHOULDER.x + 20, SHOULDER.y - 30
    objs = []

    def box(x0, y0, za, x1, y1, zb, t="cit"):
        objs.append(TL.bx("c", x0, y0, za, x1, y1, zb, t))

    def merlons(x0, x1, y0, y1, z, n):
        for k in range(n):
            u = x0 + (x1 - x0) * (k + 0.25) / n
            box(u, y0, z, u + (x1 - x0) / n * 0.5, y1, z + 9)

    w, d = 170.0, 110.0
    box(cx - w / 2, cy - d / 2, z0 - 30, cx + w / 2, cy - d / 2 + 10, z0 + 42)
    box(cx - w / 2, cy + d / 2 - 10, z0 - 30, cx + w / 2, cy + d / 2, z0 + 42)
    box(cx - w / 2, cy - d / 2, z0 - 30, cx - w / 2 + 10, cy + d / 2, z0 + 42)
    box(cx + w / 2 - 10, cy - d / 2, z0 - 30, cx + w / 2, cy + d / 2, z0 + 42)
    merlons(cx - w / 2, cx + w / 2, cy - d / 2 - 1, cy - d / 2 + 11, z0 + 42, 9)
    box(cx - 40, cy - 25, z0 - 20, cx + 30, cy + 35, z0 + 150, "cit2")
    merlons(cx - 40, cx + 30, cy - 27, cy - 13, z0 + 150, 5)
    box(cx - 42, cy - 27, z0 + 142, cx + 32, cy + 37, z0 + 150, "cit")
    for tx, ty, hh in ((cx - w / 2, cy - d / 2, 120), (cx + w / 2, cy - d / 2, 100)):
        objs.append(TL.cyl("t", (tx, ty, z0 - 30), 20, hh + 30, "cit2", segs=10))
        objs.append(TL.cyl("tc", (tx, ty, z0 + hh), 23, 12, "cit", segs=10))
    for ob in objs:
        add(ob, "Hero", "W")


def waterfall_w():
    """Glacier snout -> waterfall: a bright ribbon down the town-facing cliff from about 330 to 60."""
    th = math.radians(10)
    pts = []
    r = 0.0
    while r < HW_R:
        x, y = HERO_W.x + r * math.cos(th), HERO_W.y + r * math.sin(th)
        z = hero_w_height(x, y)
        if 60 < z < 330:
            pts.append(Vector((x, y, z + 6)))
        r += 12
    bm = bmesh.new()
    rows = []
    for k, p in enumerate(pts):
        hw = 7 + 10 * k / max(1, len(pts) - 1)
        side = Vector((0, 1, 0))
        rows.append((bm.verts.new(p - side * hw), bm.verts.new(p + side * hw)))
    for k in range(len(rows) - 1):
        bm.faces.new((rows[k][0], rows[k + 1][0], rows[k + 1][1], rows[k][1]))
    WATER_TOP["water_w"] = 330
    ob = L.obj_from_bm(bm, "water", "water_w")
    for p in ob.data.polygons:
        if p.normal.z < 0:
            p.flip()
    add(ob, "Water", "W")


def w_anchors():
    summit = Vector((HERO_W.x, HERO_W.y, hero_w_height(HERO_W.x, HERO_W.y)))
    anchor("W_SnowPlume", "SnowPlume", "W", summit + Vector((0, 60, 10)), (160, 60, 60), right=Vector((0, 1, 0)),
           color=[245, 248, 255], note="spindrift streaming off the summit towards +X (north, across the view)")
    # C's night capture (2026-12-16): the old curtains (2,050-2,350 up) read as a small dim band. Now one each side of
    # the W peak (which hides bearings 255-280 up to 33 deg), behind the 1,900-2,200 ridges, bottom edge just over
    # the ~15 deg skyline; the gap between them falls behind the summit.
    for k, (b, Rr, z, col) in enumerate(((302.0, 2300, 1150, [90, 255, 170]), (236.0, 2450, 1180, [80, 220, 230]))):
        c = radial(b) * Rr + Vector((0, 0, z))
        anchor("W_Aurora%d" % (k + 1), "Aurora", "W", c, (2048, 1000, 20), right=tangent(b), color=col,
               note="curtain Beam along X, width vertical (FaceCamera off), slow scroll + sway; bottom edge just over "
                    "the skyline (~15 deg), flanking the W peak; 2048 = Roblox max part size")
    # owner-approved extras (2026-12-16): citadel glint, single vertical lightning bolt (never forked or crossing)
    cx, cy, z0 = SHOULDER.x + 20, SHOULDER.y - 30, 520.0 - 46
    anchor("W_CitadelGlint", "Glint", "W", Vector((cx + 30, cy - 25, z0 + 156)), (12, 12, 12), right=tangent(270),
           color=[255, 240, 200], note="Spark texture flash on the keep's town-facing corner, 0.4 s, every 6-12 s")
    bolt = radial(262) * 2450
    anchor("W_Lightning", "Lightning", "W", Vector((bolt.x, bolt.y, 1700)), (40, 1400, 40), right=tangent(262),
           up=Vector((0, 0, 1)), color=[225, 235, 255],
           atts={"Top": (bolt.x, bolt.y, 2400), "Bottom": (bolt.x, bolt.y, 1000)},
           note="ONE straight vertical bolt Top->Bottom (Beam, slight jitter, no branches/forks), 0.15 s + faint sky "
                "flash; every 40-90 s, dusk/night only")


def build_w():
    w_anchors()
    add(polar_around("heroW", HERO_W, HW_R, 26, 56, hero_w_height, "heroW"), "Hero", "W")
    citadel()
    waterfall_w()


# ------------------------------------------------------------------ E: colossal trees, Moonwood
def giant_tree(a, R, H, seed, glow=False):
    r = random.Random(seed)
    d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
    t = Vector((d.y, -d.x, 0))
    p = d * R
    rb, rt = H * 0.1, H * 0.045
    prof = [(rb * 2.3, -40), (rb * 1.45, H * 0.05), (rb * 1.05, H * 0.13), (rb * 0.85, H * 0.35), (rt * 1.2, H * 0.6),
            (rt, H * 0.8)]
    trunk = L.lathe("trunk", prof, 10, t="trunk")
    L.transform(trunk, Matrix.Translation((p.x, p.y, 0)))
    add(trunk, "Land")
    crown_tag = "moon" if glow else "crown"
    part = "Land"
    # wide flat tiers, the lower ones offset sideways on boughs: a cedar-like layered crown
    tiers = [(0.62, 0.36, -0.2), (0.7, 0.3, 0.22), (0.8, 0.32, -0.04), (0.9, 0.22, 0.08), (0.98, 0.12, 0.0)]
    for k, (zf, rf, off) in enumerate(tiers):
        c = p + t * off * H
        if abs(off) > 0.1:
            a0 = Vector((p.x, p.y, H * (zf - 0.12)))
            a1 = Vector((c.x, c.y, H * zf))
            add(L.tube("bough", [a0, (a0 + a1) / 2 + Vector((0, 0, H * 0.04)), a1], [H * 0.03, H * 0.022, H * 0.015],
                       sides=6, t="trunk"), "Land")
        ob = L.blob("crown", (c.x, c.y, H * zf), H * rf, scale=(1.0, 0.9, 0.3), subdiv=2 if glow else 1, rng=r,
                    rough=0.1, t=crown_tag)
        add(ob, part)
    if glow:  # glowing blossoms on the tiers and seed lights hanging under the Moonwood crown
        for k, (zf, rf, off) in enumerate(tiers):
            c = p + t * off * H
            for j in range(int(26 * rf / 0.36)):
                th = r.uniform(0, 2 * math.pi)
                rr = H * rf * math.sqrt(r.uniform(0.05, 0.9))
                add(L.blob("bl", (c.x + rr * math.cos(th), c.y + rr * math.sin(th) * 0.9, H * zf + H * rf * 0.22 *
                                  (1 - (rr / (H * rf)) ** 2) ** 0.5), H * 0.012, subdiv=1, rng=r, rough=0.05, t="seed"), "Glow")
        for k in range(12):
            th = r.uniform(0, 2 * math.pi)
            rr = H * r.uniform(0.1, 0.32)
            add(L.blob("seed", (p.x + rr * math.cos(th), p.y + rr * math.sin(th), H * r.uniform(0.52, 0.6)), H * 0.014,
                       subdiv=1, rng=r, rough=0.05, t="seed"), "Glow")


def crown_layer(R, rad, hz, n_rows, seed, tag):
    r = random.Random(seed)
    for k, sec in enumerate(SECTORS):
        a0, a1 = k * 45 - 22.5, k * 45 + 22.5
        for row in range(n_rows):
            RR = R + row * rad * 1.2
            a = a0
            while a < a1:
                w = side_weights(a)["E"]
                step = math.degrees(rad * r.uniform(1.2, 1.6) / RR)
                if w > 0.25:
                    d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
                    rr = rad * r.uniform(0.65, 1.35) * (0.6 + 0.4 * w)
                    c = d * (RR + r.uniform(-0.3, 0.3) * rad)
                    add(L.blob("cr", (c.x, c.y, hz * w * r.uniform(0.75, 1.15) + rr * 0.3), rr, scale=(1.0, 1.0, 0.62), subdiv=1, rng=r,
                               rough=0.15, t=tag), "Land", sec)
                a += step


def e_anchors(trees):
    a, R, H = trees["moon"]
    c = radial(a) * R
    anchor("E_Canopy", "Canopy", "E", c + Vector((0, 0, H * 0.78)), (H * 0.7, H * 0.35, H * 0.7), color=[150, 236, 220],
           light={"Range": 60, "Brightness": 2, "Shadows": False},
           note="pulse the MoonwoodGlow Neon (blossoms + seed lights) 4-6 s")
    anchor("E_Spores", "Spores", "E", radial(92) * 1550 + Vector((0, 0, 330)), (900, 420, 500), right=tangent(92),
           color=[190, 255, 220], note="slow upward glowing spores around the giants")
    anchor("E_Fireflies", "Fireflies", "E", radial(90) * 820 + Vector((0, 0, 110)), (700, 140, 220), right=tangent(90),
           color=[255, 240, 150], note="fireflies over the near canopy; strongest at dusk")
    for k, (ang_, Rr) in enumerate(((84, 1420), (100, 1480))):
        top = radial(ang_) * Rr + Vector((0, 0, 560))
        bottom = radial(ang_ + 2.5) * (Rr - 120) + Vector((0, 0, 110))
        anchor("E_LightShaft%d" % (k + 1), "LightShaft", "E", (top + bottom) / 2, ((top - bottom).length, 90, 2),
               right=top - bottom, up=tangent(ang_), color=[255, 236, 190],
               note="soft additive shaft Beam between the -X and +X faces, slow fade")


def build_e():
    crown_layer(740, 56, 70, 2, 11, "canopy0")
    crown_layer(1160, 86, 130, 2, 12, "canopy1")
    for a, R, H, glow, sd in ((64, 1500, 470, False, 1), (78, 1300, 560, False, 2), (92, 1750, 780, True, 3),
                              (108, 1380, 600, False, 4), (121, 1600, 500, False, 5)):
        giant_tree(a, R, H, sd, glow)
    e_anchors({"moon": (92, 1750, 780)})


# ------------------------------------------------------------------ N: floating islands
def island(name, a, R, z, rad, seed):
    """Floating island as its own Model (tag HorizonBob); waterfall + cloud wisps are anchors inside it."""
    r = random.Random(seed)
    d = radial(a)
    c = d * R
    prof = [(rad * 0.12, -rad * 1.15), (rad * 0.42, -rad * 0.82), (rad * 0.7, -rad * 0.45), (rad * 0.94, -rad * 0.14),
            (rad, 0.0)]
    rock = L.lathe("isl", prof, 14, cap_top=True, t="isl_rock")
    bm = bmesh.new()
    bm.from_mesh(rock.data)
    for v in bm.verts:
        if v.co.z < -1:
            k = 1 + r.uniform(-0.18, 0.18)
            v.co.x *= k
            v.co.y *= k
            v.co.z *= 1 + r.uniform(-0.12, 0.12)
    bm.to_mesh(rock.data)
    bm.free()
    L.transform(rock, Matrix.Translation((c.x, c.y, z)))
    add(rock, name, name)
    add(L.blob("top", (c.x, c.y, z + rad * 0.04), rad * 1.04, scale=(1.0, 1.0, 0.2), subdiv=2, rng=r, rough=0.05,
               t="isl_top"), name, name)
    for k in range(8):
        th = r.uniform(0, 2 * math.pi)
        rr = rad * r.uniform(0.1, 0.75)
        tp = c + Vector((math.cos(th), math.sin(th), 0)) * rr
        hh = rad * r.uniform(0.3, 0.48)
        add(TL.cyl("it", (tp.x, tp.y, z + rad * 0.12), hh * 0.06, hh * 0.55, "trunk", segs=5), name, name)
        add(L.blob("ic", (tp.x, tp.y, z + rad * 0.12 + hh * 0.66), hh * 0.38, scale=(1, 1, 0.85), subdiv=1, rng=r,
                   rough=0.12, t="isl_tree"), name, name)
    th = math.atan2(-d.y, -d.x) + 0.45          # waterfall on the town-facing rim, a little to one side
    rim = c + Vector((math.cos(th), math.sin(th), 0)) * rad * 0.98
    top = rim + Vector((0, 0, z + 1))
    bottom = rim + Vector((math.cos(th), math.sin(th), 0)) * rad * 0.08 + Vector((0, 0, z - rad * 2.2))
    ISLANDS[name] = {"centre": c, "z": z, "rad": rad, "top": top, "bottom": bottom, "dir": th}
    mid = (top + bottom) / 2
    anchor(name + "_Waterfall", "Waterfall", "N", mid, (rad * 0.12, (top - bottom).length, 1.0),
           right=Vector((-math.sin(th), math.cos(th), 0)), up=top - bottom, color=[230, 245, 255], model=name,
           atts={"Top": top, "Bottom": bottom}, note="Beam Top->Bottom, width ~%.0f, texture scrolls down" % (rad * 0.12))
    anchor(name + "_Clouds", "Clouds", "N", c + Vector((0, 0, z - rad * 0.35)), (rad * 3.2, rad * 0.7, rad * 3.2),
           color=[250, 250, 255], model=name, note="3-5 soft wisps orbiting the island, slow")


_GROUND = []


def ground_z(x, y):
    """Height of the faceted ring mesh actually built (the coarse facets sit below the noise peaks)."""
    if not _GROUND:
        for ob, part, sec in OBJS:
            if part in ("Land", "Far") and ob.name.startswith("ring"):
                bm = bmesh.new()
                bm.from_mesh(ob.data)
                bm.transform(ob.matrix_world)
                _GROUND.append(BVHTree.FromBMesh(bm))
                bm.free()
    best = None
    for t in _GROUND:
        hit = t.ray_cast(Vector((x, y, 6000.0)), Vector((0.0, 0.0, -1.0)))
        if hit[0] is not None and (best is None or hit[0].z > best):
            best = hit[0].z
    return best


def hill_trees(seed):
    r = random.Random(seed)
    for k in range(34):
        a = r.uniform(-50, 50)
        if side_weights(a % 360)["N"] < 0.45:
            continue
        R = r.uniform(700, 1350)
        d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
        layer = 0 if R < 965 else 1
        x, y = d.x * R, d.y * R
        z = ring_height(layer, x, y)
        if z < 20:
            continue
        for j in range(r.randint(2, 4)):
            ox, oy = r.uniform(-30, 30), r.uniform(-30, 30)
            hh = r.uniform(30, 46) * (1 + layer * 0.4)
            rad = hh * 0.45
            feet = [ground_z(x + ox + dx * rad * 0.7, y + oy + dy * rad * 0.7)
                    for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1))]
            feet = [f for f in feet if f is not None]
            zg = min(feet) if feet else z
            add(L.blob("ht", (x + ox, y + oy, zg + hh * 0.36), rad, scale=(1, 1, 1.2), subdiv=1, rng=r, rough=0.14,
                       t="hilltree"), "Land")


def build_n():
    hill_trees(51)
    add(polar_around("heroN", HERO_N, HN_R, 24, 52, hero_n_height, "heroN"), "Hero", "N")
    island("IslandA", -16, 1250, 430, 120, 21)
    island("IslandB", 40, 1500, 560, 85, 22)
    anchor("N_Birds", "Birds", "N", radial(10) * 700 + Vector((0, 0, 260)), (1400, 160, 300), right=tangent(10),
           note="a flock of 5-9 chevron birds crossing along X every 40-90 s")


# ------------------------------------------------------------------ S: colossal ruins, volcano
def ruin_tower(a, R, H, rad, seed):
    r = random.Random(seed)
    d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
    p = d * R
    prof = [(rad * 1.35, -40), (rad * 1.2, H * 0.06), (rad * 1.02, H * 0.09), (rad * 0.92, H * 0.5), (rad * 0.86, H * 0.84),
            (rad * 0.98, H * 0.87), (rad * 0.98, H)]
    ob = L.lathe("tower", prof, 12, t="tower")
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    drops = [r.choice((0.0, 0.1, 0.22, 0.34)) * H for _ in range(5)]
    for v in bm.verts:
        if v.co.z > H * 0.95:
            sec = int(((math.atan2(v.co.y, v.co.x) + math.pi) / (2 * math.pi)) * 5) % 5
            v.co.z = H - drops[sec]
    bm.to_mesh(ob.data)
    bm.free()
    L.transform(ob, Matrix.Translation((p.x, p.y, 0)))
    add(ob, "Land")
    lo = H - max(drops)
    for k in range(3):  # carved bands
        z = H * (0.24 + 0.2 * k)
        if z < lo - 10:
            add(TL.cyl("band", (p.x, p.y, z), rad * 0.97, H * 0.022, "tower2", segs=12), "Land")
    face = -d  # tall single window slots on the town-facing side
    tn = Vector((face.y, -face.x, 0))
    for k, (u, z0, hh) in enumerate(((-0.35, 0.34, 0.1), (0.3, 0.5, 0.1), (-0.05, 0.66, 0.12))):
        if z0 * H + hh * H > lo - 8:
            continue
        rr = rad * (0.92 - 0.06 * z0)
        c = p + face * rr * math.sqrt(1 - u * u) + tn * u * rr
        ob = TL.bx("slot", -rad * 0.09, -2, z0 * H, rad * 0.09, 4, (z0 + hh) * H, "slot")
        L.transform(ob, Matrix.Translation((c.x, c.y, 0)) @ Matrix.Rotation(math.atan2(face.y, face.x) - math.pi / 2, 4, "Z"))
        add(ob, "Land")
    glyphs = []
    for k, (u, zf, kind) in enumerate(((0.32, 0.2, "ring"), (-0.3, 0.42, "diamond"), (0.18, 0.58, "ring"))):
        if zf * H > lo - 20:
            continue
        rr = rad * (0.95 - 0.06 * zf) + 1.5
        c = p + face * rr * math.sqrt(1 - u * u) + tn * u * rr
        g = rad * 0.22
        rot = Matrix.Translation((c.x, c.y, zf * H)) @ Matrix.Rotation(math.atan2(face.y, face.x) - math.pi / 2, 4, "Z")
        if kind == "ring":
            ob = L.annulus("rune", g * 0.6, g, (0, 0, 0), K.X, K.Z, K.Y, -1.5, 1.5, segs=12, t="rune")
        else:
            ob = L.prism("rune", [(0, -g), (g * 0.75, 0), (0, g), (-g * 0.75, 0)], (0, 0, 0), K.X, K.Z, K.Y, -1.5, 1.5,
                         t="rune")
        L.transform(ob, rot)
        add(ob, "Runes")
        glyphs.append(Vector((c.x, c.y, zf * H)))
    if glyphs:
        mn = Vector((min(g.x for g in glyphs), min(g.y for g in glyphs), min(g.z for g in glyphs)))
        mx = Vector((max(g.x for g in glyphs), max(g.y for g in glyphs), max(g.z for g in glyphs)))
        anchor("S_Runes_%d" % seed, "Runes", "S", (mn + mx) / 2, (rad * 0.9, (mx.z - mn.z) + rad * 0.5, 10),
               right=tn, color=[150, 100, 220], note="flicker the RuneGlyphs Neon + a dim violet light; random 2-6 s")


def aqueduct(a, R, span, H, n, broken, seed):
    """Row of round arches (one broken) standing across the view."""
    d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
    t = Vector((d.y, -d.x, 0))
    base = d * R
    pier = span * 0.22
    total = n * span + pier
    for k in range(n + 1):
        u = -total / 2 + k * span
        c = base + t * (u + pier / 2)
        hh = H if k not in broken else H * 0.55
        ob = TL.bx("pier", -pier / 2, -pier * 0.6, -40, pier / 2, pier * 0.6, hh, "tower")
        L.transform(ob, Matrix.Translation((c.x, c.y, 0)) @ Matrix.Rotation(math.atan2(t.y, t.x), 4, "Z"))
        add(ob, "Land")
    for k in range(n):
        if k in broken or k + 1 in broken:
            continue
        u0 = -total / 2 + k * span + pier
        w = span - pier
        spring = H * 0.62
        # spandrel between two piers: arch intrados from the left springing over to the right, then the flat top
        shape = [(u0 + w / 2 - math.cos(math.pi * i / 12) * w / 2, spring + math.sin(math.pi * i / 12) * w / 2)
                 for i in range(13)] + [(u0 + w, H), (u0, H)]
        ob = L.prism("arch", shape, (0, 0, 0), K.X, K.Z, K.Y, -pier * 0.5, pier * 0.5, t="tower")
        L.transform(ob, Matrix.Translation((base.x, base.y, 0)) @ Matrix.Rotation(math.atan2(t.y, t.x), 4, "Z"))
        add(ob, "Land")


def volcano():
    a, R, H, rad = 196.0, 2250.0, 980.0, 960.0
    d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
    c = Vector((d.x * R, d.y * R))
    crater = 120.0

    def h(x, y):
        p = Vector((x, y)) - c
        rho = p.length / rad
        th = math.atan2(p.y, p.x)
        cone = H * max(0.0, 1 - rho) ** 1.35 * (1 + 0.05 * math.cos(7 * th))
        cone += 40 * ridged(x, y, 140, 17.0) * min(1.0, rho * 2.5) * (1 - rho)
        rim = H * (1 - crater / rad) ** 1.35
        if p.length < crater:
            cone = rim - 90 * (1 - p.length / crater)
        else:
            cone = min(cone, rim + 10)
        return cone - 40

    add(polar_around("volc", c.to_3d(), rad, 18, 40, h, "volc"), "Hero", "S")
    top = H * (1 - crater / rad) ** 1.35 - 40
    add(L.annulus("craterglow", crater * 0.45, crater * 0.98, (c.x, c.y, top - 60), K.X, K.Y, K.Z, 0, 6, segs=16,
                  t="lava"), "Glow", "S")
    r = random.Random(31)
    to_town = (-c).normalized()
    for k, off in enumerate((-0.25, 0.18)):  # two lava ribbons on the town-facing slope
        th = math.atan2(to_town.y, to_town.x) + off
        bm = bmesh.new()
        rows = []
        for j in range(9):
            rr = crater + j * 55
            x, y = c.x + rr * math.cos(th + 0.04 * math.sin(j)), c.y + rr * math.sin(th + 0.04 * math.sin(j))
            sd = Vector((-math.sin(th), math.cos(th), 0)) * (10 + j * 1.2)
            p = Vector((x, y, h(x, y) + 4))
            rows.append((bm.verts.new(p - sd), bm.verts.new(p + sd)))
        for j in range(8):
            bm.faces.new((rows[j][0], rows[j + 1][0], rows[j + 1][1], rows[j][1]))
        ob = L.obj_from_bm(bm, "lava", "lava")
        for p in ob.data.polygons:
            if p.normal.z < 0:
                p.flip()
        add(ob, "Glow", "S")
    crater_c = Vector((c.x, c.y, top - 40))
    anchor("S_VolcanoGlow", "VolcanoGlow", "S", crater_c, (crater * 2, 60, crater * 2), color=[255, 140, 60],
           light={"Range": 60, "Brightness": 4, "Shadows": False},
           note="pulse the LavaGlow Neon (crater ring + lava ribbons) and this PointLight, 3-5 s")
    anchor("S_Smoke", "Smoke", "S", crater_c + Vector((0, 0, 80)), (crater * 1.6, 40, crater * 1.6), color=[150, 140, 140],
           note="rising puffs that drift east (+X) and grow; a few ember sparks near the vent")
    lean = Vector((1, 0.15, 0)).normalized()  # plume leans east (wind): big overlapping puffs
    pz = top + 30
    for k in range(8):
        f = k / 7
        rr = 80 + 190 * f
        pos = Vector((c.x, c.y, pz)) + lean * (f ** 1.5) * 560 + Vector((r.uniform(-1, 1) * 25 * f, r.uniform(-1, 1) * 25 * f, 0))
        add(L.blob("smoke", tuple(pos), rr, scale=(1.25, 1.15, 0.72), subdiv=2, rng=r, rough=0.16, t="smoke%d" % k),
            "Smoke", "S")
        pz += rr * 0.85


def build_s():
    for a, R, H, rad, sd in ((148, 1200, 420, 56, 1), (178, 1450, 580, 72, 2), (209, 1300, 500, 64, 3),
                             (226, 1140, 330, 46, 4)):
        ruin_tower(a, R, H, rad, sd)
    aqueduct(163, 960, 170, 250, 4, broken=(4,), seed=7)
    volcano()


# ------------------------------------------------------------------ paint
def haze(col, x, y, k=1.0):
    dist = math.hypot(x, y)
    t = max(0.0, min(1.0, (dist - 450) / 2300))
    target = L.mix(C(*DECAY), C(*SKY_HZ), t)
    return L.mix(col, target, k * (0.1 + 0.58 * t ** 0.85))


def ring_col(side, layer, c, n):
    steep = n.z < 0.6
    if side == "W":
        col = C(*[(84, 102, 84), (108, 118, 136), (136, 150, 176)][layer])
        if steep:
            col = L.shade(col, 0.82)
        if layer == 0 and n.z < 0.7:
            col = C(104, 108, 106)
        line = [170, 260, 360][layer]
        if c.z > line and n.z > 0.38:
            col = L.mix(col, C(*SNOW), 0.9)
        elif c.z > line - 60 and n.z > 0.62:
            col = L.mix(col, C(*SNOW), 0.45)
    elif side == "N":
        if layer < 2:
            gold = C(*[(210, 180, 96), (198, 184, 122)][layer])
            green = C(*[(124, 150, 72), (138, 156, 96)][layer])
            col = L.mix(gold, green, 0.5 + 0.5 * nz(c.x, c.y, 160, 3.0))
        else:
            col = C(116, 136, 172)
            if c.z > 370 and n.z > 0.5:
                col = L.mix(col, C(*SNOW), 0.75)
    elif side == "E":
        col = C(*[(52, 92, 58), (66, 108, 86), (94, 132, 134)][layer])
    else:
        col = C(*[(124, 130, 110), (138, 142, 130), (92, 86, 92)][layer])
        if layer == 2 and c.z > 330:
            col = L.mix(col, C(128, 122, 124), 0.6)
    return col


def paint_fn(c, n, tg):
    if tg.startswith("fx_fall_"):
        f = max(0.0, min(1.0, (WATER_TOP.get(tg, c.z) - c.z) / 260))
        return L.mix(C(236, 246, 255), C(*SKY_HZ), 0.05 + 0.6 * f)
    if tg.startswith("fx_"):
        return fx_colour(tg, c)
    rim = 1.0 + 0.12 * max(0.0, n.dot(SUN) - 0.45) / 0.55
    k = 1.0
    if tg.startswith("ring"):
        layer = int(tg[4])
        w = side_weights(ang(c.x, c.y))
        col = (0.0, 0.0, 0.0)
        for s, v in w.items():
            if v > 0:
                sc_ = ring_col(s, layer, c, n)
                col = tuple(col[i] + v * sc_[i] for i in range(3))
        col = L.shade(col, (0.92 + 0.1 * n.z) * rim)
    elif tg in ("heroW", "heroN"):
        line = (430 if tg == "heroW" else 600) + 60 * nz(c.x, c.y, 120, 2.0)
        rock = C(98, 104, 120) if n.z > 0.45 else C(80, 86, 102)
        lit = n.dot(SUN) > 0.25
        snow = C(*SNOW) if lit else C(200, 214, 236)
        col = rock
        rel = Vector((c.x, c.y)) - HERO_W
        th = math.degrees(math.atan2(rel.y, rel.x))
        if c.z > line and n.z > 0.3:
            col = snow
        elif c.z > line - 110 and n.z > 0.6:
            col = L.mix(rock, snow, 0.7)
        if c.z < 160:
            col = L.mix(col, C(86, 108, 82), 0.5 * (1 - c.z / 160))
        col = L.shade(col, rim)
        k = 0.55
    elif tg in ("cit", "cit2"):
        col = C(232, 226, 212) if tg == "cit" else C(218, 212, 200)
        col = L.shade(col, rim)
        k = 0.7
    elif tg.startswith("water"):
        top = WATER_TOP.get(tg, c.z)
        f = max(0.0, min(1.0, (top - c.z) / 260))
        return L.mix(C(236, 246, 255), C(*SKY_HZ), 0.1 + 0.75 * f)
    elif tg == "trunk":
        col = C(92, 78, 70)
    elif tg == "crown":
        col = L.shade(C(54, 98, 66), (0.9 + 0.15 * n.z) * rim)
    elif tg.startswith("canopy"):
        layer = int(tg[6])
        col = L.shade(C(*[(54, 96, 60), (70, 112, 90)][layer]), (0.88 + 0.16 * n.z) * rim)
    elif tg == "moon":
        return haze(L.shade(L.mix(C(58, 120, 136), C(150, 222, 214), max(0.0, n.z)), rim), c.x, c.y, 0.7)
    elif tg == "seed":
        return C(200, 255, 240)
    elif tg == "mist":
        w = side_weights(ang(c.x, c.y))
        return L.mix(C(206, 218, 234), C(176, 206, 226), w["E"])
    elif tg == "isl_rock":
        col = L.shade(C(150, 134, 116), 0.8 + 0.25 * max(0.0, n.z))
    elif tg == "isl_top":
        col = C(132, 168, 80) if n.z > 0.2 else C(150, 134, 116)
    elif tg == "hilltree":
        col = L.shade(C(70, 112, 62), (0.88 + 0.15 * n.z) * rim)
    elif tg == "isl_tree":
        col = C(78, 128, 70)
    elif tg == "rune":
        return C(150, 100, 220)   # Ruins violet
    elif tg == "slot":
        col = C(52, 50, 58)
    elif tg in ("tower", "tower2"):
        col = C(170, 166, 152) if tg == "tower" else C(150, 146, 136)
        if c.z < 60:
            col = L.mix(col, C(104, 120, 96), 0.5)
        col = L.shade(col, (0.9 + 0.1 * n.z) * rim)
    elif tg == "volc":
        col = C(84, 76, 80) if n.z > 0.5 else C(70, 62, 66)
        if c.z > 760:
            col = L.mix(col, C(118, 106, 104), 0.5)
        col = L.shade(col, rim)
        k = 0.8
    elif tg == "lava":
        return C(255, 150, 64)
    elif tg.startswith("smoke"):
        f = int(tg[5:]) / 7
        col = L.mix(C(190, 126, 96), C(176, 172, 176), min(1.0, f * 2.2))
        return haze(col, c.x, c.y, 0.6)
    else:
        col = C(255, 0, 255)
    return haze(col, c.x, c.y, k)


# ------------------------------------------------------------------ build
GLOW_NAME = {"E": "MoonwoodGlow", "S": "LavaGlow"}


def build_all():
    OBJS.clear()
    _GROUND.clear()
    VFX.clear()
    ISLANDS.clear()
    build_rings()
    mist_bands()
    build_w()
    build_e()
    build_n()
    build_s()
    for ob, part, sec in OBJS:   # single-sheet parts face the town (Roblox culls back faces)
        if part in ("Mist", "Water"):
            for p in ob.data.polygons:
                if p.normal.dot(Vector((p.center.x, p.center.y, 0))) > 0:
                    p.flip()
            ob.data.update()
    rng = random.Random(5)
    for ob, part, sec in OBJS:
        L.paint(ob, paint_fn, rng, var=0.025)
    for i, (ob, part, sec) in enumerate(OBJS):
        if part == "Glow":
            OBJS[i] = (ob, GLOW_NAME.get(sec, "Glow"), sec)
        elif part == "Runes":
            OBJS[i] = (ob, "RuneGlyphs", sec)
    return OBJS


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def stats():
    by_side = {}
    for ob, part, sec in OBJS:
        if sec != "FX":
            by_side[sec] = by_side.get(sec, 0) + tris(ob)
    return by_side


# ------------------------------------------------------------------ effect mock-ups (preview stills only)
def fx_obj(name, verts_faces, tag, part):
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts_faces[0]]
    for f in verts_faces[1]:
        bm.faces.new([vs[i] for i in f])
    ob = L.obj_from_bm(bm, name, tag)
    OBJS.append((ob, part, "FX"))
    return ob


def ribbon(points, half_w, axis, tag, part, name="rib"):
    vs, fs = [], []
    for k, p in enumerate(points):
        w = half_w(k / max(1, len(points) - 1)) if callable(half_w) else half_w
        vs += [p - axis * w, p + axis * w]
        if k:
            i = 2 * k
            fs.append((i - 2, i, i + 1, i - 1))
    return fx_obj(name, (vs, fs), tag, part)


def fx_mockups(dusk=False):
    r = random.Random(77)
    by = {v["name"]: v for v in VFX}
    # aurora: folded curtains, tapered at both ends, bright lower edge, fading upwards (row by row)
    for nm in ("W_Aurora1", "W_Aurora2"):
        v = by[nm]
        X, Y = v["size"][0], v["size"][1]
        idx = 1 if nm.endswith("1") else 2
        rows, cols = 5, 64
        base, hts = [], []
        for k in range(cols):
            f = k / (cols - 1) - 0.5
            q = v["centre"] + v["right"] * f * X + radial(270) * (90 * math.sin(f * 15 + idx) + 50 * math.sin(f * 37))
            q.z += 80 * math.sin(f * 4 + idx) - Y / 2
            env = math.sin(math.pi * (f + 0.5)) ** 0.7
            base.append(q)
            hts.append(Y * env * (0.55 + 0.45 * abs(math.sin(k * 0.9 + idx)) ** 1.5))
        for i in range(rows):
            vs, fs = [], []
            for k in range(cols):
                vs += [base[k] + Vector((0, 0, hts[k] * i / rows)), base[k] + Vector((0, 0, hts[k] * (i + 1) / rows))]
                if k:
                    fs.append((2 * k - 2, 2 * k, 2 * k + 1, 2 * k - 1))
            fx_obj("aur", (vs, fs), "fx_aurora%d_%d" % (idx, i), "FXaur%d" % i)
    # snow plume: spindrift trailing from the summit down-wind (north = to the right from the town), never a ring/halo
    v = by["W_SnowPlume"]
    apex = v["centre"] - Vector((0, 60, 10))
    for k in range(6):
        f = k / 5
        pos = apex + Vector((0, 1, 0)) * (35 + 230 * f) + Vector((25, 0, -45 - 150 * f))
        ob = L.blob("plume", tuple(pos), 22 + 34 * f, scale=(0.6, 2.2, 0.55), subdiv=1, rng=r, rough=0.3, t="fx_snow")
        L.transform(ob, Matrix.Translation(pos) @ Matrix.Rotation(-0.35, 4, "X") @ Matrix.Translation(-pos))
        OBJS.append((ob, "FXsoft", "FX"))
    # Moonwood + spores + fireflies: glowing dots
    for nm, n, rad, tag in (("E_Spores", 70, 5.5, "fx_spore"), ("E_Fireflies", 60, 3.0, "fx_fly")):
        v = by[nm]
        X, Y, Z = v["size"]
        fwd = v["right"].cross(Vector((0, 0, 1)))
        for k in range(n):
            q = v["centre"] + v["right"] * r.uniform(-0.5, 0.5) * X + Vector((0, 0, r.uniform(-0.5, 0.5) * Y)) + \
                fwd * r.uniform(-0.5, 0.5) * Z
            OBJS.append((L.blob("dot", tuple(q), rad, subdiv=1, rng=r, rough=0.0, t=tag), "FXglow", "FX"))
    # light shafts: tapered soft quads
    for nm in ("E_LightShaft1", "E_LightShaft2"):
        v = by[nm]
        L_ = v["size"][0]
        a0 = v["centre"] + v["right"] * L_ / 2
        a1 = v["centre"] - v["right"] * L_ / 2
        ribbon([a0 + (a1 - a0) * (k / 6) for k in range(7)], lambda f: 12 + 40 * f, v["up"], "fx_shaft", "FXaur")
    # island waterfalls (beam stand-ins) and cloud wisps
    for nm, isl in ISLANDS.items():
        side = Vector((-math.sin(isl["dir"]), math.cos(isl["dir"]), 0))
        ribbon([isl["top"] + (isl["bottom"] - isl["top"]) * (k / 8) for k in range(9)],
               lambda f, w=isl["rad"]: w * (0.03 + 0.05 * f), side, "fx_fall_" + nm, "FXsoft")
        WATER_TOP["fx_fall_" + nm] = isl["top"].z
        for k in range(3):
            th = isl["dir"] + 2.3 + k * 1.6 + r.uniform(-0.3, 0.3)
            q = isl["centre"] + Vector((math.cos(th), math.sin(th), 0)) * isl["rad"] * r.uniform(0.85, 1.05)
            q.z = isl["z"] - isl["rad"] * r.uniform(0.35, 0.7)
            for m in range(3):
                qq = q + Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-0.3, 0.5))) * isl["rad"] * 0.18
                OBJS.append((L.blob("wisp", tuple(qq), isl["rad"] * r.uniform(0.2, 0.3), scale=(1.3, 1.1, 0.7),
                                    subdiv=1, rng=r, rough=0.25, t="fx_wisp"), "FXsoft", "FX"))
    # bird flock: chevrons in a loose V
    v = by["N_Birds"]
    for k in range(7):
        row = (k + 1) // 2
        sd = 1 if k % 2 else -1
        q = v["centre"] + v["right"] * (-row * 16) + Vector((0, 0, 0)) + v["right"].cross(Vector((0, 0, 1))) * sd * row * 12
        q.z += r.uniform(-3, 3)
        wv = v["right"].cross(Vector((0, 0, 1)))
        fx_obj("bird", ([q + wv * 6 + Vector((0, 0, 2.5)), q, q - wv * 6 + Vector((0, 0, 2.5)),
                         q + v["right"] * 1.5], [(0, 1, 3), (1, 2, 3)]), "fx_bird", "FXdark")
    # embers above the crater
    v = by["S_Smoke"]
    for k in range(40):
        q = v["centre"] + Vector((r.uniform(-90, 90) + r.uniform(0, 160), r.uniform(-90, 90), r.uniform(0, 380)))
        OBJS.append((L.blob("ember", tuple(q), 5, subdiv=1, rng=r, rough=0.0, t="fx_ember"), "FXglow", "FX"))
    # obelisk beam (exists in game) and, at dusk, one shooting star
    ob = TL.cyl("beam", (rb(-230, 44, 230)[0], rb(-230, 44, 230)[1], 42), 2.2, 2600, "fx_beam", segs=8)
    OBJS.append((ob, "FXglow", "FX"))
    if dusk:
        a0 = radial(232) * 3000 + Vector((0, 0, 1750))
        a1 = radial(250) * 3000 + Vector((0, 0, 1500))
        ribbon([a0 + (a1 - a0) * (k / 8) for k in range(9)], lambda f: 3 + 9 * f, Vector((0, 0, 1)), "fx_star", "FXglow")


AUR_Z = {}


def fx_colour(tg, c):
    if tg.startswith("fx_aurora"):
        idx, row = tg[9:].split("_")
        base = C(110, 255, 180) if idx == "1" else C(90, 225, 240)
        return L.mix(base, C(150, 120, 255), int(row) / 6)
    return {"fx_snow": C(240, 246, 255), "fx_spore": C(190, 255, 220), "fx_fly": C(255, 236, 140),
            "fx_shaft": C(255, 240, 200), "fx_wisp": C(248, 248, 252), "fx_bird": C(50, 52, 60),
            "fx_ember": C(255, 160, 70), "fx_beam": C(70, 240, 220), "fx_star": C(255, 250, 230)}.get(tg)


# ------------------------------------------------------------------ preview scene
def wall_ring():
    plan = json.load(open(os.path.join(ROOT, "concepts/25-town/walls/wall_plan_v3.json")))["pieces"]
    cache = {}
    m = TL.vc_material("kit")
    for q in plan:
        name = q["piece"]
        if name not in W.PIECES:   # portal gates: not kit pieces
            continue
        if name not in cache:
            sc = TL.Scene()
            W.PIECES[name](sc)
            painted = TL.finish(sc)
            objs = [ob for ob, _, _ in painted]
            ob = L.join(objs, "kit_" + name) if len(objs) > 1 else objs[0]
            ob.data.materials.clear()
            ob.data.materials.append(m)
            cache[name] = ob
            ob.hide_render = True
        src = cache[name]
        inst = src.copy()
        inst.hide_render = False
        bpy.context.scene.collection.objects.link(inst)
        X, Y, Z = q["pos"]
        inst.matrix_world = Matrix.Translation((X - CX, -(Z - CZ), Y - 2)) @ Matrix.Rotation(
            math.radians(q["yaw"]), 4, "Z")


def world_and_light(dusk=False):
    scene = bpy.context.scene
    w = bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = 0.0
    mr.inputs["From Max"].default_value = 0.55
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*TL.srgb_lin((238, 168, 128) if dusk else SKY_HZ), 1)
    ramp.color_ramp.elements[1].color = (*TL.srgb_lin((34, 44, 92) if dusk else (112, 156, 212)), 1)
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], nt.nodes["Background"].inputs["Color"])
    nt.nodes["Background"].inputs["Strength"].default_value = 1.0
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 1.4 if dusk else 3.6
    sun.color = (1.0, 0.62, 0.42) if dusk else (1.0, 0.94, 0.84)
    sun.angle = math.radians(2)
    so = bpy.data.objects.new("sun", sun)
    scene.collection.objects.link(so)
    so.rotation_euler = (Vector((-0.9, 0.2, 0.12)).normalized() if dusk else SUN).to_track_quat("Z", "Y").to_euler()
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    try:
        scene.eevee.taa_render_samples = 32
    except AttributeError:
        pass


def materials():
    land = TL.vc_material("land")
    glow = TL.vc_material("glowm", emit=0.9)
    mist = TL.vc_material("mistm")
    b = mist.node_tree.nodes["Principled BSDF"]
    b.inputs["Alpha"].default_value = 0.5
    try:
        mist.surface_render_method = "BLENDED"
    except AttributeError:
        mist.blend_method = "BLEND"
    smoke = TL.vc_material("smokem")
    smoke.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.85
    try:
        smoke.surface_render_method = "BLENDED"
    except AttributeError:
        smoke.blend_method = "BLEND"
    water = TL.vc_material("waterm", emit=0.5)
    fxglow = TL.vc_material("fxglow", emit=2.2)
    fxglow.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.55
    fxsoft = TL.vc_material("fxsoft", emit=0.4)
    fxsoft.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.45
    fxaur = TL.vc_material("fxaur", emit=1.6)
    fxaur.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.3
    aur = {}
    for i in range(5):
        m = TL.vc_material("fxaur%d" % i, emit=1.8)
        m.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.62 * (1 - i / 5) ** 1.3
        aur["FXaur%d" % i] = m
    fxsoft.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.32
    for m in [fxglow, fxsoft, fxaur] + list(aur.values()):
        try:
            m.surface_render_method = "BLENDED"
        except AttributeError:
            m.blend_method = "BLEND"
    return {"Land": land, "Far": land, "Hero": land, "IslandA": land, "IslandB": land, "Glow": glow,
            "MoonwoodGlow": glow, "LavaGlow": glow, "RuneGlyphs": glow, "Mist": mist, "Smoke": smoke, "Water": water,
            "FXglow": fxglow, "FXsoft": fxsoft, "FXaur": fxaur, "FXdark": land, **aur}


def ground():
    bpy.ops.mesh.primitive_circle_add(vertices=96, radius=3200, fill_type="TRIFAN", location=(0, 0, -1.0))
    g = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*TL.srgb_lin((118, 140, 82)), 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    g.data.materials.append(gm)
    bpy.ops.mesh.primitive_circle_add(vertices=48, radius=200, fill_type="TRIFAN", location=(0, 0, -0.5))
    t = bpy.context.object
    tm = bpy.data.materials.new("town")
    tm.use_nodes = True
    tm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*TL.srgb_lin((176, 164, 140)), 1)
    tm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    t.data.materials.append(tm)


def rb(X, Y, Z):
    """Roblox world -> Blender preview coordinates."""
    return (X - CX, -(Z - CZ), Y - 2)


def cam_dir(loc, a_deg, pitch_deg, dist=3000):
    a, p = math.radians(a_deg), math.radians(pitch_deg)
    return tuple(Vector(loc) + Vector((math.sin(a) * math.cos(p), math.cos(a) * math.cos(p), math.sin(p))) * dist)


VIEWS = [  # name, eye (Roblox X, Y, Z), heading (deg from north towards east), pitch
    ("plaza-W", (-230, 7, 230), 270, 9),
    ("plaza-N", (-230, 7, 230), 0, 9),
    ("plaza-E", (-230, 7, 230), 90, 9),
    ("plaza-S", (-230, 7, 230), 180, 9),
    ("viewpoint-NW", (-110, 27, 112), 300, 6),
    ("viewpoint-NNE", (-110, 27, 112), 20, 7),
    ("viewpoint-NE", (-110, 27, 112), 55, 6),
    ("overview", (200, 900, 1500), 315, -16),
]


def render():
    only = [a for a in args[1:] if not a.startswith("-")]
    info = {}
    for dusk in (False, True):
        views = [("dusk-W", (-200, 7, 262), 268, 14)] if dusk else VIEWS
        names = [v[0] for v in views if not only or v[0] in only]
        if not names:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(41)
        W.add_grass_colour()
        build_all()
        info.update({"tris_by_sector": stats(), "tris_total": sum(tris(o) for o, _, s_ in OBJS if s_ != "FX"),
                     "anchors": len(VFX)})
        n0 = len(OBJS)
        fx_mockups(dusk)
        rng = random.Random(9)
        for ob, part, sec in OBJS[n0:]:
            L.paint(ob, paint_fn, rng, var=0.0)
        mats = materials()
        for ob, part, sec in OBJS:
            ob.data.materials.clear()
            ob.data.materials.append(mats[part])
            if sec == "FX":
                ob.visible_shadow = False
        wall_ring()
        ground()
        world_and_light(dusk)
        scene = bpy.context.scene
        cd = bpy.data.cameras.new("cam")
        cd.clip_start = 0.5
        cd.clip_end = 9000
        cam = bpy.data.objects.new("cam", cd)
        scene.collection.objects.link(cam)
        scene.camera = cam
        scene.render.resolution_x, scene.render.resolution_y = 1600, 900
        for name, eye, head, pitch in views:
            if name not in names:
                continue
            loc = rb(*eye)
            cd.lens = 20 if name == "overview" else 15
            TL.shoot(cam, loc, cam_dir(loc, head, pitch), os.path.join(OUT, "horizon-%s.png" % name))
    json.dump(info, open(os.path.join(OUT, "horizon.json"), "w"), indent=1)
    print("INFO", json.dumps(info))


# ------------------------------------------------------------------ export
def export(out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(41)
    build_all()
    manifest = {"pivot_world": [CX, 2.0, CZ], "yaw": 0, "sectors": {}, "vfx": vfx_manifest()}
    for sec in SECTORS + sorted(ISLANDS):
        groups = {}
        for ob, part, s in OBJS:
            if s == sec:
                groups.setdefault(part, []).append(ob)
        final = []
        for part, objs in groups.items():
            ob = L.join(objs, part) if len(objs) > 1 else objs[0]
            ob.name = ob.data.name = part
            final.append(ob)
        nm = sec if sec in ISLANDS else "Horizon_%s" % sec
        path = os.path.join(out_dir, nm + ".glb")
        L.export(final, path, nm)
        parts = {}
        for ob in final:
            mn, mx = L.bbox([ob])
            parts[ob.name] = {"tris": len(ob.data.polygons), "centre": TL.rbx((mn + mx) / 2),
                              "size": [round(mx.x - mn.x, 1), round(mx.z - mn.z, 1), round(mx.y - mn.y, 1)]}
            assert max(parts[ob.name]["size"]) <= 2048, (nm, ob.name, parts[ob.name]["size"])
        manifest["sectors"][sec] = {"file": os.path.basename(path), "parts": parts,
                                    "tris": sum(p["tris"] for p in parts.values())}
        for ob in final:
            bpy.data.objects.remove(ob, do_unlink=True)
    json.dump(manifest, open(os.path.join(out_dir, "Horizon.json"), "w"), indent=1)
    print("EXPORT", json.dumps({k: v["tris"] for k, v in manifest["sectors"].items()}))


if __name__ == "__main__":
    if EXPORT:
        os.makedirs(EXPORT, exist_ok=True)
        export(EXPORT)
    else:
        render()
