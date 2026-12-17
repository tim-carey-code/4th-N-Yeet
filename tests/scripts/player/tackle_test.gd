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
		_tackle._release_hurdled()  # a broken tackle mows the tackler down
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


# --- Yeet Mode first-tackle armor & gang tackles (issue #459) ---

class FakePlayerBody extends Node3D:
	var human_controlled := false
	var team := 0
	var knocked_back := Vector3.ZERO
	var knockback_count := 0

	func apply_knockback(v: Vector3) -> void:
		knocked_back = v
		knockback_count += 1


func _setup_yeet_for_team(team: int) -> YeetMeter:
	var meter := YeetMeter.new()
	meter.tuning = YeetMeterTuning.new()
	meter.tuning.max_value = 100.0
	meter.tuning.max_active_plays = 3
	meter.tuning.rating_bonus = 0.0
	meter.add_points(team, 100.0)
	meter.activate(team)
	_tackle.yeet = meter
	_tackle.team_of = func(n: Node3D) -> int:
		return int(n.get(&"team")) if n != null and n.get(&"team") != null else -1
	# These tests cover the older one-charge armor and one unstoppable tackle,
	# which still run when the #789 payoff is off.
	_tackle.tuning.yeet_break_every_one_on_one = false
	return meter


## Yeet mode as shipped (#789): every one-on-one tackle breaks.
func _setup_yeet_mode(teams: Array[int]) -> YeetMeter:
	var meter := YeetMeter.new()
	meter.tuning = YeetMeterTuning.new()
	meter.tuning.rating_bonus = 0.0
	for team in teams:
		meter.add_points(team, 100.0)
		meter.activate(team)
	_tackle.yeet = meter
	_tackle.team_of = func(n: Node3D) -> int:
		return int(n.get(&"team")) if n != null and n.get(&"team") != null else -1
	_tackle.tuning.yeet_break_every_one_on_one = true
	return meter


func test_shipped_tuning_turns_on_the_yeet_mode_payoff() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	assert_bool(t.yeet_break_every_one_on_one).is_true()
	assert_float(t.yeet_defense_fumble_scale).is_greater(1.0)
	assert_bool(t.gang_tackle_bypass_armor).is_true()


func test_yeet_mode_carrier_breaks_every_one_on_one_tackle_human_or_cpu() -> void:
	_setup_yeet_mode([0])
	_tackle.tuning.yeet_breaks_per_play = 0
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	for human: bool in [true, false]:
		var carrier := _fake_body(0, human, Vector3.ZERO)
		for i in 4:
			assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
					.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(_whistles).is_equal(0)
	assert_int(tackler.knockback_count).is_equal(8)
	assert_float(tackler.knocked_back.length()).is_equal_approx(_tackle.tuning.yeet_armor_knockback_mps, 0.001)


func test_a_yeet_mode_carrier_only_shrugs_the_first_tackle_each_play() -> void:
	_setup_yeet_mode([0])
	_tackle.tuning.yeet_breaks_per_play = 1
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.grab_enabled = false
	var carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)
	assert_int(_whistles).is_equal(1)


func test_the_yeet_break_count_resets_every_play() -> void:
	_setup_yeet_mode([0])
	_tackle.tuning.yeet_breaks_per_play = 1
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	for play in 2:
		_start_live_play()
		assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
				.is_equal(Tackle.Outcome.BROKEN_TACKLE)
		_bus.match_play_ended.emit()


func test_shipped_yeet_mode_bounces_one_tackle_a_play() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	assert_int(t.yeet_breaks_per_play).is_equal(1)
	var bad := t.duplicate() as TackleTuning
	bad.yeet_breaks_per_play = -1
	assert_array(Array(bad.validate())).is_not_empty()


func test_a_gang_tackle_still_stops_a_yeet_mode_carrier() -> void:
	_setup_yeet_mode([0])
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler(),
			Tackle.Attempt.WRAP, 1)).is_equal(Tackle.Outcome.WRAP)
	assert_int(_whistles).is_equal(1)


func test_yeet_mode_does_nothing_for_the_carrier_when_the_defense_is_hot_too() -> void:
	var t := TackleTuning.new()
	t.yeet_break_every_one_on_one = true
	t.gang_tackle_bypass_armor = true
	assert_bool(Tackle.yeet_breaks_tackle(true, false, 0, t)).is_true()
	assert_bool(Tackle.yeet_breaks_tackle(true, true, 0, t)).is_false()
	assert_bool(Tackle.yeet_breaks_tackle(false, false, 0, t)).is_false()
	assert_bool(Tackle.yeet_breaks_tackle(true, false, 2, t)).is_false()
	t.gang_tackle_bypass_armor = false
	assert_bool(Tackle.yeet_breaks_tackle(true, false, 2, t)).is_true()
	t.yeet_break_every_one_on_one = false
	assert_bool(Tackle.yeet_breaks_tackle(true, false, 0, t)).is_false()


