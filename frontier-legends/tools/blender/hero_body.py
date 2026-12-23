"""The hero body of FRONTIER: LEGENDS: one R15 body for every player, plus a sample face, hair and outfit.

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/hero_body.py -- [views] [res] [render_dir]

views: "none", "all", or a comma list of front,side,34,back,face,guard,run,bend,compare,phone,bare,skins,hand.
Always writes models/hero/*.glb, the face textures and hero_body.json (sizes, joints, attachments, tints).
Code-side spec: docs/dev-notes/sessions/A-armor-patches/HERO-RIG.md.

Conventions
  * 1 unit = 1 stud, Z up, front = Blender +Y (Roblox -Z), the character's right = +X. Roblox (x, y, z) = (x, z, -y).
  * Body parts and hair are closed shells (garments are open where they meet the body); one material each, origin at its bounding-box centre (= MeshPart.Position in Roblox).
  * Colours are neutral (near white) in the corner attribute "Col"; COLOR_0 in the GLB holds the sRGB values as they
    are, like the other packs. MeshPart.Color multiplies them, so skin, cloth and hair are tinted per part in game.
  * Each joint is a pivot shared by two parts. Both parts end in the same half-ellipsoid round that pivot, so a hinge
    can bend 90 degrees and never open.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
OUT = os.path.join(ROOT, "models", "hero")
SHOTS = os.path.join(ROOT, "concepts", "29-hero")

# ------------------------------------------------------------------------------------------------ the rig

CHIN, HEAD_H = 4.54, 1.28      # chin height and head height (chin to crown); crown = 5.82
HK = 1.055                     # scale of the head profile's width and depth

JOINTS = {                     # rest-pose pivots, Blender coordinates; the left side is mirrored
    "Root": (0.0, 0.0, 2.62),
    "Waist": (0.0, 0.0, 3.12),
    "Neck": (0.0, -0.03, 4.38),
    "RightShoulder": (0.785, -0.02, 4.01),
    "RightElbow": (0.865, -0.05, 3.22),
    "RightWrist": (0.885, 0.0, 2.47),
    "RightHip": (0.30, -0.01, 2.62),
    "RightKnee": (0.325, 0.02, 1.46),
    "RightAnkle": (0.345, -0.05, 0.36),
}
for _k in list(JOINTS):
    if _k.startswith("Right"):
        _x, _y, _z = JOINTS[_k]
        JOINTS["Left" + _k[5:]] = (-_x, _y, _z)

TREE = [                       # part, parent part, joint
    ("LowerTorso", "HumanoidRootPart", "Root"),
    ("UpperTorso", "LowerTorso", "Waist"),
    ("Head", "UpperTorso", "Neck"),
]
for _s in ("Right", "Left"):
    TREE += [(_s + "UpperArm", "UpperTorso", _s + "Shoulder"), (_s + "LowerArm", _s + "UpperArm", _s + "Elbow"),
             (_s + "Hand", _s + "LowerArm", _s + "Wrist"), (_s + "UpperLeg", "LowerTorso", _s + "Hip"),
             (_s + "LowerLeg", _s + "UpperLeg", _s + "Knee"), (_s + "Foot", _s + "LowerLeg", _s + "Ankle")]
PARTS = [t[0] for t in TREE]


def look_tint(part):
    """The LookTint attribute of a body part (HERO-RIG.md, 7)."""
    if part == "Head" or part.endswith("Hand"):
        return "Skin"
    if part.endswith("Arm"):
        return "Arms"
    return "Torso" if part == "UpperTorso" else "Legs"     # LowerTorso = the waist of the trousers


# ------------------------------------------------------------------------------------------------ profiles
# Rows of (z, centre x, centre y, half width, depth to the front, depth to the back, exponent).

TORSO = [
    (2.28, 0, 0.00, 0.12, 0.10, 0.12, 2.0),
    (2.36, 0, 0.00, 0.26, 0.17, 0.19, 2.1),
    (2.43, 0, 0.00, 0.40, 0.225, 0.245, 2.3),
    (2.51, 0, 0.00, 0.52, 0.275, 0.295, 2.4),
    (2.59, 0, 0.00, 0.602, 0.330, 0.352, 2.5),
    (2.66, 0, 0.00, 0.604, 0.328, 0.350, 2.5),
    (2.82, 0, 0.00, 0.568, 0.305, 0.318, 2.4),
    (2.98, 0, 0.00, 0.500, 0.280, 0.270, 2.4),
    (3.12, 0, 0.00, 0.490, 0.280, 0.262, 2.4),
    (3.30, 0, 0.00, 0.525, 0.300, 0.285, 2.4),
    (3.55, 0, 0.00, 0.615, 0.350, 0.335, 2.5),
    (3.78, 0, 0.00, 0.695, 0.400, 0.375, 2.6),
    (3.97, 0, 0.00, 0.725, 0.395, 0.385, 2.6),
    (4.12, 0, -0.01, 0.728, 0.340, 0.362, 2.4),
    (4.22, 0, -0.02, 0.672, 0.285, 0.315, 2.2),
    (4.31, 0, -0.03, 0.485, 0.238, 0.265, 2.1),
    (4.39, 0, -0.03, 0.300, 0.225, 0.230, 2.0),
    (4.46, 0, -0.03, 0.255, 0.215, 0.220, 2.0),
]
ARM = [
    (4.01, 0.785, -0.02, 0.250, 0.264, 0.264, 2.0),
    (3.86, 0.816, -0.02, 0.260, 0.275, 0.264, 2.1),
    (3.70, 0.838, -0.02, 0.236, 0.262, 0.240, 2.2),
    (3.48, 0.855, -0.035, 0.195, 0.222, 0.205, 2.2),
    (3.30, 0.863, -0.048, 0.180, 0.190, 0.190, 2.1),
    (3.22, 0.865, -0.050, 0.180, 0.186, 0.190, 2.0),
    (3.05, 0.872, -0.040, 0.205, 0.215, 0.195, 2.1),
    (2.86, 0.880, -0.025, 0.195, 0.205, 0.180, 2.2),
    (2.64, 0.884, -0.008, 0.155, 0.165, 0.155, 2.2),
    (2.47, 0.885, 0.000, 0.122, 0.138, 0.136, 2.1),
]
LEG = [
    (2.62, 0.300, -0.01, 0.282, 0.285, 0.300, 2.0),
    (2.42, 0.306, 0.00, 0.290, 0.312, 0.320, 2.2),
    (2.12, 0.314, 0.01, 0.275, 0.305, 0.285, 2.3),
    (1.80, 0.320, 0.015, 0.232, 0.255, 0.235, 2.3),
    (1.56, 0.324, 0.02, 0.202, 0.215, 0.200, 2.2),
    (1.46, 0.325, 0.02, 0.198, 0.212, 0.198, 2.1),
    (1.34, 0.328, 0.01, 0.196, 0.205, 0.212, 2.1),
    (1.12, 0.334, -0.01, 0.204, 0.185, 0.258, 2.1),
    (0.88, 0.339, -0.03, 0.180, 0.165, 0.225, 2.1),
    (0.60, 0.343, -0.045, 0.142, 0.145, 0.160, 2.0),
    (0.36, 0.345, -0.05, 0.135, 0.145, 0.145, 2.0),
]


def spline(rows, z):
    """Hermite curve through the rows (any order of z), clamped at the ends."""
    r = sorted(rows)
    if z <= r[0][0]:
        return r[0][1:]
    if z >= r[-1][0]:
        return r[-1][1:]
    i = max(k for k in range(len(r) - 1) if r[k][0] <= z)
    a, b = r[i], r[i + 1]
    h = b[0] - a[0]
    t = (z - a[0]) / h
    out = []
    for c in range(1, len(a)):
        def slope(k):
            if k <= 0 or k >= len(r) - 1:
                return 0.0
            return (r[k + 1][c] - r[k - 1][c]) / (r[k + 1][0] - r[k - 1][0])
        m0, m1 = slope(i) * h, slope(i + 1) * h
        out.append((2 * t ** 3 - 3 * t * t + 1) * a[c] + (t ** 3 - 2 * t * t + t) * m0
                   + (-2 * t ** 3 + 3 * t * t) * b[c] + (t ** 3 - t * t) * m1)
    return tuple(out)


def spow(v, e):
    return math.copysign(abs(v) ** e, v)


def around(row, phi, off=0.0):
    """Point of a cross-section; phi = 0 is the front (+Y), 90 degrees the character's right (+X)."""
    cx, cy, w, df, db, n = row
    s, c = math.sin(phi), math.cos(phi)
    d = df if c >= 0 else db
    return cx + (w + off) * spow(s, 2 / n), cy + (d + off) * spow(c, 2 / n)


def gauss(x, s):
    return math.exp(-(x / s) ** 2)


def torso_shape(p, phi):
    """Chest and back volume on top of the plain torso profile."""
    x, y, z = p
    f = max(0.0, math.cos(phi))
    b = max(0.0, -math.cos(phi))
    y += f * 0.030 * gauss(abs(x) - 0.27, 0.20) * gauss(z - 3.90, 0.17)          # chest
    y -= f * 0.022 * gauss(x, 0.07) * gauss(z - 3.80, 0.34)                      # centre line
    y -= b * 0.028 * gauss(abs(x) - 0.30, 0.18) * gauss(z - 3.95, 0.22)          # shoulder blades
    y += b * 0.030 * gauss(x, 0.09) * gauss(z - 3.72, 0.28)                      # spine
    return Vector((x, y, z))


# ------------------------------------------------------------------------------------------------ mesh builder

class M:
    """A growing mesh with per-face shade (a neutral multiplier) and a flag for hidden joint caps."""

    def __init__(self):
        self.v, self.f, self.shade, self.cap = [], [], [], []

    def ring(self, pts):
        i = len(self.v)
        self.v += [Vector(p) for p in pts]
        return list(range(i, i + len(pts)))

    def face(self, idx, shade=1.0, cap=False):
        self.f.append(tuple(idx))
        self.shade.append(shade)
        self.cap.append(cap)

    def bridge(self, a, b, shade=1.0, cap=False, closed=True):
        n = len(a)
        for k in range(n if closed else n - 1):
            j = (k + 1) % n
            sh = shade(k) if callable(shade) else shade
            self.face((a[k], a[j], b[j], b[k]), sh, cap)

    def fan(self, a, p, shade=1.0, cap=False, flip=False):
        i = self.ring([p])[0]
        for k in range(len(a)):
            j = (k + 1) % len(a)
            self.face((a[j], a[k], i) if flip else (a[k], a[j], i), shade, cap)

    def add(self, other):
        o = len(self.v)
        self.v += [p.copy() for p in other.v]
        self.f += [tuple(i + o for i in f) for f in other.f]
        self.shade += other.shade
        self.cap += other.cap
        return self

    def mirrored(self):
        m = M()
        m.v = [Vector((-p.x, p.y, p.z)) for p in self.v]
        m.f = [tuple(reversed(f)) for f in self.f]
        m.shade, m.cap = list(self.shade), list(self.cap)
        return m


