"""Dead branches for FRONTIER: LEGENDS (Environment.DeadBranches).

5 x 1.5 x 4 studs (W x H x D). A broken-off fork of dry, bare, grey wood lying on the ground: a short snapped stem
at the -X end, a knot, and 4 twisted branches fanning out from that knot toward +X (one of them lifts off the
ground toward its tip). Every branch leaves the knot at its own angle inside one 70-degree fan and the stem points
away from the fan, between two branches rather than in line with one, so nothing ever crosses into an X or a plus. Each outer branch has one
small twig that forks off on its outer side (a Y, never a cross). The tips and the stem are splintered.
One branch carries a crust of grey dead moss.

Run headless:
    blender --background --factory-startup --python tools/blender/forest_dead_branches.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Vector  # noqa: E402

OUT = L.out_path("dead_branches.glb")
SIZE = (5.0, 1.5, 4.0)
SEED = 13
NAME = "DeadBranches"

GREY = L.C(104, 100, 96)
CRUST = L.C(128, 124, 112)
SPLINTER = L.C(150, 144, 134)

rng = random.Random(SEED)
L.reset(SEED)

KNOT = Vector((-1.6, -0.1, 0.36))


def branch_path(origin, ang, length, z_prof, n=9, wig=0.16, phase=0.0):
    d = Vector((math.cos(ang), math.sin(ang), 0))
    side = Vector((-d.y, d.x, 0))
    pts = []
    for i in range(n):
        s = i / (n - 1)
        p = origin + d * (length * s)
        p += side * wig * math.sin(s * 5.0 + phase) * s     # wiggle grows from 0 at the knot
        p.z = z_prof(s)
        pts.append(p)
    return pts


parts = [L.blob("knot", KNOT + Vector((0, 0, -0.04)), 0.36, scale=(1.4, 1.1, 0.7), subdiv=1, rng=rng,
                rough=0.14, t="wood")]

# snapped stem, pointing back-left, between the directions of the two middle branches (not in line with any)
stem_ang = math.radians(183)
stem = branch_path(KNOT, stem_ang, 1.0, lambda s: 0.38 + 0.04 * s, n=4, wig=0.0)
parts.append(L.tube("stem", stem, [0.38, 0.37, 0.36, 0.35], sides=7, rng=rng, noise_r=0.06, twist=0.25,
                    start="cap", end="splinter", splinter=0.7, t="wood", end_tag="splinter"))

# 4 branches: (angle deg from +X, length, start radius, height profile)
BRANCHES = [
    (-31, 3.9, 0.27, lambda s: 0.3 + 1.0 * s ** 1.5),                        # rises off the ground to its tip
    (-8, 4.1, 0.3, lambda s: 0.3 + 0.1 * math.sin(s * 3.5 + 1)),             # flat on the ground
    (15, 3.8, 0.28, lambda s: 0.3 + 0.06 * math.sin(s * 5)),                 # flat on the ground
    (37, 3.5, 0.26, lambda s: 0.3 + 0.08 * math.sin(s * 4.5)),               # flat on the ground
]
for i, (deg, ln, r0, zp) in enumerate(BRANCHES):
    pts = branch_path(KNOT, math.radians(deg), ln, zp, phase=i * 1.7)
    n = len(pts)
    radii = [max(r0 * (1 - 0.66 * k / (n - 1)), 0.07) for k in range(n)]
    # clamp heights so branches rest on the ground (radius above z = 0)
    for k in range(n):
        pts[k].z = max(pts[k].z, radii[k] * 0.8)
    parts.append(L.tube("branch%d" % i, pts, radii, sides=7, rng=rng, noise_r=0.07, twist=0.3,
                        start="cap", end="splinter", splinter=0.9,
                        t="crust_branch" if i == 1 else "wood", end_tag="splinter"))
    # outer branches get one twig on their outer side (a Y fork)
    if i in (0, 3):
        k0 = 5
        base = pts[k0]
        out_sign = -1 if i == 0 else 1
        tw_ang = math.radians(deg + out_sign * 38)
        tw = branch_path(base, tw_ang, 1.0, lambda s, z=base.z: z + 0.15 * s, n=4, wig=0.05)
        parts.append(L.tube("twig%d" % i, tw, [radii[k0] * 0.62, 0.1, 0.08, 0.06], sides=5, rng=rng,
                            noise_r=0.05, twist=0.2, start="cap", end="splinter", splinter=0.8, t="wood",
                            end_tag="splinter"))

ob = L.join(parts, NAME)
L.clip_ground(ob)
L.fit([ob], SIZE)


def colour(c, n, tg):
    if tg == "splinter":
        return SPLINTER
    if tg == "crust_branch":
        # dead-moss crust on the upper side of the middle stretch of this branch
        mid = L.smooth_noise(c, 2.2)
        along = c.x + SIZE[0] / 2
        if n.z > 0.05 and 1.6 < along < 3.6 and mid > -0.45:
            return CRUST
    return L.shade(GREY, 1.0 - 0.1 * max(0.0, -n.z))


L.paint(ob, colour, rng)
L.export([ob], OUT, "DEAD_BRANCHES")