func test_a_yeet_mode_defense_scales_the_fumble_chance_only_against_a_cold_offense() -> void:
	var t := TackleTuning.new()
	t.yeet_defense_fumble_scale = 3.0
	assert_float(Tackle.yeet_defense_fumble_scale(false, true, t)).is_equal(3.0)
	assert_float(Tackle.yeet_defense_fumble_scale(true, true, t)).is_equal(1.0)
	assert_float(Tackle.yeet_defense_fumble_scale(false, false, t)).is_equal(1.0)
	t.yeet_defense_fumble_scale = 0.5
	assert_bool(t.validate().is_empty()).is_false()


func test_a_yeet_mode_defense_forces_more_tackle_fumbles() -> void:
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.2
	var carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	var counts: Array[int] = []
	for hot: bool in [false, true]:
		var hot_teams: Array[int] = []
		if hot:
			hot_teams.append(1)
		_setup_yeet_mode(hot_teams)
		_tackle.fumble_rng.seed = 7
		var fumbles := 0
		for i in 400:
			if _machine.get_phase() != MatchStateMachine.Phase.LIVE:
				_start_live_play()
			if _tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler()) == Tackle.Outcome.FUMBLE:
				fumbles += 1
		counts.append(fumbles)
	assert_int(counts[1]).is_greater(counts[0] * 2)


func _fake_body(team: int, human: bool, pos: Vector3 = Vector3.ZERO) -> FakePlayerBody:
	var b := FakePlayerBody.new()
	b.team = team
	b.human_controlled = human
	b.position = pos
	_node(b)
	return b


func test_yeet_armor_breaks_only_first_tackle_and_knocks_back_defender() -> void:
	_setup_yeet_for_team(0)
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier := _fake_body(0, true, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	# 1st tackle auto-breaks and knocks the defender back.
	var first := _tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())
	assert_int(first).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(tackler.knockback_count).is_equal(1)
	assert_float(tackler.knocked_back.length()).is_equal_approx(_tackle.tuning.yeet_armor_knockback_mps, 0.001)
	assert_float(tackler.knocked_back.x).is_greater(0.0)
	assert_int(_whistles).is_equal(0)
	# 2nd tackle on the same play is NOT auto-broken.
	var second := _tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())
	assert_int(second).is_equal(Tackle.Outcome.WRAP)
	assert_int(_whistles).is_equal(1)


