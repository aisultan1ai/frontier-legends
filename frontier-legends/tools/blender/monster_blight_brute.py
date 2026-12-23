"""Blight Brute (Assets.Monsters.blight_brute), 5.25 studs tall, level 18-20, slams the ground.

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/monster_blight_brute.py -- <out.glb> [tex size]

Not a bigger thornling: a lopsided hulk. A stump-like humped back plated with slabs of dead bark and broken branches,
a small low head with a heavy underbite and two tusk thorns, and a right arm that has grown into a huge knotted root
club for the ground slam; the left arm keeps a clawed hand. Sap blisters swell on the hump and the club.

Front = Blender +Y, its right = +X. The club bends at shoulder, elbow and wrist like a normal arm.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import monster_lib as M  # noqa: E402
import monster_blight_lib as L  # noqa: E402
from monster_lib import V, srgb  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0])
TEX = int(args[1]) if len(args) > 1 else 1024
NAME, HEIGHT, SEED = "blight_brute", 5.25, 34
rng = random.Random(SEED)
M.reset(SEED)
# colder, darker violet wood than the thornling
L.PAL.update(bark_d=srgb(44, 34, 54), bark_m=srgb(82, 66, 92), bark_l=srgb(142, 122, 142), blot=srgb(108, 118, 88),
             thorn=srgb(214, 190, 146), thorn_b=srgb(92, 52, 72))
L.register()
B = M.Build()

J = {
    "hips": V(0, -0.45, 1.55), "spine": V(0, -0.50, 2.15), "chest": V(0, -0.25, 3.0), "neck": V(0, 0.62, 3.35),
    "head": V(0, 0.90, 3.35), "headtip": V(0, 1.95, 3.10), "jaw": V(0, 0.98, 3.12), "jawtip": V(0, 1.85, 2.80),
    "shoulder.R": V(1.10, -0.05, 3.55), "elbow.R": V(1.85, -0.30, 2.35), "wrist.R": V(1.82, 0.42, 1.45), "club.R": V(1.80, 0.95, 0.70),
    "shoulder.L": V(-1.05, 0.0, 3.50), "elbow.L": V(-1.62, -0.35, 2.40), "wrist.L": V(-1.60, 0.40, 1.45), "claw.L": V(-1.58, 0.80, 0.98),
    "hip": V(0.48, -0.42, 1.55), "knee": V(0.72, 0.12, 0.98), "ankle": V(0.74, -0.14, 0.38), "toe": V(0.80, 0.50, 0.08),
}


def mir(v, s):
    return V(v[0] * s, v[1], v[2])


def thorn(name, bone, base, d, length, r, curve=0.35, bend=V(0, 0, 1), sides=5, rings=3):
    bm, fl = M.thorn(base, d, length, r, curve, bend, sides, rings)
    B.add(bm, name, "thorn", bone, rnd=rng.random(), flow=fl)


def limb(name, ctrl, w, sides, lobes, depth, twist, per=2, end="point", tip=0.7, moss=0.0):
    p = M.catmull(ctrl, per)
    bm, fl, _ = M.loft(p, [q[3] for q in p], sides=sides, lobes=lobes, lobe_depth=depth, twist=twist, start="cap", end=end, tip=tip)
    B.add(bm, name, "bark", "x", rnd=rng.random(), weights=w, flow=fl, moss=moss)
    return p


def wind(name, path, w, strands, twist):
    for i, (a0, r0, r1, t0, t1) in enumerate(strands):
        vp = M.vine_path(path, [q[3] for q in path], a0, twist, r0, r1, t0, t1, 0.4)
        bm, fl, _ = M.loft(vp, [q[3] for q in vp], sides=4, start="point", end="point", tip=2.0, jitter=0.12, rng=rng)
        B.add(bm, name + str(i), "bark", "x", rnd=rng.random(), weights=w, flow=fl)


def paint_plate(P):
    """Slabs of dead bark: grain down the slab, pale broken edges."""
    st = P.node("ShaderNodeVectorMath", operation="MULTIPLY")
    P.link(st.inputs[0], P.warp(P.shift(13.0), 1.2, 0.3))
    st.inputs[1].default_value = (3.2, 3.2, 0.7)
    g = P.noise(1.3, 3, st.outputs[0])
    col = P.mix(srgb(58, 46, 60), srgb(112, 94, 104), P.ramp(g, 0.38, 0.58))
    col = P.mix(col, srgb(166, 146, 142), P.math("MULTIPLY", P.ramp(P.nz(), 0.2, 1.0), 0.35))
    lm = P.ramp(P.math("ADD", P.noise(1.1, 2), P.math("MULTIPLY", P.nz(), 0.12)), 0.58, 0.63)
    col = P.mix(col, L.PAL["blot"], P.math("MULTIPLY", lm, 0.7))
    col = P.mix(col, srgb(206, 184, 168), P.math("MULTIPLY", P.math("MULTIPLY", P.edge(0.08), P.ramp(P.noise(4.0, 1), 0.36, 0.56)), 0.75))
    col = P.mix(col, L.SHADE, P.math("MULTIPLY", P.ramp(P.ao(0.6), 0.7, 0.12), 0.88))
    return col, P.math("MULTIPLY", g, 0.09), None


M.register("plate", paint_plate)
M.CLAY["plate"] = (124, 104, 112)

# ------------------------------------------------------------------------------------------------ torso
tw = L.chain(["Hips", "Spine", "Chest"], [V(0, -0.4, 1.2), J["spine"], J["chest"] - V(0, 0, 0.3), V(0, 0.1, 4.4)], 0.3)
c = M.catmull([(0, -0.42, 1.22, 0.34), (0, -0.46, 1.50, 0.62), (0, -0.50, 2.05, 0.70), (0, -0.42, 2.65, 0.98), (0, -0.28, 3.25, 1.22),
               (0, -0.22, 3.85, 1.12), (0, -0.22, 4.28, 0.70), (0, -0.22, 4.48, 0.30)], 2)
bm, fl, _ = M.loft(c, [p[3] for p in c], sides=16, lobes=8, lobe_depth=0.16, twist=0.28, squash=[0.86] * len(c), end="cap", start="cap", up=V(0, 1, 0))
B.add(bm, "torso", "bark", "Chest", rnd=0.3, moss=0.8, weights=tw, flow=fl)
for k in range(5):
    vp = M.vine_path(c, [p[3] * 0.97 for p in c], math.pi * 0.5 + k * 1.05, 0.34, 0.13, 0.08, 0.05, 0.85, 0.3)
    bm, fl, _ = M.loft(vp, [q[3] for q in vp], sides=4, start="point", end="point", tip=2.0, jitter=0.12, rng=rng)
    B.add(bm, "tv%d" % k, "bark", "x", rnd=rng.random(), weights=tw, flow=fl)
# neck: short and thick, the head hangs in front of the hump
nw = L.chain(["Chest", "Head"], [V(0, 0, 3.4), J["neck"], V(0, 1.6, 3.3)], 0.2)
limb("neckv", [(0, 0.25, 3.40, 0.62), (0, 0.60, 3.40, 0.54), (0, 0.90, 3.36, 0.46), (0, 1.12, 3.32, 0.38)], nw, 12, 3, 0.2, 0.3, end="cap")

# ------------------------------------------------------------------------------------------------ head
hc = M.catmull([(0, 0.88, 3.34, 0.32, 0.9), (0, 1.06, 3.44, 0.47, 0.8), (0, 1.28, 3.47, 0.54, 0.70), (0, 1.50, 3.42, 0.50, 0.62), (0, 1.70, 3.32, 0.38, 0.58),
                (0, 1.86, 3.23, 0.24, 0.6), (0, 1.95, 3.17, 0.10, 0.7)], 2)
bm, fl, _ = M.loft(hc, [p[3] for p in hc], sides=16, lobes=8, lobe_depth=0.13, squash=[p[4] for p in hc], start="cap", end="point", tip=1.0, up=V(0, 0, 1),
                   profile=L.skull(hc, 1.50, 1.64, 1.3))
B.add(bm, "skull", "bark", "Head", rnd=0.7, flow=fl)
jc = M.catmull([(0, 0.92, 3.16, 0.36, 0.6), (0, 1.16, 2.98, 0.56, 0.45), (0, 1.44, 2.84, 0.60, 0.42), (0, 1.74, 2.78, 0.48, 0.46), (0, 1.96, 2.80, 0.24, 0.7)], 2)
bm, fl, _ = M.loft(jc, [p[3] for p in jc], sides=12, lobes=6, lobe_depth=0.1, squash=[p[4] for p in jc], start="cap", end="point", tip=0.7, up=V(0, 0, 1))
B.add(bm, "jaw", "bark", "Jaw", rnd=0.5, flow=fl)
B.add(L.ellipsoid((0, 1.24, 3.08), (0.42, 0.48, 0.2), 10, 6), "mouth", "mouth", "Head")
for s in (1, -1):
    u = 1.0 if s > 0 else 0.85
    thorn("tusk%d" % s, "Jaw", V(s * 0.44, 1.70, 2.90), V(s * 0.45, 0.45, 1), 0.72 * u, 0.115, 0.3, V(-s, -0.2, 0.2), sides=6, rings=4)
    for k, (y, x, ln) in enumerate([(1.94, 0.13, 0.22), (1.86, 0.29, 0.20), (1.42, 0.54, 0.24)]):
        thorn("lt%d%d" % (k, s), "Jaw", V(s * x, y, 2.90), V(s * 0.15, 0.2, 1), ln, 0.055, 0.15, V(0, -1, 0), sides=4, rings=2)
    for k, (y, x, z, ln) in enumerate([(1.88, 0.09, 3.17, 0.20), (1.70, 0.27, 3.18, 0.22), (1.46, 0.42, 3.19, 0.20)]):
        thorn("ut%d%d" % (k, s), "Head", V(s * x, y, z), V(s * 0.1, 0.2, -1), ln, 0.05, 0.15, V(0, -1, 0), sides=4, rings=2)
    B.add(L.gem_eye(V(s * 0.275, 1.73, 3.455), s, 0.21, 0.115, 0.5, 0.1, V(s * 0.42, 0.88, 0.3)), "eye%d" % s, "eye", "Head", rnd=0.6, smooth=False, layer="Glow")
    thorn("brow%d" % s, "Head", V(s * 0.38, 1.36, 3.74), V(s * 0.75, -0.55, 0.75), 0.46 * u, 0.10, 0.4, V(0, 0, 1), sides=5, rings=3)

# ------------------------------------------------------------------------------------------------ arms
sh, el, wr, cb = J["shoulder.R"], J["elbow.R"], J["wrist.R"], J["club.R"]
aw = L.chain(["Chest", "UpperArm.R", "LowerArm.R", "Hand.R"], [V(0.4, -0.1, 3.5), sh, el, wr, cb + V(0, 0.3, -0.4)], 0.24)
p = limb("armR", [(0.55, -0.1, 3.52, 0.55), (*sh, 0.68), (*sh.lerp(el, 0.5), 0.52), (*sh.lerp(el, 0.88), 0.42), (*el.lerp(wr, 0.15), 0.46), (*el.lerp(wr, 0.55), 0.58),
                  (*wr, 0.60), (*wr.lerp(cb, 0.5), 0.78), (*wr.lerp(cb, 1.0), 0.80), (*wr.lerp(cb, 1.35), 0.55)], aw, 16, 4, 0.26, 1.1, tip=0.5, moss=1.0)
wind("rv", p, aw, ((0.5, 0.15, 0.13, 0.08, 0.98), (2.7, 0.13, 0.15, 0.25, 1.0), (4.6, 0.10, 0.12, 0.45, 0.97)), 1.25)
ax = (cb - wr).normalized()
for k, (t, a, ln) in enumerate([(0.55, 0.3, 0.62), (0.60, 1.7, 0.55), (0.55, 3.3, 0.5), (0.7, 5.0, 0.55), (1.15, 0.9, 0.58), (1.15, 2.5, 0.5), (1.15, 5.8, 0.55)]):
    F = M.bone_frame(wr, cb)
    d = F @ V(math.cos(a), math.sin(a), 0)
    base = wr.lerp(cb, t) + d * 0.62
    thorn("cl%d" % k, "Hand.R", base, d + ax * 0.25, ln, 0.13, 0.25, ax, sides=5, rings=3)
sh, el, wr, cb = J["shoulder.L"], J["elbow.L"], J["wrist.L"], J["claw.L"]
lw = L.chain(["Chest", "UpperArm.L", "LowerArm.L", "Hand.L"], [V(-0.4, -0.1, 3.5), sh, el, wr, cb + V(0, 0.3, -0.3)], 0.2)
p = limb("armL", [(-0.55, -0.1, 3.5, 0.5), (*sh, 0.54), (*sh.lerp(el, 0.5), 0.38), (*sh.lerp(el, 0.88), 0.29), (*el.lerp(wr, 0.15), 0.31), (*el.lerp(wr, 0.5), 0.37),
                  (*wr, 0.25), (*wr.lerp(cb, 0.5), 0.32), (*cb, 0.2)], lw, 12, 3, 0.3, -1.6)
wind("lv", p, lw, ((0.6, 0.10, 0.07, 0.08, 0.88), (3.6, 0.09, 0.06, 0.05, 0.75)), -1.8)
for k, x in enumerate((-0.22, 0.0, 0.22)):
    thorn("claw%d" % k, "Claw%d.L" % (k + 1), wr.lerp(cb, 0.8) + V(x, 0.04, 0), V(x * 0.9, 0.62, -0.66), 0.74 - 0.08 * abs(k - 1), 0.115, 0.42, V(0, -0.35, -1), sides=5, rings=4)
thorn("thumbL", "Hand.L", wr.lerp(cb, 0.35) + V(0.18, 0, 0), V(0.9, 0.5, -0.5), 0.46, 0.09, 0.4, V(0, 0, -1))
thorn("elbL", "LowerArm.L", el + V(-0.06, -0.16, 0), V(-0.4, -0.9, 0.35), 0.55, 0.13, 0.35, V(0, 0, 1))

# ------------------------------------------------------------------------------------------------ legs: short pillars ending in root toes
for s in (1, -1):
    n = "R" if s > 0 else "L"
    hp, kn, an, to = (mir(J[k], s) for k in ("hip", "knee", "ankle", "toe"))
    w = L.chain(["Hips", "Thigh." + n, "Shin." + n, "Foot." + n], [mir(V(0.1, -0.4, 1.7), s), hp, kn, an, an + V(0, 0.1, -0.5)], 0.18)
    p = limb("leg" + n, [(*mir(V(0.25, -0.42, 1.72), s), 0.46), (*hp.lerp(kn, 0.2), 0.52), (*hp.lerp(kn, 0.8), 0.41), (*kn.lerp(an, 0.2), 0.38), (*kn.lerp(an, 0.7), 0.36),
                         (*an, 0.40), (*(an + V(0, 0.02, -0.3)), 0.52)], w, 12, 3, 0.26, -s * 0.9, end="cap")
    wind("gv" + n, p, w, ((1.0, 0.10, 0.08, 0.05, 0.95),), -s * 1.3)
    for k, a in enumerate((-0.75, -0.05, 0.65, 2.7)):
        d = V(math.sin(a) * s, math.cos(a), 0)
        b0 = V(an.x, an.y, 0.22)
        ln = 0.78 if k < 3 else 0.6
        pts = [b0 + d * 0.15, b0 + d * (0.2 + ln * 0.35) + V(0, 0, 0.02), b0 + d * (0.2 + ln * 0.72) + V(0, 0, -0.10), b0 + d * (0.2 + ln) + V(0, 0, -0.17)]
        bm, fl, _ = M.loft(pts, [0.24, 0.21, 0.15, 0.08], sides=6, start="cap", end="point", tip=1.6, up=V(0, 0, 1), jitter=0.08, rng=rng)
        B.add(bm, "toe%d%s" % (k, n), "bark", "Foot." + n, rnd=rng.random(), flow=fl)
    thorn("knee" + n, "Shin." + n, kn + V(s * 0.08, 0.28, 0.05), V(s * 0.3, 0.8, 0.55), 0.38, 0.11, 0.35, V(0, 0, 1))

# ------------------------------------------------------------------------------------------------ hump: bark slabs, broken branches, thorns, blisters
bvh = M.bvh_of([o for o in B.parts if o.name in ("torso", "armR", "armL")])


def on(p, d):
    h = bvh.ray_cast(V(*p) + V(*d).normalized() * 3, -V(*d).normalized(), 4)
    return (h[0], h[1]) if h[0] else (V(*p), V(*d).normalized())


# (inside point, outward direction, half width, half height, lift at the torn end, bone)
for i, (p, d, w, h, lift, bone) in enumerate([
        ((0.0, -0.5, 2.6), (0.05, -1, 0.0), 0.50, 0.42, 0.14, "Spine"), ((-0.58, -0.5, 3.05), (-0.65, -1, 0.15), 0.42, 0.46, 0.16, "Chest"),
        ((0.55, -0.5, 3.0), (0.65, -1, 0.15), 0.44, 0.46, 0.16, "Chest"), ((0.0, -0.5, 3.45), (0.05, -1, 0.45), 0.52, 0.46, 0.18, "Chest"),
        ((-0.52, -0.35, 3.8), (-0.6, -0.35, 1), 0.46, 0.44, 0.17, "Chest"), ((0.52, -0.35, 3.85), (0.55, -0.35, 1), 0.48, 0.46, 0.17, "Chest"),
        ((0.95, 0.0, 3.55), (0.30, 0.55, 1), 0.44, 0.44, 0.16, "UpperArm.R"),
        ((1.45, -0.05, 3.1), (1, 0.15, 0.15), 0.44, 0.44, 0.18, "UpperArm.R"), ((1.20, -0.05, 3.5), (0.75, 0.05, 0.9), 0.50, 0.46, 0.20, "UpperArm.R"),
        ((-1.25, 0.0, 3.2), (-1, 0.15, 0.35), 0.36, 0.40, 0.16, "UpperArm.L"), ((-1.08, 0.0, 3.5), (-0.55, 0.15, 1), 0.38, 0.38, 0.16, "UpperArm.L")]):
    q, nn = on(p, d)
    dn = V(d[0] * 0.5, d[1] * 0.35, -1)
    bm = L.slab(q + nn * 0.10, dn, nn.lerp(V(*d).normalized(), 0.5), w, h, 0.055, lift, rng)
    B.add(bm, "plate%d" % i, "plate", bone, rnd=rng.random(), smooth=False, recalc=False)
for i, (p, d, ln, r, bone) in enumerate([((0.30, -0.35, 4.1), (0.40, -0.35, 1), 1.05, 0.20, "Chest"), ((-0.42, -0.45, 4.0), (-0.65, -0.55, 1), 0.72, 0.17, "Chest"),
                                         ((0.75, -0.6, 3.6), (0.8, -1.0, 0.7), 0.70, 0.16, "Chest")]):
    q, nn = on(p, d)
    d = V(*d).normalized()
    side = d.cross(V(0, 1, 0)).normalized()
    pts = [q - d * 0.2, q + d * ln * 0.4 + side * 0.05, q + d * ln * 0.75 - side * 0.04, q + d * ln]
    bm, fl, rings = M.loft(pts, [r * 1.25, r * 0.9, r * 0.8, r * 0.85], sides=8, start="cap", end="open", jitter=0.08, rng=rng, up=V(1, 0, 0))
    for k, v in enumerate(rings[-1]):   # snapped end: long splinters around a sunken middle
        v.co += d * (rng.uniform(0.12, 0.34) if k % 2 else -0.05) - (v.co - pts[-1]) * (0.35 if k % 2 else 0.0)
    mid = bm.verts.new(pts[-1] - d * 0.1)
    fl[mid] = (ln, 0.5)
    for k in range(8):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % 8], mid))
    B.add(bm, "stub%d" % i, "bark", bone, rnd=0.9, flow=fl)
for i, (p, d, ln, r, bone) in enumerate([((-0.05, -0.6, 3.9), (0, -0.9, 0.7), 0.75, 0.14, "Chest"), ((0.25, -0.6, 3.1), (0.25, -1, 0.35), 0.65, 0.13, "Chest"),
                                         ((-0.35, -0.6, 2.9), (-0.3, -1, 0.25), 0.55, 0.12, "Chest"), ((1.35, -0.2, 3.6), (0.8, -0.5, 0.9), 0.72, 0.14, "UpperArm.R"),
                                         ((1.55, 0.1, 3.3), (1, 0.1, 0.45), 0.50, 0.12, "UpperArm.R"), ((-1.25, -0.1, 3.5), (-0.8, -0.4, 0.9), 0.62, 0.13, "UpperArm.L")]):
    q, nn = on(p, d)
    thorn("ht%d" % i, bone, q + V(*d).normalized() * 0.02, V(*d), ln, r, 0.35, V(0, 0, 1), sides=5, rings=3)
# sap sacs in tight uneven clusters, half sunk into the wood: one on the back, one on the club
for i, (p, d, r, bone) in enumerate([((-0.30, -0.6, 3.75), (-0.3, -1, 0.75), 0.26, "Chest"), ((0.02, -0.6, 3.8), (0.05, -1, 0.85), 0.17, "Chest"),
                                     ((-0.05, -0.6, 3.05), (-0.05, -1, 0.1), 0.20, "Chest")]):
    q, nn = on(p, d)
    B.add(L.bladder(q + nn * r * 0.15, (r, r, r * 1.1), 7, 5, nn), "blister%d" % i, "sap", bone, rnd=rng.random(), layer="Glow")
wr, cb = J["wrist.R"], J["club.R"]
F = M.bone_frame(wr, cb)
bv2 = M.bvh_of([o for o in B.parts if o.name == "armR"])
for i, (t, a, r) in enumerate([(0.62, 1.25, 0.25), (0.95, 1.65, 0.18), (0.40, 0.75, 0.16), (0.55, 2.9, 0.17)]):
    c0, d = wr.lerp(cb, t), F @ V(math.cos(a), math.sin(a), 0)
    h = bv2.ray_cast(c0 + d * 2, -d, 2.0)
    B.add(L.bladder((h[0] or c0 + d * 0.6) + d * r * 0.1, (r, r, r * 1.05), 7, 5, d), "cb%d" % i, "sap", "Hand.R", rnd=rng.random(), layer="Glow")
for s in (1, -1):
    for k in range(3):
        b0 = V(s * (0.55 + 0.1 * k), -0.75 + 0.42 * k, 1.85)
        bm, fl = L.leaf(b0, V(s * 0.6, -0.6 + 0.5 * k, -0.5), 0.72, 0.2, 0.6, V(s, 0, 0.6))
        B.add(bm, "lh%d%d" % (k, s), "leaf", "Hips", rnd=rng.random(), smooth=False, flow=fl, recalc=False)

# ------------------------------------------------------------------------------------------------ finish
stats = {}
for o in B.parts:
    k = o.data.materials[0].name[5:]
    stats[k] = stats.get(k, 0) + M.tri_count(o)
print("TRIS by kind", stats, sum(stats.values()))
objs = [o for o in (B.layer("Body"), B.layer("Glow")) if o]
for o in objs:
    M.triangulate(o)
T = M.ground(objs, HEIGHT)
for k, v in J.items():
    print("JOINT %-11s %s" % (k, tuple(round(c, 3) for c in (T @ v))))
if os.environ.get("MONSTER_CLAY"):
    M.clay(objs, os.environ["MONSTER_CLAY"], os.environ.get("MONSTER_VIEWS", "front,34").split(","))
    sys.exit(0)
M.unwrap(objs)
M.bake(objs, NAME, TEX, samples=10, glow=True)
BONES = {"Hips": (J["hips"], J["spine"], None), "Spine": (J["spine"], J["chest"] - V(0, 0, 0.3), "Hips"), "Chest": (J["chest"] - V(0, 0, 0.3), V(0, 0, 4.1), "Spine"),
         "Head": (J["neck"], J["headtip"], "Chest"), "Jaw": (J["jaw"], J["jawtip"], "Head"),
         "UpperArm.R": (J["shoulder.R"], J["elbow.R"], "Chest"), "LowerArm.R": (J["elbow.R"], J["wrist.R"], "UpperArm.R"), "Hand.R": (J["wrist.R"], J["club.R"], "LowerArm.R"),
         "UpperArm.L": (J["shoulder.L"], J["elbow.L"], "Chest"), "LowerArm.L": (J["elbow.L"], J["wrist.L"], "UpperArm.L"), "Hand.L": (J["wrist.L"], J["claw.L"], "LowerArm.L")}
for k, x in enumerate((-0.22, 0.0, 0.22)):
    b0 = J["wrist.L"].lerp(J["claw.L"], 0.8) + V(x, 0.04, 0)
    BONES["Claw%d.L" % (k + 1)] = (b0, b0 + V(x * 0.5, 0.35, -0.42), "Hand.L")
for s in (1, -1):
    n = "." + ("R" if s > 0 else "L")
    j = {k: mir(J[k], s) for k in ("hip", "knee", "ankle", "toe")}
    BONES.update({"Thigh" + n: (j["hip"], j["knee"], "Hips"), "Shin" + n: (j["knee"], j["ankle"], "Thigh" + n), "Foot" + n: (j["ankle"], j["toe"], "Shin" + n)})
M.save_blend(objs, BONES, T, NAME)
M.export(objs, OUT, NAME)
