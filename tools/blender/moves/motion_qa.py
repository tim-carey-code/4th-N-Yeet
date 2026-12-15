"""Motion QA at build time (issue #719, item 3).

The same four checks as scripts/tools/motion_qa.gd, run on the baked action in
Blender before export, with the thresholds read from
data/players/motion_qa_tuning.tres so the build and CI agree:

- foot slide: the ball of a foot on the turf for three frames may move at a
  steady speed, but its speed may not change by more than max_plant_jerk_m;
- pops: a bone whose rotation on a frame is far from halfway between the
  frames either side, and loop seams;
- joint limits: knees bent backwards, elbows folded too far;
- hand contact: both hands on the ball over the clip's two_hand_holds window;
- ball clearance: the ball seated on the right palm over the clip's ball_holds
  window stays out of the torso and thighs (#760).

Blender axes: forward -Y, up +Z.
"""
import math
import os
import re

import bpy

TUNING = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
                      "data", "players", "motion_qa_tuning.tres")
FEET = ("LeftToes", "RightToes")
KNEES = (("LeftUpperLeg", "LeftLowerLeg", "LeftFoot"), ("RightUpperLeg", "RightLowerLeg", "RightFoot"))
ELBOWS = (("LeftUpperArm", "LeftLowerArm", "LeftHand"), ("RightUpperArm", "RightLowerArm", "RightHand"))


def script_defaults(gd_path):
    """The `@export var name: type = default` values of a GDScript resource
    script. Godot leaves a field out of the .tres while it equals this
    default, so load_tuning() starts from these."""
    out = {}
    for name, raw in re.findall(r"^@export\S*\s+var\s+(\w+)\s*(?::\s*\w+)?\s*=\s*(.+?)\s*$",
                                open(gd_path).read(), re.M):
        if raw.startswith("PackedStringArray") or raw.startswith("["):
            out[name] = re.findall(r'"([^"]+)"', raw)
        elif raw.startswith("{"):
            out[name] = {}
        elif raw in ("true", "false"):
            out[name] = raw == "true"
        else:
            try:
                out[name] = float(raw)
            except ValueError:
                pass
    return out


def load_tuning(path=TUNING):
    """The [resource] values of a .tres, as Python values (numbers, strings,
    string lists and the two_hand_holds dictionary of Vector2). A field the
    .tres leaves out takes its script default (an editor save drops fields
    that equal their default)."""
    whole = open(path).read()
    text = whole.split("[resource]", 1)[1]
    out = {}
    script = re.search(r'^\[ext_resource[^\]]*path="res://([^"]+\.gd)"', whole, re.M)
    if script:
        root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(path)), "..", ".."))
        out.update(script_defaults(os.path.join(root, script.group(1))))
    for m in re.finditer(r"^(\w+) = (.*?)(?=^\w+ = |\Z)", text, re.M | re.S):
        key, raw = m.group(1), m.group(2).strip()
        if key == "script":
            continue
        if raw.startswith("{") and "PackedStringArray" in raw:
            out[key] = {k: re.findall(r'"([^"]+)"', v) for k, v in re.findall(
                r'"([^"]+)":\s*PackedStringArray\(([^)]*)\)', raw)}
        elif raw.startswith("{"):
            out[key] = {k: (float(a), float(b)) for k, a, b in re.findall(
                r'"([^"]+)":\s*Vector2\(([-\d.e]+),\s*([-\d.e]+)\)', raw)}
        elif raw.startswith("PackedStringArray"):
            out[key] = re.findall(r'"([^"]+)"', raw)
        elif raw in ("true", "false"):
            out[key] = raw == "true"
        else:
            out[key] = float(raw)
    return out


def sample(arm, frames):
    """Per frame: {bone: (head in world, world 3x3 matrix, local quaternion)}."""
    out = []
    for f in range(frames + 1):
        bpy.context.scene.frame_set(f)
        out.append({pb.name: ((arm.matrix_world @ pb.head).copy(),
                              (arm.matrix_world @ pb.matrix).to_3x3().normalized(),
                              pb.matrix_basis.to_quaternion())
                    for pb in arm.pose.bones})
    return out


def foot_slide(s, t):
    out = []
    for ball in FEET:
        for f in range(1, len(s) - 1):
            a, b, c = (s[i][ball][0] for i in (f - 1, f, f + 1))
            if max(a.z, b.z, c.z) > t["plant_height_m"]:
                continue
            jerk = math.hypot(c.x - 2 * b.x + a.x, c.y - 2 * b.y + a.y)
            if jerk > t["max_plant_jerk_m"]:
                out.append("%s slides %.1f mm at frame %d" % (ball, jerk * 1000, f))
    return out


