"""Assemble a sample Greenhaven house from the town kit GLBs (via kit-manifest.json snap points) and render it.

    blender --background --factory-startup --python tools/blender/town_kit_sample.py -- <kit_dir> <out_prefix>

Writes <out_prefix>-front.png and <out_prefix>-back.png (EEVEE). The placement code is the same arithmetic the
in-game builder needs: pivot = snap_target - R * snap_offset, where snap_offset comes from the manifest.
It is also a check of the manifest: pieces that do not meet show up as gaps in the render.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
KIT, OUT = os.path.abspath(args[0]), os.path.abspath(args[1])
MAN = json.load(open(os.path.join(KIT, "kit-manifest.json")))
G = MAN["_grid"]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def srgb_lin(c):
    return tuple(((x / 255) / 12.92 if x / 255 <= 0.04045 else ((x / 255 + 0.055) / 1.055) ** 2.4) for x in c)


def vc_material(name, emit=False, gloss=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    gam = nt.nodes.new("ShaderNodeGamma")  # COLOR_0 holds sRGB values as-is: linearise for rendering
    gam.inputs[1].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gam.inputs[0])
    nt.links.new(gam.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.25 if gloss else 0.9
    if emit:
        nt.links.new(gam.outputs[0], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 3.0
    return m


MAT = vc_material("kit")
MAT_GLOW = vc_material("glow", emit=True)
MAT_GLASS = vc_material("glass", gloss=True)

ROT = {0: 0, 90: 90, 180: 180, -90: -90}


def place(piece, target, rot_deg=0.0, tilt=None):
    """Import piece GLB and put its snap point at target (Blender coords), rotated rot_deg about Z."""
    info = MAN[piece]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, info["file"]))
    new = [o for o in bpy.data.objects if o not in before]
    sx, sy, sz = info["snap_from_bbox_bottom_centre"]  # Roblox axes: X right, Y up, Z back (front = -Z)
    snap_b = Vector((sx, -sz, sy))  # -> Blender: X right, Y front, Z up
    R = Matrix.Rotation(math.radians(rot_deg), 4, "Z")
    if tilt:
        R = R @ tilt
    pivot = Vector(target) - (R @ snap_b)
    M = Matrix.Translation(pivot) @ R
    for o in new:
        if o.type != "MESH":
            continue
        o.matrix_world = M @ o.matrix_world
        mat = MAT_GLOW if o.name.startswith("Glow") else MAT_GLASS if o.name.startswith("Glass") else MAT
        o.data.materials.clear()
        o.data.materials.append(mat)
    return new


B = G["bay"]                 # 8
HALF_G = B + G["ground_t"]   # ground outer faces at +-9 for a 2x2-bay house
GH = G["ground_h"]           # 11
JO = G["jetty_out"]          # 1
HALF_U = HALF_G + JO         # upper outer faces at +-10
UZ = GH + G["jetty_h"]       # 12
PLATE = UZ + G["upper_h"]    # 20


def ring(level_pieces, half, z, corner):
    """Two bays per side. level_pieces: {side: [piece for bay -1, piece for bay +1]} with sides front/back/left/right."""
    sides = {"front": (0, lambda c: (c, half, z)), "back": (180, lambda c: (-c, -half, z)),
             "right": (-90, lambda c: (half, -c, z)), "left": (90, lambda c: (-half, c, z))}
    for side, (rot, at) in sides.items():
        for c, pc in zip((-B / 2, B / 2), level_pieces[side]):
            place(pc, at(c), rot)
    for rot, (x, y) in ((0, (half, half)), (90, (-half, half)), (180, (-half, -half)), (-90, (half, -half))):
        place(corner, (x, y, z), rot)


# ---------------------------------------------------------------- the house
ring({"front": ["StoneWallDoor", "StoneWallWindow"], "back": ["StoneWall", "StoneWallWindow"],
      "right": ["StoneWallWindow", "StoneWall"], "left": ["StoneWall", "StoneWallWindow"]}, HALF_G, 0, "StoneCorner")
ring({s: ["JettyBeam", "JettyBeam"] for s in ("front", "back", "left", "right")}, HALF_G, GH, "JettyCorner")
ring({"front": ["TimberWallWindow", "TimberWallWindow"], "back": ["TimberWall", "TimberWallWindow"],
      "right": ["TimberWallWindow", "TimberWall"], "left": ["TimberWall", "TimberWallWindow"]}, HALF_U, UZ,
     "TimberCorner")
# gables face the street (front/back); ridge along Y
place("GableInfill", (0, HALF_U, PLATE), 0)
place("GableInfill", (0, -HALF_U, PLATE), 180)
ROOF = "Slate"
place("RoofGableEnd_" + ROOF, (0, HALF_U, PLATE), 0)
place("RoofGableEnd_" + ROOF, (0, -HALF_U, PLATE), 180)
for y0 in (-B, 0.0):
    place("RoofBay_" + ROOF, (0, y0, PLATE), 0)
# dormer on the right slope, facing +X (down-slope)
ridge, pitch = G["ridge_above_plate"], math.radians(G["roof_pitch_deg"])
t = 0.9 / math.cos(pitch)
dx = 6.0
place("Dormer", (dx, -2.0, PLATE + ridge + t - dx * math.tan(pitch) - 0.05), -90)
# chimney through the left slope, off the ridge
place("ChimneyTall", (-4.2, -5.0, PLATE + 8.4), 0)
# fittings on the street front
place("Steps", (-B / 2, HALF_G, 0), 0)
place("WallLamp", (-0.2, HALF_G + 0.05, 6.6), 0)
place("SignBracket", (-7.6, HALF_G + 0.05, 7.6), 0)
place("Awning", (B / 2, HALF_G + 0.1, 8.9), 0)
for x in (-B / 2,):
    place("WindowBox", (x, HALF_U + 0.3, UZ + 0.85), 0)
place("WindowBox", (HALF_U + 0.3, -B / 2, UZ + 0.85), -90)
# clutter
place("Barrel", (8.0, 13.6, 0), 0)
place("Barrel", (11.2, 12.2, 0), 25)
place("Crate", (11.6, 8.6, 0), 10)
place("Crate", (11.6, 8.6, 2.4), 35)
place("Sacks", (6.0, 15.0, 0), -20)
place("Cart", (16.5, 0.0, 0), -100)
place("StreetLamp", (-13.0, 14.5, 0), 0)
place("Planter", (-14.5, 4.0, 0), 0)
place("Bench", (-14.5, -4.5, 0), 90)
place("TreeTown", (-17.0, -14.0, 0), 0)

# ---------------------------------------------------------------- stage: ground, scale figure, light, cameras
bpy.ops.mesh.primitive_plane_add(size=160, location=(0, 0, 0))
ground = bpy.context.object
gm = bpy.data.materials.new("ground")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((150, 140, 118)), 1)
gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
ground.data.materials.append(gm)
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 26, 0.02))  # a strip of street cobbles in front
street = bpy.context.object
street.scale = (160, 22, 1)
sm = bpy.data.materials.new("street")
sm.use_nodes = True
sm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((176, 166, 148)), 1)
street.data.materials.append(sm)

# avatar-height figure for scale (Roblox R15 about 5.5 studs), next to the door
fig_m = bpy.data.materials.new("fig")
fig_m.use_nodes = True
fig_m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*srgb_lin((46, 96, 62)), 1)
fx, fy = -0.5, 14.5
bpy.ops.mesh.primitive_cylinder_add(radius=0.95, depth=3.6, location=(fx, fy, 1.8 + 0.0))
body = bpy.context.object
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.85, location=(fx, fy, 4.65))
head = bpy.context.object
for o in (body, head):
    o.data.materials.append(fig_m)

sun = bpy.data.lights.new("sun", "SUN")
sun.energy = 4.2
sun.color = (1.0, 0.93, 0.82)
sun.angle = math.radians(3)
so = bpy.data.objects.new("sun", sun)
scene.collection.objects.link(so)
so.rotation_euler = (math.radians(48), math.radians(8), math.radians(150))
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb_lin((168, 196, 222)), 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9

scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 1400, 1100
scene.view_settings.view_transform = "Standard"
try:
    scene.eevee.taa_render_samples = 48
    scene.eevee.use_shadows = True
except AttributeError:
    pass

cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 38
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(loc, look, path):
    cam.location = loc
    d = Vector(look) - Vector(loc)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDER", path)


shoot((46, 66, 22), (1.5, 2, 14.5), OUT + "-front.png")
shoot((-58, -54, 28), (0, 0, 15), OUT + "-back.png")
