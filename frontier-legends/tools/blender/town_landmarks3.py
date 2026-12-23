"""Greenhaven landmarks, batch 3: GuildHouse (one model for GuildHouse_1..3) and PetStable.

    blender --background --factory-startup --python tools/blender/town_landmarks3.py -- concepts/25-town/landmarks3
    blender --background --factory-startup --python tools/blender/town_landmarks3.py -- concepts/25-town/landmarks3 --export models/town/landmarks

From H's concepts/25-town/landmarks3/FOOTPRINTS.md (v62). Blender local x = X - X0, y = -(Z - Z0), z up; pivot = the
anchor on the ground (y 2 in game).

GuildHouse: claimable player-guild hall. Light-stone ground storey on a podium (floor top 1.0 -> y 3), arched loggia
front (door 6.6 wide + two side arches), timber upper storey, slate gable roof with the gable to the street, a
recolourable CrestCloth over the door, a BannerCloth on a pole, a hanging SignBoard and a ClaimPlaque beside the door.
Inside: long table, benches, ring lamp. Front = Roblox +Z (Blender -y): GH1 / GH3 yaw 0, GH2 yaw 180 (variant B: GH2 moves to (-347, 208)).
Footprint x -10..10, y -12.4..11.8 (Roblox z -11.8..12.4 incl. steps, pole and sign); height 23.7.

PetStable: timber barn on a stone footing, three stall bays with half-doors (vertical planks, horizontal straps)
facing the paddock (+X), terracotta gable roof with the gables N / S, hay loft door + hoist beam in the street (north)
gable, sign bracket, trough and hay cart in front. Footprint x -11.2..12 (world -356.2..-333), y -10.2..10.2;
height 16.6.

Owner rules: timber only vertical posts / horizontal rails; no X braces; windows arched, round or square with one
mullion; no crosses, spires or religious symbols.
"""

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_landmarks2 as TL2  # noqa: E402  (parses the same <out_dir> argument)
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

TL, K, L = TL2.TL, TL2.K, TL2.L
bx, cyl, face_prism, side_prism, T, curved = TL.bx, TL.cyl, TL.face_prism, TL.side_prism, TL.T, TL.curved
P = K.PAL
rng = K.rng
P.update({"hay": K.L.C(214, 184, 104), "hay_dk": K.L.C(180, 150, 80), "bronze": K.L.C(176, 128, 72)})

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = None
if "--export" in args:
    i = args.index("--export")
    EXPORT = os.path.abspath(args[i + 1])
    args = args[:i] + args[i + 2:]
OUT = os.path.abspath(args[0] if args else "concepts/25-town/landmarks3")
os.makedirs(OUT, exist_ok=True)


