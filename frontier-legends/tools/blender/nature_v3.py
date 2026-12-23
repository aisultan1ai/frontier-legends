"""Nature kit v3 (PLAN-1.0 stage 1, quality round): painted leaf-card foliage, giant oak v3, cliff v3, waterfall v3.

Coordinator's round-2 brief: crowns that read as leaves (not balloons), a real wonder oak, cliffs without block rows,
a layered waterfall, warm low light. Our own small painted textures (numpy brush shapes, no photos, no noise).

Foliage test, two versions of one crown silhouette:
  A  dark inner volume + leaf-cluster cards (painted RGBA atlas, 4 tone tiles chosen by position so the shading
     lives in the texture, not in vertex colours); card normals taken from the crown volume (soft light).
  B  the same silhouette from solid chunky leaf pads (no alpha), vertex coloured.
Every tree is two meshes, Trunk and Crown, both pivoted at the trunk base (C's sway, H's tags).

    blender --background --factory-startup --python tools/blender/nature_v3.py -- <outdir> [tests...]
tests: foliage giantoak cliff waterfall (default all)
"""

import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _forest_lib as L  # noqa: E402
import nature_kit as K  # noqa: E402

C = K.C
SUN = K.SUN
TEX_DIR = None          # set by run(): where the painted textures are written


# ------------------------------------------------------------------------------------------------ painted textures

def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _save(name, arr):
    """arr: float [h][w][4] sRGB, row 0 = bottom (Blender order)."""
    h, w = arr.shape[:2]
    img = bpy.data.images.get(name) or bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(arr.astype(np.float32).ravel())
    if TEX_DIR:
        os.makedirs(TEX_DIR, exist_ok=True)
        img.filepath_raw = os.path.join(TEX_DIR, name + ".png")
        img.file_format = "PNG"
        img.save()
    img.pack()
    return img


LEAF_TONES = [  # (body, lit half, rim) per tile: dark inner, cool mid, warm mid, sunlit
    (C(36, 74, 56), C(46, 90, 60), C(26, 54, 46)),
    (C(58, 106, 62), C(74, 126, 66), C(40, 80, 54)),
    (C(90, 142, 62), C(114, 164, 68), C(64, 108, 56)),
    (C(140, 180, 72), C(176, 202, 92), C(100, 142, 62)),
]