func test_yeet_armor_resets_on_next_play_and_carrier_change() -> void:
	_setup_yeet_for_team(0)
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier1 := _fake_body(0, true, Vector3.ZERO)
	var carrier2 := _fake_body(0, true, Vector3(2.0, 0.0, 0.0))
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	assert_int(_tackle.attempt_tackle(carrier1, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# Carrier change mid-play gives the new carrier a fresh armor charge.
	assert_int(_tackle.attempt_tackle(carrier2, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(_tackle.attempt_tackle(carrier2, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)
	# Next play resets armor charge.
	_start_live_play()
	assert_int(_tackle.attempt_tackle(carrier1, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)


func test_yeet_armor_requires_active_yeet_and_human_controlled_carrier() -> void:
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var human_carrier := _fake_body(0, true, Vector3.ZERO)
	var cpu_carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	# Without Yeet Mode active, human carrier gets wrapped.
	_start_live_play()
	assert_int(_tackle.attempt_tackle(human_carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)
	assert_int(tackler.knockback_count).is_equal(0)
	# With Yeet Mode active on team 0, CPU carrier does NOT get Yeet armor knockback.
	var meter := _setup_yeet_for_team(0)
	meter.consume_unstoppable(0)
	_start_live_play()
	assert_int(_tackle.attempt_tackle(cpu_carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)
	assert_int(tackler.knockback_count).is_equal(0)


func test_gang_tackle_bonus_increases_wrap_probability_and_counts_nearby_defenders() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	var c := _even_carrier()
	var d := _even_tackler()
	var p0 := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP, 0)
	var p1 := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP, 1)
	var p2 := Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP, 2)
	assert_float(p1[Tackle.Outcome.WRAP]).is_greater(p0[Tackle.Outcome.WRAP])
	assert_float(p2[Tackle.Outcome.WRAP]).is_greater(p1[Tackle.Outcome.WRAP])
	assert_float(p1[Tackle.Outcome.BROKEN_TACKLE]).is_less(p0[Tackle.Outcome.BROKEN_TACKLE])

	var carrier := _fake_body(0, true, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(0.5, 0.0, 0.0))
	var near_helper := _fake_body(1, false, Vector3(0.0, 0.0, 1.5))
	var far_helper := _fake_body(1, false, Vector3(0.0, 0.0, 3.0))
	var count := Tackle.count_nearby_defenders(carrier, tackler,
			[carrier, tackler, near_helper, far_helper], t.gang_tackle_radius_m)
	assert_int(count).is_equal(1)


func test_gang_tackle_overwhelms_yeet_first_tackle_armor() -> void:
	_setup_yeet_for_team(0)
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier := _fake_body(0, true, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	# With 1 nearby teammate (2+ defenders), Yeet Mode first-tackle armor is bypassed.
	var outcome := _tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler(),
			Tackle.Attempt.WRAP, 1)
	assert_int(outcome).is_equal(Tackle.Outcome.WRAP)
	assert_int(tackler.knockback_count).is_equal(0)
	assert_int(_whistles).is_equal(1)


func test_yeet_armor_not_spent_when_tackle_would_miss() -> void:
	_setup_yeet_for_team(0)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier := _fake_body(0, true, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	# 1st tackle would miss anyway (STUMBLE): armor charge is NOT spent and no knockback.
	_force_only(Tackle.Outcome.STUMBLE)
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.STUMBLE)
	assert_int(tackler.knockback_count).is_equal(0)
	# Next tackle would bring carrier down (WRAP): armor charge IS spent now.
	_force_only(Tackle.Outcome.WRAP)
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(tackler.knockback_count).is_equal(1)
	# Subsequent down tackle on same play brings carrier down.
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)


func test_gang_tackle_does_not_disable_cpu_unstoppable() -> void:
	_setup_yeet_for_team(0)
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var cpu_carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	# Even with nearby_defenders = 1, CPU unstoppable is NOT disabled by gang_tackle_bypass_armor.
	# It resolves to BROKEN_TACKLE with broken_tackle_knockback_mps (not yeet_armor_knockback_mps).
	assert_int(_tackle.attempt_tackle(cpu_carrier, _even_carrier(), tackler, _even_tackler(),
			Tackle.Attempt.WRAP, 1)).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(tackler.knockback_count).is_equal(1)
	assert_float(tackler.knocked_back.length()).is_equal_approx(_tackle.tuning.broken_tackle_knockback_mps, 0.001)


# --- Wall-slam tackles (issue #475) ---

const ARENA_PATH := "res://data/arenas/capsule_7v7.tres"


func _half_width() -> float:
	return (load(ARENA_PATH) as ArenaData).total_width_m() / 2.0


func test_wall_slam_side_needs_the_wall_the_push_and_the_speed() -> void:
	var t := _tackle.tuning
	var hw := _half_width()
	var near := hw - t.wall_slam_proximity_m * 0.5
	var fast := t.wall_slam_min_closing_mps + 1.0
	# Against the +x wall, tackler on the field side.
	assert_int(Tackle.wall_slam_side(Vector3(near, 0, 0), Vector3(near - 1.0, 0, 0), fast, hw, t)) \
			.is_equal(ArenaData.Wall.LEFT_SIDE)
	# The mirror image on the -x wall.
	assert_int(Tackle.wall_slam_side(Vector3(-near, 0, 0), Vector3(-near + 1.0, 0, 0), fast, hw, t)) \
			.is_equal(ArenaData.Wall.RIGHT_SIDE)
	# Open field.
	assert_int(Tackle.wall_slam_side(Vector3(0, 0, 0), Vector3(-1.0, 0, 0), fast, hw, t)).is_equal(-1)
	# Too far from the wall.
	assert_int(Tackle.wall_slam_side(Vector3(hw - t.wall_slam_proximity_m - 0.5, 0, 0),
			Vector3(hw - 4.0, 0, 0), fast, hw, t)).is_equal(-1)
	# The tackler is between the carrier and the wall: he pushes away from it.
	assert_int(Tackle.wall_slam_side(Vector3(near, 0, 0), Vector3(near + 0.3, 0, 0), fast, hw, t)).is_equal(-1)
	# Too slow.
	assert_int(Tackle.wall_slam_side(Vector3(near, 0, 0), Vector3(near - 1.0, 0, 0),
			t.wall_slam_min_closing_mps - 0.1, hw, t)).is_equal(-1)
	# Switched off.
	t.wall_slam_enabled = false
	assert_int(Tackle.wall_slam_side(Vector3(near, 0, 0), Vector3(near - 1.0, 0, 0), fast, hw, t)).is_equal(-1)


func test_wall_slam_fumble_scale_follows_hit_power_and_never_drops_below_one() -> void:
	var t := _tackle.tuning
	assert_float(Tackle.wall_slam_fumble_scale(50.0, t)).is_equal_approx(t.wall_slam_fumble_multiplier, 0.0001)
	assert_float(Tackle.wall_slam_fumble_scale(100.0, t)).is_greater(Tackle.wall_slam_fumble_scale(50.0, t))
	assert_float(Tackle.wall_slam_fumble_scale(0.0, t)).is_less(Tackle.wall_slam_fumble_scale(50.0, t))
	t.wall_slam_fumble_multiplier = 1.0
	t.wall_slam_hit_power_scale = 1.0
	assert_float(Tackle.wall_slam_fumble_scale(0.0, t)).is_equal(1.0)


func test_wall_slam_tuning_is_valid_and_bad_values_are_reported() -> void:
	var t := _tackle.tuning
	assert_array(Array(t.validate())).is_empty()
	assert_bool(t.wall_slam_enabled).is_true()
	t.wall_slam_proximity_m = 0.0
	t.wall_slam_fumble_multiplier = 0.5
	t.wall_slam_hit_power_scale = 2.0
	t.wall_slam_min_closing_mps = -1.0
	assert_int(t.validate().size()).is_equal(4)


func _slam_setup(carrier_x: float, tackler_x: float) -> Array:
	var slams: Array = []
	_tackle.arena = load(ARENA_PATH)
	_tackle.wall_slam_tackle.connect(func(c: Node3D, t: Node3D, w: int) -> void: slams.append([c, t, w]))
	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.5
	_carrier.global_position = Vector3(carrier_x, 0, 0)
	_defender.global_position = Vector3(tackler_x, 0, 0)
	_start_live_play()
	return slams


func _fast_tackler() -> TackleParticipant:
	return TackleParticipant.create(95.0, _tackle.tuning.wall_slam_min_closing_mps + 2.0, 50.0, 50.0, 70.0, 50.0)


func test_a_tackle_into_the_sideline_wall_emits_the_signal_and_fumbles() -> void:
	var hw := _half_width()
	var slams := _slam_setup(hw - 0.5, hw - 1.5)
	# 0.5 x 2.0 = 1.0: the slam makes the fumble certain.
	var outcome := _tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _fast_tackler())
	assert_array(slams).has_size(1)
	assert_object(slams[0][0]).is_same(_carrier)
	assert_object(slams[0][1]).is_same(_defender)
	assert_int(slams[0][2]).is_equal(ArenaData.Wall.LEFT_SIDE)
	assert_int(outcome).is_equal(Tackle.Outcome.FUMBLE)


func test_a_tackle_in_the_open_field_is_not_a_wall_slam() -> void:
	var slams := _slam_setup(0.0, -1.0)
	_tackle.tuning.wrap_fumble_chance = 0.0
	var outcome := _tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _fast_tackler())
	assert_array(slams).is_empty()
	assert_int(outcome).is_equal(Tackle.Outcome.WRAP)


func test_a_missed_tackle_at_the_wall_is_not_a_wall_slam() -> void:
	var hw := _half_width()
	var slams := _slam_setup(hw - 0.5, hw - 1.5)
	_force_only(Tackle.Outcome.BROKEN_TACKLE)
	_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _fast_tackler())
	assert_array(slams).is_empty()


func test_no_arena_means_no_wall_slam() -> void:
	var hw := _half_width()
	var slams := _slam_setup(hw - 0.5, hw - 1.5)
	_tackle.arena = null
	_tackle.attempt_tackle(_carrier, _even_carrier(), _defender, _fast_tackler())
	assert_array(slams).is_empty()


# --- Juke/Spin i-frames & Lunge tuning (#571) ---

func test_lunge_tuning_validation() -> void:
	var t := _tackle.tuning
	assert_array(Array(t.validate())).is_empty()
	t.lunge_windup_s = -0.1
	t.lunge_active_s = -0.1
	t.lunge_speed_mps = -1.0
	t.lunge_whiff_recover_s = -0.1
	t.lunge_reach_m = -0.5
	t.lunge_whiff_speed_scale = 1.5
	assert_int(t.validate().size()).is_equal(6)


func test_juke_and_spin_iframes_guarantee_evade_and_reward_ankle_breaker() -> void:
	var c := PlayerController.new()
	c.events = _bus
	c.human_controlled = false
	add_child(c)
	_nodes.append(c)
	c.carrier_tuning = (c.carrier_tuning as CarrierMoveTuning).duplicate()
	c.carrier_tuning.juke_evade_chance = 0.0
	c.carrier_tuning.spin_evade_chance_wrap = 0.0
	c.carrier_tuning.spin_evade_chance_big_hit = 0.0
	c.carrier_tuning.spin_evade_chance_dive = 0.0
	c.carrier_tuning.juke_iframe_s = 0.22
	c.carrier_tuning.spin_iframe_s = 0.22
	c.carrier_moves = CarrierMoves.new(c.carrier_tuning)

	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	_start_live_play()

	var beats: Array = []
	var ankle_breaks := [0]
	_tackle.move_beat_tackle.connect(func(_car: Node3D, _tac: Node3D, m: int) -> void: beats.append(m))
	c.ankle_broken.connect(func() -> void: ankle_breaks[0] += 1)

	c.global_position = Vector3.ZERO
	_defender.global_position = Vector3(0.0, 0.0, 1.0)
	c.carrier_moves.start_juke(1, Vector3(0, 0, 8.0))
	assert_bool(c.carrier_moves.is_evading()).is_true()

	var o1 := _tackle.attempt_tackle(c, _even_carrier(), _defender, _even_tackler(), Tackle.Attempt.DIVE)
	assert_int(o1).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(beats.size()).is_equal(1)
	assert_int(beats[0]).is_equal(CarrierMoves.State.JUKE)
	assert_int(ankle_breaks[0]).is_equal(1)

	c.carrier_moves.reset()
	c.carrier_moves.start_spin(Vector3(0, 0, 8.0))
	assert_bool(c.carrier_moves.is_evading()).is_true()
	var o2 := _tackle.attempt_tackle(c, _even_carrier(), _defender, _even_tackler(), Tackle.Attempt.BIG_HIT)
	assert_int(o2).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(beats.size()).is_equal(2)
	assert_int(beats[1]).is_equal(CarrierMoves.State.SPIN)
	assert_int(ankle_breaks[0]).is_equal(2)


func test_juke_and_spin_iframes_do_not_evade_outside_range() -> void:
	var c := PlayerController.new()
	c.events = _bus
	c.human_controlled = false
	add_child(c)
	_nodes.append(c)
	c.carrier_tuning = (c.carrier_tuning as CarrierMoveTuning).duplicate()
	c.carrier_tuning.juke_evade_chance = 0.0
	c.carrier_tuning.spin_evade_chance_wrap = 0.0
	c.carrier_tuning.spin_evade_chance_big_hit = 0.0
	c.carrier_tuning.spin_evade_chance_dive = 0.0
	c.carrier_tuning.juke_iframe_s = 0.22
	c.carrier_tuning.juke_freeze_range_m = 2.0
	c.carrier_tuning.spin_iframe_s = 0.22
	c.carrier_tuning.spin_iframe_range_m = 2.0
	c.carrier_moves = CarrierMoves.new(c.carrier_tuning)

	_force_only(Tackle.Outcome.WRAP)
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.lunge_reach_m = 1.6
	_start_live_play()

	c.global_position = Vector3.ZERO
	_defender.global_position = Vector3(0.0, 0.0, 3.0)

	c.carrier_moves.start_spin(Vector3(0, 0, 8.0))
	assert_bool(c.carrier_moves.is_evading()).is_true()
	var o_spin := _tackle.attempt_tackle(c, _even_carrier(), _defender, _even_tackler(), Tackle.Attempt.WRAP)
	assert_int(o_spin).is_equal(Tackle.Outcome.WRAP)

	c.carrier_moves.reset()
	_start_live_play()
	c.carrier_moves.start_juke(1, Vector3(0, 0, 8.0))
	assert_bool(c.carrier_moves.is_evading()).is_true()
	var o_juke := _tackle.attempt_tackle(c, _even_carrier(), _defender, _even_tackler(), Tackle.Attempt.WRAP)
	assert_int(o_juke).is_equal(Tackle.Outcome.WRAP)


# --- Broken-tackle knockback & stumble speed dip (issue #572) ---

func test_broken_tackle_and_stumble_tuning_validation() -> void:
	var t := load(TUNING_PATH).duplicate() as TackleTuning
	assert_array(t.validate()).is_empty()
	t.broken_tackle_knockback_mps = -1.0
	assert_array(t.validate()).is_not_empty()
	t = load(TUNING_PATH).duplicate() as TackleTuning
	t.stumble_recover_s = -0.1
	assert_array(t.validate()).is_not_empty()
	t = load(TUNING_PATH).duplicate() as TackleTuning
	t.stumble_speed_scale = 1.2
	assert_array(t.validate()).is_not_empty()
	t = load(TUNING_PATH).duplicate() as TackleTuning
	t.stumble_speed_scale = -0.1
	assert_array(t.validate()).is_not_empty()


func test_broken_tackle_knocks_back_tackler() -> void:
	_force_only(Tackle.Outcome.BROKEN_TACKLE)
	var carrier := _fake_body(0, false, Vector3.ZERO)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(tackler.knockback_count).is_equal(1)
	assert_float(tackler.knocked_back.length()).is_equal_approx(_tackle.tuning.broken_tackle_knockback_mps, 0.001)
	assert_float(tackler.knocked_back.x).is_greater(0.0)


func test_stumble_applies_carrier_speed_dip_and_clears_on_recover_and_phase_change() -> void:
	_force_only(Tackle.Outcome.STUMBLE)
	var carrier := auto_free(preload("res://scenes/match/player_capsule.tscn").instantiate()) as PlayerController
	carrier.human_controlled = false
	add_child(carrier)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_start_live_play()
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.STUMBLE)
	assert_bool(_tackle.is_stumbling(carrier)).is_true()
	assert_float(carrier.movement.hold_scale).is_equal_approx(_tackle.tuning.stumble_speed_scale, 0.001)
	assert_float(_tackle.hold_scale_for(carrier)).is_equal_approx(_tackle.tuning.stumble_speed_scale, 0.001)

	# Halfway through recovery: still slowed.
	_tackle._physics_process(0.15)
	assert_bool(_tackle.is_stumbling(carrier)).is_true()
	assert_float(carrier.movement.hold_scale).is_equal_approx(_tackle.tuning.stumble_speed_scale, 0.001)

	# Past stumble_recover_s (0.35 s): speed dip clears cleanly.
	_tackle._physics_process(0.25)
	assert_bool(_tackle.is_stumbling(carrier)).is_false()
	assert_float(carrier.movement.hold_scale).is_equal(1.0)

	# Phase change clears an active stumble immediately.
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.STUMBLE)
	assert_bool(_tackle.is_stumbling(carrier)).is_true()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_tackle.is_stumbling(carrier)).is_false()
	assert_float(carrier.movement.hold_scale).is_equal(1.0)


