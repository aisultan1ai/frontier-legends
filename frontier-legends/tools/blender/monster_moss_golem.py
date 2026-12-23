"""Moss Golem (Assets.Monsters.moss_golem) and its awakened form (moss_golem_veteran, used by heartbound_golem).

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/monster_moss_golem.py -- <moss|veteran> <out.glb> [tex size]

A knuckle-walking mountain of river boulders (concepts/07-monsters/moss-golem.png + golem option B): chiselled stones
locked together like dry masonry over a bendable earth core, a moss-covered back, a small heavy-browed head set low
between huge shoulders, and fists for the ground slam. The veteran has shed most of its moss: the core glows amber
through every seam, ring runes are carved on chest, shoulders and forearms, and amber crystals break out of its back.

Every stone is rigid on one bone; only the core (rings at every joint) bends. Front = Blender +Y, its right = +X.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import monster_lib as M  # noqa: E402
from monster_lib import Stone, V, srgb  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:]
VET = args[0] == "veteran"
OUT = os.path.abspath(args[1])
TEX = int(args[2]) if len(args) > 2 else 2048
NAME = "moss_golem_veteran" if VET else "moss_golem"
HEIGHT = 9.0
SEED = 11
rng = random.Random(SEED)
M.reset(SEED)
B = M.Build()

# ------------------------------------------------------------------------------------------------ skeleton (right side)
J = {
    "pelvis": V(0, -0.55, 3.0), "spine": V(0, -0.45, 4.2), "chest": V(0, -0.15, 5.6), "neck": V(0, 0.95, 6.7),
    "head": V(0, 1.6, 6.85), "jaw": V(0, 1.75, 6.42), "headtop": V(0, 2.8, 7.1),
    "shoulder": V(2.05, 0.05, 6.75), "elbow": V(3.05, -0.45, 4.45), "wrist": V(3.0, 0.65, 2.25), "knuckle": V(2.95, 1.3, 1.3),
    "hip": V(1.0, -0.45, 3.0), "knee": V(1.35, 0.15, 1.8), "ankle": V(1.4, -0.25, 0.7), "toe": V(1.45, 1.2, 0.3),
}


def mir(v, s):
    return V(v[0] * s, v[1], v[2])


# ------------------------------------------------------------------------------------------------ paint
STONE_W, STONE_C, STONE_L = srgb(134, 126, 112), srgb(104, 110, 116), srgb(182, 172, 148)
SHADE = srgb(46, 48, 72)
MOSS_D, MOSS_M, MOSS_L = srgb(44, 66, 26), srgb(92, 124, 40), srgb(164, 186, 74)
AMBER, AMBER_H = srgb(255, 150, 30), srgb(255, 226, 130)
if VET:
    AMBER, AMBER_H = srgb(250, 184, 40), srgb(255, 240, 150)
if VET:  # darker, older, warmer stone so the glow reads
    STONE_W, STONE_C, STONE_L = srgb(112, 104, 94), srgb(82, 86, 92), srgb(164, 152, 130)


HEAD_C = [V(0, 1.75, 7.0)]  # replaced by the final position before the bake


def ring_mask(P, r, r0, w):
    return P.ramp(P.math("ABSOLUTE", P.math("SUBTRACT", r, r0)), w, w * 0.45)


def rune_mask(P):
    """Concentric rings, a centre dot and a circle of dots on the stones that carry a rune frame."""
    u, v, n = P.attr("rune_u"), P.attr("rune_v"), P.attr("rune_n")
    r = P.math("SQRT", P.math("ADD", P.math("MULTIPLY", u, u), P.math("MULTIPLY", v, v)))
    m = P.math("MAXIMUM", ring_mask(P, r, 0.30, 0.05), ring_mask(P, r, 0.52, 0.05))
    m = P.math("MAXIMUM", m, P.ramp(r, 0.13, 0.09))
    ang = P.math("ARCTAN2", v, u)
    seg = P.math("SUBTRACT", P.math("FRACT", P.math("MULTIPLY", P.math("ADD", ang, math.pi), 9 / math.tau)), 0.5)
    arc = P.math("MULTIPLY", seg, math.tau * 0.74 / 9)
    dr = P.math("SUBTRACT", r, 0.74)
    dd = P.math("SQRT", P.math("ADD", P.math("MULTIPLY", arc, arc), P.math("MULTIPLY", dr, dr)))
    m = P.math("MAXIMUM", m, P.ramp(dd, 0.075, 0.045))
    return P.math("MULTIPLY", m, P.ramp(n, -0.1, 0.05))


def paint_stone(P):
    sv = P.shift(17.0)
    warped = P.warp(sv, 1.1, 0.5)
    # broad painted planes: warped voronoi cells with their own tone, like flat brush dabs
    dab = P.voronoi(1.5, vec=warped, out="Color")
    dab = P.math("MULTIPLY", P.noise(0.9, 1, sv), 1.0) if dab is None else P.math("ADD", dab, 0.0)
    tone = P.ramp(P.math("ADD", P.math("MULTIPLY", P.attr("rnd"), 0.9), P.math("MULTIPLY", dab, 0.3)), 0.2, 0.95)
    col = P.mix(STONE_C, STONE_W, tone)
    col = P.mix(col, STONE_L, P.math("MULTIPLY", P.ramp(P.noise(1.7, 3, warped), 0.52, 0.72), 0.45))
    # strata: soft horizontal streaks
    st = P.noise(1.0, 2, P.node("ShaderNodeVectorMath", operation="MULTIPLY").outputs[0])
    mul = [n for n in P.nt.nodes if n.type == "VECT_MATH" and n.operation == "MULTIPLY"][-1]
    P.link(mul.inputs[0], warped)
    mul.inputs[1].default_value = (0.8, 0.8, 5.0)
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(st, 0.55, 0.62), 0.14))
    nz = P.nz()
    col = P.mix(col, STONE_L, P.math("MULTIPLY", P.ramp(nz, 0.1, 1.0), 0.35))
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(nz, 0.0, -0.9), 0.5))
    # cracks: a few long warped cell borders, masked so they come and go
    cr_d = P.voronoi(0.55, "DISTANCE_TO_EDGE", P.warp(sv, 1.6, 0.5))
    mask = P.ramp(P.noise(0.8, 1, sv), 0.44, 0.56)
    crack = P.math("MULTIPLY", P.ramp(cr_d, 0.032, 0.012), mask)
    lip = P.math("MULTIPLY", P.ramp(P.math("ABSOLUTE", P.math("SUBTRACT", cr_d, 0.05)), 0.02, 0.0), mask)
    # chipped edges
    e = P.edge(0.11)
    chip = P.math("MULTIPLY", e, P.ramp(P.noise(3.2, 2, sv), 0.36, 0.56))
    col = P.mix(col, STONE_L, P.math("MULTIPLY", lip, 0.4))
    col = P.mix(col, srgb(214, 204, 178), P.math("MULTIPLY", chip, 0.75))
    col = P.mix(col, SHADE, P.math("MULTIPLY", crack, 0.9))
    ao = P.ao(1.3)
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(ao, 0.6, 0.1), 0.8))
    # ground dirt
    col = P.mix(col, srgb(74, 62, 44), P.math("MULTIPLY", P.ramp(P.z(), 1.1, 0.0), 0.45))
    # moss creeps over the tops and out of the seams
    mv = P.warp(P.pos, 2.5, 0.25)
    mn = P.noise(1.5, 3, mv)
    amt = P.math("ADD", P.math("MULTIPLY", nz, 0.5), P.math("MULTIPLY", P.math("SUBTRACT", mn, 0.5), 1.7))
    amt = P.math("ADD", amt, P.attr("moss"))
    amt = P.math("ADD", amt, P.math("MULTIPLY", P.ramp(ao, 0.65, 0.3), 0.15))
    mmask = P.ramp(amt, 0.42, 0.5) if not VET else P.math("MULTIPLY", P.ramp(amt, 0.52, 0.6), 0.95)
    mcol, mh = moss_colour(P)
    # a dark line under the moss edge
    under = P.math("SUBTRACT", P.ramp(amt, 0.34, 0.42) if not VET else P.ramp(amt, 0.44, 0.52), mmask, clamp=True)
    col = P.mix(col, SHADE, P.math("MULTIPLY", under, 0.55))
    col = P.mix(col, mcol, mmask)
    h = P.math("ADD", P.math("MULTIPLY", crack, -0.05), P.math("MULTIPLY", P.noise(2.6, 3, sv), 0.05))
    h = P.math("ADD", h, P.math("MULTIPLY", mmask, P.math("ADD", 0.03, P.math("MULTIPLY", mh, 0.05))))
    glow = None
    rm = rune_mask(P)
    if VET:
        hot = P.mix(AMBER, AMBER_H, P.ramp(P.noise(2.0, 1), 0.4, 0.7))
        # the face stays dark so that the eyes are the brightest thing on it
        hd = P.node("ShaderNodeVectorMath", operation="DISTANCE")
        P.link(hd.inputs[0], P.pos)
        hd.inputs[1].default_value = HEAD_C[0]
        off_face = P.ramp(hd.outputs["Value"], 1.25, 1.7)
        mask = P.math("MULTIPLY", mask, off_face)
        crack = P.math("MULTIPLY", crack, off_face)
        ao = P.math("MAXIMUM", ao, P.math("SUBTRACT", 1.0, off_face))
        g = P.math("MAXIMUM", rm, P.math("MULTIPLY", crack, P.ramp(P.noise(0.5, 0), 0.42, 0.55)))
        halo = P.math("MULTIPLY", P.ramp(cr_d, 0.16, 0.02), mask)
        col = P.mix(col, AMBER, P.math("MULTIPLY", halo, 0.22))
        # light spilling out of the seams onto the stones
        col = P.mix(col, AMBER, P.math("MULTIPLY", P.ramp(ao, 0.4, 0.06), 0.35))
        col = P.mix(col, hot, g)
        glow = P.mix((0, 0, 0, 1), hot, g)
    else:
        col = P.mix(col, SHADE, P.math("MULTIPLY", rm, 0.6))  # the same runes, asleep
        h = P.math("ADD", h, P.math("MULTIPLY", rm, -0.04))
    return col, h, glow


def moss_colour(P):
    # tufts: small cells stretched downward, so the mat looks combed; light and dark come in broad soft patches
    st = P.node("ShaderNodeVectorMath", operation="MULTIPLY")
    P.link(st.inputs[0], P.warp(P.pos, 2.2, 0.35))
    st.inputs[1].default_value = (1.0, 1.0, 0.5)
    v = st.outputs[0]
    f1 = P.voronoi(6.5, "SMOOTH_F1", vec=v)
    f2 = P.voronoi(2.6, "SMOOTH_F1", vec=v)
    big = P.noise(0.75, 2)
    light = P.math("ADD", P.math("MULTIPLY", P.ramp(f2, 0.6, 0.1), 0.55), P.math("MULTIPLY", P.ramp(f1, 0.5, 0.1), 0.45))
    light = P.math("ADD", light, P.math("MULTIPLY", P.math("SUBTRACT", big, 0.5), 1.1))
    col = P.mix(MOSS_D, MOSS_M, P.ramp(light, 0.15, 0.55))
    col = P.mix(col, MOSS_L, P.math("MULTIPLY", P.ramp(light, 0.55, 1.0), 0.75))
    col = P.mix(col, srgb(126, 112, 44), P.math("MULTIPLY", P.ramp(big, 0.56, 0.7), 0.3))
    return col, P.math("ADD", P.math("MULTIPLY", P.ramp(f1, 0.55, 0.05), 0.5), P.math("MULTIPLY", P.ramp(f2, 0.6, 0.05), 0.6))


def paint_moss(P):
    col, h = moss_colour(P)
    nz = P.nz()
    col = P.mix(col, MOSS_D, P.math("MULTIPLY", P.ramp(nz, 0.35, -0.5), 0.75))
    col = P.mix(col, MOSS_L, P.math("MULTIPLY", P.ramp(nz, 0.55, 1.0), 0.22))
    ao = P.ao(0.9)
    col = P.mix(col, srgb(28, 40, 34), P.math("MULTIPLY", P.ramp(ao, 0.75, 0.15), 0.8))
    return col, P.math("MULTIPLY", h, 0.12), None


def paint_core(P):
    if VET:
        n = P.noise(1.2, 2, distort=0.6)
        hot = P.mix(srgb(214, 132, 16), AMBER_H, P.ramp(n, 0.4, 0.68))
        d = P.voronoi(1.5, "DISTANCE_TO_EDGE", P.warp(P.pos, 1.8, 0.35))
        vein = P.math("MAXIMUM", P.ramp(d, 0.13, 0.05), P.math("MULTIPLY", P.ramp(d, 0.3, 0.08), 0.35))
        col = P.mix(P.mix(srgb(46, 38, 32), srgb(74, 66, 34), P.ramp(P.noise(2.5, 2), 0.4, 0.6)), hot, vein)
        return col, P.math("MULTIPLY", vein, -0.06), P.mix((0, 0, 0, 1), hot, vein)
    s, a = P.attr("flow_s"), P.attr("flow_a")
    n = P.noise(2.2, 3, distort=1.0)
    col = P.mix(srgb(40, 36, 34), srgb(78, 62, 42), P.ramp(n, 0.4, 0.6))
    col = P.mix(col, MOSS_D, P.math("MULTIPLY", P.ramp(P.noise(1.4, 2), 0.5, 0.6), 0.7))
    # an ember of the heart shows in the chest seams (z 4.3 - 5.6, front)
    ys = P.node("ShaderNodeSeparateXYZ")
    P.link(ys.inputs[0], P.pos)
    d = P.node("ShaderNodeVectorMath", operation="DISTANCE")
    P.link(d.inputs[0], P.pos)
    d.inputs[1].default_value = (0, 1.0, 5.3)
    em = P.math("MULTIPLY", P.ramp(d.outputs["Value"], 1.5, 0.75), P.ramp(P.noise(2.4, 2, distort=0.8), 0.3, 0.6))
    col = P.mix(col, srgb(240, 120, 20), em)
    return col, P.math("MULTIPLY", n, 0.08), P.mix((0, 0, 0, 1), srgb(220, 90, 10), em)


def paint_root(P):
    s = P.attr("flow_s")
    v = P.vec(P.math("MULTIPLY", s, 0.9), P.math("MULTIPLY", P.attr("flow_n"), 1.6), P.math("MULTIPLY", P.attr("flow_c"), 1.6))
    g = P.noise(1.9, 3, P.shift(9.0, v), distort=0.4)
    col = P.mix(srgb(70, 48, 32), srgb(138, 104, 66), P.ramp(g, 0.38, 0.6))
    if VET:
        col = P.mix(srgb(48, 36, 32), srgb(104, 80, 60), P.ramp(g, 0.38, 0.6))
    col = P.mix(col, srgb(172, 138, 92), P.math("MULTIPLY", P.ramp(P.nz(), 0.3, 1.0), 0.4))
    col = P.mix(col, MOSS_M, P.math("MULTIPLY", P.ramp(P.math("ADD", P.noise(1.3, 2), P.math("MULTIPLY", P.nz(), 0.12)), 0.6, 0.66), 0.8))
    col = P.mix(col, SHADE, P.math("MULTIPLY", P.ramp(P.ao(0.7), 0.7, 0.1), 0.8))
    return col, P.math("MULTIPLY", g, 0.07), None


def paint_fern(P):
    s, a = P.attr("flow_s"), P.attr("flow_a")
    col = P.mix(srgb(58, 98, 34), srgb(132, 172, 62), P.ramp(P.math("ADD", P.math("MULTIPLY", s, 0.6), P.math("MULTIPLY", a, 0.5)), 0.1, 0.9))
    col = P.mix(srgb(168, 190, 96), col, P.ramp(a, 0.02, 0.16))
    return col, None, None


def paint_cap(P):
    nz = P.nz()
    col = P.mix(srgb(122, 74, 48), srgb(206, 150, 94), P.ramp(P.math("ADD", nz, P.noise(3.0, 1)), 0.7, 1.4))
    col = P.mix(col, srgb(232, 212, 172), P.ramp(nz, -0.1, -0.5))
    return col, None, None


def paint_eye(P):
    c = P.mix(AMBER, srgb(255, 244, 190), P.attr("rnd"))
    return c, None, c


def paint_socket(P):
    c = srgb(26, 22, 26)
    return P.mix(c, c, 0.0), None, None


def paint_crystal(P):
    n = P.nz()
    f = P.attr("flow_s")
    col = P.mix(srgb(206, 124, 14), srgb(255, 218, 96), P.ramp(P.math("ADD", P.math("MULTIPLY", f, 0.9), P.math("MULTIPLY", n, 0.3)), 0.1, 0.9))
    col = P.mix(col, srgb(255, 240, 190), P.math("MULTIPLY", P.edge(0.08), 0.8))
    return col, None, P.mix((0, 0, 0, 1), col, 0.75)


for k, fn in dict(stone=paint_stone, moss=paint_moss, core=paint_core, root=paint_root, fern=paint_fern, cap=paint_cap,
                  eye=paint_eye, socket=paint_socket, crystal=paint_crystal).items():
    M.register(k, fn)

# ------------------------------------------------------------------------------------------------ stones
torso, head = [], []


def S(lst, name, bone, c, half, rot=(0, 0, 0), **kw):
    kw.setdefault("seed", SEED)
    s = Stone(name, bone, c, half, rot, **kw)
    lst.append(s)
    return s


S(torso, "pelvis", "Pelvis", (0, -0.1, 3.0), (0.8, 0.8, 0.52), extra=7)
S(torso, "tail", "Pelvis", (0, -1.05, 3.15), (0.8, 0.5, 0.6), (20, 0, 0), extra=4, bevel=0.0)
S(torso, "belly", "Spine", (0, 0.5, 4.0), (0.88, 0.72, 0.56), (-12, 0, 4), extra=7)
S(torso, "loin", "Spine", (0, -1.05, 4.3), (1.1, 0.65, 0.7), (14, 0, 0), extra=6, moss=0.1)
S(torso, "heart", "Chest", (0.02, 1.15, 4.98), (0.86, 0.5, 0.76), (-10, 0, 0), extra=8,
  rune=(0, 1, 0), bevel=0.09, tone=0.95)
for s in (1, -1):
    n = "R" if s > 0 else "L"
    S(torso, "flank" + n, "Spine", (s * 1.08, -0.05, 4.15), (0.66, 0.9, 0.7), (0, s * 16, 0), extra=7)
    S(torso, "rib" + n, "Chest", (s * 1.5, 0.2, 5.1), (0.74, 0.95, 0.68), (0, s * 14, 0), extra=7)
    S(torso, "pec" + n, "Chest", (s * 0.95, 0.95, 5.9), (0.92, 0.72, 0.72), (-14, s * -8, s * -12), extra=7, bevel=0.09)
    S(torso, "back" + n, "Chest", (s * 0.85, -1.2, 5.65), (0.98, 0.75, 0.95), (12, 0, 0), extra=7, moss=0.15)
    S(torso, "trap" + n, "Chest", (s * 1.12, 0.25, 7.2), (0.78, 0.9, 0.7), (-14, s * 16, 0), extra=6, moss=0.25)
    S(torso, "humpside" + n, "Chest", (s * 1.05, -1.0, 7.35), (0.95, 0.85, 0.85), (24, s * 18, 0), extra=7, moss=0.3, p=2.6)
S(torso, "hump", "Chest", (0.1, -0.5, 8.2), (1.05, 1.05, 0.75), (-8, 4, 12), extra=8, moss=0.3, bevel=0.09, p=2.5)

limb = []
for s in (1, -1):
    n = "R" if s > 0 else "L"
    sh, el, wr, kn = (mir(J[k], s) for k in ("shoulder", "elbow", "wrist", "knuckle"))
    fu, ff = M.bone_frame(sh, el), M.bone_frame(el, wr)
    big = 1.1 if s > 0 else 1.0   # one shoulder heavier than the other
    arm = []
    S(torso, "shoulder" + n, "UpperArm." + n, (s * 2.5, 0.0, 6.75), (1.05 * big, 1.18 * big, 1.0 * big), (6, s * 34, s * 6),
      extra=11, moss=0.3, bevel=0.1, seed=SEED + (3 if s > 0 else 8), p=2.4, rune=(0, 1, 0))
    mid = sh.lerp(el, 0.66)
    S(arm, "uarmF" + n, "UpperArm." + n, mid + fu @ V(0, 0.34, 0.05), (0.7, 0.5, 0.66), (0, 0, 8 * s), frame=fu, extra=7)
    S(arm, "uarmB" + n, "UpperArm." + n, mid + fu @ V(0, -0.5, 0), (0.62, 0.45, 0.68), (0, 0, -8 * s), frame=fu, extra=4, bevel=0.0)
    S(arm, "elbow" + n, "LowerArm." + n, el + V(s * 0.05, -0.5, -0.1), (0.5, 0.4, 0.55), (-20, 0, 0), extra=6, moss=0.1)
    # the forearms are the slam clubs: one hero stone in front, two behind
    S(arm, "farmO" + n, "LowerArm." + n, el.lerp(wr, 0.52) + ff @ V(s * 0.24, 0.16, 0), (0.74, 0.92, 1.12), (0, s * 5, 0),
      frame=ff, extra=9, bevel=0.1, moss=0.05, tone=0.8 if s > 0 else 0.6, p=2.8,
      rune=(0, 1, 0))
    S(arm, "farmI" + n, "LowerArm." + n, el.lerp(wr, 0.5) + ff @ V(-s * 0.62, 0.0, 0.05), (0.4, 0.76, 0.92), (0, -s * 4, 0),
      frame=ff, extra=6)
    S(arm, "cuff" + n, "LowerArm." + n, el.lerp(wr, 0.55) + ff @ V(0, -0.95, 0.1), (0.66, 0.36, 0.75), frame=ff, extra=4, bevel=0.0,
      moss=0.1)
    M.fit_stones(arm, 0.09)
    limb += arm
    # fist: palm block, three heavy two-stone fingers folded under, a thumb on the inside
    hand = []
    S(hand, "palm" + n, "Hand." + n, V(s * 2.98, 0.72, 1.68), (0.95, 0.72, 0.66), (-14, 0, 0), extra=7, bevel=0.09, tone=0.6)
    for f in range(3):
        x = s * (2.98 + (1 - f) * 0.62)
        zz = 0.09 * (f == 1)
        # knuckle stones face the front, the tips fold back under the palm: one row of knuckles, not two rows of toes
        S(hand, "fa%d%s" % (f, n), "Finger%d.%s" % (f + 1, n), V(x, 1.58 + zz, 1.32), (0.335, 0.42, 0.62), (-12, 0, 0),
          extra=5, bevel=0.07, jitter=6, tone=0.75 + 0.1 * f)
        S(hand, "fb%d%s" % (f, n), "FingerTip%d.%s" % (f + 1, n), V(x * 0.995, 0.85 + zz, 0.78), (0.30, 0.5, 0.3), (6, 0, 0),
          extra=2, bevel=0.0, jitter=5)
    S(hand, "tha" + n, "Thumb." + n, V(s * 1.9, 1.15, 1.35), (0.28, 0.48, 0.36), (-30, 0, s * -20), extra=4, bevel=0.0)
    M.fit_stones(hand, 0.06)
    limb += hand
    # legs: short pillars
    leg = []
    S(leg, "thighO" + n, "Thigh." + n, V(s * 1.42, -0.1, 2.55), (0.58, 0.85, 0.75), (0, -s * 14, 0), extra=7, moss=0.1, tone=0.1)
    S(leg, "thighI" + n, "Thigh." + n, V(s * 0.72, 0.0, 2.4), (0.38, 0.7, 0.55), (0, -s * 14, 0), extra=3, bevel=0.0, tone=0.0)
    S(leg, "knee" + n, "Shin." + n, V(s * 1.36, 0.72, 1.9), (0.48, 0.34, 0.42), (-16, 0, 0), extra=7, moss=0.1, tone=0.3)
    S(leg, "shin" + n, "Shin." + n, V(s * 1.4, -0.05, 1.22), (0.72, 0.7, 0.55), (0, 0, 10 * s), extra=8, tone=0.05)
    M.fit_stones(leg, 0.08)
    limb += leg
    foot = []
    S(foot, "foot" + n, "Foot." + n, V(s * 1.42, 0.0, 0.42), (0.84, 0.92, 0.44), (5, 0, -s * 6), extra=7, moss=0.1)
    for t in range(2):
        S(foot, "toe%d%s" % (t, n), "Foot." + n, V(s * (1.05 + t * 0.78), 1.0, 0.32), (0.4, 0.5, 0.33),
          (8, 0, -s * (t - 0.5) * 14), extra=3, bevel=0.06)
    M.fit_stones(foot, 0.06)
    limb += foot
M.fit_stones(torso, 0.1)

# head: a skull-like boulder: cranium, heavy brow, cheeks, nose ridge, separate jaw with two stone tusks
HB = "Head"
HC, HS = V(0, 1.75, 7.0), 1.34     # head centre and size


def H(name, bone, c, half, rot=(0, 0, 0), **kw):
    S(head, name, bone, HC + V(*c) * HS, V(*half) * HS, rot, fit=False, **kw)


H("cranium", HB, (0, -0.1, 0.30), (0.70, 0.74, 0.50), (-10, 0, 0), extra=8, moss=0.15, bevel=0.08)
H("browR", HB, (0.36, 0.58, 0.25), (0.46, 0.27, 0.16), (-24, -15, -12), extra=5, bevel=0.05, tone=0.95)
H("browL", HB, (-0.36, 0.58, 0.25), (0.46, 0.27, 0.16), (-24, 15, 12), extra=5, bevel=0.05, tone=0.9)
H("nose", HB, (0, 0.62, -0.1), (0.15, 0.24, 0.27), (14, 0, 0), extra=5, bevel=0.04, tone=0.8)
for s in (1, -1):
    n = "R" if s > 0 else "L"
    H("cheek" + n, HB, (s * 0.49, 0.36, -0.24), (0.25, 0.42, 0.2), (0, s * -12, s * -12), extra=6, bevel=0.05)
H("jaw", "Jaw", (0, 0.42, -0.60), (0.60, 0.50, 0.22), (10, 0, 0), extra=8, bevel=0.06, tone=0.55)
for s in (1, -1):
    H("tusk%d" % s, "Jaw", (s * 0.42, 0.76, -0.42), (0.09, 0.09, 0.19), (-6, s * 10, 0), extra=4, bevel=0.0, tone=1.0)

stone_obs = M.add_stones(B, torso + limb + head)
M.drop_hidden(stone_obs, together=("Pelvis", "Spine", "Chest"))
bvh = M.bvh_of(stone_obs)
bvh_body = M.bvh_of([o for o in stone_obs if not o.name.startswith(("brow", "nose", "cheek", "jaw", "tusk"))])


# ------------------------------------------------------------------------------------------------ bendable core
def chain(bones, pts, soft=0.35):
    """Weights along a joint chain: rigid mid-bone, blended over `soft` studs around every joint."""
    def w(co):
        best = min(range(len(bones)), key=lambda i: seg_d(co, pts[i], pts[i + 1]))
        a, b = pts[best], pts[best + 1]
        L = (b - a).length
        t = max(0.0, min(L, (co - a).dot((b - a) / L)))
        out = {bones[best]: 1.0}
        if best > 0 and t < soft:
            k = 0.5 * (1 - t / soft)
            out = {bones[best]: 1 - k, bones[best - 1]: k}
        elif best < len(bones) - 1 and L - t < soft:
            k = 0.5 * (1 - (L - t) / soft)
            out = {bones[best]: 1 - k, bones[best + 1]: k}
        return out
    return w


def seg_d(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - a - ab * t).length


body_pts = M.catmull([(0, -0.35, 2.7, 0.95), (0, -0.25, 3.5, 1.25), (0, -0.15, 4.4, 1.45), (0, -0.1, 5.3, 1.75),
                      (0, -0.1, 6.2, 1.75), (0, 0.1, 6.95, 1.15)], 2)
bm, fl, _ = M.loft(body_pts, [p[3] for p in body_pts], sides=9, squash=[0.82] * len(body_pts), up=V(0, 1, 0))
B.add(bm, "core_torso", "core", "Chest", weights=chain(["Pelvis", "Spine", "Chest"], [J["pelvis"], J["spine"], V(0, -0.1, 5.0), V(0, 0, 7)], 0.5),
      flow=fl, layer="Core")
bm, fl, _ = M.loft([V(0, 0.3, 6.5), V(0, 0.95, 6.65), V(0, 1.5, 6.75), V(0, 2.0, 6.75)], [0.8, 0.7, 0.66, 0.6], sides=8, up=V(0, 0, 1))
B.add(bm, "core_neck", "core", "Head", weights=chain(["Chest", "Head"], [V(0, 0, 6.5), V(0, 0.95, 6.8), V(0, 2, 6.85)], 0.35),
      flow=fl, layer="Core")
for s in (1, -1):
    n = "R" if s > 0 else "L"
    sh, el, wr, kn = (mir(J[k], s) for k in ("shoulder", "elbow", "wrist", "knuckle"))
    ctrl = [(*mir(V(1.3, 0, 6.6), s), 0.75), (*sh, 0.75), (*sh.lerp(el, 0.55), 0.6), (*el, 0.5), (*el.lerp(wr, 0.45), 0.58), (*wr, 0.5), (*kn, 0.45)]
    p = M.catmull(ctrl, 2)
    bm, fl, _ = M.loft(p, [q[3] for q in p], sides=7)
    B.add(bm, "core_arm" + n, "core", "x", flow=fl, layer="Core",
          weights=chain(["Chest", "UpperArm." + n, "LowerArm." + n, "Hand." + n], [mir(V(1.2, 0, 6.6), s), sh, el, wr, kn + V(0, 0.2, -0.4)]))
    hp, k2, an, to = (mir(J[k], s) for k in ("hip", "knee", "ankle", "toe"))
    p = M.catmull([(*mir(V(0.6, -0.3, 3.2), s), 0.6), (*hp.lerp(k2, 0.3), 0.66), (*k2, 0.55), (*k2.lerp(an, 0.5), 0.52), (*an, 0.55)], 2)
    bm, fl, _ = M.loft(p, [q[3] for q in p], sides=7)
    B.add(bm, "core_leg" + n, "core", "x", flow=fl, layer="Core",
          weights=chain(["Pelvis", "Thigh." + n, "Shin." + n, "Foot." + n], [mir(V(0.4, -0.3, 3.2), s), hp, k2, an, an + V(0, 0.1, -0.6)]))

# ------------------------------------------------------------------------------------------------ eyes
import bmesh  # noqa: E402
from mathutils import Matrix  # noqa: E402
for s in (1, -1):
    bm = bmesh.new()
    # a slanted slit under the brow: outer corner high, a flat hexagonal gem
    c = HC + V(s * 0.33, 0.66, -0.04) * HS
    pts = [(-0.2, -0.04), (-0.08, 0.1), (0.14, 0.14), (0.23, 0.07), (0.1, -0.1), (-0.08, -0.14)]
    fr, bk = [], []
    for x, z in pts:
        z += x * 0.3
        fr.append(bm.verts.new(c + V(s * x, 0.04 - abs(x) * 0.3, z) * HS))
        bk.append(bm.verts.new(c + V(s * x * 1.1, -0.2, z * 1.1) * HS))
    bm.faces.new(fr)
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((fr[i], fr[j], bk[j], bk[i]))
    bm.faces.new(bk[::-1])
    B.add(bm, "eye%d" % s, "eye", HB, rnd=0.6, smooth=False, layer="Eyes")
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1)
bmesh.ops.transform(bm, matrix=Matrix.Translation(HC + V(0, 0.28, -0.08) * HS) @ Matrix.Diagonal((1.0 * HS, 0.6 * HS, 0.5 * HS, 1)), verts=bm.verts[:])
B.add(bm, "socket", "socket", HB, smooth=False)


# ------------------------------------------------------------------------------------------------ roots binding the stones
def wrap_root(name, bone, a, b, t0, t1, ang0, turns, r, steps=12, sides=5, kind="root", lift=0.3):
    own = M.bvh_of([o for o in stone_obs if o.vertex_groups[0].name == bone])
    a, b = Vector(a), Vector(b)
    F = M.bone_frame(a, b)
    pts, last = [], None
    for k in range(steps + 1):
        t = k / steps
        c = a.lerp(b, t0 + (t1 - t0) * t)
        an = ang0 + turns * math.tau * t
        d = F @ V(math.cos(an), math.sin(an), 0)
        hit = own.ray_cast(c + d * 3.0, -d, 3.0)
        dist = (hit[0] - c).length if hit[0] else (last or 0.8)
        if last is not None:
            dist = max(min(dist, last + 0.28), last - 0.22)
        last = dist
        pts.append(c + d * (dist + r * lift))
    rad = [r * (0.55 + 0.6 * math.sin(math.pi * min(1, 0.15 + 0.8 * k / steps))) for k in range(steps + 1)]
    bm, fl, _ = M.loft(pts, rad, sides=sides, start="point", end="point", tip=2.5, jitter=0.12, rng=rng)
    B.add(bm, name, kind, bone, rnd=rng.random(), flow=fl)


if not VET:
    for s in (1, -1):
        n = "R" if s > 0 else "L"
        sh, el, wr = (mir(J[k], s) for k in ("shoulder", "elbow", "wrist"))
        a0 = 0.3 if s > 0 else math.pi - 0.3     # starts on the outside, winds over the front to the inside
        wrap_root("rootF" + n, "LowerArm." + n, el, wr, 0.05, 0.85, a0 - s * 0.2, s * 0.42, 0.17, 9)
        wrap_root("rootF2" + n, "LowerArm." + n, el, wr, 0.45, 0.95, a0 - s * 0.35, s * 0.3, 0.11, 6)
        wrap_root("rootS" + n, "UpperArm." + n, sh + V(0, 0, 0.4), sh + V(s * 0.6, 0, -1.2), 0.0, 0.9, a0 + s * 0.35, s * 0.18, 0.15, 7)

# ------------------------------------------------------------------------------------------------ moss mats
mats = [("mHump", "Chest", (0.05, -0.65, 8.6), 1.95, 1.6, 0.1, 0.26, 0.6, 5, 20, 0.55, (0, 0.12, -1)),
        ("mShR", "UpperArm.R", (2.65, 0.1, 7.8), 1.35, 1.4, 0.2, 0.24, 0.65, 4, 18, 0.7, (-0.4, -0.12, -1)),
        ("mShL", "UpperArm.L", (-2.6, 0.05, 7.7), 1.15, 1.25, 0.2, 0.22, 0.65, 4, 18, 0.65, (0.4, -0.1, -1)),
        ("mHead", "Head", (0, 1.3, 7.9), 0.86, 0.74, 0.0, 0.17, 0.4, 3, 14, 0.3, (0, -0.2, -1)),
        ("mPecR", "Chest", (1.25, 1.0, 6.6), 0.75, 0.55, 0.0, 0.15, 0.4, 2, 12, 0.55, (0, -0.45, -1)),
        ("mPecL", "Chest", (-1.3, 1.0, 6.6), 0.65, 0.5, 0.0, 0.15, 0.4, 2, 12, 0.5, (0, -0.45, -1))]
if VET:  # the shoulders and hump have burst open; the moss hangs on around the crystals
    mats = [("mHumpL", "Chest", (-0.75, -0.75, 8.5), 1.25, 1.3, 0.3, 0.24, 0.6, 4, 18, 0.55, (0.1, 0.15, -1)),
            ("mShR", "UpperArm.R", (2.75, 0.45, 7.7), 1.15, 0.95, 0.2, 0.22, 0.65, 3, 16, 0.65, (-0.4, -0.25, -1)),
            ("mShL", "UpperArm.L", (-2.55, 0.1, 7.7), 1.1, 1.2, 0.2, 0.22, 0.65, 4, 18, 0.65, (0.4, -0.1, -1)),
            ("mPecR", "Chest", (1.25, 1.0, 6.6), 0.75, 0.55, 0.0, 0.15, 0.4, 2, 12, 0.55, (0, -0.45, -1))]
for i, (nm, bone, c, rx, ry, yaw, th, drop, rings, spokes, fringe, down) in enumerate(mats):
    bm, edge = M.moss_drape(bvh_body, V(*c), rx, ry, yaw, th, drop, rings, spokes, seed=i * 5 + 3, down=V(*down), fringe=fringe, reach=3.0)
    B.add(bm, nm, "moss", bone, rnd=rng.random(), recalc=False)
    for k, e in enumerate(edge):
        if rng.random() < 0.28 and nm != "mHead":
            o = (e - V(*c))
            o.z = 0
            sb, fl = M.strand(e + V(0, 0, -0.1), rng.uniform(0.55, 1.25), 0.06, o.normalized() if o.length else V(0, 1, 0), seed=i * 50 + k)
            B.add(sb, nm + "s%d" % k, "moss", bone, rnd=rng.random(), flow=fl)

# ------------------------------------------------------------------------------------------------ flora or crystals


def surface(p, d=(0, 0, -1), reach=3.0):
    h = bvh_body.ray_cast(V(*p) - V(*d) * reach, V(*d), reach * 2)
    return h[0], h[1]


if not VET:
    for i, (x, y, bone, cnt, L) in enumerate([(2.75, -0.45, "UpperArm.R", 5, 1.7), (-0.8, -0.9, "Chest", 6, 1.8)]):
        p, _ = surface((x, y, 8.0))
        if p is None:
            continue
        a0 = rng.random() * 6
        for k in range(cnt):
            a = a0 + k * math.tau / cnt + rng.uniform(-0.25, 0.25)
            bm, fl = M.fern_frond(p + V(0, 0, 0.08), V(math.cos(a), math.sin(a), rng.uniform(0.75, 1.1)), L * rng.uniform(0.85, 1.15), 0.42, droop=0.55, segs=6)
            B.add(bm, "fern%d_%d" % (i, k), "fern", bone, rnd=rng.random(), smooth=False, flow=fl, recalc=False)
    # a family of shelf mushrooms on the left shoulder and the hump
    for i, (x, y, r, bone) in enumerate([(-2.5, 0.55, 0.34, "UpperArm.L"), (-2.95, 0.35, 0.24, "UpperArm.L")]):
        p, _ = surface((x, y, 7.9))
        if p is None:
            continue
        lean = V(rng.uniform(-0.15, 0.15), 0.25, 1).normalized()
        q = p + lean * (r * 1.3 + 0.1)
        bm, fl, _ = M.loft([p - lean * 0.15, p + lean * r * 0.6, q], [r * 0.34, r * 0.26, r * 0.3], sides=5)
        B.add(bm, "stem%d" % i, "cap", bone, rnd=0.1)
        bm, fl, _ = M.loft([q - lean * r * 0.12, q + lean * r * 0.02, q + lean * r * 0.36, q + lean * r * 0.56], [r * 0.7, r, r * 0.72, r * 0.3], sides=6, end="point", tip=0.3)
        B.add(bm, "cap%d" % i, "cap", bone, rnd=0.6)
else:
    # amber crystals growing out of the back and the right shoulder: a cluster each, all leaning outward
    cl = [(0.55, -0.75, 1.7, 0.36, (0.55, -0.75, 1), "Chest"), (0.95, -0.45, 1.15, 0.28, (0.95, -0.35, 1), "Chest"), (0.35, -1.2, 1.2, 0.27, (0.25, -1.3, 1), "Chest"),
          (0.95, -1.15, 0.8, 0.21, (0.9, -1.2, 1), "Chest"), (2.75, -0.5, 1.25, 0.29, (0.75, -0.7, 1), "UpperArm.R"), (3.05, -0.1, 0.8, 0.21, (1.2, -0.2, 1), "UpperArm.R"),
          (2.35, -0.75, 0.75, 0.2, (0.2, -1.1, 1), "UpperArm.R"), (-2.7, -0.7, 0.85, 0.22, (-0.7, -1.1, 1), "UpperArm.L")]
    for i, (x, y, L, r, d, bone) in enumerate(cl):
        p, _ = surface((x, y, 8.0))
        if p is None:
            continue
        d = V(*d).normalized()
        bm, fl, _ = M.loft([p - d * 0.25, p + d * L * 0.7], [r * 0.85, r], sides=6, end="point", tip=L * 0.42 / r, phase=rng.random(), up=V(1, 0, 0))
        fl = {v: ((v.co - p).dot(d) / L, 0) for v in fl}
        B.add(bm, "crystal%d" % i, "crystal", bone, rnd=rng.random(), smooth=False, flow=fl, layer="Crystals")

# ------------------------------------------------------------------------------------------------ finish
stone_box = M.bbox(stone_obs)  # the same stones in both forms, so both get the same scale, pivot and joints
stats = {}
for o in B.parts:
    k = o.data.materials[0].name[5:]
    stats[k] = stats.get(k, 0) + M.tri_count(o)
print("TRIS by kind", stats)
objs = [o for o in (B.layer("Body"), B.layer("Core"), B.layer("Eyes"), B.layer("Crystals")) if o]
for o in objs:
    M.triangulate(o)
print("TRIS", {o.name: M.tri_count(o) for o in objs})
T = M.ground(objs, HEIGHT - 0.35, stone_box)  # moss (or crystals) grow above the stones
HEAD_C[0] = T @ HEAD_C[0]
for k, v in J.items():
    print("JOINT %-9s %s" % (k, tuple(round(c, 2) for c in (T @ v))))
if os.environ.get("MONSTER_CLAY"):
    M.clay(objs, os.environ["MONSTER_CLAY"], os.environ.get("MONSTER_VIEWS", "front,34").split(","))
    sys.exit(0)
M.unwrap(objs)
M.bake(objs, NAME, TEX, samples=10, glow=True)
BONES = {"Pelvis": (J["pelvis"], J["spine"], None), "Spine": (J["spine"], J["chest"] - V(0, 0, 0.5), "Pelvis"),
         "Chest": (J["chest"] - V(0, 0, 0.5), V(0, 0, 7.2), "Spine"), "Head": (J["neck"], J["headtop"], "Chest"),
         "Jaw": (J["jaw"], J["jaw"] + V(0, 0.9, -0.15), "Head")}
for s in (1, -1):
    n = "." + ("R" if s > 0 else "L")
    j = {k: mir(v, s) for k, v in J.items()}
    BONES.update({"UpperArm" + n: (j["shoulder"], j["elbow"], "Chest"), "LowerArm" + n: (j["elbow"], j["wrist"], "UpperArm" + n),
                  "Hand" + n: (j["wrist"], j["knuckle"], "LowerArm" + n), "Thumb" + n: (V(s * 2.15, 0.9, 1.6), V(s * 1.8, 1.5, 1.2), "Hand" + n),
                  "Thigh" + n: (j["hip"], j["knee"], "Pelvis"), "Shin" + n: (j["knee"], j["ankle"], "Thigh" + n), "Foot" + n: (j["ankle"], j["toe"], "Shin" + n)})
    for f in range(3):
        x = s * (2.98 + (1 - f) * 0.62)
        BONES["Finger%d%s" % (f + 1, n)] = (V(x, 1.3, 1.85), V(x, 1.55, 0.95), "Hand" + n)
        BONES["FingerTip%d%s" % (f + 1, n)] = (V(x, 1.4, 0.85), V(x, 0.6, 0.75), "Finger%d%s" % (f + 1, n))
M.save_blend(objs, BONES, T, NAME)
M.export(objs, OUT, NAME)
