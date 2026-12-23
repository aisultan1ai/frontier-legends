"""Shared helpers for the Plan 1.0 monster models (tools/blender/monster_*.py). Not a model script itself.

How the look is made (no photo textures, no Rodin):
  * Geometry is built directly as the low-poly game mesh: chiselled convex stones cut against each other, lofted
    limbs with real edge loops, braided vines, draped moss.
  * Every surface kind has a procedural "paint" shader (brush patches, edge highlights from a bevel node, blue-violet
    occlusion, cracks, moss). bake() paints it into one colour map, one normal map and one glow map per monster.

Conventions (as the forest props): 1 unit = 1 stud, Z up, the front is Blender +Y (Roblox -Z after the usual 180
degree import turn), so the monster's own right is +X. Pivot = bottom centre, identity transforms.
Bones: every part records the bone it follows in a vertex group (soft limbs get blended weights), so the rigger can
start from the .blend instead of guessing.
"""

import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
MODELS = os.path.join(ROOT, "models")
CONCEPTS = os.path.join(ROOT, "concepts", "28-monsters-v2")


def reset(seed=0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    noise.seed_set(seed)


def V(*a):
    return Vector(a)


def srgb(r, g, b):
    """sRGB 0..255 -> linear, for shader nodes."""
    def f(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)


# ------------------------------------------------------------------------------------------------ parts

class Build:
    """Collects parts. Each part is an object with a kind (material), a bone and per-vertex paint attributes."""

    def __init__(self):
        self.parts = []

    def add(self, bm, name, kind, bone, rnd=0.5, moss=0.0, smooth=True, weights=None, rune=None, flow=None,
            layer="Body", recalc=True):
        """weights: optional fn(co) -> {bone: w}. rune: optional (origin, u, v) frame. flow: {BMVert: (along, around)}"""
        if recalc:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.verts.ensure_lookup_table()
        bm.verts.index_update()
        me = bpy.data.meshes.new(name)
        fl = None
        if flow:
            fl = [(0.0, 0.0)] * len(bm.verts)
            for v, f in flow.items():
                if v.is_valid:
                    fl[v.index] = f
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.materials.append(kind_material(kind))
        for p in me.polygons:
            p.use_smooth = smooth
        n = len(me.vertices)

        def attr(nm, values):
            a = me.attributes.new(nm, "FLOAT", "POINT")
            a.data.foreach_set("value", values)
        attr("rnd", [rnd] * n)
        attr("moss", [moss] * n)
        attr("flow_s", [f[0] for f in fl] if fl else [0.0] * n)
        attr("flow_a", [f[1] for f in fl] if fl else [0.0] * n)
        # the angle as cos/sin, so the pattern has no seam where it wraps around
        attr("flow_c", [math.cos(math.tau * f[1]) for f in fl] if fl else [1.0] * n)
        attr("flow_n", [math.sin(math.tau * f[1]) for f in fl] if fl else [0.0] * n)
        ru, rv, rn = [9.0] * n, [9.0] * n, [0.0] * n
        if rune:
            o, u, w = rune
            nn = w.cross(u)
            for i, v in enumerate(me.vertices):
                d = v.co - o
                ru[i], rv[i], rn[i] = d.dot(u), d.dot(w), d.dot(nn)
        attr("rune_u", ru)
        attr("rune_v", rv)
        attr("rune_n", rn)
        if weights:
            groups = {}
            for v in me.vertices:
                for b, w in weights(v.co).items():
                    if w > 0.005:
                        if b not in groups:
                            groups[b] = ob.vertex_groups.new(name=b)
                        groups[b].add([v.index], w, "REPLACE")
        else:
            ob.vertex_groups.new(name=bone).add(range(n), 1.0, "REPLACE")
        ob["layer"] = layer
        self.parts.append(ob)
        return ob

    def layer(self, name):
        obs = [o for o in self.parts if o["layer"] == name]
        if not obs:
            return None
        ob = join(obs, name)
        self.parts = [o for o in self.parts if o not in obs] + [ob]
        ob["layer"] = name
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
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


# ------------------------------------------------------------------------------------------------ stones

class Stone:
    """A chiselled boulder: half-spaces tangent to a boxy superellipsoid, later cut against its neighbours."""

    def __init__(self, name, bone, c, half, rot=(0, 0, 0), extra=8, p=3.2, seed=0, jitter=10, fit=True, bevel=0.07,
                 moss=0.0, rune=None, frame=None, tone=None, planes=()):
        rng = random.Random(seed * 7919 + hash_name(name))
        self.name, self.bone, self.c = name, bone, Vector(c)
        R = Euler([math.radians(a) for a in rot], "XYZ").to_matrix()
        if frame is not None:
            R = frame @ R
        self.R, self.half, self.p, self.fit, self.bevel = R, Vector(half), p, fit, bevel
        self.moss, self.rune = moss, rune
        self.tone = rng.random() if tone is None else tone
        self.planes = []
        dirs = [V(1, 0, 0), V(-1, 0, 0), V(0, 1, 0), V(0, -1, 0), V(0, 0, 1), V(0, 0, -1)]
        # diagonals spread evenly, then jittered: chamfers and broken corners rather than a ball
        off = rng.random() * 6.28
        for k in range(extra):
            z = 1 - 2 * (k + 0.5) / extra
            r = math.sqrt(1 - z * z)
            a = off + k * 2.39996
            dirs.append(V(r * math.cos(a), r * math.sin(a), z))
        for i, d in enumerate(dirs):
            j = math.radians(jitter if i < 6 else jitter * 1.6)
            d = (d + V(rng.gauss(0, j), rng.gauss(0, j), rng.gauss(0, j))).normalized()
            n = (R @ d).normalized()
            h = self.support(n) * (rng.uniform(0.9, 1.0) if i < 6 else rng.uniform(0.84, 0.98))
            self.planes.append((n, self.c + n * h))
        for n, h in planes:  # extra planes in the local frame: (normal, distance)
            n = (R @ Vector(n)).normalized()
            self.planes.append((n, self.c + n * h))

    def support(self, n):
        q = self.p / (self.p - 1)
        l = self.R.transposed() @ n
        return sum(abs(l[i] * self.half[i]) ** q for i in range(3)) ** (1 / q)

    def mesh(self):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=2 * 1.6 * max(self.half))
        bmesh.ops.transform(bm, matrix=Matrix.Translation(self.c) @ self.R.to_4x4(), verts=bm.verts[:])
        for n, co in self.planes:
            geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
            res = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=n, clear_outer=True)
            edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
            if len(edges) >= 3:
                bmesh.ops.contextual_create(bm, geom=edges)
        if not bm.faces:
            return bm
        short = 0.2 * min(self.half) + 0.03
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=short)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges[:])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        return bm


