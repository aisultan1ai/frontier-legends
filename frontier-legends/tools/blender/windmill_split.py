"""Windmill v2 for C's spinner (tag Spin): the town Windmill split into a static Body and a rotating Sails part.

    blender --background --factory-startup --python tools/blender/windmill_split.py -- concepts/25-town/props --export models/town/props

Same geometry as town_outer_props.piece_windmill (5 solid sails, terracotta cap). The sails (hub, 5 spars, 5 cloths)
become one MeshPart "Sails"; everything else (tower, cap, axle stub, door) is "Body". Manifest Windmill2.json gives both
parts' centres plus the hub: the rotation axis runs through Hub along the model's LookVector (Roblox -Z), so the
staged "Sails" Model gets WorldPivot = CFrame.new(Hub) (LookVector -Z) and Axis "Z".
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_outer_props as P  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

TL, K, L, W = P.TL, P.K, P.L, P.W
HUB = Vector((0.0, 6.6 + 0.35, 25.0))   # piece_windmill: hub_y 6.6, hub_z 25; the sail plane sits at hub_y + 1.0..1.7


def main(out_dir):
    W.add_grass_colour()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L.reset(29)
    K.PAL["moss"] = K.L.C(96, 124, 64)
    sc = TL.Scene()
    P.piece_windmill(sc)
    painted = TL.finish(sc)
    body, sails = [], []
    for ob, _, _ in painted:
        nm = ob.name.split(".")[0]
        (sails if nm in ("spar", "sail", "hub") else body).append(ob)
    b = L.join(body, "Body")
    s = L.join(sails, "Sails")
    b.name = b.data.name = "Body"
    s.name = s.data.name = "Sails"
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "Windmill2.glb")
    L.export([b, s], path, "Windmill2")
    parts = {}
    for ob in (b, s):
        mn, mx = L.bbox([ob])
        parts[ob.name] = {"tris": len(ob.data.polygons), "centre": TL.rbx((mn + mx) / 2),
                          "size": [round(mx.x - mn.x, 3), round(mx.z - mn.z, 3), round(mx.y - mn.y, 3)]}
    coll = [{"name": nm, "pos": TL.rbx(c), "right": TL.rbx(ux), "up": TL.rbx(uz),
             "size": [round(sx, 3), round(sz, 3), round(sy, 3)]} for nm, c, (ux, uy, uz), (sx, sy, sz) in sc.coll]
    man = {"model": "Windmill2", "file": "Windmill2.glb", "parts": parts, "hub": TL.rbx(HUB),
           "spin": {"tag": "Spin", "target": "Sails Model, WorldPivot = CFrame.new(hub)", "Axis": "Z", "RPM": 4},
           "collision": coll, "spots": {k: TL.rbx(Vector(v)) for k, v in sc.spots.items()},
           "tris": sum(p["tris"] for p in parts.values())}
    json.dump(man, open(os.path.join(out_dir, "Windmill2.json"), "w"), indent=1)
    print("EXPORT Windmill2", json.dumps({k: v["tris"] for k, v in parts.items()}), "hub", man["hub"])


if __name__ == "__main__":
    main(P.EXPORT or os.path.abspath("models/town/props"))
