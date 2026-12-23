"""Nature kit v2 (PLAN-1.0 stage 1): one shape language for the whole game's nature.

Shape language: soft, chunky, rounded. Tree crowns and bushes are cloud clusters (metaball unions, decimated),
rocks are rounded chunks stacked in soft strata with a grass cap, grass and flowers are tapered blades. Colour is
painted per vertex: cool dark at the base and in the crevices, warm light on top and on the sun side (sun from the
south-east, high morning). No photo textures.

Conventions (as _forest_lib): 1 unit = 1 stud, Z up, front = +Y, pivot bottom centre, colours in attribute "Col"
(sRGB values; Roblox reads COLOR_0 as sRGB). Owner rules: no crosses or X shapes (branches fan out from the trunk
and never cross), no crescents, spires or hooded figures.

    blender --background --factory-startup --python tools/blender/nature_kit.py -- <outdir> [names...]   # kit sheet
Each builder returns one joined object; tris() counts its triangles. Nothing is exported here (owner approves
the look first); nature_slice.py composes the benchmark slice from these same builders.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402

SUN = Vector((0.35, -0.45, 0.82)).normalized()      # paint light: high morning sun from the south-east


def C(r, g, b):
    return (r / 255.0, g / 255.0, b / 255.0)


def ramp(stops, t):
    """stops: [(t, colour)], t in 0..1."""
    t = max(0.0, min(1.0, t))
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return L.mix(c0, c1, (t - t0) / max(t1 - t0, 1e-6))
    return stops[-1][1]


PAL = {
    "oak":   [(0.0, C(30, 58, 62)), (0.35, C(52, 98, 64)), (0.7, C(104, 150, 62)), (1.0, C(196, 206, 96))],
    "birch": [(0.0, C(44, 82, 66)), (0.35, C(86, 132, 66)), (0.7, C(150, 182, 74)), (1.0, C(228, 220, 118))],
    "fir":   [(0.0, C(20, 46, 56)), (0.4, C(36, 80, 70)), (0.75, C(70, 120, 76)), (1.0, C(140, 170, 92))],
    "bush":  [(0.0, C(28, 60, 58)), (0.4, C(58, 108, 62)), (0.75, C(112, 158, 66)), (1.0, C(200, 210, 102))],
    "bush2": [(0.0, C(36, 62, 54)), (0.4, C(72, 112, 58)), (0.75, C(132, 160, 70)), (1.0, C(212, 206, 110))],
    "bark":  [(0.0, C(46, 36, 38)), (0.5, C(86, 64, 52)), (1.0, C(140, 108, 80))],
    "birchbark": [(0.0, C(120, 118, 122)), (0.5, C(196, 192, 184)), (1.0, C(240, 234, 220))],
    "firbark": [(0.0, C(50, 36, 36)), (0.5, C(96, 66, 52)), (1.0, C(142, 104, 76))],
    "rock":  [(0.0, C(74, 74, 90)), (0.3, C(118, 112, 116)), (0.62, C(168, 154, 134)), (1.0, C(224, 206, 168))],
    "wet":   [(0.0, C(36, 44, 56)), (0.5, C(62, 74, 84)), (1.0, C(118, 132, 136))],
    "turf":  [(0.0, C(52, 88, 52)), (0.5, C(96, 140, 60)), (1.0, C(176, 196, 90))],
    "grass": [(0.0, C(40, 78, 50)), (0.45, C(82, 128, 58)), (1.0, C(190, 204, 98))],
    "grass2": [(0.0, C(48, 84, 46)), (0.45, C(104, 140, 56)), (1.0, C(214, 206, 104))],
    "reed":  [(0.0, C(52, 84, 52)), (0.5, C(104, 140, 66)), (1.0, C(188, 190, 108))],
    "water": [(0.0, C(52, 120, 160)), (0.5, C(104, 178, 206)), (1.0, C(206, 240, 246))],
}
SOLID = {
    "white": C(246, 242, 228), "yellow": C(252, 206, 64), "lavender": C(150, 116, 214), "coral": C(236, 96, 78), "pink": C(240, 140, 182), "blue": C(96, 132, 228),
    "eye": C(250, 196, 70), "cattail": C(108, 70, 46), "foam": C(240, 248, 250), "hollow": C(22, 16, 18),
    "berry": C(206, 64, 82), "blossom": C(250, 214, 226),
}


# ------------------------------------------------------------------------------------------------ helpers

def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


_mb_count = [0]


def cloud(balls, target_tris, res=0.9, lump=0.0, lump_freq=0.25, seed=0):
    """Union of spheres (centre, radius) -> one smooth mesh decimated to ~target_tris. Returns (obj, balls)."""
    _mb_count[0] += 1
    name = "mbcloud%d" % _mb_count[0]
    mb = bpy.data.metaballs.new(name)
    mb.resolution = res
    mb.render_resolution = res
    mb.threshold = 0.6
    ob = bpy.data.objects.new(name, mb)
    bpy.context.scene.collection.objects.link(ob)
    for b in balls:
        e = mb.elements.new()
        e.co = Vector(b[0])
        e.radius = b[1]
        e.stiffness = 2.0
        if len(b) > 2:
            e.type = "ELLIPSOID"
            e.size_x, e.size_y, e.size_z = b[2]
    bpy.context.view_layer.update()
    L.activate(ob)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.view_layer.objects.active
    if lump:
        noise.seed_set(seed)
        for v in ob.data.vertices:
            v.co += v.normal * lump * noise.noise(v.co * lump_freq)
    n = tris(ob)
    if n > target_tris:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = target_tris / n
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def colour_attr(ob):
    me = ob.data
    a = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    me.color_attributes.active_color = a
    me.color_attributes.render_color_index = me.color_attributes.active_color_index
    return a


def paint_vertices(ob, fn):
    """fn(co, normal) -> sRGB colour, evaluated per vertex (smooth painted gradient across faces)."""
    me = ob.data
    a = colour_attr(ob)
    cols = [fn(v.co, v.normal) for v in me.vertices]
    for p in me.polygons:
        for li, vi in zip(p.loop_indices, p.vertices):
            c = cols[vi]
            a.data[li].color = (c[0], c[1], c[2], 1.0)


def paint_faces(ob, fn):
    me = ob.data
    a = colour_attr(ob)
    for p in me.polygons:
        c = fn(p.center, p.normal)
        for li in p.loop_indices:
            a.data[li].color = (c[0], c[1], c[2], 1.0)


def crown_painter(balls, stops, z0, z1, warm=0.0, seed=0):
    """Cloud crown paint: height + per-clump sun term + crevice darkening + underside cool."""
    cs = [(Vector(b[0]), b[1], Vector(b[2]) if len(b) > 2 else Vector((1, 1, 1))) for b in balls]
    rng = random.Random(seed)
    tone = [rng.uniform(-0.06, 0.06) for _ in cs]

    def fn(co, n):
        ds = sorted(((co - c).length / (r * (sz.x + sz.y + sz.z) / 3), i) for i, (c, r, sz) in enumerate(cs))
        d1, i1 = ds[0]
        d2 = ds[1][0] if len(ds) > 1 else 9.0
        c, r, sz = cs[i1]
        local = Vector(((co - c).x / sz.x, (co - c).y / sz.y, (co - c).z / sz.z)).normalized()
        sun = 0.5 + 0.5 * local.dot(SUN)
        hz = (co.z - z0) / max(z1 - z0, 1e-3)
        crev = max(0.0, 1.0 - (d2 - d1) / 0.28)            # 1 where two clumps meet
        t = 0.08 + 0.42 * sun + 0.42 * hz + tone[i1] + warm
        t -= 0.28 * crev
        if n.z < -0.25:
            t -= 0.18 * (-n.z)
        t += 0.05 * noise.noise(co * 0.35)
        return ramp(stops, t)
    return fn


def gradient_painter(stops, z0, z1, sun_w=0.35, h_w=0.55, base=0.05, nz_w=0.0, freq=0.3, var=0.06):
    def fn(co, n):
        hz = (co.z - z0) / max(z1 - z0, 1e-3)
        t = base + h_w * hz + sun_w * (0.5 + 0.5 * n.dot(SUN)) + nz_w * n.z + var * noise.noise(co * freq)
        return ramp(stops, t)
    return fn


def join_all(objs, name):
    ob = L.join(objs, name)
    return ob


def finish(ob, name, smooth=True):
    """Triangulate (keeping each face's smooth flag), optionally smooth everything."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.to_mesh(ob.data)
    bm.free()
    if smooth:
        for p in ob.data.polygons:
            p.use_smooth = True
    ob.name = ob.data.name = name
    return ob


def trunk(name, path, radii, sides, stops, seed, z0=None, z1=None, flare=None):
    """Tapered tube painted with a bark ramp (dark base, light top, sun side lighter)."""
    rng = random.Random(seed)
    ob = L.tube(name, path, radii, sides=sides, rng=rng, noise_r=0.04, end="point", tip=0.6)
    zs = [Vector(p).z for p in path]
    lo, hi = (z0 if z0 is not None else min(zs)), (z1 if z1 is not None else max(zs))
    paint_vertices(ob, gradient_painter(stops, lo, hi, sun_w=0.45, h_w=0.4, base=0.05, freq=0.6, var=0.08))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def bend(a, b, sag, n):
    """Points from a to b bowing upward by sag (a gentle curved limb)."""
    a, b = Vector(a), Vector(b)
    m = (a + b) / 2 + Vector((0, 0, sag))
    return L.bezier(a, m, b, n)


def fan_dirs(k, seed, spread=1.0):
    """k azimuths spread evenly around (jittered): branches never cross because each keeps its own sector."""
    rng = random.Random(seed)
    off = rng.uniform(0, 2 * math.pi)
    return [off + 2 * math.pi * (i + rng.uniform(-0.18, 0.18) * spread) / k for i in range(k)]


# ------------------------------------------------------------------------------------------------ trees

def tree_oak(size="M", seed=1):
    """Broad oak: short thick trunk, 3-4 limbs fanning out, a wide cloud crown of 8-11 clumps."""
    rng = random.Random(seed)
    H = {"S": 14.0, "M": 22.0, "L": 32.0}[size]
    s = H / 22.0
    tr = 1.4 * s
    tz = 6.8 * s
    lean = Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 0)) * s
    parts = [trunk("trunk", [(0, 0, -0.4), (0, 0, tz * 0.35), lean * 0.5 + Vector((0, 0, tz * 0.7)),
                             lean + Vector((0, 0, tz))], [tr * 1.45, tr * 1.05, tr * 0.9, tr * 0.75], 9,
                   PAL["bark"], seed, 0, H * 0.55)]
    for i, a in enumerate(fan_dirs(rng.choice((3, 4)), seed)):
        d = Vector((math.cos(a), math.sin(a), 0))
        base = lean * 0.8 + Vector((0, 0, tz * rng.uniform(0.75, 0.95)))
        tip = base + d * rng.uniform(5.5, 6.8) * s + Vector((0, 0, rng.uniform(3.0, 4.2) * s))
        parts.append(trunk("limb", bend(base, tip, 0.6 * s, 4), [tr * 0.62, tr * 0.48, tr * 0.36, tr * 0.25], 6,
                           PAL["bark"], seed + i, 0, H * 0.55))
    # root flares: short, outward and down, each in its own sector
    for i, a in enumerate(fan_dirs(4, seed + 7)):
        d = Vector((math.cos(a), math.sin(a), 0))
        parts.append(trunk("root", [d * tr * 0.6 + Vector((0, 0, 1.4 * s)), d * tr * 1.9 + Vector((0, 0, 0.1))],
                           [tr * 0.55, tr * 0.25], 5, PAL["bark"], seed + 20 + i, 0, H * 0.55))
    cz = tz + 5.2 * s
    balls = [((0, 0, cz + 1.8 * s), 6.6 * s)]
    for i, a in enumerate(fan_dirs(rng.randint(7, 8), seed + 3, 0.6)):
        rr = rng.uniform(6.0, 7.6) * s
        balls.append(((math.cos(a) * rr + lean.x, math.sin(a) * rr + lean.y, cz + rng.uniform(-1.0, 1.2) * s),
                      rng.uniform(4.2, 5.4) * s))
    for i in range(rng.randint(2, 3)):
        a = rng.uniform(0, 2 * math.pi)
        balls.append(((math.cos(a) * 2.2 * s, math.sin(a) * 2.2 * s, cz + rng.uniform(3.6, 5.2) * s),
                      rng.uniform(3.6, 4.6) * s))
    balls = subclumps(balls, rng, per=2, scale=0.42)
    cr = cloud(balls, 1080, res=0.5 * s, lump=0.3 * s, seed=seed)
    zs = [v.co.z for v in cr.data.vertices]
    paint_vertices(cr, crown_painter(balls, PAL["oak"], min(zs), max(zs), seed=seed))
    ob = finish(join_all(parts + [cr], "Oak" + size), "Oak" + size)
    return ob