def leaf_atlas(size=512, seed=4, tones=LEAF_TONES, name="leaf_atlas"):
    """2 x 2 atlas of painted leaf clusters: ~40 almond leaves pointing outward from the tile centre inside a
    lumpy round outline (a tuft of foliage, not a sprig). Leaves painted back to front, each with a lit half and
    a darker rim so overlapping leaves separate; the whole tuft is lighter towards its top. The transparent
    background carries the body colour so mips get no dark fringe."""
    T = size // 2
    out = np.zeros((size, size, 4), np.float32)
    yy, xx = np.mgrid[0:T, 0:T].astype(np.float32) / T            # 0..1, y up
    rng = random.Random(seed)
    for k, (body, lit, rim) in enumerate(tones):
        tile = np.zeros((T, T, 4), np.float32)
        tile[..., :3] = body
        leaves = []
        for i in range(44):
            a = rng.uniform(0, 2 * math.pi)
            r = 0.36 * math.sqrt(rng.random())
            cx, cy = 0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r * 0.92
            ang = math.atan2(cy - 0.5, cx - 0.5) + rng.uniform(-0.6, 0.6)
            if r < 0.08:
                ang = rng.uniform(0, 2 * math.pi)
            Lh = rng.uniform(0.11, 0.16) * (1.0 - 0.3 * r)
            leaves.append((r, cx, cy, ang, Lh))
        leaves.sort(key=lambda q: -q[0] + 0.2 * (q[2] - 0.5))         # outer/lower first, centre/top last
        for r, cx, cy, ang, Lh in leaves:
            d = (math.cos(ang), math.sin(ang))
            sx, sy = cx - d[0] * Lh * 0.45, cy - d[1] * Lh * 0.45
            u = (xx - sx) * d[0] + (yy - sy) * d[1]
            v = -(xx - sx) * d[1] + (yy - sy) * d[0]
            t = np.clip(u / Lh, 0.0, 1.0)
            half = 0.24 * Lh * np.power(np.clip(np.sin(np.pi * t), 0, 1), 0.7) * (1.0 - 0.2 * t)
            f = (np.abs(v) - half) * T
            inside = (u > 0) & (u < Lh)
            m = np.where(inside, np.clip(0.5 - f / 1.2, 0, 1), 0.0)
            col = np.where((v > 0)[..., None], np.array(lit), np.array(body))
            g = (0.86 + 0.16 * t + 0.22 * (cy - 0.5))[..., None] if np.ndim(t) else 1.0
            col = col * g
            rimw = (_smoothstep(-2.6, -0.4, f) * 0.85)[..., None]
            col = col * (1 - rimw) + np.array(rim) * rimw
            tile[..., :3] = tile[..., :3] * (1 - m[..., None]) + col * m[..., None]
            tile[..., 3] = np.maximum(tile[..., 3], m)
        tile[..., :3] = np.clip(tile[..., :3], 0, 1)
        oy, ox = (k // 2) * T, (k % 2) * T
        out[oy:oy + T, ox:ox + T] = tile
    return _save(name, out)


def bark_texture(size=256, name="bark_tex"):
    """Tileable bark (u around the trunk, v up): long vertical ridges of uneven width that drift slowly sideways,
    soft colour changes along them, low contrast. No horizontal breaks, no plates (they read as giraffe skin)."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    rng = np.random.default_rng(3)
    ridges = 9
    drift = 0.03 * np.sin(2 * np.pi * (yy + 0.2)) + 0.015 * np.sin(2 * np.pi * (yy * 2 + xx))
    u = (xx + drift) * ridges
    fr = u - np.floor(u)
    idx = np.floor(u).astype(int) % ridges
    prof = 0.5 - 0.5 * np.cos(2 * np.pi * fr)                        # 0 in the groove, 1 on the ridge top
    groove = 1 - _smoothstep(0.0, 0.35, prof)
    side = _smoothstep(0.25, 0.75, fr) * prof                       # one flank catches more light
    patch = _value_noise(size, 4, np.random.default_rng(5))         # soft colour changes, tile-safe
    streak = 0.5 + 0.5 * np.sin(2 * np.pi * (yy * 1 + rng.uniform(0, 1, ridges)[idx]))
    dark, base, light = np.array(C(78, 60, 50)), np.array(C(108, 84, 66)), np.array(C(128, 100, 78))
    t = np.clip(0.45 + 0.3 * side + 0.15 * (patch - 0.5) + 0.08 * (streak - 0.5), 0, 1)
    col = base + (light - base) * t[..., None]
    col = col * (1 - 0.75 * groove[..., None]) + dark * (0.75 * groove[..., None])
    out = np.ones((size, size, 4), np.float32)
    out[..., :3] = col
    return _save(name, out)


def cyl_uv(ob, around=2.0, v_scale=7.0, r_axis=None, z_max=None):
    """Bark UVs. Faces near the trunk axis (within r_axis): cylindrical, u = angle (the tile repeats `around`
    times), v = height, so ridges run up the trunk. Faces further out (limbs): projected along the face's dominant
    horizontal axis with v = height, so limb ridges also run lengthwise instead of smearing into chevrons."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    circ = 2 * math.pi * (r_axis or 1.0)
    for p in me.polygons:
        cos_ = [me.vertices[vi].co for vi in p.vertices]
        rad = max(math.hypot(c.x, c.y) for c in cos_)
        if r_axis is None or (rad < r_axis and (z_max is None or max(c.z for c in cos_) < z_max)):
            us = [(math.atan2(c.y, c.x) / (2 * math.pi) + 0.5) for c in cos_]
            if max(us) - min(us) > 0.5:
                us = [u + 1.0 if u < 0.5 else u for u in us]
            uvs = [(u * around, c.z / v_scale) for u, c in zip(us, cos_)]
        else:
            n = p.normal
            k = around / circ                              # same texel density as the trunk
            if abs(n.z) > 0.8:
                uvs = [(c.x * k, c.y * k) for c in cos_]
            elif abs(n.x) > abs(n.y):
                uvs = [(c.y * k, c.z / v_scale) for c in cos_]
            else:
                uvs = [(c.x * k, c.z / v_scale) for c in cos_]
        for li, t in zip(p.loop_indices, uvs):
            uv.data[li].uv = t
    return ob


def bark_shade(ob, root_h=3.5):
    """Vertex colour multiplier for the bark texture: darker and a touch greener at the roots, light elsewhere."""
    K.paint_vertices(ob, lambda co, n: L.mix(C(150, 150, 132), C(250, 246, 240),
                                            max(0.0, min(1.0, co.z / root_h + 0.12 * noise.noise(co * 0.4)))))
    return ob


def _value_noise(size, cells, rng):
    """Tileable smooth value noise in 0..1 (bicubic-smoothed lattice)."""
    g = np.array([[rng.random() for _ in range(cells)] for _ in range(cells)], np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size * cells
    x0, y0 = np.floor(xx).astype(int), np.floor(yy).astype(int)
    fx, fy = xx - x0, yy - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    x1, y1 = (x0 + 1) % cells, (y0 + 1) % cells
    x0, y0 = x0 % cells, y0 % cells
    a = g[y0, x0] * (1 - fx) + g[y0, x1] * fx
    b = g[y1, x0] * (1 - fx) + g[y1, x1] * fx
    return a * (1 - fy) + b * fy


def rock_texture(size=512, name="rock_tex"):
    """Tileable soft painted rock: broad soft patches of three close warm greys (big brush), a hint of vertical
    grain, and ONE short, wide crack per tile (dark shadowed core, lit lip on the sun side, tapered ends) -- the
    tile is ~14 studs, so a cliff face shows one or two. No long thin lines (they read as wires), no cells."""
    rng = random.Random(9)
    n1 = _value_noise(size, 4, rng)
    n2 = _value_noise(size, 9, rng)
    n3 = _value_noise(size, 24, rng)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    grain = 0.5 + 0.5 * np.sin(2 * np.pi * (xx * 7 + 0.6 * n1))
    t = 0.55 * n1 + 0.3 * n2 + 0.08 * n3 + 0.07 * grain
    dark, mid, light = np.array(C(134, 126, 116)), np.array(C(164, 154, 140)), np.array(C(192, 180, 160))
    col = dark + (mid - dark) * _smoothstep(0.25, 0.5, t)[..., None]
    col = col + (light - col) * _smoothstep(0.55, 0.78, t)[..., None]
    # one short wide crack: from (0.38, 0.30) down to (0.46, 0.68), slightly bent, widest in the middle
    y0, y1 = 0.30, 0.68
    v = np.clip((yy - y0) / (y1 - y0), 0, 1)
    inside = (yy > y0) & (yy < y1)
    cx = 0.38 + 0.08 * v + 0.018 * np.sin(np.pi * v * 2.0) + 0.01 * (n3 - 0.5)
    w = (0.6 + 4.4 * np.clip(np.sin(np.pi * v), 0, 1) ** 0.8)                     # half width in px: tapered ends
    dpx = (xx - cx) * size
    core = np.exp(-(dpx / np.maximum(w, 0.5)) ** 2) * inside
    shade = np.exp(-((dpx + w * 1.6) / (w * 1.4 + 1)) ** 2) * inside * 0.45   # shadow side
    lip = np.exp(-((dpx - w * 1.5) / (w + 1.5)) ** 2) * inside * 0.55          # lit lip
    col = col * (1 - 0.72 * core[..., None]) * (1 - 0.25 * shade[..., None])
    col = col + (np.array(C(212, 198, 174)) - col) * (0.35 * lip)[..., None]
    out = np.ones((size, size, 4), np.float32)
    out[..., :3] = np.clip(col, 0, 1)
    return _save(name, out)


def water_texture(size=256, name="water_tex"):
    """Falling-water streaks: vertical bands of 3 blues/whites, broad, with darker gaps; tileable."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    s = (np.sin(2 * np.pi * (xx * 6 + 0.15 * np.sin(2 * np.pi * yy))) * 0.5 + 0.5)
    s2 = (np.sin(2 * np.pi * (xx * 11 + 0.4)) * 0.5 + 0.5)
    t = 0.55 * s + 0.45 * s2
    deep, mid, white = np.array(C(70, 150, 196)), np.array(C(138, 206, 230)), np.array(C(236, 248, 250))
    col = deep + (mid - deep) * _smoothstep(0.25, 0.6, t)[..., None]
    col = col + (white - col) * _smoothstep(0.72, 0.92, t)[..., None]
    out = np.ones((size, size, 4), np.float32)
    out[..., :3] = col
    out[..., 3] = 0.08 + 0.92 * _smoothstep(0.2, 0.5, t)            # gaps between streaks show what is behind
    return _save(name, out)


# ------------------------------------------------------------------------------------------------ materials

def tex_material(name, img, alpha_clip=False, use_vc=False, uv_scale=None, tint=None, blend=False, rough=0.92):
    """Preview material: image (sRGB) x optional vertex colour 'Col', optional hard alpha cutout (Roblox
    AlphaMode.Transparency with MeshPart.Transparency 0 renders opaque/clear the same way)."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = img
    tx.interpolation = "Linear"
    col = tx.outputs["Color"]
    if use_vc:
        ca = nt.nodes.new("ShaderNodeVertexColor")
        ca.layer_name = "Col"
        g = nt.nodes.new("ShaderNodeGamma")
        g.inputs[1].default_value = 2.2
        nt.links.new(ca.outputs["Color"], g.inputs[0])
        mul = nt.nodes.new("ShaderNodeMix")
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        mul.inputs["Factor"].default_value = 1.0
        nt.links.new(col, mul.inputs[6])
        nt.links.new(g.outputs[0], mul.inputs[7])
        col = mul.outputs[2]
    if tint is not None:          # SurfaceAppearance.Color tint (a multiplier on the ColorMap, per the docs)
        tm = nt.nodes.new("ShaderNodeMix")
        tm.data_type = "RGBA"
        tm.blend_type = "MULTIPLY"
        tm.inputs["Factor"].default_value = 1.0
        nt.links.new(col, tm.inputs[6])
        tm.inputs[7].default_value = (*[c ** 2.2 for c in tint], 1)
        col = tm.outputs[2]
    nt.links.new(col, bsdf.inputs["Base Color"])
    if blend:
        nt.links.new(tx.outputs["Alpha"], bsdf.inputs["Alpha"])
        try:
            m.surface_render_method = "BLENDED"
        except AttributeError:
            m.blend_method = "BLEND"
    if alpha_clip:
        gt = nt.nodes.new("ShaderNodeMath")
        gt.operation = "GREATER_THAN"
        gt.inputs[1].default_value = 0.5
        nt.links.new(tx.outputs["Alpha"], gt.inputs[0])
        nt.links.new(gt.outputs[0], bsdf.inputs["Alpha"])
        try:
            m.surface_render_method = "DITHERED"
        except AttributeError:
            m.blend_method = "CLIP"
    return m


def box_uv(ob, scale=8.0):
    """Box-projection UVs (tileable textures): each face projects along its dominant normal axis; side faces
    keep world Z as V so bark plates and rock masses run vertical."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li, vi in zip(p.loop_indices, p.vertices):
            c = me.vertices[vi].co
            if ax == 2:
                u, v = c.x, c.y
            elif ax == 0:
                u, v = c.y * (1 if n.x > 0 else -1), c.z
            else:
                u, v = c.x * (-1 if n.y > 0 else 1), c.z
            uv.data[li].uv = (u / scale, v / scale)
    return ob


# ------------------------------------------------------------------------------------------------ crown sampling

def surface_samples(ob, n, rng):
    """Area-weighted random points on a mesh with smooth (interpolated) normals: [(p, normal)]."""
    me = ob.data
    me.calc_loop_triangles()
    tris = me.loop_triangles
    areas = [t.area for t in tris]
    tot = sum(areas)
    cum, acc = [], 0.0
    for a in areas:
        acc += a
        cum.append(acc)
    import bisect
    out = []
    vs = me.vertices
    for _ in range(n):
        r = rng.random() * tot
        t = tris[min(bisect.bisect_left(cum, r), len(tris) - 1)]
        a, b = rng.random(), rng.random()
        if a + b > 1:
            a, b = 1 - a, 1 - b
        i0, i1, i2 = t.vertices
        p = vs[i0].co * (1 - a - b) + vs[i1].co * a + vs[i2].co * b
        nn = (vs[i0].normal * (1 - a - b) + vs[i1].normal * a + vs[i2].normal * b).normalized()
        out.append((p.copy(), nn))
    return out


def ellipsoid_normal(p, balls):
    """Soft volume normal at p: gradient of the summed ball field (what metaballs use), so neighbouring cards
    share near-identical normals and the crown lights as one soft mass."""
    g = Vector((0, 0, 0))
    for b in balls:
        c = Vector(b[0])
        r = b[1]
        d = p - c
        f = math.exp(-(d.length / r) ** 2)
        g += d.normalized() * f if d.length > 1e-4 else Vector((0, 0, 0))
    return g.normalized() if g.length > 1e-6 else Vector((0, 0, 1))


def card_crown(name, balls, n_cards, card_size, atlas_mat, seed, z_lo, z_hi, sink=0.25, tilt_up=0.35,
               tone_bias=0.0):
    """Version A cards. Returns (cards_ob, inner_ob)."""
    rng = random.Random(seed)
    shell = K.cloud(balls, 900, res=max(0.25, card_size * 0.18), seed=seed)
    samples = surface_samples(shell, n_cards, rng)
    if under_extra > 0:                                   # extra cards underneath and at the ends of the lobes
        cx = sum(b[0][0] for b in balls) / len(balls)
        cy = sum(b[0][1] for b in balls) / len(balls)
        rmax = max(math.hypot(b[0][0] - cx, b[0][1] - cy) + b[1] for b in balls)
        pool = surface_samples(shell, int(n_cards * under_extra * 3), rng)
        extra = [(p, n) for p, n in pool if n.z < -0.25 or math.hypot(p.x - cx, p.y - cy) > 0.72 * rmax]
        samples += extra[:int(n_cards * under_extra)]
    bpy.data.objects.remove(shell)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    normals = []
    for p, n in samples:
        nv = ellipsoid_normal(p, balls)
        cn = (n + Vector((0, 0, tilt_up)) + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3),
                                                    rng.uniform(-0.2, 0.2)))).normalized()
        up = Vector((0, 0, 1)) - cn * cn.z
        up = up.normalized() if up.length > 0.2 else Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized()
        up = Matrix.Rotation(rng.uniform(-0.7, 0.7), 3, cn) @ up
        right = up.cross(cn).normalized()
        s = card_size * rng.uniform(0.8, 1.2)
        c = p - n * sink * s
        base = c - up * s * 0.35
        corners = [base - right * s * 0.5, base + right * s * 0.5, base + right * s * 0.5 + up * s,
                   base - right * s * 0.5 + up * s]
        vs = [bm.verts.new(q) for q in corners]
        f = bm.faces.new(vs)
        hz = (p.z - z_lo) / max(z_hi - z_lo, 1e-3)
        t = 0.45 * hz + 0.45 * (0.5 + 0.5 * nv.dot(SUN)) + rng.uniform(-0.12, 0.12) + tone_bias
        if nv.z < -0.3:
            t -= 0.25
        k = max(0, min(3, int(t * 4)))
        ox, oy = (k % 2) * 0.5, (k // 2) * 0.5
        e = 0.004
        for loop, (u, v) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uvl].uv = (ox + e + u * (0.5 - 2 * e), oy + e + v * (0.5 - 2 * e))
        for q in corners:
            normals.append((0.65 * ellipsoid_normal(q, balls) + 0.35 * nv).normalized())
    cards = K.new_obj(name + "_cards", bm)
    me = cards.data
    for p_ in me.polygons:
        p_.use_smooth = True
    me.normals_split_custom_set_from_vertices(normals)
    cards.data.materials.append(atlas_mat)
    # dark inner volume, a little smaller than the card shell
    inner_balls = [(b[0], b[1] * 0.64) + tuple(b[2:]) for b in balls]
    inner = K.cloud(inner_balls, 300, res=max(0.3, card_size * 0.12), seed=seed + 1)
    K.paint_vertices(inner, lambda co, n: L.mix(C(26, 52, 46), C(48, 84, 56),
                                                max(0.0, min(1.0, (co.z - z_lo) / max(z_hi - z_lo, 1e-3)))))
    return cards, inner


def pad_crown(name, balls, n_pads, pad_size, seed, z_lo, z_hi, stops):
    """Version B: chunky solid leaf pads (6-tri domed almonds) over the same volume, plus the inner volume."""
    rng = random.Random(seed)
    shell = K.cloud(balls, 900, res=max(0.25, pad_size * 0.18), seed=seed)
    samples = surface_samples(shell, n_pads, rng)
    bpy.data.objects.remove(shell)
    bm = bmesh.new()
    cols, normals = [], []
    for p, n in samples:
        nv = ellipsoid_normal(p, balls)
        cn = (n + Vector((0, 0, 0.3)) + Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0))).normalized()
        up = Vector((0, 0, 1)) - cn * cn.z
        up = up.normalized() if up.length > 0.2 else Vector((1, 0, 0))
        up = Matrix.Rotation(rng.uniform(-0.6, 0.6), 3, cn) @ up
        right = up.cross(cn).normalized()
        s = pad_size * rng.uniform(0.8, 1.2)
        c = p - n * 0.15 * s
        rim = [(0, 0.62), (0.36, 0.22), (0.3, -0.25), (0, -0.4), (-0.3, -0.25), (-0.36, 0.22)]
        ring = [bm.verts.new(c + right * x * s + up * y * s - cn * 0.08 * s) for x, y in rim]
        mid = bm.verts.new(c + cn * 0.16 * s)
        hz = (p.z - z_lo) / max(z_hi - z_lo, 1e-3)
        t = 0.1 + 0.4 * hz + 0.4 * (0.5 + 0.5 * nv.dot(SUN)) + rng.uniform(-0.08, 0.08)
        if nv.z < -0.3:
            t -= 0.2
        col = K.ramp(stops, t)
        for i in range(6):
            f = bm.faces.new((ring[i], ring[(i + 1) % 6], mid))
            f.smooth = True
        for v in ring + [mid]:
            cols.append(col)
            normals.append((0.75 * ellipsoid_normal(v.co, balls) + 0.25 * cn).normalized())
    ob = K.new_obj(name + "_pads", bm)
    me = ob.data
    me.normals_split_custom_set_from_vertices(normals)
    a = K.colour_attr(ob)
    for poly in me.polygons:
        for li, vi in zip(poly.loop_indices, poly.vertices):
            c = cols[vi]
            a.data[li].color = (c[0], c[1], c[2], 1.0)
    inner_balls = [(b[0], b[1] * 0.82) + tuple(b[2:]) for b in balls]
    inner = K.cloud(inner_balls, 220, res=max(0.3, pad_size * 0.22), seed=seed + 1)
    K.paint_vertices(inner, lambda co, n: L.mix(C(26, 52, 46), C(48, 84, 56),
                                                max(0.0, min(1.0, (co.z - z_lo) / max(z_hi - z_lo, 1e-3)))))
    return ob, inner


# ------------------------------------------------------------------------------------------------ trees v3

def oak_parts(size="M", seed=12):
    """Trunk (with limbs and root flares) + crown balls, like nature_kit.tree_oak but returned separately."""
    rng = random.Random(seed)
    H = {"S": 14.0, "M": 22.0, "L": 32.0}[size]
    s = H / 22.0
    tr, tz = 1.4 * s, 6.8 * s
    lean = Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 0)) * s
    parts = [K.trunk("trunk", [(0, 0, -0.4), (0, 0, tz * 0.35), lean * 0.5 + Vector((0, 0, tz * 0.7)),
                               lean + Vector((0, 0, tz))], [tr * 1.45, tr * 1.05, tr * 0.9, tr * 0.75], 9,
                     K.PAL["bark"], seed, 0, H * 0.55)]
    # crown: one main mass, wider than tall, with 2-3 lobes; a few small detached clumps at the rim give sky gaps
    cz = tz + 4.0 * s
    nl = rng.choice((2, 3, 3))
    angs = K.fan_dirs(nl, seed + 3, 0.5)
    core = Vector((lean.x, lean.y, cz + 1.0 * s))
    balls = [(tuple(core), 5.6 * s)]
    lobes = []
    for a in angs:
        d = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-d.y, d.x, 0))
        c = core + d * rng.uniform(4.6, 5.6) * s + Vector((0, 0, rng.uniform(-1.4, 0.0) * s))
        lobes.append(c)
        balls.append((tuple(c), rng.uniform(4.8, 5.4) * s))
        for k in range(3):
            o = c + d * rng.uniform(1.2, 3.0) * s + t * rng.uniform(-3.2, 3.2) * s + Vector((0, 0, rng.uniform(-1.0, 0.6) * s))
            balls.append((tuple(o), rng.uniform(3.4, 4.2) * s))
    for i in range(nl):                                   # saddles between lobes keep it one mass
        a = (angs[i] + angs[(i + 1) % nl] + (2 * math.pi if i == nl - 1 else 0)) / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        balls.append((tuple(core + d * 3.8 * s + Vector((0, 0, -0.3 * s))), 4.4 * s))
    for k in range(rng.randint(2, 3)):                    # small rim clumps, a little apart: gaps of sky
        a = rng.uniform(0, 2 * math.pi)
        d = Vector((math.cos(a), math.sin(a), 0))
        balls.append((tuple(core + d * rng.uniform(10.5, 11.5) * s + Vector((0, 0, rng.uniform(-2.2, -0.8) * s))),
                      rng.uniform(2.4, 2.9) * s))
    balls.append((tuple(core + Vector((rng.uniform(-1, 1) * s, rng.uniform(-1, 1) * s, 3.2 * s))), 4.6 * s))  # crown top
    # limbs: from the trunk top into each lobe centre (and one into the core), tapering to a point inside the mass
    for i, c in enumerate(lobes + [core + Vector((0, 0, 1.0 * s))]):
        base = lean * 0.8 + Vector((0, 0, tz * rng.uniform(0.72, 0.92)))
        tip = c + (c - base).normalized() * 0.8 * s
        parts.append(K.trunk("limb", K.bend(base, tip, 0.9 * s, 5), [tr * 0.6, tr * 0.46, tr * 0.32, tr * 0.18, tr * 0.06],
                             6, K.PAL["bark"], seed + i, 0, H * 0.55))
        mid = base.lerp(c, 0.62)                          # one fork per limb, also ending inside the crown
        side = (c - base).cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
        ftip = c + side * rng.choice((-1, 1)) * 2.0 * s + Vector((0, 0, -0.5 * s))     # ends inside the lobe
        parts.append(K.trunk("fork", [mid, mid.lerp(ftip, 0.5) + Vector((0, 0, 0.5 * s)), ftip],
                             [tr * 0.26, tr * 0.16, tr * 0.05], 5, K.PAL["bark"], seed + 40 + i, 0, H * 0.55))
    for i, a in enumerate(K.fan_dirs(4, seed + 7)):
        d = Vector((math.cos(a), math.sin(a), 0))
        parts.append(K.trunk("root", [d * tr * 0.6 + Vector((0, 0, 1.4 * s)), d * tr * 1.9 + Vector((0, 0, 0.1))],
                             [tr * 0.55, tr * 0.25], 5, K.PAL["bark"], seed + 20 + i, 0, H * 0.55))
    trunk = K.finish(K.join_all(parts, "OakTrunk" + size), "OakTrunk" + size)
    return trunk, balls, s


def bush_balls(seed=41):
    rng = random.Random(seed)
    balls = [((0, 0, 1.9), 2.4)] + [((math.cos(a) * 1.9, math.sin(a) * 1.9, 1.3), rng.uniform(1.5, 1.9))
                                    for a in K.fan_dirs(5, seed, 0.6)]
    return [(tuple(Vector(b[0]) * 1.3), b[1] * 1.3) for b in balls]


def crown_bounds(balls):
    lo = min(b[0][2] - b[1] * 0.6 for b in balls)
    hi = max(b[0][2] + b[1] * 0.6 for b in balls)
    return lo, hi


def oak_A(size="M", seed=12, atlas=None):
    trunk, balls, s = oak_parts(size, seed)
    lo, hi = crown_bounds(balls)
    cards, inner = card_crown("Oak" + size, balls, int(400 * s * s), 4.4 * s, atlas, seed, lo, hi, sink=0.32)
    return trunk, cards, inner


def oak_B(size="M", seed=12):
    trunk, balls, s = oak_parts(size, seed)
    lo, hi = crown_bounds(balls)
    pads, inner = pad_crown("Oak" + size, balls, int(170 * s * s), 2.6 * s, seed, lo, hi, K.PAL["oak"])
    return trunk, pads, inner


def bush_A(atlas, seed=41):
    balls = bush_balls(seed)
    lo, hi = 0.0, crown_bounds(balls)[1]
    cards, inner = card_crown("Bush", balls, 70, 2.6, atlas, seed, lo, hi, sink=0.3, tone_bias=0.05)
    L.clip_ground(inner, 0.0)
    return cards, inner


def bush_B(seed=41):
    balls = bush_balls(seed)
    lo, hi = 0.0, crown_bounds(balls)[1]
    pads, inner = pad_crown("Bush", balls, 56, 1.4, seed, lo, hi, K.PAL["bush"])
    L.clip_ground(inner, 0.0)
    return pads, inner


# ------------------------------------------------------------------------------------------------ kit v3 builders
# Every builder returns a list of (part_name, object, material_key). Pivots: bottom centre of the trunk / piece.
# material_key: "vc" (vertex colour only), "leaf", "needle", "bark", "rock", "water", "foam", "mist".

NEEDLE_TONES = [
    (C(26, 58, 54), C(36, 72, 60), C(18, 42, 44)),
    (C(40, 84, 66), C(52, 102, 72), C(28, 62, 54)),
    (C(62, 110, 74), C(80, 132, 80), C(44, 84, 62)),
    (C(98, 146, 86), C(128, 170, 96), C(70, 112, 72)),
]


def needle_atlas(size=512, seed=6, tones=NEEDLE_TONES, name="needle_atlas"):
    """2 x 2 atlas of fir sprays: a curved central twig drooping from the top with short needle strokes either side,
    3 sprays per tile fanning down (soft jagged outline, reads as a fir bough, no star or cross)."""
    T = size // 2
    out = np.zeros((size, size, 4), np.float32)
    yy, xx = np.mgrid[0:T, 0:T].astype(np.float32) / T
    rng = random.Random(seed)
    for k, (body, lit, rim) in enumerate(tones):
        tile = np.zeros((T, T, 4), np.float32)
        tile[..., :3] = body
        sprays = [(-0.32, 0.36), (0.0, 0.42), (0.32, 0.36)]
        rng.shuffle(sprays)
        for ang, ln in sprays:
            ox, oy = 0.5, 0.92
            n = 14
            for i in range(n):
                f = (i + 0.5) / n
                a = math.pi * 1.5 + ang * (0.6 + f) + 0.25 * f * f * math.copysign(1, ang if ang else 1)
                cx = ox + math.cos(a) * ln * f
                cy = oy + math.sin(a) * ln * f - 0.08 * f * f
                for side in (-1, 1):
                    na = a + side * (1.0 - 0.3 * f) + rng.uniform(-0.12, 0.12)
                    nl = (0.075 - 0.03 * f) * rng.uniform(0.85, 1.15)
                    d = (math.cos(na), math.sin(na))
                    u = (xx - cx) * d[0] + (yy - cy) * d[1]
                    v = -(xx - cx) * d[1] + (yy - cy) * d[0]
                    t = np.clip(u / nl, 0, 1)
                    half = 0.012 * (1 - 0.7 * t)
                    fpx = (np.abs(v) - half) * T
                    m = np.where((u > 0) & (u < nl), np.clip(0.5 - fpx / 1.2, 0, 1), 0.0)
                    col = np.array(lit if side > 0 else body) * (0.9 + 0.2 * (1 - f))
                    tile[..., :3] = tile[..., :3] * (1 - m[..., None]) + col * m[..., None]
                    tile[..., 3] = np.maximum(tile[..., 3], m)
            # twig
            for i in range(30):
                f = i / 29
                a = math.pi * 1.5 + ang * (0.6 + f)
                cx = ox + math.cos(a) * ln * f
                cy = oy + math.sin(a) * ln * f - 0.08 * f * f
                m = np.clip(1.0 - np.hypot(xx - cx, yy - cy) * T / 2.2, 0, 1)
                tile[..., :3] = tile[..., :3] * (1 - m[..., None]) + np.array(rim) * m[..., None]
                tile[..., 3] = np.maximum(tile[..., 3], m)
        oy_, ox_ = (k // 2) * T, (k % 2) * T
        out[oy_:oy_ + T, ox_:ox_ + T] = tile
    return _save(name, out)


def foam_atlas(size=256, seed=8, name="foam_atlas"):
    """2 x 2: [0] churn blob cluster, [1] broken foam ring, [2] soft mist puff, [3] streaky foam patch. White to
    pale blue, alpha shapes only (no photo)."""
    T = size // 2
    out = np.zeros((size, size, 4), np.float32)
    yy, xx = np.mgrid[0:T, 0:T].astype(np.float32) / T
    rng = random.Random(seed)
    white, pale, shade = np.array(C(244, 250, 252)), np.array(C(196, 226, 238)), np.array(C(150, 196, 216))
    # 0: bubbly churn: overlapping round blobs, lit on top
    t0 = np.zeros((T, T, 4), np.float32)
    t0[..., :3] = pale
    blobs = [(0.5 + 0.34 * math.sqrt(rng.random()) * math.cos(a), 0.45 + 0.3 * math.sqrt(rng.random()) * math.sin(a),
              rng.uniform(0.07, 0.15)) for a in [rng.uniform(0, 6.283) for _ in range(26)]]
    blobs.sort(key=lambda b: -b[1])
    for cx, cy, r in blobs:
        d = np.hypot(xx - cx, yy - cy)
        m = np.clip((r - d) * T / 1.3, 0, 1)
        lit = np.clip((yy - cy) / r * 0.5 + 0.5, 0, 1)[..., None]
        col = shade + (white - shade) * (0.35 + 0.65 * lit)
        t0[..., :3] = t0[..., :3] * (1 - m[..., None]) + col * m[..., None]
        t0[..., 3] = np.maximum(t0[..., 3], m)
    # 1: broken ring
    t1 = np.zeros((T, T, 4), np.float32)
    t1[..., :3] = white
    d = np.hypot(xx - 0.5, yy - 0.5)
    ang = np.arctan2(yy - 0.5, xx - 0.5)
    band = np.clip(1 - np.abs(d - 0.38) / (0.05 + 0.025 * np.sin(ang * 5 + 1.3)), 0, 1)
    breaks = 0.5 + 0.5 * np.sin(ang * 7 + 2.0 * np.sin(ang * 3))
    t1[..., 3] = np.clip(band * 1.8 - (breaks < 0.22) * 1.0, 0, 1) * 0.95
    t1[..., :3] = white * 0.9 + pale * 0.1
    # 2: mist puff (soft radial)
    t2 = np.zeros((T, T, 4), np.float32)
    t2[..., :3] = white
    t2[..., 3] = np.clip(1 - d / 0.48, 0, 1) ** 1.8 * 0.55
    # 3: streak patch
    t3 = np.zeros((T, T, 4), np.float32)
    t3[..., :3] = white
    st = 0.5 + 0.5 * np.sin(xx * 40 + 3 * np.sin(yy * 9))
    t3[..., 3] = np.clip(1 - d / 0.47, 0, 1) ** 0.6 * _smoothstep(0.45, 0.8, st)
    for k, t in enumerate((t0, t1, t2, t3)):
        oy, ox = (k // 2) * T, (k % 2) * T
        out[oy:oy + T, ox:ox + T] = t
    return _save(name, out)


def tile_quad(bm, uvl, centre, right, up, w, h, tile, base=0.35):
    """One card quad using atlas tile (0..3); 'base' = how much of the card sits below centre."""
    b = centre - up * h * base
    corners = [b - right * w * 0.5, b + right * w * 0.5, b + right * w * 0.5 + up * h, b - right * w * 0.5 + up * h]
    vs = [bm.verts.new(q) for q in corners]
    f = bm.faces.new(vs)
    ox, oy = (tile % 2) * 0.5, (tile // 2) * 0.5
    e = 0.004
    for loop, (u, v) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uvl].uv = (ox + e + u * (0.5 - 2 * e), oy + e + v * (0.5 - 2 * e))
    return corners


def drop_islands(ob, frac=0.2):
    """Delete loose parts smaller than frac of the largest (decimated metaball crumbs read as floating shards)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, comps = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, comp = [v], []
        seen.add(v.index)
        while stack:
            a = stack.pop()
            comp.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen:
                    seen.add(b.index)
                    stack.append(b)
        comps.append(comp)
    if len(comps) > 1:
        big = max(len(c) for c in comps)
        kill = [v for c in comps if len(c) < frac * big for v in c]
        if kill:
            bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def inner_volume(balls, scale, tris_, res, colours, seed, clip=None):
    """The dark inside of a crown: shrunk ball union, smooth, normals from the ball field (lights like the cards)."""
    ib = [(b[0], b[1] * scale) + tuple(b[2:]) for b in balls]
    inner = K.cloud(ib, tris_, res=res, seed=seed)
    drop_islands(inner, 0.2)
    if clip is not None:
        L.clip_ground(inner, clip)
    zs = [v.co.z for v in inner.data.vertices]
    z0, z1 = min(zs), max(zs)
    K.paint_vertices(inner, lambda co, n: L.mix(colours[0], colours[1], max(0.0, min(1.0, (co.z - z0) / max(z1 - z0, 1e-3)))))
    me = inner.data
    me.normals_split_custom_set_from_vertices([ellipsoid_normal(v.co, balls).lerp(v.normal, 0.3).normalized()
                                               for v in me.vertices])
    return inner


def cards_on(balls, n_cards, size, seed, z_lo, z_hi, sink=0.32, tilt_up=0.35, tone_bias=0.0, droop=False,
             aspect=1.0, shell_tris=900, under_extra=0.0):
    """Leaf / needle cards over the ball union. droop: card 'up' follows world up so fir sprays hang down."""
    rng = random.Random(seed)
    shell = K.cloud(balls, shell_tris, res=max(0.25, size * 0.18), seed=seed)
    samples = surface_samples(shell, n_cards, rng)
    if under_extra > 0:                                   # extra cards underneath and at the ends of the lobes
        cx = sum(b[0][0] for b in balls) / len(balls)
        cy = sum(b[0][1] for b in balls) / len(balls)
        rmax = max(math.hypot(b[0][0] - cx, b[0][1] - cy) + b[1] for b in balls)
        pool = surface_samples(shell, int(n_cards * under_extra * 3), rng)
        extra = [(p, n) for p, n in pool if n.z < -0.25 or math.hypot(p.x - cx, p.y - cy) > 0.72 * rmax]
        samples += extra[:int(n_cards * under_extra)]
    bpy.data.objects.remove(shell)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    normals = []
    for p, n in samples:
        nv = ellipsoid_normal(p, balls)
        cn = (n + Vector((0, 0, tilt_up)) + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3),
                                                    rng.uniform(-0.2, 0.2)))).normalized()
        up = Vector((0, 0, 1)) - cn * cn.z
        up = up.normalized() if up.length > 0.2 else Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized()
        if not droop:
            up = Matrix.Rotation(rng.uniform(-0.7, 0.7), 3, cn) @ up
        else:
            up = Matrix.Rotation(rng.uniform(-0.25, 0.25), 3, cn) @ up
        right = up.cross(cn).normalized()
        s = size * rng.uniform(0.8, 1.2)
        hz = (p.z - z_lo) / max(z_hi - z_lo, 1e-3)
        t = 0.45 * hz + 0.45 * (0.5 + 0.5 * nv.dot(SUN)) + rng.uniform(-0.12, 0.12) + tone_bias
        if nv.z < -0.3:
            t -= 0.25
        tile = max(0, min(3, int(t * 4)))
        corners = tile_quad(bm, uvl, p - n * sink * s, right, up, s * aspect, s, tile, base=0.6 if droop else 0.35)
        for q in corners:
            normals.append((0.65 * ellipsoid_normal(q, balls) + 0.35 * nv).normalized())
    ob = K.new_obj("cards", bm)
    for p_ in ob.data.polygons:
        p_.use_smooth = True
    ob.data.normals_split_custom_set_from_vertices(normals)
    return ob


