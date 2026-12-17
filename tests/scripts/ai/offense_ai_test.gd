# Tests for scripts/ai/player_brain.gd and scripts/ai/offense/* (issue #24).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/difficulty/offense_ai_default.tres"
const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const ARENA_11V11 := "res://data/arenas/standard_11v11.tres"
const OFFENSE_PLAYS_DIR := "res://data/plays/offense"
const STEP := 1.0 / 30.0


func _tuning() -> OffenseAITuning:
	var t := (load(TUNING_PATH) as OffenseAITuning).duplicate() as OffenseAITuning
	# These tests cover the pressure-escape rules; the rollout has its own suite (qb_pocket_test.gd, #432).
	t.qb_rollout_chance = 0.0
	return t


func _ctx(attack_dir: int = 1) -> OffenseContext:
	var ctx := OffenseContext.new()
	ctx.los_yd = 20.0
	ctx.attack_dir = attack_dir
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = 42
	ctx.pass_tuning = load("res://data/rules/pass_tuning.tres")
	ctx.ball_tuning = load("res://data/rules/ball_tuning.tres")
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
	# Trapped with no one to throw to, past the pocket time: a last-resort throw away.
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(0.0, 16.5), Vector2(-12.0, 28.2)]
	ctx.elapsed_s = t.qb_min_pocket_time_s + 0.1

	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW_AWAY)


## A run try forbids forward passes (#110): the QB never throws or throws away.
func test_qb_never_throws_or_throws_away_on_a_run_try() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.passes_disabled = true
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.awareness = t.qb_throw_away_awareness_min + 10.0
	qb.read_order = [&"WR1"]
	# Boxed in with WR1 wide open: passes on, this is a throw or a throw away.
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(0.0, 16.5)]
	var dec := qb.step_qb(STEP, ctx, t)
	assert_int(dec).is_not_equal(QBAI.Decision.THROW)
	assert_int(dec).is_not_equal(QBAI.Decision.THROW_AWAY)
	assert_int(dec).is_equal(QBAI.Decision.SCRAMBLE)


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


func test_qb_read_accuracy_is_evaluated_once_per_look() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 0.65
	# One look: a missed read is looked at again only after qb_look_interval_s.
	t.qb_look_interval_s = 1.0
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
		# Step multiple frames inside the single read window and look.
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
	# However many plays the game-designer has added.
	assert_int(play_files.size()).is_greater_equal(1)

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
				OffenseCoordinator.PlayStatus.INCOMPLETE,
				OffenseCoordinator.PlayStatus.INTERCEPTED,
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


# --- Review fixes: honest passes, pressure reads, ratings from data ---

func _pass_play_coord(defenders: Array[Vector2], seed_value: int, ratings := {}) -> OffenseCoordinator:
	var arena: ArenaData = load(ARENA_11V11)
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var f := FormationFixtures.pro_set_11()
	var play := Play.new()
	play.display_name = "Probe"
	play.category = Play.Category.SHORT
	play.formation = f
	var list: Array[PlayAssignment] = []
	for r: StringName in [&"C", &"LG", &"RG", &"LT", &"RT", &"FB", &"TE", &"HB", &"WR2"]:
		list.append(FormationFixtures.assignment(r, PlayAssignment.Kind.BLOCK))
	list.append(FormationFixtures.assignment(&"QB", PlayAssignment.Kind.QB_DROP, PackedVector2Array([Vector2(0, -3)])))
	list.append(FormationFixtures.assignment(&"WR1", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 8)])))
	play.assignments = list
	var reads: Array[StringName] = [&"WR1"]
	play.read_order = reads
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 25.0, 1, 0.0, seed_value, ratings)).is_true()
	return coord


func _run(coord: OffenseCoordinator, defenders: Array[Vector2], steps := 240) -> int:
	coord.snap()
	for i in steps:
		var st := coord.step(STEP, defenders)
		if st in OffenseCoordinator.TERMINAL or st == OffenseCoordinator.PlayStatus.PASS_CAUGHT:
			return st
	return coord.status


func test_pass_to_an_open_receiver_is_caught_at_the_rated_chance() -> void:
	var caught := 0
	var thrown := 0
	for seed_value in range(1, 201):
		var coord := _pass_play_coord([], seed_value)
		var st := _run(coord, [])
		if st in [OffenseCoordinator.PlayStatus.PASS_CAUGHT, OffenseCoordinator.PlayStatus.INCOMPLETE]:
			thrown += 1
			if st == OffenseCoordinator.PlayStatus.PASS_CAUGHT:
				caught += 1
	assert_int(thrown).is_equal(200)
	var bt: BallTuning = load("res://data/rules/ball_tuning.tres")
	# The ball lands on him with nobody near: sure hands set the floor.
	var expected := maxf(CatchResolver.catch_chance_for(_tuning().default_catching, false, bt),
			bt.clean_catch_chance)
	assert_float(float(caught) / thrown).is_equal_approx(expected, 0.07)


func test_defender_on_the_landing_spot_is_never_a_free_catch() -> void:
	# Find where the throw lands, then park a defender there.
	var probe := _pass_play_coord([], 3)
	probe.snap()
	for i in 240:
		if probe.step(STEP, []) == OffenseCoordinator.PlayStatus.PASS_IN_FLIGHT:
			break
	var spot := probe.ball_landing_yd
	# Far enough from the WR that the QB still sees him as open at the throw.
	var outcomes := {}
	for seed_value in range(1, 201):
		var coord := _pass_play_coord([], seed_value)
		coord.snap()
		var defenders: Array[Vector2] = []
		var st := coord.status
		for i in 240:
			st = coord.step(STEP, defenders)
			if st == OffenseCoordinator.PlayStatus.PASS_IN_FLIGHT and defenders.is_empty():
				defenders.append(spot)  # arrives under the ball after the throw
			if st in OffenseCoordinator.TERMINAL or st == OffenseCoordinator.PlayStatus.PASS_CAUGHT:
				break
		outcomes[st] = int(outcomes.get(st, 0)) + 1
	assert_int(int(outcomes.get(OffenseCoordinator.PlayStatus.INTERCEPTED, 0))).is_greater(0)
	# Contested: catches happen far less than to an open man.
	assert_int(int(outcomes.get(OffenseCoordinator.PlayStatus.PASS_CAUGHT, 0))).is_less(100)


