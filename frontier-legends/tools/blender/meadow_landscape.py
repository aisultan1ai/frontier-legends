"""Meadow Fields (zone Place) terrain: heights, water depth, materials and features, from H's
concepts/25-town/portal-hub/v3-zones/meadow-phase1/MEADOW-HEIGHTMAP-SPEC.md and meadow_phase1.json.

    PYTHONPATH=<numpy + PIL> python3 tools/blender/meadow_landscape.py <out data dir>

Plain numpy (no Blender): writes _h.npy (terrain top y per 4-stud cell), _wd.npy (water depth, studs), _mat.npy and
Meadow.json (features, checks) into <out data dir>. meadow_pack.py turns them into band scripts; meadow_render.py
renders the review views in Blender.

Grid: X and Z from -700 to 700, 4-stud cells (350 x 350); row = Z (north, -Z, at row 0), col = X. Heights are the
absolute terrain top y on the hub datum (base ground top y 2).

Water and voxels: a Roblox voxel holds one material, so water can't share a voxel with ground. Every water surface is
at 4k - 1 over a bed at 4k - 4 (3 deep; the ditch and gully brook: bed 4k, surface 4k + 2; the marsh 4k + 1), so the stream is a stair of pools and
short cascades. Banks next to water are kept at least 0.5 above its surface.

Markers win: each marker of meadow_phase1.json gets a flat, feathered disc at its listed y (spawn rings at Radius + 6,
event sites at Radius, others 6), after all the shaping, so every marker is within +-0.25 of its y and dry.
"""

import json
import math
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SPEC_DIR = os.path.join(ROOT, "concepts/25-town/portal-hub/v3-zones/meadow-phase1")
MARK = json.load(open(os.path.join(SPEC_DIR, "meadow_phase1.json")))

HALF, CELL = 700.0, 4.0
N = int(2 * HALF / CELL)                  # 350
Y0 = -16.0
MATS = {"Grass": 0, "LeafyGrass": 1, "Ground": 2, "Sand": 3, "Mud": 4, "Rock": 5, "Cobblestone": 6, "Salt": 7}
c = (np.arange(N) + 0.5) * CELL - HALF
X, Z = np.meshgrid(c, c)                  # [row = Z, col = X]
RNG = np.random.default_rng(2026)