def hash_name(s):
    h = 0
    for ch in s:
        h = (h * 131 + ord(ch)) % 1000003
    return h


def fit_stones(stones, gap=0.07):
    """Cut every overlapping pair along a shared plane, so the stones lock together like dry-stone masonry."""
    fs = [s for s in stones if s.fit]
    for i, a in enumerate(fs):
        for b in fs[i + 1:]:
            D = b.c - a.c
            L = D.length
            d = D / L
            ra, rb = a.support(d), b.support(-d)
            if ra + rb <= L - gap:
                continue
            t = L * ra / (ra + rb)
            a.planes.append((d, a.c + d * (t - gap / 2)))
            b.planes.append((-d, a.c + d * (t + gap / 2)))


def front_face_frame(bm, direction):
    """Rune frame on the biggest face that looks along `direction`; 1 rune unit = the largest circle that fits."""
    d = Vector(direction).normalized()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    f = max(bm.faces, key=lambda q: q.calc_area() * max(0.0, q.normal.dot(d)) ** 2)
    c, n = f.calc_center_median(), f.normal.copy()
    rin = 9.0
    for e in f.edges:
        a, b = e.verts[0].co, e.verts[1].co
        ab = (b - a).normalized()
        rin = min(rin, ((c - a) - ab * (c - a).dot(ab)).length)
    u = V(0, 0, 1).cross(n)
    u = u.normalized() if u.length > 0.05 else V(1, 0, 0)
    k = 0.58 / rin
    return c, u * k, n.cross(u) * k


def add_stones(B, stones, kind="stone"):
    out = []
    for s in stones:
        bm = s.mesh()
        if len(bm.faces) < 4:
            print("STONE LOST", s.name)
            bm.free()
            continue
        if s.bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=s.bevel, segments=1, profile=0.5, affect="EDGES",
                            clamp_overlap=True)
            bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.012)
        rune = front_face_frame(bm, s.rune) if s.rune else None
        ob = B.add(bm, s.name, kind, s.bone, rnd=s.tone, moss=s.moss, rune=rune)
        if s.bevel:
            m = ob.modifiers.new("wn", "WEIGHTED_NORMAL")
            m.keep_sharp = False
            m.weight = 80
            activate(ob)
            bpy.ops.object.modifier_apply(modifier=m.name)
        else:
            for p in ob.data.polygons:
                p.use_smooth = False
        out.append(ob)
    return out


