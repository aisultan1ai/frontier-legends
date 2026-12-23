"""Variant B 'compass plaza' — to-scale plan from Studio coordinates (Greenhaven, studio ab6f9c9a)."""
import os, html, math
OUT = "/Users/aisultanaikyn/Desktop/frontier-legends/concepts/25-town/portal-hub/v3-compass"
os.makedirs(OUT, exist_ok=True)
INK = "#3B3226"; FONT = "Georgia, serif"
GOLD, EMER, ICE, VIO = "#D9A21B", "#1FA36A", "#4C9BE8", "#8A5CC8"
MOVE = "#B23A3A"
E = []
def add(s): E.append(s)
def esc(s): return html.escape(str(s))
def text(x, y, t, size=13, c=INK, a="start", w="normal", it=False):
    st = ' font-style="italic"' if it else ""
    add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="{FONT}" font-size="{size}" fill="{c}" text-anchor="{a}" font-weight="{w}"{st}>{esc(t)}</text>')
def rect(x, y, w, h, fill, stroke="none", sw=1, rx=0, op=1, dash=None):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" opacity="{op}"{d}/>')
def line(a, b, c=INK, sw=2, dash=None, op=1, cap="round"):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    add(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" stroke="{c}" stroke-width="{sw}" stroke-linecap="{cap}" opacity="{op}"{d}/>')
def circ(p, r, fill, stroke="none", sw=1, op=1):
    add(f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" opacity="{op}"/>')
def arrow(a, b, c=MOVE):
    line(a, b, c, 1.6, "5,4")
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    p1 = (b[0] - 9 * math.cos(ang - .4), b[1] - 9 * math.sin(ang - .4)); p2 = (b[0] - 9 * math.cos(ang + .4), b[1] - 9 * math.sin(ang + .4))
    add(f'<polygon points="{b[0]:.1f},{b[1]:.1f} {p1[0]:.1f},{p1[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}" fill="{c}"/>')

S = 2.0; X0, Z0 = -380, 15
W, H = 1760, 1060
def P(x, z): return ((x - X0) * S + 20, (z - Z0) * S + 80)
def box(x0, x1, z0, z1, fill, stroke=INK, sw=1, op=1, dash=None, rx=3):
    a = P(x0, z0); rect(a[0], a[1], (x1 - x0) * S, (z1 - z0) * S, fill, stroke, sw, rx, op, dash)
def cbox(cx, cz, sx, sz, *a, **k): box(cx - sx / 2, cx + sx / 2, cz - sz / 2, cz + sz / 2, *a, **k)

add(f'<rect width="{W}" height="{H}" fill="#F6EEDC"/>')
text(20, 40, "GREENHAVEN — variant B “compass plaza”, to scale (2 px = 1 stud), Studio coordinates, north up", 23, w="bold")
text(20, 64, "Obelisk (-230, 230) · free plaza 94 × 72 (face to face) · 4 clear avenues 16 wide on the axes · 4 halls on the plaza corners, doors to the plaza · dashed red = old spot, arrow = move", 13.5, it=True)

# ground + wall
town = [(-360, 110), (10, 110), (10, 262), (-110, 262), (-110, 360), (-360, 360)]
add('<polygon points="' + " ".join(f"{P(*q)[0]:.1f},{P(*q)[1]:.1f}" for q in town) + '" fill="#EFE3C8"/>')
# training ground (outside N wall) + enclosure for the Meadow portal
box(-297, -204, 47, 105, "#E6D3A3", INK, 1, rx=6); text(*P(-282, 60), "Training Ground (stays)", 11, INK, "start", "bold")
box(-262, -198, 32, 47, "none", GOLD, 2, dash="6,4", rx=2); text(*P(-196, 38), "low wall / hedge wings", 9.5, GOLD, "start", it=True)
circ(P(-230, 80), 7, "none", INK, 1); text(*P(-226, 76), "sparring ring", 9, INK)
for x in (-251, -242, -218, -209): cbox(x, 96, 5, 2, "#8B6B3E", INK, .5)
circ(P(-246, 89), 3, "#3C6FA0"); text(*P(-249, 90), "Aldric", 9, INK, "end")
# park (rotated)
pc = (-315, 143); add('<polygon points="' + " ".join(f"{P(pc[0]+dx, pc[1]+dz)[0]:.1f},{P(pc[0]+dx, pc[1]+dz)[1]:.1f}" for dx, dz in [(-42, 0), (0, -46), (42, 0), (0, 46)]) + '" fill="#C6D9A2" stroke="#7d9460"/>')
text(*P(-315, 146), "Park", 12, INK, "middle", it=True)

# avenues
AV = [(GOLD, (-238, -222, 32, 196)), (EMER, (-200, 8, 222, 238)), (ICE, (-358, -262, 222, 238)), (VIO, (-238, -222, 264, 358))]
for col, (x0, x1, z0, z1) in AV:
    box(x0, x1, z0, z1, col, "none", 0, op=.28, rx=0)
for col, a, b in [(GOLD, (-230, 196), (-230, 40)), (EMER, (-200, 230), (6, 230)), (ICE, (-262, 230), (-356, 230)), (VIO, (-230, 264), (-230, 356))]:
    line(P(*a), P(*b), col, 4, op=.9)
# existing avenue lamps (±13 from axis)
for x, z in [(-243, 130), (-217, 130), (-243, 160), (-217, 160), (-136, 216), (-116, 216), (-136, 243), (-116, 243), (-106, 216), (-100, 243), (-84, 216), (-80, 243), (-20, 216), (-270, 216), (-270, 244), (-296, 214), (-296, 246), (-244, 270), (-216, 270), (-243, 290), (-217, 290), (-182, 243), (-190, 244)]:
    circ(P(x, z), 2.4, "#C9A34A", INK, .5)
# plaza free area
box(-277, -183, 194, 266, "#FFF8E6", "#B9A57E", 1.2, op=.9, dash="3,3")
box(-260, -200, 200, 260, "none", "#7A6A50", 1.5, dash="8,5")
text(*P(-258, 255), "60 × 60 free centre", 10.5, "#7A6A50", it=True)
text(*P(-272, 203), "plaza 94 × 72 (to building faces)", 9.5, "#7A6A50", it=True)

# buildings staying
STAY = [("Market stalls", -168, 154, 40, 30), ("Trading", -124, 158.4, 14, 30), ("General Store (Shop)", -167.9, 204.2, 29, 18), ("Tavern", -158.9, 264.5, 45, 41),
        ("Forge", -164.1, 332.2, 45, 27), ("Craft yard", -166, 349.4, 46, 6), ("GH1", -325, 188.8, 20, 24), ("GH3", -290, 188.8, 20, 24), ("Pet Stable", -345, 347, 16, 20),
        ("Paddock", -314, 345, 29, 23), ("KitHouse_C", -152, 179.2, 24, 25), ("Market1", -124, 200, 24, 25), ("Tavern1", -127, 272, 24, 25), ("Craft1", -125.5, 334, 24, 25),
        ("SW1", -340, 318, 24, 32), ("North1", -258, 128, 24, 25), ("School garden", -50, 251.5, 100, 9)]
for n, x, z, sx, sz in STAY:
    cbox(x, z, sx, sz, "#D8C7A8", INK, .8); text(*P(x, z + 2), n, 9, INK, "middle")
# guild banners + board
for x in (-293, -286, -279):
    for z in (207.5, 252.5): circ(P(x, z), 2.2, "#7a2a2a")
cbox(-286, 202.5, 12, 2, "#7a2a2a", "none")

# halls (new)
HALLS = [("Hall of Shadows", "NE", (-14.8, 139, 35, 24), (-203, 176.5, 24, 35), "S", "#5B3F80"),
         ("Hall of the Hunt", "NW", (-15.7, 187, 39, 33), (-261.5, 174.5, 33, 39), "S", "#3F7A3A"),
         ("Hall of the Shield", "SW", (-83.9, 188, 36, 33), (-261.5, 284, 33, 36), "N", "#B0413E"),
         ("Hall of the Arcane", "SE", (-85.2, 140.6, 37, 28), (-201, 284.5, 28, 37), "N", "#3E5FA8")]
for n, q, old, new, door, col in HALLS:
    cbox(old[0], old[1], old[2], old[3], "none", MOVE, 1.3, dash="4,3")
    cbox(new[0], new[1], new[2], new[3], col, INK, 1.5, op=.9)
    text(*P(new[0], new[1] - 3), n.replace("Hall of the ", "").replace("Hall of ", ""), 11, "#fff", "middle", "bold")
    text(*P(new[0], new[1] + 5), q + " hall", 9.5, "#fff", "middle")
    dz = new[1] + (new[3] / 2 if door == "S" else -new[3] / 2)
    cbox(new[0], dz, 8, 2.5, "#FFD27A", INK, .8)
    fp = P(new[0] + (new[2] / 2 + 3) * (1 if new[0] > -230 else -1), dz + (4 if door == "S" else -4)); circ(fp, 4, col, "#fff", 1.2)
# guild
cbox(-323.9, 227.2, 55, 50, "none", MOVE, 1.3, dash="4,3"); text(*P(-323.9, 222), "Adventurers Guild (old)", 9, MOVE, "middle")
cbox(-326, 267.5, 50, 55, "#C9B48F", INK, 1.5); text(*P(-326, 266), "ADVENTURERS GUILD", 10.5, INK, "middle", "bold"); text(*P(-326, 274), "turned 90°: door → avenue", 9, INK, "middle", it=True)
cbox(-326, 240.5, 8, 2.5, "#FFD27A", INK, .8)
cbox(-325, 271.2, 20, 24, "none", MOVE, 1, dash="3,3"); cbox(-347, 208, 20, 24, "#E9D9C0", MOVE, 1); text(*P(-347, 210), "GH2", 9, MOVE, "middle")
# amphitheatre
cbox(-230, 332.4, 54.7, 40.3, "none", MOVE, 1.3, dash="4,3"); text(*P(-230, 345), "Amphitheater (old)", 9, MOVE, "middle")
cbox(-267.5, 332.4, 54.7, 40.3, "#D8C7A8", INK, 1.2); text(*P(-267.5, 334), "Amphitheater (stage)", 10, INK, "middle", "bold")
cbox(-302, 320, 24, 25, "none", MOVE, 1, dash="3,3"); cbox(-307, 320, 24, 25, "#E2D4B8", INK, .8); text(*P(-307, 322), "South1 (−5)", 9, INK, "middle")
# kit houses moving to old school quarter
KH = [("A", -206, 179.2, 24, 25, -76, 140), ("B", -180, 179.2, 24, 32, -100, 140), ("D", -253.6, 174, 24, 32, -100, 192), ("E", -256, 279.8, 24, 25, -76, 192),
      ("F", -204, 279.8, 24, 25, -20, 136), ("South2", -277, 320, 24, 25, -20, 170), ("South3", -276, 345, 24, 25, -20, 202)]
for n, ox, oz, sx, sz, nx, nz in KH:
    cbox(ox, oz, sx, sz, "none", MOVE, 1, dash="3,3")
    text(*P(ox, oz + 7), n, 9, MOVE, "middle")
    cbox(nx, nz, sx, sz, "#E2D4B8", INK, .8); text(*P(nx, nz + 2), "Kit " + n, 9, INK, "middle")
text(*P(-55, 120), "old school quarter → 7 kit houses", 10, MOVE, "middle", "bold")
# obelisk + rose + spawn
o = P(-230, 230); circ(o, 18, "#fff", INK, 1.5)
for col, ang in [(GOLD, 0), (EMER, 90), (VIO, 180), (ICE, 270)]:
    r = math.radians(ang); line(o, (o[0] + math.sin(r) * 17, o[1] - math.cos(r) * 17), col, 5)
circ(o, 5, "#4FC3C7", INK, 1.2)
circ(P(-230, 256), 4, "#fff", INK, 1); text(*P(-226, 258), "spawn", 9, INK)
cbox(-266, 205, 12, 2, "#7a2a2a", "none"); text(*P(-266, 199), "Quest board", 8.5, MOVE, "middle")
circ(P(-248, 207), 3, "#3C6FA0"); text(*P(-246, 212), "Maren", 8.5, INK)
# walls
for i in range(len(town)):
    line(P(*town[i]), P(*town[(i + 1) % len(town)]), "#6E6253", 7, cap="square")
cbox(-230, 110, 20, 6, "#fff", INK, 1); text(*P(-216, 116), "North Gate (open arch, stays)", 9, INK)
cbox(-50, 110, 20, 6, "#fff", INK, 1); text(*P(-50, 104), "MeadowGate → plain town gate", 9, INK, "middle")
# gates
G = [("N", "MEADOW FIELDS", -230, 40, "h", GOLD, "lv 1–5", "freestanding past the Training Ground, faces N"),
     ("E", "WHISPERING FOREST", 10, 230, "v", EMER, "lv 4–10", "east wall, opening z 217…243"),
     ("W", "IRON HILLS", -360, 230, "v", ICE, "lv 7–13", "west wall, replaces TowerRound_9"),
     ("S", "ANCIENT RUINS", -230, 360, "h", VIO, "dungeon lv 12–16", "south wall, replaces TowerRound_12")]
for k, name, x, z, o_, col, lv, note in G:
    c = P(x, z)
    circ(c, 32, col, "none", 0, .18); circ(c, 18, col, "none", 0, .3)
    if o_ == "h": rect(c[0] - 13 * S, c[1] - 7, 26 * S, 14, col, INK, 2, 4)
    else: rect(c[0] - 7, c[1] - 13 * S, 14, 26 * S, col, INK, 2, 4)
    circ(c, 11, "#fff", col, 3.5); text(c[0], c[1] + 5, k, 13, col, "middle", "bold")
LB = {"N": (-200, 22, "start"), "E": (16, 205, "start"), "W": (-378, 398, "start"), "S": (-214, 378, "start")}
for k, name, x, z, o_, col, lv, note in G:
    lx, lz, an = LB[k]; p = P(lx, lz)
    d = round(math.hypot(x + 230, z - 230))
    text(p[0], p[1], f"{k} · {name} ({x}, {z}) · {lv} · {d} studs from obelisk", 12.5, col, an, "bold")
    text(p[0], p[1] + 14, note + " · PortalBeacon on top (C)", 9.5, INK, an)

# side panel
px = 1325; rect(px - 14, 80, 438, 960, "#fff", INK, 1, 8, .95)
rows = ["■ Fit check (Studio overlap queries):",
        "✔ 60×60 free centre: only the obelisk + Elder Maren",
        "   (an NPC) stand in it. Plaza is 94 × 72 face to face.",
        "✔ N avenue: clear now (only the North Gate arch).",
        "✔ E avenue z 222–238: clear now, wall to wall.",
        "✖→✔ W avenue: Adventurers Guild + TowerRound_9",
        "   on it → Guild moves 40 S and turns 90°.",
        "✖→✔ S avenue: Amphitheater + TowerRound_12",
        "   on it → Amphitheater moves 37.5 W.",
        "✔ 4 hall slots: only 4 kit houses, dressing, a lamp,",
        "   the quest board and one Park tree in them.",
        "■ Moves (all PivotTo, tags/attributes kept):",
        "Halls → plaza corners, doors face the plaza:",
        "  Shadows NE (-203,176.5) · Hunt NW (-261.5,174.5)",
        "  Shield SW (-261.5,284) · Arcane SE (-201,284.5)",
        "  NPCs, racks (School attr), H_Floor ride along.",
        "Guild (-324,227) → (-326,267.5), door N to the",
        "  W avenue; Rhea + RegistrarDesk ride along.",
        "Amphitheater (-230,332) → (-267.5,332).",
        "Kit A,B,D,E,F,South2,South3 → old school qtr;",
        "  South1 nudged 5 W. GH2 → (-347,208) (ask G).",
        "Quest board → (-266,205), W avenue mouth.",
        "■ Services at the avenue mouths, facing the plaza:",
        "  Store NE · Tavern SE · Guild + Quest board W ·",
        "  Stage (Amphitheater) S · Forge down the S avenue.",
        "■ Gates (G re-plans the wall gaps, C the pillars):",
        "  N Meadow (-230,40) · E Forest (10,230)",
        "  W Iron Hills (-360,230) · S Ruins (-230,360)",
        "  + ZoneArrival on the town side of each gate.",
        "■ Newbie loop: spawn → N avenue → Training",
        "  Ground → back → own hall (≤ 60 studs from spawn)",
        "  → N again past the Training Ground → Meadow.",
        "■ Pillars: 180 studs vs halls 29–42 high → every",
        "  pillar shows over the roofs from the plaza.",
        "■ Re-checked with the moved items ignored:",
        "✔ W + S avenues clear after the moves (1 bench).",
        "✔ 7 house slots + GH2 slot + Meadow portal site",
        "   clear; ground flat at y 2 (hill starts x −245).",
        "• Dressing to shuffle (~15): 5 trees, 4 benches,",
        "   3 barrels/crates, 3 lamps, Sign_Market,",
        "   Sign_PetStable. Kit E3 slot nudged off a lamp.",
        "■ After building: Play prompt pass (NPCs, racks,",
        "  Forge, Guild, Shop, Waystone, Viewpoint) and",
        "  repaint cobble on the old footprints."]
y = 106
for r in rows:
    b = r.startswith("■"); text(px, y, r.lstrip("■ "), 13 if b else 11.5, "#7A4E0E" if b else INK, w="bold" if b else "normal"); y += 22 if b else 18
text(20, H - 14, "H · environment · plan v3 (variant B) from live Studio data 2026-12-16 · nothing moved yet · Studio staging: one test Forest gate for C at (34,2,230).", 11.5, it=True)
open(os.path.join(OUT, "hub-compass-plaza-b.svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">' + "".join(E) + "</svg>")
print("ok")