func test_no_throw_from_past_the_line() -> void:
	var ctx := _ctx()
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, ctx.los_yd + 1.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1"]
	ctx.offense_positions = {&"WR1": Vector2(-8.0, 34.0)}
	assert_bool(qb.is_receiver_open(&"WR1", ctx, t)).is_false()
	qb.position_yd = Vector2(0.0, ctx.los_yd - 1.0)
	assert_bool(qb.is_receiver_open(&"WR1", ctx, t)).is_true()


func test_harness_remembers_the_carrier_crossed_the_line() -> void:
	var coord := _pass_play_coord([], 1)
	coord.snap()
	coord.qb.position_yd.y = coord.los_yd + 2.0
	coord.port.step(STEP, [])
	coord.qb.position_yd.y = coord.los_yd - 2.0
	var ctx := coord._build_context([])
	assert_bool(ctx.passes_disabled).is_true()
	assert_bool(coord.port.throw_to(&"WR1", true, ctx)).is_false()
	assert_bool(coord.port.throw_away()).is_false()
	coord.port.reset(coord.qb.role)
	assert_bool(coord._build_context([]).passes_disabled).is_false()
	assert_bool(coord.port.throw_to(&"WR1", true, coord._build_context([]))).is_true()
	coord.port.coord = null


func test_harness_checks_the_quarterbacks_throw_power_before_committing() -> void:
	for rating: int in [55, 95]:
		var coord := _pass_play_coord([], 1, {&"QB": {"throw_power": rating}})
		coord.snap()
		coord.brains[&"WR1"].position_yd = coord.qb.position_yd + Vector2(0, 48.0)
		var ctx := coord._build_context([])
		assert_bool(coord.qb.is_receiver_open(&"WR1", ctx, coord.tuning)).is_equal(rating == 95)
		assert_bool(coord.port.throw_to(&"WR1", true, ctx)).is_equal(rating == 95)
		coord.port.coord = null


func test_out_of_range_receiver_is_not_open() -> void:
	var ctx := _ctx()
	var t := _tuning()
	var qb := QBAI.new()
	qb.position_yd = Vector2(0.0, 14.0)
	ctx.offense_positions = {&"WR1": Vector2(0.0, 14.0 + 200.0)}
	assert_bool(qb.is_receiver_open(&"WR1", ctx, t)).is_false()


func test_cancelled_throw_keeps_the_qb_reading() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 14.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"WR2"]
	ctx.offense_positions = {&"WR1": Vector2(-8.0, 26.0), &"WR2": Vector2(8.0, 26.0)}
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW)
	qb.cancel_throw()
	assert_int(qb.last_decision).is_equal(QBAI.Decision.NONE)
	# Not frozen: it moves on to the next read and throws there.
	var dec := QBAI.Decision.NONE
	for i in 60:
		dec = qb.step_qb(STEP, ctx, t)
		if dec != QBAI.Decision.NONE:
			break
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR2")


func test_pressure_read_rolls_accuracy_and_keeps_the_progression_record() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 0.0
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"SL"]
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0), &"SL": Vector2(8.0, 24.0)}
	ctx.defender_positions = [Vector2(0.5, 16.5)]
	assert_int(qb.step_qb(STEP, ctx, t)).is_not_equal(QBAI.Decision.THROW)
	assert_array(qb.reads_checked).is_empty()


func test_pressure_only_looks_at_remaining_reads() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"SL"]
	qb.current_read_index = 1  # already past WR1
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0), &"SL": Vector2(8.0, 24.0)}
	# WR1 is wide open, SL is covered; pressure arrives.
	ctx.defender_positions = [Vector2(0.5, 16.5), Vector2(8.0, 24.4)]
	assert_int(qb.step_qb(STEP, ctx, t)).is_not_equal(QBAI.Decision.THROW)


func test_reads_exhausted_without_pressure_scrambles() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 14.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.awareness = 100.0
	qb.read_order = [&"WR1"]
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(-12.0, 28.3)]
	var dec := QBAI.Decision.NONE
	for i in 60:
		dec = qb.step_qb(STEP, ctx, t)
		if dec != QBAI.Decision.NONE:
			break
	assert_int(dec).is_equal(QBAI.Decision.SCRAMBLE)


func test_ratings_come_from_data_or_a_per_role_override() -> void:
	var t := _tuning()
	var coord := _pass_play_coord([], 1, {&"QB": {"awareness": 90.0, "speed_yd_s": 7.0}, &"WR1": {"catching": 99.0}})
	assert_float(coord.brains[&"QB"].awareness).is_equal(90.0)
	assert_float(coord.brains[&"QB"].speed_yd_s).is_equal(7.0)
	assert_float(coord.brains[&"WR1"].catching).is_equal(99.0)
	assert_float(coord.brains[&"TE"].awareness).is_equal(t.default_awareness)
	assert_float(coord.brains[&"TE"].catching).is_equal(t.default_catching)


func test_starter_plays_do_not_all_score() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	var outcomes := {}
	var defenders: Array[Vector2] = [
		Vector2(-1.5, 22.0), Vector2(1.5, 22.0), Vector2(-5.0, 28.0), Vector2(5.0, 28.0),
		Vector2(-14.0, 32.0), Vector2(14.0, 32.0), Vector2(0.0, 38.0)]
	for f: String in DirAccess.get_files_at(OFFENSE_PLAYS_DIR):
		if not f.ends_with(".tres"):
			continue
		for seed_value in range(1, 11):
			var coord := OffenseCoordinator.new()
			coord.setup(load(OFFENSE_PLAYS_DIR.path_join(f)), arena, t, 20.0, 1, 0.0, seed_value)
			coord.snap()
			for i in 600:
				if coord.step(STEP, defenders) in OffenseCoordinator.TERMINAL:
					break
			outcomes[coord.status] = int(outcomes.get(coord.status, 0)) + 1
	assert_int(outcomes.size()).is_greater(1)