def drop_hidden(objs, reach=0.2, together=()):
    """Delete the big faces that touch a neighbour on the same bone: they can never be seen (stones stay closed
    at the joints, where different bones meet)."""
    info = [(o, o.vertex_groups[0].name, bvh_of([o])) for o in objs]
    n = 0
    for o, bone, _ in info:
        near = [t for q, b, t in info if q is not o and (b == bone or (b in together and bone in together))]
        big = sorted((p.area for p in o.data.polygons), reverse=True)
        limit = big[min(len(big) - 1, 9)]
        dead = []
        for p in o.data.polygons:
            if p.area < limit or len(p.vertices) < 4:
                continue
            c = p.center
            pts = [c] + [c.lerp(o.data.vertices[i].co, 0.66) for i in p.vertices]
            if all(any(t.ray_cast(q + p.normal * 0.002, p.normal, reach)[0] for t in near) for q in pts):
                dead.append(p.index)
        if dead:
            n += sum(len(o.data.polygons[i].vertices) - 2 for i in dead)
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.faces.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[bm.faces[i] for i in dead], context="FACES_ONLY")
            bm.to_mesh(o.data)
            bm.free()
    print("HIDDEN tris dropped", n)


def bone_frame(a, b, front=Vector((0, 1, 0))):
    """Local Z along a -> b, local Y toward the front, local X to the side."""
    z = (Vector(b) - Vector(a)).normalized()
    y = (front - z * front.dot(z)).normalized()
    x = y.cross(z)
    return Matrix((x, y, z)).transposed()


# ------------------------------------------------------------------------------------------------ lofts

def frames_along(pts, up=Vector((0, 1, 0))):
    n = len(pts)
    T = [(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(n)]
    ref = up if abs(T[0].dot(up)) < 0.93 else Vector((1, 0, 0))
    N = (ref - T[0] * ref.dot(T[0])).normalized()
    out = []
    for i in range(n):
        if i:
            N = T[i - 1].rotation_difference(T[i]) @ N
            N = (N - T[i] * N.dot(T[i])).normalized()
        out.append((T[i], N, T[i].cross(N)))
    return out


def catmull(ctrl, per=4):
    """Smooth curve through control points. ctrl: list of Vectors or tuples; extra components are interpolated too."""
    P = [tuple(c) for c in ctrl]
    P = [tuple(2 * a - b for a, b in zip(P[0], P[1]))] + P + [tuple(2 * a - b for a, b in zip(P[-1], P[-2]))]
    out = []
    for i in range(1, len(P) - 2):
        for k in range(per):
            t = k / per
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t +
                                    (3 * b - a - 3 * c + d) * t ** 3)
                             for a, b, c, d in zip(P[i - 1], P[i], P[i + 1], P[i + 2])))
    out.append(P[-2])
    return out


def loft(pts, radii, sides=8, lobes=0, lobe_depth=0.0, twist=0.0, phase=0.0, squash=None, start="cap", end="cap",
         tip=1.0, up=Vector((0, 1, 0)), jitter=0.0, rng=None, profile=None):
    """Ringed tube. lobes/lobe_depth/twist give a twisted-vine cross-section. squash: per-ring scale along N.
    profile(i, angle) -> extra radius factor. Returns bm, flow, rings."""
    rng = rng or random.Random(1)
    pts = [Vector(p[:3]) for p in pts]
    fr = frames_along(pts, up)
    bm = bmesh.new()
    flow, rings, s = {}, [], 0.0
    for i, (T, N, Bn) in enumerate(fr):
        if i:
            s += (pts[i] - pts[i - 1]).length
        ring = []
        for k in range(sides):
            a = phase + math.tau * k / sides + twist * s
            f = 1.0
            if lobes:
                f = 1 - lobe_depth * (1 - abs(math.cos(lobes * 0.5 * math.tau * k / sides)))
            if profile:
                f *= profile(i, a % math.tau)
            r = radii[i] * f * (1 + rng.uniform(-jitter, jitter))
            sq = squash[i] if squash else 1.0
            v = bm.verts.new(pts[i] + (N * math.cos(a) * sq + Bn * math.sin(a)) * r)
            flow[v] = (s, k / sides)
            ring.append(v)
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    if lobes:  # hard creases in the grooves between the strands
        for k in range(sides):
            if abs(math.cos(lobes * 0.5 * math.tau * k / sides)) < 0.05:
                for i in range(len(rings) - 1):
                    e = bm.edges.get((rings[i][k], rings[i + 1][k]))
                    if e:
                        e.smooth = False
    for ring, c, T, mode, sg, r, ss in ((rings[0], pts[0], fr[0][0], start, -1, radii[0], 0.0),
                                        (rings[-1], pts[-1], fr[-1][0], end, 1, radii[-1], s)):
        if mode == "cap":
            bm.faces.new(ring)
        elif mode == "point":
            tv = bm.verts.new(c + T * sg * r * tip)
            flow[tv] = (ss + sg * r * tip, 0.5)
            for k in range(sides):
                bm.faces.new((ring[k], ring[(k + 1) % sides], tv))
    return bm, flow, rings