def cap_rings(m, ring, row, z, up, shade=1.0, steps=2, inset=1.0, flat=1.0, disc=0.0):
    """Closes a limb with half an ellipsoid round the joint centre (cx, cy, z). The depth radius is also the height.
    disc > 0 draws the cap in to a round dome of that radius, so a wide waist can also twist without poking out."""
    cx, cy, w, df, db, n = row
    r = (df + db) / 2 * inset * flat
    pts0 = [m.v[i].copy() for i in ring]
    prev = ring
    for s in range(1, steps + 1):
        a = math.radians(90 * s / (steps + 1))
        k = math.cos(a) * inset
        ring_pts = []
        for p in pts0:
            q = Vector((p.x - cx, p.y - cy, 0)) * k
            if disc:
                q = q.normalized() * min(q.length, disc * math.cos(a) * 1.1)
            ring_pts.append((cx + q.x, cy + q.y, z + up * r * math.sin(a)))
        new = m.ring(ring_pts)
        if up > 0:
            m.bridge(prev, new, shade, True)
        else:
            m.bridge(new, prev, shade, True)
        prev = new
    m.fan(prev, (cx, cy, z + up * r), shade, True, flip=up < 0)


def tube(rows, zs, seg, shape=None, shade=None, cap_lo=True, cap_hi=True, flat=1.0, inset_lo=1.0, disc_lo=0.0, disc_hi=0.0, steps_lo=2):
    """Vertical loft of a profile at heights zs (bottom to top)."""
    m = M()
    phis = [2 * math.pi * k / seg for k in range(seg)]
    prev = None
    for i, z in enumerate(zs):
        row = spline(rows, z)
        pts = []
        for ph in phis:
            x, y = around(row, ph)
            p = Vector((x, y, z))
            pts.append(shape(p, ph) if shape else p)
        r = m.ring(pts)
        if prev:
            zz = (zs[i - 1] + z) / 2
            m.bridge(prev, r, (lambda k, zz=zz: shade(zz, phis[k] + math.pi / seg)) if shade else 1.0)
        prev = r
        if i == 0 and cap_lo:
            cap_rings(m, r, row, z, -1, steps=steps_lo, inset=inset_lo, disc=disc_lo)
    if cap_hi:
        cap_rings(m, prev, spline(rows, zs[-1]), zs[-1], 1, inset=0.93, flat=flat, disc=disc_hi)
    return m


# ------------------------------------------------------------------------------------------------ body parts

def body_torso():
    def shade(z, ph):
        if z > 4.32:
            return 0.70                                   # collar band
        return 0.76 if abs(math.sin(ph)) > 0.80 else 1.0  # side panels of the undersuit
    up = tube(TORSO, [3.12, 3.32, 3.56, 3.76, 3.92, 4.05, 4.15, 4.23, 4.31, 4.36, 4.43], 18, torso_shape, shade, flat=0.15, disc_lo=0.25)

    def shade2(z, ph):
        if z > 3.0:
            return 0.70                                   # waistband
        return 0.76 if abs(math.sin(ph)) > 0.80 else 1.0
    lo = tube(TORSO, [2.36, 2.43, 2.51, 2.59, 2.80, 2.96, 3.02, 3.12], 18, None, shade2, disc_hi=0.25, steps_lo=1)
    return up, lo


def arm_parts():
    sh, el, wr = 4.01, 3.22, 2.47
    upper = tube(ARM, [el, 3.38, 3.56, 3.73, 3.88, sh], 12)
    lower = tube(ARM, [wr, 2.60, 2.78, 2.94, 3.08, el], 12, inset_lo=0.80)
    return upper, lower, hand()


def hand():
    """A mitten closed round a grip that runs front to back (Y): the back of the hand outside, fingers under and in."""
    wx, wy, wz = JOINTS["RightWrist"]
    K = 1.14                                               # a little large, so hands and grips read on a phone
    m = M()
    # path of the mitten centre in the X-Z plane, half thickness, half width, finger lobe depth
    path = [(0.000, 0.035, 0.118, 0.128, 0.0), (0.014, -0.070, 0.112, 0.148, 0.0), (0.034, -0.165, 0.096, 0.176, 0.0),
            (0.042, -0.255, 0.092, 0.184, 0.4), (0.026, -0.318, 0.086, 0.186, 0.9),
            (-0.020, -0.360, 0.078, 0.184, 1.0), (-0.085, -0.368, 0.070, 0.178, 1.0),
            (-0.140, -0.300, 0.064, 0.172, 1.0), (-0.142, -0.205, 0.058, 0.164, 0.8)]
    path = [(a * K, b * K, t * K, w * K, l) for a, b, t, w, l in path]
    P = [Vector((a, 0, b)) for a, b, *_ in path]
    prof = [-1.0, -0.86, -0.52, -0.30, 0.0, 0.30, 0.52, 0.86, 1.0]          # across the outer side: knuckle lobes
    lobe = [0.35, 0.95, 0.72, 1.0, 0.74, 1.0, 0.72, 0.95, 0.35]
    ends = [around(spline(ARM, wz), 2 * math.pi * k / 12) for k in range(12)]

    def on_forearm(deg):
        k = (deg % 360) / 30
        a, b = Vector(ends[int(k) % 12]), Vector(ends[(int(k) + 1) % 12])
        p = a.lerp(b, k - int(k))
        return p.x, p.y, wz
    first = prev = m.ring([on_forearm(d) for d in (180, 157, 134, 112, 90, 68, 46, 23, 0, -45, -90, -135)])
    for i, (_, _, t, w, lob) in enumerate(path):
        if i == 0:
            continue
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        nrm = Vector((-d.z, 0, d.x))                       # points outward (back of the hand)
        c = Vector((wx, wy, wz)) + P[i]
        pts = []
        for u, l in zip(prof, lobe):
            smooth_l = math.sqrt(max(0.0, 1 - (abs(u) ** 2.6))) * 0.65 + 0.35
            pts.append(c + nrm * t * (smooth_l * (1 - lob) + l * lob) + Vector((0, u * w, 0)))
        for u in (0.80, 0.0, -0.80):
            pts.append(c - nrm * t * (0.95 if u == 0 else 0.75) + Vector((0, u * w, 0)))
        r = m.ring(pts)
        m.bridge(prev, r)
        prev = r
    m.fan(prev, Vector((wx, wy, wz)) + P[-1] + Vector((0.004, 0, 0.055)))
    cap_rings(m, first, (wx, wy, 0.13, 0.14, 0.14, 2.0), wz, 1, inset=0.93)      # the wrist ball
    # thumb: from the base of the palm, over the front of the grip and across the index finger
    tp = [((-0.020, 0.075, -0.075), 0.062), ((-0.050, 0.150, -0.135), 0.066), ((-0.085, 0.196, -0.205), 0.060),
          ((-0.118, 0.186, -0.280), 0.050)]
    m.add(worm([Vector((wx, wy, wz)) + Vector(p) * K for p, _ in tp], [r * K for _, r in tp], 7, tip=0.8))
    return m


def worm(pts, radii, seg, tip=1.0):
    """Round tube along a path with rounded ends."""
    m = M()
    prev = None
    n = len(pts)
    T_last = (pts[1] - pts[0]).normalized()
    N = T_last.orthogonal().normalized()
    for i in range(n):
        T = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        N = T_last.rotation_difference(T) @ N
        N = (N - T * N.dot(T)).normalized()
        T_last = T
        B = T.cross(N)
        r = m.ring([pts[i] + (N * math.cos(a) + B * math.sin(a)) * radii[i]
                    for a in (2 * math.pi * k / seg for k in range(seg))])
        if prev:
            m.bridge(prev, r)
        else:
            m.fan(r, pts[0] - T * radii[0] * 0.5, flip=True)
        prev = r
    m.fan(prev, pts[-1] + T_last * radii[-1] * tip)
    return m


FOOT = [  # y, centre x, half width, top height, exponent, floor
    (-0.250, 0.000, 0.085, 0.200, 2.2, 0.030),
    (-0.215, 0.000, 0.135, 0.290, 2.4, 0.004),
    (-0.120, 0.000, 0.158, 0.370, 2.5, 0.000),
    (0.020, 0.004, 0.166, 0.375, 2.5, 0.000),
    (0.150, 0.012, 0.182, 0.300, 2.6, 0.000),
    (0.300, 0.018, 0.200, 0.232, 2.7, 0.000),
    (0.430, 0.014, 0.192, 0.195, 2.7, 0.006),
    (0.530, 0.004, 0.150, 0.158, 2.5, 0.018),
    (0.580, 0.000, 0.085, 0.115, 2.2, 0.035),
]


FOOT = [(y * 1.10, cx, w * 1.16, h * 1.07, n, z0) for y, cx, w, h, n, z0 in FOOT]


def foot_loft(off=0.0, seg=12):
    ax, ay, az = JOINTS["RightAnkle"]
    m = M()
    prev = None
    for y, cx, w, h, n, z0 in FOOT:
        cy = ay + 0.05 + y * (1 + off * 1.6)
        w2, zt = w + off, h + off
        zc, hh = (zt + z0) / 2, (zt - z0) / 2
        pts = []
        for k in range(seg):
            a = 2 * math.pi * (k + 0.5) / seg
            sx, sz = spow(math.cos(a), 2 / n), spow(math.sin(a), 2 / (n if math.sin(a) > 0 else n + 2.5))
            if sz > 0:
                sx *= 1 - 0.22 * sz                         # narrower at the instep
            pts.append((ax + cx + sx * w2, cy, zc + sz * hh))
        r = m.ring(pts)
        if prev:
            m.bridge(prev, r)
        else:
            m.fan(r, (ax + cx, cy - 0.03, zc), flip=True)
        prev = r
    m.fan(prev, (ax, cy + 0.022, zc))
    return m


def leg_parts():
    hi, kn, an = 2.62, 1.46, 0.36
    upper = tube(LEG, [kn, 1.60, 1.80, 2.06, 2.34, hi], 12)

    def shade(z, ph):
        return 0.70 if z < 0.52 else 1.0
    lower = tube(LEG, [an, 0.50, 0.70, 0.94, 1.20, kn], 12, None, shade)
    foot = foot_loft()
    ball = M()
    row = spline(LEG, an)
    r = ball.ring([(*around(row, 2 * math.pi * k / 10), an) for k in range(10)])
    cap_rings(ball, r, row, an, 1)
    cap_rings(ball, r, row, an, -1, steps=1)
    foot.add(ball)
    return upper, lower, foot


