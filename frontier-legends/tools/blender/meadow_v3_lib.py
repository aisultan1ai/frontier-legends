"""Meadow props v3: shared toolkit (painted trim atlas + low-poly mesh builder). Used by meadow_v3_props.py.

Look: the nature kit v3 language (soft painted colour, chunky forms, no photo textures) for man-made and small natural
props. One small atlas painted here with numpy holds near-white detail (wood grain, worn stone edges, bark ridges,
straw coils ...); the vertex colour carries the actual colour and the painted light. In Roblox that is a MeshPart
with TextureID and no SurfaceAppearance (a SurfaceAppearance would drop the vertex colour).

Axes: 1 unit = 1 stud, Z up. FRONT IS BLENDER -Y: the Roblox import turns a GLB by 180 degrees (Blender +Y -> Roblox
+Z), so a -Y front arrives as Roblox -Z, the front MEADOW-MODELS.md asks for. Roblox (X, Y, Z) = Blender (-x, z, y).
Pivot: ground centre = origin.
"""

import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _forest_lib as L  # noqa: E402
import nature_kit as K  # noqa: E402
import nature_v3 as V  # noqa: E402

C = K.C
SUN = K.SUN                       # paint light (0.35, -0.45, 0.82): lights the -Y front
UP = Vector((0, 0, 1))

# ------------------------------------------------------------------------------------------------ palette
OAK, OAK_LT, OAK_DK = C(196, 142, 92), C(222, 174, 118), C(142, 98, 68)
BEAM = C(128, 90, 66)
GREYWOOD = C(170, 146, 120)
STONE, STONE_LT, STONE_DK = C(196, 184, 166), C(226, 212, 186), C(150, 142, 138)
STONE_COOL = C(168, 164, 166)
TURF, TURF_LT, TURF_DK = C(112, 156, 68), C(158, 190, 86), C(72, 112, 58)
BARK, BARK_LT, BARK_DK = C(150, 114, 86), C(178, 138, 104), C(92, 68, 56)
IRON, GOLD = C(112, 112, 124), C(240, 190, 84)
STRAW, STRAW_DK = C(236, 192, 108), C(196, 146, 78)
HOLLOW = C(44, 32, 32)
WATER, WATER_LT = C(74, 158, 196), C(158, 222, 236)
RUNE = C(150, 236, 232)


# ------------------------------------------------------------------------------------------------ painted atlas
AT = 1024                                     # layout units
TILES = {                                     # name: x0, y0, x1, y1 (y up)
    "wood0": (0, 0, 1024, 64), "wood1": (0, 64, 1024, 128), "wood2": (0, 128, 1024, 192),
    "wood3": (0, 192, 1024, 256),
    "block0": (0, 256, 256, 512), "block1": (256, 256, 512, 512), "rock0": (512, 256, 768, 512),
    "rock1": (768, 256, 1024, 512),
    "end": (0, 512, 128, 640), "metal": (128, 512, 256, 640), "coil": (256, 512, 512, 640),
    "plain": (512, 512, 640, 640), "moss": (640, 512, 768, 640), "shingle": (768, 512, 1024, 640),
    "bark": (0, 640, 1024, 896),
    "pumpkin": (0, 896, 256, 1024), "pad": (256, 896, 384, 1024), "petal": (384, 896, 512, 1024),
    "cloth": (512, 896, 640, 1024), "gold": (640, 896, 768, 1024), "board": (768, 896, 1024, 1024),
}


def ss(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def vnoise(h, w, cy, cx, seed, wrap_x=True):
    """Smooth value noise 0..1 on an h x w grid with cy x cx cells (tileable)."""
    g = np.random.default_rng(seed).random((cy, cx)).astype(np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    yy, xx = yy / h * cy, xx / w * cx
    y0, x0 = np.floor(yy).astype(int), np.floor(xx).astype(int)
    fy, fx = yy - y0, xx - x0
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a = g[y0 % cy, x0 % cx] * (1 - fx) + g[y0 % cy, (x0 + 1) % cx] * fx
    b = g[(y0 + 1) % cy, x0 % cx] * (1 - fx) + g[(y0 + 1) % cy, (x0 + 1) % cx] * fx
    return a * (1 - fy) + b * fy


def tone(v, warm=1.0):
    """value 0..1 -> near-neutral multiplier; darks lean a little violet-brown, as in the kit's shadows."""
    v = np.clip(v, 0.0, 1.0)
    d = (1 - v)[..., None] * warm
    return np.clip(v[..., None] * np.ones(3) + d * np.array((0.03, -0.035, 0.005)), 0, 1)


def edge_dist(h, w):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    return np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy))


def p_wood(h, w, seed):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v = yy / h
    warp = 0.10 * (vnoise(h, w, 2, 9, seed) - 0.5)
    lines = 0.5 + 0.5 * np.sin(2 * np.pi * ((v + warp) * 5.0 + 0.6 * vnoise(h, w, 2, 5, seed + 1)))
    streak = vnoise(h, w, 9, 14, seed + 2)
    broad = vnoise(h, w, 2, 7, seed + 3)
    val = 0.84 + 0.10 * (broad - 0.5) + 0.10 * (streak - 0.5)
    val -= 0.17 * ss(0.80, 0.98, lines)
    r = random.Random(seed)
    for _ in range(3):                                          # knots: an oval ring with a dark core
        kx, ky = r.uniform(0.08, 0.92) * w, r.uniform(0.35, 0.65) * h
        d = np.hypot((xx - kx) / 2.1, yy - ky) / (h * 0.16)
        val = val * (1 - 0.30 * np.exp(-(d / 0.55) ** 2)) - 0.09 * np.exp(-((d - 1.15) / 0.28) ** 2)
    e = np.minimum(yy, h - 1 - yy) + 3.0 * (vnoise(h, w, 2, 40, seed + 5) - 0.5)      # worn long edges
    val = val + (1.0 - val) * 0.85 * np.exp(-((e - 6.5) / 3.6) ** 2)
    val -= 0.30 * (1 - ss(0.5, 4.0, e))
    return tone(val)


