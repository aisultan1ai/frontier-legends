"""Lighten and warm a monster fur ColorMap, with a darker saddle on the back and lighter belly/legs.

    python3 tools/fur_relight.py <diffuse.jpg> <regions.png> <out.png> [lift] [saddle] [belly]

regions.png comes from tools/blender/fur_regions.py (R = back, G = belly/legs, B = covered). Saturated cyan (veteran runes)
and amber (eyes) pixels are kept as they are.
"""

import sys

import numpy as np
from PIL import Image, ImageFilter


def soft(mask, size, r):
    im = Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8)).resize((size, size), Image.BILINEAR)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255


def main(src, reg, out, lift=1.30, saddle=0.17, belly=0.14):
    a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32) / 255
    n = a.shape[0]
    rg = np.asarray(Image.open(reg).convert("RGB")).astype(np.float32) / 255
    cov = soft(rg[..., 2], n, 6) + 1e-4
    back = soft(rg[..., 0] * rg[..., 2], n, 6) / cov
    low = soft(rg[..., 1] * rg[..., 2], n, 6) / cov
    covered = cov > 0.05
    back = np.where(covered, back, 0)
    low = np.where(covered, low, 0)
    # protect saturated runes (cyan) and eyes (amber/orange)
    mx, mn = a.max(-1), a.min(-1)
    sat = (mx - mn) / (mx + 1e-4)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    cyan = (b > r + 0.12) & (g > r + 0.05)
    amber = (r > b + 0.35) & (r > 0.45)
    keep = np.clip((sat - 0.42) / 0.2, 0, 1) * (cyan | amber)
    keep = np.asarray(Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))) / 255.0
    # 1. lift: midtones up, highlights roll off (never clip)
    y = 1 - (1 - a) ** lift
    # 2. warm toward a light grey-tan
    y = y * np.array([1.035, 1.005, 0.935])
    # 3. saddle darker, belly and legs lighter
    y = y * (1 - saddle * back[..., None])
    y = y + (1 - y) * (belly * low[..., None])
    y = np.clip(y, 0, 1)
    k = keep[..., None]
    y = a * k + y * (1 - k)
    Image.fromarray((y * 255 + 0.5).astype(np.uint8)).save(out)
    L = lambda im: (im * [0.2126, 0.7152, 0.0722]).sum(-1)
    m = covered
    print("%s: luma %.3f -> %.3f (%+.1f%%); back %.3f -> %.3f; belly %.3f -> %.3f; clipped %.4f; kept px %.4f" % (
        out, L(a)[m].mean(), L(y)[m].mean(), 100 * (L(y)[m].mean() / L(a)[m].mean() - 1),
        L(a)[back > 0.5].mean(), L(y)[back > 0.5].mean(), L(a)[low > 0.5].mean(), L(y)[low > 0.5].mean(),
        (y.max(-1) >= 0.999).mean(), (keep > 0.5).mean()))


if __name__ == "__main__":
    a = sys.argv[1:]
    main(a[0], a[1], a[2], *[float(x) for x in a[3:]])
