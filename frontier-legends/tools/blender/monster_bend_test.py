"""Bend test: opens a monster's source .blend, poses its starter skeleton hard and renders it, to find torn or pinched joints.

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/monster_bend_test.py -- <file.blend> <out.png>

Not an animation: the poses are only extreme enough to show problems (arms raised for a slam, knees bent, jaw open).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

blend, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.open_mainfile(filepath=blend)
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
meshes = [o for o in bpy.data.objects if o.type == "MESH"]


def turn(bone, x=0.0, y=0.0, z=0.0):
    """Rotate a bone around the world axes through its head (degrees), children follow."""
    pb = rig.pose.bones.get(bone)
    if not pb:
        return
    bpy.context.view_layer.update()
    h = pb.matrix.translation.copy()
    R = Matrix.Rotation(math.radians(z), 4, "Z") @ Matrix.Rotation(math.radians(y), 4, "Y") @ Matrix.Rotation(math.radians(x), 4, "X")
    pb.matrix = Matrix.Translation(h) @ R @ Matrix.Translation(-h) @ pb.matrix


turn("Spine", x=8)
turn("Chest", x=10)
turn("Head", x=8, z=15)
turn("Jaw", x=-18)
turn("UpperArm.R", x=95)     # right arm raised for the slam
turn("LowerArm.R", x=35)
turn("Hand.R", x=-20)
turn("UpperArm.L", x=-25, y=8)
turn("LowerArm.L", x=55)
turn("Thigh.R", x=35)
turn("Shin.R", x=-55)
turn("Hock.R", x=35)
turn("Thigh.L", x=-22)
turn("Shin.L", x=-18)
for f in (1, 2, 3):
    turn("Claw%d.L" % f, x=30)
    turn("Finger%d.R" % f, x=40)
bpy.context.view_layer.update()

sc = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA"):
        bpy.data.objects.remove(o)
sc.render.engine = "BLENDER_EEVEE"
sc.eevee.taa_render_samples = 12
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.42, 0.55, 1)
l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
l.data.energy = 3
l.rotation_euler = [math.radians(a) for a in (-48, 28, 0)]
sc.collection.objects.link(l)
rig.hide_render = True
dg = bpy.context.evaluated_depsgraph_get()
pts = []
for o in meshes:
    e = o.evaluated_get(dg)
    pts += [e.matrix_world @ v.co for v in e.data.vertices]
mn, mx = Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)])
c, d = (mn + mx) / 2, max(mx - mn) * 2.3
sc.render.resolution_x = sc.render.resolution_y = 640
for tag, eye in (("a", (d * 0.62, d * 0.75, d * 0.15)), ("b", (-d * 0.8, d * 0.6, d * 0.1))):
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens = 60
    cam.location = c + Vector(eye)
    cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.filepath = out.replace(".png", "-%s.png" % tag)
    bpy.ops.render.render(write_still=True)
print("BEND", out)
