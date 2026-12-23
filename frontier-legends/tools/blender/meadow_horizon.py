"""Meadow Fields horizon ring: hides the square terrain edge and the void from the ridges and the mill hill.

    blender --background --factory-startup --python tools/blender/meadow_horizon.py -- concepts/25-town/portal-hub/v3-zones/meadow-phase1/G-horizon
    blender --background --factory-startup --python tools/blender/meadow_horizon.py -- <out> --export models/meadow/horizon

Three continuous layers round the 1400 x 1400 Meadow square (terrain x, z in -700..700, centre (0, 0)):
  * Skirt (near): starts 16 studs inside the square edge, 3 below the terrain edge height (so the terrain covers the
    seam), then rolls up into grass and wheat hills, 160-260 high at r 1500.
  * Mid: r 1400-2300, wooded rolling hills 220-420, inner edge sunk behind the skirt.
  * Far: r 2400-3400, a mountain range all round (high N and W, lower E, lowest S towards the hub), snow caps.
Colours are the Meadow's own terrain colours near the edge (Grass 98,124,58), hazed towards the Meadow Atmosphere
Decay (125,143,176) and the sky with distance (lightly: Roblox adds its own haze).
Axes: Blender x = Roblox X, y = -Roblox Z, z = Roblox Y. Export: one GLB per 45-degree sector (MeadowHorizon_<N|NE..>),
MeshParts Skirt, Mid, FarA, FarB (each under 2048 studs), positioned relative to the world origin; no collision.
"""

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_horizon as H  # noqa: E402  (library: polar helpers, noise, render world; parses <out_dir> / --export)
import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

TL, K, L, C = H.TL, H.K, H.L, H.C
ss, nz, ridged = H.ss, H.nz, H.ridged
ROOT = H.ROOT
HALF = 700.0
HM = np.load(os.path.join(ROOT, "models", "meadow", "landscape", "_data", "_h.npy"))
SECTORS = H.SECTORS
GRASS = (98, 124, 58)
DECAY = (125, 143, 176)
SKY = (206, 218, 230)
SNOW = (240, 244, 250)
OBJS = []   # (ob, part, sector)


def edge_dist(a):
    s, c = abs(math.sin(a)), abs(math.cos(a))
    return HALF / max(s, c)


def edge_h(a):
    """Terrain height at the square edge on bearing a (radians from north, clockwise), smoothed along the edge."""
    e = edge_dist(a) - 2.0
    x, z = e * math.sin(a), -e * math.cos(a)
    j = min(349, max(0, int((x + HALF) / 4)))
    i = min(349, max(0, int((z + HALF) / 4)))
    return float(HM[max(0, i - 1):i + 2, max(0, j - 1):j + 2].min())


def side_amp(a_deg, amps):
    """Blend per-side amplitudes {N, E, S, W} smoothly round the circle."""
    w = H.side_weights(a_deg)
    return sum(w[s] * amps[s] for s in amps)


def skirt_h(x, y):
    r = math.hypot(x, y)
    a = math.atan2(x, y)
    e = edge_dist(a)
    he = edge_h(a)
    d = r - e
    if d <= 0:
        return he - 3.0 + d * 0.25
    amp = side_amp(math.degrees(a) % 360, {"N": 150, "E": 120, "S": 95, "W": 165})
    rise = ss(0.0, 760.0, d) * amp * (0.75 + 0.35 * nz(x, y, 420, 1.3))
    bumps = ss(30.0, 320.0, d) * 34.0 * nz(x, y, 170, 2.1)
    return he - 3.0 + 3.0 * ss(0, 25, d) + rise + bumps


def mid_h(x, y):
    r = math.hypot(x, y)
    a = math.degrees(math.atan2(x, y)) % 360
    amp = side_amp(a, {"N": 330, "E": 300, "S": 220, "W": 380})
    t = ss(1400, 2050, r)
    return 120 + t * (amp * (0.6 + 0.3 * nz(x, y, 520, 4.4)) + 50 * nz(x, y, 210, 5.2))


def far_h(x, y):
    r = math.hypot(x, y)
    a = math.degrees(math.atan2(x, y)) % 360
    amp = side_amp(a, {"N": 700, "E": 460, "S": 330, "W": 780})
    t = ss(2400, 2900, r) * (1 - 0.3 * ss(3150, 3400, r))
    v = 0.6 * ridged(x, y, 900, 6.6) + 0.4 * (0.5 + 0.5 * nz(x, y, 1400, 2.2))
    return 120 + t * amp * (0.3 + 0.8 * v)


