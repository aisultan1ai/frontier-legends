"""Meadow chunk 2 props v3 (session G, 2026-12-24): well, spring, chest, signpost, standing stones, stump, log, cart,
walls, beehive, Lace Falls, then willow, lily pads, pumpkin, sunflowers.

    blender --background --factory-startup --python tools/blender/meadow_v3_props.py -- <outdir> <renderdir> <mode> [names]
mode: any of  export  render  sheet  joined with '+', for example export+render. No names = all models.
  export  one GLB per model + manifest.json + tex/ in <outdir>
  render  three-quarter picture per model in <renderdir>, made from the exported GLB read back in
  sheet   line-up of all exported GLBs with a 5.2-stud figure

A builder returns [(part, object, material key, options)]; options: collide, double (DoubleSided), note.
Axes, front (-Y) and pivot: see meadow_v3_lib.py. Owner rules: no cross, plus or X (cart wheels have 7 spokes, sign
boards each sit on one side of the post, wall joints are staggered), no crescents, spires or religious figures.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meadow_v3_lib as M3  # noqa: E402
from meadow_v3_lib import (BARK, BARK_DK, BARK_LT, BEAM, C, GOLD, GREYWOOD, HOLLOW, IRON, K, L, Mesh, OAK, OAK_DK,  # noqa: E402
                           OAK_LT, RUNE, STONE, STONE_COOL, STONE_DK, STONE_LT, STRAW, STRAW_DK, TURF, TURF_DK, TURF_LT,
                           UP, V, WATER, WATER_LT, rim, rotm, shell)

CORAL, AMBER, ROSE = C(224, 96, 70), C(240, 164, 74), C(236, 140, 170)
LAV, BLUE, CREAM = C(166, 134, 220), C(112, 142, 232), C(250, 244, 226)


def polar(r, a, z=0.0):
    return Vector((r * math.cos(a), r * math.sin(a), z))


def mossy(base, amount=0.0, freq=0.8, seed=0.0, nz=0.45, var=0.5):
    """base colour with moss on up faces (more with amount)"""
    def fn(co, n):
        k = n.z - nz + var * noise.noise(co * freq + Vector((seed, 0, 0))) + amount
        t = max(0.0, min(1.0, k * 3.0))
        return L.mix(base, L.mix(TURF, TURF_LT, 0.35), t)
    return fn


# ------------------------------------------------------------------------------------------------ wishing well

def arc_stone(m, a0, a1, r0, r1, z0, z1, col, bev=0.12, top=None, inner=False, bottom=False):
    """One stone of a round wall: a pillowed outer face; optionally top, inner and under faces."""
    rng = m.rng
    dr = rng.uniform(-0.07, 0.07)
    da = bev / r1
    tile = "block%d" % rng.randrange(2)
    q4 = [(0, 0), (1, 0), (1, 1), (0, 1)]
    e = [polar(r1 - bev, a0, z0), polar(r1 - bev, a1, z0), polar(r1 - bev, a1, z1), polar(r1 - bev, a0, z1)]
    j = lambda: rng.uniform(-0.03, 0.03)                                                        # noqa: E731
    f = [polar(r1 + dr + j(), a0 + da, z0 + bev), polar(r1 + dr + j(), a1 - da, z0 + bev),
         polar(r1 + dr + j(), a1 - da, z1 - bev), polar(r1 + dr + j(), a0 + da, z1 - bev)]
    o = polar(1, (a0 + a1) / 2)
    m.quad(f, [m.uv(tile, 0.06 + 0.88 * u, 0.06 + 0.88 * v) for u, v in q4], col, out=o)
    uo = [m.uv(tile, u, v) for u, v in q4]
    ui = [m.uv(tile, 0.06 + 0.88 * u, 0.06 + 0.88 * v) for u, v in q4]
    for k in range(4):
        k2 = (k + 1) % 4
        cc = L.mix(col, (1, 1, 1), 0.12) if k == 2 else L.shade(col, 0.90)
        m.quad([e[k], e[k2], f[k2], f[k]], [uo[k], uo[k2], ui[k2], ui[k]], cc if not (k == 2 and top) else top, out=o)
    if top is not None:
        zt = z1
        g = [polar(r0, a0, zt), polar(r0, a1, zt), e[2], e[3]]
        m.quad(g, [m.uv(tile, u, v) for u, v in q4], top, out=UP)
    if inner:
        m.quad([polar(r0, a0, z0), polar(r0, a1, z0), polar(r0, a1, z1), polar(r0, a0, z1)],
               [m.uv(tile, u, v) for u, v in q4], L.shade(col, 0.8), out=-o)
    if bottom:
        m.quad([polar(r0, a0, z0), polar(r0, a1, z0), e[1], e[0]], uo, L.shade(col, 0.7), out=-UP)


def roof_course(m, y0, z0, y1, z1, hx0, hx1, sag, col, thick=0.16):
    """One shingle course from the lower edge (y0, z0) to the upper (y1, z1), two halves with a sagging middle."""
    X = [-1, 0, 1]
    nrm = Vector((0, -(z1 - z0), (y1 - y0))) if y0 < 0 else Vector((0, z1 - z0, -(y1 - y0)))
    nrm.normalize()
    lo = [Vector((x * hx0, y0, z0 - (sag if x == 0 else 0))) for x in X]
    hi = [Vector((x * hx1, y1, z1 - (sag if x == 0 else 0))) for x in X]
    for i in range(2):
        a, b = (0, 0.5) if i == 0 else (0.5, 1.0)
        m.quad([lo[i], lo[i + 1], hi[i + 1], hi[i]],
               [m.uv("shingle", a, 0), m.uv("shingle", b, 0), m.uv("shingle", b, 1), m.uv("shingle", a, 1)], col, out=nrm)
        m.quad([lo[i], lo[i + 1], lo[i + 1] - nrm * thick, lo[i] - nrm * thick],
               [m.uv("wood1", a, 1), m.uv("wood1", b, 1), m.uv("wood1", b, 0.3), m.uv("wood1", a, 0.3)],
               L.shade(col, 0.72), out=Vector((0, math.copysign(1, y0), -0.6)))
    for i, s in ((0, -1), (2, 1)):
        m.quad([lo[i], hi[i], hi[i] - nrm * thick, lo[i] - nrm * thick],
               [m.uv("wood2", 0, 1), m.uv("wood2", 0.2, 1), m.uv("wood2", 0.2, 0.3), m.uv("wood2", 0, 0.3)],
               L.shade(col, 0.8), out=(s, 0, 0))


def wishing_well():
    m = Mesh(ground=(0, 1.4, 0.72), height=(0, 9, 0.06), seed=3)
    rng = m.rng
    tones = [STONE, STONE_LT, STONE_COOL, L.mix(STONE, STONE_LT, 0.5), L.mix(STONE, STONE_COOL, 0.6), STONE]
    for (n, r, z0, z1, off) in ((10, 3.72, -0.25, 1.35, 0.0), (10, 3.52, 1.35, 2.5, 0.5)):
        for k in range(n):
            a = 2 * math.pi * (k + off) / n
            arc_stone(m, a, a + 2 * math.pi / n, 2.6, r, z0, z1, tones[(k * 5 + int(off * 4)) % 6], bev=0.15,
                      top=STONE_DK if off == 0 else None)
    n = 9
    for k in range(n):                                          # rim slabs, a few with moss
        a = 2 * math.pi * (k + 0.2) / n
        z = 2.5
        moss = k in (1, 2, 6)
        arc_stone(m, a, a + 2 * math.pi / n, 2.45, 3.95, z, z + 0.62,
                  tones[(k * 2 + 1) % 6], bev=0.14, top=L.mix(TURF, TURF_LT, 0.3) if moss else STONE_LT, inner=True, bottom=True)
    m.lathe([(2.6, 0.2), (2.6, 2.6)], 10, L.shade(STONE_DK, 0.62), tile="rock0", inward=True, smooth=False)
    # posts stand on the rim, left and right; the winding log hangs between them and stops at their inner faces
    for s in (-1, 1):
        m.beam((s * 3.12, 0, 2.95), (s * 2.95, 0, 7.75), 0.62, 0.72, BEAM, up=(0, 1, 0), taper=0.86, jit=0.04,
               skip=("start", "end"))
    m.tube([(-2.85, 0, 5.9), (2.85, 0, 5.9)], [0.30, 0.30], 6, OAK, tile="wood2", around=1.0)
    m.tube([(0.1, 0, 5.75), (0.1, 0, 4.7)], [0.075, 0.075], 3, STRAW, tile="plain", smooth=False)
    m.tube([(-0.28, 0, 5.9), (0.42, 0, 5.9)], [0.40, 0.40], 6, STRAW, tile="coil", around=1.0)      # rope coil
    bk = (0.1, 0, 3.72)
    m.lathe([(0.50, 0), (0.66, 0.98)], 7, OAK, tile="wood0", centre=bk, smooth=False, around=0.5)
    m.lathe([(0.60, 0.42), (0.64, 0.66)], 7, IRON, tile="metal", centre=bk, smooth=False)
    m.disc((0.1, 0, 4.60), 0.62, 7, WATER, smooth=False)
    # roof: ridge along X, three shingle courses a side, a soft sag in the middle
    tile_c = [C(206, 112, 78), C(220, 128, 88), C(212, 118, 82)]
    ez, rz, ey = 6.55, 8.75, 3.15
    for s in (-1, 1):
        for i in range(3):
            f0, f1 = i / 3 - 0.02, (i + 1) / 3 + 0.07
            f1 = min(1.0, f1)
            lift = 0.10
            m_ = lambda f: (s * ey * (1 - f), ez + (rz - ez) * f)                       # noqa: E731
            (y0, z0), (y1, z1) = m_(max(f0, 0)), m_(f1)
            roof_course(m, y0, z0 + lift + 0.07, y1 if abs(y1) > 1e-6 else s * 0.001, z1 + lift - 0.05,
                        3.95 - 0.10 * i, 3.85 - 0.10 * i, 0.16, tile_c[i])
        m.quad([(-3.80, s * ey, ez - 0.16), (3.80, s * ey, ez - 0.16), (3.72, 0, rz - 0.17), (-3.72, 0, rz - 0.17)],
               [m.uv("wood3", u, v) for u, v in ((0, 0), (1, 0), (1, 1), (0, 1))], OAK_DK, out=(0, -s * 0.5, -1))
    m.tube([(-4.0, 0, 8.86), (0, 0, 8.70), (4.0, 0, 8.86)], [0.24, 0.24, 0.24], 5, C(168, 88, 66), tile="wood3", around=1.0,
           cap0=OAK_LT, cap1=OAK_LT)
    w = Mesh(ground=(-9, -8, 1), height=(0, 1, 0), seed=1)
    w.disc((0, 0, 1.55), 2.6, 10, lambda co, n: L.mix(WATER_LT, WATER, min(1, co.xy.length / 2.2)), smooth=True, uvs=0.45)
    return [("Body", m.done("Body"), "props", {"collide": True, "note": "Hull is enough: nobody walks under the roof"}), ("Water", w.done("Water"), "vc", {})]


# ------------------------------------------------------------------------------------------------ spring mound

def spring_mound():
    m = Mesh(ground=(0, 0.9, 0.90), height=(0, 2, 0.08), seed=8)
    rng = m.rng
    m.lathe([(3.55, -0.2), (3.05, 0.32), (2.3, 0.95)], 12, [L.mix(TURF, TURF_LT, 0.55), L.mix(TURF, TURF_LT, 0.35)], tile="moss", around=3, wob=0.05)
    n = 9
    sizes = [1.0, 0.72, 0.9, 0.66, 1.0, 0.78, 0.95, 0.68, 0.84]
    cols = [STONE, STONE_LT, STONE_COOL, STONE, L.mix(STONE, STONE_LT, 0.6), STONE_COOL, STONE, STONE_LT, STONE]
    for k in range(n):
        a = 2 * math.pi * (k + rng.uniform(-0.08, 0.08)) / n
        s = sizes[k]
        R = Matrix.Rotation(a + math.pi / 2 + rng.uniform(-0.15, 0.15), 3, "Z")
        m.hull(polar(2.68, a, 0.72 + 0.32 * (s - 0.6)), (0.98 * (0.75 + 0.3 * s), 0.78, 0.98 * s), n=13, col=cols[k], R=R, flat_bot=0.2, flat_top=0.22, boxy=0.78,
               moss=L.mix(TURF, TURF_LT, 0.3) if k in (0, 3, 6) else None, moss_z=0.7, cut_ground=0.1)
    for a in (0.6, 2.7, 4.35):
        m.tuft(polar(3.15, a, 0.05), n=4, h=0.95, spread=0.25, w=0.13)
    m.flower(polar(3.2, 5.35, 0.0), 0.8, 0.26, BLUE)
    m.flower(polar(3.3, 5.6, 0.0), 0.55, 0.22, BLUE)
    w = Mesh(ground=(-9, -8, 1), height=(0, 1, 0), seed=2)

    def wc(co, nn):                                             # bright bubbling heart, deeper ring, pale edge
        r = co.xy.length
        return L.mix(C(214, 246, 250), WATER, min(1, r / 1.4)) if r < 1.5 else L.mix(WATER, WATER_LT, min(1, (r - 1.5) / 0.7))
    w.lathe([(2.4, 0.98), (1.45, 1.06), (0.75, 1.22), (0, 1.34)], 10, wc, tile="plain")
    for x, y, r in ((0.35, -0.3, 0.30), (-0.45, 0.1, 0.22), (0.05, 0.55, 0.17), (-0.95, -0.75, 0.15), (1.1, 0.5, 0.14)):
        z = 1.34 - 0.24 * math.hypot(x, y)
        w.lathe([(r, z - 0.05), (r * 0.78, z + r * 0.50), (0, z + r * 0.78)], 6, [C(150, 216, 234), C(208, 242, 248)], tile="plain", centre=(x, y, 0))
    return [("Stones", m.done("Stones"), "props", {"collide": True}), ("Water", w.done("Water"), "vc", {})]


# ------------------------------------------------------------------------------------------------ world chest

def world_chest():
    WX, DY, SEAM, TOP = 1.36, 0.90, 1.35, 2.5
    wood, wood2 = C(188, 122, 78), C(204, 138, 88)
    lining = C(150, 52, 66)
    m = Mesh(ground=(0, 0.6, 0.80), height=(0, 2.5, 0.06), seed=5)
    q4 = [(0, 0), (1, 0), (1, 1), (0, 1)]
    zs = [0.10, 0.74, SEAM]
    inset = lambda z: 0.07 * (1 - z / SEAM)                                                     # noqa: E731
    for i in range(2):                                          # two broad planks on every side
        z0, z1 = zs[i], zs[i + 1]
        a, b = inset(z0), inset(z1)
        cc = (wood, wood2)[i]
        for ax, s in ((1, -1), (1, 1), (0, -1), (0, 1)):
            hx0, hy0, hx1, hy1 = WX - a, DY - a, WX - b, DY - b
            if ax == 1:
                pts = [(-hx0, s * hy0, z0), (hx0, s * hy0, z0), (hx1, s * hy1, z1), (-hx1, s * hy1, z1)]
                span = 0.30
            else:
                pts = [(s * hx0, -hy0, z0), (s * hx0, hy0, z0), (s * hx1, hy1, z1), (s * hx1, -hy1, z1)]
                span = 0.20
            u0 = m.rng.uniform(0, 0.6)
            tl = "wood%d" % m.rng.randrange(4)
            m.quad(pts, [m.uv(tl, u0 + span * u, v) for u, v in q4], cc, out=(s, 0, 0) if ax == 0 else (0, s, 0))
    ix, iy, iz = WX - 0.16, DY - 0.16, 0.42                      # cloth-lined inside
    for ax, s in ((1, -1), (1, 1), (0, -1), (0, 1)):
        pts = ([(-ix, s * iy, iz), (ix, s * iy, iz), (ix, s * iy, SEAM), (-ix, s * iy, SEAM)] if ax else
               [(s * ix, -iy, iz), (s * ix, iy, iz), (s * ix, iy, SEAM), (s * ix, -iy, SEAM)])
        m.quad(pts, [m.uv("cloth", u, v) for u, v in q4], lambda co, n: L.shade(lining, 0.62 + 0.38 * (co.z - iz) / (SEAM - iz)),
               out=(0, -s, 0) if ax else (-s, 0, 0))
    m.quad([(-ix, -iy, iz), (ix, -iy, iz), (ix, iy, iz), (-ix, iy, iz)], [m.uv("cloth", u, v) for u, v in q4],
           L.shade(lining, 0.74), out=UP)
    g = GOLD
    # gold rim round the mouth (top face shows when open) and corner posts with feet
    r_out, zr = 0.07, SEAM - 0.24
    for s in (-1, 1):
        m.beam((-WX - r_out, s * (DY - 0.05), SEAM - 0.12), (WX + r_out, s * (DY - 0.05), SEAM - 0.12), 0.26, 0.24, g,
               tile="gold", end_tile="gold", ends=g, jit=0.0, skip=("bottom",))
        m.beam((s * (WX - 0.05), -DY + 0.08, SEAM - 0.12), (s * (WX - 0.05), DY - 0.08, SEAM - 0.12), 0.26, 0.24, g, tile="gold",
               jit=0.0, skip=("start", "end", "bottom"))
        for t in (-1, 1):
            m.block((s * (WX - 0.13), t * (DY - 0.13), zr / 2), (0.40, 0.40, zr + 0.02), g, tile="gold", mode=0, jit=0.0,
                    skip=("+y" if t < 0 else "-y", "+x" if s < 0 else "-x"))
            m.block((s * (WX - 0.10), t * (DY - 0.08), 0.17), (0.56, 0.52, 0.34), L.shade(g, 0.95), tile="gold", mode=1, bev=0.10,
                    jit=0.0)
    # lock: a round plate, the upper half belongs to the lid
    def plate(mm, up_half, z, y, r=0.36, n=6):
        a = [math.pi * k / n + (0 if up_half else math.pi) for k in range(n + 1)]
        rim_ = [Vector((math.cos(t) * r, y, z + math.sin(t) * r * 1.05)) for t in a]
        fr = [p + Vector((-p.x * 0.18, -0.11, (z - p.z) * 0.18)) for p in rim_]
        c0 = Vector((0, y - 0.11, z))
        for k in range(n):
            mm.quad([c0, fr[k], fr[k + 1]], [mm.uv("gold", 0.5, 0.5), mm.uv("gold", 0.3, 0.6), mm.uv("gold", 0.6, 0.7)],
                    L.mix(g, CREAM, 0.25), out=(0, -1, 0))
            mm.quad([rim_[k], rim_[k + 1], fr[k + 1], fr[k]], [mm.uv("gold", u, v) for u, v in q4], g,
                    out=Vector((rim_[k].x + rim_[k + 1].x, -0.4, rim_[k].z + rim_[k + 1].z - 2 * z)))
    plate(m, False, SEAM, -DY - 0.06)
    m.disc((0, -DY - 0.185, SEAM - 0.13), 0.085, 5, HOLLOW, R=rotm(90, 0, 18), out=(0, -1, 0), smooth=False)
    body = m.done("Body")

    # lid: hollow barrel top; local bounding box: bottom edge = seam, back edge = hinge line (+Y)
    l_ = Mesh(ground=(-9, -8, 1), height=(SEAM, TOP, 0.10), seed=6)
    N = 6
    H = TOP - SEAM - 0.07

    def arch(d, h, x):
        return [Vector((x, -math.cos(math.pi * k / N) * d, SEAM + math.sin(math.pi * k / N) ** 0.85 * h)) for k in range(N + 1)]
    A0, A1 = arch(DY, H, -WX), arch(DY, H, WX)
    B0, B1 = arch(DY - 0.16, H - 0.16, -WX + 0.16), arch(DY - 0.16, H - 0.16, WX - 0.16)
    mid = Vector((0, 0, SEAM))
    for k in range(N):
        tl = "wood%d" % (k % 4)
        pts = [A0[k], A1[k], A1[k + 1], A0[k + 1]]
        o = (A0[k] + A1[k + 1]) / 2 - mid
        l_.quad(pts, [l_.uv(tl, 0.1 + 0.3 * u, v) for u, v in q4], (wood, wood2)[k % 2], out=Vector((0, o.y, o.z)))
        pts = [B0[k], B1[k], B1[k + 1], B0[k + 1]]
        l_.quad(pts, [l_.uv("cloth", u, (k + v) / N) for u, v in q4], L.shade(lining, 0.72), out=Vector((0, -o.y, -o.z)))
    for X, Y, s in ((A0, B0, -1), (A1, B1, 1)):
        for k in range(N):                                       # end walls, plank rows by the tile
            f = lambda p: l_.uv("wood2", 0.1 + 0.1 * (p.y + 1), (p.z - SEAM) / 1.2)                  # noqa: E731
            c0 = Vector((X[0].x, 0, SEAM))
            l_.quad([c0, X[k], X[k + 1]], [f(c0), f(X[k]), f(X[k + 1])], wood, out=(s, 0, 0))
            c1 = Vector((Y[0].x, 0, SEAM))
            l_.quad([c1, Y[k], Y[k + 1]], [l_.uv("cloth", 0.5, 0), l_.uv("cloth", 0.2, 0.7), l_.uv("cloth", 0.7, 0.7)],
                    L.shade(lining, 0.66), out=(-s, 0, 0))
    for s in (-1, 1):                                           # rim that rests on the body
        l_.quad([(-WX, s * DY, SEAM), (WX, s * DY, SEAM), (WX - 0.16, s * (DY - 0.16), SEAM), (-WX + 0.16, s * (DY - 0.16), SEAM)],
                [l_.uv("gold", u, v) for u, v in q4], g, out=-UP)
        l_.quad([(s * WX, -DY, SEAM), (s * WX, DY, SEAM), (s * (WX - 0.16), DY - 0.16, SEAM), (s * (WX - 0.16), -DY + 0.16, SEAM)],
                [l_.uv("gold", u, v) for u, v in q4], g, out=-UP)
        # gold end hoop
        x0, x1 = s * (WX + 0.07), s * (WX - 0.30)
        P0, P1 = arch(DY + 0.07, H + 0.07, x0), arch(DY + 0.07, H + 0.07, x1)
        Q0, Q1 = arch(DY - 0.12, H - 0.12, s * WX), arch(DY, H, x1)          # the hoop's inner edge meets the end wall
        for k in range(N):
            o = (P0[k] + P0[k + 1]) / 2 - Vector((x0, 0, SEAM))
            l_.quad([P0[k], P1[k], P1[k + 1], P0[k + 1]], [l_.uv("gold", u, (k + v) / N) for u, v in q4], g, out=o)
            l_.quad([P0[k], P0[k + 1], Q0[k + 1], Q0[k]], [l_.uv("gold", u, v) for u, v in q4], L.mix(g, CREAM, 0.15), out=(s, 0, 0))
            l_.quad([P1[k], P1[k + 1], Q1[k + 1], Q1[k]], [l_.uv("gold", u, 0.4 * v) for u, v in q4], L.shade(g, 0.8), out=(-s, 0, 0))
    l_.beam((-WX + 0.30, -DY - 0.015, SEAM + 0.11), (WX - 0.30, -DY - 0.015, SEAM + 0.11), 0.22, 0.11, g, up=(0, -1, 0), tile="gold",
            jit=0.0, skip=("start", "end", "bottom"))
    plate(l_, True, SEAM, -DY - 0.06)
    lid = l_.done("Lid")
    return [("Body", body, "props", {"collide": True}),
            ("Lid", lid, "props", {"collide": False, "note": "hinge = bottom back edge of the part's box (Roblox local +Z side)"})]


# ------------------------------------------------------------------------------------------------ signpost

def sign_board(m, at, az, z, ln, h, tilt, col, thick=0.24):
    """Arrow board that starts at the post's skin and points away from it: it never passes the post."""
    d = Vector((math.cos(az) * math.cos(tilt), math.sin(az) * math.cos(tilt), math.sin(tilt)))
    side = Vector((-math.sin(az), math.cos(az), 0))
    upv = side.cross(d) if side.cross(d).z > 0 else d.cross(side)
    o = Vector((at.x, at.y, z)) + d * 0.18
    rng = m.rng
    poly = [(0.0, -0.46), (0.10, 0.0), (0.0, 0.50), (ln - 0.62, 0.53), (ln, 0.02), (ln - 0.62, -0.52)]
    pts = [(x, y * h + rng.uniform(-0.03, 0.03)) for x, y in poly]
    P = [[o + d * x + upv * y + side * (s * thick / 2) for x, y in pts] for s in (-1, 1)]
    uv = [m.uv("board", x / ln, y / (h * 1.12) + 0.5) for x, y in pts]
    for i, s in ((0, -1), (1, 1)):
        c0 = sum(P[i], Vector((0, 0, 0))) / 6 + side * s * 0.03
        cu = m.uv("board", 0.45, 0.5)
        for k in range(6):
            k2 = (k + 1) % 6
            m.quad([c0, P[i][k], P[i][k2]], [cu, uv[k], uv[k2]], col, out=side * s)
    mid = o + d * ln * 0.5
    for k in range(6):
        k2 = (k + 1) % 6
        e = (P[0][k] + P[0][k2]) / 2 - mid
        m.quad([P[0][k], P[0][k2], P[1][k2], P[1][k]], [m.uv("wood1", u, v) for u, v in ((0, 0), (0.2, 0), (0.2, 1), (0, 1))],
               L.mix(col, OAK_LT, 0.5), out=e if k not in (0, 1) else -d)


