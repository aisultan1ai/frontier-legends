"""Mouth interior for the Rodin wolf (its mouth is sealed: no teeth, no inner mouth).

Builds a small mouth inside the muzzle and joins it into the wolf mesh, with fixed weights:
  * palate (roof), upper teeth: Head
  * floor, tongue, lower teeth: Jaw
  * cheek walls and the throat wall: top row Head, bottom row Jaw, so they stretch like skin when the jaw opens.
With the jaw shut everything sits inside the head. No new material or texture: every part maps to one uniform
patch of the wolf's own colour map, found automatically (near-black for the mouth, the palest cream for the teeth,
the darkest red-brown for the tongue), so it works with any wolf texture that has those tones.

Use: called by wolf_rig.build() after the body weights, before the Armature modifier.
Shape parameters (MOUTH) are for models/wolf.glb in Blender axes (faces -Y, up +Z). The veteran mesh passes its
own (see wolf_rig.PROFILES).
"""

import bmesh
import bpy
import numpy as np
from mathutils import Vector

MOUTH = {
    # The lip seam: from the hinge (y, z) to the front of the lips (y, z).
    "hinge": (-0.705, 0.270),
    "front": (-0.895, 0.257),
    # Half-width of the cavity along the seam: (y, half-width), about 85 % of the muzzle's.
    "width": [(-0.705, 0.095), (-0.74, 0.072), (-0.78, 0.054), (-0.82, 0.049), (-0.86, 0.042), (-0.89, 0.027),
              (-0.895, 0.016)],
    "depth_back": 0.030,  # how far the roof arches up and the floor dips down at the back
    "depth_front": 0.008,
}

STATIONS = 10
ACROSS = 7


def lerp(a, b, t):
    return a + (b - a) * t


def table(points, y):
    if y >= points[0][0]:
        return points[0][1]
    for (y0, v0), (y1, v1) in zip(points, points[1:]):
        if y1 <= y <= y0:
            return lerp(v0, v1, (y - y0) / (y1 - y0))
    return points[-1][1]


class Shape:
    def __init__(self, m):
        self.m = m
        self.y0, self.z0 = m["hinge"]
        self.y1, self.z1 = m["front"]

    def t(self, y):
        return (y - self.y0) / (self.y1 - self.y0)

    def seam(self, y):
        return lerp(self.z0, self.z1, self.t(y))

    def width(self, y):
        return table(self.m["width"], y)

    def depth(self, y):
        return lerp(self.m["depth_back"], self.m["depth_front"], self.t(y))

    def roof(self, y, u):
        return Vector((u * self.width(y), y, self.seam(y) + 0.002 + self.depth(y) * (1 - u * u)))

    def floor(self, y, u):
        return Vector((u * self.width(y), y, self.seam(y) - 0.004 - self.depth(y) * (1 - u * u)))


# Colour patches -------------------------------------------------------------------------------------------------

def find_patches(image):
    """UV centres of uniform 16x16 texel blocks: darkest, palest, and most saturated dark red."""
    w, h = image.size
    px = np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4)[..., :3]
    b = 16
    hb, wb = h // b, w // b
    blocks = px[: hb * b, : wb * b].reshape(hb, b, wb, b, 3)
    mean = blocks.mean(axis=(1, 3))
    spread = blocks.std(axis=(1, 3)).sum(-1)
    lum = mean.sum(-1) / 3
    flat = spread < 0.06
    r, g, bl = mean[..., 0], mean[..., 1], mean[..., 2]
    choices = {
        "mouth": np.where(flat, lum, 9),
        "teeth": np.where(flat & (np.abs(r - bl) < 0.15), -lum, 9),
        "tongue": np.where(flat & (r > 0.12), -(r / (g + 0.02)) + lum * 0.5, 9),
    }
    out = {}
    for name, score in choices.items():
        i, j = np.unravel_index(np.argmin(score), score.shape)
        out[name] = ((j + 0.5) * b / w, (i + 0.5) * b / h)
        print("MOUTH patch", name, "uv", tuple(round(v, 4) for v in out[name]), "rgb", np.round(mean[i, j], 3))
    return out


# Geometry -------------------------------------------------------------------------------------------------------

class Builder:
    def __init__(self):
        self.bm = bmesh.new()
        self.weights = []  # per vertex: {bone: weight}
        self.uv_of = []  # per face: uv
        self.inward = []  # per face: a point the face must look toward (None: away from its part centre)

    def vert(self, p, w):
        v = self.bm.verts.new(p)
        self.weights.append(w)
        return v

    def face(self, verts, part, look_to=None, away_from=None):
        f = self.bm.faces.new(verts)
        self.uv_of.append(part)
        self.inward.append((look_to, away_from))
        return f