def ring_patch(name, a0, a1, rin_fn, R1, nu, nv, hfun, tag, power=1.0):
    bm = bmesh.new()
    grid = []
    for i in range(nu + 1):
        a = math.radians(a0 + (a1 - a0) * i / nu)
        R0 = rin_fn(a)
        row = []
        for j in range(nv + 1):
            r = R0 + (R1 - R0) * (j / nv) ** power
            x, y = r * math.sin(a), r * math.cos(a)
            row.append(bm.verts.new((x, y, hfun(x, y))))
        grid.append(row)
    for i in range(nu):
        for j in range(nv):
            a, b, c, d = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
            if (i + j) % 2:
                bm.faces.new((a, b, c))
                bm.faces.new((a, c, d))
            else:
                bm.faces.new((a, b, d))
                bm.faces.new((b, c, d))
    ob = L.obj_from_bm(bm, name, tag)
    for p in ob.data.polygons:
        if p.normal.z < 0:
            p.flip()
    return ob


def build():
    OBJS.clear()
    for k, sec in enumerate(SECTORS):
        a0, a1 = k * 45 - 22.5, k * 45 + 22.5
        OBJS.append((ring_patch("skirt", a0, a1, lambda a: edge_dist(a) - 16.0, 1500.0, 60, 20, skirt_h, "skirt",
                                power=1.7), "Skirt", sec))
        OBJS.append((ring_patch("mid", a0, a1, lambda a: 1400.0, 2300.0, 48, 12, mid_h, "mid"), "Mid", sec))
        OBJS.append((ring_patch("farA", a0, k * 45, lambda a: 2400.0, 3400.0, 30, 16, far_h, "far"), "FarA", sec))
        OBJS.append((ring_patch("farB", k * 45, a1, lambda a: 2400.0, 3400.0, 30, 16, far_h, "far"), "FarB", sec))
    rng = random.Random(7)
    for ob, part, sec in OBJS:
        L.paint(ob, paint_fn, rng, var=0.025)
    return OBJS


def haze(col, x, y, k=1.0):
    t = max(0.0, min(1.0, (math.hypot(x, y) - 700) / 2800))
    target = L.mix(C(*DECAY), C(*SKY), t)
    return L.mix(col, target, k * (0.04 + 0.5 * t ** 0.9))


def paint_fn(c, n, tg):
    x, y, z = c.x, c.y, c.z
    if tg == "skirt":
        d = math.hypot(x, y) - edge_dist(math.atan2(x, y))
        gold = L.mix(C(198, 172, 92), C(*GRASS), 0.35)
        col = C(*GRASS)
        f = nz(x, y, 140, 8.1)
        if d > 60 and f > 0.25:
            col = L.mix(col, gold, min(1.0, (f - 0.25) * 3))
        elif d > 60 and f < -0.3:
            col = L.mix(col, C(62, 92, 48), min(1.0, (-0.3 - f) * 3))    # copses
        if n.z < 0.72:
            col = L.mix(col, C(112, 108, 100), 0.6)
        return haze(col, x, y, 0.6 if d > 40 else 0.0)
    if tg == "mid":
        col = L.mix(C(78, 110, 62), C(54, 86, 50), 0.5 + 0.5 * nz(x, y, 260, 9.3))
        if n.z < 0.55:
            col = L.mix(col, C(98, 110, 92), 0.35)
        return haze(col, x, y, 0.6)     # same haze factor as the skirt, so the two meet without a pale band
    col = C(118, 128, 146)
    if n.z < 0.55:
        col = L.shade(col, 0.86)
    line = 640 + 50 * nz(x, y, 300, 3.3)
    if z > line and n.z > 0.36:
        col = L.mix(col, C(*SNOW), 0.92)
    elif z > line - 70 and n.z > 0.6:
        col = L.mix(col, C(*SNOW), 0.45)
    return haze(col, x, y, 1.0)


