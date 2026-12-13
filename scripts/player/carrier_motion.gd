# Animates the ball carrier moves (issue #391): juke (side-step, side hop and the
# style head fake), spin tuck, hurdle (and the style backwards hurdle) and stiff
# arm (and the style grab and toss), and the held finish after a wall catch. The model has no clips for these, so this
# poses the bones in code on top of the run clips. Looks only: the moves
# themselves are CarrierMoves.
#
# PlayerVisual owns one, steps it each physics frame, and puts body_transform()
# in the model's transform. The bones are posed right after the AnimationTree
# writes its own pose (mixer_applied), which is fresh every frame, so nothing
# builds up, and the carried ball reads the posed hand.
#
# Each motion is a row of key poses (CarrierPose). Going to a new pose always
# fades from whatever is on screen, so a move can cut into another one.
class_name CarrierMotion
extends RefCounted

enum Motion { NONE, JUKE_STEP, JUKE_HOP, HEAD_FAKE, SPIN, HURDLE, STYLE_HURDLE, STIFF_ARM, STYLE_STIFF_ARM,
		WALL_CATCH_FINISH }

const Channel := CarrierPose.Channel
const DEFAULT_TUNING := preload("res://data/players/carrier_motion_tuning.tres")
## Each limb channel with its bone and the bone at that bone's far end.
const LIMBS := [
	[Channel.LEFT_ARM, &"LeftUpperArm", &"LeftLowerArm"],
	[Channel.LEFT_FOREARM, &"LeftLowerArm", &"LeftHand"],
	[Channel.RIGHT_ARM, &"RightUpperArm", &"RightLowerArm"],
	[Channel.RIGHT_FOREARM, &"RightLowerArm", &"RightHand"],
	[Channel.LEFT_THIGH, &"LeftUpperLeg", &"LeftLowerLeg"],
	[Channel.LEFT_SHIN, &"LeftLowerLeg", &"LeftFoot"],
	[Channel.RIGHT_THIGH, &"RightUpperLeg", &"RightLowerLeg"],
	[Channel.RIGHT_SHIN, &"RightLowerLeg", &"RightFoot"],
]
const CHEST_BONE := &"Spine"
const HEAD_BONE := &"Neck"

var tuning: CarrierMotionTuning = DEFAULT_TUNING
## The motion playing now; NONE while the last pose is still easing out.
var motion := Motion.NONE
## The pose on screen, by CarrierPose.Channel.
var current := CarrierPose.neutral()

var _body: PlayerController
var _tackle: Tackle
var _age_s := 0.0
var _duration_s := 0.0
var _to_right := false
## The key pose being held or eased into, and the pose it is easing from.
var _key: CarrierPose = null
var _from := CarrierPose.neutral()
var _blend_age_s := INF
var _blend_s := 1.0
## Flat world direction to the tackler the stiff arm beat; zero when none yet.
var _reach := Vector3.ZERO


func _init(body: PlayerController) -> void:
	_body = body
	for e in tuning.validate():
		push_error("CarrierMotion: invalid tuning: %s" % e)
	body.juked.connect(_on_juked)
	body.spun.connect(_on_spun)
	body.hurdled.connect(_on_hurdled)
	body.stiff_armed.connect(_on_stiff_armed)
	body.wall_catch_landed.connect(_on_wall_catch_landed)
	# wall_catch_started carries the wall's normal, which stop() does not take.
	body.wall_catch_started.connect(func(_normal: Vector3) -> void: stop())
	for other: Signal in [body.dove, body.trucked, body.wall_jumped]:
		other.connect(stop)


## Starts a motion that lasts duration_s.
func play(next: Motion, duration_s: float, to_right := false) -> void:
	motion = next
	_duration_s = duration_s
	_to_right = to_right
	_age_s = 0.0
	_reach = Vector3.ZERO
	_key = _key_pose()
	_fade(tuning.blend_in_s)


## Eases out of whatever is playing.
func stop() -> void:
	motion = Motion.NONE


func is_active() -> bool:
	return motion != Motion.NONE or _blend_age_s < _blend_s