def pops(s, t, loop):
    """A bone whose rotation on a frame is far from halfway between the frames
    either side (a glitch, a snap or a limb rolling over); loops wrap."""
    out = []
    n = len(s) - 1
    if n < 2:
        return out
    for bone in s[0]:
        for f in range(0 if loop else 1, n):
            q0, q, q1 = s[f - 1 if f > 0 else n - 1][bone][2], s[f][bone][2], s[f + 1][bone][2]
            gap = math.degrees(q.rotation_difference(q0.slerp(q1, 0.5)).angle)
            gap = min(gap, 360 - gap)
            if gap > t["pop_min_deg"]:
                out.append("%s pops %.0f deg at frame %d" % (bone, gap, f))
        if loop:
            seam = math.degrees(s[0][bone][2].rotation_difference(s[n][bone][2]).angle)
            seam = min(seam, 360 - seam)
            if seam > t["max_loop_seam_deg"]:
                out.append("%s jumps %.0f deg at the loop seam" % (bone, seam))
    return out


def bend(frame, chain, signed=False):
    """Bend in degrees (0 = straight). Knees are signed: negative when the knee
    stands behind the hip-to-ankle line, judged against the way the foot points
    (ankle to ball of foot). Elbows only say how far they fold."""
    root, mid, end = (frame[b][0] for b in chain)
    angle = math.degrees((mid - root).angle(end - mid, 0.0))
    if not signed:
        return angle
    line = end - root
    off = mid - root
    if line.length_squared > 1e-8:
        off -= line * (off.dot(line) / line.length_squared)
    forward = frame[chain[2].replace("Foot", "Toes")][0] - end
    return -angle if off.dot(forward) < 0 else angle


def joint_limits(s, t):
    out = []
    for f, frame in enumerate(s):
        for chain in KNEES:
            b = bend(frame, chain, True)
            if not t["knee_min_deg"] <= b <= t["knee_max_deg"]:
                out.append("%s bends %.0f deg at frame %d" % (chain[1], b, f))
        for chain in ELBOWS:
            b = bend(frame, chain)
            if b > t["elbow_max_deg"]:
                out.append("%s folds %.0f deg at frame %d" % (chain[1], b, f))
    return out


def hand_contact(s, t, name, fps):
    window = t.get("two_hand_holds", {}).get(name)
    if window is None:
        return []
    out = []
    for f, frame in enumerate(s):
        if window[0] - 0.001 <= f / fps <= window[1] + 0.001:
            gap = (frame["LeftHand"][0] - frame["RightHand"][0]).length
            if gap > t["max_hand_gap_m"]:
                out.append("hands %.2f m apart at frame %d" % (gap, f))
    return out


BODY = (("Hips", "Spine", False), ("Spine", "Chest", False), ("Chest", "UpperChest", False),
        ("LeftUpperLeg", "LeftLowerLeg", True), ("RightUpperLeg", "RightLowerLeg", True))


def ball_overlap(frame, t):
    """How far (m) the ball seated on the right palm sinks into the torso or a
    thigh, the worst capsule; negative is clear. Mirrors MotionQA.ball_overlap
    in scripts/tools/motion_qa.gd: the hand bone's Y runs to the fingers and
    its X points out of the back of the right hand."""
    head, m, _q = frame["RightHand"]
    c = head + m.col[1] * t["ball_along_m"] - m.col[0] * t["ball_out_m"]
    worst = -9.0
    for a_name, b_name, thigh in BODY:
        a, b = frame[a_name][0], frame[b_name][0]
        ab = b - a
        k = min(max((c - a).dot(ab) / max(ab.length_squared, 1e-6), 0.0), 1.0)
        radius = t["body_thigh_radius_m"] if thigh else t["body_torso_radius_m"]
        worst = max(worst, radius + t["ball_radius_m"] - (c - (a + ab * k)).length)
    return worst


def ball_clearance(s, t, name, fps):
    window = t.get("ball_holds", {}).get(name)
    if window is None:
        return []
    out = []
    for f, frame in enumerate(s):
        if window[0] - 0.001 <= f / fps <= window[1] + 0.001:
            depth = ball_overlap(frame, t)
            if depth > t["max_ball_overlap_m"]:
                out.append("ball %.0f mm inside the body at frame %d" % (depth * 1000, f))
    return out


CHECKS = ("foot_slide", "pops", "joint_limits", "hand_contact", "ball_clearance")


def check(arm, name, frames, loop, fps, tuning=None):
    """Problems from every check except the clip's known issues."""
    t = tuning or load_tuning()
    s = sample(arm, frames)
    known = t.get("known_issues", {}).get(name, [])
    out = []
    if "foot_slide" not in known:
        out += foot_slide(s, t)
    if "pops" not in known:
        out += pops(s, t, loop)
    if "joint_limits" not in known and name not in t.get("joint_limit_exempt", []):
        out += joint_limits(s, t)
    if "hand_contact" not in known:
        out += hand_contact(s, t, name, fps)
    if "ball_clearance" not in known:
        out += ball_clearance(s, t, name, fps)
    return out
