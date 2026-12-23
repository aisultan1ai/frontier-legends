"""Hub v4: round Greenhaven (owner 16.12) — to-scale plan + checks + axonometric massing.
World studs: +X east, +Z south (north = -Z). Town centre O = obelisk (-230, 230), unchanged.
Angle th: degrees clockwise from north. dir(th) = (sin th, -cos th)."""
import math, os, html, json
OUT = "/Users/aisultanaikyn/Desktop/frontier-legends/concepts/25-town/portal-hub/v4-round"
os.makedirs(OUT, exist_ok=True)
OX, OZ = -230.0, 230.0
SIDES, RW = 20, 231.0                       # wall polygon: 20 straight sides, circumradius 200
APO = RW * math.cos(math.pi / SIDES)        # 197.5: gate pivots on the axes
SIDE = 2 * RW * math.sin(math.pi / SIDES)   # 62.6 per side
WALL_T = 8
PLAZA_R, RING_R = 48, 58                    # paved plaza, ring street outer edge
AV_HALF = 16                                # avenue keep-clear half width (lamps at ±13)
ZONE = {"N": ("Meadow Fields", "#D9A21B", "ZonePortal Place=MeadowFields"), "E": ("Whispering Forest", "#2FA86A", "ZonePortal Place=WhisperingForest"),
        "S": ("Ancient Ruins", "#8E5CC8", "DungeonEntrance DungeonId=ancient_ruins"), "W": ("Iron Hills", "#4A86D0", "ZonePortal Place=IronHills")}
AX = {"N": 0, "E": 90, "S": 180, "W": 270}

def d(th): r = math.radians(th); return (math.sin(r), -math.cos(r))
def polar(th, r): v = d(th); return (OX + v[0] * r, OZ + v[1] * r)

B = []   # buildings: dict(id, kind, cx, cz, w (tangent/x), dp (radial/z), rot (deg, 0 = front faces north), h, old, note)
def ring(bid, kind, th, rfront, w, dp, h, old=None, note="", col=None):
    """Facade at radius rfront, front faces the centre."""
    c = polar(th, rfront + dp / 2)
    B.append(dict(id=bid, kind=kind, cx=c[0], cz=c[1], w=w, dp=dp, rot=(th + 180) % 360, h=h, old=old, note=note, col=col))
def box(bid, kind, cx, cz, w, dp, rot, h, old=None, note="", col=None):
    B.append(dict(id=bid, kind=kind, cx=cx, cz=cz, w=w, dp=dp, rot=rot, h=h, old=old, note=note, col=col))
def at(th, r): return polar(th, r)

