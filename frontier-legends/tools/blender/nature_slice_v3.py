"""Meadow benchmark slice on H's layout v2, rebuilt with nature kit v3 (leaf-card crowns, giant oak v3, cliff v3,
layered waterfall, warm low light, painted far ground). Reuses nature_slice_h for the layout, terrain and views;
only the kit, the far-ground paint and the light change.

Each v3 piece is several meshes (Trunk / Crown / CrownInner, Rock / Turf, Sheets / Foam / Mist / Rocks); for this
render they are joined into one object with a material slot per part so the slice's linked duplicates still work.
The export keeps them separate.

    blender --background --factory-startup --python tools/blender/nature_slice_v3.py -- <outdir> [V1 V2 ... above top]
"""

import math
import os
import sys

import bpy
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _forest_lib as L  # noqa: E402
import nature_kit as K  # noqa: E402
import nature_slice_h as H  # noqa: E402
import nature_v3 as V  # noqa: E402

C = K.C

BUILD = {
    "OakS": lambda: V.tree_v3("Oak", "S", 11, "light"), "OakM": lambda: V.tree_v3("Oak", "M", 12, "light"),
    "OakL": lambda: V.tree_v3("Oak", "L", 13),
    "BirchS": lambda: V.tree_v3("Birch", "S", 21, "light"), "BirchM": lambda: V.tree_v3("Birch", "M", 22, "light"),
    "BirchL": lambda: V.tree_v3("Birch", "L", 23),
    "FirS": lambda: V.tree_v3("Fir", "S", 31, "light"), "FirM": lambda: V.tree_v3("Fir", "M", 32, "light"),
    "FirL": lambda: V.tree_v3("Fir", "L", 33),
    "OakL_far": lambda: V.tree_v3("Oak", "L", 13, "far"), "OakM_far": lambda: V.tree_v3("Oak", "M", 12, "far"),
    "BirchL_far": lambda: V.tree_v3("Birch", "L", 23, "far"), "FirL_far": lambda: V.tree_v3("Fir", "L", 33, "far"),
    "FirM_far": lambda: V.tree_v3("Fir", "M", 32, "far"),
    "BushRound": lambda: V.bush_v3("round", 41), "BushFlower": lambda: V.bush_v3("flower", 42),
    "BushLow": lambda: V.bush_v3("low", 43),
    "CliffWall": lambda: V.cliff_v3("wall", 3), "CliffWallB": lambda: V.cliff_v3("wallb", 4),
    "CliffTall": lambda: V.cliff_v3("tall", 5), "CliffCorner": lambda: V.cliff_v3("corner", 7),
    "CliffSpur": lambda: V.cliff_v3("spur", 8),
    "Waterfall": lambda: V.waterfall_v3(H.LIP_Z - 0.1, 9.0, 101),
    "GiantOak": lambda: V.giant_oak_v3(7, 90.0),
    "FlowersDaisy": lambda: V.flower_v3("daisy", 81), "FlowersButtercup": lambda: V.flower_v3("butter", 82),
    "FlowersLavender": lambda: V.flower_v3("lavender", 83), "FlowersPoppy": lambda: V.flower_v3("poppy", 84),
    "FlowersPink": lambda: V.flower_v3("pink", 85), "FlowersBlue": lambda: V.flower_v3("blue", 86),
}
PARTS = {}          # kit name -> [(part name, tris)] for the stats


class Kit3(H.Kit):
    far = False

    def mesh(self, name):
        if self.far and name + "_far" in BUILD:
            name = name + "_far"
        if name in self.src:
            return self.src[name]
        if name not in BUILD:
            return super().mesh(name)
        parts = BUILD[name]()
        PARTS[name] = [(n, K.tris(o)) for n, o, _ in parts]
        objs = []
        for n, o, key in parts:
            o.data.materials.clear()
            o.data.materials.append(V.mat_for(key))
            me = o.data                       # one UV layer named UVMap on every part, or join scrambles the cards
            if not me.uv_layers:
                me.uv_layers.new(name="UVMap")
            else:
                me.uv_layers[0].name = "UVMap"
                while len(me.uv_layers) > 1:
                    me.uv_layers.remove(me.uv_layers[1])
            objs.append(o)
        ob = L.join(objs, name) if len(objs) > 1 else objs[0]
        uvs = ob.data.uv_layers
        if "UVMap" in uvs:
            uvs.active = uvs["UVMap"]
            uvs["UVMap"].active_render = True
        ob.location = (0, 0, -5000)
        vs = [v.co for v in ob.data.vertices]
        mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
        mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
        self.src[name] = ob
        self.dims[name] = mx - mn
        return ob


_far_h = H.far_colour


