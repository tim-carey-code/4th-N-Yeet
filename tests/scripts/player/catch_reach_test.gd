# Checks for the catch reach IK (issue #553): the when/where maths, the two-bone
# solve, that the hands really reach the ball, that the legs are untouched and
# that the switch turns it all off.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TUNING := preload("res://data/players/catch_reach_tuning.tres")
const LEG := &"RightUpperLeg"
const HAND := &"LeftHand"


func _visual() -> PlayerVisual:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	var v := body.get_node("Visual") as PlayerVisual
	v.set_physics_process(false)
	return v


func _skeleton(v: PlayerVisual) -> Skeleton3D:
	return v.find_child("Skeleton3D", true, false) as Skeleton3D


func _hand_world(v: PlayerVisual, bone: StringName) -> Vector3:
	var sk := _skeleton(v)
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(String(bone))).origin



func test_tuning_is_valid() -> void:
	assert_array(Array(TUNING.validate())).is_empty()


func test_should_reach_inside_the_window_and_radius_only() -> void:
	assert_bool(CatchReach.should_reach(0.2, 1.0, &"", TUNING)).is_true()
	assert_bool(CatchReach.should_reach(TUNING.reach_window_s + 0.1, 1.0, &"", TUNING)).is_false()
	assert_bool(CatchReach.should_reach(0.2, TUNING.trigger_radius_m + 1.0, &"", TUNING)).is_false()
	assert_bool(CatchReach.should_reach(0.0, 1.0, &"", TUNING)).is_false()


func test_other_layer_clips_own_the_arms() -> void:
	assert_bool(CatchReach.should_reach(0.2, 1.0, &"catch_hands", TUNING)).is_true()
	assert_bool(CatchReach.should_reach(0.2, 1.0, &"throw", TUNING)).is_false()


func test_clamp_target_stops_at_max_reach() -> void:
	var shoulder := Vector3(0.0, 1.4, 0.0)
	assert_vector(CatchReach.clamp_target(Vector3(0.2, 1.4, 0.0), shoulder, 0.75)).is_equal(Vector3(0.2, 1.4, 0.0))
	var far := CatchReach.clamp_target(Vector3(5.0, 1.4, 0.0), shoulder, 0.75)
	assert_float(far.distance_to(shoulder)).is_equal_approx(0.75, 0.0001)


func test_weight_blends_in_and_out_at_the_tuned_rates() -> void:
	var w := CatchReach.step_weight(0.0, true, TUNING.blend_in_s / 2.0, TUNING)
	assert_float(w).is_equal_approx(0.5, 0.001)
	assert_float(CatchReach.step_weight(w, true, 1.0, TUNING)).is_equal(1.0)
	assert_float(CatchReach.step_weight(1.0, false, TUNING.blend_out_s * 2.0, TUNING)).is_equal(0.0)


func test_solve_elbow_keeps_both_bone_lengths_and_the_pole_side() -> void:
	var s := Vector3(0, 1.4, 0)
	var t := Vector3(0.1, 1.5, 0.4)
	var elbow := CatchReach.solve_elbow(s, 0.3, 0.3, t, s + Vector3.DOWN)
	assert_float(elbow.distance_to(s)).is_equal_approx(0.3, 0.0001)
	assert_float(elbow.distance_to(t)).is_equal_approx(0.3, 0.0001)
	assert_float(elbow.y).is_less(1.4)


func test_hands_reach_the_ball_and_legs_stay() -> void:
	var plain := _visual()
	var reach := _visual()
	for v in [plain, reach]:
		v.apply(4.0, false, false)
		v.animation_tree.advance(0.016)
	# A ball an arm's length in front of the chest (the model faces +Z).
	var chest := _hand_world(reach, &"LeftUpperArm") + Vector3(0.0, 0.0, 0.3)
	var before := _hand_world(reach, HAND).distance_to(chest)
	for i in 30:
		reach.catch_reach.step(1.0 / 60.0, true, chest, reach.global_basis)
		reach.animation_tree.advance(0.016)
		plain.animation_tree.advance(0.016)
	var after := _hand_world(reach, HAND).distance_to(chest)
	assert_float(after).is_less(before)
	assert_float(after).is_less(0.12)
	assert_bool(reach.catch_reach.is_active()).is_true()
	var sk_r := _skeleton(reach)
	var sk_p := _skeleton(plain)
	var a := sk_r.get_bone_global_pose(sk_r.find_bone(String(LEG)))
	var b := sk_p.get_bone_global_pose(sk_p.find_bone(String(LEG)))
	assert_bool(a.origin.is_equal_approx(b.origin) and a.basis.is_equal_approx(b.basis)).is_true()


func test_the_reach_blends_out_and_goes_idle() -> void:
	var v := _visual()
	var ball: Vector3 = v.global_position + Vector3(0, 1.6, 0.5)
	for i in 30:
		v.catch_reach.step(1.0 / 60.0, true, ball, v.global_basis)
	for i in 60:
		v.catch_reach.step(1.0 / 60.0, false, ball, v.global_basis)
	assert_float(v.catch_reach.weight).is_equal(0.0)
	assert_bool(v.catch_reach.is_active()).is_false()


func test_switched_off_leaves_the_arms_alone() -> void:
	var off := TUNING.duplicate() as CatchReachTuning
	off.enabled = false
	var plain := _visual()
	var v := _visual()
	v.catch_reach_tuning = off
	v.catch_reach = CatchReach.new(off)
	for x in [plain, v]:
		x.apply(4.0, false, false)
		x.animation_tree.advance(0.016)
	v.catch_reach.step(0.5, true, v.global_position + Vector3(0, 1.4, 0.3), v.global_basis)
	for x in [plain, v]:
		x.animation_tree.advance(0.016)
	assert_bool(v.catch_reach.is_active()).is_false()
	assert_vector(_hand_world(v, HAND)).is_equal_approx(_hand_world(plain, HAND), Vector3.ONE * 0.0001)
