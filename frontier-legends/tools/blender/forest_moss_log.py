"""Fallen mossy log for FRONTIER: LEGENDS (Environment.ForestMossLog).

14 x 2.6 x 3 studs (W x H x D). A fallen trunk lying along X. The +X end is snapped off: a pale break
with a ring of wooden splinters standing out of it. The -X end is the torn-up root bole (a low earthy dome) with
4 root stubs reaching backwards, two of them diving into the ground. A thick, lumpy moss blanket covers the top. Three short broken branch stubs stick out sideways / up at different points along
the trunk, so none of them meet or cross. The 4 root stubs sit at uneven angles (no two opposite each other), so
the root end never reads as a cross either; the splinters all point the same way, side by side.

Run headless:
    blender --background --factory-startup --python tools/blender/forest_moss_log.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

OUT = L.out_path("forest_moss_log.glb")
SIZE = (14.0, 2.6, 3.0)
SEED = 5
NAME = "ForestMossLog"

BARK = L.C(92, 66, 44)
MOSS = L.C(78, 104, 48)
WOOD = L.C(150, 120, 84)
EARTH = L.C(70, 52, 36)

rng = random.Random(SEED)
L.reset(SEED)

X0, X1 = -6.2, 6.0


def radius(x):
    r = 1.08 + 0.32 * max(0.0, (-x - 4.3) / 1.9) ** 2      # root bole flare at -X
    r -= 0.08 * max(0.0, (x - 2.0) / 4.0)                   # slight taper toward the break
    return r + 0.04 * math.sin(x * 1.7 + 0.4)


def centre(x):
    return Vector((x, 0.24 * math.sin(0.33 * x + 0.5), radius(x) - 0.14))


# ------------------------------------------------------------------ trunk
xs = [X0 + (X1 - X0) * i / 17 for i in range(18)]
pts = [centre(x) for x in xs]
rad = [radius(x) for x in xs]
trunk = L.tube("trunk", pts, rad, sides=10, rng=rng, noise_r=0.05, twist=0.03,
               start="point", tip=0.3, end="cap", t="bark", end_tag="wood")
parts = [trunk]

# ------------------------------------------------------------------ root stubs at -X (uneven angles, none opposite)
pe = centre(X0)
re = radius(X0)
# angles around the trunk axis, 0 = up, 90 = +Y; uneven and no two opposite (every pair stays >= 30 deg from 180)
for i, (deg, length) in enumerate(((78, 1.9), (148, 1.7), (214, 1.6), (288, 1.85))):
    ang = math.radians(deg)
    radial = Vector((0, math.sin(ang), math.cos(ang)))
    d = (radial * 0.55 + Vector((-0.85, 0, 0))).normalized()
    p0 = pe + radial * 0.55 * re + Vector((0.6, 0, 0))
    p_pts = [p0 + d * length * s / 4 + radial * 0.15 * math.sin(s * 0.9) - Vector((0, 0, 0.06 * s * s))
             for s in range(5)]
    parts.append(L.tube("rootstub%d" % i, p_pts, [0.5, 0.42, 0.33, 0.24, 0.15], sides=6, rng=rng,
                        noise_r=0.07, twist=0.12, start="cap", end="point", t="bark"))

# ------------------------------------------------------------------ splinters on the broken +X end
# a ring of thin wooden spikes standing out of the pale break, all pointing roughly along +X, side by side
pb = centre(X1)
rb = radius(X1)
n_sp = 9
for k in range(n_sp):
    ang = 2 * math.pi * k / n_sp + rng.uniform(-0.15, 0.15)
    radial = Vector((0, math.sin(ang), math.cos(ang)))
    rr = rb * rng.uniform(0.5, 0.8)
    base = pb + radial * rr + Vector((-0.25, 0, 0))
    ln = rng.uniform(0.35, 1.15) * (0.6 if math.cos(ang) < -0.3 else 1.0)
    tipp = base + Vector((ln, 0, 0)) + radial * rng.uniform(-0.12, 0.05)
    parts.append(L.tube("splinter%d" % k, [base, base.lerp(tipp, 0.5), tipp],
                        [rb * 0.2, rb * 0.13, rb * 0.05], sides=4, rng=rng, noise_r=0.1,
                        phase=ang, start="cap", end="point", tip=0.5, t="wood", up=radial))

# ------------------------------------------------------------------ branch stubs (spread along the trunk)
Y_REACH, Z_REACH = 1.45, 2.55  # stub tips stop here so the log keeps its size without squashing the trunk
for i, (x, d, r0) in enumerate((
        (-2.4, Vector((0.75, 0.6, 0.25)), 0.34),
        (0.9, Vector((-0.7, -0.66, 0.14)), 0.32),
        (3.5, Vector((0.42, 0.36, 0.83)), 0.3))):
    d = d.normalized()
    c = centre(x)
    r = radius(x)
    tip_t = min((Y_REACH * (1 if d.y > 0 else -1) - c.y) / d.y, (Z_REACH - c.z) / d.z if d.z > 0.01 else 99)
    p_pts = [c + d * (r * 0.3 + (tip_t - r * 0.3) * s / 3) for s in range(4)]
    parts.append(L.tube("branch%d" % i, p_pts, [r0, r0 * 0.9, r0 * 0.8, r0 * 0.72], sides=6, rng=rng,
                        noise_r=0.06, start="cap", end="splinter", splinter=0.45, t="bark", end_tag="wood"))

# ------------------------------------------------------------------ moss blanket (closed lumpy shell over the top)
MX0, MX1 = -4.9, 4.7
NI, NJ = 16, 9
bm = bmesh.new()
outer, inner = [], []
for i in range(NI):
    x = MX0 + (MX1 - MX0) * i / (NI - 1)
    c = centre(x)
    r = radius(x)
    end_f = min(1.0, (x - MX0) / 0.9, (MX1 - x) / 0.9)
    half = 1.12 + 0.3 * L.smooth_noise((x * 0.6, 1.3, 0.0))
    o_row, i_row = [], []
    for j in range(NJ):
        f = -1 + 2 * j / (NJ - 1)
        phi = f * half
        edge_f = 1 - abs(f) ** 3
        th = (0.1 + 0.13 * end_f * edge_f + 0.05 * L.smooth_noise((x * 1.3, phi * 2, 0.5))) * max(0.25, end_f)
        dirv = Vector((0, math.sin(phi), math.cos(phi)))
        jx = rng.uniform(-0.12, 0.12) if 0 < i < NI - 1 else 0.0
        o_row.append(bm.verts.new(c + Vector((jx, 0, 0)) + dirv * (r + th)))
        i_row.append(bm.verts.new(c + Vector((jx, 0, 0)) + dirv * (r - 0.1)))
    outer.append(o_row)
    inner.append(i_row)
for i in range(NI - 1):
    for j in range(NJ - 1):
        bm.faces.new((outer[i][j], outer[i][j + 1], outer[i + 1][j + 1], outer[i + 1][j]))
        bm.faces.new((inner[i][j], inner[i + 1][j], inner[i + 1][j + 1], inner[i][j + 1]))
for i in range(NI - 1):
    for j in (0, NJ - 1):
        bm.faces.new((outer[i][j], outer[i + 1][j], inner[i + 1][j], inner[i][j]))
for i in (0, NI - 1):
    for j in range(NJ - 1):
        bm.faces.new((outer[i][j], inner[i][j], inner[i][j + 1], outer[i][j + 1]))
parts.append(L.obj_from_bm(bm, "moss", t="moss"))

ob = L.join(parts, NAME)
L.clip_ground(ob)
L.fit([ob], SIZE)
x_end_root = -SIZE[0] / 2


def colour(c, n, tg):
    if tg == "moss":
        return L.shade(MOSS, 1.0 + 0.08 * L.smooth_noise(c, 1.7))
    if c.x < x_end_root + 1.5 and n.x < -0.75:
        return EARTH  # the torn root-end face
    if tg == "wood":
        return WOOD
    return L.shade(BARK, 1.0 - 0.1 * max(0.0, -n.z))


L.paint(ob, colour, rng)
L.export([ob], OUT, "FOREST_MOSS_LOG")
