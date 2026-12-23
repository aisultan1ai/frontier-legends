"""Greenhaven round wall (plan v4, owner-approved 2026-12-16): regular 20-gon round the obelisk, circumradius 231,
corners at 9 + 18k deg (clockwise from north = -Z), the 4 axis sides carry the portal gates (26 wide, centred).
Kit: Segment16/8/4 (straight, pivot = centre of the piece on the wall centre line, ground y 2, LookVector = outside),
Bend pier 4.4 x 4.6 at plain corners, TowerRound (r 4.6) at the 3 free diagonals + the 8 corners flanking the gates.
Writes concepts/25-town/walls/WALL-PLACEMENT-v3.md and wall_plan_v3.json."""
import json, math, os

C = (-230.0, 230.0)
Y = 2.0
N, R = 20, 231.0
APO = R * math.cos(math.pi / N)
HALF = R * math.sin(math.pi / N)             # half side
GATE_HALF = 13.0                             # gate 26 wide, wall butts at +-13 ...
GATE_TUCK = 2.0                              # ... and may run up to 2 into the pylon
# how far from the corner (along the side) a wall end may stop and still be covered by the corner piece
END = {"Bend": (0.5, 2.2), "TowerRound": (1.0, 3.8)}   # Bend 4.4 along; round tower r 4.6, wall half-thickness 1.5
GATES = {0: ("Portal_Meadow", "N"), 90: ("Portal_Forest", "E"), 180: ("Portal_Ruins", "S"), 270: ("Portal_Iron", "W")}
VIEWPOINT_CORNER = 45                        # H: keep the NE run free of towers (Viewpoint platform)


def pt(bearing, r):
    a = math.radians(bearing)
    return (C[0] + r * math.sin(a), C[1] - r * math.cos(a))


def yaw_out(bearing):                        # CFrame.Angles(0, yaw, 0) LookVector = outward at this bearing
    return round(-((bearing + 180) % 360 - 180), 3)


corners = [9 + 18 * k for k in range(N)]
gate_adjacent = {g + s for g in GATES for s in (-9, 9)}
kind = {}
for c in corners:
    cc = c % 360
    if cc in {g % 360 for g in gate_adjacent} or (cc in (135, 225, 315)):
        kind[cc] = "TowerRound"
    else:
        kind[cc] = "Bend"
assert kind[VIEWPOINT_CORNER] == "Bend"

pieces = []
for c in corners:
    x, z = pt(c, R)
    pieces.append({"piece": kind[c], "pos": [round(x, 3), Y, round(z, 3)], "yaw": yaw_out(c), "at": "corner %d" % c})


def fill(L_min, L_max, target):
    """Pick a multiple of 4 within [L_min, L_max], nearest to target."""
    best = None
    for n in range(1, 40):
        L = 4 * n
        if L_min - 1e-6 <= L <= L_max + 1e-6 and (best is None or abs(L - target) < abs(best - target)):
            best = L
    if best is None:
        raise SystemExit("no fit for %.2f..%.2f" % (L_min, L_max))
    return best


