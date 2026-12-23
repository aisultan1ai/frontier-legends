"""Forest stump for FRONTIER: LEGENDS (Environment.ForestStump / BlightStump).

A short sawn-off oak stump: flat top with concentric growth rings (shallow V grooves), a ragged bark rim standing
proud of the wood, vertical bark ridges, and 5 root flares spreading onto the ground (5 is odd, so no two roots
line up into a straight line through the stump: seen from above they never make a cross).

Variants, picked from the output file name:
    forest_stump_l.glb  3.2 x 2.4 x 3.2 studs, moss patches on the front-left side
    forest_stump_s.glb  2.4 x 1.6 x 2.4 studs, same build with its own seed
    blight_stump.glb    the large geometry in grey bark, no moss, 4 vertical crack grooves on the bark
                        (cracks run between the roots and never meet each other or the top rings)

Run headless:
    blender --background --factory-startup --python tools/blender/forest_stump.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Vector  # noqa: E402

OUT = L.out_path("forest_stump_l.glb")
base = os.path.basename(OUT).lower()
VARIANT = "blight" if "blight" in base else ("s" if base.endswith("_s.glb") else "l")
SIZE = {"l": (3.2, 2.4, 3.2), "s": (2.4, 1.6, 2.4), "blight": (3.2, 2.4, 3.2)}[VARIANT]
SEED = {"l": 11, "s": 23, "blight": 11}[VARIANT]
NAME = "BlightStump" if VARIANT == "blight" else "ForestStump"

BARK = L.C(92, 66, 44)
WOOD = L.C(150, 120, 84)
RING = L.C(118, 90, 60)
MOSS = L.C(78, 104, 48)
GREY = L.C(104, 100, 96)
GREY_WOOD = L.C(138, 132, 124)
GREY_RING = L.C(110, 105, 100)
CRACK = L.C(44, 42, 40)
MOSS_DIR = Vector((-0.55, 0.83, 0.0)).normalized()  # front-left

rng = random.Random(SEED)
L.reset(SEED)

# ------------------------------------------------------------------ trunk (lathe)
SEGS = 14
HT = 2.02          # wood surface height
R_TOP = 1.02
profile = [
    (1.24, -0.12), (1.17, 0.35), (1.09, 0.95), (1.05, 1.55), (R_TOP, HT - 0.02),   # bark side, rows 0-4
    (R_TOP - 0.03, HT + 0.16),                                                     # ragged rim top, row 5
    (R_TOP - 0.15, HT + 0.08),                                                     # rim inner lip, row 6
    (R_TOP - 0.17, HT),                                                            # wood edge, row 7
    (0.80, HT), (0.76, HT - 0.055), (0.72, HT),                                    # ring 1 groove
    (0.57, HT), (0.53, HT - 0.055), (0.49, HT),                                    # ring 2 groove
    (0.35, HT), (0.31, HT - 0.05), (0.27, HT),                                     # ring 3 groove
    (0.13, HT), (0.0, HT - 0.035),                                                 # pith
]
col_f = [1 + (0.055 if k % 2 else -0.045) + rng.uniform(-0.03, 0.03) for k in range(SEGS)]
rim_z = [(rng.uniform(0.08, 0.26) if k % 2 == 0 else rng.uniform(-0.1, 0.04)) for k in range(SEGS)]
lean = Vector((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), 0))


def jitter(j, k, p):
    p = p.copy()
    if j <= 6:  # bark rows get vertical ridges (same factor all the way up a column)
        p.x *= col_f[k]
        p.y *= col_f[k]
    else:       # wood: a slight hand-drawn wobble so the rings are not perfect circles
        f = 1 + rng.uniform(-0.02, 0.02)
        p.x *= f
        p.y *= f
    if j in (5, 6):
        p.z += rim_z[k] * (1.0 if j == 5 else 0.6)
    p += lean * max(0.0, p.z) / HT
    return p


trunk = L.lathe(NAME, profile, SEGS, jitter=jitter, phase=rng.uniform(0, 1), cap_bottom=True, t="bark")

# ------------------------------------------------------------------ blight cracks (cut into the trunk only)
a0 = rng.uniform(0, 2 * math.pi)
root_angles = [a0 + i * 2 * math.pi / 5 + rng.uniform(-0.12, 0.12) for i in range(5)]
if VARIANT == "blight":
    for i in (0, 1, 3, 4):
        a = a0 + (i + 0.5) * 2 * math.pi / 5
        radial = Vector((math.cos(a), math.sin(a), 0))
        tang = Vector((-math.sin(a), math.cos(a), 0))
        z0 = rng.uniform(0.4, 0.6)
        z1 = rng.uniform(1.55, HT + 0.05)
        # a thin zig-zag slit: a single line with two gentle kinks, tapered to points at both ends
        n = 5
        path = []
        for s in range(n):
            zz = z0 + (z1 - z0) * s / (n - 1)
            uu = (0.07 if s % 2 else -0.05) * (1 if i % 2 else -1) if 0 < s < n - 1 else 0.0
            path.append((uu, zz))
        left, right = [], []
        for s, (uu, zz) in enumerate(path):
            w = 0.085 if 0 < s < n - 1 else 0.0
            left.append((uu - w, zz))
            right.append((uu + w, zz))
        poly = left + list(reversed(right[1:-1]))
        r_here = 1.08
        cutter = L.prism("crack", poly, radial * (r_here + 0.1), tang, Vector((0, 0, 1)), -radial, 0.0, 0.28)
        L.cut(trunk, cutter, t="crack")

# ------------------------------------------------------------------ root flares
parts = [trunk]
for i, a in enumerate(root_angles):
    c, s = math.cos(a), math.sin(a)
    reach = rng.uniform(1.62, 1.8)
    # starts high and buried in the trunk, swoops down and runs out flat along the ground
    pts = L.bezier((0.55 * c, 0.55 * s, 1.25 + rng.uniform(-0.1, 0.12)),
                   (1.0 * c, 1.0 * s, 0.1),
                   (reach * c, reach * s, 0.06), 7)
    radii = [0.52, 0.46, 0.4, 0.33, 0.26, 0.19, 0.13]
    parts.append(L.tube("root%d" % i, pts, radii, sides=7, rng=rng, noise_r=0.06, twist=0.04,
                        squash=0.72, start="cap", end="point", t="bark"))

ob = L.join(parts, NAME)
L.clip_ground(ob)
L.fit([ob], SIZE)

# ------------------------------------------------------------------ colours
h = SIZE[1]
s_xy = SIZE[0] / 3.2


def colour(c, n, tg):
    r_xy = math.hypot(c.x, c.y) / s_xy
    on_top = c.z > h * 0.80 and r_xy < 0.86 and n.z > 0.5
    if VARIANT == "blight":
        if tg == "crack":
            return CRACK
        if on_top:
            return GREY_RING if n.z < 0.97 else GREY_WOOD
        return L.shade(GREY, 1.0 - 0.12 * max(0.0, -n.z))
    if on_top:
        return RING if n.z < 0.97 else WOOD
    nxy = Vector((n.x, n.y, 0))
    side = nxy.normalized().dot(MOSS_DIR) if nxy.length > 1e-4 else 0.0
    blotch = L.smooth_noise(c, 2.3) * 0.35
    if side + blotch > 0.45 and c.z < h * 0.9:
        return MOSS
    if n.z > 0.35 and side + blotch > 0.2 and c.z > h * 0.75:  # moss creeping onto the rim on that side
        return MOSS
    return BARK


L.paint(ob, colour, rng)
L.export([ob], OUT, NAME.upper() + "_" + VARIANT.upper())