def signpost():
    m = Mesh(ground=(0, 1.4, 0.72), height=(0, 12, 0.10), seed=12)
    path = [Vector((0, 0, -0.5)), Vector((0.02, 0, 3.8)), Vector((0.16, 0.04, 7.8)), Vector((0.12, 0.05, 11.55))]
    m.tube(path, [0.50, 0.40, 0.36, 0.33], 7, L.mix(GREYWOOD, OAK, 0.35), around=0.35, cap1=OAK_LT, rng_r=0.05)
    at = lambda z: path[1].lerp(path[2], (z - 3.8) / 4) if z < 7.8 else path[2].lerp(path[3], (z - 7.8) / 3.75)    # noqa: E731
    rad = math.radians
    boards = [(rad(-6), 10.35, 2.42, 1.28, rad(5), OAK_LT), (rad(192), 8.55, 2.40, 1.20, rad(-4), OAK),
              (rad(-28), 6.95, 2.15, 1.12, rad(-7), L.mix(OAK_LT, GREYWOOD, 0.5))]
    for az, z, ln, h, tl, col in boards:
        p = at(z)
        sign_board(m, p, az, z, ln, h, tl, col)
        for dz in (-0.27, 0.27):                                  # two rope lashings hold each board
            m.lathe([(0.46, z + dz - 0.10), (0.46, z + dz + 0.10)], 7, STRAW, tile="coil", centre=(p.x, p.y, 0), around=0.5, smooth=True)
    for a, r, s in ((-2.2, 0.85, 0.62), (-0.7, 0.95, 0.5), (0.7, 0.8, 0.58), (2.4, 0.85, 0.46)):
        m.hull(polar(r, a, s * 0.45), (s * 1.15, s * 0.9, s * 0.95), n=11, col=STONE if a < 0 else STONE_COOL,
               moss=TURF if a in (-0.7, 2.4) else None, cut_ground=0.05)
    m.tuft((-0.35, -0.95, 0), n=4, h=1.0, spread=0.25, w=0.13)
    m.tuft((1.35, -0.1, 0), n=4, h=0.8, spread=0.22, w=0.12)
    m.flower((-1.35, -0.55, 0), 0.95, 0.27, CREAM)
    m.flower((-1.1, -0.85, 0), 0.65, 0.23, CREAM)
    return [("Body", m.done("Body"), "props", {"collide": True, "note": "PreciseConvexDecomposition: a hull would block the air round the post"})]