def p_block(h, w, seed):
    """Dressed stone face: soft brush patches, a worn light rim, a few chips. No outline of a joint: the geometry
    has the joints."""
    n1, n2 = vnoise(h, w, 3, 3, seed), vnoise(h, w, 9, 9, seed + 1)
    val = 0.86 + 0.16 * (n1 - 0.5) + 0.08 * (n2 - 0.5)
    e = edge_dist(h, w) + 9.0 * (vnoise(h, w, 12, 12, seed + 2) - 0.5)
    val = val + (1.0 - val) * 0.75 * np.exp(-((e - 11) / 8.0) ** 2)
    val -= 0.20 * (1 - ss(0.0, 6.0, e))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = random.Random(seed)
    for _ in range(5):                                          # chips: small dents, dark above, lit below
        cx, cy, q = r.uniform(0.15, 0.85) * w, r.uniform(0.15, 0.85) * h, r.uniform(5, 11)
        d = np.hypot((xx - cx) / 1.5, yy - cy) / q
        side = np.clip((yy - cy) / q, -1, 1)
        val -= 0.16 * np.exp(-d ** 4) * (0.35 + 0.65 * side)
    return tone(val)


def p_rock(h, w, seed):
    n1, n2, n3 = vnoise(h, w, 3, 3, seed), vnoise(h, w, 7, 5, seed + 1), vnoise(h, w, 18, 10, seed + 2)
    t = 0.55 * n1 + 0.32 * n2 + 0.13 * n3
    val = 0.76 + 0.12 * ss(0.3, 0.5, t) + 0.12 * ss(0.55, 0.75, t)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v = np.clip((yy / h - 0.28) / 0.44, 0, 1)
    inside = (yy / h > 0.28) & (yy / h < 0.72)
    cx = (0.55 + 0.10 * (v - 0.5) + 0.03 * np.sin(v * 6.0 + seed)) * w
    ww = 0.8 + 4.5 * np.clip(np.sin(np.pi * v), 0, 1) ** 0.8
    core = np.exp(-((xx - cx) / ww) ** 2) * inside
    lip = np.exp(-((xx - cx - ww * 1.7) / (ww + 1.5)) ** 2) * inside
    val = val * (1 - 0.45 * core) + 0.10 * lip
    return tone(val)


def p_end(h, w, seed):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot(xx / w - 0.5, yy / h - 0.48) + 0.035 * (vnoise(h, w, 5, 5, seed) - 0.5)
    rings = 0.5 + 0.5 * np.cos(2 * np.pi * d * 11)
    val = 0.95 - 0.16 * ss(0.55, 0.95, rings) - 0.10 * np.exp(-(d / 0.06) ** 2)
    ang = np.arctan2(yy / h - 0.48, xx / w - 0.5)
    for a, ln in ((0.7, 0.42), (2.9, 0.33), (4.9, 0.38)):        # drying cracks: three, never opposite each other
        da = np.abs((ang - a + np.pi) % (2 * np.pi) - np.pi) * d
        val -= 0.30 * np.exp(-(da / 0.010) ** 2) * (d < ln) * (d > 0.05)
    return tone(val)


def p_metal(h, w, seed):
    n = vnoise(h, w, 8, 8, seed)
    val = 0.82 + 0.20 * (n - 0.5) + 0.10 * (vnoise(h, w, 3, 3, seed + 1) - 0.5)
    e = edge_dist(h, w)
    val = val + (1 - val) * 0.95 * np.exp(-((e - 8) / 5.0) ** 2) - 0.22 * (1 - ss(0, 4, e))
    return tone(val, 0.2)


def p_coil(h, w, seed):
    """Straw coil: one bundle per tile height, slanted stalks and a stitch every eighth."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v, u = yy / h, xx / w
    body = np.sin(np.pi * np.clip(v, 0, 1)) ** 0.6
    stalk = 0.5 + 0.5 * np.sin(2 * np.pi * (u * 28 + v * 1.6 + 0.5 * vnoise(h, w, 2, 12, seed)))
    val = 0.62 + 0.36 * body - 0.12 * ss(0.7, 0.98, stalk) * body
    st = np.abs(((u * 8 + v * 0.35) % 1.0) - 0.5)
    val -= 0.20 * np.exp(-(st / 0.05) ** 2)
    return tone(val)


def p_plain(h, w, seed, amp=0.10):
    return tone(0.93 + amp * (vnoise(h, w, 4, 4, seed) - 0.5) + amp * 0.6 * (vnoise(h, w, 11, 11, seed + 1) - 0.5))


def p_moss(h, w, seed):
    """Overlapping round tufts, lit on top."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    val = np.full((h, w), 0.72, np.float32)
    r = random.Random(seed)
    tufts = sorted(((r.uniform(0, w), r.uniform(0, h), r.uniform(9, 17)) for _ in range(90)), key=lambda q: -q[1])
    for cx, cy, q in tufts:
        d = np.hypot(xx - cx, yy - cy) / q
        lit = 0.74 + 0.24 * np.clip((yy - cy) / q * 0.6 + 0.5, 0, 1)
        m = np.clip((1 - d) * q / 1.5, 0, 1)
        val = val * (1 - m) + lit * m
    return tone(val)


def p_shingle(h, w, seed):
    """One course of wooden shingles: 5 boards, uneven lower ends (dark gaps), grain down the slope."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = random.Random(seed)
    cuts = [0.0] + [(k + r.uniform(-0.16, 0.16)) / 5 for k in range(1, 5)] + [1.0]
    val = np.zeros((h, w), np.float32)
    for k in range(5):
        x0, x1 = cuts[k] * w, cuts[k + 1] * w
        m = (xx >= x0) & (xx < x1)
        t = 0.80 + r.uniform(-0.06, 0.08)
        g = 0.5 + 0.5 * np.sin(2 * np.pi * ((xx - x0) / (x1 - x0) * 3 + 0.5 * vnoise(h, w, 3, 9, seed + k)))
        q = t - 0.10 * ss(0.75, 1.0, g) + 0.10 * (vnoise(h, w, 5, 14, seed + 9) - 0.5)
        e = np.minimum(xx - x0, x1 - xx)
        q = q + (1 - q) * 0.7 * np.exp(-((e - 6) / 3.0) ** 2) - 0.40 * (1 - ss(0.5, 3.5, e))
        low = yy - r.uniform(2, 14)
        q = q + (1 - q) * 0.8 * np.exp(-((low - 7) / 5.0) ** 2) - 0.45 * (1 - ss(-1, 3, low))
        val = np.where(m, q, val)
    val *= 1 - 0.28 * ss(0.72 * h, h, yy)                       # shadow of the course above
    return tone(val)


def p_bark(h, w, seed):
    """Long soft vertical ridges that drift and fork a little; u tiles round the trunk."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v, u = yy / h, xx / w
    drift = 0.018 * np.sin(2 * np.pi * (v * 1.0 + 0.2)) + 0.022 * (vnoise(h, w, 3, 8, seed) - 0.5)
    q = (u + drift) * 18
    fr = q - np.floor(q)
    idx = np.floor(q).astype(int) % 18
    prof = 0.5 - 0.5 * np.cos(2 * np.pi * fr)
    amp = np.random.default_rng(seed).uniform(0.6, 1.0, 18)[idx]
    val = 0.86 + 0.10 * (vnoise(h, w, 3, 14, seed + 1) - 0.5) + 0.12 * ss(0.3, 0.75, fr) * prof
    val -= 0.36 * amp * (1 - ss(0.0, 0.34, prof))
    val -= 0.07 * ss(0.6, 0.9, vnoise(h, w, 9, 26, seed + 2)) * prof
    return tone(val)


