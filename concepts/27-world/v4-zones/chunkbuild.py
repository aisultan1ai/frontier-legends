"""Terrain, water and ground paint for one build chunk of the Meadow plan (session H).
Python twin of meadow-chunks/terrain.lua: same maths, so the preview shows what Studio will build and the test points catch any slip.
Run: python3 chunkbuild.py 2"""
import sys, os, math, json, base64
import numpy as np
from zonelib import *
import meadow_v4 as MV
z = MV.z; N = int(sys.argv[1]) if len(sys.argv) > 1 else 2
C = next(c for c in MV.CHUNKS if c["n"] == N); X0, X1, Z0, Z1 = C["box"]; OUT = os.path.join(HERE, "meadow-chunks", f"chunk{N}")
sm = lambda t: (lambda u: u * u * (3 - 2 * u))(np.clip(t, 0, 1)); mix = lambda a, b, t: a + (b - a) * t

def hsh(i, k, s): v = np.sin(i * 127.1 + k * 311.7 + s * 74.7) * 43758.5453; return v - np.floor(v)
def noise(x, v, s):
    """value noise, -1..1; written so Luau gives the same numbers"""
    i, k = np.floor(x), np.floor(v); a, b = x - i, v - k; a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
    return (mix(mix(hsh(i, k, s), hsh(i + 1, k, s), a), mix(hsh(i, k + 1, s), hsh(i + 1, k + 1, s), a), b)) * 2 - 1
def seg(X, Z, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]; t = np.clip(((X - a[0]) * dx + (Z - a[1]) * dz) / (dx * dx + dz * dz), 0, 1); return np.hypot(X - a[0] - t * dx, Z - a[1] - t * dz), t

# ---------------------------------------------------------------- data for this box (margin 70)
near = lambda x, v, m=70: X0 - m < x < X1 + m and Z0 - m < v < Z1 + m
hit = lambda pts, m: not (max(p[0] for p in pts) < X0 - m or min(p[0] for p in pts) > X1 + m or max(p[1] for p in pts) < Z0 - m or min(p[1] for p in pts) > Z1 + m)
polys = [(p["y"], p["edge"], p["pts"]) for p in z.polys if hit(p["pts"], 70) and not p["name"].startswith("slice")]
pads = [tuple(p) for p in z.pads if near(p[0], p[1], 40)]
KIND = dict(road=1, trail=2, secret=2); ways = []
for c in z.chains:
    if c["surface"] in ("root", "bridge", "cave", "stair"): continue
    P = c["pts"]; Q = P[::3] + ([P[-1]] if (len(P) - 1) % 3 else []); run = []
    for i, q in enumerate(Q):
        ok = near(q[0], q[1], 45) or (i and near(*Q[i - 1][:2], 45)) or (i + 1 < len(Q) and near(*Q[i + 1][:2], 45))
        if ok: run.append((round(q[0]), round(q[1]), round(q[2], 1)))
        if (not ok or i == len(Q) - 1) and len(run) > 1: ways.append((KIND[c["kind"]], c["width"] / 2, run)); run = []
        elif not ok: run = []
rings = [(q["x"], q["z"], q["radius"]) for q in z.spawn4 if near(q["x"], q["z"], 20)]
trees = [(round(t[0]), round(t[1]), round(t[2])) for t in z.trees if near(t[0], t[1], 10)]
special = [(n["x"], n["z"], r, s) for i, r, s in (("portal", 15, 27), ("camp", 17, 27), ("cross", 9, 27), ("stones", 17, 23), ("bubble", 11, 28), ("w5", 12, 28), ("king", 22, 25), ("daisy", 26, 31), ("lamb", 9, 23), ("well", 7, 27)) for n in [z.nodes[i]] if near(n["x"], n["z"], 30)]
bumps = [(6, -62, 5, -2.2), (-6, -50, 4, -1.8), (20, -52, 4, -1.8), (14, -74, 4, -1.6)] if N == 2 else []        # Bubble Springs: small round basins

