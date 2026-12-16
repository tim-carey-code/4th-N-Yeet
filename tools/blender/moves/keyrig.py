"""Pose-spec keyframing for the base_player rig (issue #497).

A clip is a list of key poses. Each key pose is a dict of a few numbers in
character space (Blender axes: forward -Y, left +X, up +Z). Every frame the
keys are eased into one pose, legs and arms are solved with two-bone IK
(feet and hands go exactly where they are told, so planted feet do not slide),
and every bone is keyed. Bones a pose does not mention keep the Idle_A
frame 0 pose (fingers, toes, collarbones).

Pose keys (all optional):
  hips      (x, y, z) Hips head position. Rest is (0, 0.027, 0.919).
  hips_rot  (pitch, roll, yaw) degrees. +pitch leans forward, +roll tips to
            the left, +yaw turns left. Applied in world space.
  spine, chest, upper, neck, head
            (pitch, roll, yaw) degrees, added in the hips' turned frame.
  l_foot, r_foot   (x, y, z) ankle position. Rest ankle height is 0.106.
  l_knee, r_knee   (x, y, z) direction the knee points (default forward).
  l_foot_rot, r_foot_rot  (pitch, yaw) degrees: +pitch lifts the toes,
            yaw turns the toes (+ = left). Default flat, straight ahead.
  l_foot_roll, r_foot_roll  degrees about the forward axis, same sign as
            hips_rot roll (-90 turns the sole toward a wall on the left).
  l_hand, r_hand   (x, y, z) wrist position, or None for the idle arm.
  l_elbow, r_elbow (x, y, z) direction the elbow points.
  l_wrist, r_wrist (pitch, roll, yaw) degrees on the hand bone, in the
            hips frame.
  l_toes_free, r_toes_free  1 = a raised heel leaves the toes in line with
            the foot (airborne or prone) instead of flat along the turf.
  l_hand_dir, r_hand_dir  (x, y, z) direction the fingers point, palm down
            (a hand planted on the turf). Replaces the wrist rotation.
  l_fingers, r_fingers  0 = flat/open (rest), 1 = Idle_A relaxed, 2 = fist.
  l_hand_aim, r_hand_aim  (fx, fy, fz, px, py, pz): the fingers point along f
            and the palm faces p. Replaces hand_dir and the wrist rotation.

A key is (time_s, pose, ease[, opts]). ease shapes the way INTO the key:
linear, in, out, smooth, anticipate (dips back first), overshoot (runs past
and settles back) or spring (settles with dying swings). opts (issue #719):
  hold  seconds the pose stays put after this key before moving on.
  arc   {position key: (dx, dy, dz)}: on the way into this key that position
        follows a curve bowed by (dx, dy, dz) at its middle (a swing, a step
        over), instead of a straight line.
"""
import math
import os
import re

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 30
FORWARD = Vector((0, -1, 0))
UP = Vector((0, 0, 1))

TORSO = [("Spine", "spine"), ("Chest", "chest"), ("UpperChest", "upper"),
         ("Neck", "neck"), ("Head", "head")]
# The most an arm solved to a hand target folds at the elbow, in degrees (the motion QA
# limit is 165, data/players/motion_qa_tuning.tres).
ARM_MAX_BEND = 160.0
# The bulky body's chest and arms (#793): the clips were keyed on a slim body, so their
# hands and elbows sit where the Titan's torso is. Past the first look, a hand or an elbow
# that lands inside the torso's ellipse (half width, half depth, metres, about the line from
# the hips to the top of the upper chest) is moved out along it. None on the slim body.
DEFAULT_TORSO_CLEAR = dict(hand=(0.32, 0.27), elbow=(0.33, 0.28))
# The clips were keyed on the slim body, in fixed metres: "the hand here, the foot there". The
# bulky body (#793) has wider shoulders and hips and longer arms, so those targets are
# re-placed for it (retargeted): a hand keeps its place relative to the shoulder, scaled by
# the arm's length ratio. (Feet are not moved: the bulky rig's feet rest within a centimetre of
# the slim ones, and a planted foot must not shift between frames.) The slim skeleton's shoulder
# and arm length, in metres, are from rig_character.JOINT_SETS.
DEFAULT_RETARGET = dict(shoulder=(0.185, 1.445), arm_length=0.491)
RETARGET = DEFAULT_RETARGET  # body_fixes.configure sets it per clip (None: the targets as keyed)
TORSO_CLEAR = DEFAULT_TORSO_CLEAR  # body_fixes.arm_clearance sets it per clip
FINGER_WORDS = ("Thumb", "Index", "Middle", "Ring", "Little")