def ss(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def noise(scale, seed):
    """Smooth value noise in -1..1 with features about `scale` studs across."""
    r = np.random.default_rng(seed)
    n = max(3, int(2 * HALF / scale) + 3)
    g = r.uniform(-1, 1, (n, n)).astype(np.float32)
    im = Image.fromarray(g, mode="F").resize((N + 2 * (N // n + 1), N + 2 * (N // n + 1)), Image.BICUBIC)
    a = np.asarray(im)[N // n + 1: N // n + 1 + N, N // n + 1: N // n + 1 + N]
    return np.clip(a / max(1e-6, np.abs(a).max()), -1, 1)


def box_blur(a, r):
    """Mean over a (2r+1)^2 box, edges clamped."""
    p = np.pad(a, r, mode="edge")
    cs = np.cumsum(np.cumsum(p, 0), 1)
    cs = np.pad(cs, ((1, 0), (1, 0)))
    k = 2 * r + 1
    return (cs[k:, k:] - cs[:-k, k:] - cs[k:, :-k] + cs[:-k, :-k]) / (k * k)


def seg_dist(px, pz, pts):
    """Distance from every cell to a polyline, plus the arc-length position (studs) of the nearest point."""
    best = np.full(px.shape, 1e9)
    arc = np.zeros(px.shape)
    s0 = 0.0
    for (ax, az), (bx, bz) in zip(pts[:-1], pts[1:]):
        vx, vz = bx - ax, bz - az
        L2 = vx * vx + vz * vz
        t = np.clip(((px - ax) * vx + (pz - az) * vz) / L2, 0, 1)
        d = np.hypot(px - (ax + vx * t), pz - (az + vz * t))
        m = d < best
        best[m] = d[m]
        arc[m] = s0 + t[m] * math.sqrt(L2)
        s0 += math.sqrt(L2)
    return best, arc


def ell(cx, cz, rx, rz, rot=0.0):
    ca, sa = math.cos(rot), math.sin(rot)
    u = ((X - cx) * ca + (Z - cz) * sa) / rx
    v = (-(X - cx) * sa + (Z - cz) * ca) / rz
    return np.hypot(u, v)


# ------------------------------------------------------------------ the v3 graph (zones_v3.py, meadow)
NODES = {"portal": (0, 365), "ws_meadow": (45, 330), "cross": (0, 260), "peddler": (-70, 300), "stones": (110, 300),
         "b1": (30, 180), "bridge": (-170, 170), "bowl": (-40, 60), "ws_bowl": (40, 110), "ruin": (70, 20),
         "pond": (-150, 0), "farm": (250, 150), "ws_farm": (190, 210), "orchard": (310, 250), "wheat": (220, -60),
         "b2": (20, -90), "mill": (60, -250), "ws_mill": (0, -215), "miller": (110, -220), "view_mill": (230, -260),
         "king": (-110, -80), "falls": (-300, 70), "wood": (-250, -40), "ws_hills": (-215, -90), "oak": (-300, -230),
         "view_oak": (-190, -180)}
PATHS = [("road", "portal", "cross", "b1", "bowl", "b2", "mill"),
         ("trail", "ws_meadow", "cross"), ("trail", "cross", "peddler"), ("trail", "cross", "stones", "farm"),
         ("trail", "peddler", "bridge"), ("trail", "bridge", "bowl"), ("trail", "bridge", "falls", "wood", "oak", "mill"),
         ("trail", "bridge", "pond", "bowl"), ("trail", "ws_bowl", "b1"), ("trail", "bowl", "ruin", "wheat"),
         ("trail", "farm", "ws_farm"), ("trail", "farm", "orchard"), ("trail", "farm", "wheat", "miller", "mill"),
         ("trail", "mill", "ws_mill"), ("trail", "miller", "view_mill"), ("trail", "oak", "view_oak", "king", "bowl"),
         ("trail", "wood", "ws_hills"), ("trail", "wood", "pond")]
WOODS = [(-330, 230, 60, 90), (330, -40, 50, 110), (-200, -300, 70, 50), (120, 330, 70, 40)]

# stream: falls lip -> cascade -> ford -> bridge, then round the bowl's west ramp into the pond
STREAM = [(-306, 66), (-286, 80), (-262, 96), (-232, 120), (-204, 146), (-170, 170), (-184, 128), (-190, 84),
          (-182, 40), (-166, 12)]
# surface levels (4k - 1) by arc position along STREAM: the falls pool, the cascade, then pools down to the pond
STREAM_STEPS = [(0, 27), (22, 23), (34, 15), (48, 11), (62, 7), (96, 3), (150, -1), (215, -1), (262, -5)]
POND = dict(c=(-150, 0), a=25.0, b=17.5, rot=math.radians(-20), bed=-8.0, surf=-5.0)
DITCH = [(232, 140), (190, 124), (150, 110), (105, 90), (60, 72), (20, 92), (-8, 104)]
MARSH = dict(c=(-14, 106), r=11.0)
GULLY = dict(z=-150.0, x0=-50.0, x1=90.0, w=20.0, depth=12.0)


def markers():
    """(name, x, y, z, flat radius)"""
    out = []
    M = MARK
    for t in M["travel"]:
        out.append((t["name"], t["pos"][0], t["pos"][1], t["pos"][2], 12 if t["name"].startswith("Portal") else 6))
    for w in M["waystones"]:
        out.append((w["id"], w["pos"][0], w["pos"][1], w["pos"][2], 8))
    for cpt in M["camp"]:
        out.append((cpt["name"], cpt["pos"][0], cpt["pos"][1], cpt["pos"][2], 8))
    for n in M["npcs"]:
        out.append((n["npc"], n["pos"][0], n["pos"][1], n["pos"][2], 5))
    for s in M["spawns"]:
        out.append((s["name"], s["pos"][0], s["pos"][1], s["pos"][2], s["Radius"] + 6))
    for e in M["event_sites"]:
        out.append(("event", e["pos"][0], e["pos"][1], e["pos"][2], e["Radius"]))
    for h in M["herbs"]:
        out.append(("herb", h["pos"][0], h["pos"][1], h["pos"][2], 4))
    return out


def build():
    n1, n2, n3 = noise(160, 1), noise(60, 2), noise(26, 3)
    R = np.maximum(np.abs(X), np.abs(Z))
    h = 2.0 + 0.9 * n1 + 0.35 * n2

    # ---------------- backdrop rims (players never pass 470): rise so the +-700 cut is never seen from inside
    south = 18.0 * ss(400, 700, Z) * (1 + 0.15 * n1)
    east = 40.0 * ss(430, 690, X) * (1 + 0.2 * n2)
    west = 60.0 * ss(-420, -690, X) * (1 + 0.12 * n1)
    north_back = 10.0 + 54.0 * ss(-420, -690, Z) * (1 + 0.12 * n2)
    rim = 66.0 + 6 * n2                                    # the outermost crest all round
    edge = ss(630, 680, R)

    # ---------------- Slime Bowl: floor -6 inside e 0.62, cosine ramp to the rim (max slope ~13 deg)
    eb = ell(-40, 60, 190, 140)
    tb = np.clip((eb - 0.62) / 0.38, 0, 1)
    bowl = -6.0 + 8.0 * (1 - np.cos(np.pi * tb)) / 2
    h = np.where(eb < 1.0, np.minimum(h, bowl + 0.25 * n3 * (eb > 0.62)), h)

    # ---------------- farm rise: plateau 8, barn pad 50 x 40 flat, falling back to 2 (orchard steps on the SE)
    ef = ell(235, 160, 80, 70)
    h = h + 6.0 * (1 - ss(0.8, 1.45, ef))
    pad = (np.abs(X - 250) < 29) & (np.abs(Z - 150) < 24)
    h[pad] = 8.0
    orch = ell(305, 255, 40, 34) < 1
    h[orch] = np.minimum(h[orch], 2.0 + 3.0 * np.round(ss(1.0, 0.2, ell(305, 255, 40, 34)[orch]) * 2) / 2)

    # ---------------- wheat sea: soft 2-4 waves
    ew = ell(220, -60, 120, 75)
    h = np.where(ew < 1.2, h + (1.0 + 1.0 * np.sin(X / 23.0 + Z / 41.0) * np.cos(Z / 31.0)) * (1 - ss(0.8, 1.2, ew)), h)

    # ---------------- West Hills: plateau 30 west of a rock scarp at x ~ -205 (z -150..230), gentle elsewhere
    xs = -205 + 5 * n2                                     # scarp line
    in_scarp_z = ss(-175, -150, Z) * (1 - ss(230, 255, Z))
    steep = ss(xs + 9, xs - 9, X)                          # ~60 deg over 18 studs
    soft = ss(xs + 70, xs - 50, X)
    lift = 28.0 * (steep * in_scarp_z + soft * (1 - in_scarp_z)) + 3.0 * n2 * ss(xs, xs - 40, X)
    h = np.where(lift > 0.3, np.maximum(h, 2.0 + lift), h)

    # ---------------- Mill Ridge: crest 52 along z -270 (x -150..300), front scarp z -150..-170, knoll flat 52
    ridge_x = ss(-230, -150, X) * (1 - ss(300, 380, X))
    wob = 9.0 * n1 + 3.0 * n2                              # the scarp line wanders +-12 so it never reads as a wall
    front = 2.0 + 24.0 * ss(-148 + wob, -172 + wob, Z)     # the scarp face
    up = 26.0 * ss(-172 + wob, -262, Z)                    # the climb to the crest
    back = (52.0 - 42.0 * ss(-280, -380, Z))               # back-slope down to ~10
    ridge = np.where(Z > -270, front + up, back) + 2.0 * n2 * ss(-160, -200, Z)
    h = h + np.maximum(0.0, ridge - 2.0) * ridge_x * ss(-138, -150, Z)
    knoll = np.hypot(X - 60, Z + 250)
    h = np.where(knoll < 40, h + (52.0 - h) * ss(40, 25, knoll), h)

    # ---------------- far backdrop + the outer crest
    h = h + np.maximum(np.maximum(south, east), west)
    h = np.where(Z < -280, np.maximum(h, north_back * ss(-300, -420, Z) + h * (1 - ss(-300, -420, Z))), h)
    h = h * (1 - edge) + np.maximum(h, rim) * edge

    # ---------------- Slime King hollow: flat ring r 30 at ~1, a rim 2-3 higher round it
    dk = np.hypot(X + 115, Z + 70)
    h = np.where(dk < 48, np.maximum(h, 3.8 * ss(48, 36, dk) + h * (1 - ss(48, 36, dk))), h)
    h = np.where(dk < 34, 0.9 + (h - 0.9) * ss(30, 34, dk), h)

    # ---------------- road gully (washed-out bridge) across the road at the scarp foot
    g = GULLY
    gx = ss(g["x0"] - 25, g["x0"], X) * (1 - ss(g["x1"], g["x1"] + 25, X))
    gz = np.abs(Z - g["z"])
    gully = (1 - ss(g["w"] / 2 - 2, g["w"] / 2 + 6, gz)) * gx
    h = h - g["depth"] * gully

    # ---------------- roads and trails: smooth the ground across them
    road = np.full(X.shape, 1e9)
    trail = np.full(X.shape, 1e9)
    for kind, *ids in PATHS:
        d, _ = seg_dist(X, Z, [NODES[i] for i in ids])
        if kind == "road":
            road = np.minimum(road, d)
        else:
            trail = np.minimum(trail, d)
    hb = box_blur(h, 3)
    on_path = np.minimum(road - 5, trail - 3)
    k = 1 - ss(0, 8, on_path)
    h = h * (1 - k * 0.8) + hb * k * 0.8

    # ---------------- water: stream pools, pond, ditch, marsh, gully brook
    wd = np.zeros(X.shape)
    surf = np.full(X.shape, -1e9)
    ds, arc = seg_dist(X, Z, STREAM)
    width = 4.0 + 3.0 * np.clip(arc / 260.0, 0, 1)         # half-width 4 at the falls -> 7 near the pond
    lvl = np.full(X.shape, STREAM_STEPS[0][1], float)
    for a0, l in STREAM_STEPS:
        lvl = np.where(arc >= a0, l, lvl)
    sw = ds < width
    surf = np.where(sw, lvl, surf)
    ep = ell(POND["c"][0], POND["c"][1], POND["a"], POND["b"], POND["rot"])
    surf = np.where(ep < 1, POND["surf"], surf)
    # the pond sits on a shelf in the bowl's west ramp: raise its surroundings above the water
    lip = POND["surf"] + 0.75
    h = np.where((ep >= 1) & (ep < 1.4), np.maximum(h, lip), h)
    fw = ss(2.1, 1.4, ep)
    h = np.where((ep >= 1.4) & (ep < 2.1), np.maximum(h, lip * fw + h * (1 - fw)), h)
    dd, darc = seg_dist(X, Z, DITCH)
    ditch = dd < 2.0
    dm = np.hypot(X - MARSH["c"][0], Z - MARSH["c"][1]) < MARSH["r"]
    gb = (gz < 3.0) & (gx > 0.9)

    water = sw | (ep < 1) | ditch | dm | gb
    # stream / pond: surface 4k-1, bed 3 below; ditch and gully brook: bed on a voxel line, 2 deep (1 read as dry
    # in Studio); the marsh stays 1 deep
    for msk, kind in ((sw | (ep < 1), "deep"), ((ditch | gb) & ~dm, 2.0), (dm, 1.0)):
        if kind == "deep":
            s = np.where(msk, surf, 0)
            bed = s - 3.0
        else:
            ground = np.where(msk, h, 0)
            bed = np.floor((ground - 1.0) / 4.0) * 4.0
            s = bed + kind
        surf = np.where(msk, s, surf)
        h = np.where(msk, bed, h)
    if True:  # the pond bed is a bowl, deeper in the middle
        h = np.where(ep < 1, np.minimum(h, POND["bed"]), h)
    wd = np.where(water, surf - h, 0.0)

    # banks: every dry cell next to water stands at least 0.5 above the highest neighbouring surface
    s_pad = np.where(water, surf, -1e9)
    nb = s_pad.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            nb = np.maximum(nb, np.roll(np.roll(s_pad, dy, 0), dx, 1))
    bank = (~water) & (nb > -1e8)
    h = np.where(bank, np.maximum(h, nb + 0.5), h)
    # second ring, softened
    nb2 = nb.copy()
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            nb2 = np.maximum(nb2, np.roll(np.roll(s_pad, dy, 0), dx, 1))
    ring2 = (~water) & (~bank) & (nb2 > -1e8)
    h = np.where(ring2, np.maximum(h, nb2 + 0.25), h)

    # ---------------- markers win: flat feathered discs at their listed y
    for name, mx, my, mz, rad in markers():
        if name == "event":          # event sites are areas: the terrain shapes them, their part y follows the ground
            continue
        d = np.hypot(X - mx, Z - mz)
        w = ss(rad + 8, rad, d)
        h = np.where(water, h, h * (1 - w) + my * w)
        dry = (d < rad) & water
        if dry.any():
            water[dry] = False
            wd[dry] = 0
            h[dry] = my
    h = np.where(water, h, h)
    wd = np.where(water, surf - h, 0.0)
    wd = np.clip(wd, 0, 15.5)

    # ---------------- materials (spec section 4)
    slope = np.hypot(*np.gradient(h, CELL))
    mat = np.full(X.shape, MATS["LeafyGrass"], np.int32)
    playable = R < 400
    hills_area = (X < xs - 4) | (Z < -275)
    mat[(~playable) | hills_area] = MATS["Grass"]
    deco = (n3 > 0.55) & playable
    mat[deco] = MATS["Grass"]
    # wheat sea and Brookfarm fields (staggered plots, T-junction hedgerows)
    pu, pv = 34.0, 22.0
    iv = np.floor((Z + 400) / pv)
    us = X + (iv % 2) * pu / 2
    fu, fv = us - np.floor(us / pu) * pu, (Z + 400) - iv * pv
    plots = (fu > 2.5) & (fu < pu - 2.5) & (fv > 2) & (fv < pv - 2)
    wheat = (ew < 1.0) | (((ell(268, 230, 70, 48) < 1) | (ell(160, 60, 40, 30) < 1)) & plots & (ef > 0.9))
    mat[wheat & ((ew < 1.0) | plots)] = MATS["Salt"]
    mat[(ew < 1.0) & ~plots & (np.abs(fv - pv / 2) > pv / 2 - 1)] = MATS["Grass"]   # E-W hedgerows only
    # roads / trails: Ground with ~20% Mud ruts
    path = (road < 5) | (trail < 3)
    mat[path] = MATS["Ground"]
    mat[path & (n3 > 0.35)] = MATS["Mud"]
    yards = (np.abs(X - 250) < 34) & (np.abs(Z - 150) < 28) & ~pad
    mat[yards | (np.hypot(X + 30, Z - 320) < 22) | (np.hypot(X + 70, Z - 300) < 14)] = MATS["Ground"]
    # water edges
    near_w = (~water) & (nb2 > -1e8)
    mat[near_w & (ep < 2.2)] = MATS["Sand"]
    mat[near_w & (ep >= 2.2)] = np.where(n3[near_w & (ep >= 2.2)] > 0, MATS["Mud"], MATS["Sand"])
    mat[water] = MATS["Mud"]
    mat[(dd < 4.5) & ~water] = np.where(n2[(dd < 4.5) & ~water] > 0.2, MATS["Mud"], MATS["LeafyGrass"])
    # rock: scarps, gully walls, hollow rocks
    mat[(slope > 0.95) & (R < 560)] = MATS["Rock"]
    mat[(slope > 0.7) & (slope <= 0.95) & (R < 560) & (n3 > 0.2)] = MATS["Rock"]   # broken rock ledges on steep grass
    mat[(gully > 0.2) & (gully < 0.9) & ~water] = MATS["Rock"]
    mat[(dk > 30) & (dk < 38) & (n3 > 0.1)] = MATS["Rock"]
    # cobblestone: portal apron, hearth ring, bridge approaches, ruinlet floor
    mat[np.hypot(X, Z - 362) < 16] = MATS["Cobblestone"]
    mat[(np.hypot(X + 30, Z - 320) > 4) & (np.hypot(X + 30, Z - 320) < 7)] = MATS["Cobblestone"]
    br_d = np.hypot(X + 170, Z - 170)
    mat[(br_d < 34) & (br_d > 14) & (trail < 3.5)] = MATS["Cobblestone"]
    mat[np.hypot(X - 70, Z - 20) < 14] = MATS["Cobblestone"]
    # LeafyGrass wins in spawn rings (+15), event sites and quest areas (unless path / water / cobble)
    keep = np.isin(mat, [MATS["Ground"], MATS["Mud"], MATS["Cobblestone"], MATS["Sand"], MATS["Salt"]]) | water
    for s in MARK["spawns"]:
        m = (np.hypot(X - s["pos"][0], Z - s["pos"][2]) < s["Radius"] + 15) & ~keep
        mat[m] = MATS["LeafyGrass"]
    for e in MARK["event_sites"]:
        mat[(np.hypot(X - e["pos"][0], Z - e["pos"][2]) < e["Radius"]) & ~keep] = MATS["LeafyGrass"]
    for qa in MARK["quest_areas"]:
        mat[(np.hypot(X - qa["centre"][0], Z - qa["centre"][2]) < qa["radius"]) & ~keep
            & (mat == MATS["Grass"])] = MATS["LeafyGrass"]
    # tall Grass never within 25 of a spawn ring
    for s in MARK["spawns"]:
        m = (np.hypot(X - s["pos"][0], Z - s["pos"][2]) < s["Radius"] + 25) & (mat == MATS["Grass"])
        mat[m] = MATS["LeafyGrass"]
    return h, wd, mat, dict(road=road, trail=trail, water=water, xs=xs, ef=ef, ew=ew, eb=eb, dk=dk)


# ------------------------------------------------------------------ features
def trees(h, water, road, trail):
    r = np.random.default_rng(77)
    out = []
    bad = []
    for s in MARK["spawns"]:
        bad.append((s["pos"][0], s["pos"][2], s["Radius"] + 20))
    for e in MARK["event_sites"]:
        bad.append((e["pos"][0], e["pos"][2], e["Radius"] + 20))
    for nm, mx, my, mz, rad in markers():
        bad.append((mx, mz, 20))
    bad += [(250, 150, 40), (60, -250, 34), (110, 300, 22), (70, 20, 20), (-115, -70, 40), (20, -150, 30)]

    def ok(x, z):
        if abs(x) > 690 or abs(z) > 690:
            return False
        i, j = int((x + HALF) / CELL), int((z + HALF) / CELL)
        if water[j, i] or road[j, i] < 12 or trail[j, i] < 9:
            return False
        for bx, bz, br in bad:
            if (x - bx) ** 2 + (z - bz) ** 2 < br * br:
                return False
        for t in out:
            if (x - t["x"]) ** 2 + (z - t["z"]) ** 2 < 10.5 ** 2:
                return False
        return True

    def add(x, z, kind, sc):
        if ok(x, z):
            i, j = int((x + HALF) / CELL), int((z + HALF) / CELL)
            out.append({"x": round(x, 1), "y": round(float(h[j, i]), 2), "z": round(z, 1),
                        "yaw": round(float(r.uniform(0, 360)), 1), "scale": round(float(sc), 2), "kind": kind})

    for (cx, cz, rx, rz) in WOODS:
        for _ in range(int(rx * rz / 75)):
            a, d = r.uniform(0, 2 * math.pi), math.sqrt(r.uniform(0, 1))
            fir = r.uniform() < (0.75 if cx < 0 or cz < 0 else 0.35)
            add(cx + rx * d * math.cos(a), cz + rz * d * math.sin(a), "ForestFir" if fir else "ForestOak",
                r.uniform(0.85, 1.3))
    for _ in range(260):                                  # E fir line x 380-470
        add(r.uniform(382, 470), r.uniform(-330, 400), "ForestFir", r.uniform(0.9, 1.35))
    for _ in range(140):                                  # backdrop forest hills E and on the W cliffs / N hills
        side = r.uniform()
        if side < 0.5:
            add(r.uniform(480, 680), r.uniform(-650, 650), "ForestFir", r.uniform(1.1, 1.5))
        elif side < 0.75:
            add(r.uniform(-680, -420), r.uniform(-650, 650), "ForestFir", r.uniform(1.1, 1.5))
        else:
            add(r.uniform(-500, 500), r.uniform(-680, -440), "ForestFir", r.uniform(1.1, 1.5))
    for (cx, cz, n) in ((285, 120, 5), (205, 200, 3), (-95, 340, 4), (40, 345, 3)):   # TreeTown clumps
        for _ in range(n * 3):
            if sum(1 for t in out if t["kind"] == "TreeTown" and (t["x"] - cx) ** 2 + (t["z"] - cz) ** 2 < 2500) >= n:
                break
            add(cx + r.uniform(-30, 30), cz + r.uniform(-25, 25), "TreeTown", r.uniform(0.9, 1.25))
    return out


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    h, wd, mat, aux = build()
    water = wd > 0
    feats = {}
    T = trees(h, water, aux["road"], aux["trail"])
    gy = lambda x, z: float(h[int((z + HALF) / CELL), int((x + HALF) / CELL)])        # noqa: E731
    # yaw convention: Roblox CFrame.Angles(0, rad(yaw), 0) applied after the usual 180-degree GLB staging turn, so the
    # model's front (Blender +y) faces compass bearing -yaw (bearings clockwise from north, -Z). yaw = -bearing.
    P = []

    def put(model, x, z, yaw=0.0, scale=1.0, note=None, y=None):
        e = {"model": model, "pos": [round(x, 1), round(gy(x, z) if y is None else y, 2), round(z, 1)],
             "yaw": round(yaw % 360, 1)}
        if scale != 1.0:
            e["scale"] = scale
        if note:
            e["note"] = note
        P.append(e)

    put("Windmill", 60, -250, 180, 1.5, "town Windmill (props); sails face S, toward the portal")
    # the stream makes a north-opening hairpin at the bridge node: an E-W deck (yaw 0) crosses the bottom of the V
    # once (18 of water at z 170, banks 1.4); pivot = road level at the banks, 2.5 over the -1 pool
    put("Bridge", -170, 170, 0, note="town Bridge (props); deck E-W across the bottom of the stream bend", y=1.5)
    put("WashedOutBridge", 20, -150, 0, note="road runs N-S over the E-W gully; pivot = road level at the rim",
        y=round(gy(20, -136), 2))
    put("Barn", 250, 150, 135, note="door (front) faces SW, bearing 225, toward ws_farm", y=8.0)
    for k in range(7):
        a = 2 * math.pi * k / 7
        x, z = 110 + 16 * math.sin(a), 300 + 16 * math.cos(a)
        bearing = math.degrees(math.atan2(110 - x, -(300 - z)))    # face the centre
        put("RuneStone", x, z, -bearing, note="stone circle, rune faces the centre" if k == 0 else None)
    put("Signpost", 4, 270, 0, note="yaw 0 always, on the junction's south edge: its 3 boards fan north over the "
        "crossroads (peddler 320, bowl/mill 20, stones/farm 75)")
    put("Scarecrow", 200, 250, 205, note="Wil's field marker: sack-head pole, drooping arms")
    for x, z, yw in ((290, 110, 10), (302, 104, 70), (284, 124, 140)):
        put("Haystack", x, z, yw)
    put("Beehives", 330, 200, 160)
    put("Well", 180, 300, 20)
    jb = math.degrees(math.atan2(-150 + 170, -(0 + 20)))           # shore (-170, -20) -> pond centre (-150, 0)
    put("FishingJetty", -170, -20, -jb, note="pivot at the shore end; deck runs out over the pond")
    put("Bench", -10, 330, 180, note="town kit Bench")
    put("RuinPillar", 120, 60, 30, note="ruined wall spot: town RuinPillar + a FieldWall")
    put("FieldWall", 130, 64, -20)
    for e in MARK["event_sites"]:
        put("SlimeBurrow", e["pos"][0], e["pos"][2], 0, note="Slime Swarm burrow at %s" % e["name"])
    # S boundary at z 400: hedgerows, with field walls near the portal road and a gap for the road
    for x in range(-376, 377, 16):
        if abs(x) < 20:
            continue
        put("FieldWall" if abs(x) < 70 else "Hedgerow", x, 400, 0)
    feats["placements"] = P
    feats["water_note"] = ("Per-cell water depth (band field). Stream pools at 27/23/15/11/7/3/-1/-5, pond -5 over "
                           "bed -8, ditch and gully brook 2 deep, marsh 1 deep.")
    feats["trees"] = T
    from collections import Counter
    feats["tree_counts"] = dict(Counter(t["kind"] for t in T))
    # checks
    chk = []
    for name, mx, my, mz, rad in markers():
        if name == "event":
            continue
        g = gy(mx, mz)
        wet = bool(water[int((mz + HALF) / CELL), int((mx + HALF) / CELL)])
        chk.append({"marker": name, "pos": [mx, mz], "want": my, "ground": round(g, 2), "ok": abs(g - my) <= 1 and not wet,
                    "wet": wet})
    ev = [{"site": e["name"], "pos": e["pos"], "ground_y": round(gy(e["pos"][0], e["pos"][2]), 2),
           "ring_min_max": [round(float(h[np.hypot(X - e["pos"][0], Z - e["pos"][2]) < e["Radius"]].min()), 2),
                            round(float(h[np.hypot(X - e["pos"][0], Z - e["pos"][2]) < e["Radius"]].max()), 2)]}
          for e in MARK["event_sites"]]
    feats["checks"] = {"markers": chk, "markers_ok": all(x["ok"] for x in chk), "event_sites": ev,
                       "bowl_floor_y": round(gy(-40, 60), 2), "farm_plateau_y": round(gy(240, 170), 2),
                       "west_hills_y": round(gy(-300, -60), 2), "ridge_crest_y": round(gy(150, -270), 2),
                       "mill_knoll_y": round(gy(60, -250), 2), "king_hollow_y": round(gy(-115, -70), 2),
                       "gully_bottom_y": round(gy(20, -150), 2), "pond_bed_y": round(gy(-150, 0), 2),
                       "min_y": round(float(h.min()), 2), "max_y": round(float(h.max()), 2),
                       "max_water_depth": round(float(wd.max()), 2)}
    np.save(os.path.join(out, "_h.npy"), h.astype(np.float32))
    np.save(os.path.join(out, "_wd.npy"), wd.astype(np.float32))
    np.save(os.path.join(out, "_mat.npy"), mat.astype(np.uint8))
    meta = {"place": "MeadowFields", "grid": {"x": [-HALF, HALF], "z": [-HALF, HALF], "cell": CELL, "n": N,
                                              "y0": Y0, "row": "Z (north -Z at row 0)", "col": "X"},
            "materials": MATS, "features": feats}
    json.dump(meta, open(os.path.join(out, "Meadow.json"), "w"), indent=1)
    bad = [x for x in chk if not x["ok"]]
    print("MEADOW", json.dumps(feats["checks"] | {"markers": len(chk), "bad": bad}, default=str)[:1500])
    print("TREES", feats["tree_counts"], "placements", len(P))


if __name__ == "__main__":
    main()
