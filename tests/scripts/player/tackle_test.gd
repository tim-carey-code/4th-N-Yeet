# Tests for scripts/player/tackle.gd, tackle_tuning.gd and tackle_participant.gd (issue #21).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/rules/tackle_tuning.tres"
const STEP := 0.1

var _bus: Node
var _tackle: Tackle
var _machine: MatchStateMachine
var _carrier: Node3D
var _defender: Node3D
var _nodes: Array[Node] = []
var _whistles := 0
var _log: Array = []


func before_test() -> void:
	_whistles = 0
	_log.clear()
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _whistles += 1)
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	add_child(_machine)
	_nodes.append(_machine)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.rng.seed = 1
	_tackle.tuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	add_child(_tackle)
	_nodes.append(_tackle)
	_tackle.tackle_resolved.connect(func(c: Node3D, t: Node3D, o: int) -> void: _log.append(["resolved", c, t, o]))
	_tackle.wall_pinned.connect(func(c: Node3D, d: Node3D) -> void: _log.append(["wall_pinned", c, d]))
	_tackle.carrier_down.connect(func(c: Node3D, o: int) -> void: _log.append(["down", c, o]))
	_carrier = _node(Node3D.new())
	_defender = _node(Node3D.new())


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _node(n: Node3D) -> Node3D:
	add_child(n)
	_nodes.append(n)
	return n


func _start_live_play() -> void:
	if _machine.get_phase() == MatchStateMachine.Phase.NONE:
		_machine.start_match()
	elif _machine.get_phase() == MatchStateMachine.Phase.WHISTLE:
		_bus.match_play_outcome_decided.emit(MatchStateMachine.Outcome.NORMAL)
	_machine.lock_play_calls()
	_machine.snap_ball()


func _even_carrier() -> TackleParticipant:
	return TackleParticipant.create(95.0, 8.0, 70.0, 70.0, 50.0, 50.0)


func _even_tackler() -> TackleParticipant:
	return TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 70.0, 70.0)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func _force_only(outcome: Tackle.Outcome) -> void:
	_tackle.tuning.broken_tackle_base = 1.0 if outcome == Tackle.Outcome.BROKEN_TACKLE else 0.0
	_tackle.tuning.stumble_base = 1.0 if outcome == Tackle.Outcome.STUMBLE else 0.0
	_tackle.tuning.wrap_base = 1.0 if outcome == Tackle.Outcome.WRAP else 0.0
	_tackle.tuning.big_hit_base = 1.0 if outcome == Tackle.Outcome.BIG_HIT else 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0


func test_tuning_loads_valid_with_gdd_wall_pin_duration() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.wall_pin_duration_s).is_equal(1.0)


func test_tuning_validate_catches_bad_values() -> void:
	assert_array(Array(TackleTuning.new().validate())).is_not_empty()
	var bad: TackleTuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	bad.wall_pin_duration_s = 0.0
	assert_array(Array(bad.validate())).is_not_empty()
	bad = (load(TUNING_PATH) as TackleTuning).duplicate()
	bad.wrap_base = -0.1
	assert_array(Array(bad.validate())).is_not_empty()
	bad = (load(TUNING_PATH) as TackleTuning).duplicate()
	bad.tackling_rating_share = 1.5
	assert_array(Array(bad.validate())).is_not_empty()


func test_participant_momentum_and_weight_conversion() -> void:
	var p := TackleParticipant.create(TackleParticipant.lb_to_kg(220.0), 8.0)
	assert_float(p.mass_kg).is_equal_approx(99.79, 0.01)
	assert_float(p.momentum()).is_equal_approx(99.79 * 8.0, 0.1)


func test_probabilities_sum_to_one_across_matchups_and_attempts() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var matchups := [
		[_even_carrier(), _even_tackler()],
		[TackleParticipant.create(75.0, 4.0, 40.0, 40.0), TackleParticipant.create(140.0, 9.6, 50.0, 50.0, 99.0, 99.0)],
		[TackleParticipant.create(130.0, 9.6, 99.0, 99.0), TackleParticipant.create(75.0, 3.0, 50.0, 50.0, 40.0, 40.0)],
	]
	for pair: Array in matchups:
		for attempt: Tackle.Attempt in [Tackle.Attempt.WRAP, Tackle.Attempt.BIG_HIT, Tackle.Attempt.DIVE]:
			var probs := Tackle.outcome_probabilities(pair[0], pair[1], t, attempt)
			var total := 0.0
			for o: int in probs:
				assert_float(probs[o]).is_between(0.0, 1.0)
				total += float(probs[o])
			assert_float(total).is_equal_approx(1.0, 0.0001)