def euler_deg(e):
    return Euler([math.radians(v) for v in e], "XYZ").to_matrix()


def frame(y, pole):
    """Orthonormal basis: y axis along y, z axis toward pole."""
    y = y.normalized()
    z = (pole - pole.dot(y) * y)
    if z.length < 1e-6:
        z = Vector((0, 0, 1)) if abs(y.z) < 0.9 else Vector((0, -1, 0))
        z = (z - z.dot(y) * y)
    z.normalize()
    x = y.cross(z)
    return Matrix((x, y, z)).transposed()


def ik(root, target, l1, l2, pole):
    """Two-bone IK: returns (joint position)."""
    to = target - root
    d = max(1e-4, min(to.length, (l1 + l2) * 0.9995))
    u = to.normalized()
    cos_a = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
    cos_a = max(-1.0, min(1.0, cos_a))
    v = pole - pole.dot(u) * u
    if v.length < 1e-6:
        v = FORWARD - FORWARD.dot(u) * u
    v.normalize()
    return root + l1 * (cos_a * u + math.sqrt(1 - cos_a * cos_a) * v)


def hinge_axis(root, target, pole):
    """Unit normal of the bend plane ik() puts the joint in: across the limb,
    so that crossing it with a bone gives the side the joint bends toward."""
    to = target - root
    u = to.normalized() if to.length > 1e-6 else Vector((0, 0, -1))
    v = pole - pole.dot(u) * u
    if v.length < 1e-6:
        v = FORWARD - FORWARD.dot(u) * u
    v.normalize()
    return u.cross(v).normalized()


def lerp(a, b, t):
    if a is None or b is None:
        return b if t >= 0.5 else a
    if isinstance(a, (int, float)):
        return a + (b - a) * t
    return tuple(x + (y - x) * t for x, y in zip(a, b))


# Strength of the anticipate / overshoot easings: how far past the ends the
# curve swings, as a share of the move (about 10 % at 1.70158).
BACK = 1.70158
# Spring: how many half-swings it makes settling, and how fast they die out.
SPRING_SWINGS = 3
SPRING_DAMP = 6.0


def ease(t, kind):
    """Share of the move done at t (0..1). Besides linear / in / out / smooth:
    anticipate dips back before it goes, overshoot runs past the end and comes
    back, spring settles on the end with a few dying swings."""
    if kind == "linear":
        return t
    if kind == "in":
        return t * t
    if kind == "out":
        return 1 - (1 - t) * (1 - t)
    if kind == "anticipate":
        return t * t * ((BACK + 1) * t - BACK)
    if kind == "overshoot":
        u = t - 1
        return 1 + u * u * ((BACK + 1) * u + BACK)
    if kind == "spring":
        if t >= 1:
            return 1.0
        return 1 - math.exp(-SPRING_DAMP * t) * math.cos(SPRING_SWINGS * math.pi * t)
    return t * t * (3 - 2 * t)  # smooth


