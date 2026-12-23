"""Meadow benchmark slice (PLAN-1.0, stage 1): layout generator.

Writes meadow_slice_layout.json (positions for G's nature kit) and meadow_slice_top.svg (top view with heights).
Coordinates are Roblox studs in the Meadow Place: x east, y up, z south (north = -Z).
Yaw is in degrees, CFrame.Angles(0, rad(yaw), 0): a piece at yaw t faces (-sin t, 0, -cos t) with its local -Z.
In Blender (Z up): x = x, y = -z, z = y, rotation about Z = yaw.
Run: python3 slice_layout.py
"""
import json, math, random, os

HERE = os.path.dirname(os.path.abspath(__file__))
R = random.Random(20261223)
X0, X1, Z0, Z1 = -360, -210, -170, -20          # 150 x 150
L0, L1, L2, SPUR = 2.0, 16.0, 36.0, 41.0         # ground heights of the three levels and the viewpoint

# ---------------------------------------------------------------- terrain levels (top edges, clockwise)
HILL = [(-360, -170), (-296, -170), (-292, -152), (-299, -128), (-305, -108), (-311, -92), (-318, -76), (-331, -62),
        (-346, -53), (-360, -49)]
TERRACE = [(-296, -170), (-210, -170), (-210, -117), (-236, -110), (-262, -114), (-284, -111), (-299, -124), (-292, -152)]
POOL = dict(x=-300, z=-78, r=13, bed=-4.0, water=0.5)
STREAM = dict(pts=[(-289, -72), (-274, -66), (-262, -76), (-246, -90), (-228, -96), (-210, -100)], width=7, bed=-1.5, water=0.5)
BROOK = dict(pts=[(-364, -104), (-350, -103), (-333, -95), (-314, -84)], width=4, bed=34.3, water=35.4)   # feeds the falls
PATH_Y = [2, 2, 2, 1.2, 2, 16, 16, 16, 25, 36, 36, 36, 41]
PATH = [(-206, -32), (-224, -45), (-236, -64), (-258, -78), (-268, -96), (-276, -120), (-268, -138), (-284, -153),
        (-299, -159), (-314, -150), (-322, -138), (-312, -112), (-304, -101)]
FORD = (-260, -77)
SLIMES = dict(x=-250, z=-43, r=18)
WOLVES = dict(x=-243, z=-140, r=15)
OAK = (-335, -131)
GATE = (-207, -32)
SPUR_AT = (-303, -100)