# --- Directional fumble launch wiring (issue #680) ---

## A CharacterBody3D so HitTier.closing_speed reads real relative velocity.
func _physics_body(pos: Vector3, vel: Vector3) -> CharacterBody3D:
	var b := CharacterBody3D.new()
	add_child(b)
	_nodes.append(b)
	b.global_position = pos
	b.velocity = vel
	return b


func _fumbling_setup() -> Array:
	_tackle.tuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	_tackle.tuning.wrap_fumble_chance = 1.0
	_force_only(Tackle.Outcome.WRAP)
	_start_live_play()
	var carrier := _physics_body(Vector3(0.0, 0.0, 10.0), Vector3.ZERO)
	var tackler := _physics_body(Vector3(0.0, 0.0, 8.0), Vector3(6.0, 0.0, 0.0))
	var parts := [TackleParticipant.create(95.0, 7.0, 50.0, 50.0, 50.0, 50.0),
			TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 70.0, 70.0)]
	return [carrier, tackler, parts[0], parts[1]]


func test_a_forced_fumble_launches_along_the_tackler_to_carrier_line() -> void:
	var fumbles := _fumble_log()
	var setup := _fumbling_setup()
	_tackle.fumble_scatter_rng.seed = 99
	var outcome: int = _tackle.attempt_tackle(setup[0], setup[2], setup[1], setup[3])
	assert_int(outcome).is_equal(Tackle.Outcome.FUMBLE)
	assert_int(fumbles.size()).is_equal(1)
	var v := fumbles[0][2] as Vector3
	var t := _tackle.tuning
	# Stopped carrier, tackler 6 m/s into him from -z: the same vector the pure
	# function gives with the same scatter seed.
	_tackle.fumble_scatter_rng.seed = 99
	var scatter := RandomNumberGenerator.new()
	scatter.seed = 99
	var expected := Tackle.fumble_launch_velocity(setup[0].global_position,
			setup[1].global_position, setup[0].velocity, setup[1].velocity,
			setup[0].global_basis.z, 6.0, false, t, scatter)
	assert_vector(v).is_equal_approx(expected, Vector3.ONE * 0.0001)
	assert_float(v.z).is_greater(0.0)
	assert_float(v.y).is_equal_approx(t.fumble_pop_mps, 0.001)


