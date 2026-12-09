# Tests for downfield blocking by route-running receivers (issue #256): once
# another offensive player has the ball and is past the line of scrimmage, a
# ReceiverAI stops running his route and seals the lane for the carrier.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/difficulty/offense_ai_default.tres"
const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const PLAYS_DIR := "res://data/plays/offense"
const STEP := 1.0 / 30.0
const LOS := 20.0


func _tuning() -> OffenseAITuning:
	return (load(TUNING_PATH) as OffenseAITuning).duplicate()


func _ctx(attack_dir := 1) -> OffenseContext:
	var ctx := OffenseContext.new()
	ctx.los_yd = LOS
	ctx.attack_dir = attack_dir
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = 42
	ctx.pass_tuning = load("res://data/rules/pass_tuning.tres")
	ctx.ball_tuning = load("res://data/rules/ball_tuning.tres")
	return ctx


func _receiver(t: OffenseAITuning, pos: Vector2, route: Array[Vector2]) -> ReceiverAI:
	var r := ReceiverAI.new()
	r.role = &"WR1"
	r.position_yd = pos
	r.speed_yd_s = t.default_player_speed_yd_s
	r.waypoints_yd = PackedVector2Array(route)
	return r


## The HB has the ball at carrier_yd; every other field is set for one receiver.
func _carrying(ctx: OffenseContext, carrier_yd: Vector2, defenders: Array[Vector2]) -> void:
	ctx.ball_carrier_role = &"HB"
	ctx.offense_positions = {&"HB": carrier_yd}
	ctx.qb_position_yd = carrier_yd
	ctx.defender_positions = defenders


func test_shipped_downfield_radius_is_wider_than_the_blockers_zone() -> void:
	var t := _tuning()
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.downfield_block_zone_radius_yd).is_greater(t.blocker_zone_radius_yd)


func test_tuning_validate_catches_a_bad_downfield_radius() -> void:
	var t := _tuning()
	t.downfield_block_zone_radius_yd = 0.0
	assert_array(Array(t.validate())).is_not_empty()


func test_a_receiver_keeps_running_his_route_while_the_carrier_is_behind_the_line() -> void:
	var t := _tuning()
	var ctx := _ctx()
	_carrying(ctx, Vector2(0.0, LOS - 2.0), [Vector2(3.0, LOS + 6.0)])
	var r := _receiver(t, Vector2(8.0, LOS), [Vector2(8.0, LOS + 15.0)])
	for i in 30:
		r.step_receiver(STEP, ctx, t)
	assert_bool(r.pivoted_to_block).is_false()
	assert_vector(r.target_rusher_yd).is_equal(Vector2.INF)
	assert_float(r.position_yd.y).is_greater(LOS + 3.0)
	assert_float(r.position_yd.x).is_equal_approx(8.0, 0.01)


func test_a_receiver_pivots_to_block_once_the_carrier_is_past_the_line() -> void:
	var t := _tuning()
	for dir in [1, -1]:
		var ctx := _ctx(dir)
		var defender := Vector2(3.0, LOS + dir * 9.0)
		_carrying(ctx, Vector2(0.0, LOS + dir * 4.0), [defender])
		var r := _receiver(t, Vector2(8.0, LOS + dir * 12.0), [Vector2(8.0, LOS + dir * 30.0)])
		for i in 120:
			r.step_receiver(STEP, ctx, t)
		assert_bool(r.pivoted_to_block).override_failure_message("dir %d: did not pivot" % dir).is_true()
		assert_int(r.current_waypoint).override_failure_message("dir %d: kept running the route" % dir).is_equal(0)
		assert_vector(r.target_rusher_yd).is_equal(defender)
		assert_int(r.state).is_equal(PlayerBrain.State.TACKLE_OR_BLOCK)
		# He is on the defender, a little toward the carrier (the lane seal).
		assert_float(r.position_yd.distance_to(defender)).is_less_equal(
				t.blocker_engage_distance_yd + 0.5)


func test_the_pivot_stays_for_the_rest_of_the_play() -> void:
	var t := _tuning()
	var ctx := _ctx()
	_carrying(ctx, Vector2(0.0, LOS + 4.0), [Vector2(3.0, LOS + 9.0)])
	var defender := Vector2(3.0, LOS + 9.0)
	var r := _receiver(t, Vector2(8.0, LOS + 12.0), [Vector2(8.0, LOS + 30.0)])
	for i in 60:
		r.step_receiver(STEP, ctx, t)
	assert_bool(r.pivoted_to_block).is_true()
	# The carrier is stopped back behind the line, but he stays on his block
	# instead of going back to the route.
	_carrying(ctx, Vector2(0.0, LOS - 1.0), [defender])
	for i in 60:
		r.step_receiver(STEP, ctx, t)
	assert_bool(r.pivoted_to_block).is_true()
	assert_int(r.current_waypoint).is_equal(0)
	assert_float(r.position_yd.distance_to(defender)).is_less_equal(t.blocker_engage_distance_yd + 0.5)