# ---------------------------------------------------------------- helpers
def seg_dist(px, pz, a, b):
    ax, az = a; bx, bz = b
    dx, dz = bx - ax, bz - az
    t = max(0, min(1, ((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz)))
    return math.hypot(px - ax - t * dx, pz - az - t * dz)

def line_dist(px, pz, pts): return min(seg_dist(px, pz, pts[i], pts[i + 1]) for i in range(len(pts) - 1))

def inside(px, pz, poly):
    c = False; j = len(poly) - 1
    for i in range(len(poly)):
        (xi, zi), (xj, zj) = poly[i], poly[j]
        if (zi > pz) != (zj > pz) and px < (xj - xi) * (pz - zi) / (zj - zi) + xi: c = not c
        j = i
    return c

def edge_dist(px, pz, poly): return line_dist(px, pz, poly + [poly[0]])

def ground(px, pz, spur=True):
    if spur and math.hypot(px - SPUR_AT[0], pz - SPUR_AT[1]) < 7: return SPUR
    if inside(px, pz, HILL): return L2
    if inside(px, pz, TERRACE): return L1
    if math.hypot(px - POOL["x"], pz - POOL["z"]) < POOL["r"]: return POOL["bed"]
    if line_dist(px, pz, STREAM["pts"]) < STREAM["width"] / 2: return STREAM["bed"]
    return L0

def yaw_to(dx, dz): return round(math.degrees(math.atan2(-dx, -dz)), 1)

CANOPY = dict(TreeOakS=4, TreeOakM=6, TreeOakL=8, TreeBirchS=3, TreeBirchM=4.2, TreeBirchL=5.5, TreePineS=3, TreePineM=4.2, TreePineL=5.5)
CORRIDORS = [((-194, -31), (-311, -84)), ((-194, -31), (-322, -116)), ((-272, -53), (-312, -86)), ((-275, -124), (-233, -152)), ((-311, -146), (-331, -131))]
def tree_ok(kit, x, z, s):
    """Trees keep their canopy off the combat rings, the path, the camera lines and the space round the giant oak."""
    c = CANOPY[kit] * s
    if any(math.hypot(x - r["x"], z - r["z"]) < r["r"] + c for r in (SLIMES, WOLVES)): return False
    if line_dist(x, z, PATH) < 3 + c * 0.6 or math.hypot(x - OAK[0], z - OAK[1]) < 30: return False
    return all(seg_dist(x, z, a, b) > c + 1.5 for a, b in CORRIDORS)

ITEMS, COUNT, ZONES = [], {}, []
def put(kit, x, z, y=None, yaw=None, scale=1.0, group="", note=None):
    y = ground(x, z) if y is None else y
    COUNT[kit] = COUNT.get(kit, 0) + 1
    it = dict(id=f"{kit}_{COUNT[kit]:03d}", kit=kit, pos=[round(x, 1), round(y, 1), round(z, 1)],
              yaw=round(R.uniform(0, 360), 0) if yaw is None else yaw, scale=round(scale, 2), group=group)
    if note: it["note"] = note
    ITEMS.append(it); return it

def free(x, z, path=4.0, water=1.5, combat=2.0, cliff=2.5):
    if not (X0 + 1 < x < X1 - 1 and Z0 + 1 < z < Z1 - 1): return False
    if line_dist(x, z, PATH) < path: return False
    if math.hypot(x - POOL["x"], z - POOL["z"]) < POOL["r"] + water: return False
    if line_dist(x, z, STREAM["pts"]) < STREAM["width"] / 2 + water: return False
    if line_dist(x, z, BROOK["pts"]) < BROOK["width"] / 2 + water: return False
    for c in (SLIMES, WOLVES):
        if math.hypot(x - c["x"], z - c["z"]) < c["r"] + combat: return False
    if edge_dist(x, z, HILL) < cliff or edge_dist(x, z, TERRACE) < cliff: return False
    if math.hypot(x - OAK[0], z - OAK[1]) < 13: return False
    return True

def cluster(group, cx, cz, r, picks, gap, tries=400, **keep):
    """picks: list of (kit, count, smin, smax). Pieces of one cluster never sit closer than gap * their scale."""
    ZONES.append(dict(id=group, x=cx, z=cz, r=r, plants={q[0]: q[1] for q in picks}))
    done = []
    for kit, n, a, b in picks:
        k = 0
        for _ in range(tries):
            if k >= n: break
            t, rr = R.uniform(0, 2 * math.pi), r * (math.sqrt(R.random()) if kit in CANOPY else R.random() ** 0.8)
            x, z = cx + rr * math.cos(t), cz + rr * math.sin(t)
            s = R.uniform(a, b)
            if not free(x, z, **keep) or (kit in CANOPY and not tree_ok(kit, x, z, s)): continue
            if any(math.hypot(x - q[0], z - q[1]) < gap * (s + q[2]) / 2 for q in done): continue
            put(kit, x, z, scale=s, group=group); done.append((x, z, s)); k += 1

# ---------------------------------------------------------------- hero pieces
put("GiantOak", *OAK, y=L2 - 1, yaw=yaw_to(1, 0.25), group="hero",
    note="about 90 tall, trunk r about 9, canopy r about 38; the root opening (6 wide, 8 high) faces the path, local -Z")
put("Waterfall", -313.5, -84, y=L2, yaw=yaw_to(0.92, 0.39), group="hero",
    note="lip at y 36, drops 35 to the pool (water y 0.5), about 9 wide with one ledge at y 20 that splits the water; foam at the foot")
put("CliffSpur", SPUR_AT[0], SPUR_AT[1], y=SPUR, yaw=yaw_to(0.8, 0.6), group="hero",
    note="viewpoint: flat top about 12 x 10 at y 41, juts 8 past the cliff edge; the path ends here")

# ---------------------------------------------------------------- cliffs (rocky face = local -Z, points to the low side)
def cliff_run(group, pts, low, high, step=17, skip=()):
    for i in range(len(pts) - 1):
        (ax, az), (bx, bz) = pts[i], pts[i + 1]
        L = math.hypot(bx - ax, bz - az); n = max(1, round(L / step))
        for k in range(n):
            t = (k + 0.5) / n
            x, z = ax + (bx - ax) * t, az + (bz - az) * t
            if any(math.hypot(x - s[0], z - s[1]) < s[2] for s in skip): continue
            nx, nz = -(bz - az) / L, (bx - ax) / L                      # left-hand normal, flipped below to point downhill
            if ground(x + nx * 5, z + nz * 5, False) > ground(x - nx * 5, z - nz * 5, False): nx, nz = -nx, -nz
            h = high - low
            kit = "CliffTall" if h > 24 else ("CliffWallA" if (i + k) % 2 else "CliffWallB")
            j = R.uniform(-1.2, 0.6)                                        # uneven line, so the wall never reads as a plank
            put(kit, x + nx * j, z + nz * j, y=low - 2, yaw=round(yaw_to(nx, nz) + R.uniform(-7, 7), 1), scale=round(L / n / 17 * R.uniform(1.08, 1.18), 2),
                group=group, note=f"face {h:.0f} high (sink 2); top must stay level with the ground above, never over the path")

RAMP1, RAMP2 = (-276, -112, 11), (-292, -157, 10)          # gaps where the path climbs
cliff_run("cliff_hill_south", [(-360, -49), (-346, -53), (-331, -62), (-318, -76)], L0, L2)
cliff_run("cliff_hill_falls", [(-318, -76), (-311, -92), (-305, -108), (-299, -124)], L0, L2)
cliff_run("cliff_hill_terrace", [(-299, -124), (-292, -152), (-296, -170)], L1, L2, skip=[RAMP2])
cliff_run("cliff_terrace", [(-299, -124), (-284, -111), (-262, -114), (-236, -110), (-210, -117)], L0, L1, skip=[RAMP1])
put("CliffCorner", -318, -74, y=L0 - 2, yaw=yaw_to(0.7, 0.7), scale=1.15, group="cliff_hill_south", note="outer corner of the hill")
put("CliffCorner", -285, -109, y=L0 - 2, yaw=yaw_to(0.4, 0.9), scale=0.8, group="cliff_terrace", note="west shoulder of the first ramp")
put("CliffCorner", -296, -167, y=L1 - 2, yaw=yaw_to(1, 0.2), scale=0.85, group="cliff_hill_terrace", note="north shoulder of the steps")
put("CliffCorner", -265, -112, y=L0 - 2, yaw=yaw_to(-0.5, 0.85), scale=0.8, group="cliff_terrace", note="east shoulder of the first ramp")
for (x, z, dx, dz, s, n) in [(-206, -14, 0, -1, 1.0, "south gate post"), (-206, -51, 0, 1, 1.05, "north gate post"),
                             (-212, -8, -0.6, -0.8, 0.8, "south gate shoulder"), (-213, -58, -0.6, 0.8, 0.85, "north gate shoulder")]:
    put("CliffCorner", x, z, y=L0 - 2, yaw=yaw_to(dx, dz), scale=s, group="gateway", note=n + ", 16-18 high; opening about 22 wide")

# Outer edges: rock banks, so the slice never ends in an invisible wall. They come out when the zone grows.
def bank(x0, z0, x1, z1, low, rise, face, skip=()):
    L = math.hypot(x1 - x0, z1 - z0); n = max(1, round(L / (17 * max(0.6, rise / 18))))
    for i in range(n):
        t = (i + 0.5) / n; x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        if any(math.hypot(x - q[0], z - q[1]) < q[2] for q in skip): continue
        j = R.uniform(-1.5, 1.5)
        put(R.choice(["CliffWallA", "CliffWallB"]), x + face[0] * j, z + face[1] * j, y=low - 2, yaw=round(yaw_to(*face) + R.uniform(-8, 8), 1),
            scale=round(max(0.6, rise / 18) * R.uniform(1.08, 1.2), 2), group="edge_bank", note=f"rises about {rise} above y {low:.0f}; sink 2")
bank(-360, -17, -214, -17, L0, 16, (0, -1))
bank(-292, -173, -210, -173, L1, 14, (0, 1))
bank(-360, -173, -298, -173, L2, 9, (0, 1))
bank(-363, -170, -363, -50, L2, 9, (1, 0), skip=[(-363, -104, 5)])
bank(-208, -116, -208, -62, L0, 14, (-1, 0), skip=[(-208, -100, 7)])

# ---------------------------------------------------------------- trees: three groves and a few loners
# Oak + birch belong to the low meadow and the hill, pine to the wolf edge.
cluster("grove_gate_south", -238, -14, 26, [("TreeOakL", 2, 0.95, 1.1), ("TreeOakM", 3, 0.9, 1.1), ("TreeBirchM", 3, 0.9, 1.1), ("TreeBirchS", 3, 0.85, 1.1)], 9, cliff=1)
cluster("grove_southwest", -318, -38, 30, [("TreeOakL", 3, 0.95, 1.15), ("TreeOakM", 4, 0.9, 1.1), ("TreeBirchL", 2, 0.95, 1.1), ("TreeBirchS", 4, 0.85, 1.1)], 9, cliff=4)
cluster("grove_wolf_north", -252, -163, 40, [("TreePineL", 6, 0.95, 1.15), ("TreePineM", 6, 0.9, 1.1), ("TreePineS", 5, 0.85, 1.1)], 7.5, cliff=3, combat=1, tries=3000)
cluster("grove_wolf_east", -216, -138, 16, [("TreePineL", 3, 0.95, 1.1), ("TreePineM", 3, 0.9, 1.1), ("TreePineS", 2, 0.9, 1.1)], 7.5, cliff=3, combat=1, tries=3000)
cluster("grove_hill_back", -354, -164, 12, [("TreeBirchM", 2, 0.9, 1.1), ("TreeBirchS", 3, 0.9, 1.1)], 7, cliff=3)
cluster("grove_hill_south", -346, -78, 18, [("TreeBirchL", 2, 0.95, 1.1), ("TreeBirchM", 3, 0.9, 1.1), ("TreeOakS", 2, 0.9, 1.1)], 8, cliff=4)
for kit, x, z, s, n in [("TreeBirchL", -229, -76, 1.0, "leans over the stream; frames the falls from the path"),
                        ("TreeOakM", -284, -47, 1.0, "alone south of the pool; its trunk frames view 2"),
                        ("TreePineL", -221, -121, 1.0, "wolf-edge sentinel on the terrace lip"),
                        ("TreeBirchM", -289, -139, 0.95, "marks the second ramp")]:
    put(kit, x, z, scale=s, group="loner", note=n)

# Backdrop outside the square: trees only, so no view ends in a bare edge. Cheap copies, no collision.
for cx, cz, rx, rz, y, kits in [(-376, -186, 14, 10, 45, ["TreePineL", "TreePineM"]), (-378, -122, 11, 26, 45, ["TreeOakL", "TreePineL"]), (-376, -62, 12, 14, 34, ["TreeOakL", "TreeBirchL"]),
                                (-300, -184, 26, 9, 30, ["TreePineL", "TreePineM"]), (-236, -184, 24, 9, 20, ["TreePineL", "TreePineM"]), (-330, -4, 26, 8, 18, ["TreeOakL", "TreeBirchL"])]:
    for _ in range(7):
        put(R.choice(kits), cx + R.uniform(-rx, rx), cz + R.uniform(-rz, rz), y=y, scale=R.uniform(0.95, 1.2), group="backdrop")

# ---------------------------------------------------------------- boulders, bushes, reeds, grass and flowers (always in groups)
def rocks(group, x, z, big, s=1.0, small=2, tuft="GrassShort"):
    y = ground(x, z)
    put(big, x, z, y=y - 0.6, scale=s, group=group)
    cluster(group, x, z, 5.5 * s, [("BoulderC", small, 0.5, 0.8), (tuft, 4, 0.8, 1.1)], 2.0, path=2.5, combat=0.5, cliff=0.5)

rocks("pool_rim_n", -291, -92, "BoulderA", 1.2, 3); rocks("pool_rim_s", -297, -62, "BoulderB", 1.0, 3)
rocks("pool_step", -285, -84, "BoulderD", 1.0, 2); rocks("wolf_den", -231, -157, "BoulderA", 1.7, 4)
rocks("wolf_perch", -262, -152, "BoulderD", 1.3, 2); rocks("slime_rock", -271, -31, "BoulderB", 1.1, 2)
rocks("gate_rock_n", -218, -58, "BoulderA", 1.0, 2); rocks("spur_seat", -315, -106, "BoulderD", 0.9, 1)
rocks("oak_rock", -319, -119, "BoulderB", 0.9, 2)
for i in range(5):                                                       # stepping stones over the ford
    a, b = (-254.5, -73.5), (-265.5, -80.5)
    t = i / 4
    put("BoulderD", a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, y=0.2, scale=0.32, group="ford", note="flat stepping stone, top about y 1.2")

for g, x, z, r, n in [("reeds_pool_e", -286, -76, 5, 5), ("reeds_pool_s", -302, -63.5, 5, 4), ("reeds_bend", -270, -65, 5, 4), ("reeds_out", -222, -98, 6, 5)]:
    k = 0
    for _ in range(300):
        if k >= n: break
        px, pz = x + R.uniform(-r, r), z + R.uniform(-r, r)
        dw = min(math.hypot(px - POOL["x"], pz - POOL["z"]) - POOL["r"], line_dist(px, pz, STREAM["pts"]) - STREAM["width"] / 2)
        if not (-1.5 < dw < 0.8) or line_dist(px, pz, PATH) < 3 or not X0 < px < X1: continue
        put("Reeds", px, pz, y=-0.3, scale=R.uniform(0.85, 1.2), group=g); k += 1

BUSH = [("bush_gate", -216, -20, 7, "BushRound", 3, "BushBerry", 1), ("bush_grove_s", -262, -22, 8, "BushRound", 3, "BushLow", 3),
        ("bush_pool", -311, -55, 8, "BushBerry", 2, "BushLow", 3), ("bush_ramp1", -287, -100, 6, "BushLow", 3, "BushRound", 1),
        ("bush_wolf_w", -278, -160, 8, "BushRound", 2, "BushBerry", 2), ("bush_wolf_e", -224, -152, 8, "BushLow", 2, "BushBerry", 2),
        ("bush_terrace_lip", -240, -117, 9, "BushLow", 4, "BushRound", 1), ("bush_hill_s", -336, -73, 9, "BushRound", 3, "BushLow", 2),
        ("bush_oak_n", -345, -158, 9, "BushBerry", 2, "BushLow", 3), ("bush_stream_n", -238, -101, 6, "BushLow", 2, "BushRound", 1)]
for g, x, z, r, a, na, b, nb in BUSH:
    cluster(g, x, z, r, [(a, na, 0.85, 1.2), (b, nb, 0.8, 1.1)], 4.5, path=3.5, cliff=1.5)

# Flower drifts: one main colour with a pinch of a second. The colour leads the eye along the route.
FLOWER = [("drift_gate", -217, -41, 7, "FlowerWhite", 9, "FlowerYellow", 3), ("drift_slime_e", -228, -52, 5, "FlowerYellow", 7, "FlowerWhite", 2),
          ("drift_slime_w", -274, -44, 6, "FlowerWhite", 8, "FlowerBlue", 3), ("drift_grove_s", -246, -21, 6, "FlowerPink", 7, "FlowerWhite", 3),
          ("drift_ford", -250, -72, 6, "FlowerBlue", 7, "FlowerWhite", 2), ("drift_pool", -293, -58, 6, "FlowerBlue", 8, "FlowerYellow", 2),
          ("drift_sw", -335, -40, 9, "FlowerPink", 8, "FlowerWhite", 3), ("drift_ramp1", -266, -105, 5, "FlowerYellow", 5, "FlowerWhite", 2),
          ("drift_oak", -322, -146, 7, "FlowerWhite", 9, "FlowerBlue", 4), ("drift_oak_s", -331, -112, 7, "FlowerWhite", 8, "FlowerPink", 3),
          ("drift_spur", -311, -98, 4, "FlowerYellow", 5, "FlowerWhite", 2), ("drift_wolf", -262, -127, 6, "FlowerBlue", 5, "FlowerPink", 2)]
for g, x, z, r, a, na, b, nb in FLOWER:
    cluster(g, x, z, r, [(a, na, 0.8, 1.2), (b, nb, 0.8, 1.1)], 2.0, path=2.8, combat=1, cliff=1)

GRASS = [("tall_gate", -224, -24, 7, 9), ("tall_grove_s", -252, -16, 9, 10), ("tall_sw", -300, -36, 12, 14), ("tall_far_sw", -344, -30, 10, 10),
         ("tall_stream_n", -252, -98, 8, 9), ("tall_stream_e", -221, -82, 9, 10), ("tall_pool", -278, -90, 6, 7),
         ("tall_wolf", -270, -158, 10, 10), ("tall_wolf_e", -218, -130, 7, 7), ("tall_hill_n", -330, -160, 10, 11),
         ("tall_hill_w", -352, -118, 8, 9), ("tall_hill_s", -340, -88, 10, 10)]
for g, x, z, r, n in GRASS:
    cluster(g, x, z, r, [("GrassTall", n, 0.8, 1.2), ("GrassSeed", max(2, n // 3), 0.8, 1.1), ("GrassShort", n // 2, 0.8, 1.1)], 1.8, path=3, combat=3, cliff=1)

# ---------------------------------------------------------------- views (each: foreground, landmark, far plane)
VIEWS = [
    dict(id="V1_gate_reveal", eye=[-194, 8, -31], target=[-322, 46, -104], fov=65, foreground="north gate post, daisy drift, boulder at (-218, -58)",
         middle="slime clearing left, stream and stepping stones", landmark="giant oak above the falls", far="hill back grove, then the horizon ring"),
    dict(id="V2_pool", eye=[-272, 6.5, -53], target=[-312, 20, -86], fov=65, foreground="reeds, lone oak trunk, blue drift",
         middle="pool and stepping boulders", landmark="35-stud waterfall", far="oak canopy over the lip, sky"),
    dict(id="V3_wolf_edge", eye=[-275, 22.5, -124], target=[-236, 20, -152], fov=65, foreground="birch and berry bush at the ramp",
         middle="open wolf ground", landmark="den boulder with the pack", far="pine wall, then the horizon ring"),
    dict(id="V4_viewpoint", eye=[-306, 46.5, -101], target=[-205, 4, -60], fov=70, foreground="spur edge, yellow drift, an oak branch above",
         middle="whole slice from above: pool, stream, clearing, gate", landmark="windmill (60, -250) at the left, gate at the right", far="Meadow fields, horizon"),
    dict(id="V5_oak_roots", eye=[-311, 41, -146], target=[-334, 52, -131], fov=70, foreground="daisy drift, root loops",
         middle="opening between the roots, warm glow inside", landmark="trunk and canopy", far="sky holes in the canopy"),
]
MARKERS = [
    dict(tag="MonsterSpawn", id="slime", monster="forest_slime", x=SLIMES["x"], z=SLIMES["z"], y=L0, radius=14, count=5, level="2-3"),
    dict(tag="MonsterSpawn", id="wolf", monster="wild_wolf", x=WOLVES["x"], z=WOLVES["z"], y=L1, radius=11, count=3, level="3-4"),
    dict(tag="(later) secret", id="oak_hollow", x=OAK[0] + 8, z=OAK[1] + 3, y=L2, note="root opening: later the Rabbit Kingdom entrance; no prompt in the slice"),
]
# G's corrections after the first render (2026-12-23), applied last so nothing else shifts.
for i in ITEMS:
    if i["id"] == "TreeOakL_001": i["pos"] = [-226, 2.0, -21]; i["note"] = "moved by G: hid the giant oak from view 1"
    if i["id"] == "TreePineL_003": i["pos"] = [-284, 16.0, -138]; i["note"] = "moved by G: filled half of view 3"
    if i["id"] == "GiantOak_001": i["yaw"] = -80; i["note"] += "; yaw -80 (G): the opening faces the top of the steps"
    if i["id"] == "Waterfall_001": i["note"] += "; G: pivot sits 5.5 in front of this point, clear of the cliff's rock face"
# ---- v5: banks, rubble, grass accents and viewpoint clumps are final here, so Blender and Studio match. Own random stream: nothing else moves.
Q = random.Random(50)
SPUR_GAPS = [(-331, 15), (-265, 8)]                                             # two grassy slopes break the south bank: x centre, half width
keep = []
for it in ITEMS:
    if it["group"] == "edge_bank":
        x, z = it["pos"][0], it["pos"][2]; south, east = z > -22, x > -212 and z > -118; base = 16 if south else 14 if east or x > -293 else 9
        if south and any(abs(x - c) < w for c, w in SPUR_GAPS): continue         # left open
        rise = 8 if east and z > -90 else base * (1 + 0.36 * math.sin(x / 13 + z / 17) + Q.uniform(-0.14, 0.14))
        rise = round(max(6, min(24, rise)), 1); low = {16: 2, 14: 2 if east else 16, 9: 36}[base]
        it["yaw"] = round(it["yaw"] + Q.uniform(-8, 8), 1); it["scale"] = round(it["scale"] * Q.uniform(0.92, 1.12), 2); it["rise"] = rise; it["top_y"] = round(low + rise, 1)
        it["note"] = f"rises about {rise} above y {low}; sink 2. Final height, please don't randomise"
    keep.append(it)
ITEMS[:] = keep
def far_from(x, z, d_path=3.5): return line_dist(x, z, PATH) > d_path and line_dist(x, z, STREAM["pts"]) > 5 and line_dist(x, z, BROOK["pts"]) > 4 and all(math.hypot(x - c["x"], z - c["z"]) > c["r"] + 2 for c in (SLIMES, WOLVES)) and math.hypot(x - OAK[0], z - OAK[1]) > 14
B_ = [i for i in ITEMS if i["group"] == "edge_bank"]; done = set(); COUNT.update({k: 200 for k in ("BoulderA", "BoulderC", "BushLow", "BushRound", "GrassShort", "GrassSeed", "GrassTall", "FlowerYellow", "FlowerWhite", "TreeBirchS")})
for b in B_:                                                                     # rubble at the joins between neighbours, pushed into the slice
    o = min((q for q in B_ if q is not b), key=lambda q: math.dist(q["pos"], b["pos"])); key = tuple(sorted((b["id"], o["id"])))
    if key in done or math.dist(o["pos"], b["pos"]) > 24: continue
    done.add(key); mx, mz = (b["pos"][0] + o["pos"][0]) / 2, (b["pos"][2] + o["pos"][2]) / 2; a = math.radians(b["yaw"]); fx, fz = -math.sin(a), -math.cos(a); y = b["top_y"] - b["rise"]
    for kit, push, sc, chance in (("BoulderC", 5.5, Q.uniform(0.9, 1.5), 1), ("BoulderA", 6.5, Q.uniform(0.6, 1.1), 0.75), (Q.choice(("BushLow", "BushRound")), 8, Q.uniform(0.8, 1.1), 0.5)):
        t = Q.uniform(-3.5, 3.5); x, z = mx + fx * push - fz * t, mz + fz * push + fx * t
        if Q.random() < chance and far_from(x, z): put(kit, x, z, y=y - (0.5 if kit[0:4] == "Boul" else 0), yaw=round(Q.uniform(0, 360)), scale=sc, group="bank_rubble")
for c, w in SPUR_GAPS:                                                           # each slope ends in a thicket with rocks, so the way up is visibly closed
    for k in range(3 if w > 10 else 2):
        x = c - w + (2 * k + 1) * w / (3 if w > 10 else 2); put("BoulderA", x, -14.5 + Q.uniform(-1, 1), y=15.5, yaw=round(Q.uniform(0, 360)), scale=1.7 if w > 10 else 1.4, group="spur_thicket", note="top of a grassy slope; collision needed")
        put("BushRound", x + Q.uniform(-3, 3), -18.5, y=14, yaw=round(Q.uniform(0, 360)), scale=1.15, group="spur_thicket")
    put("TreeBirchS", c + 2, -13, y=16, yaw=40, scale=1.05, group="spur_thicket")
ROCKS = [(i["pos"][0], i["pos"][2]) for i in ITEMS if i["kit"].startswith("Boulder")]
def accent(i): x, z = i["pos"][0], i["pos"][2]; return min(abs(math.hypot(x - POOL["x"], z - POOL["z"]) - POOL["r"]), line_dist(x, z, STREAM["pts"]) - 4, line_dist(x, z, BROOK["pts"]) - 2, min(math.hypot(x - a, z - b) for a, b in ROCKS), line_dist(x, z, PATH) + 1.5)
G_ = sorted((i for i in ITEMS if i["kit"].startswith("Grass")), key=accent); pick = []
for g in G_:                                                                     # 70 accents at water, rocks and path edges; Roblox grass does the rest
    if len(pick) < 70 and all(math.hypot(g["pos"][0] - p["pos"][0], g["pos"][2] - p["pos"][2]) > 2.6 for p in pick): pick.append(g)
ids = {g["id"] for g in pick}; ITEMS[:] = [i for i in ITEMS if not i["kit"].startswith("Grass") or i["id"] in ids]
for k, x, z, yaw, sc in [("GrassShort", -301, -98, 20, .6), ("GrassShort", -305, -101.5, 140, .66), ("GrassTall", -303, -103.5, 70, .54), ("FlowerYellow", -300.5, -101, 10, .6), ("FlowerYellow", -304.5, -97.5, 200, .66), ("FlowerWhite", -302, -100, 90, .54)]: put(k, x, z, y=41.6, yaw=yaw, scale=sc, group="spur_top", note="on the viewpoint rock (G)")
from collections import Counter
COUNT = dict(Counter(i["kit"] for i in ITEMS))
# Target size (width x height x depth, studs) and triangle budget of each piece at scale 1. G may change them; tell H the final sizes.
KIT = dict(GiantOak=("76x90x76", 14000), Waterfall=("9x35x4", 900), CliffSpur=("12x43x12", 1200), CliffTall=("17x38x7", 1000), CliffWallA=("17x20x6", 700),
           CliffWallB=("17x20x6", 700), CliffCorner=("11x20x11", 700), TreeOakS=("8x12x8", 500), TreeOakM=("12x20x12", 800), TreeOakL=("16x30x16", 1200),
           TreeBirchS=("6x13x6", 400), TreeBirchM=("8.5x20x8.5", 650), TreeBirchL=("11x28x11", 900), TreePineS=("6x14x6", 350), TreePineM=("8.5x24x8.5", 550),
           TreePineL=("11x36x11", 750), BushRound=("5x4x5", 220), BushBerry=("5x4.5x5", 300), BushLow=("6x2.2x5", 200), BoulderA=("7x6x6", 180), BoulderB=("6x4x5", 160),
           BoulderC=("3x2x3", 90), BoulderD=("8x3x7", 160), GrassShort=("2x1x2", 40), GrassTall=("2x2.6x2", 60), GrassSeed=("2x3.2x2", 70), FlowerWhite=("2.2x1.4x2.2", 110),
           FlowerYellow=("2.2x1.6x2.2", 110), FlowerBlue=("2.2x2x2.2", 110), FlowerPink=("2.2x2.2x2.2", 110), Reeds=("3x5x3", 140))
TRIS = sum(KIT[k][1] * n for k, n in COUNT.items())
# Effects and sounds, C's contract (2026-12-23): invisible anchored box, no collision, tag Ambient, attribute Effect; the box is the area.
def amb(name, effect, pos, size, yaw=0, **attrs): return dict(name=name, tag="Ambient", pos=pos, size=size, yaw=yaw, attributes=dict(Effect=effect, **attrs))
def reach(name, a, b):                                                        # stream sound: one box per straight stretch, length along Z
    return amb(name, "Sound", [round((a[0] + b[0]) / 2, 1), 1, round((a[1] + b[1]) / 2, 1)], [7, 2, round(math.hypot(b[0] - a[0], b[1] - a[1]), 1)],
               yaw_to(b[0] - a[0], b[1] - a[1]), Sound="Stream")
_s = STREAM["pts"]
FX = [amb("Amb_Butterflies_White", "Butterflies", [-274, 4.5, -44], [12, 5, 12]), amb("Amb_Butterflies_Blue", "Butterflies", [-293, 4.5, -58], [12, 5, 12]),
      amb("Amb_Butterflies_Pink", "Butterflies", [-335, 4.5, -40], [14, 5, 14]), amb("Amb_OakFlock", "BirdFlock", [-335, 108, -131], [100, 12, 100]),
      amb("Amb_FordBirds", "BirdsTakeoff", [-247, 2.5, -79], [4, 1, 4]), amb("Amb_OakLeaves", "Leaves", [-335, 72, -131], [60, 2, 60], Fall=36),
      reach("Amb_Stream_1", _s[0], _s[1]), reach("Amb_Stream_2", _s[1], _s[3]), reach("Amb_Stream_3", _s[3], _s[5]),
      amb("Amb_Birds_Meadow", "Sound", [-285, 14, -35], [130, 16, 26], Sound="Birds"), amb("Amb_Wind_Hill", "Sound", [-328, 42, -115], [50, 8, 90], Sound="Wind"),
      dict(name="Falls_Vfx", tag="HorizonVfx", pos=[-313, 18.2, -84], size=[9, 35.5, 4], yaw=yaw_to(0.92, 0.39),
           attributes=dict(Effect="Waterfall", WaterSheet=False, SoundVolume=0.6, SoundFar=170),
           note="attachments Top y 36 and Bottom y 0.5; WaterSheet off: the falling water is G's mesh. Brings spray, mist and its own water sound, so there is no Ambient Waterfall box")]
SWAY = dict(tag="Sway", on="kit prefabs: bushes, grass, flowers, reeds, and whole tree models if crown and trunk are separate parts with collision only on the trunk", tree=dict(SwayAngle=1, SwayRange=160),
            other="C's defaults", not_on="trees that are one mesh, giant oak, backdrop trees")
data = dict(
    ambient=FX, sway=SWAY, slopes=[dict(x=c, half_width=w, from_z=-24, to_z=-13, from_y=2, to_y=16) for c, w in SPUR_GAPS],
    kit={k: dict(size=v[0], max_tris=v[1], used=COUNT.get(k, 0)) for k, v in KIT.items()}, tris_budget_total=TRIS,
    name="Meadow benchmark slice", version=5, date="2026-12-23", place="Meadow Fields (139481899045341)",
    bounds=dict(x=[X0, X1], z=[Z0, Z1]), units="studs; y up; north = -Z; yaw = CFrame.Angles(0, yaw, 0), front = local -Z",
    blender="x = x, y = -z, z = y; rotate about Z by yaw",
    levels=dict(L0_meadow=L0, L1_terrace=L1, L2_hill=L2, viewpoint=SPUR, pool_bed=POOL["bed"], water=POOL["water"]),
    shapes=dict(hill_edge=HILL, terrace_edge=TERRACE, pool=POOL, stream=STREAM, hill_brook=BROOK, path=dict(pts=PATH, y=PATH_Y, width=5), ford=FORD,
                ramps=[dict(at=RAMP1[:2], from_y=L0, to_y=L1, width=9, kind="earth ramp, about 30 deg"),
                       dict(at=RAMP2[:2], from_y=L1, to_y=L2, width=8, kind="stone steps in two flights, about 35 deg")],
                gateway=dict(at=GATE, width=22, between="two cliff posts 16-18 high; the rockslide closure is opened here")),
    combat=dict(slime_clearing=SLIMES, wolf_ground=WOLVES, rule="short light grass only, nothing taller than 1 inside the ring"),
    ground_paint=[dict(tone="GrassSun", where="slime clearing, wolf ground, path edges"), dict(tone="GrassMeadow", where="base of L0 and L2"),
                  dict(tone="GrassShade", where="under trees, cliff feet, north sides"), dict(tone="GrassDry", where="cliff lips, terrace edge, spur"),
                  dict(tone="Path", where="path, 5 wide, soft edge"), dict(tone="Sand", where="pool rim 2-3 wide, inner stream bends"), dict(tone="Rock", where="under cliff meshes only")],
    fov_note="fov is vertical (Roblox FieldOfView), frame 16:9",
    snap_note="item y is the height of its level; on ramps, steps and banks snap to the terrain by ray",
    zones=ZONES, height_grid=dict(file="meadow_slice_height.npy", x0=-372, z0=-182, step=2, shape="[z index][x index], float32, y in studs"),
    views=VIEWS, markers=MARKERS, counts=dict(sorted(COUNT.items())), total=len(ITEMS), items=ITEMS)
json.dump(data, open(os.path.join(HERE, "meadow_slice_layout.json"), "w"), indent=1)

# ================================================================== top view
S, M = 6.4, 46
W = H = int(150 * S + 2 * M + 330)
px = lambda x: M + (x - X0) * S
pz = lambda z: M + 26 + (z - Z0) * S
o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Helvetica, Arial, sans-serif">',
     f'<rect width="{W}" height="{H}" fill="#F6F1E4"/>', f'<text x="{M}" y="34" font-size="21" font-weight="bold" fill="#3A3226">Meadow benchmark slice, 150 x 150: top view (north up)</text>',
     f'<clipPath id="c"><rect x="{px(X0)}" y="{pz(Z0)}" width="{150*S}" height="{150*S}"/></clipPath><g clip-path="url(#c)">',
     f'<rect x="{px(X0)}" y="{pz(Z0)}" width="{150*S}" height="{150*S}" fill="#B9D58A"/>']
P = lambda pts: " ".join(f"{px(x):.1f},{pz(z):.1f}" for x, z in pts)
o += [f'<polygon points="{P(TERRACE)}" fill="#94BF6B"/>', f'<polygon points="{P(HILL)}" fill="#6FA557"/>']
o += [f'<polyline points="{P(PATH)}" fill="none" stroke="#D9BE8C" stroke-width="{5*S}" stroke-linecap="round" stroke-linejoin="round"/>']
o += [f'<polyline points="{P(STREAM["pts"])}" fill="none" stroke="#5FB3D4" stroke-width="{7*S}" stroke-linecap="round" stroke-linejoin="round"/>',
      f'<circle cx="{px(POOL["x"])}" cy="{pz(POOL["z"])}" r="{13*S}" fill="#5FB3D4" stroke="#E7D6A4" stroke-width="{2*S}"/>']
o.append(f'<polyline points="{P(BROOK["pts"])}" fill="none" stroke="#5FB3D4" stroke-width="{4*S}" stroke-linejoin="round"/>')
for c, col, n in ((SLIMES, "#E8F2B0", "slime clearing"), (WOLVES, "#C9DDA0", "wolf ground")):
    o.append(f'<circle cx="{px(c["x"])}" cy="{pz(c["z"])}" r="{c["r"]*S}" fill="{col}" stroke="#B0433A" stroke-width="2" stroke-dasharray="7 5"/>')
STY = {"TreeOak": ("#3F7D3A", 5.5), "TreeBirch": ("#A8C95A", 4.2), "TreePine": ("#1F5A47", 4.2), "Bush": ("#5C9A3E", 1.9), "Boulder": ("#8D8A84", 2.4),
       "Cliff": ("#6E6459", 0), "Flower": (None, 0.8), "Grass": ("#7FAE45", 0.7), "Reeds": ("#9A7B35", 0.9)}
FC = dict(FlowerWhite="#FFFFFF", FlowerYellow="#F4C93A", FlowerBlue="#5B77D6", FlowerPink="#E07AA8")
SZ = dict(S=0.7, M=1.0, L=1.3)
order = {"Grass": 0, "Flower": 1, "Reeds": 2, "Bush": 3, "Boulder": 4, "Cliff": 5, "Tree": 6}
for it in sorted([i for i in ITEMS if i["group"] != "backdrop"], key=lambda i: next((v for k, v in order.items() if i["kit"].startswith(k)), 7)):
    k, (x, y, z), s = it["kit"], it["pos"], it["scale"]
    if k in ("GiantOak", "Waterfall", "CliffSpur"): continue
    fam = next(f for f in STY if k.startswith(f)); col, r = STY[fam]
    if fam == "Cliff":
        w = 17 * s if k != "CliffCorner" else 11 * s
        o.append(f'<g transform="translate({px(x):.1f},{pz(z):.1f}) rotate({-it["yaw"]:.1f})"><rect x="{-w/2*S:.1f}" y="{-2.2*S:.1f}" width="{w*S:.1f}" height="{4.4*S:.1f}" rx="6" fill="{col}"/><path d="M0 {-2.2*S:.1f} l0 -9" stroke="{col}" stroke-width="3"/></g>')
    else:
        if fam == "Flower": col = FC[k]
        if fam.startswith("Tree"): r *= SZ[k[-1]]
        o.append(f'<circle cx="{px(x):.1f}" cy="{pz(z):.1f}" r="{r*s*S:.1f}" fill="{col}" fill-opacity="{0.82 if fam.startswith("Tree") else 1}" stroke="#2c2c2c" stroke-opacity="0.35" stroke-width="1"/>')
ox, oz = OAK
o += [f'<circle cx="{px(ox)}" cy="{pz(oz)}" r="{38*S}" fill="#2F6B2C" fill-opacity="0.20" stroke="#2F6B2C" stroke-width="2.5" stroke-dasharray="3 5"/>',
      f'<circle cx="{px(ox)}" cy="{pz(oz)}" r="{9*S}" fill="#7A5232" stroke="#4A301B" stroke-width="3"/>',
      f'<rect x="{px(-313)}" y="{pz(-88)}" width="{4*S}" height="{9*S}" fill="#E8F7FF" stroke="#3C8FB3" stroke-width="2"/>',
      f'<circle cx="{px(SPUR_AT[0])}" cy="{pz(SPUR_AT[1])}" r="{5.5*S}" fill="#C9A15A" stroke="#5B4626" stroke-width="3"/>']
o.append("</g>")
def lab(x, z, t, sz=14, col="#2B251C", a="middle"):
    o.append(f'<text x="{px(x):.1f}" y="{pz(z):.1f}" font-size="{sz}" font-weight="bold" text-anchor="{a}" fill="{col}" stroke="#FFFDF5" stroke-width="4" paint-order="stroke">{t}</text>')
lab(-335, -130, "GIANT OAK, 90 tall"); lab(-350, -100, "HILL y 36", 15); lab(-232, -165, "TERRACE y 16", 15); lab(-296, -28, "MEADOW y 2", 15)
lab(-300, -77, "pool"); lab(-329, -84, "falls, 35 drop", 13); lab(-250, -42, "slimes x5"); lab(-243, -139, "wolves x3"); lab(-291, -103, "viewpoint y 41", 13, a="start")
lab(-222, -32, "gate"); lab(-262, -84, "ford", 12); lab(-268, -109, "ramp", 12); lab(-296, -163, "steps", 12)
for i, v in enumerate(VIEWS, 1):
    ex, ez, tx, tz = v["eye"][0], v["eye"][2], v["target"][0], v["target"][2]
    ex = min(ex, X1 - 1); d = math.hypot(tx - ex, tz - ez); ux, uz = (tx - ex) / d, (tz - ez) / d
    o.append(f'<path d="M{px(ex):.1f} {pz(ez):.1f} L{px(ex+ux*13-uz*6):.1f} {pz(ez+uz*13+ux*6):.1f} L{px(ex+ux*13+uz*6):.1f} {pz(ez+uz*13-ux*6):.1f} Z" fill="#8A3FA8" fill-opacity="0.45"/>')
    o.append(f'<circle cx="{px(ex):.1f}" cy="{pz(ez):.1f}" r="12" fill="#8A3FA8"/><text x="{px(ex):.1f}" y="{pz(ez)+5:.1f}" font-size="14" font-weight="bold" fill="#fff" text-anchor="middle">{i}</text>')
for i in range(0, 151, 25):
    o.append(f'<text x="{px(X0+i)}" y="{pz(Z1)+18}" font-size="11" text-anchor="middle" fill="#6B604F">{X0+i}</text><text x="{px(X0)-6}" y="{pz(Z0+i)+4}" font-size="11" text-anchor="end" fill="#6B604F">{Z0+i}</text>')
o.append(f'<rect x="{px(X0)}" y="{pz(Z0)}" width="{150*S}" height="{150*S}" fill="none" stroke="#3A3226" stroke-width="2"/>')
lx, ly = px(X1) + 24, pz(Z0) + 6
fam_n = lambda p: sum(1 for i in ITEMS if i["kit"].startswith(p) and i["group"] != "backdrop")
rows = [("#3F7D3A", f"oak trees ({fam_n('TreeOak')})"), ("#A8C95A", f"birches ({fam_n('TreeBirch')})"), ("#1F5A47", f"pines ({fam_n('TreePine')})"),
        ("#5C9A3E", f"bushes ({fam_n('Bush')})"), ("#6E6459", f"cliff modules ({fam_n('Cliff')}), tick = face"), ("#8D8A84", f"boulders ({fam_n('Boulder')})"),
        ("#FFFFFF", f"flower clumps ({fam_n('Flower')})"), ("#7FAE45", f"grass clumps ({fam_n('Grass')})"), ("#9A7B35", f"reeds ({fam_n('Reeds')})"), ("#8A3FA8", "camera views 1-5")]
o.append(f'<text x="{lx}" y="{ly+6}" font-size="16" font-weight="bold" fill="#3A3226">Legend</text>')
for i, (c, t) in enumerate(rows):
    o.append(f'<circle cx="{lx+8}" cy="{ly+32+i*24}" r="7" fill="{c}" stroke="#555"/><text x="{lx+24}" y="{ly+37+i*24}" font-size="14" fill="#3A3226">{t}</text>')
# height section along the walk
sy = ly + 330
o.append(f'<text x="{lx}" y="{sy}" font-size="16" font-weight="bold" fill="#3A3226">Heights along the walk</text>')
prof = [(0, L0, "gate"), (62, L0, "ford"), (84, L0, ""), (108, L1, "terrace"), (150, L1, ""), (168, L2, ""), (190, L2, "oak"), (222, L2, ""), (234, SPUR, "view")]
sx, base, k = 1.22, sy + 118, 2.0
o.append('<polyline fill="#94BF6B" stroke="#3A3226" stroke-width="2" points="' + f"{lx},{base} " + " ".join(f"{lx+a*sx:.0f},{base-b*k:.0f}" for a, b, _ in prof) + f" {lx+234*sx:.0f},{base}" + '"/>')
for a, b, t in prof:
    if t: o.append(f'<text x="{lx+a*sx:.0f}" y="{base-b*k-8:.0f}" font-size="12" text-anchor="middle" fill="#3A3226">{t} {b:.0f}</text>')
for i, t in enumerate(["Gate to viewpoint: about 250 studs,", "16 s at 16 studs/s. On the way: oak reveal,", "slimes, ford, ramp, wolves, steps, oak,", "viewpoint."]):
    o.append(f'<text x="{lx}" y="{base+34+i*18}" font-size="13" fill="#3A3226">{t}</text>')
vy = pz(Z1) + 62
o.append(f'<text x="{px(X0)}" y="{vy}" font-size="17" font-weight="bold" fill="#3A3226">Five views: close / middle / landmark / far</text>')
for i, v in enumerate(VIEWS, 1):
    y = vy + 30 + (i - 1) * 40
    o.append(f'<circle cx="{px(X0)+11}" cy="{y-5}" r="11" fill="#8A3FA8"/><text x="{px(X0)+11}" y="{y}" font-size="13" font-weight="bold" fill="#fff" text-anchor="middle">{i}</text>'
             f'<text x="{px(X0)+32}" y="{y-6}" font-size="13.5" fill="#3A3226"><tspan font-weight="bold">Close:</tspan> {v["foreground"]}. <tspan font-weight="bold">Middle:</tspan> {v["middle"]}.</text>'
             f'<text x="{px(X0)+32}" y="{y+11}" font-size="13.5" fill="#3A3226"><tspan font-weight="bold">Landmark:</tspan> {v["landmark"]}. <tspan font-weight="bold">Far:</tspan> {v["far"]}.</text>')
o.append("</svg>")
open(os.path.join(HERE, "meadow_slice_top.svg"), "w").write("\n".join(o))
L = sum(math.hypot(PATH[i+1][0]-PATH[i][0], PATH[i+1][1]-PATH[i][1]) for i in range(len(PATH)-1))
print("total", len(ITEMS), "path length %.0f" % L); print(json.dumps(COUNT, indent=0, sort_keys=True))

# ---------------------------------------------------------------- height field (terrain only; cliff meshes, spur and stones sit on it)
import struct
def path_at(x, z):
    best = (1e9, 0)
    for i in range(len(PATH) - 1):
        (ax, az), (bx, bz) = PATH[i], PATH[i + 1]
        t = max(0, min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2)))
        d = math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az))
        if d < best[0]: best = (d, PATH_Y[i] + (PATH_Y[i + 1] - PATH_Y[i]) * t)
    return best