func test_the_directional_launch_touches_no_tackle_or_fumble_rng() -> void:
	var states := {}
	for directional in [true, false]:
		var setup := _fumbling_setup()
		_tackle.tuning.fumble_directional = directional
		_tackle.rng.seed = 42
		_tackle.fumble_rng.seed = 43
		_tackle.fumble_scatter_rng.seed = 44
		var scatter_before: int = _tackle.fumble_scatter_rng.state
		assert_int(_tackle.attempt_tackle(setup[0], setup[2], setup[1], setup[3])) \
				.is_equal(Tackle.Outcome.FUMBLE)
		states[directional] = {"rng": _tackle.rng.state, "fumble": _tackle.fumble_rng.state,
				"scatter_moved": _tackle.fumble_scatter_rng.state != scatter_before}
	# The contest and fumble-roll RNGs are byte-identical either way: the
	# launch only ever draws from fumble_scatter_rng.
	assert_int(states[true]["rng"]).is_equal(states[false]["rng"])
	assert_int(states[true]["fumble"]).is_equal(states[false]["fumble"])
	assert_bool(states[true]["scatter_moved"]).is_true()
	assert_bool(states[false]["scatter_moved"]).is_false()


func test_a_strip_launches_its_own_scaled_push_without_tackling() -> void:
	var fumbles := _fumble_log()
	var setup := _fumbling_setup()
	_tackle.tuning.fumble_scatter_deg = 0.0
	_tackle.tuning.fumble_speed_jitter = 0.0
	_tackle.tuning.strip_base_chance = 1.0  # the strip itself is a sure thing
	var outcome: int = _tackle.attempt_strip(setup[0], setup[2], setup[1], setup[3])
	assert_int(outcome).is_equal(Tackle.Outcome.FUMBLE)
	assert_bool(Tackle.is_down_outcome(outcome)).is_false()
	assert_int(_whistles).is_equal(0)
	assert_int(fumbles.size()).is_equal(1)
	var v := fumbles[0][2] as Vector3
	# The strip's push is the tackle's push times fumble_strip_push_scale
	# (0.5 shipped): 2.9 * 0.5 = 1.45 along the same hit line.
	assert_float(Vector2(v.x, v.z).length()).is_equal_approx(1.45, 0.001)
	assert_float(v.y).is_equal_approx(_tackle.tuning.fumble_pop_mps, 0.001)


