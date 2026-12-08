# Tests for scripts/ai/player_brain.gd and scripts/ai/offense/* (issue #24).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/difficulty/offense_ai_default.tres"
const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const ARENA_11V11 := "res://data/arenas/standard_11v11.tres"
const OFFENSE_PLAYS_DIR := "res://data/plays/offense"
const STEP := 1.0 / 30.0


func _tuning() -> OffenseAITuning:
	return (load(TUNING_PATH) as OffenseAITuning).duplicate()


func _ctx(attack_dir: int = 1) -> OffenseContext:
	var ctx := OffenseContext.new()
	ctx.los_yd = 20.0
	ctx.attack_dir = attack_dir
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = 42
	return ctx


func test_tuning_loads_valid() -> void:
	var t: OffenseAITuning = load(TUNING_PATH)
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()


func test_tuning_validate_catches_bad_values() -> void:
	assert_array(Array(OffenseAITuning.new().validate())).is_not_empty()
	var bad := _tuning()
	bad.qb_read_window_s = 0.0
	assert_array(Array(bad.validate())).is_not_empty()
	bad = _tuning()
	bad.qb_read_accuracy = 1.5
	assert_array(Array(bad.validate())).is_not_empty()


func test_receiver_follows_route_waypoints_in_order() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var rec := ReceiverAI.new()
	rec.role = &"WR1"
	rec.position_yd = Vector2(-15.0, 20.0)
	rec.speed_yd_s = t.default_player_speed_yd_s
	rec.waypoints_yd = PackedVector2Array([Vector2(-15.0, 25.0), Vector2(-10.0, 30.0)])

	var reached_first := false
	for i in 120:
		rec.step_receiver(STEP, ctx, t)
		if not reached_first and rec.current_waypoint == 1:
			reached_first = true
			# First waypoint must be passed before heading to second.
			assert_float(rec.position_yd.distance_to(Vector2(-15.0, 25.0))).is_less_equal(t.waypoint_arrival_yd + 0.5)
		if rec.route_complete:
			break
	assert_bool(reached_first).is_true()
	assert_bool(rec.route_complete).is_true()
	assert_float(rec.position_yd.distance_to(Vector2(-10.0, 30.0))).is_less_equal(t.waypoint_arrival_yd)


func test_receiver_breaks_off_route_to_attack_thrown_ball() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var rec := ReceiverAI.new()
	rec.role = &"WR1"
	rec.position_yd = Vector2(-10.0, 22.0)
	rec.speed_yd_s = t.default_player_speed_yd_s
	rec.waypoints_yd = PackedVector2Array([Vector2(-10.0, 40.0)])

	ctx.ball_in_flight = true
	ctx.ball_target_role = &"WR1"
	ctx.ball_landing_yd = Vector2(-2.0, 26.0)
	for i in 60:
		rec.step_receiver(STEP, ctx, t)
	assert_int(rec.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_float(rec.position_yd.distance_to(ctx.ball_landing_yd)).is_less_equal(t.waypoint_arrival_yd)


func test_blocker_picks_most_dangerous_rusher_and_engages() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.qb_position_yd = Vector2(0.0, 15.0)
	var blocker := BlockerAI.new()
	blocker.role = &"C"
	blocker.position_yd = Vector2(0.0, 20.0)
	blocker.speed_yd_s = t.default_player_speed_yd_s

	var dangerous := Vector2(1.0, 17.5) # Closest to QB and inside blocker zone
	var secondary := Vector2(-3.0, 21.0) # Farther from QB
	var out_of_zone := Vector2(15.0, 20.0) # Beyond blocker_zone_radius_yd
	ctx.defender_positions = [out_of_zone, secondary, dangerous]

	for i in 45:
		blocker.step_blocker(STEP, ctx, t)
	assert_vector(blocker.target_rusher_yd).is_equal(dangerous)
	assert_int(blocker.state).is_equal(PlayerBrain.State.TACKLE_OR_BLOCK)
	assert_float(blocker.position_yd.distance_to(dangerous)).is_less_equal(t.blocker_engage_distance_yd + 0.7)


func test_qb_reads_in_exact_read_order_with_time_windows() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 14.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"SL", &"WR2"]

	# WR1 and SL are blanketed; WR2 is wide open.
	ctx.offense_positions = {
		&"WR1": Vector2(-12.0, 28.0),
		&"SL": Vector2(-5.0, 24.0),
		&"WR2": Vector2(12.0, 30.0),
	}
	ctx.defender_positions = [
		Vector2(-12.0, 28.5), # Blankets WR1
		Vector2(-5.0, 24.5), # Blankets SL
		Vector2(2.0, 38.0), # Far from WR2
	]

	var decision := QBAI.Decision.NONE
	var elapsed := 0.0
	for i in 120:
		decision = qb.step_qb(STEP, ctx, t)
		elapsed += STEP
		if decision != QBAI.Decision.NONE:
			break
	assert_int(decision).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR2")
	assert_array(qb.reads_checked).is_equal([&"WR1", &"SL", &"WR2"])
	# Spent two full read windows (WR1 + SL) before throwing to read 3.
	assert_float(elapsed).is_greater_equal(t.qb_read_window_s * 2.0 - STEP)


