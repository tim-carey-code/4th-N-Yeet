# Tests for the defensive Player AI v0 (issue #25): pursuit angles, reaction
# delay, man and zone coverage with handoffs, blitz, tackle choice, and every
# starter defensive play against the offense AI (#24) through AIPlayHarness.
extends GdUnitTestSuite

const STEP := 1.0 / 30.0
const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const ARENA_11V11 := "res://data/arenas/standard_11v11.tres"
const DEFENSE_TUNING := "res://data/difficulty/defense_ai_default.tres"
const OFFENSE_TUNING := "res://data/difficulty/offense_ai_default.tres"


func _tuning() -> DefenseAITuning:
	return (load(DEFENSE_TUNING) as DefenseAITuning).duplicate()


## A context with the offense attacking +y from los 25 and one offensive player.
func _ctx(positions: Dictionary[StringName, Vector2] = {}) -> DefenseContext:
	var ctx := DefenseContext.new()
	ctx.los_yd = 25.0
	ctx.offense_attack_dir = 1
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.step_s = STEP
	ctx.qb_role = &"QB"
	for role: StringName in positions:
		ctx.offense_positions[role] = positions[role]
		ctx.offense_velocities[role] = Vector2.ZERO
		if role != &"QB":
			ctx.eligible_roles.append(role)
	return ctx


## Moves one offensive player and records the step for reaction delays.
func _move(ctx: DefenseContext, role: StringName, pos: Vector2) -> void:
	var prev: Vector2 = ctx.offense_positions.get(role, pos)
	ctx.offense_positions[role] = pos
	ctx.offense_velocities[role] = (pos - prev) / STEP
	if not ctx.tracks.has(role):
		ctx.tracks[role] = DelayedTrack.new()
	ctx.tracks[role].push(ctx.time_s, pos)


func _defender(script: GDScript, pos: Vector2, speed := 8.5) -> DefenderAI:
	var d: DefenderAI = script.new()
	d.role = &"D"
	d.position_yd = pos
	d.speed_yd_s = speed
	d.state = PlayerBrain.State.ASSIGNMENT
	return d


# --- Data ---

func test_default_tuning_validates_and_uses_gdd_pro_values() -> void:
	var t := _tuning()
	assert_array(Array(t.validate())).is_empty()
	# GDD 07 difficulty table, Pro column.
	assert_float(t.reaction_delay_s).is_equal_approx(0.30, 0.0001)
	assert_float(t.pursuit_angle_quality).is_equal_approx(0.7, 0.0001)


func test_validate_catches_bad_values() -> void:
	var t := _tuning()
	t.dive_range_yd = t.wrap_range_yd - 0.1
	t.zone_release_yd = t.zone_radius_yd - 1.0
	t.reaction_delay_s = -0.1
	t.big_hit_min_rating = 120.0
	assert_int(t.validate().size()).is_equal(4)
	assert_array(Array(DefenseAITuning.new().validate())).is_not_empty()


func test_validate_catches_negative_contact_overlap_and_grace() -> void:
	var t := _tuning()
	t.contact_overlap_yd = -0.01
	t.contact_grace_s = -0.01
	t.human_overlap_yd = -0.01
	var errors := t.validate()
	assert_int(errors.size()).is_equal(3)


# --- Pursuit ---

func test_intercept_point_leads_a_crossing_carrier() -> void:
	var carrier := Vector2(10, 0)
	var vel := Vector2(0, 5)
	var p := Pursuit.intercept_point(Vector2.ZERO, 10.0, carrier, vel, 1.0, 5.0)
	var t := Pursuit.intercept_time(Vector2.ZERO, 10.0, carrier, vel, 5.0)
	assert_float(p.y).is_greater(0.0)
	assert_vector(p).is_equal_approx(carrier + vel * t, Vector2(0.001, 0.001))
	# The pursuer and the carrier get there at the same time.
	assert_float(p.length()).is_equal_approx(10.0 * t, 0.001)


func test_quality_zero_chases_the_current_spot_and_quality_blends() -> void:
	var carrier := Vector2(10, 0)
	var vel := Vector2(0, 5)
	assert_vector(Pursuit.intercept_point(Vector2.ZERO, 10.0, carrier, vel, 0.0, 5.0)).is_equal(carrier)
	var full := Pursuit.intercept_point(Vector2.ZERO, 10.0, carrier, vel, 1.0, 5.0)
	var half := Pursuit.intercept_point(Vector2.ZERO, 10.0, carrier, vel, 0.5, 5.0)
	assert_vector(half).is_equal_approx(carrier.lerp(full, 0.5), Vector2(0.001, 0.001))


func test_a_carrier_who_cant_be_caught_is_led_by_the_lookahead() -> void:
	# Running straight away, faster than the pursuer.
	var t := Pursuit.intercept_time(Vector2.ZERO, 5.0, Vector2(0, 5), Vector2(0, 8), 2.0)
	assert_float(t).is_equal(2.0)
	assert_vector(Pursuit.intercept_point(Vector2.ZERO, 5.0, Vector2(0, 5), Vector2(0, 8), 1.0, 2.0)) \
		.is_equal_approx(Vector2(0, 21), Vector2(0.001, 0.001))


