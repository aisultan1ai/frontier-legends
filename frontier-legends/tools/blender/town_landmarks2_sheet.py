"""Compose the batch-2 landmarks preview sheet (General Store + stalls, Waystone, gates, School quarter).

    PYTHONPATH=<pillow> python3 tools/blender/town_landmarks2_sheet.py concepts/25-town/landmarks2
"""
import json
import os
import sys
import textwrap

from PIL import Image, ImageDraw, ImageFont

D = sys.argv[1]
plans = json.load(open(os.path.join(D, "plans2.json")))
F = "/System/Library/Fonts/Supplemental/"
ft = ImageFont.truetype(F + "Arial Bold.ttf", 46)
fh = ImageFont.truetype(F + "Arial Bold.ttf", 34)
fsub = ImageFont.truetype(F + "Arial Bold.ttf", 27)
fs = ImageFont.truetype(F + "Arial.ttf", 25)
fp = ImageFont.truetype(F + "Arial.ttf", 18)
fpb = ImageFont.truetype(F + "Arial Bold.ttf", 19)
W = 2100
INK, SOFT, WARN = (40, 40, 52), (55, 55, 65), (120, 50, 40)

# street side -> rotation so the street is at the top of the plan
ROT = {"N": lambda x, y: (x, y), "S": lambda x, y: (-x, -y), "E": lambda x, y: (-y, x), "W": lambda x, y: (y, -x)}


def draw_plan(p, w, h, note="street / approach at top"):
    im = Image.new("RGB", (w, h), (246, 243, 236))
    d = ImageDraw.Draw(im)
    side, edge = p["street"]
    rot = ROT[side]
    ex0, ey0, ex1, ey1 = p["envelope"]
    pts = [rot(x, y) for x in (ex0, ex1) for y in (ey0, ey1)]
    u0, u1 = min(q[0] for q in pts) - 2, max(q[0] for q in pts) + 2
    v0, v1 = min(q[1] for q in pts) - 2, max(q[1] for q in pts) + 2
    se = {"N": edge, "S": -edge, "E": edge, "W": -edge}[side]  # street edge in rotated v
    v1 = max(v1, se + 6)
    pad = 30
    s = min((w - 2 * pad) / (u1 - u0), (h - 2 * pad - 24) / (v1 - v0))
    ox = (w - s * (u1 - u0)) / 2

    def P(x, y):
        u, v = rot(x, y)
        return (ox + (u - u0) * s, pad + 14 + (v1 - v) * s)

    def R(r, **kw):
        a, b = P(r[0], r[1]), P(r[2], r[3])
        d.rectangle([min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])], **kw)

    y_st = pad + 14 + (v1 - se) * s
    d.rectangle([0, pad + 14, w, y_st], fill=(214, 208, 196))
    R(p["envelope"], outline=(150, 120, 60), width=2)
    for i, (name, r) in enumerate(p["rects"]):
        R(r, fill=(200, 188, 166) if i == 0 else (222, 214, 196), outline=(90, 80, 70), width=2)
    for name, a, b in p["doors"]:
        d.line([P(*a), P(*b)], fill=(40, 140, 220), width=7)
    for name, x, y in p["tags"]:
        q = P(x, y)
        d.ellipse([q[0] - 8, q[1] - 8, q[0] + 8, q[1] + 8], fill=(240, 150, 40))
        d.text((q[0] + 11, q[1] - 11), name, font=fp, fill=(150, 80, 10))
    for name, x, y in p["npcs"]:
        q = P(x, y)
        d.ellipse([q[0] - 9, q[1] - 9, q[0] + 9, q[1] + 9], fill=(46, 120, 70))
        d.text((q[0] + 12, q[1] + 2), name, font=fpb, fill=(30, 90, 50))
    d.text((10, 6), "Plan (%s; blue = door / opening)" % note, font=fp, fill=(60, 60, 70))
    ax, az = p["anchor"]
    d.text((10, h - 24), "anchor X %s, Z %s  ·  preview %dk tris" % (ax, az, round(p["tris_preview"] / 1000)),
           font=fp, fill=(110, 110, 120))
    return im


def img(name, w, h):
    return Image.open(os.path.join(D, name + ".png")).convert("RGB").resize((w, h))


