"""Build paired tackle wrap-up & carrier takedown clips (issue #508).

    blender --background --python tools/blender/build_tackle_wrap.py

Imports assets/characters/base_player.glb, strips mesh objects, and exports
skeleton-only animation clips:
  - assets/animations/tackle_wrap_defender.glb
  - assets/animations/tackle_wrap_carrier.glb
"""
import math
import os

import bpy
from mathutils import Euler, Vector


REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BASE_PLAYER_GLB = os.path.join(REPO_ROOT, "assets", "characters", "base_player.glb")
OUT_DIR = os.path.join(REPO_ROOT, "assets", "animations")


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=BASE_PLAYER_GLB)
    bpy.context.scene.render.fps = 24
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 26

    # Remove mesh objects so exported animation .glb files stay lightweight.
    for obj in list(bpy.data.objects):
        if obj.type != "ARMATURE":
            bpy.data.objects.remove(obj, do_unlink=True)

    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action, do_unlink=True)


def get_armature():
    armatures = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
    if not armatures:
        raise RuntimeError("No armature found in base_player.glb")
    return armatures[0]


def reset_pose(armature):
    for pbone in armature.pose.bones:
        pbone.location = (0.0, 0.0, 0.0)
        pbone.rotation_mode = "QUATERNION"
        pbone.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pbone.scale = (1.0, 1.0, 1.0)


def world_delta_to_hips_location(armature, world_delta):
    """Convert an armature/world-space delta (X, Y, Z) to Hips pose_bone.location."""
    hips = armature.pose.bones["Hips"]
    return hips.bone.matrix_local.to_3x3().inverted() @ Vector(world_delta)


def key_pose(armature, frame, bone_rotations, world_hips_delta=(0.0, 0.0, 0.0)):
    bpy.context.scene.frame_set(frame)
    reset_pose(armature)

    if "Hips" not in armature.pose.bones:
        raise KeyError("Bone 'Hips' not found in armature.pose.bones")
    hips = armature.pose.bones["Hips"]
    hips.location = world_delta_to_hips_location(armature, world_hips_delta)
    hips.keyframe_insert(data_path="location", frame=frame)

    for bone_name, deg_xyz in bone_rotations.items():
        if bone_name not in armature.pose.bones:
            raise KeyError(f"Bone '{bone_name}' not found in armature.pose.bones")
        pbone = armature.pose.bones[bone_name]
        rx, ry, rz = (math.radians(a) for a in deg_xyz)
        pbone.rotation_quaternion = Euler((rx, ry, rz), "XYZ").to_quaternion()
        pbone.keyframe_insert(data_path="rotation_quaternion", frame=frame)


