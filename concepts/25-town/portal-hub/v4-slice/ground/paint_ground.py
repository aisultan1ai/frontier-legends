"""Hand-painted looking, tileable, neutral ground textures (no photos, no noise): grass, soil, rock.
Light grey with a small warm/cool shift; each terrain slot tints them.  Run:
  blender --background --factory-startup --python paint_ground.py -- <outdir>"""
import sys, os, math
import numpy as np, bpy
OUT = sys.argv[sys.argv.index("--") + 1]; N = 1024
rng = np.random.default_rng(1223)

def field(scale, seed, power=2.2):
    """smooth tileable field, -1..1; scale = blobs across the tile"""
    r = np.random.default_rng(seed); f = np.fft.fft2(r.normal(size=(N, N)))
    k = np.hypot(*np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N))
    a = np.real(np.fft.ifft2(f * np.exp(-(k / scale) ** power))); a -= a.mean()
    return np.clip(a / (2.2 * a.std()), -1, 1)

def steps(a, n, soft=0.18):
    """soft posterise: flat paint patches with a narrow blend"""
    t = (a + 1) / 2 * n; b = np.floor(t); f = t - b
    s = np.clip((f - 0.5) / soft + 0.5, 0, 1); s = s * s * (3 - 2 * s)
    return (b + s) / n * 2 - 1

def dab(img, cx, cy, L, W, ang, val, taper=0.75, warp=0.0):
    """one tapered brush stroke, wrapped at the edges"""
    R = int(L / 2 + W + 3); ys, xs = np.mgrid[-R:R + 1, -R:R + 1].astype(float)
    c, s = math.cos(ang), math.sin(ang); u = xs * c + ys * s; v = -xs * s + ys * c
    t = u / (L / 2); v = v - warp * L * (t * t - 0.4)
    w = W / 2 * np.clip(1 - taper * (t + 1) / 2, 0.08, 1) * np.sqrt(np.clip(1 - np.clip(-t, 0, 1) ** 4, 0, 1))
    m = np.clip((w - np.abs(v)) / 1.8 + 0.5, 0, 1) * np.clip((1 - np.abs(t)) * L / 7, 0, 1)
    iy, ix = (int(cy) + np.arange(-R, R + 1)) % N, (int(cx) + np.arange(-R, R + 1)) % N
    g = np.ix_(iy, ix); img[g] = img[g] * (1 - m) + val * m

def pebble(img, cx, cy, a, b, ang, val):
    R = int(max(a, b) + 3); ys, xs = np.mgrid[-R:R + 1, -R:R + 1].astype(float); c, s = math.cos(ang), math.sin(ang)
    q = np.sqrt(((xs * c + ys * s) / a) ** 2 + ((-xs * s + ys * c) / b) ** 2); m = np.clip((1 - q) * min(a, b) / 1.6 + 0.5, 0, 1)
    g = np.ix_((int(cy) + np.arange(-R, R + 1)) % N, (int(cx) + np.arange(-R, R + 1)) % N); img[g] = img[g] * (1 - m) + val * m

def save(name, lum, warm):
    """lum around 0.86, warm shifts hue a little"""
    rgb = np.stack([lum * (1 + 0.05 * warm), lum, lum * (1 - 0.07 * warm)], -1).clip(0, 1)
    px = np.ones((N, N, 4), np.float32); px[..., :3] = rgb[::-1]
    im = bpy.data.images.new(name, N, N, alpha=False); im.colorspace_settings.name = "sRGB"
    im.pixels.foreach_set(px.ravel()); im.filepath_raw = os.path.join(OUT, name + ".png"); im.file_format = "PNG"; im.save()
    print(name, "mean %.3f min %.3f max %.3f" % (rgb.mean(), rgb.min(), rgb.max()))

# ---- grass: broad patches, then loose tufts of blade strokes in three close tones
base = 0.86 + 0.035 * steps(field(5, 1), 3) + 0.018 * steps(field(13, 2), 3)
g = base.copy(); dens = field(6, 3)
for _ in range(520):
    cx, cy = rng.uniform(0, N, 2)
    if rng.random() > 0.55 + 0.45 * dens[int(cy) % N, int(cx) % N]: continue
    b = base[int(cy) % N, int(cx) % N]; lean = rng.uniform(-0.5, 0.5)
    for k in range(rng.integers(3, 6)):
        a = -math.pi / 2 + lean + (k - 2) * 0.34 + rng.uniform(-0.1, 0.1); L = rng.uniform(34, 66)
        dab(g, cx + math.cos(a) * L / 2, cy + math.sin(a) * L / 2, L, rng.uniform(8, 12), a, b + rng.choice([-0.05, 0.035, 0.06]), warp=rng.uniform(-0.12, 0.12))
save("ground_grass", g, 0.7 * field(6, 4))

# ---- soil: worn patches, a few flat pebbles, short sweeps along the walk
base = 0.87 + 0.035 * steps(field(6, 11), 3) + 0.015 * steps(field(16, 12), 2)
s = base.copy()
for _ in range(150):
    cx, cy = rng.uniform(0, N, 2); dab(s, cx, cy, rng.uniform(70, 150), rng.uniform(10, 20), 0.16 * math.sin(cy / N * 2 * math.pi) + rng.uniform(-0.05, 0.05), base[int(cy), int(cx)] + rng.choice([-0.026, 0.02]), 0.5, rng.uniform(-0.03, 0.03))
for _ in range(64):
    cx, cy, L = *rng.uniform(0, N, 2), rng.uniform(16, 40); a = rng.uniform(-0.6, 0.6); b = base[int(cy), int(cx)]
    pebble(s, cx + 1, cy + 4, L * .55, L * .42, a, b - 0.07); pebble(s, cx, cy, L * .5, L * .38, a, b + 0.035); pebble(s, cx - L * .08, cy - L * .1, L * .28, L * .18, a, b + 0.065)
save("ground_soil", s, 0.6 * field(5, 14))

# ---- rock: broad painted planes with chipped edges
pts = rng.uniform(0, N, (46, 2)); tone = rng.choice([-0.06, -0.025, 0.01, 0.045], 46); yy, xx = np.mgrid[0:N, 0:N].astype(float)
wx, wy = xx + 26 * field(9, 21), yy + 26 * field(9, 22); d1 = np.full((N, N), 1e9); d2 = d1.copy(); idx = np.zeros((N, N), int)
for i, (qx, qy) in enumerate(pts):
    dx = np.abs(wx - qx) % N; dx = np.minimum(dx, N - dx); dy = (np.abs(wy - qy) % N); dy = np.minimum(dy, N - dy) * 1.5
    d = np.hypot(dx, dy); m = d < d1; d2 = np.where(m, d1, np.minimum(d2, d)); idx = np.where(m, i, idx); d1 = np.where(m, d, d1)
edge = np.clip(1 - (d2 - d1) / 9, 0, 1)
r = 0.85 + tone[idx] + 0.02 * steps(field(12, 23), 3) - 0.07 * edge * (field(7, 24) > -0.2)
save("ground_rock", r, 0.5 * field(5, 25))
