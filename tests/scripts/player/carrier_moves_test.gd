# Tests for scripts/player/carrier_moves.gd, carrier_move_tuning.gd and the
# Tackle hooks (issue #118): juke, spin and dive math, the cooldowns and the
# way a move makes a tackle attempt whiff or frees a wall pin. Numbers come
# from the tuning data.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/players/carrier_move_tuning.tres"
const TACKLE_PATH := "res://data/rules/tackle_tuning.tres"
const DT := 1.0 / 60.0
const RUN := Vector3(0, 0, 8.0)

var _tuning: CarrierMoveTuning
var _moves: CarrierMoves
var _nodes: Array[Node] = []


func before_test() -> void:
	_tuning = (load(TUNING_PATH) as CarrierMoveTuning).duplicate() as CarrierMoveTuning
	_moves = CarrierMoves.new(_tuning)


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _run_for(seconds: float, run := RUN) -> Vector3:
	var out := run
	for i in roundi(seconds / DT):
		out = _moves.step(run, DT)
	return out


func test_data_file_is_valid() -> void:
	assert_array(Array(_tuning.validate())).is_empty()


func test_empty_tuning_is_invalid() -> void:
	assert_array(Array(CarrierMoveTuning.new().validate())).is_not_empty()


func test_bad_ankle_breaker_values_are_reported() -> void:
	_tuning.ankle_breaker_speed_scale = 0.9
	_tuning.ankle_breaker_duration_s = -1.0
	_tuning.ankle_breaker_turbo_refund = 1.5
	assert_int(_tuning.validate().size()).is_equal(3)


func test_bad_chance_is_invalid() -> void:
	_tuning.juke_evade_chance = 1.5
	assert_array(Array(_tuning.validate())).is_not_empty()


func test_ratings_shift_evade_chance_when_enabled() -> void:
	var blank := CarrierMoveTuning.new()
	assert_float(blank.rated_chance(0.5, 100.0)).is_equal_approx(0.5, 0.0001)
	assert_float(_tuning.rating_chance_shift).is_greater(0.0)
	assert_float(_tuning.rated_chance(0.5, 50.0)).is_equal_approx(0.5, 0.0001)
	assert_float(_tuning.rated_chance(0.5, 100.0)).is_equal_approx(0.5 + 0.5 * _tuning.rating_chance_shift, 0.0001)
	assert_float(_tuning.rated_chance(0.5, 0.0)).is_equal_approx(0.5 - 0.5 * _tuning.rating_chance_shift, 0.0001)
	_tuning.rating_chance_shift = 0.2
	assert_float(_tuning.rated_chance(0.5, 100.0)).is_equal_approx(0.6, 0.0001)
	assert_float(_tuning.rated_chance(0.5, 0.0)).is_equal_approx(0.4, 0.0001)


# --- Juke ---

func test_juke_right_side_steps_by_the_tuned_distance() -> void:
	var run := _moves.start_juke(1, RUN)
	var travelled := Vector3.ZERO
	while _moves.state == CarrierMoves.State.JUKE:
		travelled += (_moves.step(run, DT) - run) * DT
	assert_float(travelled.length()).is_equal_approx(_tuning.juke_distance_m, 0.12)
	# Running +Z, right is -X (the controller's mapping).
	assert_float(travelled.x).is_less(0.0)
	assert_float(absf(travelled.z)).is_less(0.001)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)


func test_juke_left_goes_the_other_way() -> void:
	var run := _moves.start_juke(-1, RUN)
	assert_float(_moves.step(run, DT).x).is_greater(0.0)


func test_juke_costs_speed() -> void:
	var run := _moves.start_juke(1, RUN)
	assert_float(run.length()).is_equal_approx(RUN.length() * (1.0 - _tuning.juke_speed_cost), 0.001)


func test_juke_cooldown_blocks_a_second_juke_until_it_runs_out() -> void:
	_moves.start_juke(1, RUN)
	_run_for(_tuning.juke_duration_s + 0.05)
	assert_int(_moves.check_juke(8.0)).is_equal(CarrierMoves.Check.COOLDOWN)
	_run_for(_tuning.juke_cooldown_s)
	assert_int(_moves.check_juke(8.0)).is_equal(CarrierMoves.Check.OK)