# head ---------------------------------------------------------------------------------------------

HEAD = [  # fraction of the head height, half width, front, back, exponent (front is measured from y = 0)
    (0.000, 0.145, 0.375, -0.120, 2.0),
    (0.030, 0.215, 0.430, -0.060, 2.1),
    (0.090, 0.305, 0.462, 0.050, 2.2),
    (0.165, 0.385, 0.472, 0.190, 2.3),
    (0.250, 0.440, 0.476, 0.330, 2.35),
    (0.350, 0.480, 0.480, 0.440, 2.4),
    (0.460, 0.502, 0.482, 0.515, 2.4),
    (0.580, 0.512, 0.496, 0.555, 2.35),
    (0.700, 0.500, 0.490, 0.555, 2.3),
    (0.800, 0.455, 0.440, 0.505, 2.25),
    (0.885, 0.365, 0.345, 0.405, 2.2),
    (0.950, 0.245, 0.225, 0.270, 2.1),
    (0.985, 0.130, 0.115, 0.140, 2.0),
]
HEAD_Y = 0.02


def head_point(t, phi):
    w, df, db, n = spline(HEAD, t)
    x, y = around((0, HEAD_Y, w * HK, df * HK, db * HK, n), phi)
    z = CHIN + t * HEAD_H
    f = max(0.0, math.cos(phi))
    if f > 0:
        nose = (0.040 * gauss(t - 0.265, 0.022) + 0.098 * gauss(t - 0.315, 0.045) + 0.052 * gauss(t - 0.405, 0.075))
        width = 0.050 + 0.030 * gauss(t - 0.285, 0.05)
        y += nose * gauss(x, width)
        y -= 0.030 * gauss(abs(x) - 0.205, 0.115) * gauss(t - 0.455, 0.085)      # eye sockets
        y += 0.012 * gauss(abs(x) - 0.200, 0.18) * gauss(t - 0.590, 0.05)        # brow
        y += 0.010 * gauss(abs(x) - 0.270, 0.10) * gauss(t - 0.310, 0.07)        # cheeks
        y += 0.014 * gauss(x, 0.13) * gauss(t - 0.165, 0.055)                    # mouth
        y += 0.016 * gauss(x, 0.10) * gauss(t - 0.045, 0.045)                    # chin
    return Vector((x, y, z))


def ear():
    m = M()
    c = Vector((0.505 * HK, -0.045, CHIN + 0.405 * HEAD_H))
    out = Vector((0.90, -0.42, 0)).normalized()             # the way the ear faces outward
    side = Vector((0.42, 0.90, 0)).normalized()             # toward the face
    up = Vector((0.05, -0.16, 1)).normalized()
    seg = 9

    def ring(ry, rz, d):
        pts = []
        for k in range(seg):
            a = 2 * math.pi * k / seg
            taper = 1.0 if math.sin(a) > 0 else 0.80
            pts.append(c + side * (math.cos(a) * ry * taper - 0.03) + up * math.sin(a) * rz + out * d)
        return m.ring(pts)
    r0 = ring(0.050, 0.095, -0.06)
    r1 = ring(0.082, 0.138, 0.035)
    r2 = ring(0.074, 0.128, 0.066)
    r3 = ring(0.044, 0.088, 0.050)
    m.bridge(r0, r1)
    m.bridge(r1, r2)
    m.bridge(r2, r3)
    m.fan(r3, c + out * 0.022 - side * 0.03 + up * 0.01, 0.86)
    m.fan(r0, c - out * 0.06 - side * 0.03, 1.0, True, flip=True)
    return m


def body_head():
    m = M()
    deg = [0, 5.5, 13, 25, 40, 57, 76, 97, 120, 148, 180]
    phis = [math.radians(d) for d in deg] + [math.radians(-d) for d in reversed(deg[1:-1])]
    ts = [0.0, 0.03, 0.09, 0.165, 0.225, 0.272, 0.318, 0.385, 0.46, 0.545, 0.63, 0.73, 0.82, 0.90, 0.955, 0.985]
    prev = None
    for t in ts:
        r = m.ring([head_point(t, p) for p in phis])
        if prev:
            m.bridge(prev, r)
        else:
            m.fan(r, (0, 0.14, CHIN + 0.004), flip=True)
        prev = r
    m.fan(prev, (0, HEAD_Y - 0.01, CHIN + HEAD_H))
    e = ear()
    m.add(e)
    m.add(e.mirrored())
    # the neck belongs to the head, so it always has the skin colour; its foot sits in the collar
    nx, ny, nz = JOINTS["Neck"]
    rows = [(nz, 0, ny, 0.225, 0.195, 0.195, 2.0), (nz + 0.12, 0, ny + 0.01, 0.212, 0.185, 0.200, 2.0),
            (nz + 0.34, 0, ny + 0.02, 0.220, 0.200, 0.220, 2.0)]
    m.add(tube(rows, [nz, nz + 0.12, nz + 0.34], 9))
    return m


# ------------------------------------------------------------------------------------------------ hair

HC = Vector((0, -0.01, CHIN + 0.56 * HEAD_H))               # centre the hair is combed round


def blend(keys, x):
    for (a0, e0), (a1, e1) in zip(keys, keys[1:]):
        if a0 <= x <= a1:
            t = (x - a0) / (a1 - a0)
            return e0 + (e1 - e0) * t * t * (3 - 2 * t)
    return keys[-1][1] if x > keys[-1][0] else keys[0][1]


class Scalp:
    def __init__(self, head):
        self.t = BVHTree.FromPolygons([tuple(v) for v in head.v], head.f, epsilon=0.0)

    def at(self, az, el, off=0.0):
        """az 0 = front, 90 = the character's right; el 90 = top."""
        a, e = math.radians(az), math.radians(el)
        d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
        hit = self.t.ray_cast(HC + d * 3, -d)
        r = (hit[0] - HC).length if hit[0] else 0.5
        if abs(az) < 25 and el < 5:
            r = min(r, 0.54)
        if 60 < abs(az) < 125 and el < 25:
            r = min(r, 0.56)                                # ignore the ear
        return HC + d * (r + off)

    @staticmethod
    def volume(az, el):
        """Thickness of the hair mass: full on top and in front, close at the sides."""
        a = abs((az + 180) % 360 - 180)
        top = blend([(-40, 0.0), (10, 0.35), (40, 0.85), (70, 1.0), (90, 1.0)], el)
        side = blend([(0, 0.150), (45, 0.120), (90, 0.075), (130, 0.110), (180, 0.130)], a)
        return side * (1 - top) + (0.185 + 0.03 * math.cos(math.radians(az - 30))) * top


def lock(path, widths, thick, shade=1.0):
    """A chunky strand: flat underside, ridged top, tapering to a point. path = points along the strand."""
    m = M()
    prev = None
    n = len(path)
    for i in range(n - 1):
        T = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        out = (path[i] - HC).normalized()
        out = (out - T * out.dot(T)).normalized()
        S = T.cross(out)
        w, h = widths[i], thick[i]
        c = path[i]
        pts = [c - S * w, c - S * w * 0.52 + out * h * 0.80, c + S * w * 0.10 + out * h, c + S * w * 0.62 + out * h * 0.62,
               c + S * w, c - out * (h * 0.4 + 0.055 * min(1.0, w / 0.12))]      # deep underside: no gaps to the hair mass
        r = m.ring(pts)
        if prev:
            m.bridge(prev, r, lambda k: shade * (0.88 if k >= 4 else (1.0 if k in (1, 2) else 0.93)))
        else:
            m.fan(r, c - T * w * 0.25, shade * 0.9, flip=True)
        prev = r
    m.fan(prev, path[-1], shade)
    return m


def catmull(pts, n):
    out = []
    P = [pts[0]] + list(pts) + [pts[-1]]
    for k in range(n):
        s = k / (n - 1) * (len(pts) - 1)
        i = min(int(s), len(pts) - 2)
        t = s - i
        a, b, c, d = P[i], P[i + 1], P[i + 2], P[i + 3]
        out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def hairline(az):
    """Elevation of the hair cap's edge."""
    a = abs(az)
    keys = [(0, 27), (30, 26), (52, 16), (66, 4), (76, -14), (84, -6), (100, 2), (112, -18), (130, -42), (180, -50)]
    for (a0, e0), (a1, e1) in zip(keys, keys[1:]):
        if a0 <= a <= a1:
            return e0 + (e1 - e0) * (a - a0) / (a1 - a0)
    return -50


