"""Guardian Sprout for the Forest Guardian fight (Assets.Monsters.guardian_sprout).

2.5 x 4 x 2.5 studs (W x H x D), the monster's Look size. A small walking sapling: a stubby gnarled trunk on
three root feet, two short branch arms reaching forward, a lumpy leaf crown, and two glowing green eyes in a
dark hollow on the front. Branches and roots fan out from the trunk and never cross.

Run headless:
    blender --background --factory-startup --python tools/blender/guardian_sprout.py -- <out.glb>

Axes: Blender Z is up, the front (face) is Blender +Y (Roblox -Z after the import turn). Pivot: bottom centre.
The eyes are a separate object, "Eyes", so they can be made Neon in Studio.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Vector  # noqa: E402

OUT = L.out_path("guardian_sprout.glb")
SIZE = (2.5, 4.0, 2.5)
SEED = 53

BARK = L.C(92, 68, 44)
BARK_DARK = L.C(58, 42, 30)
LEAF = L.C(104, 150, 58)
LEAF_LIGHT = L.C(150, 190, 80)
EYE = L.C(150, 255, 140)

rng = random.Random(SEED)
L.reset(SEED)
body = []

# trunk: stubby, slightly hunched forward
trunk_pts = [Vector((0, 0.0, 0.5)), Vector((0, 0.05, 1.2)), Vector((0, 0.12, 1.9)), Vector((0, 0.1, 2.5)),
             Vector((0, 0.02, 2.9))]
body.append(L.tube("trunk", trunk_pts, [0.62, 0.58, 0.55, 0.5, 0.42], sides=9, rng=rng, noise_r=0.04, twist=0.3,
                   start="cap", end="cap", t="bark"))

# three root feet fanning out (front-left, front-right, back)
for k, ang in enumerate((60, 120, 270)):
    a = math.radians(ang)
    d = Vector((math.cos(a), math.sin(a), 0))
    p0 = Vector((0, 0, 0.75)) + d * 0.3
    p1 = d * 0.75 + Vector((0, 0, 0.3))
    p2 = d * 1.05 + Vector((0, 0, 0.02))
    body.append(L.tube("foot%d" % k, L.bezier(p0, p1, p2, 6), [0.36, 0.32, 0.27, 0.22, 0.16, 0.1], sides=6,
                       rng=rng, noise_r=0.04, twist=0.1, squash=0.75, start="cap", end="point", t="bark"))

# two branch arms reaching forward and out, each with one small twig pointing up
for side in (-1, 1):
    p0 = Vector((side * 0.35, 0.15, 2.2))
    p1 = Vector((side * 0.95, 0.45, 2.1))
    p2 = Vector((side * 1.15, 0.95, 1.65))
    arm = L.bezier(p0, p1, p2, 7)
    body.append(L.tube("arm%d" % side, arm, [0.2, 0.18, 0.16, 0.14, 0.12, 0.1, 0.07], sides=6, rng=rng,
                       noise_r=0.03, twist=0.1, start="cap", end="point", t="bark"))
    tw0 = arm[3]
    body.append(L.tube("twig%d" % side, [tw0, tw0 + Vector((side * 0.1, 0.0, 0.3)), tw0 + Vector((side * 0.15, -0.05, 0.55))],
                       [0.08, 0.06, 0.03], sides=5, rng=rng, start="cap", end="point", t="bark"))

# leaf crown: lumpy blobs over the top
for k in range(7):
    a = k * math.tau / 6
    if k == 6:
        loc = (0, 0, 3.55)
        r = 0.62
    else:
        loc = (0.5 * math.cos(a), 0.5 * math.sin(a) - 0.05, 3.15 + 0.1 * rng.random())
        r = rng.uniform(0.42, 0.52)
    body.append(L.blob("leaf%d" % k, loc, r, scale=(1, 1, 0.85), subdiv=1, rng=rng, rough=0.18, t="leaf"))

# a dark hollow on the face for the eyes to sit in
body.append(L.blob("hollow", (0, 0.42, 2.35), 0.3, scale=(1.4, 0.5, 0.8), subdiv=1, rng=rng, rough=0.05,
                   t="hollow"))

ob = L.join(body, "GuardianSprout")

eyes = L.join([L.blob("eyeL", (-0.17, 0.6, 2.38), 0.09, subdiv=1, rng=rng, rough=0.0, t="eye"),
               L.blob("eyeR", (0.17, 0.6, 2.38), 0.09, subdiv=1, rng=rng, rough=0.0, t="eye")], "Eyes")

L.clip_ground(ob)
print("GUARDIAN_SPROUT natural bbox", [round(v, 2) for v in (L.bbox([ob, eyes])[1] - L.bbox([ob, eyes])[0])])
L.fit([ob, eyes], SIZE)


def colour(c, n, tg):
    if tg == "eye":
        return EYE
    if tg == "hollow":
        return BARK_DARK
    if tg == "leaf":
        return L.shade(L.mix(LEAF, LEAF_LIGHT, 0.5 + 0.5 * L.smooth_noise(c, 1.4)), 0.9 + 0.15 * max(0.0, n.z))
    return L.shade(BARK, 1.0 - 0.12 * max(0.0, -n.z) + 0.05 * L.smooth_noise(c, 1.2))


L.paint(ob, colour, rng)
L.paint(eyes, colour, rng, var=0.0)
L.export([ob, eyes], OUT, "GUARDIAN_SPROUT")