def para(d, x, y, lines, width, font=fs, fill=SOFT, step=34, gap=8):
    for ln in lines:
        for part in textwrap.wrap(ln, width):
            d.text((x, y), part, font=font, fill=fill)
            y += step
        y += gap
    return y


TXT = {
    "store": ["General Store (Lina). Open stall facing south onto the street; stone back wall at Z 198 with a round "
              "window and three shelves of jars, cloth bolts and boxes.",
              "Timber posts with single curved braces, terracotta gable, red-and-cream striped awning over the "
              "customer strip, hanging sign: burlap sack + gold coins.",
              "Counter along Z 207.5 (top 4.0 above the floor plinth = 6.5 world with H's ground); the open ledger "
              "is a separate part 'Ledger' at H's spot (-173.9, 207.5) for the Shop tag.",
              "Lina stands behind the counter at (-160.2, 205.2). Strip Z 211-216 left clear (crates moved to the "
              "sides). ~9k tris."],
    "stalls": ["Market stalls, two archetypes, 6 x 4 each (fit the 6 stall slots and the TradingCorner):",
               "A - striped cloth canopy (cream/teal) on four posts, fruit and vegetable piles.",
               "B - timber lean-to with a terracotta roof, pots and cloth bolts.",
               "Plain props, no tags; colours can be swapped per stall (rust, teal, emerald). ~1.1k tris each."],
    "waystone": ["Rune-obelisk Waystone at plaza centre (-230, 230). Round 3-step plinth, diameter 17, steps 1.0 "
                 "high (<= 1.2).",
                 "Separate low block 'WaystoneBase' 6.5 x 4 x 6.5 on top of the steps - the part H tags Waystone / "
                 "ws_town (activation 10 from its surface).",
                 "Tapering shaft to 34 + low capstone 37, two gold collars, glowing #6FE3FF runes on all four faces: "
                 "rings, diamonds, chevrons, spirals ('Runes' part, Neon).",
                 "Floating gold ring at 20, floating rune crystal (octahedron) 39-43.4 ('Crystal' part, can spin). "
                 "8 rune studs on the top step. ~7k tris."],
    "north_gate": ["North Gate (-230, 110), outside to the north. Stone gate body with a round arch 18 wide and 18 "
                   "high (clear passage >= 16 x 14), vaulted passage.",
                   "Twin square towers 26 + crenellations and squat slate pyramid roofs (38°, no spire), arched "
                   "slit windows, emerald banners (ring + diamond).",
                   "Gate leaves stand open against the passage walls: vertical planks, three horizontal iron straps, "
                   "no portcullis grid. Guild emblem panel over the arch.",
                   "Wall segments either side show the wall kit: 12 tall, merlons to ~15, walkway 3. ~29k tris "
                   "(incl. two wall segments)."],
    "meadow_gate": ["Meadow Gate (-50, 110), the rural counterpart: two stone pylons 19 tall carrying a timber "
                    "gatehouse bridge with a moss gable roof.",
                    "Opening 24 wide, 15 clear under the bridge beams (>= 16 x 14); curved knee braces, warm windows, "
                    "planters and banners on the pylons. ~15k tris."],
    "school_shield": ["Hall of the Shield (Sword) - Ser Bastian. Stone hall, slate roof, crenellated gate-keep over "
                      "the east door (8.8 wide, top 13), crimson banners.",
                      "Hero mark: big round steel shield with gold rim, boss and rivet ring. Blank plaque over the "
                      "door for H's crest."],
    "school_arcane": ["Hall of the Arcane (Staff) - Magister Orrin. Stone hall, teal roof; round observatory drum "
                      "with a dome, glowing rune band and a gold orbit + rune orb on top.",
                      "Glowing rune ring + spiral over the east door (7.6), azure banners, crest plaque in the "
                      "gable."],
    "school_shadows": ["Hall of Shadows (Daggers) - Nyx. Stone ground floor, dusk-violet timber upper floor, steep "
                       "night-blue roof with a square lantern cupola (violet light, squat roof).",
                       "West door 6.8 (top 12), wall lanterns, violet banners with ring + diamond. No crescent, no "
                       "dagger shapes."],
    "school_hunt": ["Hall of the Hunt (Bow) - Ilsa. Stone ground floor, plank-and-timber upper floor, moss roof, "
                    "antler trophy on the west gable.",
                    "West door 8.8, emerald banners with a target-ring emblem, archery target and barrel outside. "
                    "No bow + arrow emblem."],
}