func test_catch_resolver_roll_matches_resolve() -> void:
	var bt: BallTuning = load("res://data/rules/ball_tuning.tres")
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 9
	b.seed = 9
	var r := BallCatcher.new()
	r.catching = 70
	var d := BallCatcher.new()
	d.team = 1
	d.catching = 40
	add_child(r)
	add_child(d)
	# Contested, receiver only, defender only, nobody in range.
	for case in [[Vector3(0, 0, 0), Vector3(0.5, 0, 0), 70.0, 40.0],
			[Vector3(0, 0, 0), Vector3(9, 0, 0), 70.0, -1.0],
			[Vector3(9, 0, 0), Vector3(0, 0, 0), -1.0, 40.0],
			[Vector3(9, 0, 0), Vector3(-9, 0, 0), -1.0, -1.0]]:
		r.position = case[0]
		d.position = case[1]
		for i in 100:
			var live: int = CatchResolver.resolve(Vector3(0, 1.5, 0), 0, [r, d], bt, a)["result"]
			var r_frac := minf(r.position.length() / bt.catch_radius_m, 1.0)
			var d_frac := minf(d.position.length() / bt.catch_radius_m, 1.0)
			assert_int(live).is_equal(CatchResolver.roll(case[2], case[3], bt, b, r_frac, d_frac))
	r.free()
	d.free()


func test_carrier_never_runs_backward_against_wall_of_defenders() -> void:
	var t := _tuning()
	# Wall of pursuers directly ahead in both attack directions never flips direction backward.
	var wall_pos: Array[Vector2] = [Vector2(-2.0, 22.0), Vector2(0.0, 21.5), Vector2(2.0, 22.0)]
	var dir_pos := CarrierAI.compute_potential_direction(Vector2(0.0, 20.0), 1, wall_pos, 21.0, t)
	assert_float(dir_pos.y).is_greater(0.0)

	var wall_neg: Array[Vector2] = [Vector2(-2.0, 58.0), Vector2(0.0, 58.5), Vector2(2.0, 58.0)]
	var dir_neg := CarrierAI.compute_potential_direction(Vector2(0.0, 60.0), -1, wall_neg, 21.0, t)
	assert_float(dir_neg.y).is_less(0.0)

	# Off-center defender close ahead still deflects laterally while keeping downfield progress.
	var dir_cut := CarrierAI.compute_potential_direction(
		Vector2(0.0, 20.0), 1, [Vector2(1.0, 21.5)], 21.0, t)
	assert_float(dir_cut.x).is_less(-0.3)
	assert_float(dir_cut.y).is_greater(0.0)

	# Multi-step run against a closing wall of defenders ahead never loses ground.
	var ctx := _ctx(1)
	ctx.ball_carrier_role = &"HB"
	ctx.defender_positions = [Vector2(-1.5, 22.5), Vector2(0.5, 22.0), Vector2(2.5, 22.5)]
	var carrier := CarrierAI.new()
	carrier.role = &"HB"
	carrier.position_yd = Vector2(0.0, 20.0)
	carrier.speed_yd_s = t.default_player_speed_yd_s
	carrier.design_path_complete = true
	var min_y := carrier.position_yd.y
	for i in 90:
		carrier.step_carrier(STEP, ctx, t)
		min_y = minf(min_y, carrier.position_yd.y)
	assert_float(min_y).is_greater_equal(20.0)
	assert_float(carrier.position_yd.y).is_greater(20.0)


# --- Issue #204: blockers and carriers track a pass thrown to them ---

func _brain(brain: PlayerBrain, role: StringName, pos: Vector2, t: OffenseAITuning) -> PlayerBrain:
	brain.role = role
	brain.position_yd = pos
	brain.speed_yd_s = t.default_player_speed_yd_s
	return brain


func _pass_to(ctx: OffenseContext, role: StringName, landing: Vector2) -> void:
	ctx.ball_in_flight = true
	ctx.ball_target_role = role
	ctx.ball_landing_yd = landing