def sizes_for(L):
    n4 = L // 4
    s = [16] * (n4 // 4)
    rem = n4 % 4
    if rem >= 2:
        s.append(8); rem -= 2
    s += [4] * rem
    if len(s) > 2:                            # fillers in the middle, full segments at the ends
        big = [v for v in s if v == 16]; small = [v for v in s if v < 16]
        h = len(big) // 2
        s = big[:h] + small + big[h:]
    return s


def lay(side_b, u0, sizes, tag):
    a = math.radians(side_b)
    n = (math.sin(a), -math.cos(a)); t = (math.cos(a), math.sin(a))
    u = u0
    for s in sizes:
        m = u + s / 2
        x = C[0] + APO * n[0] + m * t[0]; z = C[1] + APO * n[1] + m * t[1]
        pieces.append({"piece": "Segment%d" % s, "pos": [round(x, 3), Y, round(z, 3)], "yaw": yaw_out(side_b),
                       "at": "side %d %s" % (side_b, tag)})
        u += s
    return u


report = []
for k in range(N):
    b = 18 * k                                # side middle bearing; corners at b - 9 (start, u = -HALF) and b + 9
    k0, k1 = kind[(b - 9) % 360], kind[(b + 9) % 360]
    d0, d1 = END[k0], END[k1]
    if b in GATES:
        # left run: from the start corner to the gate's left butt (-13, may tuck to -11)
        Lmin = (HALF - d0[1]) - GATE_HALF
        Lmax = (HALF - d0[0]) - (GATE_HALF - GATE_TUCK)
        L = fill(Lmin, Lmax, (Lmin + Lmax) / 2)
        # place so the run ends inside the pylon by the same tuck as it starts inside the corner piece, within limits
        lo, hi = -HALF + d0[0], -HALF + d0[1]          # allowed start
        elo, ehi = -GATE_HALF, -GATE_HALF + GATE_TUCK  # allowed end
        s_lo, s_hi = max(lo, elo - L), min(hi, ehi - L)
        start = (s_lo + s_hi) / 2
        end = lay(b, start, sizes_for(L), "left of %s" % GATES[b][0])
        report.append((b, "left", L, start + HALF, end + GATE_HALF))
        # right run: mirror
        lo, hi = HALF - d1[1], HALF - d1[0]            # allowed end
        slo, shi = GATE_HALF - GATE_TUCK, GATE_HALF     # allowed start
        Lmin = (HALF - d1[1]) - GATE_HALF
        Lmax = (HALF - d1[0]) - (GATE_HALF - GATE_TUCK)
        L = fill(Lmin, Lmax, (Lmin + Lmax) / 2)
        st_lo, st_hi = max(slo, lo - L), min(shi, hi - L)
        start = (st_lo + st_hi) / 2
        end = lay(b, start, sizes_for(L), "right of %s" % GATES[b][0])
        report.append((b, "right", L, GATE_HALF - start, HALF - end))
        x, z = pt(b, APO)
        pieces.append({"piece": GATES[b][0], "pos": [round(x, 3), Y, round(z, 3)], "yaw": yaw_out(b),
                       "at": "gate %s, side %d" % (GATES[b][1], b)})
    else:
        lo, hi = -HALF + d0[0], -HALF + d0[1]
        elo, ehi = HALF - d1[1], HALF - d1[0]
        L = fill(elo - hi, ehi - lo, 2 * HALF - (sum(d0) + sum(d1)) / 2)
        st_lo, st_hi = max(lo, elo - L), min(hi, ehi - L)
        start = (st_lo + st_hi) / 2
        end = lay(b, start, sizes_for(L), "")
        report.append((b, "full", L, start + HALF, HALF - end))

counts = {}
for p in pieces:
    counts[p["piece"]] = counts.get(p["piece"], 0) + 1
OUT = "/Users/aisultanaikyn/Desktop/frontier-legends/concepts/25-town/walls"
json.dump({"centre": C, "circumradius": R, "apothem": round(APO, 3), "side": round(2 * HALF, 3), "corners_deg": corners,
           "corner_kind": kind, "counts": counts, "pieces": pieces,
           "runs": [{"side": b, "run": w, "length": L, "corner_gap": round(g0, 3), "end_gap": round(g1, 3)}
                    for b, w, L, g0, g1 in report]}, open(os.path.join(OUT, "wall_plan_v3.json"), "w"), indent=1)

md = ["# Greenhaven round wall: placement v3 (plan v4, round town)", "",
      "Generated by G (`wall_plan_v3.py`, 2026-12-16). Supersedes WALL-PLACEMENT-v2.md and the v1 list.", "",
      "- Regular 20-gon round the obelisk (%.0f, %.0f): circumradius %.0f, apothem %.1f, side %.2f." % (C[0], C[1], R, APO, 2 * HALF),
      "- Corners at 9, 27, 45 ... deg clockwise from north (-Z). Gates sit centred on the N / E / S / W sides.",
      "- Every piece: ground y %.0f, pivot on the wall centre line, `CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0)`,"
      " LookVector = outside." % Y,
      "- Corners: TowerRound at the 8 corners flanking the gates and the diagonals 135 / 225 / 315; Bend pier at the rest."
      " The NE corner (45) stays a Bend, so the Viewpoint run has no tower.",
      "- No Berm16: the landscape heightmap meets the wall foot instead.",
      "- S gate: set PrimaryPart = PortalSurface (DungeonEntrance).", "",
      "## Counts", "", "| Piece | Count |", "|---|---|"]
for k_, v in sorted(counts.items()):
    md.append("| %s | %d |" % (k_, v))
md += ["", "Wall pieces only (no gates): %d." % sum(v for k_, v in counts.items() if not k_.startswith("Portal")), "",
       "## Runs (how far each run's ends sit inside the corner piece / gate pylon)", "",
       "| Side | Run | Length | Start inside corner/pylon | End inside corner/pylon |", "|---|---|---|---|---|"]
for b, w, L, g0, g1 in report:
    md.append("| %d | %s | %d | %.2f | %.2f |" % (b, w, L, g0, g1))
md += ["", "Corner piece: a gap value is the distance from the corner point back to the wall end (Bend covers 0.5-2.2,"
       " round tower 1.0-3.8). Gate: the distance the wall runs into the 26-wide gate past its butt line (0-2).", "",
       "## Pieces", "", "| # | Piece | x | y | z | yaw | where |", "|---|---|---|---|---|---|---|"]
for i, p in enumerate(pieces, 1):
    x, y, z = p["pos"]
    md.append("| %d | %s | %.3f | %.0f | %.3f | %g | %s |" % (i, p["piece"], x, y, z, p["yaw"], p["at"]))
open(os.path.join(OUT, "WALL-PLACEMENT-v3.md"), "w").write("\n".join(md) + "\n")
print(counts)
for r in report:
    print("side %3d %-5s L %d gaps %.2f / %.2f" % r)