func test_intercept_aim_catches_a_crossing_carrier_sooner_than_chasing() -> void:
	var steps := []
	for quality in [1.0, 0.0]:
		var d := _defender(DefenderAI, Vector2(0, 30))
		var carrier := Vector2(-15, 20)
		var vel := Vector2(7, 0)
		var n := 0
		while d.position_yd.distance_to(carrier) > 1.0 and n < 600:
			d.steer_toward(Pursuit.intercept_point(d.position_yd, d.speed_yd_s, carrier, vel, quality, 3.0), STEP, 0.0)
			carrier += vel * STEP
			n += 1
		steps.append(n)
	assert_int(steps[0]).is_less(600)
	assert_int(steps[0]).is_less(steps[1])


func test_defenders_pursue_after_the_reaction_delay() -> void:
	var t := _tuning()
	var ctx := _ctx({&"HB": Vector2(0, 22)})
	var d := _defender(ZoneAI, Vector2(0, 32))
	(d as ZoneAI).landmark_yd = Vector2(0, 32)
	ctx.carrier_role = &"HB"
	ctx.is_run = true
	ctx.run_started_s = 0.0
	var pursued_at := -1.0
	for i in 30:
		ctx.time_s = i * STEP
		_move(ctx, &"HB", Vector2(0, 22 + i * STEP * 6.0))
		d.step_defender(STEP, ctx, t)
		if d.state == PlayerBrain.State.PURSUE:
			pursued_at = ctx.time_s
			break
	assert_float(pursued_at).is_equal_approx(t.reaction_delay_s, STEP)


# --- Man coverage and the reaction delay ---

## Runs a receiver straight up, cuts him hard right, and returns how long after
## the cut the man defender starts moving right.
func _man_reaction_after_cut(t: DefenseAITuning) -> float:
	var ctx := _ctx({&"WR1": Vector2(0, 30)})
	var d := _defender(ManCoverageAI, Vector2(0, 31), 20.0)
	(d as ManCoverageAI).target_role = &"WR1"
	var rec := Vector2(0, 30)
	var cut_at := 0.5
	for i in 60:
		ctx.time_s = i * STEP
		rec += (Vector2(0, 6) if ctx.time_s < cut_at else Vector2(6, 0)) * STEP
		_move(ctx, &"WR1", rec)
		d.step_defender(STEP, ctx, t)
		if ctx.time_s >= cut_at and d.velocity_yd.x > 1.0:
			return ctx.time_s - cut_at
	return INF


func test_man_coverage_reacts_to_a_cut_after_the_reaction_delay() -> void:
	var t := _tuning()
	assert_float(_man_reaction_after_cut(t)).is_equal_approx(t.reaction_delay_s, STEP * 1.5)
	# A harder difficulty is just different data.
	t.reaction_delay_s = 0.12
	assert_float(_man_reaction_after_cut(t)).is_equal_approx(0.12, STEP * 1.5)


func test_man_coverage_trails_his_receiver_on_the_goal_side() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(10, 30), &"WR2": Vector2(-10, 30)})
	var d := _defender(ManCoverageAI, Vector2(0, 32))
	(d as ManCoverageAI).target_role = &"WR1"
	for i in 90:
		ctx.time_s = i * STEP
		d.step_defender(STEP, ctx, t)
	assert_vector(d.position_yd).is_equal_approx(Vector2(10, 30 + t.man_trail_yd), Vector2(0.01, 0.01))


func test_man_defender_whose_role_is_missing_takes_nearest_uncovered_receiver() -> void:
	var h := _harness("res://data/plays/offense/slant_flat.tres", "res://data/plays/defense/cover_1_man.tres")
	var targets: Array[StringName] = []
	for b in h.defense.brains:
		if b is ManCoverageAI:
			var target := (b as ManCoverageAI).target_role
			assert_bool(h.offense.brains.has(target)).override_failure_message(
				"%s covers %s, who isn't on the field" % [b.role, target]).is_true()
			assert_bool(targets.has(target)).is_false()
			targets.append(target)
	# A play whose man target isn't in the offense gets the nearest open receiver.
	var play: Play = (load("res://data/plays/defense/cover_1_man.tres") as Play).duplicate(true)
	for a in play.assignments:
		if a.kind == PlayAssignment.Kind.MAN and a.target_role == &"HB":
			a.target_role = &"TE"
	var coord := DefenseCoordinator.new()
	assert_bool(coord.setup(play, load(ARENA_7V7), _tuning(), 25.0)).is_true()
	coord.match_up(h.offense)
	for b in coord.brains:
		if b is ManCoverageAI:
			assert_bool(h.offense.brains.has((b as ManCoverageAI).target_role)).is_true()