def hair_swept(head):
    """hair_02 "Swept": short sides, thick top combed from a parting on the character's left to the right and back.
    One closed mass gives the volume; flat ridged locks lie half inside it, so there are never holes between them."""
    S = Scalp(head)
    m = M()
    azs = [0, 20, 38, 54, 68, 78, 88, 100, 114, 134, 157, 180]
    azs = azs + [-a for a in reversed(azs[1:-1])]
    prev = None
    LV = 6
    for lev in range(LV + 1):
        pts = []
        for az in azs:
            e0 = hairline(az)
            t = max(0, lev - 1) / (LV - 1)
            el = e0 + (80 - e0) * t
            off = -0.02 if lev == 0 else S.volume(az, el) * (0.55 if lev == 1 else 1.0)
            pts.append(S.at(az, el, off))
        r = m.ring(pts)
        if prev:
            m.bridge(prev, r, 0.80 if lev == 1 else 0.90)
        else:
            m.fan(r, HC, 0.8, True, flip=True)               # closes the mass inside the head
        prev = r
    m.fan(prev, S.at(0, 90, S.volume(0, 90)), 0.92)

    def L(keys, w, h, n=7, shade=1.0, tip=0.9, hug=0.45):
        """keys: (az, el, lift above the hair mass)."""
        k = len(keys) - 1
        settle = [1.0 - hug * max(0.0, (i / k - 0.45) / 0.55) for i in range(k + 1)]
        path = catmull([S.at(a, e, S.volume(a, e) * f + o * f) for (a, e, o), f in zip(keys, settle)], n)
        ws, hs = [], []
        for i in range(n):
            t = i / (n - 1)
            env = min(1.0, 0.45 + t * 2.0) * (1 - max(0.0, (t - 0.45) / 0.55) ** 1.5 * tip)
            ws.append(w * env)
            hs.append(h * (0.35 + 0.65 * env))
        m.add(lock(path, ws, hs, shade))
    # nape, lowest layer: long flat locks that start under the crown, unequal widths and ends
    L([(-120, 30, .00), (-122, 6, .005), (-124, -20, .01), (-130, -46, .015)], .17, .035, 6, shade=.90)
    L([(122, 30, .00), (124, 6, .005), (126, -20, .01), (124, -46, .015)], .17, .035, 6, shade=.90)
    L([(-158, 34, .00), (-154, 8, .005), (-152, -22, .01), (-160, -56, .02)], .23, .038, 6, shade=.93)
    L([(152, 34, .00), (156, 8, .005), (160, -22, .01), (152, -54, .02)], .23, .038, 6, shade=.95)
    L([(-176, 30, .00), (176, 4, .012), (178, -26, .015), (-172, -60, .02)], .16, .036, 6, shade=.97)
    # crown, combed back and right
    L([(-95, 70, .00), (-146, 62, .02), (-164, 42, .02), (-172, 16, .015), (178, -28, .015)], .27, .050, shade=.96)
    L([(-60, 70, .00), (170, 84, .03), (150, 62, .03), (146, 34, .025), (152, -12, .015)], .27, .055, shade=.99)
    L([(-70, 60, .00), (-104, 56, .02), (-126, 42, .02), (-136, 16, .015), (-146, -24, .015)], .25, .050, shade=1.0)
    L([(-50, 74, .00), (60, 82, .03), (104, 62, .03), (114, 40, .025), (122, 0, .015)], .24, .065, shade=.97)
    # sides
    L([(-48, 48, .00), (-68, 44, .02), (-94, 34, .02), (-114, 20, .02), (-124, 0, .015)], .17, .055, shade=.97)
    L([(-56, 30, .00), (-72, 26, .015), (-94, 18, .015), (-110, 6, .01), (-120, -12, .01)], .125, .045, 6, shade=.93)
    L([(62, 44, .00), (80, 36, .015), (100, 24, .015), (118, 4, .01)], .155, .050, 6, shade=.95)
    # sideburns
    for s in (1, -1):
        L([(s * 70, 18, -.02), (s * 74, 2, -.015), (s * 74, -24, -.035)], .070, .030, 5, shade=.86)
    # front: a lifted sweep from the parting to the right, three overlapping blades and one small counter lock
    L([(-34, 46, .00), (-44, 36, .02), (-54, 24, .02), (-62, 8, .01)], .115, .05, 6, shade=.92)
    L([(-36, 66, .00), (-4, 66, .04), (36, 56, .05), (62, 38, .03), (74, 14, .02)], .19, .085, shade=.97)
    L([(-34, 56, .00), (-12, 52, .05), (16, 42, .06), (40, 28, .04), (58, 6, .03)], .165, .085, shade=1.04)
    L([(-30, 46, .00), (-14, 40, .03), (6, 30, .03), (24, 18, .01), (38, 4, .01)], .125, .070, shade=.98)
    L([(-28, 40, .00), (-20, 32, .02), (-8, 22, .01), (4, 12, .00)], .070, .045, 6, shade=.93)
    return m


# ------------------------------------------------------------------------------------------------ outfit

def shell(rows, zs, seg, off, shape=None, shade=None, lip_lo=0.05, lip_hi=0.05, lip_shade=0.72):
    """A garment tube over a limb. Both hems turn inward so they look thick, and the inside is closed."""
    m = M()
    phis = [2 * math.pi * k / seg for k in range(seg)]

    def ring(z, dz=0.0, sub=0.0):
        row = spline(rows, z)
        pts = []
        for ph in phis:
            x, y = around(row, ph, off(z, ph) - sub)
            p = Vector((x, y, z + dz))
            pts.append(shape(p, ph) if shape else p)
        return m.ring(pts)
    lo_in = ring(zs[0], 0.012, lip_lo)
    prev = ring(zs[0])
    m.bridge(lo_in, prev, lip_shade)
    for i, z in enumerate(zs[1:]):
        r = ring(z)
        zz = (z + zs[i]) / 2
        m.bridge(prev, r, (lambda k, zz=zz: shade(zz, phis[k])) if shade else 1.0)
        prev = r
    m.bridge(prev, ring(zs[-1], -0.012, lip_hi), lip_shade)
    return m


def patch(fn, nu, nv, inner, shade=1.0):
    """An open sheet fn(u, v) with u, v in 0..1 and turned-in borders reaching inner(u, v)."""
    m = M()
    grid = [m.ring([fn(i / nu, j / nv) for i in range(nu + 1)]) for j in range(nv + 1)]
    for j in range(nv):
        m.bridge(grid[j], grid[j + 1], (lambda k, j=j: shade((k + .5) / nu, (j + .5) / nv)) if callable(shade) else shade,
                 closed=False)
    border = [(i, 0) for i in range(nu)] + [(nu, j) for j in range(nv)] + [(i, nv) for i in range(nu, 0, -1)] \
        + [(0, j) for j in range(nv, 0, -1)]
    outer = [grid[j][i] for i, j in border]
    inn = m.ring([inner(i / nu, j / nv) for i, j in border])
    m.bridge(inn, outer, 0.70)
    return m


