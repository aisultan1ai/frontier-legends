"""Wolf rig (Plan 1.0 stage 1): a light skeleton and skin weights for models/wolf.glb.

Run:  blender --background --factory-startup --python tools/blender/wolf_rig.py -- <out.blend>

The Rodin mesh is 10K triangles of "triangle soup": every UV seam is split and the fur is thousands of separate
shingle cards, so Blender's bone-heat weighting is unreliable on it. Weights are computed here instead: inverse
distance to each bone segment (power 4, so they stay local and blend at the joints), limited by body regions
(left legs never take right-side verts, the tail never takes the hind legs, the jaw takes only the lower jaw),
top 4 influences per vertex (Roblox limit), normalised. Split vertices at the same spot get the same weights,
so seams never open.

Blender axes of the imported GLB: the wolf faces -Y, up is +Z, its left is +X, the ground is z = -0.553.
22 bones. Root sits at the origin of the ground plane with no influence (Roblox: "Do not apply influences to the
Root bone"), every bone has identity pose at rest.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

MODELS = "/Users/aisultanaikyn/Desktop/frontier-legends/models"
WOLF_GLB = MODELS + "/wolf.glb"
GROUND = -0.553  # of the mesh being rigged (set by build); the rules and BONES below are in the wolf's space
WOLF_GROUND = -0.553
# Other wolves are rigged through a warp into the standard wolf's shape (wolf_warp.py): the bones, the weight rules
# and the mouth are all defined once, on wolf.glb.
PROFILES = {
    "wolf": MODELS + "/wolf.glb",
    "wolf_veteran": MODELS + "/wolf-veteran.glb",
}
TO_STD = None  # mesh space -> the standard wolf's (None: the wolf itself)
FROM_STD = None

# name: (head, tail, parent, deform)
BONES = {
    "Root": ((0, 0, GROUND), (0, -0.25, GROUND), None, False),
    "Hips": ((0, 0.24, 0.13), (0, 0.0, 0.16), "Root", True),
    "Spine": ((0, 0.0, 0.16), (0, -0.25, 0.18), "Hips", True),
    "Chest": ((0, -0.25, 0.18), (0, -0.5, 0.22), "Spine", True),
    "Neck": ((0, -0.5, 0.22), (0, -0.66, 0.36), "Chest", True),
    "Head": ((0, -0.66, 0.36), (0, -0.92, 0.30), "Neck", True),
    "Jaw": ((0, -0.70, 0.25), (0, -0.89, 0.22), "Head", True),
    "Tail1": ((0, 0.33, 0.20), (0, 0.52, 0.12), "Hips", True),
    "Tail2": ((0, 0.52, 0.12), (0, 0.70, -0.05), "Tail1", True),
    "Tail3": ((0, 0.70, -0.05), (0, 0.87, -0.33), "Tail2", True),
}
for side, sx in (("L", 1), ("R", -1)):
    BONES.update({
        f"UpperArm.{side}": ((0.11 * sx, -0.42, 0.08), (0.09 * sx, -0.33, -0.15), "Chest", True),
        f"LowerArm.{side}": ((0.09 * sx, -0.33, -0.15), (0.12 * sx, -0.37, -0.40), f"UpperArm.{side}", True),
        f"FrontPaw.{side}": ((0.12 * sx, -0.37, -0.40), (0.145 * sx, -0.50, -0.53), f"LowerArm.{side}", True),
        f"Thigh.{side}": ((0.10 * sx, 0.23, 0.10), (0.10 * sx, 0.34, -0.12), "Hips", True),
        f"Shin.{side}": ((0.10 * sx, 0.34, -0.12), (0.12 * sx, 0.51, -0.30), f"Thigh.{side}", True),
        f"HindPaw.{side}": ((0.12 * sx, 0.51, -0.30), (0.15 * sx, 0.40, -0.53), f"Shin.{side}", True),
    })

LEG_PREFIXES = ("UpperArm", "LowerArm", "FrontPaw", "Thigh", "Shin", "HindPaw")


def segment_distance(p: Vector, a: Vector, b: Vector) -> float:
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def mouth_line(y: float) -> float:
    # The lip seam, from the hinge (y -0.69, z 0.27) to the lips' front (y -0.93, z 0.255).
    t = (y + 0.69) / (-0.93 + 0.69)
    return 0.27 + (0.255 - 0.27) * t


def in_lower_jaw(p: Vector) -> bool:
    if p.y > -0.69 or abs(p.x) > 0.09 or p.z < 0.165:
        return False  # z 0.165: the bottom of the lower jaw; the throat below stays on the head and neck
    return p.z < mouth_line(p.y)


def eligible(name: str, p: Vector) -> bool:
    if name == "Jaw":
        return in_lower_jaw(p)
    if in_lower_jaw(p):
        return name in ("Head",)  # the jaw blends only with the head
    if name.startswith(LEG_PREFIXES):
        side = 1 if name.endswith(".L") else -1
        if p.x * side < -0.015:
            return False  # never across the midline
        if p.y > 0.56 and p.z < 0.15:
            return False  # the hanging tail behind the hocks
        if in_tail_skirt(p):
            return False
        if abs(p.x) < 0.045 and p.z > -0.22:
            return False  # the chest and belly underside on the midline follow the body, not both legs at once
        if name.startswith(("UpperArm", "Thigh")):
            return True
        return p.z < 0.0  # lower leg bones only below the body line
    if name.startswith("Tail"):
        # The rump blends into the tail by distance (a hard cut tore the fur cards at the tail root).
        return p.y > 0.26 and abs(p.x) < 0.15 and (p.z > -0.05 or p.y > 0.56 or in_tail_skirt(p))
    return True


def in_tail_skirt(p: Vector) -> bool:
    # The tail fur hanging between the hocks, near the midline: tail only (shared with the shins, it stretched into
    # long sheets whenever a hind leg swung).
    return p.y > 0.48 and abs(p.x) < 0.09 and -0.2 < p.z < 0.15


def to_std(p):
    return TO_STD(p) if TO_STD else Vector(p)


def from_std(p):
    return FROM_STD(p) if FROM_STD else Vector(p)


def weights_at(p, segments):
    scores = []
    for name, (a, b) in segments.items():
        if not eligible(name, p):
            continue
        d = segment_distance(p, a, b)
        scores.append((1.0 / (d * d + 0.0009) ** 2, name))
    scores.sort(reverse=True)
    scores = scores[:4]
    total = sum(s for s, _ in scores) or 1.0
    weights = [(name, s / total) for s, name in scores if s / total > 0.01]
    total = sum(w for _, w in weights) or 1.0
    return [(name, w / total) for name, w in weights]


CARD_VERTS = 12  # a free-floating fur card at most this big moves rigidly
CARD_SIZE = 0.09


def free_cards(mesh_obj):
    """Small islands (fur cards) that share no position with any other island: {vertex index: island id}."""
    me = mesh_obj.data
    parent = list(range(len(me.vertices)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for poly in me.polygons:
        vs = poly.vertices
        for a in vs[1:]:
            ra, rb = find(vs[0]), find(a)
            if ra != rb:
                parent[ra] = rb
    islands = {}
    key_owner = {}
    attached = set()
    for v in me.vertices:
        r = find(v.index)
        islands.setdefault(r, []).append(v.index)
        k = (round(v.co.x, 5), round(v.co.y, 5), round(v.co.z, 5))
        other = key_owner.setdefault(k, r)
        if other != r:
            attached.add(r)
            attached.add(other)
    out = {}
    for r, members in islands.items():
        if r in attached or len(members) > CARD_VERTS:
            continue
        pts = [me.vertices[i].co for i in members]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        if (hi - lo).length <= CARD_SIZE:
            for i in members:
                out[i] = r
    return out


def compute_weights(mesh_obj, arm_obj):
    # In the standard wolf's space: the bones as defined in BONES, each vertex mapped there.
    segments = {name: (Vector(head), Vector(tail)) for name, (head, tail, _p, deform) in BONES.items() if deform}
    groups = {name: mesh_obj.vertex_groups.new(name=name) for name in segments}
    cards = free_cards(mesh_obj)
    card_weights = {}
    centres = {}
    for i, r in cards.items():
        centres.setdefault(r, []).append(mesh_obj.matrix_world @ mesh_obj.data.vertices[i].co)
    for r, pts in centres.items():
        c = sum(pts, Vector()) / len(pts)
        card_weights[r] = weights_at(to_std(c), segments)
    cache = {}
    for v in mesh_obj.data.vertices:
        r = cards.get(v.index)
        if r is not None:
            weights = card_weights[r]
        else:
            world = mesh_obj.matrix_world @ v.co
            k = (round(world.x, 5), round(world.y, 5), round(world.z, 5))
            weights = cache.get(k)
            if weights is None:
                weights = weights_at(to_std(world), segments)
                cache[k] = weights
        for name, w in weights:
            groups[name].add([v.index], w, "REPLACE")
    print("WEIGHTS", len(card_weights), "free fur cards move rigidly")


def setup_profile(profile):
    """Sets GROUND and the warps for `profile` (a key of PROFILES). The standard wolf's profile is measured from
    wolf.glb in a scratch scene."""
    global GROUND, TO_STD, FROM_STD
    if profile == "wolf":
        GROUND, TO_STD, FROM_STD = WOLF_GROUND, None, None
        return
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import wolf_warp
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=PROFILES["wolf"])
    std = wolf_warp.measure([o for o in bpy.data.objects if o.type == "MESH"][0], bpy.context.evaluated_depsgraph_get())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=PROFILES[profile])
    own = wolf_warp.measure([o for o in bpy.data.objects if o.type == "MESH"][0], bpy.context.evaluated_depsgraph_get())
    GROUND = own["ground"]
    TO_STD, FROM_STD = wolf_warp.Warp(own, std), wolf_warp.Warp(std, own)
    print("PROFILE", profile, "ground", round(GROUND, 3), "marks", [round(m, 3) for m in own["marks"]])


def build(with_mouth=True, profile="wolf"):
    setup_profile(profile)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=PROFILES[profile])
    mesh_obj = [o for o in bpy.data.objects if o.type == "MESH"][0]
    mesh_obj.name = "WolfMesh"

    arm_data = bpy.data.armatures.new("WolfRig")
    arm_obj = bpy.data.objects.new("WolfRig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    edit = {}
    for name, (head, tail, parent, deform) in BONES.items():
        eb = arm_data.edit_bones.new(name)
        eb.head = from_std(head) if name != "Root" else Vector((0, 0, GROUND))
        eb.tail = from_std(tail) if name != "Root" else Vector((0, -0.25, GROUND))
        eb.roll = 0.0
        eb.use_deform = deform
        edit[name] = eb
    for name, (_, _, parent, _) in BONES.items():
        if parent:
            edit[name].parent = edit[parent]
            edit[name].use_connect = (edit[parent].tail - edit[name].head).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")

    if with_mouth:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import wolf_mouth
        lips = wolf_mouth.split_lips(mesh_obj, lambda p: in_lower_jaw(to_std(p)), mouth_line, to_std=to_std)
    compute_weights(mesh_obj, arm_obj)
    if with_mouth:
        wolf_mouth.pin_lip_weights(mesh_obj, *lips)
        wolf_mouth.add_mouth(mesh_obj, warp=from_std)
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    return mesh_obj, arm_obj


def triangles(mesh_obj):
    return sum(len(p.vertices) - 2 for p in mesh_obj.data.polygons)


def build_lod(mesh_obj, target_tris=3500, weld=0.004):
    """A low-poly copy for distance: the skinned mesh decimated (collapse keeps the weights, blended), then limited
    back to 4 influences per vertex and normalised. Same armature, same UVs and texture."""
    lod = mesh_obj.copy()
    lod.data = mesh_obj.data.copy()
    lod.name = mesh_obj.name + "_LOD"
    bpy.context.scene.collection.objects.link(lod)
    for mod in list(lod.modifiers):
        lod.modifiers.remove(mod)
    # Weld the soup first (split seams and touching card corners), so the collapse can work across cards instead of
    # deleting small ones whole, which leaves holes. UVs live on the face corners, so welding keeps them.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(lod.data)
    welded = len(bm.verts)
    # Two separate welds, so the lip cut stays open: vertices that mostly follow the Jaw, and all the others.
    deform = bm.verts.layers.deform.active
    jaw = lod.vertex_groups["Jaw"].index
    on_jaw = [v for v in bm.verts if v[deform].get(jaw, 0.0) >= 0.5]
    rest = [v for v in bm.verts if v[deform].get(jaw, 0.0) < 0.5]
    bmesh.ops.remove_doubles(bm, verts=on_jaw, dist=weld)
    bmesh.ops.remove_doubles(bm, verts=rest, dist=weld)
    welded -= len(bm.verts)
    bm.to_mesh(lod.data)
    bm.free()
    dec = lod.modifiers.new("Decimate", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = target_tris / max(1, triangles(mesh_obj))
    dec.use_collapse_triangulate = True
    bpy.ops.object.select_all(action="DESELECT")
    lod.select_set(True)
    bpy.context.view_layer.objects.active = lod
    bpy.ops.object.modifier_apply(modifier=dec.name)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    mod = lod.modifiers.new("Armature", "ARMATURE")
    mod.object = mesh_obj.parent
    lod.parent = mesh_obj.parent
    lod.matrix_world = mesh_obj.matrix_world.copy()
    print("LOD", triangles(mesh_obj), "->", triangles(lod), "triangles,", len(lod.data.vertices), "vertices; welded",
          welded)
    return lod


def report(mesh_obj):
    counts = [0] * 5
    unweighted = 0
    for v in mesh_obj.data.vertices:
        n = len([g for g in v.groups if g.weight > 0])
        if n == 0:
            unweighted += 1
        counts[min(n, 4)] += 1
    print("WEIGHTS influences per vertex 0..4:", counts, "unweighted:", unweighted)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    mesh, arm = build()
    report(mesh)
    if argv:
        bpy.ops.wm.save_as_mainfile(filepath=argv[0])
        print("SAVED", argv[0])
