"""Renders for the monsters: front, side, three-quarter, scale (next to a 5.2-stud figure) and a phone view from 30 studs.

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/monster_render.py -- <name> <glb> [views] [out_dir] [res]

views: comma list of front,side,back,34,scale,phone (default all), or "sheet" for a quick 4-view sheet.
Reads the finished GLB, so the pictures show exactly what the game would get. Front = Blender +Y.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import monster_lib as M  # noqa: E402


def setup():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 24
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = M.srgb(150, 168, 196)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.75

    def sun(name, rot, e, col, shadow=True):
        l = bpy.data.lights.new(name, "SUN")
        l.energy, l.color, l.angle, l.use_shadow = e, col, 0.05, shadow
        o = bpy.data.objects.new(name, l)
        o.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(o)
    # the key comes from the front right (front = +Y), a cool rim from behind
    sun("key", (-48, 28, 0), 3.0, (1.0, 0.92, 0.78))
    sun("rim", (60, -25, 0), 0.9, (0.65, 0.78, 1.0), False)
    bpy.ops.mesh.primitive_plane_add(size=400)
    g = bpy.context.active_object
    m = bpy.data.materials.new("ground")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = M.srgb(128, 134, 128)
    b.inputs["Roughness"].default_value = 1.0
    g.data.materials.append(m)
    return sc


def figure(x, y=0.0):
    """A plain 5.2-stud blocky avatar (Roblox proportions), facing +Y."""
    m = bpy.data.materials.new("figure")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = M.srgb(196, 176, 150)
    m2 = m.copy()
    m2.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = M.srgb(66, 84, 120)
    k = 5.2 / 5.0
    for loc, size, mat in (((0, 0, 3), (2, 1, 2), m2), ((-0.52, 0, 1), (0.96, 1, 2), m2), ((0.52, 0, 1), (0.96, 1, 2), m2),
                           ((-1.5, 0, 3), (0.96, 1, 2), m), ((1.5, 0, 3), (0.96, 1, 2), m), ((0, 0, 4.5), (1.2, 1.2, 1), m)):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x + loc[0] * k, y + loc[1] * k, loc[2] * k))
        o = bpy.context.active_object
        o.scale = [s * k for s in size]
        o.data.materials.append(mat)


def shoot(sc, path, eye, target, lens=None, fov=None, res=(1100, 1100)):
    c = bpy.data.cameras.new("c")
    if fov:
        c.sensor_fit = "VERTICAL"
        c.angle = math.radians(fov)
    else:
        c.lens = lens or 60
    o = bpy.data.objects.new("c", c)
    o.location = eye
    o.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)
    sc.camera = o
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("SHOT", path)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    name, glb = a[0], a[1]
    views = (a[2] if len(a) > 2 else "front,side,34,scale,phone").split(",")
    out = a[3] if len(a) > 3 else M.CONCEPTS
    r = int(a[4]) if len(a) > 4 else 1100
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    pts = [o.matrix_world @ v.co for o in obs for v in o.data.vertices]
    mn = Vector([min(p[i] for p in pts) for i in range(3)])
    mx = Vector([max(p[i] for p in pts) for i in range(3)])
    sc = setup()
    c = (mn + mx) / 2
    size = max(mx - mn)
    d = size * 2.35
    f = lambda v: os.path.join(out, "%s-%s.png" % (name, v))  # noqa: E731
    if "front" in views:
        shoot(sc, f("front"), c + Vector((0, d, size * 0.12)), c, res=(r, r))
    if "side" in views:
        shoot(sc, f("side"), c + Vector((d, 0, size * 0.12)), c, res=(r, r))
    if "back" in views:
        shoot(sc, f("back"), c + Vector((-d * 0.55, -d * 0.8, size * 0.5)), c, res=(r, r))
    if "34" in views:
        shoot(sc, f("three-quarter"), c + Vector((d * 0.62, d * 0.75, size * 0.42)), c, res=(r, r))
    if "head" in views:
        h = Vector((0, mx.y * 0.55, mn.z + (mx.z - mn.z) * 0.72))
        shoot(sc, f("head"), h + Vector((size * 0.35, size * 0.8, size * 0.1)), h, lens=60, res=(r, r))
    if "phone" in views:
        # a phone held sideways: Roblox's default 70 degree vertical field of view, camera 30 studs away
        # rendered at a real phone's 2532 x 1170 pixels and cropped to the middle: view it at 100 %
        sc.render.use_border = sc.render.use_crop_to_border = True
        sc.render.border_min_x, sc.render.border_max_x = 0.36, 0.64
        sc.render.border_min_y, sc.render.border_max_y = 0.30, 0.78
        shoot(sc, f("phone-30-studs"), Vector((9, 28.2, 7.0)), Vector((0, 0, 3.2)), fov=70, res=(2532, 1170))
        sc.render.use_border = False
    if "scale" in views:
        x = mn.x - 3.0
        figure(x)
        w = mx.x - (x - 2)
        cx = (mx.x + x - 2) / 2
        h = max(mx.z, 5.2)
        dd = max(w, h * 1.25) * 2.0
        shoot(sc, f("scale"), Vector((cx + dd * 0.25, dd, h * 0.75)), Vector((cx, 0, h * 0.48)), res=(int(r * 1.25), r))


main()