func test_a_blocker_that_the_pass_is_thrown_to_breaks_to_the_landing_spot() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.qb_position_yd = Vector2(0.0, 15.0)
	ctx.defender_positions = [Vector2(1.0, 17.5)]
	var hb := _brain(BlockerAI.new(), &"HB", Vector2(3.0, 18.0), t) as BlockerAI
	_pass_to(ctx, &"HB", Vector2(-2.0, 26.0))
	for i in 90:
		hb.step_blocker(STEP, ctx, t)
	assert_int(hb.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_float(hb.position_yd.distance_to(ctx.ball_landing_yd)).is_less_equal(t.waypoint_arrival_yd)


func test_a_carrier_that_the_pass_is_thrown_to_leaves_his_path_for_the_ball() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var hb := _brain(CarrierAI.new(), &"HB", Vector2(0.0, 18.0), t) as CarrierAI
	hb.waypoints_yd = PackedVector2Array([Vector2(0.0, 30.0), Vector2(0.0, 40.0)])
	_pass_to(ctx, &"HB", Vector2(6.0, 24.0))
	for i in 90:
		hb.step_carrier(STEP, ctx, t)
	assert_int(hb.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_float(hb.position_yd.distance_to(ctx.ball_landing_yd)).is_less_equal(t.waypoint_arrival_yd)


func test_a_blocker_and_a_carrier_not_targeted_ignore_the_pass() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.qb_position_yd = Vector2(0.0, 15.0)
	var rusher := Vector2(1.0, 17.5)
	ctx.defender_positions = [rusher]
	_pass_to(ctx, &"WR1", Vector2(-2.0, 40.0))
	var blocker := _brain(BlockerAI.new(), &"C", Vector2(0.0, 20.0), t) as BlockerAI
	for i in 45:
		blocker.step_blocker(STEP, ctx, t)
	assert_vector(blocker.target_rusher_yd).is_equal(rusher)
	assert_int(blocker.state).is_equal(PlayerBrain.State.TACKLE_OR_BLOCK)
	var carrier := _brain(CarrierAI.new(), &"HB", Vector2(0.0, 18.0), t) as CarrierAI
	carrier.waypoints_yd = PackedVector2Array([Vector2(10.0, 18.0)])
	for i in 30:
		carrier.step_carrier(STEP, ctx, t)
	assert_int(carrier.state).is_equal(PlayerBrain.State.ASSIGNMENT)
	assert_float(carrier.position_yd.x).is_greater(0.0)
	assert_float(carrier.position_yd.y).is_equal_approx(18.0, 0.01)


func test_a_blocker_who_catches_the_ball_runs_downfield_not_toward_himself() -> void:
	var t := _tuning()
	for dir in [1, -1]:
		var ctx := _ctx(dir)
		var start_y := 30.0
		var tight_end := _brain(BlockerAI.new(), &"TE", Vector2(0.0, start_y), t) as BlockerAI
		ctx.ball_carrier_role = &"TE"
		ctx.offense_positions = {&"TE": tight_end.position_yd}
		ctx.qb_position_yd = Vector2(0.0, start_y - dir * 12.0)
		for i in 60:
			tight_end.step_blocker(STEP, ctx, t)
		assert_float((tight_end.position_yd.y - start_y) * dir).override_failure_message(
			"blocker with the ball (attack dir %d) did not run downfield" % dir).is_greater(3.0)
		assert_vector(tight_end.target_rusher_yd).is_equal(Vector2.INF)


## Run plays (#230): the QB and the back walk to one shared mesh point and the
## handoff happens there.
func test_run_play_qb_and_back_meet_at_the_mesh_point_and_hand_off() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	var play: Play = load(OFFENSE_PLAYS_DIR.path_join("inside_zone.tres"))
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 7)).is_true()
	assert_bool(coord.handoff_pending()).is_false()
	var qb_start := coord.brains[&"QB"].position_yd
	var hb_start := coord.brains[&"HB"].position_yd
	var expected := qb_start.lerp(hb_start, t.handoff_mesh_share)
	assert_vector(coord.mesh_point_yd).is_equal_approx(expected, Vector2(0.001, 0.001))
	coord.snap()
	assert_bool(coord.handoff_pending()).is_true()
	var gap_at_start := qb_start.distance_to(hb_start)
	var met := false
	for i in 120:
		coord.step(STEP, [])
		if coord.status == OffenseCoordinator.PlayStatus.HANDOFF_RUNNING:
			met = true
			break
		# Both walk toward the mesh point, never away from each other.
		assert_float(coord.brains[&"QB"].position_yd.distance_to(coord.brains[&"HB"].position_yd)) \
				.is_less_equal(gap_at_start + 0.01)
	assert_bool(met).is_true()
	assert_bool(coord.handoff_pending()).is_false()
	assert_str(String(coord.ball_carrier_role)).is_equal("HB")
	# He met the QB near the mesh point instead of the QB walking all the way to him.
	assert_float(coord.brains[&"QB"].position_yd.distance_to(expected)).is_less_equal(t.handoff_distance_yd + 0.5)


func test_pass_play_has_no_mesh_point_or_pending_handoff() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	var play: Play = load(OFFENSE_PLAYS_DIR.path_join("curl_flat.tres"))
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 7)).is_true()
	coord.snap()
	assert_bool(coord.handoff_pending()).is_false()
	assert_bool(coord.qb.has_mesh).is_false()


## A QB-run play with no handoff keeps its designed path when passes are off,
## instead of scrambling at the snap (#230).
func test_qb_run_play_follows_its_designed_path_before_scrambling() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.passes_disabled = true
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 17.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_waypoints_yd = PackedVector2Array([Vector2(0.0, 14.0)])
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.NONE)
	for i in 120:
		qb.step_qb(STEP, ctx, t)
	assert_bool(qb.drop_complete).is_true()
	assert_int(qb.last_decision).is_equal(QBAI.Decision.SCRAMBLE)


func test_tuning_validate_catches_a_bad_mesh_share() -> void:
	var bad := _tuning()
	bad.handoff_mesh_share = 1.5
	assert_array(Array(bad.validate())).is_not_empty()


## Throw-aways are a last resort (#234).

## A QB boxed in by a rusher in front, WR1 blanketed 12 yards out, no help.
func _boxed_in_qb(t: OffenseAITuning, ctx: OffenseContext, wr_gap_yd := 0.2) -> QBAI:
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.awareness = t.qb_throw_away_awareness_min + 10.0
	qb.read_order = [&"WR1"]
	ctx.offense_positions = {&"WR1": Vector2(-12.0, 28.0)}
	ctx.defender_positions = [Vector2(0.0, 16.5), Vector2(-12.0, 28.0 + wr_gap_yd)]
	ctx.elapsed_s = t.qb_min_pocket_time_s + 0.5
	return qb


func test_qb_never_throws_away_on_the_last_down_but_forces_a_throw() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.must_complete = true
	var qb := _boxed_in_qb(t, ctx)
	var dec := qb.step_qb(STEP, ctx, t)
	assert_int(dec).is_not_equal(QBAI.Decision.THROW_AWAY)
	assert_int(dec).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR1")


func test_qb_on_the_last_down_scrambles_when_there_is_no_one_to_throw_to() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.must_complete = true
	var qb := _boxed_in_qb(t, ctx)
	qb.read_order = []
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.SCRAMBLE)


func test_qb_under_pressure_checks_down_to_a_contested_receiver_instead_of_throwing_away() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var ctx := _ctx()
	# 2 yards on him: not open (3.0), but over the checkdown separation.
	var qb := _boxed_in_qb(t, ctx, 2.0)
	assert_float(2.0).is_greater_equal(t.qb_checkdown_separation_yd)
	assert_float(2.0).is_less(t.qb_open_separation_yd)
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR1")