func test_same_seed_gives_repeatable_outcomes() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var c := _even_carrier()
	var d := _even_tackler()
	var r1 := _rng(42)
	var r2 := _rng(42)
	for i in 50:
		assert_int(Tackle.resolve_contest(c, d, t, r1)).is_equal(Tackle.resolve_contest(c, d, t, r2))


func test_outcome_rates_match_data_probabilities() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var c := _even_carrier()
	var d := _even_tackler()
	var expected := Tackle.outcome_probabilities(c, d, t)
	var counts := {
		Tackle.Outcome.BROKEN_TACKLE: 0,
		Tackle.Outcome.STUMBLE: 0,
		Tackle.Outcome.WRAP: 0,
		Tackle.Outcome.BIG_HIT: 0,
	}
	var rolls := 2000
	var r := _rng(7)
	for i in rolls:
		var o := Tackle.resolve_contest(c, d, t, r)
		counts[o] = int(counts[o]) + 1
	for o: int in counts:
		assert_float(float(counts[o]) / rolls).is_equal_approx(float(expected[o]), 0.03)


func test_higher_tackler_momentum_increases_downs_and_big_hits() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var c := _even_carrier()
	var slow := TackleParticipant.create(80.0, 4.0, 50.0, 50.0, 70.0, 70.0)
	var fast_heavy := TackleParticipant.create(135.0, 9.6, 50.0, 50.0, 70.0, 70.0)
	var p_slow := Tackle.outcome_probabilities(c, slow, t)
	var p_heavy := Tackle.outcome_probabilities(c, fast_heavy, t)
	assert_float(p_heavy[Tackle.Outcome.BIG_HIT]).is_greater(p_slow[Tackle.Outcome.BIG_HIT])
	assert_float(p_heavy[Tackle.Outcome.BROKEN_TACKLE]).is_less(p_slow[Tackle.Outcome.BROKEN_TACKLE])


func test_higher_carrier_ratings_increase_broken_tackles() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var d := _even_tackler()
	var weak := TackleParticipant.create(95.0, 8.0, 40.0, 40.0)
	var bruiser := TackleParticipant.create(95.0, 8.0, 95.0, 95.0)
	var p_weak := Tackle.outcome_probabilities(weak, d, t)
	var p_bruiser := Tackle.outcome_probabilities(bruiser, d, t)
	assert_float(p_bruiser[Tackle.Outcome.BROKEN_TACKLE]).is_greater(p_weak[Tackle.Outcome.BROKEN_TACKLE])
	assert_float(p_bruiser[Tackle.Outcome.BIG_HIT]).is_less(p_weak[Tackle.Outcome.BIG_HIT])


func test_big_hit_attempt_has_more_big_hits_and_more_whiffs() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var c := _even_carrier()
	var d := _even_tackler()
	var p_wrap := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP)
	var p_big := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.BIG_HIT)
	assert_float(p_big[Tackle.Outcome.BIG_HIT]).is_greater(p_wrap[Tackle.Outcome.BIG_HIT])
	assert_float(p_big[Tackle.Outcome.BROKEN_TACKLE]).is_greater(p_wrap[Tackle.Outcome.BROKEN_TACKLE])


func test_dive_attempt_has_fewer_big_hits_and_more_whiffs() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var c := _even_carrier()
	var d := _even_tackler()
	var p_wrap := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP)
	var p_dive := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.DIVE)
	assert_float(p_dive[Tackle.Outcome.BIG_HIT]).is_less(p_wrap[Tackle.Outcome.BIG_HIT])
	assert_float(p_dive[Tackle.Outcome.BROKEN_TACKLE]).is_greater(p_wrap[Tackle.Outcome.BROKEN_TACKLE])


