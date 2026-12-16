# QB pocket presence and rollouts (issue #432): the CPU QB slides, steps up and rolls out
# instead of standing still, and can throw on the run.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/difficulty/offense_ai_default.tres"
const STEP := 1.0 / 30.0


func _tuning() -> OffenseAITuning:
	var t := (load(TUNING_PATH) as OffenseAITuning).duplicate() as OffenseAITuning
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


func _qb(t: OffenseAITuning, pos := Vector2(0.0, 14.0)) -> QBAI:
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = pos
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"SL"]
	return qb


## Receivers both well covered: nobody is open, so the QB keeps reading.
func _covered(ctx: OffenseContext) -> void:
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0), &"SL": Vector2(10.0, 26.0)}


func test_tuning_validates_and_catches_bad_pocket_values() -> void:
	assert_array(Array(_tuning().validate())).is_empty()
	var bad := _tuning()
	bad.qb_pocket_move_share = 1.5
	bad.qb_rollout_lane_yd = -1.0
	# Share out of range (1), a negative lane (1), and a rollout that then has no lane (1).
	assert_int(bad.validate().size()).is_equal(3)
	bad = _tuning()
	bad.qb_rollout_max_s = 0.0
	assert_int(bad.validate().size()).is_equal(1)


func test_with_no_pocket_movement_he_stands_still_as_before() -> void:
	var t := _tuning()
	t.qb_pocket_move_share = 0.0
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-3.0, 16.0), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	var start := qb.position_yd
	for i in 6:
		qb.step_qb(STEP, ctx, t)
	assert_vector(qb.position_yd).is_equal(start)
	assert_vector(qb.velocity_yd).is_equal(Vector2.ZERO)


func test_he_slides_away_from_a_close_rusher_and_stays_behind_the_line() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 0.0
	var ctx := _ctx()
	_covered(ctx)
	# The rusher is on his left (-x), outside the pressure radius but inside the slide radius.
	ctx.defender_positions = [Vector2(-4.0, 16.5), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	for i in 8:
		qb.step_qb(STEP, ctx, t)
	assert_float(qb.position_yd.x).is_greater(0.05)
	assert_bool(ctx.is_behind_line(qb.position_yd)).is_true()
	assert_float(qb.position_yd.y).is_less(ctx.los_yd - t.qb_pocket_min_depth_yd + 0.01)


func test_he_steps_up_into_a_clean_pocket_but_not_past_the_minimum_depth() -> void:
	var t := _tuning()
	t.qb_pocket_drift_share = 0.0
	t.qb_read_window_s = 5.0
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t, Vector2(0.0, 12.0))
	for i in 90:
		qb.step_qb(STEP, ctx, t)
	assert_float(qb.position_yd.y).is_greater(12.5)
	assert_float(ctx.los_yd - qb.position_yd.y).is_greater_equal(t.qb_pocket_min_depth_yd - 0.05)


func test_pocket_movement_stays_inside_the_field() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 0.0
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-19.5, 15.0)]
	var qb := _qb(t, Vector2(-20.5, 14.0))
	for i in 60:
		qb.step_qb(STEP, ctx, t)
	assert_float(absf(qb.position_yd.x)).is_less_equal(ctx.half_width_yd + 0.001)


func test_under_pressure_with_a_free_lane_he_rolls_out_and_keeps_reading() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	var ctx := _ctx()
	_covered(ctx)
	# A rusher on his left inside the pressure radius; open grass to the right.
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	var dec := qb.step_qb(STEP, ctx, t)
	assert_int(dec).is_equal(QBAI.Decision.NONE)
	assert_bool(qb.is_rolling_out()).is_true()
	var x0 := qb.position_yd.x
	for i in 10:
		dec = qb.step_qb(STEP, ctx, t)
		assert_int(dec).is_not_equal(QBAI.Decision.SCRAMBLE)
	assert_float(qb.position_yd.x).is_greater(x0 + 0.3)
	assert_bool(ctx.is_behind_line(qb.position_yd)).is_true()


func test_he_throws_on_the_run_without_stopping() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	qb.step_qb(STEP, ctx, t)
	assert_bool(qb.is_rolling_out()).is_true()
	# SL breaks open while he is rolling.
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3), Vector2(0.0, 32.0)]
	ctx.offense_positions[&"SL"] = Vector2(9.0, 26.0)
	var dec := QBAI.Decision.NONE
	for i in 40:
		dec = qb.step_qb(STEP, ctx, t)
		if dec == QBAI.Decision.THROW:
			break
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	assert_float(qb.velocity_yd.length()).is_greater(0.5)