def subclumps(balls, rng, per=2, scale=0.48, up=0.35, sink=0.78):
    """Cauliflower breakup: small clumps on the upper/outer surface of each big clump."""
    cx = sum(b[0][0] for b in balls) / len(balls)
    cy = sum(b[0][1] for b in balls) / len(balls)
    out = list(balls)
    for b in balls:
        c, r = Vector(b[0]), b[1]
        outward = Vector((c.x - cx, c.y - cy, 0))
        outward = outward.normalized() if outward.length > 1e-3 else Vector((1, 0, 0))
        for k in range(per):
            a = rng.uniform(-1.3, 1.3)
            d = (Matrix.Rotation(a, 3, "Z") @ outward) * rng.uniform(0.4, 0.9) + Vector((0, 0, rng.uniform(up, 1.0)))
            out.append((tuple(c + d.normalized() * r * sink), r * scale * rng.uniform(0.8, 1.1)))
    return out


def tree_birch(size="M", seed=1):
    """Slender pale birch: tall gently leaning trunk with dark bark dashes, 2-3 limbs fanning upward, airy crown
    of separate small clouds at the limb tips (sky shows between them), light warm green."""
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
        return ramp(PAL["birchbark"], t)
    paint_faces(tk, bark)
    parts = [tk]
    tips = []
    for i, a in enumerate(fan_dirs(3, seed + 2)):
        d = Vector((math.cos(a), math.sin(a), 0))
        base = path[0] + (path[-1] - path[0]) * rng.uniform(0.55, 0.72)
        tip = base + d * rng.uniform(3.2, 4.2) * s + Vector((0, 0, rng.uniform(3.6, 5.0) * s))
        b = L.tube("limb", bend(base, tip, 0.3 * s, 4), [tr * 0.5, tr * 0.38, tr * 0.28, tr * 0.16], sides=5,
                   rng=rng, end="point")
        paint_faces(b, lambda co, nn: ramp(PAL["birchbark"], 0.25 + 0.55 * (0.5 + 0.5 * nn.dot(SUN))))
        parts.append(b)
        tips.append(tip)
    balls = []
    for tip in tips:
        balls.append((tuple(tip + Vector((0, 0, 1.0 * s))), rng.uniform(2.9, 3.4) * s))
        balls.append((tuple(tip + Vector((rng.uniform(-1, 1) * s, rng.uniform(-1, 1) * s, 3.2 * s))),
                      rng.uniform(2.2, 2.6) * s))
    top = path[-1] + Vector((0, 0, 1.5 * s))
    balls.append((tuple(top), 3.4 * s))
    balls.append((tuple(top + Vector((0.4 * s, 0, 3.4 * s))), 2.5 * s))
    balls = subclumps(balls, rng, per=1, scale=0.5)
    cr = cloud(balls, 1050, res=0.36 * s, lump=0.22 * s, seed=seed)
    zs = [v.co.z for v in cr.data.vertices]
    paint_vertices(cr, crown_painter(balls, PAL["birch"], min(zs), max(zs), seed=seed))
    return finish(join_all(parts + [cr], "Birch" + size), "Birch" + size)


