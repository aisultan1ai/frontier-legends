"""Placement of nature kit v3 on layout v5, without Blender (coordinator, 2026-12-24).

Same rules as build() in tools/blender/nature_slice_h.py: every piece is fitted to H's target size, cliffs reach the
ground level above them, plants sit a little in the ground. Writes studio/kit-placement.json for 14/15-kit-*.lua.

    python place_kit.py

Row: [piece, id, group, x, y, z, yaw, sx, sy, sz, sink]. sink >= 0: snap to the terrain by ray, then lower by sink;
-1: y is final; -2: snap to the viewpoint rock. yaw already holds the 180 degrees the GLB import needs.
"""
import collections
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
D = json.load(open(os.path.join(HERE, "meadow_slice_layout.json"), encoding="utf-8"))
M = json.load(open(os.path.join(ROOT, "models", "nature-v3", "kit", "manifest.json"), encoding="utf-8"))
MAP = {"TreeOakS": "OakS", "TreeOakM": "OakM", "TreeOakL": "OakL", "TreeBirchS": "BirchS", "TreeBirchM": "BirchM",
       "TreeBirchL": "BirchL", "TreePineS": "FirS", "TreePineM": "FirM", "TreePineL": "FirL", "BushRound": "BushRound",
       "BushBerry": "BushFlower", "BushLow": "BushLow", "BoulderA": "BoulderC", "BoulderB": "BoulderB",
       "BoulderC": "BoulderA", "BoulderD": "BoulderD", "GrassShort": "GrassC", "GrassTall": "GrassA",
       "GrassSeed": "GrassB", "FlowerWhite": "FlowersDaisy", "FlowerYellow": "FlowersButtercup",
       "FlowerBlue": "FlowersBlue", "FlowerPink": "FlowersPink", "Reeds": "Reeds", "CliffTall": "CliffTall",
       "CliffWallA": "CliffWall", "CliffWallB": "CliffWallB", "CliffCorner": "CliffCorner", "CliffSpur": "CliffSpur",
       "Waterfall": "Waterfall", "GiantOak": "GiantOak"}
CLIFF_TOP = {"cliff_hill_south": 36.0, "cliff_hill_falls": 36.0, "cliff_hill_terrace": 36.0, "cliff_terrace": 16.0,
             "gateway": 18.0}
FALL_OUT, LIP_Y, WATER = 5.5, 35.5, D["levels"]["water"]


def dims(piece):
    ps = M[piece]["parts"]
    return [max(p["min"][a] + p["size"][a] for p in ps) - min(p["min"][a] for p in ps) for a in range(3)]


def cliff_top(it):
    note = it.get("note", "")
    if "rises about" in note:
        ws = note.split()
        return float(ws[ws.index("y") + 1].rstrip(";")) + float(ws[ws.index("about") + 1])
    if it["kit"] == "CliffSpur":
        return it["pos"][1]
    return CLIFF_TOP[it["group"]]


spur = next(i for i in D["items"] if i["kit"] == "CliffSpur")["pos"]
rows, tris = [], 0
for it in D["items"]:
    k, sc, (x, y, z) = it["kit"], it.get("scale", 1.0), it["pos"]
    piece = MAP[k]
    if it["group"] == "backdrop" and piece + "_far" in M:
        piece += "_far"
    dx, dy, dz = dims(piece)
    w, h, d = (float(v) for v in D["kit"][k]["size"].split("x"))
    yaw, sink = it["yaw"], -1.0
    if k == "Waterfall":
        a = math.radians(yaw)
        x, z, y, s = x - math.sin(a) * FALL_OUT, z - math.cos(a) * FALL_OUT, WATER - 0.4, (1, 1, 1)
    elif k == "GiantOak":
        s, sink = (h / dy * sc,) * 3, 1.0
    elif k.startswith("Cliff"):
        top = LIP_Y - 0.6 if it["id"] == "CliffTall_004" else cliff_top(it) + 0.4   # 004: the brook spills over it
        y = top - h * sc if k == "CliffSpur" else y
        s = (w / dx * sc, (top - y) / dy, d / dz * sc)
    elif k.startswith("Boulder"):
        s = (w / dx * sc, h / dy * sc, d / dz * sc)
        sink = -1.0 if it["group"] == "ford" else 0.22 * h * sc
    else:
        s = (h / dy * sc,) * 3
        sink = 0.4 if k.startswith("Tree") else 0.3 if k.startswith("Bush") else 0.06
        if k == "Reeds":
            sink = 0.06
        if (k.startswith("Grass") or k.startswith("Flower")) and math.hypot(x - spur[0], z - spur[2]) < 7:
            sink = -2.0
    tris += M[piece]["tris"]
    rows.append([piece, it["id"], it["group"], round(x, 3), round(y, 3), round(z, 3), round((yaw + 180) % 360, 2),
                 *(round(v, 4) for v in s), round(sink, 3)])

kit = {}
for name in sorted({r[0] for r in rows}):
    kit[name] = {"id": M[name]["assetId"], "parts": {p["part"]: [p["roblox"].split()[0].rstrip(","), p["collision"],
                 p["roblox"]] for p in M[name]["parts"]}}
json.dump({"kit": kit, "rows": rows}, open(os.path.join(HERE, "studio", "kit-placement.json"), "w"),
          separators=(",", ":"))
print(len(rows), "pieces,", tris, "triangles,", len(kit), "models")
print({k: v["parts"] for k, v in kit.items() if k in ("OakL", "Waterfall", "GiantOak", "BoulderB", "GrassA")})
print("scale range", {n: (min(min(r[7:10]) for r in rows if r[0] == n), max(max(r[7:10]) for r in rows if r[0] == n))
                      for n in kit})
print(collections.Counter(r[10] == -2 for r in rows))