func test_cannot_juke_standing_still_or_mid_move() -> void:
	assert_int(_moves.check_juke(0.5)).is_equal(CarrierMoves.Check.TOO_SLOW)
	_moves.start_spin(RUN)
	assert_int(_moves.check_juke(8.0)).is_equal(CarrierMoves.Check.BUSY)


func test_move_time_left_counts_the_state_window_down() -> void:
	# The debug telemetry panel (#493) reads the live window through this
	# accessor: full duration at the start, down as the move steps, 0 when done.
	assert_float(_moves.move_time_left_s()).is_equal(0.0)
	_moves.start_juke(1, RUN)
	assert_float(_moves.move_time_left_s()).is_equal_approx(_tuning.juke_duration_s, 0.0001)
	_moves.step(RUN, DT)
	assert_float(_moves.move_time_left_s()).is_equal_approx(_tuning.juke_duration_s - DT, 0.0001)
	_run_for(_tuning.juke_duration_s + DT)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
	assert_float(_moves.move_time_left_s()).is_equal(0.0)


func test_juke_evade_needs_range_and_window() -> void:
	_moves.start_juke(1, RUN)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, _tuning.juke_freeze_range_m - 0.1)) \
			.is_equal_approx(_tuning.juke_evade_chance, 0.0001)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, _tuning.juke_freeze_range_m + 0.1)).is_equal(0.0)
	_run_for(_tuning.juke_freeze_window_s + 0.05)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 0.5)).is_equal(0.0)


# --- Spin ---

func test_spin_costs_speed_and_turns_a_full_circle() -> void:
	var run := _moves.start_spin(RUN)
	assert_float(run.length()).is_equal_approx(RUN.length() * (1.0 - _tuning.spin_speed_cost), 0.001)
	_run_for(_tuning.spin_duration_s / 2.0, run)
	assert_float(_moves.spin_angle()).is_equal_approx(PI, 0.25)
	_run_for(_tuning.spin_duration_s, run)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
	assert_float(_moves.spin_angle()).is_equal(0.0)


func test_spin_beats_arm_tackles_more_than_big_hits() -> void:
	_moves.start_spin(RUN)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_equal_approx(_tuning.spin_evade_chance_wrap, 0.0001)
	assert_float(_moves.evade_chance(Tackle.Attempt.BIG_HIT, 1.0)).is_equal_approx(_tuning.spin_evade_chance_big_hit, 0.0001)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_greater(_moves.evade_chance(Tackle.Attempt.BIG_HIT, 1.0))


func test_spin_cooldown() -> void:
	_moves.start_spin(RUN)
	_run_for(_tuning.spin_duration_s + 0.05)
	assert_int(_moves.check_spin(8.0)).is_equal(CarrierMoves.Check.COOLDOWN)
	_run_for(_tuning.spin_cooldown_s)
	assert_int(_moves.check_spin(8.0)).is_equal(CarrierMoves.Check.OK)


func test_spin_frees_from_pin_only_while_spinning() -> void:
	assert_bool(_moves.frees_from_pin()).is_false()
	_moves.start_spin(RUN)
	assert_bool(_moves.frees_from_pin()).is_true()
	_tuning.spin_breaks_wall_pin = false
	assert_bool(_moves.frees_from_pin()).is_false()


# --- Dive ---

func test_dive_goes_further_than_running_by_the_extra_reach() -> void:
	_moves.start_dive(RUN)
	var travelled := Vector3.ZERO
	for i in roundi(_tuning.dive_duration_s / DT):
		travelled += _moves.step(RUN, DT) * DT
	var running := RUN * _tuning.dive_duration_s
	assert_float(travelled.z - running.z).is_equal_approx(_tuning.dive_extra_reach_m, 0.1)