def tree_fir(size="M", seed=1):
    """Soft fir: straight trunk hidden by 5-6 overlapping drooping skirts (rings of flattened clumps), widest at
    the bottom, a small rounded top. Reads as a fir by silhouette; no cone, no spire point."""
    rng = random.Random(seed)
    H = {"S": 16.0, "M": 26.0, "L": 38.0}[size]
    s = H / 26.0
    tr = 0.8 * s
    parts = [trunk("trunk", [(0, 0, -0.3), (0, 0, 6 * s), (0, 0, 14 * s), (0, 0, H * 0.8)],
                   [tr * 1.4, tr, tr * 0.7, tr * 0.4], 7, PAL["firbark"], seed, 0, H * 0.4)]
    for i, a in enumerate(fan_dirs(3, seed + 5)):
        d = Vector((math.cos(a), math.sin(a), 0))
        parts.append(trunk("root", [d * tr * 0.5 + Vector((0, 0, 1.0 * s)), d * tr * 1.7 + Vector((0, 0, 0.05))],
                           [tr * 0.5, tr * 0.22], 5, PAL["firbark"], seed + 30 + i, 0, H * 0.4))
    tiers = 6
    balls = []
    rads = [(7.4 - 5.4 * t_ / (tiers - 1)) * s for t_ in range(tiers)]
    zs_ = [4.2 * s]
    for t_ in range(1, tiers):
        zs_.append(zs_[-1] + 0.52 * (rads[t_ - 1] + rads[t_]) / 2)
    zfit = (H - 2.6 * s - 4.2 * s) / (zs_[-1] - 4.2 * s)
    zs_ = [4.2 * s + (z - 4.2 * s) * zfit for z in zs_]
    for t_ in range(tiers):
        f = t_ / (tiers - 1)
        z = zs_[t_]
        rad = rads[t_]                                # skirt radius (visual ~0.57 of the element radius)
        k = 7 if f < 0.5 else 5
        for a in fan_dirs(k, seed + 40 + t_, 0.35):
            balls.append(((math.cos(a) * rad * 0.55, math.sin(a) * rad * 0.55, z - 0.9 * s), rad * 0.62,
                          (1.0, 1.0, 0.55)))
        balls.append(((0, 0, z + 0.3 * s), rad * 0.9, (1.0, 1.0, 0.62)))
    balls.append(((0, 0, zs_[-1] + 0.5 * rads[-1]), rads[-1] * 0.95))
    cr = cloud(balls, 1150, res=0.36 * s, lump=0.2 * s, seed=seed)
    zs = [v.co.z for v in cr.data.vertices]
    paint_vertices(cr, crown_painter(balls, PAL["fir"], min(zs), max(zs), seed=seed))
    return finish(join_all(parts + [cr], "Fir" + size), "Fir" + size)


# ------------------------------------------------------------------------------------------------ bushes

def bush(kind="round", seed=1):
    rng = random.Random(seed)
    if kind == "round":
        balls = [((0, 0, 1.9), 2.4)] + [((math.cos(a) * 1.9, math.sin(a) * 1.9, 1.3), rng.uniform(1.5, 1.9))
                                        for a in fan_dirs(5, seed, 0.6)]
        stops, name = PAL["bush"], "BushRound"
    elif kind == "flower":
        balls = [((0, 0, 1.7), 2.0)] + [((math.cos(a) * 1.6, math.sin(a) * 1.6, 1.1), rng.uniform(1.3, 1.6))
                                        for a in fan_dirs(4, seed, 0.6)]
        stops, name = PAL["bush2"], "BushFlower"
    else:  # low spreading hedge clump, long
        balls = [((x, rng.uniform(-0.4, 0.4), 1.1 + rng.uniform(-0.2, 0.3)), rng.uniform(1.4, 1.8))
                 for x in (-3.3, -1.7, 0.0, 1.7, 3.3)]
        balls += [((x, rng.uniform(-0.3, 0.3), 2.0), 1.3) for x in (-1.0, 1.1)]
        stops, name = PAL["bush"], "BushLow"
    BS = 1.5
    balls = [(tuple(Vector(b[0]) * BS), b[1] * BS) for b in balls]
    balls = subclumps(balls, rng, per=1, scale=0.45)
    cr = cloud(balls, 380 if kind != "flower" else 270, res=0.42, lump=0.2, seed=seed)
    zs = [v.co.z for v in cr.data.vertices]
    paint_vertices(cr, crown_painter(balls, stops, min(zs), max(zs), seed=seed))
    parts = [cr]
    if kind == "flower":   # blossom dots on the sunny upper half (round 8-tri buds, no star shapes)
        for i in range(6):
            a = rng.uniform(0, 2 * math.pi)
            el = rng.uniform(0.25, 1.1)
            p = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
            c = (Vector((0, 0, 1.3)) + Vector((p.x * 2.6, p.y * 2.6, p.z * 2.2))) * 1.5
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=0, radius=0.42)
            for v in bm.verts:
                v.co = Vector((v.co.x, v.co.y, v.co.z * 0.6)) + c
            b = new_obj("bud", bm)
            col = SOLID["blossom"] if i % 3 else SOLID["white"]
            paint_faces(b, lambda co, n, col=col: L.shade(col, 0.85 + 0.2 * (0.5 + 0.5 * n.dot(SUN))))
            parts.append(b)
    ob = join_all(parts, name)
    L.clip_ground(ob, 0.0)
    return finish(ob, name)