# ------------------------------------------------------------------------------------------------ standing stones

def ribbon(m, pts, w, y, col, closed=False, out=(0, -1, 0)):
    """Flat stroke in the XZ plane at depth y."""
    P = [Vector((p[0], 0, p[1])) for p in pts]
    n = len(P)
    S = []
    for i in range(n):
        a = P[(i - 1) % n] if (i or closed) else P[0]
        b = P[(i + 1) % n] if (i < n - 1 or closed) else P[-1]
        t = (b - a).normalized()
        S.append(Vector((-t.z, 0, t.x)) * w / 2)
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        q = [P[i] - S[i], P[j] - S[j], P[j] + S[j], P[i] + S[i]]
        m.quad([Vector((v.x, y, v.z)) for v in q], [m.uv("plain", u, v) for u, v in ((0, 0), (1, 0), (1, 1), (0, 1))], col, out=out)


def rune_strokes(kind):
    """Neutral marks: a spiral, a ring round a dot, three waves."""
    if kind == 0:
        return [([(math.cos(t) * r, math.sin(t) * r) for t, r in [(k * 0.62 + 0.4, 0.13 + 0.053 * k) for k in range(17)]], False)]
    if kind == 1:
        ring = [(math.cos(2 * math.pi * k / 14) * 0.88, math.sin(2 * math.pi * k / 14) * 0.88) for k in range(14)]
        dot = [(math.cos(2 * math.pi * k / 7) * 0.20, math.sin(2 * math.pi * k / 7) * 0.20) for k in range(7)]
        return [(ring, True), (dot, True)]
    return [([(-0.95 + 1.9 * k / 11, z + 0.16 * math.sin(k * 2 * math.pi / 5.5 + ph)) for k in range(12)], False) for z, ph in ((0.62, 0.0), (0.0, 0.5), (-0.62, 1.0))]


def standing_stone(kind):
    """Weathered menhir: one big hull with broad facets and a flat front for the mark, one or two slabs grown onto its
    side or back, so the outline steps instead of reading as a cut post."""
    m = Mesh(ground=(0, 2.2, 0.66), height=(0, 10, 0.10), seed=21 + kind * 7)
    rng = m.rng
    base = [STONE, L.mix(STONE, STONE_COOL, 0.6), L.mix(STONE, STONE_LT, 0.4)][kind]
    turf = L.mix(TURF, TURF_LT, 0.35)
    FY = -0.98                                                   # plane of the flat front
    # (centre x, y), half w, half d, height, taper at the top, lean x per stud, top cut plane (nx, ny), seed
    slabs = [[((0.10, 0.10), 1.72, 1.28, 9.9, 0.66, 0.035, (-0.36, 0.05), 5), ((-1.02, 0.35), 1.02, 1.0, 5.6, 0.74, 0.05, (-0.75, -0.1), 8)],
             [((-0.15, 0.10), 1.62, 1.25, 9.7, 0.98, -0.02, (0.20, 0.05), 12), ((1.05, 0.40), 0.95, 0.95, 7.0, 0.80, -0.02, (0.70, -0.1), 14)],
             [((0.05, 0.10), 1.55, 1.25, 9.8, 0.80, 0.01, (0.34, 0.0), 23), ((1.15, 0.25), 0.90, 1.05, 4.3, 0.75, -0.03, (0.55, -0.35), 25),
              ((-1.05, 0.45), 0.90, 0.90, 7.4, 0.72, 0.05, (-0.60, 0.1), 27)]][kind]
    for si, ((cx, cy), hw, hd, H, tp, lean, cut, sd) in enumerate(slabs):
        r = random.Random(sd)
        tb = bmesh.new()
        N = 8
        ph = r.uniform(0.2, 0.5)
        lv = [(-0.5, 1.0), (H * 0.30, 1.03 + r.uniform(-0.03, 0.05)), (H * 0.68, (1 + tp) / 2 + 0.05), (H + 0.8, tp)]
        pts = []
        for li, (z, f) in enumerate(lv):
            for k in range(N):
                t = 2 * math.pi * (k + ph + 0.35 * (li % 2) + r.uniform(-0.16, 0.16)) / N
                c, s = math.cos(t), math.sin(t)
                x = math.copysign(abs(c) ** 0.62, c) * hw * f * r.uniform(0.92, 1.04)
                y = math.copysign(abs(s) ** 0.62, s) * hd * (0.45 + 0.55 * f) * r.uniform(0.92, 1.04)
                pts.append(tb.verts.new((x + cx + lean * z, y + cy, z + (r.uniform(-0.35, 0.35) if 0 < li < 3 else 0))))
        res = bmesh.ops.convex_hull(tb, input=pts)
        junk = list({g_ for g_ in res["geom_interior"] + res["geom_unused"] if isinstance(g_, bmesh.types.BMVert)})
        if junk:
            bmesh.ops.delete(tb, geom=junk, context="VERTS")

        def slice_(co, no):
            bmesh.ops.bisect_plane(tb, geom=tb.verts[:] + tb.edges[:] + tb.faces[:], dist=1e-4, plane_co=co, plane_no=Vector(no).normalized(), clear_outer=True)
            bmesh.ops.holes_fill(tb, edges=[e for e in tb.edges if e.is_boundary], sides=0)
        slice_((cx + lean * H, cy, H - 0.55), (cut[0], cut[1], 1))                       # two planes make a broken top
        slice_((cx + lean * H + math.copysign(hw * 0.30, -cut[0]), cy, H - 0.45), (-cut[0] * 0.55, 0.50, 1))
        if si == 0:
            slice_((0, FY, 0), (0, -1, 0))
        bmesh.ops.dissolve_limit(tb, angle_limit=math.radians(9), verts=tb.verts[:], edges=tb.edges[:])
        bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
        tmp = K.new_obj("tmp_stone", tb)
        V._bevel(tmp, 0.17 if si == 0 else 0.13)
        me = tmp.data
        tone_ = L.shade(base, 1.0 if si == 0 else 0.93)
        for p in me.polygons:
            n = p.normal.copy()
            q = [me.vertices[i].co.copy() for i in p.vertices]
            if max(v.z for v in q) < 0.02:
                continue
            ax = max(range(3), key=lambda i: abs(n[i]))
            uv = []
            for v in q:
                a, b = (v.x, v.y) if ax == 2 else (v.y, v.z) if ax == 0 else (v.x, v.z)
                u_ = max(0, min(1, a / 5.0 + 0.5))
                w_ = max(0, min(1, (b + 0.6) / 10.8 if ax != 2 else b / 4 + 0.5))
                uv.append(m.uv("rock%d" % (kind % 2), u_ if ax == 0 else 0.03 + 0.42 * u_, w_))      # no painted crack on the front
            span = max((v - q[0]).length for v in q)
            thin = p.area < 0.34 * span
            col = L.mix(tone_, C(255, 246, 226), 0.20) if thin else L.shade(tone_, 1 + r.uniform(-0.05, 0.05))
            if n.z > 0.62 and p.center.z > 3 and (not thin or n.z > 0.85):
                col = turf
            elif not thin and p.center.z < 2.2 and r.random() < 0.3:
                col = L.mix(tone_, TURF, 0.35)
            m.quad(q, uv, col, out=n)
        bpy.data.objects.remove(tmp)
    cx, cz, k_ = [(0.34, 5.9, 0.86), (-0.28, 6.1, 0.92), (-0.02, 5.9, 0.78)][kind]
    g = Mesh(ground=(-9, -8, 1), height=(0, 1, 0), seed=1)
    s0 = m.mark()
    for pts, closed in rune_strokes(kind):
        ribbon(m, pts, 0.36, -0.03, L.shade(base, 0.55), closed)
        ribbon(g, pts, 0.19, -0.06, RUNE, closed)
    T = Matrix.Translation((cx, FY, cz)) @ Matrix.Diagonal((k_, 1, k_, 1))
    m.move(s0, T)
    g.move(0, T)
    tip = Matrix.Rotation(math.radians(3.0), 4, "X") @ Matrix.Rotation(math.radians((1.5, -2.5, 1.0)[kind]), 4, "Y")
    m.move(0, tip)
    g.move(0, tip)
    for a, r_, s in (((-2.35, 1.75, 0.55), (0.2, 1.65, 0.45)), ((-0.75, 1.75, 0.58), (3.0, 1.65, 0.45)), ((-2.1, 1.65, 0.5), (0.0, 1.8, 0.42)))[kind]:
        m.hull(polar(r_, a, s * 0.35), (s * 1.15, s * 0.8, s * 0.9), n=11, col=base, moss=TURF, cut_ground=0.05)
    for a in ((-1.25, 0.9), (-1.85, 2.0), (-1.05, 1.2))[kind]:
        m.tuft(polar(1.55, a, 0), n=5, h=1.15, spread=0.30, w=0.12)
    return [("Stone", m.done("Stone"), "props", {"collide": True}),
            ("Rune", g.done("Rune"), "vc", {"note": "carved mark; may be set to Neon and tinted when the stone hums"})]


# ------------------------------------------------------------------------------------------------ hollow stump

def hollow_stump():
    m = Mesh(ground=(0, 1.8, 0.66), height=(0, 7, 0.10), seed=31)
    rng = m.rng
    N = 16
    roots = [math.radians(a) for a in (-150, -26, 34, 98, 166)]

    def rootf(t):
        return max(math.exp(-((math.atan2(math.sin(t - r), math.cos(t - r))) / 0.27) ** 2) for r in roots)
    th = [2 * math.pi * (k + 0.5) / N - math.pi / 2 for k in range(N)]         # cell N-1..: cell k spans th[k]..th[k+1]
    jag = [6.3, 5.5, 5.0, 5.6, 4.7, 5.3, 6.5, 7.0, 6.2, 6.8, 5.7, 5.1, 5.7, 4.8, 5.4, 5.2]
    wv = [rng.uniform(-0.12, 0.12) for _ in range(N)]
    spec = [(-0.15, 2.85, 1.75), (0.75, 2.62, 0.85), (2.1, 2.42, 0.28), (3.7, 2.32, 0.08), (None, 2.50, 0.0)]
    outer, inner = [], []
    for z, r, rk in spec:
        o, i_ = [], []
        for k, t in enumerate(th):
            zz = jag[k] if z is None else z
            q = r + rk * rootf(t) + wv[k]
            o.append(polar(q, t, zz + (0.30 * rootf(t) if z and 0.5 < z < 1 else 0)))
            i_.append(polar(r - 0.62 + wv[k] * 0.6 if z is None or z > 0.5 else r - 0.75, t, max(zz - (0.12 if z is None else 0), 0.22)))
        outer.append(o)
        inner.append(i_)
    # the doorway faces -Y: cell N-1 and its two neighbours, two rows high, reshaped to a round arch
    hole = {(j, k) for j in (0, 1) for k in (N - 2, N - 1, 0)}
    for G in (outer, inner):                                     # cells N-2, N-1, 0: shoulders low, crown of the arch high
        for k in (N - 1, 0):
            G[2][k].z = 3.35
            G[3][k].z = 4.45
        for k in (N - 2, 1):
            G[2][k].z = 2.45
    bark = mossy(BARK, 0.02, 0.7, 3.0, nz=0.5)
    O, I = shell(m, N, outer, inner, hole, bark, lambda co, n: L.mix(L.shade(BARK_DK, 0.62), L.shade(BARK, 0.95), max(0, co.z - 1.0) / 5.5), OAK_LT)
    rim(m, O[-1], I[-1], C(232, 190, 134))
    ring = [p.copy() for p in inner[0]]
    m.soft = True                                                # the floor keeps its own light colour: it is in shade already
    m.quad([Vector((p.x, p.y, 0.22)) for p in ring], [m.uv("moss", 0.5 + p.x / 6, 0.5 + p.y / 6) for p in ring], C(150, 176, 92), out=UP)
    m.soft = False
    for a, r, z, h, cr, cap, tl in ((-2.62, 3.05, 0.55, 1.25, 0.95, CORAL, (8, -10)), (-2.95, 3.55, 0.15, 0.7, 0.62, CORAL, (-6, -12)),
                                    (-0.28, 3.15, 0.25, 0.85, 0.72, AMBER, (4, 12))):
        m.mushroom(polar(r, a, z), h, cr, cap, tilt=tl, dots=cr > 0.7, n=7 if cr > 0.7 else 6)
    m.tuft(polar(3.35, -1.95, 0), n=4, h=1.0, spread=0.3, w=0.14)
    m.tuft(polar(3.3, -0.95, 0), n=4, h=0.8, spread=0.3, w=0.13)
    # a young twig grows from the rim
    p = polar(2.25, 2.5, 6.0)
    m.tube([p, p + Vector((-0.15, 0.05, 0.7)), p + Vector((0.1, 0.0, 1.25))], [0.10, 0.07, 0.04], 3, BARK_LT, tile="plain", smooth=False)
    for q, a in ((p + Vector((0.1, 0, 1.2)), 0.3), (p + Vector((-0.1, 0, 0.85)), 2.7), (p + Vector((0.05, 0, 1.0)), 4.6)):
        leaf(m, q, a, 0.75, 0.42, TURF_LT)
    m.move(0, Matrix.Diagonal((1.13, 1.13, 0.94, 1)))
    return [("Body", m.done("Body"), "props", {"collide": True, "note": "PreciseConvexDecomposition keeps the doorway open"})]


