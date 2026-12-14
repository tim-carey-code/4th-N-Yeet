# The QB's 3 / 5 / 7-step dropback (issue #439): depths and pace from QBDropTuning,
# a human QB's auto drop, and the pocket-set state.
extends GdUnitTestSuite

const STEP := 1.0 / 30.0
const PLAY_DIR := "res://data/plays/offense/"


func _tuning() -> OffenseAITuning:
	var t := (load("res://data/difficulty/offense_ai_default.tres") as OffenseAITuning).duplicate() as OffenseAITuning
	t.qb_read_accuracy = 1.0
	return t


func _ctx() -> OffenseContext:
	var ctx := OffenseContext.new()
	ctx.los_yd = 20.0
	ctx.attack_dir = 1
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = 42
	ctx.pass_tuning = load("res://data/rules/pass_tuning.tres")
	ctx.ball_tuning = load("res://data/rules/ball_tuning.tres")
	return ctx


func _qb(steps: int, human := false) -> QBAI:
	var d := QBDropTuning.new()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = 9.0
	qb.drop_steps = steps
	qb.drop_speed_yd_s = d.drop_speed_yd_s
	qb.drop_waypoints_yd = PackedVector2Array([Vector2(0.0, 15.0 - d.depth_yd(steps))])
	qb.read_order = [&"WR1"]
	qb.human = human
	return qb


func _run(qb: QBAI, seconds: float) -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	for i in roundi(seconds / STEP):
		qb.step_qb(STEP, ctx, t)


func test_the_tuning_validates_and_deeper_steps_go_further_at_a_similar_pace() -> void:
	var d := QBDropTuning.new()
	assert_array(Array(d.validate())).is_empty()
	assert_float(d.depth_yd(3)).is_less(d.depth_yd(5))
	assert_float(d.depth_yd(5)).is_less(d.depth_yd(7))
	assert_float(d.depth_yd(4)).is_equal(0.0)
	# A deeper drop takes longer, and the legs never shuffle faster than the cap.
	assert_float(d.drop_seconds(3)).is_less(d.drop_seconds(7))
	for steps in [3, 5, 7]:
		assert_float(d.cadence(steps)).is_between(1.0, d.max_cadence)
	d.max_cadence = 100.0
	assert_float(d.cadence(5) * d.drop_seconds(5)).is_equal_approx(5.0, 0.001)
	var bad := QBDropTuning.new()
	bad.depth_5_yd = 1.0
	bad.drop_speed_yd_s = 0.0
	assert_int(bad.validate().size()).is_equal(2)


func test_each_drop_ends_at_its_depth_in_its_time() -> void:
	var d := QBDropTuning.new()
	for steps in [3, 5, 7]:
		var qb := _qb(steps)
		_run(qb, d.drop_seconds(steps) + 0.1)
		assert_bool(qb.drop_complete).override_failure_message("%d-step drop unfinished" % steps).is_true()
		assert_float(qb.position_yd.y).is_equal_approx(15.0 - d.depth_yd(steps), 0.35)
		assert_float(qb.drop_progress()).is_equal(1.0)


func test_a_play_without_a_step_count_keeps_its_authored_path_and_is_never_set() -> void:
	var qb := _qb(0)
	assert_float(qb.drop_progress()).is_equal(1.0)
	assert_bool(qb.is_set()).is_false()
	assert_bool(qb.is_dropping()).is_false()


func test_he_is_set_once_the_drop_lands() -> void:
	var qb := _qb(5)
	assert_bool(qb.is_set()).is_false()
	_run(qb, 0.1)
	assert_bool(qb.is_dropping()).is_true()
	assert_bool(qb.is_set()).is_false()
	_run(qb, 1.0)
	assert_bool(qb.is_set()).is_true()
	assert_bool(qb.is_dropping()).is_false()


func test_a_human_qb_runs_the_drop_without_deciding_anything() -> void:
	var d := QBDropTuning.new()
	var qb := _qb(7, true)
	_run(qb, 0.2)
	assert_bool(qb.is_dropping()).is_true()
	assert_float(qb.position_yd.y).is_less(15.0)
	_run(qb, d.drop_seconds(7))
	assert_bool(qb.drop_complete).is_true()
	assert_int(qb.last_decision).is_equal(QBAI.Decision.NONE)
	assert_vector(qb.velocity_yd).is_equal(Vector2.ZERO)


func test_cancelling_ends_a_human_drop_at_once_and_he_is_not_set() -> void:
	var qb := _qb(7, true)
	_run(qb, 0.2)
	var at := qb.position_yd
	qb.cancel_drop()
	assert_bool(qb.is_dropping()).is_false()
	assert_bool(qb.is_set()).is_false()
	_run(qb, 0.3)
	assert_vector(qb.position_yd).is_equal(at)


func test_every_shipped_offense_play_has_a_valid_step_count() -> void:
	var dir := DirAccess.open(PLAY_DIR)
	var seen := 0
	for file in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var play := load(PLAY_DIR + file) as Play
		seen += 1
		assert_array(Array(play.validate())).override_failure_message(file).is_empty()
		if play.category in Play.PASS_CATEGORIES:
			assert_int(play.drop_steps).override_failure_message("%s needs drop_steps" % file).is_not_equal(0)
	assert_int(seen).is_greater(10)


func test_the_drop_waypoint_keeps_the_lateral_offset_and_uses_the_depth() -> void:
	var play := load(PLAY_DIR + "wall_fade.tres") as Play
	var d := QBDropTuning.new()
	var points := play.drop_waypoints_in_formation_space(&"QB", d.depth_yd(7))
	assert_int(points.size()).is_equal(1)
	var slot := play.formation.slot_for(&"QB")
	assert_float(points[0].y).is_equal_approx(slot.offset_yd.y + d.depth_yd(7), 0.001)
	assert_float(absf(points[0].x)).is_equal_approx(1.0, 0.001)


func test_a_bad_step_count_is_a_validation_error() -> void:
	var play := FormationFixtures.slant_flat()
	play.drop_steps = 4
	assert_bool(play.validate().size() > 0).is_true()
	play.drop_steps = 5
	assert_array(Array(play.validate())).is_empty()


func test_distance_left_follows_the_drop_and_is_zero_once_it_lands() -> void:
	var qb := _qb(5)
	var depth := QBDropTuning.new().depth_yd(5)
	assert_float(qb.drop_distance_left_yd()).is_equal_approx(depth, 0.001)
	_run(qb, 0.1)
	assert_float(qb.drop_distance_left_yd()).is_less(depth)
	_run(qb, 2.0)
	assert_float(qb.drop_distance_left_yd()).is_equal(0.0)


func test_the_drop_brake_slows_the_body_only_close_to_the_depth() -> void:
	var t := load("res://data/players/movement_tuning.tres") as MovementTuning
	# Far from the spot he runs at full stick; on it he stops.
	assert_float(AIOffenseDriver.drop_brake_share(t, 3.0)).is_greater_equal(1.0)
	assert_float(AIOffenseDriver.drop_brake_share(t, 0.0)).is_equal(0.0)
	# The share is the speed the body can still stop from in that distance (#711).
	var left_yd := 0.2
	var v := t.top_speed_mps * AIOffenseDriver.drop_brake_share(t, left_yd)
	assert_float(v * v / (2.0 * t.deceleration())).is_equal_approx(left_yd * ArenaData.YARDS_TO_METERS, 0.001)
	assert_float(AIOffenseDriver.drop_brake_share(null, 0.0)).is_equal(1.0)