func test_zero_weight_outcome_never_rolls() -> void:
	_force_only(Tackle.Outcome.WRAP)
	var c := _even_carrier()
	var d := _even_tackler()
	var r := _rng(99)
	for i in 200:
		assert_int(Tackle.resolve_contest(c, d, _tackle.tuning, r)).is_equal(Tackle.Outcome.WRAP)


func test_wrap_and_big_hit_blow_whistle_on_real_state_machine() -> void:
	for forced: Tackle.Outcome in [Tackle.Outcome.WRAP, Tackle.Outcome.BIG_HIT]:
		_force_only(forced)
		_log.clear()
		_whistles = 0
		_start_live_play()
		var o := _tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())
		assert_int(o).is_equal(forced)
		assert_int(_whistles).is_equal(1)
		assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)
		assert_array(_log[0]).is_equal(["resolved", _carrier, _defender, forced])
		assert_array(_log[1]).is_equal(["down", _carrier, forced])


func test_broken_tackle_and_stumble_keep_play_live() -> void:
	_start_live_play()
	for forced: Tackle.Outcome in [Tackle.Outcome.BROKEN_TACKLE, Tackle.Outcome.STUMBLE]:
		_force_only(forced)
		var o := _tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())
		assert_int(o).is_equal(forced)
		assert_int(_whistles).is_equal(0)
		assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_no_tackles_outside_live_play_or_twice_after_down() -> void:
	_force_only(Tackle.Outcome.WRAP)
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())).is_equal(Tackle.Outcome.NONE)
	_start_live_play()
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())).is_equal(Tackle.Outcome.WRAP)
	# Already down / whistled: second attempt does nothing.
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())).is_equal(Tackle.Outcome.NONE)
	assert_int(_whistles).is_equal(1)


func test_wall_pin_for_one_second_marks_carrier_down_and_whistles() -> void:
	_start_live_play()
	# 9 x 0.1 s = 0.9 s: still live.
	for i in 9:
		assert_bool(_tackle.step_wall_pin(STEP, _carrier, _defender, true)).is_false()
	assert_int(_whistles).is_equal(0)
	assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)
	# Reaches 1.0 s (wall_pin_duration_s): down by wall pin -> Whistle.
	assert_bool(_tackle.step_wall_pin(STEP + 0.001, _carrier, _defender, true)).is_true()
	assert_int(_whistles).is_equal(1)
	assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)
	assert_array(_log[0]).is_equal(["wall_pinned", _carrier, _defender])
	assert_array(_log[1]).is_equal(["down", _carrier, Tackle.Outcome.WALL_PIN])


func test_breaking_wall_pin_before_one_second_resets_timer() -> void:
	_start_live_play()
	for i in 8:
		assert_bool(_tackle.step_wall_pin(STEP, _carrier, _defender, true)).is_false()
	assert_float(_tackle.get_wall_pin_elapsed()).is_equal_approx(0.8, 0.001)
	# Carrier breaks free (or spins away): timer resets.
	assert_bool(_tackle.step_wall_pin(STEP, _carrier, _defender, false)).is_false()
	assert_float(_tackle.get_wall_pin_elapsed()).is_equal(0.0)
	# Pinned again for 0.5 s: still live.
	for i in 5:
		assert_bool(_tackle.step_wall_pin(STEP, _carrier, _defender, true)).is_false()
	assert_int(_whistles).is_equal(0)
	assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_wall_pin_switching_carrier_resets_timer() -> void:
	var other_carrier := _node(Node3D.new())
	_start_live_play()
	for i in 8:
		assert_bool(_tackle.step_wall_pin(STEP, _carrier, _defender, true)).is_false()
	# Lateral to another carrier: pin timer starts fresh for the new carrier.
	for i in 5:
		assert_bool(_tackle.step_wall_pin(STEP, other_carrier, _defender, true)).is_false()
	assert_float(_tackle.get_wall_pin_elapsed()).is_equal_approx(0.5, 0.001)
	assert_int(_whistles).is_equal(0)


