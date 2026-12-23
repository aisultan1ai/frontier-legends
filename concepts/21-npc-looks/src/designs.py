"""FRONTIER: LEGENDS — classic Shirt/Pants designs for the 12 Greenhaven NPCs.
No crosses / religious symbols / text. Palette: green, bronze, leather; school colours."""

# ---- template faces (x, y, w, h) ----
TORSO = {'U': (231, 8, 128, 64), 'F': (231, 74, 128, 128), 'D': (231, 204, 128, 64),
         'R': (165, 74, 64, 128), 'B': (427, 74, 128, 128), 'L': (361, 74, 64, 128)}
RLIMB = {'L': (19, 355, 64, 128), 'B': (85, 355, 64, 128), 'R': (151, 355, 64, 128), 'F': (217, 355, 64, 128),
         'U': (217, 289, 64, 64), 'D': (217, 485, 64, 64)}
LLIMB = {'F': (308, 355, 64, 128), 'L': (374, 355, 64, 128), 'B': (440, 355, 64, 128), 'R': (506, 355, 64, 128),
         'U': (308, 289, 64, 64), 'D': (308, 485, 64, 64)}
SIDES = 'FBLR'

# ---- palette ----
LEATHER_D = (70, 46, 30); LEATHER = (108, 70, 42); LEATHER_L = (142, 98, 60)
LINEN = (206, 192, 162); CREAM = (222, 208, 178)
GREEN_D = (34, 62, 40); GREEN = (54, 92, 52); MOSS = (88, 110, 62)
BRONZE = (172, 124, 60); GOLD = (204, 164, 76)
STEEL = (156, 162, 168); STEEL_D = (92, 98, 108)
RED = (146, 30, 30); RED_D = (98, 20, 22)
VIOLET = (98, 54, 132); VIOLET_D = (56, 32, 78)
BLUE = (42, 66, 138); BLUE_D = (26, 40, 92)
BLACK_L = (36, 34, 40); CHAR = (52, 50, 56)
TROUSER = (80, 62, 44); TROUSER_D = (58, 46, 34); GREYBR = (98, 92, 80)
SOOT = (28, 24, 22); SLATE = (84, 96, 108)