class Rig:
    def __init__(self, arm):
        self.arm = arm
        self.bones = arm.data.bones
        self.pose = arm.pose.bones
        self.rest = {b.name: b.matrix_local.copy() for b in self.bones}
        self.order = []

        def walk(b):
            self.order.append(b.name)
            for c in b.children:
                walk(c)
        for b in self.bones:
            if b.parent is None:
                walk(b)
        self.length = {b.name: b.length for b in self.bones}
        self.idle = self._idle_basis()

    def _idle_basis(self):
        """Matrix_basis of every bone at Idle_A frame 0."""
        act = bpy.data.actions.get("Idle_A")
        if act is None:  # without it, unposed bones would silently bake at rest
            raise RuntimeError("Idle_A action not found: import base_player.glb first")
        self.arm.animation_data_create()
        self.arm.animation_data.action = act
        bpy.context.scene.frame_set(0)
        out = {pb.name: pb.matrix_basis.copy() for pb in self.pose}
        self.arm.animation_data.action = None
        for pb in self.pose:
            pb.matrix_basis = Matrix.Identity(4)
        return out

    def mirrored(self, world):
        """{bone: matrix_basis} of the mirror image of a solved pose (world
        from solve()): each bone takes its opposite's world transform
        reflected across the body's middle (x -> -x). Exact for any bone roll:
        the reflection is measured against both bones' rest poses."""
        if not hasattr(self, "_pairs"):
            self._pairs = mirror_pairs()
            s = Matrix.Diagonal((-1, 1, 1))
            self._fix = {}
            for name in self.order:
                opp = self._pairs.get(name, name)
                r_self = self.rest[opp].to_3x3()
                r_opp = self.rest[name].to_3x3()
                # rotation that maps the reflected rest of opp onto name's rest
                self._fix[name] = (s @ r_self @ s).inverted() @ r_opp
        s = Matrix.Diagonal((-1, 1, 1))
        flipped = {}
        for name in self.order:
            w = world[self._pairs.get(name, name)]
            rot = s @ w.to_3x3() @ s @ self._fix[name]
            m = rot.to_4x4()
            m.translation = s @ w.translation
            flipped[name] = m
        basis = {}
        for name in self.order:
            b = self.bones[name]
            if b.parent:
                basis[name] = (flipped[b.parent.name] @ self.local_rest(name)).inverted() @ flipped[name]
            else:
                basis[name] = self.rest[name].inverted() @ flipped[name]
        return basis

    def local_rest(self, name):
        b = self.bones[name]
        if b.parent is None:
            return self.rest[name]
        return self.rest[b.parent.name].inverted() @ self.rest[name]

    def solve(self, p):
        """Pose spec -> {bone: matrix_basis}."""
        world = {}
        basis = {}
        hips_rot = euler_deg(p.get("hips_rot", (0, 0, 0)))
        body = hips_rot  # turned frame for torso / wrist deltas

        def m0(name):
            b = self.bones[name]
            if b.parent is None:
                return self.rest[name].copy()
            return world[b.parent.name] @ self.local_rest(name)

        def set_world(name, m):
            world[name] = m
            b = self.bones[name]
            parent = world[b.parent.name] if b.parent else Matrix.Identity(4)
            basis[name] = (parent @ self.local_rest(name)).inverted() @ m \
                if b.parent else self.rest[name].inverted() @ m

        def rotated(m, rot):
            r = rot.to_4x4()
            head = m.translation.copy()
            out = r @ m
            out.translation = head
            return out

        def aimed(name, direction, pole_world, rest_pole):
            m = m0(name)
            rot0 = m.to_3x3()
            rel = rot0 @ self.rest[name].to_3x3().inverted()
            d0 = rot0.col[1].copy()
            p0 = rel @ rest_pole
            r = frame(direction, pole_world) @ frame(d0, p0).inverted()
            return rotated(m, r)

        def clear_torso(point, size):
            """`point` moved out of the torso's ellipse (see TORSO_CLEAR)."""
            if not TORSO_CLEAR or "UpperChest" not in world:
                return point
            hips = world["Hips"].translation
            uc = world["UpperChest"]
            top = uc.translation + uc.to_3x3().col[1] * self.length["UpperChest"]
            axis = top - hips
            t = (point - hips).dot(axis) / axis.length_squared
            if not 0.05 < t < 1.02:
                return point
            centre = hips + axis * t
            xa = uc.to_3x3().col[0]
            xa = (xa - xa.dot(axis.normalized()) * axis.normalized()).normalized()
            ya = axis.normalized().cross(xa)
            q = point - centre
            dx, dy = q.dot(xa), q.dot(ya)
            r = math.hypot(dx / size[0], dy / size[1])
            if r >= 1.0:
                return point
            if r < 1e-3:  # dead centre: out the front of the chest
                dx, dy, r = 0.0, -size[1] * 1e-3, 1e-3
            k = 1.01 / r
            return point + xa * (dx * k - dx) + ya * (dy * k - dy)

        def chain_target(side, upper, lower, end, target, pole, rest_pole, max_bend=None, avoid=False):
            mu = m0(upper)
            root = mu.translation.copy()
            l1, l2 = self.length[upper], self.length[lower]
            if max_bend is not None:
                # A target nearer the root than a bend of max_bend degrees allows is
                # moved out along the same line: the longer arms of the bulky body (#793)
                # would otherwise fold the elbow right up for hands near the shoulder.
                inner = math.radians(180.0 - max_bend)
                near = math.sqrt(l1 * l1 + l2 * l2 - 2 * l1 * l2 * math.cos(inner))
                to = Vector(target) - root
                if 1e-6 < to.length < near:
                    target = root + to.normalized() * near
            if avoid and RETARGET and RETARGET.get("hands", True):
                # in the shoulder's own frame: the slim shoulder is where the keyed pose had it
                parent = self.bones[upper].parent.name
                rel = world[parent].to_3x3() @ self.rest[parent].to_3x3().inverted()
                sign = 1.0 if self.rest[upper].translation.x > 0 else -1.0
                shift = Vector((sign * (self.rest[upper].translation.x * sign - RETARGET["shoulder"][0]), 0.0,
                                self.rest[upper].translation.z - RETARGET["shoulder"][1]))
                slim_shoulder = root - rel @ shift
                k = (l1 + l2) / RETARGET["arm_length"]
                moved = root + (Vector(target) - slim_shoulder) * k
                # Near the body's middle a hand is holding something (the two-hand ball hold, the
                # chest): the ball is as wide as ever, so those keys stay; the arm's reach moves
                # out only for hands out at the sides.
                w = min(1.0, max(0.0, (abs(target[0]) - 0.10) / 0.20))
                w = w * w * (3.0 - 2.0 * w)
                target = Vector(target).lerp(moved, w)
            if avoid:
                target = clear_torso(Vector(target), TORSO_CLEAR["hand"] if TORSO_CLEAR else None)
            joint = ik(root, Vector(target), l1, l2, Vector(pole))
            if avoid and TORSO_CLEAR:  # swing the elbow out of the chest by turning its pole outward
                pole = Vector(pole)
                for k in range(1, 9):
                    moved = clear_torso(joint, TORSO_CLEAR["elbow"])
                    mid = (joint + Vector(target)) * 0.5  # the forearm's middle sinks in too
                    out_mid = clear_torso(mid, TORSO_CLEAR["elbow"])
                    if (moved - joint).length < 1e-3 and (out_mid - mid).length < 1e-3:
                        break
                    push = (moved - joint) + (out_mid - mid)
                    pole = pole + push.normalized() * (0.6 * k)
                    joint = ik(root, Vector(target), l1, l2, pole)
            # Both bones turn about one hinge axis, the normal of the plane the
            # pole puts the joint in. Aiming each bone at the raw pole instead
            # rolls it 180 degrees about itself on the frame the pole lines up
            # with it (a thigh raised toward a forward knee pole, a shin folded
            # back past it), which twists the skin for a frame (#719).
            hinge = hinge_axis(root, Vector(target), Vector(pole))
            up_dir, low_dir = joint - root, Vector(target) - joint
            set_world(upper, aimed(upper, up_dir, hinge.cross(up_dir.normalized()), rest_pole))
            set_world(lower, aimed(lower, low_dir, hinge.cross(low_dir.normalized()), rest_pole))

        for name in self.order:
            if name in world:
                continue
            if name == "Root":
                set_world(name, m0(name))
            elif name == "Hips":
                m = rotated(m0(name), hips_rot)
                m.translation = Vector(p.get("hips", (0, 0.027, 0.919)))
                set_world(name, m)
            elif name in dict(TORSO):
                key = dict(TORSO)[name]
                e = euler_deg(p.get(key, (0, 0, 0)))
                set_world(name, rotated(m0(name), body @ e @ body.inverted()))
            elif name in ("LeftUpperLeg", "RightUpperLeg"):
                s = "l" if name.startswith("Left") else "r"
                side = "Left" if s == "l" else "Right"
                rest_ankle = self.rest[side + "Foot"].translation
                target = p.get(s + "_foot", tuple(rest_ankle))
                pole = p.get(s + "_knee", tuple(hips_rot @ FORWARD))
                chain_target(s, side + "UpperLeg", side + "LowerLeg", side + "Foot",
                             target, pole, FORWARD)
            elif name in ("LeftFoot", "RightFoot"):
                s = "l" if name.startswith("Left") else "r"
                pitch, yaw = p.get(s + "_foot_rot", (0, 0))
                rest_dir = (self.rest[name].to_3x3().col[1]).normalized()
                r = euler_deg((0, 0, yaw)) @ Matrix.Rotation(math.radians(-pitch), 3, "X")
                # pitch about the foot's own side axis after yaw
                side_axis = (euler_deg((0, 0, yaw)) @ Vector((1, 0, 0)))
                r = Matrix.Rotation(math.radians(-pitch), 3, side_axis) @ euler_deg((0, 0, yaw))
                r = euler_deg((0, p.get(s + "_foot_roll", 0), 0)) @ r
                d = r @ rest_dir
                set_world(name, aimed(name, d, r @ UP, UP))
            elif name in ("LeftToes", "RightToes"):
                s = "l" if name.startswith("Left") else "r"
                pitch, yaw = p.get(s + "_foot_rot", (0, 0))
                m = m0(name) @ self.idle[name]
                if pitch < 0 and p.get(s + "_toes_free", 0) < 1:  # heel up: bend the toes so they stay flat on the turf
                    roll = euler_deg((0, p.get(s + "_foot_roll", 0), 0))
                    d = roll @ euler_deg((0, 0, yaw)) @ Vector((0, -1, -0.03))
                    flat = aimed(name, d, roll @ euler_deg((0, 0, yaw)) @ UP, UP)
                    m = flat.lerp(m, p.get(s + "_toes_free", 0))
                set_world(name, m)
            elif name in ("LeftUpperArm", "RightUpperArm") and \
                    p.get(("l" if name.startswith("Left") else "r") + "_hand") is not None:
                s = "l" if name.startswith("Left") else "r"
                side = "Left" if s == "l" else "Right"
                pole = p.get(s + "_elbow", (0, 1, -0.3))
                chain_target(s, side + "UpperArm", side + "LowerArm", side + "Hand",
                             p[s + "_hand"], pole, Vector((0, 1, 0)), max_bend=ARM_MAX_BEND, avoid=True)
            elif name in ("LeftHand", "RightHand"):
                s = "l" if name.startswith("Left") else "r"
                m = m0(name) @ self.idle[name]
                d = p.get(s + "_hand_dir")
                e = p.get(s + "_wrist")
                aim = p.get(s + "_hand_aim")
                if aim is not None:  # palms face down (-Z) in the rest pose
                    m = aimed(name, Vector(aim[:3]), Vector(aim[3:]), Vector((0, 0, -1)))
                elif d is not None:
                    m = aimed(name, Vector(d), UP, UP)
                elif e is not None:
                    m = rotated(m, body @ euler_deg(e) @ body.inverted())
                set_world(name, m)
            elif any(w in name for w in FINGER_WORDS) and not name.endswith(("_l", "_r")):
                s = "l" if name.startswith("Left") else "r"
                curl = p.get(s + "_fingers", 1.0)
                idle = self.idle[name]
                if curl <= 1:
                    q = Quaternion().slerp(idle.to_quaternion(), curl)
                else:
                    extra = curl - 1
                    q = idle.to_quaternion()
                    if "Thumb" not in name:
                        q = q @ Quaternion((1, 0, 0), math.radians(55 * extra))
                    else:
                        q = q @ Quaternion((0, 0, 1), math.radians(-20 * extra))
                set_world(name, m0(name) @ q.to_matrix().to_4x4())
            else:
                set_world(name, m0(name) @ self.idle.get(name, Matrix.Identity(4)))
        return basis, world


