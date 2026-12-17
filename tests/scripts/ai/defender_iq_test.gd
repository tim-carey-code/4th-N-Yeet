# Tests for defender IQ (Tim 2026-12-16: "the CPU defense is dumb", a snap-and-run
# QB scored almost every time): pursuit turbo, the early QB run read, reading a
# juke/spin/wall jump instead of lunging into it, man coverage playing the route
# ahead, and zone defenders cheating toward a nearby receiver.
extends GdUnitTestSuite

const STEP := 1.0 / 30.0
const DEFENSE_TUNING := "res://data/difficulty/defense_ai_default.tres"
const LEVELS := "res://data/difficulty/difficulty_levels.tres"
const ARENA := "res://data/arenas/capsule_7v7.tres"
const COVER_3 := "res://data/plays/defense/cover_3.tres"


func _tuning(iq := 1.0) -> DefenseAITuning:
	var t := (load(DEFENSE_TUNING) as DefenseAITuning).duplicate() as DefenseAITuning
	t.iq_level = iq
	return t


func _ctx() -> DefenseContext:
	var ctx := DefenseContext.new()
	ctx.los_yd = 25.0
	ctx.offense_attack_dir = 1
	ctx.field_length_yd = 80.0
	ctx.end_zone_depth_yd = 10.0
	ctx.half_width_yd = 21.0
	ctx.step_s = STEP
	ctx.qb_role = &"QB"
	return ctx


func _put(ctx: DefenseContext, role: StringName, pos: Vector2, vel := Vector2.ZERO) -> void:
	ctx.offense_positions[role] = pos
	ctx.offense_velocities[role] = vel
	if role != &"QB" and not ctx.eligible_roles.has(role):
		ctx.eligible_roles.append(role)


func _view(carrier_at: Vector2) -> OffenseView:
	var v := OffenseView.new()
	v.carrier_role = &"RB"
	v.positions[&"RB"] = carrier_at
	return v


# --- Data ---

func test_shipped_iq_is_valid_and_rises_with_difficulty() -> void:
	var t := load(DEFENSE_TUNING) as DefenseAITuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.iq_level).is_greater(0.0)
	var levels := load(LEVELS) as DifficultyLevels
	var prev := -1.0
	for id: StringName in [&"rookie", &"pro", &"all_pro", &"legend"]:
		var d := DifficultyRamp.for_id(levels, id).defense
		assert_float(d.iq_level).is_greater(prev)
		assert_array(Array(d.validate())).is_empty()
		prev = d.iq_level
	# The base tuning is Pro, so a match without difficulty levels plays Pro.
	assert_float(DifficultyRamp.for_id(levels, &"pro").defense.iq_level).is_equal_approx(t.iq_level, 0.0001)


func test_validate_catches_bad_iq_values() -> void:
	var t := _tuning()
	t.iq_level = 1.5
	t.move_read_chance = -0.1
	t.pursuit_turbo_range_yd = -1.0
	t.zone_shade_yd = -1.0
	assert_int(t.validate().size()).is_equal(4)


# --- Pursuit turbo ---

func test_a_pursuer_turbos_only_when_chasing_a_carrier_in_range() -> void:
	var t := _tuning(1.0)
	t.pursuit_turbo_range_yd = 10.0
	var b := DefenderAI.new()
	b.position_yd = Vector2(0.0, 30.0)
	b.state = PlayerBrain.State.PURSUE
	assert_bool(AIDefenseDriver.wants_pursuit_turbo(b, _view(Vector2(0.0, 38.0)), t)).is_true()
	assert_bool(AIDefenseDriver.wants_pursuit_turbo(b, _view(Vector2(0.0, 45.0)), t)).is_false()
	# The range shrinks with IQ, and IQ 0 never turbos.
	t.iq_level = 0.5
	assert_bool(AIDefenseDriver.wants_pursuit_turbo(b, _view(Vector2(0.0, 38.0)), t)).is_false()
	t.iq_level = 0.0
	assert_bool(AIDefenseDriver.wants_pursuit_turbo(b, _view(Vector2(0.0, 31.0)), t)).is_false()
	# Not while still in coverage.
	t.iq_level = 1.0
	b.state = PlayerBrain.State.ASSIGNMENT
	assert_bool(AIDefenseDriver.wants_pursuit_turbo(b, _view(Vector2(0.0, 31.0)), t)).is_false()