def broad_leaf(m, p, a, ln, nrm, col):
    """Big lobed leaf (pumpkin): a fan of seven points with a raised middle, both sides built (16 tris)."""
    nrm = Vector(nrm).normalized()
    d = Vector((math.cos(a), math.sin(a), 0))
    d = (d - nrm * d.dot(nrm)).normalized()
    s = nrm.cross(d)
    m.soft = True
    out = [(0.06, 0.0), (0.05, 0.42), (0.40, 0.56), (0.62, 0.36), (1.0, 0.0), (0.62, -0.36), (0.40, -0.56), (0.05, -0.42)]
    P = [p + (d * x + s * y) * ln - nrm * ln * 0.30 * (x * x + y * y) for x, y in out]
    c = p + d * ln * 0.36 + nrm * ln * 0.05
    for up in (1, -1):
        off = nrm * 0.02 * up
        for k in range(8):
            k2 = (k + 1) % 8
            m.quad([c + off, P[k] + off, P[k2] + off], [m.uv("pad", 0.5, 0.5)] + [m.uv("pad", 0.5 + 0.45 * math.cos(q), 0.5 + 0.45 * math.sin(q)) for q in (k * 0.785, (k + 1) * 0.785)],
                   L.shade(col, (1.08 if k < 4 else 0.95) if up > 0 else 0.70), out=nrm * up)
    m.soft = False


def leaf(m, p, a, ln, w, col, lift=0.35, droop=0.25):
    """Folded leaf, both sides built (8 tris)."""
    d = Vector((math.cos(a), math.sin(a), lift)).normalized()
    s = Vector((-math.sin(a), math.cos(a), 0))
    m.soft = True
    mid = p + d * ln * 0.5
    tip = p + d * ln - Vector((0, 0, droop * ln))
    for sg in (-1, 1):
        e = mid + s * sg * w / 2 + Vector((0, 0, 0.10 * ln))
        for up in (1, -1):
            off = Vector((0, 0, 0.012 * up))
            m.quad([p + off, mid + off, e + off], [m.uv("petal", 0.5, 0), m.uv("petal", 0.5, 0.5), m.uv("petal", 0.9, 0.5)],
                   L.shade(col, 1.0 if up > 0 else 0.75), out=(0, 0, up))
            m.quad([mid + off, tip + off, e + off], [m.uv("petal", 0.5, 0.5), m.uv("petal", 0.5, 1), m.uv("petal", 0.9, 0.5)],
                   L.shade(col, 1.0 if up > 0 else 0.75), out=(0, 0, up))
    m.soft = False


# ------------------------------------------------------------------------------------------------ mushroom log

def mushroom_log():
    m = Mesh(ground=(0, 1.2, 0.68), height=(0, 4, 0.06), seed=41)
    rng = m.rng
    N = 10
    xs = [-5.6, -3.0, 0.2, 3.2, 5.7]
    rad = [1.62, 1.44, 1.38, 1.42, 1.58]
    zc = [1.36, 1.28, 1.24, 1.26, 1.34]
    yo = [0.10, 0.0, -0.10, 0.02, 0.18]
    wv = [rng.uniform(0.94, 1.06) for _ in range(N)]
    bark = lambda co, n: L.mix(BARK, BARK_LT, max(0.0, n.z) * 0.6)                                    # noqa: E731
    j0 = [rng.uniform(-0.55, 0.35) for _ in range(N)]
    j1 = [rng.uniform(-0.35, 0.55) for _ in range(N)]

    def pt(i, k, r=None, dx=0.0):
        t = 2 * math.pi * k / N
        q = (r or rad[i]) * wv[k]
        return Vector((xs[i] + dx, yo[i] + math.cos(t) * q, zc[i] + math.sin(t) * q))
    vs = [[m.bm.verts.new(pt(i, k, dx=j0[k] if i == 0 else j1[k] if i == 4 else 0)) for k in range(N)] for i in range(5)]
    q4 = [(0, 0), (1, 0), (1, 1), (0, 1)]
    for i in range(4):
        for k in range(N):
            k2 = (k + 1) % N
            o = Vector((0, math.cos(2 * math.pi * (k + 0.5) / N), math.sin(2 * math.pi * (k + 0.5) / N)))
            m.quad([vs[i][k], vs[i][k2], vs[i + 1][k2], vs[i + 1][k]],
                   [m.uv("bark", 0.65 * (k + a) / N, (i + b) / 4) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))], bark, out=o, smooth=True)
    for i, s, jj in ((0, -1, j0), (4, 1, j1)):                    # hollow ends: pale broken ring, dark inside
        inn = [pt(i, k, rad[i] - 0.42, jj[k] - s * 0.05) for k in range(N)]
        dp = [pt(i, k, rad[i] - 0.60, -s * 2.0) for k in range(N)]
        for k in range(N):
            k2 = (k + 1) % N
            a, b = 2 * math.pi * k / N, 2 * math.pi * k2 / N
            f = lambda r, t: m.uv("end", 0.5 + r * math.cos(t), 0.5 + r * math.sin(t))               # noqa: E731
            m.quad([vs[i][k].co.copy(), vs[i][k2].co.copy(), inn[k2], inn[k]], [f(0.46, a), f(0.46, b), f(0.3, b), f(0.3, a)], C(236, 196, 142), out=(s, 0, 0))
            o = Vector((0, -math.cos((a + 2 * math.pi * (k + 1) / N) / 2), -math.sin((a + 2 * math.pi * (k + 1) / N) / 2)))
            m.quad([inn[k], inn[k2], dp[k2], dp[k]], [m.uv("bark", 0.05 * (k + u), 0.3 * v) for u, v in q4],
                   lambda co, n, i=i, s=s: L.mix(BARK, HOLLOW, min(1, abs(co.x - xs[i]) / 1.6)), out=o, smooth=True)
        m.quad(dp, [m.uv("plain", 0.5, 0.5)] * N, HOLLOW, out=(s, 0, 0))
    turf = L.mix(TURF, TURF_LT, 0.4)
    MX = [-4.9, -3.9, -2.6, -1.0, 0.6, 2.0, 3.4]
    MA = [(70, 104), (38, 132), (56, 126), (24, 146), (50, 120), (34, 138), (78, 100)]          # ragged edge, degrees round the log

    def on_log(x, deg, off):
        i = next(q for q in range(4) if xs[q] <= x <= xs[q + 1])
        f = (x - xs[i]) / (xs[i + 1] - xs[i])
        k = (deg % 360) / 36.0
        k0 = int(k) % N
        w_ = wv[k0] * (1 - (k - int(k))) + wv[(k0 + 1) % N] * (k - int(k))
        q = (rad[i] * (1 - f) + rad[i + 1] * f) * w_ + off
        t = math.radians(deg)
        return Vector((x, yo[i] * (1 - f) + yo[i + 1] * f + math.cos(t) * q, zc[i] * (1 - f) + zc[i + 1] * f + math.sin(t) * q))
    MP = [[on_log(x, lo, -0.03), on_log(x, lo * 0.55 + hi_ * 0.45 - 12, 0.12), on_log(x, lo * 0.45 + hi_ * 0.55 + 12, 0.12), on_log(x, hi_, -0.03)] for x, (lo, hi_) in zip(MX, MA)]
    MV = [[m.bm.verts.new(p) for p in row] for row in MP]
    for i in range(len(MX) - 1):
        for k in range(3):
            m.quad([MV[i][k], MV[i + 1][k], MV[i + 1][k + 1], MV[i][k + 1]], [m.uv("moss", u, v) for u, v in ((0, k / 3), (1, k / 3), (1, (k + 1) / 3), (0, (k + 1) / 3))],
                   turf if k == 1 else L.shade(turf, 0.90), out=UP + (MP[i][k] - Vector((MP[i][k].x, 0, 1.27))) * 0.5, smooth=True)
    m.tube([(2.0, 0.3, 2.2), (2.35, 0.55, 3.1), (2.85, 0.65, 3.55)], [0.42, 0.32, 0.28], 5, BARK, around=0.25, cap1=C(236, 196, 142))
    top = lambda x: 1.27 + 1.38                                                                  # noqa: E731
    for x, y, z, h, r, cap, tl, big in ((-2.3, -0.25, top(0) - 0.15, 0.75, 0.86, CORAL, (10, -5), 1), (-3.35, 0.25, top(0), 0.42, 0.52, CORAL, (0, -14), 0),
                                        (0.55, -0.45, top(0) - 0.22, 0.52, 0.66, AMBER, (16, 6), 1), (-1.25, -1.75, -0.05, 0.75, 0.62, AMBER, (10, 8), 0),
                                        (3.05, -1.85, -0.05, 0.95, 0.80, CORAL, (8, -8), 1)):
        m.mushroom((x, y, z), h, r, cap, tilt=tl, n=7 if big else 6, dots=bool(big))
    m.tuft((-4.4, -1.55, 0), n=4, h=1.1, spread=0.3, w=0.14)
    m.tuft((1.4, -1.5, 0), n=3, h=0.85, spread=0.3, w=0.13)
    return [("Body", m.done("Body"), "props", {"collide": True})]


# ------------------------------------------------------------------------------------------------ broken cart

def wheel(m, r=1.75, w=0.42, n=12, spokes=7, gone=(), broken=(), col=OAK):
    """Wheel in the XZ plane, axis Y. An odd number of spokes: no two make a straight line. gone: missing rim cells."""
    ri = r - 0.36
    for k in range(n):
        if k in gone:
            continue
        a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        P = lambda q, t, y: Vector((math.cos(t) * q, y, math.sin(t) * q))                        # noqa: E731
        o = P(1, (a + b) / 2, 0)
        ti = "wood%d" % (k % 4)
        u0 = 0.1 * (k % 5)
        uv = lambda v0, v1: [m.uv(ti, u0, v0), m.uv(ti, u0 + 0.14, v0), m.uv(ti, u0 + 0.14, v1), m.uv(ti, u0, v1)]    # noqa: E731
        m.quad([P(r, a, -w / 2), P(r, b, -w / 2), P(r, b, w / 2), P(r, a, w / 2)], [m.uv("metal", q, z) for q, z in ((0, 0), (1, 0), (1, 1), (0, 1))], IRON, out=o)
        m.quad([P(ri, a, -w / 2), P(ri, b, -w / 2), P(ri, b, w / 2), P(ri, a, w / 2)], uv(0, 1), L.shade(col, 0.8), out=-o)
        for s in (-1, 1):
            m.quad([P(ri, a, s * w / 2), P(ri, b, s * w / 2), P(r, b, s * w / 2), P(r, a, s * w / 2)], uv(0, 1), col, out=(0, s, 0))
        for nb, t, sg in ((k - 1, a, -1), (k + 1, b, 1)):
            if nb % n in gone:
                m.quad([P(ri, t, -w / 2), P(r, t, -w / 2), P(r, t, w / 2), P(ri, t, w / 2)], [m.uv("end", u, v) for u, v in ((0.2, 0.2), (0.8, 0.2), (0.8, 0.8), (0.2, 0.8))],
                       OAK_LT, out=Vector((-math.sin(t), 0, math.cos(t))) * sg)
    for k in range(spokes):
        t = 2 * math.pi * (k + 0.25) / spokes
        d = Vector((math.cos(t), 0, math.sin(t)))
        e = 0.95 if k in broken else ri + 0.04
        m.beam(d * 0.30, d * e, 0.22, 0.24, L.shade(col, 0.95), up=(0, 1, 0), jit=0.02, skip=("start",) if k in broken else ("start", "end"), ends=OAK_LT)
    m.tube([(0, -0.40, 0), (0, 0.40, 0)], [0.40, 0.40], 7, OAK_DK, tile="wood1", around=0.6, cap0=L.mix(IRON, OAK, 0.3), cap1=L.mix(IRON, OAK, 0.3), up=UP)


