# Tests for the scramble-drill "Get Open" behaviour (issue #474): scripts/ai/offense/
# scramble_drill.gd, scramble_drill_tuning.gd and the hook in receiver_ai.gd.
extends GdUnitTestSuite

const DRILL_PATH := "res://data/difficulty/scramble_drill_default.tres"
const OFFENSE_PATH := "res://data/difficulty/offense_ai_default.tres"
const STEP := 1.0 / 30.0


func _drill() -> ScrambleDrillTuning:
	return (load(DRILL_PATH) as ScrambleDrillTuning).duplicate() as ScrambleDrillTuning


func _offense(drill: ScrambleDrillTuning = null) -> OffenseAITuning:
	var t := (load(OFFENSE_PATH) as OffenseAITuning).duplicate() as OffenseAITuning
	t.qb_rollout_chance = 0.0
	t.scramble_drill = drill
	return t


## A 7v7-ish field: LOS at 20 yd attacking up the field, the QB scrambling right.
func _ctx() -> OffenseContext:
	var ctx := OffenseContext.new()
	ctx.los_yd = 20.0
	ctx.attack_dir = 1
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.qb_role = &"QB"
	ctx.qb_position_yd = Vector2(0.0, 16.0)
	ctx.ball_carrier_role = &"QB"
	ctx.qb_scrambling = true
	ctx.offense_positions[&"QB"] = ctx.qb_position_yd
	ctx.offense_velocities[&"QB"] = Vector2(4.0, 0.0)
	return ctx


func _receiver(pos: Vector2, t: OffenseAITuning) -> ReceiverAI:
	var r := ReceiverAI.new()
	r.role = &"WR1"
	r.position_yd = pos
	r.speed_yd_s = t.default_player_speed_yd_s
	r.waypoints_yd = PackedVector2Array([pos])
	return r


func test_shipped_tuning_is_valid_attached_and_off_by_default_in_the_script() -> void:
	assert_array(Array((load(DRILL_PATH) as ScrambleDrillTuning).validate())).is_empty()
	assert_object((load(OFFENSE_PATH) as OffenseAITuning).scramble_drill).is_not_null()
	assert_bool(ScrambleDrillTuning.new().enabled).is_false()
	assert_array(Array(ScrambleDrillTuning.new().validate())).is_empty()


func test_bad_values_are_reported() -> void:
	var t := _drill()
	t.reach_yd = 0.0
	t.candidate_count = 2
	t.awareness_scale = 1.5
	t.open_weight = 0.0
	t.qb_move_weight = 0.0
	t.sideline_weight = 0.0
	assert_int(t.validate().size()).is_equal(4)
	var o := _offense(t)
	assert_array(Array(o.validate())).is_not_empty()


func test_awareness_speeds_up_the_reaction() -> void:
	var t := _drill()
	assert_float(t.reaction_for(50.0)).is_equal_approx(t.reaction_s, 0.0001)
	assert_float(t.reaction_for(100.0)).is_less(t.reaction_for(50.0))
	assert_float(t.reaction_for(0.0)).is_greater(t.reaction_for(50.0))
	t.reaction_s = 0.01
	assert_float(t.reaction_for(100.0)).is_greater_equal(0.05)


func test_the_drill_runs_only_when_on_and_the_ball_is_still_the_qbs() -> void:
	var o := _offense(_drill())
	var ctx := _ctx()
	assert_bool(ScrambleDrill.should_run(ctx, o, false)).is_true()
	# Route over, QB not scrambling: still runs.
	ctx.qb_scrambling = false
	assert_bool(ScrambleDrill.should_run(ctx, o, false)).is_false()
	assert_bool(ScrambleDrill.should_run(ctx, o, true)).is_true()
	# Not while a pass is in the air, on a run try, or once somebody else has the ball.
	ctx.ball_in_flight = true
	assert_bool(ScrambleDrill.should_run(ctx, o, true)).is_false()
	ctx.ball_in_flight = false
	ctx.passes_disabled = true
	assert_bool(ScrambleDrill.should_run(ctx, o, true)).is_false()
	ctx.passes_disabled = false
	ctx.ball_carrier_role = &"HB"
	assert_bool(ScrambleDrill.should_run(ctx, o, true)).is_false()
	# Off, or no tuning at all.
	ctx.ball_carrier_role = &"QB"
	var off := _drill()
	off.enabled = false
	assert_bool(ScrambleDrill.should_run(ctx, _offense(off), true)).is_false()
	assert_bool(ScrambleDrill.should_run(ctx, _offense(null), true)).is_false()


func test_a_target_stays_in_bounds_even_at_the_sideline() -> void:
	var t := _drill()
	var ctx := _ctx()
	for x in [-21.0, -19.0, 0.0, 19.0, 21.0]:
		for y in [12.0, 30.0, 88.0]:
			var spot := ScrambleDrill.pick_target(Vector2(x, y), ctx, t)
			assert_float(absf(spot.x)).is_less_equal(ctx.half_width_yd - t.sideline_margin_yd + 0.0001)
			assert_float(spot.y).is_between(-ctx.end_zone_depth_yd, ctx.field_length_yd + ctx.end_zone_depth_yd)


