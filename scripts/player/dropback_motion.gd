# QB dropback footwork (issue #439): poses the hips and legs on Skeleton3D during
# AnimationTree.mixer_applied, at the drop's step cadence, over the clip's pose.
# A 3-step drop is a short backpedal with the hips square; a 5 or 7-step drop opens
# the hips toward the throwing side and crosses the feet over. Written for a
# right-handed QB in the model's axes (+Z upfield, +X left) and mirrored for a
# left-hander. Looks only: tune the QBDropTuning values by eye in a live match.
class_name DropbackMotion
extends RefCounted

const HIPS_BONE := &"Hips"

var _active := false
var _phase := 0.0
var _hip_yaw_deg := 0.0
var _left_thigh := Vector3.ZERO
var _left_shin := Vector3.ZERO
var _right_thigh := Vector3.ZERO
var _right_shin := Vector3.ZERO


func is_active() -> bool:
	return _active


## The footwork phase, in steps taken so far (for tests and the stride readout).
func steps_taken() -> float:
	return _phase


## Advances the drop. `dropping` is true from the snap until the last step lands;
## `steps` is the play's 3, 5 or 7.
func step(delta: float, dropping: bool, steps: int, left_handed: bool, t: QBDropTuning) -> void:
	if not dropping or steps <= 0:
		_clear()
		return
	_active = true
	_phase += delta * t.cadence(steps)
	var open := 1.0 if steps >= 5 else 0.0
	# The hips open toward the throwing side: a right-hander turns right (negative yaw).
	_hip_yaw_deg = t.hip_open_deg * open * (1.0 if left_handed else -1.0)
	var swing := sin(_phase * PI)
	var cross := t.crossover * open
	# One foot back while the other drives: the thighs swing opposite, the shin bends
	# on the leg that is lifting, and a deep drop crosses each foot over the other.
	var left_back := maxf(swing, 0.0)
	var right_back := maxf(-swing, 0.0)
	_left_thigh = _leg_dir(-swing * t.thigh_swing, cross * left_back, left_handed, true)
	_right_thigh = _leg_dir(swing * t.thigh_swing, cross * right_back, left_handed, false)
	_left_shin = _leg_dir(-swing * t.thigh_swing - t.shin_bend * left_back, cross * left_back, left_handed, true)
	_right_shin = _leg_dir(swing * t.thigh_swing - t.shin_bend * right_back, cross * right_back, left_handed, false)


## Poses the hips and legs over the clip's pose. Call during mixer_applied.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not _active or skeleton == null:
		return
	CarrierMotion.turn_bone(skeleton, HIPS_BONE,
			CarrierMotion.turn_basis(Vector3(0.0, _hip_yaw_deg, 0.0)).get_rotation_quaternion())
	CarrierMotion.aim_bone(skeleton, &"LeftUpperLeg", &"LeftLowerLeg", _left_thigh)
	CarrierMotion.aim_bone(skeleton, &"LeftLowerLeg", &"LeftFoot", _left_shin)
	CarrierMotion.aim_bone(skeleton, &"RightUpperLeg", &"RightLowerLeg", _right_thigh)
	CarrierMotion.aim_bone(skeleton, &"RightLowerLeg", &"RightFoot", _right_shin)


## A leg pointing down, swung `fore` forward (negative: back) and crossed `across`
## toward the other leg. Mirrored for a left-handed QB.
static func _leg_dir(fore: float, across: float, left_handed: bool, left_leg: bool) -> Vector3:
	var side := 1.0 if left_leg else -1.0
	var x := -side * across
	if left_handed:
		x = -x
	return Vector3(x, -1.0, fore).normalized()


func _clear() -> void:
	_active = false
	_phase = 0.0
	_hip_yaw_deg = 0.0
	_left_thigh = Vector3.ZERO
	_left_shin = Vector3.ZERO
	_right_thigh = Vector3.ZERO
	_right_shin = Vector3.ZERO
