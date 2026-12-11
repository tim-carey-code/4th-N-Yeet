"""Build throw_pass.glb: a right-handed QB overhand pass on the base_player rig.

    blender --background --python tools/blender/build_throw_pass.py -- \
        assets/characters/base_player.glb  out/throw_pass.glb  [out/preview_dir]

The clip is authored from scratch with forward kinematics for the spine, plus
two-bone IK (baked to plain bone keys) for the legs and arms. Nothing is
copied from the Mesh2Motion "Throw_Object_RT" upload except the idea: that clip
holds a static crouch for 20 frames, snaps at the loop end and swings the arm
out sideways. See docs notes in the PR for what changed.

Design rules
- 30 fps, 49 frames (0..48), in place: Root never moves, the feet are planted
  by IK (the rear foot rolls onto its toe after the release), no foot sliding.
- Frame RELEASE_FRAME is the ball release. It is also written to the action as
  the custom property "release_frame" and to a sidecar json.
- Frame 0 and the last frame are the same ready stance, so the clip blends
  back into idle without a pop.
- Axis rules for authoring (armature space, rest = T-pose, character faces -Y):
  +X is the character's left, +Z is up. A pose is a rotation in the REST frame
  at each joint, carried by its parent (T_b = T_parent @ Rd_b).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 30
LAST_FRAME = 48
RELEASE_FRAME = 22
ACTION_NAME = "Throw_Pass"

# ---------------------------------------------------------------------------
# Key poses. Missing params hold their previous value. Hand targets and poles
# are offsets from the shoulder, in the torso's own rotated frame (x = toward
# the character's left, y = back, z = up; so forward is negative y).
# ---------------------------------------------------------------------------
DEFAULTS = {
    # hips: position offset (m) and rotation (deg, about world-aligned rest axes)
    "hx": 0.0, "hy": -0.15, "hz": -0.07, "h_yaw": 0.0, "h_lean": 0.0, "h_roll": 0.0,
    # torso, split over Spine/Chest/UpperChest (deg)
    "c_yaw": 0.0, "c_lean": 6.0, "c_bend": 0.0,
    # rear (right) heel lift in degrees
    "rf": 0.0,
    # right arm (throwing): hand target, elbow pole, forearm roll, wrist, grip
    "R_t": (0.10, -0.30, -0.20), "R_p": (-0.2, 0.0, -0.4), "R_roll": 0.0,
    "R_wr": (0.0, 0.0, 0.0), "R_grip": 0.5, "R_sh": 0.0,
    "L_t": (-0.10, -0.30, -0.20), "L_p": (0.2, 0.0, -0.4), "L_roll": 0.0,
    "L_wr": (0.0, 0.0, 0.0), "L_grip": 0.5, "L_sh": 0.0,
}

KEYS = [
    (0, {}),
    (9, dict(hy=-0.10, hz=-0.08, h_yaw=-14, c_yaw=-18, c_lean=3,
             R_t=(0.06, -0.12, -0.10), R_p=(-0.25, 0.12, -0.2),
             L_t=(-0.12, -0.28, -0.14), L_p=(0.25, 0.0, -0.3))),
    (15, dict(hy=-0.02, hz=-0.09, h_yaw=-26, c_yaw=-30, c_lean=-6, c_bend=-4, rf=0.0,
              R_t=(0.04, 0.08, 0.26), R_p=(-0.30, 0.12, 0.0), R_roll=-30,
              R_wr=(0, 0, 0), R_grip=0.55,
              L_t=(-0.04, -0.46, 0.06), L_p=(0.25, -0.1, -0.2), L_grip=0.1, R_sh=6)),
    (19, dict(hy=-0.18, hz=-0.07, h_yaw=24, c_yaw=-6, c_lean=8, c_bend=3,
              R_t=(0.04, -0.10, 0.32), R_p=(-0.15, -0.25, 0.0), R_roll=-10,
              L_t=(-0.10, -0.30, -0.22), L_p=(0.2, 0.15, -0.3), R_sh=4)),
    (22, dict(hy=-0.25, hz=-0.06, h_yaw=32, c_yaw=8, c_lean=24, c_bend=10, rf=18,
              R_t=(0.06, -0.40, 0.36), R_p=(-0.25, -0.15, -0.1), R_roll=15,
              R_wr=(0, 0, 0), R_grip=0.12,
              L_t=(-0.10, -0.12, -0.36), L_p=(0.2, 0.2, -0.2), L_grip=0.15, R_sh=-4)),
    (27, dict(hy=-0.29, hz=-0.07, h_yaw=34, c_yaw=10, c_lean=32, c_bend=6, rf=32,
              R_t=(0.30, -0.28, -0.14), R_p=(0.0, -0.1, -0.4), R_roll=40,
              R_grip=0.1, L_t=(-0.12, -0.08, -0.42), L_p=(0.0, 0.2, -0.3), R_sh=0)),
    (34, dict(hy=-0.25, hz=-0.07, h_yaw=24, c_yaw=6, c_lean=26, c_bend=3, rf=20,
              R_t=(0.24, -0.20, -0.34), R_p=(-0.1, -0.1, -0.4), R_roll=30,
              R_grip=0.2, L_t=(-0.10, -0.10, -0.42), L_p=(0.1, 0.2, -0.3))),
    (41, dict(hy=-0.18, hz=-0.07, h_yaw=8, c_yaw=2, c_lean=12, c_bend=0, rf=6,
              R_t=(0.12, -0.28, -0.22), R_p=(-0.2, 0.0, -0.4), R_roll=0, R_grip=0.4,
              L_t=(-0.10, -0.28, -0.20), L_p=(0.2, 0.0, -0.4), L_grip=0.4)),
    (LAST_FRAME, {}),
]

# Foot ball-of-foot targets (world, m) and yaw (deg). Front foot = left.
FOOT_L = dict(ball=(0.17, -0.34, 0.023), yaw=6.0)
FOOT_R = dict(ball=(-0.20, 0.03, 0.023), yaw=-38.0)


# ---------------------------------------------------------------------------
def pchip(xs, ys, x):
    """Monotone cubic interpolation, zero slope at both ends."""
    n = len(xs)
    if x <= xs[0]:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    for i in range(1, n - 1):
        if d[i - 1] * d[i] > 0:
            w1 = 2 * h[i] + h[i - 1]
            w2 = h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
    i = max(j for j in range(n - 1) if xs[j] <= x)
    t = (x - xs[i]) / h[i]
    h00 = 2 * t ** 3 - 3 * t ** 2 + 1
    h10 = t ** 3 - 2 * t ** 2 + t
    h01 = -2 * t ** 3 + 3 * t ** 2
    h11 = t ** 3 - t ** 2
    return h00 * ys[i] + h10 * h[i] * m[i] + h01 * ys[i + 1] + h11 * h[i] * m[i + 1]


def flat(v):
    return list(v) if isinstance(v, (tuple, list)) else [v]


def param_tracks():
    cur = dict(DEFAULTS)
    rows = []
    for f, over in KEYS:
        cur = dict(cur)
        cur.update(over)
        rows.append((f, cur))
    tracks = {}
    for name in DEFAULTS:
        comps = len(flat(DEFAULTS[name]))
        for c in range(comps):
            tracks[(name, c)] = ([f for f, _ in rows], [flat(r[name])[c] for _, r in rows])
    return tracks


def sample(tracks, frame):
    out = {}
    for name, dflt in DEFAULTS.items():
        n = len(flat(dflt))
        vals = [pchip(*tracks[(name, c)], frame) for c in range(n)]
        out[name] = tuple(vals) if isinstance(dflt, tuple) else vals[0]
    return out


def euler_rest(x=0.0, y=0.0, z=0.0):
    return Euler((math.radians(x), math.radians(y), math.radians(z)), "XYZ").to_matrix()


def arc(u, v):
    return u.normalized().rotation_difference(v.normalized()).to_matrix()


def axis_angle(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis.normalized())


def two_bone(root, target, pole, l1, l2):
    """Return (elbow, wrist) for a 2-bone chain reaching target, bending toward pole."""
    to_t = target - root
    d = min(to_t.length, (l1 + l2) * 0.999)
    u = to_t.normalized()
    n = pole - root
    n = n - u * n.dot(u)
    if n.length < 1e-6:
        n = Vector((0, -1, 0)) - u * Vector((0, -1, 0)).dot(u)
    n.normalize()
    cos_a = max(-1.0, min(1.0, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)))
    a = math.acos(cos_a)
    elbow = root + (u * math.cos(a) + n * math.sin(a)) * l1
    return elbow, root + u * d


class Rig:
    def __init__(self, arm):
        self.arm = arm
        self.rest_m = {}
        self.rest_head = {}
        self.rest_tail = {}
        self.parent = {}
        for pb in arm.pose.bones:
            b = pb.bone
            self.rest_m[b.name] = b.matrix_local.copy()
            self.rest_head[b.name] = Vector(b.head_local)
            self.rest_tail[b.name] = Vector(b.tail_local)
            self.parent[b.name] = b.parent.name if b.parent else None
        self.order = [pb.name for pb in arm.pose.bones]

    def rest_rot(self, n):
        return self.rest_m[n].to_3x3()

    def rest_dir(self, n):
        return (self.rest_tail[n] - self.rest_head[n]).normalized()

    def length(self, n):
        return (self.rest_tail[n] - self.rest_head[n]).length


def solve_pose(rig, p):
    """Return {bone: 4x4 posed armature matrix} for the parameter set p."""
    T = {}      # total delta rotation (3x3)
    H = {}      # posed head positions
    P = {}      # posed matrices
    rest_head, parent = rig.rest_head, rig.parent

    def place(name, Rd=None, T_abs=None, head=None):
        par = parent[name]
        if T_abs is not None:
            Tb = T_abs
        else:
            Tb = (T[par] if par else Matrix.Identity(3)) @ (Rd if Rd is not None else Matrix.Identity(3))
        if head is None:
            head = H[par] + T[par] @ (rest_head[name] - rest_head[par]) if par else rest_head[name].copy()
        T[name] = Tb
        H[name] = head
        P[name] = Matrix.Translation(head) @ (Tb @ rig.rest_rot(name)).to_4x4()

    I3 = Matrix.Identity(3)
    # Root stays put
    T["Root"], H["Root"], P["Root"] = I3, rig.rest_head["Root"].copy(), rig.rest_m["Root"].copy()
    hips_rot = euler_rest(p["h_lean"], p["h_roll"], p["h_yaw"])
    hips_head = rest_head["Hips"] + Vector((p["hx"], p["hy"] - rest_head["Hips"].y, p["hz"]))
    place("Hips", T_abs=hips_rot, head=hips_head)

    # torso FK
    lean, bend, yaw = p["c_lean"] / 3.0, p["c_bend"] / 3.0, p["c_yaw"] / 3.0
    for n in ("Spine", "Chest", "UpperChest"):
        place(n, euler_rest(lean, bend, yaw))
    total_yaw = p["h_yaw"] + p["c_yaw"]
    head_yaw = max(-55.0, min(55.0, -0.85 * total_yaw))
    head_pitch = -0.6 * (p["c_lean"] + p["h_lean"])
    place("Neck", euler_rest(head_pitch * 0.4, 0, head_yaw * 0.4))
    place("Head", euler_rest(head_pitch * 0.6, 0, head_yaw * 0.6))

    # shoulders (small lift/fwd), then IK arms
    for side, sign in (("Right", -1), ("Left", 1)):
        sh = p["R_sh" if side == "Right" else "L_sh"]
        place(side + "Shoulder", euler_rest(0, -sign * sh, 0))
    for side, sign in (("Right", -1), ("Left", 1)):
        k = "R" if side == "Right" else "L"
        up, lo, hand = side + "UpperArm", side + "LowerArm", side + "Hand"
        # shoulder joint position follows the clavicle
        shoulder_head = H[side + "Shoulder"] + T[side + "Shoulder"] @ (rest_head[up] - rest_head[side + "Shoulder"])
        Tuc = T["UpperChest"]
        target = shoulder_head + Tuc @ Vector(p[k + "_t"])
        pole = shoulder_head + Tuc @ Vector(p[k + "_p"])
        l1, l2 = rig.length(up), rig.length(lo)
        elbow, wrist = two_bone(shoulder_head, target, pole, l1, l2)
        d1, d2 = (elbow - shoulder_head).normalized(), (wrist - elbow).normalized()
        roll = p[k + "_roll"]
        T_up = axis_angle(d1, roll * 0.4 * -sign) @ arc(rig.rest_dir(up), d1)
        place(up, T_abs=T_up, head=shoulder_head)
        T_lo = axis_angle(d2, roll * -sign) @ arc(rig.rest_dir(lo), d2)
        place(lo, T_abs=T_lo, head=elbow)
        wx, wy, wz = p[k + "_wr"]
        place(hand, T_abs=T_lo @ euler_rest(wx, wy, wz), head=wrist)
        # fingers: curl about the rest-frame Y axis (rest fingers point sideways, palm down)
        grip = p[k + "_grip"]
        for fin, (a, b, c) in {"Index": (55, 70, 45), "Middle": (60, 75, 50),
                               "Ring": (65, 80, 50), "Little": (70, 85, 50)}.items():
            for part, deg in zip(("Proximal", "Intermediate", "Distal"), (a, b, c)):
                place(side + fin + part, euler_rest(0, sign * deg * grip, 0))
        place(side + "ThumbMetacarpal", euler_rest(0, sign * 10 * grip, sign * -15 * grip))
        place(side + "ThumbProximal", euler_rest(0, sign * 25 * grip, 0))
        place(side + "ThumbDistal", euler_rest(0, sign * 25 * grip, 0))

    # IK legs. Ball of the foot is planted; rear foot rolls onto its toe.
    for side, foot_spec, rear in (("Left", FOOT_L, False), ("Right", FOOT_R, True)):
        up, lo, ft, toe = side + "UpperLeg", side + "LowerLeg", side + "Foot", side + "Toes"
        place(up, Matrix.Identity(3))  # position from hips; rotation replaced below
        hip = H[up]
        pitch = p["rf"] if rear else 0.0
        T_ft = Euler((0, 0, math.radians(foot_spec["yaw"])), "XYZ").to_matrix() @ euler_rest(pitch, 0, 0)
        ball = Vector(foot_spec["ball"])
        ankle = ball - T_ft @ (rest_head[toe] - rest_head[ft])
        l1, l2 = rig.length(up), rig.length(lo)
        pole = hip + Vector((0.15 if not rear else -0.10, -1.0, 0.0))
        knee, ankle_s = two_bone(hip, ankle, pole, l1, l2)
        d1, d2 = (knee - hip).normalized(), (ankle_s - knee).normalized()
        place(up, T_abs=arc(rig.rest_dir(up), d1), head=hip)
        place(lo, T_abs=arc(rig.rest_dir(lo), d2), head=knee)
        place(ft, T_abs=T_ft, head=ankle_s)
        place(toe, T_abs=T_ft @ euler_rest(-pitch, 0, 0), head=ball)
        place("ball_leaf_" + ("l" if side == "Left" else "r"), Matrix.Identity(3))

    # remaining leaf bones: follow their parent rigidly
    for n in rig.order:
        if n not in P:
            place(n, Matrix.Identity(3))
    return P


def to_basis(rig, P):
    out = {}
    for n in rig.order:
        par = rig.parent[n]
        Mb = rig.rest_m[n]
        if par:
            rel_rest = rig.rest_m[par].inverted() @ Mb
            B = rel_rest.inverted() @ P[par].inverted() @ P[n]
        else:
            B = Mb.inverted() @ P[n]
        out[n] = B
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, dst = argv[0], argv[1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    arm.animation_data_clear()
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.frame_start, sc.frame_end = 0, LAST_FRAME

    rig = Rig(arm)
    tracks = param_tracks()
    action = bpy.data.actions.new(ACTION_NAME)
    arm.animation_data_create().action = action
    prev = {}
    foot_log = {"Left": [], "Right": []}
    for f in range(0, LAST_FRAME + 1):
        P = solve_pose(rig, sample(tracks, f))
        B = to_basis(rig, P)
        for pb in arm.pose.bones:
            b = B[pb.name]
            q = b.to_quaternion()
            if pb.name in prev and prev[pb.name].dot(q) < 0:
                q.negate()
            prev[pb.name] = q
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if pb.name == "Hips":
                pb.location = b.to_translation()
                pb.keyframe_insert("location", frame=f)
        foot_log["Left"].append(tuple(P["LeftToes"].translation))
        foot_log["Right"].append(tuple(P["RightToes"].translation))
    action["release_frame"] = RELEASE_FRAME
    action["fps"] = FPS
    arm["release_frame"] = RELEASE_FRAME
    # one NLA-free action; make it the only one exported
    track = arm.animation_data.nla_tracks.new()
    track.name = ACTION_NAME
    strip = track.strips.new(ACTION_NAME, 0, action)
    strip.name = ACTION_NAME
    arm.animation_data.action = None

    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_animation_mode="NLA_TRACKS",
                              export_optimize_animation_size=False, export_extras=True,
                              export_apply=False, export_yup=True)
    with open(os.path.splitext(dst)[0] + ".json", "w") as fh:
        json.dump({"clip": ACTION_NAME, "fps": FPS, "frames": LAST_FRAME + 1,
                   "length_s": LAST_FRAME / FPS, "release_frame": RELEASE_FRAME,
                   "release_time_s": RELEASE_FRAME / FPS, "handedness": "right"}, fh, indent=2)
    # foot slide check
    for side in foot_log:
        pts = foot_log[side]
        print(side, "ball drift (m):", max((Vector(a) - Vector(pts[0])).length for a in pts))
    print("wrote", dst)


main()
