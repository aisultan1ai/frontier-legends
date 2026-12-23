import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

D = sys.argv[1]
plans = json.load(open(os.path.join(D, "plans.json")))
F = "/System/Library/Fonts/Supplemental/"
ft = ImageFont.truetype(F + "Arial Bold.ttf", 46)
fh = ImageFont.truetype(F + "Arial Bold.ttf", 34)
fs = ImageFont.truetype(F + "Arial.ttf", 25)
fp = ImageFont.truetype(F + "Arial.ttf", 19)
fpb = ImageFont.truetype(F + "Arial Bold.ttf", 20)

W = 2100
FW, FH = 1300, 929          # front render
SW, SH = 760, 543           # back render
PW, PH = 760, 386           # plan

INFO = {
    "forge": ("1  Forge (Borin)  -  Craft row",
              ["Tall open-front smithy hall (stone walls W/S/E, slate gable, gold anvil emblem on the front gable).",
               "Hero chimney 36 high outside the west wall, ember-lit mouth; hearth inside with glowing coals + hood.",
               "Low anvil canopy (terracotta lean-to) toward the street over the anvil and Borin; quench trough,",
               "coal bin, grindstone, weapon rack (vertical spears/axes on rails), hanging anvil sign at the corner.",
               "East store wing: low stone, slate lean-to, arched door + window with awning.  ~13k tris."]),
    "guild": ("2  Adventurers' Guild hall  -  Guild Quarter",
              ["3 levels: stone hall 16 (clear height inside > 12), timber upper floor 10, attic gable with big round",
               "window. Grand round-arched entrance 12 wide on the east wall facing the forecourt (H's door z 224..236).",
               "Balcony over the door on curved brackets, sun-ring emblem keystone, two emerald guild banners",
               "(ring + diamond + chevrons, no crosses). NW stone tower 50 with open timber lookout, squat slate",
               "roof and pennant - the guild's silhouette from the plaza.  ~45k tris (balusters can be baked)."]),
    "tavern": ("3  Tavern (Tom)  -  Tavern Quarter",
               ["Stone ground floor 13 + jettied timber upper floor, terracotta roof with a front cross-gable over",
                "the door. Door 9 wide (H: 7, wider welcome), arched warm windows, window boxes, two chimneys.",
                "Wide covered porch on posts with single knee braces, plank railing open at the door, keg tables",
                "with stools, wall lamps. Hero sign: big hanging tankard (staves, iron hoops, foam) on an iron",
                "scroll bracket above the porch roof.  ~30k tris."]),
}


def draw_plan(p, w, h):
    im = Image.new("RGB", (w, h), (246, 243, 236))
    d = ImageDraw.Draw(im)
    ex0, ey0, ex1, ey1 = p["envelope"]
    side, edge = p["street"]
    # world frame: north (street side for forge/tavern) up. local +y = north = Roblox -Z.
    pad = 34
    if side == "N":
        bx0, by0, bx1, by1 = ex0 - 2, ey0 - 2, ex1 + 2, edge + 8
    else:  # east-facing (guild): rotate so the street (east) is at the top too
        bx0, by0, bx1, by1 = ex0 - 2, ey0 - 2, edge + 8, ey1 + 2
    rot = side == "E"
    if rot:  # map local (x, y) -> drawing (u, v) = (-y, x): east goes up
        bx0, by0, bx1, by1 = -by1, bx0, -by0, bx1
    s = min((w - 2 * pad) / (bx1 - bx0), (h - 2 * pad - 20) / (by1 - by0))
    ox = (w - s * (bx1 - bx0)) / 2

    def P(x, y):
        if rot:
            x, y = -y, x
        return (ox + (x - bx0) * s, pad + 10 + (by1 - y) * s)

    def R(r, **kw):
        a, b = P(r[0], r[1]), P(r[2], r[3])
        d.rectangle([min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])], **kw)

    if side == "N":
        R((bx0, edge, bx1, by1), fill=(214, 208, 196))
    else:
        R((edge, -1000, edge + 8, 1000), fill=(214, 208, 196))
    R(p["envelope"], outline=(150, 120, 60), width=2)
    for i, (name, r) in enumerate(p["rects"]):
        R(r, fill=(200, 188, 166) if i == 0 else (222, 214, 196), outline=(90, 80, 70), width=2)
    for name, a, b in p["doors"]:
        d.line([P(*a), P(*b)], fill=(40, 140, 220), width=7)
    for name, x, y in p["tags"]:
        q = P(x, y)
        if not (0 <= q[0] <= w and 0 <= q[1] <= h):
            continue
        d.ellipse([q[0] - 8, q[1] - 8, q[0] + 8, q[1] + 8], fill=(240, 150, 40))
        d.text((q[0] + 11, q[1] - 10), name, font=fp, fill=(150, 80, 10))
    for name, x, y in p["npcs"]:
        q = P(x, y)
        d.ellipse([q[0] - 9, q[1] - 9, q[0] + 9, q[1] + 9], fill=(46, 120, 70))
        d.text((q[0] + 12, q[1] + 2), name, font=fpb, fill=(30, 90, 50))
    d.text((10, 6), "Plan (street at top; blue = doors; envelope = H's footprint)", font=fp, fill=(60, 60, 70))
    ax, az = p["anchor"]
    d.text((10, h - 26), "world anchor X %d, Z %d  ·  1 grid = 1 stud" % (ax, az), font=fp, fill=(110, 110, 120))
    return im


