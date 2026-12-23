"""Re-import forest prop GLBs, print their size / tri count / objects, render previews and a contact sheet.

    blender --background --factory-startup --python tools/blender/_forest_verify.py -- \
        <sheet.png> <preview_dir> [--top] <a.glb> <b.glb> ...

Workbench render, 3/4 view from the front-right (+X +Y), light background. --top also renders a top-down view
per prop (used to check that roots and branches fan out and never cross). The sheet is assembled with numpy
inside Blender, so Pillow is not needed.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
sheet_path, preview_dir = args[0], args[1]
top = "--top" in args
glbs = [a for a in args[2:] if a.endswith(".glb")]
os.makedirs(preview_dir, exist_ok=True)
RES = 512
BG = (0.86, 0.87, 0.84)


def scene_setup():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = False
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.studio_light = os.environ.get("FOREST_LIGHT", "outdoor.sl")
    sh.use_world_space_lighting = True
    sh.studiolight_rotate_z = math.radians(float(os.environ.get("FOREST_ROT", "180")))
    sh.color_type = "VERTEX"
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.object_outline_color = (0.15, 0.15, 0.15)
    sc.display.light_direction = (0.4, 0.5, 0.75)
    w = bpy.data.worlds.new("bg")
    w.color = BG
    sc.world = w
    sc.view_settings.view_transform = "Standard"


def coloured_mesh_object(name, me, rgb):
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in a.data:
        d.color = (*rgb, 1)
    me.color_attributes.active_color = a
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def render(objs, mn, mx, label, path, view):
    sc = bpy.context.scene
    ctr = (mn + mx) / 2
    if view == "34":
        d = Vector((0.62, 0.95, 0.62)).normalized()
    else:
        d = Vector((0.0, 0.001, 1.0)).normalized()
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    dist = (mx - mn).length * 3 + 10
    cam.location = ctr + d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    corners = [Vector((x, y, z)) for x in (mn.x, mx.x) for y in (mn.y, mx.y) for z in (mn.z, mx.z)]
    cs = [inv @ c for c in corners]
    w = max(c.x for c in cs) - min(c.x for c in cs)
    h = max(c.y for c in cs) - min(c.y for c in cs)
    scale = max(w, h) * 1.22
    cam_data.ortho_scale = scale
    cam_data.shift_y = 0.04
    cam_data.clip_end = dist * 3
    sc.camera = cam
    # ground plane (preview only)
    bpy.ops.mesh.primitive_plane_add(size=(mx - mn).length * 6, location=(ctr.x, ctr.y, -0.001))
    ground = bpy.context.active_object
    me = ground.data
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for dd in a.data:
        dd.color = (0.78, 0.80, 0.74, 1)
    me.color_attributes.active_color = a
    # label at the bottom of the frame, parented to the camera
    cu = bpy.data.curves.new("lbl", "FONT")
    cu.body = label
    cu.size = scale * 0.042
    cu.align_x = "LEFT"
    tob = bpy.data.objects.new("lbl", cu)
    sc.collection.objects.link(tob)
    tob.parent = cam
    tob.location = (-scale * 0.47, -scale * 0.47 + scale * 0.04, -1.0)
    bpy.context.view_layer.update()
    tme = bpy.data.meshes.new_from_object(tob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    lbl = coloured_mesh_object("lblmesh", tme, (0.05, 0.05, 0.05))
    lbl.matrix_world = tob.matrix_world.copy()
    bpy.data.objects.remove(tob, do_unlink=True)
    # pass 1: the prop (label hidden, so it cannot cast a shadow into the frame)
    lbl.hide_render = True
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    # pass 2: the label alone on a transparent film, then laid over pass 1
    lbl.hide_render = False
    hidden = [o for o in sc.objects if o not in (lbl, cam)]
    for o in hidden:
        o.hide_render = True
    sc.render.film_transparent = True
    lbl_path = path[:-4] + "_lbl.png"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = lbl_path
    bpy.ops.render.render(write_still=True)
    sc.render.film_transparent = False
    sc.render.image_settings.color_mode = "RGB"
    for o in hidden:
        o.hide_render = False
    base_img, lbl_img = bpy.data.images.load(path), bpy.data.images.load(lbl_path)
    a = np.empty(RES * RES * 4, dtype=np.float32)
    b = np.empty(RES * RES * 4, dtype=np.float32)
    base_img.pixels.foreach_get(a)
    lbl_img.pixels.foreach_get(b)
    a, b = a.reshape(-1, 4), b.reshape(-1, 4)
    al = b[:, 3:4]
    a[:, :3] = a[:, :3] * (1 - al) + b[:, :3] * al
    a[:, 3] = 1.0
    base_img.pixels.foreach_set(a.ravel())
    base_img.filepath_raw = path
    base_img.file_format = "PNG"
    base_img.save()
    os.remove(lbl_path)
    for o in (cam, ground, lbl):
        bpy.data.objects.remove(o, do_unlink=True)


previews = []
for g in glbs:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene_setup()
    bpy.ops.import_scene.gltf(filepath=g)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    d = mx - mn
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    names = ",".join(sorted(o.name for o in objs))
    hascol = all(len(o.data.color_attributes) > 0 for o in objs)
    print("VERIFY %s dims(WxHxD)=%.2f x %.2f x %.2f tris=%d minz=%.3f centre=(%.3f,%.3f) objects=[%s] vcol=%s" % (
        os.path.basename(g), d.x, d.z, d.y, tris, mn.z, cx, cy, names, hascol))
    for o in objs:
        if o.data.color_attributes:
            o.data.color_attributes.active_color = o.data.color_attributes[0]
    base = os.path.splitext(os.path.basename(g))[0]
    label = "%s  %.1fx%.1fx%.1f  %d tris" % (base, d.x, d.z, d.y, tris)
    p = os.path.join(preview_dir, base + ".png")
    render(objs, mn, mx, label, p, "34")
    previews.append(p)
    if top:
        render(objs, mn, mx, base + " top", os.path.join(preview_dir, base + "_top.png"), "top")

# contact sheet
cols = 3
rows = math.ceil(len(previews) / cols)
pad = 8
W = cols * RES + (cols + 1) * pad
H = rows * RES + (rows + 1) * pad
sheet = np.ones((H, W, 4), dtype=np.float32)
sheet[..., :3] = 0.97
for i, p in enumerate(previews):
    img = bpy.data.images.load(p)
    px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(img.size[1], img.size[0], 4)
    r, c = divmod(i, cols)
    y0 = H - pad - (r + 1) * RES - r * pad  # image rows go bottom-up
    x0 = pad + c * (RES + pad)
    sheet[y0:y0 + RES, x0:x0 + RES] = px
out = bpy.data.images.new("sheet", W, H, alpha=True, float_buffer=False)
out.pixels.foreach_set(sheet.ravel())
out.filepath_raw = sheet_path
out.file_format = "PNG"
os.makedirs(os.path.dirname(sheet_path), exist_ok=True)
out.save()
print("SHEET", sheet_path)