HEAD = {"Head": 1.0}
JAW = {"Jaw": 1.0}


def build_cavity(bld, sh):
    ys = [lerp(sh.y0, sh.y1, i / (STATIONS - 1)) for i in range(STATIONS)]
    us = [lerp(-1, 1, j / (ACROSS - 1)) for j in range(ACROSS)]
    roof = [[bld.vert(sh.roof(y, u), HEAD) for u in us] for y in ys]
    floor = [[bld.vert(sh.floor(y, u), JAW) for u in us] for y in ys]
    for i in range(STATIONS - 1):
        mid_y = (ys[i] + ys[i + 1]) / 2
        centre = Vector((0, mid_y, sh.seam(mid_y)))
        for j in range(ACROSS - 1):
            bld.face([roof[i][j], roof[i][j + 1], roof[i + 1][j + 1], roof[i + 1][j]], "mouth", look_to=centre)
            bld.face([floor[i][j], floor[i][j + 1], floor[i + 1][j + 1], floor[i + 1][j]], "mouth", look_to=centre)
        for j in (0, ACROSS - 1):  # cheek walls
            bld.face([roof[i][j], roof[i + 1][j], floor[i + 1][j], floor[i][j]], "mouth", look_to=centre)
    back = Vector((0, sh.y0 - 0.05, sh.seam(sh.y0)))
    for j in range(ACROSS - 1):  # throat wall
        bld.face([roof[0][j], roof[0][j + 1], floor[0][j + 1], floor[0][j]], "mouth", look_to=back)


def build_tongue(bld, sh):
    n_y, n_x = 7, 5
    y_back, y_tip = sh.y0 - 0.02, lerp(sh.y0, sh.y1, 0.82)
    rows = []
    for i in range(n_y):
        t = i / (n_y - 1)
        y = lerp(y_back, y_tip, t)
        half = 0.55 * sh.width(y) * (1 - t ** 3) ** 0.5 + 0.002
        base = sh.floor(y, 0).z
        row = []
        for j in range(n_x):
            u = lerp(-1, 1, j / (n_x - 1))
            row.append(bld.vert((u * half, y, base + 0.003 + 0.010 * (1 - u * u) * (1 - t * t * 0.6)), JAW))
        rows.append(row)
    for i in range(n_y - 1):
        for j in range(n_x - 1):
            q = [rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]]
            bld.face(q, "tongue", look_to=(sum((v.co for v in q), Vector()) / 4) + Vector((0, 0, 1)))


def build_tooth(bld, base, tip, radius, weights):
    axis = (tip - base).normalized()
    side = axis.cross(Vector((0, 1, 0))).normalized() * radius
    fwd = axis.cross(side).normalized() * radius
    ring = [bld.vert(base + side, weights), bld.vert(base + fwd, weights), bld.vert(base - side, weights),
            bld.vert(base - fwd, weights)]
    apex = bld.vert(tip, weights)
    centre = base + (tip - base) * 0.3
    for k in range(4):
        bld.face([ring[k], ring[(k + 1) % 4], apex], "teeth", away_from=centre)


def build_teeth(bld, sh):
    # (position along the seam 0..1, across 0..1 of the half-width, length, base radius)
    upper = [(0.32, 0.8, 0.007, 0.004), (0.47, 0.78, 0.007, 0.004), (0.62, 0.76, 0.008, 0.004),
             (0.80, 0.72, 0.016, 0.0055),  # canine
             (0.92, 0.55, 0.008, 0.0035), (0.95, 0.25, 0.007, 0.003)]
    lower = [(0.40, 0.72, 0.007, 0.004), (0.58, 0.70, 0.007, 0.004),
             (0.76, 0.66, 0.022, 0.0055),  # canine, behind the upper one
             (0.90, 0.50, 0.008, 0.0035), (0.94, 0.22, 0.007, 0.003)]
    for s in (1, -1):
        for at, across, length, radius in upper:
            y = lerp(sh.y0, sh.y1, at)
            x = s * across * sh.width(y)
            base = Vector((x, y, sh.seam(y) + 0.004))
            build_tooth(bld, base, base + Vector((0, -0.002, -length)), radius, HEAD)
        for at, across, length, radius in lower:
            y = lerp(sh.y0, sh.y1, at)
            x = s * across * sh.width(y)
            base = Vector((x, y, sh.seam(y) - 0.007))
            build_tooth(bld, base, base + Vector((0, -0.003, length)), radius, JAW)