func test_man_defenders_cover_the_receiver_on_their_side() -> void:
	# Formation x runs toward each team's own right, so the data's CB1-on-WR1
	# would cross the field; match_up pairs by side.
	for path in ["res://data/plays/defense/cover_1_man.tres", "res://data/plays/defense/cover_0_all_out.tres"]:
		for dir in [1, -1]:
			var h := AIPlayHarness.new()
			assert_bool(h.setup(load("res://data/plays/offense/four_verts.tres"), load(path), load(ARENA_7V7),
				(load(OFFENSE_TUNING) as OffenseAITuning).duplicate(), _tuning(), 40.0, dir)).is_true()
			var covered: Array[StringName] = []
			for b in h.defense.brains:
				if not b is ManCoverageAI:
					continue
				var target := (b as ManCoverageAI).target_role
				covered.append(target)
				var rec := h.offense.brains[target].position_yd
				# Same side of the ball (or a receiver lined up on it).
				assert_bool(signf(rec.x) == signf(b.position_yd.x) or absf(rec.x) < 1.0 or absf(b.position_yd.x) < 1.0) \
					.override_failure_message("%s %s at %s covers %s at %s" % [path, b.role, b.position_yd, target, rec]).is_true()
			# The same receivers the play data names are still covered.
			var data_targets: Array[StringName] = []
			for a in (load(path) as Play).assignments:
				if a.kind == PlayAssignment.Kind.MAN:
					data_targets.append(a.target_role)
			assert_array(covered).contains_exactly_in_any_order(data_targets)


func _mean_man_separation(path: String, use_data_targets: bool) -> float:
	var h := _harness("res://data/plays/offense/four_verts.tres", path)
	if use_data_targets:
		# Undo match_up's side pairing: the targets exactly as the play data names them.
		var play: Play = load(path)
		for brain in h.defense.brains:
			if brain is ManCoverageAI:
				(brain as ManCoverageAI).target_role = play.assignment_for(brain.role).target_role
	h.offense.snap()
	h.defense.snap()
	var total := 0.0
	var n := 0
	while not h.offense.ball_in_flight and h.offense.status not in OffenseCoordinator.TERMINAL and n < 300:
		h.offense.step(STEP, h.defense.defender_positions())
		h.defense.step(STEP, h.offense)
		for brain in h.defense.brains:
			if brain is ManCoverageAI:
				total += brain.position_yd.distance_to(h.offense.brains[(brain as ManCoverageAI).target_role].position_yd)
				n += 1
	assert_int(n).is_greater(0)
	return total / n


func test_side_pairing_keeps_man_coverage_closer_than_crossing_the_field() -> void:
	for path in ["res://data/plays/defense/cover_1_man.tres", "res://data/plays/defense/cover_0_all_out.tres"]:
		var paired := _mean_man_separation(path, false)
		var crossed := _mean_man_separation(path, true)
		assert_float(paired).override_failure_message("%s: %.1f yd paired vs %.1f crossed" % [path, paired, crossed]) \
			.is_less(crossed - 3.0)


# --- Zone coverage and handoffs ---

func test_zone_drops_to_its_landmark() -> void:
	var t := _tuning()
	var ctx := _ctx({})
	var z := _defender(ZoneAI, Vector2(0, 30)) as ZoneAI
	z.landmark_yd = Vector2(8, 40)
	for i in 120:
		z.step_defender(STEP, ctx, t)
	assert_bool(z.reached_landmark).is_true()
	assert_float(z.position_yd.distance_to(z.landmark_yd)).is_less_equal(t.arrival_yd)


func test_zone_takes_the_most_dangerous_receiver_in_his_area() -> void:
	var t := _tuning()
	# Both inside the zone; WR2 is deeper past the line.
	var ctx := _ctx({&"WR1": Vector2(2, 32), &"WR2": Vector2(-2, 38), &"WR3": Vector2(18, 45)})
	var z := _defender(ZoneAI, Vector2(0, 35)) as ZoneAI
	z.landmark_yd = Vector2(0, 35)
	z.reached_landmark = true
	z.update_coverage(ctx, t)
	assert_str(String(z.covering_role)).is_equal("WR2")


func test_zone_hands_off_a_receiver_who_leaves_and_picks_up_the_next() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(0, 38), &"WR2": Vector2(-15, 30)})
	var z := _defender(ZoneAI, Vector2(0, 35)) as ZoneAI
	z.landmark_yd = Vector2(0, 35)
	z.reached_landmark = true
	z.update_coverage(ctx, t)
	assert_str(String(z.covering_role)).is_equal("WR1")
	# Still in the release radius: he stays on him.
	_move(ctx, &"WR1", Vector2(0, 35 + t.zone_release_yd - 0.5))
	z.update_coverage(ctx, t)
	assert_str(String(z.covering_role)).is_equal("WR1")
	# WR1 leaves the zone: handed off. Nobody else is in the area.
	_move(ctx, &"WR1", Vector2(0, 35 + t.zone_release_yd + 1.0))
	z.update_coverage(ctx, t)
	assert_str(String(z.covering_role)).is_equal("")
	assert_array(z.handed_off).contains_exactly([&"WR1"])
	# WR2 crosses into the zone: picked up.
	_move(ctx, &"WR2", Vector2(-3, 34))
	z.update_coverage(ctx, t)
	assert_str(String(z.covering_role)).is_equal("WR2")