def build_defender_keyframes():
    # Character faces -Y in Blender Z-up; Hips rest Z is ~0.92 m.
    return [
        # Frame 0: ready stance
        (
            0,
            (0.0, 0.0, -0.05),
            {
                "Hips": (5.0, 0.0, 0.0),
                "Spine": (10.0, 0.0, 0.0),
                "Chest": (8.0, 0.0, 0.0),
                "Head": (-10.0, 0.0, 0.0),
                "LeftUpperLeg": (-20.0, 0.0, 5.0),
                "LeftLowerLeg": (35.0, 0.0, 0.0),
                "RightUpperLeg": (-15.0, 0.0, -5.0),
                "RightLowerLeg": (30.0, 0.0, 0.0),
                "LeftUpperArm": (20.0, 0.0, 25.0),
                "LeftLowerArm": (-45.0, 0.0, 0.0),
                "RightUpperArm": (20.0, 0.0, -25.0),
                "RightLowerArm": (-45.0, 0.0, 0.0),
            },
        ),
        # Frame 6: low tackle lunge (hips drop, torso forward, arms reaching forward & wide)
        (
            6,
            (0.0, -0.15, -0.25),
            {
                "Hips": (25.0, 0.0, 0.0),
                "Spine": (25.0, 0.0, 0.0),
                "Chest": (20.0, 0.0, 0.0),
                "Neck": (-15.0, 0.0, 0.0),
                "Head": (-20.0, 0.0, 0.0),
                "LeftUpperLeg": (-55.0, 0.0, 10.0),
                "LeftLowerLeg": (75.0, 0.0, 0.0),
                "RightUpperLeg": (15.0, 0.0, -10.0),
                "RightLowerLeg": (35.0, 0.0, 0.0),
                "LeftUpperArm": (75.0, 0.0, 45.0),
                "LeftLowerArm": (-15.0, 0.0, 0.0),
                "RightUpperArm": (75.0, 0.0, -45.0),
                "RightLowerArm": (-15.0, 0.0, 0.0),
            },
        ),
        # Frame 12: wrap-up (arms extended forward & clasping inward around carrier waist/ribs, head up)
        (
            12,
            (0.0, -0.25, -0.22),
            {
                "Hips": (20.0, 0.0, 0.0),
                "Spine": (22.0, 0.0, 0.0),
                "Chest": (18.0, 0.0, 0.0),
                "Neck": (-18.0, 0.0, 0.0),
                "Head": (-22.0, 0.0, 0.0),
                "LeftUpperLeg": (-45.0, 0.0, 8.0),
                "LeftLowerLeg": (65.0, 0.0, 0.0),
                "RightUpperLeg": (-30.0, 0.0, -8.0),
                "RightLowerLeg": (55.0, 0.0, 0.0),
                "LeftUpperArm": (85.0, 0.0, 18.0),
                "LeftLowerArm": (-55.0, -25.0, 0.0),
                "RightUpperArm": (85.0, 0.0, -18.0),
                "RightLowerArm": (-55.0, 25.0, 0.0),
            },
        ),
        # Frame 22: drive-to-ground (body pitches forward/down onto turf, knees bent)
        (
            22,
            (0.0, -0.45, -0.72),
            {
                "Hips": (65.0, 0.0, 0.0),
                "Spine": (15.0, 0.0, 0.0),
                "Chest": (10.0, 0.0, 0.0),
                "Head": (-20.0, 0.0, 0.0),
                "LeftUpperLeg": (-55.0, 0.0, 12.0),
                "LeftLowerLeg": (95.0, 0.0, 0.0),
                "RightUpperLeg": (-50.0, 0.0, -12.0),
                "RightLowerLeg": (90.0, 0.0, 0.0),
                "LeftUpperArm": (85.0, 0.0, 12.0),
                "LeftLowerArm": (-60.0, -25.0, 0.0),
                "RightUpperArm": (85.0, 0.0, -12.0),
                "RightLowerArm": (-60.0, 25.0, 0.0),
            },
        ),
        # Frame 26: grounded hold (world Z ~0.15 m, zero sideways drift)
        (
            26,
            (0.0, -0.48, -0.77),
            {
                "Hips": (72.0, 0.0, 0.0),
                "Spine": (12.0, 0.0, 0.0),
                "Chest": (8.0, 0.0, 0.0),
                "Head": (-18.0, 0.0, 0.0),
                "LeftUpperLeg": (-55.0, 0.0, 12.0),
                "LeftLowerLeg": (95.0, 0.0, 0.0),
                "RightUpperLeg": (-50.0, 0.0, -12.0),
                "RightLowerLeg": (90.0, 0.0, 0.0),
                "LeftUpperArm": (80.0, 0.0, 12.0),
                "LeftLowerArm": (-60.0, -25.0, 0.0),
                "RightUpperArm": (80.0, 0.0, -12.0),
                "RightLowerArm": (-60.0, 25.0, 0.0),
            },
        ),
    ]


