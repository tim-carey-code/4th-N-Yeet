# Bone-level QB throwing motion (issue #418). Poses Spine, Neck, and both arms
# on Skeleton3D during AnimationTree.mixer_applied so nothing builds up across
# frames and the carried ball reads the posed hand.
#
# Written for a right-handed QB in the model's local axes (+Z chest, +X left
# front shoulder, -X right throwing arm) and mirrored for a left-handed QB.
class_name ThrowMotion
extends RefCounted

const DEFAULT_TUNING := preload("res://data/players/throw_motion_tuning.tres")

var tuning: ThrowMotionTuning = DEFAULT_TUNING
var _active := false
var _chest_deg := Vector3.ZERO
var _head_deg := Vector3.ZERO
var _right_arm := Vector3.ZERO
var _right_forearm := Vector3.ZERO
var _left_arm := Vector3.ZERO
var _left_forearm := Vector3.ZERO


func is_active() -> bool:
	return _active


## Updates the bone pose targets for this frame from the throw's windup/release state.
func step(active_windup: bool, windup_share: float, since_release_s: float,
		left_handed: bool, t: PlayerVisualTuning, trick: int = PlayerVisual.Trick.NONE) -> void:
	if not active_windup and since_release_s >= t.throw_follow_s:
		_clear()
		return
	_active = true
	var chest := Vector3.ZERO
	var head := Vector3.ZERO
	var throw_arm := Vector3.ZERO
	var throw_forearm := Vector3.ZERO
	var off_arm := Vector3.ZERO
	var off_forearm := Vector3.ZERO

	if since_release_s < t.throw_follow_s:
		var u := clampf(since_release_s / t.throw_follow_s, 0.0, 1.0)
		var whip := _smooth(u / tuning.follow_whip_share)
		var fade := 1.0 - _smooth((u - tuning.follow_whip_share) / (1.0 - tuning.follow_whip_share))
		var start := tuning.follow_start
		var end := tuning.follow_end
		chest = start.chest_deg * fade
		head = start.head_deg * fade
		throw_arm = _blend_dir(start.throw_arm, end.throw_arm, whip) * fade
		throw_forearm = _blend_dir(start.throw_forearm, end.throw_forearm, whip) * fade
		off_arm = start.off_arm.normalized() * fade
		off_forearm = start.off_forearm.normalized() * fade
	else:
		var plant := _smooth(windup_share / t.throw_plant_share)
		var cock := _smooth((windup_share - t.throw_plant_share) / (1.0 - t.throw_plant_share))
		var from := tuning.plant
		# Cock-back: throwing arm pulls back & elbow high by ear, off-arm points at target.
		var to := tuning.cock
		if trick == PlayerVisual.Trick.BEHIND_BACK:
			to = tuning.cock_behind_back
		elif trick == PlayerVisual.Trick.THROUGH_LEGS:
			to = tuning.cock_through_legs
		chest = from.chest_deg.lerp(to.chest_deg, cock) * plant
		head = from.head_deg.lerp(to.head_deg, cock) * plant
		throw_arm = _blend_dir(from.throw_arm.normalized(), to.throw_arm.normalized(), cock) * plant
		throw_forearm = _blend_dir(from.throw_forearm.normalized(), to.throw_forearm.normalized(), cock) * plant
		off_arm = _blend_dir(from.off_arm.normalized(), to.off_arm.normalized(), cock) * plant
		off_forearm = _blend_dir(from.off_forearm.normalized(), to.off_forearm.normalized(), cock) * plant

	if left_handed:
		_chest_deg = Vector3(chest.x, -chest.y, -chest.z)
		_head_deg = Vector3(head.x, -head.y, -head.z)
		_left_arm = Vector3(-throw_arm.x, throw_arm.y, throw_arm.z)
		_left_forearm = Vector3(-throw_forearm.x, throw_forearm.y, throw_forearm.z)
		_right_arm = Vector3(-off_arm.x, off_arm.y, off_arm.z)
		_right_forearm = Vector3(-off_forearm.x, off_forearm.y, off_forearm.z)
	else:
		_chest_deg = chest
		_head_deg = head
		_right_arm = throw_arm
		_right_forearm = throw_forearm
		_left_arm = off_arm
		_left_forearm = off_forearm


## Poses the QB throwing bones over the clip's pose. Call during mixer_applied.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not _active or skeleton == null:
		return
	CarrierMotion.turn_bone(skeleton, CarrierMotion.CHEST_BONE,
			CarrierMotion.turn_basis(_chest_deg).get_rotation_quaternion())
	CarrierMotion.turn_bone(skeleton, CarrierMotion.HEAD_BONE,
			CarrierMotion.turn_basis(_head_deg).get_rotation_quaternion())
	CarrierMotion.aim_bone(skeleton, &"LeftUpperArm", &"LeftLowerArm", _left_arm)
	CarrierMotion.aim_bone(skeleton, &"LeftLowerArm", &"LeftHand", _left_forearm)
	CarrierMotion.aim_bone(skeleton, &"RightUpperArm", &"RightLowerArm", _right_arm)
	CarrierMotion.aim_bone(skeleton, &"RightLowerArm", &"RightHand", _right_forearm)


func _clear() -> void:
	_active = false
	_chest_deg = Vector3.ZERO
	_head_deg = Vector3.ZERO
	_right_arm = Vector3.ZERO
	_right_forearm = Vector3.ZERO
	_left_arm = Vector3.ZERO
	_left_forearm = Vector3.ZERO


static func _smooth(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


static func _blend_dir(a: Vector3, b: Vector3, t: float) -> Vector3:
	var mixed := a.lerp(b, t)
	return mixed.normalized() if mixed.length_squared() > 0.0001 else Vector3.ZERO