def retime(spec, duration):
    """The clip stretched or squeezed to last `duration` seconds (issue #719
    item 7): key times scale, and so do the marks (frames, rounded). Use it
    when the game's data says how long a clip plays, e.g. the get-up's
    carrier_getup_s, so the clip ends where the game stops playing it."""
    k = duration / spec["duration"]
    keys = [(key[0] * k,) + tuple(key[1:]) for key in spec["keys"]]
    marks = {name: int(round(f * k)) for name, f in spec.get("marks", {}).items()}
    return dict(spec, duration=duration, keys=keys, marks=marks)


MIRROR_TABLE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
                            "data", "players", "bone_mirror_table.tres")


def mirror_pairs(path=MIRROR_TABLE):
    """{bone: opposite bone} from the game's bone mirror table (both ways), so
    the build and the runtime ClipMirror share one left/right list."""
    text = open(path).read()
    out = {}
    for a, b in re.findall(r'&"(\w+)":\s*&"(\w+)"', text):
        out[a], out[b] = b, a
    return out


def mirror_clip(spec, action):
    """The mirror image of a clip spec (issue #719 item 6): same keys, baked
    with left and right swapped (bake(mirror=True)), marks renamed left <->
    right. Use it for a new right-side clip instead of a second set of keys:

        "dive_right": lambda: keyrig.mirror_clip(dive_left(), "Dive_R"),
    """
    swap = {"left": "right", "right": "left", "Left": "Right", "Right": "Left"}
    marks = {re.sub(r"left|right|Left|Right", lambda m: swap[m.group(0)], k): v
             for k, v in spec.get("marks", {}).items()}
    return dict(spec, action=action, marks=marks, mirror=not spec.get("mirror", False))