def broken_cart():
    m = Mesh(ground=(0, 1.2, 0.70), height=(0, 6, 0.06), seed=52)
    rng = m.rng
    # built level (axle along Y through (0.9, 0, 1.75)), then tipped over the lost front wheel and nose-down on its shafts
    s0 = m.mark()
    x0, x1, hw, fz = -2.6, 3.7, 1.85, 2.15
    for i in range(5):                                           # floor planks run lengthwise; one is short and broken
        y = -hw + (i + 0.5) * 2 * hw / 5
        e = 1.7 if i == 1 else x1
        m.beam((x0, y, fz), (e, y, fz), 0.72, 0.20, (OAK, GREYWOOD, OAK_LT, OAK, GREYWOOD)[i], jit=0.03, skip=("start",) if i != 1 else (), end_jit=0.1)
    for s in (-1, 1):                                            # sides: two boards and three stakes each
        for j, (z, a, b) in enumerate(((fz + 0.50, x0, x1), (fz + 1.22, x0 + 0.1, x1 - (2.4 if s < 0 else 0.0)))):
            m.beam((a, s * (hw + 0.04), z), (b, s * (hw + 0.12 * (j + 1)), z + 0.05), 0.62, 0.20, (OAK, OAK_LT)[(j + (s > 0)) % 2], up=(0, s, 0), jit=0.04, end_jit=0.15)
        for x in (x0 + 0.45, 0.8, x1 - 0.4):
            m.beam((x, s * (hw + 0.20), fz - 0.25), (x, s * (hw + 0.38), fz + 1.55 - (0.55 if s < 0 and x > 2 else 0)), 0.28, 0.24, BEAM, up=(0, s, 0), jit=0.02, skip=("start", "bottom"))
    m.beam((x0 - 0.02, -hw, fz + 0.52), (x0 - 0.02, hw, fz + 0.52), 0.66, 0.20, OAK_LT, up=(1, 0, 0), jit=0.03, skip=("start", "end"))
    m.beam((x0 - 0.12, -hw, fz + 1.22), (x0 - 0.12, hw, fz + 1.22), 0.60, 0.20, GREYWOOD, up=(1, 0, 0), jit=0.04, skip=("start", "end"))
    m.tube([(0.9, -hw - 0.95, 1.75), (0.9, hw + 0.95, 1.75)], [0.20, 0.20], 6, OAK_DK, tile="wood2", around=0.8, cap0=OAK_LT)
    for s in (-1, 1):                                            # shafts, curving down to the ground; the near one is snapped
        ln = 3.0 if s < 0 else 4.6
        m.tube([(-1.6, s * 1.25, 1.95), (-3.4, s * 1.2, 2.0), (-2.6 - ln * 0.75, s * 1.05, 2.25), (-2.6 - ln, s * 0.95, 2.6)][:4 if s > 0 else 3],
               [0.19, 0.19, 0.16, 0.14][:4 if s > 0 else 3], 5, OAK_DK, tile="wood3", around=0.8, cap1=OAK_LT)
    s1 = m.mark()
    wheel(m, gone=(), n=11)
    m.bm.verts.ensure_lookup_table()
    W = Matrix.Translation((0.9, hw + 0.62, 1.75))
    m.move(s1, W)
    piv = Vector((0.9, hw + 0.62, 0))
    T = Matrix.Translation(piv) @ Matrix.Rotation(math.radians(15.5), 4, "X") @ Matrix.Rotation(math.radians(17.0), 4, "Y") @ Matrix.Translation(-piv)
    m.move(s0, T)
    # the lost wheel leans on the bed's low side, a piece of its rim gone
    s2 = m.mark()
    wheel(m, gone=(2, 3), broken=(1,), n=11)
    m.move(s2, Matrix.Translation((2.95, -2.75, 1.42)) @ Matrix.Rotation(math.radians(-14), 4, "Z") @ Matrix.Rotation(math.radians(-36), 4, "X") @ Matrix.Rotation(math.radians(38), 4, "Y"))
    m.beam((-3.2, -2.7, 0.12), (-0.9, -3.05, 0.14), 0.62, 0.18, OAK_LT, jit=0.03, end_jit=0.2)       # a board on the ground
    m.move(0, Matrix.Translation((0.75, 0, 0)) @ Matrix.Diagonal((1.10, 1.12, 1.16, 1)))
    m.tuft((-0.3, -2.4, 0), n=4, h=1.2, spread=0.3, w=0.14)
    m.tuft((4.6, -1.6, 0), n=4, h=1.0, spread=0.3, w=0.13)
    return [("Body", m.done("Body"), "props", {"collide": True, "note": "PreciseConvexDecomposition: a hull would block the space round the shafts"})]


# ------------------------------------------------------------------------------------------------ low broken walls

def broken_wall(kind):
    m = Mesh(ground=(0, 1.2, 0.68), height=(0, 4, 0.08), seed=61 + kind * 3)
    rng = m.rng
    tones = [STONE, STONE_LT, STONE_COOL, L.mix(STONE, STONE_LT, 0.5), L.mix(STONE_COOL, STONE_DK, 0.4)]
    turf = L.mix(TURF, TURF_LT, 0.35)
    # course: z0, height, depth, x edges, moss on these stones. Joints never sit above each other.
    if kind == 0:
        courses = [(-0.3, 1.55, 2.30, [-5.9, -3.7, -1.9, 0.5, 2.4, 4.6, 5.9], (5,)),
                   (1.25, 1.10, 2.05, [-5.8, -4.6, -2.7, -0.8, 1.5, 3.5], (4,)),
                   (2.35, 0.95, 1.95, [-5.7, -3.6, -1.6, 0.2], (2,)), (3.30, 0.72, 1.9, [-5.6, -4.3, -2.6], (0, 1))]
        fallen = [((4.7, -1.55, 0.42), (1.25, 0.95, 0.85), (8, 14, 25), 1), ((3.0, -1.45, 0.28), (0.75, 0.6, 0.55), (0, -10, 60), 0)]
        tufts = [(-4.9, -1.35), (0.8, -1.4), (5.4, 0.9)]
    else:
        courses = [(-0.3, 1.50, 2.30, [-5.9, -4.2, -2.0], (1,)), (-0.3, 1.25, 2.2, [2.1, 4.2, 5.9], ()),
                   (-0.3, 0.75, 2.1, [-2.0, -0.4, 1.9], (0,)),
                   (1.20, 1.15, 2.05, [-5.8, -3.4, -2.5], (1,)), (0.95, 1.25, 2.05, [2.7, 4.8, 5.8], (0,)),
                   (2.35, 1.0, 1.95, [-5.7, -4.4, -3.2], (1,)), (2.20, 0.95, 1.9, [3.6, 5.7], ()), (3.35, 0.62, 1.85, [-5.6, -4.0], (0,))]
        fallen = [((0.9, -1.35, 0.62), (1.35, 1.0, 0.9), (14, 12, -22), 1), ((-0.9, -1.75, 0.35), (0.95, 0.75, 0.7), (-6, 8, 35), 0),
                  ((-0.5, 0.25, 0.85), (1.15, 1.1, 0.8), (6, -13, 15), 1)]
        tufts = [(-3.2, -1.4), (2.2, -1.45), (0.1, -1.6)]
    for ci, (z0, h, d, xs, moss) in enumerate(courses):
        m.block(((xs[0] + xs[-1]) / 2, 0, z0 + h / 2 - 0.16), (xs[-1] - xs[0] - 0.7, d * 0.94 - 0.50, h - 0.30), L.shade(STONE_DK, 0.55), tile="plain", mode=0, jit=0.0,
                skip=("-x", "+x"))
        for i, (a, b) in enumerate(zip(xs, xs[1:])):
            sk = []
            if i > 0:
                sk.append("-x")
            if i < len(xs) - 2:
                sk.append("+x")
            zj = rng.uniform(-0.05, 0.05)
            m.block(((a + b) / 2, rng.uniform(-0.10, 0.10), z0 + h / 2 + zj / 2), (b - a - 0.03, d * rng.uniform(0.94, 1.05), h + zj + 0.02), tones[(ci * 2 + i * 3) % 5],
                    bev=0.15, jit=0.05, mode=2 if True else 1, top_col=turf if i in moss else None, rot=rotm(0, 0, rng.uniform(-2, 2)),
                    skip=tuple(sk))
    for c, s, r, mo in fallen:
        m.block(c, s, tones[1 if mo else 2], rot=rotm(*r), bev=0.13, jit=0.06, mode=1, bottom=False, top_col=turf if mo else None)
    for x, y in tufts:
        m.tuft((x, y, 0), n=4, h=1.0, spread=0.3, w=0.14)
    return [("Body", m.done("Body"), "props", {"collide": True, "note": "PreciseConvexDecomposition: a hull would close the gaps between the stones"})]


# ------------------------------------------------------------------------------------------------ beehive

def beehive():
    m = Mesh(ground=(0, 1.0, 0.72), height=(0, 5, 0.10), seed=71)
    m.tube([(0, 0, -0.2), (0.02, 0, 0.35), (0, 0, 1.3)], [1.32, 1.12, 1.08], 9, BARK, around=0.6, rng_r=0.06)
    m.lathe([(1.02, 1.28), (1.46, 1.32), (1.46, 1.54), (1.38, 1.60), (0.0, 1.60)][:4], 9, [OAK_DK, OAK, OAK_LT], tile="wood1", around=0.6, smooth=False, wob=0.03)
    m.disc((0, 0, 1.60), 1.38, 9, OAK_LT, tile="end", smooth=False, uvs=0.46)
    z = 1.58
    prof, cols = [], []
    n = 7                                                        # seven straw coils on a round dome
    dome = lambda f: 1.34 * (1 - max(0.0, f - 0.22) ** 2.3 * 1.52) - 0.10 * max(0.0, 0.22 - f) / 0.22       # noqa: E731
    hh = 0.445
    for i in range(n):
        r, r2 = dome(i / n), dome((i + 0.5) / n)
        prof += [(r - 0.055, z + i * hh), (r2 + 0.055, z + (i + 0.5) * hh)]
        cols += [L.mix(STRAW_DK, STRAW, 0.55), STRAW if i % 2 else L.mix(STRAW, CREAM, 0.12)]
    prof += [(0.20, z + n * hh - 0.02), (0.0, z + n * hh + 0.07)]
    cols += [STRAW]
    m.lathe(prof, 11, cols, tile="coil", around=1, v_fn=lambda j: (0.02, 0.5) if j % 2 == 0 else (0.5, 0.98))
    # doorway: a rounded opening with a wooden sill, honey running from it
    a = [math.pi * k / 5 for k in range(6)]
    R = rotm(-4, 0, 0)
    yd = -1.36
    arc = [Vector((math.cos(t) * 0.36, 0, 0.18 + math.sin(t) * 0.40)) for t in a] + [Vector((-0.36, 0, 0)), Vector((0.36, 0, 0))]
    arc = arc[:6] + arc[6:]
    big = [Vector((p.x * 1.42, 0.05, (p.z - 0.1) * 1.32 + 0.1)) for p in arc]
    base = Vector((0, yd, 1.66))
    m.quad([base + R @ p for p in big], [m.uv("wood0", 0.3 + p.x * 0.1, 0.5 + 0.4 * p.z) for p in big], OAK_DK, out=(0, -1, 0))
    m.quad([base + R @ p + Vector((0, -0.03, 0)) for p in arc], [m.uv("plain", 0.5, 0.5)] * len(arc), HOLLOW, out=(0, -1, 0))
    m.beam((-0.55, yd - 0.12, 1.65), (0.55, yd - 0.12, 1.65), 0.42, 0.13, OAK, jit=0.01, skip=("bottom",))
    honey = C(252, 182, 52)                                       # three short drips over the sill
    m.quad([(-0.30, yd - 0.335, 1.722), (0.34, yd - 0.335, 1.722), (0.20, yd + 0.06, 1.722), (-0.18, yd + 0.06, 1.722)], [m.uv("plain", 0.5, 0.5)] * 4, L.mix(honey, CREAM, 0.35), out=UP)
    drip = [(-0.30, 1.722), (-0.29, 1.50), (-0.24, 1.43), (-0.17, 1.50), (-0.13, 1.60), (-0.05, 1.60), (0.0, 1.36), (0.06, 1.27), (0.13, 1.36), (0.16, 1.58),
            (0.23, 1.58), (0.27, 1.52), (0.33, 1.55), (0.34, 1.722)]
    m.quad([(x, yd - 0.345, zz) for x, zz in drip], [m.uv("plain", 0.5 + x, 0.5) for x, zz in drip],
           lambda co, n: L.mix(L.shade(honey, 0.96), L.mix(honey, CREAM, 0.4), max(0, min(1, (co.z - 1.3) / 0.45))), out=(0, -1, 0))
    m.tuft((-1.05, -0.75, 0), n=4, h=0.9, spread=0.2, w=0.12)
    m.tuft((1.15, -0.25, 0), n=4, h=0.7, spread=0.2, w=0.12)
    m.flower((0.85, -1.15, 0), 0.85, 0.28, LAV)
    m.flower((1.12, -0.85, 0), 0.6, 0.24, ROSE)
    m.flower((-0.70, -1.15, 0), 0.55, 0.24, CREAM)
    return [("Body", m.done("Body"), "props", {"collide": True})]


# ------------------------------------------------------------------------------------------------ Lace Falls

