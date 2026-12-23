"""Spider egg-sac cluster for FRONTIER: LEGENDS (Environment.NestEggSacsL / NestEggSacsS), Iron Cave nest chamber.

A clump of pale, lumpy egg sacs on a flat silk mat, tied together with a few thick silk strands that arc over
the clump. Two sizes from one script:
    L: 4.0 x 3.2 x 4.0 studs (W x H x D), 7 sacs
    S: 2.2 x 1.6 x 2.2 studs, 3 sacs

Exported objects:
  * "Sacs" - sacs, mat and strands (one mesh).
  * "Glow" - the small dark-amber embryo spots on the sacs, separate so they can be given a faint neon glow in
    Studio if wanted (they read fine as plain dark spots too).

Run headless:
    blender --background --factory-startup --python tools/blender/nest_egg_sacs.py -- <out.glb> L|S

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Vector  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = L.out_path("nest_egg_sacs_l.glb")
VARIANT = args[1] if len(args) > 1 else "L"
BIG = VARIANT == "L"
SIZE = (4.0, 3.2, 4.0) if BIG else (2.2, 1.6, 2.2)
SEED = 21 if BIG else 22

SAC = L.C(222, 214, 186)
SAC_DARK = L.C(186, 176, 146)
SILK = L.C(232, 230, 222)
MAT = L.C(200, 198, 188)
SPOT = L.C(150, 96, 40)

rng = random.Random(SEED)
L.reset(SEED)

# sac layout: (x, y, radius, height scale); the biggest sits in the middle, the others lean on it
if BIG:
    layout = [(0.0, 0.0, 1.0, 1.35), (1.05, 0.55, 0.72, 1.25), (-1.0, 0.45, 0.7, 1.3), (0.55, -0.95, 0.68, 1.2),
              (-0.65, -0.85, 0.62, 1.25), (1.45, -0.45, 0.45, 1.15), (-1.5, -0.25, 0.42, 1.2)]
else:
    layout = [(0.0, 0.0, 0.62, 1.35), (0.62, 0.35, 0.42, 1.25), (-0.55, 0.3, 0.38, 1.3)]

parts = []
spots = []
for i, (x, y, r, hs) in enumerate(layout):
    lean = Vector((x, y, 0)) * 0.12
    s = L.blob("sac%d" % i, (x + lean.x, y + lean.y, r * hs * 0.82), r,
               scale=(rng.uniform(0.92, 1.05), rng.uniform(0.92, 1.05), hs), subdiv=3, rng=rng, rough=0.04,
               t="sac")
    parts.append(s)
    # two or three embryo spots on the outward side of each sac, just proud of the surface
    out = Vector((x, y, 0)).normalized() if (x or y) else Vector((0, 1, 0))
    for k in range(2 if not BIG else rng.choice((2, 3))):
        a = math.atan2(out.y, out.x) + rng.uniform(-0.9, 0.9)
        zf = rng.uniform(0.75, 1.35)
        p = Vector((x + math.cos(a) * r * 0.93, y + math.sin(a) * r * 0.93, r * hs * 0.82 + (zf - 1.0) * r * hs))
        spots.append(L.blob("spot", p, r * 0.13, scale=(1, 1, 1.3), subdiv=1, rng=rng, rough=0.1, t="spot"))

# flat silk mat under the clump
span = max(abs(x) + r for x, y, r, h in layout)
parts.append(L.blob("mat", (0, 0, 0.02), span * 1.05, scale=(1.0, 0.95, 0.09), subdiv=2, rng=rng, rough=0.1,
                    t="mat"))

# silk strands: one or two per sac, draped from near its top down its outer side onto the mat (wrapped look)
for i, (x, y, r, hs) in enumerate(layout):
    cz = r * hs * 0.82
    base_a = math.atan2(y, x) if (x or y) else math.radians(90)
    for k in range(2 if r > 0.6 else 1):
        a = base_a + rng.uniform(-0.6, 0.6) + k * rng.choice((-1, 1)) * 0.9
        pts = []
        for j in range(9):
            t = j / 8  # 0 = near the top of the sac, 1 = on the mat
            el = math.radians(70 - 105 * t)  # elevation angle on the sac
            rr = r * 1.03 + (0.25 * r * max(0.0, t - 0.75) * 4)
            pts.append(Vector((x + math.cos(a) * math.cos(el) * rr,
                               y + math.sin(a) * math.cos(el) * rr,
                               max(0.03, cz + math.sin(el) * r * hs * 1.02))))
        rad = [(0.045 if BIG else 0.03) * (1 - 0.4 * t) for t in (j / 8 for j in range(9))]
        parts.append(L.tube("strand%d_%d" % (i, k), pts, rad, sides=5, rng=rng, squash=0.6, t="silk"))

sacs = L.join(parts, "Sacs")
L.clip_ground(sacs)
glow = L.join(spots, "Glow")
L.fit([sacs, glow], SIZE)


def colour(c, n, tg):
    if tg == "spot":
        return SPOT
    if tg == "silk":
        return SILK
    if tg == "mat":
        return MAT
    # sacs: paler at the top, a little darker and greyer underneath
    return L.mix(SAC_DARK, SAC, 0.5 + 0.5 * n.z + 0.15 * L.smooth_noise(c, 2.0))


L.paint(sacs, colour, rng, var=0.04)
L.paint(glow, colour, rng, var=0.0)
L.export([sacs, glow], OUT, "NEST_EGG_SACS_" + VARIANT)