def area_count(balls, size, cover=2.4, res=None):
    """Cards needed to cover the ball union about `cover` times."""
    shell = K.cloud(balls, 600, res=res or max(0.3, size * 0.25), seed=1)
    a = sum(p.area for p in shell.data.polygons)
    bpy.data.objects.remove(shell)
    return int(a * cover / (size * size * 0.22))


INNER_GREEN = (C(24, 50, 44), C(44, 82, 54))
INNER_FIR = (C(18, 40, 40), C(32, 64, 54))


def crown_parts(balls, size, seed, cover=2.4, kind="leaf", tone_bias=0.0, droop=False, inner_scale=None,
                inner_tris=300, clip=None, aspect=1.0, inner_balls=None):
    lo, hi = crown_bounds(balls)
    n = area_count(balls, size, cover)
    if inner_scale is None:                               # leaf crowns: inner a third smaller, well inside the cards
        inner_scale = 0.5 if kind == "needle" else 0.43
    cards = cards_on(balls, n, size, seed, lo, hi, tone_bias=tone_bias, droop=droop, aspect=aspect,
                     tilt_up=0.1 if droop else 0.35, under_extra=0.12 if kind == "needle" else 0.22)
    inner = inner_volume(inner_balls or balls, inner_scale, inner_tris, max(0.3, size * 0.12),
                         INNER_FIR if kind == "needle" else INNER_GREEN, seed + 1, clip=clip)
    return cards, inner