# ------------------------------------------------------------------------------------------------ grass, flowers, reeds

def blade_strip(bm, base, h, w, lean_dir, lean, segs=2):
    """Tapered curved blade: (segs) quads + tip triangle, as one flat strip facing the lean direction."""
    d = Vector((lean_dir.x, lean_dir.y, 0)).normalized()
    side = Vector((-d.y, d.x, 0))
    pts = []
    for k in range(segs + 1):
        f = k / (segs + 1)
        off = d * lean * f * f * h
        pts.append((Vector(base) + off + Vector((0, 0, f * h)), w * (1 - f)))
    tip = Vector(base) + d * lean * h + Vector((0, 0, h * 0.97))
    rows = [(bm.verts.new(p - side * ww / 2), bm.verts.new(p + side * ww / 2)) for p, ww in pts]
    faces = []
    for (a0, a1), (b0, b1) in zip(rows, rows[1:]):
        faces.append(bm.faces.new((a0, a1, b1, b0)))
    t = bm.verts.new(tip)
    faces.append(bm.faces.new((rows[-1][0], rows[-1][1], t)))
    return faces


def grass_clump(kind=0, seed=1):
    """~100 tris: 28-33 tapered blades from a small footprint; needs DoubleSided in Roblox."""
    rng = random.Random(seed)
    H = (1.6, 2.3, 1.2)[kind]
    n = (33, 28, 33)[kind]
    R = (0.9, 0.8, 1.2)[kind]
    bm = bmesh.new()
    for i in range(n):
        a = rng.uniform(0, 2 * math.pi)
        r = R * math.sqrt(rng.random())
        base = (math.cos(a) * r, math.sin(a) * r, -0.05)
        out = Vector((math.cos(a), math.sin(a), 0)) if r > 0.05 else Vector((1, 0, 0))
        blade_strip(bm, base, H * rng.uniform(0.6, 1.1), rng.uniform(0.18, 0.28), out, rng.uniform(0.15, 0.45), 1)
    ob = new_obj("Grass%d" % kind, bm)
    stops = PAL["grass2"] if kind == 1 else PAL["grass"]
    paint_vertices(ob, lambda co, n: ramp(stops, 0.05 + 0.95 * co.z / H + 0.06 * noise.noise(co * 1.3 + Vector((seed, 0, 0)))))
    return finish(ob, "Grass%s" % "ABC"[kind])


def flower_clump(kind="daisy", seed=1):
    rng = random.Random(seed)
    bm = bmesh.new()
    heads = []
    nstem = {"daisy": 7, "butter": 7, "lavender": 5, "poppy": 5, "pink": 5, "blue": 7}[kind]
    H = {"daisy": 1.6, "butter": 1.3, "lavender": 2.0, "poppy": 1.9, "pink": 1.9, "blue": 1.7}[kind]
    for i in range(10):        # leaves
        a = rng.uniform(0, 2 * math.pi)
        r = 0.5 * math.sqrt(rng.random())
        blade_strip(bm, (math.cos(a) * r, math.sin(a) * r, -0.05), H * rng.uniform(0.35, 0.6), 0.22,
                    Vector((math.cos(a), math.sin(a), 0)), 0.5, 1)
    leaf_faces = len(bm.faces)
    for i in range(nstem):
        a = rng.uniform(0, 2 * math.pi)
        r = 0.75 * math.sqrt(rng.random())
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.05))
        h = H * rng.uniform(0.75, 1.1)
        top = base + Vector((math.cos(a) * 0.2, math.sin(a) * 0.2, h))
        blade_strip(bm, base, h, 0.07, Vector((math.cos(a), math.sin(a), 0)), 0.12, 1)
        heads.append(top)
    ob = new_obj("stems", bm)
    paint_vertices(ob, lambda co, n: ramp(PAL["grass"], 0.15 + 0.8 * co.z / H))
    parts = [ob]
    for i, c in enumerate(heads):
        hb = bmesh.new()
        if kind == "lavender":      # tapered spike of buds
            sp = L.tube("spike", [c + Vector((0, 0, -0.55)), c + Vector((0, 0, -0.1)), c + Vector((0, 0, 0.3))],
                        [0.15, 0.17, 0.12], sides=5, end="point", tip=1.4)
            hb.from_mesh(sp.data)
            bpy.data.objects.remove(sp)
            col = SOLID["lavender"]
        else:
            r0 = {"daisy": 0.3, "butter": 0.2, "poppy": 0.32, "pink": 0.32, "blue": 0.24}[kind]
            bmesh.ops.create_icosphere(hb, subdivisions=0 if kind in ("butter", "blue") else 1, radius=r0,
                                       matrix=Matrix.Translation(c))
            for v in hb.verts:
                v.co.z = c.z + (v.co.z - c.z) * (0.35 if kind == "daisy" else 0.7)
            col = {"daisy": SOLID["white"], "butter": SOLID["yellow"], "poppy": SOLID["coral"], "pink": SOLID["pink"],
                   "blue": SOLID["blue"]}[kind]
        h = new_obj("head", hb)
        if kind == "daisy":
            paint_vertices(h, lambda co, n, c=c: SOLID["yellow"] if (co - c).length < 0.12 or n.z > 0.97
                           else L.shade(SOLID["white"], 0.86 + 0.14 * n.z))
        else:
            paint_vertices(h, lambda co, n, col=col: L.shade(col, 0.78 + 0.25 * (0.5 + 0.5 * n.dot(SUN))))
        parts.append(h)
    name = {"daisy": "FlowersDaisy", "butter": "FlowersButtercup", "lavender": "FlowersLavender",
            "poppy": "FlowersPoppy", "pink": "FlowersPink", "blue": "FlowersBlue"}[kind]
    return finish(join_all(parts, name), name)


def reeds(seed=1):
    rng = random.Random(seed)
    bm = bmesh.new()
    tops = []
    for i in range(16):
        a = rng.uniform(0, 2 * math.pi)
        r = 1.1 * math.sqrt(rng.random())
        h = rng.uniform(3.0, 5.4)
        base = (math.cos(a) * r, math.sin(a) * r, -0.1)
        blade_strip(bm, base, h, rng.uniform(0.22, 0.32), Vector((math.cos(a), math.sin(a), 0)),
                    rng.uniform(0.08, 0.3), 2)
    for i in range(2):
        a = rng.uniform(0, 2 * math.pi)
        r = 0.6 * rng.random()
        h = rng.uniform(4.6, 5.8)
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.1))
        blade_strip(bm, base, h, 0.08, Vector((1, 0, 0)), 0.0, 1)
        tops.append(base + Vector((0, 0, h * 0.86)))
    ob = new_obj("reeds", bm)
    paint_vertices(ob, lambda co, n: ramp(PAL["reed"], 0.1 + 0.85 * co.z / 5.4))
    parts = [ob]
    for c in tops:
        t = L.tube("cattail", [c, c + Vector((0, 0, 0.6))], [0.1, 0.1], sides=5, end="point", tip=0.5)
        paint_faces(t, lambda co, n: L.shade(SOLID["cattail"], 0.8 + 0.3 * (0.5 + 0.5 * n.dot(SUN))))
        parts.append(t)
    return finish(join_all(parts, "Reeds"), "Reeds")