func test_the_rollout_ends_in_the_normal_escape_logic_when_time_runs_out() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	t.qb_rollout_max_s = 0.5
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	qb.step_qb(STEP, ctx, t)
	assert_bool(qb.is_rolling_out()).is_true()
	var final := QBAI.Decision.NONE
	for i in 120:
		ctx.elapsed_s += STEP
		ctx.defender_positions[0] = qb.position_yd + Vector2(-1.5, 1.0)
		final = qb.step_qb(STEP, ctx, t)
		if final != QBAI.Decision.NONE:
			break
	assert_bool(qb.is_rolling_out()).is_false()
	assert_int(final).is_not_equal(QBAI.Decision.NONE)


func test_a_blocked_lane_or_no_chance_means_no_rollout() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	var ctx := _ctx()
	_covered(ctx)
	# Rushers on both sides: no free lane.
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(3.0, 14.5), Vector2(-12.0, 28.3)]
	var qb := _qb(t)
	qb.step_qb(STEP, ctx, t)
	assert_bool(qb.is_rolling_out()).is_false()
	t.qb_rollout_chance = 0.0
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3)]
	var other := _qb(t)
	other.step_qb(STEP, ctx, t)
	assert_bool(other.is_rolling_out()).is_false()


func test_a_rollout_is_rolled_once_a_play() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 0.5
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3)]
	var qb := _qb(t)
	qb.step_qb(STEP, ctx, t)
	var first := qb.is_rolling_out()
	for i in 20:
		qb.step_qb(STEP, ctx, t)
		if not first:
			assert_bool(qb.is_rolling_out()).is_false()


func test_pocket_play_is_repeatable_for_a_seed() -> void:
	var runs: Array[Vector2] = []
	for n in 2:
		var t := _tuning()
		t.qb_rollout_chance = 0.5
		var ctx := _ctx()
		_covered(ctx)
		ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3)]
		var qb := _qb(t)
		for i in 30:
			qb.step_qb(STEP, ctx, t)
		runs.append(qb.position_yd)
	assert_vector(runs[0]).is_equal(runs[1])


func test_cancel_throw_clears_rollout_post_throw_drift() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	var ctx := _ctx()
	# Keep WR1 covered on step 1 so QB enters rollout under pressure, then open WR1.
	_covered(ctx)
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	qb.step_qb(STEP, ctx, t)
	assert_bool(qb.is_rolling_out()).is_true()
	# Open WR1 while rolling so QB commits a rollout throw, then cancel it.
	ctx.defender_positions = [Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	ctx.offense_positions[&"WR1"] = Vector2(-5.0, 24.0)
	var dec := qb.step_qb(STEP, ctx, t)
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	qb.cancel_throw()
	# End the rollout and let QB make a stationary throw to SL.
	t.qb_rollout_max_s = 0.01
	ctx.offense_positions[&"WR1"] = Vector2(-12.0, 28.0)
	ctx.defender_positions = [Vector2(-12.0, 28.3), Vector2(0.0, 32.0)]
	for i in 30:
		dec = qb.step_qb(STEP, ctx, t)
		if dec == QBAI.Decision.THROW:
			break
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	assert_bool(qb.is_rolling_out()).is_false()
	# Post-throw step must hold still rather than drifting from stale _roll_throw_left_s.
	qb.step_qb(STEP, ctx, t)
	assert_vector(qb.velocity_yd).is_equal(Vector2.ZERO)


func test_rollout_expiry_does_not_reset_read_index_to_zero() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	t.qb_read_window_s = 0.4
	t.qb_rollout_max_s = 0.8
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-1.5, 15.0), Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	qb.step_qb(STEP, ctx, t)
	assert_bool(qb.is_rolling_out()).is_true()
	# Clear pressure so rollout ends on timer expiry rather than urgent pressure escape.
	ctx.defender_positions = [Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var dec := QBAI.Decision.NONE
	for i in 60:
		dec = qb.step_qb(STEP, ctx, t)
		if dec != QBAI.Decision.NONE:
			break
	assert_bool(qb.is_rolling_out()).is_false()
	assert_int(qb.current_read_index).is_equal(qb.read_order.size())
	assert_int(dec).is_equal(QBAI.Decision.SCRAMBLE)


func test_against_blitz_throws_quick_checkdown_instead_of_rolling_out() -> void:
	var t := _tuning()
	t.qb_rollout_chance = 1.0
	var ctx := _ctx()
	# WR1 covered tightly; SL has checkdown separation (>= qb_checkdown_separation_yd, < qb_open_separation_yd).
	var checkdown_gap := t.qb_checkdown_separation_yd + 0.3
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0), &"SL": Vector2(10.0, 24.0)}
	ctx.defender_positions = [
		Vector2(-1.5, 15.0),
		Vector2(1.5, 15.5),
		Vector2(-12.0, 28.3),
		Vector2(10.0 + checkdown_gap, 24.0),
	]
	var qb := _qb(t)
	var dec := qb.step_qb(STEP, ctx, t)
	assert_bool(qb.is_rolling_out()).is_false()
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("SL")


