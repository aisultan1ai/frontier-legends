import os, html, math
OUT = "/Users/aisultanaikyn/Desktop/frontier-legends/concepts/25-town/portal-hub/v2"
INK = "#3B3226"; FONT = "Georgia, serif"
GOLD, EMER, ICE, VIO = "#D9A21B", "#1FA36A", "#4C9BE8", "#8A5CC8"
E = []
def add(s): E.append(s)
def esc(s): return html.escape(str(s))
def text(x, y, t, size=13, c=INK, a="start", w="normal", it=False):
    st = ' font-style="italic"' if it else ""
    add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="{FONT}" font-size="{size}" fill="{c}" text-anchor="{a}" font-weight="{w}"{st}>{esc(t)}</text>')
def rect(x, y, w, h, fill, stroke="none", sw=1, rx=0, op=1, dash=None):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" opacity="{op}"{d}/>')
def line(a, b, c=INK, sw=2, dash=None, op=1):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    add(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" stroke="{c}" stroke-width="{sw}" stroke-linecap="round" opacity="{op}"{d}/>')
def circ(p, r, fill, stroke="none", sw=1, op=1):
    add(f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" opacity="{op}"/>')

S = 2.0; X0, Z0 = -425, 30
W, H = 1720, 1000
def P(x, z): return ((x - X0) * S + 30, (z - Z0) * S + 95)

add(f'<rect width="{W}" height="{H}" fill="#F6EEDC"/>')
text(30, 44, "GREENHAVEN HUB v2 — “rose of roads” (owner-approved reviewer plan) · top-down, north up, 2 px = 1 stud", 24, w="bold")
text(30, 72, "4 portal gates with zone-coloured light pillars · straight coloured avenues from the obelisk · School Yard · one house moved (⑥). Coordinates = Greenhaven world studs.", 14, it=True)
# town ground + wall
town = [(-360, 110), (10, 110), (10, 262), (-110, 262), (-110, 360), (-360, 360)]
add('<polygon points="' + " ".join(f"{P(*q)[0]:.1f},{P(*q)[1]:.1f}" for q in town) + '" fill="#EFE3C8" stroke="none"/>')
B = [("Adventurers Guild", -323.9, 227.2, 55.4, 49.6), ("GH1", -325, 188.8, 20, 23.6), ("GH2", -325, 271.2, 20, 23.6),
     ("Tavern", -158.9, 264.5, 44.6, 41.1), ("Forge", -164.1, 332.3, 45.1, 27.1), ("General Store", -167.9, 204.2, 29.3, 18.1),
     ("Trading", -124, 158.4, 14, 30.3), ("Amphitheater", -230, 332.4, 54.7, 40.3), ("Pet Stable", -345, 347, 20, 16), ("Paddock", -314, 345, 28.6, 22.6),
     ("Shield", -83.9, 188, 36.2, 33.2), ("Arcane", -85.2, 140.6, 37.2, 28.4), ("Shadows", -14.8, 139, 34.8, 24.2), ("Hunt", -15.7, 187, 38.6, 33.2),
     ("School garden", -50, 251.5, 100.2, 8.5), ("Craft yard props", -166, 349.4, 46, 6.3)]
houses = [(-124, 200), (-127, 272), (-302, 320), (-277, 320), (-276, 345), (-125.5, 334), (-340, 318), (-258, 128)]
# park (rotated square)
pc = (-315, 143); add('<polygon points="' + " ".join(f"{P(pc[0]+dx, pc[1]+dz)[0]:.1f},{P(pc[0]+dx, pc[1]+dz)[1]:.1f}" for dx, dz in [(-42, 0), (0, -42), (42, 0), (0, 42)]) + '" fill="#C6D9A2" stroke="#7d9460"/>')
text(*P(-315, 146), "Park", 12, INK, "middle", it=True)
for n, x, z, sx, sz in B:
    a = P(x - sx / 2, z - sz / 2); rect(a[0], a[1], sx * S, sz * S, "#D8C7A8", INK, 1, 3)
    text(*P(x, z + 2), n, 10.5, INK, "middle")
for x, z in houses:
    a = P(x - 12, z - 12); rect(a[0], a[1], 24 * S, 24 * S, "#E2D4B8", INK, .7, 3)
# house 6: GH3 old -> new
a = P(-300, 177); rect(a[0], a[1], 20 * S, 23.6 * S, "none", "#B23A3A", 2, 3, dash="5,4"); text(*P(-290, 192), "GH3 old", 10, "#B23A3A", "middle")
a = P(-300, 259.2); rect(a[0], a[1], 20 * S, 23.6 * S, "#F1D9D9", "#B23A3A", 2, 3); text(*P(-290, 272), "GH3 new", 10, "#B23A3A", "middle", "bold")
line(P(-290, 202), P(-290, 256), "#B23A3A", 1.5, "4,4"); circ(P(-276, 232), 11, "#B23A3A"); text(*P(-276, 235.5), "6", 12, "#fff", "middle", "bold")
# guild banners
for x in (-293, -286, -279):
    for z in (207.5, 252.5): circ(P(x, z), 2.6, "#7a2a2a")
# wall
for i in range(len(town)):
    line(P(*town[i]), P(*town[(i + 1) % len(town)]), "#6E6253", 7)
# avenues
AV = [(EMER, [(-224, 228), (6, 228)], "Avenue of Schools (emerald) · z 228"),
      (ICE, [(-236, 226), (-356, 139)], "Ice avenue (diagonal through the Park)"),
      (VIO, [(-228, 236), (-196, 312), (-196, 356)], "Violet way"),
      (GOLD, [(-50, 224), (-50, 114)], "School Lane (gold)")]
for col, pts, lab in AV:
    for i in range(len(pts) - 1):
        line(P(*pts[i]), P(*pts[i + 1]), col, 8 * S * .9, op=.33); line(P(*pts[i]), P(*pts[i + 1]), col, 4 * S * .9, op=.9)
line(P(-230, 224), P(-230, 114), "#9C8C70", 8 * S * .9, op=.25)   # N axis (neutral)
text(*P(-226, 168), "N axis → Training Ground (neutral, dress only)", 10.5, "#6a5e4c", "start", it=True)
# lamps along avenues (coloured glass)
for col, pts, lab in AV:
    for i in range(len(pts) - 1):
        (ax, az), (bx, bz) = pts[i], pts[i + 1]; L = math.hypot(bx - ax, bz - az); n = int(L // 24)
        nx, nz = -(bz - az) / L, (bx - ax) / L
        for k in range(1, n + 1):
            t = k * 24 / L
            if t >= .98: break
            x, z = ax + (bx - ax) * t, az + (bz - az) * t
            for sgn in (1, -1): circ(P(x + nx * 6 * sgn, z + nz * 6 * sgn), 2.6, col, INK, .6)
# School yard
a = P(-66, 207); rect(a[0], a[1], 32 * S, 40 * S, "#FFF6DD", GOLD, 2, 4, .85, "6,4")
text(*P(-50, 222), "SCHOOL", 10.5, INK, "middle", "bold"); text(*P(-50, 236), "YARD", 10.5, INK, "middle", "bold")
for (x, z, c, n) in [(-63, 210, "#B0413E", "Shield"), (-37, 210, "#3F7A3A", "Hunt"), (-63, 244, "#3E5FA8", "Arcane"), (-37, 244, "#5B3F80", "Shadows")]:
    circ(P(x, z), 5, c, "#fff", 1.5)
text(*P(-50, 250), "4 flagpoles + crests", 9.5, INK, "middle", it=True)
# obelisk compass
o = P(-230, 230); circ(o, 30, "#FFFFFF", INK, 1.5, .9)
for col, ang in [(GOLD, 56), (EMER, 90), (VIO, 165), (ICE, 305)]:
    r = math.radians(ang); tip = (o[0] + math.sin(r) * 28, o[1] - math.cos(r) * 28); line(o, tip, col, 5)
circ(o, 6, "#4FC3C7", INK, 1.5)
text(o[0], o[1] + 46, "① Obelisk compass rose", 11.5, INK, "middle", "bold")
text(o[0], o[1] + 60, "4 rune belts · signpost · 4 school banners", 9.5, INK, "middle", it=True)
# gates
G = [("N", "MEADOW", -50, 110, "h", GOLD, "lv 1–5", "replaces MeadowGate · opening x −63…−37"),
     ("E", "FOREST + GUARDIAN", 10, 228, "v", EMER, "lv 4–10", "east wall opening z 215…241 (G re-plans the gap)"),
     ("W", "IRON HILLS", -360, 136, "v", ICE, "lv 7–13", "west wall opening z 123…149 (G re-plans the gap)"),
     ("S", "ANCIENT RUINS", -196, 360, "h", VIO, "dungeon lv 12–16", "south wall opening x −209…−183 (G re-plans the gap)")]
for k, name, x, z, o_, col, lv, note in G:
    c = P(x, z)
    circ(c, 34, col, "none", 0, .18); circ(c, 20, col, "none", 0, .30)
    if o_ == "h": rect(c[0] - 13 * S, c[1] - 8, 26 * S, 16, col, INK, 2, 4)
    else: rect(c[0] - 8, c[1] - 13 * S, 16, 26 * S, col, INK, 2, 4)
    circ(c, 12, "#fff", col, 3.5); text(c[0], c[1] + 5, k, 14, col, "middle", "bold")
LB = {"N": (-30, 88, "start"), "E": (16, 212, "start"), "W": (-418, 66, "start"), "S": (-188, 378, "start")}
for k, name, x, z, o_, col, lv, note in G:
    lx, lz, an = LB[k]; p = P(lx, lz)
    text(p[0], p[1], f"{k} · {name} ({x}, {z}) · {lv}", 13, col, an, "bold"); text(p[0], p[1] + 15, note, 10, INK, an)
    text(p[0], p[1] + 28, "PortalBeacon anchor on top → C's light pillar (150+ studs)", 9.5, "#6a5e4c", an, it=True)
x, y = P(-230, 110); rect(x - 36 * S / 2, y - 6, 36 * S, 12, "#fff", INK, 1.2); text(x, y + 4, "North Gate (Training Ground, stays)", 9, INK, "middle")
a = P(-246, 70); rect(a[0], a[1], 32 * S, 30 * S, "#E0C890", INK, 1, 4); text(*P(-230, 88), "Training Ground", 10, INK, "middle", "bold")
x, y = P(-134, 110); rect(x - 32 * S, y - 7, 64 * S, 14, "#CFC6B6", INK, 1); text(x, y + 4, "Viewpoint deck (area_viewpoint, stays)", 9, INK, "middle")
# arch on violet way
c = P(-196, 312); rect(c[0] - 9 * S, c[1] - 5, 18 * S, 10, VIO, INK, 1.5, 3); text(c[0] + 26, c[1] + 4, "⑤ arch + violet lanterns", 10.5, VIO, "start", "bold")
# side panel
px = 1270; rect(px - 14, 95, 440, 860, "#fff", INK, 1, 8, .95)
rows = ["■ Gate centres (for G's wall re-plan):",
        "N Meadow (−50, 110) · gold · end of the School Lane",
        "E Forest (10, 228) · emerald · end of the Avenue",
        "W Iron Hills (−360, 136) · ice · Park diagonal",
        "S Ruins (−196, 360) · violet · Amph.–Forge passage",
        "Gate = 26 × 8, LookVector out, wall butts at ±13.",
        "North Gate stays (Training Ground) — not a dead end.",
        "■ Avenues (8 studs wide, cobble + 4-stud colour band):",
        "terrain slots 26–29 → tinted flagstone bands;",
        "lamps every 24 studs, glass + PointLight in zone",
        "colour (no shadows). Keep avenues clear of props.",
        "■ ⑥ GH3 (player-guild placeholder) moves",
        "(−290, 189) → (−290, 271), facing −Z like GH2,",
        "behind banners 4–6. Opens the ice diagonal:",
        "GH1 corner stays 8.5 studs off the line.",
        "No code reads GuildHouse (FOOTPRINTS.md update).",
        "■ School Yard x −66…−34, z 207…247:",
        "4 flagpoles + crests (G). All 4 hall doors already",
        "open onto the School Lane → the yard runs up the",
        "lane; no hall is rotated (NPCs, racks, floors stay).",
        "■ Obelisk: rose of 4 colour arms pointing at the 4",
        "pillars (gold NE 56°, emerald E, violet SSE, ice NW),",
        "signpost with 4 arrows (zone + levels), 4 school",
        "banners on the ring, 4 rune belts (G).",
        "■ Newbie loop: obelisk → N Training → back →",
        "E Avenue → own hall → N up the Lane → Meadow.",
        "■ Distances from the obelisk (walk 16 st/s):",
        "N 216 st (via Avenue + Lane ≈ 296) · E 240 · W 160 · S 137",
        "■ To verify in Studio before building: props on",
        "the avenue lines, Park trees on the diagonal, the",
        "S passage clear width (CraftYardProps trim)."]
y = 122
for r in rows:
    b = r.startswith("■"); text(px, y, r.lstrip("■ "), 13.5 if b else 12, INK if not b else "#7A4E0E", w="bold" if b else "normal"); y += 23 if b else 19
text(30, H - 16, "H · environment · draft v2 from Studio v65 coordinates · nothing built yet · gate centres to settle with G; beam anchor name to confirm with C.", 12, it=True)
open(os.path.join(OUT, "hub-rose-v2.svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">' + "".join(E) + "</svg>")
for k, name, x, z, *_ in G: print(k, round(math.hypot(x + 230, z - 230)))