func test_zone_goes_for_a_ball_thrown_into_his_area() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(5, 45)})
	var z := _defender(ZoneAI, Vector2(0, 40)) as ZoneAI
	z.landmark_yd = Vector2(0, 40)
	z.reached_landmark = true
	ctx.ball_in_flight = true
	ctx.time_s = 1.0
	ctx.ball_landing_yd = Vector2(4, 44)
	z.step_defender(STEP, ctx, t)
	assert_int(z.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	ctx.ball_landing_yd = Vector2(0, 40 + t.coverage_ball_break_radius_yd + 5.0)
	z.step_defender(STEP, ctx, t)
	assert_int(z.state).is_equal(PlayerBrain.State.ASSIGNMENT)


# --- Coverage breaks on the ball (#264) ---

func _in_flight(ctx: DefenseContext, landing: Vector2, target := &"") -> void:
	ctx.ball_in_flight = true
	ctx.ball_thrown_s = ctx.time_s
	ctx.ball_landing_yd = landing
	ctx.ball_target_role = target


func test_coverage_waits_for_the_reaction_delay_before_breaking_on_the_ball() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(0, 55)})
	var m := _defender(ManCoverageAI, Vector2(0, 53)) as ManCoverageAI
	m.target_role = &"WR1"
	_in_flight(ctx, Vector2(0, 53 + t.ball_attack_radius_yd + 8.0), &"WR2")
	m.step_defender(STEP, ctx, t)
	assert_int(m.state).is_equal(PlayerBrain.State.ASSIGNMENT)
	ctx.time_s += t.reaction_delay_s
	m.step_defender(STEP, ctx, t)
	assert_int(m.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_float(m.aim_yd.distance_to(ctx.ball_landing_yd)).is_less(0.01)


func test_man_defender_breaks_at_once_when_his_receiver_is_the_target() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(0, 55)})
	var m := _defender(ManCoverageAI, Vector2(0, 53)) as ManCoverageAI
	m.target_role = &"WR1"
	_in_flight(ctx, Vector2(0, 62), &"WR1")
	m.step_defender(STEP, ctx, t)
	assert_int(m.state).is_equal(PlayerBrain.State.REACT_TO_BALL)


func test_defender_near_the_landing_spot_still_breaks_at_once() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(0, 55)})
	var z := _defender(ZoneAI, Vector2(0, 50)) as ZoneAI
	z.landmark_yd = Vector2(0, 50)
	z.reached_landmark = true
	_in_flight(ctx, Vector2(0, 50 + t.ball_attack_radius_yd - 2.0))
	z.step_defender(STEP, ctx, t)
	assert_int(z.state).is_equal(PlayerBrain.State.REACT_TO_BALL)


func test_man_defender_breaks_on_a_deep_throw_past_the_old_radius() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(10, 40), &"WR2": Vector2(0, 55)})
	var m := _defender(ManCoverageAI, Vector2(10, 38)) as ManCoverageAI
	m.target_role = &"WR1"
	_in_flight(ctx, Vector2(0, 55), &"WR2")
	ctx.time_s += 1.0
	assert_float(m.position_yd.distance_to(ctx.ball_landing_yd)).is_greater(t.ball_attack_radius_yd)
	m.step_defender(STEP, ctx, t)
	assert_int(m.state).is_equal(PlayerBrain.State.REACT_TO_BALL)


func test_zone_defender_breaks_on_a_deep_throw_into_his_zone() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(0, 62)})
	var z := _defender(ZoneAI, Vector2(0, 40)) as ZoneAI
	z.landmark_yd = Vector2(0, 60)
	z.reached_landmark = true
	_in_flight(ctx, Vector2(3, 64))
	assert_float(z.position_yd.distance_to(ctx.ball_landing_yd)).is_greater(t.ball_attack_radius_yd)
	z.step_defender(STEP, ctx, t)
	assert_int(z.state).is_equal(PlayerBrain.State.ASSIGNMENT)
	ctx.time_s += t.reaction_delay_s
	z.step_defender(STEP, ctx, t)
	assert_int(z.state).is_equal(PlayerBrain.State.REACT_TO_BALL)


func test_zone_defender_breaks_when_the_ball_goes_to_his_receiver() -> void:
	var t := _tuning()
	var ctx := _ctx({&"WR1": Vector2(0, 45)})
	var z := _defender(ZoneAI, Vector2(0, 40)) as ZoneAI
	z.landmark_yd = Vector2(0, 40)
	z.reached_landmark = true
	z.covering_role = &"WR1"
	_in_flight(ctx, Vector2(0, 40 + t.coverage_ball_break_radius_yd + 20.0), &"WR1")
	ctx.time_s += 1.0
	z.step_defender(STEP, ctx, t)
	assert_int(z.state).is_equal(PlayerBrain.State.REACT_TO_BALL)


func test_blitzer_keeps_the_short_ball_attack_radius() -> void:
	var t := _tuning()
	var ctx := _ctx({&"QB": Vector2(0, 20)})
	var b := _defender(BlitzAI, Vector2(5, 26)) as BlitzAI
	_in_flight(ctx, Vector2(5, 26 + t.ball_attack_radius_yd + 5.0))
	ctx.time_s += 1.0
	assert_bool(b._goes_for_ball(ctx, t)).is_false()


func test_validate_rejects_a_coverage_break_radius_under_the_ball_attack_radius() -> void:
	var t := _tuning()
	t.coverage_ball_break_radius_yd = t.ball_attack_radius_yd - 1.0
	assert_int(t.validate().size()).is_equal(1)


# --- Blitz ---

