# Pre-snap crouches (issue #525): poses the legs, back and arms on Skeleton3D during
# AnimationTree.mixer_applied, over the clip's pose, for the stances that have no clip
# (the two-point crouch and the QB under center). The three-point stance is a clip
# played by the animation tree, so it only gets a kind and a blend here. Written in the
# model's axes (+Z forward, +X left). Looks only: tune the StanceTuning values by eye.
class_name StanceMotion
extends RefCounted

var _kind: StringName = &""
var _blend := 0.0


## The stance in effect, or &"" once it has eased out.
func kind() -> StringName:
	return _kind


## 0 to 1: how far into the stance the body is.
func blend() -> float:
	return _blend


## True while a stance this class poses in code (not the clip) is in effect.
func is_posed() -> bool:
	return _blend > 0.0 and (_kind == StanceTuning.TWO_POINT or _kind == StanceTuning.QB_SET)


## Eases toward the stance of `kind` while `holding`, and out of it when not.
func step(delta: float, kind: StringName, holding: bool, t: StanceTuning) -> void:
	if delta <= 0.0 or t == null:
		return
	if holding and kind != &"":
		if kind != _kind and _blend > 0.0:
			# A new stance starts from the old one's pose fading out first.
			_blend = maxf(_blend - delta / maxf(t.release_s, 0.001), 0.0)
			if _blend > 0.0:
				return
		_kind = kind
		_blend = minf(_blend + delta / maxf(t.blend_in_s, 0.001), 1.0)
	else:
		_blend = maxf(_blend - delta / maxf(t.release_s, 0.001), 0.0)
		if _blend <= 0.0:
			_kind = &""


## How far the body drops to keep its feet planted, in meters.
func drop_m(t: StanceTuning) -> float:
	match _kind:
		StanceTuning.TWO_POINT:
			return t.two_point_drop_m * _blend
		StanceTuning.QB_SET:
			return t.qb_drop_m * _blend
	return 0.0


## Poses the legs, back and arms over the clip's pose. Call during mixer_applied.
func pose_bones(skeleton: Skeleton3D, t: StanceTuning) -> void:
	if not is_posed() or skeleton == null or t == null:
		return
	var qb := _kind == StanceTuning.QB_SET
	var bend := deg_to_rad(t.qb_knee_bend_deg if qb else t.two_point_knee_bend_deg)
	var lean := t.qb_lean_deg if qb else t.two_point_lean_deg
	# Thighs swing forward and shins back, so the knees bend and the feet stay under the hips.
	var thigh := Vector3(0.0, -cos(bend), sin(bend)) * _blend
	var shin := Vector3(0.0, -cos(bend), -sin(bend)) * _blend
	for side: String in ["Left", "Right"]:
		CarrierMotion.aim_bone(skeleton, StringName(side + "UpperLeg"), StringName(side + "LowerLeg"), thigh)
		CarrierMotion.aim_bone(skeleton, StringName(side + "LowerLeg"), StringName(side + "Foot"), shin)
	# The back leans over the legs, the head comes back up so the eyes stay on the line.
	var lean_total := lean * _blend
	for pair: Array in [[&"Spine", 0.4], [&"Chest", 0.4], [&"UpperChest", 0.2]]:
		CarrierMotion.turn_bone(skeleton, pair[0] as StringName,
				CarrierMotion.turn_basis(Vector3(lean_total * float(pair[1]), 0.0, 0.0)).get_rotation_quaternion())
	CarrierMotion.turn_bone(skeleton, &"Neck",
			CarrierMotion.turn_basis(Vector3(-lean_total * 0.5, 0.0, 0.0)).get_rotation_quaternion())
	if qb:
		var reach := t.qb_arm_reach * _blend
		if reach > 0.0:
			for side: String in ["Left", "Right"]:
				var across := 0.12 if side == "Left" else -0.12
				CarrierMotion.aim_bone(skeleton, StringName(side + "UpperArm"), StringName(side + "LowerArm"),
						Vector3(across, -0.5, 0.85).normalized() * reach)
				CarrierMotion.aim_bone(skeleton, StringName(side + "LowerArm"), StringName(side + "Hand"),
						Vector3(across * 0.5, -0.3, 1.0).normalized() * reach)