class D:
    def __init__(self):
        self.ops = []

    # primitives
    def rect(self, r, col, a=255): self.ops.append(('r', r[0], r[1], r[2], r[3], *col, a))
    def sub(self, r, x, y, w, h, col, a=255): self.rect((r[0] + x, r[1] + y, w, h), col, a)
    def noise(self, r, amp, sc, seed): self.ops.append(('n', r[0], r[1], r[2], r[3], amp, sc, seed))
    def vgrad(self, r, t, b): self.ops.append(('v', r[0], r[1], r[2], r[3], t, b))
    def hgrad(self, r, l, rt): self.ops.append(('g', r[0], r[1], r[2], r[3], l, rt))
    def edge(self, r, w, m): self.ops.append(('e', r[0], r[1], r[2], r[3], w, m))
    def tri(self, r, p, col, a=255):
        x, y = r[0], r[1]
        self.ops.append(('t', x + p[0], y + p[1], x + p[2], y + p[3], x + p[4], y + p[5], *col, a))
    def line(self, r, x0, y0, x1, y1, w, col, a=255):
        self.ops.append(('l', r[0] + x0, r[1] + y0, r[0] + x1, r[1] + y1, w, *col, a))
    def circ(self, r, cx, cy, rad, col, a=255, soft=False):
        self.ops.append(('s' if soft else 'c', r[0] + cx, r[1] + cy, rad, *col, a))
    def hl(self, r, sp, off, dash, col, a=255): self.ops.append(('h', r[0], r[1], r[2], r[3], sp, off, dash, *col, a))
    def vl(self, r, sp, off, dash, col, a=255): self.ops.append(('u', r[0], r[1], r[2], r[3], sp, off, dash, *col, a))
    def mail(self, r): self.ops.append(('m', r[0], r[1], r[2], r[3]))

    # body-part helpers
    def part(self, P, col, keys='FBLRUD', a=255):
        for k in keys: self.rect(P[k], col, a)
    def band(self, P, y0, y1, col, keys=SIDES, a=255):
        for k in keys:
            r = P[k]; self.rect((r[0], r[1] + y0, r[2], y1 - y0), col, a)
    def bandnoise(self, P, y0, y1, amp, sc, seed, keys=SIDES):
        for k in keys:
            r = P[k]; self.noise((r[0], r[1] + y0, r[2], y1 - y0), amp, sc, seed)
    def clear(self, P, y0, y1, keys=SIDES):  # transparent (skin shows)
        for k in keys:
            r = P[k]; self.ops.append(('x', r[0], r[1] + y0, r[2], y1 - y0))
    def cloth(self, P, keys='FBLRUD', seed=1, amp=0.07):
        for k in keys:
            self.noise(P[k], amp, 1, seed); self.noise(P[k], amp, 3, seed + 7)
    def leather(self, P, y0, y1, seed=3, keys=SIDES):
        self.bandnoise(P, y0, y1, 0.10, 2, seed, keys); self.bandnoise(P, y0, y1, 0.08, 5, seed + 1, keys)
    def shade(self, P, keys=SIDES, top=1.08, bot=0.86, ew=5, em=0.78):
        for k in keys:
            self.vgrad(P[k], top, bot); self.edge(P[k], ew, em)
    def finish(self, parts):
        for P in parts:
            self.shade(P)
            self.edge(P['U'], 4, 0.85); self.edge(P['D'], 4, 0.85)
    # common pieces
    def belt(self, y0, y1, col=LEATHER_D, buckle=BRONZE, P=TORSO):
        self.band(P, y0, y1, col); self.leather(P, y0, y1, 41)
        F = P['F']; bw = 16
        self.sub(F, 64 - bw // 2, y0 - 1, bw, y1 - y0 + 2, buckle)
        self.sub(F, 64 - bw // 2 + 4, y0 + 2, bw - 8, y1 - y0 - 4, col)
        self.band(P, y0, y0 + 1, (0, 0, 0), a=70); self.band(P, y1 - 1, y1, (0, 0, 0), a=70)
    def boots(self, y0, col=LEATHER_D, cuff=None, sole=(30, 24, 20)):
        for L in (RLIMB, LLIMB):
            self.band(L, y0, 128, col); self.leather(L, y0, 128, 51)
            self.band(L, 120, 128, sole)
            self.rect(L['D'], sole)
            if cuff: self.band(L, y0, y0 + 6, cuff)
            self.band(L, y0, y0 + 1, (0, 0, 0), a=90)
    def cuffs(self, y0, y1, col):
        for L in (RLIMB, LLIMB): self.band(L, y0, y1, col)
    def gloves(self, y0, col):
        for L in (RLIMB, LLIMB):
            self.band(L, y0, 128, col); self.leather(L, y0, 128, 61); self.rect(L['D'], col)
    def quilt(self, P, keys, sp=10, col=(0, 0, 0), a=60):
        for k in keys:
            self.vl(P[k], sp, sp // 2, 0, col, a); self.hl(P[k], 16, 8, 3, col, a // 2)
    def trim_v(self, r, x, w, col):
        self.sub(r, x, 0, w, r[3], col)
    def smudge(self, r, pts, col=SOOT, a=150):
        for (x, y, rad) in pts: self.circ(r, x, y, rad, col, a, soft=True)


# ======================== designs ========================
def aldric():
    s = D(); p = D()
    # gambeson (quilted deep green) under bronze-trimmed leather cuirass
    s.part(TORSO, GREEN_D); s.part(RLIMB, GREEN_D); s.part(LLIMB, GREEN_D)
    s.cloth(TORSO); s.cloth(RLIMB, seed=2); s.cloth(LLIMB, seed=4)
    s.quilt(RLIMB, SIDES); s.quilt(LLIMB, SIDES)
    F, B = TORSO['F'], TORSO['B']
    for r in (F, B):
        s.sub(r, 14, 18, 100, 92, LEATHER)
        s.noise((r[0] + 14, r[1] + 18, 100, 92), 0.10, 2, 11)
        s.edge((r[0] + 14, r[1] + 18, 100, 92), 6, 0.7)
        s.sub(r, 14, 18, 100, 3, BRONZE); s.sub(r, 14, 107, 100, 3, BRONZE)
        s.sub(r, 12, 18, 3, 92, BRONZE); s.sub(r, 113, 18, 3, 92, BRONZE)
    # chest plate lines + rivets
    s.line(F, 64, 22, 64, 104, 2, LEATHER_D)
    for y in (30, 50, 70, 90):
        s.circ(F, 20, y, 2.2, GOLD); s.circ(F, 108, y, 2.2, GOLD)
    # bronze chevron emblem (no cross)
    s.tri(F, (44, 40, 64, 58, 64, 66), BRONZE); s.tri(F, (84, 40, 64, 58, 64, 66), BRONZE)
    s.tri(F, (50, 40, 64, 52, 64, 56), LEATHER); s.tri(F, (78, 40, 64, 52, 64, 56), LEATHER)
    # shoulder straps
    for k in 'LR':
        s.sub(TORSO[k], 20, 0, 24, 128, LEATHER); s.noise((TORSO[k][0] + 20, TORSO[k][1], 24, 128), 0.1, 2, 13)
    s.rect(TORSO['U'], LEATHER)
    s.belt(108, 122)
    # collar
    s.sub(F, 40, 0, 48, 10, GREEN_D); s.tri(F, (44, 0, 84, 0, 64, 14), (24, 44, 30))
    # bracers on forearm
    for L in (RLIMB, LLIMB):
        s.band(L, 74, 112, LEATHER); s.leather(L, 74, 112, 21)
        s.band(L, 74, 77, BRONZE); s.band(L, 109, 112, BRONZE)
    s.gloves(112, LEATHER_D)
    s.finish([TORSO, RLIMB, LLIMB])
    # pants: dark trousers, tall boots
    p.part(TORSO, TROUSER_D); p.part(RLIMB, TROUSER_D); p.part(LLIMB, TROUSER_D)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    p.belt(0, 14)
    p.boots(66, LEATHER_D, cuff=LEATHER)
    for L in (RLIMB, LLIMB): p.band(L, 70, 72, BRONZE)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def maren():
    s = D(); p = D()
    s.part(TORSO, GREEN); s.part(RLIMB, GREEN); s.part(LLIMB, GREEN)
    s.cloth(TORSO, amp=0.06); s.cloth(RLIMB, seed=2, amp=0.06); s.cloth(LLIMB, seed=4, amp=0.06)
    F, B = TORSO['F'], TORSO['B']
    # front opening with gold embroidered trim and cream underdress
    s.sub(F, 52, 0, 24, 128, CREAM); s.noise((F[0] + 52, F[1], 24, 128), 0.05, 1, 9)
    for x in (46, 76):
        s.sub(F, x, 0, 6, 128, GOLD)
        for y in range(6, 128, 12):
            s.tri(F, (x + 3, y - 4, x + 6, y, x, y), (150, 112, 50))
            s.tri(F, (x + 3, y + 4, x + 6, y, x, y), (150, 112, 50))
    # rope belt
    s.band(TORSO, 92, 98, (176, 150, 100)); s.hl(TORSO['F'], 3, 1, 4, (120, 96, 60), 160, ) if False else None
    s.line(F, 58, 98, 54, 124, 3, (176, 150, 100)); s.line(F, 64, 98, 66, 120, 3, (176, 150, 100))
    s.circ(F, 54, 125, 3, (150, 120, 70)); s.circ(F, 66, 121, 3, (150, 120, 70))
    # wide sleeves: darker deep green bell with gold cuff
    for L in (RLIMB, LLIMB):
        s.band(L, 70, 128, GREEN_D); s.bandnoise(L, 70, 128, 0.06, 2, 17)
        s.band(L, 112, 120, GOLD)
        s.band(L, 120, 128, CREAM)
        s.vgrad((L['F'][0], L['F'][1] + 70, 64, 58), 1.05, 0.85)
    # shawl over shoulders
    s.rect(TORSO['U'], GREEN_D)
    s.tri(F, (0, 0, 46, 0, 0, 34), GREEN_D); s.tri(F, (128, 0, 82, 0, 128, 34), GREEN_D)
    s.tri(B, (0, 0, 128, 0, 64, 40), GREEN_D)
    s.finish([TORSO, RLIMB, LLIMB])
    # pants: robe skirt to the ankle
    p.part(TORSO, GREEN); p.part(RLIMB, GREEN); p.part(LLIMB, GREEN)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5, amp=0.06); p.cloth(LLIMB, seed=6, amp=0.06)
    for L in (RLIMB, LLIMB):
        p.band(L, 104, 112, GOLD); p.band(L, 112, 120, GREEN_D)
        p.band(L, 120, 128, LEATHER_D); p.rect(L['D'], LEATHER_D)
        for k in SIDES:
            r = L[k]
            for x in (12, 30, 48): p.line(r, x, 0, x + 2, 104, 2, (0, 0, 0), 40)
    # inner-front edges: cream underdress split
    p.sub(RLIMB['F'], 52, 0, 12, 104, CREAM); p.sub(LLIMB['F'], 0, 0, 12, 104, CREAM)
    p.sub(RLIMB['F'], 48, 0, 4, 104, GOLD); p.sub(LLIMB['F'], 12, 0, 4, 104, GOLD)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def rhea():
    s = D(); p = D()
    s.part(TORSO, GREEN_D); s.part(RLIMB, GREEN_D); s.part(LLIMB, GREEN_D)
    s.cloth(TORSO, amp=0.05); s.cloth(RLIMB, seed=2, amp=0.05); s.cloth(LLIMB, seed=4, amp=0.05)
    F, B = TORSO['F'], TORSO['B']
    # cream shirt V + lapels with gold piping
    s.tri(F, (40, 0, 88, 0, 64, 46), CREAM)
    s.line(F, 40, 0, 64, 46, 3, GOLD); s.line(F, 88, 0, 64, 46, 3, GOLD)
    s.line(F, 64, 46, 64, 128, 3, GOLD)
    for y in (56, 72, 88):
        s.circ(F, 58, y, 2.6, BRONZE); s.circ(F, 70, y, 2.6, BRONZE)
    # baldric strap (diagonal, leather) with bronze guild token (ring)
    s.line(F, 10, 0, 118, 110, 10, LEATHER)
    s.circ(F, 40, 30, 8, BRONZE); s.circ(F, 40, 30, 4.5, LEATHER)
    s.line(B, 118, 0, 10, 110, 10, LEATHER)
    s.belt(100, 112, LEATHER_D, GOLD)
    # coat hem panels (gold trim)
    s.band(TORSO, 124, 128, GOLD)
    for L in (RLIMB, LLIMB):
        s.band(L, 100, 114, GOLD); s.band(L, 114, 128, CREAM)
        s.band(L, 114, 116, (0, 0, 0), a=60)
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, TROUSER); p.part(RLIMB, TROUSER); p.part(LLIMB, TROUSER)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    # coat tails over thighs
    for L in (RLIMB, LLIMB):
        p.band(L, 0, 42, GREEN_D); p.bandnoise(L, 0, 42, 0.05, 1, 71); p.band(L, 38, 42, GOLD)
    p.sub(RLIMB['F'], 56, 0, 8, 42, TROUSER); p.sub(LLIMB['F'], 0, 0, 8, 42, TROUSER)
    p.boots(70, LEATHER_D, cuff=LEATHER_L)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def borin():
    s = D(); p = D()
    s.part(TORSO, LINEN); s.part(RLIMB, LINEN); s.part(LLIMB, LINEN)
    s.cloth(TORSO); s.cloth(RLIMB, seed=2); s.cloth(LLIMB, seed=4)
    F, B = TORSO['F'], TORSO['B']
    # rolled sleeves: forearm skin shows
    for L in (RLIMB, LLIMB):
        s.band(L, 46, 58, LINEN); s.band(L, 46, 47, (0, 0, 0), a=60); s.band(L, 57, 58, (0, 0, 0), a=80)
        s.clear(L, 58, 104)
        s.band(L, 104, 128, LEATHER_D); s.leather(L, 104, 128, 23); s.rect(L['D'], LEATHER_D)
        s.band(L, 104, 108, LEATHER)
    # heavy leather apron bib + straps
    s.sub(F, 22, 10, 84, 118, LEATHER); s.noise((F[0] + 22, F[1] + 10, 84, 118), 0.12, 2, 31)
    s.noise((F[0] + 22, F[1] + 10, 84, 118), 0.10, 6, 32); s.edge((F[0] + 22, F[1] + 10, 84, 118), 5, 0.72)
    s.line(F, 26, 12, 10, 0, 7, LEATHER_D); s.line(F, 102, 12, 118, 0, 7, LEATHER_D)
    s.line(B, 34, 0, 34, 96, 7, LEATHER_D); s.line(B, 94, 0, 94, 96, 7, LEATHER_D)  # straight straps, no X
    s.sub(F, 26, 14, 76, 1, (196, 160, 110), 120)
    # chest pocket + rivets
    s.sub(F, 44, 30, 40, 26, LEATHER_D); s.sub(F, 44, 30, 40, 3, (60, 40, 26))
    for x in (46, 82): s.circ(F, x, 33, 1.8, BRONZE)
    # tie belt at waist (behind) + soot and scorch marks
    s.band(TORSO, 96, 104, LEATHER_D, keys='BLR')
    s.smudge(F, [(36, 70, 14), (88, 92, 18), (60, 112, 12), (98, 50, 9), (30, 104, 10)])
    s.smudge(B, [(30, 40, 12), (90, 100, 16)], a=90)
    s.smudge(RLIMB['F'], [(30, 30, 10)], a=90); s.smudge(LLIMB['F'], [(34, 20, 9)], a=90)
    for (x, y) in ((70, 66), (54, 92), (78, 100)):
        s.circ(F, x, y, 2.5, (36, 22, 14), 200)
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, TROUSER_D); p.part(RLIMB, TROUSER_D); p.part(LLIMB, TROUSER_D)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    # apron skirt to the knee
    for L, sx in ((RLIMB, 0), (LLIMB, 0)):
        r = L['F']
        p.sub(r, 0, 0, 64, 64, LEATHER); p.noise((r[0], r[1], 64, 64), 0.12, 2, 81); p.noise((r[0], r[1], 64, 64), 0.1, 6, 82)
        p.sub(r, 0, 60, 64, 4, LEATHER_D)
        p.smudge(r, [(24, 30, 12), (44, 50, 9)])
    p.boots(84, (46, 34, 26), cuff=LEATHER_D)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def lina():
    s = D(); p = D()
    s.part(TORSO, CREAM); s.part(RLIMB, CREAM); s.part(LLIMB, CREAM)
    s.cloth(TORSO); s.cloth(RLIMB, seed=2); s.cloth(LLIMB, seed=4)
    F, B = TORSO['F'], TORSO['B']
    # laced green bodice
    for k in 'FBLR':
        r = TORSO[k]; s.sub(r, 0, 40, r[2], 74, MOSS); s.noise((r[0], r[1] + 40, r[2], 74), 0.07, 2, 91)
    s.sub(F, 58, 40, 12, 74, CREAM)
    for y in range(46, 112, 8):
        s.line(F, 57, y, 64, y + 5, 1.5, LEATHER_D); s.line(F, 64, y + 5, 71, y, 1.5, LEATHER_D)  # V lacing
    s.band(TORSO, 40, 43, GREEN_D); s.band(TORSO, 110, 114, GREEN_D)
    # puffed sleeve gathers + cuffs
    for L in (RLIMB, LLIMB):
        for k in SIDES: s.vl(L[k], 8, 3, 0, (0, 0, 0), 26)
        s.band(L, 104, 112, MOSS); s.band(L, 112, 128, CREAM)
    # satchel strap + coin pouch
    s.line(F, 118, 0, 20, 100, 8, LEATHER); s.line(B, 10, 0, 108, 100, 8, LEATHER)
    s.sub(F, 12, 98, 24, 22, LEATHER_D); s.circ(F, 24, 104, 2.4, BRONZE)
    s.finish([TORSO, RLIMB, LLIMB])
    # long rust-brown skirt
    SK = (120, 64, 44)
    p.part(TORSO, SK); p.part(RLIMB, SK); p.part(LLIMB, SK)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    for L in (RLIMB, LLIMB):
        for k in SIDES:
            r = L[k]
            for x in (10, 26, 42, 56): p.line(r, x, 0, x + 1, 112, 2, (0, 0, 0), 45)
        p.band(L, 106, 112, GREEN_D); p.band(L, 112, 128, LEATHER_D); p.rect(L['D'], LEATHER_D)
    p.sub(TORSO['F'], 0, 0, 128, 16, LEATHER_D); p.circ(TORSO['F'], 64, 8, 4, BRONZE)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def tom():
    s = D(); p = D()
    s.part(TORSO, LINEN); s.part(RLIMB, LINEN); s.part(LLIMB, LINEN)
    s.cloth(TORSO); s.cloth(RLIMB, seed=2); s.cloth(LLIMB, seed=4)
    F, B = TORSO['F'], TORSO['B']
    WC = (104, 60, 40)
    # waistcoat
    for k in 'BLR':
        s.rect(TORSO[k], WC); s.noise(TORSO[k], 0.08, 2, 101)
    s.sub(F, 0, 0, 52, 128, WC); s.sub(F, 76, 0, 52, 128, WC)
    s.noise(F, 0.06, 2, 102)
    s.tri(F, (52, 0, 64, 40, 52, 40), WC); s.tri(F, (76, 0, 64, 40, 76, 40), WC)
    s.line(F, 52, 40, 52, 128, 2, (70, 40, 26)); s.line(F, 76, 40, 76, 128, 2, (70, 40, 26))
    for y in (56, 74, 92): s.circ(F, 48, y, 2.6, BRONZE)
    s.sub(F, 12, 70, 22, 3, (70, 40, 26)); s.sub(F, 94, 70, 22, 3, (70, 40, 26))
    # rolled sleeves + rag tucked
    for L in (RLIMB, LLIMB):
        s.band(L, 52, 62, LINEN); s.band(L, 61, 62, (0, 0, 0), a=80); s.clear(L, 62, 128)
        s.ops.append(('x',) + L['D'])
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, TROUSER); p.part(RLIMB, TROUSER); p.part(LLIMB, TROUSER)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    # cream half-apron to mid-shin
    for L in (RLIMB, LLIMB):
        r = L['F']; p.sub(r, 0, 0, 64, 86, CREAM); p.noise((r[0], r[1], 64, 86), 0.06, 1, 111)
        p.sub(r, 0, 82, 64, 4, (190, 176, 146))
        p.smudge(r, [(30, 40, 10)], col=(150, 110, 70), a=70)
    p.sub(TORSO['F'], 0, 0, 128, 10, CREAM); p.sub(TORSO['F'], 0, 10, 128, 118, CREAM)
    p.boots(100, (56, 40, 28))
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def kael():
    s = D(); p = D()
    s.part(TORSO, MOSS); s.part(RLIMB, MOSS); s.part(LLIMB, MOSS)
    s.cloth(TORSO); s.cloth(RLIMB, seed=2); s.cloth(LLIMB, seed=4)
    F, B = TORSO['F'], TORSO['B']
    # leather jerkin
    for k in 'FBLR':
        s.rect(TORSO[k], LEATHER); s.leather({'F': TORSO[k]}, 0, 128, 121 + len(k), keys='F')
    s.tri(F, (48, 0, 80, 0, 64, 30), MOSS)
    for y in range(36, 110, 14):
        s.line(F, 60, y, 68, y, 2, LEATHER_D); s.circ(F, 58, y, 1.6, BRONZE); s.circ(F, 70, y, 1.6, BRONZE)
    s.line(F, 64, 30, 64, 128, 2, LEATHER_D)
    # fur collar
    s.rect(TORSO['U'], (150, 134, 112)); s.noise(TORSO['U'], 0.2, 1, 131)
    for k in 'FBLR':
        r = TORSO[k]; s.sub(r, 0, 0, r[2], 10, (150, 134, 112)); s.noise((r[0], r[1], r[2], 12), 0.22, 1, 132)
    # quiver strap
    s.line(F, 120, 4, 12, 110, 7, LEATHER_D); s.line(B, 8, 4, 118, 110, 7, LEATHER_D)
    s.belt(104, 116, LEATHER_D, BRONZE)
    # bracers + gloves
    for L in (RLIMB, LLIMB):
        s.band(L, 70, 108, LEATHER); s.leather(L, 70, 108, 141)
        for y in (78, 90, 100): s.band(L, y, y + 2, LEATHER_D)
    s.gloves(108, LEATHER_D)
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, GREYBR); p.part(RLIMB, GREYBR); p.part(LLIMB, GREYBR)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    for L in (RLIMB, LLIMB):  # leg wraps
        p.band(L, 56, 92, (120, 104, 80))
        for k in SIDES:
            for y in range(56, 92, 7): p.line(L[k], 0, y, 64, y + 5, 2, (80, 66, 48))
    p.boots(92, LEATHER_D, cuff=(150, 134, 112))
    p.bandnoise(RLIMB, 92, 98, 0.2, 1, 151); p.bandnoise(LLIMB, 92, 98, 0.2, 1, 152)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def greta():
    s = D(); p = D()
    WS = (92, 108, 122)
    s.part(TORSO, WS); s.part(RLIMB, WS); s.part(LLIMB, WS)
    s.cloth(TORSO, amp=0.08); s.cloth(RLIMB, seed=2, amp=0.08); s.cloth(LLIMB, seed=4, amp=0.08)
    F, B = TORSO['F'], TORSO['B']
    s.tri(F, (50, 0, 78, 0, 64, 22), (70, 84, 96))
    for y in (30, 48, 66, 84): s.circ(F, 64, y, 2, (60, 52, 44))
    # leather harness: two shoulder straps + chest strap + belt with pouch
    s.line(F, 34, 0, 34, 104, 8, LEATHER); s.line(F, 94, 0, 94, 104, 8, LEATHER)
    s.line(B, 34, 0, 34, 104, 8, LEATHER); s.line(B, 94, 0, 94, 104, 8, LEATHER)  # straight straps, no X
    s.sub(F, 30, 52, 68, 8, LEATHER)
    for x in (34, 94): s.circ(F, x, 56, 3, BRONZE)
    s.belt(104, 118, LEATHER_D, BRONZE)
    s.sub(F, 90, 102, 26, 24, LEATHER); s.sub(F, 90, 102, 26, 6, LEATHER_D)
    # rolled sleeves + work gloves, dust
    for L in (RLIMB, LLIMB):
        s.band(L, 60, 70, WS); s.band(L, 69, 70, (0, 0, 0), a=80); s.clear(L, 70, 100)
    s.gloves(100, (120, 92, 60))
    s.smudge(F, [(20, 90, 14), (108, 30, 10), (60, 120, 12)], col=(70, 60, 50), a=110)
    s.smudge(RLIMB['F'], [(30, 40, 10)], col=(70, 60, 50), a=100)
    s.finish([TORSO, RLIMB, LLIMB])
    CV = (112, 90, 62)
    p.part(TORSO, CV); p.part(RLIMB, CV); p.part(LLIMB, CV)
    p.cloth(TORSO, amp=0.09); p.cloth(RLIMB, seed=5, amp=0.09); p.cloth(LLIMB, seed=6, amp=0.09)
    for L in (RLIMB, LLIMB):  # knee pads + patches
        r = L['F']; p.sub(r, 10, 48, 44, 26, LEATHER_D); p.edge((r[0] + 10, r[1] + 48, 44, 26), 3, 0.7)
        p.line(r, 10, 61, 54, 61, 1, (40, 28, 20))
    p.sub(RLIMB['L'], 14, 16, 22, 18, (96, 82, 60)); p.hl((RLIMB['L'][0] + 14, RLIMB['L'][1] + 16, 22, 18), 17, 0, 2, (40, 30, 20), 200)
    p.smudge(RLIMB['F'], [(20, 100, 14)], col=(60, 50, 40), a=110); p.smudge(LLIMB['F'], [(40, 20, 10)], col=(60, 50, 40), a=90)
    p.boots(92, (54, 42, 32), cuff=LEATHER_D)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def bastian():  # Sword school — red
    s = D(); p = D()
    s.part(TORSO, STEEL_D); s.part(RLIMB, STEEL_D); s.part(LLIMB, STEEL_D)
    s.mail(TORSO['L']); s.mail(TORSO['R']); s.mail(TORSO['U'])
    for L in (RLIMB, LLIMB):
        for k in 'FBLRU': s.mail(L[k])
    F, B = TORSO['F'], TORSO['B']
    # steel breastplate
    for r in (F, B):
        s.sub(r, 4, 0, 120, 128, STEEL); s.hgrad((r[0] + 4, r[1], 120, 128), 0.82, 1.0)
        s.hgrad((r[0] + 64, r[1], 60, 128), 1.0, 0.8)
        s.noise((r[0] + 4, r[1], 120, 128), 0.03, 1, 161)
    s.line(F, 64, 6, 64, 90, 2, (210, 214, 220)); s.line(F, 62, 6, 62, 90, 1, (80, 86, 94))
    # red tabard over the plate with bronze border and chevron
    for r in (F, B):
        s.sub(r, 30, 20, 68, 108, RED); s.noise((r[0] + 30, r[1] + 20, 68, 108), 0.07, 1, 162)
        s.sub(r, 30, 20, 68, 3, BRONZE); s.sub(r, 30, 20, 3, 108, BRONZE); s.sub(r, 95, 20, 3, 108, BRONZE)
    s.tri(F, (44, 44, 64, 64, 64, 74), GOLD); s.tri(F, (84, 44, 64, 64, 64, 74), GOLD)
    s.tri(F, (44, 62, 64, 82, 64, 92), GOLD); s.tri(F, (84, 62, 64, 82, 64, 92), GOLD)
    s.belt(100, 112, LEATHER_D, GOLD)
    # pauldron edge + steel vambraces + gauntlets
    for L in (RLIMB, LLIMB):
        s.band(L, 0, 30, STEEL); s.band(L, 26, 30, BRONZE)
        for k in SIDES: s.vgrad((L[k][0], L[k][1], 64, 30), 1.2, 0.8)
        s.band(L, 72, 110, STEEL)
        for k in SIDES: s.hgrad((L[k][0], L[k][1] + 72, 64, 38), 0.85, 1.1)
        s.band(L, 72, 74, BRONZE)
        s.band(L, 110, 128, STEEL_D); s.rect(L['D'], STEEL_D)
    s.rect(TORSO['U'], STEEL)
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, STEEL_D); p.part(RLIMB, STEEL_D); p.part(LLIMB, STEEL_D)
    for L in (RLIMB, LLIMB):
        for k in SIDES: p.mail(L[k])
    # tabard skirt on thighs
    for L, side in ((RLIMB, 'R'), (LLIMB, 'L')):
        r = L['F']; p.sub(r, 0, 0, 64, 44, RED); p.noise((r[0], r[1], 64, 44), 0.07, 1, 171)
        p.sub(r, 0, 40, 64, 4, BRONZE)
        r = L['B']; p.sub(r, 0, 0, 64, 44, RED); p.sub(r, 0, 40, 64, 4, BRONZE)
    p.sub(RLIMB['F'], 61, 0, 3, 44, BRONZE); p.sub(LLIMB['F'], 0, 0, 3, 44, BRONZE)
    # greaves
    for L in (RLIMB, LLIMB):
        p.band(L, 62, 116, STEEL)
        for k in SIDES: p.hgrad((L[k][0], L[k][1] + 62, 64, 54), 0.82, 1.08)
        p.band(L, 62, 65, BRONZE); p.band(L, 84, 86, STEEL_D)
        p.band(L, 116, 128, LEATHER_D); p.rect(L['D'], (30, 24, 20))
    p.rect(TORSO['F'], RED_D); p.belt(0, 12, LEATHER_D, GOLD)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def nyx():  # Daggers school — violet
    s = D(); p = D()
    s.part(TORSO, BLACK_L); s.part(RLIMB, BLACK_L); s.part(LLIMB, BLACK_L)
    s.leather(TORSO, 0, 128, 181); s.leather(RLIMB, 0, 128, 183); s.leather(LLIMB, 0, 128, 185)
    F, B = TORSO['F'], TORSO['B']
    # violet scarf/cowl at neck and wrapped sash at waist
    s.rect(TORSO['U'], VIOLET)
    for k in 'FBLR':
        r = TORSO[k]; s.sub(r, 0, 0, r[2], 16, VIOLET); s.noise((r[0], r[1], r[2], 16), 0.08, 1, 187)
    s.tri(F, (40, 16, 70, 16, 50, 48), VIOLET); s.tri(F, (46, 16, 62, 16, 52, 40), VIOLET_D)
    s.band(TORSO, 92, 108, VIOLET); s.bandnoise(TORSO, 92, 108, 0.08, 1, 188)
    for k in 'FB': s.hl(TORSO[k], 5, 2, 0, VIOLET_D, 120) if False else None
    s.sub(F, 0, 96, 128, 2, VIOLET_D, 200); s.sub(F, 0, 102, 128, 2, VIOLET_D, 200)
    s.tri(F, (96, 106, 110, 106, 108, 128), VIOLET); s.tri(F, (104, 106, 118, 106, 120, 126), VIOLET_D)
    # two dagger sheaths on a diagonal harness strap (no crossing)
    s.line(F, 8, 6, 110, 90, 6, CHAR)
    s.line(F, 28, 26, 46, 40, 7, (24, 22, 26)); s.line(F, 70, 60, 88, 74, 7, (24, 22, 26))
    s.circ(F, 26, 24, 2.2, (150, 150, 160)); s.circ(F, 68, 58, 2.2, (150, 150, 160))
    s.line(B, 120, 6, 18, 90, 6, CHAR)
    # quilted leather panels + violet arm wraps
    for k in 'FB': s.vl(TORSO[k], 16, 8, 3, (0, 0, 0), 60)
    for L in (RLIMB, LLIMB):
        s.band(L, 66, 112, CHAR)
        for k in SIDES:
            for y in range(66, 112, 8): s.line(L[k], 0, y + 6, 64, y, 3, VIOLET_D, 220)
        s.gloves(112, (22, 20, 24))
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, BLACK_L); p.part(RLIMB, BLACK_L); p.part(LLIMB, BLACK_L)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    for L in (RLIMB, LLIMB):
        p.band(L, 60, 100, CHAR)
        for k in SIDES:
            for y in range(60, 100, 8): p.line(L[k], 0, y, 64, y + 6, 3, VIOLET_D, 220)
    p.boots(100, (24, 22, 26), cuff=VIOLET_D)
    p.sub(RLIMB['R'], 18, 6, 12, 40, CHAR); p.circ(RLIMB['R'], 24, 8, 2, (150, 150, 160))
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def ilsa():  # Bow school — green
    s = D(); p = D()
    s.part(TORSO, GREEN); s.part(RLIMB, GREEN); s.part(LLIMB, GREEN)
    s.cloth(TORSO); s.cloth(RLIMB, seed=2); s.cloth(LLIMB, seed=4)
    F, B = TORSO['F'], TORSO['B']
    # leather corset with lacing, bronze rivets
    for k in 'FBLR':
        r = TORSO[k]; s.sub(r, 0, 50, r[2], 62, LEATHER); s.noise((r[0], r[1] + 50, r[2], 62), 0.1, 2, 191)
    for y in range(54, 108, 8):
        s.line(F, 58, y, 64, y + 5, 1.5, LEATHER_D); s.line(F, 64, y + 5, 70, y, 1.5, LEATHER_D)  # V lacing
    s.band(TORSO, 50, 53, BRONZE); s.band(TORSO, 109, 112, BRONZE)
    s.tri(F, (50, 0, 78, 0, 64, 26), (30, 52, 34))
    # leaf-cut hem (tunic over hips)
    for x in range(0, 128, 16):
        s.tri(F, (x, 112, x + 16, 112, x + 8, 126), GREEN)
        s.tri(B, (x, 112, x + 16, 112, x + 8, 126), GREEN)
    # left shoulder guard (bow arm) + arm guards
    s.band(LLIMB, 0, 34, LEATHER); s.leather(LLIMB, 0, 34, 193)
    for y in (10, 20): s.band(LLIMB, y, y + 2, LEATHER_D)
    s.band(LLIMB, 32, 34, BRONZE)
    for L in (RLIMB, LLIMB):
        s.band(L, 72, 110, LEATHER_L); s.leather(L, 72, 110, 195)
        s.band(L, 80, 82, LEATHER_D); s.band(L, 100, 102, LEATHER_D)
    s.gloves(110, LEATHER_D)
    s.line(F, 118, 2, 14, 108, 6, LEATHER_D); s.line(B, 10, 2, 114, 108, 6, LEATHER_D)
    s.finish([TORSO, RLIMB, LLIMB])
    LG = (92, 84, 62)
    p.part(TORSO, LG); p.part(RLIMB, LG); p.part(LLIMB, LG)
    p.cloth(TORSO); p.cloth(RLIMB, seed=5); p.cloth(LLIMB, seed=6)
    for L in (RLIMB, LLIMB):
        p.band(L, 0, 18, GREEN)
        for k in 'FB':
            for x in range(0, 64, 16): p.tri(L[k], (x, 18, x + 16, 18, x + 8, 30), GREEN)
    p.boots(58, LEATHER, cuff=LEATHER_D)
    for L in (RLIMB, LLIMB):
        for y in (70, 86, 102): p.band(L, y, y + 2, LEATHER_D)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