func test_blitz_runs_his_path_then_closes_on_the_qb() -> void:
	var t := _tuning()
	var ctx := _ctx({&"QB": Vector2(0, 20)})
	var b := _defender(BlitzAI, Vector2(5, 26)) as BlitzAI
	b.waypoints_yd = PackedVector2Array([Vector2(4, 24)])
	for i in 15:
		b.step_defender(STEP, ctx, t)
	assert_int(b.current_waypoint).is_equal(1)
	var before := b.position_yd.distance_to(Vector2(0, 20))
	for i in 10:
		b.step_defender(STEP, ctx, t)
	assert_float(b.position_yd.distance_to(Vector2(0, 20))).is_less(before)


## Defenders lead the carrier (#228).

func test_blitzer_rushing_a_rolling_qb_aims_ahead_of_him() -> void:
	var t := _tuning()
	var ctx := _ctx({&"QB": Vector2(0, 20)})
	ctx.offense_velocities[&"QB"] = Vector2(6, 0)
	var b := _defender(BlitzAI, Vector2(0, 32)) as BlitzAI
	b.step_defender(STEP, ctx, t)
	# Not at the QB's spot: out in front of him along his velocity.
	assert_float(b.aim_yd.x).is_greater(1.0)
	assert_float(b.aim_yd.y).is_equal_approx(20.0, 0.5)
	assert_float(b.velocity_yd.x).is_greater(0.0)


func test_blitzer_leads_the_qb_from_the_tracked_path_too() -> void:
	var t := _tuning()
	var ctx := _ctx({&"QB": Vector2(0, 20)})
	var b := _defender(BlitzAI, Vector2(0, 32)) as BlitzAI
	var qb := Vector2(0, 20)
	for i in 30:
		ctx.time_s = i * STEP
		qb += Vector2(-6, 0) * STEP
		_move(ctx, &"QB", qb)
	b.step_defender(STEP, ctx, t)
	assert_float(b.aim_yd.x).is_less(qb.x)


func _pursue_steps(quality: float, lead: bool) -> int:
	var t := _tuning()
	t.pursuit_angle_quality = quality
	var ctx := _ctx({&"HB": Vector2(-15, 20)})
	ctx.carrier_role = &"HB"
	ctx.is_run = true
	ctx.run_started_s = 0.0
	var d := _defender(ZoneAI, Vector2(0, 32))
	(d as ZoneAI).landmark_yd = Vector2(0, 32)
	var carrier := Vector2(-15, 20)
	var vel := Vector2(7, 0)
	var n := 0
	while d.position_yd.distance_to(carrier) > 1.0 and n < 600:
		ctx.time_s = n * STEP
		_move(ctx, &"HB", carrier)
		if lead:
			d.step_defender(STEP, ctx, t)
		else:
			# Tail chase: straight at where the carrier is.
			d.steer_toward(carrier, STEP, 0.0)
		carrier += vel * STEP
		n += 1
	return n


func test_pursuers_cut_off_a_laterally_sprinting_carrier_sooner_than_tail_chasing() -> void:
	var led := _pursue_steps(0.7, true)
	var chased := _pursue_steps(0.7, false)
	assert_int(led).is_less(600)
	assert_int(led).override_failure_message("led %d steps, tail chase %d" % [led, chased]).is_less(chased)


func test_pursuit_aim_is_ahead_of_the_carrier_and_better_quality_leads_more() -> void:
	var aims := []
	for quality in [0.5, 1.0]:
		var t := _tuning()
		t.pursuit_angle_quality = quality
		var ctx := _ctx({&"HB": Vector2(-10, 20)})
		ctx.carrier_role = &"HB"
		ctx.is_run = true
		var d := _defender(ZoneAI, Vector2(0, 32))
		(d as ZoneAI).landmark_yd = Vector2(0, 32)
		var carrier := Vector2(-10, 20)
		for i in 30:
			ctx.time_s = i * STEP
			carrier += Vector2(7, 0) * STEP
			_move(ctx, &"HB", carrier)
		d.step_defender(STEP, ctx, t)
		assert_int(d.state).is_equal(PlayerBrain.State.PURSUE)
		assert_float(d.aim_yd.x).is_greater(carrier.x)
		aims.append(d.aim_yd.x)
	# The tiers stay distinct: Legend leads him further than Rookie.
	assert_float(aims[1]).is_greater(aims[0])


func test_a_led_aim_stays_inside_the_walls() -> void:
	var t := _tuning()
	var ctx := _ctx({&"HB": Vector2(19, 20)})
	ctx.carrier_role = &"HB"
	ctx.is_run = true
	var d := _defender(ZoneAI, Vector2(0, 32))
	(d as ZoneAI).landmark_yd = Vector2(0, 32)
	var carrier := Vector2(15, 20)
	for i in 30:
		ctx.time_s = i * STEP
		carrier += Vector2(7, 0) * STEP
		_move(ctx, &"HB", carrier)
	d.step_defender(STEP, ctx, t)
	assert_float(absf(d.aim_yd.x)).is_less_equal(ctx.half_width_yd)


# --- Tackle choice ---

