"""Rig a cleaned A-pose character on the Mesh2Motion CC0 skeleton (issue #34).

    blender --background --python tools/blender/rig_character.py -- \
        --input clean.glb --skeleton skeleton.glb --clips idle-a.glb jog.glb \
        --output base_player.glb

Fits the joints to the mesh, weights it, straightens it into the skeleton's
T-pose (so the library clips apply unchanged), splits Body, Head and Hair, and
renames bones to Godot's SkeletonProfileHumanoid names. Fingers move with the
hand. JOINTS were measured on a 1.83 m A-pose model: check them for a new body.
Use full paths if Blender is a Flatpak.
"""
import argparse
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import split_character  # noqa: E402

# Left side, (x, z) in meters seen from the front. Depth is measured on the mesh.
# One table per body (--joints): "slim" is the first Meshy player, "titan" the big
# bulky body from issue #793 (measured on the cleaned 1.83 m model, arms about 25
# degrees out from vertical).
JOINT_SETS = {
    "slim": {
        "upperarm": (0.185, 1.445),
        "lowerarm": (0.325, 1.245),
        "hand": (0.455, 1.035),
        "thigh": (0.095, 0.930),
        "calf": (0.140, 0.530),
        "foot": (0.200, 0.105),
    },
    "titan": {
        "upperarm": (0.270, 1.450),
        "lowerarm": (0.420, 1.110),
        "hand": (0.545, 0.870),
        "thigh": (0.150, 0.950),
        "calf": (0.190, 0.500),
        "foot": (0.210, 0.106),
    },
}
JOINTS = JOINT_SETS["slim"]
# The finger chains keep the source hand's shape, scaled by this much (a bulky
# body has big hands); tools/art/skin_fingers.py then does the fine fit.
HAND_SCALE = {"slim": 1.0, "titan": 1.0}
hand_scale = 1.0
# The bulky body's arms come out a third longer than the skeleton the 115 move clips
# were keyed on, which folds elbows past their limits in near-body poses. Shorten the
# arms (mesh and joints) by this much along the T-pose arm, from the shoulder joint.
ARM_SCALE = {"slim": 1.0, "titan": 0.82}
arm_scale = 1.0
TORSO = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"]
CHAINS = [["upperarm", "lowerarm", "hand"], ["thigh", "calf", "foot"]]
FINGERS = ("index", "middle", "pinky", "ring", "thumb")


def humanoid_name(name):
    """Mesh2Motion bone name to SkeletonProfileHumanoid name."""
    fixed = {"root": "Root", "pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest",
             "spine_03": "UpperChest", "neck_01": "Neck", "head": "Head"}
    if name in fixed:
        return fixed[name]
    side = {"l": "Left", "r": "Right"}.get(name.rsplit("_", 1)[-1])
    if not side or "leaf" in name:
        return name
    stem = name.rsplit("_", 1)[0]
    limbs = {"clavicle": "Shoulder", "upperarm": "UpperArm", "lowerarm": "LowerArm",
             "hand": "Hand", "thigh": "UpperLeg", "calf": "LowerLeg", "foot": "Foot",
             "ball": "Toes"}
    if stem in limbs:
        return side + limbs[stem]
    finger, number = stem.rsplit("_", 1)
    finger = {"pinky": "Little"}.get(finger, finger.title())
    joints = ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" \
        else ["Proximal", "Intermediate", "Distal"]
    return side + finger + joints[int(number) - 1]


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--skeleton", required=True)
    p.add_argument("--clips", nargs="*", default=[])
    p.add_argument("--output", required=True)
    p.add_argument("--joints", choices=sorted(JOINT_SETS), default="slim")
    return p.parse_args(argv)


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(path), merge_vertices=True)
    return [o for o in bpy.data.objects if o not in before]


def depth_at(mesh, x, z, radius=0.05):
    """Middle of the mesh front to back around (x, z)."""
    ys = [v.co.y for v in mesh.vertices
          if abs(v.co.z - z) < 0.02 and abs(v.co.x - x) < radius]
    if not ys:
        raise SystemExit(f"no mesh near x={x:.2f} z={z:.2f}: adjust JOINTS")
    return (min(ys) + max(ys)) / 2