DEFAULTS = {
    "hips": (0, 0.027, 0.919), "hips_rot": (0, 0, 0),
    "spine": (0, 0, 0), "chest": (0, 0, 0), "upper": (0, 0, 0), "neck": (0, 0, 0), "head": (0, 0, 0),
    "l_foot": (0.095, 0.077, 0.106), "r_foot": (-0.095, 0.077, 0.106),
    "l_foot_rot": (0, 0), "r_foot_rot": (0, 0),
    "l_foot_roll": 0, "r_foot_roll": 0,
    "l_toes_free": 0, "r_toes_free": 0,
    "l_fingers": 1.0, "r_fingers": 1.0,
    "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0),
    "l_elbow": (0.3, 1, -0.6), "r_elbow": (-0.3, 1, -0.6),
    "l_wrist": (0, 0, 0), "r_wrist": (0, 0, 0),
}


def _opts(key):
    return key[3] if len(key) > 3 else {}


def arc(a, b, bend, u):
    """Point u (0..1) along a quadratic curve from a to b that passes through
    the midpoint moved by bend at u = 0.5. bend None or zero is a straight line."""
    if a is None or b is None or not bend:
        return lerp(a, b, u)
    c = tuple((x + y) / 2 + 2 * d for x, y, d in zip(a, b, bend))
    return tuple((1 - u) ** 2 * x + 2 * u * (1 - u) * m + u * u * y
                 for x, m, y in zip(a, c, b))


