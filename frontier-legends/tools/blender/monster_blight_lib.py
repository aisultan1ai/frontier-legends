"""Paint and body-part helpers shared by monster_blight_thornling.py and monster_blight_brute.py (not a model script)."""

import math

import bmesh
from mathutils import Matrix, Vector

import monster_lib as M
from monster_lib import V, srgb

SHADE = srgb(24, 18, 34)
SAP, SAP_H = srgb(176, 220, 30), srgb(240, 255, 150)
PAL = dict(bark_d=srgb(52, 40, 52), bark_m=srgb(96, 76, 88), bark_l=srgb(158, 134, 136), blot=srgb(120, 124, 96),
           thorn=srgb(222, 202, 160), thorn_b=srgb(98, 62, 70))


def sap_veins(P, scale, width, vec=None):
    d = P.voronoi(scale, "DISTANCE_TO_EDGE", P.warp(vec or P.shift(5.0), scale * 0.9, 0.5 / scale))
    return P.ramp(d, width, width * 0.4)


def paint_bark(P):
    """Fibres run along the limb (flow coordinates), dark in the grooves, pale on the ridges."""
    s, cs, sn = P.attr("flow_s"), P.attr("flow_c"), P.attr("flow_n")
    v = P.vec(P.math("MULTIPLY", s, 1.1), P.math("MULTIPLY", cs, 1.5), P.math("MULTIPLY", sn, 1.5))
    v = P.shift(11.0, v)
    fib = P.noise(3.2, 3, v, distort=0.35)
    big = P.noise(1.5, 2, P.shift(3.0))
    col = P.mix(PAL["bark_d"], PAL["bark_m"], P.ramp(fib, 0.36, 0.56))
    col = P.mix(col, PAL["bark_l"], P.math("MULTIPLY", P.ramp(fib, 0.55, 0.7), 0.6))
    nz = P.nz()
    col = P.mix(col, PAL["bark_l"], P.math("MULTIPLY", P.ramp(nz, 0.15, 1.0), 0.32))
    col = P.mix(col, PAL["bark_d"], P.math("MULTIPLY", P.ramp(nz, 0.0, -0.9), 0.5))
    # grey-green blight lichen in patches on the upper sides
    lm = P.ramp(P.math("ADD", big, P.math("MULTIPLY", nz, 0.10)), 0.60, 0.64)
    col = P.mix(col, PAL["blot"], P.math("MULTIPLY", lm, 0.65))
    col = P.mix(col, srgb(196, 172, 168), P.math("MULTIPLY", P.edge(0.05), 0.55))
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(P.ao(0.45), 0.7, 0.12), 0.88))
    h = P.math("ADD", P.math("MULTIPLY", fib, 0.05), P.math("MULTIPLY", lm, 0.008))
    # "moss" attribute = how much sap this part leaks: it wells up in the creases between the strands, and in a few
    # broken veins that run along the wood and fade out
    leak = P.attr("moss")
    where = P.noise(0.8, 1, P.shift(2.0))
    lv = P.vec(P.math("MULTIPLY", s, 0.45), P.math("MULTIPLY", cs, 0.9), P.math("MULTIPLY", sn, 0.9))
    thin = P.math("MULTIPLY", sap_veins(P, 2.0, 0.05, lv), P.ramp(where, 0.54, 0.66))
    crease = P.math("MULTIPLY", P.ramp(P.ao(0.3), 0.5, 0.28), P.ramp(where, 0.38, 0.58))
    vein = P.math("MULTIPLY", P.math("MAXIMUM", thin, crease), leak, clamp=True)
    halo = P.math("MULTIPLY", P.math("MULTIPLY", P.ramp(P.ao(0.55), 0.7, 0.3), P.ramp(where, 0.38, 0.58)), leak, clamp=True)
    col = P.mix(col, srgb(104, 116, 34), P.math("MULTIPLY", halo, 0.4))
    col = P.mix(col, SAP, vein)
    return col, h, P.mix((0, 0, 0, 1), SAP, vein)


def paint_thorn(P):
    s = P.attr("flow_s")
    n = P.noise(4.0, 2, P.shift(7.0))
    t = P.math("ADD", s, P.math("MULTIPLY", P.math("SUBTRACT", n, 0.5), 0.5))
    col = P.mix(PAL["thorn_b"], PAL["thorn"], P.ramp(t, 0.02, 0.42))
    col = P.mix(col, srgb(250, 240, 212), P.ramp(t, 0.6, 1.0))
    col = P.mix(col, srgb(255, 250, 232), P.math("MULTIPLY", P.edge(0.03), 0.5))
    col = P.mix(col, PAL["thorn_b"], P.math("MULTIPLY", P.ramp(P.nz(), 0.0, -0.9), 0.35))
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(P.ao(0.3), 0.6, 0.1), 0.75))
    return col, None, None