def far_colour(x, y):
    """Painted far ground: meadow / sun / shade / dry patches at three scales, flower tints, field patchwork east."""
    base = _far_h(x, y)
    n1 = noise.noise(Vector((x / 90.0, y / 90.0, 1.7)))
    n2 = noise.noise(Vector((x / 28.0, y / 28.0, 4.2)))
    n3 = noise.noise(Vector((x / 9.0, y / 9.0, 6.6)))
    c = L.mix(base, H.TONE["shade"], max(0.0, n1) * 0.55)
    c = L.mix(c, H.TONE["sun"], max(0.0, -n1) * 0.4)
    c = L.mix(c, C(190, 188, 98), max(0.0, n2 - 0.15) * 0.8)
    c = L.mix(c, C(96, 140, 66), max(0.0, -n2 - 0.2) * 0.6)
    if n3 > 0.45:
        c = L.mix(c, C(200, 196, 150) if n2 > 0 else C(170, 150, 196), (n3 - 0.45) * 0.9)
    return L.shade(c, 0.94 + 0.1 * n3)


# ------------------------------------------------------------------------------------------------ layout tweaks
import random  # noqa: E402

GRASS_KEEP = 70
SPUR_SCALE = 0.6        # spur-top clumps were too big next to the V4 camera


def tweak_layout():
    """Render-side changes, reported to H: grass thinned to accents (Roblox grass covers the ground in game),
    backdrop trees use far versions, spur clumps smaller, edge banks broken up with rubble at the joins."""
    rng = random.Random(23)
    items = H.D["items"]
    grass = [i for i in items if i["kit"].startswith("Grass")]
    pri = ("pool", "ford", "rock", "stream", "den", "reeds", "perch", "bank", "step", "spur")
    first = [i for i in grass if any(k in i["group"] for k in pri)]
    rest = [i for i in grass if i not in first]
    keep = first[:GRASS_KEEP]
    if len(keep) < GRASS_KEEP:
        step = max(1, len(rest) // (GRASS_KEEP - len(keep)))
        keep += rest[::step][:GRASS_KEEP - len(keep)]
    keep_ids = {i["id"] for i in keep}
    items[:] = [i for i in items if not i["kit"].startswith("Grass") or i["id"] in keep_ids]
    for i in items:
        if i["group"] == "backdrop" and i["kit"].startswith("Tree"):
            fk = i["kit"] + "_far"
            if fk not in H.D["kit"]:
                H.D["kit"][fk] = dict(H.D["kit"][i["kit"]])
                H.MAP[fk] = H.MAP[i["kit"]] + "_far"
            i["kit"] = fk
    banks = [i for i in items if i["group"] == "edge_bank"]
    cx = sum(i["pos"][0] for i in items) / len(items)
    cz = sum(i["pos"][2] for i in items) / len(items)
    extra = []
    for b in banks:
        b["scale"] = b.get("scale", 1.0) * rng.uniform(0.9, 1.15)
        b["yaw"] = b["yaw"] + rng.uniform(-8, 8)
        b["hmul"] = rng.uniform(0.7, 1.35)
        others = sorted((o for o in banks if o is not b),
                        key=lambda o: (o["pos"][0] - b["pos"][0]) ** 2 + (o["pos"][2] - b["pos"][2]) ** 2)
        o = others[0]
        mx, mz = (b["pos"][0] + o["pos"][0]) / 2, (b["pos"][2] + o["pos"][2]) / 2
        dx, dz = cx - mx, cz - mz
        dl = max(1e-3, math.hypot(dx, dz))
        for k, (kit, push, sc) in enumerate((("BoulderC", 3.0, rng.uniform(0.9, 1.5)),
                                              ("BoulderA", 4.5, rng.uniform(0.7, 1.1)),
                                              (rng.choice(("BushLow", "BushRound")), 5.5, rng.uniform(0.8, 1.1)))):
            j = rng.uniform(-2.5, 2.5)
            extra.append({"id": "G_rubble_%s_%d" % (b["id"], k), "kit": kit,
                          "pos": [mx + dx / dl * push - dz / dl * j, b["pos"][1], mz + dz / dl * push + dx / dl * j],
                          "yaw": rng.uniform(0, 360), "scale": sc, "group": "bank_rubble"})
    items.extend(extra)
    return len(extra)


_cliff_top = H.cliff_top


def cliff_top(it):
    t = _cliff_top(it)
    if "hmul" in it and "rises about" in it.get("note", ""):
        ws = it["note"].split()
        lvl = float(ws[ws.index("y") + 1].rstrip(";"))
        t = lvl + (t - lvl) * it["hmul"]
    return t


_backdrop = H.backdrop


def backdrop(kit):
    """Far plane: the slice backdrop with far-version trees, plus a nearer ring of low wooded hills."""
    kit.far = True
    _backdrop(kit)
    cx, cy = (H.X0 + H.X1) / 2, -(H.Z0 + H.Z1) / 2
    rng = random.Random(41)
    balls = []
    for k in range(22):
        a = 2 * math.pi * k / 22 + rng.uniform(-0.08, 0.08)
        if math.cos(a) > 0.6:
            continue
        r = rng.uniform(300, 420)
        balls.append(((cx + math.cos(a) * r, cy + math.sin(a) * r, rng.uniform(-60, -30)), rng.uniform(80, 120)))
    hills = K.cloud(balls, 5000, res=12.0, lump=6.0, lump_freq=0.02, seed=9)
    K.paint_vertices(hills, lambda co, n: L.mix(C(64, 112, 64), C(118, 156, 82),
                                               max(0.0, min(1.0, 0.4 + 0.4 * n.dot(K.SUN) + 0.2 * noise.noise(co * 0.02)))))
    hills.data.materials.append(kit.mat)
    names = ("FirL", "FirM", "OakL", "BirchL", "FirL", "OakL")
    for b in balls:                                   # a wooded crown on each hill
        c = Vector(b[0])
        for i in range(10):
            a = rng.uniform(0, 2 * math.pi)
            rr = b[1] * math.sqrt(rng.random()) * 0.75
            p = c + Vector((math.cos(a) * rr, math.sin(a) * rr, 0))
            z = c.z + math.sqrt(max(0.0, (b[1] * 0.92) ** 2 - rr * rr))
            if z < 0:
                continue
            src = kit.mesh(rng.choice(names))
            ob = bpy.data.objects.new("hilltree", src.data)
            bpy.context.scene.collection.objects.link(ob)
            ob.location = (p.x, p.y, z - 1)
            ob.rotation_euler = (0, 0, rng.uniform(0, 6.28))
            sc = rng.uniform(1.2, 1.7)
            ob.scale = (sc, sc, sc)
    kit.far = False


_build = H.build


def build(kit, insts):
    """H's build, then the spur-top plants are lifted onto the viewpoint floor (ground snap put them inside)."""
    lip = _build(kit, insts)
    sp = next(i for i in H.D["items"] if i["kit"] == "CliffSpur")
    sx, sy = sp["pos"][0], -sp["pos"][2]
    zt = H.cliff_top(sp) + 0.4 + 0.18
    for k, name, ob, inside in insts:
        if (k.startswith("Grass") or k.startswith("Flower")) and math.hypot(ob.location.x - sx, ob.location.y - sy) < 7:
            ob.location.z = zt - 0.05
    return lip


H.build = build
H.Kit = Kit3
H.cliff_top = cliff_top
H.backdrop = backdrop
if any(i["group"] == "spur_top" for i in H.D["items"]):
    H.EXTRA = []        # H's layout carries the spur clumps itself
else:                   # G's six spur-top clumps, smaller next to the V4 camera
    H.EXTRA = [(k, x, z, y, sc * SPUR_SCALE) for k, x, z, y, sc in H.EXTRA]
H.far_colour = far_colour
H.SUN_DIR, H.SUN_E = (0.72, -0.40, 0.42), 3.3          # same ESE bearing, lower (about 25 deg) and warm
H.PREFIX = "slice-v3-"
V.HAZE = (900.0, 80.0)


def world_and_sun(scene):
    V.world_v3(scene, sun_dir=H.SUN_DIR, sun_energy=H.SUN_E)
    if os.environ.get("G_DRAFT"):                 # short draft run (8 GB Mac): half size, few samples
        scene.render.resolution_percentage = 50
        try:
            scene.eevee.taa_render_samples = 16
        except AttributeError:
            pass


H.S.world_and_sun = world_and_sun
_haze = H.S.haze_material


def haze_once(mat, **kw):
    if mat in V.MATS.values():          # v3 materials are hazed once, in V.mat_for
        return
    _haze(mat, **kw)


H.S.haze_material = haze_once


if __name__ == "__main__":
    print("STAT rubble added: %d" % tweak_layout())
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(args[0]) if args else os.path.join(H.ROOT, "concepts", "26-nature-kit-v2", "v3-slice")
    H.run(out, args[1:] or ["V1", "V2", "V3", "V4", "V5", "above", "top"])
    with open(os.path.join(out, "slice-v3-parts.txt"), "w") as fh:
        for k, ps in sorted(PARTS.items()):
            fh.write("%-12s %s = %d\n" % (k, " + ".join("%s %d" % (n, t) for n, t in ps), sum(t for _, t in ps)))