# ====================================================================== GuildHouse
def guildhouse():
    sc = TL2.new_scene((-325, 186), ("S", -12.4), (-10, -12.4, 10, 11.8))
    rect = (-9.7, -10.5, 9.7, 11.5)
    Z0, GH, t = 1.0, 10.0, 1.2
    PLATE = Z0 + GH + 5.0
    pitch = math.radians(35)
    # podium + two steps (floor top 1.0)
    sc.add([bx("podium", -10.0, -10.8, 0, 10.0, 11.8, Z0, "plinth", bevel=0.1),
            bx("step1", -4.2, -12.0, 0, 4.2, -10.8, 0.5, "plinth", bevel=0.06),
            bx("step2", -4.2, -11.4, 0, 4.2, -10.8, Z0, "sand_lt", bevel=0.06)])
    # light-stone ground storey: loggia front (door + two side arches), arched side windows, round back window
    TL.stone_storey(sc, rect, GH, t, {
        "S": [{"u": 9.7, "kind": "door", "w": 6.6, "spring": 5.6},
              {"u": 2.3, "kind": "arch", "w": 3.0, "sill": 1.4, "spring": 6.0},
              {"u": 17.1, "kind": "arch", "w": 3.0, "sill": 1.4, "spring": 6.0}],
        "E": [{"u": u, "kind": "arch", "w": 2.6, "sill": 3.0, "spring": 6.6} for u in (6.4, 13.2)],
        "W": [{"u": u, "kind": "arch", "w": 2.6, "sill": 3.0, "spring": 6.6} for u in (6.4, 13.2)],
        "N": [{"u": 9.7, "kind": "round", "w": 2.4, "cz": 6.6}]}, z0=Z0)
    # timber upper storey (posts + rails only), windows with one mullion, centre kept clear for the crest cloth
    TL.timber_storey(sc, rect, 5.0, 0.8, {"S": [3.3, 16.1], "N": [5.0, 14.4], "E": [11.0], "W": [11.0]},
                     z0=Z0 + GH, ww=2.4)
    rise = TL.gable_roof(sc, rect, "y", pitch, PLATE, P["slate"], eave=1.2, over=(0.8, 0.8))
    TL.add_gable(sc, rect, "S", rise, PLATE, win_r=0.9, studs=False)
    TL.add_gable(sc, rect, "N", rise, PLATE, win_r=0.9, studs=False)
    # interior: plank floor, ceiling, long table with benches, ring lamp (no shadows)
    sc.add([bx("floor", -8.5, -9.3, Z0 - 0.02, 8.5, 10.3, Z0 + 0.04, "plank"),
            bx("ceil", -8.5, -9.3, Z0 + GH - 0.5, 8.5, 10.3, Z0 + GH - 0.1, "plank")])
    fur = [bx("table", -1.5, -3.2, Z0 + 2.5, 1.5, 6.2, Z0 + 2.8, "oak", bevel=0.06)]
    for x in (-1.1, 1.1):
        for y in (-2.6, 5.6):
            fur.append(bx("tleg", x - 0.18, y - 0.18, Z0, x + 0.18, y + 0.18, Z0 + 2.5, "walnut"))
    for sx in (-1, 1):
        fur.append(bx("bench", sx * 2.4 - 0.45, -2.8, Z0 + 1.45, sx * 2.4 + 0.45, 5.8, Z0 + 1.7, "oak", bevel=0.05))
        for y in (-2.3, 5.3):
            fur.append(bx("bleg", sx * 2.4 - 0.12, y - 0.12, Z0, sx * 2.4 + 0.12, y + 0.12, Z0 + 1.45, "walnut"))
    lz = Z0 + GH - 2.6
    fur += [L.annulus("lring", 1.5, 1.75, (0, 1.5, lz), K.X, K.Y, K.Z, 0.0, 0.18, segs=16, t="iron"),
            bx("lchain", -0.05, 1.45, lz, 0.05, 1.55, Z0 + GH - 0.5, "iron")]
    sc.add(fur)
    sc.add([L.blob("candle", (1.62 * math.cos(a), 1.5 + 1.62 * math.sin(a), lz + 0.35), 0.18, subdiv=1, rough=0.02,
                   t="glow") for a in [k * math.pi / 3 for k in range(6)]], kind="glow")
    # CrestCloth: plain recolourable cloth on an iron rod over the door (upper storey face)
    sc.add([bx("crod", -2.3, -10.95, PLATE - 0.75, 2.3, -10.7, PLATE - 0.5, "iron")])
    sc.add([face_prism("crest", [(-1.9, PLATE - 0.6), (1.9, PLATE - 0.6), (1.9, Z0 + GH + 0.6), (0, Z0 + GH - 0.3),
                                 (-1.9, Z0 + GH + 0.6)], -10.85, -10.7, "cloth")], part="CrestCloth")
    # ClaimPlaque: bronze plate on the left pier of the door, eye height
    sc.add([bx("claimframe", -5.45, -10.72, Z0 + 3.2, -3.75, -10.5, Z0 + 4.6, "sand_lt", bevel=0.05)])
    sc.add([bx("claim", -5.3, -10.82, Z0 + 3.35, -3.9, -10.7, Z0 + 4.45, "bronze")], part="ClaimPlaque")
    # hanging sign on an iron bracket from the upper storey, board across the lane (faces +-x)
    sz = Z0 + GH + 1.4
    sc.add([bx("sarm", -8.1, -12.5, sz + 0.25, -7.9, -10.5, sz + 0.45, "iron"),
            side_prism("sbr", curved((-10.5, sz - 1.4), (-12.3, sz + 0.25), (-10.5, sz + 0.25), 0.16), -8.08, -7.92,
                       "iron")])
    for yy in (-11.3, -12.2):
        sc.add([bx("schain", -8.05, yy - 0.04, sz - 0.6, -7.95, yy + 0.04, sz + 0.25, "iron")])
    sc.add([bx("sign", -8.15, -12.45, sz - 2.4, -7.85, -11.05, sz - 0.6, "walnut", bevel=0.06)], part="SignBoard")
    # banner pole at the front-right corner with a recolourable banner on a single side arm
    px, py, ph = 8.9, -12.4, 22.0
    sc.add([cyl("pole", (px, py, 0), 0.22, ph, "walnut", segs=8),
            cyl("pfoot", (px, py, 0), 0.55, 0.8, "plinth", segs=8),
            L.blob("finial", (px, py, ph + 0.3), 0.42, subdiv=1, rough=0.02, t="gold"),
            bx("parm", px - 2.9, py - 0.1, ph - 0.8, px, py + 0.1, ph - 0.55, "iron")])
    sc.add([face_prism("bcloth", [(px - 2.7, ph - 0.8), (px - 0.4, ph - 0.8), (px - 0.4, ph - 5.4), (px - 1.55, ph - 6.2),
                                  (px - 2.7, ph - 5.4)], py - 0.08, py + 0.08, "cloth")], part="BannerCloth")
    # collision: podium + steps, walls with the door open, ceiling, roof slabs, table, pole
    sc.box("Podium", -10.0, -10.8, 0, 10.0, 11.8, Z0)
    sc.box("Step1", -4.2, -12.0, 0, 4.2, -11.4, 0.5)
    sc.box("Step2", -4.2, -11.4, 0, 4.2, -10.8, Z0)
    TL2.hall_coll(sc, rect, t, PLATE, door=("S", 0.0, 6.6, Z0 + 5.6 + 3.3))
    sc.box("Ceiling", -8.5, -9.3, Z0 + GH - 0.5, 8.5, 10.3, Z0 + GH - 0.1)
    sc.roof_slabs("Roof", rect, "y", pitch, PLATE, 1.2, (0.8, 0.8))
    sc.box("Table", -1.5, -3.2, Z0, 1.5, 6.2, Z0 + 2.8)
    TL2.cyl_coll(sc, "Pole", px, py, 0.3, 0, ph)
    sc.markers += [("npc", "player", 0, -14.5), ("npc", "member", -3.6, 2.0)]
    sc.spots = {"Doorway centre (6.6 wide, 8.9 clear above the floor)": (0, -10.5, Z0),
                "Table centre (floor y 3)": (0, 1.5, Z0), "ClaimPlaque": (-4.6, -10.82, Z0 + 3.9),
                "SignBoard (faces +-X)": (-8.0, -11.75, sz - 1.5), "CrestCloth": (0, -10.85, PLATE - 3.0),
                "BannerCloth": (px - 1.55, py, ph - 3.4)}
    sc.plan["rects"] += [("GuildHouse", rect), ("Podium", (-10, -10.8, 10, 11.8))]
    sc.plan["doors"].append(("door 6.6", (-3.3, -10.5), (3.3, -10.5)))
    return sc