def box(c, size, bevel=0.02, rot=None, shade=1.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
    m = M()
    bm.verts.index_update()
    for v in bm.verts:
        m.v.append((rot @ v.co if rot else v.co.copy()) + Vector(c))
    for f in bm.faces:
        m.face([v.index for v in f.verts], shade)
    bm.free()
    return m


def torso_at(z, ph, off):
    x, y = around(spline(TORSO, z), ph, off)
    return torso_shape(Vector((x, y, z)), ph)


def torso_front(x, z):
    """y of the torso's front surface at x."""
    row = spline(TORSO, z)
    y = row[1] + row[3] * (1 - min(1, abs(x) / row[2]) ** row[5]) ** (1 / row[5])
    return torso_shape(Vector((x, y, z)), 0).y


# pieces left out while an armour slot is shown (HERO-RIG.md, 10); the rest stays under the armour
COVER = {("UpperTorso", "Trim"): "Chest", ("UpperTorso", "Accent"): "Chest", ("LowerTorso", "Torso"): "Chest",
         ("LowerTorso", "Trim"): "Chest", ("LowerTorso", "Accent"): "Chest",
         ("LowerLeg", "Trim"): "Boots", ("LowerLeg", "Accent"): "Boots", ("Foot", "Trim"): "Boots"}


def outfit_traveller():
    """{(part, role): M}. role = the Looks.Outfit colour that tints it: Torso, Legs, Trim or Accent."""
    o = {}
    # shirt, seen in the open front of the jerkin
    o["UpperTorso", "Torso"] = shell(TORSO, [3.15, 3.40, 3.68, 3.92, 4.08, 4.20, 4.31], 13,
                                     lambda z, ph: 0.028 + 0.008 * math.sin(ph * 5 + z * 9) * (z < 3.9), torso_shape)

    # jerkin (leather), open at the front
    def gap(z):
        return math.radians(13 + 17 * max(0.0, min(1.0, (z - 3.3) / 0.9)))

    def jer(off):
        def f(u, v):
            z = 3.13 + v * (4.25 - 3.13)
            g = gap(z)
            return torso_at(z, g + u * (2 * math.pi - 2 * g), off + 0.012 * (v < 0.01))
        return f
    trim = patch(jer(0.072), 16, 6, jer(0.0), lambda u, v: 0.82 if (u < 0.06 or u > 0.94 or v < 0.15) else 1.0)

    # strap from the right shoulder to the left hip, front half and back half
    def strap(a0, a1, off, half=0.062):
        def f(u, v):
            return torso_at(4.24 - 1.0 * u ** 1.1 + (v - 0.5) * 2 * half, math.radians(a0 + (a1 - a0) * u), off)
        return f
    trim.add(patch(strap(48, -70, 0.108), 6, 1, strap(48, -70, 0.05), 0.80))
    trim.add(patch(strap(48, 290, 0.108), 9, 1, strap(48, 290, 0.05), 0.80))
    o["UpperTorso", "Trim"] = trim

    # scarf: one cowl with a spiral fold, lower at the front, then a knot and two short tails
    sc = M()
    seg = 14
    prof = [(0.150, -0.150), (0.205, -0.085), (0.190, -0.020), (0.125, 0.020), (0.150, 0.070), (0.120, 0.125),
            (0.045, 0.140), (-0.015, 0.085)]                 # distance from the neck, height
    prev = None
    for i, (d, h) in enumerate(prof):
        pts = []
        for k in range(seg):
            a = 2 * math.pi * k / seg
            fr = (1 + math.cos(a)) / 2
            w = 0.018 * math.sin(3 * a + i * 1.1) + 0.012 * math.sin(5 * a - i)
            low = max(0.0, 1 - i / 5)
            r = d * (0.85 + 0.25 * fr) + w
            pts.append((math.sin(a) * (0.235 + r + 0.05 * low), -0.03 + math.cos(a) * (0.205 + r),
                        4.385 + h + 0.026 * math.sin(a + i * 0.7) - 0.065 * fr * low + 0.02 * (1 - fr)))
        r = sc.ring(pts)
        if prev:
            sc.bridge(prev, r, 0.80 if i == 3 else 1.0)
        prev = r
    knot = Vector((-0.16, 0.385, 4.25))
    sc.add(worm([knot + Vector((-0.05, -0.02, 0.05)), knot, knot + Vector((0.03, 0.0, -0.06))], [0.075, 0.088, 0.065], 8))

    def tail(off, dx, ln, w):
        def f(u, v):
            z = 4.24 - v * ln
            x = knot.x + dx * (0.4 + 1.6 * v) + (u - 0.5) * 2 * w * (0.65 + 0.6 * v)
            z2 = z - (0.05 * (1 - abs(u - 0.5) * 2) if v > 0.99 else 0)
            return Vector((x, torso_front(x, z) + off + 0.03 * math.sin(v * 5) * (1 - v) + 0.012 * math.sin(u * 6.3), z2))
        return f
    for dx, ln, w, h in ((-0.06, 0.52, 0.085, 0.135), (0.05, 0.36, 0.07, 0.12)):
        sc.add(patch(tail(h, dx, ln, w), 2, 4, tail(0.075, dx, ln, w)))
    o["UpperTorso", "Accent"] = sc

    # lower torso: belt, buckle, pouch, shirt tails (open at the front so the legs can swing)
    def skirt_off(z, ph):
        t = max(0.0, min(1.0, (3.02 - z) / 0.62))
        return 0.045 + 0.115 * t + 0.016 * t * math.sin(ph * 7)

    def tails(off):
        def f(u, v):
            ph = math.radians(9) + u * (2 * math.pi - math.radians(18))
            z = 2.98 - v * (0.55 + 0.06 * math.cos(ph * 2))
            x, y = around(spline(TORSO, max(z, 2.62)), ph, skirt_off(z, ph) + off)
            return Vector((x, y, z))
        return f
    o["LowerTorso", "Torso"] = patch(tails(0), 18, 3, tails(-0.045), lambda u, v: 1.0)
    bz = 2.985
    belt = shell(TORSO, [bz - .075, bz - .055, bz + .055, bz + .075], 16,
                 lambda z, ph: 0.092 if abs(z - bz) < 0.06 else 0.076)
    tilt = Matrix.Rotation(math.radians(38), 3, "Z")
    belt.add(box((-0.50, 0.245, 2.79), (0.24, 0.15, 0.27), 0.035, tilt))
    belt.add(box((-0.525, 0.285, 2.875), (0.26, 0.13, 0.12), 0.03, tilt, 0.82))
    o["LowerTorso", "Trim"] = belt
    bu = M()
    fy = spline(TORSO, bz)[3] + 0.105
    for dx, dz, sx, sz in ((0, 0.075, 0.22, 0.04), (0, -0.075, 0.22, 0.04), (0.092, 0, 0.04, 0.19), (-0.092, 0, 0.04, 0.19),
                           (0.03, 0, 0.12, 0.03)):
        bu.add(box((dx, fy, bz + dz), (sx, 0.045, sz), 0))
    o["LowerTorso", "Accent"] = bu

    # sleeves: close at the shoulder, looser toward the elbow, gathered into a rolled cuff
    def sl(z, ph):
        if z < 3.475:
            return 0.082 if 3.37 < z < 3.46 else 0.062      # the cuff
        t = (4.01 - z) / 0.55
        sag = 0.012 * (1 - math.cos(ph)) * t
        return 0.026 + 0.034 * t ** 1.4 + sag + 0.013 * math.sin(ph * 3 + z * 17) * min(1, t * 2)
    zs = [3.355, 3.375, 3.455, 3.47, 3.52, 3.65, 3.78, 3.90, 4.01]
    sleeve = shell(ARM, zs, 12, sl, shade=lambda z, p: 0.88 if z < 3.475 else 1.0)
    row = spline(ARM, 4.01)
    top = list(range(12 * len(zs), 12 * len(zs) + 12))      # the ring at the shoulder (after the inner hem ring)
    big = tuple(row[:2]) + (row[2] + 0.026, row[3] + 0.026, row[4] + 0.026, 2.0)
    cap_rings(sleeve, top, big, 4.01, 1)
    o["RightUpperArm", "Torso"] = sleeve
    # bracer with two straps
    o["RightLowerArm", "Trim"] = shell(ARM, [2.545, 2.57, 2.76, 2.93, 2.955], 12,
                                       lambda z, ph: 0.040 + (0.016 if (z < 2.56 or z > 2.94) else 0),
                                       shade=lambda z, p: 0.84 if (z < 2.57 or z > 2.93) else 1.0)
    bs = shell(ARM, [2.63, 2.68], 12, lambda z, ph: 0.062)
    bs.add(shell(ARM, [2.81, 2.86], 12, lambda z, ph: 0.062))
    o["RightLowerArm", "Accent"] = bs

    # trousers: the body's own legs, tinted, with a loose layer that closes again above the knee
    def tr(z, ph):
        t = (2.54 - z) / 1.06
        return 0.004 + 0.032 * math.sin(math.pi * min(1, t)) + 0.012 * math.sin(ph * 3 + z * 13) * math.sin(math.pi * min(1, t))
    o["RightUpperLeg", "Legs"] = shell(LEG, [1.47, 1.62, 1.86, 2.12, 2.38, 2.54], 12, tr, lip_lo=0.02, lip_hi=0.02, lip_shade=1.0)
    # boots: a shaft that widens to a turned-down cuff
    o["RightLowerLeg", "Trim"] = shell(LEG, [0.34, 0.48, 0.70, 0.94, 1.16], 12, lambda z, ph: 0.046 + 0.012 * (z - 0.34))
    o["RightLowerLeg", "Accent"] = shell(LEG, [1.02, 1.05, 1.23, 1.27], 12,
                                         lambda z, ph: 0.075 + 0.030 * (1.27 - z) / 0.25 if 1.03 < z < 1.24 else 0.066)
    boot = foot_loft(0.030)
    ax, ay, _ = JOINTS["RightAnkle"]
    ks = [(y, cx, w) for y, cx, w, *_ in FOOT]
    loop = [(ax + cx + w + 0.040, ay + 0.05 + y * 1.07) for y, cx, w in ks] + \
           [(ax + cx - w - 0.040, ay + 0.05 + y * 1.07) for y, cx, w in reversed(ks)]
    m = M()                                                 # sole
    a = m.ring([(x, y, 0.0) for x, y in loop])
    b = m.ring([(x, y, 0.075) for x, y in loop])
    m.bridge(a, b, 0.62)
    cy = sum(p[1] for p in loop) / len(loop)
    m.fan(a, (ax, cy, 0.0), 0.62, flip=True)
    m.fan(b, (ax, cy, 0.080), 0.62)
    boot.add(m)
    o["RightFoot", "Trim"] = boot
    for (part, role), me in list(o.items()):
        if part.startswith("Right"):
            o["Left" + part[5:], role] = me.mirrored()
    return o


# ------------------------------------------------------------------------------------------------ objects, paint

SKIN_PARTS = {"Head", "RightHand", "LeftHand", "RightLowerArm", "LeftLowerArm", "RightUpperArm", "LeftUpperArm"}


def make_object(m, name, sharp=48):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in m.v], [], m.f)
    me.update()
    a = me.attributes.new("shade", "FLOAT", "FACE")
    a.data.foreach_set("value", m.shade)
    a = me.attributes.new("cap", "FLOAT", "FACE")
    a.data.foreach_set("value", [1.0 if c else 0.0 for c in m.cap])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(sharp))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def world_bvh(obs):
    vs, fs = [], []
    for o in obs:
        k = len(vs)
        vs += [o.matrix_world @ v.co for v in o.data.vertices]
        fs += [tuple(i + k for i in p.vertices) for p in o.data.polygons]
    return BVHTree.FromPolygons(vs, fs)


_DIRS = []


def occlusion(tree, p, n, reach=0.55):
    if not _DIRS:
        rng = random.Random(3)
        while len(_DIRS) < 40:
            d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
            if 0.05 < d.length < 1:
                _DIRS.append(d.normalized())
    hit = tot = 0.0
    for d in _DIRS:
        k = d.dot(n)
        if k < 0:
            d, k = -d, -k
        tot += k
        h = tree.ray_cast(p + n * 0.012, d, reach)
        if h[0] is not None:
            hit += k * (1 - h[3] / reach) ** 0.5
    return 1 - hit / tot


def paint(ob, tree, kind, low=0.66):
    """Neutral colour: occlusion, a soft top-to-bottom fall-off, panel shades, and warm blood in skin shadows."""
    me = ob.data
    M4 = ob.matrix_world
    caps = [d.value > 0.5 for d in me.attributes["cap"].data]
    shades = [d.value for d in me.attributes["shade"].data]
    ao = [occlusion(tree, M4 @ v.co, v.normal) for v in me.vertices]
    zs = [(M4 @ v.co).z for v in me.vertices]
    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            a = 0.90 if caps[p.index] else ao[vi]
            a = max(0.0, min(1.0, (a - 0.15) / 0.75))
            if ob.name == "Head" and not caps[p.index]:
                q = M4 @ me.vertices[vi].co
                if q.y > 0.34 and abs(q.x) < 0.34 and q.z > CHIN + 0.10 * HEAD_H:
                    a = max(a, 0.86)                        # keep the face itself clean for the decal
            v = (low + (1 - low) * a) * shades[p.index]
            if kind == "skin":
                c = (v ** 0.55, v ** 1.05, v ** 1.10)
                if ob.name == "Head":
                    q = M4 @ me.vertices[vi].co
                    h = (q.z - CHIN) / HEAD_H
                    fr = max(0.0, min(1.0, (q.y - 0.15) / 0.25))
                    warm = 0.06 * gauss(abs(q.x) - 0.30, 0.13) * gauss(h - 0.30, 0.10) * fr \
                        + 0.06 * gauss(q.x, 0.08) * gauss(h - 0.31, 0.06) * fr \
                        + 0.10 * max(0.0, min(1.0, (abs(q.x) - 0.548) / 0.02))
                    c = (c[0], c[1] * (1 - warm), c[2] * (1 - warm))
            else:
                v *= (0.90 + 0.10 * min(1.0, zs[vi] / 4.4)) if kind == "cloth" else 1.0
                c = (v ** 1.02, v, v ** 0.95)
            col.data[li].color_srgb = (min(1, c[0]), min(1, c[1]), min(1, c[2]), 1.0)
    me.color_attributes.active_color = col
    for n in ("shade", "cap"):
        me.attributes.remove(me.attributes[n])


def centre_origin(ob):
    vs = [v.co for v in ob.data.vertices]
    c = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])
    ob.data.transform(Matrix.Translation(-c))
    ob.location = c


def size_of(ob):
    vs = [v.co for v in ob.data.vertices]
    return Vector([max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)])


def head_uv(ob):
    """Flat projection from the front over the whole bounding box: u = left to right as seen from the front, v = up.
    A Decal that is projected on the Front face and one that uses the mesh UVs then land in the same place."""
    me = ob.data
    s = size_of(ob)
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        front = p.normal.y > 0.12 and p.center.y > 0.0
        for li in p.loop_indices:
            c = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 - c.x / s.x, 0.5 + c.z / s.z) if front else (0.004, 0.996)


# ------------------------------------------------------------------------------------------------ face texture