def height(x, z):
    if abs(line_dist(x, z, BROOK["pts"])) < 2 and (inside(x, z, HILL) or x < X0): return BROOK["bed"]
    if x > -208 and -48 < z < -17: return L0                                    # gate passage
    if x > -208 and abs(z + 100) < 4: return STREAM["bed"]                      # stream leaves through a cleft
    if z > -17: return 18.0
    if x < -363: return 45.0
    if z < -173: return 45.0 if x < -296 else 30.0
    if x > -208: return 30.0 if z < -117 else 16.0 if z < -62 else 18.0
    hill, terr = inside(x, z, HILL), inside(x, z, TERRACE)
    h = L2 if hill else L1 if terr else L0
    if not hill and not terr:
        d = math.hypot(x - POOL["x"], z - POOL["z"])
        if d < POOL["r"] + 3: return POOL["bed"] if d < POOL["r"] - 4 else POOL["bed"] + (L0 - POOL["bed"]) * (d - POOL["r"] + 4) / 7
        d = line_dist(x, z, STREAM["pts"])
        if d < 5.5: return STREAM["bed"] if d < 2 else STREAM["bed"] + (L0 - STREAM["bed"]) * (d - 2) / 3.5
    d, py = path_at(x, z)
    on_climb = abs(py - h) > 0.3 and (hill or terr or py <= L1)
    if on_climb and d < 7 and not (hill is False and py > 26):
        py = min(py, 40)
        return py if d < 4.5 else py + (h - py) * (d - 4.5) / 2.5
    calm = min(1, max(0, min(d - 4, math.hypot(x - SLIMES["x"], z - SLIMES["z"]) - SLIMES["r"], math.hypot(x - WOLVES["x"], z - WOLVES["z"]) - WOLVES["r"],
                              edge_dist(x, z, HILL) - 3, edge_dist(x, z, TERRACE) - 3, math.hypot(x - OAK[0], z - OAK[1]) - 14) / 8))
    return h + calm * (0.9 * math.sin(x / 9.0 + z / 17.0) + 0.7 * math.sin(z / 8.0 - x / 21.0))
