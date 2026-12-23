"""Blight Thornling (Assets.Monsters.blight_thornling), 3.5 studs tall, packs of 2-3, level 16-18.

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/monster_blight_thornling.py -- <out.glb> [tex size]

A hunched bramble predator: twisted grey-violet vines for limbs, a cage of rib vines around a glowing sap bladder,
a long wedge head with its own jaw, and a crest of pale hooked thorns from the brow down the spine. The big pale
thorns and the yellow-green sap are what you read from a distance; nothing in it is a healthy green, so it is never
mistaken for a Guardian Sprout.

Front = Blender +Y, its right = +X. Limbs are single lofts with 3+ rings across every joint.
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
from monster_lib import V  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0])
TEX = int(args[1]) if len(args) > 1 else 1024
NAME, HEIGHT, SEED = "blight_thornling", 3.5, 21
rng = random.Random(SEED)
M.reset(SEED)
L.register()
B = M.Build()

J = {
    "hips": V(0, -0.38, 1.30), "spine": V(0, -0.36, 1.62), "chest": V(0, -0.14, 2.05), "neck": V(0, 0.22, 2.48),
    "head": V(0, 0.45, 2.62), "headtip": V(0, 1.25, 2.55), "jaw": V(0, 0.55, 2.50), "jawtip": V(0, 1.12, 2.30),
    "shoulder": V(0.44, 0.02, 2.26), "elbow": V(0.92, -0.28, 1.62), "wrist": V(0.98, 0.34, 1.02), "claw": V(0.98, 0.62, 0.72),
    "hip": V(0.26, -0.36, 1.26), "knee": V(0.50, 0.16, 0.92), "hock": V(0.50, -0.34, 0.46), "foot": V(0.54, -0.10, 0.10),
    "toe": V(0.58, 0.32, 0.03),
}


def mir(v, s):
    return V(v[0] * s, v[1], v[2])


def thorn(name, bone, base, d, length, r, curve=0.35, bend=V(0, 0, 1), sides=5, rings=3):
    bm, fl = M.thorn(base, d, length, r, curve, bend, sides, rings)
    B.add(bm, name, "thorn", bone, rnd=rng.random(), flow=fl)


def wind(name, path, w, strands, twist):
    """Extra vines wound around a limb, all in the same direction so they never cross."""
    for i, (a0, r0, r1, t0, t1) in enumerate(strands):
        vp = M.vine_path(path, [q[3] for q in path], a0, twist, r0, r1, t0, t1, 0.45)
        bm, fl, _ = M.loft(vp, [q[3] for q in vp], sides=4, start="point", end="point", tip=2.0, jitter=0.1, rng=rng)
        B.add(bm, name + str(i), "bark", "x", rnd=rng.random(), weights=w, flow=fl)


# ------------------------------------------------------------------------------------------------ torso and ribs
tw = L.chain(["Hips", "Spine", "Chest", "Neck", "Head"], [J["hips"] - V(0, 0, 0.2), J["spine"], J["chest"], J["neck"], J["head"], V(0, 0.8, 2.65)], 0.14)
c = M.catmull([(0, -0.42, 1.10, 0.16), (0, -0.40, 1.28, 0.29), (0, -0.38, 1.58, 0.25), (0, -0.26, 1.90, 0.34), (0, -0.06, 2.18, 0.40),
               (0, 0.14, 2.42, 0.27), (0, 0.36, 2.58, 0.18), (0, 0.55, 2.66, 0.17)], 2)
bm, fl, _ = M.loft(c, [p[3] for p in c], sides=12, lobes=6, lobe_depth=0.2, twist=0.55, end="cap", start="point", tip=0.8)
B.add(bm, "torso", "bark", "Chest", rnd=0.3, moss=0.7, weights=tw, flow=fl)
for k in range(4):
    vp = M.vine_path(c, [p[3] for p in c], math.pi + (k - 1.5) * 0.75, 0.62, 0.062, 0.05, 0.02, 0.86, 0.5)
    bm, fl, _ = M.loft(vp, [q[3] for q in vp], sides=4, start="point", end="point", tip=2.0, jitter=0.1, rng=rng)
    B.add(bm, "tv%d" % k, "bark", "x", rnd=rng.random(), weights=tw, flow=fl)
# the sap bladder pushes out between the ribs
B.add(L.bladder((0, 0.14, 2.0), (0.25, 0.22, 0.32), 10, 7), "sap", "sap", "Chest", rnd=0.5, layer="Glow")
for s in (1, -1):
    for k, (z, out, yf, r) in enumerate([(2.26, 0.47, 0.42, 0.075), (2.03, 0.49, 0.45, 0.07), (1.79, 0.41, 0.36, 0.06)]):
        y0 = -0.42 + 0.13 * (z - 1.79)
        pts = M.catmull([(s * 0.05, y0 - 0.06, z + 0.16, r * 0.8), (s * out * 0.72, y0 + 0.06, z + 0.13, r * 1.15), (s * out, y0 + 0.40, z + 0.02, r * 1.1),
                         (s * out * 0.72, yf - 0.02, z - 0.10, r * 0.9), (s * 0.05, yf + 0.03, z - 0.15, r * 0.35)], 2)
        bm, fl, _ = M.loft(pts, [p[3] for p in pts], sides=5, start="cap", end="point", tip=2.5, up=V(0, 0, 1))
        B.add(bm, "rib%d%d" % (k, s), "bark", "Chest", rnd=rng.random(), flow=fl)
        thorn("ribth%d%d" % (k, s), "Chest", V(s * out * 1.0, y0 + 0.36, z + 0.05), V(s * 1.0, -0.35, 0.35), 0.24 - 0.03 * k, 0.05, 0.4)

# ------------------------------------------------------------------------------------------------ head and jaw
hd = [(0, 0.30, 2.60, 0.18, 0.95), (0, 0.45, 2.74, 0.33, 0.82), (0, 0.64, 2.80, 0.42, 0.70), (0, 0.82, 2.78, 0.41, 0.62), (0, 0.98, 2.71, 0.32, 0.58),
      (0, 1.11, 2.63, 0.20, 0.58), (0, 1.19, 2.57, 0.08, 0.7)]
hc = M.catmull(hd, 2)


bm, fl, _ = M.loft(hc, [p[3] for p in hc], sides=16, lobes=8, lobe_depth=0.13, squash=[p[4] for p in hc], start="cap", end="point", tip=1.2, up=V(0, 0, 1), profile=L.skull(hc, 0.80, 0.92))
B.add(bm, "skull", "bark", "Head", rnd=0.7, flow=fl)
jc = M.catmull([(0, 0.42, 2.50, 0.22, 0.6), (0, 0.60, 2.38, 0.36, 0.42), (0, 0.80, 2.28, 0.355, 0.40), (0, 0.97, 2.24, 0.25, 0.46), (0, 1.09, 2.25, 0.12, 0.7)], 2)
bm, fl, _ = M.loft(jc, [p[3] for p in jc], sides=10, squash=[p[4] for p in jc], start="cap", end="point", tip=1.0, up=V(0, 0, 1))
B.add(bm, "jaw", "bark", "Jaw", rnd=0.55, flow=fl)
B.add(L.ellipsoid((0, 0.62, 2.52), (0.29, 0.34, 0.14), 10, 6), "mouth", "mouth", "Head")
for s in (1, -1):
    # long interlocking trap thorns around the rim of both jaws
    for k, (y, x, zt, ln) in enumerate([(1.13, 0.06, 2.56, 0.19), (1.03, 0.19, 2.57, 0.23), (0.88, 0.30, 2.58, 0.21), (0.71, 0.36, 2.59, 0.17)]):
        thorn("ut%d%d" % (k, s), "Head", V(s * x, y, zt), V(s * (0.1 + 0.3 * k / 3), 0.25, -1), ln, 0.042, 0.15, V(0, -1, 0), sides=4, rings=2)
    for k, (y, x, zb, ln) in enumerate([(1.04, 0.11, 2.29, 0.20), (0.92, 0.245, 2.31, 0.22), (0.76, 0.33, 2.33, 0.19)]):
        thorn("lt%d%d" % (k, s), "Jaw", V(s * x, y, zb), V(s * (0.2 + 0.12 * k), 0.3, 1), ln, 0.04, 0.15, V(0, -1, 0), sides=4, rings=2)
    B.add(L.gem_eye(V(s * 0.225, 1.0, 2.775), s, 0.145, 0.075, 0.5, 0.07, V(s * 0.5, 0.85, 0.3)), "eye%d" % s, "eye", "Head", rnd=0.6, smooth=False, layer="Glow")
    for k, (x, y, z, dx, ln) in enumerate([(0.14, 0.90, 2.99, 0.16, 0.62), (0.34, 0.80, 2.90, 0.45, 0.55)]):
        bm, fl = L.leaf(V(s * x, y, z), V(s * dx, -1.0, 0.18), ln, 0.17, 0.0, V(s * x * 1.6, 0.1, 1))
        B.add(bm, "sepal%d%d" % (k, s), "leaf", "Head", rnd=rng.random(), smooth=False, flow=fl, recalc=False)
    # swept-back crest, a little uneven
    u = 1.0 if s > 0 else 0.86
    thorn("crA%d" % s, "Head", V(s * 0.17, 0.60, 3.02), V(s * 0.42, -1.0, 0.30), 0.78 * u, 0.09, 0.38, V(0, 0, 1), sides=6, rings=4)
    thorn("crB%d" % s, "Head", V(s * 0.32, 0.58, 2.92), V(s * 0.85, -1.0, 0.22), 0.60 / u, 0.08, 0.42, V(0, 0, 1), sides=5, rings=3)
    thorn("chk%d" % s, "Head", V(s * 0.36, 0.55, 2.66), V(s * 1.0, -0.75, -0.30), 0.34, 0.065, 0.3, V(0, 0, 1))
thorn("crC", "Head", V(0, 0.62, 3.06), V(0.08, -1.0, 0.48), 0.86, 0.10, 0.34, V(0, 0, 1), sides=6, rings=4)
for k, (y, z, ln, bone) in enumerate([(-0.10, 2.52, 0.62, "Chest"), (-0.42, 2.30, 0.62, "Chest"), (-0.60, 2.00, 0.50, "Spine"), (-0.66, 1.68, 0.38, "Spine")]):
    thorn("sp%d" % k, bone, V(rng.uniform(-0.03, 0.03), y, z), V(rng.uniform(-0.1, 0.1), -0.85, 0.62 - 0.12 * k), ln, 0.085 - 0.01 * k, 0.35, V(0, 0, 1), sides=5, rings=3)

# ------------------------------------------------------------------------------------------------ limbs
for s in (1, -1):
    n = "R" if s > 0 else "L"
    sh, el, wr, cl = (mir(J[k], s) for k in ("shoulder", "elbow", "wrist", "claw"))
    ctrl = [(*mir(V(0.22, -0.02, 2.24), s), 0.15), (*sh, 0.185), (*sh.lerp(el, 0.5), 0.135), (*sh.lerp(el, 0.86), 0.105), (*el.lerp(wr, 0.12), 0.115),
            (*el.lerp(wr, 0.45), 0.155), (*el.lerp(wr, 0.88), 0.095), (*wr.lerp(cl, 0.35), 0.125), (*cl, 0.075)]
    p = M.catmull(ctrl, 2)
    bm, fl, _ = M.loft(p, [q[3] for q in p], sides=12, lobes=3, lobe_depth=0.36, twist=s * 2.6, start="cap", end="point", tip=0.8)
    aw = L.chain(["Chest", "UpperArm." + n, "LowerArm." + n, "Hand." + n], [mir(V(0.1, -0.02, 2.24), s), sh, el, wr, cl + V(0, 0.2, -0.2)], 0.13)
    B.add(bm, "arm" + n, "bark", "x", rnd=rng.random(), weights=aw, flow=fl)
    wind("av" + n, p, aw, ((0.4, 0.056, 0.034, 0.08, 0.86), (3.5, 0.046, 0.03, 0.0, 0.7)), s * 3.0)
    fdir = (cl - wr).normalized()
    for k, x in enumerate((-0.10, 0.0, 0.10)):
        b0 = wr.lerp(cl, 0.75) + V(x, 0, 0)
        thorn("claw%d%s" % (k, n), "Claw%d.%s" % (k + 1, n), b0, V(x * 1.9, 0.62, -0.62), 0.50 if k == 1 else 0.43, 0.06, 0.42, V(0, -0.35, -1), sides=5, rings=4)
    thorn("thumb" + n, "Hand." + n, wr.lerp(cl, 0.3) + V(-s * 0.08, 0, 0), V(-s * 0.9, 0.45, -0.45), 0.28, 0.05, 0.4, V(0, 0, -1))
    thorn("elb" + n, "LowerArm." + n, el + V(s * 0.03, -0.05, 0.02), V(s * 0.35, -0.9, 0.35), 0.42, 0.075, 0.35, V(0, 0, 1))
    thorn("shA" + n, "UpperArm." + n, sh + V(s * 0.06, -0.02, 0.12), V(s * 0.75, -0.35, 0.75), 0.46, 0.085, 0.35, V(0, 0, 1))
    thorn("shB" + n, "UpperArm." + n, sh.lerp(el, 0.45) + V(s * 0.08, 0, 0.05), V(s * 0.95, 0.1, 0.30), 0.26, 0.055, 0.4, V(0, 0, 1))
    thorn("fa" + n, "LowerArm." + n, el.lerp(wr, 0.48) + V(s * 0.10, -0.02, 0.04), V(s * 0.95, 0.0, 0.35), 0.28, 0.055, 0.4, V(0, -0.5, 1))
    # legs: digitigrade
    hp, kn, hk, ft, to = (mir(J[k], s) for k in ("hip", "knee", "hock", "foot", "toe"))
    ctrl = [(*mir(V(0.12, -0.38, 1.34), s), 0.17), (*hp, 0.215), (*hp.lerp(kn, 0.5), 0.185), (*hp.lerp(kn, 0.9), 0.125), (*kn.lerp(hk, 0.15), 0.12), (*kn.lerp(hk, 0.45), 0.125),
            (*kn.lerp(hk, 0.92), 0.078), (*hk.lerp(ft, 0.3), 0.08), (*ft, 0.10), (*ft.lerp(to, 0.5), 0.085)]
    p = M.catmull(ctrl, 2)
    bm, fl, _ = M.loft(p, [q[3] for q in p], sides=12, lobes=3, lobe_depth=0.34, twist=-s * 2.4, start="cap", end="point", tip=0.8)
    lw = L.chain(["Hips", "Thigh." + n, "Shin." + n, "Hock." + n, "Foot." + n], [mir(V(0, -0.38, 1.36), s), hp, kn, hk, ft, to], 0.12)
    B.add(bm, "leg" + n, "bark", "x", rnd=rng.random(), weights=lw, flow=fl)
    wind("lv" + n, p, lw, ((1.0, 0.06, 0.034, 0.05, 0.84), ), -s * 2.8)
    for k, a in enumerate((-0.45, 0.1, 0.62)):
        d = V(math.sin(a) * s, math.cos(a), -0.05)
        thorn("toe%d%s" % (k, n), "Foot." + n, ft + d * 0.14 + V(0, 0.05, 0.0), d + V(0, 0, 0.18), 0.40 if k == 1 else 0.34, 0.07, 0.45, V(0, 0, -1), sides=5, rings=3)
    thorn("spur" + n, "Hock." + n, hk + V(0, -0.03, 0.03), V(s * 0.1, -0.9, 0.35), 0.30, 0.055, 0.35, V(0, 0, 1))
    thorn("kneeth" + n, "Shin." + n, kn + V(s * 0.03, 0.06, 0.04), V(s * 0.3, 0.7, 0.55), 0.26, 0.06, 0.35, V(0, 0, 1))
    # torn dead leaves on shoulders and hips
    for k in range(3):
        a = -0.9 + 0.6 * k
        b0 = sh + V(s * 0.02 * k, -0.12 + 0.07 * k, 0.10)
        bm, fl = L.leaf(b0, V(s * (0.75 - 0.1 * k), -0.75 + 0.42 * k, -0.15), 0.52 + 0.12 * (k % 2), 0.15, 0.8, V(s * 0.3, 0, 1))
        B.add(bm, "lf%d%s" % (k, n), "leaf", "UpperArm." + n, rnd=rng.random(), smooth=False, flow=fl, recalc=False)
    for k in range(3):
        b0 = hp + V(s * 0.12, -0.16 + 0.15 * k, 0.10)
        bm, fl = L.leaf(b0, V(s * 0.7, -0.6 + 0.5 * k, -0.35), 0.48, 0.13, 0.8, V(s * 0.6, 0, 1))
        B.add(bm, "lh%d%s" % (k, n), "leaf", "Hips", rnd=rng.random(), smooth=False, flow=fl, recalc=False)

# ------------------------------------------------------------------------------------------------ finish
stats = {}
for o in B.parts:
    k = o.data.materials[0].name[5:]
    stats[k] = stats.get(k, 0) + M.tri_count(o)
print("TRIS by kind", stats)
objs = [o for o in (B.layer("Body"), B.layer("Glow")) if o]
for o in objs:
    M.triangulate(o)
T = M.ground(objs, HEIGHT)
for k, v in J.items():
    print("JOINT %-9s %s" % (k, tuple(round(c, 3) for c in (T @ v))))
if os.environ.get("MONSTER_CLAY"):
    M.clay(objs, os.environ["MONSTER_CLAY"], os.environ.get("MONSTER_VIEWS", "front,34").split(","))
    sys.exit(0)
M.unwrap(objs)
M.bake(objs, NAME, TEX, samples=10, glow=True)
BONES = {"Hips": (J["hips"], J["spine"], None), "Spine": (J["spine"], J["chest"], "Hips"), "Chest": (J["chest"], J["neck"], "Spine"),
         "Neck": (J["neck"], J["head"], "Chest"), "Head": (J["head"], J["headtip"], "Neck"), "Jaw": (J["jaw"], J["jawtip"], "Head")}
for s in (1, -1):
    n = "." + ("R" if s > 0 else "L")
    j = {k: mir(v, s) for k, v in J.items()}
    BONES.update({"UpperArm" + n: (j["shoulder"], j["elbow"], "Chest"), "LowerArm" + n: (j["elbow"], j["wrist"], "UpperArm" + n),
                  "Hand" + n: (j["wrist"], j["claw"], "LowerArm" + n), "Thigh" + n: (j["hip"], j["knee"], "Hips"), "Shin" + n: (j["knee"], j["hock"], "Thigh" + n),
                  "Hock" + n: (j["hock"], j["foot"], "Shin" + n), "Foot" + n: (j["foot"], j["toe"], "Hock" + n)})
    for k, x in enumerate((-0.10, 0.0, 0.10)):
        b0 = j["wrist"].lerp(j["claw"], 0.75) + V(x, 0, 0)
        BONES["Claw%d%s" % (k + 1, n)] = (b0, b0 + V(x * 0.8, 0.26, -0.33), "Hand" + n)
M.save_blend(objs, BONES, T, NAME)
M.export(objs, OUT, NAME)