# ====================================================================== PetStable
def hay_bale(x, y, z, rot=0.0, s=1.0):
    o = [bx("bale", -0.9 * s, -0.55 * s, 0, 0.9 * s, 0.55 * s, 0.9 * s, "hay", bevel=0.12)]
    for dx in (-0.45, 0.45):
        o.append(bx("twine", dx * s - 0.05, -0.58 * s, -0.01, dx * s + 0.05, 0.58 * s, 0.92 * s, "hay_dk"))
    return T(o, rot, (x, y, z))


def petstable():
    sc = TL2.new_scene((-345, 346), ("N", 10.2), (-11.2, -10.2, 12.0, 10.2))
    rect = (-11.0, -10.0, 7.0, 10.0)
    x0, y0, x1, y1 = rect
    FOOT, PLATE = 1.2, 8.6
    pitch = math.radians(38)
    sc.add([bx("footing", x0 - 0.2, y0 - 0.2, 0, x1 + 0.2, y1 + 0.2, FOOT, "plinth", bevel=0.1)])
    # plank walls (vertical boards) on W, N, S; frame posts and rails (vertical / horizontal only)
    sc.add([bx("wW", x0, y0, FOOT, x0 + 0.6, y1, PLATE, "plankv"),
            bx("wN", x0, y1 - 0.6, FOOT, x1, y1, PLATE, "plank"),
            bx("wS", x0, y0, FOOT, x1, y0 + 0.6, PLATE, "plank")])
    fr = []
    for cx, cy in ((x0, y0), (x0, y1), (x1, y0), (x1, y1)):
        fr.append(bx("cpost", cx - 0.35, cy - 0.35, FOOT, cx + 0.35, cy + 0.35, PLATE, "beam", bevel=0.06))
    for y in (-3.33, 3.33):
        fr.append(bx("post", x1 - 0.35, y - 0.3, FOOT, x1 + 0.35, y + 0.3, PLATE, "beam", bevel=0.06))
    for (a0, b0, a1, b1) in ((x0 - 0.1, y0 - 0.1, x1 + 0.1, y0 + 0.1), (x0 - 0.1, y1 - 0.1, x1 + 0.1, y1 + 0.1),
                             (x0 - 0.1, y0, x0 + 0.1, y1)):
        for z in (FOOT, 5.0, PLATE - 0.4):
            fr.append(bx("rail", a0, b0, z, a1, b1, z + 0.4, "beam"))
    fr.append(bx("header", x1 - 0.4, y0, 6.9, x1 + 0.4, y1, PLATE, "beam", bevel=0.06))
    sc.add(fr)
    # three stall bays facing +x: dark interior, half-doors of vertical planks with horizontal iron straps
    bays = [(-10.0, -3.33), (-3.33, 3.33), (3.33, 10.0)]
    for b0, b1 in bays:
        sc.add([bx("stallback", x1 - 1.4, b0 + 0.3, FOOT, x1 - 1.0, b1 - 0.3, 6.9, "precess"),
                bx("stallside", x1 - 1.4, b0 + 0.3, FOOT, x1 - 0.35, b0 + 0.45, 6.9, "plankv"),
                bx("stallside2", x1 - 1.4, b1 - 0.45, FOOT, x1 - 0.35, b1 - 0.3, 6.9, "plankv"),
                bx("halfdoor", x1 - 0.3, b0 + 0.35, FOOT, x1 - 0.05, b1 - 0.35, 4.6, "plankv")])
        for z in (2.0, 3.8):
            sc.add([bx("strap", x1 - 0.05, b0 + 0.5, z, x1 + 0.05, b1 - 0.5, z + 0.3, "iron")])
        sc.add(hay_bale(x1 - 2.0, (b0 + b1) / 2, FOOT, 90, 0.8))
    rise = TL.gable_roof(sc, rect, "y", pitch, PLATE, P["terra"], eave=1.1, over=(0.9, 0.9))
    # plank gables; hay loft door (open leaf) + hoist beam with a pulley in the north (street) gable
    for side, yy, d0, d1 in (("N", y1, -0.6, 0.0), ("S", y0, 0.0, 0.6)):
        span = (x1 - x0) / 2
        cxg = (x0 + x1) / 2
        tri = [(cxg - span, PLATE), (cxg + span, PLATE), (cxg, PLATE + rise - 0.25)]
        sc.add([L.prism("gable", tri, (0, yy, 0), K.X, K.Z, K.Y, d0, d1, t="plank")])
    cxg = (x0 + x1) / 2
    sc.add([bx("loft", cxg - 1.6, y1 - 0.1, PLATE + 0.6, cxg + 1.6, y1 + 0.08, PLATE + 3.9, "precess"),
            bx("loftframe", cxg - 1.8, y1, PLATE + 0.4, cxg + 1.8, y1 + 0.15, PLATE + 0.6, "beam"),
            bx("loftleaf", cxg + 1.6, y1 + 0.05, PLATE + 0.6, cxg + 1.8, y1 + 3.1, PLATE + 3.9, "plankv"),
            bx("hoist", cxg - 0.25, y1 - 0.5, PLATE + 5.0, cxg + 0.25, y1 + 2.6, PLATE + 5.5, "beam"),
            cyl("pulley", (cxg - 0.12, y1 + 2.2, PLATE + 4.7), 0.35, 0.24, "iron", segs=10, axis="X"),
            bx("rope", cxg - 0.04, y1 + 2.5, PLATE + 2.4, cxg + 0.04, y1 + 2.58, PLATE + 4.7, "hay_dk")])
    sc.add(hay_bale(cxg - 0.6, y1 - 0.6, PLATE + 0.6, 0, 0.9) + hay_bale(cxg + 0.5, y1 - 0.7, PLATE + 1.4, 10, 0.8))
    # sign bracket on the north wall near the paddock corner, board across the street (faces +-x)
    sz = PLATE - 0.6
    sc.add([bx("sarm", 4.9, y1, sz, 5.1, y1 + 2.4, sz + 0.2, "iron"),
            side_prism("sbr", curved((y1, sz - 1.3), (y1 + 2.0, sz + 0.2), (y1, sz + 0.2), 0.16), 4.92, 5.08, "iron")])
    for yy in (y1 + 0.8, y1 + 2.1):
        sc.add([bx("schain", 4.95, yy - 0.04, sz - 0.6, 5.05, yy + 0.04, sz, "iron")])
    sc.add([bx("sign", 4.85, y1 + 0.45, sz - 2.3, 5.15, y1 + 2.45, sz - 0.6, "walnut", bevel=0.06)], part="SignBoard")
    # water trough in front of the north bay, hay cart parked in front of the south bay
    sc.add([bx("trough", 7.7, 4.6, 0, 9.3, 8.8, 1.3, "oak", bevel=0.06),
            bx("water", 7.9, 4.8, 1.0, 9.1, 8.6, 1.2, "water")])
    cart = K.piece_cart()["Cart"]
    T(cart, 0, (0, 0, 0))
    for o in cart:
        L.transform(o, Matrix.Translation((9.7, -6.4, 0)) @ Matrix.Scale(0.85, 4))
    sc.add(cart)
    sc.add(hay_bale(9.7, -6.6, 2.05, 90, 0.75) + hay_bale(9.7, -7.9, 2.05, 90, 0.7))
    # collision: body (stalls are set dressing, not walk-in), roof slabs, trough, cart
    sc.box("Body", x0 - 0.2, y0 - 0.2, 0, x1 + 0.35, y1 + 0.2, PLATE)
    sc.roof_slabs("Roof", rect, "y", pitch, PLATE, 1.1, (0.9, 0.9))
    sc.box("Trough", 7.7, 4.6, 0, 9.3, 8.8, 1.3)
    sc.box("Cart", 8.0, -9.0, 0, 11.6, -2.6, 2.8)
    sc.markers += [("npc", "player", 11.0, 0.0), ("npc", "street", 2.0, 15.0)]
    sc.spots = {"Stall bay A (south) door": (x1, -6.67, 0), "Stall bay B door": (x1, 0, 0),
                "Stall bay C (north) door": (x1, 6.67, 0), "Front yard (4.6 wide to the paddock fence)": (12.0, 0, 0),
                "SignBoard (faces +-X)": (5.0, y1 + 1.45, sz - 1.45)}
    sc.plan["rects"] += [("PetStable", rect)]
    return sc


