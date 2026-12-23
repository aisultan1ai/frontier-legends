"""Export kit v3 pieces as GLB for Roblox (import test first, then the whole kit).

One GLB per kit piece, each part its own mesh node (Trunk / Crown / CrownInner, Rock / Turf ...), all sharing the
piece's pivot (bottom centre / trunk base) at the origin. Export materials are plain Principled BSDF so the glTF
exporter writes them cleanly:
  * leaf / needle cards: atlas -> baseColor + alpha (alphaMode MASK); set SurfaceAppearance.AlphaMode =
    Transparency in Studio, MeshPart.Transparency 0; tint via SurfaceAppearance.Color
  * bark / rock: texture -> baseColor (rock also carries COLOR_0 vertex AO)
  * vc parts (inner volumes, turf, birch bark): white material + COLOR_0
Custom split normals are exported (export_normals) -- the point of the test is whether Roblox keeps them.

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/nature_export_v3.py -- \
        <outdir> Piece [Piece ...]
Writes <outdir>/<Piece>.glb and <outdir>/manifest.json (parts, tris, size in Roblox axes, pivot).
"""

import json
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import nature_v3 as V  # noqa: E402

PIECES = {}          # filled in main() from nature_slice_v3.BUILD (same builders and seeds as the slice renders)
IMAGES = {}


def image_for(key):
    if key not in IMAGES:
        IMAGES[key] = {"leaf_oak": V.leaf_atlas, "leaf_birch": V.leaf_atlas, "needle": V.needle_atlas,
                       "bark": V.bark_texture, "rock": V.rock_texture, "water": V.water_texture,
                       "foam": V.foam_atlas, "mist": V.foam_atlas}[key]()
    return IMAGES[key]


def export_material(key):
    name = "x_" + key
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.9
    if key != "vc":
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = image_for(key)
        nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
        if key in ("water", "foam", "mist"):                 # soft alpha (blended sheets, foam, spray)
            nt.links.new(tx.outputs["Alpha"], bsdf.inputs["Alpha"])
            try:
                m.surface_render_method = "BLENDED"
            except AttributeError:
                m.blend_method = "BLEND"
        if key in ("leaf_oak", "leaf_birch", "needle"):
            gt = nt.nodes.new("ShaderNodeMath")        # Greater Than 0.5 -> exporter writes alphaMode MASK
            gt.operation = "GREATER_THAN"
            gt.inputs[1].default_value = 0.5
            nt.links.new(tx.outputs["Alpha"], gt.inputs[0])
            nt.links.new(gt.outputs[0], bsdf.inputs["Alpha"])
            try:
                m.surface_render_method = "DITHERED"
            except AttributeError:
                m.blend_method = "CLIP"
    return m


def short(part_name):
    """OakL_Trunk -> Trunk; a single-part piece (FlowersDaisy, BoulderA) keeps its own name."""
    return part_name.split("_", 1)[1] if "_" in part_name else part_name


def export_piece(name, out_dir):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):                      # free the names (Crown, Trunk ...) for this piece
        if me.users == 0:
            bpy.data.meshes.remove(me)
    parts = PIECES[name]()
    objs, info = [], []
    for pname, ob, key in parts:
        ob.name = short(pname)
        old = bpy.data.meshes.get(ob.name)
        if old is not None and old != ob.data:            # a builder's helper mesh may still hold the name
            old.name = ob.name + "_src"
        ob.data.name = ob.name                            # Roblox names the MeshPart after the mesh data
        ob.data.materials.clear()
        if key in ("leaf_oak", "leaf_birch", "needle"):   # texture-only parts: no COLOR_0 to multiply in
            for ca in list(ob.data.color_attributes):
                ob.data.color_attributes.remove(ca)
        ob.data.materials.append(export_material(key))
        if ob.name not in bpy.context.scene.collection.objects:
            try:
                bpy.context.scene.collection.objects.link(ob)
            except RuntimeError:
                pass
        ob.location = (0, 0, 0)
        objs.append(ob)
        bb = [ob.matrix_world @ V.Vector(c) for c in ob.bound_box]
        mn = V.Vector((min(p.x for p in bb), min(p.y for p in bb), min(p.z for p in bb)))
        mx = V.Vector((max(p.x for p in bb), max(p.y for p in bb), max(p.z for p in bb)))
        dg = bpy.context.evaluated_depsgraph_get()
        me = ob.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        tris = len(me.loop_triangles)
        ob.evaluated_get(dg).to_mesh_clear()
        # Roblox axes: X = x, Y = z, Z = -y; size (X, Y, Z)
        info.append({"part": ob.name, "material": key, "tris": tris,
                     "size": [round(mx.x - mn.x, 2), round(mx.z - mn.z, 2), round(mx.y - mn.y, 2)],
                     "min": [round(mn.x, 2), round(mn.z, 2), round(-mx.y, 2)],
                     "collision": ob.name in ("Trunk", "Rock", "Bark") or name.startswith("Cliff") and "Turf" not in ob.name,
                     "roblox": ("SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency, DoubleSided"
                                if key in ("leaf_oak", "leaf_birch", "needle") else
                                "TextureID only (keeps vertex shading)" if key in ("bark", "rock") else
                                "SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency" if key in ("water", "foam", "mist")
                                else "vertex colour only")})
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_vertex_color="ACTIVE", export_normals=True, export_image_format="AUTO")
    print("EXPORT %s tris=%d -> %s" % (name, sum(i["tris"] for i in info), path))
    return {"file": os.path.basename(path), "pivot": "origin = bottom centre / trunk base",
            "tris": sum(i["tris"] for i in info), "parts": info}


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out_dir = os.path.abspath(args[0])
    os.makedirs(out_dir, exist_ok=True)
    V.TEX_DIR = os.path.join(out_dir, "tex")
    os.makedirs(V.TEX_DIR, exist_ok=True)
    import nature_slice_v3 as S3                          # the slice's kit table (its main is guarded)
    PIECES.update(S3.BUILD)
    K = S3.K
    for nm in ("BoulderA", "BoulderB", "BoulderC", "BoulderD", "GrassA", "GrassB", "GrassC", "Reeds"):
        PIECES.setdefault(nm, (lambda nm=nm: [(nm, K.KIT[nm](), "vc")]))
    man_path = os.path.join(out_dir, "manifest.json")
    man = json.load(open(man_path)) if os.path.exists(man_path) else {}
    for name in args[1:] or list(PIECES):
        man[name] = export_piece(name, out_dir)
    json.dump(man, open(man_path, "w"), indent=1)


main()