def build_carrier_keyframes():
    return [
        # Frame 0: running/upright
        (
            0,
            (0.0, 0.0, 0.0),
            {
                "Hips": (5.0, 0.0, 0.0),
                "Spine": (8.0, 0.0, 0.0),
                "Chest": (5.0, 0.0, 0.0),
                "Head": (-8.0, 0.0, 0.0),
                "LeftUpperLeg": (-30.0, 0.0, 0.0),
                "LeftLowerLeg": (45.0, 0.0, 0.0),
                "RightUpperLeg": (20.0, 0.0, 0.0),
                "RightLowerLeg": (25.0, 0.0, 0.0),
                "LeftUpperArm": (30.0, 0.0, 15.0),
                "LeftLowerArm": (-75.0, 0.0, 0.0),
                "RightUpperArm": (35.0, 0.0, -15.0),
                "RightLowerArm": (-85.0, 0.0, 0.0),
            },
        ),
        # Frame 6: impact absorb (torso hunches, arms brace ball)
        (
            6,
            (0.0, 0.05, -0.10),
            {
                "Hips": (-10.0, 0.0, 0.0),
                "Spine": (22.0, 0.0, 0.0),
                "Chest": (20.0, 0.0, 0.0),
                "Head": (10.0, 0.0, 0.0),
                "LeftUpperLeg": (-35.0, 0.0, 8.0),
                "LeftLowerLeg": (55.0, 0.0, 0.0),
                "RightUpperLeg": (-20.0, 0.0, -8.0),
                "RightLowerLeg": (45.0, 0.0, 0.0),
                "LeftUpperArm": (55.0, 0.0, -20.0),
                "LeftLowerArm": (-105.0, 0.0, 0.0),
                "RightUpperArm": (55.0, 0.0, 20.0),
                "RightLowerArm": (-105.0, 0.0, 0.0),
            },
        ),
        # Frame 12: struggle (twist/fight against wrap)
        (
            12,
            (0.0, 0.10, -0.15),
            {
                "Hips": (-15.0, 15.0, 0.0),
                "Spine": (18.0, -18.0, 5.0),
                "Chest": (15.0, -12.0, 4.0),
                "Head": (5.0, 12.0, 0.0),
                "LeftUpperLeg": (-40.0, 0.0, 12.0),
                "LeftLowerLeg": (60.0, 0.0, 0.0),
                "RightUpperLeg": (10.0, 0.0, -10.0),
                "RightLowerLeg": (40.0, 0.0, 0.0),
                "LeftUpperArm": (60.0, 0.0, -18.0),
                "LeftLowerArm": (-100.0, 0.0, 0.0),
                "RightUpperArm": (45.0, 0.0, -30.0),
                "RightLowerArm": (-70.0, 0.0, 0.0),
            },
        ),
        # Frame 22: dragged down to turf (falling backward in-line with tackle)
        (
            22,
            (0.0, 0.35, -0.72),
            {
                "Hips": (-75.0, 0.0, 0.0),
                "Spine": (10.0, 0.0, 0.0),
                "Chest": (12.0, 0.0, 0.0),
                "Head": (18.0, 0.0, 0.0),
                "LeftUpperLeg": (-25.0, 0.0, 12.0),
                "LeftLowerLeg": (45.0, 0.0, 0.0),
                "RightUpperLeg": (-15.0, 0.0, -12.0),
                "RightLowerLeg": (35.0, 0.0, 0.0),
                "LeftUpperArm": (55.0, 0.0, -20.0),
                "LeftLowerArm": (-105.0, 0.0, 0.0),
                "RightUpperArm": (40.0, 0.0, -35.0),
                "RightLowerArm": (-60.0, 0.0, 0.0),
            },
        ),
        # Frame 26: grounded hold (flat on turf, world Z ~0.15 m, zero sideways drift)
        (
            26,
            (0.0, 0.38, -0.77),
            {
                "Hips": (-85.0, 0.0, 0.0),
                "Spine": (8.0, 0.0, 0.0),
                "Chest": (10.0, 0.0, 0.0),
                "Head": (15.0, 0.0, 0.0),
                "LeftUpperLeg": (-20.0, 0.0, 12.0),
                "LeftLowerLeg": (40.0, 0.0, 0.0),
                "RightUpperLeg": (-12.0, 0.0, -12.0),
                "RightLowerLeg": (30.0, 0.0, 0.0),
                "LeftUpperArm": (55.0, 0.0, -20.0),
                "LeftLowerArm": (-105.0, 0.0, 0.0),
                "RightUpperArm": (35.0, 0.0, -35.0),
                "RightLowerArm": (-55.0, 0.0, 0.0),
            },
        ),
    ]


def export_clip(clip_name, keyframes):
    reset_scene()
    armature = get_armature()
    armature.animation_data_create()
    action = bpy.data.actions.new(name=clip_name)
    armature.animation_data.action = action

    for frame, world_hips_delta, bone_rotations in keyframes:
        key_pose(armature, frame, bone_rotations, world_hips_delta=world_hips_delta)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, f"{clip_name}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_optimize_animation_size=False,
        export_animations=True,
        export_nla_strips=False,
    )
    print(f"Exported {out_path} ({os.path.getsize(out_path)} bytes)")


def main():
    export_clip("tackle_wrap_defender", build_defender_keyframes())
    export_clip("tackle_wrap_carrier", build_carrier_keyframes())


if __name__ == "__main__":
    main()
