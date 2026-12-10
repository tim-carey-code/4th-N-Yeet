# One key pose for a ball carrier move (issue #391): how far the body, chest and
# head turn and where each limb points. CarrierMotion blends between these on top
# of the run clips; the values live in data/players/carrier_motion_tuning.tres.
#
# Written for one side and mirrored in code. The body faces +Z with its left on
# +X. The body, chest, head and legs are written for a move to the LEFT with the
# ball in the RIGHT hand. Arms are written per job (free or ball arm), with +X
# pointing outward from that arm's own side.
#
# A limb's length is its weight: a unit direction takes the limb over, half a unit
# mixes it evenly with the clip and zero leaves the clip alone.
class_name CarrierPose
extends Resource

## Index of each value in channels(). Turns are in degrees, SHIFT in meters and
## the rest are limb directions.
enum Channel { BODY, SHIFT, CHEST, HEAD, LEFT_ARM, LEFT_FOREARM, RIGHT_ARM, RIGHT_FOREARM,
		LEFT_THIGH, LEFT_SHIN, RIGHT_THIGH, RIGHT_SHIN }

## Degrees about X (forward), Y (to the left) and Z (toward the right shoulder).
@export var body_deg := Vector3.ZERO
@export var shift_m := Vector3.ZERO
@export var chest_deg := Vector3.ZERO
@export var head_deg := Vector3.ZERO

@export var free_arm := Vector3.ZERO
@export var free_forearm := Vector3.ZERO
@export var ball_arm := Vector3.ZERO
@export var ball_forearm := Vector3.ZERO

@export var left_thigh := Vector3.ZERO
@export var left_shin := Vector3.ZERO
@export var right_thigh := Vector3.ZERO
@export var right_shin := Vector3.ZERO


## No pose at all: every value zero, which leaves the clips alone.
static func neutral() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(Channel.size())
	return out


## The pose as a flat list by Channel, mirrored for a move to the right and with
## the arms swapped for a left-handed ball carrier.
func channels(to_right: bool, ball_in_left: bool) -> PackedVector3Array:
	var out := neutral()
	out[Channel.BODY] = _flip_turn(body_deg) if to_right else body_deg
	out[Channel.SHIFT] = _flip(shift_m) if to_right else shift_m
	out[Channel.CHEST] = _flip_turn(chest_deg) if to_right else chest_deg
	out[Channel.HEAD] = _flip_turn(head_deg) if to_right else head_deg
	out[Channel.LEFT_ARM] = ball_arm if ball_in_left else free_arm
	out[Channel.LEFT_FOREARM] = ball_forearm if ball_in_left else free_forearm
	out[Channel.RIGHT_ARM] = _flip(free_arm if ball_in_left else ball_arm)
	out[Channel.RIGHT_FOREARM] = _flip(free_forearm if ball_in_left else ball_forearm)
	out[Channel.LEFT_THIGH] = _flip(right_thigh) if to_right else left_thigh
	out[Channel.LEFT_SHIN] = _flip(right_shin) if to_right else left_shin
	out[Channel.RIGHT_THIGH] = _flip(left_thigh) if to_right else right_thigh
	out[Channel.RIGHT_SHIN] = _flip(left_shin) if to_right else right_shin
	return out


static func blend(from: PackedVector3Array, to: PackedVector3Array, share: float) -> PackedVector3Array:
	var out := neutral()
	for i in out.size():
		out[i] = from[i].lerp(to[i], share)
	return out


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for limb: String in ["free_arm", "free_forearm", "ball_arm", "ball_forearm",
			"left_thigh", "left_shin", "right_thigh", "right_shin"]:
		if (get(limb) as Vector3).length() > 1.05:
			errors.append("%s is a direction with a weight: keep its length at 1 or less" % limb)
	return errors


static func _flip(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


static func _flip_turn(deg: Vector3) -> Vector3:
	return Vector3(deg.x, -deg.y, -deg.z)