func test_qb_holds_off_throwing_away_until_the_pocket_time_has_passed() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var qb := _boxed_in_qb(t, ctx)
	ctx.elapsed_s = t.qb_min_pocket_time_s - 0.3
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.NONE)
	assert_int(qb.last_decision).is_equal(QBAI.Decision.NONE)
	ctx.elapsed_s = t.qb_min_pocket_time_s + 0.1
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW_AWAY)


func test_a_defender_at_the_old_pressure_radius_no_longer_pressures_the_qb() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var qb := _boxed_in_qb(t, ctx)
	ctx.defender_positions = [Vector2(0.0, 15.0 + 3.4)]
	assert_bool(qb.is_under_pressure(ctx, t)).is_false()
	ctx.defender_positions = [Vector2(0.0, 15.0 + t.qb_pressure_radius_yd - 0.1)]
	assert_bool(qb.is_under_pressure(ctx, t)).is_true()


func test_must_complete_reaches_the_brains_through_the_coordinator() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	var coord := OffenseCoordinator.new()
	coord.must_complete = true
	assert_bool(coord.setup(load(OFFENSE_PLAYS_DIR.path_join("curl_flat.tres")), arena, t, 20.0, 1, 0.0, 7)).is_true()
	assert_bool(coord._build_context([]).must_complete).is_true()


func test_tuning_validate_catches_bad_throw_away_values() -> void:
	var bad := _tuning()
	bad.qb_checkdown_separation_yd = bad.qb_open_separation_yd + 1.0
	assert_array(Array(bad.validate())).is_not_empty()
	bad = _tuning()
	bad.qb_min_pocket_time_s = -0.1
	assert_array(Array(bad.validate())).is_not_empty()


## Catch in stride (#232): a receiver sent to the landing spot arrives as the
## ball does, still moving, instead of parking and braking on the spot.
func test_a_receiver_runs_through_the_catch_point_at_speed() -> void:
	var t := _tuning()
	var rec := ReceiverAI.new()
	rec.role = &"WR1"
	rec.speed_yd_s = t.default_player_speed_yd_s
	rec.position_yd = Vector2(0.0, 25.0)
	var landing := Vector2(0.0, 25.0 + rec.speed_yd_s * 1.2)
	var left := 1.2
	var last_speed := 0.0
	var ctx := _ctx()
	ctx.ball_in_flight = true
	ctx.ball_landing_yd = landing
	ctx.ball_target_role = &"WR1"
	while left > 0.0:
		ctx.ball_time_left_s = left
		rec.step_receiver(STEP, ctx, t)
		last_speed = rec.velocity_yd.length()
		left -= STEP
	assert_float(rec.position_yd.distance_to(landing)).is_less(0.5)
	# Full stride into the catch, not a stop.
	assert_float(last_speed).is_greater(rec.speed_yd_s * 0.8)


func test_an_early_receiver_eases_down_and_never_runs_past_the_spot() -> void:
	var t := _tuning()
	var rec := ReceiverAI.new()
	rec.role = &"WR1"
	rec.speed_yd_s = t.default_player_speed_yd_s
	rec.position_yd = Vector2(0.0, 25.0)
	var landing := Vector2(0.0, 28.0)
	var ctx := _ctx()
	ctx.ball_in_flight = true
	ctx.ball_landing_yd = landing
	ctx.ball_target_role = &"WR1"
	var left := 2.0
	while left > 0.0:
		ctx.ball_time_left_s = left
		rec.step_receiver(STEP, ctx, t)
		assert_float(rec.position_yd.y).is_less_equal(landing.y + 0.001)
		left -= STEP
	assert_float(rec.position_yd.distance_to(landing)).is_less(0.5)


func test_without_a_flight_time_the_receiver_still_parks_on_the_spot() -> void:
	var t := _tuning()
	var rec := ReceiverAI.new()
	rec.role = &"WR1"
	rec.speed_yd_s = t.default_player_speed_yd_s
	rec.position_yd = Vector2(0.0, 25.0)
	var ctx := _ctx()
	ctx.ball_in_flight = true
	ctx.ball_landing_yd = Vector2(0.0, 30.0)
	ctx.ball_target_role = &"WR1"
	for i in 120:
		rec.step_receiver(STEP, ctx, t)
	assert_float(rec.position_yd.distance_to(ctx.ball_landing_yd)).is_less(0.6)
	assert_vector(rec.velocity_yd).is_equal(Vector2.ZERO)


## Frames from the snap until the QB hands the ball off on a run play, or -1.
func _frames_to_handoff(play_file: String, speed_scale: float) -> int:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	t.handoff_carrier_speed_scale = speed_scale
	var play: Play = load(OFFENSE_PLAYS_DIR.path_join(play_file))
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 7)).is_true()
	coord.snap()
	for i in 240:
		coord.step(STEP, [])
		if coord.status == OffenseCoordinator.PlayStatus.HANDOFF_RUNNING:
			return i + 1
	return -1


## Issue #382: the back reacts quicker at the snap: he covers more ground in his
## first steps, and never hands off later than at the plain pace.
func test_a_faster_back_reaches_the_handoff_sooner() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var moved := {}
	for scale: float in [1.0, 1.25]:
		var t := _tuning()
		t.handoff_carrier_speed_scale = scale
		var coord := OffenseCoordinator.new()
		var play: Play = load(OFFENSE_PLAYS_DIR.path_join("inside_zone.tres"))
		assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 7)).is_true()
		coord.snap()
		coord.step(STEP, [])
		coord.step(STEP, [])
		moved[scale] = float(coord.distance_moved_yd[&"HB"])
	assert_float(moved[1.25]).is_equal_approx(moved[1.0] * 1.25, 0.001)
	assert_int(_frames_to_handoff("inside_zone.tres", 1.25)) \
			.is_less_equal(_frames_to_handoff("inside_zone.tres", 1.0))


func test_shipped_tuning_speeds_the_back_up_and_validates() -> void:
	var t := _tuning()
	assert_float(t.handoff_carrier_speed_scale).is_greater(1.0)
	assert_array(Array(t.validate())).is_empty()
	t.handoff_carrier_speed_scale = 0.5
	assert_int(t.validate().size()).is_greater_equal(1)


