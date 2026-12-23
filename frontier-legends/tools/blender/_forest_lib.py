"""Shared helpers for the FRONTIER: LEGENDS forest prop scripts (tools/blender/forest_*.py).

Not a prop script itself. Each forest_*.py adds this folder to sys.path and imports it.

Conventions (same as ruin_gate_slab.py):
  * 1 Blender unit = 1 Roblox stud, Blender Z is up.
  * The front is Blender +Y, which glTF/Roblox turns into -Z (the asset front).
  * The pivot is the bottom centre: every exported object keeps an identity transform and the meshes are
    shifted so the combined bounding box has min z = 0 and is centred in x and y.
  * Colours are baked into a per-corner colour attribute ("Col", exported as glTF COLOR_0). Each object gets one
    white-based material that reads that attribute, so Blender previews and Roblox imports show the same colours.
  * Parts are tagged with throwaway materials ("bark", "moss", ...) while building. Booleans transfer the cutter's
    tag onto the faces they create, so grooves can be painted separately. The tags are replaced before export.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise


# ----------------------------------------------------------------------------------------------- basics

def out_path(default):
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return os.path.abspath(args[0]) if args else os.path.abspath(default)


def reset(seed=0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    noise.seed_set(seed)


def C(r, g, b):
    """sRGB 0..255 -> sRGB 0..1."""
    return (r / 255.0, g / 255.0, b / 255.0)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(3))


def shade(col, f):
    return tuple(max(0.0, min(1.0, c * f)) for c in col)


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def smooth_noise(p, freq=1.0):
    return noise.noise(Vector(p) * freq)  # roughly -1..1


# ----------------------------------------------------------------------------------------------- objects

def _tag_mat(tag):
    m = bpy.data.materials.get("tag_" + tag)
    if m is None:
        m = bpy.data.materials.new("tag_" + tag)
    return m


def tag(ob, t):
    ob.data.materials.clear()
    ob.data.materials.append(_tag_mat(t))
    for p in ob.data.polygons:
        p.material_index = 0
    return ob


def obj_from_bm(bm, name, t=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if t:
        tag(ob, t)
    return ob


def activate(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def transform(ob, M):
    ob.data.transform(M)
    ob.data.update()


def cut(target, cutter, t=None, union=False):
    """Boolean the cutter out of (or into) the target with the exact solver; the cutter's tag goes onto new faces."""
    if t:
        tag(cutter, t)
    mod = target.modifiers.new("cut", "BOOLEAN")
    mod.operation = "UNION" if union else "DIFFERENCE"
    mod.solver = "EXACT"
    mod.use_self = True
    mod.material_mode = "TRANSFER"
    mod.object = cutter
    activate(target)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


# ----------------------------------------------------------------------------------------------- builders

def frames_along(points, up=Vector((0, 0, 1))):
    """Parallel-transport frames (tangent, normal, binormal) along a polyline."""
    n = len(points)
    T = []
    for i in range(n):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, n - 1)]
        T.append((b - a).normalized())
    ref = up if abs(T[0].dot(up)) < 0.95 else Vector((1, 0, 0))
    N = (ref - T[0] * ref.dot(T[0])).normalized()
    out = []
    for i in range(n):
        if i:
            N = T[i - 1].rotation_difference(T[i]) @ N
            N = (N - T[i] * N.dot(T[i])).normalized()
        out.append((T[i], N, T[i].cross(N)))
    return out