def birch_parts(size="M", seed=1):
    rng = random.Random(seed)
    H = {"S": 16.0, "M": 24.0, "L": 32.0}[size]
    s = H / 24.0
    tr = 0.72 * s
    lean = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), 0)) * s
    tz = 15.0 * s
    n = 15
    path = [lean * (k / (n - 1)) ** 1.6 + Vector((0, 0, -0.3 + (tz + 0.3) * k / (n - 1))) for k in range(n)]
    radii = [tr * (1.3 - 0.75 * k / (n - 1)) for k in range(n)]
    tk = L.tube("trunk", path, radii, sides=7, rng=rng, noise_r=0.03, end="point", tip=0.8)
    ph = rng.uniform(0, 10)

    def bark(co, nn):
        v = math.sin(co.z * 2.1 / s + ph + 3.0 * noise.noise(co * 0.6))
        if v > 0.86 and co.z > 0.8:
            return C(62, 56, 56)
        if co.z < 0.9:
            return C(96, 84, 78)
        t = 0.3 + 0.55 * (0.5 + 0.5 * nn.dot(SUN)) + 0.1 * co.z / H
        return K.ramp(K.PAL["birchbark"], t)
    K.paint_faces(tk, bark)
    parts = [tk]
    tips = []
    for i, a in enumerate(K.fan_dirs(3, seed + 2)):
        d = Vector((math.cos(a), math.sin(a), 0))
        base = path[0] + (path[-1] - path[0]) * rng.uniform(0.55, 0.72)
        tip = base + d * rng.uniform(3.2, 4.2) * s + Vector((0, 0, rng.uniform(3.6, 5.0) * s))
        b = L.tube("limb", K.bend(base, tip, 0.3 * s, 4), [tr * 0.5, tr * 0.38, tr * 0.28, tr * 0.16], sides=5,
                   rng=rng, end="point")
        K.paint_faces(b, lambda co, nn: K.ramp(K.PAL["birchbark"], 0.25 + 0.55 * (0.5 + 0.5 * nn.dot(SUN))))
        parts.append(b)
        tips.append(tip)
    balls = []
    for tip in tips:
        balls.append((tuple(tip + Vector((0, 0, 1.0 * s))), rng.uniform(3.9, 4.4) * s))
        balls.append((tuple(tip + Vector((rng.uniform(-1, 1) * s, rng.uniform(-1, 1) * s, 3.6 * s))),
                      rng.uniform(3.0, 3.4) * s))
    for f in (0.5, 0.64, 0.78, 0.9):                       # fuller crown: a tall oval of clumps up the stem
        c = path[0] + (path[-1] - path[0]) * f
        a_ = rng.uniform(0, 2 * math.pi)
        balls.append((tuple(c + Vector((math.cos(a_), math.sin(a_), 0)) * 1.4 * s), rng.uniform(3.5, 4.0) * s))
    top = path[-1] + Vector((0, 0, 1.5 * s))
    balls.append((tuple(top), 4.4 * s))
    balls.append((tuple(top + Vector((0.4 * s, 0, 3.8 * s))), 3.3 * s))
    balls = K.subclumps(balls, rng, per=1, scale=0.5)
    trunk = K.finish(K.join_all(parts, "BirchTrunk" + size), "BirchTrunk" + size)
    for p_ in trunk.data.polygons:
        p_.use_smooth = False
    return trunk, balls, s


def fir_parts(size="M", seed=1):
    rng = random.Random(seed)
    H = {"S": 16.0, "M": 26.0, "L": 38.0}[size]
    s = H / 26.0
    tr = 0.8 * s
    parts = [K.trunk("trunk", [(0, 0, -0.3), (0, 0, 6 * s), (0, 0, 14 * s), (0, 0, H * 0.8)],
                     [tr * 1.4, tr, tr * 0.7, tr * 0.4], 7, K.PAL["firbark"], seed, 0, H * 0.4)]
    for i, a in enumerate(K.fan_dirs(3, seed + 5)):
        d = Vector((math.cos(a), math.sin(a), 0))
        parts.append(K.trunk("root", [d * tr * 0.5 + Vector((0, 0, 1.0 * s)), d * tr * 1.7 + Vector((0, 0, 0.05))],
                             [tr * 0.5, tr * 0.22], 5, K.PAL["firbark"], seed + 30 + i, 0, H * 0.4))
    tiers = 6
    balls = []
    rads = [(7.0 - 5.2 * t_ / (tiers - 1)) * s for t_ in range(tiers)]
    zs_ = [4.4 * s]
    for t_ in range(1, tiers):
        zs_.append(zs_[-1] + 0.44 * (rads[t_ - 1] + rads[t_]) / 2)
    zfit = (H - 2.6 * s - 4.4 * s) / (zs_[-1] - 4.4 * s)
    zs_ = [4.4 * s + (z - 4.4 * s) * zfit for z in zs_]
    for t_ in range(tiers):
        f = t_ / (tiers - 1)
        z = zs_[t_]
        rad = rads[t_]
        k = 7 if f < 0.5 else 5
        for a in K.fan_dirs(k, seed + 40 + t_, 0.35):
            balls.append(((math.cos(a) * rad * 0.55, math.sin(a) * rad * 0.55, z - 0.9 * s), rad * 0.58,
                          (1.0, 1.0, 0.5)))
        balls.append(((0, 0, z + 0.3 * s), rad * 0.85, (1.0, 1.0, 0.75)))
    balls.append(((0, 0, zs_[-1] + 0.5 * rads[-1]), rads[-1] * 0.9))
    core = [b for b in balls if abs(b[0][0]) < 1e-6 and abs(b[0][1]) < 1e-6]
    trunk = K.finish(K.join_all(parts, "FirTrunk" + size), "FirTrunk" + size)
    return trunk, (balls, core), s


LOD = {"full": (1.0, 1.0, 300, None), "light": (0.72, 1.12, 170, None), "far": (0.42, 1.55, 90, 110)}


def tree_v3(kind, size, seed, lod="full"):
    """-> [(name, obj, mat)] : Trunk (collision) + Crown cards + CrownInner. Same pivot (trunk base).
    lod: full (L trees and anything near the camera), light (S/M trees: fewer cards, a touch bigger), far
    (backdrop trees nobody reaches: few big cards, a decimated trunk)."""
    cm, sm, it_, tt = LOD[lod]
    if kind == "Oak":
        trunk, balls, s = oak_parts(size, seed)
        cards, inner = crown_parts(balls, 4.4 * s * sm, seed, cover=2.6 * cm, inner_tris=it_)
        mat_c = "leaf_oak"
    elif kind == "Birch":
        trunk, balls, s = birch_parts(size, seed)
        cards, inner = crown_parts(balls, 3.4 * s * sm, seed, cover=2.5 * max(cm, 0.8 if lod == "light" else cm),
                                   tone_bias=0.08, inner_tris=it_)
        mat_c = "leaf_birch"
    else:
        trunk, (balls, core), s = fir_parts(size, seed)
        cards, inner = crown_parts(balls, 4.2 * s * sm, seed, cover=3.4 * cm, kind="needle", droop=True,
                                   inner_scale=0.5, aspect=1.25, inner_balls=core, inner_tris=it_)
        mat_c = "needle"
    if kind != "Birch":
        cyl_uv(trunk, around=2.0 if size == "L" else 1.0, v_scale=7.0 * (s if s else 1.0),
               r_axis=(2.2 * 1.4 * s) if kind == "Oak" else None, z_max=(6.8 * s * 0.7) if kind == "Oak" else None)
        bark_shade(trunk, root_h=3.5 * s)
    if tt:
        _decimate(trunk, tt)
    return [(kind + size + "_Trunk", trunk, "bark" if kind != "Birch" else "vc"),
            (kind + size + "_Crown", cards, mat_c), (kind + size + "_CrownInner", inner, "vc")]


def bush_v3(kind="round", seed=1):
    rng = random.Random(seed)
    if kind == "round":
        balls = [((0, 0, 1.9), 2.4)] + [((math.cos(a) * 1.9, math.sin(a) * 1.9, 1.3), rng.uniform(1.5, 1.9))
                                        for a in K.fan_dirs(5, seed, 0.6)]
        name, tb = "BushRound", 0.0
    elif kind == "flower":
        balls = [((0, 0, 1.7), 2.0)] + [((math.cos(a) * 1.6, math.sin(a) * 1.6, 1.1), rng.uniform(1.3, 1.6))
                                        for a in K.fan_dirs(4, seed, 0.6)]
        name, tb = "BushFlower", 0.06
    else:
        balls = [((x, rng.uniform(-0.4, 0.4), 1.1 + rng.uniform(-0.2, 0.3)), rng.uniform(1.4, 1.8))
                 for x in (-3.3, -1.7, 0.0, 1.7, 3.3)]
        balls += [((x, rng.uniform(-0.3, 0.3), 2.0), 1.3) for x in (-1.0, 1.1)]
        name, tb = "BushLow", -0.04
    balls = [(tuple(Vector(b[0]) * 1.5), b[1] * 1.5) for b in balls]
    balls = K.subclumps(balls, rng, per=1, scale=0.45)
    cards, inner = crown_parts(balls, 2.9, seed, cover=1.55, tone_bias=tb, inner_tris=140, clip=0.0)
    out = [(name, cards, "leaf_oak"), (name + "_Inner", inner, "vc")]
    if kind == "flower":
        bm = bmesh.new()
        shell = K.cloud(balls, 600, res=0.5, seed=seed)
        pts = [q for q in surface_samples(shell, 80, rng) if q[1].z > 0.1][:11]
        bpy.data.objects.remove(shell)
        for p, nn in pts:
            c = p + nn * 0.15
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.42,
                                       matrix=Matrix.Translation(c) @ Matrix.Diagonal((1, 1, 0.65, 1)))
        b = K.new_obj("buds", bm)
        K.paint_vertices(b, lambda co, n: L.shade(K.SOLID["blossom"], 0.82 + 0.25 * (0.5 + 0.5 * n.dot(SUN))))
        for p_ in b.data.polygons:
            p_.use_smooth = True
        out.append((name + "_Buds", b, "vc"))
    return out