H = 9500
sheet = Image.new("RGB", (W, H), (252, 250, 245))
d = ImageDraw.Draw(sheet)
d.text((30, 24), "Greenhaven landmarks  -  preview v2: Store · Waystone · Gates · School",
       font=ft, fill=INK)
y = para(d, 30, 92, ["Blender previews (0 credits), same kit palette and rules as v1, laid out on H's FOOTPRINTS.md: "
                     "anchors, doors, NPC spots and the parts H tags are at H's coordinates. Green figure = avatar / "
                     "NPC spot, orange disc = part H tags."], 150, fill=(70, 70, 80))
y = para(d, 30, y, ["Owner rules held: no X / diagonal timbers, single curved braces only; windows arched, round or "
                    "square with one mullion; no crosses, spires, crescents, portcullis grids, dagger or bow-and-"
                    "arrow emblems. Emblems = rings, diamonds, chevrons, spirals, shield, target, antlers. Not "
                    "uploaded - waiting for the owner's OK."], 150, fill=WARN)
y += 20


def section(title):
    global y
    d.line([30, y, W - 30, y], fill=(200, 190, 170), width=3)
    d.text((30, y + 14), title, font=fh, fill=INK)
    y += 74


# 1 store + stalls
section("1  General Store + market stalls  -  Market row")
sheet.paste(img("store-front", 1300, 929), (30, y))
sheet.paste(img("store-back", 760, 543), (1340, y))
sheet.paste(draw_plan(plans["store"], 760, 386), (1340, y + 543))
y = para(d, 40, y + 929 + 16, TXT["store"], 150) + 10
sheet.paste(img("stalls-front", 1015, 725), (30, y))
para(d, 1075, y + 20, TXT["stalls"], 68)
y += 725 + 30

# 2 waystone
section("2  Rune-obelisk Waystone  -  Plaza")
sheet.paste(img("waystone-front", 1015, 725), (30, y))
sheet.paste(img("waystone-close", 1015, 725), (1055, y))
y += 725 + 10
sheet.paste(draw_plan(plans["waystone"], 760, 386, "spawn side at top"), (30, y))
para(d, 820, y + 10, TXT["waystone"], 96)
y += 386 + 40

# 3 gates
section("3  Town gates + wall kit")
sheet.paste(img("north_gate-front", 1300, 929), (30, y))
sheet.paste(img("north_gate-back", 760, 543), (1340, y))
sheet.paste(draw_plan(plans["north_gate"], 760, 386, "outside (north) at top"), (1340, y + 543))
y = para(d, 40, y + 929 + 16, TXT["north_gate"], 150) + 10
sheet.paste(img("meadow_gate-front", 1015, 725), (30, y))
sheet.paste(draw_plan(plans["meadow_gate"], 760, 386, "outside (north) at top"), (1075, y))
para(d, 1075, y + 400, TXT["meadow_gate"], 68)
y += 725 + 30

# 4 school
section("4  School quarter  -  four weapon halls (fitted to H's boxes and door sides)")
cells = ["school_shield", "school_arcane", "school_shadows", "school_hunt"]
for row in range(2):
    y0 = y
    for col in range(2):
        n = cells[row * 2 + col]
        x = 30 + col * 1025
        sheet.paste(img(n + "-front", 1015, 725), (x, y0))
        sheet.paste(draw_plan(plans[n], 430, 290, "door street at top"), (x, y0 + 735))
        para(d, x + 445, y0 + 740, TXT[n], 40, step=31, gap=6)
    y = y0 + 735 + 300 + 20
y = para(d, 30, y, ["Terrace (raised 6-10, from H's review) is not modelled yet - optional, can be added as a separate "
                    "plinth piece under each hall. WeaponRack / trainer / crest stay H's tagged parts; the halls only "
                    "leave room and a blank plaque over the door."], 150, fill=(70, 70, 80))
y = para(d, 30, y + 10, ["After OK: split into MeshParts (walls / roof / glass / glow / gameplay parts), invisible "
                         "Collision boxes, upload, and send H the pivot + spot list - same as v1."], 150,
         fill=(70, 70, 80))
sheet = sheet.crop((0, 0, W, y + 30))
out = os.path.join(D, "landmarks2-sheet.png")
sheet.save(out)
print(out, sheet.size)
