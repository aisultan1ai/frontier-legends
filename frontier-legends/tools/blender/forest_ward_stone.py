"""Ward stone for FRONTIER: LEGENDS (Environment.WardStone).

2.2 x 5.4 x 1.3 studs (W x H x D). A weathered standing stone, tapering upward, leaning a little sideways and back,
with a sloped, chipped top edge and a hint of moss around the base.

Front face (Blender +Y) carvings, all cut as shallow grooves:
  * a ring groove;
  * inside the ring, a leaf: a sunken pointed oval with a central vein groove that stops short of both tips, so it
    touches nothing (no side veins, nothing crossing);
  * three small chevrons (V shapes, each cut as one V outline so the strokes never overshoot into an X) running
    down the left edge below the ring.

Exported objects:
  * "WardStone" - the stone.
  * "Rune"      - a thin ring sitting in the ring groove (just under the surface), so it can be made faint neon.

Run headless:
    blender --background --factory-startup --python tools/blender/forest_ward_stone.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

OUT = L.out_path("ward_stone.glb")
SIZE = (2.2, 5.4, 1.3)
SEED = 4
NAME = "WardStone"

STONE = L.C(120, 118, 110)
GROOVE = L.C(84, 82, 77)
MOSS = L.C(78, 104, 48)
RUNE = L.C(120, 215, 170)

W0, D0, H0 = 1.9, 1.1, 5.2
FRONT = D0 / 2
RING_Z, RING_IN, RING_OUT, RING_DEPTH = 3.3, 0.47, 0.62, 0.09

rng = random.Random(SEED)
L.reset(SEED)

# ------------------------------------------------------------------ block: tapered, irregular, front face kept planar
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
for v in bm.verts:
    v.co = Vector((v.co.x * W0, v.co.y * D0, (v.co.z + 0.5) * H0))
vert_edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) > 1e-3]
bmesh.ops.subdivide_edges(bm, edges=vert_edges, cuts=3, use_grid_fill=True)
for v in bm.verts:
    t = v.co.z / H0
    sx = 1 if v.co.x > 0 else -1
    x = v.co.x * (1 - 0.17 * t) + (sx * rng.uniform(-0.05, 0.06) if 0.0 < t else 0.0)
    y = v.co.y
    if y < 0:
        y = y * (1 - 0.3 * t) + rng.uniform(-0.04, 0.04)
    z = v.co.z
    if t > 0.99:  # sloped, uneven top: right shoulder higher than the left
        z = H0 - 0.32 * (0.5 - v.co.x / W0) + rng.uniform(-0.06, 0.06) - (0.08 if y < 0 else 0.0)
    elif t > 0.01:
        z += rng.uniform(-0.12, 0.12)
    v.co = Vector((x, y, z))
stone = L.obj_from_bm(bm, NAME, t="stone")
bev = stone.modifiers.new("bevel", "BEVEL")
bev.width = 0.11
bev.segments = 1
bev.limit_method = "NONE"
L.activate(stone)
bpy.ops.object.modifier_apply(modifier=bev.name)


# ------------------------------------------------------------------ chips (top edge, right edge, back) - away from the carvings
def chip(loc, r):
    c = L.blob("chip", loc, r, scale=(rng.uniform(0.8, 1.3), rng.uniform(0.8, 1.4), rng.uniform(0.7, 1.1)),
               subdiv=1, rng=rng, rough=0.15)
    c.data.transform(Matrix.Translation(loc) @ Matrix.Rotation(rng.uniform(0, 3), 4, "Z") @
                     Matrix.Translation(-Vector(loc)))
    L.cut(stone, c, t="stone")


for x, z, r in ((-0.85, 4.95, 0.42), (0.82, 5.3, 0.36), (-0.2, 5.15, 0.3), (0.35, 5.25, 0.28)):
    chip((x, FRONT * rng.choice((-1, 1)) * 0.9, z), r)
chip((0.9, 0.0, 2.0), 0.3)
chip((0.95, -0.4, 3.6), 0.28)
chip((-0.3, -0.62, 1.2), 0.3)

# ------------------------------------------------------------------ carvings on the front face
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
ring_o = Vector((0.0, FRONT, RING_Z))
L.cut(stone, L.annulus("ring", RING_IN, RING_OUT, ring_o, X, Z, Y, -RING_DEPTH, 0.4, segs=32), t="groove")

LEAF_ROT = math.radians(14)


def rot(p, a=LEAF_ROT):
    return (p[0] * math.cos(a) - p[1] * math.sin(a), p[0] * math.sin(a) + p[1] * math.cos(a))


LEAF_HALF_L, LEAF_HALF_W = 0.29, 0.15
LEAF_C = (0.0, 0.04)  # leaf sits a little above the ring centre so its stalk fits below it
leaf = []
for i in range(9):                       # right edge, bottom tip -> top tip (ovate: widest below the middle)
    s = -1 + 2 * i / 8
    leaf.append((LEAF_HALF_W * (1 - s * s) * (1 - 0.3 * s), LEAF_HALF_L * s))
for i in range(7, 0, -1):                # left edge, back down
    s = -1 + 2 * i / 8
    leaf.append((-LEAF_HALF_W * (1 - s * s) * (1 - 0.3 * s), LEAF_HALF_L * s))


def place(poly):
    return [(x + LEAF_C[0], y + LEAF_C[1]) for x, y in (rot(p) for p in poly)]


L.cut(stone, L.prism("leaf", place(leaf), ring_o, X, Z, Y, -0.05, 0.4), t="groove")
# central vein: stops short of both tips, so it touches neither the leaf outline nor anything else
vein = [(-0.016, -0.17), (0.016, -0.17), (0.012, 0.19), (-0.012, 0.19)]
L.cut(stone, L.prism("vein", place(vein), ring_o, X, Z, Y, -0.1, 0.4), t="groove")
# short stalk continuing from the bottom tip, ending well before the ring
stalk = [(-0.018, -LEAF_HALF_L + 0.02), (0.018, -LEAF_HALF_L + 0.02), (0.012, -0.41), (-0.012, -0.41)]
L.cut(stone, L.prism("stalk", place(stalk), ring_o, X, Z, Y, -0.05, 0.4), t="groove")

chev = [(0.0, -0.05), (0.21, 0.15), (0.155, 0.2), (0.0, 0.055), (-0.155, 0.2), (-0.21, 0.15)]
for z in (2.3, 1.84, 1.38):
    L.cut(stone, L.prism("chevron", chev, Vector((-0.5, FRONT, z)), X, Z, Y, -0.07, 0.4), t="groove")

# ------------------------------------------------------------------ rune ring (separate object, sits in the groove)
rune = L.annulus("Rune", RING_IN + 0.015, RING_OUT - 0.015, ring_o, X, Z, Y, -RING_DEPTH + 0.008, -0.025,
                 segs=32, t="rune")

# ------------------------------------------------------------------ lean, plant in the ground, size
lean = Matrix.Rotation(math.radians(4.5), 4, "Y") @ Matrix.Rotation(math.radians(-2.5), 4, "X")
for o in (stone, rune):
    o.data.transform(lean)
    o.data.update()
L.clip_ground(stone)
L.fit([stone, rune], SIZE)


def colour(c, n, tg):
    if tg == "rune":
        return RUNE
    if tg == "groove":
        return GROOVE
    moss_line = 0.45 + 0.35 * L.smooth_noise(c, 1.8)
    if c.z < moss_line and n.z > -0.5:
        return MOSS
    if c.z < moss_line + 0.18 and L.smooth_noise(c * 3.0) > 0.25:
        return L.mix(STONE, MOSS, 0.55)
    return L.shade(STONE, 1.0 + 0.06 * n.z)


L.paint(stone, colour, rng, var=0.05)
L.paint(rune, colour, rng, var=0.0)
L.export([stone, rune], OUT, "WARD_STONE")