def tube(name, points, radii, sides=8, rng=None, noise_r=0.0, twist=0.0, phase=0.0,
         start="cap", end="cap", splinter=1.0, up=Vector((0, 0, 1)), squash=1.0, t=None,
         end_tag=None, tip=0.9):
    """Loft a ring of `sides` verts along points. Ends: cap | open | point | splinter (jagged broken wood).

    squash (a number, or one per point) scales the cross-section along the frame normal (which starts as the
    `up` direction): < 1 flattens it, > 1 widens it.
    end_tag tags the faces of the closed ends (e.g. pale broken wood) separately from the body tag t.
    tip is the length of a 'point' end as a fraction of the end radius."""
    rng = rng or random.Random(0)
    pts = [Vector(p) for p in points]
    fr = frames_along(pts, up)
    bm = bmesh.new()
    rings = []
    for i, (T, N, B) in enumerate(fr):
        ring = []
        for k in range(sides):
            a = phase + 2 * math.pi * k / sides + twist * i
            r = radii[i] * (1 + rng.uniform(-noise_r, noise_r))
            sq = squash[i] if isinstance(squash, (list, tuple)) else squash
            ring.append(bm.verts.new(pts[i] + (N * math.cos(a) * sq + B * math.sin(a)) * r))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))

    def close(ring, centre, T, mode, sign, r):
        if mode == "open":
            return
        if mode == "cap":
            bm.faces.new(ring)
            return
        if mode == "point":
            tipv = bm.verts.new(centre + T * sign * r * tip)
            for k in range(sides):
                bm.faces.new((ring[k], ring[(k + 1) % sides], tipv))
            return
        # splinter: every other rim vert is pulled out along the axis and inward into a jagged tooth,
        # and the middle of the break is sunk a little.
        for k, v in enumerate(ring):
            radial = v.co - centre
            if k % 2 == 0:
                d = rng.uniform(0.45, 1.3) * r * splinter
                v.co = centre + T * sign * d + radial * rng.uniform(0.62, 0.85)
            else:
                v.co = centre + T * sign * rng.uniform(0.0, 0.2) * r * splinter + radial
        mid = bm.verts.new(centre - T * sign * 0.15 * r)
        for k in range(sides):
            bm.faces.new((ring[k], ring[(k + 1) % sides], mid))

    n_body = len(bm.faces)
    close(rings[0], pts[0], fr[0][0], start, -1, radii[0])
    close(rings[-1], pts[-1], fr[-1][0], end, 1, radii[-1])
    n_all = len(bm.faces)
    ob = obj_from_bm(bm, name, t)
    if end_tag and t and n_all > n_body:
        ob.data.materials.append(_tag_mat(end_tag))
        for p in ob.data.polygons[n_body:]:
            p.material_index = 1
    return ob


def lathe(name, profile, segs, jitter=None, phase=0.0, cap_bottom=True, cap_top=True, t=None):
    """Revolve a (radius, z) profile (bottom to top) around Z. r == 0 makes a pole."""
    bm = bmesh.new()
    rows = []
    for j, (r, z) in enumerate(profile):
        if r <= 1e-6:
            rows.append([bm.verts.new((0, 0, z))])
            continue
        row = []
        for k in range(segs):
            a = phase + 2 * math.pi * k / segs
            p = Vector((r * math.cos(a), r * math.sin(a), z))
            if jitter:
                p = jitter(j, k, p)
            row.append(bm.verts.new(p))
        rows.append(row)
    for j in range(len(rows) - 1):
        A, B = rows[j], rows[j + 1]
        if len(A) == 1 and len(B) == 1:
            continue
        for k in range(segs):
            k2 = (k + 1) % segs
            if len(A) == 1:
                bm.faces.new((A[0], B[k2], B[k]))
            elif len(B) == 1:
                bm.faces.new((A[k], A[k2], B[0]))
            else:
                bm.faces.new((A[k], A[k2], B[k2], B[k]))
    if cap_bottom and len(rows[0]) > 1:
        bm.faces.new(rows[0])
    if cap_top and len(rows[-1]) > 1:
        bm.faces.new(rows[-1])
    return obj_from_bm(bm, name, t)


def prism(name, poly, origin, u, v, w, d0, d1, t=None):
    """Extrude a 2D polygon (coords along u, v) from w*d0 to w*d1. Concave polygons are fine."""
    origin, u, v, w = Vector(origin), Vector(u), Vector(v), Vector(w)
    bm = bmesh.new()
    a = [bm.verts.new(origin + u * x + v * y + w * d0) for x, y in poly]
    b = [bm.verts.new(origin + u * x + v * y + w * d1) for x, y in poly]
    n = len(poly)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="EAR_CLIP")
    return obj_from_bm(bm, name, t)


