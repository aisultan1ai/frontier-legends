"""Ruin gate slab for FRONTIER: LEGENDS (Environment.RuinGateSlab).

Carved stone slab, 16 wide x 14.6 tall x 1.5 deep (studs = Blender units). It has vertical grooves on both faces,
a round recess on the front where G's bronze rune ring sits, and chipped edges and corners. There are no
horizontal lines (a grid would read as crosses).

Run headless:
    blender --background --factory-startup --python tools/blender/ruin_gate_slab.py -- <out.glb>

Axes: Blender Z is up. The front (ring side) is Blender +Y, which glTF/Roblox turns into -Z, the asset front.
The pivot is the bottom centre (Blender origin at z = 0).
"""

import math
import random
import sys

import bpy

W, H, D = 16.0, 14.6, 1.5
GROOVE_W, GROOVE_DEPTH, GROOVE_H = 0.36, 0.3, 13.4
RING_RECESS_R, RING_RECESS_DEPTH = 3.9, 0.16
RING_CENTRE_Z = 7.3
SEED = 7

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "ruin_gate_slab.glb"
random.seed(SEED)

bpy.ops.wm.read_factory_settings(use_empty=True)


def box(name, size, loc):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return o


def cut(target, cutter):
    mod = target.modifiers.new("cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


slab = box("RuinGateSlab", (W, D, H), (0, 0, H / 2))

# Soft worn edges first, so the chips below bite into rounded stone.
bev = slab.modifiers.new("bevel", "BEVEL")
bev.width = 0.22
bev.segments = 2
bpy.context.view_layer.objects.active = slab
bpy.ops.object.modifier_apply(modifier=bev.name)

# Vertical grooves on both faces, 1 stud apart, as in the placeholder and the reference.
for i in range(-7, 8):
    for side in (1, -1):
        y = side * (D / 2 - GROOVE_DEPTH / 2 + 0.01)
        cut(slab, box("g", (GROOVE_W, GROOVE_DEPTH + 0.02, GROOVE_H), (i * 1.0, y, H / 2)))

# Round recess on the front (+Y) for the bronze ring.
bpy.ops.mesh.primitive_cylinder_add(
    vertices=48, radius=RING_RECESS_R, depth=RING_RECESS_DEPTH * 2,
    location=(0, D / 2, RING_CENTRE_Z), rotation=(math.pi / 2, 0, 0),
)
cut(slab, bpy.context.active_object)

# Chips: irregular bites out of the four corners and along the edges.
def chip(x, z, r):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=(x, random.uniform(-0.3, 0.3), z))
    c = bpy.context.active_object
    c.rotation_euler = (random.random() * 3, random.random() * 3, random.random() * 3)
    c.scale = (random.uniform(0.7, 1.3), random.uniform(1.4, 2.0), random.uniform(0.7, 1.3))
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    cut(slab, c)


for cx, cz in ((-W / 2, H), (W / 2, H), (-W / 2, 0.0), (W / 2, 0.0)):
    chip(cx, cz, random.uniform(0.9, 1.3))
for _ in range(7):  # top edge
    chip(random.uniform(-W / 2 + 1, W / 2 - 1), H + 0.1, random.uniform(0.45, 0.8))
for side in (-1, 1):  # left and right edges
    for _ in range(4):
        chip(side * (W / 2 + 0.1), random.uniform(1.5, H - 1.5), random.uniform(0.45, 0.75))

bpy.ops.object.select_all(action="DESELECT")
slab.select_set(True)
bpy.context.view_layer.objects.active = slab
tri = slab.modifiers.new("tri", "TRIANGULATE")
bpy.ops.object.modifier_apply(modifier=tri.name)
bpy.ops.object.shade_flat()

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True)
print("RUIN_GATE_SLAB tris=%d dims=%.2f,%.2f,%.2f -> %s" % (
    len(slab.data.polygons), slab.dimensions.x, slab.dimensions.y, slab.dimensions.z, out))