def vine_path(pts, radii, a0, twist, r0, r1, t0=0.0, t1=1.0, lift=0.75, up=Vector((0, 1, 0))):
    """A strand wound around a limb: same path, pushed out to the surface, turning `twist` radians per stud."""
    P = [Vector(p[:3]) for p in pts]
    fr = frames_along(P, up)
    n = len(P)
    out, s = [], 0.0
    for i in range(n):
        if i:
            s += (P[i] - P[i - 1]).length
        t = i / (n - 1)
        if t < t0 or t > t1:
            continue
        T, N, Bn = fr[i]
        a = a0 + twist * s
        q = (t - t0) / max(1e-6, t1 - t0)
        r = r0 + (r1 - r0) * q
        out.append((*(P[i] + (N * math.cos(a) + Bn * math.sin(a)) * (radii[i] * 0.86 + r * lift)), r))
    return out


def thorn(base, direction, length, radius, curve=0.35, bend=Vector((0, 0, 1)), sides=5, rings=3):
    """A hooked thorn: a flat-sided cone that curves toward `bend`."""
    d = Vector(direction).normalized()
    bd = (Vector(bend) - d * Vector(bend).dot(d))
    bd = bd.normalized() if bd.length > 1e-4 else Vector((0, 0, 0))
    pts, rad = [], []
    for k in range(rings):
        t = k / rings
        pts.append(Vector(base) + d * length * t + bd * length * curve * t * t)
        rad.append(radius * (1 - t) ** 0.85)
    tipco = Vector(base) + d * length + bd * length * curve
    fr = frames_along(pts + [tipco], bd if bd.length else Vector((0, 1, 0)))
    bm = bmesh.new()
    flow, R = {}, []
    for k in range(rings):
        T, N, Bn = fr[k]
        ring = []
        for j in range(sides):
            a = math.tau * j / sides
            v = bm.verts.new(pts[k] + (N * math.cos(a) * 1.15 + Bn * math.sin(a) * 0.8) * rad[k])
            flow[v] = (k / rings, j / sides)
            ring.append(v)
        R.append(ring)
    tv = bm.verts.new(tipco)
    flow[tv] = (1.0, 0.5)
    for k in range(rings - 1):
        for j in range(sides):
            j2 = (j + 1) % sides
            bm.faces.new((R[k][j], R[k][j2], R[k + 1][j2], R[k + 1][j]))
    for j in range(sides):
        bm.faces.new((R[-1][j], R[-1][(j + 1) % sides], tv))
    return bm, flow


# ------------------------------------------------------------------------------------------------ moss and flora

