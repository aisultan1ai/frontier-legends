"""Review renders of the Meadow Fields terrain (meadow_landscape.py data) with the real trees and props.

    blender --background --factory-startup --python tools/blender/meadow_render.py -- <data dir> <out dir> [view ...]

Roblox (x, y, z) -> Blender (x, -z, y): north (-Z) is Blender +y.
"""

import json
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
ONLY = set(argv[2:])
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PROPS = os.path.join(ROOT, "models/town/landscape/props")
MEADOW_PROPS = os.path.join(ROOT, "models/meadow/props")
os.makedirs(OUT, exist_ok=True)

h = np.load(os.path.join(SRC, "_h.npy")).astype(float)
wd = np.load(os.path.join(SRC, "_wd.npy")).astype(float)
mat = np.load(os.path.join(SRC, "_mat.npy"))
meta = json.load(open(os.path.join(SRC, "Meadow.json")))
MARK = json.load(open(os.path.join(ROOT, "concepts/25-town/portal-hub/v3-zones/meadow-phase1/meadow_phase1.json")))
N = h.shape[0]
HALF, CELL = 700.0, 4.0

PAL = {0: (92, 146, 58), 1: (122, 172, 76), 2: (146, 118, 82), 3: (208, 190, 146), 4: (104, 84, 62), 5: (128, 126, 122),
       6: (156, 152, 146), 7: (222, 186, 92)}


def rb(x, y, z):
    return Vector((x, -z, y))


def srgb_lin(c):
    return tuple(((v / 255.0 + 0.055) / 1.055) ** 2.4 if v / 255.0 > 0.04045 else v / 255.0 / 12.92 for v in c)