def paint_face(head, folder, px=1024):
    """face_01 "Steady": lines (brows, lids, whites, pupils, mouth) and a separate grey iris layer to tint."""
    s, c = size_of(head), head.location
    ss = 2
    n = px * ss
    u = (np.arange(n, dtype=np.float32) + 0.5) / n
    X = np.repeat(((0.5 - u) * s.x + c.x)[None, :], n, 0)    # the character's right is on the left of the image
    Z = np.repeat(((u - 0.5) * s.z + c.z)[:, None], n, 1)    # row 0 = bottom (Blender image order)
    aa = 1.2 * s.z / n
    EK = 1.08                                                # eye size

    def cover(d):                                            # signed distance in studs -> alpha
        return np.clip(0.5 - d / aa, 0, 1)
    rgb = np.zeros((n, n, 3), np.float32)
    al = np.zeros((n, n), np.float32)
    eye = np.zeros((n, n), np.float32)
    eye_a = np.zeros((n, n), np.float32)

    def over(a, colour):
        nonlocal rgb, al
        colour = np.array(colour, np.float32) / 255.0
        na = a + al * (1 - a)
        k = np.where(na > 0, a / np.maximum(na, 1e-6), 0)[..., None]
        rgb = rgb * (1 - k) + colour * k
        al = na

    ez = CHIN + 0.452 * HEAD_H
    for sgn in (1, -1):
        x = (X * sgn / HK - 0.208) / EK                      # + = outward
        z = (Z - ez) / HK / EK
        hw = 0.112
        q = np.clip(x / hw, -1.0, 1.0)
        # lids: the upper one peaks inside of the middle; the outer corner sits a little higher
        top = 0.066 * (1 - np.abs(q + 0.05) ** 3.0 / 1.16) + 0.010 * q
        bot = -0.066 * (1 - np.abs(q - 0.05) ** 2.6 / 1.16) + 0.014 * q
        inside = np.maximum(np.maximum(z - top, bot - z), np.abs(x) - hw)
        white = cover(inside)
        over(white, (250, 246, 240))
        over(white * np.clip((z - (top - 0.038)) / 0.030, 0, 1) * 0.42, (120, 104, 122))   # shadow of the lid
        # iris: a hole in the lines layer, filled by the eye layer behind it
        ix, iz = x + 0.004, z + 0.002
        ir = np.sqrt((ix / 0.0600) ** 2 + (iz / 0.0700) ** 2)
        al = al * (1 - cover((ir - 1) * 0.062) * white)
        g = 0.52 + 0.55 * np.clip((0.055 - iz) / 0.115, 0, 1)
        g = np.where(ir > 0.84, g * 0.58, g)                 # dark ring round the iris
        g = g + 0.16 * np.exp(-((ix / 0.030) ** 2 + ((iz + 0.036) / 0.018) ** 2))
        g = np.where(iz > 0.020, g * 0.82, g)
        grow = cover((ir - 1.06) * 0.062) * white
        eye = np.where(grow > 0, np.clip(g, 0, 1), eye)
        eye_a = np.maximum(eye_a, grow)
        pr = np.sqrt((ix / 0.0270) ** 2 + ((iz - 0.002) / 0.0340) ** 2)
        over(cover((pr - 1) * 0.029) * white, (22, 16, 20))
        # highlights: on the same side in both eyes
        hx = (X / HK - sgn * 0.208) / EK
        over(cover((np.sqrt(((hx - 0.022) / 0.018) ** 2 + ((z - 0.027) / 0.021) ** 2) - 1) * 0.018) * white, (255, 255, 255))
        over(cover((np.sqrt(((hx + 0.024) / 0.009) ** 2 + ((z + 0.030) / 0.010) ** 2) - 1) * 0.009) * white * 0.8,
             (255, 255, 255))
        # upper lash line: thin inside, thick and winged outside
        qq = np.clip(x / hw, -1.05, 1.22)
        lt = 0.066 * (1 - np.abs(np.clip(qq, -1, 1) + 0.05) ** 3.0 / 1.16) + 0.010 * qq
        lt = np.where(qq > 1, lt + (qq - 1) * 0.10, lt)
        th = 0.0115 + 0.0095 * np.clip((qq + 1) / 2, 0, 1) - np.clip((qq - 0.86) / 0.36, 0, 1) * 0.0195
        over(cover(np.maximum(np.abs(z - lt - th * 0.45) - th, np.maximum(x - 1.20 * hw, -x - 1.03 * hw))), (44, 28, 28))
        # lower lash, soft, outer half only
        lb = np.abs(z - bot + 0.004) - 0.0045 * np.clip((q + 0.5), 0, 1)
        over(cover(np.maximum(lb, np.abs(x) - hw)) * 0.75, (92, 58, 52))
        # crease above the lid
        over(cover(np.maximum(np.abs(z - (top + 0.036)) - 0.0035, np.abs(x - 0.01) - 0.082)) * 0.38, (120, 70, 58))
        # brow: low at the nose, a clean arch, tapering outward
        bx = np.clip((x + 0.118) / 0.262, 0, 1)
        bz = 0.112 + 0.052 * np.sin(np.clip(bx * 1.18, 0, 1) * math.pi * 0.62) \
            - 0.022 * np.clip((bx - 0.68) / 0.32, 0, 1) ** 1.5
        bt = 0.0225 * (1 - 0.86 * np.clip((bx - 0.38) / 0.62, 0, 1) ** 1.4) * np.clip(0.62 + bx * 3.2, 0, 1)
        over(cover(np.maximum(np.abs(z - bz) - bt, np.maximum(-0.118 - x + (z - bz) * 0.35, x - 0.144))), (66, 42, 32))
    # mouth: a closed, slightly firm line with a hint of a smile on one side, and the shadow under the lip
    mz = CHIN + 0.160 * HEAD_H
    q = X / 0.112
    curve = mz + 0.010 * np.abs(q) ** 2.2 - 0.004 * np.cos(q * 3.1) + 0.003 * q
    th = 0.0078 * np.clip(1.12 - np.abs(q) ** 2.4, 0, 1)
    over(cover(np.maximum(np.abs(Z - curve) - th, np.abs(X) - 0.115)), (98, 48, 44))
    lip = np.sqrt((X / 0.052) ** 2 + ((Z - mz + 0.043) / 0.0085) ** 2)
    over(np.clip(1.3 - lip, 0, 1) * 0.30, (120, 60, 50))

    def save(name, col, a, bleed):
        def down(im):
            return im.reshape(px, ss, px, ss, -1).mean((1, 3))
        a2 = down(a[..., None])
        c2 = down(col * a[..., None]) / np.maximum(a2, 1e-5)
        c2 = np.where(a2 > 0.002, c2, np.array(bleed))       # colour under transparent pixels, for clean mipmaps
        img = bpy.data.images.new(name, px, px, alpha=True)
        img.alpha_mode = "STRAIGHT"
        img.pixels.foreach_set(np.concatenate([np.clip(c2, 0, 1), a2], 2).astype(np.float32).ravel())
        img.filepath_raw = os.path.join(folder, name + ".png")
        img.file_format = "PNG"
        img.save()
        return img
    return (save("face_01_lines", rgb, al, (0.30, 0.20, 0.17)),
            save("face_01_eyes", np.repeat(eye[..., None], 3, 2), eye_a, (0.6, 0.6, 0.6)))


# ------------------------------------------------------------------------------------------------ data and export

def rbx(v):
    return [round(v[0], 4) + 0.0, round(v[2], 4) + 0.0, round(-v[1], 4) + 0.0]


ACCESSORY = {  # Roblox attachment points (world, Blender coordinates)
    "Head": {"HatAttachment": (0, 0, 5.82), "HairAttachment": (0, 0, 5.82), "FaceFrontAttachment": (0, 0.53, 5.12),
             "FaceCenterAttachment": (0, 0, 5.12)},
    "UpperTorso": {"NeckAttachment": (0, -0.03, 4.38), "BodyFrontAttachment": (0, 0.40, 3.85),
                   "BodyBackAttachment": (0, -0.38, 3.85), "LeftCollarAttachment": (-0.42, -0.02, 4.29),
                   "RightCollarAttachment": (0.42, -0.02, 4.29)},
    "LowerTorso": {"WaistFrontAttachment": (0, 0.28, 3.02), "WaistBackAttachment": (0, -0.27, 3.02),
                   "WaistCenterAttachment": (0, 0, 3.02)},
    "RightUpperArm": {"RightShoulderAttachment": (0.785, -0.02, 4.28)},
    "LeftUpperArm": {"LeftShoulderAttachment": (-0.785, -0.02, 4.28)},
    "RightHand": {"RightGripAttachment": (0.828, 0.0, 2.202)},
    "LeftHand": {"LeftGripAttachment": (-0.828, 0.0, 2.202)},
    "RightFoot": {"RightFootAttachment": (0.345, 0.0, 0.0)},
    "LeftFoot": {"LeftFootAttachment": (-0.345, 0.0, 0.0)},
}


def piece_part(o):
    return "Head" if o.name == "Hair" else o.name.split("_")[0]


def write_data(body, extra):
    loc = {o.name: Vector(o.location) for o in body}
    d = {"units": "studs; Roblox axes (x right, y up, -z front); feet on y = 0, body centred on x = z = 0",
         "HumanoidRootPart": {"Size": [2, 2, 1], "Centre": [0, JOINTS["Root"][2] + 1, 0],
                              "Attachments": {"RootRigAttachment": [0, -1, 0], "RootAttachment": [0, 0, 0]}},
         "HipHeight": JOINTS["Root"][2], "Parts": {}, "Joints": {}, "Pieces": {}}
    for ob in body:
        d["Parts"][ob.name] = {"Size": [abs(x) for x in rbx(size_of(ob))], "Centre": rbx(ob.location),
                               "Tris": len(ob.data.polygons), "LookTint": look_tint(ob.name), "Attachments": {}}
    for part, parent, joint in TREE:
        w = Vector(JOINTS[joint])
        a = rbx(w - loc[part])
        d["Parts"][part]["Attachments"][joint + "RigAttachment"] = a
        if parent == "HumanoidRootPart":
            b = [0, -1, 0]
        else:
            b = rbx(w - loc[parent])
            d["Parts"][parent]["Attachments"][joint + "RigAttachment"] = b
        d["Joints"][joint] = {"Part0": parent, "Part1": part, "World": rbx(w), "C0": b, "C1": a}
    for part, pts in ACCESSORY.items():
        for n, p in pts.items():
            d["Parts"][part]["Attachments"][n] = rbx(Vector(p) - loc[part])
    for o in extra:
        part = piece_part(o)
        role = "Hair" if o.name == "Hair" else o.name.split("_")[1]
        side = part[5:] if part.startswith("Right") else part[4:] if part.startswith("Left") else part
        d["Pieces"][o.name] = {"Part": part, "LookTint": role, "Cover": COVER.get((side, role)),
                               "Size": [abs(x) for x in rbx(size_of(o))],
                               "OffsetFromPart": rbx(Vector(o.location) - loc[part]), "Tris": len(o.data.polygons)}
    with open(os.path.join(OUT, "hero_body.json"), "w") as f:
        json.dump(d, f, indent=1)
    return d


def plain_material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.9
    v = m.node_tree.nodes.new("ShaderNodeVertexColor")
    v.layer_name = "Col"
    m.node_tree.links.new(v.outputs["Color"], b.inputs["Base Color"])
    return m