# ------------------------------------------------------------------ preview: the Meadow terrain itself + views
def terrain_mesh():
    step = 2   # 8-stud grid
    hs = HM[::step, ::step]
    n = hs.shape[0]
    bm = bmesh.new()
    vs = [[bm.verts.new((-HALF + (j + 0.5) * 4 * step, -(-HALF + (i + 0.5) * 4 * step), float(hs[i, j])))
           for j in range(n)] for i in range(n)]
    for i in range(n - 1):
        for j in range(n - 1):
            bm.faces.new((vs[i][j], vs[i + 1][j], vs[i + 1][j + 1], vs[i][j + 1]))
    ob = L.obj_from_bm(bm, "terrain", "terrain")
    for p in ob.data.polygons:
        if p.normal.z < 0:
            p.flip()
    L.paint(ob, lambda c, nn, tg: C(*GRASS) if nn.z > 0.72 else C(112, 108, 100), random.Random(3), var=0.03)
    return ob


def cam_dir(loc, a_deg, pitch_deg, dist=3000):
    a, p = math.radians(a_deg), math.radians(pitch_deg)
    return tuple(Vector(loc) + Vector((math.sin(a) * math.cos(p), math.cos(a) * math.cos(p), math.sin(p))) * dist)


def rb(X, Y, Z):
    return (X, -Z, Y)


VIEWS = [  # name, Roblox eye, heading (from north, clockwise), pitch
    ("mill-N", (60, 66, -250), 0, 3), ("mill-NE", (60, 66, -250), 45, 3), ("mill-NW", (60, 66, -250), 315, 3),
    ("westridge-W", (-640, 102, -60), 270, 2), ("westridge-SW", (-640, 102, -60), 225, 2),
    ("bowl-E", (-40, 8, 60), 90, 4), ("bowl-S", (-40, 8, 60), 180, 4), ("corner-NE", (600, 75, -600), 45, 2),
    ("overview", (1600, 1500, 2600), 330, -22),
]


def render():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(41)
    build()
    land = TL.vc_material("land")
    for ob, part, sec in OBJS:
        ob.data.materials.clear()
        ob.data.materials.append(land)
    t = terrain_mesh()
    t.data.materials.clear()
    t.data.materials.append(land)
    H.world_and_light(False)
    scene = bpy.context.scene
    cd = bpy.data.cameras.new("cam")
    cd.clip_start = 0.5
    cd.clip_end = 12000
    cam = bpy.data.objects.new("cam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    only = [a for a in H.args[1:] if not a.startswith("-")]
    for name, eye, head, pitch in VIEWS:
        if only and name not in only:
            continue
        loc = rb(*eye)
        cd.lens = 22 if name == "overview" else 16
        TL.shoot(cam, loc, cam_dir(loc, head, pitch), os.path.join(H.OUT, "mhorizon-%s.png" % name))
    tri = {}
    for ob, part, sec in OBJS:
        tri[sec] = tri.get(sec, 0) + len(ob.data.polygons)
    print("TRIS", json.dumps(tri), "total", sum(tri.values()))


def export(out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(41)
    build()
    man = {"pivot_world": [0, 0, 0], "yaw": 0, "sectors": {}}
    for sec in SECTORS:
        final = []
        for ob, part, s in OBJS:
            if s == sec:
                ob.name = ob.data.name = part
                final.append(ob)
        nm = "MeadowHorizon_%s" % sec
        path = os.path.join(out_dir, nm + ".glb")
        L.export(final, path, nm)
        parts = {}
        for ob in final:
            mn, mx = L.bbox([ob])
            parts[ob.name] = {"tris": len(ob.data.polygons), "centre": TL.rbx((mn + mx) / 2),
                              "size": [round(mx.x - mn.x, 1), round(mx.z - mn.z, 1), round(mx.y - mn.y, 1)]}
            assert max(parts[ob.name]["size"]) <= 2048, (nm, ob.name, parts[ob.name]["size"])
        man["sectors"][sec] = {"file": os.path.basename(path), "parts": parts,
                               "tris": sum(p["tris"] for p in parts.values())}
        for ob in final:
            bpy.data.objects.remove(ob, do_unlink=True)
    json.dump(man, open(os.path.join(out_dir, "MeadowHorizon.json"), "w"), indent=1)
    print("EXPORT", json.dumps({k: v["tris"] for k, v in man["sectors"].items()}))


if __name__ == "__main__":
    if H.EXPORT:
        os.makedirs(H.EXPORT, exist_ok=True)
        export(H.EXPORT)
    else:
        render()