def lace_falls():
    """Thin falls 6 x 28 x 3: a narrow head over the lip breaks on two small ledges and widens into separate lacy
    strands. Back plane = the cliff (y about +1.2); it falls towards the front (-Y)."""
    rng = random.Random(81)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")

    def strand(x0, z0, y0, x1, z1, y1, w0, w1, side, v0, arc=0.35, ny=5):
        """one strip: leaves (x0, y0, z0), lands (x1, y1, z1); side 0 dense / 1 lacy half of the texture"""
        rows = []
        for j in range(ny + 1):
            f = j / ny
            x = x0 + (x1 - x0) * (1 - (1 - f) ** 2)
            y = y0 + (y1 - y0) * (1 - (1 - f) ** 2.6)
            z = z0 + (z1 - z0) * (f if ny < 3 else f ** (1 + arc))
            w = w0 + (w1 - w0) * f ** 0.7
            r = []
            for i in range(3):                                   # three points across: a slightly rounded sheet
                t = i / 2
                r.append((bm.verts.new((x + (t - 0.5) * w, y - 0.16 * math.sin(math.pi * t) * (0.5 + f), z)),
                          (0.5 * side + 0.008 + 0.484 * t, v0 - (z0 - z) / 9.0)))
            rows.append(r)
        for j in range(ny):
            for i in range(2):
                q = [rows[j + 1][i], rows[j + 1][i + 1], rows[j][i + 1], rows[j][i]]
                fc = bm.faces.new([a for a, _ in q])
                fc.smooth = True
                for lp, (_, uv) in zip(fc.loops, q):
                    lp[uvl].uv = uv
    # A head stream comes over the lip and frays: every strand breaks at its own height on its own small stone, so
    # there is no level line across the falls.
    strand(0.0, 28.0, 1.05, -0.25, 19.6, 0.15, 2.3, 2.7, 0, 0.9, ny=6)
    strand(0.55, 27.9, 0.85, 1.05, 14.9, -0.25, 1.3, 1.9, 1, 0.3, ny=7)
    strand(-1.0, 19.6, 0.25, -1.55, 11.6, -0.35, 1.5, 2.0, 0, 0.5, ny=5)
    strand(-0.15, 19.6, 0.15, -0.15, 6.6, -0.75, 1.5, 2.0, 1, 0.2, ny=7)
    strand(1.0, 14.9, -0.05, 1.65, 4.4, -0.60, 1.7, 2.1, 0, 0.8, ny=6)
    strand(-1.75, 11.6, -0.20, -2.05, 0.0, -0.80, 1.5, 2.0, 1, 0.6, ny=6)
    strand(-0.95, 11.6, -0.30, -0.95, 0.0, -1.10, 0.9, 1.4, 0, 0.35, ny=6)
    strand(0.05, 6.6, -0.55, 0.15, 0.0, -1.35, 1.7, 2.2, 0, 0.1, ny=4)
    strand(1.75, 4.4, -0.45, 1.95, 0.0, -1.05, 1.9, 2.2, 1, 0.7, ny=3)
    sheets = K.new_obj("Sheets", bm)
    fb = bmesh.new()
    fuv = fb.loops.layers.uv.new("UVMap")
    for x, y, z, sz in ((-0.95, -0.10, 19.6, 1.5), (0.95, -0.45, 14.9, 1.7), (-1.65, -0.55, 11.5, 1.7), (-0.05, -0.95, 6.6, 1.8), (1.75, -0.80, 4.4, 1.7)):
        for q in (-1, 1):                                        # two small churn tufts per break
            V.tile_quad(fb, fuv, Vector((x + q * 0.28 * sz, y, z - 0.22 * q)), Vector((1, 0, 0)), Vector((0, 0.25, 1)).normalized(), sz * 1.25, sz * 1.25, 2, base=0.45)
    for i in range(7):
        x = -2.4 + 4.8 * (i + 0.5) / 7 + rng.uniform(-0.15, 0.15)
        sz = 2.1 * rng.uniform(0.8, 1.15)
        V.tile_quad(fb, fuv, Vector((x, -1.35 - rng.uniform(0, 0.25), 0.3)), Vector((1, 0, 0)), Vector((0, 0.25, 1)).normalized(), sz * 1.3, sz * 0.9, 0, base=0.4)
    V.tile_quad(fb, fuv, Vector((0, -3.7, 0.10)), Vector((1, 0, 0)), Vector((0, 1, 0)), 6.2, 3.9, 1, base=0.0)
    foam = K.new_obj("Foam", fb)
    mb = bmesh.new()
    muv = mb.loops.layers.uv.new("UVMap")
    for x, y, z, sz in ((-1.4, -1.5, 1.5, 3.8), (1.4, -1.6, 1.8, 4.2), (-0.6, -0.9, 11.2, 2.8), (0.7, -0.7, 15.2, 2.6)):
        V.tile_quad(mb, muv, Vector((x, y, z)), Vector((1, 0, 0)), Vector((0, 0.2, 1)).normalized(), sz, sz, 2, base=0.5)
    mist = K.new_obj("Mist", mb)
    m = Mesh(ground=(-9, -8, 1), height=(0, 28, 0.05), seed=82)
    wet, wetl = C(118, 124, 134), C(140, 144, 148)
    for c, s, mo in (((-1.0, 0.75, 19.0), (1.15, 0.85, 0.75), 0), ((1.35, 0.6, 14.2), (1.15, 0.95, 0.85), 0), ((-1.95, 0.45, 10.8), (1.15, 0.9, 0.9), 0),
                     ((0.15, 0.2, 5.8), (1.15, 1.0, 0.85), 0), ((2.0, 0.35, 3.6), (1.05, 0.95, 0.85), 1), ((-1.75, 0.95, 27.5), (0.85, 0.75, 0.80), 1),
                     ((1.85, 0.95, 27.6), (0.95, 0.75, 0.95), 1), ((-2.75, -0.9, 0.25), (0.85, 0.75, 0.75), 1), ((2.75, -0.7, 0.3), (0.95, 0.8, 0.95), 1),
                     ((0.35, -1.75, 0.05), (0.7, 0.55, 0.42), 0)):
        m.hull(c, s, n=13, col=wetl if mo else wet, flat_top=0.3, flat_bot=0.2, moss=L.mix(TURF, TURF_DK, 0.3) if mo else None, moss_z=0.7)
    return [("Sheets", sheets, "lace", {"double": True, "note": "scroll the texture along V for flow (v grows upward)"}),
            ("Foam", foam, "foam", {"double": True}), ("Mist", mist, "mist", {"double": True, "note": "drop it if C's spray effect is used"}),
            ("Rocks", m.done("Rocks"), "props", {"collide": False})]


# ------------------------------------------------------------------------------------------------ willow

def willow():
    rng = random.Random(91)
    m = Mesh(ground=(0, 3.5, 0.66), height=(0, 26, 0.05), seed=91)
    bark = mossy(L.mix(BARK, GREYWOOD, 0.45), -0.12, 0.35, 5.0)
    trunk_p = [Vector((0, 0, -0.5)), Vector((0.1, 0, 2.6)), Vector((0.75, 0.2, 7.5)), Vector((0.5, 0.35, 12.5)), Vector((-0.3, 0.2, 17.0))]
    m.tube(trunk_p, [2.9, 2.15, 1.80, 1.62, 1.2], 10, bark, around=1.0, rng_r=0.08)
    for i, a in enumerate(K.fan_dirs(5, 6)):                      # root flares
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([d * 1.0 + Vector((0, 0, 2.0)), d * 2.9 + Vector((0, 0, 0.65)), d * 4.6 + Vector((0, 0, -0.35))], [1.2, 0.8, 0.3], 5, bark, around=0.4)
    tips = []
    for i, a in enumerate(K.fan_dirs(5, 9, 0.5)):                 # limbs arch up and over
        d = Vector((math.cos(a), math.sin(a), 0))
        b = trunk_p[3].lerp(trunk_p[4], 0.15 + 0.17 * i)
        t = b + d * rng.uniform(7.0, 8.2) + Vector((0, 0, rng.uniform(7.0, 9.0)))
        c = b + d * 2.6 + Vector((0, 0, 7.2))
        m.tube(L.bezier(b - d * 0.4, c, t, 4), [0.82, 0.62, 0.42, 0.14], 6, bark, around=0.35)
        tips.append(t)
    trunk = m.done("Trunk")
    # crown: long leafy strips that rise from the middle, roll over a broad dome and hang down, in three layers; a dark
    # inner volume under them. One texture (willow atlas), tone column chosen by the sun side.
    top = 26.8
    balls = [((0, 0, top - 0.4), 6.8)] + [((math.cos(a) * 5.4, math.sin(a) * 5.4, top - 1.9), 5.2) for a in K.fan_dirs(6, 3, 0.3)]
    inner = V.inner_volume(balls, 0.74, 170, 0.8, V.INNER_GREEN, 18)
    inner.name = inner.data.name = "CrownInner"
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    normals = []
    sunh = Vector((V.SUN.x, V.SUN.y, 0)).normalized()

    def strip(a, path, w, col, twist=0.0):
        """path: (radius, z, v)"""
        d, s_ = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        s_ = Matrix.Rotation(twist, 3, "Z") @ s_
        rows = []
        for i, (r, z, v) in enumerate(path):
            ww = w * (0.62 if i == 0 else 1.0)
            rows.append([(bm.verts.new(d * r + s_ * q * ww / 2 + Vector((0, 0, z))), ((col + 0.02 + 0.96 * (q + 1) / 2) / 4, v)) for q in (-1, 1)])
            nn = (d * min(1.0, r / 9.0) + Vector((0, 0, 0.15 + 0.9 * max(0.0, (z - top + 6) / 10)))).normalized()
            normals.extend([nn, nn])
        for A, B in zip(rows, rows[1:]):
            q = [B[0], B[1], A[1], A[0]]
            f = bm.faces.new([x for x, _ in q])
            f.smooth = True
            for lp, (_, uv) in zip(f.loops, q):
                lp[uvl].uv = uv
    front = lambda a: abs(math.atan2(math.sin(a + math.pi / 2), math.cos(a + math.pi / 2)))             # noqa: E731
    tone_ = lambda a, b: max(0, min(3, int((b + 0.42 * (0.5 + 0.5 * math.cos(a - math.atan2(sunh.y, sunh.x))) + rng.uniform(-0.13, 0.13)) * 4)))    # noqa: E731
    for k in range(26):                                          # outer curtain
        a = 2 * math.pi * (k + rng.uniform(-0.25, 0.25)) / 26
        ln = rng.uniform(13.5, 21.0) * (0.62 if front(a) < 0.30 else 1.0)      # shorter in front: the way in
        z0, r1 = top + rng.uniform(-0.6, 0.9), rng.uniform(10.6, 11.9)
        strip(a, [(4.6, z0 + 2.7, 1.0), (8.4, z0 + 1.2, 0.86), (r1 - 0.5, z0 - 2.4, 0.68), (r1 + 0.1, z0 - 2.4 - ln * 0.45, 0.36), (r1, z0 - 2.4 - ln, 0.0)],
              rng.uniform(3.5, 4.5), tone_(a, 0.36), rng.uniform(-0.3, 0.3))
    for k in range(15):                                          # inner curtain, darker, fills the gaps
        a = 2 * math.pi * (k + 0.5 + rng.uniform(-0.25, 0.25)) / 15
        ln = rng.uniform(12.0, 18.0) * (0.6 if front(a) < 0.35 else 1.0)
        strip(a, [(6.4, top + 0.6, 0.95), (8.0, top - 3.5, 0.72), (8.3, top - 3.5 - ln * 0.5, 0.36), (8.1, top - 3.5 - ln, 0.0)], rng.uniform(3.6, 4.6), tone_(a, 0.02),
              rng.uniform(-0.35, 0.35))
    for ring, (n, r0, r1, z0, z1, z2, w) in enumerate(((17, 2.6, 9.9, 4.3, 1.9, -5.2, 4.4), (13, 0.6, 7.2, 5.4, 4.1, -1.4, 4.2), (8, -0.6, 4.4, 6.0, 5.6, 2.3, 4.0), (6, -1.6, 2.6, 6.5, 6.6, 4.4, 3.6))):
        for k in range(n):                                       # dome: shorter strips like roof tiles, brighter to the top
            a = 2 * math.pi * (k + rng.uniform(-0.25, 0.25) + 0.5 * ring) / n
            j_ = rng.uniform(-0.35, 0.35)
            strip(a, [(r0, top + z0 + j_, 0.80), ((r0 + r1) * 0.56, top + z1 + j_ + 0.6, 0.50), (r1 + rng.uniform(-0.4, 0.4), top + z2 * 0.35 + z1 * 0.35 + j_, 0.24), (r1 + 0.9, top + z2 + j_, 0.0)],
                  w * rng.uniform(0.9, 1.1), tone_(a, 0.44 + 0.05 * ring), rng.uniform(-0.3, 0.3))
    crown = K.new_obj("Crown", bm)
    crown.data.normals_split_custom_set_from_vertices(normals)
    return [("Trunk", trunk, "props", {"collide": True, "note": "PreciseConvexDecomposition or a plain cylinder: a hull spans the limbs and is 14 wide"}), ("Crown", crown, "willow", {"double": True, "note": "sways as one piece"}),
            ("CrownInner", inner, "vc", {})]


# ------------------------------------------------------------------------------------------------ lily pads

def pad(m, c, r, notch, n, col, lip=0.16, z=0.0, tilt=0.0):
    """Round pad with one notch, a raised lip and a thin edge."""
    c = Vector((c[0], c[1], z))
    gap = 0.34
    A = [notch + gap / 2 + (2 * math.pi - gap) * k / n for k in range(n + 1)]
    wob = [1 + 0.05 * math.sin(3 * a + notch) for a in A]
    R = Matrix.Rotation(tilt, 3, "X")
    P = lambda q, a, h, w: c + R @ Vector((math.cos(a) * q * w, math.sin(a) * q * w, h))               # noqa: E731
    cen = m.bm.verts.new(c + R @ (polar(r * 0.16, notch + math.pi, 0.02)))
    i_ = [m.bm.verts.new(P(r * 0.86, a, 0.05, w)) for a, w in zip(A, wob)]
    o_ = [m.bm.verts.new(P(r, a, lip + 0.06, w)) for a, w in zip(A, wob)]
    uv = lambda a, q: m.uv("pad", 0.5 + 0.47 * q * math.cos(a), 0.5 + 0.47 * q * math.sin(a))          # noqa: E731
    edge = L.mix(col, C(214, 206, 110), 0.55)
    cc = lambda co, nn: L.mix(L.shade(col, 1.06), edge, max(0, ((co - c).length / r - 0.86) / 0.14))      # noqa: E731
    for k in range(n):
        m.quad([cen, i_[k], i_[k + 1]], [uv(0, 0), uv(A[k], 0.86), uv(A[k + 1], 0.86)], cc, out=UP, smooth=True)
        m.quad([i_[k], o_[k], o_[k + 1], i_[k + 1]], [uv(A[k], 0.86), uv(A[k], 1), uv(A[k + 1], 1), uv(A[k + 1], 0.86)], cc, out=UP, smooth=True)
        lo = [o_[k].co.copy(), o_[k + 1].co.copy(), P(r * 0.93, A[k + 1], -0.12, wob[k + 1]), P(r * 0.93, A[k], -0.12, wob[k])]
        m.quad(lo, [m.uv("plain", u, v) for u, v in ((0, 0), (1, 0), (1, 1), (0, 1))], L.shade(C(150, 120, 92), 0.9), out=polar(1, (A[k] + A[k + 1]) / 2))