func test_fumble_launch_tuning_rejects_bad_values() -> void:
	var bad := (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	bad.fumble_hit_base_mps = -1.0
	assert_array(Array(bad.validate())).is_not_empty()
	bad = (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	bad.fumble_scatter_deg = 45.1
	assert_array(Array(bad.validate())).is_not_empty()
	bad = (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	bad.fumble_speed_jitter = 0.6
	assert_array(Array(bad.validate())).is_not_empty()
	bad = (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	bad.fumble_strip_push_scale = 1.5
	assert_array(Array(bad.validate())).is_not_empty()
	bad = (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	bad.fumble_hit_velocity_blend = -0.1
	assert_array(Array(bad.validate())).is_not_empty()


# --- Fumble carrier stumble (issue #680, approved open question 1) ---

func test_a_tackle_fumble_starts_the_stumble_on_the_carrier() -> void:
	var setup := _fumbling_setup()
	var carrier: CharacterBody3D = setup[0]
	assert_bool(_tackle.is_stumbling(carrier)).is_false()
	assert_int(_tackle.attempt_tackle(carrier, setup[2], setup[1], setup[3])) \
			.is_equal(Tackle.Outcome.FUMBLE)
	assert_bool(_tackle.is_stumbling(carrier)).is_true()


func test_the_stumble_follows_its_switch_and_skips_strips() -> void:
	var setup := _fumbling_setup()
	_tackle.tuning.fumble_stumbles_carrier = false
	assert_int(_tackle.attempt_tackle(setup[0], setup[2], setup[1], setup[3])) \
			.is_equal(Tackle.Outcome.FUMBLE)
	assert_bool(_tackle.is_stumbling(setup[0])).is_false()
	var strip_setup := _fumbling_setup()
	strip_setup[2].strength = 100.0  # make the strip roll a sure thing
	_tackle.tuning.strip_base_chance = 1.0
	assert_int(_tackle.attempt_strip(strip_setup[0], strip_setup[2], strip_setup[1], strip_setup[3])) \
			.is_equal(Tackle.Outcome.FUMBLE)
	assert_bool(_tackle.is_stumbling(strip_setup[0])).is_false()


func test_the_fumble_snapshot_reads_facing_from_the_carriers_forward_axis() -> void:
	# PlayerController faces +Z, so the snapshot's facing is global_basis.z
	# (tackle_motion.gd and player_controller.gd use the same convention).
	var turned := _physics_body(Vector3.ZERO, Vector3.ZERO)
	turned.rotate_y(PI)
	assert_vector(Tackle._fumble_snapshot(turned, null)["carrier_facing"]) \
			.is_equal_approx(Vector3(0.0, 0.0, -1.0), Vector3.ONE * 0.0001)
	assert_vector(Tackle._fumble_snapshot(turned, null)["carrier_facing"]) \
			.is_not_equal(turned.global_basis.x)


# --- Strip guards (issue #824) ---

class StubBlocking extends Blocking:
	var block := true

	func blocks_tackle(_defender: Node3D, _carrier: Node3D) -> bool:
		return block


class HurdleCarrierBody extends FakePlayerBody:
	var carrier_moves: CarrierMoves


class WallIframeBody extends FakePlayerBody:
	var wall_jump_age := 0.0

	func seconds_since_wall_jump() -> float:
		return wall_jump_age


func test_blocked_defender_cannot_strip() -> void:
	var fumbles := _fumble_log()
	var strip_calls := []
	_tackle.strip_attempted.connect(func(c: Node3D, t: Node3D) -> void: strip_calls.append([c, t]))
	var stub := auto_free(StubBlocking.new()) as StubBlocking
	_tackle.blocking = stub
	_tackle.tuning.strip_base_chance = 1.0
	_start_live_play()
	assert_int(_tackle.attempt_strip(_carrier, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.NONE)
	assert_int(strip_calls.size()).is_equal(0)
	assert_int(fumbles.size()).is_equal(0)


func test_hurdled_defender_cannot_strip() -> void:
	var fumbles := _fumble_log()
	var strip_calls := []
	_tackle.strip_attempted.connect(func(c: Node3D, t: Node3D) -> void: strip_calls.append([c, t]))
	var move_tuning := (load("res://data/players/carrier_move_tuning.tres") as CarrierMoveTuning).duplicate() as CarrierMoveTuning
	move_tuning.hurdle_evade_chance_dive = 1.0
	var carrier := HurdleCarrierBody.new()
	carrier.carrier_moves = CarrierMoves.new(move_tuning)
	add_child(carrier)
	_nodes.append(carrier)
	_tackle.tuning.strip_base_chance = 1.0
	_start_live_play()
	carrier.carrier_moves.start_hurdle()
	assert_int(_tackle.attempt_tackle(carrier, _even_carrier(), _defender, _even_tackler(), Tackle.Attempt.DIVE)) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_bool(_tackle.is_hurdled(_defender)).is_true()
	carrier.carrier_moves.reset()
	assert_int(_tackle.attempt_strip(carrier, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.NONE)
	assert_int(strip_calls.size()).is_equal(0)
	assert_int(fumbles.size()).is_equal(0)


func test_wall_iframes_beat_strip() -> void:
	var fumbles := _fumble_log()
	var meter := _setup_yeet_for_team(1)
	var strip_calls := []
	var iframes := []
	_tackle.strip_attempted.connect(func(c: Node3D, t: Node3D) -> void: strip_calls.append([c, t]))
	_tackle.wall_iframes_beat_tackle.connect(func(c: Node3D, t: Node3D) -> void: iframes.append([c, t]))
	var carrier := WallIframeBody.new()
	carrier.team = 0
	carrier.wall_jump_age = 0.05
	add_child(carrier)
	_nodes.append(carrier)
	var tackler := _fake_body(1, false, Vector3(1.0, 0.0, 0.0))
	_tackle.tuning.strip_base_chance = 1.0
	_start_live_play()
	assert_int(_tackle.attempt_strip(carrier, _even_carrier(), tackler, _even_tackler())) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(strip_calls.size()).is_equal(1)
	assert_int(iframes.size()).is_equal(1)
	assert_int(fumbles.size()).is_equal(0)
	assert_bool(meter.consume_guaranteed_strip(1)).is_true()


func test_slow_tackler_never_lands_a_big_hit() -> void:
	# Haymaker: a jogging tackler wraps up; the big-hit share moves to the wrap.
	var t: TackleTuning = load(TUNING_PATH)
	assert_float(t.big_hit_min_tackler_mps).is_greater(0.0)
	var c := _even_carrier()
	var jog := TackleParticipant.create(95.0, t.big_hit_min_tackler_mps - 1.0, 50.0, 50.0, 70.0, 70.0)
	var run := TackleParticipant.create(95.0, t.big_hit_min_tackler_mps + 1.0, 50.0, 50.0, 70.0, 70.0)
	var p_jog := Tackle.outcome_probabilities(c, jog, t, Tackle.Attempt.BIG_HIT)
	var p_run := Tackle.outcome_probabilities(c, run, t, Tackle.Attempt.BIG_HIT)
	assert_float(p_jog[Tackle.Outcome.BIG_HIT]).is_equal(0.0)
	assert_float(p_run[Tackle.Outcome.BIG_HIT]).is_greater(0.0)
	assert_float(p_jog[Tackle.Outcome.WRAP]).is_greater(p_run[Tackle.Outcome.WRAP])


func test_big_hit_speed_gate_off_at_zero() -> void:
	var t: TackleTuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	t.big_hit_min_tackler_mps = 0.0
	var jog := TackleParticipant.create(95.0, 1.0, 50.0, 50.0, 70.0, 70.0)
	var p := Tackle.outcome_probabilities(_even_carrier(), jog, t)
	assert_float(p[Tackle.Outcome.BIG_HIT]).is_greater(0.0)


func test_attempt_tackle_and_strip_ignore_player_who_no_longer_holds_ball() -> void:
	var ball := Ball.new()
	add_child(ball)
	_nodes.append(ball)
	var old_qb := PlayerController.new()
	old_qb.human_controlled = false
	old_qb.ball = ball
	var old_catcher := BallCatcher.new()
	old_catcher.team = 0
	old_qb.add_child(old_catcher)
	add_child(old_qb)
	_nodes.append(old_qb)
	var wr := PlayerController.new()
	wr.human_controlled = false
	wr.ball = ball
	var wr_catcher := BallCatcher.new()
	wr_catcher.team = 0
	wr.add_child(wr_catcher)
	add_child(wr)
	_nodes.append(wr)

	ball.state = Ball.State.HELD
	ball.holder = wr_catcher
	var ended := [0]
	_tackle.events.match_play_ended.connect(func() -> void: ended[0] += 1)
	_start_live_play()
	_tackle.tuning = _tackle.tuning.duplicate() as TackleTuning
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0

	assert_int(_tackle.attempt_tackle(old_qb, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.NONE)
	assert_int(_tackle.attempt_strip(old_qb, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.NONE)
	assert_int(ended[0]).is_equal(0)

	assert_int(_tackle.attempt_tackle(wr, _even_carrier(), _defender, _even_tackler())) \
			.is_equal(Tackle.Outcome.WRAP)
	assert_int(ended[0]).is_equal(1)