# ---------------- geometry helpers
def corners(b, pad=0):
    r = math.radians(b["rot"]); ux, uz = math.cos(r), math.sin(r); vx, vz = -math.sin(r), math.cos(r)
    hw, hd = b["w"] / 2 + pad, b["dp"] / 2 + pad
    return [(b["cx"] + sx * hw * ux + sy * hd * vx, b["cz"] + sx * hw * uz + sy * hd * vz) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
def sat(P, Q):
    for poly in (P, Q):
        for i in range(4):
            a, b2 = poly[i], poly[(i + 1) % 4]; nx, nz = b2[1] - a[1], a[0] - b2[0]
            p1 = [nx * x + nz * z for x, z in P]; p2 = [nx * x + nz * z for x, z in Q]
            if max(p1) < min(p2) or max(p2) < min(p1): return False
    return True
def corridor(th, r0, r1, half):
    a, b2 = polar(th, r0), polar(th, r1); cx, cz = (a[0] + b2[0]) / 2, (a[1] + b2[1]) / 2
    return corners(dict(cx=cx, cz=cz, w=half * 2, dp=r1 - r0, rot=th))

# ---------------- inner ring: halls on the diagonals right at the plaza (facade r 60), 8 civic buildings at the avenue mouths
ring("HallOfShadows", "hall", 45, 60, 24, 35, 34, (-14.8, 139), "door W → faces plaza", "#7B5C9A")
ring("HallOfTheArcane", "hall", 135, 60, 28, 37, 34, (-85.2, 140.6), "door E → faces plaza", "#3F6FB0")
ring("HallOfTheShield", "hall", 225, 60, 33, 36, 34, (-83.9, 188), "door E → faces plaza", "#A8452F")
ring("HallOfTheHunt", "hall", 315, 60, 33, 39, 34, (-15.7, 187), "door W → faces plaza", "#4E8A3A")
ring("Tavern", "civic", 24, 100, 45, 41, 30, (-158.9, 264.5), "Tom moves with it")
ring("Forge", "civic", 66, 100, 45, 27, 26, (-164.1, 332.2), "Borin + Anvil move with it")
ring("GeneralStore", "civic", 112, 90, 29, 18, 22, (-167.9, 204.2), "Shop: Lina + Ledger (Shop tag)")
ring("Bank", "new", 158, 86, 26, 24, 24, None, "NEW lot · stand-in kit house, no tags yet")
ring("Alchemist", "new", 201, 90, 26, 24, 24, None, "NEW lot · stand-in kit house, no tags yet")
ring("Amphitheater", "civic", 244, 104, 55, 40, 14, (-230, 332.4), "the Stage")
ring("QuestBoardKiosk", "civic", 291, 80, 18, 10, 10, (-255, 190), "QuestBoard + GuildBoard under a small roof")
ring("AdventurersGuild", "civic", 336, 106, 50, 55, 68, (-323.9, 227.2), "rotated: E door faces plaza; Rhea + Registrar move with it")
OUTER = [  # id, kind, th, r (centre), w, dp, rot mode ('r' = front faces centre, 't' = long side tangential), h, old, note, col
 ("TrainingGround", "yard", 300, 158, 93, 58, "t", 3, (-250.5, 76), "one transform for the folder: ring, dummies, racks, archery, Aldric", "#9CC28A"),
 ("GuildHouse_1", "house", 350, 192, 20, 24, "r", 22, (-325, 188.8), "guild quarter", None),
 ("GuildHouse_2", "house", 330, 196, 20, 24, "r", 22, (-325, 271.2), "guild quarter", None),
 ("GuildHouse_3", "house", 320, 205, 20, 24, "r", 22, (-290, 188.8), "guild quarter", None),
 ("House_North1", "house", 282, 196, 24, 25, "r", 22, (-258, 128), "", None),
 ("House_A", "house", 12, 175, 24, 25, "r", 22, (-206, 179.2), "", None),
 ("House_F", "house", 34, 196, 24, 25, "r", 22, (-204, 279.8), "", None),
 ("House_Tavern1", "house", 18, 205, 24, 25, "r", 22, (-127, 272), "", None),
 ("CraftYard", "yard", 66, 156, 40, 22, "t", 4, (-166, 349.4), "CraftYardProps behind the Forge", "#C9B48A"),
 ("Viewpoint", "view", 45, 205, 64, 16, "t", 16, (-133.9, 110), "on the wall walk, looks out over the land", "#B8A27A"),
 ("House_Craft1", "house", 80, 196, 24, 25, "r", 22, (-125.5, 334), "", None),
 ("House_Market1", "house", 100, 196, 24, 25, "r", 22, (-124, 200), "", None),
 ("MarketSquare", "yard", 122, 150, 64, 44, "t", 6, None, "6 MarketStalls + TradingCorner round a well", "#E3C987"),
 ("SchoolGarden", "yard", 140, 200, 62, 9, "t", 3, (-50, 251.5), "100 → 62, rest as hedges", "#9CC28A"),
 ("House_B", "house", 150, 160, 24, 32, "r", 22, (-180, 179.2), "", None),
 ("House_C", "house", 166, 196, 24, 25, "r", 22, (-152, 179.2), "", None),
 ("House_D", "house", 196, 160, 24, 32, "r", 22, (-253.6, 174), "", None),
 ("PetStable", "civic", 206, 182, 30, 20, "r", 16, (-345, 347), "", None),
 ("Paddock", "yard", 214, 205, 30, 14, "t", 3, (-314, 345), "", "#CDBB8F"),
 ("Park", "yard", 222, 140, 56, 44, "t", 6, (-315, 142.7), "trees regrouped 84×96 → 60×50", "#8FBF7A"),
 ("House_South1", "house", 234, 200, 24, 25, "r", 22, (-302, 320), "", None),
 ("House_SouthWest1", "house", 220, 205, 24, 25, "r", 22, (-340, 318), "", None),
 ("House_South2", "house", 250, 200, 24, 25, "r", 22, (-277, 320), "", None),
 ("House_South3", "house", 258, 170, 24, 25, "r", 22, (-276, 345), "", None),
 ("House_E", "house", 168, 140, 24, 25, "r", 22, (-256, 279.8), "", None),
 ("Lot_1", "lot", 8, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_2", "lot", 48, 160, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_3", "lot", 84, 160, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_4", "lot", 96, 150, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_5", "lot", 110, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_6", "lot", 128, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_7", "lot", 178, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_8", "lot", 186, 150, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_9", "lot", 266, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_10", "lot", 296, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_11", "lot", 345, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
 ("Lot_12", "lot", 58, 205, 24, 25, "r", 22, None, "NEW house lot (G kit)", None),
]
def _ok(cand):
    P = corners(cand, 3)
    if any(sat(P, corners(o, 3)) for o in B): return False
    for th_ in (0, 90, 180, 270):
        if sat(corners(cand), corridor(th_, PLAZA_R, APO, AV_HALF)): return False
    lim_in = APO - WALL_T / 2 - 6
    for x, z in corners(cand):
        ang = math.degrees(math.atan2(x - OX, -(z - OZ))) % 360
        k = (ang + 360 / SIDES / 2) % (360 / SIDES) - 360 / SIDES / 2
        if math.hypot(x - OX, z - OZ) > lim_in / math.cos(math.radians(k)) and cand["kind"] != "view": return False
        if math.hypot(x - OX, z - OZ) < RING_R: return False
    return True
NUDGED = []
for (bid, kind, th, r, w, dp, mode, hh, old, note, col) in OUTER:
    best = None
    for dth in [0] + [s_ * k_ for k_ in range(1, 25) for s_ in (1, -1)]:
        for dr in [0] + [s_ * k_ * 4 for k_ in range(1, 12) for s_ in (1, -1)]:
            t2, r2 = th + dth, r + dr
            c = polar(t2, r2); rot = (t2 + 180) % 360 if mode == "r" else (t2 + 90) % 180
            cand = dict(id=bid, kind=kind, cx=c[0], cz=c[1], w=w, dp=dp, rot=rot, h=hh, old=old, note=note, col=col, th=t2, r=r2)
            if _ok(cand):
                cost = abs(dth) * r * math.pi / 180 + abs(dr)
                if best is None or cost < best[0]: best = (cost, cand)
    if best is None: print("NO SPOT", bid); continue
    if best[0] > 0: NUDGED.append((bid, th, r, best[1]["th"], best[1]["r"]))
    B.append(best[1])

# ---------------- gates (in the wall sides centred on the axes)
GATES = {k: polar(th, APO) for k, th in AX.items()}

issues, report = [], {}
# 1) pairwise overlap with 4-stud gaps
for i in range(len(B)):
    for j in range(i + 1, len(B)):
        if sat(corners(B[i], 2), corners(B[j], 2)): issues.append(f"overlap {B[i]['id']} × {B[j]['id']}")
# 2) avenues clear from the plaza to the gates
for k, th in AX.items():
    C = corridor(th, PLAZA_R, APO, AV_HALF)
    hits = [b["id"] for b in B if sat(corners(b), C)]
    if hits: issues.append(f"avenue {k} blocked by {hits}")
# 3) inside the wall (inner face, 6-stud walk behind) and outside the ring street
inner = APO - WALL_T / 2 - 6
for b in B:
    rs = [math.hypot(x - OX, z - OZ) for x, z in corners(b)]
    # polygon inner face: distance to a side depends on angle; use apothem-based test per corner
    for x, z in corners(b):
        ang = math.degrees(math.atan2(x - OX, -(z - OZ))) % 360
        k = (ang + 360 / SIDES / 2) % (360 / SIDES) - 360 / SIDES / 2
        lim = inner / math.cos(math.radians(k))
        if math.hypot(x - OX, z - OZ) > lim and b["kind"] != "view": issues.append(f"{b['id']} pokes into the wall"); break
    if min(rs) < RING_R - 0.5: issues.append(f"{b['id']} inside ring street (r {min(rs):.0f})")
# 4) ring arc: what fraction of the inner ring is frontage (feels like 'all ours around the plaza')
report["sides"], report["side_len"], report["apothem"] = SIDES, round(SIDE, 1), round(APO, 1)
report["gates"] = {k: (round(v[0], 1), round(v[1], 1)) for k, v in GATES.items()}
report["walk"] = {f"obelisk→{k} gate": f"{APO:.0f} st = {APO/16:.0f} s" for k in AX}
report["issues"] = issues; report["nudged"] = NUDGED
print(json.dumps(report, indent=1))
for b in B: print(f'{b["id"]:18s} new ({b["cx"]:7.1f},{b["cz"]:7.1f}) rot {b["rot"]:5.1f}  old {b["old"]}')

# ---------------- top-down render (to scale)
S = 2.0; PAD = 40; W = int(2 * 360 * S + PAD * 2); H = W + 150
def Q(x, z): return (PAD + (x - OX + 360) * S, 110 + (z - OZ + 360) * S)
E = []; add = E.append; INK = "#3B3226"
def text(x, y, t, size=12, c=INK, a="middle", w="normal", it=False, halo=True):
    st = ' font-style="italic"' if it else ""; hl = ' stroke="#F6EEDC" stroke-width="3" paint-order="stroke"' if halo else ""
    add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="Georgia, serif" font-size="{size}" fill="{c}" text-anchor="{a}" font-weight="{w}"{st}{hl}>{html.escape(t)}</text>')
add(f'<rect width="{W}" height="{H}" fill="#E8E4D2"/>')
# landscape band (G heightmap) + horizon ring
o = Q(OX, OZ)
add(f'<circle cx="{o[0]:.1f}" cy="{o[1]:.1f}" r="{330*S:.1f}" fill="#CFDCB8"/>')
for rr, op in [(320, .25), (290, .2), (260, .18), (235, .15)]:
    add(f'<circle cx="{o[0]:.1f}" cy="{o[1]:.1f}" r="{rr*S:.1f}" fill="none" stroke="#7A9A5A" stroke-opacity="{op}" stroke-width="10"/>')
# river + lake + rises (indicative)
add(f'<path d="M {Q(-560, 30)[0]:.0f} {Q(-560, 30)[1]:.0f} C {Q(-470, 90)[0]:.0f} {Q(-470, 90)[1]:.0f} {Q(-470, 400)[0]:.0f} {Q(-470, 400)[1]:.0f} {Q(-330, 470)[0]:.0f} {Q(-330, 470)[1]:.0f}" fill="none" stroke="#6FA8C8" stroke-width="14" stroke-linecap="round" opacity=".8"/>')
lk = Q(-10, 470); add(f'<ellipse cx="{lk[0]:.0f}" cy="{lk[1]:.0f}" rx="{60*S:.0f}" ry="{32*S:.0f}" fill="#8EC0D8" opacity=".85"/>')
for (x, z, rx, rz) in [(-10, -30, 50, 30), (-470, 470, 50, 40), (10, 70, 35, 50), (-480, -20, 45, 30)]:
    p = Q(x, z); add(f'<ellipse cx="{p[0]:.0f}" cy="{p[1]:.0f}" rx="{rx*S:.0f}" ry="{rz*S:.0f}" fill="#A79B82" opacity=".45"/>')
for (x, z) in [(-60, -20), (-520, 120), (-420, 480), (40, 330), (-300, -40), (-130, 470), (-520, 330), (30, 160)]:
    p = Q(x, z); add(f'<circle cx="{p[0]:.0f}" cy="{p[1]:.0f}" r="{22*S:.0f}" fill="#5E8A48" opacity=".45"/>')
text(Q(-230, -95)[0], Q(-230, -95)[1], "rolling hills, tree clumps, rocky rises → flow into G's horizon ring (r 620+)", 13, "#4f5f3a", it=True)
text(Q(-520, 260)[0], Q(-520, 260)[1], "river", 12, "#2F6F98", it=True)
text(lk[0], lk[1] + 4, "lake", 12, "#2F6F98", it=True)
# roads out of the gates
for k, th in AX.items():
    a, b2 = polar(th, APO), polar(th, 320); pa, pb = Q(*a), Q(*b2)
    add(f'<line x1="{pa[0]:.1f}" y1="{pa[1]:.1f}" x2="{pb[0]:.1f}" y2="{pb[1]:.1f}" stroke="#B39A6A" stroke-width="{12*S:.0f}" stroke-linecap="round" opacity=".7"/>')
# town disc
pts = " ".join(f"{Q(*polar(i * 360 / SIDES + 360 / SIDES / 2, RW))[0]:.1f},{Q(*polar(i * 360 / SIDES + 360 / SIDES / 2, RW))[1]:.1f}" for i in range(SIDES))
add(f'<polygon points="{pts}" fill="#EFE7D2"/>')
# avenues
for k, th in AX.items():
    C = [Q(*p) for p in corridor(th, PLAZA_R - 4, APO, 13)]
    add(f'<polygon points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in C)}" fill="#D8CCAE"/>')
    C2 = [Q(*p) for p in corridor(th, PLAZA_R - 4, APO, 4)]
    add(f'<polygon points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in C2)}" fill="{ZONE[k][1]}" opacity=".55"/>')
    for r in range(PLAZA_R + 14, int(APO) - 8, 24):
        for s in (-13, 13):
            v = d(th); t = (math.cos(math.radians(th)), math.sin(math.radians(th))); x = OX + v[0] * r + t[0] * s; z = OZ + v[1] * r + t[1] * s
            p = Q(x, z); add(f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="3.2" fill="{ZONE[k][1]}" stroke="#fff" stroke-width="1"/>')
# ring street + plaza
add(f'<circle cx="{o[0]:.1f}" cy="{o[1]:.1f}" r="{RING_R*S:.1f}" fill="#D8CCAE"/>')
add(f'<circle cx="{o[0]:.1f}" cy="{o[1]:.1f}" r="{PLAZA_R*S:.1f}" fill="#E6DCC2" stroke="#B8A880" stroke-width="2"/>')
# lane rings in the outer quarter
add(f'<circle cx="{o[0]:.1f}" cy="{o[1]:.1f}" r="{120*S:.1f}" fill="none" stroke="#D8CCAE" stroke-width="{8*S:.0f}"/>')
# wall
add(f'<polygon points="{pts}" fill="none" stroke="#6E6152" stroke-width="{WALL_T*S:.0f}" stroke-linejoin="round"/>')
for i in range(SIDES):
    p = Q(*polar(i * 360 / SIDES + 360 / SIDES / 2, RW)); add(f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="{6*S:.0f}" fill="#8A7B68" stroke="#4E4334"/>')
# buildings
for b in B:
    C = [Q(*p) for p in corners(b)]
    fill = b["col"] or {"hall": "#8A3B4A", "civic": "#E3C27A", "new": "#F2E3B8", "house": "#C8B48E", "lot": "#EFE3C6", "yard": "#CFE0B0", "view": "#B8A27A"}[b["kind"]]
    dash = ' stroke-dasharray="5,3"' if b["kind"] in ("new", "lot") else ""
    add(f'<polygon points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in C)}" fill="{fill}" stroke="#4E4334" stroke-width="1.6"{dash}/>')
    # front marker (faces -dp side rotated)
    r = math.radians(b["rot"]); fx, fz = b["cx"] + math.sin(r) * b["dp"] / 2 * 1.0, b["cz"] - math.cos(r) * b["dp"] / 2 * 1.0
    if b["kind"] in ("hall", "civic", "new"):
        p = Q(fx, fz); add(f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="3.5" fill="#fff" stroke="#4E4334"/>')
    p = Q(b["cx"], b["cz"]); nm = b["id"].replace("HallOf", "Hall of ").replace("The", "the ").replace("House_", "").replace("Lot_", "new ").replace("AdventurersGuild", "Adventurers' Guild")
    big = b["kind"] in ("hall", "civic", "new", "yard", "view")
    text(p[0], p[1] + 4, nm, 11.5 if big else 9, "#fff" if b["kind"] == "hall" else INK, w="bold" if big else "normal", halo=b["kind"] != "hall")
# obelisk + spawn + ElderMaren
add(f'<circle cx="{o[0]:.1f}" cy="{o[1]:.1f}" r="{9*S:.0f}" fill="#3B3226"/>'); text(o[0], o[1] - 22, "Obelisk · ws_town", 12, w="bold")
sp = Q(-230, 256); add(f'<circle cx="{sp[0]:.1f}" cy="{sp[1]:.1f}" r="{7*S:.0f}" fill="none" stroke="#C0392B" stroke-width="2.5"/>'); text(sp[0], sp[1] + 26, "spawn ring (stays)", 10.5, "#C0392B")
em = Q(-248, 208); add(f'<circle cx="{em[0]:.1f}" cy="{em[1]:.1f}" r="4" fill="#C0392B"/>'); text(em[0] - 6, em[1] - 7, "Elder Maren (stays)", 9.5, "#C0392B", "end")
# gates + portals
for k, th in AX.items():
    g = Q(*GATES[k]); col = ZONE[k][1]
    add(f'<circle cx="{g[0]:.1f}" cy="{g[1]:.1f}" r="{16*S:.0f}" fill="{col}" opacity=".3"/><circle cx="{g[0]:.1f}" cy="{g[1]:.1f}" r="{8*S:.0f}" fill="#fff" stroke="{col}" stroke-width="5"/>')
    v = d(th); lp = Q(GATES[k][0] + v[0] * 58, GATES[k][1] + v[1] * 58)
    text(lp[0], lp[1] - 6, f"{k} gate → {ZONE[k][0]}", 15, col, w="bold"); text(lp[0], lp[1] + 11, ZONE[k][2], 10.5, col, it=True)
    # ZoneArrival to the side of the passage, town side
    t = (math.cos(math.radians(th)), math.sin(math.radians(th))); ax_ = GATES[k][0] - v[0] * 24 + t[0] * 22; az_ = GATES[k][1] - v[1] * 24 + t[1] * 22
    p = Q(ax_, az_); add(f'<rect x="{p[0]-6:.1f}" y="{p[1]-6:.1f}" width="12" height="12" fill="#fff" stroke="{col}" stroke-width="2.5"/>')
# ws_ruins beside the S gate
wr = Q(GATES["S"][0] - 26, GATES["S"][1] - 26); add(f'<polygon points="{wr[0]},{wr[1]-10} {wr[0]+8},{wr[1]} {wr[0]},{wr[1]+10} {wr[0]-8},{wr[1]}" fill="#4FC3C7" stroke="{INK}" stroke-width="1.5"/>'); text(wr[0] - 12, wr[1] + 4, "ws_ruins", 10.5, a="end", w="bold")
# newbie path: spawn → training → Hunt hall (example) → N gate
pp = [(-230, 256), polar(250, 50), polar(270, 62), polar(270, 108), (-340, 175), polar(300, 112), polar(315, 64), polar(345, 56), polar(0, 70), GATES["N"]]
add('<polyline points="' + " ".join(f"{Q(*p)[0]:.1f},{Q(*p)[1]:.1f}" for p in pp) + '" fill="none" stroke="#C0392B" stroke-width="3" stroke-dasharray="7,5" stroke-linecap="round"/>')
p = Q(-470, -40); text(p[0], p[1], "red dashes = newbie path: spawn → training → own hall → Meadow gate", 12, "#C0392B", "start", w="bold")
# scale bar + north + title
sb = Q(-540, 545); add(f'<line x1="{sb[0]:.0f}" y1="{sb[1]:.0f}" x2="{sb[0]+100*S:.0f}" y2="{sb[1]:.0f}" stroke="{INK}" stroke-width="3"/>'); text(sb[0] + 50 * S, sb[1] - 8, "100 studs", 12)
n = Q(80, -90); add(f'<polygon points="{n[0]},{n[1]-18} {n[0]+7},{n[1]} {n[0]-7},{n[1]}" fill="{INK}"/>'); text(n[0], n[1] + 16, "N", 13, w="bold")
text(PAD, 40, "GREENHAVEN v4 — round town (owner 16.12) · to scale, 2 px = 1 stud", 26, "#7A4E1A", "start", "bold", halo=False)
text(PAD, 68, f"Centre = obelisk (−230, 230), unchanged · wall: {SIDES} straight sides, circumradius {RW:.0f}, side {SIDE:.1f} st, gates in the 4 axis sides at {APO:.1f} from the obelisk ({APO/16:.0f} s walk)", 14, INK, "start", it=True, halo=False)
text(PAD, 88, "Halls on the diagonals · 8 civic buildings face the plaza · avenues 16 clear, 8-stud zone-colour band, zone-colour lamps · white squares = ZoneArrival (side of the passage)", 13, INK, "start", it=True, halo=False)
text(PAD, H - 18, "Legend: maroon/colour = school hall · gold = civic, white dot = front · dashed = NEW lot (Bank, Alchemist: stand-in kit house now) · tan = house · green = yard/park · grey wall with 20 posts · outside: G's sculpted landscape (indicative).", 12, INK, "start", it=True, halo=False)
open(os.path.join(OUT, "hub-round-v4.svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">' + "".join(E) + "</svg>")

# ---------------- axonometric massing (view from SE, 30° up)
def iso(x, z, y):
    u, v = x - OX, z - OZ; a = math.radians(-35)
    ru, rv = u * math.cos(a) - v * math.sin(a), u * math.sin(a) + v * math.cos(a)
    return (700 + ru * 1.55, 520 + rv * 0.75 - y * 1.25)
F = []; F.append('<rect width="1400" height="900" fill="#DCE6EC"/>')
def poly(pts, fill, stroke="#3B3226", op=1):
    F.append(f'<polygon points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in pts)}" fill="{fill}" stroke="{stroke}" stroke-width=".8" opacity="{op}"/>')
# ground disc + landscape ring
ring_pts = [iso(*polar(a, 330), 0) for a in range(0, 360, 6)]; poly(ring_pts, "#B9CC9C", "none")
for (x, z, rx, rz, hh) in [(-10, -30, 50, 30, 22), (-480, -20, 45, 30, 18), (10, 70, 35, 50, 14)]:
    poly([iso(x + rx * math.cos(t), z + rz * math.sin(t), 0) for t in [i * math.pi / 10 for i in range(20)]], "#A79B82", "none", .7)
town = [iso(*polar(i * 360 / SIDES + 9, RW), 0) for i in range(SIDES)]; poly(town, "#EFE7D2", "none")
for k, th in AX.items():
    poly([iso(*p, 0) for p in corridor(th, PLAZA_R, 320, 8)], "#D8CCAE", "none")
poly([iso(*polar(a, PLAZA_R), 0) for a in range(0, 360, 10)], "#E6DCC2", "#B8A880")
def prism(C, h, col):
    top = [iso(x, z, h) for x, z in C]; bot = [iso(x, z, 0) for x, z in C]
    faces = []
    for i in range(4):
        j = (i + 1) % 4; faces.append(([bot[i], bot[j], top[j], top[i]], (C[i][1] + C[j][1]) / 2 + (C[i][0] + C[j][0]) / 2 * .7))
    return faces, top
items = []
for b in B:
    col = b["col"] or {"hall": "#8A3B4A", "civic": "#E3C27A", "new": "#F2E3B8", "house": "#C8B48E", "lot": "#EFE3C6", "yard": "#CFE0B0", "view": "#B8A27A"}[b["kind"]]
    items.append((b["cz"] + b["cx"] * .7, corners(b), b["h"], col))
# wall as prisms per side
for i in range(SIDES):
    a1, a2 = i * 360 / SIDES + 9, (i + 1) * 360 / SIDES + 9
    p1, p2 = polar(a1, RW), polar(a2, RW); mx, mz = (p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2
    ang = math.degrees(math.atan2(p2[0] - p1[0], -(p2[1] - p1[1])))
    items.append((mz + mx * .7, corners(dict(cx=mx, cz=mz, w=WALL_T, dp=SIDE, rot=ang)), 18, "#9C8C76"))
items.append((OZ + OX * .7, corners(dict(cx=OX, cz=OZ, w=8, dp=8, rot=45)), 34, "#3B3226"))
for k, th in AX.items():
    g = GATES[k]; items.append((g[1] + g[0] * .7 + 1, corners(dict(cx=g[0], cz=g[1], w=26, dp=8, rot=th + 90)), 24, ZONE[k][1]))
items.sort(key=lambda t: t[0])
for _, C, h, col in items:
    faces, top = prism(C, h, col)
    for f, _ in sorted(faces, key=lambda t: t[1]): poly(f, col, "#3B3226", .95)
    poly(top, col)
for k, th in AX.items():
    g = GATES[k]; a, b2 = iso(g[0], g[1], 24), iso(g[0], g[1], 180)
    F.append(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b2[0]:.1f}" y2="{b2[1]:.1f}" stroke="{ZONE[k][1]}" stroke-width="7" opacity=".55"/>')
    F.append(f'<text x="{b2[0]:.1f}" y="{b2[1]-8:.1f}" font-family="Georgia, serif" font-size="15" font-weight="bold" fill="{ZONE[k][1]}" text-anchor="middle">{k} · {ZONE[k][0]}</text>')
F.append('<text x="30" y="40" font-family="Georgia, serif" font-size="24" font-weight="bold" fill="#3B3226">Greenhaven v4 — massing (heights to scale: Guild 68 · halls 34 · houses 22 · wall 18 · beacons 180)</text>')
open(os.path.join(OUT, "hub-round-v4-massing.svg"), "w").write('<svg xmlns="http://www.w3.org/2000/svg" width="1400" height="900" viewBox="0 0 1400 900">' + "".join(F) + "</svg>")
json.dump(dict(report=report, buildings=[{k: (round(v, 1) if isinstance(v, float) else v) for k, v in b.items()} for b in B]), open(os.path.join(OUT, "hub-round-v4.json"), "w"), indent=1)