def sample(keys, t):
    """keys: [(time_s, pose_dict, ease_kind[, opts])]; ease applies on the way
    INTO the key. opts (all optional):
      hold  seconds the pose stays put at this key before it starts toward the
            next one (the next key's time still says when it arrives).
      arc   {position key: (dx, dy, dz)}: on the way INTO this key that hand,
            foot or hips position travels a curve whose midpoint is moved by
            (dx, dy, dz), instead of a straight line (a swing, a step over).
    """
    if t <= keys[0][0]:
        return dict(keys[0][1])
    for k0, k1 in zip(keys, keys[1:]):
        (t0, a, _), (t1, b, kind) = k0[:3], k1[:3]
        if t <= t1:
            start = min(t0 + _opts(k0).get("hold", 0.0), t1)
            if t <= start:
                return dict(a)
            u = ease((t - start) / (t1 - start), kind)
            bends = _opts(k1).get("arc", {})
            out = {}
            for k in set(a) | set(b):
                out[k] = arc(a.get(k, DEFAULTS.get(k)), b.get(k, DEFAULTS.get(k)), bends.get(k), u)
            return out
    return dict(keys[-1][1])


UPPER_BODY_TUNING = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
                                 "data", "players", "upper_body_tuning.tres")


def layer_root(path=UPPER_BODY_TUNING):
    """The bone the game's upper-body layer starts at (UpperBodyTuning.root_bone)."""
    m = re.search(r'^root_bone\s*=\s*&"(\w+)"', open(path).read(), re.M)
    return m.group(1) if m else "Spine"