def orrin():  # Staff school — blue
    s = D(); p = D()
    s.part(TORSO, BLUE); s.part(RLIMB, BLUE); s.part(LLIMB, BLUE)
    s.cloth(TORSO, amp=0.05); s.cloth(RLIMB, seed=2, amp=0.05); s.cloth(LLIMB, seed=4, amp=0.05)
    F, B = TORSO['F'], TORSO['B']
    # gold-trimmed robe front opening, deep blue inner
    s.sub(F, 54, 0, 20, 128, BLUE_D)
    s.sub(F, 50, 0, 5, 128, GOLD); s.sub(F, 73, 0, 5, 128, GOLD)
    # embroidered crescent + star-dots (no crosses)
    s.circ(F, 28, 40, 11, GOLD); s.circ(F, 32, 37, 10, BLUE)
    for (x, y) in ((96, 30), (106, 46), (92, 54), (104, 66)):
        s.circ(F, x, y, 2.2, (230, 220, 180))
    # mantle with gold edge
    s.rect(TORSO['U'], BLUE_D)
    for k in 'FBLR':
        r = TORSO[k]; s.sub(r, 0, 0, r[2], 18, BLUE_D); s.sub(r, 0, 18, r[2], 3, GOLD)
    s.belt(94, 104, (60, 40, 70), GOLD)
    # bell sleeves, darker with gold cuffs
    for L in (RLIMB, LLIMB):
        s.band(L, 64, 128, BLUE_D); s.bandnoise(L, 64, 128, 0.05, 2, 201)
        s.band(L, 108, 114, GOLD); s.band(L, 114, 128, (24, 34, 74))
        for k in SIDES: s.vl((L[k][0], L[k][1] + 64, 64, 44), 12, 6, 0, (0, 0, 0), 40)
    s.finish([TORSO, RLIMB, LLIMB])
    p.part(TORSO, BLUE); p.part(RLIMB, BLUE); p.part(LLIMB, BLUE)
    p.cloth(TORSO, amp=0.05); p.cloth(RLIMB, seed=5, amp=0.05); p.cloth(LLIMB, seed=6, amp=0.05)
    for L in (RLIMB, LLIMB):
        for k in SIDES:
            for x in (14, 34, 52): p.line(L[k], x, 0, x + 1, 108, 2, (0, 0, 0), 45)
        p.band(L, 102, 110, GOLD); p.band(L, 110, 120, BLUE_D)
        p.band(L, 120, 128, (40, 30, 34)); p.rect(L['D'], (40, 30, 34))
    p.sub(RLIMB['F'], 50, 0, 14, 102, BLUE_D); p.sub(LLIMB['F'], 0, 0, 14, 102, BLUE_D)
    p.sub(RLIMB['F'], 46, 0, 4, 102, GOLD); p.sub(LLIMB['F'], 14, 0, 4, 102, GOLD)
    p.finish([TORSO, RLIMB, LLIMB])
    return s, p


NPCS = [
    ('captain_aldric', aldric), ('elder_maren', maren), ('guildmaster_rhea', rhea), ('smith_borin', borin),
    ('merchant_lina', lina), ('innkeeper_tom', tom), ('hunter_kael', kael), ('miner_greta', greta),
    ('trainer_sword', bastian), ('trainer_daggers', nyx), ('trainer_bow', ilsa), ('trainer_staff', orrin),
]