func step(delta: float) -> void:
	_watch_tackle()
	if motion != Motion.NONE:
		_age_s += delta
		if _age_s >= _duration_s:
			stop()
	_blend_age_s += delta
	var key := _key_pose()
	if key != _key:
		_key = key
		_fade(tuning.blend_in_s if key != null else tuning.blend_out_s)
	if not is_active():
		current = CarrierPose.neutral()
		return
	current = CarrierPose.blend(_from, _target(), smoothstep(0.0, 1.0, _blend_age_s / _blend_s))


## The whole-body part of the pose, about the hips.
func body_transform(pivot_height_m: float) -> Transform3D:
	var basis := turn_basis(current[Channel.BODY])
	var pivot := Vector3(0.0, pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + current[Channel.SHIFT])


## Poses the bones over the clip's pose. Call once per animation update.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not is_active():
		return
	turn_bone(skeleton, CHEST_BONE, turn_basis(current[Channel.CHEST]).get_rotation_quaternion())
	turn_bone(skeleton, HEAD_BONE, turn_basis(current[Channel.HEAD]).get_rotation_quaternion())
	for limb: Array in LIMBS:
		aim_bone(skeleton, limb[1], limb[2], current[limb[0]])


## Turn of the style hurdle about the vertical, in degrees: backwards over the
## defender, then the rest of the way around by the landing.
static func style_hurdle_yaw_deg(share: float, t: CarrierMotionTuning) -> float:
	return 180.0 * (smoothstep(0.0, t.style_hurdle_back_share, share) \
			+ smoothstep(t.style_hurdle_return_share, 1.0, share))


func _fade(seconds: float) -> void:
	_from = current
	# A full turn is no turn: ease out from 0 instead of spinning back.
	var deg := _from[Channel.BODY]
	_from[Channel.BODY] = Vector3(deg.x, wrapf(deg.y, -180.0, 180.0), deg.z)
	_blend_age_s = 0.0
	_blend_s = seconds


func _share() -> float:
	return clampf(_age_s / _duration_s, 0.0, 1.0) if _duration_s > 0.0 else 1.0


func _key_pose() -> CarrierPose:
	match motion:
		Motion.JUKE_STEP: return tuning.juke_step
		Motion.JUKE_HOP: return tuning.juke_hop
		Motion.HEAD_FAKE:
			return tuning.head_fake if _share() < tuning.head_fake_share else tuning.head_fake_cut
		Motion.SPIN: return tuning.spin_tuck
		Motion.HURDLE: return tuning.hurdle
		Motion.STYLE_HURDLE: return tuning.style_hurdle
		Motion.STIFF_ARM: return tuning.stiff_arm
		Motion.WALL_CATCH_FINISH: return tuning.wall_catch_finish
		Motion.STYLE_STIFF_ARM:
			if _share() < tuning.grab_share:
				return tuning.stiff_arm
			return tuning.grab if _share() < tuning.toss_share else tuning.toss
	return null


## The key pose as it should look now, with the moving parts added.
func _target() -> PackedVector3Array:
	if _key == null:
		return CarrierPose.neutral()
	var out := _key.channels(_to_right, _ball_in_left())
	var arc := 4.0 * _share() * (1.0 - _share())
	match motion:
		Motion.JUKE_HOP:
			out[Channel.SHIFT] += Vector3.UP * tuning.juke_hop_lift_m * arc
		Motion.HURDLE:
			out[Channel.SHIFT] += Vector3.UP * tuning.hurdle_lift_m * arc
		Motion.STYLE_HURDLE:
			out[Channel.SHIFT] += Vector3.UP * tuning.style_hurdle_lift_m * arc
			out[Channel.BODY] += Vector3.UP * style_hurdle_yaw_deg(_share(), tuning)
	if _key == tuning.stiff_arm and _reach != Vector3.ZERO:
		var local := _body.global_basis.inverse() * _reach
		var aim := Vector3(local.x, tuning.reach_up, maxf(local.z, tuning.reach_min_forward)).normalized()
		out[Channel.RIGHT_ARM if _ball_in_left() else Channel.LEFT_ARM] = aim
		out[Channel.RIGHT_FOREARM if _ball_in_left() else Channel.LEFT_FOREARM] = aim
	return out


