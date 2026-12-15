"""Clean-up passes on a baked clip (issue #746): take out the one-frame pops and
the planted-foot slides motion_qa finds, without redrawing the clip.

A clip asks for them in its spec, `fix=dict(soften=..., plant=...)`, and
keyrig.bake runs them on the action it has just keyed:

  soften  degrees. A bone whose rotation on a frame is further than this from
          halfway between the frames either side is eased toward halfway, until
          none is. Frames that move evenly, however fast, are left alone, and
          so are the first and last frames.
  keep    (first, last) frames soften never touches (a two-hand hold on the
          ball): a pop there is taken out of the frame after the window.
  plant   True, or {"l": [(first, last), ...], "r": [...]} frame windows. While
          the ball of a foot is on the turf (True), or over each window, it
          travels a straight line at one speed from where it is on the window's
          first frame to where it is on its last, so it is either still or
          sweeping under a moving body. The leg is solved again to put it
          there; the foot keeps its angle and the knee its side. A window of
          (first, last, height) is a step instead: the foot keeps its path and
          its ball is raised to at least that height.
"""
import math

import bpy
from mathutils import Matrix, Vector

import keyrig
import motion_qa

SIDES = {"l": "Left", "r": "Right"}
KEEP = ("Root", "Hips")


def _gap(a, b):
    angle = a.rotation_difference(b).angle
    return min(angle, 6.283185307 - angle) * 57.29577951


def soften(arm, frames, limit_deg, loop, keep=None):
    scene = bpy.context.scene
    bones = [pb for pb in arm.pose.bones if pb.name not in KEEP]
    q = {pb.name: [] for pb in bones}
    for f in range(frames + 1):
        scene.frame_set(f)
        for pb in bones:
            q[pb.name].append(pb.rotation_quaternion.copy())
    kept = set(range(keep[0], keep[1] + 1)) if keep else set()
    changed = {}
    last = frames if loop else frames - 1
    for name, track in q.items():
        for _ in range(500):
            worst = 0.0
            for f in range(0 if loop else 1, last if loop else last + 1):
                prev = track[f - 1] if f > 0 else track[frames - 1]
                mid = prev.slerp(track[f + 1], 0.5)
                gap = _gap(track[f], mid)
                if gap <= limit_deg:
                    continue
                at, goal = f, mid
                if f in kept:
                    if f + 1 in kept or (f + 1 == frames and not loop):
                        continue
                    at, goal = f + 1, (track[f] @ prev.inverted()) @ track[f]  # carry the motion on
                worst = max(worst, gap)
                if goal.dot(track[at]) < 0:
                    goal.negate()
                track[at] = track[at].slerp(goal, min(1.0, (gap - limit_deg) / gap + 0.1))
                changed.setdefault(name, set()).add(at)
                if loop and at == 0:
                    track[frames] = track[0].copy()
            if worst == 0.0:
                break
    for name, at in changed.items():
        if loop and 0 in at:
            at.add(frames)
        for f in sorted(at):
            scene.frame_set(f)
            pb = arm.pose.bones[name]
            pb.rotation_quaternion = q[name][f]
            pb.keyframe_insert("rotation_quaternion", frame=f)


def _head(arm, name):
    return arm.matrix_world @ arm.pose.bones[name].head


def _grounded(balls, height):
    """Runs of two or more frames in a row with the ball of the foot on the turf."""
    out, start = [], None
    for f, p in enumerate(balls + [Vector((0, 0, 9.0))]):
        if p.z <= height:
            start = f if start is None else start
        elif start is not None:
            if f - 1 > start:
                out.append((start, f - 1))
            start = None
    return out


def _turn(arm, name, rot, head):
    """Rotates a bone by the world rotation rot and puts its head at head."""
    pb = arm.pose.bones[name]
    world = arm.matrix_world @ pb.matrix
    turned = (rot.to_matrix() @ world.to_3x3()).to_4x4()
    turned.translation = head
    before = pb.location.copy()
    pb.matrix = arm.matrix_world.inverted() @ turned
    pb.location = before
    bpy.context.view_layer.update()


def _reach(arm, side, target, by_hips):
    """Solves one leg so its ankle lands on target. by_hips bends the knee the
    way the hips face instead of the way it was already bent."""
    upper, lower, foot, toes = (side + n for n in ("UpperLeg", "LowerLeg", "Foot", "Toes"))
    hip, knee, ankle = _head(arm, upper), _head(arm, lower), _head(arm, foot)
    foot_rot = (arm.matrix_world @ arm.pose.bones[foot].matrix).to_quaternion()
    toe_dir = (_head(arm, toes) - ankle).normalized()
    pole = (knee - hip) + toe_dir * 0.02  # a straight leg still has a side to bend to
    if by_hips:  # a leg moved a long way can turn its old knee side over
        across = (arm.matrix_world @ arm.pose.bones["Hips"].matrix).to_quaternion() \
            @ arm.data.bones["Hips"].matrix_local.to_quaternion().inverted() @ Vector((1, 0, 0))
        pole = (target - hip).normalized().cross(across)
    new_knee = keyrig.ik(hip, target, (knee - hip).length, (ankle - knee).length, pole)
    _turn(arm, upper, (knee - hip).rotation_difference(new_knee - hip), hip)
    knee, ankle = _head(arm, lower), _head(arm, foot)
    _turn(arm, lower, (ankle - knee).rotation_difference(target - knee), knee)
    now = (arm.matrix_world @ arm.pose.bones[foot].matrix).to_quaternion()
    _turn(arm, foot, foot_rot @ now.inverted(), _head(arm, foot))