def lily_pads(kind):
    m = Mesh(ground=(-9, -8, 1), height=(0, 1, 0), seed=95 + kind)
    green, green2, olive = C(104, 168, 84), C(130, 186, 92), C(150, 176, 84)
    if kind == 0:
        pad(m, (-0.55, 0.45), 3.1, 0.7, 14, green, lip=0.26)
        big = m.done("Pad")
        m = Mesh(ground=(-9, -8, 1), height=(0, 1, 0), seed=97)
        pad(m, (2.85, -1.55), 1.15, 2.6, 8, green2, lip=0.10, z=0.02)
        pad(m, (0.85, -3.15), 0.80, 4.4, 7, olive, lip=0.08)
        return [("Pad", big, "props", {"collide": True, "note": "the big pad can be stood on"}), ("Small", m.done("Small"), "props", {})]
    pad(m, (0.75, 0.75), 2.35, 3.9, 11, green2, lip=0.18)
    big = m.done("Pad")
    m = Mesh(ground=(-9, -8, 1), height=(0, 1, 0), seed=98)
    pad(m, (-2.55, -1.05), 1.35, 5.6, 8, green, lip=0.12)
    f = Vector((-0.75, -2.35, 0.05))
    m.soft = True
    for ring, (n, ln, w, el, col) in enumerate(((7, 1.10, 0.62, 0.42, C(246, 150, 186)), (5, 0.86, 0.50, 0.95, C(252, 196, 214)))):
        for k in range(n):                                       # cupped petals: a folded kite each
            a = 2 * math.pi * (k + 0.5 * ring) / n + 0.2
            d = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
            s = Vector((-math.sin(a), math.cos(a), 0))
            b, tip = f + d * 0.10, f + d * ln + Vector((0, 0, 0.12))
            mid = f + d * ln * 0.55 - Vector((0, 0, 0.06))
            c2 = lambda co, nn, col=col: L.mix(C(255, 240, 226), col, min(1, (co - f).length / 0.9))                 # noqa: E731
            for sg in (-1, 1):
                m.quad([b, mid, tip, mid + s * sg * w / 2 + Vector((0, 0, 0.10))][0:4], [m.uv("petal", 0.5, 0), m.uv("petal", 0.5, 0.5), m.uv("petal", 0.5, 1), m.uv("petal", 0.5 + 0.4 * sg, 0.5)],
                       c2, out=UP - d * 0.4)
    m.soft = False
    m.lathe([(0.22, 0.10), (0.26, 0.34), (0, 0.42)], 5, C(252, 206, 84), centre=f, smooth=False)
    return [("Pad", big, "props", {"collide": True, "note": "the big pad can be stood on"}), ("Flower", m.done("Flower"), "props", {"double": True})]


# ------------------------------------------------------------------------------------------------ giant pumpkin

def giant_pumpkin():
    m = Mesh(ground=(0, 4.0, 0.68), height=(0, 16, 0.08), seed=101)
    ORANGE, DEEP = C(246, 146, 52), C(214, 104, 44)
    ribs, per = 11, 2
    N = ribs * per
    th = [2 * math.pi * (k - 0.5) / N - math.pi / 2 for k in range(N)]        # odd ribs: a full rib faces the front
    prof = [(5.6, -0.3), (8.0, 2.0), (8.85, 5.2), (8.3, 9.0), (5.9, 12.0), (2.3, 12.9)]
    outer, inner = [], []
    for j, (r, z) in enumerate(prof):
        o, i_ = [], []
        for k, t in enumerate(th):
            valley = k % per == 0
            f = 0.90 if valley else 1.0
            lop = 1 + 0.03 * math.sin(t + 0.6)
            q = r * f * lop
            o.append(polar(q, t, z - (0.35 if valley and j > 3 else 0) + 0.25 * math.sin(2 * t) * (j > 2)))
            i_.append(polar(max(1.6, (r - 1.0) * 0.96 * lop), t, max(0.25, z - (0.7 if j > 3 else 0))))
        outer.append(o)
        inner.append(i_)
    # door: 2 x 2 cells at the front, reshaped to a round-topped opening about 4.6 wide and 7 high
    kc = next(k for k in range(N) if abs(math.atan2(math.sin(th[k] + math.pi / 2), math.cos(th[k] + math.pi / 2))) < 1e-6 or
              abs((th[k] + th[(k + 1) % N]) / 2 + math.pi / 2) < 1e-6)
    hole = {(j, k % N) for j in (0, 1) for k in (kc - 1, kc, kc + 1)}
    L_, R_ = (kc - 1) % N, (kc + 2) % N
    for G in (outer, inner):
        for k, x in ((L_, -2.25), (kc, -0.95), ((kc + 1) % N, 0.95), (R_, 2.25)):
            for j in (0, 1, 2):
                p = G[j][k]
                p.x = x * (1.0 if j < 2 else 0.92)
                if j == 2:
                    p.z = 7.0 if k in (kc, (kc + 1) % N) else 5.7
    flesh = C(250, 200, 112)
    skin = lambda co, n: L.mix(DEEP, ORANGE, max(0, min(1, 0.35 + 0.6 * co.z / 12)))               # noqa: E731
    O, I = shell(m, N, outer, inner, hole, skin, lambda co, n: L.mix(L.shade(flesh, 0.80), flesh, co.z / 12), flesh,
                 tile_out="pumpkin", tile_in="plain", ribs=per, smooth=True)
    m.quad([p.co.copy() for p in I[-1]], [m.uv("plain", 0.5, 0.5)] * N, L.shade(flesh, 0.6), out=-UP)       # ceiling
    fl = [Vector((p.co.x, p.co.y, 0.25)) for p in I[0]]
    m.soft = True
    m.quad(fl, [m.uv("plain", 0.5 + p.x / 20, 0.5 + p.y / 20) for p in fl], C(236, 178, 104), out=UP)
    m.soft = False
    c_top = Vector((0, 0, 12.3))
    for k in range(N):                                           # dimple under the stem
        k2 = (k + 1) % N
        m.quad([O[-1][k].co.copy(), O[-1][k2].co.copy(), c_top], [m.uv("pumpkin", 0.2, 0.9), m.uv("pumpkin", 0.8, 0.9), m.uv("pumpkin", 0.5, 1)], DEEP, out=UP, smooth=False)
    stem = [Vector((0, 0, 11.9)), Vector((0.1, 0.1, 13.6)), Vector((0.75, 0.0, 15.1)), Vector((2.1, -0.35, 15.7))]
    m.tube(stem, [1.75, 1.0, 0.78, 0.86], 6, C(134, 150, 78), around=0.5, cap1=C(196, 196, 128), smooth=False)
    # one thick timber frame that follows the edge of the opening, and a step
    kr = (kc + 1) % N
    path = [outer[0][L_], outer[1][L_], outer[2][L_], outer[2][kc], outer[2][kr], outer[2][R_], outer[1][R_], outer[0][R_]]
    path = [Vector(p) for p in path]
    path[0].z = path[-1].z = -0.25
    sec = []
    for i, p in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
        t = Vector((b.x - a.x, 0, b.z - a.z)).normalized()
        o_ = Vector((-t.z, 0, t.x))                              # away from the opening
        if o_.dot(Vector((p.x, 0, p.z - 3.2))) < 0:
            o_ = -o_
        f_ = Vector((0, -0.62, 0))
        w0, w1 = 0.16, 0.74 + 0.05 * math.sin(i * 2.3)
        back = Vector((0, 0.75, 0))
        sec.append((p - o_ * w0 + f_, p + o_ * w1 + f_ * 0.9, p + o_ * w1 + back, p - o_ * w0 + back))
    for i in range(len(sec) - 1):
        A, B = sec[i], sec[i + 1]
        c_ = sum(A + B, Vector((0, 0, 0))) / 8
        tl = "wood%d" % (i % 4)
        uv4 = [m.uv(tl, 0.1, 0), m.uv(tl, 0.42, 0), m.uv(tl, 0.42, 1), m.uv(tl, 0.1, 1)]
        for k in range(3):
            k2 = (k + 1) % 4
            col = OAK_LT if k == 0 else OAK
            m.quad([A[k], B[k], B[k2], A[k2]], uv4, col, out=(A[k] + B[k] + B[k2] + A[k2]) / 4 - c_)
        m.quad([A[3], B[3], B[0], A[0]], uv4, L.shade(OAK, 0.85), out=(A[3] + B[3] + B[0] + A[0]) / 4 - c_)
    m.block((0, outer[0][kc].y - 0.95, 0.12), (4.9, 1.9, 0.62), STONE, mode=1, jit=0.10, bev=0.14)
    vine = C(104, 146, 66)
    m.tube([(0.4, -0.6, 12.9), (2.6, -3.4, 12.75), (4.3, -6.2, 10.3), (5.1, -7.3, 6.6)], [0.26, 0.22, 0.18, 0.08], 4, vine, tile="plain", smooth=True)
    for p, a_, ln, nn in ((Vector((2.5, -3.2, 13.0)), -0.35, 4.6, (0.30, -0.35, 1)), (Vector((4.6, -6.6, 10.0)), -1.15, 3.7, (0.55, -0.75, 0.75)),
                          (Vector((-0.5, -0.4, 13.1)), 3.5, 4.4, (-0.25, -0.25, 1))):
        broad_leaf(m, p, a_, ln, nn, L.mix(TURF, TURF_LT, 0.25))
    return [("Body", m.done("Body"), "props", {"collide": True, "note": "PreciseConvexDecomposition keeps the door open; door about 4 wide, 6 high inside the frame"})]


# ------------------------------------------------------------------------------------------------ sunflowers

def sunflower_clump():
    m = Mesh(ground=(0, 2.5, 0.72), height=(0, 8, 0.10), seed=111)
    rng = m.rng
    PET, PET2 = C(255, 206, 62), C(244, 162, 44)
    for (x, y, h, r, yaw, pitch) in ((0.15, 0.35, 7.0, 1.22, 6, 14), (-1.05, -0.35, 5.3, 1.05, -14, 20), (1.15, -0.55, 4.3, 0.95, 18, 24)):
        b = Vector((x * 0.55, y * 0.6, -0.15))
        R = Matrix.Rotation(math.radians(yaw), 3, "Z") @ Matrix.Rotation(math.radians(90 - pitch), 3, "X")     # +Z of the head -> -Y, looking a bit up
        c = Vector((x, y - 0.10, h))
        fwd = R @ UP
        neck = c - fwd * 0.22
        m.tube([b, b.lerp(neck, 0.5) + Vector((-x * 0.12, 0.10, 0)), neck], [0.13, 0.10, 0.09], 3, C(108, 150, 62), tile="plain", smooth=False)
        n = 11
        off = rng.uniform(0, 1)
        for k in range(n):                                       # broad petals: a kite each, alternating tone and tilt
            t = 2 * math.pi * (k + off) / n
            d = Vector((math.cos(t), math.sin(t), 0))
            s = Vector((-d.y, d.x, 0))
            q = r * rng.uniform(0.92, 1.08)
            lift = 0.10 if k % 2 else -0.06
            pts = [d * r * 0.36, d * q * 0.68 - s * 0.25 * r + UP * lift, d * q + UP * lift * 0.5, d * q * 0.68 + s * 0.25 * r + UP * lift]
            m.quad([c + R @ p for p in pts], [m.uv("petal", 0.5, 0), m.uv("petal", 0.1, 0.6), m.uv("petal", 0.5, 1), m.uv("petal", 0.9, 0.6)],
                   lambda co, nn, c=c, r=r, k=k: L.mix(PET2, PET if k % 2 else L.mix(PET, CREAM, 0.12), min(1, ((co - c).length / r - 0.3) * 1.8)), out=fwd)
        m.disc(c + fwd * 0.03, r * 0.47, 7, lambda co, nn, c=c, r=r: L.mix(C(112, 66, 40), C(176, 112, 54), min(1, (co - c - fwd * 0.03).length / (r * 0.47))),
               R=R, out=fwd, dome=0.16, tile="moss", smooth=True)
        m.disc(c - fwd * 0.13, r * 0.68, 9, C(226, 140, 44), R=R, out=fwd, dome=0.02, smooth=False)            # closes the gaps between petals
        m.disc(c - fwd * 0.17, r * 0.60, 5, TURF, R=R, out=-fwd, dome=-0.16, smooth=True)
        for f, a in ((0.34, yaw / 57 + 0.4), (0.56, yaw / 57 + 3.4)):                                     # single-skin leaves (DoubleSided)
            p = b.lerp(neck, f)
            dd = Vector((math.cos(a), math.sin(a) - 0.35, 0.30)).normalized()
            ss_ = Vector((-dd.y, dd.x, 0)).normalized()
            ln = 1.45 * r
            mid, tip = p + dd * ln * 0.5, p + dd * ln - Vector((0, 0, 0.45))
            for sg in (-1, 1):
                m.quad([p, mid, tip, mid + ss_ * sg * 0.52 * r + Vector((0, 0, 0.12))], [m.uv("petal", 0.5, 0), m.uv("petal", 0.5, 0.5), m.uv("petal", 0.5, 1), m.uv("petal", 0.5 + 0.4 * sg, 0.5)],
                       L.mix(TURF, TURF_LT, 0.25), out=UP)
    m.tuft((0, -0.35, 0), n=5, h=1.5, spread=0.5, w=0.14)
    return [("Body", m.done("Body"), "props", {"collide": False, "double": True})]


# ------------------------------------------------------------------------------------------------ registry

