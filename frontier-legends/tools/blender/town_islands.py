"""Greenhaven near floating islands (round town v4): 3 small sky islands with waterfalls, preview first.

    blender --background --factory-startup --python tools/blender/town_islands.py -- concepts/25-town/islands
    ISL_EXPORT=models/town/islands blender --background --factory-startup --python tools/blender/town_islands.py -- concepts/25-town/islands

Export: one GLB per island (rock, grass top and trees joined, vertex colours; pivot = rim centre) plus Islands.json with
the world pivot and the HorizonVfx anchors (<Name>_Waterfall with Top / Bottom, <Name>_Clouds) in Roblox world space.

Placement rules (H / coordinator, 2026-12-16): the N side between the N and E avenues, 150-400 studs beyond the wall
(r 380-630 from the obelisk), kept off the obelisk -> gate lines, everything below about y 120 except the hero island A, which v3 (in-game
review) raises to a top of about y 250 so its fall clears the plaza roofs from the spawn. The falls are short
(they fade into a cloud skirt high above the land; nothing lands in the fields). Same look as the horizon islands.
Each island will be its own Model (tag HorizonBob), waterfall / cloud anchors tagged HorizonVfx, no collision.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import town_landscape as LS  # noqa: E402  (imports town_horizon, which parses the out dir)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

HZ, TL, L = LS.HZ, LS.TL, LS.L
INFO = {}

# name, bearing (deg), r from the obelisk, underside of the rim (local z = Roblox y - 2), radius, seed, fall length
NEAR = [
    ("SkyIslandA", 32.0, 360.0, 208.0, 60.0, 31, 100.0),   # hero v3: raised so the fall clears the plaza roofs
    ("SkyIslandB", 60.0, 560.0, 92.0, 22.0, 32, 30.0),
    ("SkyIslandC", 16.0, 610.0, 64.0, 14.0, 33, 0.0),
]
VIEWS = [
    ("plaza", (-190, 7, 262), 28, 11),
    ("avenue-N", (-230, 7, 130), 22, 13),
    ("gate-N", (-230, 26, -10), 48, 10),
    ("viewpoint", (-85, 27, 85), 18, 22),
]


def near_island(name, a, R, z, rad, seed, fall):
    r = random.Random(seed)
    d = HZ.radial(a)
    c = d * R
    prof = [(rad * 0.12, -rad * 1.15), (rad * 0.42, -rad * 0.82), (rad * 0.7, -rad * 0.45), (rad * 0.94, -rad * 0.14),
            (rad, 0.0)]
    hero = rad > 40
    rock = L.lathe("isl", prof, 14, cap_top=True, t="islA_rock" if hero else "isl_rock")
    bm = bmesh.new()
    bm.from_mesh(rock.data)
    for v in bm.verts:
        if v.co.z < -1:
            k = 1 + r.uniform(-0.18, 0.18)
            v.co.x *= k
            v.co.y *= k
            v.co.z *= 1 + r.uniform(-0.12, 0.12)
    bm.to_mesh(rock.data)
    bm.free()
    L.transform(rock, Matrix.Translation((c.x, c.y, z)))
    if hero:   # v3: a thicker grass lip that overhangs the rock, so the green reads from below
        parts = [rock, L.blob("top", (c.x, c.y, z + rad * 0.05), rad * 1.1, scale=(1.0, 1.0, 0.26), subdiv=2, rng=r,
                              rough=0.05, t="isl_top"),
                 L.lathe("lip", [(rad * 1.1, z + 1.5), (rad * 1.0, z - rad * 0.08), (rad * 0.9, z - rad * 0.12)], 20,
                         phase=0.1, cap_bottom=False, cap_top=False, t="islA_lip")]
        L.transform(parts[-1], Matrix.Translation((c.x, c.y, 0)))
    else:
        parts = [rock, L.blob("top", (c.x, c.y, z + rad * 0.04), rad * 1.04, scale=(1.0, 1.0, 0.2), subdiv=2, rng=r,
                              rough=0.05, t="isl_top")]
    for k in range(max(2, int(rad / 4)) if not hero else 13):
        th = r.uniform(0, 2 * math.pi) if not hero else 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / 13
        rr = rad * (r.uniform(0.1, 0.7) if not hero else (r.uniform(0.55, 0.85) if k % 3 else r.uniform(0.15, 0.45)))
        tp = c + Vector((math.cos(th), math.sin(th), 0)) * rr
        hh = rad * (r.uniform(0.3, 0.42) if not hero else r.uniform(0.45, 0.62))
        parts.append(TL.cyl("it", (tp.x, tp.y, z + rad * 0.12), hh * 0.06, hh * 0.55, "trunk", segs=5))
        parts.append(L.blob("ic", (tp.x, tp.y, z + rad * 0.12 + hh * 0.66), hh * 0.38, scale=(1, 1, 0.85), subdiv=1,
                            rng=r, rough=0.12, t="isl_tree"))
    top_z = max(max((v.co.z for v in ob.data.vertices), default=0) for ob in parts)
    rng = random.Random(seed)
    for ob in parts:
        L.paint(ob, lambda cc, n, tg: paint_a(cc, n, tg, z), rng, var=0.025)
    ob = L.join(parts, name)
    ob.data.materials.clear()
    ob.data.materials.append(TL.vc_material(name + "_m"))
    fx = []
    if fall > 0:
        th = math.atan2(-d.y, -d.x) + 0.45           # town-facing rim, a little to one side
        rim = c + Vector((math.cos(th), math.sin(th), 0)) * rad * 0.98
        top = rim + Vector((0, 0, z + 1))
        bot = top + Vector((math.cos(th), math.sin(th), 0)) * rad * 0.06 + Vector((0, 0, -fall))
        side = Vector((-math.sin(th), math.cos(th), 0)) * rad * 0.07
        bm = bmesh.new()
        q = [top - side, top + side, bot + side * 1.6, bot - side * 1.6]
        bm.faces.new([bm.verts.new(v) for v in q])
        fx.append(("fall", bm, (226, 242, 255), 0.75))
        INFO.setdefault(name, {}).update(fall_top=top.copy(), fall_bot=bot.copy(), side=side.copy())
        # cloud skirt where the fall fades out
        bm2 = bmesh.new()
        for k in range(4):
            bmesh.ops.create_icosphere(bm2, subdivisions=1, radius=min(rad, 30) * r.uniform(0.18, 0.26),
                                       matrix=Matrix.Translation(bot + Vector((r.uniform(-1, 1) * rad * 0.25,
                                                                               r.uniform(-1, 1) * rad * 0.25,
                                                                               r.uniform(-2, 3)))))
        fx.append(("mist", bm2, (246, 248, 252), 0.55))
    # cloud wisps under the island
    bm3 = bmesh.new()
    for k in range(3):
        a3 = r.uniform(0, 2 * math.pi)
        p = c + Vector((math.cos(a3), math.sin(a3), 0)) * rad * 0.8 + Vector((0, 0, z - rad * 0.55))
        bmesh.ops.create_icosphere(bm3, subdivisions=1, radius=rad * 0.3,
                                   matrix=Matrix.Translation(p) @ Matrix.Diagonal((1.8, 1.0, 0.45, 1.0)))
    # (wisps stay proportional; the skirt under the fall is capped so it reads as spray, not a boulder)
    fx.append(("wisp", bm3, (250, 250, 255), 0.4))
    for kind, b, col, alpha in fx:
        import bpy
        me = bpy.data.meshes.new(name + "_" + kind)
        b.to_mesh(me)
        b.free()
        o = bpy.data.objects.new(name + "_" + kind, me)
        bpy.context.scene.collection.objects.link(o)
        m = bpy.data.materials.new(name + kind)
        m.use_nodes = True
        bs = m.node_tree.nodes["Principled BSDF"]
        bs.inputs["Base Color"].default_value = (*TL.srgb_lin(col), 1)
        bs.inputs["Emission Color"].default_value = (*TL.srgb_lin(col), 1)
        bs.inputs["Emission Strength"].default_value = 0.4
        bs.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except AttributeError:
            m.blend_method = "BLEND"
        o.data.materials.append(m)
        o.visible_shadow = False
    INFO.setdefault(name, {}).update(c=c.copy(), z=z, rad=rad, top=top_z)
    print("ISLAND", name, "world", [round(c.x + LS.CX, 1), round(z + 2, 1), round(-c.y + LS.CZ, 1)],
          "top y", round(top_z + 2, 1), "fall", fall)
    return top_z + 2


def paint_a(c, n, tg, z):
    """Hero island A v3 (in-game review): mid grey-brown rock with lighter strata and a lighter underside so it never
    goes black in shadow; a green lip round the rim. Everything else uses the horizon painter."""
    if tg == "islA_rock":
        dz = z - c.z
        band = int(math.floor((dz + 3) / 9.0)) % 3
        col = (C(156, 140, 120), C(180, 162, 138), C(146, 132, 114))[band]
        if n.z < -0.25:      # underside: lifted, a touch cooler
            col = L.mix(col, C(176, 168, 158), min(1.0, (-n.z - 0.25) * 1.6))
        return L.shade(col, 0.92 + 0.12 * max(0.0, n.z))
    if tg == "islA_lip":
        return C(118, 158, 74) if n.z > -0.3 else C(104, 140, 66)
    return HZ.paint_fn(c, n, tg)


C = L.C


def build_islands():
    tops = [near_island(*row) for row in NEAR]
    assert 230 <= tops[0] <= 262 and max(tops[1:]) <= 122, tops   # hero A v3: top 230-260 (coordinator, in-game review)
    for name, a, R, *_ in NEAR:
        for g in LS.GATES.values():
            assert abs(LS.adiff(a, g)) > 12, (name, a, g)
        assert 330 <= R <= 630, (name, R)


def rbw(v):
    """Blender (obelisk-relative) -> Roblox world."""
    return [round(v.x + LS.CX, 3), round(v.z + 2, 3), round(-v.y + LS.CZ, 3)]


def export_islands(out_dir):
    import bpy
    import json
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_islands()
    man = {"note": "Near sky islands (G, round town v4). Each is a Model tagged HorizonBob, ModelStreamingMode Persistent, "
                   "no collision; pivot = rim centre (pivot_world); anchors are HorizonVfx parts in Roblox world space, "
                   "children of the island Model so they bob with it.", "islands": []}
    for name, a, R, z, rad, seed, fall in NEAR:
        I = INFO[name]
        ob = bpy.data.objects[name]
        piv = Vector((I["c"].x, I["c"].y, z))
        L.transform(ob, Matrix.Translation(-piv))
        path = os.path.join(out_dir, name + ".glb")
        L.export([ob], path, name)
        mn, mx = L.bbox([ob])
        e = {"name": name, "file": name + ".glb", "tris": len(ob.data.polygons), "pivot_world": rbw(piv),
             "bbox_min": [round(mn.x, 3), round(mn.z, 3), round(-mx.y, 3)],
             "bbox_max": [round(mx.x, 3), round(mx.z, 3), round(-mn.y, 3)],
             "bob": {"Amplitude": 3.0 if rad > 40 else 4.0, "Period": 11.0 if rad > 40 else 9.0}, "anchors": []}
        if fall > 0:
            t, b, sd = I["fall_top"], I["fall_bot"], I["side"]
            up = (t - b).normalized()
            right = sd.normalized()
            e["anchors"].append({"name": name + "_Waterfall", "effect": "Waterfall", "side": "N",
                                 "color": [230, 245, 255], "pos": rbw((t + b) / 2),
                                 "right": [round(right.x, 4), round(right.z, 4), round(-right.y, 4)],
                                 "up": [round(up.x, 4), round(up.z, 4), round(-up.y, 4)],
                                 "size": [round(sd.length * 2.6, 2), round((t - b).length, 2), 1.0],
                                 "attachments": {"Top": rbw(t), "Bottom": rbw(b)}})
        cc = piv + Vector((0, 0, -rad * 0.45))
        e["anchors"].append({"name": name + "_Clouds", "effect": "Clouds", "side": "N", "color": [250, 250, 255],
                             "pos": rbw(cc), "right": [1, 0, 0], "up": [0, 1, 0],
                             "size": [round(rad * 3.2, 1), round(rad * 0.7, 1), round(rad * 3.2, 1)],
                             "attachments": {}})
        man["islands"].append(e)
        print("EXPORT", name, e["tris"], e["pivot_world"], [x["name"] for x in e["anchors"]])
    json.dump(man, open(os.path.join(out_dir, "Islands.json"), "w"), indent=1)


if __name__ == "__main__" and os.environ.get("ISL_EXPORT"):
    os.makedirs(os.environ["ISL_EXPORT"], exist_ok=True)
    export_islands(os.environ["ISL_EXPORT"])
elif __name__ == "__main__":
    F = LS.build_fields()
    feats = LS.features(F)
    LS.render(F, feats, extra=build_islands, views=VIEWS, prefix="islands")