func test_dive_lands_once_when_the_time_is_up() -> void:
	_moves.start_dive(RUN)
	_run_for(_tuning.dive_duration_s - 0.05)
	assert_bool(_moves.consume_dive_landing()).is_false()
	_run_for(0.1)
	assert_bool(_moves.consume_dive_landing()).is_true()
	assert_bool(_moves.consume_dive_landing()).is_false()


func test_dive_needs_speed_and_ignores_steering() -> void:
	assert_int(_moves.check_dive(_tuning.dive_min_speed_mps - 0.1)).is_equal(CarrierMoves.Check.TOO_SLOW)
	_moves.start_dive(RUN)
	# Steering sideways mid-dive changes nothing: the velocity is locked.
	var out := _moves.step(Vector3(5, 0, 0), DT)
	assert_float(out.x).is_equal(0.0)
	assert_float(out.z).is_greater(RUN.z)


func test_dive_has_cooldown_and_post_dive_speed_debuff() -> void:
	_moves.start_dive(RUN)
	_run_for(_tuning.dive_duration_s + 0.05)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
	assert_int(_moves.check_dive(8.0)).is_equal(CarrierMoves.Check.COOLDOWN)
	# Immediately after finishing the dive, run velocity is debuffed.
	var debuffed := _moves.step(RUN, DT)
	assert_float(debuffed.length()).is_equal_approx(RUN.length() * _tuning.dive_recover_speed_scale, 0.001)
	# Once recovery expires, normal run speed returns, while cooldown still waits.
	_run_for(_tuning.dive_recover_s + 0.05)
	var recovered := _moves.step(RUN, DT)
	assert_float(recovered.length()).is_equal_approx(RUN.length(), 0.001)
	_run_for(_tuning.dive_cooldown_s)
	assert_int(_moves.check_dive(8.0)).is_equal(CarrierMoves.Check.OK)


func test_reset_clears_moves_and_cooldowns() -> void:
	_moves.start_juke(1, RUN)
	_moves.reset()
	assert_int(_moves.check_juke(8.0)).is_equal(CarrierMoves.Check.OK)
	assert_bool(_moves.is_freezing()).is_false()


# --- Tackle interaction ---

class MovingCarrier extends Node3D:
	var carrier_moves: CarrierMoves


func _tackle_setup() -> Dictionary:
	var bus := EventsScript.new()
	var machine := MatchStateMachine.new()
	machine.events = bus
	add_child(machine)
	_nodes.append(machine)
	var tackle := Tackle.new()
	tackle.events = bus
	tackle.rng.seed = 7
	tackle.tuning = load(TACKLE_PATH) as TackleTuning
	add_child(tackle)
	_nodes.append(tackle)
	machine.start_match()
	machine.lock_play_calls()
	machine.snap_ball()
	var carrier := MovingCarrier.new()
	carrier.carrier_moves = _moves
	add_child(carrier)
	_nodes.append(carrier)
	var defender := Node3D.new()
	add_child(defender)
	_nodes.append(defender)
	defender.global_position = Vector3(0, 0, 1.0)
	_nodes.append(bus)
	return {"bus": bus, "tackle": tackle, "carrier": carrier, "defender": defender}


func _heavy_tackler() -> TackleParticipant:
	# A mismatch that always wraps without a move, so a whiff is the move's doing.
	return TackleParticipant.create(150.0, 9.0, 50.0, 50.0, 100.0, 100.0)


func _light_carrier() -> TackleParticipant:
	return TackleParticipant.create(60.0, 2.0, 0.0, 0.0)


