# QB dropback footwork and pocket stance (issue #439).
extends GdUnitTestSuite

var _tuning := QBDropTuning.new()


func test_it_is_idle_until_the_drop_starts_and_clears_when_it_ends() -> void:
	var m := DropbackMotion.new()
	m.step(0.05, false, 5, false, _tuning)
	assert_bool(m.is_active()).is_false()
	m.step(0.05, true, 5, false, _tuning)
	assert_bool(m.is_active()).is_true()
	assert_float(m.steps_taken()).is_greater(0.0)
	m.step(0.05, false, 5, false, _tuning)
	assert_bool(m.is_active()).is_false()
	assert_float(m.steps_taken()).is_equal(0.0)


func test_the_footfalls_run_at_the_tuned_cadence() -> void:
	var m := DropbackMotion.new()
	# Steps come at the capped cadence: a second of drop is `cadence` steps.
	for i in 10:
		m.step(0.1, true, 7, false, _tuning)
	assert_float(m.steps_taken()).is_equal_approx(_tuning.cadence(7), 0.001)
	assert_float(_tuning.cadence(7)).is_equal(_tuning.max_cadence)


func test_a_quick_drop_keeps_the_hips_square_and_a_deep_one_opens_them() -> void:
	var quick := DropbackMotion.new()
	quick.step(0.1, true, 3, false, _tuning)
	assert_float(quick._hip_yaw_deg).is_equal(0.0)
	var deep := DropbackMotion.new()
	deep.step(0.1, true, 7, false, _tuning)
	assert_float(absf(deep._hip_yaw_deg)).is_equal_approx(_tuning.hip_open_deg, 0.001)


func test_a_left_hander_is_the_mirror_of_a_right_hander() -> void:
	var right := DropbackMotion.new()
	var left := DropbackMotion.new()
	right.step(0.07, true, 5, false, _tuning)
	left.step(0.07, true, 5, true, _tuning)
	assert_float(left._hip_yaw_deg).is_equal_approx(-right._hip_yaw_deg, 0.001)
	assert_float(left._left_thigh.x).is_equal_approx(-right._left_thigh.x, 0.001)


func test_the_legs_swing_opposite_each_other() -> void:
	var m := DropbackMotion.new()
	m.step(0.05, true, 3, false, _tuning)
	assert_float(m._left_thigh.z * m._right_thigh.z).is_less(0.0)


func test_the_stance_faces_the_throwing_arm_sideline() -> void:
	# A right-hander turns his chest toward his right (negative yaw facing +Z), a
	# left-hander the other way, and none at all before he is set.
	assert_float(PlayerVisual.stance_yaw(0.0, false, _tuning)).is_equal(0.0)
	assert_float(PlayerVisual.stance_yaw(1.0, false, _tuning)).is_equal_approx(-deg_to_rad(_tuning.stance_yaw_deg), 0.0001)
	assert_float(PlayerVisual.stance_yaw(1.0, true, _tuning)).is_equal_approx(deg_to_rad(_tuning.stance_yaw_deg), 0.0001)
	assert_float(PlayerVisual.stance_yaw(0.5, true, _tuning)).is_equal_approx(deg_to_rad(_tuning.stance_yaw_deg) * 0.5, 0.0001)


func test_a_throw_from_the_stance_starts_at_its_yaw_not_square() -> void:
	var t := PlayerVisual.DEFAULT_TUNING
	var yaw := PlayerVisual.stance_yaw(1.0, false, _tuning)
	var from_square := PlayerVisual.throw_pose(0.0, INF, false, t)
	assert_bool(from_square.is_equal_approx(Transform3D.IDENTITY)).is_true()
	var from_stance := PlayerVisual.throw_pose(0.0, INF, false, t, 0.0, PlayerVisual.Trick.NONE, yaw)
	assert_bool(from_stance.is_equal_approx(Transform3D.IDENTITY)).is_false()
	# The body's net yaw at the first frame of the windup is the stance's.
	assert_float(atan2(from_stance.basis.z.x, from_stance.basis.z.z)).is_equal_approx(yaw, 0.01)