func test_the_ball_carrier_himself_does_not_pivot() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var r := _receiver(t, Vector2(8.0, LOS + 6.0), [Vector2(8.0, LOS + 30.0)])
	ctx.ball_carrier_role = &"WR1"
	ctx.offense_positions = {&"WR1": r.position_yd}
	for i in 30:
		r.step_receiver(STEP, ctx, t)
	assert_bool(r.pivoted_to_block).is_false()
	assert_float((r.position_yd.y - (LOS + 6.0))).is_greater(2.0)


func test_a_pass_thrown_to_a_pivoted_receiver_still_takes_him_to_the_ball() -> void:
	var t := _tuning()
	var ctx := _ctx()
	_carrying(ctx, Vector2(0.0, LOS + 4.0), [Vector2(3.0, LOS + 9.0)])
	var r := _receiver(t, Vector2(8.0, LOS + 12.0), [Vector2(8.0, LOS + 30.0)])
	for i in 5:
		r.step_receiver(STEP, ctx, t)
	assert_bool(r.pivoted_to_block).is_true()
	ctx.ball_carrier_role = &""
	ctx.ball_in_flight = true
	ctx.ball_target_role = &"WR1"
	ctx.ball_landing_yd = Vector2(8.0, LOS + 20.0)
	r.step_receiver(STEP, ctx, t)
	assert_int(r.state).is_equal(PlayerBrain.State.REACT_TO_BALL)


## A receiver starts far from the pack, so he scans wider than a lineman.
func test_a_pivoting_receiver_scans_wider_than_a_blocker() -> void:
	var t := _tuning()
	var ctx := _ctx()
	var defender := Vector2(8.0, LOS + 4.0)
	_carrying(ctx, Vector2(0.0, LOS + 6.0), [defender])
	var spot := Vector2(8.0, LOS + 14.0)
	assert_float(spot.distance_to(defender)).is_greater(t.blocker_zone_radius_yd)
	assert_float(spot.distance_to(defender)).is_less(t.downfield_block_zone_radius_yd)
	var blocker := BlockerAI.new()
	blocker.role = &"SL"
	blocker.position_yd = spot
	blocker.speed_yd_s = t.default_player_speed_yd_s
	blocker.step_blocker(STEP, ctx, t)
	assert_vector(blocker.target_rusher_yd).is_equal(Vector2.INF)
	var r := _receiver(t, spot, [Vector2(8.0, LOS + 30.0)])
	r.step_receiver(STEP, ctx, t)
	assert_vector(r.target_rusher_yd).is_equal(defender)


func test_a_pivoted_receiver_with_no_defender_in_range_guards_ahead_of_the_carrier() -> void:
	var t := _tuning()
	var ctx := _ctx()
	_carrying(ctx, Vector2(0.0, LOS + 4.0), [])
	var r := _receiver(t, Vector2(8.0, LOS + 12.0), [Vector2(8.0, LOS + 30.0)])
	for i in 60:
		r.step_receiver(STEP, ctx, t)
	assert_bool(r.pivoted_to_block).is_true()
	assert_int(r.state).is_equal(PlayerBrain.State.ASSIGNMENT)
	assert_int(r.current_waypoint).is_equal(0)
	assert_float(r.position_yd.y).is_equal_approx(LOS + 4.0 + t.blocker_guard_depth_yd, 0.8)


## The whole coordinator: a pass play with passes off makes the QB scramble.
## Nobody pivots before he crosses the line; the receivers do after.
func test_receivers_pivot_after_a_qb_scramble_crosses_the_line() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	for dir in [1, -1]:
		var t := _tuning()
		var coord := OffenseCoordinator.new()
		coord.passes_disabled = true
		var play: Play = load(PLAYS_DIR.path_join("curl_flat.tres"))
		assert_bool(coord.setup(play, arena, t, LOS, dir, 0.0, 7)).is_true()
		coord.snap()
		var pivoted_roles := {}
		for i in 360:
			coord.step(STEP, [])
			for role: StringName in coord.brains:
				var r := coord.brains[role] as ReceiverAI
				if r == null or not r.pivoted_to_block or pivoted_roles.has(role):
					continue
				pivoted_roles[role] = true
				var carrier: PlayerBrain = coord.brains.get(coord.ball_carrier_role)
				assert_object(carrier).override_failure_message(
						"%s pivoted with no carrier" % role).is_not_null()
				assert_float((carrier.position_yd.y - LOS) * dir).override_failure_message(
						"%s pivoted before the carrier crossed the line" % role).is_greater(0.0)
		assert_int(pivoted_roles.size()).override_failure_message(
				"no receiver pivoted (attack dir %d)" % dir).is_greater(0)