def plant(arm, frames, windows=True, height=None, floor=None):
    """floor: a ball of a foot below this height in a window is lifted to it,
    for clips whose feet sink into the turf."""
    scene = bpy.context.scene
    # a little over the QA's height: Godot's import puts a toe a few mm off Blender's
    height = motion_qa.load_tuning()["plant_height_m"] + 0.004 if height is None else height
    for key, side in SIDES.items():
        balls = []
        for f in range(frames + 1):
            scene.frame_set(f)
            balls.append(_head(arm, side + "Toes").copy())
        runs = _grounded(balls, height) if windows is True else windows.get(key, [])
        furthest = 0.0
        for first, final, *step in runs:
            a, b = balls[first], balls[final]
            for f in range(first, final + 1):
                scene.frame_set(f)
                want = balls[f].copy() if step else a.lerp(b, (f - first) / (final - first))
                low = step[0] if step else floor
                want.z = balls[f].z if low is None else max(balls[f].z, low)
                furthest = max(furthest, (want.xy - balls[f].xy).length)
                for _ in range(3):  # the foot turns a touch with the leg, so settle it
                    ball = _head(arm, side + "Toes")
                    off = want - ball
                    if off.length < 0.0005:
                        break
                    _reach(arm, side, _head(arm, side + "Foot") + off, floor is not None)
                for name in ("UpperLeg", "LowerLeg", "Foot"):
                    pb = arm.pose.bones[side + name]
                    pb.keyframe_insert("rotation_quaternion", frame=f)
        if runs:
            print("PLANT %s windows %s moved up to %.0f mm" % (side, runs, furthest * 1000))


def _ball_frame(arm, t):
    """(overlap, push vector) of the ball on the right palm this frame: how far
    it sinks into the torso or a thigh, and the unit vector out of the body."""
    frame = {pb.name: ((arm.matrix_world @ pb.head).copy(),
                       (arm.matrix_world @ pb.matrix).to_3x3().normalized(), None)
             for pb in arm.pose.bones}
    head, m, _q = frame["RightHand"]
    c = head + m.col[1] * t["ball_along_m"] - m.col[0] * t["ball_out_m"]
    worst, push = -9.0, Vector((0, 0, 0))
    for a_name, b_name, thigh in motion_qa.BODY:
        a, b = frame[a_name][0], frame[b_name][0]
        ab = b - a
        k = min(max((c - a).dot(ab) / max(ab.length_squared, 1e-6), 0.0), 1.0)
        off = c - (a + ab * k)
        radius = t["body_thigh_radius_m"] if thigh else t["body_torso_radius_m"]
        depth = radius + t["ball_radius_m"] - off.length
        if off.length > 1e-6:
            worst = max(worst, depth)
            if depth > 0:  # squeezed between two capsules: the way out is the sum
                push += off.normalized() * depth
    return worst, push, c


def _swing_arm(arm, f, t, goal):
    """Turns the right arm about the shoulder, as Ball.clear_arm_of_body does in
    the game, until the ball on its palm sinks no further than goal into the body."""
    scene = bpy.context.scene
    scene.frame_set(f)
    moved = False
    for _ in range(24):
        depth, push, c = _ball_frame(arm, t)
        if depth <= goal + 0.001 or push.length < 1e-6:
            break
        shoulder = _head(arm, "RightUpperArm")
        reach = c - shoulder
        turn = reach.rotation_difference(reach + push.normalized() * (depth - goal + 0.002))
        _turn(arm, "RightUpperArm", turn, shoulder)
        moved = True
    if moved:
        arm.pose.bones["RightUpperArm"].keyframe_insert("rotation_quaternion", frame=f)
    return moved


def ball_clear(arm, frames, window, goal=None):
    """Keeps the ball in the carry hand out of the body (#760). Over the clip's
    ball_holds window the right arm is swung out about the shoulder, frame by
    frame, until the ball seated on the palm sinks no more than the tuning's
    ball_fix_overlap_m into the torso or a thigh; the swing is smoothed over its
    neighbours and topped up again, so it neither pops nor leaves a frame in the
    body. Frames that already clear are untouched. window is (from_s, to_s)."""
    t = motion_qa.load_tuning()
    goal = t["ball_fix_overlap_m"] if goal is None else goal
    first = max(0, math.ceil(window[0] * keyrig.FPS - 0.001))
    last = min(frames, math.floor(window[1] * keyrig.FPS + 0.01))
    scene = bpy.context.scene
    moved = [f for f in range(first, last + 1) if _swing_arm(arm, f, t, goal)]
    if not moved:
        return
    lo, hi = max(first, min(moved) - 2), min(last, max(moved) + 2)
    for _ in range(2):  # smooth the swing, then top up any frame the blur let sink
        q = {}
        for f in range(lo, hi + 1):
            scene.frame_set(f)
            q[f] = arm.pose.bones["RightUpperArm"].rotation_quaternion.copy()
        for f in range(lo + 1, hi):
            mid = q[f - 1].slerp(q[f + 1], 0.5)
            if mid.dot(q[f]) < 0:
                mid.negate()
            scene.frame_set(f)
            pb = arm.pose.bones["RightUpperArm"]
            pb.rotation_quaternion = q[f].slerp(mid, 0.5)
            pb.keyframe_insert("rotation_quaternion", frame=f)
        for f in range(lo, hi + 1):
            _swing_arm(arm, f, t, goal)
    print("BALL_CLEAR frames %s swung the carry arm out" % (sorted(moved),))


def run(arm, frames, loop, fix):
    if fix.get("soften"):
        soften(arm, frames, fix["soften"], loop, fix.get("keep"))
    if fix.get("plant"):
        plant(arm, frames, fix["plant"])