# --- Early QB run read ---

func test_a_qb_running_at_the_line_reads_as_a_scramble_just_before_he_crosses() -> void:
	var t := _tuning(1.0)
	t.qb_run_read_yd = 3.0
	t.qb_run_read_speed_yd_s = 4.0
	# Two yards short of the line, running at it: read.
	assert_bool(AIDefenseDriver.qb_run_read(23.0, 6.0, 25.0, 1, t)).is_true()
	# Too deep, or drifting back, or standing: not read.
	assert_bool(AIDefenseDriver.qb_run_read(20.0, 6.0, 25.0, 1, t)).is_false()
	assert_bool(AIDefenseDriver.qb_run_read(23.0, -2.0, 25.0, 1, t)).is_false()
	assert_bool(AIDefenseDriver.qb_run_read(23.0, 1.0, 25.0, 1, t)).is_false()
	# The other way up the field.
	assert_bool(AIDefenseDriver.qb_run_read(27.0, -6.0, 25.0, -1, t)).is_true()
	t.iq_level = 0.0
	assert_bool(AIDefenseDriver.qb_run_read(24.5, 6.0, 25.0, 1, t)).is_false()


# --- Reading a juke or spin ---

func _tackle_coordinator(t: DefenseAITuning) -> DefenseCoordinator:
	var c := DefenseCoordinator.new()
	assert_bool(c.setup(load(COVER_3), load(ARENA), t, 25.0, 1, 0.0, 3)).is_true()
	c.snap()
	return c


## One step with the carrier right on top of one defender (wrap range).
func _contact_step(c: DefenseCoordinator, shaking: bool) -> void:
	var b: DefenderAI = c.brains[0]
	var v := OffenseView.new()
	v.qb_role = &"QB"
	v.carrier_role = &"RB"
	v.eligible_roles = [&"RB"] as Array[StringName]
	v.positions[&"QB"] = Vector2(0.0, 18.0)
	v.positions[&"RB"] = b.position_yd + Vector2(0.5, 0.0)
	v.velocities[&"RB"] = Vector2(0.0, 6.0)
	v.carrier_shaking = shaking
	c.step_view(STEP, v)


func test_a_defender_who_reads_the_move_does_not_tackle_into_it() -> void:
	var t := _tuning(1.0)
	t.move_read_chance = 1.0
	var c := _tackle_coordinator(t)
	_contact_step(c, true)
	assert_bool(c.brains.all(func(b: DefenderAI) -> bool: return b.reads_move)).is_true()
	assert_array(c.tackle_log).is_empty()
	# The move is spent: he tackles.
	_contact_step(c, false)
	assert_array(c.tackle_log).is_not_empty()
	assert_bool(c.brains.any(func(b: DefenderAI) -> bool: return b.reads_move)).is_false()


func test_with_no_read_chance_defenders_bite_on_the_move_as_before() -> void:
	var t := _tuning(1.0)
	t.move_read_chance = 0.0
	var c := _tackle_coordinator(t)
	_contact_step(c, true)
	assert_array(c.tackle_log).is_not_empty()


func test_a_reader_tracks_where_the_carrier_really_is() -> void:
	var t := _tuning(1.0)
	var ctx := _ctx()
	_put(ctx, &"RB", Vector2(5.0, 30.0), Vector2(0.0, 8.0))
	ctx.carrier_role = &"RB"
	ctx.carrier_shaking = true
	var b := DefenderAI.new()
	b.position_yd = Vector2(0.0, 35.0)
	b.speed_yd_s = 8.5
	b.reads_move = true
	assert_vector(b.pursuit_target(ctx, t)).is_equal(Vector2(5.0, 30.0))
	b.reads_move = false
	assert_vector(b.pursuit_target(ctx, t)).is_not_equal(Vector2(5.0, 30.0))


func test_a_wall_jump_shakes_defenders_for_its_i_frames() -> void:
	var p := PlayerController.new()
	assert_bool(AIDefenseDriver.carrier_is_shaking(p, 0.3)).is_false()
	p._since_wall_jump_s = 0.1
	assert_bool(AIDefenseDriver.carrier_is_shaking(p, 0.3)).is_true()
	p._since_wall_jump_s = 0.5
	assert_bool(AIDefenseDriver.carrier_is_shaking(p, 0.3)).is_false()
	assert_bool(AIDefenseDriver.carrier_is_shaking(null, 0.3)).is_false()
	p.free()