def layer_bones(rig, layer):
    """Bones of one animation layer (issue #719 item 5), split the way the game
    splits them: "upper" is the layer root and every bone below it (what
    UpperBodyLayer plays), "lower" is the rest (hips, legs, root)."""
    upper = set()
    todo = [rig.bones[layer_root()]]
    while todo:
        b = todo.pop()
        upper.add(b.name)
        todo.extend(b.children)
    if layer == "upper":
        return upper
    if layer == "lower":
        return set(rig.order) - upper
    raise ValueError("layer is 'upper' or 'lower', not %r" % (layer,))


def bake(rig, action_name, keys, duration_s, loop, layer=None, legs=None, mirror=False, fix=None):
    """Keys every frame from 0 to duration (inclusive) into a new action.

    layer="upper" or "lower" keys only that layer's bones (layer_bones), so an
    upper-body clip is its own action with no leg motion, the way the game
    plays it. The other bones stay at rest, and Godot drops their constant
    tracks on import.

    legs=(keys, duration_s, loop) puts another clip under this one: its lower
    layer, this clip's upper layer, joined bone by bone in each bone's own
    space the way the game's filtered blend joins them. A looping legs clip
    repeats under a longer upper clip. For previews of leg set x upper-body
    combinations; the game files stay one layer each.

    mirror=True bakes the mirror image of the keys (left and right swapped,
    x flipped; issue #719 item 6), so a right-side clip comes from its
    left-side keys instead of a second set.

    fix is a clip spec's clean-up passes (cleanup.py, issue #746): pops eased
    out and planted feet held to a steady line."""
    keyed = layer_bones(rig, layer) if layer else None
    lower = layer_bones(rig, "lower") if legs else ()
    arm = rig.arm
    act = bpy.data.actions.new(action_name)
    arm.animation_data_create()
    arm.animation_data.action = act
    frames = int(round(duration_s * FPS))
    prev = {}
    for f in range(frames + 1):
        t = f / FPS
        basis, world = rig.solve(sample(keys, t))
        if mirror:
            basis = rig.mirrored(world)
        if legs:
            leg_keys, leg_s, leg_loop = legs
            leg_t = t % leg_s if leg_loop and leg_s > 0 else min(t, leg_s)
            leg_basis, _ = rig.solve(sample(leg_keys, leg_t))
            for name in lower:
                basis[name] = leg_basis[name]
        for name, m in basis.items():
            if keyed is not None and name not in keyed:
                continue
            pb = rig.pose[name]
            loc, rot, scale = m.decompose()
            if name in prev and prev[name].dot(rot) < 0:
                rot = -rot
            prev[name] = rot
            pb.rotation_mode = "QUATERNION"
            pb.location = loc
            pb.rotation_quaternion = rot
            pb.scale = (1, 1, 1)
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    # Every frame is keyed, so the shape of the motion (easing, arcs, holds)
    # is all in the keys; LINEAR only joins neighbouring frames, the way Godot
    # plays the exported tracks.
    for fc in _fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = frames
    bpy.context.scene.render.fps = FPS
    if fix:
        import cleanup  # here, because cleanup uses this module's IK
        cleanup.run(arm, frames, loop, fix)
    return act, frames


def _fcurves(act):
    if hasattr(act, "fcurves") and len(getattr(act, "fcurves", [])):
        return list(act.fcurves)
    out = []
    for layer in getattr(act, "layers", []):
        for strip in layer.strips:
            for bag in strip.channelbags:
                out.extend(bag.fcurves)
    return out


def load_base(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    return arm


def strip_other_actions(keep):
    for a in list(bpy.data.actions):
        if a != keep:
            bpy.data.actions.remove(a)


def export(arm, path):
    """Armature and its one action only: no meshes or textures (the clip
    files are an animation library for base_player.glb's skeleton)."""
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, use_active_scene=True,
        export_animations=True, export_animation_mode="ACTIONS",
        export_optimize_animation_size=False, export_force_sampling=True,
        export_frame_range=False, export_reset_pose_bones=True,
        export_def_bones=False, export_anim_single_armature=True,
        export_skins=False, export_materials="NONE")