# ------------------------------------------------------------------------------------------------ giant oak v3

def _remesh(ob, voxel, smooth_iter=6, smooth_f=0.6):
    L.activate(ob)
    m = ob.modifiers.new("rm", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    bpy.ops.object.modifier_apply(modifier=m.name)
    sm = ob.modifiers.new("sm", "SMOOTH")
    sm.factor = smooth_f
    sm.iterations = smooth_iter
    bpy.ops.object.modifier_apply(modifier=sm.name)
    return ob


def _decimate(ob, target):
    n = K.tris(ob)
    if n > target:
        L.activate(ob)
        m = ob.modifiers.new("dec", "DECIMATE")
        m.ratio = target / n
        bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def giant_oak_v3(seed=7, opening_dir=90.0, trunk_tris=9000, card_cover=2.45):
    """Zone wonder, ~90 studs. One seamless bark body (trunk, six buttress roots that run out and sink into the
    ground, five limbs each forking once) made by voxel-remeshing the tubes together and smoothing the joins; deep
    twisting bark ridges displaced into it; moss on upward faces and along the root line. A tall rounded opening
    between two roots facing opening_dir leads into a dark hollow with a worn pale rim. The crown is layered: one
    leaf-card mass per twig tip plus a raised top, separated so the sky shows between the layers."""
    rng = random.Random(seed)
    od = math.radians(opening_dir)
    odv = Vector((math.cos(od), math.sin(od), 0))
    R = 8.0
    path = [Vector((0, 0, -2.0)), Vector((0, 0, 9)), Vector((0.9, -0.5, 20)), Vector((1.5, -0.9, 30)),
            Vector((1.9, -0.6, 38))]
    parts = [L.tube("trunk", path, [R * 1.4, R * 1.0, R * 0.86, R * 0.76, R * 0.64], sides=20, rng=rng,
                    noise_r=0.04, twist=0.0, end="cap")]
    for i, deg in enumerate((38, 96, 150, 210, 264, 322)):
        a = od + math.radians(deg)
        d = Vector((math.cos(a), math.sin(a), 0))
        ln = rng.uniform(16, 22)
        side = Vector((-d.y, d.x, 0)) * rng.uniform(-2.5, 2.5)          # roots curve, not straight spokes
        pts = [d * R * 0.6 + Vector((0, 0, 15.0)), d * (R + 1.6) + Vector((0, 0, 7.0)),
               d * (R + ln * 0.42) + side * 0.5 + Vector((0, 0, 2.0)), d * (R + ln * 0.8) + side + Vector((0, 0, -0.2)),
               d * (R + ln * 1.05) + side * 1.3 + Vector((0, 0, -1.6))]
        parts.append(L.tube("root", pts, [3.8, 3.2, 2.2, 1.4, 0.9], sides=10, rng=rng, noise_r=0.05,
                            squash=[1.0, 1.9, 1.8, 1.5, 1.3], end="cap"))
    tips = []
    for i, a in enumerate(K.fan_dirs(5, seed + 1, 0.4)):
        d = Vector((math.cos(a), math.sin(a), 0))
        base = path[-3] + (path[-1] - path[-3]) * (0.25 + 0.7 * ((i * 0.37) % 1.0))
        mid = base + d * rng.uniform(11, 13) + Vector((0, 0, rng.uniform(12, 15)))
        parts.append(L.tube("limb", K.bend(base - d * 2.0, mid, 3.0, 6), [4.2, 3.6, 3.0, 2.6, 2.3, 2.1], sides=12,
                            rng=rng, noise_r=0.05, end="cap"))
        for sgn in (-1, 1):
            a2 = a + sgn * math.radians(rng.uniform(13, 19))
            d2 = Vector((math.cos(a2), math.sin(a2), 0))
            tip = mid + d2 * rng.uniform(9, 11) + Vector((0, 0, rng.uniform(8, 11)))
            start = mid - (mid - base).normalized() * 2.0
            parts.append(L.tube("twig", K.bend(start, tip, 1.5, 5), [2.2, 1.8, 1.5, 1.25, 1.1], sides=9, rng=rng,
                                end="cap"))
            tips.append(tip)
    body = L.join(parts, "GiantOakBark")
    _remesh(body, 0.5, smooth_iter=8, smooth_f=0.7)
    # bark ridges: spiralling vertical furrows (twist with height), stronger on the trunk and roots
    me = body.data
    tw = 0.045
    for v in me.vertices:
        c = v.co
        ang = math.atan2(c.y, c.x)
        depth = 0.55 if c.z < 40 else 0.3
        r_xy = math.hypot(c.x, c.y)
        if c.z > 38 and r_xy > 6:                                 # limbs: use a coarser, along-axis pattern
            ph = (c.x * 0.9 + c.y * 0.9 + c.z * 0.25)
        else:
            ph = ang * 16 + c.z * tw * 16 + 1.2 * noise.noise(c * 0.08)
        ridge = 0.5 + 0.5 * math.sin(ph)
        ridge = ridge ** 0.6                                     # broad plates, narrow furrows
        v.co = c + v.normal * depth * (ridge - 0.6) + v.normal * 0.4 * noise.noise(c * 0.12)
    me.update()
    _decimate(body, trunk_tris)
    # the hollow: a tall rounded opening between two roots, into a dark cavity
    cb = bmesh.new()
    bmesh.ops.create_icosphere(cb, subdivisions=3, radius=1.0,
                               matrix=Matrix.Translation(odv * (R * 0.95) + Vector((0, 0, 6.0))) @
                               Matrix.Rotation(od, 4, "Z") @ Matrix.Diagonal((R * 1.15, 3.4, 7.6, 1)))
    cutter = K.new_obj("cutter", cb)
    L.tag(body, "bark")
    L.cut(body, cutter, t="hollow")
    me = body.data
    # paint: bark ramp by ridge (furrow dark), sun side lighter, moss on up faces and near the ground, hollow dark,
    # its rim worn pale
    a = K.colour_attr(body)
    tags = [m.name for m in body.data.materials]
    bark_lo, bark_mid, bark_hi = C(54, 40, 38), C(102, 76, 58), C(150, 116, 84)
    moss_lo, moss_hi = C(70, 104, 50), C(132, 160, 70)
    for poly in me.polygons:
        hollow = tags and tags[poly.material_index] == "tag_hollow"
        for li, vi in zip(poly.loop_indices, poly.vertices):
            v = me.vertices[vi]
            c, n = v.co, v.normal
            if hollow:
                dd = (c - (odv * (R * 0.95) + Vector((0, 0, 6.0)))).length
                col = L.mix(C(16, 11, 12), C(42, 28, 24), max(0.0, min(1.0, (dd - 4) / 5)))
            else:
                r_xy = math.hypot(c.x, c.y)
                ang = math.atan2(c.y, c.x)
                ph = ang * 16 + c.z * tw * 16 + 1.2 * noise.noise(c * 0.08)
                ridge = (0.5 + 0.5 * math.sin(ph)) ** 0.6 if not (c.z > 38 and r_xy > 6) else 0.6
                sun = 0.5 + 0.5 * n.dot(SUN)
                t = 0.15 + 0.5 * ridge + 0.3 * sun + 0.06 * noise.noise(c * 0.3)
                col = L.mix(bark_lo, bark_mid, min(1.0, t * 1.4)) if t < 0.72 else L.mix(bark_mid, bark_hi, (t - 0.72) / 0.5)
                moss = 0.0
                if n.z > 0.3:
                    moss = max(moss, (n.z - 0.3) / 0.5)
                if c.z < 3.0:
                    moss = max(moss, (3.0 - c.z) / 3.0 * 0.9)
                moss *= _smoothstep(-0.2, 0.25, noise.noise(c * 0.11 + Vector((3.1, 0, 0))))
                if moss > 0:
                    mc = L.mix(moss_lo, moss_hi, 0.3 + 0.6 * sun)
                    col = L.mix(col, mc, min(1.0, moss))
                # worn rim of the opening
                rel = c - (odv * (R * 0.95) + Vector((0, 0, 6.0)))
                lr = Vector((rel.dot(Vector((-odv.y, odv.x, 0))) / (R * 1.15), rel.dot(odv) / 3.4, rel.z / 7.6)).length
                if lr < 1.35 and abs(rel.dot(odv)) < 6:
                    col = L.mix(col, C(150, 118, 86), max(0.0, 1.0 - (lr - 1.0) / 0.35) * 0.6)
            a.data[li].color = (col[0], col[1], col[2], 1.0)
        poly.use_smooth = True
    body.data.materials.clear()
    # layered crown: masses at the twig tips (separate, sky between them) + a raised top
    masses = []
    for i, tip in enumerate(tips):
        out_ = Vector((tip.x, tip.y, 0)).normalized()
        bl = [((tip + Vector((0, 0, 3)) + out_ * 2).to_tuple(), rng.uniform(13, 15))]
        for k in range(3):
            o = Vector((rng.uniform(-9, 9), rng.uniform(-9, 9), rng.uniform(-3, 4)))
            bl.append(((tip + o).to_tuple(), rng.uniform(9, 11)))
        masses.append(bl)
    top = Vector((1.9, -0.6, 72))
    masses.append([(top.to_tuple(), 17, (1.3, 1.3, 0.8))] +
                  [((top + Vector((math.cos(a) * 12, math.sin(a) * 12, -2))).to_tuple(), 11) for a in K.fan_dirs(5, seed + 9)])
    cards_all, inner_all = [], []
    for i, bl in enumerate(masses):
        core = list(bl)
        bl = K.subclumps(bl, rng, per=2, scale=0.4, up=0.3, sink=0.7)
        c_, in_ = crown_parts(bl, 8.0, seed + 100 + i, cover=card_cover, inner_tris=170, tone_bias=0.02,
                              inner_balls=core, inner_scale=0.45)
        cards_all.append(c_)
        inner_all.append(in_)
    cards = L.join(cards_all, "GiantOakCrown")
    inner = L.join(inner_all, "GiantOakCrownInner")
    return [("GiantOak_Bark", body, "vc"), ("GiantOak_Crown", cards, "leaf_oak"),
            ("GiantOak_CrownInner", inner, "vc")]


# ------------------------------------------------------------------------------------------------ cliff v3

def _bevel(ob, width=0.45):
    L.activate(ob)
    m = ob.modifiers.new("bv", "BEVEL")
    m.width = width
    m.segments = 1
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(35)
    bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def cliff_v3(kind="wall", seed=1, top_turf=True):
    """Big vertical rock masses, not layers: 3-5 tall rounded-box slabs side by side, each its own height and lean,
    a deep crack between neighbours, one or two masses split once by a strong slanted fracture, a step-back ledge.
    Bevelled edges, painted rock texture (box UV, vertical masses), vertex AO (cracks and feet dark, lips warm).
    A separate turf cap on the top with a jagged skirt that drapes over the lip. Face +y, pivot bottom centre."""
    rng = random.Random(seed)
    W, Ht, D = {"wall": (16, 14, 9), "wallb": (16, 14, 9), "tall": (16, 26, 10), "corner": (13, 14, 13),
                "spur": (12, 43, 12)}[kind]
    bm = bmesh.new()
    nm = 2 if W < 14 else 3
    if kind == "spur":
        nm = 4
    cuts = sorted(rng.uniform(-0.3, 0.3) * W + (i + 1 - nm / 2) * W / nm for i in range(nm - 1))
    edges = [-W / 2] + cuts + [W / 2]
    for i, (x0, x1) in enumerate(zip(edges, edges[1:])):
        w = (x1 - x0) / 2 + 0.7
        x = (x0 + x1) / 2
        h = Ht * (rng.uniform(0.82, 1.0) if i % 2 == 0 else rng.uniform(0.9, 1.04))
        if kind == "spur":                                         # viewpoint: one flat even top, no steps
            h = Ht
            w *= 1.05
        dy = rng.uniform(-1.2, 0.6)
        d = D * 0.5 * rng.uniform(0.85, 1.0)
        if kind != "spur" and rng.random() < 0.3 and h > 12:                         # one strong fracture: two stacked blocks
            zf = h * rng.uniform(0.4, 0.62)
            K.hull_stone(bm, (x, dy, zf / 2), (w, d, zf * 0.52), rng, n=24, flat_top=0.12, flat_bot=0.0, squeeze=0.04,
                         boxy=0.36)
            K.hull_stone(bm, (x + rng.uniform(-0.5, 0.5), dy - rng.uniform(0.4, 1.4), zf + (h - zf) / 2 + 0.15),
                         (w * rng.uniform(0.9, 1.0), d * 0.94, (h - zf) * 0.53), rng, n=24, flat_top=0.12,
                         flat_bot=0.0, squeeze=0.04, boxy=0.36)
        else:
            K.hull_stone(bm, (x, dy, h / 2), (w, d, h * 0.52), rng, n=26, flat_top=0.4 if kind == "spur" else 0.12,
                         flat_bot=0.0, squeeze=0.04, boxy=0.36)
    if kind == "corner":
        K.hull_stone(bm, (-W / 2 + 3.2, D / 2 - 2.8, Ht * 0.47), (3.8, 3.6, Ht * 0.5), rng, n=30, boxy=0.55,
                     flat_top=0.0, flat_bot=0.0)
    if kind in ("wall", "wallb", "tall"):                        # a low ledge boulder at the foot, a step-back
        K.hull_stone(bm, (rng.uniform(-W * 0.3, W * 0.3), D * 0.32, Ht * 0.12), (W * 0.22, 2.2, Ht * 0.14), rng, n=24,
                     boxy=0.6, flat_top=0.3, flat_bot=0.0)
    rock = K.new_obj("cliff", bm)
    L.clip_ground(rock, 0.0)
    _bevel(rock, 0.3)
    K.finish(rock, "Cliff" + kind.capitalize(), smooth=False)
    me = rock.data
    zs = [v.co.z for v in me.vertices]
    top = max(zs)
    for p_ in me.polygons:
        p_.use_smooth = False
    box_uv(rock, 14.0)
    # vertex AO / warmth (multiplies the rock texture): feet and overhangs dark-cool, sunlit lips warm
    a = K.colour_attr(rock)
    for poly in me.polygons:
        n = poly.normal
        for li, vi in zip(poly.loop_indices, poly.vertices):
            c = me.vertices[vi].co
            hz = c.z / max(top, 1e-3)
            f = 0.68 + 0.3 * hz + 0.08 * noise.noise(c * 0.2)
            if n.z < -0.2:
                f -= 0.22
            if abs(n.x) > 0.75 and abs(n.y) < 0.5:                 # side faces of a mass (inside the cracks)
                f -= 0.16
            col = (min(1, f * 1.04), min(1, f * 1.0), min(1, f * 0.97 + 0.04 * (1 - hz)))
            a.data[li].color = (col[0], col[1], col[2], 1.0)
    out = [("Cliff" + kind.capitalize(), rock, "rock")]
    if top_turf:
        out.append(("Cliff" + kind.capitalize() + "_Turf", turf_cap(rock, seed, top, flat=kind == "spur"), "vc"))
    return out


def flat_cap(rock, seed, top):
    """Viewpoint floor: one flat polygon over the outline of the top (2D hull of the top faces) and one jagged skirt
    round its rim, so there are no grooves between the rock masses."""
    rng = random.Random(seed + 6)
    me = rock.data
    pts = [Vector((v.co.x, v.co.y)) for v in me.vertices if v.co.z > top - 1.5]
    pts = sorted(set((round(p.x, 2), round(p.y, 2)) for p in pts))

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    hull = lower[:-1] + upper[:-1]
    bm = bmesh.new()
    cx = sum(p[0] for p in hull) / len(hull)
    cy = sum(p[1] for p in hull) / len(hull)
    ring = [bm.verts.new((p[0] + (p[0] - cx) * 0.03, p[1] + (p[1] - cy) * 0.03, top + 0.18)) for p in hull]
    bm.faces.new(ring)
    low = []
    for i, v in enumerate(ring):
        o = Vector((v.co.x - cx, v.co.y - cy, 0)).normalized()
        low.append(bm.verts.new(v.co + o * 0.3 + Vector((0, 0, -(rng.uniform(0.5, 1.0) if i % 2 else rng.uniform(1.2, 2.2))))))
    for i in range(len(ring)):
        j = (i + 1) % len(ring)
        bm.faces.new((ring[j], ring[i], low[i], low[j]))
    ob = K.new_obj("turf", bm)
    K.paint_vertices(ob, lambda co, n: L.mix(C(78, 116, 56), C(150, 184, 78),
                                            max(0.0, min(1.0, 0.55 + 0.25 * (co.z - top) + 0.2 * noise.noise(co * 0.3)))))
    return ob


def clear_custom_normals(ob):
    me = ob.data
    for nm in ("custom_normal",):
        if nm in me.attributes:
            me.attributes.remove(me.attributes[nm])
    try:
        bpy.context.view_layer.objects.active = ob
        with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except Exception:
        pass


def turf_cap(rock, seed, top, flat=False):
    """Grass on the top faces plus a jagged skirt hanging over every outer lip (geometry, no alpha)."""
    if flat:
        return flat_cap(rock, seed, top)
    rng = random.Random(seed + 5)
    bm = bmesh.new()
    bm.from_mesh(rock.data)
    kill = [f for f in bm.faces if f.normal.z < 0.55 or f.calc_center_median().z < top - 4.0]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    for v in bm.verts:
        v.co.z = top + 0.18 if flat else v.co.z + 0.18           # flat: one level viewpoint floor
    # ragged fringe over the lip: the rim is cut into ~0.6-stud steps, then two rings hang from it -- first out and
    # a little down (the grass rolls over the edge), then down by a smoothly varying length (tufts, not triangles)
    bnd = [e for e in bm.edges if e.is_boundary]
    for e in bnd:
        pass
    long_ = [e for e in bnd if e.calc_length() > 1.4]
    for e in long_:
        bmesh.ops.subdivide_edges(bm, edges=[e], cuts=min(5, int(e.calc_length() / 1.2)))
    bnd = [e for e in bm.edges if e.is_boundary]
    cx = sum(v.co.x for v in bm.verts) / max(1, len(bm.verts))
    cy = sum(v.co.y for v in bm.verts) / max(1, len(bm.verts))

    def outward(v):
        o = Vector((v.co.x - cx, v.co.y - cy, 0))
        return o.normalized() if o.length > 1e-3 else Vector((0, 1, 0))
    res = bmesh.ops.extrude_edge_only(bm, edges=bnd)
    ring1 = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
    for v in ring1:
        v.co += outward(v) * 0.32 + Vector((0, 0, -0.35))
    e1 = [g for g in res["geom"] if isinstance(g, bmesh.types.BMEdge) and g.is_boundary]
    res2 = bmesh.ops.extrude_edge_only(bm, edges=e1)
    ring2 = [g for g in res2["geom"] if isinstance(g, bmesh.types.BMVert)]
    for v in ring2:
        k = noise.noise(v.co * 0.9 + Vector((seed * 1.7, 0, 0)))          # smooth along the rim: tufts
        drop = 0.5 + 1.1 * (0.5 + 0.5 * k) + rng.uniform(0.0, 0.5) + (rng.uniform(0.6, 1.2) if rng.random() < 0.15 else 0)
        v.co += outward(v) * 0.12 + Vector((0, 0, -drop))
    skirt = set(ring1) | set(ring2)                               # hanging faces must face out, away from the rock
    flip = []
    for f in bm.faces:
        if any(v in skirt for v in f.verts):
            f.normal_update()
            c = f.calc_center_median()
            o = Vector((c.x - cx, c.y - cy, 0))
            if o.length > 1e-3 and f.normal.dot(o.normalized()) < 0:
                flip.append(f)
    if flip:
        bmesh.ops.reverse_faces(bm, faces=flip)
    ob = K.new_obj("turf", bm)
    clear_custom_normals(ob)                                      # copied from the rock; new fringe loops had none
    K.paint_vertices(ob, lambda co, n: L.mix(C(78, 116, 58), C(146, 180, 80),
                                            max(0.0, min(1.0, 0.3 + 0.45 * (co.z - (top - 2.5)) / 2.5 +
                                                         0.2 * (0.5 + 0.5 * n.dot(SUN)) +
                                                         0.1 * noise.noise(co * 0.4)))))
    for p_ in ob.data.polygons:
        p_.use_smooth = True
    return ob


# ------------------------------------------------------------------------------------------------ waterfall v3

def _sheet(bm, uvl, width, drop, out, depth, x_off, seed, ny=16, nx=6, widen=0.22, v_scale=10.0, u_off=0.0):
    rng = random.Random(seed)
    rows = []
    for j in range(ny + 1):
        f = j / ny
        y = depth + out * (1 - (1 - f) ** 2.4)
        z = drop * (1 - f) + 0.2
        w = width * (1 + widen * f)
        e0 = 0.12 * noise.noise(Vector((seed * 1.7, f * 3.0, 0)))
        e1 = 0.12 * noise.noise(Vector((seed * 2.3, f * 3.0, 5)))
        row = []
        for i in range(nx + 1):
            t = i / nx
            x = x_off + (-0.5 - e0 + t * (1 + e0 + e1)) * w
            yy_ = y + 0.25 * math.sin(t * 3.1) * (0.4 + f)
            row.append((bm.verts.new((x, yy_, z)), (u_off + t * w / 6.0, f * drop / v_scale)))
        rows.append(row)
    for j in range(ny):
        for i in range(nx):
            q = (rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i])
            f = bm.faces.new([q_[0] for q_ in q])
            for loop, (vv, uv) in zip(f.loops, q):
                loop[uvl].uv = uv


