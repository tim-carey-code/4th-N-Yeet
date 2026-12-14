# Checks for the torso twist layer (issue #714): the yaw, look-toward and blend
# maths, that the chest really turns by its share while the hips and legs keep the
# clip, that it is idle until a caller sets a weight, that the switch turns it off,
# and that a left-handed player twists the same way.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TUNING := preload("res://data/players/torso_twist_tuning.tres")
const DT := 1.0 / 60.0


func _visual(data: PlayerData = null) -> PlayerVisual:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	if data != null:
		body.player_data = data
	add_child(body)
	var v := body.get_node("Visual") as PlayerVisual
	v.set_physics_process(false)
	return v


func _skeleton(v: PlayerVisual) -> Skeleton3D:
	return v.find_child("Skeleton3D", true, false) as Skeleton3D


func _global(v: PlayerVisual, bone: StringName) -> Transform3D:
	var sk := _skeleton(v)
	return sk.get_bone_global_pose(sk.find_bone(String(bone)))


## How far `bone` is turned about the body's up axis in `twisted` compared with the
## same frame in `plain`, radians (+ toward the body's left).
func _yaw_delta(plain: PlayerVisual, twisted: PlayerVisual, bone: StringName) -> float:
	var a := _global(plain, bone).basis.orthonormalized()
	var b := _global(twisted, bone).basis.orthonormalized()
	var turn := (b * a.inverse()).get_rotation_quaternion()
	var fwd := turn * Vector3.BACK  # the model faces +Z
	return atan2(fwd.x, fwd.z)


func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)


## Plays the same jog frame on both visuals.
func _jog(visuals: Array) -> void:
	for v: PlayerVisual in visuals:
		v.apply(PlayerVisual.DEFAULT_TUNING.jog_speed_mps, false, false)
		v.animation_tree.advance(0.2)


func _share_to(bone: StringName) -> float:
	var total := 0.0
	for i in TUNING.bones.size():
		total += TUNING.shares[i]
		if TUNING.bones[i] == bone:
			break
	return total


func test_tuning_is_valid() -> void:
	assert_array(Array(TUNING.validate())).is_empty()


func test_validate_catches_bad_shares() -> void:
	var t := TUNING.duplicate() as TorsoTwistTuning
	t.shares = PackedFloat32Array([0.5, 0.5, 0.5, 0.5])
	assert_array(Array(t.validate())).is_not_empty()
	t.shares = PackedFloat32Array([0.5])
	assert_array(Array(t.validate())).is_not_empty()


func test_target_yaw_is_held_within_the_limit() -> void:
	var twist := TorsoTwist.new(TUNING)
	twist.set_target_yaw(deg_to_rad(80.0))
	assert_float(twist.target_yaw()).is_equal_approx(TUNING.max_yaw(), 0.0001)
	twist.set_target_yaw(deg_to_rad(-80.0))
	assert_float(twist.target_yaw()).is_equal_approx(-TUNING.max_yaw(), 0.0001)
	twist.set_target_yaw(deg_to_rad(10.0))
	assert_float(twist.target_yaw()).is_equal_approx(deg_to_rad(10.0), 0.0001)


func test_yaw_toward_reads_the_direction_in_the_body_axes() -> void:
	# Facing +Z, +X is the body's left: 20 degrees toward +X is +20.
	var dir := Vector3(sin(deg_to_rad(20.0)), 0.0, cos(deg_to_rad(20.0)))
	assert_float(TorsoTwist.yaw_toward(dir, Basis.IDENTITY, 0.0, TUNING)).is_equal_approx(deg_to_rad(20.0), 0.0001)
	# The same world direction for a body already turned 30 degrees left is -10.
	var turned := Basis(Vector3.UP, deg_to_rad(30.0))
	assert_float(TorsoTwist.yaw_toward(dir, turned, 0.0, TUNING)).is_equal_approx(deg_to_rad(-10.0), 0.0001)
	# Straight to his right is past the limit: held at it.
	assert_float(TorsoTwist.yaw_toward(Vector3.LEFT, Basis.IDENTITY, 0.0, TUNING)).is_equal_approx(-TUNING.max_yaw(), 0.0001)


func test_a_target_behind_keeps_the_side_it_is_on() -> void:
	# Just behind and slightly to the left reads +170 degrees, but a twist already
	# on the right stays on the right instead of swinging across.
	var behind := Vector3(sin(deg_to_rad(170.0)), 0.0, cos(deg_to_rad(170.0)))
	assert_float(TorsoTwist.yaw_toward(behind, Basis.IDENTITY, -0.3, TUNING)).is_equal_approx(-TUNING.max_yaw(), 0.0001)
	assert_float(TorsoTwist.yaw_toward(behind, Basis.IDENTITY, 0.3, TUNING)).is_equal_approx(TUNING.max_yaw(), 0.0001)


func test_yaw_eases_toward_the_target_no_faster_than_the_turn_rate() -> void:
	var target := TUNING.max_yaw()
	var y := TorsoTwist.step_yaw(0.0, target, DT, TUNING)
	assert_float(y).is_greater(0.0)
	assert_float(y).is_less_equal(deg_to_rad(TUNING.max_turn_rate_deg_s) * DT + 0.00001)
	for i in 120:
		y = TorsoTwist.step_yaw(y, target, DT, TUNING)
	assert_float(y).is_equal_approx(target, 0.001)