def annulus(name, r_in, r_out, origin, u, v, w, d0, d1, segs=32, t=None):
    """Closed flat ring (washer) in the u-v plane, extruded along w from d0 to d1."""
    origin, u, v, w = Vector(origin), Vector(u), Vector(v), Vector(w)
    bm = bmesh.new()
    loops = []
    for r in (r_out, r_in):
        for d in (d0, d1):
            loops.append([bm.verts.new(origin + (u * math.cos(2 * math.pi * k / segs) +
                                                  v * math.sin(2 * math.pi * k / segs)) * r + w * d)
                          for k in range(segs)])
    ob0, ob1, ib0, ib1 = loops
    for k in range(segs):
        k2 = (k + 1) % segs
        bm.faces.new((ob0[k], ob0[k2], ob1[k2], ob1[k]))   # outer wall
        bm.faces.new((ib0[k2], ib0[k], ib1[k], ib1[k2]))   # inner wall
        bm.faces.new((ob1[k], ob1[k2], ib1[k2], ib1[k]))   # face at d1
        bm.faces.new((ob0[k2], ob0[k], ib0[k], ib0[k2]))   # face at d0
    return obj_from_bm(bm, name, t)


def blob(name, loc, radius, scale=(1, 1, 1), subdiv=1, rng=None, rough=0.12, t=None):
    """Lumpy low-poly icosphere."""
    rng = rng or random.Random(0)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    for v in bm.verts:
        v.co *= 1 + rng.uniform(-rough, rough)
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) + Vector(loc)
    return obj_from_bm(bm, name, t)


def bezier(p0, p1, p2, n):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [p0 * (1 - s) ** 2 + p1 * 2 * s * (1 - s) + p2 * s * s for s in (i / (n - 1) for i in range(n))]


# ----------------------------------------------------------------------------------------------- finishing

def clip_ground(ob, z=0.0):
    """Cut everything below z away and close the bottom."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5,
                           plane_co=(0, 0, z), plane_no=(0, 0, 1), clear_inner=True)
    edges = [e for e in bm.edges if e.is_boundary and all(abs(v.co.z - z) < 1e-4 for v in e.verts)]
    if edges:
        bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bm.to_mesh(ob.data)
    bm.free()


def bbox(objs):
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def fit(objs, size=None):
    """Move the combined bbox to bottom-centre pivot; optionally scale to size = (W, H, D) studs (H vertical)."""
    mn, mx = bbox(objs)
    off = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    d = mx - mn
    s = Vector((size[0] / d.x, size[2] / d.y, size[1] / d.z)) if size else Vector((1, 1, 1))
    M = Matrix.Diagonal((s.x, s.y, s.z, 1.0)) @ Matrix.Translation(-off)
    for o in objs:
        transform(o, M)
    return s


def paint(ob, fn, rng, var=0.06):
    """fn(centre, normal, tag) -> sRGB 0..1. Adds a small random brightness per face (hand-painted look)."""
    me = ob.data
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    tags = [m.name[4:] if m and m.name.startswith("tag_") else "" for m in me.materials]
    for p in me.polygons:
        tg = tags[p.material_index] if tags else ""
        col = fn(p.center.copy(), p.normal.copy(), tg)
        col = shade(col, 1 + rng.uniform(-var, var))
        # Roblox reads COLOR_0 as sRGB (checked in Studio 2026-12-15: linear values came out far too dark), so the
        # sRGB values are stored as they are. Blender's own previews look washed out because of this; that's expected.
        lin = (col[0], col[1], col[2], 1.0)
        for li in p.loop_indices:
            attr.data[li].color = lin
    me.color_attributes.active_color = attr
    me.color_attributes.render_color_index = me.color_attributes.active_color_index


def triangulate(ob, smooth=False):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = smooth


def _vc_material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Roughness"].default_value = 0.95
    bsdf.inputs["Metallic"].default_value = 0.0
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def export(objs, path, label, smooth=()):
    """Triangulate, give each object its vertex-colour material, export GLB and print a summary line.
    Objects named in `smooth` keep smooth shading (soft normals in the GLB); all others are flat."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in objs:
        triangulate(o, smooth=o.name in smooth)
        o.data.materials.clear()
        o.data.materials.append(_vc_material(o.name))
        o.data.name = o.name
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_vertex_color="ACTIVE", export_normals=True)
    mn, mx = bbox(objs)
    d = mx - mn
    tris = sum(len(o.data.polygons) for o in objs)
    print("%s tris=%d dims(WxHxD)=%.2f x %.2f x %.2f objects=%s -> %s" % (
        label, tris, d.x, d.z, d.y, ",".join(o.name for o in objs), path))