def vc_material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    a = nt.nodes.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    nt.links.new(a.outputs["Color"], bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value = 0.9
    return m


def terrain():
    bm = bmesh.new()
    vs = [[None] * N for _ in range(N)]
    for j in range(N):
        z = -HALF + (j + 0.5) * CELL
        for i in range(N):
            x = -HALF + (i + 0.5) * CELL
            vs[j][i] = bm.verts.new(rb(x, h[j, i], z))
    col = bm.loops.layers.color.new("Col")
    rng = np.random.default_rng(3)
    for j in range(N - 1):
        for i in range(N - 1):
            f = bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
            c = PAL[int(mat[j, i])]
            k = 1 + rng.uniform(-0.04, 0.04)
            lc = srgb_lin(tuple(min(255, v * k) for v in c)) + (1.0,)
            for lp in f.loops:
                lp[col] = lc
    me = bpy.data.meshes.new("terrain")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new("terrain", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(vc_material("terrain_m"))
    # water: a quad per wet cell at its surface
    bm = bmesh.new()
    for j in range(N):
        for i in range(N):
            if wd[j, i] > 0:
                x0, z0 = -HALF + i * CELL, -HALF + j * CELL
                y = h[j, i] + wd[j, i]
                q = [bm.verts.new(rb(x0 + dx, y, z0 + dz)) for dx, dz in ((0, 0), (CELL, 0), (CELL, CELL), (0, CELL))]
                bm.faces.new(q[::-1])
    me = bpy.data.meshes.new("water")
    bm.to_mesh(me)
    bm.free()
    wo = bpy.data.objects.new("water", me)
    bpy.context.scene.collection.objects.link(wo)
    m = bpy.data.materials.new("water_m")
    m.use_nodes = True
    bs = m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (*srgb_lin((70, 128, 170)), 1)
    bs.inputs["Roughness"].default_value = 0.08
    wo.data.materials.append(m)


def gy(x, z):
    i = min(N - 1, max(0, int((x + HALF) / CELL)))
    j = min(N - 1, max(0, int((z + HALF) / CELL)))
    return float(h[j, i])


_lib = {}


def glb(path):
    """Import a GLB once; later calls return linked copies (shared mesh)."""
    if path not in _lib:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        vm = vc_material("vc_" + os.path.basename(path))
        for o in new:
            if o.data.color_attributes and o.data.color_attributes[0].name != "Col":
                o.data.color_attributes[0].name = "Col"
            o.data.materials.clear()
            o.data.materials.append(vm)
        src = new[0] if len(new) == 1 else None
        if src is None:
            bpy.ops.object.select_all(action="DESELECT")
            for o in new:
                o.select_set(True)
            bpy.context.view_layer.objects.active = new[0]
            bpy.ops.object.join()
            src = bpy.context.view_layer.objects.active
        for o in list(bpy.data.objects):
            if o not in before and o != src:
                bpy.data.objects.remove(o, do_unlink=True)
        src.matrix_world = Matrix.Identity(4)
        bpy.context.view_layer.update()
        _lib[path] = src
        src.hide_render = True
        src.hide_viewport = True
    src = _lib[path]
    ob = bpy.data.objects.new(src.name + "_i", src.data)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def place(path, x, y, z, yaw=0.0, scale=1.0):
    if not os.path.exists(path):
        return None
    ob = glb(path)
    # GLB root is already Blender-oriented (pivot at origin, front +y); Roblox yaw rotates about up (+z), same sense
    ob.matrix_world = (Matrix.Translation(rb(x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
                       @ Matrix.Scale(scale, 4))
    return ob


def props():
    feats = meta["features"]
    for t in feats["trees"]:
        p = os.path.join(PROPS, t["kind"] + ".glb")
        if t["kind"] == "TreeTown":
            p = os.path.join(ROOT, "models/town/TreeTown.glb")
            if not os.path.exists(p):
                p = os.path.join(PROPS, "ForestOak.glb")
        place(p, t["x"], t["y"] - 0.3, t["z"], t["yaw"], t["scale"])
    for pl in feats["placements"]:
        for d in (MEADOW_PROPS, PROPS, os.path.join(ROOT, "models/town")):
            p = os.path.join(d, pl["model"] + ".glb")
            if os.path.exists(p):
                place(p, pl["pos"][0], pl["pos"][1], pl["pos"][2], pl["yaw"], pl.get("scale", 1.0))
                break
        else:
            print("MISSING", pl["model"])
    # markers: small pins (spawn rings as flat rings) so the review shows where play happens
    pin = bpy.data.materials.new("pin")
    pin.use_nodes = True
    pin.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.1, 0.1, 1)
    pin.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (0.9, 0.1, 0.1, 1)
    pin.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.6
    for s in MARK["spawns"]:
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=False, segments=40, radius=s["Radius"])
        me = bpy.data.meshes.new("ring")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("ring", me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = rb(s["pos"][0], s["pos"][1] + 0.4, s["pos"][2])
        mod = ob.modifiers.new("w", "WIREFRAME")
        mod.thickness = 0.8
        ob.data.materials.append(pin)


def world():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [
        e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (*srgb_lin((168, 200, 232)), 1)
    bg.inputs["Strength"].default_value = 0.9
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.6
    sun.color = srgb_lin((255, 244, 222))
    so = bpy.data.objects.new("sun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(50), math.radians(8), math.radians(150))
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    cam = bpy.data.cameras.new("cam")
    cam.lens = 22
    cam.clip_end = 5000
    co = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    return co


def shoot(co, name, eye, look):
    if ONLY and name not in ONLY:
        return
    eye = (eye[0], gy(eye[0], eye[2]) + eye[1], eye[2])      # eye[1] is height above the ground
    e = rb(*eye)
    lk = rb(*look)
    co.location = e
    co.rotation_euler = (lk - e).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = os.path.join(OUT, "meadow-%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("SHOT", name)


VIEWS = [
    ("arrival", (0, 7, 345), (0, 20, 150)),
    ("crossroads", (-20, 12, 300), (-40, -2, 60)),
    ("bowl", (40, 8, 150), (-80, -4, 20)),
    ("king", (-60, 12, -20), (-115, 0, -75)),
    ("farm", (140, 10, 230), (250, 8, 150)),
    ("gully", (20, 7, -100), (20, 10, -200)),
    ("west-scarp", (-120, 7, 60), (-240, 20, 80)),
    ("edge-S", (0, 7, 395), (0, 25, 700)),
    ("edge-E", (372, 7, 10), (700, 35, 0)),
    ("edge-W", (-235, 7, 30), (-700, 50, 30)),
    ("edge-N-knoll", (40, 7, -225), (40, 40, -700)),
    ("overview", (420, 260, 520), (-20, 0, 40)),
    ("bridge", (-150, 9, 200), (-170, 0, 170)),
    ("stones", (130, 9, 330), (110, 3, 300)),
    ("barn", (205, 9, 195), (250, 10, 150)),
]

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    terrain()
    props()
    co = world()
    for v in VIEWS:
        shoot(co, *v)
