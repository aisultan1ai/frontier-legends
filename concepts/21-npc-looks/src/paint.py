"""Tiny deterministic painter for Roblox classic Shirt/Pants templates (585x559).
The same op list is interpreted by an identical Luau painter in Studio (EditableImage)."""
import math
from PIL import Image

W, H = 585, 559
M32 = 4294967296


def hsh(x, y, s):
    v = ((x * 73856093) % M32) ^ ((y * 19349663) % M32) ^ ((s * 83492791) % M32)
    v ^= v >> 13
    v = (v * 1048573 + 12345) % M32
    v ^= v >> 16
    return v / M32


class Canvas:
    def __init__(self):
        self.r = [0.0] * (W * H); self.g = [0.0] * (W * H); self.b = [0.0] * (W * H); self.a = [0.0] * (W * H)

    def blend(self, i, r, g, b, A):
        if A >= 1:
            self.r[i] = r; self.g[i] = g; self.b[i] = b; self.a[i] = 255.0
        elif A > 0:
            self.r[i] = self.r[i] * (1 - A) + r * A
            self.g[i] = self.g[i] * (1 - A) + g * A
            self.b[i] = self.b[i] * (1 - A) + b * A
            if A * 255 > self.a[i]:
                self.a[i] = A * 255

    def mul(self, i, f):
        if self.a[i] > 0:
            self.r[i] *= f; self.g[i] *= f; self.b[i] *= f


def clip(x, y, w, h):
    x0 = max(0, x); y0 = max(0, y); x1 = min(W, x + w); y1 = min(H, y + h)
    return x0, y0, x1, y1