# ------------------------------------------------------------------------------------------------ rocks and cliffs

def hull_stone(bm, centre, size, rng, n=24, flat_top=0.0, flat_bot=0.35, squeeze=0.12, boxy=1.0):
    """Chunky faceted stone: convex hull of jittered points on an ellipsoid, appended to bm.
    flat_top / flat_bot clamp the top / bottom into broad flat facets (reads as stratified stone)."""
    tb = bmesh.new()
    pts = []
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n                      # fibonacci sphere, jittered: even facets, no slivers
        r = math.sqrt(max(0.0, 1 - z * z))
        a = i * 2.39996 + rng.uniform(-0.35, 0.35)
        p = Vector((r * math.cos(a), r * math.sin(a), z))
        if boxy < 1.0:                                  # superellipsoid: push towards a rounded box
            p = Vector([math.copysign(abs(q) ** boxy, q) for q in p])
        p *= rng.uniform(1 - squeeze, 1 + squeeze * 0.5)
        if flat_top:
            p.z = min(p.z, 1 - flat_top)
        if flat_bot:
            p.z = max(p.z, -(1 - flat_bot))
        pts.append(tb.verts.new(Vector((p.x * size[0], p.y * size[1], p.z * size[2])) + Vector(centre)))
    res = bmesh.ops.convex_hull(tb, input=pts)
    junk = list({g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)})
    if junk:
        bmesh.ops.delete(tb, geom=junk, context="VERTS")
    bmesh.ops.remove_doubles(tb, verts=tb.verts[:], dist=0.05)
    me = bpy.data.meshes.new("hull")
    tb.to_mesh(me)
    tb.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def chunk(bm, centre, size, rng, cuts=1, smooth=0.55, jitter=0.16):
    """(kept for the waterfall's wet rocks) half-size ellipsoid hull stone."""
    hull_stone(bm, centre, (size[0] / 2, size[1] / 2, size[2] / 2), rng, n=18, flat_top=0.25)


def stone_painter(z0, z1, stops=None, turf_top=None, moss=0.0, seed=0):
    """Flat per-face paint: height + sun facing + per-face jitter; undersides cool; optional turf on tops."""
    stops = stops or PAL["rock"]
    rng = random.Random(seed)

    def fn(co, n):
        hz = (co.z - z0) / max(z1 - z0, 1e-3)
        if turf_top is not None and n.z > 0.8 and co.z > turf_top:
            return ramp(PAL["turf"], 0.35 + 0.45 * (0.5 + 0.5 * n.dot(SUN)) + rng.uniform(-0.06, 0.06))
        if moss and n.z > 0.55 and noise.noise(co * 0.18 + Vector((seed, 0, 0))) > 0.15 - moss:
            return ramp(PAL["turf"], 0.25 + 0.4 * (0.5 + 0.5 * n.dot(SUN)) + rng.uniform(-0.05, 0.05))
        t = 0.06 + 0.32 * hz + 0.5 * (0.5 + 0.5 * n.dot(SUN)) + rng.uniform(-0.05, 0.05)
        if n.z < -0.25:
            t -= 0.22 * (-n.z)
        return ramp(stops, t)
    return fn


def flat(ob):
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def boulder(kind=0, seed=1):
    rng = random.Random(seed)
    S = (2.0, 3.4, 5.5, 8.0)[kind]
    bm = bmesh.new()
    hull_stone(bm, (0, 0, S * 0.5), (S, S * rng.uniform(0.75, 0.9), S * 0.72), rng, n=(20, 26, 34, 40)[kind],
               flat_top=0.22, flat_bot=0.3)
    if kind >= 2:      # a second smaller stone leaning on it, and a pebble
        hull_stone(bm, (S * 0.85, -S * 0.35, S * 0.3), (S * 0.45, S * 0.4, S * 0.38), rng, n=18, flat_top=0.2)
        hull_stone(bm, (-S * 0.8, S * 0.5, S * 0.12), (S * 0.22, S * 0.2, S * 0.18), rng, n=12)
    ob = new_obj("Boulder", bm)
    L.clip_ground(ob, 0.0)
    zs = [v.co.z for v in ob.data.vertices]
    paint_faces(ob, stone_painter(min(zs), max(zs), moss=0.25 if kind >= 1 else 0.0, seed=seed))
    return flat(finish(ob, "Boulder%s" % "ABCD"[kind], smooth=False))