def warp(X, Z): return X + 3.2 * noise(X / 23, Z / 23, 5), Z + 3.2 * noise(X / 23, Z / 23, 6)      # trails and brooks wander a little
def ground(X, Z, wet=True):
    H = 3 + 1.7 * np.sin(X / 61 + Z / 97) + 1.3 * np.sin(Z / 53 - X / 131) + 0.7 * np.sin(X / 23 + 1.3) * np.sin(Z / 29); B = H.copy()
    for y, e, pts in polys:
        w = sm(poly_sd(X, Z, pts) / e + 0.5); k = np.clip(0.25 * (B * 0 + H - 3), -2, 2) if abs(y - 3) > 3 else 0; H = H * (1 - w) + (y + k) * w
    H = H + 12 * sm((36 - (600 - Z)) / 28.8) + 26 * sm((36 - (Z + 600)) / 28.8) + 20 * sm((36 - (X + 600)) / 28.8) + 12 * sm((36 - (600 - X)) / 28.8)
    for x, v, r, y, b in pads: w = 1 - sm((np.hypot(X - x, Z - v) - r) / b); H = H * (1 - w) + y * w
    bd = np.full(X.shape, 1e9); by = np.zeros(X.shape)
    Xw, Zw = warp(X, Z)
    for k_, hw, P in ways:
        for a, b in zip(P, P[1:]): d, t = seg(*((X, Z) if k_ == 1 else (Xw, Zw)), a, b); d = np.maximum(0, d - hw); m = d < bd; bd = np.where(m, d, bd); by = np.where(m, a[2] + (b[2] - a[2]) * t, by)
    w = 1 - sm((bd - 1.5) / (5 + 0.55 * np.abs(by - H))); H = np.where(bd < 60, H * (1 - w) + by * w, H)
    calm = np.minimum(bd - 1, 99.0)
    for x, v, r in rings: calm = np.minimum(calm, np.hypot(X - x, Z - v) - r)
    for x, v, r, y, b in pads: calm = np.minimum(calm, np.hypot(X - x, Z - v) - r)
    H = H + sm(calm / 9) * (1.1 * noise(X / 17, Z / 17, 1) + 0.6 * noise(X / 8, Z / 8, 2))
    for x, v, r, d in bumps: H = H + d * (1 - sm((np.hypot(X - x, Z - v) - r * 0.4) / (r * 0.8)))
    return H, bd
def roads(X, Z):
    r = np.full(X.shape, 1e9); t_ = r.copy(); Xw, Zw = warp(X, Z)
    for k, hw, P in ways:
        for a, b in zip(P, P[1:]):
            d, _ = seg(*((X, Z) if k == 1 else (Xw, Zw)), a, b)
            if k == 1: r = np.minimum(r, d)
            else: t_ = np.minimum(t_, d)
    return r, t_

