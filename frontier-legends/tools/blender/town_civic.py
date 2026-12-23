"""Greenhaven v4 civic lots: Bank and Alchemist (preview renders for the owner; export after the OK).

    blender --background --factory-startup --python tools/blender/town_civic.py -- concepts/25-town/civic [bank alchemist]
    blender ... -- concepts/25-town/civic --export models/town/landmarks [bank alchemist]

Lots (H's hub v4 plan, hub-round-v4.json): 25 x 25, height budget 24, at the S avenue mouth, both facing the plaza.
    Bank      centre (-192.6, 335.6), front yaw 340.5
    Alchemist centre (-267.4, 335.6), front yaw 19.5
Built in the canonical local frame: front (door) on the -y side ("S"), origin = lot centre on the ground. In Studio the
model is turned so its front faces the lot's front yaw (same rule as the kit houses: Roblox yaw = 180 - front yaw).

Owner rules: no crosses / X / plus shapes, no spires, halos or crescents, no grids; timber vertical or horizontal;
runes are rings, diamonds, chevrons, spirals. The bank emblem is a gold coin (ring + diamond); the alchemist's sign is
a round-bottom flask.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_landmarks2 as TL2  # noqa: E402  (parses <out_dir>, --export and the piece names)

TL, K, L = TL2.TL, TL2.K, TL2.L
bx, cyl, face_prism, T = TL.bx, TL.cyl, TL.face_prism, TL.T
P = K.PAL
rng = K.rng
P.update({"copper": K.L.C(92, 150, 132), "potion_g": K.L.C(120, 232, 120), "potion_v": K.L.C(190, 140, 255),
          "potion_a": K.L.C(255, 186, 96), "bank_roof": K.hexc("3E5470")})
P.setdefault("brass", K.L.C(196, 156, 82))
on_side, plaque, glyph, dome, hall_coll, cyl_coll = (TL2.on_side, TL2.plaque, TL2.glyph, TL2.dome, TL2.hall_coll,
                                                     TL2.cyl_coll)


def lamp_pair(sc, rect, side, u_list, z):
    """Brass wall lanterns (hexagonal, warm glass) either side of a door, on short one-sided arms."""
    for u in u_list:
        o = [bx("larm", u - 0.12, -1.3, z + 1.0, u + 0.12, 0.0, z + 1.25, "iron"),
             cyl("lcap", (u, -1.3, z + 0.55), 0.5, 0.45, "iron", segs=6, r2=0.22),
             cyl("lbase", (u, -1.3, z - 1.05), 0.32, 0.22, "iron", segs=6, r2=0.5)]
        g = [cyl("lglass", (u, -1.3, z - 0.85), 0.4, 1.4, "potion_a", segs=6)]
        on_side(sc, rect, side, o)
        on_side(sc, rect, side, g, kind="glow")


# ====================================================================== Bank
def bank():
    """Greenhaven Bank: a solid two-storey ashlar block with a 4-column portico on a stepped podium, a low pediment
    with the gold coin emblem, an iron-banded vault door (horizontal bands only) and a slate roof with gold trim."""
    sc = TL2.new_scene((-192.6, 335.6), ("S", -12.5), (-12.5, -12.5, 12.5, 12.5))
    rect = (-10.5, -7.0, 10.5, 11.5)
    t = 1.4
    side_len = {"N": 21.0, "S": 21.0, "E": 18.5 - 2 * t, "W": 18.5 - 2 * t}
    ops = {}
    for s_ in ("N", "E", "W"):
        k = 3 if s_ == "N" else 2
        ops[s_] = [{"u": side_len[s_] * (i + 1) / (k + 1), "kind": "arch", "w": 2.4, "sill": 3.6, "spring": 6.2}
                   for i in range(k)]
    ops["S"] = [{"u": 10.5, "kind": "door", "w": 5.0, "spring": 6.0},
                {"u": 3.6, "kind": "arch", "w": 2.4, "sill": 3.6, "spring": 6.2},
                {"u": 17.4, "kind": "arch", "w": 2.4, "sill": 3.6, "spring": 6.2}]
    TL.stone_storey(sc, rect, 9.0, t, ops)
    # upper storey: stone again, smaller round-headed windows, a string course between
    ops2 = {s_: [{"u": side_len[s_] * (i + 1) / ((3 if s_ in ("N", "S") else 2) + 1), "kind": "arch", "w": 2.0,
                  "sill": 2.6, "spring": 4.6} for i in range(3 if s_ in ("N", "S") else 2)]
            for s_ in ("N", "S", "E", "W")}
    TL.stone_storey(sc, rect, 7.5, t, ops2, z0=9.0, plinth=False)   # h is above z0
    x0, y0, x1, y1 = rect
    sc.add([bx("course", x0 - 0.35, y0 - 0.35, 8.8, x1 + 0.35, y1 + 0.35, 9.35, "sand_lt", bevel=0.06),
            bx("cornice", x0 - 0.6, y0 - 0.6, 16.1, x1 + 0.6, y1 + 0.6, 16.9, "sand_lt", bevel=0.08),
            bx("goldtrim", x0 - 0.65, y0 - 0.65, 16.9, x1 + 0.65, y1 + 0.65, 17.15, "gold")])
    for cx_, cy_, sx, sy in ((x0, y0, -1, -1), (x1, y0, 1, -1), (x0, y1, -1, 1), (x1, y1, 1, 1)):
        sc.add(TL.quoins(cx_, cy_, 16.1, 0, sx, sy))
    # podium + steps across the front (the porch is the lot's front strip y -12.5..-7)
    pod = [bx("podium", -9.0, -10.6, 0, 9.0, -7.0, 1.5, "plinth", bevel=0.1)]
    for i, (yy, zz) in enumerate(((-11.4, 1.0), (-12.2, 0.5))):
        pod.append(bx("step", -6.0 + i * 0.0, yy, 0, 6.0, yy + 0.8, zz, "plinth", bevel=0.06))
    sc.add(pod)
    # portico: 4 round columns with bases and capitals, entablature, low pediment (a plain triangle)
    col = []
    for x in (-7.4, -3.0, 3.0, 7.4):
        col += [cyl("cbase", (x, -9.2, 1.5), 0.95, 0.5, "sand_lt", segs=16),
                cyl("col", (x, -9.2, 2.0), 0.72, 7.6, "sand", segs=16),
                cyl("ccap", (x, -9.2, 9.6), 0.95, 0.5, "sand_lt", segs=16)]
    col += [bx("entab", -8.7, -10.4, 10.1, 8.7, -7.0, 11.3, "sand_lt", bevel=0.08),
            bx("frieze", -8.7, -10.5, 10.45, 8.7, -10.35, 10.95, "gold")]
    col.append(face_prism("pediment", [(-9.1, 11.3), (9.1, 11.3), (0.0, 14.6)], -10.75, -7.2, "stone"))
    col.append(face_prism("pedtrim", [(-9.4, 11.2), (9.4, 11.2), (0.0, 14.95)], -10.5, -10.3, "sand_lt"))
    sc.add(col)
    # gold coin emblem in the pediment: ring + diamond, a plain disc behind
    coin = [L.annulus("coin_r", 1.05, 1.45, (0, -10.8, 12.65), K.X, K.Z, K.Y, -0.1, 0.1, segs=24, t="gold"),
            face_prism("coin_d", [(0, 11.95), (0.5, 12.65), (0, 13.35), (-0.5, 12.65)], -10.95, -10.7, "gold")]
    sc.add(coin)
    # vault door: iron-banded oak (horizontal bands only) in the door opening, brass ring pull
    door = [bx("vdoor", 8.0, -0.25, 0.35, 13.0, 0.1, 8.4, "walnut")]
    for zz in (1.4, 3.8, 6.2):
        door.append(bx("band", 8.0, -0.4, zz, 13.0, -0.2, zz + 0.45, "iron"))
    door.append(L.annulus("pull", 0.3, 0.45, (10.5, -0.5, 4.9), K.X, K.Z, K.Y, -0.06, 0.06, segs=12, t="brass"))
    on_side(sc, rect, "S", door)
    lamp_pair(sc, rect, "S", (6.0, 15.0), 6.6)
    # roof: low-pitch slate hip-look gable along x with a gold ridge; 2 chimneys at the back
    rr = (x0 - 0.2, y0 - 0.2, x1 + 0.2, y1 + 0.2)
    rise = TL.gable_roof(sc, rr, "x", math.radians(28), 17.15, P["bank_roof"], eave=1.0, over=(0.8, 0.8))
    for side in ("E", "W"):   # stone gable triangles (ashlar like the walls), a round vent in each
        _, _, Lw = TL.side_frame(rr, side)
        on_side(sc, rr, side, [face_prism("sgable", [(0.0, 0.0), (Lw, 0.0), (Lw / 2, rise - 0.15)], -1.2, 0.0,
                                          "stone")], z=17.15)
        on_side(sc, rr, side, [L.annulus("vent", 0.55, 0.85, (Lw / 2, 0.05, rise * 0.38), K.X, K.Z, K.Y, -0.1, 0.1,
                                         segs=16, t="sand_lt")], z=17.15)
    for cx_ in (-6.5, 6.5):
        sc.add([bx("chim", cx_ - 1.0, 7.2, 17.0, cx_ + 1.0, 9.2, 23.2, "stone", bevel=0.06),
                bx("chimcap", cx_ - 1.3, 6.9, 23.2, cx_ + 1.3, 9.5, 23.7, "sand_lt", bevel=0.05)])
    # coin sacks and a strongbox by the steps (dressing)
    sc.add([bx("strongbox", 7.6, -12.0, 0, 9.4, -10.9, 1.2, "walnut", bevel=0.05),
            bx("sbband", 7.55, -12.05, 0.45, 9.45, -10.85, 0.7, "iron"),
            L.blob("sack", (-8.6, -11.4, 0.55), 0.6, subdiv=2, rough=0.1, t="cloth"),
            L.blob("sack2", (-9.4, -11.0, 0.45), 0.5, subdiv=2, rough=0.1, t="cloth")])
    hall_coll(sc, rect, t, 16.5, ("S", 0.0, 5.0, 8.4))
    sc.box("Podium", -9.0, -10.6, 0, 9.0, -7.0, 1.5)
    sc.box("Step1", -6.0, -11.4, 0, 6.0, -10.6, 1.0)
    for x in (-7.4, -3.0, 3.0, 7.4):
        cyl_coll(sc, "Col%d" % int(x), x, -9.2, 0.8, 1.5, 9.6)
    sc.box("Roof", x0, y0, 16.5, x1, y1, 20.0)
    sc.spots = {"Banker (future NPC)": (0.0, 2.0, 0), "Vault counter spot": (0.0, 7.5, 0)}
    sc.plan["rects"] += [("Bank hall", rect), ("Portico", (-9.0, -10.6, 9.0, -7.0))]
    sc.plan["doors"].append(("vault door 5", (-2.5, -7.0), (2.5, -7.0)))
    return sc


# ====================================================================== Alchemist
def flask_sign(cx, cz):
    """Round hanging board with a round-bottom flask (circle + neck + lip), green glass, in the x-z plane."""
    o = [cyl("board", (cx, 0, cz), 1.6, 0.25, "walnut", segs=20, axis="Y"),
         L.annulus("brim", 1.45, 1.65, (cx, -0.05, cz), K.X, K.Z, K.Y, 0.0, 0.08, segs=20, t="brass")]
    g = [cyl("flask", (cx, -0.08, cz - 0.3), 0.75, 0.12, "potion_g", segs=18, axis="Y"),
         face_prism("neck", [(cx - 0.22, cz + 0.35), (cx + 0.22, cz + 0.35), (cx + 0.22, cz + 1.0),
                             (cx - 0.22, cz + 1.0)], -0.2, -0.05, "potion_g"),
         face_prism("lip", [(cx - 0.36, cz + 1.0), (cx + 0.36, cz + 1.0), (cx + 0.36, cz + 1.18),
                            (cx - 0.36, cz + 1.18)], -0.2, -0.05, "brass")]
    return o, g


def bottles(x0, x1, y, z, depth=0.0):
    """A row of potion bottles (glowing) on a shelf line."""
    g = []
    x = x0
    k = 0
    while x < x1:
        tg = ("potion_g", "potion_v", "potion_a")[k % 3]
        r = 0.22 + 0.08 * (k % 2)
        g.append(cyl("bottle", (x, y + depth, z), r, 0.55 + 0.15 * (k % 3), tg, segs=8))
        g.append(L.blob("cork", (x, y + depth, z + 0.7 + 0.15 * (k % 3)), 0.1, subdiv=1, rough=0.0, t="brass"))
        x += 0.75
        k += 1
    return g


def alchemist():
    """Alchemist: stone ground floor with a big shop bay of glowing potion shelves, a timber-and-plaster upper floor,
    moss roof, a round stone still-tower at the back corner with a squat copper dome and a green rune band (no spire),
    a tall chimney with a green glow lip, and a round flask sign on a one-sided bracket."""
    sc = TL2.new_scene((-267.4, 335.6), ("S", -12.5), (-12.5, -12.5, 12.5, 12.5))
    rect = (-10.0, -8.5, 8.5, 8.5)
    t = 1.4
    side_len = {"N": 18.5, "S": 18.5, "E": 17.0 - 2 * t, "W": 17.0 - 2 * t}
    z_t = 8.0
    # S side u runs from x1 towards x0: door at x 3.6 (u 4.9), wide arched shop window at x -4.4 (u 12.9)
    ops = {"S": [{"u": 4.9, "kind": "door", "w": 4.2, "spring": 5.4},
                 {"u": 12.9, "kind": "arch", "w": 5.6, "sill": 1.5, "spring": 4.6}],
           "E": [{"u": side_len["E"] / 2, "kind": "arch", "w": 2.4, "sill": 3.2, "spring": 5.6}],
           "W": [{"u": side_len["W"] / 2, "kind": "arch", "w": 2.4, "sill": 3.2, "spring": 5.6}],
           "N": [{"u": 5.0, "kind": "arch", "w": 2.4, "sill": 3.2, "spring": 5.6}]}
    TL.stone_storey(sc, rect, z_t, t, ops)
    wins = {"S": [4.6, 9.25, 13.9], "N": [4.6, 13.9], "E": [9.25], "W": [9.25]}
    TL.timber_storey(sc, rect, 7.0, 1.0, wins, z0=z_t, plaster_tag="plaster", wsill=1.5)
    plate = z_t + 7.0
    # jettied shop bay: potion shelves behind the big window, glowing bottles
    x0, y0, x1, y1 = rect
    # potion display in front of the (opaque) shop window: two oak sill shelves with glowing bottles, herbs below
    shop = [bx("sill_out", -7.6, y0 - 1.0, 1.2, -1.2, y0 + 0.1, 1.5, "oak", bevel=0.04),
            bx("shelf_out", -7.2, y0 - 0.8, 3.0, -1.6, y0 + 0.1, 3.25, "oak", bevel=0.04)]
    for x in (-7.2, -1.85):
        shop.append(bx("shelf_leg", x, y0 - 0.8, 1.5, x + 0.25, y0 - 0.55, 3.0, "oak"))
    sc.add(shop)
    sc.add(bottles(-6.8, -1.8, y0 - 0.4, 1.5) + bottles(-6.6, -2.0, y0 - 0.35, 3.25), kind="glow")
    sc.add([cyl("pot", (x_, y0 - 1.6, 0.0), 0.5, 0.7, "pot", segs=10, r2=0.38) for x_ in (-7.0, -1.8)] +
           [L.blob("herb", (x_, y0 - 1.6, 1.05), 0.55, subdiv=1, rough=0.25, t="leaf") for x_ in (-7.0, -1.8)])
    # oak door leaf with horizontal iron bands, ring pull
    dr = [face_prism("door", K.arch_poly(4.2, 0.35, 5.4, n=12, cx=3.6), y0 + 0.55, y0 + 0.85, "walnut")]
    for zz in (1.5, 4.0):
        dr.append(bx("dband", 1.6, y0 + 0.45, zz, 5.6, y0 + 0.56, zz + 0.35, "iron"))
    dr.append(L.annulus("dpull", 0.22, 0.34, (2.6, y0 + 0.42, 3.2), K.X, K.Z, K.Y, -0.05, 0.05, segs=10, t="brass"))
    sc.add(dr)
    # roof: gable along x (gables E/W), moss
    rise = TL.gable_roof(sc, rect, "x", math.radians(38), plate, P["moss"], eave=1.4, over=(1.4, 1.4))
    TL.add_gable(sc, rect, "E", rise, plate, win_r=0.9, studs=True)
    TL.add_gable(sc, rect, "W", rise, plate, win_r=0.9, studs=True)
    # still-tower at the NE back corner: round stone drum, rune band, squat copper dome with a low knob
    c = (7.5, 8.0)   # dome base 22 clears the roof (roof at the dome's inner edge ~21)
    TH = 19.6
    sc.add([cyl("tower", (c[0], c[1], 0), 4.2, TH, "stone", segs=24),
            cyl("tbase", (c[0], c[1], 0), 4.6, 1.2, "plinth", segs=24),
            cyl("tcor", (c[0], c[1], TH), 4.75, 0.7, "sand_lt", segs=24),
            cyl("tcourse", (c[0], c[1], 9.4), 4.35, 0.35, "plinth", segs=24)])
    sc.add([cyl("tband", (c[0], c[1], 16.8), 4.3, 0.6, "potion_g", segs=24)], kind="glow")
    tw = []
    for k in range(3):
        a = math.radians(-60 + k * 60)
        g = [face_prism("tw", K.arch_poly(1.3, 11.6, 13.6, n=8), 4.05, 4.35, "glass")]
        tw += T(g, math.degrees(a), (c[0], c[1], 0))
    sc.add(tw, kind="glass")
    sc.add([dome((c[0], c[1]), 4.7, TH + 0.7, t="roof", hz=0.5)], roof=P["copper"])
    sc.add([L.blob("knob", (c[0], c[1], TH + 0.7 + 2.35), 0.4, subdiv=2, rough=0.0, t="brass")])
    # chimney (W gable side) with a green glowing lip: the cauldron below
    sc.add([bx("chim", x0 - 1.0, -2.0, 0, x0 + 1.0, 0.6, 22.4, "stone", bevel=0.06),
            bx("chimcap", x0 - 1.3, -2.3, 22.4, x0 + 1.3, 0.9, 22.9, "sand_lt", bevel=0.05)])
    sc.add([bx("chimglow", x0 - 0.75, -1.75, 22.9, x0 + 0.75, 0.35, 23.05, "potion_g")], kind="glow")
    # flask sign on a one-sided bracket at the door corner (u 18.0 -> x = 8.0)
    o, g = flask_sign(0.0, 0.0)
    brk = [bx("barm", -0.12, -2.7, 9.2, 0.12, 0.0, 9.45, "iron"),
           bx("bhang", -0.05, -2.0, 8.4, 0.05, -1.9, 9.2, "iron")]
    T(o + g, 0, (0, -1.95, 6.7))
    sc.add(T(brk + o, 0, (x1 - 0.6, y0, 0)))
    sc.add(T(g, 0, (x1 - 0.6, y0, 0)), kind="glow")
    # dressing: crates of bottles and a small cauldron by the door
    sc.add([bx("crate", -9.6, -11.6, 0, -7.8, -9.8, 1.4, "plank", bevel=0.04),
            cyl("cauldron", (-5.8, -10.8, 0.2), 0.95, 1.1, "iron", segs=14, r2=0.75)])
    sc.add([cyl("brew", (-5.8, -10.8, 1.12), 0.7, 0.08, "potion_g", segs=14)] + bottles(-9.3, -8.0, -10.7, 1.4),
           kind="glow")
    hall_coll(sc, rect, t, plate, ("S", 3.6, 4.2, 7.5))
    cyl_coll(sc, "Tower", c[0], c[1], 4.6, 0.0, TH + 0.7)
    sc.box("Chimney", x0 - 1.0, -2.0, 0, x0 + 1.0, 0.6, 22.9)
    sc.box("Roof", x0, y0, plate, x1, y1, plate + rise * 0.8)
    sc.spots = {"Alchemist (future NPC)": (0.0, 2.0, 0), "Brewing bench spot": (-4.0, 6.5, 0)}
    sc.plan["rects"] += [("Alchemist shop", rect), ("Still tower", (c[0] - 4.6, c[1] - 4.6, c[0] + 4.6, c[1] + 4.6))]
    sc.plan["doors"].append(("door 4.2", (1.5, y0), (5.7, y0)))
    return sc


BUILD = {"bank": bank, "alchemist": alchemist}
TL.MODEL_NAME.update({"bank": "Bank", "alchemist": "Alchemist"})
VIEWS = {
    "bank": [("front", (8, -52, 9), (0, 0, 10)), ("three-quarter", (-38, -40, 18), (0, 0, 10)),
             ("back", (34, 42, 16), (0, 0, 10))],
    "alchemist": [("front", (-6, -48, 9), (0, 0, 10)), ("three-quarter", (38, -40, 18), (0, 0, 11)),
                  ("back", (-34, 42, 16), (0, 0, 11))],
}


def main():
    import bpy
    which = TL2.WHICH or list(BUILD)
    if TL2.EXPORT:
        os.makedirs(TL2.EXPORT, exist_ok=True)
        for name in which:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            L.reset(41)
            rng.seed(41)
            sc = BUILD[name]()
            TL.export_building(name, sc, TL.finish(sc), TL2.EXPORT)
        return
    for name in which:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(41)
        rng.seed(41)
        sc = BUILD[name]()
        painted = TL.finish(sc)
        tris = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in painted)
        cam = TL.stage(sc, painted)
        for vname, loc, look in VIEWS[name]:
            TL.shoot(cam, loc, look, os.path.join(TL2.OUT, "%s-%s.png" % (name, vname)))
        zmax = max((ob.matrix_world @ v.co).z for ob, _, _ in painted for v in ob.data.vertices)
        print("DONE", name, "objects", len(painted), "tris", tris, "zmax %.2f" % zmax)


if __name__ == "__main__":
    main()