# --- Coverage ---

func test_man_coverage_plays_the_route_ahead_with_iq_and_trails_without() -> void:
	var t := _tuning(1.0)
	t.reaction_delay_s = 0.0
	t.coverage_lead_s = 0.5
	var ctx := _ctx()
	_put(ctx, &"WR", Vector2(10.0, 35.0), Vector2(6.0, 4.0))
	var trail := Vector2(0.0, t.man_trail_yd)
	# Breaking out at 6 yd/s: he sits 3 yd ahead across the field, but never
	# leads the depth (he would park in front of the receiver and stop him).
	assert_vector(ManCoverageAI.cover_spot(&"WR", ctx, t)).is_equal_approx(Vector2(13.0, 35.0) + trail, Vector2(0.01, 0.01))
	t.iq_level = 0.0
	assert_vector(ManCoverageAI.cover_spot(&"WR", ctx, t)).is_equal_approx(Vector2(10.0, 35.0) + trail, Vector2(0.01, 0.01))


func test_an_empty_zone_cheats_toward_the_nearest_receiver_but_not_past_halfway() -> void:
	var t := _tuning(1.0)
	t.zone_shade_radius_yd = 14.0
	t.zone_shade_yd = 4.0
	var z := ZoneAI.new()
	z.landmark_yd = Vector2(0.0, 40.0)
	var ctx := _ctx()
	_put(ctx, &"QB", Vector2(0.0, 20.0))
	# A receiver 10 yd out (outside the 7 yd zone): he shades 4 yd toward him.
	_put(ctx, &"WR", Vector2(10.0, 40.0))
	assert_vector(z.shaded_landmark(ctx, t)).is_equal_approx(Vector2(4.0, 40.0), Vector2(0.01, 0.01))
	# A close one: never past halfway.
	ctx.offense_positions[&"WR"] = Vector2(6.0, 40.0)
	assert_vector(z.shaded_landmark(ctx, t)).is_equal_approx(Vector2(3.0, 40.0), Vector2(0.01, 0.01))
	# Too far away, or IQ 0: he stays home.
	ctx.offense_positions[&"WR"] = Vector2(20.0, 40.0)
	assert_vector(z.shaded_landmark(ctx, t)).is_equal(Vector2(0.0, 40.0))
	ctx.offense_positions[&"WR"] = Vector2(10.0, 40.0)
	t.iq_level = 0.0
	assert_vector(z.shaded_landmark(ctx, t)).is_equal(Vector2(0.0, 40.0))


func test_a_smart_defender_lunges_where_the_carrier_is_going() -> void:
	var t := _tuning(1.0)
	t.lunge_lead_max_s = 0.35
	# Carrier 3 m ahead running across at 8 m/s; an 12 m/s lunge takes 0.25 s.
	var aim := AIDefenseDriver.cpu_lunge_aim(Vector3.ZERO, Vector3(0, 0, 3), Vector3(8, 0, 0), 12.0, t)
	assert_vector(aim.normalized()).is_equal_approx(Vector3(2, 0, 3).normalized(), Vector3.ONE * 0.001)
	# Half the IQ, half the lead cap (0.175 s): 1.4 m ahead.
	t.iq_level = 0.5
	aim = AIDefenseDriver.cpu_lunge_aim(Vector3.ZERO, Vector3(0, 0, 3), Vector3(8, 0, 0), 12.0, t)
	assert_vector(aim.normalized()).is_equal_approx(Vector3(1.4, 0, 3).normalized(), Vector3.ONE * 0.001)
	# No IQ: straight at him, as before.
	t.iq_level = 0.0
	aim = AIDefenseDriver.cpu_lunge_aim(Vector3.ZERO, Vector3(0, 0, 3), Vector3(8, 0, 0), 12.0, t)
	assert_vector(aim).is_equal_approx(Vector3(0, 0, 3), Vector3.ONE * 0.001)


func test_shipped_cpu_lunges_lead_and_bad_lead_is_caught() -> void:
	var t := load(DEFENSE_TUNING) as DefenseAITuning
	assert_float(t.lunge_lead_max_s).is_greater(0.0)
	var bad := t.duplicate() as DefenseAITuning
	bad.lunge_lead_max_s = -1.0
	assert_array(Array(bad.validate())).is_not_empty()