def fit_joints(mesh, source):
    """Joint positions inside the A-pose mesh, by source bone name."""
    fitted = dict(source)
    for name in TORSO:
        z = source[name].z
        fitted[name] = Vector((0, depth_at(mesh, 0, z), z))
    for side, sign in (("l", 1), ("r", -1)):
        for stem, (x, z) in JOINTS.items():
            # Both sides share one depth (the mean of the two), so the rig is symmetric
            # even when the mesh is not: keyrig's left/right mirroring relies on it.
            y = (depth_at(mesh, x, z) + depth_at(mesh, -x, z)) / 2
            fitted[f"{stem}_{side}"] = Vector((sign * x, y, z))
        clavicle = f"clavicle_{side}"
        fitted[clavicle] = Vector((source[clavicle].x, fitted["spine_03"].y,
                                   source[clavicle].z))
        # Toes follow the foot.
        for name in (f"ball_{side}", f"ball_leaf_{side}"):
            fitted[name] = fitted[f"foot_{side}"] + source[name] - source[f"foot_{side}"]
        # Hand and fingers keep their shape, turned to follow the forearm.
        hand, elbow = f"hand_{side}", f"lowerarm_{side}"
        turn = (source[hand] - source[elbow]).rotation_difference(
            fitted[hand] - fitted[elbow])
        for name in source:
            if name.startswith(FINGERS) and name.endswith("_" + side):
                fitted[name] = fitted[hand] + turn @ ((source[name] - source[hand]) * hand_scale)
    fitted["head_leaf"] = fitted["head"] + source["head_leaf"] - source["head"]
    return fitted