def p_pumpkin(h, w, seed):
    """One rib across u: groove at both sides, soft lengthwise streaks."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u = xx / w
    rib = np.sin(np.pi * u) ** 0.7
    st = vnoise(h, w, 2, 22, seed)
    val = 0.66 + 0.30 * rib + 0.09 * (st - 0.5) + 0.06 * (vnoise(h, w, 5, 5, seed + 1) - 0.5)
    r = random.Random(seed)
    for _ in range(14):
        cx, cy, q = r.uniform(0.15, 0.85) * w, r.uniform(0.05, 0.95) * h, r.uniform(2, 4.5)
        val += 0.10 * np.exp(-(np.hypot(xx - cx, yy - cy) / q) ** 2)
    return tone(val)


def p_pad(h, w, seed):
    """Lily pad from above: veins fan out from the centre, forking near the rim, pale centre."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    x, y = xx / w - 0.5, yy / h - 0.5
    d, a = np.hypot(x, y), np.arctan2(y, x)
    val = 0.84 + 0.08 * (vnoise(h, w, 4, 4, seed) - 0.5) + 0.06 * d
    k = 11
    da = np.abs(((a / (2 * np.pi) * k) % 1.0) - 0.5) / k * 2 * np.pi * d
    val += 0.14 * np.exp(-(da / 0.010) ** 2) * ss(0.02, 0.08, d)
    db = np.abs(((a / (2 * np.pi) * k + 0.5) % 1.0) - 0.5) / k * 2 * np.pi * d
    val += 0.09 * np.exp(-(db / 0.008) ** 2) * ss(0.26, 0.36, d)
    val += 0.10 * np.exp(-(d / 0.05) ** 2)
    return tone(val)


def p_petal(h, w, seed):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = xx / w - 0.5, yy / h
    val = 0.92 + 0.08 * v - 0.10 * np.exp(-(u / 0.035) ** 2) * (1 - v)
    val -= 0.05 * ss(0.5, 1, 0.5 + 0.5 * np.sin(u * 60))
    return tone(val)


def p_cloth(h, w, seed):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    fold = vnoise(h, w, 2, 6, seed)
    val = 0.80 + 0.26 * (fold - 0.5) + 0.03 * np.sin(xx * 0.9) * np.sin(yy * 0.9)
    return tone(val)


def p_board(h, w, seed):
    """Sign board: plank grain with a carved line running round, 14 px in from the edge."""
    base = p_wood(h, w, seed)[..., 1]
    e = edge_dist(h, w)
    val = base * (1 - 0.34 * np.exp(-((e - 18) / 2.4) ** 2)) + 0.12 * np.exp(-((e - 23) / 2.4) ** 2)
    val = val + (1 - val) * 0.7 * np.exp(-((e - 6) / 4.0) ** 2) - 0.2 * (1 - ss(0, 4, e))
    return tone(val)


def props_atlas(size=512, name="meadow_props_tex"):
    img = bpy.data.images.get(name)
    if img:
        return img
    a = np.ones((AT, AT, 4), np.float32)
    fn = {"wood": p_wood, "block": p_block, "rock": p_rock, "end": p_end, "metal": p_metal, "coil": p_coil,
          "plain": p_plain, "moss": p_moss, "shingle": p_shingle, "bark": p_bark, "pumpkin": p_pumpkin,
          "pad": p_pad, "petal": p_petal, "cloth": p_cloth, "gold": p_metal, "board": p_board}
    for i, (k, (x0, y0, x1, y1)) in enumerate(TILES.items()):
        a[y0:y1, x0:x1, :3] = fn[k.rstrip("0123456789")](y1 - y0, x1 - x0, 101 + i * 13)
    f = AT // size
    if f > 1:
        a = a.reshape(size, f, size, f, 4).mean(axis=(1, 3))
    return V._save(name, a)


def lace_texture(size=256, name="lace_water_tex"):
    """Thin falling water. Two strands side by side (u 0-0.5 dense, 0.5-1 lacy), v tiles. Ragged soft edges and long
    slits are in the alpha, so a strand needs only a narrow strip of geometry. Low contrast: pale blue to white."""
    h, w = size * 2, size
    out = np.ones((h, w, 4), np.float32)
    deep, mid, white = np.array(C(112, 182, 214)), np.array(C(178, 224, 240)), np.array(C(248, 253, 254))
    for k in range(2):
        W = w // 2
        yy, xx = np.mgrid[0:h, 0:W].astype(np.float32)
        u, v = xx / W, yy / h
        wob = 0.05 * np.sin(2 * np.pi * (v + 0.3 * k)) + 0.05 * (vnoise(h, W, 6, 2, 31 + k) - 0.5)
        s1 = vnoise(h, W, 4, 9, 41 + k)
        s2 = vnoise(h, W, 7, 17, 51 + k)
        t = 0.6 * s1 + 0.4 * s2
        col = deep + (mid - deep) * ss(0.25, 0.5, t)[..., None]
        col = col + (white - col) * ss(0.52, 0.72, t)[..., None]
        e = np.minimum(u, 1 - u) + wob * 0.8 + 0.10 * (vnoise(h, W, 14, 3, 61 + k) - 0.5)
        al = ss(0.03, 0.15, e)
        slit = vnoise(h, W, 5, 7, 71 + k)
        al = al * (1 - (0.55 if k == 0 else 0.95) * ss(0.60 if k == 0 else 0.52, 0.72, slit))
        hard = ss(0.005, 0.03, np.minimum(u, 1 - u))            # never touch the tile border
        out[:, k * W:(k + 1) * W, :3] = col
        out[:, k * W:(k + 1) * W, 3] = np.clip(al * hard, 0, 1) * 0.96
    return V._save(name, out)


