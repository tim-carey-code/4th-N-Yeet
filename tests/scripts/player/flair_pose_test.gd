# Flair poses and tuning (issue #394): style runs, taunts and touchdown celebrations.
extends GdUnitTestSuite

const TUNING := preload("res://data/players/flair_tuning.tres")
const PIVOT := 0.9
const HIPS := Vector3(0.0, 0.9, 0.0)
## Off the spin axis, so a turn on the spot moves it.
const HEAD := Vector3(0.3, 1.7, 0.2)


func _moved(pose: Transform3D) -> float:
	return (pose * HEAD).distance_to(HEAD)


func test_shipped_tuning_is_valid_and_catches_mistakes() -> void:
	assert_array(TUNING.validate()).is_empty()
	var bad := TUNING.duplicate() as FlairTuning
	bad.celebration_s = 0.0
	bad.taunt_order = [99] as Array[int]
	bad.dance_bob_m = -1.0
	assert_int(bad.validate().size()).is_equal(3)


func test_every_style_run_is_at_rest_with_no_blend_and_moves_with_it() -> void:
	for kind in FlairPose.StyleRun.values():
		assert_float(_moved(FlairPose.style_run_pose(kind, 1.5, 0.0, TUNING, PIVOT))).is_equal(0.0)
		assert_float(_moved(FlairPose.style_run_pose(kind, PI, 1.0, TUNING, PIVOT))).is_greater(0.05)


func test_style_runs_are_distinct() -> void:
	var seen := {}
	for kind in FlairPose.StyleRun.values():
		seen[(FlairPose.style_run_pose(kind, PI, 1.0, TUNING, PIVOT) * HEAD).snappedf(0.01)] = true
	assert_int(seen.size()).is_equal(FlairPose.StyleRun.size())


func test_backwards_turns_the_body_around() -> void:
	var pose := FlairPose.style_run_pose(FlairPose.StyleRun.BACKWARDS, 0.0, 1.0, TUNING, PIVOT)
	assert_float((pose.basis * Vector3.FORWARD).dot(Vector3.FORWARD)).is_less(-0.9)


func test_taunts_start_and_end_at_rest_and_move_between() -> void:
	for kind in FlairPose.Taunt.values():
		assert_float(_moved(FlairPose.taunt_pose(kind, 0.0, TUNING, PIVOT))).is_equal(0.0)
		assert_float(_moved(FlairPose.taunt_pose(kind, 1.0, TUNING, PIVOT))).is_equal(0.0)
		var peak := 0.0
		for i in range(1, 20):
			peak = maxf(peak, _moved(FlairPose.taunt_pose(kind, i / 20.0, TUNING, PIVOT)))
		assert_float(peak).is_greater(0.02)


func test_celebrations_start_and_end_at_rest_and_move_between() -> void:
	for kind in FlairPose.Celebration.values():
		assert_float(_moved(FlairPose.celebration_pose(kind, 0.0, TUNING, PIVOT))).is_equal(0.0)
		assert_float(_moved(FlairPose.celebration_pose(kind, 1.0, TUNING, PIVOT))).is_equal(0.0)
		var peak := 0.0
		for i in range(1, 20):
			peak = maxf(peak, _moved(FlairPose.celebration_pose(kind, i / 20.0, TUNING, PIVOT)))
		assert_float(peak).is_greater(0.1)


func test_backflip_goes_over_and_leaves_the_ground() -> void:
	var top := 0.0
	for i in range(1, 20):
		var pose := FlairPose.celebration_pose(FlairPose.Celebration.BACKFLIP, i / 20.0, TUNING, PIVOT)
		top = maxf(top, (pose * HIPS).y - HIPS.y)
	assert_float(top).is_greater(0.3)
	# Mid-flip the head is below the hips.
	var mid := FlairPose.celebration_pose(FlairPose.Celebration.BACKFLIP, 0.35, TUNING, PIVOT)
	assert_float((mid * HEAD).y).is_less((mid * HIPS).y + 0.5)