GX, GZ, ST = -372, -182, 2
nx, nz = 89, 89                                                                 # x -372..-196, z -182..-6
grid = [[height(GX + i * ST, GZ + j * ST) for i in range(nx)] for j in range(nz)]
hd = ("{'descr': '<f4', 'fortran_order': False, 'shape': (%d, %d), }" % (nz, nx)); hd += " " * (63 - (10 + len(hd)) % 64) + "\n"
with open(os.path.join(HERE, "meadow_slice_height.npy"), "wb") as f:
    f.write(b"\x93NUMPY\x01\x00" + struct.pack("<H", len(hd)) + hd.encode()); [f.write(struct.pack("<%df" % nx, *row)) for row in grid]
prev, worst = None, (0, 0, 0)
for i in range(len(PATH) - 1):                                                  # steepest step along the walk, ford excluded
    for k in range(20):
        t = k / 20; x, z = PATH[i][0] + (PATH[i+1][0] - PATH[i][0]) * t, PATH[i][1] + (PATH[i+1][1] - PATH[i][1]) * t
        if line_dist(x, z, STREAM["pts"]) < 6 or math.hypot(x - SPUR_AT[0], z - SPUR_AT[1]) < 7: prev = None; continue   # stones and spur mesh
        y = height(x, z)
        if prev: worst = max(worst, (math.degrees(math.atan2(abs(y - prev[2]), math.hypot(x - prev[0], z - prev[1]))), round(x), round(z)))
        prev = (x, z, y)