def bvh_of(objs):
    verts, polys = [], []
    for o in objs:
        base = len(verts)
        verts += [v.co.copy() for v in o.data.vertices]
        polys += [[base + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(verts, polys)


def moss_drape(bvh, c, rx, ry, yaw=0.0, thick=0.16, drop=0.6, rings=4, spokes=16, seed=0, down=Vector((0, 0, -1)),
               fringe=0.35, reach=6.0):
    """A shaggy mat laid over the stones: raycast onto them, smoothed over the gaps, with a ragged hanging edge."""
    rng = random.Random(seed)
    down = Vector(down).normalized()
    up = -down
    ax = Vector((math.cos(yaw), math.sin(yaw), 0))
    ax = (ax - up * ax.dot(up)).normalized()
    ay = up.cross(ax)
    c = Vector(c)
    edge = [rng.uniform(0.78, 1.12) for _ in range(spokes)]

    def height(p):
        hit = bvh.ray_cast(p + up * reach, down, reach * 2)
        return (hit[0] - c).dot(up) if hit[0] else None
    h0 = height(c) or 0.0
    P = [[(0.0, 0.0)]]
    H = [[h0]]
    for r in range(1, rings + 1):
        f = (r / rings) ** 0.9
        row, hr = [], []
        for k in range(spokes):
            a = math.tau * (k + 0.5 * (r % 2)) / spokes
            e = 1 + (edge[k] - 1) * f
            x, y = rx * f * e * math.cos(a), ry * f * e * math.sin(a)
            h = height(c + ax * x + ay * y)
            prev = H[-1][k if len(H[-1]) > 1 else 0]
            lim = prev - drop * (1.6 if r == rings else 1.0)
            row.append((x, y))
            hr.append(max(h, lim) if h is not None else lim)
        P.append(row)
        H.append(hr)
    raw = [list(h) for h in H]
    for _ in range(2):  # relax over gaps, never below the stone
        for r in range(1, rings + 1):
            for k in range(spokes):
                nb = [H[r][(k - 1) % spokes], H[r][(k + 1) % spokes], H[r - 1][k if len(H[r - 1]) > 1 else 0]]
                H[r][k] = max(raw[r][k], 0.45 * H[r][k] + 0.55 * sum(nb) / 3)
    bm = bmesh.new()
    rows = []
    for r in range(rings + 1):
        row = []
        for k in range(len(P[r])):
            x, y = P[r][k]
            lump = thick * (1 + 0.7 * noise.noise(Vector((x * 1.3 + seed, y * 1.3, 0.3))) + rng.uniform(-0.2, 0.2))
            if r == rings:
                lump *= 0.35
            row.append(bm.verts.new(c + ax * x + ay * y + up * (H[r][k] + lump)))
        rows.append(row)
    # ragged edge: tongues hanging down, tucked slightly inward so the mat has thickness
    skirt = []
    for k in range(spokes):
        v = rows[-1][k]
        out = (v.co - c)
        out = (out - up * out.dot(up)).normalized()
        L = fringe * (rng.uniform(0.8, 1.7) if k % 2 == 0 else rng.uniform(0.05, 0.3))
        skirt.append(bm.verts.new(v.co - up * L - out * 0.05 + V(0, 0, 0)))
    rows.append(skirt)
    for k in range(spokes):
        k2 = (k + 1) % spokes
        bm.faces.new((rows[0][0], rows[1][k], rows[1][k2]))
    for r in range(1, len(rows) - 1):
        for k in range(spokes):
            k2 = (k + 1) % spokes
            a, b, cc, d = rows[r][k], rows[r + 1][k], rows[r + 1][k2], rows[r][k2]
            if r % 2 == 1:
                bm.faces.new((a, b, d))
                bm.faces.new((b, cc, d))
            else:
                bm.faces.new((a, b, cc))
                bm.faces.new((a, cc, d))
    bm.normal_update()
    if sum(f.normal.dot(up) * f.calc_area() for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    edge_pts = [v.co.copy() for v in rows[-2]]
    return bm, edge_pts


def two_sided(bm):
    g = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])["geom"]
    bmesh.ops.reverse_faces(bm, faces=[f for f in g if isinstance(f, bmesh.types.BMFace)])


def fern_frond(base, direction, length, width, droop=0.5, segs=6):
    """One frond: a drooping rib with saw-tooth leaflets, both sides."""
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 0, 1)))
    side = side.normalized() if side.length > 0.05 else Vector((1, 0, 0))
    pts = []
    for k in range(segs + 1):
        t = k / segs
        pts.append(Vector(base) + d * length * t - Vector((0, 0, 1)) * droop * length * t * t)
    bm = bmesh.new()
    flow = {}
    mid = [bm.verts.new(p) for p in pts]
    for k, v in enumerate(mid):
        flow[v] = (k / segs, 0.0)
    for k in range(segs):
        t = (k + 0.35) / segs
        w = width * math.sin(math.pi * min(1.0, 0.18 + 0.82 * t)) ** 0.8
        fwd = (pts[k + 1] - pts[k])
        for sg in (-1, 1):
            tipv = bm.verts.new(pts[k] + fwd * 1.15 + side * sg * w - Vector((0, 0, 0.22 * w)))
            flow[tipv] = (t, 1.0)
            tri = (mid[k], tipv, mid[k + 1]) if sg > 0 else (mid[k], mid[k + 1], tipv)
            bm.faces.new(tri)
    n0 = {v: f for v, f in flow.items()}
    dup = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])
    for old, new in dup["vert_map"].items():
        if old in n0:
            flow[new] = n0[old]
    bmesh.ops.reverse_faces(bm, faces=[f for f in dup["geom"] if isinstance(f, bmesh.types.BMFace)])
    return bm, flow


def strand(base, length, width, out, seed=0):
    """A hanging moss strand: a thin tapered prism (3 sides), so it is visible from everywhere."""
    rng = random.Random(seed)
    pts = [Vector(base), Vector(base) + V(0, 0, -0.45 * length) + Vector(out) * 0.05,
           Vector(base) + V(rng.uniform(-.05, .05), rng.uniform(-.05, .05), -0.85 * length) + Vector(out) * 0.03]
    bm, flow, _ = loft(pts, [width, width * 0.8, width * 0.4], sides=3, start="cap", end="point", tip=2.0)
    return bm, flow


# ------------------------------------------------------------------------------------------------ paint shaders

_KINDS = {}
_MATS = {}


def register(kind, fn):
    """fn(P) builds the paint for one surface kind and returns (colour socket, height socket or None, glow or None)."""
    _KINDS[kind] = fn


def kind_material(kind):
    if kind not in _MATS or _MATS[kind].name not in bpy.data.materials:
        m = bpy.data.materials.new("kind_" + kind)
        m.use_nodes = True
        _MATS[kind] = m
    return _MATS[kind]