func test_qb_under_pressure_throws_to_open_read() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"SL"]

	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0), &"SL": Vector2(8.0, 24.0)}
	# Rusher inside pressure radius, WR1 blanketed, SL open.
	ctx.defender_positions = [Vector2(0.5, 16.5), Vector2(-12.0, 28.2)]

	var dec := qb.step_qb(STEP, ctx, t)
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("SL")


func test_qb_under_pressure_scrambles_with_open_lane() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.awareness = 90.0
	qb.read_order = [&"WR1"]

	# WR1 blanketed; rusher comes from behind so lane ahead (+y) is clear.
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(0.0, 12.5), Vector2(-12.0, 28.2)]

	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.SCRAMBLE)


func test_qb_under_pressure_throws_away_when_boxed_in_and_aware() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.awareness = t.qb_throw_away_awareness_min + 10.0
	qb.read_order = [&"WR1"]

	# WR1 blanketed; defender directly in front blocks the scramble lane too.
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(0.0, 16.5), Vector2(-12.0, 28.2)]

	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW_AWAY)


func test_qb_with_low_awareness_scrambles_instead_of_throwing_away() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.awareness = t.qb_throw_away_awareness_min - 20.0
	qb.read_order = [&"WR1"]

	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(0.0, 16.5), Vector2(-12.0, 28.2)]

	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.SCRAMBLE)


func test_qb_read_accuracy_is_evaluated_once_per_window() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 0.65
	var threw_first := 0
	var trials := 400
	var shared_rng := RandomNumberGenerator.new()
	shared_rng.seed = 123
	for trial in trials:
		var ctx := _ctx()
		ctx.rng = shared_rng
		ctx.offense_positions = {&"WR1": Vector2(-10.0, 30.0)}
		ctx.defender_positions = []
		var qb := QBAI.new()
		qb.role = &"QB"
		qb.position_yd = Vector2(0.0, 15.0)
		qb.speed_yd_s = t.default_player_speed_yd_s
		qb.drop_complete = true
		qb.read_order = [&"WR1"]
		# Step multiple frames inside the single read window.
		for f in 10:
			qb.step_qb(STEP, ctx, t)
		if qb.last_decision == QBAI.Decision.THROW:
			threw_first += 1
	assert_float(float(threw_first) / trials).is_equal_approx(0.65, 0.07)