def cliff(kind="wall", seed=1):
    """Modular cliff pieces: horizontal strata of broad faceted slabs, overlapping so the face reads as one
    stratified rock wall; top facets painted turf so the terrace ground meets it. Face towards +y, pivot bottom
    centre. wall 16 x 14; tall 16 x 26; corner 13 x 13 x 14 (outer corner); ledge 16 x 14 with a walkable mid
    step; spur 12 x 43 x 12 viewpoint pillar with a flat top."""
    rng = random.Random(seed)
    W, Ht, D = {"wall": (16, 14, 9), "tall": (16, 26, 10), "corner": (13, 14, 13), "ledge": (16, 14, 13),
                "spur": (12, 43, 12)}[kind]
    bm = bmesh.new()
    layers = max(3, round(Ht / 4.6))
    hs = [rng.uniform(0.7, 1.3) for _ in range(layers)]
    hs = [h * Ht / sum(hs) for h in hs]
    z = 0.0
    tops = []
    for j, h in enumerate(hs):
        f = j / max(layers - 1, 1)
        nb = 3 if W >= 14 else 2
        cuts = sorted(rng.uniform(-0.5, 0.5) * W for _ in range(nb - 1))
        edges = [-W / 2] + cuts + [W / 2]
        spans = [(a, b) for a, b in zip(edges, edges[1:]) if b - a > 2.0]
        for i, (x0, x1) in enumerate(spans):
            x = (x0 + x1) / 2
            w = (x1 - x0) / 2 + 0.9
            if kind == "spur":      # viewpoint pillar: broad foot, flat 12 x 10 top
                w *= 1.12 - 0.16 * f
            if kind == "ledge":
                d, dy = ((D * 0.5, D * 0.06) if j < layers // 2 else (D * 0.3, -D * 0.22))
            else:
                d, dy = D * 0.5 * rng.uniform(0.85, 1.0), rng.uniform(-1.3, 1.1) - 0.7 * f
            hull_stone(bm, (x, dy + rng.uniform(-0.6, 0.6), z + h / 2 + rng.uniform(-0.3, 0.3)),
                       (w, d, h * 0.6 * rng.uniform(0.9, 1.15)), rng, n=30, flat_top=0.0, flat_bot=0.0,
                       squeeze=0.06, boxy=0.45)
        if kind == "corner":
            hull_stone(bm, (-W / 2 + 3.0, D / 2 - 2.6, z + h / 2), (3.6, 3.8, h * 0.6), rng, n=20,
                       flat_top=0.0, flat_bot=0.0, boxy=0.45)
        z += h
        tops.append(z)
    # one or two upright columns that span two strata: break the horizontal lines (cracks, not masonry)
    if layers >= 3:
        for c in range(1 if W < 14 else 2):
            j = rng.randrange(0, layers - 1)
            z0 = sum(hs[:j])
            hh = hs[j] + hs[j + 1]
            x = rng.uniform(-W * 0.38, W * 0.38)
            hull_stone(bm, (x, D * 0.06 - 0.7 * j / max(layers - 1, 1), z0 + hh / 2), (rng.uniform(1.6, 2.4), D * 0.47,
                       hh * 0.52), rng, n=22, squeeze=0.06, boxy=0.5, flat_top=0.0, flat_bot=0.0)
    rock = new_obj("cliff", bm)
    L.clip_ground(rock, 0.0)
    zs = [v.co.z for v in rock.data.vertices]
    top = max(zs)
    paint_faces(rock, stone_painter(min(zs), top, turf_top=top - 1.4, moss=0.0, seed=seed))
    if kind == "ledge":       # the ledge step is turf too
        a = rock.data.color_attributes["Col"]
        ztop = tops[layers // 2 - 1]
        for p in rock.data.polygons:
            if p.normal.z > 0.8 and abs(p.center.z - ztop) < 1.4:
                c = ramp(PAL["turf"], 0.45 + 0.4 * (0.5 + 0.5 * p.normal.dot(SUN)))
                for li in p.loop_indices:
                    a.data[li].color = (c[0], c[1], c[2], 1.0)
    name = "Cliff" + kind.capitalize()
    return flat(finish(rock, name, smooth=False))


# ------------------------------------------------------------------------------------------------ waterfall

def waterfall(drop=18.0, width=9.0, seed=1):
    """Volumetric falls: three thick rounded strands arc off the lip and widen as they fall, painted with long
    vertical streaks (white at the lip and at the foot); a white roll along the lip, a big foam cloud at the foot,
    dark wet rocks framing both. Back face sits at y ~ -1 (against the cliff), it falls towards +y."""
    rng = random.Random(seed)
    parts = []
    strands = [(-0.3, 0.36, 0.9), (0.04, 0.44, 1.1), (0.33, 0.3, 0.8)]
    for si, (ox, wf, th) in enumerate(strands):
        n = 11
        pts, radii, sq = [], [], []
        for k in range(n):
            f = k / (n - 1)
            pts.append(Vector((ox * width + 0.3 * math.sin(f * 2.4 + si), 0.2 + 2.6 * (1 - (1 - f) ** 2.2),
                               drop * (1 - f) + 0.1)))
            r = th * (0.55 + 0.25 * f)
            radii.append(r)
            sq.append(wf * width * 0.5 * (1 + 0.28 * f) / r)
        st = L.tube("strand", pts, radii, sides=8, squash=sq, start="cap", end="cap")
        ph = rng.uniform(0, 50)

        def water(co, nn, ph=ph):
            f = 1 - co.z / drop
            streak = noise.noise(Vector((co.x * 1.4 + ph, co.y * 0.5, co.z * 0.04)))
            t = 0.42 + 0.42 * streak + 0.12 * (0.5 + 0.5 * nn.dot(SUN))
            if f < 0.08:
                t = 0.95
            if f > 0.82:
                t = max(t, 0.55 + 2.0 * (f - 0.82))
            return ramp(PAL["water"], t)
        paint_vertices(st, water)
        for p_ in st.data.polygons:
            p_.use_smooth = True
        parts.append(st)
    lip = L.tube("lip", [Vector((-width * 0.55, 0.0, drop + 0.2)), Vector((0, 0.5, drop + 0.45)),
                         Vector((width * 0.55, 0.0, drop + 0.2))], [0.7, 0.85, 0.7], sides=7, end="cap", squash=0.8)
    paint_vertices(lip, lambda co, n: L.mix(SOLID["foam"], C(160, 214, 228), 0.25 - 0.25 * n.z))
    for p_ in lip.data.polygons:
        p_.use_smooth = True
    parts.append(lip)
    fballs = [((rng.uniform(-width * 0.65, width * 0.65), rng.uniform(1.5, 4.5), rng.uniform(-0.3, 1.1)),
               rng.uniform(3.0, 4.6)) for _ in range(12)]
    fballs += [((rng.uniform(-width * 0.4, width * 0.4), rng.uniform(2.0, 3.5), rng.uniform(1.4, 2.6)),
                rng.uniform(2.4, 3.2)) for _ in range(4)]
    foam = cloud(fballs, 480, res=0.5, lump=0.3, seed=seed)
    L.clip_ground(foam, -0.4)
    paint_vertices(foam, lambda co, n: L.mix(SOLID["foam"], C(150, 204, 222), 0.45 * max(0.0, 1 - n.z) - 0.1
                                             + 0.12 * noise.noise(co * 0.6)))
    parts.append(foam)
    wb = bmesh.new()
    for sx in (-1, 1):
        hull_stone(wb, (sx * (width * 0.55 + 1.6), 0.6, drop - 0.4), (2.2, 2.4, 1.8), rng, n=18, flat_top=0.3)
        hull_stone(wb, (sx * (width * 0.7 + 2.4), 3.6, 0.5), (2.4, 2.2, 1.6), rng, n=18, flat_top=0.3)
    hull_stone(wb, (width * 0.2, 6.4, 0.1), (1.6, 1.4, 0.9), rng, n=14, flat_top=0.3)
    hull_stone(wb, (-width * 0.35, 6.0, 0.0), (1.2, 1.1, 0.7), rng, n=12, flat_top=0.3)
    wr = new_obj("wetrock", wb)
    paint_faces(wr, lambda co, n: ramp(PAL["wet"], 0.15 + 0.5 * (0.5 + 0.5 * n.dot(SUN)) + 0.25 * max(n.z, 0)))
    flat(wr)
    parts.append(wr)
    return finish(join_all(parts, "Waterfall"), "Waterfall", smooth=False)


def bmesh_fix(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()


# ------------------------------------------------------------------------------------------------ giant oak

def giant_oak(seed=7, opening_dir=90.0):
    """Zone wonder, ~90 studs. Massive slightly twisting trunk on six tall buttress roots; between two of them
    (facing opening_dir, degrees from +x) a rounded opening ~8 wide x 13 tall leads into a dark hollow. Five great
    limbs fan out, each forking once near the tip inside its own sector (nothing crosses), under a huge spreading
    dome crown (~100 across)."""
    rng = random.Random(seed)
    od = math.radians(opening_dir)
    odv = Vector((math.cos(od), math.sin(od), 0))
    R = 8.0
    path = [Vector((0, 0, -1.0)), Vector((0, 0, 9)), Vector((0.8, -0.4, 20)), Vector((1.4, -0.8, 30)),
            Vector((1.8, -0.6, 37))]
    tk = L.tube("trunk", path, [R * 1.45, R * 1.02, R * 0.88, R * 0.78, R * 0.66], sides=18,
                rng=rng, noise_r=0.05, twist=0.12, end="cap")
    L.tag(tk, "bark")
    cb = bmesh.new()
    bmesh.ops.create_icosphere(cb, subdivisions=3, radius=1.0,
                               matrix=Matrix.Translation(odv * (R * 1.0) + Vector((0, 0, 5.0))) @
                               Matrix.Rotation(od, 4, "Z") @ Matrix.Diagonal((R * 1.25, 4.8, 8.6, 1)))
    cutter = new_obj("cutter", cb)
    L.cut(tk, cutter, t="hollow")
    parts = [tk]
    for i, deg in enumerate((40, 96, 150, 210, 264, 320)):      # wider gap either side of the opening
        a = od + math.radians(deg)
        d = Vector((math.cos(a), math.sin(a), 0))
        ln = rng.uniform(15, 21)
        pts = [d * R * 0.65 + Vector((0, 0, 14.0)), d * (R + 2.0) + Vector((0, 0, 6.5)),
               d * (R + ln * 0.45) + Vector((0, 0, 1.8)), d * (R + ln) + Vector((0, 0, -0.6))]
        r = L.tube("root", pts, [3.6, 3.0, 1.9, 0.8], sides=8, rng=rng, noise_r=0.06,
                   squash=[1.0, 1.9, 1.7, 1.3], end="point", tip=0.8)
        L.tag(r, "bark")
        parts.append(r)
    tips = []
    for i, a in enumerate(fan_dirs(5, seed + 1, 0.4)):
        d = Vector((math.cos(a), math.sin(a), 0))
        base = path[-3] + (path[-1] - path[-3]) * (0.25 + 0.7 * ((i * 0.37) % 1.0))   # staggered heights
        mid = base + d * rng.uniform(11, 13) + Vector((0, 0, rng.uniform(12, 15)))     # rises ~40 deg: a fan, never
                                                                                        # level arms
        lb = L.tube("limb", bend(base, mid, 3.0, 5), [3.8, 3.1, 2.6, 2.2, 1.9], sides=9, rng=rng, noise_r=0.05,
                    end="cap")
        L.tag(lb, "bark")
        parts.append(lb)
        for sgn in (-1, 1):                       # fork: two twigs diverging inside the limb's sector
            a2 = a + sgn * math.radians(rng.uniform(13, 19))
            d2 = Vector((math.cos(a2), math.sin(a2), 0))
            tip = mid + d2 * rng.uniform(9, 11) + Vector((0, 0, rng.uniform(8, 11)))
            start = mid - (mid - base).normalized() * 1.6                            # grows out of the limb, no stub
            tw = L.tube("twig", bend(start, tip, 1.5, 4), [2.0, 1.5, 1.05, 0.6], sides=7, rng=rng, end="point")
            L.tag(tw, "bark")
            parts.append(tw)
            tips.append(tip)
    for p in parts:
        tags = [m.name for m in p.data.materials]
        me = p.data
        a = colour_attr(p)
        g = gradient_painter(PAL["bark"], -1, 70, sun_w=0.45, h_w=0.35, base=0.04, freq=0.14, var=0.12)
        for poly in me.polygons:
            hollow = tags and tags[poly.material_index] == "tag_hollow"
            for li, vi in zip(poly.loop_indices, poly.vertices):
                v = me.vertices[vi]
                c = SOLID["hollow"] if hollow else g(v.co, v.normal)
                a.data[li].color = (c[0], c[1], c[2], 1.0)
            poly.use_smooth = True
    balls = []
    for tip in tips:
        balls.append((tuple(tip + Vector((0, 0, 3))), rng.uniform(17, 20)))
        off = Vector((rng.uniform(-6, 6), rng.uniform(-6, 6), rng.uniform(-4, -1)))
        balls.append((tuple(tip + off), rng.uniform(13, 15)))
    top = Vector((1.8, -0.6, 66))
    balls.append((tuple(top), 26, (1.25, 1.25, 0.85)))
    for a in fan_dirs(5, seed + 9, 0.4):
        balls.append((tuple(top + Vector((math.cos(a) * 17, math.sin(a) * 17, -3))), 20))
    balls = subclumps(balls, rng, per=3, scale=0.3, up=0.3, sink=0.6)
    cr = cloud(balls, 9200, res=1.5, lump=1.0, lump_freq=0.09, seed=seed)
    zs = [v.co.z for v in cr.data.vertices]
    paint_vertices(cr, crown_painter(balls, PAL["oak"], min(zs), max(zs), warm=0.04, seed=seed))
    ob = join_all(parts + [cr], "GiantOak")
    ob.data.materials.clear()
    return finish(ob, "GiantOak")


# ------------------------------------------------------------------------------------------------ character for scale

def scale_figure():
    """Blocky Roblox-proportioned adventurer, 5.2 studs (render only, not part of the kit). No hood."""
    bm = bmesh.new()
    parts = [((0, 0, 4.55), (1.2, 1.2, 1.1), C(234, 196, 160)),       # head
             ((0, 0, 3.0), (2.0, 1.0, 2.0), C(54, 92, 150)),           # torso (blue tunic)
             ((-1.5, 0, 3.0), (1.0, 1.0, 2.0), C(54, 92, 150)), ((1.5, 0, 3.0), (1.0, 1.0, 2.0), C(54, 92, 150)),
             ((-0.5, 0, 1.0), (1.0, 1.0, 2.0), C(70, 56, 46)), ((0.5, 0, 1.0), (1.0, 1.0, 2.0), C(70, 56, 46)),
             ((0, 0, 5.15), (1.25, 1.25, 0.3), C(90, 58, 36))]          # hair
    objs = []
    for c, s, col in parts:
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1.0, matrix=Matrix.Translation(c) @ Matrix.Diagonal((s[0], s[1], s[2], 1)))
        o = new_obj("fig", b)
        paint_faces(o, lambda co, n, col=col: L.shade(col, 0.75 + 0.3 * (0.5 + 0.5 * n.dot(SUN))))
        objs.append(o)
    ob = join_all(objs, "Figure")
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


# ------------------------------------------------------------------------------------------------ registry

KIT = {
    "OakS": lambda: tree_oak("S", 11), "OakM": lambda: tree_oak("M", 12), "OakL": lambda: tree_oak("L", 13),
    "BirchS": lambda: tree_birch("S", 21), "BirchM": lambda: tree_birch("M", 22), "BirchL": lambda: tree_birch("L", 23),
    "FirS": lambda: tree_fir("S", 31), "FirM": lambda: tree_fir("M", 32), "FirL": lambda: tree_fir("L", 33),
    "BushRound": lambda: bush("round", 41), "BushFlower": lambda: bush("flower", 42), "BushLow": lambda: bush("low", 43),
    "CliffWall": lambda: cliff("wall", 51), "CliffTall": lambda: cliff("tall", 52),
    "CliffCorner": lambda: cliff("corner", 53), "CliffLedge": lambda: cliff("ledge", 54),
    "CliffSpur": lambda: cliff("spur", 55), "CliffWallB": lambda: cliff("wall", 56),
    "BoulderA": lambda: boulder(0, 61), "BoulderB": lambda: boulder(1, 62), "BoulderC": lambda: boulder(2, 63),
    "BoulderD": lambda: boulder(3, 64),
    "GrassA": lambda: grass_clump(0, 71), "GrassB": lambda: grass_clump(1, 72), "GrassC": lambda: grass_clump(2, 73),
    "FlowersDaisy": lambda: flower_clump("daisy", 81), "FlowersButtercup": lambda: flower_clump("butter", 82),
    "FlowersLavender": lambda: flower_clump("lavender", 83), "FlowersPoppy": lambda: flower_clump("poppy", 84),
    "FlowersPink": lambda: flower_clump("pink", 85), "FlowersBlue": lambda: flower_clump("blue", 86),
    "Reeds": lambda: reeds(91),
    "Waterfall": lambda: waterfall(18.0, 9.0, 101),
    "GiantOak": lambda: giant_oak(7, 90.0),
}
BUDGET = {"Oak": 1500, "Birch": 1500, "Fir": 1500, "Bush": 400, "Cliff": 1500, "Boulder": 400, "Grass": 100,
          "Flowers": 200, "Reeds": 260, "Waterfall": 2500, "GiantOak": 12000}


def budget_for(name):
    for k, v in BUDGET.items():
        if name.startswith(k):
            return v
    return None


# ------------------------------------------------------------------------------------------------ render helpers

def render_material():
    """Preview material: vertex colour (stored as sRGB) converted to linear so renders match Roblox."""
    m = bpy.data.materials.get("kitvc")
    if m:
        return m
    m = bpy.data.materials.new("kitvc")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.9
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    g = nt.nodes.new("ShaderNodeGamma")
    g.inputs[1].default_value = 2.2
    nt.links.new(ca.outputs["Color"], g.inputs[0])
    nt.links.new(g.outputs[0], bsdf.inputs["Base Color"])
    return m


def water_material():
    m = bpy.data.materials.get("kitwater")
    if m:
        return m
    m = bpy.data.materials.new("kitwater")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.05, 0.22, 0.28, 1)
    bsdf.inputs["Roughness"].default_value = 0.08
    bsdf.inputs["Alpha"].default_value = 0.78
    return m


def setup_light(scene, sun_dir=SUN, strength=3.4, sky=(0.58, 0.72, 0.92), sky_str=0.75, fog=None):
    scene.render.engine = "BLENDER_EEVEE"
    w = bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (*sky, 1)
    bg.inputs[1].default_value = sky_str
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = strength
    sun.data.color = (1.0, 0.95, 0.86)
    sun.data.angle = math.radians(3)
    sun.rotation_euler = Vector(sun_dir).to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    try:
        scene.eevee.use_shadows = True
    except AttributeError:
        pass
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    return sun


def camera(scene, loc, target, lens=35):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_end = 6000
    scene.camera = cam
    return cam


def ortho_camera(scene, objs, elev=14.0, azim=-90.0, pad=1.08, aspect=2.0):
    mn, mx = L.bbox(objs)
    c = (mn + mx) / 2
    e, a = math.radians(elev), math.radians(azim)
    d = Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), -math.sin(e)))
    cam = camera(scene, c - d * 400, c, lens=50)
    cam.data.type = "ORTHO"
    w = (mx.x - mn.x) * pad
    h = (mx.z - mn.z) * pad * 1.15
    cam.data.ortho_scale = max(w, h * aspect)
    return cam


