"""Mushroom cluster for FRONTIER: LEGENDS (Environment.ForestMushroom / ForestMushroomGlow).

2 x 1.5 x 2 studs (W x H x D). Three mushrooms of different heights on one small mossy mound, each leaning
slightly outward from the middle so the stems fan apart and never cross. Cream stems, rounded caps.

Variants, picked from the output file name:
    forest_mushroom.glb       one mesh "ForestMushroom": red-brown caps with pale raised spots
    forest_mushroom_glow.glb  "ForestMushroomGlow" (mound + stems) plus a separate mesh "Caps" in pale green,
                              so the caps can become their own (neon) MeshPart. No spots on the glow caps.

Run headless:
    blender --background --factory-startup --python tools/blender/forest_mushroom.py -- <out.glb>

Axes: Blender Z is up, the front is Blender +Y (Roblox -Z). The pivot is the bottom centre (z = 0).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

OUT = L.out_path("forest_mushroom.glb")
GLOW = "glow" in os.path.basename(OUT).lower()
SIZE = (2.0, 1.5, 2.0)
SEED = 8
NAME = "ForestMushroomGlow" if GLOW else "ForestMushroom"

STEM = L.C(230, 220, 195)
GILL = L.C(196, 180, 150)
CAP = L.C(150, 70, 50)
SPOT = L.C(238, 226, 204)
GLOWCAP = L.C(70, 190, 120)
MOSS = L.C(78, 104, 48)
SOIL = L.C(84, 62, 42)

rng = random.Random(SEED)
L.reset(SEED)

# ------------------------------------------------------------------ mound
mound = L.lathe("mound", [(0.92, -0.05), (0.88, 0.07), (0.7, 0.17), (0.42, 0.24), (0.0, 0.27)], 10,
                jitter=lambda j, k, p: p * (1 + rng.uniform(-0.08, 0.08)) if j < 4 else p,
                phase=0.3, t="mound")
mound.data.transform(Matrix.Diagonal((1.0, 0.92, 1.0, 1.0)))

# ------------------------------------------------------------------ mushrooms: (base x, base y, stem height, cap radius, lean)
SHROOMS = [
    (0.08, -0.05, 0.86, 0.5, (0.05, -0.06)),
    (-0.48, 0.28, 0.52, 0.38, (-0.22, 0.1)),
    (0.5, 0.36, 0.3, 0.29, (0.2, 0.16)),
]
stems, caps, spots = [], [], []
for i, (bx, by, sh, cr, lean) in enumerate(SHROOMS):
    sr = cr * 0.34
    st = L.lathe("stem%d" % i, [(sr * 1.35, 0.0), (sr * 1.15, 0.12), (sr * 0.95, sh * 0.5), (sr * 0.85, sh),
                               (sr * 0.85, sh + 0.05)], 8,
                 jitter=lambda j, k, p: p + Vector((rng.uniform(-0.01, 0.01), rng.uniform(-0.01, 0.01), 0)),
                 t="stem")
    # cap: underside (gills) ring around the stem, rounded rim, dome
    cap_profile = [(sr * 0.8, -0.02), (cr * 0.98, 0.07 * cr / 0.5), (cr, 0.17 * cr / 0.5),
                   (cr * 0.88, 0.36 * cr / 0.5), (cr * 0.55, 0.52 * cr / 0.5), (0.0, 0.58 * cr / 0.5)]
    cp = L.lathe("cap%d" % i, cap_profile, 12,
                 jitter=lambda j, k, p: p * (1 + rng.uniform(-0.04, 0.04)) if j in (1, 2, 3) else p,
                 phase=rng.uniform(0, 1), t="cap")
    # gills: tag the underside faces
    cp.data.materials.append(L._tag_mat("gill"))
    for p in cp.data.polygons:
        if p.normal.z < -0.3:
            p.material_index = 1
    tilt = Matrix.Rotation(lean[0], 4, "Y") @ Matrix.Rotation(-lean[1], 4, "X")
    st.data.transform(Matrix.Translation((bx, by, 0.12)) @ tilt)
    top = Matrix.Translation((bx, by, 0.12)) @ tilt @ Matrix.Translation((0, 0, sh + 0.02))
    tilt_cap = Matrix.Rotation(rng.uniform(-0.12, 0.12), 4, "X")
    cp.data.transform(top @ tilt_cap)
    stems.append(st)
    caps.append(cp)
    if not GLOW:
        n_spots = {0: 6, 1: 4, 2: 3}[i]
        for s in range(n_spots):
            a = 2 * math.pi * s / n_spots + rng.uniform(-0.4, 0.4)
            rr = cr * rng.uniform(0.35, 0.72)
            zz = (0.58 * cr / 0.5) * math.sqrt(max(0.0, 1 - (rr / (cr * 0.98)) ** 2)) * 0.98
            loc = top @ tilt_cap @ Vector((rr * math.cos(a), rr * math.sin(a), zz))
            spots.append(L.blob("spot", loc, cr * rng.uniform(0.15, 0.2), scale=(1, 1, 0.4),
                                subdiv=1, rng=rng, rough=0.1, t="spot"))

if GLOW:
    body = L.join([mound] + stems, NAME)
    capo = L.join(caps, "Caps")
    objs = [body, capo]
else:
    body = L.join([mound] + stems + caps + spots, NAME)
    objs = [body]

L.clip_ground(body)
L.fit(objs, SIZE)


def colour(c, n, tg):
    if tg == "mound":
        return MOSS if n.z > 0.55 and L.smooth_noise(c, 3.0) > -0.35 else SOIL
    if tg == "stem":
        return STEM
    if tg == "gill":
        return GILL if not GLOW else L.shade(GLOWCAP, 0.85)
    if tg == "spot":
        return SPOT
    return GLOWCAP if GLOW else CAP


for o in objs:
    L.paint(o, colour, rng, var=0.05)
L.export(objs, OUT, NAME.upper())