func test_wall_pin_ignores_non_live_and_freed_nodes() -> void:
	assert_bool(_tackle.step_wall_pin(1.5, _carrier, _defender, true)).is_false()
	_start_live_play()
	_nodes.erase(_defender)
	_defender.get_parent().remove_child(_defender)
	_defender.free()
	assert_bool(_tackle.step_wall_pin(1.5, _carrier, _defender, true)).is_false()
	assert_int(_whistles).is_equal(0)


# --- Fumbles and strips (issue #120) ---

func _fumble_log() -> Array:
	var fumbles: Array = []
	_tackle.forced_fumble.connect(func(c: Node3D, t: Node3D, v: Vector3) -> void: fumbles.append([c, t, v]))
	return fumbles


func test_the_shipped_tuning_is_valid_and_a_big_hit_fumbles_more_than_a_wrap() -> void:
	var t := load(TUNING_PATH) as TackleTuning
	assert_array(t.validate()).is_empty()
	var wrap := Tackle.fumble_chance(Tackle.Outcome.WRAP, Tackle.Attempt.WRAP, t)
	var big := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.WRAP, t)
	var chosen := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.BIG_HIT, t)
	assert_float(big).is_greater(wrap)
	assert_float(chosen).is_greater(big)


func test_a_tackle_can_knock_the_ball_loose_and_the_play_stays_live() -> void:
	var fumbles := _fumble_log()
	_tackle.tuning.wrap_fumble_chance = 1.0
	_force_only(Tackle.Outcome.WRAP)
	_start_live_play()
	var o := _tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())
	assert_int(o).is_equal(Tackle.Outcome.FUMBLE)
	assert_bool(Tackle.is_down_outcome(o)).is_false()
	assert_int(_whistles).is_equal(0)
	assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)
	assert_int(fumbles.size()).is_equal(1)
	assert_float((fumbles[0][2] as Vector3).y).is_equal_approx(_tackle.tuning.fumble_pop_mps, 0.001)
	# A recovered or later tackle still works.
	_tackle.tuning.wrap_fumble_chance = 0.0
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())).is_equal(Tackle.Outcome.WRAP)


func test_no_fumble_chance_means_no_fumbles() -> void:
	var fumbles := _fumble_log()
	_tackle.tuning.wrap_fumble_chance = 0.0
	_force_only(Tackle.Outcome.WRAP)
	_start_live_play()
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())).is_equal(Tackle.Outcome.WRAP)
	assert_int(fumbles.size()).is_equal(0)


func test_a_big_hit_attempt_fumbles_more_often_than_a_wrap_attempt() -> void:
	var counts := {}
	for attempt: Tackle.Attempt in [Tackle.Attempt.WRAP, Tackle.Attempt.BIG_HIT]:
		_tackle.fumble_rng.seed = 5
		var n := 0
		for i in 400:
			var r := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, attempt, _tackle.tuning)
			if _tackle.fumble_rng.randf() < r:
				n += 1
		counts[attempt] = n
	assert_int(counts[Tackle.Attempt.BIG_HIT]).is_greater(counts[Tackle.Attempt.WRAP])


func test_a_strip_that_hits_knocks_the_ball_loose_with_no_whistle() -> void:
	var fumbles := _fumble_log()
	_tackle.tuning.strip_base_chance = 1.0
	_start_live_play()
	var o := _tackle.attempt_strip(_carrier, _even_carrier(), _defender, _even_tackler())
	assert_int(o).is_equal(Tackle.Outcome.FUMBLE)
	assert_int(fumbles.size()).is_equal(1)
	assert_int(_whistles).is_equal(0)
	assert_int(_machine.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_a_strip_that_misses_does_nothing() -> void:
	var fumbles := _fumble_log()
	_tackle.tuning.strip_base_chance = 0.0
	_tackle.tuning.strip_advantage_shift = 0.0
	_start_live_play()
	var o := _tackle.attempt_strip(_carrier, _even_carrier(), _defender, _even_tackler())
	assert_int(o).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(fumbles.size()).is_equal(0)
	assert_int(_whistles).is_equal(0)


func test_strip_chance_follows_the_tackler_advantage() -> void:
	var strong := TackleParticipant.create(120.0, 9.0, 50.0, 50.0, 95.0, 95.0)
	var weak := TackleParticipant.create(80.0, 7.0, 50.0, 50.0, 20.0, 20.0)
	var carrier := _even_carrier()
	assert_float(Tackle.strip_chance(carrier, strong, _tackle.tuning)).is_greater(
			Tackle.strip_chance(carrier, weak, _tackle.tuning))


func test_no_strip_outside_live_play() -> void:
	assert_int(_tackle.attempt_strip(_carrier, _even_carrier(), _defender, _even_tackler())).is_equal(Tackle.Outcome.NONE)


## Weather (#378): fumble_scale multiplies the fumble chance, clamped at 1.
func test_fumble_scale_scales_the_fumble_chance() -> void:
	_tackle.tuning.wrap_fumble_chance = 0.6
	_force_only(Tackle.Outcome.WRAP)
	_start_live_play()
	_tackle.fumble_scale = 0.0
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)
	_start_live_play()
	_tackle.fumble_scale = 2.0
	assert_int(_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.FUMBLE)


