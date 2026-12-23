"""Bone scatter for FRONTIER: LEGENDS (Environment.NestBones), Iron Cave nest chamber.

5.0 x 0.9 x 4.0 studs (W x H x D). Old prey remains lying on a little silk: an animal skull (boar-like, with a
long snout and two eye sockets), four long bones and a few curved ribs, half wrapped in silk tatters.
Every bone lies on its own: no two bones cross (crossed bones read as an X / skull-and-crossbones).

Exported object: "Bones" (one mesh).

Run headless:
    blender --background --factory-startup --python tools/blender/nest_bones.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

OUT = L.out_path("nest_bones.glb")
SIZE = (5.0, 0.9, 4.0)
SEED = 41

BONE = L.C(214, 204, 178)
BONE_OLD = L.C(170, 158, 130)
SOCKET = L.C(70, 60, 50)
SILK = L.C(214, 212, 204)

rng = random.Random(SEED)
L.reset(SEED)
parts = []


def long_bone(name, a, b, r):
    a, b = Vector(a), Vector(b)
    pts = [a.lerp(b, s) for s in (i / 8 for i in range(9))]
    rad = [r * (1.0 + 0.9 * (abs(s - 0.5) * 2) ** 4) for s in (i / 8 for i in range(9))]
    parts.append(L.tube(name, pts, rad, sides=7, rng=rng, noise_r=0.04, t="bone"))
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1))).normalized()
    for end, sg in ((a, -1), (b, 1)):  # two knobs (condyles) at each end, side by side, not crossing
        for k in (-1, 1):
            parts.append(L.blob(name + "k", end + d * sg * r * 0.6 + side * k * r * 0.75, r * 1.05,
                                subdiv=1, rng=rng, rough=0.08, t="bone"))


def rib(name, centre, ang, span, r):
    c = Vector(centre)
    R = Matrix.Rotation(ang, 3, "Z")
    pts = [c + R @ Vector((math.cos(t) * span, math.sin(t) * span * 0.55, r + 0.25 * math.sin(t) * r * 3))
           for t in (math.radians(20 + 140 * i / 9) for i in range(10))]
    rad = [r * (1 - 0.55 * i / 9) for i in range(10)]
    parts.append(L.tube(name, pts, rad, sides=6, rng=rng, noise_r=0.05, end="point", squash=0.75, t="bone"))


# skull at the front-left, snout pointing to the front-right
sk = Vector((-1.2, 0.7, 0.0))
yaw = math.radians(-30)
Rz = Matrix.Rotation(yaw, 4, "Z")


def at(p):
    return sk + (Rz @ Vector(p).to_4d()).to_3d()


cran = L.blob("cranium", (0, 0, 0), 0.55, scale=(0.9, 1.0, 0.72), subdiv=2, rng=rng, rough=0.05, t="bone")
cran.data.transform(Matrix.Translation(at((0, 0, 0.42))) @ Rz)
parts.append(cran)
snout = L.tube("snout", [at((0, 0.3, 0.38)), at((0, 0.75, 0.3)), at((0, 1.2, 0.22))], [0.36, 0.27, 0.17],
               sides=8, rng=rng, squash=0.7, t="bone")
parts.append(snout)
skull = L.join([cran, snout], "skull")
for sx in (-1, 1):  # two eye sockets cut into the upper front of the cranium
    eye = L.blob("eye", at((sx * 0.3, 0.32, 0.6)), 0.15, subdiv=1, rng=rng, rough=0.05)
    L.cut(skull, eye, t="socket")
parts = [skull]

long_bone("femur", (0.2, 1.3, 0.12), (2.0, 0.6, 0.12), 0.11)
long_bone("shin", (-1.9, -0.6, 0.1), (-0.5, -1.45, 0.1), 0.09)
long_bone("arm", (0.6, -0.4, 0.1), (2.1, -1.2, 0.1), 0.09)
long_bone("small", (-0.1, -0.2, 0.08), (0.25, 0.75, 0.08), 0.07)
rib("rib1", (1.0, 1.7, 0.0), math.radians(10), 0.9, 0.06)
rib("rib2", (-0.8, -1.75, 0.0), math.radians(200), 0.8, 0.06)
rib("rib3", (2.0, 0.0, 0.0), math.radians(95), 0.6, 0.05)

# silk tatters under and on the remains
parts.append(L.blob("silk", (0, 0, 0.01), 2.4, scale=(1.0, 0.8, 0.03), subdiv=2, rng=rng, rough=0.12, t="silk"))
parts.append(L.blob("silk2", (1.4, 0.95, 0.13), 0.6, scale=(1.0, 0.6, 0.12), subdiv=1, rng=rng, rough=0.2,
                    t="silk"))

bones = L.join(parts, "Bones")
L.clip_ground(bones)
L.fit([bones], SIZE)


def colour(c, n, tg):
    if tg == "socket":
        return SOCKET
    if tg == "silk":
        return SILK
    return L.mix(BONE_OLD, BONE, 0.55 + 0.45 * n.z + 0.2 * L.smooth_noise(c, 2.5))


L.paint(bones, colour, rng, var=0.05)
L.export([bones], OUT, "NEST_BONES")