def waterfall_v3(drop=35.0, width=9.0, seed=1):
    """Layered falls: 4 thin sheets (back wide and pale, front narrow and bright) with streak texture whose gaps
    let the layers and the cliff show through; broken jittered edges; foam: churn cards at the foot, two broken
    rings on the pool, a streak patch drifting off; mist puffs rising; dark wet rocks at the lip and foot."""
    rng = random.Random(seed)
    out = []
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    for k, (wf, dep, ox, ou) in enumerate([(1.05, -0.4, 0.0, 2.2), (0.8, 0.2, -0.12, 2.7), (0.55, 0.7, 0.18, 3.1),
                                           (0.35, 1.1, -0.2, 3.4)]):
        _sheet(bm, uvl, width * wf, drop, ou, dep, ox * width, seed + k * 11, u_off=k * 0.37)
    sheets = K.new_obj("sheets", bm)
    for p_ in sheets.data.polygons:
        p_.use_smooth = True
    out.append(("Waterfall_Sheets", sheets, "water"))
    # foam and mist cards
    fb = bmesh.new()
    fuv = fb.loops.layers.uv.new("UVMap")
    foot = Vector((0, 3.4, 0.0))
    for i in range(16):                                    # churn: upright-ish cards round the impact
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0.0, width * 0.55)
        c = foot + Vector((math.cos(a) * r, math.sin(a) * r * 0.6, rng.uniform(0.2, 1.4)))
        nrm = Vector((math.cos(a), math.sin(a) * 0.6 - 0.4, 0.35)).normalized()
        up = (Vector((0, 0, 1)) - nrm * nrm.z).normalized()
        tile_quad(fb, fuv, c, up.cross(nrm).normalized(), up, rng.uniform(3.2, 5.0), rng.uniform(2.2, 3.4), 0, base=0.3)
    for i, (rr, h) in enumerate([(width * 1.15, 0.12), (width * 1.8, 0.08)]):   # broken rings on the water
        c = foot + Vector((0, 0.8, h))
        tile_quad(fb, fuv, c - Vector((0, rr * 0.5, 0)), Vector((1, 0, 0)), Vector((0, 1, 0)), rr * 1.0, rr * 1.0, 1,
                  base=0.0)
    tile_quad(fb, fuv, foot + Vector((width * 0.2, width * 1.0, 0.1)), Vector((1, 0, 0)), Vector((0, 1, 0)),
              width * 1.1, width * 1.4, 3, base=0.0)
    foam = K.new_obj("foam", fb)
    out.append(("Waterfall_Foam", foam, "foam"))
    mb = bmesh.new()
    muv = mb.loops.layers.uv.new("UVMap")
    for i in range(7):
        c = foot + Vector((rng.uniform(-width * 0.6, width * 0.6), rng.uniform(0.5, 3.0), rng.uniform(1.0, 6.0)))
        s = rng.uniform(6, 10)
        tile_quad(mb, muv, c, Vector((1, 0, 0)), Vector((0, 0.25, 1)).normalized(), s, s, 2, base=0.5)
    mist = K.new_obj("mist", mb)
    out.append(("Waterfall_Mist", mist, "mist"))
    wb = bmesh.new()
    for sx in (-1, 1):
        K.hull_stone(wb, (sx * (width * 0.6 + 1.8), 0.4, drop - 0.6), (2.4, 2.4, 1.9), rng, n=20, flat_top=0.3)
        K.hull_stone(wb, (sx * (width * 0.75 + 2.6), 3.8, 0.4), (2.6, 2.4, 1.7), rng, n=20, flat_top=0.3)
    K.hull_stone(wb, (width * 0.25, 7.0, 0.1), (1.6, 1.4, 0.9), rng, n=14, flat_top=0.3)
    wr = K.new_obj("wetrock", wb)
    _bevel(wr, 0.25)
    K.paint_faces(wr, lambda co, n: K.ramp(K.PAL["wet"], 0.15 + 0.5 * (0.5 + 0.5 * n.dot(SUN)) + 0.25 * max(n.z, 0)))
    K.flat(wr)
    out.append(("Waterfall_Rocks", wr, "vc"))
    return out