rows = ["forge", "guild", "tavern"]
ROW_H = 70 + FH + 230
TREE = os.path.join(D, "..", "kit", "previews", "TreeTownCloud-vs-TreeTown.png")
H = 260 + ROW_H * len(rows) + 150 + 80 + 743 + 120
sheet = Image.new("RGB", (W, H), (252, 250, 245))
d = ImageDraw.Draw(sheet)
d.text((30, 24), "Greenhaven landmarks  -  preview v1: Forge · Adventurers' Guild · Tavern  (Blender, 0 credits)",
       font=ft, fill=(40, 40, 52))
d.text((30, 92), "Built from the house-kit style (same palette, stone/timber rules) plus unique hero pieces. Laid out on "
       "H's FOOTPRINTS.md: envelopes, doors, NPC spots", font=fs, fill=(70, 70, 80))
d.text((30, 126), "and tagged parts are at H's coordinates. Green figure = avatar (NPC spot), orange disc = tagged part "
       "(Anvil / registrar desk).", font=fs, fill=(70, 70, 80))
d.text((30, 170), "Owner rules held: no X / diagonal timbers, single curved braces only; windows arched, round or "
       "square with one mullion; no crosses, spires", font=fs, fill=(120, 50, 40))
d.text((30, 204), "or religious symbols (emblems = anvil, ring + diamond, chevrons, dot ring). Not uploaded - waiting "
       "for the owner's OK.", font=fs, fill=(120, 50, 40))
y = 260
for n in rows:
    title, lines = INFO[n]
    d.text((30, y + 10), title, font=fh, fill=(40, 40, 52))
    y += 70
    sheet.paste(Image.open(os.path.join(D, n + "-front.png")).resize((FW, FH)), (30, y))
    sheet.paste(Image.open(os.path.join(D, n + "-back.png")).resize((SW, SH)), (30 + FW + 10, y))
    sheet.paste(draw_plan(plans[n], PW, PH), (30 + FW + 10, y + SH))
    ty = y + FH + 18
    for ln in lines:
        d.text((40, ty), ln, font=fs, fill=(55, 55, 65))
        ty += 38
    y += FH + 230
d.text((30, y + 10), "4  TreeTownCloud  -  kit add-on (same upload batch)", font=fh, fill=(40, 40, 52))
y += 70
sheet.paste(Image.open(TREE).resize((1300, 743)), (30, y))
tl = ["Left: new 'cloud canopy' variant - 9 soft round leaf clumps (crown dome, ring of six, two top puffs),",
      "smooth normals and colour blended per vertex (sun-lit top, cool underside). 1630 tris, ~15 tall, 13 across.",
      "Right: TreeTown as uploaded in pass 1 - the export flattened its shading, so it reads faceted in Studio.",
      "Export fixed: canopies now keep smooth normals. Trunk = collider, Canopy = no collision, as before."]
ty = y + 20
for ln in tl:
    import textwrap
    for part in textwrap.wrap(ln, 52):
        d.text((1350, ty), part, font=fs, fill=(55, 55, 65)); ty += 34
    ty += 12
y += 743 + 40
d.text((30, y + 10), "Next after OK: split each landmark into MeshParts (walls / roof / glass / glow / props), export GLBs, "
       "upload, and hand H the pivot + gameplay spot list.", font=fs, fill=(70, 70, 80))
d.text((30, y + 48), "Then: General Store + market stalls, rune-obelisk Waystone, town gates, School quarter.",
       font=fs, fill=(70, 70, 80))
out = os.path.join(D, "landmarks-sheet.png")
sheet.save(out)
print(out, sheet.size)