ROWS = [["OakS", "OakM", "OakL", "BirchS", "BirchM", "BirchL", "FirS", "FirM", "FirL"],
        ["BushRound", "BushFlower", "BushLow", "BoulderA", "BoulderB", "BoulderC", "BoulderD", "Reeds",
         "GrassA", "GrassB", "GrassC", "FlowersDaisy", "FlowersButtercup", "FlowersLavender", "FlowersPoppy", "FlowersPink", "FlowersBlue"],
        ["CliffWall", "CliffWallB", "CliffTall", "CliffCorner", "CliffLedge", "CliffSpur", "Waterfall"],
        ["GiantOak"]]
ROW_TAG = ["trees", "small", "rocks", "giantoak"]


def sheet(out_dir, names):
    """Kit lineup: one ortho render per row (front, 14 deg up) + triangle table."""
    os.makedirs(out_dir, exist_ok=True)
    report = []
    for row, tag_ in zip(ROWS, ROW_TAG):
        row = [n for n in row if not names or n in names]
        if not row:
            continue
        L.reset(3)
        scene = bpy.context.scene
        mat = render_material()
        x = 0.0
        objs = []
        gap = 1.5 if tag_ == "small" else 4.0
        for n in row:
            ob = KIT[n]()
            mn, mx = L.bbox([ob])
            ob.location = (x - mn.x, -(mn.y + mx.y) / 2, 0)
            x += (mx.x - mn.x) + gap
            ob.data.materials.clear()
            ob.data.materials.append(mat)
            objs.append(ob)
            report.append((n, tris(ob), budget_for(n), round(mx.z - mn.z, 1)))
        fig = scale_figure()
        fmn, fmx = L.bbox([fig])
        fig.location = (-3.0, 0, 0)
        fig.data.materials.clear()
        fig.data.materials.append(mat)
        objs.append(fig)
        g = bpy.data.objects.new("ground", bpy.data.meshes.new("ground"))
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=2000)
        bm.to_mesh(g.data)
        scene.collection.objects.link(g)
        gm = bpy.data.materials.new("g")
        gm.use_nodes = True
        next(nd for nd in gm.node_tree.nodes if nd.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = \
            (0.11, 0.22, 0.06, 1)
        g.data.materials.append(gm)
        setup_light(scene)
        scene.render.resolution_x, scene.render.resolution_y = 2400, 1200
        ortho_camera(scene, objs, elev=14 if tag_ != "giantoak" else 8)
        scene.render.filepath = os.path.join(out_dir, "kit-%s.png" % tag_)
        bpy.ops.render.render(write_still=True)
    for n, t, b, h in report:
        print("KIT %-16s tris %5d budget %s height %.1f%s" % (n, t, b, h, "  OVER" if b and t > b else ""))


def single(out_dir, name, dist=1.6):
    L.reset(3)
    scene = bpy.context.scene
    mat = render_material()
    ob = KIT[name]()
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    mn, mx = L.bbox([ob])
    fig = scale_figure()
    fig.location = (mx.x + 3, 0, 0)
    fig.data.materials.clear()
    fig.data.materials.append(mat)
    setup_light(scene)
    c = (mn + mx) / 2
    r = (mx - mn).length
    camera(scene, c + Vector((0.55, 1.0, 0.35)).normalized() * r * dist, c, lens=40)
    scene.render.resolution_x, scene.render.resolution_y = 1400, 1100
    scene.render.filepath = os.path.join(out_dir, "kit-%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("KIT %s tris %d height %.1f" % (name, tris(ob), mx.z - mn.z))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(args[0]) if args else os.path.abspath("concepts/26-nature-kit-v2")
    if len(args) > 2 and args[1] == "--single":
        single(out, args[2])
    else:
        sheet(out, args[1:])
