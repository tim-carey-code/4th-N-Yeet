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


def lerp(a, b, t):
    if a is None or b is None:
        return b if t >= 0.5 else a
    if isinstance(a, (int, float)):
        return a + (b - a) * t
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def ease(t, kind):
    if kind == "linear":
        return t
    if kind == "in":
        return t * t
    if kind == "out":
        return 1 - (1 - t) * (1 - t)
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

        def chain_target(side, upper, lower, end, target, pole, rest_pole):
            mu = m0(upper)
            root = mu.translation.copy()
            l1, l2 = self.length[upper], self.length[lower]
            joint = ik(root, Vector(target), l1, l2, Vector(pole))
            set_world(upper, aimed(upper, joint - root, Vector(pole), rest_pole))
            set_world(lower, aimed(lower, Vector(target) - joint, Vector(pole), rest_pole))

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
                             p[s + "_hand"], pole, Vector((0, 1, 0)))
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


def sample(keys, t):
    """keys: [(time_s, pose_dict, ease_kind)]; ease applies on the way INTO the key."""
    if t <= keys[0][0]:
        return dict(keys[0][1])
    for (t0, a, _), (t1, b, kind) in zip(keys, keys[1:]):
        if t <= t1:
            u = ease((t - t0) / (t1 - t0), kind)
            out = {}
            for k in set(a) | set(b):
                out[k] = lerp(a.get(k, DEFAULTS.get(k)), b.get(k, DEFAULTS.get(k)), u)
            return out
    return dict(keys[-1][1])


def bake(rig, action_name, keys, duration_s, loop, mirror=False):
    """Keys every frame from 0 to duration (inclusive) into a new action.
    mirror=True bakes the mirror image of the keys (left and right swapped,
    x flipped; issue #719 item 6), so a right-side clip comes from its
    left-side keys instead of a second set."""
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
        for name, m in basis.items():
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
    for fc in _fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = frames
    bpy.context.scene.render.fps = FPS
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