# ------------------------------------------------------------------------------------------------ light v3

def world_v3(scene, sun_dir=(0.62, -0.55, 0.36), sun_energy=3.2):
    """Warm low sun, cool sky fill, a painted-looking sky with soft clouds (render only; in game a skybox)."""
    scene.render.engine = "BLENDER_EEVEE"
    w = bpy.data.worlds.new("sky_v3")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    grad = nt.nodes.new("ShaderNodeValToRGB")
    els = grad.color_ramp.elements
    els[0].position, els[0].color = 0.0, (0.86, 0.80, 0.72, 1)        # warm horizon
    els[1].position, els[1].color = 0.32, (0.16, 0.42, 0.86, 1)
    e = els.new(0.08)
    e.color = (0.50, 0.66, 0.88, 1)
    nt.links.new(sep.outputs["Z"], grad.inputs[0])
    # clouds: a stretched soft noise, thresholded into broad puffs, only above the horizon
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 2.2
    nz.inputs["Detail"].default_value = 2.0
    nz.inputs["Roughness"].default_value = 0.45
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.0, 1.0, 3.2)
    nt.links.new(tc.outputs["Generated"], mp.inputs[0])
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    cr = nt.nodes.new("ShaderNodeMapRange")
    cr.inputs["From Min"].default_value = 0.52
    cr.inputs["From Max"].default_value = 0.66
    nt.links.new(nz.outputs["Fac"], cr.inputs["Value"])
    hz = nt.nodes.new("ShaderNodeMapRange")
    hz.inputs["From Min"].default_value = 0.02
    hz.inputs["From Max"].default_value = 0.16
    nt.links.new(sep.outputs["Z"], hz.inputs["Value"])
    mm = nt.nodes.new("ShaderNodeMath")
    mm.operation = "MULTIPLY"
    nt.links.new(cr.outputs[0], mm.inputs[0])
    nt.links.new(hz.outputs[0], mm.inputs[1])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(mm.outputs[0], mix.inputs["Factor"])
    nt.links.new(grad.outputs[0], mix.inputs[6])
    mix.inputs[7].default_value = (1.0, 0.97, 0.92, 1)
    nt.links.new(mix.outputs[2], bg.inputs[0])
    bg.inputs[1].default_value = 1.0
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = sun_energy
    sun.data.color = (1.0, 0.86, 0.66)                       # warm low morning sun
    sun.data.angle = math.radians(2.0)
    sun.rotation_euler = Vector(sun_dir).normalized().to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    for attr, val in (("taa_render_samples", 64), ("use_shadows", True), ("shadow_ray_count", 2),
                      ("use_gtao", True), ("gtao_distance", 2.0), ("fast_gi_method", "GLOBAL_ILLUMINATION")):
        try:
            setattr(scene.eevee, attr, val)
        except (AttributeError, TypeError):
            pass
    return sun


def haze(mat, colour=(0.74, 0.80, 0.88), dist=520.0, start=40.0, amount=0.85):
    """Aerial haze: mixes the surface to a pale blue with view distance (same idea as nature_slice.haze_material)."""
    import nature_slice as S
    S.haze_material(mat, fog=colour, dist=dist, start=start)
    nt = mat.node_tree
    for n in nt.nodes:
        if n.type == "MATH" and n.operation == "MULTIPLY" and abs(n.inputs[1].default_value - 0.8) < 1e-6:
            n.inputs[1].default_value = amount


# ------------------------------------------------------------------------------------------------ test scenes

def ground_disc(r=90, step=1.5):
    bm = bmesh.new()
    n = int(2 * r / step)
    vs = {}
    for j in range(n + 1):
        for i in range(n + 1):
            x, y = -r + i * step, -r + j * step
            z = 0.25 * noise.noise(Vector((x / 9.0, y / 9.0, 1.3))) + max(0.0, (y - 30) * 0.12)
            vs[(i, j)] = bm.verts.new((x, y, z))
    for j in range(n):
        for i in range(n):
            bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
    ob = K.new_obj("ground", bm)
    tones = [C(110, 160, 70), C(132, 176, 78), C(100, 148, 66)]

    def fn(co, n):
        g = 0.5 + 0.5 * noise.noise(Vector((co.x / 14.0, co.y / 14.0, 3.0)))
        c = L.mix(tones[0], tones[1], g)
        return L.mix(c, tones[2], 0.5 * max(0.0, noise.noise(Vector((co.x / 6.0, co.y / 6.0, 8.0)))))
    K.paint_vertices(ob, fn)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def put(ob, loc, mat=None, yaw=0.0):
    ob.location = loc
    ob.rotation_euler = (0, 0, yaw)
    if mat is not None and not ob.data.materials:
        ob.data.materials.append(mat)
    return ob


def test_foliage(out_dir):
    L.reset(3)
    scene = bpy.context.scene
    vc = K.render_material()
    atlas = leaf_atlas()
    leaf_mat = tex_material("leafcards", atlas, alpha_clip=True)
    g = put(ground_disc(), (0, 0, 0), vc)
    bark_mat = tex_material("bark", bark_texture(), use_vc=False)
    tA, cA, iA = oak_A("M", 12, leaf_mat)
    tB, cB, iB = oak_B("M", 12)
    for t_ in (tA, tB):
        box_uv(t_, 5.0)
        t_.data.materials.append(bark_mat)
    for o in (tA, iA, tB, cB, iB):
        if not o.data.materials:
            o.data.materials.append(vc)
    for o in (tA, cA, iA):
        o.location = (-14, 6, 0)
    for o in (tB, cB, iB):
        o.location = (14, 6, 0)
    bAc, bAi = bush_A(leaf_mat)
    bBc, bBi = bush_B()
    for o in (bAi, bBc, bBi):
        o.data.materials.append(vc)
    for o in (bAc, bAi):
        o.location = (-7, -6, 0)
    for o in (bBc, bBi):
        o.location = (21, -6, 0)
    f = K.scale_figure()
    f.data.materials.append(vc)
    f.location = (3.5, -4, 0)
    f.rotation_euler = (0, 0, math.radians(200))
    for m in (vc, leaf_mat, bark_mat):
        haze(m, dist=700.0, start=60.0)
    world_v3(scene)
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1080
    cam = K.camera(scene, Vector((0, -34, 5.5)), Vector((0, 6, 11.5)), lens=24)
    cam.data.clip_start = 0.2
    scene.render.filepath = os.path.join(out_dir, "v3-foliage-AB.png")
    bpy.ops.render.render(write_still=True)
    # close-up of A's crown edge
    K.camera(scene, Vector((-6, -14, 9.0)), Vector((-14, 6, 15)), lens=30)
    scene.render.filepath = os.path.join(out_dir, "v3-foliage-A-close.png")
    bpy.ops.render.render(write_still=True)
    K.camera(scene, Vector((22, -14, 9.0)), Vector((14, 6, 15)), lens=30)
    scene.render.filepath = os.path.join(out_dir, "v3-foliage-B-close.png")
    bpy.ops.render.render(write_still=True)
    lines = ["A oak M: trunk %d + cards %d (%d cards) + inner %d = %d tris" % (
        K.tris(tA), K.tris(cA), len(cA.data.polygons), K.tris(iA), K.tris(tA) + K.tris(cA) + K.tris(iA)),
        "B oak M: trunk %d + pads %d + inner %d = %d tris" % (K.tris(tB), K.tris(cB), K.tris(iB),
                                                          K.tris(tB) + K.tris(cB) + K.tris(iB)),
        "A bush: cards %d + inner %d = %d" % (K.tris(bAc), K.tris(bAi), K.tris(bAc) + K.tris(bAi)),
        "B bush: pads %d + inner %d = %d" % (K.tris(bBc), K.tris(bBi), K.tris(bBc) + K.tris(bBi)),
        "leaf atlas %dx%d RGBA (4 tone tiles)" % tuple(atlas.size)]
    with open(os.path.join(out_dir, "v3-foliage-stats.txt"), "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("\n".join("STAT " + s for s in lines))


FLOWER = {   # petals (5+, never 4), petal length, head height, base / tip colour, centre colour, heads
    "daisy": (7, 0.30, 1.25, C(222, 222, 214), C(252, 250, 244), C(236, 186, 52), 5),
    "butter": (5, 0.20, 1.05, C(222, 168, 28), C(252, 222, 80), C(200, 150, 30), 6),
    "blue": (5, 0.19, 1.15, C(70, 96, 196), C(130, 156, 236), C(236, 226, 160), 6),
    "pink": (6, 0.25, 1.3, C(208, 104, 150), C(246, 170, 200), C(244, 214, 120), 5),
    "lavender": (0, 0.0, 1.5, C(120, 96, 176), C(170, 146, 214), C(0, 0, 0), 5),
    "poppy": (5, 0.30, 1.35, C(198, 64, 44), C(240, 112, 80), C(50, 40, 36), 4),
}


def flower_v3(kind="daisy", seed=1):
    """Small natural clump of real flowers (~110-140 tris, vertex colour, no alpha, DoubleSided in Roblox):
    a few low leaves, thin curved stems of mixed height, and heads of 5+ separate petals around a centre, cupped
    and tilted a little. Sizes kept small (head about 0.4-0.6 studs across) so they read as accents."""
    rng = random.Random(seed)
    npet, plen, H, c0, c1, cc, nheads = FLOWER[kind]
    bm = bmesh.new()
    for i in range(3):                                                 # low leaves
        a = rng.uniform(0, 2 * math.pi)
        r = 0.25 * math.sqrt(rng.random())
        K.blade_strip(bm, (math.cos(a) * r, math.sin(a) * r, -0.05), H * rng.uniform(0.28, 0.45), 0.16,
                      Vector((math.cos(a), math.sin(a), 0)), 0.6, 1)
    heads = []
    for i in range(nheads):
        a = rng.uniform(0, 2 * math.pi)
        r = 0.55 * math.sqrt(rng.random())
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.05))
        h = H * rng.uniform(0.65, 1.1)
        K.blade_strip(bm, base, h, 0.045, Vector((math.cos(a), math.sin(a), 0)), 0.18, 1)
        heads.append((base + Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, h)), a))
    stems = K.new_obj("stems", bm)
    K.paint_vertices(stems, lambda co, n: K.ramp(K.PAL["grass"], 0.1 + 0.75 * co.z / H))
    parts = [stems]
    for c, a in heads:
        hb = bmesh.new()
        tilt = Matrix.Rotation(rng.uniform(0.15, 0.4), 3, Vector((-math.sin(a), math.cos(a), 0)))
        up = tilt @ Vector((0, 0, 1))
        if kind == "lavender":                                         # spike of small bud rings
            for k in range(4):
                z = c + up * (k * 0.13)
                rr = 0.09 * (1 - k * 0.18)
                ring = [hb.verts.new(z + tilt @ Vector((math.cos(t) * rr, math.sin(t) * rr, 0)))
                        for t in [j * 2 * math.pi / 5 + k * 0.6 for j in range(5)]]
                tipv = hb.verts.new(z + up * 0.16)
                for j in range(5):
                    hb.faces.new((ring[j], ring[(j + 1) % 5], tipv))
        else:
            s_ = rng.uniform(0.85, 1.15)
            rc = plen * 0.32 * s_
            cen = hb.verts.new(c + up * 0.04)
            rim = [hb.verts.new(c + tilt @ Vector((math.cos(t) * rc, math.sin(t) * rc, 0)))
                   for t in [j * 2 * math.pi / 6 for j in range(6)]]
            for j in range(6):
                hb.faces.new((cen, rim[j], rim[(j + 1) % 6]))
            off = rng.uniform(0, 2 * math.pi)
            cup = 0.35 if kind in ("butter", "poppy") else 0.12
            for j in range(npet):
                t = off + j * 2 * math.pi / npet
                d = tilt @ Vector((math.cos(t), math.sin(t), 0))
                sd = tilt @ Vector((-math.sin(t), math.cos(t), 0))
                L_ = plen * s_ * rng.uniform(0.9, 1.1)
                w = L_ * (0.42 if npet <= 6 else 0.26)
                p0 = c + d * rc * 0.7
                pm = c + d * (rc + L_ * 0.55) + up * (L_ * cup * 0.6)
                pt = c + d * (rc + L_) + up * (L_ * cup)
                q = [hb.verts.new(p0 - sd * w * 0.35), hb.verts.new(pm - sd * w), hb.verts.new(pt),
                     hb.verts.new(pm + sd * w), hb.verts.new(p0 + sd * w * 0.35)]
                hb.faces.new((q[0], q[1], q[2], q[3], q[4]))
        h = K.new_obj("head", hb)
        K.paint_vertices(h, lambda co, n, c=c: cc if (co - c).length < plen * 0.36 and kind != "lavender"
                         else L.mix(c0, c1, max(0.0, min(1.0, ((co - c).length - plen * 0.3) / max(plen, 0.15)))))
        parts.append(h)
    name = {"daisy": "FlowersDaisy", "butter": "FlowersButtercup", "lavender": "FlowersLavender",
            "poppy": "FlowersPoppy", "pink": "FlowersPink", "blue": "FlowersBlue"}[kind]
    ob = K.finish(K.join_all(parts, name), name)
    return [(name, ob, "vc")]