## The shipped run plays (Inside Zone, Counter, Power Wall) hand off within two
## seconds of the snap, in the 7v7 capsule.
func test_every_shipped_handoff_run_play_hands_off_within_two_seconds() -> void:
	for file_name: String in ["inside_zone.tres", "counter.tres", "power_wall.tres"]:
		var frames := _frames_to_handoff(file_name, _tuning().handoff_carrier_speed_scale)
		assert_int(frames).override_failure_message("%s never handed off" % file_name).is_greater(0)
		assert_float(frames * STEP).override_failure_message(
				"%s handoff took %.2f s" % [file_name, frames * STEP]).is_less_equal(2.0)


## Issue #415: blockers close into true contact (<= blocker_engage_distance_yd), well inside BlockingTuning.engage_range_m.
func test_blocker_closes_within_blocking_engage_range() -> void:
	var t := _tuning()
	var block_tuning: BlockingTuning = load("res://data/rules/blocking_tuning.tres")
	var ctx := _ctx()
	ctx.qb_position_yd = Vector2(0.0, 15.0)
	var blocker := BlockerAI.new()
	blocker.role = &"C"
	blocker.position_yd = Vector2(0.0, 20.0)
	blocker.speed_yd_s = t.default_player_speed_yd_s
	var rusher := Vector2(0.0, 22.0)
	ctx.defender_positions = [rusher]

	for i in 45:
		blocker.step_blocker(STEP, ctx, t)
	var dist_yd := blocker.position_yd.distance_to(rusher)
	assert_int(blocker.state).is_equal(PlayerBrain.State.TACKLE_OR_BLOCK)
	assert_float(dist_yd).is_less_equal(t.blocker_engage_distance_yd)
	assert_float(dist_yd * ArenaData.YARDS_TO_METERS).is_less(block_tuning.engage_range_m)


## Issue #415: on run plays, blockers drive upfield (attack_dir) instead of pass-setting backward.
func test_run_blocker_drives_upfield_instead_of_dropping_back() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.is_run_play = true
	ctx.qb_position_yd = Vector2(0.0, 15.0)

	# Uncovered blocker climbs upfield rather than dropping toward the QB.
	var uncovered := BlockerAI.new()
	uncovered.role = &"LT"
	uncovered.position_yd = Vector2(-3.0, 19.5)
	uncovered.speed_yd_s = t.default_player_speed_yd_s
	ctx.defender_positions = []
	for i in 10:
		uncovered.step_blocker(STEP, ctx, t)
	assert_float(uncovered.position_yd.y).is_greater(20.5)

	# Engaged run blocker keeps positive upfield drive velocity.
	var engaged := BlockerAI.new()
	engaged.role = &"C"
	engaged.position_yd = Vector2(0.0, 20.0)
	engaged.speed_yd_s = t.default_player_speed_yd_s
	ctx.defender_positions = [Vector2(0.0, 21.0)]
	for i in 20:
		engaged.step_blocker(STEP, ctx, t)
	assert_int(engaged.state).is_equal(PlayerBrain.State.TACKLE_OR_BLOCK)
	assert_float(engaged.velocity_yd.y * float(ctx.attack_dir)).is_greater(0.0)


## Issue #415: multiple blockers spread across unclaimed defenders instead of crowding one.
func test_blockers_spread_across_multiple_defenders_in_run_play() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var t := _tuning()
	var play: Play = load(OFFENSE_PLAYS_DIR.path_join("inside_zone.tres"))
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 7)).is_true()
	coord.snap()

	var defenders: Array[Vector2] = [
		Vector2(-2.0, 21.5),
		Vector2(0.0, 21.5),
		Vector2(2.0, 21.5),
	]
	for i in 20:
		coord.step(STEP, defenders)

	var targeted: Array[Vector2] = []
	for role: StringName in coord.brains:
		var b := coord.brains[role] as BlockerAI
		if b == null or b.target_rusher_yd == Vector2.INF:
			continue
		var seen := false
		for prev: Vector2 in targeted:
			if prev.distance_squared_to(b.target_rusher_yd) < 0.01:
				seen = true
				break
		if not seen:
			targeted.append(b.target_rusher_yd)
	assert_int(targeted.size()).is_equal(3)


## Issue #415: pass-play blockers do not read or write claimed_rushers, so they
## continue targeting the single most dangerous rusher.
func test_pass_play_blockers_do_not_skip_claimed_rusher() -> void:
	var t := _tuning()
	var ctx := _ctx()
	ctx.is_run_play = false
	ctx.qb_position_yd = Vector2(0.0, 15.0)
	var dangerous := Vector2(0.0, 17.0)
	var secondary := Vector2(2.0, 21.0)
	ctx.defender_positions = [dangerous, secondary]
	ctx.claimed_rushers = [dangerous]

	var b1 := BlockerAI.new()
	b1.role = &"LG"
	b1.position_yd = Vector2(-1.0, 20.0)
	b1.speed_yd_s = t.default_player_speed_yd_s
	var b2 := BlockerAI.new()
	b2.role = &"RG"
	b2.position_yd = Vector2(1.0, 20.0)
	b2.speed_yd_s = t.default_player_speed_yd_s

	b1.step_blocker(STEP, ctx, t)
	b2.step_blocker(STEP, ctx, t)
	assert_vector(b1.target_rusher_yd).is_equal(dangerous)
	assert_vector(b2.target_rusher_yd).is_equal(dangerous)

	ctx.claimed_rushers.clear()
	b1.step_blocker(STEP, ctx, t)
	b2.step_blocker(STEP, ctx, t)
	assert_vector(b1.target_rusher_yd).is_equal(dangerous)
	assert_vector(b2.target_rusher_yd).is_equal(dangerous)
	assert_array(ctx.claimed_rushers).is_empty()