def willow_atlas(size=512, seed=5, name="willow_atlas"):
    """Two tiles wide: [left] a hanging curtain, twigs with narrow leaves pointing down (4 tones left to right half
    tiles are chosen by vertex position through 4 columns); [right] is the same drawn with other twigs. Layout: 4
    columns, each one curtain tile (quarter width, full height), dark -> sunlit."""
    tones = [(C(44, 82, 56), C(60, 102, 62), C(30, 60, 48)), (C(72, 118, 62), C(94, 142, 70), C(48, 88, 56)),
             (C(110, 156, 70), C(140, 182, 82), C(76, 120, 58)), (C(152, 188, 84), C(190, 212, 108), C(110, 150, 66))]
    T = size // 4
    out = np.zeros((size, size, 4), np.float32)
    rng = random.Random(seed)
    yy, xx = np.mgrid[0:size, 0:T].astype(np.float32)
    for k, (body, lit, rim) in enumerate(tones):
        tile = np.zeros((size, T, 4), np.float32)
        tile[..., :3] = body
        twigs = []
        for i in range(7):
            twigs.append((T * (0.14 + 0.72 * (i + rng.uniform(-0.25, 0.25)) / 6), rng.uniform(0.02, 0.30) * size,
                          rng.uniform(0, 6.28)))
        rng.shuffle(twigs)
        for tx, low, ph in twigs:
            y = size * 0.985
            side = 1
            while y > low:
                cx = tx + 8.0 * math.sin(y / size * 5 + ph)
                Lh = rng.uniform(30, 58) * (0.75 + 0.25 * min(1.0, (y - low) / (0.3 * size)))
                ang = -math.pi / 2 + side * rng.uniform(0.06, 0.52)
                d = (math.cos(ang), math.sin(ang))
                x0 = max(0, int(cx - Lh)); x1 = min(T, int(cx + Lh))
                y0 = max(0, int(y - Lh - 4)); y1 = min(size, int(y + 6))
                sx, sy = xx[y0:y1, x0:x1] - cx, yy[y0:y1, x0:x1] - y
                u, v = sx * d[0] + sy * d[1], -sx * d[1] + sy * d[0]
                t = np.clip(u / Lh, 0, 1)
                half = 0.105 * Lh * np.power(np.clip(np.sin(np.pi * np.power(t, 0.8)), 0, 1), 0.8)
                f = np.abs(v) - half
                m = np.where((u > 0) & (u < Lh), np.clip(0.5 - f / 1.2, 0, 1), 0.0)[..., None]
                g = 0.84 + 0.20 * (y / size) + rng.uniform(-0.06, 0.06)
                col = np.where((v * side > 0)[..., None], np.array(lit), np.array(body)) * g
                rw = (ss(-2.4, -0.3, f) * 0.6)[..., None]
                col = col * (1 - rw) + np.array(rim) * rw
                sub = tile[y0:y1, x0:x1]
                sub[..., :3] = sub[..., :3] * (1 - m) + col * m
                sub[..., 3] = np.maximum(sub[..., 3], m[..., 0])
                y -= rng.uniform(5, 15)
                side = -side if rng.random() < 0.8 else side
        tile[..., :3] = np.clip(tile[..., :3], 0, 1)
        out[:, k * T:(k + 1) * T] = tile
    return V._save(name, out)


# ------------------------------------------------------------------------------------------------ mesh builder

def rotm(rx=0, ry=0, rz=0):
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_matrix()


def jitter(rng, a):
    return Vector((rng.uniform(-a, a), rng.uniform(-a, a), rng.uniform(-a, a)))