class Paint:
    """Small node-graph helper. Every method returns an output socket."""

    def __init__(self, mat):
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self.geo = self.nt.nodes.new("ShaderNodeNewGeometry")
        self.pos = self.nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]

    def node(self, t, **props):
        n = self.nt.nodes.new(t)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def link(self, sock, value):
        if isinstance(value, bpy.types.NodeSocket):
            self.nt.links.new(value, sock)
        else:
            sock.default_value = value

    def attr(self, name):
        n = self.node("ShaderNodeAttribute", attribute_name=name)
        return n.outputs["Fac"]

    def math(self, op, a, b=0.0, c=0.0, clamp=False):
        n = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.link(n.inputs[0], a)
        self.link(n.inputs[1], b)
        self.link(n.inputs[2], c)
        return n.outputs[0]

    def ramp(self, x, lo, hi, a=0.0, b=1.0):
        n = self.node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        for s, v in zip(n.inputs[:5], (x, lo, hi, a, b)):
            self.link(s, v)
        return n.outputs[0]

    def mix(self, a, b, f, mode="MIX"):
        n = self.node("ShaderNodeMix", data_type="RGBA", blend_type=mode, clamp_factor=True)
        self.link(n.inputs[0], f)
        self.link(n.inputs[6], a)
        self.link(n.inputs[7], b)
        return n.outputs[2]

    def vec(self, x, y, z=0.0):
        n = self.node("ShaderNodeCombineXYZ")
        for s, v in zip(n.inputs, (x, y, z)):
            self.link(s, v)
        return n.outputs[0]

    def shift(self, amount, vec=None):
        """Position offset by a per-part random value, so neighbours never share a pattern."""
        n = self.node("ShaderNodeVectorMath", operation="ADD")
        self.link(n.inputs[0], vec or self.pos)
        k = self.math("MULTIPLY", self.attr("rnd"), amount)
        self.link(n.inputs[1], self.vec(k, k, k))
        return n.outputs[0]

    def noise(self, scale, detail=2.0, vec=None, rough=0.5, distort=0.0):
        n = self.node("ShaderNodeTexNoise")
        self.link(n.inputs["Vector"], vec or self.pos)
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distort
        return n.outputs[0]

    def warp(self, vec, scale, amount):
        n = self.node("ShaderNodeTexNoise")
        self.link(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        s = self.node("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        self.link(s.inputs[0], n.outputs["Color"])
        s.inputs[1].default_value = (amount, amount, amount)
        self.link(s.inputs[2], vec)
        return s.outputs[0]

    def voronoi(self, scale, feature="F1", vec=None, out="Distance", rand=1.0):
        n = self.node("ShaderNodeTexVoronoi", feature=feature)
        self.link(n.inputs["Vector"], vec or self.pos)
        n.inputs["Scale"].default_value = scale
        n.inputs["Randomness"].default_value = rand
        if feature == "SMOOTH_F1":
            n.inputs["Smoothness"].default_value = 0.35
        return n.outputs[out]

    def nz(self):
        n = self.node("ShaderNodeSeparateXYZ")
        self.link(n.inputs[0], self.geo.outputs["Normal"])
        return n.outputs[2]

    def z(self):
        n = self.node("ShaderNodeSeparateXYZ")
        self.link(n.inputs[0], self.pos)
        return n.outputs[2]

    def edge(self, radius=0.09):
        """0..1 along convex edges (rounded normal differs from the face normal)."""
        b = self.node("ShaderNodeBevel", samples=6)
        b.inputs["Radius"].default_value = radius
        d = self.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        self.link(d.inputs[0], b.outputs[0])
        self.link(d.inputs[1], self.geo.outputs["True Normal"])
        return self.ramp(self.math("SUBTRACT", 1.0, d.outputs["Value"]), 0.015, 0.16)

    def ao(self, dist=0.8, samples=12):
        n = self.node("ShaderNodeAmbientOcclusion", samples=samples)
        n.inputs["Distance"].default_value = dist
        return n.outputs["AO"]


def _finish_material(mat, kind, mode):
    P = Paint(mat)
    colour, height, glow = _KINDS[kind](P)
    out = P.node("ShaderNodeOutputMaterial")
    if mode == "normal":
        bs = P.node("ShaderNodeBsdfDiffuse")
        if height is not None:
            bp = P.node("ShaderNodeBump")
            bp.inputs["Strength"].default_value = 1.0
            bp.inputs["Distance"].default_value = 1.0
            P.link(bp.inputs["Height"], height)
            P.nt.links.new(bp.outputs[0], bs.inputs["Normal"])
        P.nt.links.new(bs.outputs[0], out.inputs[0])
    else:
        em = P.node("ShaderNodeEmission")
        if mode == "cover":
            em.inputs[0].default_value = (1, 1, 1, 1)
        elif mode == "glow":
            em.inputs[0].default_value = (0, 0, 0, 1)
            if glow is not None:
                P.link(em.inputs[0], glow)
        else:
            P.link(em.inputs[0], colour)
        P.nt.links.new(em.outputs[0], out.inputs[0])
    return mat


# ------------------------------------------------------------------------------------------------ UV, bake, export

def unwrap(objs, angle=62, margin=0.0022):
    """One shared atlas for every object of the monster."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), margin_method="FRACTION", island_margin=margin,
                             area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    # smart_project packs each object on its own, so the objects would overlap: pack them all together
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, scale=True, margin_method="FRACTION",
                            margin=margin, shape_method="CONVEX")
    bpy.ops.object.mode_set(mode="OBJECT")
    area = 0.0
    for o in objs:
        uv = np.empty(len(o.data.loops) * 2)
        o.data.uv_layers[0].data.foreach_get("uv", uv)
        assert uv.min() > -1e-4 and uv.max() < 1.0001, "UVs outside the atlas"
        uv = uv.reshape(-1, 2)
        for p in o.data.polygons:
            q = uv[list(p.loop_indices)]
            area += abs(np.dot(q[:, 0], np.roll(q[:, 1], -1)) - np.dot(q[:, 1], np.roll(q[:, 0], -1))) / 2
    print("UV atlas used %.0f%%" % (area * 100))


def triangulate(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY",
                          ngon_method="BEAUTY")
    bm.to_mesh(ob.data)
    bm.free()


def _cycles(samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    if not os.environ.get("MONSTER_GPU"):  # Metal spends 10+ minutes compiling kernels when the Mac is short of memory
        sc.cycles.device = "CPU"
        return sc
    pr = bpy.context.preferences.addons["cycles"].preferences
    try:
        pr.compute_device_type = "METAL"
        pr.get_devices()
        for d in pr.devices:
            d.use = d.type == "METAL"
        sc.cycles.device = "GPU"
    except Exception as e:  # noqa: BLE001
        print("no GPU:", e)
    return sc


def pad(px, cover, steps):
    """Grow the painted texels outward so mipmaps never pull in the background."""
    px, cover = px.copy(), cover.copy()
    for _ in range(steps):
        acc, n = np.zeros_like(px), np.zeros(cover.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            c = np.roll(cover, (dy, dx), (0, 1))
            acc += np.roll(px, (dy, dx), (0, 1)) * c[:, :, None]
            n += c
        new = (~cover) & (n > 0)
        px[new] = acc[new] / n[new][:, None]
        cover |= new
    if (~cover).any():
        px[~cover] = px[cover].mean(0)
    return px


def bake(objs, name, size=2048, samples=12, glow=False, folder=None):
    """Bake colour, normal (and glow) of every object into shared images, then give them one final material."""
    folder = folder or os.environ.get("MONSTER_TEXDIR") or os.path.join(MODELS, "monsters-tex")
    os.makedirs(folder, exist_ok=True)
    sc = _cycles(samples)
    images = {}
    mats = {}
    for o in objs:
        for m in o.data.materials:
            mats[m.name] = m
    modes = [("cover", "EMIT"), ("color", "EMIT"), ("normal", "NORMAL")] + ([("glow", "EMIT")] if glow else [])
    for mode, btype in modes:
        img = bpy.data.images.new("%s_%s" % (name, mode), size, size, alpha=False)
        img.colorspace_settings.name = "Non-Color" if mode == "normal" else "sRGB"
        if mode != "cover":
            images[mode] = img
        for mname, m in mats.items():
            _finish_material(m, mname[5:], mode)
            t = m.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = img
            m.node_tree.nodes.active = t
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        sc.cycles.samples = {"normal": 4, "cover": 1}.get(mode, samples)
        # margin 0: Blender grows each object's margin over its neighbours, so the edges are padded below instead
        bpy.ops.object.bake(type=btype, margin=0, use_clear=True)
        if mode == "cover":
            cover = np.empty(size * size * 4, np.float32)
            img.pixels.foreach_get(cover)
            cover = cover.reshape(size, size, 4)[:, :, 0] > 0.5
            continue
        px = np.empty(size * size * 4, np.float32)
        img.pixels.foreach_get(px)
        px = pad(px.reshape(size, size, 4), cover, 8)
        px[:, :, 3] = 1.0
        img.pixels.foreach_set(px.ravel())
        img.filepath_raw = os.path.join(folder, "%s_%s.png" % (name, mode))
        img.file_format = "PNG"
        img.save()
        print("BAKED", img.filepath_raw)
    final = final_material(name, images)
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(final)
        for p in o.data.polygons:
            p.material_index = 0
    return images


def final_material(name, images):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Roughness"].default_value = 0.9
    bs.inputs["Specular IOR Level"].default_value = 0.25
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = images["color"]
    nt.links.new(t.outputs[0], bs.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = images["normal"]
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    if "glow" in images:
        te = nt.nodes.new("ShaderNodeTexImage")
        te.image = images["glow"]
        nt.links.new(te.outputs[0], bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value = 1.0
    return m


def bbox(objs):
    c = np.concatenate([np.array([v.co[:] for v in o.data.vertices]) for o in objs])
    return Vector(c.min(0)), Vector(c.max(0))


def ground(objs, height=None, box=None):
    """Feet on z = 0, centred under the body in x; y keeps the feet centred. Optional uniform scale to a height."""
    mn, mx = box or bbox(objs)  # box: measure something else, e.g. only the body two variants share
    s = height / (mx.z - mn.z) if height else 1.0
    M = Matrix.Scale(s, 4) @ Matrix.Translation((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z))
    for o in objs:
        o.data.transform(M)
        o.data.update()
    return M


def export(objs, path, label):
    if os.path.exists(path) and not os.environ.get("MONSTER_OVERWRITE"):
        raise SystemExit("refusing to overwrite " + path + " (set MONSTER_OVERWRITE=1 to rebuild your own file)")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    keep = {"UVMap"}
    for o in objs:
        for a in [a.name for a in o.data.attributes if a.name in
                  ("rnd", "moss", "flow_s", "flow_a", "flow_c", "flow_n", "rune_u", "rune_v", "rune_n")]:
            o.data.attributes.remove(o.data.attributes[a])
        assert {l.name for l in o.data.uv_layers} == keep
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_tangents=False, export_image_format="AUTO",
                              export_vertex_color="NONE")
    mn, mx = bbox(objs)
    d = mx - mn
    print("RESULT %s tris=%d (%s) WxHxD=%.2f x %.2f x %.2f -> %s" % (
        label, sum(tri_count(o) for o in objs), ", ".join("%s %d" % (o.name, tri_count(o)) for o in objs),
        d.x, d.z, d.y, path))


# ------------------------------------------------------------------------------------------------ clay preview

CLAY = {"stone": (134, 128, 116), "moss": (96, 128, 44), "core": (52, 44, 38), "root": (120, 88, 56), "fern": (120, 160, 60),
        "cap": (200, 146, 92), "eye": (255, 180, 60), "socket": (22, 20, 24), "crystal": (255, 160, 50)}


def clay(objs, path, views=("front", "34"), res=800, zoom=1.0, focus=None):
    """Fast shape check with the Workbench engine (no bake): one image per view, colours by surface kind."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light, sh.color_type = "STUDIO", "MATERIAL"
    sh.show_shadows, sh.show_cavity, sh.cavity_type = True, True, "BOTH"
    sh.shadow_intensity = 0.45
    sc.display.light_direction = (-0.35, -0.45, 0.82)
    sc.view_settings.view_transform = "Standard"
    for m in bpy.data.materials:
        c = CLAY.get(m.name[5:])
        if c:
            m.diffuse_color = srgb(*c)
    mn, mx = bbox(objs)
    c = Vector(focus) if focus else (mn + mx) / 2
    size = max(mx - mn) / zoom
    d = size * 2.35
    eyes = {"front": (0, d, size * 0.12), "side": (d, 0, size * 0.12), "34": (d * 0.62, d * 0.75, size * 0.42),
            "back": (-d * 0.55, -d * 0.8, size * 0.5)}
    w = bpy.data.worlds.new("w")
    w.color = (0.45, 0.5, 0.56)
    sc.world = w
    for v in views:
        cam = bpy.data.cameras.new("c")
        cam.lens = 60
        o = bpy.data.objects.new("c", cam)
        o.location = c + Vector(eyes[v])
        o.rotation_euler = (c - o.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
        sc.camera = o
        sc.render.resolution_x = sc.render.resolution_y = res
        sc.render.filepath = "%s-%s.png" % (path, v)
        bpy.ops.render.render(write_still=True)


# ------------------------------------------------------------------------------------------------ starter skeleton

def skeleton(objs, bones, T, name):
    """A starter armature that matches the vertex groups. It stays in the source .blend; the GLB has no rig.
    bones: name -> (head, tail, parent), in the coordinates the model was built in (T = the transform ground() made)."""
    arm = bpy.data.armatures.new(name + "_rig")
    rig = bpy.data.objects.new(name + "_rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    root = arm.edit_bones.new("Root")
    root.head, root.tail, root.use_deform = (0, 0, 0), (0, 0.5, 0), False
    for b, (h, t, parent) in bones.items():
        e = arm.edit_bones.new(b)
        e.head, e.tail = T @ Vector(h), T @ Vector(t)
        e.parent = arm.edit_bones[parent or "Root"]
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        used = {g.name for g in o.vertex_groups}
        missing = used - set(bones)
        assert not missing, "vertex groups without a bone: %s" % missing
        for v in o.data.vertices:
            w = [g.weight for g in v.groups]
            assert w and len(w) <= 4 and abs(sum(w) - 1) < 0.02, (o.name, v.index, w)
        m = o.modifiers.new("rig", "ARMATURE")
        m.object = rig
    print("RIG", name, len(bones) + 1, "bones; every vertex weighted, 4 influences or fewer")
    return rig


def save_blend(objs, bones, T, name):
    """Source .blend for the rigger: meshes with vertex groups, packed textures, starter skeleton."""
    path = os.environ.get("MONSTER_BLEND")
    if not path:
        return
    rig = skeleton(objs, bones, T, name)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    for o in objs:
        o.modifiers.remove(o.modifiers["rig"])
    bpy.data.objects.remove(rig, do_unlink=True)
    print("BLEND", path)