def swap_colours(obs, on):
    """COLOR_0 must hold the sRGB values as they are (pack convention): swapped in for the export only."""
    for o in obs:
        ca = o.data.color_attributes
        if on:
            a = np.empty(len(ca["Col"].data) * 4, np.float32)
            ca["Col"].data.foreach_get("color_srgb", a)
            x = ca.new("ColX", "FLOAT_COLOR", "CORNER")
            x.data.foreach_set("color", a)
            ca.active_color = ca["ColX"]
            ca.render_color_index = ca.find("ColX")
        else:
            ca.remove(ca["ColX"])
            ca.active_color = ca["Col"]
            ca.render_color_index = ca.find("Col")


def export(obs, name, extra=(), **kw):
    swap_colours(obs, True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in list(obs) + list(extra):
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    p = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", use_selection=True, export_apply=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_normals=True,
                              export_texcoords=True, export_animations=False, export_extras=True, **kw)
    swap_colours(obs, False)
    print("GLB %s objects=%d tris=%d" % (p, len(obs), sum(len(o.data.polygons) for o in obs)))


def export_outfit(outfit, body, data):
    """One empty per R15 part (at that part's centre, = WorldPivot), the pieces under it, attributes as extras."""
    loc = {o.name: Vector(o.location) for o in body}
    for o in body:
        o.name += "__"
    empties = {}
    for o in outfit:
        part = piece_part(o)
        info = data["Pieces"][o.name]
        if part not in empties:
            e = bpy.data.objects.new(part, None)
            e.location = loc[part]
            e["RefSize"] = data["Parts"][part]["Size"]
            bpy.context.scene.collection.objects.link(e)
            empties[part] = e
        o["LookTint"] = info["LookTint"]
        if info["Cover"]:
            o["Cover"] = info["Cover"]
        o.parent = empties[part]
        o.location = Vector(o.location) - loc[part]
    bpy.context.view_layer.update()
    export(outfit, "outfit_traveller", empties.values())
    for o in outfit:
        o.location = Vector(o.location) + loc[piece_part(o)]
        o.parent = None
    for e in empties.values():
        bpy.data.objects.remove(e, do_unlink=True)
    for o in body:
        o.name = o.name[:-2]


def export_rigged(body):
    """The same body with an R15 armature, each part fully weighted to its own bone (a second way in)."""
    arm = bpy.data.armatures.new("Rig")
    ao = bpy.data.objects.new("Rig", arm)
    bpy.context.scene.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}

    def bone(n, head, parent):
        b = arm.edit_bones.new(n)
        b.head, b.tail = head, Vector(head) + Vector((0, 0, 0.2))
        b.parent = eb.get(parent)
        eb[n] = b
    bone("Root", JOINTS["Root"], None)
    bone("HumanoidRootNode", JOINTS["Root"], "Root")
    for part, parent, joint in TREE:
        bone(part, JOINTS[joint], "HumanoidRootNode" if parent == "HumanoidRootPart" else parent)
    bpy.ops.object.mode_set(mode="OBJECT")
    copies = []
    for o in body:
        n = o.name
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        o.name = n + "__"
        c.name = c.data.name = n + "_Geo"
        c.vertex_groups.new(name=n).add(range(len(c.data.vertices)), 1.0, "REPLACE")
        c.data.transform(Matrix.Translation(c.location))
        c.location = (0, 0, 0)
        c.parent = ao
        c.modifiers.new("a", "ARMATURE").object = ao
        copies.append(c)
    export(copies, "hero_body_rigged", (ao,), export_skins=True)
    wipe(copies + [ao])
    for o in body:
        o.name = o.name[:-2]


# ------------------------------------------------------------------------------------------------ posing

def J(x=0, y=0, z=0, t=(0, 0, 0)):
    """CharacterAnimator.J: degrees in Roblox axes, order Y-X-Z, translation in Roblox studs -> a Blender matrix."""
    rx = Matrix.Rotation(math.radians(x), 4, "X")                  # Roblox X = Blender X
    ry = Matrix.Rotation(math.radians(y), 4, "Z")                  # Roblox Y = Blender Z
    rz = Matrix.Rotation(math.radians(z), 4, Vector((0, -1, 0)))   # Roblox Z = Blender -Y
    return Matrix.Translation((t[0], -t[2], t[1])) @ ry @ rx @ rz


def pose_matrices(pose):
    W = {"HumanoidRootPart": Matrix.Identity(4)}
    for part, parent, joint in TREE:
        p = Matrix.Translation(JOINTS[joint])
        W[part] = W[parent] @ p @ pose.get(joint, Matrix.Identity(4)) @ p.inverted()
    return W


GUARD = {
    "Root": J(0, 0, 0, (0, -0.16, 0)), "Waist": J(-6, -24, 0), "Neck": J(4, 22, 0),
    "RightShoulder": J(38, -14, 14), "RightElbow": J(72), "RightWrist": J(-14, 0, 0),
    "LeftShoulder": J(52, 6, -12), "LeftElbow": J(62), "LeftWrist": J(0, 0, 0),
    "RightHip": J(-16, -12, 8), "RightKnee": J(-22), "RightAnkle": J(22, 0, -8),
    "LeftHip": J(30, 6, -7), "LeftKnee": J(-34), "LeftAnkle": J(4, 0, 7),
}
RUN = {
    "Root": J(-12, 0, 0, (0, -0.02, 0)), "Waist": J(-6, 14, 0), "Neck": J(12, -12, 0),
    "RightShoulder": J(-44, 0, 10), "RightElbow": J(74), "LeftShoulder": J(46, 0, -8), "LeftElbow": J(86),
    "RightHip": J(68, 0, 0), "RightKnee": J(-84), "RightAnkle": J(8),
    "LeftHip": J(-24, 0, 0), "LeftKnee": J(-42), "LeftAnkle": J(-24),
}
BEND = {
    "RightShoulder": J(90, 0, 0), "RightElbow": J(90), "RightWrist": J(-30),
    "LeftShoulder": J(0, 0, -90), "LeftElbow": J(90), "LeftWrist": J(30),
    "RightHip": J(90, 0, 0), "RightKnee": J(-90), "RightAnkle": J(20),
    "LeftHip": J(-20, 0, 0), "LeftKnee": J(-90), "LeftAnkle": J(-30),
    "Waist": J(-20, 30, 0), "Neck": J(10, 40, 0),
}


# ------------------------------------------------------------------------------------------------ pictures

def lin(c):
    return tuple((x / 255 / 12.92 if x / 255 <= 0.04045 else ((x / 255 + 0.055) / 1.055) ** 2.4) for x in c) + (1.0,)


LOOK = dict(skin=(204, 150, 112), hair=(96, 64, 40), eyes=(92, 62, 38), Torso=(214, 200, 172), Legs=(112, 84, 60),
            Trim=(86, 62, 44), Accent=(150, 120, 80))
SUIT = dict(LOOK, Torso=(74, 84, 104), Legs=(74, 84, 104), bare=True)      # the plain undersuit without an outfit