func test_tackle_choice_comes_from_distance_rating_and_data() -> void:
	var t := _tuning()
	var near := t.wrap_range_yd * 0.5
	var mid := (t.wrap_range_yd + t.dive_range_yd) / 2.0
	# Close with the edge and the rating: big hit. Without either: wrap.
	assert_int(DefenseCoordinator.choose_tackle(near, 5.0, 0.5, 90.0, t)).is_equal(Tackle.Attempt.BIG_HIT)
	assert_int(DefenseCoordinator.choose_tackle(near, 5.0, -0.5, 90.0, t)).is_equal(Tackle.Attempt.WRAP)
	assert_int(DefenseCoordinator.choose_tackle(near, 5.0, 0.5, 40.0, t)).is_equal(Tackle.Attempt.WRAP)
	# Just out of reach and not closing: dive. Still closing: keep running.
	assert_int(DefenseCoordinator.choose_tackle(mid, 0.0, 0.0, 50.0, t)).is_equal(Tackle.Attempt.DIVE)
	assert_int(DefenseCoordinator.choose_tackle(mid, 5.0, 0.0, 50.0, t)).is_equal(-1)
	assert_int(DefenseCoordinator.choose_tackle(t.dive_range_yd + 1.0, 0.0, 0.0, 50.0, t)).is_equal(-1)
	# A softer difficulty profile is just data: no big hits below 95 Hit Power.
	t.big_hit_min_rating = 95.0
	assert_int(DefenseCoordinator.choose_tackle(near, 5.0, 0.5, 90.0, t)).is_equal(Tackle.Attempt.WRAP)


func test_a_missed_tackle_puts_the_defender_down_for_a_moment() -> void:
	var t := _tuning()
	var tt: TackleTuning = (load("res://data/rules/tackle_tuning.tres") as TackleTuning).duplicate()
	# Every attempt misses.
	tt.broken_tackle_base = 1.0
	tt.stumble_base = 0.0
	tt.wrap_base = 0.0
	tt.big_hit_base = 0.0
	tt.broken_tackle_shift = 0.0
	tt.wrap_shift = 0.0
	tt.big_hit_shift = 0.0
	tt.big_hit_attempt_big_hit_bonus = 0.0
	var h := _harness("res://data/plays/offense/inside_zone.tres", "res://data/plays/defense/cover_3.tres", t)
	h.defense.tackle_tuning = tt
	h.offense.snap()
	h.defense.snap()
	var steps := 0
	while h.defense.tackle_log.is_empty() and steps < 120:
		h.offense.step(STEP, h.defense.defender_positions())
		h.defense.step(STEP, h.offense)
		steps += 1
	assert_array(h.defense.tackle_log).is_not_empty()
	assert_int(h.defense.status).is_equal(DefenseCoordinator.Status.LIVE)
	var missed_by: StringName = h.defense.tackle_log[0][0]
	for b in h.defense.brains:
		if b.role == missed_by:
			assert_float(b.recover_s).is_equal_approx(t.missed_tackle_recover_s, 0.0001)
			# Down: he doesn't move until he recovers.
			var at := b.position_yd
			h.defense.step(STEP, h.offense)
			assert_vector(b.position_yd).is_equal(at)


# --- Whole plays ---

func _harness(offense_path: String, defense_path: String, t: DefenseAITuning = null,
		seed_value := 1) -> AIPlayHarness:
	var h := AIPlayHarness.new()
	assert_bool(h.setup(load(offense_path), load(defense_path), load(ARENA_7V7),
		(load(OFFENSE_TUNING) as OffenseAITuning).duplicate(), t if t != null else _tuning(),
		25.0, 1, seed_value)).is_true()
	return h


func _defense_plays() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at("res://data/plays/defense"):
		if f.ends_with(".tres"):
			out.append("res://data/plays/defense/" + f)
	return out


func test_every_starter_defense_covers_receivers_on_a_pass() -> void:
	var plays := _defense_plays()
	assert_int(plays.size()).is_greater_equal(6)
	for path in plays:
		var h := _harness("res://data/plays/offense/four_verts.tres", path)
		h.offense.snap()
		h.defense.snap()
		var close_steps := 0
		var steps := 0
		# While the QB reads, receivers have a defender near them.
		while not h.offense.ball_in_flight and h.offense.status not in OffenseCoordinator.TERMINAL and steps < 120:
			h.offense.step(STEP, h.defense.defender_positions())
			h.defense.step(STEP, h.offense)
			steps += 1
			for role: StringName in h.offense.brains:
				if not h.offense.brains[role] is ReceiverAI:
					continue
				var nearest := INF
				for p in h.defense.defender_positions():
					nearest = minf(nearest, p.distance_to(h.offense.brains[role].position_yd))
				if nearest <= 8.0:
					close_steps += 1
		assert_int(close_steps).override_failure_message("%s left every receiver alone" % path).is_greater(0)


func test_every_starter_defense_tackles_and_nobody_gets_stuck() -> void:
	for path in _defense_plays():
		var results := {}
		for offense_path in ["res://data/plays/offense/inside_zone.tres", "res://data/plays/offense/slant_flat.tres"]:
			for s in 5:
				var h := _harness(offense_path, path, null, s + 1)
				var r := h.run()
				results[r] = true
				assert_int(r).override_failure_message("%s vs %s timed out" % [offense_path, path]) \
					.is_not_equal(AIPlayHarness.Result.TIMEOUT)
				assert_bool(h.offense.has_stuck_mover()).is_false()
		assert_bool(results.has(AIPlayHarness.Result.TACKLED)).override_failure_message(
			"%s never made a tackle" % path).is_true()