# ---------------------------------------------------------------- water: level per vertex, flat pieces only
LEVEL = {"Oak Stream": 0.6, "Bowl Brook": 0.6}; streams = []
for w in z.water:
    if w["name"] == "Hill Brook" or not hit(w["pts"], 0): continue
    P = [p for a, b in zip(w["pts"], w["pts"][1:]) for p in [(a[0] + (b[0] - a[0]) * i / max(1, int(math.dist(a, b) // 16)), a[1] + (b[1] - a[1]) * i / max(1, int(math.dist(a, b) // 16))) for i in range(max(1, int(math.dist(a, b) // 16)))]] + [w["pts"][-1]]
    A = np.array(P, float); g = ground(A[:, 0], A[:, 1])[0]; lv = []
    for q in g: lv.append(LEVEL.get(w["name"], min(lv[-1] if lv else 99, math.floor((q - 1.6) / 2) * 2 + 0.6)))
    Q = [(round(p[0]), round(p[1]), l) for p, l in zip(P, lv)]; keep = [q for i, q in enumerate(Q) if any(near(*Q[j][:2], 24) for j in (max(0, i - 1), i, min(len(Q) - 1, i + 1)))]
    if len(keep) > 1: streams.append((w["name"], max(4.0, w["width"] / 2), keep))
ponds = [(q["x"], q["z"], q["r"], 0.6) for q in z.fx if near(q["x"], q["z"], 0) and q["x"] > -206]

def full(X, Z):
    H, bd = ground(X, Z); rd, td = roads(X, Z); W = np.full(X.shape, -99.0); best = np.full(X.shape, 1e9); L = np.zeros(X.shape); dam = np.full(X.shape, -99.0); Xw, Zw = warp(X, Z)
    for _, hw, P in streams:
        for a, b in zip(P, P[1:]): d, t = seg(Xw, Zw, a, b); d = d - hw; q = np.where(t < 0.5, a[2], b[2]); m = d < best; best = np.where(m, d, best); L = np.where(m, q, L); dam = np.where(d < 14, np.maximum(dam, q + 1.4 - np.maximum(0, d - 8) * 0.6), dam)
    for x, v, r, l in ponds: d = np.hypot(X - x, Z - v) * (1 + 0.12 * noise(X / 11, Z / 11, 3)) - r + 3; m = d < best; best = np.where(m, d, best); L = np.where(m, l, L); dam = np.where(d < 14, np.maximum(dam, l + 1.4 - np.maximum(0, d - 8) * 0.6), dam)
    ford = (rd < 9)
    bank = np.maximum(H, dam)
    bed = np.where(ford, L - 1.3, L - 4.4)
    H = np.where(best < 4, np.where(best < 0, bed, mix(bed, np.maximum(bank, L + 0.9), sm(best / 4))), bank)
    W = np.where((best < 4) & (H < L), L, W); return H, W, best, bd, rd, td

def paint(X, Z, H, best, rd, td, slope):
    a, b, c = noise(X / 15, Z / 15, 20), noise(X / 6.5, Z / 6.5, 30), noise(X / 31, Z / 31, 40)
    S = np.where(a > 0.24, 31, np.where(a < -0.24, 30, 24)); S = np.where((c < -0.62) & (b < 0.3), 26, S)
    for x, v, r in trees: S = np.where((X - x) ** 2 + (Z - v) ** 2 < (r * (0.95 + 0.3 * b)) ** 2, 25, S)
    S = np.where((H < -2.5) & (a < 0.1) & (S == 24), 25, S)                                        # deeper green on the bowl floor
    for x, v, r in rings: S = np.where(np.hypot(X - x, Z - v) < r + 1 + 2.5 * b, np.where(a > 0.1, 23, 30), S)
    S = np.where((td < 5.5 + 2 * b) | (rd < 11 + 2.5 * b), 23, S)
    for x, v, r, s in special: S = np.where(np.hypot(X - x, Z - v) < r + 3 * b, s, S)
    S = np.where(slope > 0.8, 26, S); S = np.where(td < 2.8 + 1.1 * b, 27, S); S = np.where(rd < 6.4 + 2.2 * b, 27, S)
    S = np.where((rd < 1.8 + 1.4 * a) & (b > -0.1), 23, S)                                        # grassy strip between the wheel tracks
    S = np.where(best < 3.2 + 2.4 * b, 28, S); return np.where((slope > 1.25) & (best > 6), 29, S)

if __name__ == "__main__":
    gx, gz = np.arange(X0 + 2, X1, 4.0), np.arange(Z0 + 2, Z1, 4.0); X, Z = np.meshgrid(gx, gz)
    H, W, best, bd, rd, td = full(X, Z); P = np.pad(H, 1, mode="edge"); slope = np.max([abs(P[1:-1, 2:] - H), abs(P[1:-1, :-2] - H), abs(P[2:, 1:-1] - H), abs(P[:-2, 1:-1] - H)], 0) / 4; S = paint(X, Z, H, best, rd, td, slope)
    # ---- checks
    at = lambda A, x, v: float(A[int(np.clip((v - Z0) // 4, 0, len(gz) - 1)), int(np.clip((x - X0) // 4, 0, len(gx) - 1))]); bad = []
    dry = [(int(x), int(v)) for x, v, h, l, d in zip(X.ravel(), Z.ravel(), H.ravel(), np.where(best < 14, 1, 0).ravel(), best.ravel()) if 4 <= d < 8 and False]
    leak = 0
    for j in range(1, len(gz) - 1):
        for i in range(1, len(gx) - 1):
            if W[j, i] > -90 and H[j, i] < W[j, i]:
                for dj, di in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                    if W[j + dj, i + di] < -90 and H[j + dj, i + di] < W[j, i] - 0.05: leak += 1; print("leak at", X[j, i], Z[j, i], "level", W[j, i], "next ground %.1f" % H[j + dj, i + di])
    rs = slope[(rd < 6) & (best > 5)]; print("grid", X.shape, "height %.1f..%.1f" % (H.min(), H.max()), "| water cells", int((W > -90).sum()), "leaks", leak, "| ride slope max %.0f deg, trail %.0f deg" % (math.degrees(math.atan(rs.max())), math.degrees(math.atan(slope[(td < 2.5) & (best > 6)].max()))))
    for nm, m in (("ride", (rd < 6) & (best > 5) & (slope > 0.3)), ("trail", (td < 2.5) & (best > 6) & (slope > 0.6))): print("steep", nm, sorted({(int(X[j, i]) // 12 * 12, int(Z[j, i]) // 12 * 12) for j, i in np.argwhere(m)})[:14])
    J = json.load(open(os.path.join(HERE, "../../25-town/portal-hub/v3-zones/meadow-phase1/meadow_phase1.json"))); tags = []
    MOVE = {(-160, 110): (-146, 116), (-180, 140): (-190, 142), (-150, 40): (-132, 44)}
    for h in J["herbs"]: q = (h["pos"][0], h["pos"][2]); tags.append(("herb", *MOVE.get(q, q)))
    for w in J["waystones"]: tags.append((w["id"], w["pos"][0], w["pos"][2]))
    for q in J["event_sites"]: tags.append((q["name"], q["pos"][0], q["pos"][2]))
    for q in J["travel"]: tags.append((q["name"], q["pos"][0], q["pos"][2]))
    for q in z.spawn4: tags.append((q["id"], q["x"], q["z"]))
    for i in ("ws_oak",): tags.append((i, z.nodes[i]["x"], z.nodes[i]["z"]))
    for n, x, v in tags:
        if X0 < x < X1 and Z0 < v < Z1:
            y, d, sl = at(H, x, v), at(best, x, v), at(slope, x, v); warn = " IN WATER" if at(W, x, v) > -90 else " NEAR WATER" if d < 3 else ""; warn += " STEEP" if sl > 0.6 else ""; 
            if warn: bad.append(f"{n} ({x}, {v}) y {y:.1f}{warn}")
    print("tagged things to look at:", bad or "none"); print("streams", [(n, sorted({q[2] for q in P_}, reverse=True)) for n, _, P_ in streams], "ponds", ponds)
    print("cells by slot", {int(k): int((S == k).sum()) for k in np.unique(S)}, "| polys", len(polys), "pads", len(pads), "ways", len(ways), "points", sum(len(w[2]) for w in ways), "trees", len(trees))
    # ---- Luau data
    f = lambda v: ("%g" % round(v, 2)); L = lambda q: "{" + ",".join(L(i) if isinstance(i, (tuple, list)) else f(i) for i in q) + "}"
    rnd = random.Random(7); cells = [(rnd.randrange(len(gz)), rnd.randrange(len(gx))) for _ in range(44)] + [(j, i) for j, i in rnd.sample([tuple(q) for q in np.argwhere(W > -90)], 16)]
    tests = [(float(gx[i]), float(gz[j]), round(float(H[j, i]), 2), round(float(max(W[j, i], -99)), 1), int(S[j, i])) for j, i in cells]
    lua = [f"-- Meadow chunk {N}: data. Generated by chunkbuild.py; do not edit. Run in Edit, then terrain.lua.", "_G.CH={", f"n={N},box={L((X0, X1, Z0, Z1))},", f"polys={L(polys)},", f"pads={L(pads)},", f"ways={L(ways)},", f"rings={L(rings)},", f"special={L(special)},", f"bumps={L(bumps)},",
           f"streams={L([(hw, q) for _, hw, q in streams])},", f"ponds={L(ponds)},", f"trees={L(trees)},", f"tests={L(tests)}}}", 'return "chunk data in"']
    open(os.path.join(OUT, "01-data.lua"), "w").write("\n".join(lua)); print("data file", sum(len(q) for q in lua), "characters")
    np.savez_compressed(os.path.join(OUT, "preview.npz"), H=H, W=W, S=S)
    # ---- preview picture
    TONE = {23: (158, 192, 84), 24: (124, 168, 74), 25: (94, 138, 68), 26: (178, 186, 98), 27: (206, 172, 118), 28: (230, 208, 156), 29: (166, 151, 128), 30: (126, 172, 76), 31: (154, 186, 84)}
    img = np.zeros(S.shape + (3,)); [img.__setitem__(S == k, v) for k, v in TONE.items()]; gy, gxx = np.gradient(H, 4); img *= np.clip(1.0 + (gxx * 0.5 + gy * 0.35) * 0.9, 0.6, 1.3)[..., None]; img[(W > -90) & (H < W)] = (52, 140, 172)
    k = 8; big = np.kron(np.clip(img, 0, 255).astype(np.uint8), np.ones((k, k, 1), np.uint8)); w_, h_ = big.shape[1], big.shape[0]; px = lambda x: (x - X0) * k / 4 + 10; pz_ = lambda v: (v - Z0) * k / 4 + 50
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w_+20}" height="{h_+60}" viewBox="0 0 {w_+20} {h_+60}" font-family="Helvetica"><rect width="100%" height="100%" fill="#F6F1E4"/><text x="10" y="32" font-size="22" font-weight="bold" fill="#3A3226">Chunk {N}: {html.escape(C["name"])} (ground only)</text>', f'<image x="10" y="50" width="{w_}" height="{h_}" xlink:href="data:image/png;base64,{base64.b64encode(png(big)).decode()}"/>']
    for x, v, r in trees:
        if X0 < x < X1 and Z0 < v < Z1: o.append(f'<circle cx="{px(x)}" cy="{pz_(v)}" r="{r*2}" fill="#2E6B34" fill-opacity=".55" stroke="#17301f" stroke-opacity=".5"/>')
    for q in z.spawn4:
        if X0 < q["x"] < X1 and Z0 < q["z"] < Z1: o.append(f'<circle cx="{px(q["x"])}" cy="{pz_(q["z"])}" r="{q["radius"]*2}" fill="none" stroke="#B0291F" stroke-width="2" stroke-dasharray="6 4"/>'); shade_text(o, px(q["x"]), pz_(q["z"]) + 4, z.short.get(q["monster"]) + f' x{q["count"]}', 11, "#8E1C14")
    for i, n in z.nodes.items():
        if n["name"] and X0 < n["x"] < X1 and Z0 < n["z"] < Z1: o.append(f'<circle cx="{px(n["x"])}" cy="{pz_(n["z"])}" r="6" fill="{TYPES[n["type"]][0]}" stroke="#231E17" stroke-width="1.5"/>'); shade_text(o, px(n["x"]), pz_(n["z"]) + 19, n["name"], 11.5)
    o.append("</svg>"); pth = os.path.join(OUT, "preview"); open(pth + ".svg", "w").write("\n".join(o)); shot(pth, w_ + 20, h_ + 60, zoom=1.0)
