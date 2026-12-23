"""Rune tablet for FRONTIER: LEGENDS (Environment.RuinRuneTablet), ruins approach (main quest 9 story dressing).

4.4 x 7.6 x 1.3 studs (W x H x D). A weathered standing stone slab in the style of RuinGateSlab and WardStone:
slightly tapered, leaning a little, with a broken, sloped top, chipped edges, moss and lichen low down.

Front face (Blender +Y) carvings, all shallow grooves and all geometric (rings, arcs, dots). No groove crosses
another and there are no straight strokes at all, so nothing can read as a cross or an X:
  * top:    a ring with a sunken dot in its centre and three small dots inside it (a triangle);
  * below:  a row of three cup-shaped arcs (opening upward);
  * then:   a row of five dots;
  * bottom: two nested arches (half rings, opening downward), with one dot under the inner arch.

Exported objects:
  * "Tablet" - the stone.
  * "Rune"   - a thin ring and the centre dot, sitting just under the surface in their grooves, so they can be
               made faint neon in Studio (like WardStone.Rune).

Run headless:
    blender --background --factory-startup --python tools/blender/ruin_rune_tablet.py -- <out.glb>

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

OUT = L.out_path("ruin_rune_tablet.glb")
SIZE = (4.4, 7.6, 1.3)
SEED = 51
NAME = "Tablet"

STONE = L.C(118, 116, 110)
STONE_DARK = L.C(92, 90, 86)
GROOVE = L.C(70, 68, 66)
MOSS = L.C(74, 98, 46)
LICHEN = L.C(150, 156, 112)
RUNE = L.C(140, 210, 226)

W0, D0, H0 = 4.0, 1.1, 7.4
FRONT = D0 / 2
DEPTH = 0.09

rng = random.Random(SEED)
L.reset(SEED)

# ------------------------------------------------------------------ slab: tapered and irregular, front face kept planar
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
for v in bm.verts:
    v.co = Vector((v.co.x * W0, v.co.y * D0, (v.co.z + 0.5) * H0))
bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=3, use_grid_fill=True)
for v in bm.verts:
    t = v.co.z / H0
    x = v.co.x * (1 - 0.12 * t)
    if abs(v.co.x) > W0 / 2 - 1e-3:
        x += rng.uniform(-0.07, 0.07)
    y = v.co.y
    if y < 0:
        y = y * (1 - 0.25 * t) + rng.uniform(-0.05, 0.05)
    z = v.co.z
    if t > 0.99:  # broken, sloped top: left shoulder higher, a notch near the right
        z = H0 - 0.45 * (v.co.x / W0 + 0.5) + rng.uniform(-0.08, 0.08)
    elif t > 0.01 and abs(v.co.x) > W0 / 2 - 1e-3:
        z += rng.uniform(-0.1, 0.1)
    v.co = Vector((x, y, z))
stone = L.obj_from_bm(bm, NAME, t="stone")
bev = stone.modifiers.new("bevel", "BEVEL")
bev.width = 0.12
bev.segments = 1
bev.limit_method = "ANGLE"
L.activate(stone)
bpy.ops.object.modifier_apply(modifier=bev.name)


def chip(loc, r):
    c = L.blob("chip", loc, r, scale=(rng.uniform(0.8, 1.3), rng.uniform(0.8, 1.4), rng.uniform(0.7, 1.1)),
               subdiv=1, rng=rng, rough=0.15)
    L.cut(stone, c, t="stone")


for x, z, r in ((1.55, 6.95, 0.5), (0.6, 7.05, 0.32), (-1.7, 7.2, 0.35), (-0.5, 7.3, 0.28)):
    chip((x, FRONT * rng.choice((-1, 1)) * 0.8, z), r)
for loc, r in (((2.0, 0.2, 4.6), 0.35), ((-2.0, -0.3, 2.4), 0.32), ((1.9, 0.5, 1.2), 0.3), ((-0.6, -0.6, 3.8), 0.3)):
    chip(loc, r)

# ------------------------------------------------------------------ carvings
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def groove_ring(cx, cz, r_in, r_out, segs=32):
    L.cut(stone, L.annulus("ring", r_in, r_out, Vector((cx, FRONT, cz)), X, Z, Y, -DEPTH, 0.5, segs=segs),
          t="groove")


def groove_dot(cx, cz, r, depth=DEPTH):
    poly = [(math.cos(2 * math.pi * k / 12) * r, math.sin(2 * math.pi * k / 12) * r) for k in range(12)]
    L.cut(stone, L.prism("dot", poly, Vector((cx, FRONT, cz)), X, Z, Y, -depth, 0.5), t="groove")


def groove_arc(cx, cz, r_in, r_out, a0, a1, n=14):
    """Part of a ring from angle a0 to a1 (degrees, 0 = +x, counter-clockwise), with rounded-off ends."""
    outer = [(math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r_out,
              math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r_out) for i in range(n + 1)]
    inner = [(math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r_in,
              math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r_in) for i in range(n, -1, -1)]
    L.cut(stone, L.prism("arc", outer + inner, Vector((cx, FRONT, cz)), X, Z, Y, -DEPTH, 0.5), t="groove")


RING_Z, RING_IN, RING_OUT = 5.45, 0.78, 0.98
groove_ring(0.0, RING_Z, RING_IN, RING_OUT, segs=40)
groove_dot(0.0, RING_Z, 0.2)
for k in range(3):
    a = math.radians(90 + 120 * k)
    groove_dot(math.cos(a) * 0.5, RING_Z + math.sin(a) * 0.5, 0.09)

for cx in (-1.05, 0.0, 1.05):  # three cups
    groove_arc(cx, 4.05, 0.3, 0.42, 200, 340)
for k in range(5):  # five dots
    groove_dot(-1.2 + 0.6 * k, 3.25, 0.1)
groove_arc(0.0, 1.55, 0.95, 1.1, 15, 165, n=20)   # outer arch
groove_arc(0.0, 1.55, 0.55, 0.7, 20, 160, n=16)   # inner arch
groove_dot(0.0, 1.62, 0.12)

# ------------------------------------------------------------------ glowing rune: ring + centre dot, just under the surface
rune_ring = L.annulus("Rune", RING_IN + 0.02, RING_OUT - 0.02, Vector((0, FRONT, RING_Z)), X, Z, Y,
                      -DEPTH + 0.01, -0.03, segs=40, t="rune")
dot = [(math.cos(2 * math.pi * k / 12) * 0.17, math.sin(2 * math.pi * k / 12) * 0.17) for k in range(12)]
rune_dot = L.prism("RuneDot", dot, Vector((0, FRONT, RING_Z)), X, Z, Y, -DEPTH + 0.01, -0.03, t="rune")
rune = L.join([rune_ring, rune_dot], "Rune")

# ------------------------------------------------------------------ lean, plant in the ground, size
lean = Matrix.Rotation(math.radians(-3.0), 4, "Y") @ Matrix.Rotation(math.radians(-2.0), 4, "X")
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
    if n.y > 0.85:  # the big carved front faces stay clean stone (patches there would show as hard blocks)
        return L.shade(L.mix(STONE_DARK, STONE, 0.6 + 0.4 * max(0.0, min(1.0, c.z / 3.0))), 1.0)
    moss_line = 0.45 + 0.3 * L.smooth_noise(c, 1.5)
    if c.z < moss_line and n.z > -0.5:
        return MOSS
    if c.z < moss_line + 0.35 and L.smooth_noise(c * 3.0) > 0.3:
        return L.mix(STONE, MOSS, 0.55)
    if L.smooth_noise(c * 2.2 + Vector((5, 5, 5))) > 0.42:
        return L.mix(STONE, LICHEN, 0.45)
    base = L.mix(STONE_DARK, STONE, 0.5 + 0.5 * max(0.0, min(1.0, c.z / 3.0)))
    return L.shade(base, 1.0 + 0.06 * n.z)


L.paint(stone, colour, rng, var=0.05)
L.paint(rune, colour, rng, var=0.0)
L.export([stone, rune], OUT, "RUIN_RUNE_TABLET")
