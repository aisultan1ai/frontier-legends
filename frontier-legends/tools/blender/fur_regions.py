"""Bake a body-region mask for a textured monster GLB (Rodin atlas): R = back/saddle (up-facing, high), G = belly/legs
(down-facing or low). Used by tools/fur_relight.py to lighten fur while keeping a darker saddle.

    blender --background --factory-startup --python tools/blender/fur_regions.py -- <in.glb> <out_mask.png> [size]
"""

import sys

import bpy
import numpy as np


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def main(src, out, size=1024):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    R = np.zeros((size, size), np.float32)
    G = np.zeros((size, size), np.float32)
    W = np.zeros((size, size), np.float32)
    allz = np.concatenate([np.array([(o.matrix_world @ v.co).z for v in o.data.vertices]) for o in meshes])
    z0, z1 = allz.min(), allz.max()
    for o in meshes:
        me = o.data
        me.calc_loop_triangles()
        uv = me.uv_layers.active.data
        mw = o.matrix_world
        nm = mw.to_3x3().inverted().transposed()
        vz = np.array([(mw @ v.co).z for v in me.vertices])
        vn = np.array([(nm @ v.normal).normalized().z for v in me.vertices])
        for t in me.loop_triangles:
            P = np.array([[uv[l].uv[0] * size, (1 - uv[l].uv[1]) * size] for l in t.loops])
            h = (vz[list(t.vertices)] - z0) / (z1 - z0)
            nz = vn[list(t.vertices)]
            back = smooth(nz, 0.15, 0.7) * smooth(h, 0.5, 0.78)
            low = np.maximum(smooth(-nz, 0.1, 0.6), smooth(0.5 - h, 0.0, 0.25))
            x0, y0 = np.floor(P.min(0)).astype(int)
            x1, y1 = np.ceil(P.max(0)).astype(int)
            x0, y0 = max(x0 - 1, 0), max(y0 - 1, 0)
            x1, y1 = min(x1 + 1, size - 1), min(y1 + 1, size - 1)
            if x1 < x0 or y1 < y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            (ax, ay), (bx, by), (cx, cy) = P
            d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(d) < 1e-9:
                continue
            l1 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / d
            l2 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / d
            l3 = 1 - l1 - l2
            m = (l1 >= -0.02) & (l2 >= -0.02) & (l3 >= -0.02)
            if not m.any():
                continue
            sl = (slice(y0, y1 + 1), slice(x0, x1 + 1))
            R[sl][m] = (l1 * back[0] + l2 * back[1] + l3 * back[2])[m]
            G[sl][m] = (l1 * low[0] + l2 * low[1] + l3 * low[2])[m]
            W[sl][m] = 1
    img = bpy.data.images.new("mask", size, size)
    px = np.stack([R, G, W, np.ones_like(R)], -1)[::-1].ravel()
    img.pixels.foreach_set(px)
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    print("MASK", out, "covered %.3f" % W.mean(), "back %.3f low %.3f" % (R[W > 0].mean(), G[W > 0].mean()))


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    main(a[0], a[1], int(a[2]) if len(a) > 2 else 1024)