func test_against_deep_coverage_legend_qb_scrambles_into_open_lane() -> void:
	var t := _tuning()
	t.qb_pocket_move_share = 1.0
	t.qb_rollout_chance = 0.0
	var ctx := _ctx()
	_covered(ctx)
	ctx.defender_positions = [Vector2(-12.0, 28.3), Vector2(10.0, 26.3)]
	var qb := _qb(t)
	qb.read_order = [&"WR1", &"SL", &"TE"]
	ctx.offense_positions[&"TE"] = Vector2(4.0, 25.0)
	ctx.defender_positions.append(Vector2(4.0, 25.3))
	# Advance onto the second read past qb_min_pocket_time_s with a wide-open rush lane.
	qb.current_read_index = 1
	ctx.elapsed_s = t.qb_min_pocket_time_s + 0.1
	var dec := qb.step_qb(STEP, ctx, t)
	assert_int(dec).is_equal(QBAI.Decision.SCRAMBLE)


func test_live_ball_port_throw_cancelled_unfreezes_cpu_qb() -> void:
	var events_script: GDScript = load("res://scripts/autoload/events.gd")
	var bus: Node = events_script.new()
	var play: Play = load("res://data/plays/offense/slant_flat.tres")
	var arena: ArenaData = load("res://data/arenas/capsule_7v7.tres")
	var t := _tuning()
	var ball := (load("res://scenes/match/ball.tscn") as PackedScene).instantiate() as Ball
	ball.events = bus
	ball.tuning = ball.tuning.duplicate()
	ball.tuning.throw_windup_s = 0.25
	ball.tuning.throw_windup_set_s = 0.25
	ball.team = 0
	ball.attack_dir = 1
	ball.human_team = -1
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)

	var los := 25.0
	var bodies: Array[Node3D] = []
	var catchers: Dictionary[StringName, BallCatcher] = {}
	for slot: FormationSlot in play.formation.slots:
		var body := Node3D.new()
		var catcher := BallCatcher.new()
		catcher.team = 0
		body.add_child(catcher)
		add_child(body)
		body.global_position = LiveBallPort.yd_to_world(
				Formation.to_field(slot.offset_yd, los, 1, 0.0), arena)
		bodies.append(body)
		catchers[slot.role] = catcher

	var coord := OffenseCoordinator.new()
	coord.pass_tuning = ball.pass_tuning
	coord.ball_tuning = ball.tuning
	assert_bool(coord.setup(play, arena, t, los, 1, 0.0, 1)).is_true()
	ball.line_of_scrimmage_z = LiveBallPort.yd_to_world(Vector2(0.0, los), arena).z
	ball.give_to(catchers[coord.qb.role].get_parent() as Node3D)

	var port := LiveBallPort.new(ball, arena, catchers, 0, bus)
	port.configure_receivers(play.formation)
	coord.set_port(port)
	coord.snap()
	coord.qb.drop_complete = true
	coord.qb.drop_waypoints_yd = PackedVector2Array()
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)

	coord.step(STEP, [])
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.THROW)
	assert_bool(ball.is_winding_up()).is_true()
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.PASS_IN_FLIGHT)

	ball.cancel_windup()
	coord._apply_outcomes()
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.NONE)
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.IN_PROGRESS)
	assert_str(String(port.target_role)).is_equal("")

	# Unfrozen QB resumes reading/throwing on subsequent ticks.
	var max_steps := int(ceilf(t.qb_read_window_s / STEP)) + 5
	for i in max_steps:
		coord.step(STEP, [])
		if coord.qb.last_decision != QBAI.Decision.NONE:
			break
	assert_int(coord.qb.last_decision).is_not_equal(QBAI.Decision.NONE)

	port.disconnect_ball()
	remove_child(ball)
	ball.free()
	for body in bodies:
		remove_child(body)
		body.free()
	bus.free()