func test_a_target_and_its_run_avoid_a_nearby_defender() -> void:
	var t := _drill()
	var ctx := _ctx()
	var from := Vector2(8.0, 32.0)
	# A defender right on top of the receiver's inside path.
	ctx.defender_positions = [Vector2(5.0, 32.0)] as Array[Vector2]
	var spot := ScrambleDrill.pick_target(from, ctx, t)
	assert_float(ScrambleDrill._nearest_defender_to_path(from, spot, ctx.defender_positions)) \
			.is_greater_equal(t.defender_clearance_yd)


func test_a_deep_receiver_crosses_against_the_qbs_run_and_a_short_one_mirrors_it() -> void:
	var t := _drill()
	t.sideline_weight = 0.0
	var ctx := _ctx()
	# QB runs right (+x).
	var deep := ScrambleDrill.pick_target(Vector2(0.0, 32.0), ctx, t)
	assert_float(deep.x).is_less(0.0)
	var short := ScrambleDrill.pick_target(Vector2(0.0, 22.0), ctx, t)
	assert_float(short.x).is_greater(0.0)
	# The QB runs left: both flip.
	ctx.offense_velocities[&"QB"] = Vector2(-4.0, 0.0)
	assert_float(ScrambleDrill.pick_target(Vector2(0.0, 32.0), ctx, t).x).is_greater(0.0)
	assert_float(ScrambleDrill.pick_target(Vector2(0.0, 22.0), ctx, t).x).is_less(0.0)


func test_a_short_receiver_stays_near_the_qb() -> void:
	var t := _drill()
	var ctx := _ctx()
	var spot := ScrambleDrill.pick_target(Vector2(0.0, 22.0), ctx, t)
	assert_float(spot.distance_to(ctx.qb_position_yd)).is_less_equal(t.qb_tether_yd)


func test_a_deep_receiver_works_back_toward_the_nearer_sideline() -> void:
	var t := _drill()
	t.qb_move_weight = 0.0
	var ctx := _ctx()
	ctx.offense_velocities[&"QB"] = Vector2.ZERO
	assert_float(ScrambleDrill.pick_target(Vector2(10.0, 34.0), ctx, t).x).is_greater(10.0)
	assert_float(ScrambleDrill.pick_target(Vector2(-10.0, 34.0), ctx, t).x).is_less(-10.0)


func test_a_receiver_on_a_finished_route_moves_to_open_space_with_the_drill_on() -> void:
	var o := _offense(_drill())
	var ctx := _ctx()
	ctx.qb_scrambling = false
	var rec := _receiver(Vector2(6.0, 30.0), o)
	var start := rec.position_yd
	for i in 60:
		ctx.elapsed_s += STEP
		rec.step_receiver(STEP, ctx, o)
	assert_bool(rec.route_complete).is_true()
	assert_float(rec.position_yd.distance_to(start)).is_greater(1.0)
	assert_float(absf(rec.position_yd.x)).is_less_equal(ctx.half_width_yd)


func test_the_drill_starts_mid_route_when_the_qb_scrambles() -> void:
	var o := _offense(_drill())
	var ctx := _ctx()
	var rec := _receiver(Vector2(6.0, 24.0), o)
	rec.waypoints_yd = PackedVector2Array([Vector2(6.0, 40.0)])
	for i in 15:
		ctx.elapsed_s += STEP
		rec.step_receiver(STEP, ctx, o)
	assert_bool(rec.drill_target_yd != Vector2.INF or rec.position_yd != Vector2(6.0, 24.0)).is_true()
	assert_int(rec.current_waypoint).is_equal(0)


func test_with_the_drill_off_nothing_changes() -> void:
	var off := _offense(null)
	var ctx := _ctx()
	var rec := _receiver(Vector2(6.0, 24.0), off)
	rec.waypoints_yd = PackedVector2Array([Vector2(6.0, 40.0)])
	for i in 15:
		ctx.elapsed_s += STEP
		rec.step_receiver(STEP, ctx, off)
	# Still running his route straight up the field.
	assert_float(rec.position_yd.x).is_equal_approx(6.0, 0.0001)
	assert_float(rec.position_yd.y).is_greater(24.0)
	assert_object(rec.drill_target_yd).is_equal(Vector2.INF)


func test_a_pass_in_the_air_or_a_run_past_the_line_still_overrides_the_drill() -> void:
	var o := _offense(_drill())
	var ctx := _ctx()
	ctx.ball_carrier_role = &"QB"
	ctx.offense_positions[&"QB"] = Vector2(0.0, 26.0)
	ctx.qb_position_yd = Vector2(0.0, 26.0)
	var rec := _receiver(Vector2(6.0, 30.0), o)
	rec.step_receiver(STEP, ctx, o)
	# The QB is past the line with the ball: he pivots to block, not to get open.
	assert_bool(rec.pivoted_to_block).is_true()
	assert_object(rec.drill_target_yd).is_equal(Vector2.INF)