BUILD = {"guildhouse": guildhouse, "petstable": petstable}
VIEWS = {
    "guildhouse": [("front", (20, -36, 13), (0, 0, 10)), ("inside", (2.2, -17, 4.2), (0, 3, 3.2)),
                   ("back", (-26, 32, 20), (0, 0, 11))],
    "petstable": [("front", (32, -20, 11), (0, 0, 7)), ("street", (16, 34, 12), (-2, 0, 8)),
                  ("back", (-30, -26, 18), (0, 0, 7))],
}


def tris_of(painted):
    return sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _, _ in painted)


def main():
    info = {}
    for name, build in BUILD.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        L.reset(17)
        rng.seed(17)
        sc = build()
        painted = TL.finish(sc)
        info[name] = {"tris": tris_of(painted), "coll": len(sc.coll)}
        if EXPORT:
            TL.MODEL_NAME[name] = {"guildhouse": "GuildHouse", "petstable": "PetStable"}[name]
            TL.export_building(name, sc, painted, EXPORT)
            continue
        cam = TL.stage(sc, painted)
        bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1200, 900
        for v, loc, look in VIEWS[name]:
            TL.shoot(cam, loc, look, os.path.join(OUT, "%s-%s.png" % (name, v)))
    json.dump(info, open(os.path.join(OUT, "landmarks3.json"), "w"), indent=1)
    print("INFO", json.dumps(info))


if __name__ == "__main__":
    main()
