"""Thick spider-web sheets for FRONTIER: LEGENDS, Iron Cave nest chamber.

Two variants from one script. Both are dense, sagging silk sheets (the nest of a big brood, not an orb web), so
there are no radial spokes that could read as a cross or star:

  WALL   (Environment.NestWebWall):   8.0 x 7.0 x 1.4 studs (W x H x D). A curtain hung from a wall: the back edge
         (Blender -Y, Roblox +Z) is flat against the wall, the sheet bellies out to the front and sags, with torn
         holes and a ragged bottom edge. A few thick strands hang straight down from it (all parallel).
  CORNER (Environment.NestWebCorner): 6.0 x 6.0 x 4.2 studs. A hammock spanning a 90-degree corner: the corner
         line is at the back (Blender -Y); the two attached edges run forward-left and forward-right at 45 degrees,
         so the model sits flush when its pivot is put in a room corner facing out. The middle sags towards the
         floor and the free edge is torn.

Exported object: "Web" (one mesh, a thin solid sheet so it shows from both sides).
In Studio it reads well at Transparency about 0.15 - 0.25.

Run headless:
    blender --background --factory-startup --python tools/blender/nest_webs.py -- <out.glb> WALL|CORNER

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = L.out_path("nest_web_wall.glb")
VARIANT = (args[1] if len(args) > 1 else "WALL").upper()
SEED = 31 if VARIANT == "WALL" else 32

SILK = L.C(226, 224, 216)
SILK_OLD = L.C(178, 174, 160)
DUST = L.C(140, 134, 120)

rng = random.Random(SEED)
L.reset(SEED)


def sheet(fn, nu, nv, n_holes, keep):
    """Grid sheet: fn(u, v) -> point, u, v in 0..1. The grid is jittered so it doesn't read as squares, and
    ragged holes (noise-edged blobs) are torn out of it, except where keep(u, v)."""
    bm = bmesh.new()
    vs = []
    for i in range(nu + 1):
        col = []
        for j in range(nv + 1):
            u, v = i / nu, j / nv
            if 0 < i < nu:
                u += rng.uniform(-0.35, 0.35) / nu
            if 0 < j < nv:
                v += rng.uniform(-0.35, 0.35) / nv
            col.append(bm.verts.new(fn(u, v)))
        vs.append(col)
    holes = [(rng.uniform(0.15, 0.85), rng.uniform(0.2, 0.85), rng.uniform(0.04, 0.09)) for _ in range(n_holes)]
    for i in range(nu):
        for j in range(nv):
            u, v = (i + 0.5) / nu, (j + 0.5) / nv
            if not keep(u, v):
                cut_here = False
                for hu, hv, hr in holes:
                    rr = hr * (1 + 0.45 * L.smooth_noise((u * 9.0, v * 9.0, hu * 7.0)))
                    if (u - hu) ** 2 + ((v - hv) * 0.8) ** 2 < rr * rr:
                        cut_here = True
                        break
                if cut_here:
                    continue
            bm.faces.new((vs[i][j], vs[i + 1][j], vs[i + 1][j + 1], vs[i][j + 1]))
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    return L.obj_from_bm(bm, "Web", t="silk")


def thread(name, p, length, r=0.035):
    """A loose silk thread hanging from p, swaying a little and ending in a point in mid-air."""
    p = Vector(p)
    dx, dy = rng.uniform(-0.15, 0.15), rng.uniform(-0.1, 0.1)
    pts = [p + Vector((dx * math.sin(math.pi * s), dy * s, -length * s)) for s in (i / 6 for i in range(7))]
    return L.tube(name, pts, [r * (1 - 0.5 * i / 6) for i in range(7)], sides=4, rng=rng, end="point", t="silk")


def ropes(fn, levels, normal_off, r=0.06):
    """Thick silk ropes lying along the sheet, one per v level, running across it (all roughly parallel, so
    nothing crosses). They make the sheet read as layered web rather than cloth."""
    out = []
    for k, v in enumerate(levels):
        pts = [fn(u, v) + normal_off(u, v) for u in (0.03 + 0.94 * i / 20 for i in range(21))]
        out.append(L.tube("rope%d" % k, pts, [r * (0.7 + 0.3 * math.sin(math.pi * i / 20)) for i in range(21)],
                          sides=5, rng=rng, t="silk"))
    return out


def thicken(ob, t):
    mod = ob.modifiers.new("solid", "SOLIDIFY")
    mod.thickness = t
    mod.offset = 0.0
    L.activate(ob)
    bpy.ops.object.modifier_apply(modifier=mod.name)


parts = []
if VARIANT == "WALL":
    W, H = 8.0, 7.0

    def edge(u):  # ragged bottom edge height (v = 0 maps here)
        return 0.9 + 0.8 * abs(L.smooth_noise((u * 4.0, 0.3, 0.0))) + 0.5 * (1 - math.sin(math.pi * u))

    def wall(u, v):
        x = (u - 0.5) * W
        zb = edge(u)
        z = zb + (H - zb) * v
        # belly out from the wall: most in the lower middle, zero along the top and side edges
        bulge = 1.2 * math.sin(math.pi * u) * math.sin(math.pi * min(1.0, (1 - v) * 0.9 + 0.1))
        sag = 0.35 * math.sin(math.pi * u) * (1 - v)
        y = bulge + 0.1 * L.smooth_noise((x * 0.7, z * 0.7, 1.0))
        return Vector((x, y, z - sag))

    parts.append(sheet(wall, 44, 34, 6, lambda u, v: v > 0.8 or u < 0.06 or u > 0.94))
    thicken(parts[0], 0.08)
    parts += ropes(wall, (0.22, 0.42, 0.6, 0.78, 0.92), lambda u, v: Vector((0, 0.06, 0)))
    # loose threads hanging from the ragged bottom edge, different lengths, none reaching the floor
    for k in range(7):
        u = 0.1 + k * 0.13 + rng.uniform(-0.03, 0.03)
        p = wall(u, 0.0)
        parts.append(thread("thr%d" % k, p + Vector((0, 0, 0.05)), min(p.z - 0.3, rng.uniform(0.5, 1.6))))
    # a little fallen silk on the floor against the wall, so the model stands on the ground at z = 0
    parts.append(L.blob("floor", (0.6, 0.25, 0.0), 1.6, scale=(1.0, 0.35, 0.06), subdiv=2, rng=rng, rough=0.2,
                        t="old"))
    # anchor pad along the wall at the top
    parts.append(L.blob("pad", (0, 0.0, H - 0.1), W * 0.5, scale=(1.0, 0.06, 0.05), subdiv=2, rng=rng,
                        rough=0.05, t="old"))
    SIZE = (8.0, 7.0, 1.4)
else:
    R = 4.2  # reach along each wall from the corner

    def corner(u, v):
        # u: across, from the left wall (0) to the right wall (1); v: from the corner (0) to the free edge (1)
        a = math.radians(135 - 90 * u)  # left wall runs to (-1, 1)/sqrt2, right wall to (1, 1)/sqrt2
        r = R * (0.08 + 0.92 * v) * (1 - 0.18 * math.sin(math.pi * u) * v
                                     + 0.08 * L.smooth_noise((u * 5.0, 2.0, 0.0)) * v)
        top = 6.0 - 0.6 * v
        sag = 2.6 * math.sin(math.pi * u) * v ** 0.8
        p = Vector((math.cos(a) * r, math.sin(a) * r, top - sag))
        p.z += 0.12 * L.smooth_noise((p.x * 0.8, p.y * 0.8, 3.0))
        return p

    parts.append(sheet(corner, 34, 26, 4, lambda u, v: v < 0.25 or u < 0.08 or u > 0.92))
    thicken(parts[0], 0.08)
    parts += ropes(corner, (0.35, 0.55, 0.75, 0.97), lambda u, v: Vector((0, 0, 0.06)))
    # loose threads hanging from the sagging free edge, none reaching the floor
    for k in range(5):
        u = 0.2 + 0.15 * k + rng.uniform(-0.03, 0.03)
        p = corner(u, 1.0)
        parts.append(thread("thr%d" % k, p, min(p.z - 0.5, rng.uniform(0.6, 1.5))))
    # fallen silk on the floor in the corner, so the model stands on the ground at z = 0
    parts.append(L.blob("floor", (0, 0.45, 0.0), 0.75, scale=(1.0, 0.7, 0.07), subdiv=2, rng=rng, rough=0.2,
                        t="old"))
    SIZE = None

web = L.join(parts, "Web")
L.clip_ground(web)
if SIZE:
    L.fit([web], SIZE)
else:
    # keep the true corner geometry (no non-uniform scaling): only move the pivot to the bottom centre
    L.fit([web])


def colour(c, n, tg):
    if tg == "old":
        return SILK_OLD
    # fibre streaks: noise stretched along the hanging direction, older and dustier silk low down
    t = max(0.0, min(1.0, c.z / 6.0))
    col = L.mix(SILK_OLD, SILK, 0.45 + 0.55 * t)
    f = L.smooth_noise((c.x * 4.5, c.y * 4.5, c.z * 0.5))
    col = L.shade(col, 1.0 + 0.09 * f)
    if L.smooth_noise(c, 1.1) > 0.5:
        col = L.mix(col, DUST, 0.3)
    return col


L.paint(web, colour, rng, var=0.015)
L.export([web], OUT, "NEST_WEB_" + VARIANT)