## A QB with a read on WR1 at 0.5 yd of room, and WR2 wide open at 8 yd.
func _wide_open_setup(t: OffenseAITuning) -> Array:
	var ctx := _ctx()
	ctx.elapsed_s = 1.0
	ctx.offense_positions = {&"WR1": Vector2(-8.0, 28.0), &"WR2": Vector2(8.0, 28.0)}
	ctx.defender_positions = [Vector2(-8.0, 28.5), Vector2(8.0, 36.0)]
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1", &"WR2"]
	return [qb, ctx]


func test_a_wide_open_receiver_off_the_current_read_gets_the_ball() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	t.qb_read_window_s = 5.0
	var setup := _wide_open_setup(t)
	var qb: QBAI = setup[0]
	assert_int(qb.step_qb(STEP, setup[1], t)).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR2")


func test_without_quick_release_the_qb_stays_on_his_read() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	t.qb_read_window_s = 5.0
	t.qb_wide_open_separation_yd = 0.0
	t.qb_hot_pressure_radius_yd = 0.0
	var setup := _wide_open_setup(t)
	var qb: QBAI = setup[0]
	assert_int(qb.step_qb(STEP, setup[1], t)).is_equal(QBAI.Decision.NONE)


func test_no_quick_look_before_the_first_look_time() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	t.qb_read_window_s = 5.0
	var setup := _wide_open_setup(t)
	var ctx: OffenseContext = setup[1]
	ctx.elapsed_s = t.qb_first_look_s * 0.5
	assert_int((setup[0] as QBAI).step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.NONE)


func test_a_closing_rusher_makes_him_get_rid_of_it_before_the_hit() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	t.qb_read_window_s = 5.0
	t.qb_wide_open_separation_yd = 0.0
	var ctx := _ctx()
	ctx.elapsed_s = 1.0
	# WR1 has checkdown room but is not open; a rusher is inside the hot radius but
	# outside the old pressure radius.
	var room := (t.qb_checkdown_separation_yd + t.qb_open_separation_yd) * 0.5
	ctx.offense_positions = {&"WR1": Vector2(-8.0, 25.0)}
	var rush := (t.qb_pressure_radius_yd + t.qb_hot_pressure_radius_yd) * 0.5
	ctx.defender_positions = [Vector2(-8.0, 25.0 + room), Vector2(0.0, 15.0 + rush)]
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1"]
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR1")


func test_a_scrambling_qb_throws_to_an_open_receiver_behind_the_line() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var setup := _wide_open_setup(t)
	var qb: QBAI = setup[0]
	var ctx: OffenseContext = setup[1]
	qb.last_decision = QBAI.Decision.SCRAMBLE
	assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.THROW)
	assert_str(String(qb.target_role)).is_equal("WR2")
	# The throw can't be made: he keeps scrambling.
	qb.cancel_throw()
	assert_int(qb.last_decision).is_equal(QBAI.Decision.SCRAMBLE)


func test_a_scrambling_qb_past_the_line_never_throws() -> void:
	var t := _tuning()
	t.qb_read_accuracy = 1.0
	var setup := _wide_open_setup(t)
	var qb: QBAI = setup[0]
	var ctx: OffenseContext = setup[1]
	qb.last_decision = QBAI.Decision.SCRAMBLE
	qb.position_yd = Vector2(0.0, ctx.los_yd + 2.0)
	for f in 20:
		assert_int(qb.step_qb(STEP, ctx, t)).is_equal(QBAI.Decision.SCRAMBLE)


func test_a_missed_read_is_looked_at_again_after_the_look_interval() -> void:
	var t := _tuning()
	t.qb_read_window_s = 5.0
	t.qb_wide_open_separation_yd = 0.0
	t.qb_hot_pressure_radius_yd = 0.0
	t.qb_read_accuracy = 0.0
	var ctx := _ctx()
	ctx.elapsed_s = 1.0
	ctx.offense_positions = {&"WR1": Vector2(-10.0, 30.0)}
	var qb := QBAI.new()
	qb.role = &"QB"
	qb.position_yd = Vector2(0.0, 15.0)
	qb.speed_yd_s = t.default_player_speed_yd_s
	qb.drop_complete = true
	qb.read_order = [&"WR1"]
	qb.step_qb(STEP, ctx, t)
	assert_bool(qb._read_missed_open).is_true()
	t.qb_read_accuracy = 1.0
	var frames := int(ceil(t.qb_look_interval_s / STEP)) + 1
	var threw := false
	for f in frames:
		if qb.step_qb(STEP, ctx, t) == QBAI.Decision.THROW:
			threw = true
			break
	assert_bool(threw).is_true()


func test_flea_flicker_hands_off_pitches_back_and_throws_deep() -> void:
	var play := load(OFFENSE_PLAYS_DIR + "/flea_flicker.tres") as Play
	var arena := load(ARENA_7V7) as ArenaData
	var t := _tuning()
	t.qb_first_look_s = 0.0
	t.qb_read_accuracy = 1.0
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 1)).is_true()
	coord.snap()

	var saw_handoff := false
	var saw_pitch_back := false
	var saw_throw := false
	# Keep defenders far away so WRs stay open downfield for the deep throw.
	var far_def: Array[Vector2] = [Vector2(-18.0, 60.0), Vector2(18.0, 60.0)]
	for _i in 180:
		coord.step(STEP, far_def)
		if coord.status == OffenseCoordinator.PlayStatus.HANDOFF_RUNNING and coord.ball_carrier_role == &"HB":
			saw_handoff = true
		if saw_handoff and coord.status == OffenseCoordinator.PlayStatus.LATERAL_RUNNING and coord.ball_carrier_role == &"QB":
			saw_pitch_back = true
		if coord.status == OffenseCoordinator.PlayStatus.PASS_IN_FLIGHT or coord.qb.last_decision == QBAI.Decision.THROW:
			saw_throw = true
			break
	assert_bool(saw_handoff).is_true()
	assert_bool(saw_pitch_back).is_true()
	assert_bool(saw_throw).is_true()