class Mesh:
    """Collects faces with UVs (into atlas tiles) and painted colours. Every primitive owns its vertices, so flat
    primitives stay faceted and smooth ones stay smooth."""

    def __init__(self, ground=(0.0, 1.3, 0.70), height=(0.0, 6.0, 0.10), seed=1):
        self.bm = bmesh.new()
        self.uvl = self.bm.loops.layers.uv.new("UVMap")
        self.cl = self.bm.loops.layers.float_color.new("Col")
        self.ground, self.height = ground, height
        self.rng = random.Random(seed)
        self.soft = False                         # True: thin plants, painted as they are (no side shading)

    def mark(self):
        return len(self.bm.verts)

    def move(self, start, M):
        """Transform everything added since mark() (rotation / translation only)."""
        self.bm.verts.ensure_lookup_table()
        for v in self.bm.verts[start:]:
            v.co = M @ v.co

    # -- colour
    def light(self, base, co, n):
        """painted light: sun side warm, under sides cool and dark, a dark foot at the ground, lighter with height"""
        s = 0.5 + 0.5 * n.dot(SUN)
        f = 0.74 + 0.30 * s
        if n.z < -0.2:
            f -= 0.14 * -n.z
        g0, g1, gs = self.ground
        t = max(0.0, min(1.0, (co.z - g0) / (g1 - g0)))
        f *= gs + (1 - gs) * t * (2 - t)
        h0, h1, hs = self.height
        f *= 1 - hs + hs * max(0.0, min(1.0, (co.z - h0) / (h1 - h0)))
        f *= 1 + 0.05 * noise.noise(co * 0.7)
        cool = max(0.0, 0.80 - f)
        c = [base[0] * f, base[1] * f, base[2] * f]
        c[0] -= 0.10 * cool * base[0]
        c[2] += 0.16 * cool * base[2]
        return tuple(max(0.0, min(1.0, q)) for q in c)

    def quad(self, pts, uvs, col, out=None, smooth=False, normals=None):
        """Add one polygon. col: rgb or fn(co, n) -> rgb (before the painted light). out: direction the face must
        point to (the winding is flipped if needed)."""
        pts = [Vector(p) if not isinstance(p, bmesh.types.BMVert) else p for p in pts]
        co = [p.co if isinstance(p, bmesh.types.BMVert) else p for p in pts]
        n = Vector((0, 0, 0))
        for i in range(len(co)):
            n += co[i].cross(co[(i + 1) % len(co)])
        if n.length < 1e-9:
            return None
        n.normalize()
        uvs = list(uvs)
        nl = list(normals) if normals else None
        if out is not None and n.dot(Vector(out)) < 0:
            pts.reverse(); uvs.reverse(); n = -n
            if nl:
                nl.reverse()
        vs = [p if isinstance(p, bmesh.types.BMVert) else self.bm.verts.new(p) for p in pts]
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return None
        f.smooth = smooth
        for i, (lp, uv) in enumerate(zip(f.loops, uvs)):
            lp[self.uvl].uv = uv
            nn = nl[i] if nl else n
            b = col(lp.vert.co, nn) if callable(col) else col          # base colour; done() adds the painted light
            lp[self.cl] = (b[0], b[1], b[2], 0.0 if self.soft else 1.0)
        return f

    @staticmethod
    def uv(tile, u, v, pad=2.0):
        x0, y0, x1, y1 = TILES[tile]
        x0, y0, x1, y1 = x0 + pad, y0 + pad, x1 - pad, y1 - pad
        return ((x0 + (x1 - x0) * u) / AT, (y0 + (y1 - y0) * v) / AT)

    # -- primitives
    def beam(self, p0, p1, w, t, col, up=UP, segs=1, bow=0.0, taper=1.0, jit=0.03, tile=None, ends=OAK_LT,
             skip=(), end_tile="end", end_jit=0.0):
        """Plank or squared timber from p0 to p1: w = width (sideways), t = thickness (along up). The wood grain runs
        along the length. bow: mid-point offset along up. skip: any of 'start end top bottom left right'."""
        rng = self.rng
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0)
        ln = d.length
        d.normalize()
        up = Vector(up)
        up = (up - d * up.dot(d)).normalized()
        sd = d.cross(up)
        wood = tile or "wood%d" % rng.randrange(4)
        span = min(1.0, ln / max(w, 0.2) * 64 / 1024 * 1.15)
        u0 = rng.uniform(0, 1 - span)
        rows = []
        for i in range(segs + 1):
            f = i / segs
            k = 1 + (taper - 1) * f
            c = p0 + d * ln * f + up * bow * 4 * f * (1 - f)
            r = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            ej = end_jit if i in (0, segs) else 0.0
            rows.append([c + sd * a * w / 2 * k + up * b * t / 2 * k + jitter(rng, jit)
                         + d * rng.uniform(-ej, ej) for a, b in r])
        outs = [(-up, "bottom"), (sd, "right"), (up, "top"), (-sd, "left")]
        for i in range(segs):
            ua, ub = u0 + span * i / segs, u0 + span * (i + 1) / segs
            for k in range(4):
                o, nm = outs[k]
                if nm in skip:
                    continue
                a, b = rows[i], rows[i + 1]
                k2 = (k + 1) % 4
                self.quad([a[k], a[k2], b[k2], b[k]],
                          [self.uv(wood, ua, 0), self.uv(wood, ua, 1), self.uv(wood, ub, 1), self.uv(wood, ub, 0)],
                          col, out=o)
        q = [(0, 0), (1, 0), (1, 1), (0, 1)]
        for row, o, nm in ((rows[0], -d, "start"), (rows[-1], d, "end")):
            if nm not in skip:
                self.quad(row, [self.uv(end_tile, 0.12 + 0.76 * a, 0.12 + 0.76 * b) for a, b in q], ends, out=o)
        return rows

    def block(self, c, size, col, rot=None, bev=0.12, jit=0.06, tile=None, bottom=False, top_col=None, mode=2,
              skip=()):
        """Hand-cut stone: a box with jittered corners. mode 0 plain, 1 bevelled top edges, 2 all edges but the bottom
        ones. top_col paints the top (moss). skip: side names '+x -x +y -y'."""
        rng = self.rng
        R = rot or Matrix.Identity(3)
        c = Vector(c)
        h = Vector(size) / 2
        tile = tile or "block%d" % rng.randrange(2)
        J = {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    J[(sx, sy, sz)] = jitter(rng, jit)

        def P(s, inset):
            """corner s pulled in by bev on the axes in `inset`"""
            v = Vector([s[i] * (h[i] - (bev if i in inset else 0)) for i in range(3)])
            return c + R @ (v + J[s])
        lite = lambda b: L.mix(b, (1, 1, 1), 0.10)                                      # noqa: E731
        tc = top_col or col
        q4 = [(0, 0), (1, 0), (1, 1), (0, 1)]
        cyc = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        nz = R @ Vector((0, 0, 1))
        # top
        self.quad([P((a, b, 1), (0, 1) if mode else ()) for a, b in cyc], [self.uv(tile, u, v) for u, v in q4], tc, nz)
        if bottom:
            self.quad([P((a, b, -1), ()) for a, b in cyc], [self.uv(tile, u, v) for u, v in q4], col, -nz)
        for ax, sg, nm in ((0, 1, "+x"), (0, -1, "-x"), (1, 1, "+y"), (1, -1, "-y")):
            if nm in skip:
                continue
            o = 1 - ax
            n = R @ Vector([sg if i == ax else 0 for i in range(3)])

            def S(b, z, ins):
                s = [0, 0, z]
                s[ax], s[o] = sg, b
                return P(tuple(s), ins)
            side_in = (o,) if mode == 2 else ()
            top_in = side_in + ((2,) if mode else ())
            pts = [S(-1, -1, side_in), S(1, -1, side_in), S(1, 1, top_in), S(-1, 1, top_in)]
            asp = min(1.0, size[2] / max(size[o], 0.1))
            v0 = rng.uniform(0, 1 - asp) if asp < 0.6 else 0
            vh = asp if asp < 0.6 else 1
            self.quad(pts, [self.uv(tile, u, v0 + v * vh) for u, v in q4], col, n)
            if mode:                                                                    # bevel along the top edge
                self.quad([S(-1, 1, top_in), S(1, 1, top_in), S(1, 1, (0, 1)), S(-1, 1, (0, 1))],
                          [self.uv(tile, u, 0.90 + 0.1 * v) for u, v in q4], lite(tc if top_col else col), n + nz)
        if mode == 2:
            for a, b in cyc:
                n = R @ Vector((a, b, 0))
                nmx, nmy = ("+x" if a > 0 else "-x"), ("+y" if b > 0 else "-y")
                if nmx in skip and nmy in skip:
                    continue
                self.quad([P((a, b, -1), (1,)), P((a, b, -1), (0,)), P((a, b, 1), (0, 2)), P((a, b, 1), (1, 2))],
                          [self.uv(tile, 0.9 + 0.1 * u, v) for u, v in q4], lite(col), n)
                self.quad([P((a, b, 1), (0, 2)), P((a, b, 1), (1, 2)), P((a, b, 1), (0, 1))],
                          [self.uv(tile, 0.9, 0.9), self.uv(tile, 1, 0.9), self.uv(tile, 1, 1)], lite(col), n + nz)

    def tube(self, pts, radii, sides, col, tile="bark", around=None, squash=1.0, cap0=None, cap1=None, rng_r=0.0,
             up=UP, smooth=True, v_len=None, cap_tile="end", tip=0.0):
        """Round timber / branch / stem along a path. cap0 / cap1: a colour closes that end with an end-grain face,
        None leaves it open, 'point' pulls it to a tip of length `tip`."""
        rng = self.rng
        pts = [Vector(p) for p in pts]
        fr = L.frames_along(pts, Vector(up))
        seg = [0.0]
        for a, b in zip(pts, pts[1:]):
            seg.append(seg[-1] + (b - a).length)
        tot = seg[-1]
        ar = around or max(0.12, min(1.0, 2 * math.pi * max(radii) / 16.0))
        vl = v_len or max(6.0, tot)
        u0 = rng.uniform(0, 1 - ar) if ar < 1 else 0.0
        off = [1 + rng.uniform(-rng_r, rng_r) for _ in range(sides)]
        rings, norms = [], []
        for i, (T, N, B) in enumerate(fr):
            ring, nr = [], []
            for k in range(sides):
                a = 2 * math.pi * k / sides
                o = N * math.cos(a) * squash + B * math.sin(a)
                ring.append(self.bm.verts.new(pts[i] + o * radii[i] * off[k]))
                nr.append(o.normalized())
            rings.append(ring)
            norms.append(nr)
        for i in range(len(pts) - 1):
            for k in range(sides):
                k2 = (k + 1) % sides
                ua, ub = u0 + ar * k / sides, u0 + ar * (k + 1) / sides
                va, vb = seg[i] / vl, seg[i + 1] / vl
                self.quad([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]],
                          [self.uv(tile, ua, va), self.uv(tile, ub, va), self.uv(tile, ub, vb), self.uv(tile, ua, vb)],
                          col, out=norms[i][k] + norms[i][k2], smooth=smooth,
                          normals=[norms[i][k], norms[i][k2], norms[i + 1][k2], norms[i + 1][k]] if smooth else None)
        for ring, cap, T, i in ((rings[0], cap0, -fr[0][0], 0), (rings[-1], cap1, fr[-1][0], -1)):
            if cap is None:
                continue
            if cap == "point":
                tv = self.bm.verts.new(pts[i] + T * tip)
                for k in range(sides):
                    k2 = (k + 1) % sides
                    self.quad([ring[k], ring[k2], tv], [self.uv(tile, u0, 0), self.uv(tile, u0 + ar / sides, 0),
                                                        self.uv(tile, u0, 0.1)], col, out=norms[i][k] + norms[i][k2],
                              smooth=smooth)
                continue
            cp = [v.co.copy() for v in ring]
            self.quad(cp, [self.uv(cap_tile, 0.5 + 0.46 * math.cos(2 * math.pi * k / sides),
                                   0.5 + 0.46 * math.sin(2 * math.pi * k / sides)) for k in range(sides)], cap, out=T)
        return rings

    def lathe(self, prof, sides, col, tile="plain", centre=(0, 0, 0), R=None, smooth=True, inward=False, around=1,
              v_fn=None, phase=0.0, wob=0.0):
        """Revolve (r, z) pairs, bottom to top. col: rgb, fn, or a list with one entry per band. r = 0 makes a pole."""
        rng = self.rng
        R = R or Matrix.Identity(3)
        c0 = Vector(centre)
        w = [1 + rng.uniform(-wob, wob) for _ in range(sides)]
        rows, nrm = [], []
        for j, (r, z) in enumerate(prof):
            a, b = prof[max(j - 1, 0)], prof[min(j + 1, len(prof) - 1)]
            tr, tz = b[0] - a[0], b[1] - a[1]
            row, nr = [], []
            for k in range(sides if r > 1e-6 else 1):
                t = phase + 2 * math.pi * k / sides
                cs, sn = math.cos(t), math.sin(t)
                row.append(self.bm.verts.new(c0 + R @ Vector((r * w[k] * cs, r * w[k] * sn, z))))
                n = Vector((tz * cs, tz * sn, -tr))
                if r <= 1e-6:
                    n = Vector((0, 0, -tr))
                n = R @ (n.normalized() if n.length > 1e-6 else Vector((cs, sn, 0)))
                nr.append(-n if inward else n)
            rows.append(row)
            nrm.append(nr)
        nb = len(prof) - 1
        for j in range(nb):
            cc = col[j] if isinstance(col, list) else col
            tl = tile[j] if isinstance(tile, list) else tile
            va, vb = v_fn(j) if v_fn else (j / nb, (j + 1) / nb)
            for k in range(sides):
                k2 = (k + 1) % sides
                A, B_ = rows[j], rows[j + 1]
                na, nb_ = nrm[j], nrm[j + 1]
                ua, ub = (k * around / sides) % 1.0, 0
                ub = ua + around / sides
                if ub > 1.0 + 1e-6:
                    ua, ub = ua - 1.0 + 1e-6, ub - 1.0
                    ua = max(0.0, ua)
                g = lambda X, i: X[i] if len(X) > 1 else X[0]                                # noqa: E731
                pts = [g(A, k)] + ([g(A, k2)] if len(A) > 1 else []) + ([g(B_, k2)] if len(B_) > 1 else []) + [g(B_, k)]
                ns = [g(na, k)] + ([g(na, k2)] if len(A) > 1 else []) + ([g(nb_, k2)] if len(B_) > 1 else []) + [g(nb_, k)]
                uv = [self.uv(tl, ua, va)] + ([self.uv(tl, ub, va)] if len(A) > 1 else []) + \
                    ([self.uv(tl, ub, vb)] if len(B_) > 1 else []) + [self.uv(tl, ua, vb)]
                o = sum(ns, Vector((0, 0, 0)))
                self.quad(pts, uv, cc, out=o, smooth=smooth, normals=ns if smooth else None)
        return rows

    def disc(self, c, r, n, col, tile="plain", R=None, out=UP, dome=0.0, wob=0.0, rx=None, smooth=True, uvs=0.5):
        """Fan disc; dome lifts the centre."""
        rng = self.rng
        R = R or Matrix.Identity(3)
        c = Vector(c)
        cen = self.bm.verts.new(c + R @ Vector((0, 0, dome)))
        ring = []
        for k in range(n):
            t = 2 * math.pi * k / n
            q = r * (1 + rng.uniform(-wob, wob))
            ring.append(self.bm.verts.new(c + R @ Vector((q * math.cos(t) * (rx or 1), q * math.sin(t), 0))))
        uv = [self.uv(tile, 0.5 + uvs * math.cos(2 * math.pi * k / n), 0.5 + uvs * math.sin(2 * math.pi * k / n))
              for k in range(n)]
        for k in range(n):
            k2 = (k + 1) % n
            self.quad([cen, ring[k], ring[k2]], [self.uv(tile, 0.5, 0.5), uv[k], uv[k2]], col, out=out, smooth=smooth)
        return ring

    def hull(self, c, size, n=14, col=STONE, tile=None, moss=None, moss_z=0.62, flat_top=0.0, flat_bot=0.35, R=None,
             boxy=1.0, squeeze=0.12, cut_ground=None, tint=0.05):
        """Faceted boulder in the kit's hull style. size = half extents. moss: colour painted on up facets."""
        rng = self.rng
        tb = bmesh.new()
        K.hull_stone(tb, (0, 0, 0), size, rng, n=n, flat_top=flat_top, flat_bot=flat_bot, boxy=boxy, squeeze=squeeze)
        c = Vector(c)
        tile = tile or "rock%d" % rng.randrange(2)
        for f in tb.faces:
            f.normal_update()
            nn = f.normal.copy()
            loc = [v.co.copy() for v in f.verts]
            ax = max(range(3), key=lambda i: abs(nn[i]))
            uv = []
            for p in loc:
                q = [p[i] / size[i] * 0.42 + 0.5 for i in range(3)]
                a, b = (q[0], q[1]) if ax == 2 else (q[1], q[2]) if ax == 0 else (q[0], q[2])
                uv.append(self.uv(tile, max(0, min(1, a)), max(0, min(1, b))))
            w = [c + (R @ p if R else p) for p in loc]
            wn = R @ nn if R else nn
            if cut_ground is not None:
                if all(p.z < cut_ground for p in w):
                    continue
            base = L.shade(col, 1 + rng.uniform(-tint, tint))
            if moss and wn.z > moss_z:
                base = L.shade(moss, 1 + rng.uniform(-0.06, 0.06))
                uv = [self.uv("moss", (u * AT - TILES[tile][0]) / 256, (v * AT - TILES[tile][1]) / 256) for u, v in uv]
            self.quad(w, uv, base, out=wn)
        tb.free()

    def tuft(self, c, n=5, h=1.0, spread=0.35, col=TURF, w=0.16, lean=0.35):
        """Grass tuft from solid three-sided blades (visible from every side without DoubleSided): 3 tris a blade."""
        rng = self.rng
        c = Vector(c)
        self.soft = True
        for i in range(n):
            a = 2 * math.pi * (i + rng.uniform(-0.3, 0.3)) / n
            d = Vector((math.cos(a), math.sin(a), 0))
            b = c + d * spread * rng.uniform(0.3, 1.0)
            hh = h * rng.uniform(0.65, 1.1)
            tip = b + d * lean * hh + Vector((0, 0, hh))
            s = Vector((-d.y, d.x, 0))
            tri = [b + s * w, b - s * w * 0.9 + d * w * 0.3, b - d * w * 0.7]
            cb, ct = L.shade(col, 0.80), L.mix(L.shade(col, 1.1), TURF_LT, 0.75)
            fn = lambda co, nn, z0=b.z, hh=hh, cb=cb, ct=ct: L.mix(cb, ct, (co.z - z0) / hh)     # noqa: E731
            for k in range(3):
                p, q = tri[k], tri[(k + 1) % 3]
                m = (p + q) / 2 - b
                self.quad([p, q, tip], [self.uv("plain", 0.2, 0.2), self.uv("plain", 0.4, 0.2), self.uv("plain", 0.3, 0.8)],
                          fn, out=m + Vector((0, 0, 0.05)))
        self.soft = False

    def mushroom(self, base, h, r, cap=C(226, 104, 72), tilt=(0, 0), n=7, stem=C(244, 228, 200), dots=True, squat=0.62):
        """Chunky toadstool: a fat stem, a domed cap with a pale rim under it. About 9 n tris."""
        R = rotm(tilt[0], tilt[1], self.rng.uniform(0, 360))
        rs = r * 0.36
        ch = r * squat
        self.lathe([(rs * 1.25, -0.12), (rs * 0.85, h * 0.55), (rs * 0.95, h)], n - 1 if n > 6 else n, stem,
                   centre=base, R=R)
        under = L.mix(cap, stem, 0.75)
        lt = L.mix(cap, C(255, 220, 150), 0.32)
        self.lathe([(rs * 0.9, h - 0.02), (r, h - ch * 0.16)], n, under, centre=base, R=R)
        self.lathe([(r, h - ch * 0.16), (r * 0.80, h + ch * 0.52), (0, h + ch * 0.92)], n, [L.shade(cap, 0.94), lt],
                   centre=base, R=R, tile="plain")
        if dots:
            for a, f in ((0.4, 0.62), (2.3, 0.70), (4.4, 0.58)):
                rr = r * f
                z = h + ch * (0.52 if f > 0.75 else 0.60 + (0.8 - f) * 0.45)
                p = Vector((math.cos(a) * rr, math.sin(a) * rr, z))
                nn = Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.83)).normalized()
                Q = R @ nn.to_track_quat("Z", "Y").to_matrix()
                self.disc(Vector(base) + R @ (p + nn * 0.02), r * 0.17, 5, C(255, 244, 222), R=Q, out=R @ nn,
                          smooth=False, dome=0.04 * r)

    def flower(self, base, h, r, petal, eye=C(250, 206, 84), n=6, R=None):
        """Small flower: a stem, n separate pointed petals round a raised eye, a green cup behind (2 n + 15 tris)."""
        rng = self.rng
        base = Vector(base)
        self.soft = True
        self.tube([base - Vector((0, 0, 0.1)), base + Vector((0.05, 0, h))], [0.055, 0.04], 3, L.shade(TURF, 0.85), tile="plain", smooth=False)
        R = R or rotm(rng.uniform(15, 40), rng.uniform(-20, 20), rng.uniform(0, 60))
        c = base + Vector((0.05, 0, h))
        up = R @ UP
        for k in range(n):
            t = 2 * math.pi * k / n
            d, s = R @ Vector((math.cos(t), math.sin(t), 0)), R @ Vector((-math.sin(t), math.cos(t), 0))
            q = r * rng.uniform(0.92, 1.1)
            self.quad([c + d * r * 0.15, c + d * q * 0.62 - s * r * 0.33 + up * r * 0.12, c + d * q + up * r * 0.16, c + d * q * 0.62 + s * r * 0.33 + up * r * 0.12],
                      [self.uv("petal", 0.5, 0), self.uv("petal", 0.1, 0.6), self.uv("petal", 0.5, 1), self.uv("petal", 0.9, 0.6)],
                      L.shade(petal, 1.0 if k % 2 else 0.92), out=up)
        self.disc(c + up * r * 0.06, r * 0.30, 5, eye, R=R, out=up, dome=r * 0.14, smooth=False)
        self.disc(c + up * r * 0.02, r * 0.72, 4, L.shade(TURF, 0.9), R=R, out=-up, dome=-r * 0.12, smooth=False)
        self.soft = False

    def done(self, name):
        self.bm.normal_update()
        for f in self.bm.faces:
            for lp in f.loops:
                c = lp[self.cl]
                n = lp.vert.normal if f.smooth else f.normal
                if c[3] < 0.5:
                    lp[self.cl] = (min(1.0, c[0]), min(1.0, c[1]), min(1.0, c[2]), 1.0)
                    continue
                lp[self.cl] = (*self.light((c[0], c[1], c[2]), lp.vert.co, n), 1.0)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
        slivers = [f for f in self.bm.faces if f.calc_area() < 2e-5]           # zero-area leftovers of clipped hulls
        if slivers:
            bmesh.ops.delete(self.bm, geom=slivers, context="FACES")
        ob = K.new_obj(name, self.bm)
        K.colour_attr(ob)
        return ob


