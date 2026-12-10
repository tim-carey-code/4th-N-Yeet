# Bone-level QB throwing motion (issue #418). Poses Spine, Neck, and both arms
# on Skeleton3D during AnimationTree.mixer_applied so nothing builds up across
# frames and the carried ball reads the posed hand.
#
# Written for a right-handed QB in the model's local axes (+Z chest, +X left
# front shoulder, -X right throwing arm) and mirrored for a left-handed QB.
class_name ThrowMotion
extends RefCounted

const TRICK_NONE := 0
const TRICK_BEHIND_BACK := 1
const TRICK_THROUGH_LEGS := 2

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
		left_handed: bool, t: PlayerVisualTuning, trick: int = TRICK_NONE) -> void:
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
		var whip := _smooth(u / 0.35)
		var fade := 1.0 - _smooth((u - 0.35) / 0.65)
		chest = Vector3(14.0, 22.0, 0.0) * fade
		head = Vector3(-6.0, 10.0, 0.0) * fade
		throw_arm = _blend_dir(Vector3(0.35, -0.35, 0.87), Vector3(0.55, -0.72, 0.42), whip) * fade
		throw_forearm = _blend_dir(Vector3(0.35, -0.25, 0.90), Vector3(0.60, -0.68, 0.42), whip) * fade
		off_arm = Vector3(0.35, -0.75, -0.55).normalized() * fade
		off_forearm = Vector3(0.20, -0.20, 0.96).normalized() * fade
	else:
		var plant := _smooth(windup_share / t.throw_plant_share)
		var cock := _smooth((windup_share - t.throw_plant_share) / (1.0 - t.throw_plant_share))
		# Plant / two-hand set: both hands brought toward chest/ball, head turned to target.
		var plant_chest := Vector3(6.0, 0.0, 0.0)
		var plant_head := Vector3(0.0, 55.0, 0.0)
		var plant_throw_arm := Vector3(-0.25, -0.55, 0.80).normalized()
		var plant_throw_forearm := Vector3(0.45, 0.65, 0.60).normalized()
		var plant_off_arm := Vector3(0.25, -0.55, 0.80).normalized()
		var plant_off_forearm := Vector3(-0.50, 0.60, 0.62).normalized()

		# Cock-back: throwing arm pulls back & elbow high by ear, off-arm points at target.
		var cock_chest := Vector3(-8.0, -18.0, -6.0)
		var cock_head := Vector3(0.0, 75.0, 0.0)
		var cock_throw_arm := Vector3(-0.82, 0.45, -0.35).normalized()
		var cock_throw_forearm := Vector3(-0.25, 0.92, 0.28).normalized()
		var cock_off_arm := Vector3(0.95, 0.15, 0.25).normalized()
		var cock_off_forearm := Vector3(0.96, 0.10, 0.25).normalized()
		if trick == TRICK_BEHIND_BACK:
			cock_chest = Vector3(10.0, -40.0, -12.0)
			cock_head = Vector3(0.0, 65.0, 0.0)
			cock_throw_arm = Vector3(0.25, -0.45, -0.86).normalized()
			cock_throw_forearm = Vector3(0.85, -0.15, -0.50).normalized()
			cock_off_arm = Vector3(0.70, 0.25, 0.67).normalized()
			cock_off_forearm = Vector3(0.60, 0.25, 0.76).normalized()
		elif trick == TRICK_THROUGH_LEGS:
			cock_chest = Vector3(32.0, -10.0, 0.0)
			cock_head = Vector3(-20.0, 50.0, 0.0)
			cock_throw_arm = Vector3(0.15, -0.92, -0.36).normalized()
			cock_throw_forearm = Vector3(0.20, -0.70, -0.68).normalized()
			cock_off_arm = Vector3(0.65, -0.40, 0.64).normalized()
			cock_off_forearm = Vector3(0.45, -0.20, 0.87).normalized()

		chest = plant_chest.lerp(cock_chest, cock) * plant
		head = plant_head.lerp(cock_head, cock) * plant
		throw_arm = _blend_dir(plant_throw_arm, cock_throw_arm, cock) * plant
		throw_forearm = _blend_dir(plant_throw_forearm, cock_throw_forearm, cock) * plant
		off_arm = _blend_dir(plant_off_arm, cock_off_arm, cock) * plant
		off_forearm = _blend_dir(plant_off_forearm, cock_off_forearm, cock) * plant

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
	CarrierMotion._turn(skeleton, CarrierMotion.CHEST_BONE,
			CarrierMotion._turn_basis(_chest_deg).get_rotation_quaternion())
	CarrierMotion._turn(skeleton, CarrierMotion.HEAD_BONE,
			CarrierMotion._turn_basis(_head_deg).get_rotation_quaternion())
	CarrierMotion._aim(skeleton, &"LeftUpperArm", &"LeftLowerArm", _left_arm)
	CarrierMotion._aim(skeleton, &"LeftLowerArm", &"LeftHand", _left_forearm)
	CarrierMotion._aim(skeleton, &"RightUpperArm", &"RightLowerArm", _right_arm)
	CarrierMotion._aim(skeleton, &"RightLowerArm", &"RightHand", _right_forearm)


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