func test_inside_zone_gets_tackled_near_the_line() -> void:
	var gains := []
	for s in 10:
		var h := _harness("res://data/plays/offense/inside_zone.tres", "res://data/plays/defense/cover_3.tres", null, s + 1)
		assert_int(h.run()).is_equal(AIPlayHarness.Result.TACKLED)
		assert_str(String(h.defense.tackled_by_role)).is_not_empty()
		assert_int(h.defense.tackle_outcome).is_not_equal(Tackle.Outcome.NONE)
		gains.append(h.yards_gained)
	for g in gains:
		assert_float(g).is_between(-10.0, 20.0)


func test_touchdowns_report_yards_and_own_end_zone_tackles_are_safeties() -> void:
	var td_seen := false
	for s in 20:
		var h := _harness("res://data/plays/offense/wall_fade.tres", "res://data/plays/defense/cover_3.tres", null, s + 1)
		if h.run() == AIPlayHarness.Result.TOUCHDOWN:
			assert_float(h.yards_gained).is_equal_approx((load(ARENA_7V7) as ArenaData).field_length_yd - 25.0, 0.001)
			td_seen = true
	assert_bool(td_seen).is_true()
	# A carrier pinned in his own end zone (line at the 2, run straight into a blitz).
	var safety_seen := false
	for s in 20:
		var h := AIPlayHarness.new()
		h.setup(load("res://data/plays/offense/inside_zone.tres"), load("res://data/plays/defense/cover_0_all_out.tres"),
			load(ARENA_7V7), (load(OFFENSE_TUNING) as OffenseAITuning).duplicate(), _tuning(), 1.0, 1, s + 1)
		var r := h.run()
		if r == AIPlayHarness.Result.SAFETY:
			safety_seen = true
			assert_float(h.defense.tackle_spot_yd.y).is_less(0.0)
		elif r == AIPlayHarness.Result.TACKLED:
			assert_float(h.defense.tackle_spot_yd.y).is_greater_equal(0.0)
	assert_bool(safety_seen).is_true()


func test_harness_is_deterministic_per_seed() -> void:
	var a := _harness("res://data/plays/offense/slant_flat.tres", "res://data/plays/defense/zone_blitz.tres", null, 7)
	var b := _harness("res://data/plays/offense/slant_flat.tres", "res://data/plays/defense/zone_blitz.tres", null, 7)
	assert_int(a.run()).is_equal(b.run())
	assert_float(a.elapsed_s).is_equal(b.elapsed_s)
	assert_float(a.yards_gained).is_equal(b.yards_gained)


func test_defense_setup_rejects_an_offensive_play_and_bad_data() -> void:
	var coord := DefenseCoordinator.new()
	assert_bool(coord.setup(load("res://data/plays/offense/slant_flat.tres"), load(ARENA_7V7), _tuning(), 25.0)).is_false()
	assert_bool(coord.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), DefenseAITuning.new(), 25.0)).is_false()


func test_defense_lines_up_across_the_line_for_either_direction() -> void:
	for dir in [1, -1]:
		var coord := DefenseCoordinator.new()
		assert_bool(coord.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), _tuning(), 40.0, dir)).is_true()
		for b in coord.brains:
			# Every defender starts on the far side of the line from the offense.
			assert_float((b.position_yd.y - 40.0) * dir).is_greater(0.0)
		for b in coord.brains:
			if b is ZoneAI:
				assert_float(((b as ZoneAI).landmark_yd.y - 40.0) * dir).is_greater(0.0)


func test_ratings_come_from_data_or_a_per_role_override() -> void:
	var t := _tuning()
	var coord := DefenseCoordinator.new()
	assert_bool(coord.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), t, 25.0, 1, 0.0, 1,
		{&"S": {"speed_yd_s": 9.5, "hit_power": 88.0}})).is_true()
	for b in coord.brains:
		if b.role == &"S":
			assert_float(b.speed_yd_s).is_equal(9.5)
			assert_float(b.hit_power).is_equal(88.0)
			assert_float(b.tackling).is_equal(t.default_tackling)
		else:
			assert_float(b.speed_yd_s).is_equal(t.default_speed_yd_s)