BUILD = {   # name: (builder, triangle limit, size asked W x H x D)
    "WishingWell": (wishing_well, 600, (8, 9, 8)), "SpringMound": (spring_mound, 600, (7, 2, 7)),
    "WorldChest": (world_chest, 600, (3, 2.5, 2)), "Signpost": (signpost, 600, (5, 12, 2)),
    "StandingStoneA": (lambda: standing_stone(0), 600, (4, 10, 3)), "StandingStoneB": (lambda: standing_stone(1), 600, (4, 10, 3)),
    "StandingStoneC": (lambda: standing_stone(2), 600, (4, 10, 3)), "HollowStump": (hollow_stump, 600, (9, 7, 9)),
    "MushroomLog": (mushroom_log, 600, (12, 4, 4)), "BrokenCart": (broken_cart, 600, (12, 6, 8)),
    "BrokenWallA": (lambda: broken_wall(0), 600, (12, 4, 3)), "BrokenWallB": (lambda: broken_wall(1), 600, (12, 4, 3)),
    "Beehive": (beehive, 600, (3, 5, 3)), "LaceFalls": (lace_falls, 700, (6, 28, 3)),
    "Willow": (willow, 1400, (26, 34, 26)), "LilyPadsA": (lambda: lily_pads(0), 160, (8, 1, 8)),
    "LilyPadsB": (lambda: lily_pads(1), 160, (8, 1, 8)), "GiantPumpkin": (giant_pumpkin, 700, (18, 16, 18)),
    "SunflowerClump": (sunflower_clump, 240, (4, 8, 4)),
}
IMG = {"props": M3.props_atlas, "lace": M3.lace_texture, "foam": V.foam_atlas, "mist": V.foam_atlas, "leaf_birch": V.leaf_atlas,
       "willow": M3.willow_atlas}
SETUP = {"props": "TextureID only (keeps vertex shading)", "vc": "vertex colour only",
         "lace": "SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency", "foam": "SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency",
         "mist": "SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency",
         "leaf_birch": "SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency, DoubleSided",
         "willow": "SurfaceAppearance ColorMap=TextureID, AlphaMode=Transparency, DoubleSided"}
CUTOUT, BLEND = ("leaf_birch", "willow"), ("lace", "foam", "mist")
USES_VC = ("props", "vc")


def export_material(key):
    m = bpy.data.materials.get("x_" + key)
    if m:
        return m
    m = bpy.data.materials.new("x_" + key)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.9
    if key == "vc":
        return m
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = IMG[key]()
    nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    if key in BLEND:
        nt.links.new(tx.outputs["Alpha"], bsdf.inputs["Alpha"])
        m.surface_render_method = "BLENDED"
    elif key in CUTOUT:
        gt = nt.nodes.new("ShaderNodeMath")
        gt.operation = "GREATER_THAN"
        gt.inputs[1].default_value = 0.5
        nt.links.new(tx.outputs["Alpha"], gt.inputs[0])
        nt.links.new(gt.outputs[0], bsdf.inputs["Alpha"])
        m.surface_render_method = "DITHERED"
    return m


def wipe(keep=()):
    for o in list(bpy.data.objects):
        if o.name not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)


def export(name, out_dir):
    wipe()
    fn, limit, want = BUILD[name]
    parts = fn()
    objs, info = [], []
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for pname, ob, key, opt in parts:
        old = bpy.data.meshes.get(pname)
        if old is not None and old != ob.data:
            old.name = pname + "_src"
        ob.name = ob.data.name = pname
        me = ob.data
        me.materials.clear()
        if key not in USES_VC:
            for ca in list(me.color_attributes):
                me.color_attributes.remove(ca)
        me.materials.append(export_material(key))
        me.calc_loop_triangles()
        cs = [v.co for v in me.vertices]
        mn = Vector([min(c[i] for c in cs) for i in range(3)])
        mx = Vector([max(c[i] for c in cs) for i in range(3)])
        lo = Vector([min(a, b) for a, b in zip(lo, mn)])
        hi = Vector([max(a, b) for a, b in zip(hi, mx)])
        r2 = lambda *a: [round(q, 2) for q in a]                                                 # noqa: E731
        d = {"part": pname, "material": key, "tris": len(me.loop_triangles), "size": r2(mx.x - mn.x, mx.z - mn.z, mx.y - mn.y),
             "min": r2(-mx.x, mn.z, mn.y), "collision": bool(opt.get("collide")), "doubleSided": bool(opt.get("double")), "roblox": SETUP[key]}
        if opt.get("note"):
            d["note"] = opt["note"]
        if min(t.area for t in me.loop_triangles) < 1e-6:
            print("WARN degenerate triangle in", name, pname)
        info.append(d)
        objs.append(ob)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_vertex_color="ACTIVE",
                              export_normals=True, export_image_format="AUTO")
    t = sum(i["tris"] for i in info)
    sz = [round(hi.x - lo.x, 2), round(hi.z - lo.z, 2), round(hi.y - lo.y, 2)]
    print("EXPORT %-15s tris=%4d / %4d %s size=%s want=%s min_z=%.2f" % (name, t, limit, "" if t <= limit else "OVER", sz, want, lo.z))
    return {"file": name + ".glb", "pivot": "origin = ground centre", "tris": t, "limit": limit, "size": sz, "front": "-Z after import", "parts": info}


# ------------------------------------------------------------------------------------------------ pictures (from the GLBs)

def view_material(key, double):
    nm = "v_%s%d" % (key, double)
    m = bpy.data.materials.get(nm)
    if m:
        return m
    if key == "vc":
        m = K.render_material().copy()
        m.name = nm
    else:
        m = V.tex_material(nm, IMG[key](), alpha_clip=key in CUTOUT, blend=key in BLEND, use_vc=key == "props", rough=0.9 if key == "props" else 0.6,
                           tint=(0.96, 1.0, 0.80) if key == "leaf_birch" else None)
    m.use_backface_culling = not double                            # as in Roblox: a flipped face shows as a hole
    return m


def load(name, man, out_dir):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(out_dir, man[name]["file"]))
    obs = [o for o in bpy.data.objects if o not in before]
    info = {p["part"]: p for p in man[name]["parts"]}
    out = []
    for o in obs:
        if o.type != "MESH":
            continue
        p = info[o.data.name.split(".")[0]]
        if o.data.color_attributes:
            o.data.color_attributes[0].name = "Col"
        o.data.materials.clear()
        o.data.materials.append(view_material(p["material"], p["doubleSided"]))
        out.append(o)
    return out


def stage(res, samples=48):
    scene = bpy.context.scene
    V.world_v3(scene, sun_dir=(0.50, -0.62, 0.55), sun_energy=3.0)
    scene.eevee.taa_render_samples = samples
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    return scene


def ground(r=240):
    g = V.ground_disc(r=r, step=5)
    for v in g.data.vertices:
        v.co.z *= 0.25 if v.co.y < 30 else 0.15
    g.data.materials.append(view_material("vc", True))
    return g


def shot(scene, path, objs, az=-32, el=20, lens=60, pad=1.07):
    """Three-quarter view that frames objs (azimuth from the front, to the viewer's left for negative values)."""
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    mn = Vector([min(p[i] for p in pts) for i in range(3)])
    mx = Vector([max(p[i] for p in pts) for i in range(3)])
    mid = (mn + mx) / 2
    a, e = math.radians(az), math.radians(el)
    d = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
    cam = K.camera(scene, mid + d * 50, mid, lens=lens)
    scene.camera = cam
    bpy.context.view_layer.update()
    asp = scene.render.resolution_x / scene.render.resolution_y
    th = math.tan(cam.data.angle_x / 2)
    inv = cam.matrix_world.to_3x3().transposed()
    dist = max(max(abs((inv @ (p - mid)).x) / th, abs((inv @ (p - mid)).y) / (th / asp)) + (inv @ (p - mid)).z for p in pts) * pad
    cam.location = mid + d * dist
    cam.data.clip_start = 0.05
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def render_one(name, man, out_dir, pic_dir, extra=()):
    if "ground" in bpy.data.objects and "sun" in bpy.data.objects:   # the stage is shared by all models of this run
        wipe(keep=("ground", "sun"))
        scene = bpy.context.scene
    else:
        wipe()
        scene = stage((1100, 900) if not DRAFT else (825, 675), samples=48 if not DRAFT else 12)
        ground().name = "ground"
    objs = load(name, man, out_dir)
    if name == "WorldChest" and OPEN:                            # the lid swung back 100 degrees round its hinge
        o = next(o for o in objs if o.data.name.startswith("Lid"))
        cs = [v.co for v in o.data.vertices]
        h = Matrix.Translation((0, max(c.y for c in cs), min(c.z for c in cs)))
        o.matrix_world = h @ Matrix.Rotation(math.radians(-100), 4, "X") @ h.inverted()
        name = "WorldChest-open"
    foc = [o for o in objs if o.data.name.split(".")[0] not in ("Mist",)]
    if name == "LaceFalls":                                        # a plain rock wall behind it, render only
        m = Mesh(ground=(0, 3, 0.7), height=(0, 28, 0.1), seed=4)
        for i, x in enumerate((-9, -3.2, 2.8, 9)):
            m.block((x, 3.0 + 0.4 * (i % 2), 13.6 - 0.4 * i), (6.3, 3.4, 27.8), L.shade(STONE_DK, 0.92), tile="rock%d" % (i % 2), mode=1, bev=0.5, top_col=TURF)
        b = m.done("wall")
        b.data.materials.append(view_material("props", False))
    shot(scene, os.path.join(pic_dir, name + ".png"), foc)
    for tag, az, el in extra:
        shot(scene, os.path.join(pic_dir, name + "-" + tag + ".png"), foc, az=az, el=el)
    print("RENDER", name)


OPEN = bool(os.environ.get("G_OPEN"))
DRAFT = bool(os.environ.get("G_DRAFT"))
ROWS = [["Beehive", "WorldChest", "Signpost", "SpringMound", "WishingWell", "SunflowerClump", "LilyPadsA", "LilyPadsB"],
        ["StandingStoneA", "StandingStoneB", "StandingStoneC", "HollowStump", "MushroomLog", "BrokenCart", "BrokenWallA", "BrokenWallB"],
        ["LaceFalls", "Willow", "GiantPumpkin"]]


def label(text, loc, size):
    cu = bpy.data.curves.new("t", "FONT")
    cu.body = text
    cu.align_x = "CENTER"
    cu.size = size
    o = bpy.data.objects.new("t", cu)
    o.location = loc
    o.rotation_euler = (math.radians(68), 0, 0)
    bpy.context.scene.collection.objects.link(o)
    o.visible_shadow = False
    m = bpy.data.materials.get("ink") or bpy.data.materials.new("ink")
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = 1.0
    b.inputs["Specular IOR Level"].default_value = 0.0
    b.inputs["Base Color"].default_value = (0.0, 0.008, 0.0, 1)
    cu.materials.append(m)


def sheet(man, out_dir, pic_dir):
    """Rows of all models, each row with the 5.2-stud figure; stacked into one picture."""
    import numpy as np
    W = 2400
    strips = []
    for ri, row in enumerate(ROWS):
        row = [n for n in row if n in man]
        wipe()
        gap = 2.2 if ri < 2 else 4.0
        x = 0.0
        place = []
        for n in ["Figure"] + row:
            w = 4.0 if n == "Figure" else man[n]["size"][0]
            place.append((n, x + w / 2, w))
            x += w + gap
        total = x - gap
        hmax = max([5.2] + [man[n]["size"][1] for n in row])
        ow = total + 3.0
        oh = hmax * 0.95 + 7.5
        scene = stage((W, int(W * oh / ow)))
        scene.view_settings.exposure = 0.0
        ground()
        for n, cx, w in place:
            X = cx - total / 2
            if n == "Figure":
                f = K.scale_figure()
                f.location = (X, 0, 0)
                f.rotation_euler = (0, 0, math.pi)
                f.data.materials.append(view_material("vc", False))
                f.rotation_euler = (0, 0, math.radians(-25))
                label("5.2 studs", (X, -8.6 if ri < 2 else -11.5, 0.35), 0.95 if ri < 2 else 1.2)
                continue
            for o in load(n, man, out_dir):
                o.location = Vector((X, 0, 0))
                o.rotation_mode = "XYZ"
                o.rotation_euler = (0, 0, math.radians(-22 if w < 9 else -10 if ri < 2 else -14))
            label("%s  %d" % (n, man[n]["tris"]), (X, -8.6 if ri < 2 else -11.5, 0.35), (0.78 if w > 5 or ri == 0 else 0.56) if ri < 2 else 1.2)
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        scene.collection.objects.link(cam)
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ow
        cam.data.clip_end = 900
        e = math.radians(16)
        c = Vector((0, 0, hmax * 0.46 - 0.9))
        cam.location = c + Vector((0, -math.cos(e), math.sin(e))) * 200
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        p = os.path.join(pic_dir, "_row%d.png" % ri)
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(p)
        a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(a)
        strips.append(a.reshape(im.size[1], im.size[0], 4))
        bpy.data.images.remove(im)
        os.remove(p)
    full = np.concatenate(strips[::-1], axis=0)
    im = bpy.data.images.new("sheet", full.shape[1], full.shape[0], alpha=True)
    im.pixels.foreach_set(full.ravel())
    im.filepath_raw = os.path.join(pic_dir, "_lineup.png")
    im.file_format = "PNG"
    im.save()
    print("SHEET", im.filepath_raw)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out_dir, pic_dir, mode = os.path.abspath(args[0]), os.path.abspath(args[1]), args[2].split("+")
    names = [n for n in args[3:] if "=" not in n] or list(BUILD)
    extra = []
    for a in args[3:]:                                            # view=tag,azimuth,elevation
        if a.startswith("view="):
            t, az, el = a[5:].split(",")
            extra.append((t, float(az), float(el)))
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(pic_dir, exist_ok=True)
    L.reset(0)
    V.TEX_DIR = os.path.join(out_dir, "tex")
    mp = os.path.join(out_dir, "manifest.json")
    man = json.load(open(mp)) if os.path.exists(mp) else {}
    if "export" in mode:
        for n in names:
            man[n] = export(n, out_dir)
        man = {n: man[n] for n in BUILD if n in man}
        json.dump(man, open(mp, "w"), indent=1)
    V.TEX_DIR = None
    if "render" in mode:
        for n in names:
            render_one(n, man, out_dir, pic_dir, extra)
    if "sheet" in mode:
        sheet(man, out_dir, pic_dir)


if __name__ == "__main__":
    main()