## Issue #423: fight for yards and real ratings.
func _fight_tuning() -> TackleTuning:
	var t := (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	t.fight_variance = 0.0
	return t


func test_fight_tuning_loads_valid_and_catches_mistakes() -> void:
	assert_array((load(TUNING_PATH) as TackleTuning).validate()).is_empty()
	var t := (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	t.fight_max_s = t.fight_min_s - 0.1
	t.fight_stop_threshold = 1.5
	assert_int(t.validate().size()).is_greater_equal(2)


func test_a_heavy_strong_carrier_drives_a_light_weak_tackler_back() -> void:
	var t := _fight_tuning()
	var carrier := TackleParticipant.create(120.0, 6.0, 95.0, 95.0, 40.0, 50.0)
	var tackler := TackleParticipant.create(70.0, 6.0, 40.0, 40.0, 95.0, 50.0)
	assert_float(Tackle.fight_distance_m(carrier, tackler, t)).is_greater(1.0)
	assert_float(Tackle.fight_distance_m(carrier, tackler, t)).is_less_equal(t.fight_max_m)


func test_a_dominant_tackler_gets_no_extra_yards() -> void:
	var t := _fight_tuning()
	var carrier := TackleParticipant.create(70.0, 6.0, 40.0, 40.0, 40.0, 50.0)
	var tackler := TackleParticipant.create(120.0, 6.0, 40.0, 95.0, 95.0, 50.0)
	assert_float(Tackle.fight_distance_m(carrier, tackler, t)).is_equal(0.0)


func test_the_fight_is_repeatable_for_a_seed_and_a_longer_drive_takes_longer() -> void:
	var t := (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	t.fight_variance = 0.2
	var a := TackleParticipant.create(100.0, 6.0, 70.0, 70.0, 60.0, 50.0)
	var b := TackleParticipant.create(95.0, 6.0, 50.0, 50.0, 60.0, 50.0)
	var r1 := RandomNumberGenerator.new()
	r1.seed = 7
	var r2 := RandomNumberGenerator.new()
	r2.seed = 7
	assert_float(Tackle.fight_distance_m(a, b, t, r1)).is_equal(Tackle.fight_distance_m(a, b, t, r2))
	assert_float(Tackle.fight_duration_s(t.fight_max_m, t)).is_greater(Tackle.fight_duration_s(0.5, t))


func test_a_body_with_player_data_uses_its_real_weight_and_ratings() -> void:
	var data := PlayerData.new()
	data.weight_lb = 300
	data.strength = 90
	data.break_tackle = 85
	var node := Node3D.new()
	node.set_script(load("res://tests/scripts/player/data_holder.gd"))
	node.set("player_data", data)
	var rated := Tackle._with_ratings(node, TackleParticipant.create(90.0, 5.0))
	assert_float(rated.mass_kg).is_equal_approx(TackleParticipant.lb_to_kg(300.0), 0.01)
	assert_float(rated.strength).is_equal(90.0)
	assert_float(rated.break_tackle).is_equal(85.0)
	assert_float(rated.speed_mps).is_equal(5.0)
	# A body with no player data keeps the participant it came with.
	var plain := Node3D.new()
	var keep := TackleParticipant.create(90.0, 5.0)
	assert_object(Tackle._with_ratings(plain, keep)).is_same(keep)
	node.free()
	plain.free()