func test_an_11v11_defense_runs_with_no_hard_coded_team_size() -> void:
	var f := FormationFixtures.formation("Test 4-3", Formation.Side.DEFENSE, [
		FormationFixtures.slot(&"DE1", -4, 1), FormationFixtures.slot(&"DT1", -1, 1),
		FormationFixtures.slot(&"DT2", 1, 1), FormationFixtures.slot(&"DE2", 4, 1),
		FormationFixtures.slot(&"LB1", -5, 5), FormationFixtures.slot(&"LB2", 0, 5),
		FormationFixtures.slot(&"LB3", 5, 5), FormationFixtures.slot(&"CB1", -18, 6),
		FormationFixtures.slot(&"CB2", 18, 6), FormationFixtures.slot(&"S1", -8, 13),
		FormationFixtures.slot(&"S2", 8, 13),
	])
	var play := Play.new()
	play.display_name = "Test 4-3 Cover 2"
	play.category = Play.Category.ZONE
	play.formation = f
	var list: Array[PlayAssignment] = []
	for role in [&"DE1", &"DT1", &"DT2", &"DE2"]:
		list.append(FormationFixtures.assignment(role, PlayAssignment.Kind.BLITZ, PackedVector2Array([Vector2(0.5, 3)])))
	var marks := {&"LB1": Vector2(-8, 7), &"LB2": Vector2(0, 8), &"LB3": Vector2(8, 7),
		&"CB1": Vector2(-18, 8), &"CB2": Vector2(18, 8), &"S1": Vector2(-10, 18), &"S2": Vector2(10, 18)}
	for role: StringName in marks:
		var a := FormationFixtures.assignment(role, PlayAssignment.Kind.ZONE)
		a.zone_landmark_yd = marks[role]
		list.append(a)
	play.assignments = list
	var coord := DefenseCoordinator.new()
	assert_bool(coord.setup(play, load(ARENA_11V11), _tuning(), 30.0)).is_true()
	assert_int(coord.brains.size()).is_equal(11)
	assert_int(coord.defender_positions().size()).is_equal(11)
	var offense := OffenseCoordinator.new()
	assert_bool(offense.setup(load("res://data/plays/offense/inside_zone.tres"), load(ARENA_11V11),
		(load(OFFENSE_TUNING) as OffenseAITuning).duplicate(), 30.0)).is_true()
	offense.snap()
	coord.snap()
	for i in 300:
		if offense.step(STEP, coord.defender_positions()) in OffenseCoordinator.TERMINAL:
			break
		if coord.step(STEP, offense) == DefenseCoordinator.Status.TACKLED:
			break
	assert_int(coord.status).is_equal(DefenseCoordinator.Status.TACKLED)


func test_delayed_track_returns_where_a_player_was() -> void:
	var track := DelayedTrack.new()
	track.max_age_s = 0.5
	for i in 31:
		track.push(i * 0.1, Vector2(i, 0))
	assert_vector(track.at(3.0)).is_equal(Vector2(30, 0))
	assert_vector(track.at(2.7)).is_equal(Vector2(27, 0))
	assert_vector(track.velocity_at(3.0, 0.1)).is_equal_approx(Vector2(10, 0), Vector2(0.01, 0.01))
	# Old samples are dropped, but one full-delay sample is kept.
	assert_vector(track.at(2.5)).is_equal(Vector2(25, 0))
	assert_vector(track.at(0.0)).is_equal(Vector2(24, 0))


func test_point_blank_overlap_triggers_wrap_after_dive_whiff() -> void:
	var t := _tuning()
	var coord := DefenseCoordinator.new()
	assert_bool(coord.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), t, 25.0)).is_true()
	coord.tackle_resolver = func(_role: StringName, _c: TackleParticipant, _tk: TackleParticipant,
			_attempt: Tackle.Attempt) -> Tackle.Outcome:
		return Tackle.Outcome.BROKEN_TACKLE
	coord.snap()
	var d := coord.brains[0]
	for i in coord.brains.size():
		if i > 0:
			coord.brains[i].position_yd = Vector2(-50, 90)
	d.position_yd = Vector2(0, 30)
	d.velocity_yd = Vector2.ZERO
	d.speed_yd_s = 0.0
	var view := OffenseView.new()
	view.eligible_roles = [&"HB"]
	view.carrier_role = &"HB"
	# Place carrier in dive range (1.4 yd, > wrap_range_yd 1.2) and moving away slowly
	# so closing speed <= dive_closing_speed_max_yd_s triggers a dive whiff.
	view.positions[&"HB"] = Vector2(0, 31.4)
	view.velocities[&"HB"] = Vector2.ZERO
	coord.step_view(STEP, view)
	assert_int(coord.tackle_log.size()).is_equal(1)
	assert_int(coord.tackle_log[0][1]).is_equal(Tackle.Attempt.DIVE)
	assert_float(d.recover_s).is_greater(0.0)
	# Carrier runs into point-blank overlap (<= contact_overlap_yd 0.85 yd) while defender is still in recover_s:
	# must trigger a point-blank WRAP instead of ghosting through.
	view.positions[&"HB"] = Vector2(0, 30.5)
	coord.step_view(STEP, view)
	assert_int(coord.tackle_log.size()).is_equal(2)
	assert_int(coord.tackle_log[1][1]).is_equal(Tackle.Attempt.WRAP)
	assert_float(d.contact_grace_s).is_greater(0.0)
	# Next frame during contact_grace_s must not re-roll every physics frame.
	coord.step_view(STEP, view)
	assert_int(coord.tackle_log.size()).is_equal(2)


# --- Pass undercutting & swat tuning (#417) ---

func test_defender_undercuts_pass_toward_qb_inside_attack_range() -> void:
	var t := _tuning()
	var ctx := _ctx({&"QB": Vector2(0, 20), &"WR1": Vector2(0, 45)})
	var m := _defender(ManCoverageAI, Vector2(0, 47)) as ManCoverageAI
	m.target_role = &"WR1"
	_in_flight(ctx, Vector2(0, 45), &"WR1")
	m.step_defender(STEP, ctx, t)
	assert_int(m.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_float(m.aim_yd.y).is_equal_approx(45.0 - t.pass_undercut_yd, 0.01)
	assert_float(m.aim_yd.x).is_equal_approx(0.0, 0.01)


func test_defense_ai_tuning_rejects_negative_undercut_or_swat_lead() -> void:
	for key: String in ["pass_undercut_yd", "swat_lead_s"]:
		var bad := _tuning()
		bad.set(key, -0.1)
		assert_array(Array(bad.validate())).is_not_empty()