def weighting_armature(fitted, parents):
    """Temporary armature whose bones run joint to joint, for automatic weights."""
    next_joint = {"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03",
                  "spine_03": "neck_01", "neck_01": "head", "head": "head_leaf"}
    for s in ("l", "r"):
        next_joint.update({
            f"clavicle_{s}": f"upperarm_{s}", f"upperarm_{s}": f"lowerarm_{s}",
            f"lowerarm_{s}": f"hand_{s}", f"hand_{s}": f"middle_03_{s}",
            f"thigh_{s}": f"calf_{s}", f"calf_{s}": f"foot_{s}",
            f"foot_{s}": f"ball_{s}", f"ball_{s}": f"ball_leaf_{s}"})
    data = bpy.data.armatures.new("Fit")
    rig = bpy.data.objects.new("Fit", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, end in next_joint.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = fitted[name], fitted[end]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def auto_weight(obj, rig):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = [g.name for g in obj.vertex_groups]
    weights = []
    for v in obj.data.vertices:
        w = {names[g.group]: g.weight for g in v.groups if g.weight > 0.001}
        total = sum(w.values())
        weights.append({k: x / total for k, x in w.items()} if total else {})
    loose = sum(1 for w in weights if not w)
    print(f"  weighted {len(weights) - loose} of {len(weights)} vertices")
    if loose > len(weights) * 0.01:
        raise SystemExit("automatic weighting failed")
    return weights


def to_t_pose(fitted, source, parents):
    """Per-bone transforms from the fitted A-pose to the source bone directions."""
    turns, moved = {}, {}
    aim = {a: b for chain in CHAINS for a, b in zip(chain, chain[1:])}
    for name in source:  # parents come before children
        parent = parents[name]
        if parent is None:
            turns[name], moved[name] = Matrix.Identity(3), fitted[name]
            continue
        moved[name] = moved[parent] + turns[parent] @ (fitted[name] - fitted[parent])
        stem, side = name.rsplit("_", 1) if "_" in name else (name, "")
        if stem in aim:
            end = f"{aim[stem]}_{side}"
            turns[name] = (fitted[end] - fitted[name]).rotation_difference(
                source[end] - source[name]).to_matrix()
        elif stem == "hand" or name.startswith(FINGERS):
            turns[name] = turns[parent]
        else:  # torso, clavicles, feet and toes keep their direction
            turns[name] = Matrix.Identity(3)
    return turns, moved


def shorten_arms(mesh, weights, moved):
    """Shorten the T-pose arms by arm_scale along X, from each shoulder joint. The hand
    and fingers keep their size and only move in with the wrist (a shorter hand would
    change the palm the ball-carry and grip numbers are tuned on)."""
    hand_stems = ("hand",) + FINGERS
    wrist = {}
    for side in ("l", "r"):
        x0 = moved["upperarm_" + side].x
        old = moved["hand_" + side].x
        wrist[side] = (x0, (x0 + (old - x0) * arm_scale) - old)  # shoulder x, wrist shift
    for v, w in zip(mesh.vertices, weights):
        arm = sum(x for b, x in w.items() if b.startswith(("upperarm", "lowerarm")))
        hand = sum(x for b, x in w.items() if b.startswith(hand_stems))
        if not (arm or hand):
            continue
        side = "l" if v.co.x > 0 else "r"
        x0, shift = wrist[side]
        sign = 1 if side == "l" else -1
        if (v.co.x - x0) * sign > 0:
            scaled = x0 + (v.co.x - x0) * arm_scale
            v.co.x += arm * (scaled - v.co.x) + hand * shift
    for name, pos in moved.items():
        if name.startswith(("lowerarm", "hand") + FINGERS):
            x0, shift = wrist[name[-1]]
            if name.startswith("lowerarm"):
                pos.x = x0 + (pos.x - x0) * arm_scale
            else:
                pos.x += shift


def main():
    args = parse_args()
    global JOINTS, hand_scale, arm_scale
    arm_scale = ARM_SCALE[args.joints]
    JOINTS = JOINT_SETS[args.joints]
    hand_scale = HAND_SCALE[args.joints]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh_objects = [o for o in load(args.input) if o.type == "MESH"]
    if len(mesh_objects) != 1:
        raise SystemExit(f"expected one mesh, found {len(mesh_objects)}")
    body = mesh_objects[0]
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(body.data)
    bm.free()

    skeleton_objects = load(args.skeleton)
    rig = next(o for o in skeleton_objects if o.type == "ARMATURE")
    for o in skeleton_objects:
        if o != rig:
            bpy.data.objects.remove(o)
    source = {b.name: b.head_local.copy() for b in rig.data.bones}
    parents = {b.name: b.parent.name if b.parent else None for b in rig.data.bones}

    fitted = fit_joints(body.data, source)
    temp = weighting_armature(fitted, parents)
    weights = auto_weight(body, temp)
    turns, moved = to_t_pose(fitted, source, parents)

    for v, w in zip(body.data.vertices, weights):
        if w:
            co = v.co.copy()
            v.co = sum((x * (moved[b] + turns[b] @ (co - fitted[b])) for b, x in w.items()),
                       Vector())
    if arm_scale != 1.0:
        shorten_arms(body.data, weights, moved)
    floor = min(v.co.z for v in body.data.vertices)
    for v in body.data.vertices:
        v.co.z -= floor
    for name in moved:
        if name != "root":
            moved[name].z -= floor

    body.parent = None
    body.modifiers.clear()
    bpy.data.objects.remove(temp)

    # Move each source bone to its new joint. Orientations stay, so clips still fit.
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in rig.data.edit_bones:
        bone.use_connect = False
    for bone in rig.data.edit_bones:
        offset = moved[bone.name] - bone.head
        bone.head += offset
        bone.tail += offset
    bpy.ops.object.mode_set(mode="OBJECT")
    hips_scale = moved["pelvis"].z / source["pelvis"].z

    body.vertex_groups.clear()
    groups = {}
    for i, w in enumerate(weights):
        for name, x in w.items():
            if name not in groups:
                groups[name] = body.vertex_groups.new(name=name)
            groups[name].add([i], x, "REPLACE")

    actions = []
    for path in args.clips:
        known = set(bpy.data.actions)
        for o in load(path):
            bpy.data.objects.remove(o)
        actions += [a for a in bpy.data.actions if a not in known]

    # Rename the bones, their vertex groups and the clip channels together.
    renames = {n: humanoid_name(n) for n in source}
    for old, new in renames.items():
        rig.data.bones[old].name = new
        if old in body.vertex_groups:
            body.vertex_groups[old].name = new
    for action in actions:
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for old, new in renames.items():
                            curve.data_path = curve.data_path.replace(f'["{old}"]', f'["{new}"]')
                        if curve.data_path == 'pose.bones["Hips"].location':
                            for key in curve.keyframe_points:
                                key.co.y *= hips_scale
                                key.handle_left.y *= hips_scale
                                key.handle_right.y *= hips_scale

    rig.animation_data_create()
    rig.animation_data.action = None
    for action in actions:
        track = rig.animation_data.nla_tracks.new()
        track.name = action.name
        strip = track.strips.new(action.name, 0, action)
        strip.action_slot = action.slots[0]

    head_args = argparse.Namespace(neck=0.853, hairline=0.945, nape=0.905, dark=0.16)
    for part in split_character.split(body, head_args):
        # Godot needs node names unique across meshes and bones ("Head" is a bone).
        part.name = part.data.name = part.name + "Mesh"
        part.parent = rig
        part.modifiers.new("Armature", "ARMATURE").object = rig

    bpy.ops.export_scene.gltf(filepath=os.path.abspath(args.output), export_format="GLB",
                              export_animation_mode="NLA_TRACKS")
    print(f"wrote {args.output}")


main()
