"""Clearance check for throw_pass.glb: hands vs torso, and the carried ball vs head/torso.

    blender --background --python tools/blender/check_throw_clearance.py -- throw_pass.glb [release_frame]

Prints the worst penetration depth (metres) per frame range and the frames over a
tolerance. Uses the real skinned meshes, not proxies.

The ball is placed the way scripts/ball/ball.gd does it (_update_held_mesh): its
centre is the RightHand bone origin plus 0.055 m along the hand bone's +Y (the
direction of the fingers), and its orientation is the player's body facing, NOT
the hand. A 0.28 m football lies along the facing (-Y here), and while the ball
is live it is tilted by carry_ready_angle_deg (40) about the facing's X axis. The
check runs with the tilt at -40, 0 and +40 degrees and reports the worst case.
"""
import math
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

GRIP_M = 0.055
BALL_HALF = Vector((0.095, 0.14, 0.095))  # x, y (long axis, forward), z
TOL = 0.006


def groups_dominant(obj):
    names = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        best = max(v.groups, key=lambda g: g.weight, default=None)
        out.append(names[best.group] if best else "")
    return out


def eval_mesh(obj, dg):
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    verts = [ev.matrix_world @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    tris = []
    for p in polys:
        for i in range(1, len(p) - 1):
            tris.append((p[0], p[i], p[i + 1]))
    return verts, tris, me, ev


def inside_closed(bvh, p):
    """Ray-parity inside test (closed mesh)."""
    hits, o = 0, p
    d = Vector((0.0123, 0.0071, 1.0)).normalized()
    for _ in range(40):
        loc, n, i, dist = bvh.ray_cast(o, d)
        if loc is None:
            break
        hits += 1
        o = loc + d * 1e-4
    return hits % 2 == 1


def torso_hull(verts, idx):
    """Convex hull of the torso vertices as a list of (point, outward normal) planes."""
    bm = bmesh.new()
    for i in idx:
        bm.verts.new(verts[i])
    bmesh.ops.convex_hull(bm, input=bm.verts)
    planes = [(f.calc_center_median(), f.normal.copy()) for f in bm.faces]
    bm.free()
    return planes


def hull_depth(planes, p):
    """Penetration depth into the hull (0 when outside)."""
    depth = 1e9
    for c, n in planes:
        d = (p - c).dot(n)
        if d >= 0:
            return 0.0
        depth = min(depth, -d)
    return depth


def ball_points(center, tilt_deg, n_u=14, n_v=8):
    rot = Matrix.Rotation(math.radians(tilt_deg), 3, "X")
    pts = []
    for i in range(n_u):
        for j in range(1, n_v):
            th = 2 * math.pi * i / n_u
            ph = math.pi * j / n_v
            p = Vector((BALL_HALF.x * math.sin(ph) * math.cos(th),
                        BALL_HALF.y * math.cos(ph),
                        BALL_HALF.z * math.sin(ph) * math.sin(th))) * 0.96
            pts.append(center + rot @ p)
    pts.append(center)
    return pts


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src = argv[0]
    release = int(argv[1]) if len(argv) > 1 else 22
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30
    bpy.ops.import_scene.gltf(filepath=src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    act = bpy.data.actions[0]
    arm.animation_data.action = act
    body = bpy.data.objects["BodyMesh"]
    head_objs = [bpy.data.objects[n] for n in ("HeadMesh", "HairMesh") if n in bpy.data.objects]
    dom = groups_dominant(body)
    torso_set = {"Hips", "Spine", "Chest", "UpperChest"}
    torso_v = {i for i, g in enumerate(dom) if g in torso_set}
    arm_sets = {
        "L": {i for i, g in enumerate(dom) if g.startswith("Left") and any(
            k in g for k in ("Hand", "Index", "Middle", "Ring", "Little", "Thumb", "LowerArm"))},
        "R": {i for i, g in enumerate(dom) if g.startswith("Right") and any(
            k in g for k in ("Hand", "Index", "Middle", "Ring", "Little", "Thumb", "LowerArm"))},
    }
    sc = bpy.context.scene
    worst_arm = {"L": [], "R": []}
    worst_ball = []
    for f in range(int(act.frame_range[0]), int(act.frame_range[1]) + 1):
        sc.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        verts, tris, me, ev = eval_mesh(body, dg)
        planes = torso_hull(verts, torso_v)
        for side in ("L", "R"):
            depth = 0.0
            for i in arm_sets[side]:
                depth = max(depth, hull_depth(planes, verts[i]))
            worst_arm[side].append(depth)
        ev.to_mesh_clear()
        # ball
        hv, ht = [], []
        for o in head_objs:
            v, t, m, e = eval_mesh(o, dg)
            base = len(hv)
            hv += v
            ht += [(a + base, b + base, c + base) for a, b, c in t]
            e.to_mesh_clear()
        hbvh = BVHTree.FromPolygons(hv, ht)
        pb = arm.pose.bones["RightHand"]
        mw = arm.matrix_world @ pb.matrix
        center = mw.translation + mw.to_3x3() @ Vector((0, GRIP_M, 0))
        w_head = w_torso = 0.0
        for tilt in (-40.0, 0.0, 40.0):
            for p in ball_points(center, tilt):
                if inside_closed(hbvh, p):
                    loc, n, idx, dist = hbvh.find_nearest(p)
                    w_head = max(w_head, dist)
                w_torso = max(w_torso, hull_depth(planes, p))
        worst_ball.append((w_head, w_torso))
    last = len(worst_ball) - 1
    print(f"== clearance, {src}")
    bad = False
    for side in ("L", "R"):
        arr = worst_arm[side]
        over = [f for f, d in enumerate(arr) if d > TOL]
        print(f"{side} hand/forearm into torso: max {max(arr)*100:.1f} cm; frames over {TOL*100:.1f} cm: {over}")
        bad |= bool(over)
    hv = [(f, d[0]) for f, d in enumerate(worst_ball) if f <= release]
    tv = [(f, d[1]) for f, d in enumerate(worst_ball) if f <= release]
    print(f"ball into head/hair (frames 0..{release}): max {max(d for _, d in hv)*100:.1f} cm; "
          f"over: {[f for f, d in hv if d > TOL]}")
    print(f"ball into torso (frames 0..{release}): max {max(d for _, d in tv)*100:.1f} cm; "
          f"over: {[f for f, d in tv if d > TOL]}")
    bad |= any(d > TOL for _, d in hv) or any(d > TOL for _, d in tv)
    print("RESULT:", "FAIL" if bad else "PASS")


main()