def add_mouth(mesh_obj, shape=None, warp=None):
    """Adds the mouth into mesh_obj (weights included). Returns the number of vertices added. `warp` maps the
    standard wolf's space (where MOUTH is defined) onto this mesh."""
    sh = Shape(shape or MOUTH)
    image = None
    for slot in mesh_obj.material_slots:
        if slot.material and slot.material.use_nodes:
            for node in slot.material.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image and "normal" not in node.image.name.lower() \
                        and "orm" not in node.image.name.lower():
                    image = node.image
                    break
    patches = find_patches(image)

    bld = Builder()
    build_cavity(bld, sh)
    build_tongue(bld, sh)
    build_teeth(bld, sh)
    bm = bld.bm
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    for f, (look_to, away_from) in zip(bm.faces, bld.inward):
        c = f.calc_center_median()
        f.normal_update()
        target = (Vector(look_to) - c) if look_to is not None else (c - away_from)
        if f.normal.dot(target) < 0:
            f.normal_flip()
    uv_layer = bm.loops.layers.uv.new(mesh_obj.data.uv_layers.active.name)
    for f, part in zip(bm.faces, bld.uv_of):
        for loop in f.loops:
            loop[uv_layer].uv = patches[part]
    if warp is not None:  # after the faces are turned the right way (their targets are in the standard space)
        for v in bm.verts:
            v.co = warp(v.co)

    me = bpy.data.meshes.new("WolfMouth")
    bm.to_mesh(me)
    bm.free()
    mouth = bpy.data.objects.new("WolfMouth", me)
    bpy.context.scene.collection.objects.link(mouth)
    mouth.matrix_world = mesh_obj.matrix_world.inverted() @ mesh_obj.matrix_world  # same space: identity
    for slot in mesh_obj.material_slots:
        me.materials.append(slot.material)
    groups = {}
    for i, w in enumerate(bld.weights):
        for name, value in w.items():
            if name not in groups:
                groups[name] = mouth.vertex_groups.new(name=name)
            groups[name].add([i], value, "REPLACE")
    # Into the mesh's own space, then join (vertex groups merge by name).
    mouth.data.transform(mesh_obj.matrix_world.inverted())
    mouth.matrix_world = mesh_obj.matrix_world.copy()
    count = len(me.vertices)
    bpy.ops.object.select_all(action="DESELECT")
    mouth.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.join()
    print("MOUTH added", count, "vertices")
    return count


# Lips -----------------------------------------------------------------------------------------------------------

def split_lips(mesh_obj, in_lower_jaw, seam_z, front_of=-0.74, to_std=None):
    """Cuts the skin along the lip seam so the jaw really parts from the muzzle instead of stretching it.

    Faces are sorted by their centre: lower-jaw faces (in_lower_jaw) and the upper-lip faces right above the seam.
    Edges between the two get split, so no triangle spans the seam. Returns (jaw_verts, lip_verts): the vertex
    indices to pin to Jaw / Head at full weight, ahead of `front_of` (behind it, at the hinge, the normal blended
    weights stay so the corners of the mouth stretch like skin)."""
    me = mesh_obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    side = {}
    std = to_std or (lambda p: p)
    for f in bm.faces:
        world = mesh_obj.matrix_world @ f.calc_center_median()
        c = std(world)
        if in_lower_jaw(world):
            side[f] = "jaw"
        elif c.y < -0.70 and abs(c.x) < 0.13 and seam_z(c.y) <= c.z < seam_z(c.y) + 0.08:
            side[f] = "lip"
    cut = [e for e in bm.edges if len({side.get(f) for f in e.link_faces} & {"jaw", "lip"}) == 2]
    bmesh.ops.split_edges(bm, edges=cut)
    bm.verts.ensure_lookup_table()
    jaw, lip = set(), set()
    for f in bm.faces:
        s = side.get(f)
        if s is None:
            continue
        for v in f.verts:
            if std(mesh_obj.matrix_world @ v.co).y < front_of:
                (jaw if s == "jaw" else lip).add(v)
    both = jaw & lip  # still touching at a single corner: decide by height
    for v in both:
        p = std(mesh_obj.matrix_world @ v.co)
        (lip if p.z >= seam_z(p.y) else jaw).discard(v)
    bm.verts.index_update()
    jaw_idx = {v.index for v in jaw}
    lip_idx = {v.index for v in lip}
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("LIPS cut", len(cut), "edges; pinned", len(jaw_idx), "jaw and", len(lip_idx), "lip vertices")
    return jaw_idx, lip_idx


def pin_lip_weights(mesh_obj, jaw_idx, lip_idx):
    groups = {g.name: g for g in mesh_obj.vertex_groups}
    for idx, bone in ((jaw_idx, "Jaw"), (lip_idx, "Head")):
        for i in idx:
            for g in mesh_obj.data.vertices[i].groups:
                mesh_obj.vertex_groups[g.group].remove([i])
            groups[bone].add([i], 1.0, "REPLACE")
