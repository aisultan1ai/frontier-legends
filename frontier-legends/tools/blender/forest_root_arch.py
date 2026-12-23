"""Root arch for FRONTIER: LEGENDS (Environment.ForestRootArch).

12 x 9.5 x 2.5 studs (W x H x D). One gnarled root rising out of the ground on both sides and arching over a path,
with knotty bulges, a slow twist, a wander in depth, and moss along the top. Each foot has 2 small root flares
fanning outward (away from the path), so nothing narrows the opening and nothing crosses.

The opening under the arch is kept clear: at least 8 studs wide by 7.5 studs high. The script checks this by
ray-casting through the box x in [-4, 4], z in [0, 7.5] after sizing, and fails loudly if anything is inside.

Run headless:
    blender --background --factory-startup --python tools/blender/forest_root_arch.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The path runs through along Y.
The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

OUT = L.out_path("forest_root_arch.glb")
SIZE = (12.0, 9.5, 2.5)
CLEAR_W, CLEAR_H = 8.0, 7.5
SEED = 9
NAME = "ForestRootArch"

ROOT = L.C(92, 66, 44)
MOSS = L.C(78, 104, 48)

rng = random.Random(SEED)
L.reset(SEED)

# ------------------------------------------------------------------ centreline: rounded-rectangle arch
R_BASE = 0.66       # thinnest root radius; anything thicker grows outward, away from the opening
LEG_X = 4.88        # leg centreline (inner face at 4.22)
TOP_Z = 8.4         # top centreline (underside at 7.74)
RC = 1.1            # corner radius of the centreline


def raw_path(step=0.42):
    segs = []
    # left leg (bottom -> corner), corner, top, corner, right leg (corner -> bottom)
    z_corner = TOP_Z - RC
    x_corner = LEG_X - RC
    pts = []

    def line(a, b):
        n = max(2, int((b - a).length / step) + 1)
        return [a + (b - a) * (i / n) for i in range(n)]

    def arc(cx, cz, a0, a1):
        n = max(3, int(abs(a1 - a0) * RC / (step * 0.7)) + 1)
        return [Vector((cx + RC * math.cos(a0 + (a1 - a0) * i / n), 0, cz + RC * math.sin(a0 + (a1 - a0) * i / n)))
                for i in range(n)]

    pts += line(Vector((-LEG_X, 0, -0.6)), Vector((-LEG_X, 0, z_corner)))
    pts += arc(-x_corner, z_corner, math.pi, math.pi / 2)
    pts += line(Vector((-x_corner, 0, TOP_Z)), Vector((x_corner, 0, TOP_Z)))
    pts += arc(x_corner, z_corner, math.pi / 2, 0.0)
    pts += line(Vector((LEG_X, 0, z_corner)), Vector((LEG_X, 0, -0.6)))
    pts.append(Vector((LEG_X, 0, -0.6)))
    return pts


path = raw_path()
s_len = [0.0]
for i in range(1, len(path)):
    s_len.append(s_len[-1] + (path[i] - path[i - 1]).length)
total = s_len[-1]

pts, rad, sq = [], [], []
for i, (p, s) in enumerate(zip(path, s_len)):
    u = s / total
    q = p.copy()
    T = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
    T.normalize()
    out = Vector((-T.z, 0, T.x))                         # in-plane normal pointing away from the opening
    foot = max(0.0, 1 - max(q.z, 0.0) / 2.4) ** 2        # 1 at the ground, 0 above 2.4 studs
    r = R_BASE + 0.16 * foot + 0.035 * (1 + math.sin(s * 2.1)) + 0.025 * (1 + math.sin(s * 4.7 + 1.0))
    for cx in (-(LEG_X - RC * 0.4), LEG_X - RC * 0.4):  # knuckles at the two corners
        d = math.hypot(q.x - cx, q.z - (TOP_Z - RC * 0.4))
        r += 0.14 * max(0.0, 1 - d / 1.1)
    q += out * (r - R_BASE)                               # extra thickness only ever grows outward
    if abs(out.x) > 0.7:                                  # legs bow and wander outward a little (never inward)
        q += out * 0.13 * (1 + math.sin(s * 1.25 + 0.4)) * (1 - foot)
    if out.z > 0.7:                                       # the top rises a touch toward the middle
        q.z += 0.16 * max(0.0, 1 - (q.x / (LEG_X - RC)) ** 2)
    q.y = 0.28 * math.sin(u * 2 * math.pi * 1.15 + 0.6) + 0.1 * math.sin(u * 23.0)
    pts.append(q)
    rad.append(r)
    sq.append(1.0 + 0.5 * foot)                           # feet buttress out front and back (depth), not inward

root = L.tube("root", pts, rad, sides=8, rng=rng, noise_r=0.04, twist=0.16, start="cap", end="cap",
              up=Vector((0, 1, 0)), squash=sq, t="root")
parts = [root]

# ------------------------------------------------------------------ foot flares: 3 per foot, fanning outward only
for side in (-1, 1):
    end = pts[0] if side < 0 else pts[-1]
    foot = Vector((side * (LEG_X + 0.16), end.y, 0.0))
    for k, ang in enumerate((-57, 54)):
        a = math.radians(ang)
        d = Vector((side * math.cos(a), math.sin(a), 0))
        reach = 1.55
        p0 = foot + d * 0.3 + Vector((0, 0, 1.3))
        p1 = foot + d * (reach * 0.55) + Vector((0, 0, 0.25))
        p2 = foot + d * reach + Vector((0, 0, 0.05))
        fp = L.bezier(p0, p1, p2, 7)
        parts.append(L.tube("flare%d%d" % (side, k), fp, [0.52, 0.48, 0.42, 0.34, 0.26, 0.18, 0.1], sides=6,
                            rng=rng, noise_r=0.07, twist=0.1, squash=0.65, start="cap", end="point", t="root"))

# ------------------------------------------------------------------ moss along the top (a lumpy strip over the upper side)
fr = L.frames_along(pts, Vector((0, 1, 0)))
idx = [i for i, (T, N, B) in enumerate(fr) if abs(T.z) < 0.9 and pts[i].z > 5.0]
i0, i1 = idx[0], idx[-1]
bm = bmesh.new()
NJ = 7
outer, inner = [], []
for i in range(i0, i1 + 1):
    T, N, B = fr[i]
    upv = Vector((0, 0, 1)) - T * T.z
    upv.normalize()
    side_v = T.cross(upv)
    end_f = min(1.0, (i - i0) / 2.5, (i1 - i) / 2.5)
    half = (1.0 + 0.4 * L.smooth_noise((pts[i].x * 0.9, 3.1, 0.0))) * (0.5 + 0.5 * end_f)
    o_row, i_row = [], []
    for j in range(NJ):
        f = -1 + 2 * j / (NJ - 1)
        phi = f * half
        dv = upv * math.cos(phi) + side_v * math.sin(phi)
        th = (0.08 + 0.12 * (1 - abs(f) ** 3) + 0.04 * L.smooth_noise(pts[i] * 1.5 + Vector((0, f, 0)))) * \
            max(0.3, end_f)
        o_row.append(bm.verts.new(pts[i] + dv * (rad[i] * 1.02 + th)))
        i_row.append(bm.verts.new(pts[i] + dv * (rad[i] * 0.8)))
    outer.append(o_row)
    inner.append(i_row)
n = len(outer)
for i in range(n - 1):
    for j in range(NJ - 1):
        bm.faces.new((outer[i][j], outer[i][j + 1], outer[i + 1][j + 1], outer[i + 1][j]))
        bm.faces.new((inner[i][j], inner[i + 1][j], inner[i + 1][j + 1], inner[i][j + 1]))
    for j in (0, NJ - 1):
        bm.faces.new((outer[i][j], outer[i + 1][j], inner[i + 1][j], inner[i][j]))
for i in (0, n - 1):
    for j in range(NJ - 1):
        bm.faces.new((outer[i][j], inner[i][j], inner[i][j + 1], outer[i][j + 1]))
parts.append(L.obj_from_bm(bm, "moss", t="moss"))

ob = L.join(parts, NAME)
L.clip_ground(ob)
print("ROOT_ARCH natural bbox", [round(v, 2) for v in (L.bbox([ob])[1] - L.bbox([ob])[0])])
L.fit([ob], SIZE)


# ------------------------------------------------------------------ clearance check
def clearance(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    hits = 0
    min_top = 1e9
    for xi in range(81):
        x = -CLEAR_W / 2 + CLEAR_W * xi / 80
        # lowest surface above the path at this x (ray straight up from the ground, at several depths)
        for y in (-1.2, -0.6, 0.0, 0.6, 1.2):
            loc, _, _, _ = tree.ray_cast(Vector((x, y, 0.001)), Vector((0, 0, 1)))
            if loc is not None:
                min_top = min(min_top, loc.z)
        for zi in range(76):
            z = 0.02 + (CLEAR_H - 0.02) * zi / 75
            loc, _, _, _ = tree.ray_cast(Vector((x, -10, z)), Vector((0, 1, 0)), 20.0)
            if loc is not None:
                hits += 1
    # clear width at the narrowest height (ray in from the centre to each side)
    min_w = 1e9
    for zi in range(76):
        z = 0.02 + (CLEAR_H - 0.02) * zi / 75
        for y in (-1.2, -0.6, 0.0, 0.6, 1.2):
            l, _, _, _ = tree.ray_cast(Vector((0, y, z)), Vector((-1, 0, 0)))
            r, _, _, _ = tree.ray_cast(Vector((0, y, z)), Vector((1, 0, 0)))
            if l is not None and r is not None:
                min_w = min(min_w, r.x - l.x)
    return hits, min_top, min_w


hits, min_top, min_w = clearance(ob)
print("ROOT_ARCH clearance: blocked rays in 8x7.5 box=%d, clear height over x in [-4,4]=%.2f, "
      "narrowest clear width below 7.5=%.2f" % (hits, min_top, min_w))
if hits:
    raise SystemExit("ROOT_ARCH: the opening is blocked")


def colour(c, n, tg):
    if tg == "moss":
        return L.shade(MOSS, 1.0 + 0.08 * L.smooth_noise(c, 1.3))
    return L.shade(ROOT, 1.0 - 0.1 * max(0.0, -n.z) + 0.05 * L.smooth_noise(c, 0.9))


L.paint(ob, colour, rng)
L.export([ob], OUT, "FOREST_ROOT_ARCH")
