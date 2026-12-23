"""Wolf animations (Plan 1.0 stage 1): idle, walk, run, bite, hit, death on the wolf_rig.py skeleton,
plus deformation test renders, contact sheets and short MP4 clips.

Run (from the repo root):
  blender --background --factory-startup --python frontier-legends/tools/blender/wolf_anim.py -- <mode> <out_dir>
  mode: deform  (static test poses, side + 3/4)
        sheets  (one contact-sheet PNG per clip)
        video   (one MP4 per clip)
        blend   (save the rigged, animated .blend to <out_dir>/wolf_animated.blend)

Clips are authored as keys of rotations about the wolf's own axes (armature space, relative to the parent bone):
X = the wolf's left, so a rotation of -X swings a leg forward, +X tips a forward-pointing bone (head, jaw) down and a
backward-pointing one (tail) up; +Z turns toward the wolf's left; +Y rolls it onto its left side.
30 fps. Lengths follow the game data where it exists: the bite's wind-up is Data/Monsters wild_wolf Attack.WindUp
(0.6 s), so the snap lands at 0.6-0.67 s.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wolf_rig  # noqa: E402

FPS = 30
AXES = {"X": Vector((1, 0, 0)), "Y": Vector((0, 1, 0)), "Z": Vector((0, 0, 1))}
LEGS = ("UpperArm", "LowerArm", "FrontPaw", "Thigh", "Shin", "HindPaw")


# Pose helpers ---------------------------------------------------------------------------------------------------


def local_rotation(pose_bone, rots):
    """rots: list of (axis, degrees) about armature axes, applied in order. Returns the bone-local quaternion."""
    q = Quaternion()
    for axis, deg in rots:
        q = Quaternion(AXES[axis], math.radians(deg)) @ q
    rest = pose_bone.bone.matrix_local.to_quaternion()
    return rest.inverted() @ q @ rest


def local_offset(pose_bone, vec):
    rest = pose_bone.bone.matrix_local.to_quaternion()
    return rest.inverted() @ Vector(vec)


def apply_pose(arm_obj, pose):
    """pose: {bone: {"r": [(axis, deg), ...], "t": (x, y, z)}}; bones not listed go to rest."""
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        spec = pose.get(pb.name, {})
        pb.rotation_quaternion = local_rotation(pb, spec.get("r", []))
        pb.location = local_offset(pb, spec.get("t", (0, 0, 0)))


MESH = {"obj": None}  # set by build_actions: the skinned mesh, for ground contact


def lowest_point(mesh_obj):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    depsgraph.update()
    evaluated = mesh_obj.evaluated_get(depsgraph)
    me = evaluated.to_mesh()
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    evaluated.to_mesh_clear()
    return float(co.reshape(-1, 3)[:, 2].min()) + mesh_obj.matrix_world.translation.z


def key_pose(arm_obj, frame, pose, ground=True, snap=False):
    """Keys `pose` at `frame`. With ground on, the Root is raised by however far the deformed mesh sinks below the
    ground plane, so planted paws stay on the ground and bent legs never poke through (airborne frames stay up)."""
    apply_pose(arm_obj, pose)
    mesh_obj = MESH["obj"]
    if ground and mesh_obj is not None:
        sink = wolf_rig.GROUND - lowest_point(mesh_obj)
        if sink > 0.002 or (snap and sink < -0.002):  # snap: also brought down onto the ground
            pose = merge(pose, {"Root": {"t": (0, 0, sink)}})
            apply_pose(arm_obj, pose)
    for pb in arm_obj.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def merge(*poses):
    out = {}
    for p in poses:
        for bone, spec in p.items():
            cur = out.setdefault(bone, {"r": [], "t": (0, 0, 0)})
            cur["r"] = cur["r"] + list(spec.get("r", []))
            t = spec.get("t", (0, 0, 0))
            cur["t"] = tuple(a + b for a, b in zip(cur["t"], t))
    return out


def leg(side, kind, swing, bend=0.0, paw=0.0):
    """One leg. swing: degrees forward (+) / back (-) at the shoulder or hip. bend: knee/elbow flex (+ = lift the
    foot). paw: paw flex (+ = toes curl back, as when the foot leaves the ground)."""
    if kind == "front":
        return {
            f"UpperArm.{side}": {"r": [("X", -swing)]},
            f"LowerArm.{side}": {"r": [("X", bend)]},  # carpus folds backward
            f"FrontPaw.{side}": {"r": [("X", paw)]},
        }
    return {
        f"Thigh.{side}": {"r": [("X", -swing)]},
        f"Shin.{side}": {"r": [("X", -bend)]},  # hock rises
        f"HindPaw.{side}": {"r": [("X", paw)]},
    }


def gait_leg(side, kind, phase, reach, lift):
    """Leg at gait phase 0..1: stance (on the ground, sweeping back) for the first 60%, swing (lifted, forward) for
    the rest."""
    if phase < 0.6:
        s = phase / 0.6
        swing = reach * (1 - 2 * s)
        return leg(side, kind, swing, 0, 0)
    s = (phase - 0.6) / 0.4
    swing = reach * (-1 + 2 * s)
    up = math.sin(math.pi * s)
    return leg(side, kind, swing, lift * up, lift * 0.8 * up)


# Clips ------------------------------------------------------------------------------------------------------------


def clip_idle(arm, start):
    n = 60
    for i in range(0, n + 1, 5):
        t = i / n
        b = math.sin(2 * math.pi * t)
        look = math.sin(2 * math.pi * t + 0.8)
        key_pose(arm, start + i, merge(
            {"Root": {"t": (0, 0, 0.006 * b)}},
            {"Chest": {"r": [("X", -1.2 * b)]}, "Spine": {"r": [("X", 0.8 * b)]}},
            {"Neck": {"r": [("X", 2 * b)]}, "Head": {"r": [("Z", 8 * look), ("X", -2 * b)]}},
            {"Jaw": {"r": [("X", 1.5 + 1.5 * b)]}},
            {"Tail1": {"r": [("Z", 7 * look)]}, "Tail2": {"r": [("Z", 9 * look)]}, "Tail3": {"r": [("Z", 10 * look)]}},
        ))
    return n


def clip_walk(arm, start):
    n = 30  # 1.0 s per stride
    for i in range(0, n + 1, 2):
        t = i / n
        legs = merge(
            gait_leg("L", "front", t, 20, 40),
            gait_leg("R", "hind", t, 18, 35),
            gait_leg("R", "front", (t + 0.5) % 1, 20, 40),
            gait_leg("L", "hind", (t + 0.5) % 1, 18, 35),
        )
        bob = math.cos(4 * math.pi * t)
        sway = math.sin(2 * math.pi * t)
        key_pose(arm, start + i, merge(
            legs,
            {"Root": {"t": (0, 0, -0.01 + 0.01 * bob)}},
            {"Hips": {"r": [("Y", 3 * sway)]}, "Chest": {"r": [("Y", -3 * sway), ("Z", 2 * sway)]}},
            {"Neck": {"r": [("X", 2 * bob)]}, "Head": {"r": [("X", -2 * bob), ("Z", -2 * sway)]}},
            {"Tail1": {"r": [("Z", 6 * sway), ("X", -5)]}, "Tail2": {"r": [("Z", 8 * sway)]}},
        ))
    return n


def clip_run(arm, start):
    n = 16  # rotary gallop, about 0.53 s per stride
    for i in range(0, n + 1, 1):
        t = i / n
        c = math.cos(2 * math.pi * t)
        s = math.sin(2 * math.pi * t)
        # Fronts reach together (slightly offset), hinds push together half a stride later.
        legs = merge(
            gait_leg("L", "front", t, 38, 70),
            gait_leg("R", "front", (t + 0.1) % 1, 38, 70),
            gait_leg("L", "hind", (t + 0.5) % 1, 34, 60),
            gait_leg("R", "hind", (t + 0.6) % 1, 34, 60),
        )
        key_pose(arm, start + i, merge(
            legs,
            {"Root": {"t": (0, 0, 0.03 + 0.035 * s)}},
            {"Hips": {"r": [("X", 6 * c)]}, "Spine": {"r": [("X", -7 * c)]}, "Chest": {"r": [("X", -5 * c)]}},
            {"Neck": {"r": [("X", 9 * c - 6)]}, "Head": {"r": [("X", -6 * c)]}},
            {"Tail1": {"r": [("X", 18 + 6 * c)]}, "Tail2": {"r": [("X", 8 * s)]}, "Tail3": {"r": [("X", 10 * s)]}},
        ))
    return n


def clip_bite(arm, start):
    # Read from 20 studs on a phone: a deep crouch with the head low and the lips drawn back (teeth showing) from
    # frame 6, a last coil, then a long lunge with the jaw wide. Snap shut at frame 18 = 0.60 s = wild_wolf
    # Attack.WindUp, when the server strikes; held, then back to rest by 34.
    crouch = merge(
        {"Root": {"t": (0, 0.10, -0.12)}},
        leg("L", "front", -10, 40, 14), leg("R", "front", -10, 40, 14),
        leg("L", "hind", -16, 52, 18), leg("R", "hind", -16, 52, 18),
        {"Spine": {"r": [("X", 6)]}, "Chest": {"r": [("X", 9)]}},
        {"Neck": {"r": [("X", 22)]}, "Head": {"r": [("X", -12)]}, "Jaw": {"r": [("X", 16)]}},
        {"Tail1": {"r": [("X", -20)]}, "Tail2": {"r": [("X", -8)]}},
    )
    coil = merge(crouch, {"Root": {"t": (0, 0.04, -0.03)}, "Jaw": {"r": [("X", 8)]}, "Neck": {"r": [("X", 4)]}})
    lunge = merge(
        {"Root": {"t": (0, -0.40, 0.03)}},
        leg("L", "front", 24, 12, 0), leg("R", "front", 18, 8, 0),
        leg("L", "hind", -34, 0, -6), leg("R", "hind", -30, 0, -6),
        {"Spine": {"r": [("X", -6)]}, "Chest": {"r": [("X", -8)]}},
        {"Neck": {"r": [("X", -12)]}, "Head": {"r": [("X", -4)]}, "Jaw": {"r": [("X", 40)]}},
        {"Tail1": {"r": [("X", 16)]}},
    )
    push = merge(  # halfway from the coil to the lunge: the hind legs unfold, the body drives forward
        {"Root": {"t": (0, -0.12, -0.04)}},
        leg("L", "front", 6, 26, 6), leg("R", "front", 4, 24, 6),
        leg("L", "hind", -26, 24, 4), leg("R", "hind", -24, 24, 4),
        {"Spine": {"r": [("X", 0)]}, "Chest": {"r": [("X", 0)]}},
        {"Neck": {"r": [("X", 6)]}, "Head": {"r": [("X", -8)]}, "Jaw": {"r": [("X", 32)]}},
    )
    snap = merge(lunge, {"Jaw": {"r": [("X", -40)]}, "Head": {"r": [("X", 6)]}})
    key_pose(arm, start + 0, {})
    key_pose(arm, start + 6, merge(crouch, {"Jaw": {"r": [("X", -4)]}}))
    key_pose(arm, start + 11, crouch)
    key_pose(arm, start + 15, coil)
    key_pose(arm, start + 16, push, snap=True)
    key_pose(arm, start + 17, lunge, snap=True)  # the hind paws stay planted: a pounce, not a leap
    key_pose(arm, start + 18, snap, snap=True)
    key_pose(arm, start + 22, snap, snap=True)
    key_pose(arm, start + 34, {})
    return 34


def clip_hit(arm, start):
    flinch = merge(
        {"Root": {"t": (0, 0.06, -0.02)}},
        {"Spine": {"r": [("Z", 6)]}, "Chest": {"r": [("Z", 8), ("X", -4)]}},
        {"Neck": {"r": [("X", -14), ("Z", 10)]}, "Head": {"r": [("X", -8), ("Z", 8)]}, "Jaw": {"r": [("X", 10)]}},
        leg("L", "front", -8, 10, 0), leg("R", "front", -4, 0, 0),
        {"Tail1": {"r": [("X", -18)]}, "Tail2": {"r": [("X", -10)]}},
    )
    key_pose(arm, start + 0, {})
    key_pose(arm, start + 3, flinch)
    key_pose(arm, start + 12, {})
    return 12


def clip_death(arm, start):
    # Stagger, legs buckle, rolls onto its right side; held lying down from 34.
    stagger = merge(
        {"Root": {"t": (0, 0.05, -0.04)}},
        {"Neck": {"r": [("X", -10), ("Z", 8)]}, "Head": {"r": [("X", -6)]}, "Jaw": {"r": [("X", 14)]}},
        leg("L", "front", -10, 25, 0), leg("R", "front", 4, 10, 0),
        leg("L", "hind", -6, 30, 0), leg("R", "hind", -6, 20, 0),
    )
    buckle = merge(
        {"Root": {"t": (-0.04, 0.04, -0.12), "r": [("Y", -25)]}},
        {"Neck": {"r": [("X", 18)]}, "Head": {"r": [("X", 10)]}, "Jaw": {"r": [("X", 10)]}},
        leg("L", "front", -30, 70, 20), leg("R", "front", -20, 60, 20),
        leg("L", "hind", -10, 60, 10), leg("R", "hind", -10, 55, 10),
        {"Tail1": {"r": [("X", -15)]}},
    )
    down = merge(
        {"Root": {"t": (0.30, 0.02, 0.18), "r": [("Y", -88)]}},
        {"Spine": {"r": [("Z", 4)]}, "Neck": {"r": [("X", 6), ("Y", 10)]}, "Head": {"r": [("Y", 12)]}},
        {"Jaw": {"r": [("X", 9)]}},
        leg("L", "front", 18, 25, 10), leg("R", "front", 30, 15, 0),
        leg("L", "hind", -20, 25, 10), leg("R", "hind", -8, 10, 0),
        {"Tail1": {"r": [("Y", 10), ("X", -10)]}, "Tail2": {"r": [("Y", 10)]}},
    )
    key_pose(arm, start + 0, {})
    key_pose(arm, start + 5, stagger)
    key_pose(arm, start + 16, buckle)
    key_pose(arm, start + 30, down)
    key_pose(arm, start + 33, merge(down, {"Root": {"t": (0, 0, 0.012)}}))  # small settle bounce
    key_pose(arm, start + 40, down)
    return 40


IMPACT = {"Bite": 18, "Death": 30}  # the bite's hit; the frame the dead body is down. Exported as Impact

CLIPS = [
    ("Idle", clip_idle, True),
    ("Walk", clip_walk, True),
    ("Run", clip_run, True),
    ("Bite", clip_bite, False),
    ("Hit", clip_hit, False),
    ("Death", clip_death, False),
]


def build_actions(arm):
    """One Blender action per clip, each starting at frame 0. Returns {name: (action, length)}."""
    out = {}
    MESH["obj"] = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm)
    arm.animation_data_create()
    for name, fn, _loop in CLIPS:
        action = bpy.data.actions.new(f"Wolf_{name}")
        action.use_fake_user = True
        arm.animation_data.action = action
        length = fn(arm, 0)
        out[name] = (action, length)
    arm.animation_data.action = None
    apply_pose(arm, {})
    return out


# Rendering ---------------------------------------------------------------------------------------------------------


def setup_scene(view="q34", size=(480, 360)):
    sc = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.fps = FPS
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.36, 0.42, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.75, 0.2, 0.9)
    sun.data.energy = 3.2
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, wolf_rig.GROUND))
    ground = bpy.context.active_object
    mat = bpy.data.materials.new("Ground")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.36, 0.42, 0.28, 1)
    ground.data.materials.append(mat)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.6
    set_view(view)
    return sc


def set_view(view):
    cam = bpy.context.scene.camera
    target = Vector((0, -0.78, 0.3)) if view == "head" else Vector((0, 0, -0.05))
    loc = {"side": (4, 0, 0.1), "q34": (3.0, -3.2, 1.4), "front": (1.2, -4, 0.6), "head": (4, -0.78, 0.3)}[view]
    cam.data.ortho_scale = 0.75 if view == "head" else 2.0
    cam.location = Vector(loc)
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def render_to_array(path):
    sc = bpy.context.scene
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return px


def save_array(px, path):
    h, w = px.shape[:2]
    img = bpy.data.images.new("sheet", w, h, alpha=True)
    img.pixels = px.ravel()
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def mode_deform(arm, out_dir):
    poses = {
        "rest": {},
        "stride": merge(leg("L", "front", 32, 45, 25), leg("R", "front", -25, 0, 0),
                        leg("L", "hind", -28, 0, 0), leg("R", "hind", 26, 45, 30)),
        "head_jaw_tail": {"Neck": {"r": [("Z", 25), ("X", 10)]}, "Head": {"r": [("Z", 15)]},
                          "Jaw": {"r": [("X", 26)]}, "Tail1": {"r": [("X", 30), ("Z", 25)]},
                          "Tail2": {"r": [("Z", 20)]}, "Tail3": {"r": [("Z", 20)]}},
        "jaw": {"Jaw": {"r": [("X", 40)]}},
        "crouch": merge({"Root": {"t": (0, 0.06, -0.08)}}, leg("L", "front", -8, 25, 8),
                        leg("R", "front", -8, 25, 8), leg("L", "hind", -15, 45, 15), leg("R", "hind", -15, 45, 15),
                        {"Spine": {"r": [("X", 6)]}, "Chest": {"r": [("X", 8)]}, "Neck": {"r": [("X", 18)]}}),
    }
    for name, pose in poses.items():
        apply_pose(arm, pose)
        for view in (("head", "side") if name in ("jaw", "rest") else ("side", "q34")):
            set_view(view)
            render_to_array(os.path.join(out_dir, f"deform_{name}_{view}.png"))
    apply_pose(arm, {})


SHEET_FRAMES = {"Bite": [0, 6, 11, 15, 17, 18, 22, 34]}  # rest, crouch, coil, lunge (jaw wide), snap = impact, recover

FRAMING = {"Death": (2.4, -0.06), "Bite": (2.25, -0.05)}  # clip -> (ortho scale, horizontal shift): the body lying down is longer


def frame_clip(name):
    cam = bpy.context.scene.camera
    cam.data.ortho_scale, cam.data.shift_x = FRAMING.get(name, (2.0, 0.0))


def mode_sheets(arm, actions, out_dir, columns=8):
    for name, _fn, loop in CLIPS:
        action, length = actions[name]
        arm.animation_data.action = action
        frame_clip(name)
        last = length - 1 if loop else length
        frames = SHEET_FRAMES.get(name) or [round(last * i / (columns - 1)) for i in range(columns)]
        tiles = []
        for f in frames:
            bpy.context.scene.frame_set(f)
            tiles.append(render_to_array(os.path.join(out_dir, f"_tile_{name}_{f}.png")))
        save_array(np.concatenate(tiles, axis=1), os.path.join(out_dir, f"sheet_{name}.png"))
        for f in frames:
            os.remove(os.path.join(out_dir, f"_tile_{name}_{f}.png"))
        print("SHEET", name, "frames", frames, "of", length)


def action_fcurves(action):
    """F-curves of an action, for both the legacy and the layered (Blender 4.4+) action layout."""
    if hasattr(action, "layers") and len(action.layers) > 0:
        return [fc for layer in action.layers for strip in layer.strips
                for bag in strip.channelbags for fc in bag.fcurves]
    return list(getattr(action, "fcurves", []))


def mode_video(arm, actions, out_dir):
    sc = bpy.context.scene
    for name, _fn, loop in CLIPS:
        action, length = actions[name]
        arm.animation_data.action = action
        frame_clip(name)
        repeats = 3 if loop else 1
        sc.frame_start = 0
        sc.frame_end = length * repeats - 1 if loop else length + 15  # hold one-shots for half a second
        if loop:
            for fc in action_fcurves(action):
                if not fc.modifiers:
                    fc.modifiers.new("CYCLES")
        if hasattr(sc.render.image_settings, "media_type"):  # Blender 5.x: video is its own media type
            sc.render.image_settings.media_type = "VIDEO"
        sc.render.image_settings.file_format = "FFMPEG"
        sc.render.ffmpeg.format = "MPEG4"
        sc.render.ffmpeg.codec = "H264"
        sc.render.ffmpeg.constant_rate_factor = "MEDIUM"
        sc.render.filepath = os.path.join(out_dir, f"wolf_{name.lower()}_")
        bpy.ops.render.render(animation=True)
        print("VIDEO", name)


def mode_lod(mesh_obj, lod_obj, arm, actions, out_dir):
    """Full mesh (top row) against the distance copy (bottom row): rest, a walk frame, the bite lunge, from 3/4."""
    shots = [("Idle", 0), ("Walk", 8), ("Bite", 17), ("Death", 40)]
    rows = []
    for show_lod in (False, True):
        mesh_obj.hide_render = show_lod
        lod_obj.hide_render = not show_lod
        tiles = []
        for name, frame in shots:
            arm.animation_data.action = actions[name][0]
            frame_clip(name)
            bpy.context.scene.frame_set(frame)
            tiles.append(render_to_array(os.path.join(out_dir, f"_lod_{name}.png")))
            os.remove(os.path.join(out_dir, f"_lod_{name}.png"))
        rows.append(np.concatenate(tiles, axis=1))
    save_array(np.concatenate([rows[1], rows[0]], axis=0), os.path.join(out_dir, "lod_compare.png"))  # bottom-up
    mesh_obj.hide_render = False
    lod_obj.hide_render = True
    print("LOD compare saved")


def ground_speed(arm, action, length):
    """Blender units per second the paws travel backwards while planted (so the clip can be played at the speed the
    monster really moves, without sliding feet)."""
    arm.animation_data.action = action
    paws = ["FrontPaw.L", "FrontPaw.R", "HindPaw.L", "HindPaw.R"]
    track = {p: [] for p in paws}
    for f in range(length + 1):
        bpy.context.scene.frame_set(f)
        for p in paws:
            pb = arm.pose.bones[p]
            tail = arm.matrix_world @ pb.tail
            track[p].append((tail.y, tail.z))
    speeds = []
    for p in paws:
        for (y0, _z0), (y1, _z1) in zip(track[p], track[p][1:]):
            if y1 > y0:  # moving backwards under the body (+y is backwards): the planted phase
                speeds.append((y1 - y0) * FPS)
    return sum(speeds) / len(speeds) if speeds else 0.0


def fmt(values):
    return ",".join(("%.4f" % v).rstrip("0").rstrip(".").replace("-0", "-0") if v != 0 else "0" for v in values)


def mode_clips(arm, actions, out_path):
    """Writes the clip data module for MonsterAnimator's rigged path (src/client/MonsterRigs/<Rig>.luau): per clip and
    per frame, each bone's rotation away from its rest pose in armature (model) space as a quaternion, and the Root's
    movement. MonsterAnimator converts them to the imported model's own axes and size from the bones' rest
    positions, so it does not depend on how the importer orients bones."""
    names = [b.name for b in arm.data.bones]  # parents before children (creation order)
    rest = {b.name: arm.matrix_world @ b.matrix_local for b in arm.data.bones}
    lines = ["-- GENERATED by tools/blender/wolf_anim.py (mode clips) from the Blender actions. Do not edit by hand.",
             "-- Rotations: per frame x, y, z, w of each bone's rotation away from rest, in the Blender armature's space",
             "-- (Z up, the wolf faces -Y). Move: the Root's offset from rest per frame (x, y, z, Blender units).",
             "-- Rest: bone head positions at rest, for working out the imported model's axes and scale.",
             "-- Speed: Blender units per second the paws travel while planted (0 = in place).",
             "return {", "\tFps = %d," % FPS, "\tBones = { %s }," % ", ".join('"%s"' % n for n in names),
             "\tRest = {"]
    for n in names:
        h = rest[n].translation
        lines.append('\t\t["%s"] = { %s },' % (n, fmt((h.x, h.y, h.z))))
    lines.append("\t},")
    lines.append("\tClips = {")
    for name, _fn, loop in CLIPS:
        action, length = actions[name]
        arm.animation_data.action = action
        frames = list(range(length)) if loop else list(range(length + 1))
        rot = {n: [] for n in names}
        move = []
        last = {}
        for f in frames:
            bpy.context.scene.frame_set(f)
            for n in names:
                pb = arm.pose.bones[n]
                m = arm.matrix_world @ pb.matrix
                q = (m.to_quaternion() @ rest[n].to_quaternion().inverted()).normalized()
                if n in last and last[n].dot(q) < 0:
                    q.negate()  # same hemisphere as the frame before, so blending takes the short way
                last[n] = q
                rot[n].extend((q.x, q.y, q.z, q.w))
                if n == "Root":
                    d = m.translation - rest[n].translation
                    move.extend((d.x, d.y, d.z))
        speed = ground_speed(arm, action, length) if name in ("Walk", "Run") else 0.0
        lines.append("\t\t%s = {" % name)
        lines.append("\t\t\tFrames = %d, -- %s" % (len(frames), "loops" if loop else "one-shot, holds the last"))
        lines.append("\t\t\tLoop = %s," % ("true" if loop else "false"))
        lines.append("\t\t\tSpeed = %s," % fmt((speed,)))
        if name in IMPACT:
            lines.append("\t\t\tImpact = %d, -- %s" % (IMPACT[name], "frame of the hit (Attack.WindUp lands here)" if name == "Bite" else "frame the body is down (DeathDelay)"))
        lines.append("\t\t\tMove = { %s }," % fmt(move))
        lines.append("\t\t\tRot = {")
        for n in names:
            values = rot[n]
            moving = any(abs(values[i]) > 1e-4 for i in range(len(values)) if i % 4 != 3)
            if moving:
                lines.append('\t\t\t\t["%s"] = { %s },' % (n, fmt(values)))
        lines.append("\t\t\t},")
        lines.append("\t\t},")
        print("CLIP", name, len(frames), "frames, speed", round(speed, 3))
    lines.append("\t},")
    lines.append("}")
    with open(out_path, "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("CLIPS written", out_path, os.path.getsize(out_path), "bytes")


def mode_export(mesh_obj, arm_obj, actions, out_dir, lod_obj=None):
    """FBX files for Roblox: the rigged mesh in its rest pose, then one file per clip (Roblox imports one animation
    track per file). The ground is moved to the origin so the non-deforming Root bone sits at 0,0,0."""
    for obj in (arm_obj,):
        obj.location.z -= wolf_rig.GROUND
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in (mesh_obj, arm_obj, lod_obj):
        if obj is not None:
            obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    common = dict(use_selection=True, object_types={"ARMATURE", "MESH"}, add_leaf_bones=False,
                  axis_forward="-Z", axis_up="Y", apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="FACE",
                  use_armature_deform_only=False, primary_bone_axis="Y", secondary_bone_axis="X")
    arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.matrix_basis.identity()
    bpy.ops.export_scene.fbx(filepath=os.path.join(out_dir, "wolf_rigged.fbx"), bake_anim=False,
                             path_mode="COPY", embed_textures=True, **common)
    print("EXPORT wolf_rigged.fbx")
    if lod_obj is not None:
        bpy.ops.object.select_all(action="DESELECT")
        lod_obj.select_set(True)
        arm_obj.select_set(True)
        bpy.ops.export_scene.fbx(filepath=os.path.join(out_dir, "wolf_rigged_lod.fbx"), bake_anim=False,
                                 path_mode="COPY", embed_textures=True, **common)
        print("EXPORT wolf_rigged_lod.fbx")
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm_obj.select_set(True)
    for name, _fn, _loop in CLIPS:
        action, length = actions[name]
        arm_obj.animation_data.action = action
        bpy.context.scene.frame_start, bpy.context.scene.frame_end = 0, length
        bpy.ops.export_scene.fbx(filepath=os.path.join(out_dir, f"wolf_anim_{name.lower()}.fbx"), bake_anim=True,
                                 bake_anim_use_all_actions=False, bake_anim_use_nla_strips=False,
                                 bake_anim_force_startend_keying=True, bake_anim_simplify_factor=0.0,
                                 path_mode="AUTO", embed_textures=False, **common)
        print("EXPORT", name, length, "frames")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:]
    mode, out_dir = argv[0], os.path.abspath(argv[1])
    if mode == "clips":
        out_dir = os.path.dirname(out_dir)
    only = set(argv[2].split(",")) if len(argv) > 2 else None
    if only:
        CLIPS[:] = [c for c in CLIPS if c[0] in only]
    os.makedirs(out_dir, exist_ok=True)
    mesh_obj, arm_obj = wolf_rig.build(profile=os.environ.get("WOLF_PROFILE", "wolf"))
    actions = build_actions(arm_obj)
    lod_obj = wolf_rig.build_lod(mesh_obj) if mode in ("export", "lod", "blend") else None
    if lod_obj is not None:
        lod_obj.hide_render = True
    if mode == "export":
        mode_export(mesh_obj, arm_obj, actions, out_dir, lod_obj)
        sys.exit(0)
    if mode == "clips":
        mode_clips(arm_obj, actions, os.path.abspath(argv[1]))
        sys.exit(0)
    if mode == "blend":
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "wolf_animated.blend"))
        print("SAVED blend")
        sys.exit(0)
    setup_scene("q34", (440, 330) if mode != "deform" else (720, 540))
    if mode == "deform":
        mode_deform(arm_obj, out_dir)
    elif mode == "sheets":
        mode_sheets(arm_obj, actions, out_dir)
    elif mode == "video":
        mode_video(arm_obj, actions, out_dir)
    elif mode == "lod":
        mode_lod(mesh_obj, lod_obj, arm_obj, actions, out_dir)
