"""Thorn wall segment for the Forest Guardian's phase 3 (map parts tagged GuardianThornWall).

11 x 10 x 2.2 studs (W x H x D), the size of the placeholder slabs it replaces. A row of thick thorny stalks
rising out of a low bramble mound, each tapering to a sharp point, with short pale thorns hooked upward along
them. Stalks stay in their own lane across the width and only lean in depth, so nothing crosses.

Run headless:
    blender --background --factory-startup --python tools/blender/guardian_thorn_wall.py -- <out.glb>

Axes: Blender Z is up. The wall runs along X; its faces are +Y and -Y. The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Vector  # noqa: E402

OUT = L.out_path("guardian_thorn_wall.glb")
SIZE = (11.0, 10.0, 2.2)
SEED = 31
NAME = "GuardianThornWall"

STALK = L.C(66, 44, 40)      # dark, slightly purple bramble wood
STALK_TOP = L.C(96, 70, 52)
THORN = L.C(196, 178, 140)   # pale bone thorns
MOUND = L.C(52, 70, 36)      # dark blighted leaves
MOUND_SICK = L.C(92, 104, 44)

rng = random.Random(SEED)
L.reset(SEED)
parts = []

# ------------------------------------------------------------------ stalks: one per lane, leaning in depth only
N = 8
LANE = 11.0 / N
for i in range(N):
    x0 = -5.5 + LANE * (i + 0.5) + rng.uniform(-0.12, 0.12)
    h = rng.uniform(7.2, 10.0) if i % 2 == 0 else rng.uniform(5.6, 8.4)
    lean = rng.uniform(-0.45, 0.45)
    wob = rng.uniform(0, math.tau)
    n = 12
    pts, rad = [], []
    for k in range(n):
        s = k / (n - 1)
        x = x0 + 0.16 * math.sin(s * 3.1 + wob) * s          # stays well inside its lane (half lane = 0.69)
        y = lean * s * s + 0.12 * math.sin(s * 4.0 + wob)
        pts.append(Vector((x, y, -0.4 + (h + 0.4) * s)))
        rad.append(0.42 * (1 - s) ** 0.8 + 0.05)
    parts.append(L.tube("stalk%d" % i, pts, rad, sides=7, rng=rng, noise_r=0.03, twist=0.4, start="cap",
                        end="point", tip=2.2, t="stalk"))
    # thorns: short hooked cones pointing up and out, alternating faces
    fr = L.frames_along(pts)
    for k in range(2, n - 2):
        if rng.random() < 0.25:
            continue
        T, Nv, B = fr[k]
        ang = rng.uniform(0, math.tau)
        out = (Nv * math.cos(ang) + B * math.sin(ang)).normalized()
        out.z = abs(out.z) * 0.3
        out.normalize()
        base = pts[k] + out * rad[k] * 0.8
        length = 0.35 + 0.35 * rad[k] / 0.47
        mid = base + out * length * 0.55 + Vector((0, 0, length * 0.15))
        tip = base + out * length * 0.8 + Vector((0, 0, length * 0.6))
        parts.append(L.tube("thorn%d_%d" % (i, k), [base, mid, tip], [rad[k] * 0.32 + 0.04, 0.06, 0.02],
                            sides=5, rng=rng, start="cap", end="point", tip=1.0, t="thorn"))

# ------------------------------------------------------------------ low bramble mound along the base
for j in range(9):
    x = -5.0 + 10.0 * j / 8 + rng.uniform(-0.3, 0.3)
    for side in (-1, 1):
        r = rng.uniform(0.75, 1.05)
        parts.append(L.blob("mound%d%d" % (j, side), (x, side * rng.uniform(0.25, 0.5), rng.uniform(0.1, 0.35)),
                            r, scale=(1.3, 0.75, 0.8), subdiv=1, rng=rng, rough=0.22, t="mound"))

ob = L.join(parts, NAME)
L.clip_ground(ob)
print("THORN_WALL natural bbox", [round(v, 2) for v in (L.bbox([ob])[1] - L.bbox([ob])[0])])
L.fit([ob], SIZE)


def colour(c, n, tg):
    if tg == "thorn":
        return L.shade(THORN, 0.95 + 0.1 * L.smooth_noise(c, 2.0))
    if tg == "mound":
        return L.shade(L.mix(MOUND, MOUND_SICK, 0.5 + 0.5 * L.smooth_noise(c, 0.7)), 0.9 + 0.15 * max(0.0, n.z))
    t = min(1.0, max(0.0, c.z / 10.0))
    return L.shade(L.mix(STALK, STALK_TOP, t), 1.0 - 0.12 * max(0.0, -n.z))


L.paint(ob, colour, rng)
L.export([ob], OUT, "GUARDIAN_THORN_WALL")