func _ball_in_left() -> bool:
	return _body.player_data != null and _body.player_data.dominant_hand == PlayerData.Hand.LEFT


func _on_juked(side: int) -> void:
	match _body.carrier_moves.juke_variant:
		CarrierMoves.JukeVariant.HEAD_FAKE:
			play(Motion.HEAD_FAKE, tuning.head_fake_s, side > 0)
		CarrierMoves.JukeVariant.SIDE_HOP:
			play(Motion.JUKE_HOP, tuning.juke_hop_s, side > 0)
		_:
			play(Motion.JUKE_STEP, tuning.juke_step_s, side > 0)


func _on_spun() -> void:
	play(Motion.SPIN, _body.carrier_moves.tuning.spin_duration_s, _ball_in_left())


func _on_hurdled() -> void:
	# The hurdle is a standing jump, and so is the wall catch's leap: same airtime.
	play(Motion.STYLE_HURDLE if _body.carrier_moves.is_style_move else Motion.HURDLE,
			_body.wall_moves.wall_catch_airtime(), _ball_in_left())


## Lands after a wall catch: arms thrown out, feet planted, held for a moment.
func _on_wall_catch_landed() -> void:
	play(Motion.WALL_CATCH_FINISH, tuning.wall_catch_finish_s, false)


func _on_stiff_armed() -> void:
	if _body.carrier_moves.is_style_move:
		play(Motion.STYLE_STIFF_ARM, tuning.style_stiff_arm_s, _ball_in_left())
	else:
		play(Motion.STIFF_ARM, tuning.stiff_arm_s, _ball_in_left())


## Follows the match's tackle node (set on the body after this is made).
func _watch_tackle() -> void:
	if _body.tackle == _tackle:
		return
	if is_instance_valid(_tackle):
		_tackle.move_beat_tackle.disconnect(_on_move_beat_tackle)
		_tackle.carrier_down.disconnect(_on_carrier_down)
	_tackle = _body.tackle if is_instance_valid(_body.tackle) else null
	if _tackle != null:
		_tackle.move_beat_tackle.connect(_on_move_beat_tackle)
		_tackle.carrier_down.connect(_on_carrier_down)


## The arm found a tackler: hold it on them, or go straight to the grab.
func _on_move_beat_tackle(carrier: Node3D, tackler: Node3D, _move: int) -> void:
	if carrier != _body or not is_instance_valid(tackler):
		return
	var to := tackler.global_position - _body.global_position
	to.y = 0.0
	match motion:
		Motion.STIFF_ARM:
			_reach = to.normalized()
			_age_s = minf(_age_s, _duration_s - tuning.stiff_arm_contact_s)
			_fade(tuning.blend_in_s)
		Motion.STYLE_STIFF_ARM:
			_reach = to.normalized()
			_age_s = _duration_s * tuning.grab_share


func _on_carrier_down(carrier: Node3D, _outcome: int) -> void:
	if carrier == _body:
		stop()


static func turn_basis(deg: Vector3) -> Basis:
	return Basis.from_euler(deg * (PI / 180.0))


## Turns a bone, and all that hangs on it, about the body's own axes.
static func turn_bone(skeleton: Skeleton3D, bone_name: StringName, turn: Quaternion) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var above := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() \
			if parent >= 0 else Quaternion.IDENTITY
	skeleton.set_bone_pose_rotation(bone,
			(above.inverse() * turn * above * skeleton.get_bone_pose_rotation(bone)).normalized())


## Points a bone at a direction in the body's axes; the direction's length is how
## much of the way it goes.
static func aim_bone(skeleton: Skeleton3D, bone_name: StringName, end_name: StringName, toward: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	var end := skeleton.find_bone(end_name)
	if bone < 0 or end < 0 or toward.length_squared() < 0.0001:
		return
	var now := skeleton.get_bone_global_pose(end).origin - skeleton.get_bone_global_pose(bone).origin
	if now.length_squared() < 0.000001:
		return
	var full := Quaternion(now.normalized(), toward.normalized())
	turn_bone(skeleton, bone_name, Quaternion.IDENTITY.slerp(full, minf(toward.length(), 1.0)))