print("grid min/max %.1f %.1f, steepest slope on the path:" % (min(map(min, grid)), max(map(max, grid))), worst)

# ---------------------------------------------------------------- checks
bad = []
for it in ITEMS:
    if it["group"] in ("backdrop", "ford", "spur_top"): continue
    k, (x, _, z), sc = it["kit"], it["pos"], it["scale"]
    r = CANOPY.get(k, 0) * sc
    if line_dist(x, z, PATH) < (2.5 if not k.startswith("Cliff") else 5) and k != "CliffSpur" and it["group"] != "cliff_hill_falls": bad.append(("path", it["id"], x, z))
    for c in (SLIMES, WOLVES):
        if math.hypot(x - c["x"], z - c["z"]) < c["r"] + r * 0.6: bad.append(("ring", it["id"], x, z))
    if k in CANOPY and math.hypot(x - OAK[0], z - OAK[1]) < 28: bad.append(("oak", it["id"], x, z))
    if k in CANOPY and it["group"] != "loner":
        for i, (a, b) in enumerate(CORRIDORS):
            if seg_dist(x, z, a, b) < r: bad.append((f"view line {i}", it["id"], x, z))
print("problems:", bad or "none")
print("slime ring to wolf ring: %.0f" % (math.hypot(SLIMES["x"] - WOLVES["x"], SLIMES["z"] - WOLVES["z"]) - SLIMES["r"] - WOLVES["r"]), "studs, inside", len([i for i in ITEMS if i["group"] != "backdrop"]), "backdrop", len([i for i in ITEMS if i["group"] == "backdrop"]))
print("triangle budget:", TRIS)