def paint_sap(P):
    n = P.noise(2.4, 2, P.shift(3.0), distort=0.8)
    col = P.mix(srgb(112, 158, 16), SAP_H, P.ramp(n, 0.36, 0.68))
    # dark membrane veins and a dark rim where the sac meets the wood
    col = P.mix(col, srgb(62, 70, 22), P.math("MULTIPLY", sap_veins(P, 4.0, 0.07), 0.8))
    col = P.mix(col, srgb(48, 52, 24), P.math("MULTIPLY", P.ramp(P.ao(0.35), 0.85, 0.3), 0.85))
    return col, P.math("MULTIPLY", n, 0.04), P.mix((0, 0, 0, 1), col, 0.9)


def paint_mouth(P):
    c = srgb(34, 14, 26)
    g = P.math("MULTIPLY", P.ramp(P.noise(3.0, 1), 0.4, 0.7), 0.25)
    return P.mix(c, SAP, g), None, None


def paint_leaf(P):
    s, a = P.attr("flow_s"), P.attr("flow_a")
    n = P.noise(3.0, 2, P.shift(5.0))
    col = P.mix(srgb(74, 40, 64), srgb(150, 84, 92), P.ramp(P.math("ADD", P.math("MULTIPLY", s, 0.5), n), 0.4, 1.0))
    col = P.mix(srgb(186, 140, 116), col, P.ramp(a, 0.03, 0.2))
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(P.ao(0.3), 0.6, 0.1), 0.6))
    return col, None, None


def paint_eye(P):
    c = P.mix(SAP, srgb(250, 255, 190), P.attr("rnd"))
    return c, None, c


def register():
    for k, fn in dict(bark=paint_bark, thorn=paint_thorn, sap=paint_sap, mouth=paint_mouth, leaf=paint_leaf,
                      eye=paint_eye).items():
        M.register(k, fn)
    M.CLAY.update(bark=(96, 78, 88), thorn=(222, 202, 160), sap=(190, 235, 60), mouth=(34, 14, 26), leaf=(140, 78, 86))


def skull(path, brow_y, eye_y, k=1.0):
    """Loft profile for a pod-like head. Angle 0 is up. Heavy brows, pinched eye sockets, a flat palate.
    k = head size relative to the thornling's."""
    def f(i, a):
        y = path[i][1]
        b = abs(math.atan2(math.sin(a), math.cos(a)))
        v = 1.0 + 0.30 * math.exp(-((y - brow_y) / (0.13 * k)) ** 2) * math.exp(-((b - 0.75) / 0.33) ** 2)
        v -= 0.22 * math.exp(-((y - eye_y) / (0.09 * k)) ** 2) * math.exp(-((b - 1.35) / 0.35) ** 2)
        return v * 0.72 if math.cos(a) < -0.35 else v
    return f


def seg_d(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - a - ab * t).length


def chain(bones, pts, soft=0.16):
    """Rigid in the middle of each bone, blended over `soft` studs on both sides of every joint."""
    pts = [Vector(p) for p in pts]

    def w(co):
        i = min(range(len(bones)), key=lambda k: seg_d(co, pts[k], pts[k + 1]))
        a, b = pts[i], pts[i + 1]
        L = (b - a).length
        t = max(0.0, min(L, (co - a).dot((b - a) / L)))
        if i > 0 and t < soft:
            k = 0.5 * (1 - t / soft)
            return {bones[i]: 1 - k, bones[i - 1]: k}
        if i < len(bones) - 1 and L - t < soft:
            k = 0.5 * (1 - (L - t) / soft)
            return {bones[i]: 1 - k, bones[i + 1]: k}
        return {bones[i]: 1.0}
    return w


def leaf(base, direction, length, width, droop, normal, segs=3):
    """A torn dead leaf: a folded blade with a notched outline, both sides."""
    d = Vector(direction).normalized()
    n = (Vector(normal) - d * Vector(normal).dot(d)).normalized()
    side = d.cross(n)
    bm = bmesh.new()
    flow, rows = {}, []
    prof = [0.35, 1.0, 0.8, 0.45][:segs + 1]
    for k in range(segs):
        t = k / segs
        c = Vector(base) + d * length * t - Vector((0, 0, 1)) * droop * length * t * t
        w = width * prof[k] * (1.0 if k % 2 else 0.8)
        m = bm.verts.new(c)
        l = bm.verts.new(c + side * w + n * w * 0.35 + d * length * 0.09)
        r = bm.verts.new(c - side * w + n * w * 0.35 + d * length * 0.02)
        flow[m], flow[l], flow[r] = (t, 0.0), (t, 1.0), (t, 1.0)
        rows.append((l, m, r))
    tip = bm.verts.new(Vector(base) + d * length - Vector((0, 0, 1)) * droop * length)
    flow[tip] = (1.0, 0.3)
    for k in range(segs - 1):
        for j in range(2):
            bm.faces.new((rows[k][j], rows[k + 1][j], rows[k + 1][j + 1], rows[k][j + 1]))
    bm.faces.new((rows[-1][0], tip, rows[-1][1]))
    bm.faces.new((rows[-1][1], tip, rows[-1][2]))
    n0 = dict(flow)
    dup = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])
    for old, new in dup["vert_map"].items():
        if old in n0:
            flow[new] = n0[old]
    bmesh.ops.reverse_faces(bm, faces=[f for f in dup["geom"] if isinstance(f, bmesh.types.BMFace)])
    return bm, flow


