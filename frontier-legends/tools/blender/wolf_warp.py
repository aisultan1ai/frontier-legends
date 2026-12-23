"""Maps points between two Rodin wolves of the same kind (the wolf and its veteran) by their shape, so one rig,
one set of weight rules and one mouth fit both.

Each mesh gets a profile: along its length (y), the top and the bottom of the body on the midline and its half-width,
plus the ground, the nose, the top of the head, the front and hind paws and the tail tip. A point is mapped by
moving its y between the landmarks, then its z between the ground, the body's bottom and its top at that y
(the legs between the ground and the belly), and its x by the width ratio.
"""

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

STATIONS = np.linspace(-0.95, 0.95, 39)


def measure(mesh_obj, depsgraph):
    bvh = BVHTree.FromObject(mesh_obj, depsgraph)
    co = np.array([mesh_obj.matrix_world @ v.co for v in mesh_obj.data.vertices])
    ground = float(co[:, 2].min())
    top, bot, half = [], [], []
    for y in STATIONS:
        t = bvh.ray_cast(Vector((0, y, 2.0)), Vector((0, 0, -1)))
        b = bvh.ray_cast(Vector((0, y, ground + 0.02)), Vector((0, 0, 1)))
        tz = t[0].z if t[0] else np.nan
        bz = b[0].z if b[0] and (not t[0] or b[0].z < tz) else np.nan
        mid = (tz + bz) / 2 if not np.isnan(tz) and not np.isnan(bz) else np.nan
        s = bvh.ray_cast(Vector((1.0, y, mid)), Vector((-1, 0, 0))) if not np.isnan(mid) else (None,)
        top.append(tz)
        bot.append(bz)
        half.append(s[0].x if s[0] else np.nan)
    low = co[co[:, 2] < ground + 0.06]
    front = low[low[:, 1] < 0]
    hind = low[low[:, 1] > 0]
    head = co[co[:, 1] < -0.55]
    marks = [float(co[:, 1].min()), float(head[head[:, 2].argmax()][1]), float(front[:, 1].mean()),
             float(hind[:, 1].mean()), float(co[:, 1].max())]

    def clean(values):
        v = np.array(values, dtype=float)
        ok = ~np.isnan(v)
        return np.interp(STATIONS, STATIONS[ok], v[ok])

    return {"ground": ground, "top": clean(top), "bot": clean(bot), "half": clean(half), "marks": marks}


class Warp:
    def __init__(self, src, dst):
        self.s, self.d = src, dst

    def y(self, y):
        a, b = self.s["marks"], self.d["marks"]
        if y <= a[0]:
            return b[0] + (y - a[0])
        if y >= a[-1]:
            return b[-1] + (y - a[-1])
        return float(np.interp(y, a, b))

    def __call__(self, p):
        s, d = self.s, self.d
        y2 = self.y(p[1])
        bs, ts, hs = (float(np.interp(p[1], STATIONS, s[k])) for k in ("bot", "top", "half"))
        bd, td, hd = (float(np.interp(y2, STATIONS, d[k])) for k in ("bot", "top", "half"))
        gs, gd = s["ground"], d["ground"]
        z = p[2]
        if z < bs:
            z2 = gd + (z - gs) * (bd - gd) / max(bs - gs, 1e-4)
        else:
            z2 = bd + (z - bs) * (td - bd) / max(ts - bs, 1e-4)
        x2 = p[0] * (hd / hs if hs > 1e-3 else 1.0)
        return Vector((x2, y2, z2))


class Identity:
    def __call__(self, p):
        return Vector(p)
