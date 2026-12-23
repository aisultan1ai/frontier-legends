"""Binding Roots for the Forest Guardian's Root Prison (Assets.Monsters.guardian_root).

4 x 5 x 4 studs (W x H x D), the monster's Look size. Six gnarled roots burst from a broken ground mound in a
ring and curl inward over the trapped player like closing fingers. Each root stays in its own 60-degree sector
and the tips stop short of each other, so nothing crosses. The middle is kept clear (radius 0.95 up to 4.2 studs)
so the player stays visible inside.

Run headless:
    blender --background --factory-startup --python tools/blender/guardian_root.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z after the import turn). The pivot is the bottom centre.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

OUT = L.out_path("guardian_root.glb")
SIZE = (4.0, 5.0, 4.0)
SEED = 47
NAME = "GuardianRoot"
CLEAR_R, CLEAR_H = 0.95, 4.2

ROOT = L.C(86, 60, 40)
ROOT_TIP = L.C(120, 128, 62)  # sickly green new growth at the tips
SOIL = L.C(70, 52, 36)
THORN = L.C(196, 178, 140)

rng = random.Random(SEED)
L.reset(SEED)
parts = []

NR = 6
for i in range(NR):
    a0 = i * math.tau / NR + rng.uniform(-0.12, 0.12)
    curl = rng.uniform(-0.22, 0.22)       # sideways drift, well inside the sector
    h = rng.uniform(4.3, 5.0)
    n = 14
    pts, rad = [], []
    for k in range(n):
        s = k / (n - 1)
        # radius: out at the base, bulging out mid-way, hooking back in at the top
        r = 1.6 - 0.1 * s + 0.15 * math.sin(s * math.pi) - 0.25 * max(0.0, s - 0.75) / 0.25
        a = a0 + curl * s
        z = -0.3 + (h + 0.3) * (s ** 0.9)
        pts.append(Vector((r * math.cos(a), r * math.sin(a), z)))
        rad.append(0.36 * (1 - s) ** 0.7 + 0.05 + (0.12 if s < 0.12 else 0.0))
    parts.append(L.tube("root%d" % i, pts, rad, sides=7, rng=rng, noise_r=0.03, twist=0.5, start="cap",
                        end="point", tip=2.0, t="root"))
    # a few thorns on the outside of each root
    fr = L.frames_along(pts)
    for k in (4, 7, 10):
        outward = Vector((math.cos(a0), math.sin(a0), 0.25)).normalized()
        base = pts[k] + outward * rad[k] * 0.8
        tip = base + outward * 0.28 + Vector((0, 0, 0.22))
        parts.append(L.tube("thorn%d_%d" % (i, k), [base, (base + tip) / 2, tip], [rad[k] * 0.3 + 0.03, 0.05, 0.02],
                            sides=5, rng=rng, start="cap", end="point", tip=1.0, t="thorn"))

# broken ground: lumps of soil ringed around the base, outside the clear middle
for j in range(10):
    a = j * math.tau / 10 + rng.uniform(-0.2, 0.2)
    r = rng.uniform(1.7, 1.85)
    parts.append(L.blob("soil%d" % j, (r * math.cos(a), r * math.sin(a), 0.0), rng.uniform(0.26, 0.34),
                        scale=(1.2, 1.2, 0.6), subdiv=1, rng=rng, rough=0.25, t="soil"))

ob = L.join(parts, NAME)
L.clip_ground(ob)
print("GUARDIAN_ROOT natural bbox", [round(v, 2) for v in (L.bbox([ob])[1] - L.bbox([ob])[0])])
L.fit([ob], SIZE)


def clearance(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    worst = 1e9
    for zi in range(43):
        z = 0.05 + CLEAR_H * zi / 42
        for ai in range(36):
            a = ai * math.tau / 36
            loc, _, _, _ = tree.ray_cast(Vector((0, 0, z)), Vector((math.cos(a), math.sin(a), 0)), 5.0)
            if loc is not None:
                worst = min(worst, Vector((loc.x, loc.y)).length)
    return worst


inner = clearance(ob)
print("GUARDIAN_ROOT nearest root to the centre below %.1f studs: %.2f" % (CLEAR_H, inner))
if inner < CLEAR_R:
    raise SystemExit("GUARDIAN_ROOT: the middle is blocked")


def colour(c, n, tg):
    if tg == "thorn":
        return THORN
    if tg == "soil":
        return L.shade(SOIL, 0.9 + 0.15 * max(0.0, n.z))
    t = min(1.0, max(0.0, (c.z - 3.0) / 2.0))
    return L.shade(L.mix(ROOT, ROOT_TIP, t), 1.0 - 0.12 * max(0.0, -n.z) + 0.05 * L.smooth_noise(c, 1.1))


L.paint(ob, colour, rng)
L.export([ob], OUT, "GUARDIAN_ROOT")