def gem_eye(c, s, w, h, slant, depth, facing):
    """A slanted, faceted eye. s = side (+1 right), facing = outward normal of the face at the eye."""
    f = Vector(facing).normalized()
    x = Vector((0, 0, 1)).cross(f).normalized() * -1
    x = x if x.x * s > 0 else -x
    z = f.cross(x) if f.cross(x).z > 0 else x.cross(f)
    bm = bmesh.new()
    pts = [(-1, -0.35), (-0.4, 0.55), (0.55, 0.85), (1.05, 0.55), (0.5, -0.45), (-0.4, -0.85)]
    fr = [bm.verts.new(Vector(c) + x * px * w + z * (pz * h + px * w * slant)) for px, pz in pts]
    bk = [bm.verts.new(v.co - f * depth) for v in fr]
    top = bm.verts.new(Vector(c) + f * depth * 0.35)
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((fr[i], fr[j], top))
        bm.faces.new((fr[i], bk[i], bk[j], fr[j]))
    bm.faces.new(bk)
    return bm


def bladder(c, r, u=8, v=6, normal=None):
    """A swollen sap sac: lumpy, sagging, never a clean ball. normal = the way it bulges (default: straight down)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1)
    for q in bm.verts:
        a = math.atan2(q.co.y, q.co.x)
        k = 1 + 0.10 * math.cos(3 * a + 1.3) + 0.12 * math.sin(4.1 * q.co.z + a)
        q.co = V(q.co.x * k, q.co.y * k, q.co.z * (1.0 if q.co.z > 0 else 1.15))
        q.co.x *= 1 - 0.18 * q.co.z
        q.co.y *= 1 - 0.18 * q.co.z
    R = Matrix.Identity(4) if normal is None else (-Vector(normal)).to_track_quat("Z", "Y").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ R @ Matrix.Diagonal((*r, 1)), verts=bm.verts[:])
    return bm


def slab(c, down, normal, w, h, thick, lift, rng, teeth=5):
    """A shard of dead bark: bowed across, tapering at the top, torn into teeth at the lower edge, lifted there."""
    n = Vector(normal).normalized()
    d = Vector(down)
    d = (d - n * d.dot(n)).normalized()
    x = d.cross(n)
    cols = teeth
    bm = bmesh.new()
    rows = []
    for j, (t, wf) in enumerate(((-1.0, 0.55), (-0.45, 0.95), (0.35, 1.0), (1.0, 0.86))):
        row = []
        for i in range(cols):
            u = -1 + 2 * i / (cols - 1)
            tt = t
            if j == 3:
                tt += rng.uniform(0.18, 0.5) if i % 2 else rng.uniform(-0.28, -0.02)
            if j == 0:
                tt += rng.uniform(-0.18, 0.14)
            ww = wf * rng.uniform(0.92, 1.08)
            bow = -0.30 * u * u * w + (0.05 * w if i % 2 else -0.03 * w)
            row.append(Vector(c) + x * (u * ww * w) + d * (tt * h) + n * (bow + lift * (t + 1) / 2))
        rows.append(row)
    top = [[bm.verts.new(p + n * thick * (1.0 if j < 3 else 0.35)) for p in r] for j, r in enumerate(rows)]
    bot = [[bm.verts.new(p - n * thick * 0.6) for p in r] for r in rows]
    for j in range(3):
        for i in range(cols - 1):
            bm.faces.new((top[j][i], top[j + 1][i], top[j + 1][i + 1], top[j][i + 1]))
    for j in (2,):  # the underside is only visible under the lifted lower edge
        for i in range(cols - 1):
            bm.faces.new((bot[j][i], bot[j][i + 1], bot[j + 1][i + 1], bot[j + 1][i]))
    for i in range(cols - 1):
        bm.faces.new((top[3][i], bot[3][i], bot[3][i + 1], top[3][i + 1]))
        bm.faces.new((top[0][i], top[0][i + 1], bot[0][i + 1], bot[0][i]))
    for j in range(3):
        bm.faces.new((top[j][0], bot[j][0], bot[j + 1][0], top[j + 1][0]))
        bm.faces.new((top[j][-1], top[j + 1][-1], bot[j + 1][-1], bot[j][-1]))
    bm.normal_update()
    if sum(f.normal.dot(n) * f.calc_area() for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    return bm


def ellipsoid(c, r, u=8, v=6):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ Matrix.Diagonal((*r, 1)), verts=bm.verts[:])
    return bm