func test_qb_draw_fakes_drop_then_runs_designed_draw_with_avoidance() -> void:
	var play := load(OFFENSE_PLAYS_DIR + "/qb_draw.tres") as Play
	var arena := load(ARENA_7V7) as ArenaData
	var t := _tuning()
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 1)).is_true()
	assert_bool(coord.qb.is_qb_run).is_true()
	coord.snap()

	var start_y := coord.qb.position_yd.y
	var min_y := start_y
	var max_y := start_y
	var saw_scramble := false
	# Place a defender right on the middle draw lane ahead of the LOS so QB must sidestep.
	var defender := Vector2(0.0, 22.0)
	for _i in 90:
		coord.step(STEP, [defender])
		min_y = minf(min_y, coord.qb.position_yd.y)
		max_y = maxf(max_y, coord.qb.position_yd.y)
		if coord.qb.last_decision == QBAI.Decision.SCRAMBLE:
			saw_scramble = true
			assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.QB_SCRAMBLING)
		assert_int(coord.qb.last_decision).is_not_equal(QBAI.Decision.THROW)
		assert_int(coord.qb.last_decision).is_not_equal(QBAI.Decision.THROW_AWAY)
	# First faked backward drop before advancing past LOS.
	assert_float(min_y).is_less(start_y - 1.0)
	assert_bool(saw_scramble).is_true()
	assert_float(max_y).is_greater(20.0 + 1.0)
	assert_float(absf(coord.qb.position_yd.x)).is_greater(0.1)


func test_live_ball_port_tracks_lateral_pitch_in_flight_and_carrier_reacts() -> void:
	var bus := preload("res://scripts/autoload/events.gd").new()
	var arena := load(ARENA_7V7) as ArenaData
	var ball := (load("res://scenes/match/ball.tscn") as PackedScene).instantiate() as Ball
	ball.events = bus
	ball.arena = arena
	ball.team = 0
	ball.human_team = -1
	ball.line_of_scrimmage_z = 0.0
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)

	var qb := BallCatcher.new()
	qb.team = 0
	add_child(qb)
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0.0, 15.0), arena)
	var sl := BallCatcher.new()
	sl.team = 0
	add_child(sl)
	sl.global_position = LiveBallPort.yd_to_world(Vector2(4.0, 13.0), arena)

	var port := LiveBallPort.new(ball, arena, {&"QB": qb, &"SL": sl}, 0, bus)
	port.reset(&"QB")
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(qb)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)

	assert_bool(ball.pitch_designed_toss(sl)).is_true()
	assert_int(ball.state).is_equal(Ball.State.LATERAL)
	assert_bool(port.in_flight).is_true()
	assert_that(port.target_role).is_equal(&"SL")
	assert_float(port.flight_left_s).is_greater(0.0)

	var t := _tuning()
	var ctx := _ctx()
	ctx.ball_in_flight = port.in_flight
	ctx.ball_target_role = port.target_role
	ctx.ball_landing_yd = port.landing_yd
	ctx.ball_time_left_s = port.flight_left_s
	var carrier := CarrierAI.new()
	carrier.role = &"SL"
	carrier.position_yd = Vector2(-2.0, 13.0)
	carrier.speed_yd_s = t.default_player_speed_yd_s
	carrier.waypoints_yd = PackedVector2Array([Vector2(-20.0, 30.0)])
	carrier.step_carrier(STEP, ctx, t)
	assert_int(carrier.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_float(carrier.velocity_yd.x).is_greater(0.0)

	port.disconnect_ball()
	for n: Node in [sl, qb, ball]:
		remove_child(n)
		n.free()
	bus.free()


func test_jet_sweep_designed_toss_stays_legal_and_sl_tracks_and_catches() -> void:
	var bus := preload("res://scripts/autoload/events.gd").new()
	var arena := load(ARENA_7V7) as ArenaData
	var play := load("res://data/plays/offense/jet_sweep.tres") as Play
	var ball := (load("res://scenes/match/ball.tscn") as PackedScene).instantiate() as Ball
	ball.events = bus
	ball.arena = arena
	ball.team = 0
	ball.human_team = -1
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)

	var t := _tuning()
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(play, arena, t, 20.0, 1, 0.0, 1)).is_true()

	var bodies: Dictionary[StringName, CharacterBody3D] = {}
	var catchers: Dictionary[StringName, BallCatcher] = {}
	for role: StringName in coord.brains:
		var body := CharacterBody3D.new()
		var catcher := BallCatcher.new()
		catcher.team = 0
		catcher.catching = 100
		body.add_child(catcher)
		add_child(body)
		body.global_position = LiveBallPort.yd_to_world(coord.brains[role].position_yd, arena)
		bodies[role] = body
		catchers[role] = catcher

	var port := LiveBallPort.new(ball, arena, catchers, 0, bus)
	coord.set_port(port)
	ball.line_of_scrimmage_z = LiveBallPort.yd_to_world(Vector2(0.0, 20.0), arena).z
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(catchers[&"QB"])
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	coord.snap()

	var saw_lateral := false
	var caught_by_sl := false
	var dt := 1.0 / 60.0
	for _i in 180:
		coord.step(dt, [])
		for role: StringName in coord.brains:
			var b: PlayerBrain = coord.brains[role]
			bodies[role].global_position = LiveBallPort.yd_to_world(b.position_yd, arena)
			bodies[role].velocity = LiveBallPort.yd_dir_to_world(b.velocity_yd) * ArenaData.YARDS_TO_METERS
		ball.advance(dt)
		coord._apply_outcomes()
		if ball.state == Ball.State.LATERAL:
			saw_lateral = true
			assert_that(coord.ball_target_role).is_equal(&"SL")
		if saw_lateral and ball.state == Ball.State.HELD and ball.holder == catchers[&"SL"]:
			caught_by_sl = true
			break
		assert_int(coord.status).is_not_equal(OffenseCoordinator.PlayStatus.LOOSE_BALL)
	assert_bool(saw_lateral).is_true()
	assert_bool(caught_by_sl).is_true()

	port.disconnect_ball()
	for role: StringName in bodies:
		remove_child(bodies[role])
		bodies[role].free()
	remove_child(ball)
	ball.free()
	bus.free()