func test_weight_blends_in_and_out_at_the_tuned_rates() -> void:
	var w := TorsoTwist.step_weight(0.0, 1.0, TUNING.blend_in_s / 2.0, TUNING)
	assert_float(w).is_equal_approx(0.5, 0.001)
	w = TorsoTwist.step_weight(1.0, 0.0, TUNING.blend_out_s / 2.0, TUNING)
	assert_float(w).is_equal_approx(0.5, 0.001)
	assert_float(TorsoTwist.step_weight(w, 0.0, 1.0, TUNING)).is_equal(0.0)


func test_release_fades_out_and_resets_the_yaw() -> void:
	var twist := TorsoTwist.new(TUNING)
	twist.set_target_yaw(0.4)
	twist.set_weight(1.0)
	for i in 60:
		twist.step(DT, Basis.IDENTITY)
	assert_float(twist.weight).is_equal(1.0)
	assert_bool(twist.is_active()).is_true()
	twist.release()
	for i in 60:
		twist.step(DT, Basis.IDENTITY)
	assert_float(twist.weight).is_equal(0.0)
	assert_float(twist.yaw).is_equal(0.0)
	assert_bool(twist.is_active()).is_false()


func test_suppressed_blends_out_and_comes_back() -> void:
	var twist := TorsoTwist.new(TUNING)
	twist.set_target_yaw(0.4)
	twist.set_weight(1.0)
	for i in 30:
		twist.step(DT, Basis.IDENTITY)
	for i in 30:
		twist.step(DT, Basis.IDENTITY, true)
	assert_float(twist.weight).is_equal(0.0)
	assert_float(twist.target_weight()).is_equal(1.0)
	for i in 30:
		twist.step(DT, Basis.IDENTITY)
	assert_float(twist.weight).is_equal(1.0)


func test_look_toward_follows_the_body_as_it_turns() -> void:
	var twist := TorsoTwist.new(TUNING)
	twist.look_toward(Vector3.BACK)  # +Z: straight ahead of an unturned body.
	twist.set_weight(1.0)
	var body := Basis(Vector3.UP, deg_to_rad(-25.0))  # the legs veer 25 degrees right.
	for i in 90:
		twist.step(DT, body)
	assert_float(twist.yaw).is_equal_approx(deg_to_rad(25.0), 0.001)


func test_idle_until_a_caller_sets_a_weight() -> void:
	var plain := _visual()
	var v := _visual()
	v.torso_twist.set_target_yaw(0.5)  # a target alone does nothing.
	for i in 20:
		v.torso_twist.step(DT, Basis.IDENTITY)
	_jog([plain, v])
	assert_bool(_global(plain, &"UpperChest").is_equal_approx(_global(v, &"UpperChest"))).is_true()


func test_the_chest_turns_by_its_share_and_the_legs_keep_the_clip() -> void:
	var plain := _visual()
	var v := _visual()
	var yaw := deg_to_rad(30.0)
	v.torso_twist.yaw = yaw
	v.torso_twist.weight = 1.0
	_jog([plain, v])
	assert_float(_wrap(_yaw_delta(plain, v, &"UpperChest"))).is_equal_approx(yaw * _share_to(&"UpperChest"), 0.01)
	assert_float(_wrap(_yaw_delta(plain, v, &"Head"))).is_equal_approx(yaw * _share_to(&"Neck"), 0.01)
	# Spread over the chain: the lowest spine bone turns by less than the chest.
	assert_float(absf(_wrap(_yaw_delta(plain, v, &"Spine")))).is_less(absf(_wrap(_yaw_delta(plain, v, &"UpperChest"))))
	for bone: StringName in [&"Hips", &"RightUpperLeg", &"LeftFoot"]:
		assert_bool(_global(plain, bone).is_equal_approx(_global(v, bone))) \
				.override_failure_message(String(bone)).is_true()


func test_the_carried_hand_moves_with_the_chest() -> void:
	var plain := _visual()
	var v := _visual()
	v.torso_twist.yaw = deg_to_rad(30.0)
	v.torso_twist.weight = 1.0
	_jog([plain, v])
	# The hand pose the ball reads (Ball._update_held_mesh) is the twisted one.
	assert_float(_global(plain, &"RightHand").origin.distance_to(_global(v, &"RightHand").origin)).is_greater(0.05)


func test_half_weight_turns_half_as_far() -> void:
	var plain := _visual()
	var v := _visual()
	v.torso_twist.yaw = deg_to_rad(30.0)
	v.torso_twist.weight = 0.5
	_jog([plain, v])
	assert_float(_wrap(_yaw_delta(plain, v, &"UpperChest"))).is_equal_approx(
			deg_to_rad(15.0) * _share_to(&"UpperChest"), 0.01)


func test_the_switch_turns_it_off() -> void:
	var plain := _visual()
	var v := _visual()
	var t := TUNING.duplicate() as TorsoTwistTuning
	t.enabled = false
	v.torso_twist.tuning = t
	v.torso_twist.yaw = deg_to_rad(30.0)
	v.torso_twist.weight = 1.0
	_jog([plain, v])
	assert_bool(_global(plain, &"UpperChest").is_equal_approx(_global(v, &"UpperChest"))).is_true()


func test_a_left_handed_player_twists_the_same_way() -> void:
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT
	var plain := _visual(data)
	var v := _visual(data)
	assert_bool(v.is_left_handed_carrier()).is_true()
	var yaw := deg_to_rad(-25.0)
	v.torso_twist.yaw = yaw
	v.torso_twist.weight = 1.0
	_jog([plain, v])
	assert_float(_wrap(_yaw_delta(plain, v, &"UpperChest"))).is_equal_approx(yaw * _share_to(&"UpperChest"), 0.01)