def test_oak(out_dir):
    """Draft check of the oak fixes: L and M oak, side view and from below (small, few samples)."""
    L.reset(3)
    scene = bpy.context.scene
    put(ground_disc(), (0, 0, 0), mat_for("vc"))
    place(tree_v3("Oak", "L", 13), (-12, 8, 0))
    place(tree_v3("Oak", "M", 12, "light"), (16, 4, 0))
    place(tree_v3("Birch", "M", 22, "light"), (34, 10, 0))
    place(cliff_v3("wall", 3), (-40, 14, 0), yaw=0.0)
    for i, k in enumerate(("daisy", "butter", "blue", "pink", "lavender", "poppy")):
        place(flower_v3(k, 81 + i), (-1.5 + i * 1.4, -9, 0))
    f = K.scale_figure()
    f.data.materials.append(mat_for("vc"))
    f.location = (3, -6, 0)
    world_v3(scene)
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    try:
        scene.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    if os.environ.get("G_ONLY") != "cliff":
        render_view(scene, out_dir, "v3b-oak-side", (2, -44, 8), (2, 6, 13), 24)
        render_view(scene, out_dir, "v3b-oak-below", (-6, -2, 2.0), (-12, 8, 22), 18)
    render_view(scene, out_dir, "v3b-cliff", (-34, -6, 6), (-40, 14, 7), 30)
    if os.environ.get("G_ONLY") != "cliff":
        render_view(scene, out_dir, "v3b-flowers", (2.0, -14.5, 2.2), (2.0, -9, 0.7), 40)
    print("STAT flowers %s" % [(k, K.tris(flower_v3(k, 81)[0][1])) for k in FLOWER])
    print("STAT oakL %s" % [(n, K.tris(o)) for n, o, _ in tree_v3("Oak", "L", 13)])


MATS = {}
HAZE = (650.0, 70.0)


def mat_for(key):
    if key in MATS:
        return MATS[key]
    if key == "vc":
        m = K.render_material()
    elif key == "leaf_oak":
        m = tex_material("leaf_oak", leaf_atlas(), alpha_clip=True, tint=(0.84, 0.93, 0.84))
    elif key == "leaf_birch":
        m = tex_material("leaf_birch", leaf_atlas(), alpha_clip=True, tint=(0.96, 1.0, 0.80))
    elif key == "needle":
        m = tex_material("needle", needle_atlas(), alpha_clip=True)
    elif key == "bark":
        m = tex_material("bark", bark_texture(), use_vc=True)
    elif key == "rock":
        m = tex_material("rock", rock_texture(), use_vc=True)
    elif key == "water":
        m = tex_material("water", water_texture(), blend=True, rough=0.2)
    elif key in ("foam", "mist"):
        m = tex_material("foam", foam_atlas(), blend=True, rough=0.6)
    MATS[key] = m
    haze(m, dist=HAZE[0], start=HAZE[1])
    return m


def place(parts, loc, yaw=0.0, scale=1.0):
    objs = []
    for name, ob, key in parts:
        if not ob.data.materials:
            ob.data.materials.append(mat_for(key))
        ob.location = loc
        ob.rotation_euler = (0, 0, yaw)
        ob.scale = (scale, scale, scale)
        objs.append(ob)
    return objs


def instance(parts, loc, yaw=0.0, scale=1.0):
    objs = []
    for name, ob, key in parts:
        if not ob.data.materials:
            ob.data.materials.append(mat_for(key))
        o = bpy.data.objects.new(name + "_i", ob.data)
        bpy.context.scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (0, 0, yaw)
        o.scale = (scale, scale, scale)
        objs.append(o)
    return objs


def wonder_ground(r=260, step=2.0):
    bm = bmesh.new()
    n = int(2 * r / step)
    vs = {}

    def h(x, y):
        z = 0.35 * noise.noise(Vector((x / 11.0, y / 11.0, 1.3)))
        z += 26.0 * _sm(60.0, 67.0, y) * (1 - _sm(40.0, 48.0, abs(x - 8) - 30)) if False else 0.0
        if y > 72 and abs(x) < 40:
            z = 26.0 + 0.4 * noise.noise(Vector((x / 9.0, y / 9.0, 2.0)))
        elif y > 72:
            z = 26.0 * max(0.0, 1 - (abs(x) - 40) / 30) + 0.5 * noise.noise(Vector((x / 9.0, y / 9.0, 2.0)))
        d = math.hypot(x - 8, (y - 54) * 1.3)
        if d < 16:
            z = min(z, -1.6 + 1.6 * (d / 16) ** 3)
        z += 18 * _sm(150, 240, math.hypot(x, y)) * (0.6 + 0.4 * noise.noise(Vector((x / 60, y / 60, 4))))
        return z
    for j in range(n + 1):
        for i in range(n + 1):
            x, y = -r + i * step, -r + j * step
            vs[(i, j)] = bm.verts.new((x, y, h(x, y)))
    for j in range(n):
        for i in range(n):
            bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
    ob = K.new_obj("ground", bm)
    tones = [C(122, 172, 72), C(158, 196, 84), C(82, 134, 70), C(190, 188, 98)]

    def fn(co, nn):
        g = 0.5 + 0.5 * noise.noise(Vector((co.x / 18.0, co.y / 18.0, 3.0)))
        c = L.mix(tones[0], tones[1], g)
        c = L.mix(c, tones[2], 0.6 * max(0.0, noise.noise(Vector((co.x / 8.0, co.y / 8.0, 8.0)))))
        c = L.mix(c, tones[3], 0.5 * max(0.0, noise.noise(Vector((co.x / 30.0, co.y / 30.0, 11.0))) - 0.1))
        if co.z < -0.2:
            c = L.mix(C(230, 208, 156), C(150, 140, 110), min(1.0, -co.z / 1.6))
        if nn.z < 0.75:
            c = L.mix(c, C(142, 134, 122), 0.7)
        return c
    K.paint_vertices(ob, fn)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def _sm(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def figure_at(x, y, z, yaw):
    f = K.scale_figure()
    f.data.materials.append(mat_for("vc"))
    f.location = (x, y, z)
    f.rotation_euler = (0, 0, math.radians(yaw))
    return f


def render_view(scene, out_dir, name, eye, target, lens):
    cam = K.camera(scene, Vector(eye), Vector(target), lens=lens)
    cam.data.clip_start = 0.3
    scene.render.filepath = os.path.join(out_dir, name + ".png")
    bpy.ops.render.render(write_still=True)


def test_wonders(out_dir):
    """Giant oak v3, a cliff section with the layered waterfall, the three tree kinds and bushes, v3 light."""
    L.reset(5)
    scene = bpy.context.scene
    g = wonder_ground()
    g.data.materials.append(mat_for("vc"))
    stats = []

    def note(parts, label):
        t = sum(K.tris(o) for _, o, _ in parts)
        stats.append("%s: %s = %d tris" % (label, " + ".join("%s %d" % (n.split("_")[-1] if "_" in n else n, K.tris(o))
                                                         for n, o, _ in parts), t))
        return parts
    oak = note(giant_oak_v3(7, opening_dir=-90.0), "GiantOak")
    place(oak, (-90, 10, 0))
    glow = bpy.data.objects.new("hollow_glow", bpy.data.lights.new("hollow_glow", "POINT"))
    glow.data.energy = 2600
    glow.data.color = (1.0, 0.62, 0.30)
    glow.data.use_shadow = False
    glow.location = (-90, 10 - 6.5, 4.5)
    scene.collection.objects.link(glow)
    # cliff section, facing -y (towards the camera)
    xs = [(-28, "wall", 3), (-12, "wallb", 4), (4, "tall", 5), (20, "tall", 6), (34, "corner", 7)]
    for x, kind, sd in xs:
        parts = note(cliff_v3(kind, sd), "Cliff" + kind)
        sc = 26.0 / {"wall": 14, "wallb": 14, "tall": 26, "corner": 14}[kind]
        for nme, ob, key in parts:
            if not ob.data.materials:
                ob.data.materials.append(mat_for(key))
            ob.location = (x, 70, 0)
            ob.rotation_euler = (0, 0, math.pi)
            ob.scale = (1.0, 1.0, sc)
    wf = note(waterfall_v3(drop=26.0, width=9.0, seed=3), "Waterfall")
    place(wf, (8, 65.0, 0), yaw=math.pi)
    pool = bpy.data.objects.new("pool", bpy.data.meshes.new("pool"))
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=18)
    bm.to_mesh(pool.data)
    bm.free()
    scene.collection.objects.link(pool)
    pool.location = (8, 54, 0.1)
    pool.scale = (1.0, 0.8, 1.0)
    pool.data.materials.append(K.water_material())
    # trees and bushes
    row = [("Oak", "M", 12, 44, 8), ("Birch", "M", 21, 62, 10), ("Fir", "M", 33, 82, 8)]
    for kind, size, sd, x, y in row:
        place(note(tree_v3(kind, size, sd), kind + size), (x, y, 0))
    for kind, sd, x, y in (("round", 41, 52, -4), ("flower", 42, 70, -2), ("low", 43, 90, -5)):
        place(note(bush_v3(kind, sd), "Bush" + kind), (x, y, 0))
    # depth layers: more trees and a far grove
    far = [tree_v3("Oak", "L", 51), tree_v3("Fir", "L", 52), tree_v3("Birch", "L", 53), tree_v3("Oak", "M", 54)]
    for p_ in far:
        place(p_, (0, 0, -500))
    rng = random.Random(3)
    for i in range(60):
        a = rng.uniform(-0.2, math.pi + 0.2)
        rr = rng.uniform(110, 210)
        x, y = math.cos(a) * rr * 1.3, math.sin(a) * rr + 40
        if y < 75 and abs(x) < 50:
            continue
        zz = 26.0 if (y > 72 and abs(x) < 40) else 0.0
        zz += 18 * _sm(150, 240, math.hypot(x, y)) * 0.8
        instance(far[i % 4], (x, y, zz - 0.5), yaw=rng.uniform(0, 6.28), scale=rng.uniform(0.9, 1.3))
    for x, y in ((-60, -20), (-118, 40), (-40, 30), (110, 30), (20, -30)):
        instance(far[rng.randrange(4)], (x, y, 0), yaw=rng.uniform(0, 6.28), scale=rng.uniform(0.8, 1.1))
    figure_at(-78, -40, 0, 160)
    figure_at(-5, 32, 0, 200)
    figure_at(60, -18, 0, 200)
    world_v3(scene)
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1080
    with open(os.path.join(out_dir, "v3-wonders-stats.txt"), "w") as fh:
        fh.write("\n".join(stats) + "\n")
    print("\n".join("STAT " + s for s in stats))
    render_view(scene, out_dir, "v3-giantoak", (-62, -66, 5.5), (-90, 10, 36), 16)
    render_view(scene, out_dir, "v3-giantoak-hollow", (-84, -26, 5.5), (-90, 10, 9), 22)
    render_view(scene, out_dir, "v3-cliff-waterfall", (-4, 6, 5.5), (6, 66, 14), 20)
    render_view(scene, out_dir, "v3-trees", (66, -34, 5.5), (64, 6, 11), 22)



def run(out_dir, tests):
    global TEX_DIR
    TEX_DIR = os.path.join(out_dir, "tex")
    os.makedirs(out_dir, exist_ok=True)
    if "foliage" in tests:
        test_foliage(out_dir)
    if "wonders" in tests:
        test_wonders(out_dir)
    if "oak" in tests:
        test_oak(out_dir)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(args[0]) if args else os.path.abspath("concepts/26-nature-kit-v2/v3")
    run(out, args[1:] or ["foliage", "wonders"])