func test_spin_makes_a_wrap_whiff_and_the_play_goes_on() -> void:
	_tuning.spin_evade_chance_wrap = 1.0
	_moves.start_spin(RUN)
	var s := _tackle_setup()
	var tackle: Tackle = s["tackle"]
	var outcome := tackle.attempt_tackle(s["carrier"], _light_carrier(), s["defender"], _heavy_tackler(),
			Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# Not down: a second attempt after the spin can still end the play.
	_moves.reset()
	var again := tackle.attempt_tackle(s["carrier"], _light_carrier(), s["defender"], _heavy_tackler(),
			Tackle.Attempt.WRAP)
	assert_bool(Tackle.is_down_outcome(again) or again == Tackle.Outcome.STUMBLE or again == Tackle.Outcome.BROKEN_TACKLE).is_true()


func test_juke_makes_a_close_defender_whiff_but_not_a_far_one() -> void:
	_tuning.juke_evade_chance = 1.0
	_moves.start_juke(1, RUN)
	var s := _tackle_setup()
	var tackle: Tackle = s["tackle"]
	var defender: Node3D = s["defender"]
	assert_int(tackle.attempt_tackle(s["carrier"], _light_carrier(), defender, _heavy_tackler(),
			Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# Far defender: the move does not apply, so the normal contest runs. Seeded
	# runs of the same contest give the same answer as a carrier with no moves.
	defender.global_position = Vector3(0, 0, _tuning.juke_freeze_range_m + 1.0)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, _tuning.juke_freeze_range_m + 1.0)).is_equal(0.0)


func test_no_move_means_the_normal_contest() -> void:
	var s := _tackle_setup()
	var tackle: Tackle = s["tackle"]
	var expected := Tackle.resolve_contest(_light_carrier(), _heavy_tackler(), tackle.tuning,
			_seeded(7), Tackle.Attempt.WRAP)
	var outcome := tackle.attempt_tackle(s["carrier"], _light_carrier(), s["defender"], _heavy_tackler(),
			Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(expected)


func test_plain_node_carriers_still_tackle() -> void:
	var s := _tackle_setup()
	var tackle: Tackle = s["tackle"]
	var plain := Node3D.new()
	add_child(plain)
	_nodes.append(plain)
	var outcome := tackle.attempt_tackle(plain, _light_carrier(), s["defender"], _heavy_tackler(),
			Tackle.Attempt.WRAP)
	assert_int(outcome).is_not_equal(Tackle.Outcome.NONE)


func test_spin_frees_a_pinned_carrier_from_the_wall() -> void:
	var s := _tackle_setup()
	var tackle: Tackle = s["tackle"]
	var carrier: Node3D = s["carrier"]
	var defender: Node3D = s["defender"]
	var pin_s := tackle.tuning.wall_pin_duration_s
	assert_bool(tackle.step_wall_pin(pin_s * 0.6, carrier, defender, true)).is_false()
	_moves.start_spin(RUN)
	assert_bool(tackle.step_wall_pin(pin_s * 0.6, carrier, defender, true)).is_false()
	assert_float(tackle.get_wall_pin_elapsed()).is_equal(0.0)
	# The pin must start over after the spin; it does not carry old time.
	_moves.reset()
	assert_bool(tackle.step_wall_pin(pin_s * 0.6, carrier, defender, true)).is_false()
	assert_bool(tackle.step_wall_pin(pin_s * 0.6, carrier, defender, true)).is_true()


func test_without_a_spin_the_pin_downs_the_carrier() -> void:
	var s := _tackle_setup()
	var tackle: Tackle = s["tackle"]
	var pin_s := tackle.tuning.wall_pin_duration_s
	assert_bool(tackle.step_wall_pin(pin_s + 0.01, s["carrier"], s["defender"], true)).is_true()


func _seeded(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func test_style_move_flag_sets_and_clears_when_move_ends() -> void:
	assert_bool(_moves.is_in_style_move()).is_false()
	_moves.start_spin(RUN, true)
	assert_bool(_moves.is_in_style_move()).is_true()
	assert_bool(_moves.is_taunting()).is_false()
	_moves.step(RUN, _tuning.spin_duration_s + 0.01)
	assert_bool(_moves.is_in_style_move()).is_false()


func test_taunt_completes_once_and_can_cancel_into_a_styled_move() -> void:
	assert_int(_moves.check_taunt(0.0)).is_equal(CarrierMoves.Check.TOO_SLOW)
	assert_int(_moves.check_taunt(RUN.length())).is_equal(CarrierMoves.Check.OK)
	_moves.start_taunt()
	assert_bool(_moves.is_taunting()).is_true()
	assert_bool(_moves.is_in_style_move()).is_true()
	# Cancelling a taunt into a styled spin clears taunt without completing it.
	assert_int(_moves.check_spin(RUN.length())).is_equal(CarrierMoves.Check.OK)
	_moves.start_spin(RUN, true)
	assert_bool(_moves.is_taunting()).is_false()
	assert_bool(_moves.is_in_style_move()).is_true()
	_moves.step(RUN, _tuning.spin_duration_s + 0.01)
	assert_bool(_moves.consume_taunt_completed()).is_false()
	# Letting a taunt finish its duration completes once and starts cooldown.
	_moves.reset()
	_moves.start_taunt()
	_moves.step(RUN, _tuning.taunt_duration_s + 0.01)
	assert_bool(_moves.is_taunting()).is_false()
	assert_bool(_moves.consume_taunt_completed()).is_true()
	assert_bool(_moves.consume_taunt_completed()).is_false()
	assert_int(_moves.check_taunt(RUN.length())).is_equal(CarrierMoves.Check.COOLDOWN)


# --- Juke looks and late juke credit (#391) ---

func test_plain_juke_looks_follow_the_weights() -> void:
	_tuning.juke_side_step_weight = 3.0
	_tuning.juke_side_hop_weight = 1.0
	assert_int(_moves.pick_juke_variant(0.0)).is_equal(CarrierMoves.JukeVariant.SIDE_STEP)
	assert_int(_moves.pick_juke_variant(0.74)).is_equal(CarrierMoves.JukeVariant.SIDE_STEP)
	assert_int(_moves.pick_juke_variant(0.76)).is_equal(CarrierMoves.JukeVariant.SIDE_HOP)
	_tuning.juke_side_hop_weight = 0.0
	assert_int(_moves.pick_juke_variant(1.0)).is_equal(CarrierMoves.JukeVariant.SIDE_STEP)


func test_a_style_juke_is_always_the_head_fake_and_moves_like_a_plain_one() -> void:
	var plain := _moves.start_juke(-1, RUN)
	assert_int(_moves.juke_variant).is_not_equal(CarrierMoves.JukeVariant.HEAD_FAKE)
	assert_int(_moves.juke_side).is_equal(-1)
	_moves.reset()
	assert_vector(_moves.start_juke(-1, RUN, true)).is_equal(plain)
	assert_int(_moves.juke_variant).is_equal(CarrierMoves.JukeVariant.HEAD_FAKE)


func test_a_whiff_late_in_the_freeze_is_still_the_jukes() -> void:
	for style: bool in [false, true]:
		_moves.reset()
		_moves.start_juke(1, RUN, style)
		_moves.step(RUN, _tuning.juke_duration_s)
		assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
		assert_bool(_moves.is_freezing()).is_true()
		assert_int(_moves.evading_move()).is_equal(CarrierMoves.State.JUKE)
		assert_bool(_moves.is_style_evade()).is_equal(style)
		# The style move itself is over, so its fumble risk is too.
		assert_bool(_moves.is_in_style_move()).is_false()
		_moves.step(RUN, _tuning.juke_freeze_window_s)
		assert_int(_moves.evading_move()).is_equal(CarrierMoves.State.NONE)


func test_juke_look_weights_are_validated() -> void:
	_tuning.juke_side_step_weight = 0.0
	_tuning.juke_side_hop_weight = 0.0
	assert_array(_tuning.validate()).is_not_empty()


# --- Per-carry move-chaining combo (#452) ---

func test_combo_chains_across_carrier_moves_and_refreshes_window() -> void:
	assert_int(_moves.combo_count).is_equal(0)
	assert_float(_tuning.combo_window_s).is_greater(0.0)
	_moves.start_juke(1, RUN)
	assert_int(_moves.combo_count).is_equal(1)
	_moves.step(RUN, _tuning.juke_duration_s + 0.05)
	_moves.start_spin(RUN)
	assert_int(_moves.combo_count).is_equal(2)
	_moves.step(RUN, _tuning.spin_duration_s + 0.05)
	_moves.start_stiff_arm(RUN)
	assert_int(_moves.combo_count).is_equal(3)
	_moves.step(RUN, _tuning.stiff_arm_cooldown_s + 0.05)
	_moves.start_truck()
	assert_int(_moves.combo_count).is_equal(4)
	_moves.step(RUN, _tuning.truck_duration_s + 0.05)
	_moves.start_hurdle()
	assert_int(_moves.combo_count).is_equal(5)
	assert_float(_moves.combo_time_left()).is_equal_approx(_tuning.combo_window_s, 0.0001)


func test_combo_expires_after_window_and_restarts_at_one() -> void:
	_moves.start_juke(1, RUN)
	assert_int(_moves.combo_count).is_equal(1)
	_moves.step(RUN, _tuning.combo_window_s * 0.5)
	assert_int(_moves.combo_count).is_equal(1)
	_moves.step(RUN, _tuning.combo_window_s * 0.5 + 0.01)
	assert_int(_moves.combo_count).is_equal(0)
	assert_float(_moves.combo_time_left()).is_equal(0.0)
	_moves.start_spin(RUN)
	assert_int(_moves.combo_count).is_equal(1)


func test_combo_resets_on_reset() -> void:
	_moves.start_juke(1, RUN)
	_moves.step(RUN, _tuning.juke_duration_s + 0.05)
	_moves.start_spin(RUN)
	assert_int(_moves.combo_count).is_equal(2)
	_moves.reset()
	assert_int(_moves.combo_count).is_equal(0)
	assert_float(_moves.combo_time_left()).is_equal(0.0)


func test_negative_combo_window_is_invalid() -> void:
	_tuning.combo_window_s = -0.1
	assert_array(_tuning.validate()).is_not_empty()


# --- Juke & Spin i-frames (#571) ---

func test_juke_and_spin_iframe_tuning_validation() -> void:
	assert_float(_tuning.juke_iframe_s).is_greater(0.0)
	assert_float(_tuning.spin_iframe_s).is_greater(0.0)
	_tuning.juke_iframe_s = -0.05
	_tuning.spin_iframe_s = -0.05
	assert_int(_tuning.validate().size()).is_equal(2)


func test_juke_and_spin_iframes_tick_down_and_reset() -> void:
	assert_bool(_moves.is_evading()).is_false()
	_moves.start_juke(1, RUN)
	assert_bool(_moves.is_evading()).is_true()
	_run_for(_tuning.juke_iframe_s * 0.5)
	assert_bool(_moves.is_evading()).is_true()
	_run_for(_tuning.juke_iframe_s * 0.5 + 0.02)
	assert_bool(_moves.is_evading()).is_false()

	_run_for(_tuning.juke_cooldown_s)
	_moves.start_spin(RUN)
	assert_bool(_moves.is_evading()).is_true()
	_moves.reset()
	assert_bool(_moves.is_evading()).is_false()
	assert_int(_moves.evading_move()).is_equal(CarrierMoves.State.NONE)


# --- Move records (#636) ---

func _capture_records() -> Array:
	var got: Array = []
	_moves.move_resolved.connect(func(r: CarrierMoveRecord) -> void: got.append(r))
	return got


func _start_move(kind: int) -> void:
	match kind:
		CarrierMoves.State.JUKE:
			_moves.start_juke(1, RUN)
		CarrierMoves.State.SPIN:
			_moves.start_spin(RUN)
		CarrierMoves.State.DIVE:
			_moves.start_dive(RUN)
		CarrierMoves.State.STIFF_ARM:
			_moves.start_stiff_arm(RUN)
		CarrierMoves.State.HURDLE:
			_moves.start_hurdle()
		CarrierMoves.State.TRUCK:
			_moves.start_truck()
		CarrierMoves.State.TAUNT:
			_moves.start_taunt()


## Every move runs its full duration once, and says so exactly once.
func test_every_move_emits_one_completed_record() -> void:
	var got := _capture_records()
	var cases := [
		[CarrierMoves.State.JUKE, _tuning.juke_duration_s],
		[CarrierMoves.State.SPIN, _tuning.spin_duration_s],
		[CarrierMoves.State.DIVE, _tuning.dive_duration_s],
		[CarrierMoves.State.STIFF_ARM, _tuning.stiff_arm_duration_s],
		[CarrierMoves.State.HURDLE, _tuning.hurdle_duration_s],
		[CarrierMoves.State.TRUCK, _tuning.truck_duration_s],
		[CarrierMoves.State.TAUNT, _tuning.taunt_duration_s],
	]
	for case: Array in cases:
		_moves.reset()
		got.clear()
		_start_move(case[0])
		_moves.step(RUN, float(case[1]) + 0.001)
		assert_array(got).has_size(1)
		assert_int(got[0].kind).is_equal(case[0])
		assert_int(got[0].result).is_equal(CarrierMoveRecord.Result.COMPLETED)
		assert_int(got[0].combo).is_equal(1)
		# A taunt is the only move that is a style move by itself (#270).
		assert_bool(got[0].style).is_equal(case[0] == CarrierMoves.State.TAUNT)
		if case[0] == CarrierMoves.State.JUKE:
			assert_bool(got[0].variant != CarrierMoveRecord.NO_VARIANT).is_true()
		else:
			assert_int(got[0].variant).is_equal(CarrierMoveRecord.NO_VARIANT)


## Cutting a taunt short is an interruption, not a completion (#270, #636).
func test_a_taunt_cancelled_into_a_spin_is_interrupted_not_completed() -> void:
	var got := _capture_records()
	_moves.start_taunt()
	_moves.start_spin(RUN, true)
	assert_array(got).has_size(1)
	assert_int(got[0].kind).is_equal(CarrierMoves.State.TAUNT)
	assert_int(got[0].result).is_equal(CarrierMoveRecord.Result.INTERRUPTED)
	assert_bool(got[0].style).is_true()
	assert_bool(_moves.consume_taunt_completed()).is_false()


## A whiff late in the juke freeze is still the juke's, look and style included.
func test_a_late_juke_keeps_its_look_and_style_in_the_beat_record() -> void:
	var got := _capture_records()
	_moves.start_juke(1, RUN, true)
	_moves.step(RUN, _tuning.juke_duration_s)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
	_moves.record_beat_tackle()
	assert_array(got).has_size(2)
	assert_int(got[0].result).is_equal(CarrierMoveRecord.Result.COMPLETED)
	assert_int(got[1].kind).is_equal(CarrierMoves.State.JUKE)
	assert_int(got[1].result).is_equal(CarrierMoveRecord.Result.BEAT_TACKLE)
	assert_int(got[1].variant).is_equal(CarrierMoves.JukeVariant.HEAD_FAKE)
	assert_bool(got[1].style).is_true()


func test_a_beat_record_carries_the_combo_it_landed_on() -> void:
	var got := _capture_records()
	_moves.start_juke(1, RUN)
	_moves.start_spin(RUN)
	_moves.start_spin(RUN)
	got.clear()
	_moves.record_beat_tackle()
	assert_array(got).has_size(1)
	assert_int(got[0].kind).is_equal(CarrierMoves.State.SPIN)
	assert_int(got[0].combo).is_equal(3)


## The play ending mid-move cuts it short, and only once.
func test_reset_interrupts_a_move_cut_short_by_the_whistle() -> void:
	var got := _capture_records()
	_moves.start_juke(1, RUN)
	_moves.reset()
	assert_array(got).has_size(1)
	assert_int(got[0].kind).is_equal(CarrierMoves.State.JUKE)
	assert_int(got[0].result).is_equal(CarrierMoveRecord.Result.INTERRUPTED)
	got.clear()
	_moves.reset()
	assert_array(got).is_empty()


## A move that never starts records nothing.
func test_a_refused_move_emits_no_record() -> void:
	var got := _capture_records()
	assert_int(_moves.check_juke(0.0)).is_equal(CarrierMoves.Check.TOO_SLOW)
	assert_array(got).is_empty()
	_moves.start_juke(1, RUN)
	got.clear()
	assert_int(_moves.check_spin(RUN.length())).is_equal(CarrierMoves.Check.BUSY)
	assert_array(got).is_empty()