func test_carrier_potential_field_avoids_defenders_and_walls() -> void:
	var t := _tuning()
	# Defender slightly right and ahead pushes carrier left.
	var dir_avoid := CarrierAI.compute_potential_direction(
		Vector2(0.0, 20.0), 1, [Vector2(1.5, 22.0)], 21.0, t)
	assert_float(dir_avoid.x).is_less(-0.1)

	# Carrier right beside the right wall gets pushed inward (-x).
	var dir_wall := CarrierAI.compute_potential_direction(
		Vector2(20.5, 20.0), 1, [], 21.0, t)
	assert_float(dir_wall.x).is_less(-0.1)
	assert_float(dir_wall.y).is_greater(0.0)


func test_all_starter_offensive_plays_run_to_completion_without_stuck_players() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var play_files: Array[String] = []
	for f: String in DirAccess.get_files_at(OFFENSE_PLAYS_DIR):
		if f.ends_with(".tres"):
			play_files.append(OFFENSE_PLAYS_DIR.path_join(f))
	play_files.sort()
	assert_int(play_files.size()).is_equal(6)

	var defenders: Array[Vector2] = [
		Vector2(-1.5, 22.0), Vector2(1.5, 22.0),
		Vector2(-5.0, 28.0), Vector2(5.0, 28.0),
		Vector2(-14.0, 32.0), Vector2(14.0, 32.0),
		Vector2(0.0, 38.0),
	]
	for path: String in play_files:
		var play: Play = load(path)
		var coord := OffenseCoordinator.new()
		assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 7)).is_true()
		coord.snap()
		var reached_action := false
		for i in 240:
			var st := coord.step(STEP, defenders)
			if st in [
				OffenseCoordinator.PlayStatus.HANDOFF_RUNNING,
				OffenseCoordinator.PlayStatus.PASS_CAUGHT,
				OffenseCoordinator.PlayStatus.QB_SCRAMBLING,
				OffenseCoordinator.PlayStatus.THROW_AWAY,
				OffenseCoordinator.PlayStatus.TOUCHDOWN,
			]:
				reached_action = true
		assert_bool(reached_action).is_true()
		assert_bool(coord.has_stuck_mover()).is_false()


func test_coordinator_runs_11v11_play_without_hard_coded_seven() -> void:
	var arena: ArenaData = load(ARENA_11V11)
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var f := FormationFixtures.pro_set_11()
	var play := Play.new()
	play.display_name = "Test 11v11 Pass"
	play.category = Play.Category.SHORT
	play.formation = f
	var list: Array[PlayAssignment] = [
		FormationFixtures.assignment(&"C", PlayAssignment.Kind.BLOCK),
		FormationFixtures.assignment(&"LG", PlayAssignment.Kind.BLOCK),
		FormationFixtures.assignment(&"RG", PlayAssignment.Kind.BLOCK),
		FormationFixtures.assignment(&"LT", PlayAssignment.Kind.BLOCK),
		FormationFixtures.assignment(&"RT", PlayAssignment.Kind.BLOCK),
		FormationFixtures.assignment(&"FB", PlayAssignment.Kind.BLOCK),
		FormationFixtures.assignment(&"QB", PlayAssignment.Kind.QB_DROP, PackedVector2Array([Vector2(0, -4)])),
		FormationFixtures.assignment(&"TE", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(2, 6)])),
		FormationFixtures.assignment(&"HB", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(5, 3)])),
		FormationFixtures.assignment(&"WR1", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 5), Vector2(4, 10)])),
		FormationFixtures.assignment(&"WR2", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 5), Vector2(4, 10)])),
	]
	play.assignments = list
	var reads: Array[StringName] = [&"WR1", &"WR2", &"TE", &"HB"]
	play.read_order = reads

	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 25.0, 1, 0.0, 1)).is_true()
	assert_int(coord.brains.size()).is_equal(11)
	coord.snap()
	for i in 180:
		coord.step(STEP, [])
	assert_bool(coord.has_stuck_mover()).is_false()
	assert_bool(coord.status in [OffenseCoordinator.PlayStatus.PASS_CAUGHT, OffenseCoordinator.PlayStatus.TOUCHDOWN]).is_true()