def tint_material(name, colour, rough=0.75, face=None, eyes=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.25
    v = nt.nodes.new("ShaderNodeVertexColor")
    v.layer_name = "Col"

    def mix(a, bb, mode="MULTIPLY", fac=1.0):
        n = nt.nodes.new("ShaderNodeMix")
        n.data_type, n.blend_type = "RGBA", mode
        for s, val in ((n.inputs[0], fac), (n.inputs[6], a), (n.inputs[7], bb)):
            if hasattr(val, "is_output"):
                nt.links.new(val, s)
            else:
                s.default_value = val
        return n.outputs[2]
    c = mix(v.outputs["Color"], lin(colour))
    if face:
        for img, tint in ((face[1], eyes), (face[0], None)):
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = img
            col = mix(t.outputs["Color"], lin(tint)) if tint else t.outputs["Color"]
            c = mix(c, col, "MIX", t.outputs["Alpha"])
    nt.links.new(c, b.inputs["Base Color"])
    return m


def studio():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 48
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background") or w.node_tree.nodes.new("ShaderNodeBackground")
    bg.inputs[0].default_value = lin((150, 176, 214))
    bg.inputs[1].default_value = 0.72

    def sun(rot, e, col, shadow):
        s = bpy.data.lights.new("s", "SUN")
        s.energy, s.color, s.angle, s.use_shadow = e, col, 0.06, shadow
        o = bpy.data.objects.new("s", s)
        o.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(o)
    sun((-46, 30, 0), 3.0, (1.0, 0.92, 0.79), True)          # key from the front, over the shoulder of the camera
    sun((62, -28, 0), 0.55, (0.66, 0.79, 1.0), True)         # cool rim from behind
    g = bpy.data.meshes.new("g")
    g.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
    sc.collection.objects.link(bpy.data.objects.new("ground", g))
    m = bpy.data.materials.new("g")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((116, 128, 104))
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
    g.materials.append(m)
    return sc


def shoot(sc, name, eye, target, res, lens=70, fov=None):
    cd = bpy.data.cameras.new("c")
    if fov:
        cd.sensor_fit, cd.angle = "VERTICAL", math.radians(fov)
    else:
        cd.lens = lens
    o = bpy.data.objects.new("c", cd)
    o.location = eye
    o.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)
    sc.camera = o
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = os.path.join(SHOTS, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("SHOT", sc.render.filepath)
    bpy.data.objects.remove(o, do_unlink=True)


def dress(obs, look, imgs):
    """obs: [(object, part, role)]. Fresh preview materials for one look, following LookTint."""
    mats = {}
    for o, part, role in obs:
        if role == "Body":
            role = {"Skin": "skin", "Arms": "Arms" if "Arms" in look else "skin"}.get(look_tint(part), look_tint(part))
            if part == "Head":
                role = "face"
            if look.get("bare") and part.endswith("UpperArm"):
                role = "Torso"
        if role not in mats:
            if role == "face":
                mats[role] = tint_material(role, look["skin"], 0.7, imgs, look["eyes"])
            else:
                mats[role] = tint_material(role, look[role], 0.55 if role == "hair" else 0.75)
        o.data.materials.clear()
        o.data.materials.append(mats[role])


def clone(obs, W, offset):
    out = []
    for o, part, role in obs:
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        c.matrix_world = Matrix.Translation(offset) @ W[part] @ Matrix.Translation(o.location)
        out.append((c, part, role))
    return out


def wipe(objs):
    for o in objs:
        me = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        if isinstance(me, bpy.types.Mesh) and me.users == 0:
            bpy.data.meshes.remove(me)


def weapon(name, W, length, blade):
    """A weapon GLB at its game size (longest side = length). W is the grip frame, or the shield's back-face frame."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in new if o.type == "MESH" for v in o.data.vertices]
    z0, z1 = min(p.z for p in pts), max(p.z for p in pts)
    if blade:                                                # grip = halfway between the pommel and the guard
        guard = max((p for p in pts if p.z < (z0 + z1) / 2), key=lambda p: abs(p.x) + abs(p.y)).z
        c = Vector((0, 0, (z0 + guard) / 2))
    else:
        c = Vector((0, min(p.y for p in pts), (z0 + z1) / 2))
    A = Matrix.Scale(length / (z1 - z0), 4) @ Matrix.Translation(-c)
    for o in new:
        if o.parent is None:
            o.matrix_world = W @ A @ o.matrix_world
    return new


def ground_shift(obs):
    bpy.context.view_layer.update()
    z = min((o.matrix_world @ v.co).z for o, *_ in obs for v in o.data.vertices)
    for o, *_ in obs:
        o.location.z -= z
    bpy.context.view_layer.update()
    return -z


def block_figure(x):
    """The standard blocky avatar at 5.2 studs, for scale."""
    a = bpy.data.materials.new("bf")
    a.use_nodes = True
    a.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((204, 150, 112))
    b = a.copy()
    b.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((66, 84, 120))
    k = 5.2 / 5.0
    out = []
    for loc, size, mat in (((0, 0, 3), (2, 1, 2), b), ((-0.51, 0, 1), (0.98, 1, 2), b), ((0.51, 0, 1), (0.98, 1, 2), b),
                           ((-1.51, 0, 3), (0.98, 1, 2), a), ((1.51, 0, 3), (0.98, 1, 2), a), ((0, 0, 4.5), (1.2, 1.2, 1), a)):
        o = make_object(box((0, 0, 0), [s * k for s in size], 0.05), "bf", 30)
        o.location = (x + loc[0] * k, loc[1] * k, loc[2] * k)
        o.data.materials.append(mat)
        out.append(o)
    return out


def pictures(body, hair, outfit, imgs, views, r):
    sc = studio()
    full = [(o, o.name, "Body") for o in body] + [(o, piece_part(o), o.name.split("_")[1]) for o in outfit] \
        + [(hair, "Head", "hair")]
    bare = [t for t in full if t[2] == "Body"]
    T = Vector((0, 0, 2.95))
    for o, *_ in full:
        o.hide_render = True

    def scene(obs, pose, lk, offset=(0, 0, 0), yaw=0):
        turn = Matrix.Rotation(math.radians(yaw), 4, "Z")
        c = clone(obs, {k: turn @ w for k, w in pose_matrices(pose).items()}, Vector(offset))
        for o, *_ in c:
            o.hide_render = False
        dress(c, lk, imgs)
        bpy.context.view_layer.update()
        return c

    def clear(c):
        wipe([t[0] for t in c])
    portrait = (int(r * 0.8), r)
    D = 15.5
    if views & {"front", "side", "34", "back", "face", "phone", "hand"}:
        c = scene(full, {}, LOOK)
        if "front" in views:
            shoot(sc, "front", T + Vector((0, D, 0.6)), T, portrait)
        if "side" in views:
            shoot(sc, "side", T + Vector((D, 0, 0.6)), T, portrait)
        if "34" in views:
            shoot(sc, "three-quarter", T + Vector((D * 0.56, D * 0.80, 2.0)), T, portrait)
        if "face" in views:
            f = Vector((0, 0.1, 5.18))
            shoot(sc, "face", f + Vector((1.5, 5.4, 0.25)), f, (r, r), 95)
        if "hand" in views:
            f = Vector((0.87, 0, 2.3))
            shoot(sc, "hand", f + Vector((-1.6, 5.0, 0.6)), f, (r, r), 150)
            shoot(sc, "hand-outside", f + Vector((4.4, 3.0, 0.6)), f, (r, r), 150)
        if "phone" in views:
            shoot(sc, "phone-15-studs", Vector((4.5, 13.8, 6.2)), Vector((0, 0, 3.0)), (844, 390), fov=70)
        clear(c)
    if "back" in views:
        c = scene(full, {}, LOOK, yaw=155)
        shoot(sc, "back", T + Vector((0, D, 1.8)), T, portrait)
        clear(c)
    if "bare" in views:
        c = scene(bare, {}, SUIT)
        shoot(sc, "body-front", T + Vector((0, D, 0.6)), T, portrait)
        shoot(sc, "body-three-quarter", T + Vector((8.7, 12.4, 2.0)), T, portrait)
        clear(c)
        c = scene(bare, {}, SUIT, yaw=155)
        shoot(sc, "body-back", T + Vector((0, D, 1.8)), T, portrait)
        clear(c)
    if "guard" in views:
        c = scene(full, GUARD, LOOK)
        up = Matrix.Translation((0, 0, ground_shift(c)))
        W = pose_matrices(GUARD)
        # the frames CharacterService uses (bladeBase, shieldBase), without the carry turn
        blade = Matrix.Translation(ACCESSORY["RightHand"]["RightGripAttachment"]) \
            @ Matrix.Rotation(math.radians(-90 + 40), 4, "X")
        ws = weapon("sword-iron", up @ W["RightHand"] @ blade, 4.4, True)
        arm = next(o for o in body if o.name == "LeftLowerArm")
        sh = Matrix.Translation(Vector(arm.location) + Vector((-size_of(arm).x / 2 - 0.05, 0, 0))) \
            @ Matrix.Rotation(math.radians(90), 4, "Z")
        ws += weapon("shield-iron", up @ W["LeftLowerArm"] @ sh, 2.5, False)
        shoot(sc, "sword-guard", Vector((6.4, 14.0, 4.6)), Vector((0, 0.4, 2.9)), (r, r), 66)
        wipe([o for o in ws])
        clear(c)
    if "run" in views:
        c = scene(full, RUN, LOOK)
        ground_shift(c)
        shoot(sc, "run", Vector((12.0, 9.4, 4.2)), Vector((0, 0, 2.8)), (r, r), 66)
        clear(c)
    if "bend" in views:
        c = scene(bare, BEND, SUIT, (-1.9, 0, 0))
        ground_shift(c)
        c2 = scene(full, BEND, LOOK, (1.9, 0, 0))
        ground_shift(c2)
        shoot(sc, "bent-joints", Vector((4.5, 17.0, 5.0)), Vector((0, 0, 2.7)), (int(r * 1.5), r), 60)
        shoot(sc, "bent-joints-side", Vector((-17.0, 5.0, 4.6)), Vector((0, 0, 2.7)), (r, r), 66)
        clear(c + c2)
    if "compare" in views:
        c = scene(full, {}, LOOK, (1.9, 0, 0))
        b = block_figure(-1.9)
        shoot(sc, "beside-block-avatar", Vector((2.5, 17.5, 4.2)), Vector((0, 0, 2.85)), (int(r * 1.25), r), 62)
        wipe(b)
        clear(c)
    if "skins" in views:
        looks = [dict(LOOK, skin=(250, 224, 206), hair=(176, 92, 48), eyes=(70, 122, 70)),
                 dict(LOOK, skin=(112, 74, 50), hair=(30, 26, 24), eyes=(192, 132, 40),
                      Torso=(150, 154, 162), Accent=(200, 65, 58)),
                 dict(LOOK, skin=(62, 42, 32), hair=(226, 222, 214), eyes=(120, 86, 160),
                      Torso=(44, 72, 132), Accent=(196, 200, 210), Legs=(58, 56, 66))]
        cs = []
        for i, lk in enumerate(looks):
            cs += scene(full, {}, lk, (2.7 * (1 - i), 0, 0))
        shoot(sc, "tint-test", Vector((2.0, 17.5, 4.0)), Vector((0, 0, 2.95)), (int(r * 1.4), r), 62)
        clear(cs)


# ------------------------------------------------------------------------------------------------ main

def main():
    global SHOTS
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    views = a[0] if a else "all"
    res = int(a[1]) if len(a) > 1 else 1200
    if len(a) > 2:
        SHOTS = os.path.abspath(a[2])
    views = set(("front,side,34,back,face,guard,run,bend,compare,phone,bare,skins" if views == "all" else views).split(","))
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHOTS, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    up, lo = body_torso()
    ua, la, ha = arm_parts()
    ul, ll, fo = leg_parts()
    head = body_head()
    parts = {"Head": head, "UpperTorso": up, "LowerTorso": lo}
    for n, m in (("UpperArm", ua), ("LowerArm", la), ("Hand", ha), ("UpperLeg", ul), ("LowerLeg", ll), ("Foot", fo)):
        parts["Right" + n] = m
        parts["Left" + n] = m.mirrored()
    body = [make_object(parts[n], n, 62) for n in PARTS]
    hair = make_object(hair_swept(head), "Hair", 40)
    outfit = [make_object(m, "%s_%s" % k, 66 if k == ("UpperTorso", "Accent") else 42) for k, m in sorted(outfit_traveller().items())]
    bpy.context.view_layer.update()

    bt, ft = world_bvh(body), world_bvh(body + outfit + [hair])
    for o in body:
        paint(o, bt, "skin" if o.name in SKIN_PARTS else "cloth", 0.62 if o.name in SKIN_PARTS else 0.66)
    for o in outfit:
        paint(o, *((bt, "cloth", 0.66) if o.name.endswith("_Legs") else (ft, "cloth", 0.55)))
    paint(hair, ft, "hair", 0.72)
    for o in body + outfit + [hair]:
        centre_origin(o)
        o.data.materials.append(plain_material(o.name))
    bpy.context.view_layer.update()
    h = next(o for o in body if o.name == "Head")
    head_uv(h)
    imgs = paint_face(h, OUT)

    data = write_data(body, outfit + [hair])
    export(body, "hero_body")
    export([hair], "hair_02_swept")
    export_outfit(outfit, body, data)
    export_rigged(body)
    tb, th, to = (sum(len(o.data.polygons) for o in s) for s in (body, [hair], outfit))
    vs = [o.matrix_world @ v.co for o in body for v in o.data.vertices]
    print("TRIS body=%d hair=%d outfit=%d | body height %.3f width %.3f" % (
        tb, th, to, max(v.z for v in vs) - min(v.z for v in vs), max(v.x for v in vs) - min(v.x for v in vs)))
    for o in body + [hair] + outfit:
        e = {}
        for p in o.data.polygons:
            for k in p.edge_keys:
                e[k] = e.get(k, 0) + 1
        print("  %-14s tris=%4d size=%s open_edges=%d" % (o.name, len(o.data.polygons),
              [round(x, 3) for x in size_of(o)], sum(1 for n in e.values() if n != 2)))
    if views != {"none"}:
        pictures(body, hair, outfit, imgs, views, res)


main()