def run(ops):
    c = Canvas()
    for op in ops:
        k = op[0]
        if k == 'r':  # rect x y w h r g b a
            _, x, y, w, h, r, g, b, a = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                for px in range(x0, x1):
                    c.blend(py * W + px, r, g, b, a / 255)
        elif k == 'x':  # erase x y w h
            _, x, y, w, h = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                for px in range(x0, x1):
                    i = py * W + px
                    c.r[i] = 0.0; c.g[i] = 0.0; c.b[i] = 0.0; c.a[i] = 0.0
        elif k == 'n':  # noise x y w h amp scale seed
            _, x, y, w, h, amp, sc, sd = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                for px in range(x0, x1):
                    n = hsh(px // sc, py // sc, sd)
                    c.mul(py * W + px, 1 + amp * (2 * n - 1))
        elif k == 'v':  # vertical gradient multiply x y w h top bottom
            _, x, y, w, h, t, bt = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                f = t + (bt - t) * ((py - y) / max(h - 1, 1))
                for px in range(x0, x1):
                    c.mul(py * W + px, f)
        elif k == 'g':  # horizontal gradient multiply x y w h left right
            _, x, y, w, h, l, rt = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for px in range(x0, x1):
                f = l + (rt - l) * ((px - x) / max(w - 1, 1))
                for py in range(y0, y1):
                    c.mul(py * W + px, f)
        elif k == 'e':  # edge darken x y w h width mul
            _, x, y, w, h, wd, m = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                for px in range(x0, x1):
                    d = min(px - x, x + w - 1 - px, py - y, y + h - 1 - py)
                    if d < wd:
                        c.mul(py * W + px, m + (1 - m) * (d / wd))
        elif k == 't':  # triangle x0 y0 x1 y1 x2 y2 r g b a
            _, ax, ay, bx, by, cx, cy, r, g, b, a = op
            mnx = max(0, math.floor(min(ax, bx, cx))); mxx = min(W - 1, math.ceil(max(ax, bx, cx)))
            mny = max(0, math.floor(min(ay, by, cy))); mxy = min(H - 1, math.ceil(max(ay, by, cy)))
            for py in range(mny, mxy + 1):
                for px in range(mnx, mxx + 1):
                    qx = px + 0.5; qy = py + 0.5
                    d1 = (qx - bx) * (ay - by) - (ax - bx) * (qy - by)
                    d2 = (qx - cx) * (by - cy) - (bx - cx) * (qy - cy)
                    d3 = (qx - ax) * (cy - ay) - (cx - ax) * (qy - ay)
                    neg = d1 < 0 or d2 < 0 or d3 < 0
                    pos = d1 > 0 or d2 > 0 or d3 > 0
                    if not (neg and pos):
                        c.blend(py * W + px, r, g, b, a / 255)
        elif k == 'l':  # line x0 y0 x1 y1 width r g b a
            _, ax, ay, bx, by, wd, r, g, b, a = op
            hw = wd / 2
            mnx = max(0, math.floor(min(ax, bx) - hw)); mxx = min(W - 1, math.ceil(max(ax, bx) + hw))
            mny = max(0, math.floor(min(ay, by) - hw)); mxy = min(H - 1, math.ceil(max(ay, by) + hw))
            dx = bx - ax; dy = by - ay; L2 = dx * dx + dy * dy
            for py in range(mny, mxy + 1):
                for px in range(mnx, mxx + 1):
                    qx = px + 0.5; qy = py + 0.5
                    t = 0.0
                    if L2 > 0:
                        t = ((qx - ax) * dx + (qy - ay) * dy) / L2
                        t = min(1.0, max(0.0, t))
                    ex = qx - (ax + t * dx); ey = qy - (ay + t * dy)
                    if math.sqrt(ex * ex + ey * ey) <= hw:
                        c.blend(py * W + px, r, g, b, a / 255)
        elif k == 'c' or k == 's':  # circle / soft circle cx cy rad r g b a
            _, cx, cy, rad, r, g, b, a = op
            for py in range(max(0, math.floor(cy - rad)), min(H - 1, math.ceil(cy + rad)) + 1):
                for px in range(max(0, math.floor(cx - rad)), min(W - 1, math.ceil(cx + rad)) + 1):
                    ex = px + 0.5 - cx; ey = py + 0.5 - cy
                    d = math.sqrt(ex * ex + ey * ey)
                    if d <= rad:
                        A = a / 255
                        if k == 's':
                            A = A * (1 - d / rad)
                        c.blend(py * W + px, r, g, b, A)
        elif k == 'h' or k == 'u':  # h: horizontal lines, u: vertical lines; x y w h spacing offset dash r g b a
            _, x, y, w, h, sp, off, dash, r, g, b, a = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                for px in range(x0, x1):
                    along = (px - x) if k == 'h' else (py - y)
                    across = (py - y) if k == 'h' else (px - x)
                    if across % sp == off and (dash == 0 or (along // dash) % 2 == 0):
                        c.blend(py * W + px, r, g, b, a / 255)
        elif k == 'm':  # chainmail x y w h
            _, x, y, w, h = op
            x0, y0, x1, y1 = clip(x, y, w, h)
            for py in range(y0, y1):
                for px in range(x0, x1):
                    ry = py - y
                    cond = (ry % 4 == 0) or ((px - x + ((ry // 4) % 2) * 2) % 4 == 0)
                    c.mul(py * W + px, 0.55 if cond else 1.12)
    img = Image.new('RGBA', (W, H))
    px = img.load()
    for y in range(H):
        for x in range(W):
            i = y * W + x
            a = c.a[i]
            if a > 0:
                px[x, y] = tuple(int(min(255, max(0, math.floor(v + 0.5)))) for v in (c.r[i], c.g[i], c.b[i], a))
    return img


def to_luau(ops):
    """Compact op string: ops separated by ';', fields by ','."""
    def f(v):
        if isinstance(v, str):
            return v
        if isinstance(v, float) and not v.is_integer():
            return ('%.4f' % v).rstrip('0').rstrip('.')
        return str(int(v))
    return ';'.join(','.join(f(v) for v in op) for op in ops)