# ------------------------------------------------------------------------------------------------ hollow shells

def shell(m, N, outer, inner, hole, col_out, col_in, col_jamb, tile_out="bark", tile_in="bark", uv_around=1.0,
          smooth=True, ribs=None):
    """Hollow body of revolution. outer / inner: rows (bottom to top) of N points; both have the same shape. hole: set
    of (row, k) cells left open on both skins; the cut edge is closed with jamb faces. The top rims are joined."""
    bmv = m.bm.verts.new
    O = [[bmv(p) for p in row] for row in outer]
    I = [[bmv(p) for p in row] for row in inner]
    nr = len(outer)
    ax = [sum((Vector(p) for p in row), Vector((0, 0, 0))) / N for row in outer]

    def uvq(tile, j, k):
        if ribs:                                                 # ribs = columns per rib: the tile spans one rib
            a = (k % ribs) / ribs
            ua, ub = a, a + 1.0 / ribs
        else:
            ua, ub = k / N * uv_around, (k + 1) / N * uv_around
        va, vb = j / (nr - 1), (j + 1) / (nr - 1)
        return [m.uv(tile, ua, va), m.uv(tile, ub, va), m.uv(tile, ub, vb), m.uv(tile, ua, vb)]
    for skin, G, cc, tl in ((1, O, col_out, tile_out), (-1, I, col_in, tile_in)):
        for j in range(nr - 1):
            for k in range(N):
                if (j, k) in hole:
                    continue
                k2 = (k + 1) % N
                q = [G[j][k], G[j][k2], G[j + 1][k2], G[j + 1][k]]
                cen = sum((v.co for v in q), Vector((0, 0, 0))) / 4
                o = (cen - (ax[j] + ax[j + 1]) / 2) * skin
                m.quad(q, uvq(tl, j, k), cc, out=o, smooth=smooth)
    qq = [(0, 0), (1, 0), (1, 1), (0, 1)]
    for (j, k) in hole:                                          # jambs between a hole cell and its solid neighbours
        k2 = (k + 1) % N
        cen = sum((O[a][b].co for a, b in ((j, k), (j, k2), (j + 1, k2), (j + 1, k))), Vector((0, 0, 0))) / 4
        for (nj, nk), (a, b) in (((j, (k - 1) % N), ((j, k), (j + 1, k))), ((j, k2), ((j, k2), (j + 1, k2))),
                                 ((j + 1, k), ((j + 1, k), (j + 1, k2)))):
            if (nj, nk) in hole or nj >= nr - 1:
                continue
            pts = [O[a[0]][a[1]].co.copy(), O[b[0]][b[1]].co.copy(), I[b[0]][b[1]].co.copy(), I[a[0]][a[1]].co.copy()]
            mid = sum(pts, Vector((0, 0, 0))) / 4
            m.quad(pts, [m.uv("wood1", 0.1 + 0.2 * a_, b_) for a_, b_ in qq], col_jamb, out=cen - mid)
    return O, I


def rim(m, O, I, col, tile="end"):
    N = len(O)
    for k in range(N):
        k2 = (k + 1) % N
        a = 2 * math.pi * k / N
        b = 2 * math.pi * (k + 1) / N
        f = lambda r, t: m.uv(tile, 0.5 + r * math.cos(t), 0.5 + r * math.sin(t))                # noqa: E731
        m.quad([O[k].co.copy(), O[k2].co.copy(), I[k2].co.copy(), I[k].co.copy()], [f(0.46, a), f(0.46, b), f(0.3, b), f(0.3, a)], col,
               out=(0, 0, 1))
