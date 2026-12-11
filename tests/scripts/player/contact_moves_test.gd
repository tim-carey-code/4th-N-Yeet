# Tests for the stiff arm, hurdle and truck math (issue #119): CarrierMoves
# checks, cooldowns, evade chances (side, range, mass) and the Tackle
# interaction. Numbers come from data/players/carrier_move_tuning.tres.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/players/carrier_move_tuning.tres"
const TACKLE_PATH := "res://data/rules/tackle_tuning.tres"
const DT := 1.0 / 60.0
const RUN := Vector3(0, 0, 8.0)

var _tuning: CarrierMoveTuning
var _moves: CarrierMoves
var _nodes: Array[Node] = []


class MovingCarrier extends Node3D:
	var carrier_moves: CarrierMoves
	var rewards := 0

	func reward_ankle_breaker() -> void:
		rewards += 1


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


func _run_for(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_moves.step(RUN, DT)


func test_data_file_is_valid() -> void:
	assert_array(Array(_tuning.validate())).is_empty()


func test_bad_values_are_invalid() -> void:
	_tuning.stiff_arm_evade_chance_wrap = 1.5
	assert_array(Array(_tuning.validate())).is_not_empty()
	_tuning.stiff_arm_evade_chance_wrap = 0.5
	_tuning.truck_duration_s = 0.0
	assert_array(Array(_tuning.validate())).is_not_empty()
	_tuning.truck_duration_s = 0.4
	_tuning.stiff_arm_side_min = 2.0
	assert_array(Array(_tuning.validate())).is_not_empty()


# --- Stiff arm ---

func test_stiff_arm_costs_a_little_speed_and_has_a_cooldown() -> void:
	var run := _moves.start_stiff_arm(RUN)
	assert_float(run.length()).is_equal_approx(RUN.length() * (1.0 - _tuning.stiff_arm_speed_cost), 0.001)
	assert_int(_moves.state).is_equal(CarrierMoves.State.STIFF_ARM)
	_run_for(_tuning.stiff_arm_duration_s + 0.05)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
	assert_int(_moves.check_stiff_arm(8.0)).is_equal(CarrierMoves.Check.COOLDOWN)
	_run_for(_tuning.stiff_arm_cooldown_s)
	assert_int(_moves.check_stiff_arm(8.0)).is_equal(CarrierMoves.Check.OK)


func test_stiff_arm_needs_speed_and_a_free_body() -> void:
	assert_int(_moves.check_stiff_arm(0.2)).is_equal(CarrierMoves.Check.TOO_SLOW)
	_moves.start_spin(RUN)
	assert_int(_moves.check_stiff_arm(8.0)).is_equal(CarrierMoves.Check.BUSY)


func test_stiff_arm_beats_a_wrap_from_the_side() -> void:
	_moves.start_stiff_arm(RUN)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, 1.0)) \
			.is_equal_approx(_tuning.stiff_arm_evade_chance_wrap, 0.0001)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_greater(
			_moves.evade_chance(Tackle.Attempt.BIG_HIT, 1.0))


func test_stiff_arm_does_nothing_to_a_tackler_ahead_or_out_of_reach() -> void:
	_moves.start_stiff_arm(RUN)
	var ahead := _moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, _tuning.stiff_arm_side_min - 0.1)
	assert_float(ahead).is_equal(0.0)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, _tuning.stiff_arm_range_m + 0.1)).is_equal(0.0)


func test_side_fraction_follows_the_run_direction() -> void:
	_moves.step(RUN, DT)
	assert_float(_moves.side_fraction(Vector3(1, 0, 0))).is_equal_approx(1.0, 0.001)
	assert_float(_moves.side_fraction(Vector3(-2, 0, 0))).is_equal_approx(1.0, 0.001)
	assert_float(_moves.side_fraction(Vector3(0, 0, 1))).is_equal_approx(0.0, 0.001)
	assert_float(_moves.side_fraction(Vector3(1, 0, 1))).is_equal_approx(0.707, 0.01)


func test_stiff_arm_window_closes() -> void:
	_moves.start_stiff_arm(RUN)
	_run_for(_tuning.stiff_arm_duration_s + 0.05)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_equal(0.0)


# --- Hurdle ---

func test_hurdle_leaps_a_diving_defender_but_not_a_standing_high_tackle() -> void:
	assert_int(_moves.check_hurdle()).is_equal(CarrierMoves.Check.OK)
	_moves.start_hurdle()
	assert_float(_moves.evade_chance(Tackle.Attempt.DIVE, 1.0)).is_equal_approx(_tuning.hurdle_evade_chance_dive, 0.0001)
	assert_float(_moves.evade_chance(Tackle.Attempt.BIG_HIT, 1.0)).is_equal(0.0)
	assert_float(_moves.evade_chance(Tackle.Attempt.DIVE, 1.0)).is_greater(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0))


func test_hurdle_needs_the_defender_close_and_ends_after_its_window() -> void:
	_moves.start_hurdle()
	assert_float(_moves.evade_chance(Tackle.Attempt.DIVE, _tuning.hurdle_range_m + 0.2)).is_equal(0.0)
	assert_int(_moves.check_hurdle()).is_equal(CarrierMoves.Check.BUSY)
	_run_for(_tuning.hurdle_duration_s + 0.05)
	assert_int(_moves.state).is_equal(CarrierMoves.State.NONE)
	assert_float(_moves.evade_chance(Tackle.Attempt.DIVE, 1.0)).is_equal(0.0)


# --- Truck ---

func test_truck_runs_through_a_smaller_defender_more_often() -> void:
	_moves.start_truck()
	var even := _moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, 0.0, 1.0)
	var smaller := _moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, 0.0, 1.25)
	var bigger := _moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, 0.0, 0.8)
	assert_float(even).is_equal_approx(_tuning.truck_evade_chance, 0.0001)
	assert_float(smaller).is_greater(even)
	assert_float(bigger).is_less(even)


func test_truck_works_from_any_side_and_a_big_hit_is_harder_to_run_through() -> void:
	_moves.start_truck()
	var ahead := _moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, 0.0)
	assert_float(ahead).is_greater(0.0)
	assert_float(_moves.evade_chance(Tackle.Attempt.BIG_HIT, 1.0, 50.0, 0.0)) \
			.is_equal_approx(ahead * _tuning.truck_big_hit_scale, 0.0001)
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, _tuning.truck_range_m + 0.1)).is_equal(0.0)


func test_truck_chance_is_capped_at_one() -> void:
	_moves.start_truck()
	assert_float(_moves.evade_chance(Tackle.Attempt.WRAP, 1.0, 50.0, 0.0, 50.0)).is_equal(1.0)


func test_truck_shares_the_stiff_arm_cooldown() -> void:
	_moves.start_truck()
	_run_for(_tuning.truck_duration_s + 0.05)
	assert_int(_moves.check_stiff_arm(8.0)).is_equal(CarrierMoves.Check.COOLDOWN)
	assert_int(_moves.check_truck(8.0)).is_equal(CarrierMoves.Check.COOLDOWN)
	_run_for(_tuning.truck_cooldown_s)
	assert_int(_moves.check_truck(8.0)).is_equal(CarrierMoves.Check.OK)


# --- Tackle interaction ---

func _setup(defender_at: Vector3) -> Dictionary:
	var bus := EventsScript.new()
	var machine := MatchStateMachine.new()
	machine.events = bus
	add_child(machine)
	var tackle := Tackle.new()
	tackle.events = bus
	tackle.rng.seed = 7
	tackle.tuning = load(TACKLE_PATH) as TackleTuning
	add_child(tackle)
	machine.start_match()
	machine.lock_play_calls()
	machine.snap_ball()
	var carrier := MovingCarrier.new()
	carrier.carrier_moves = _moves
	add_child(carrier)
	var defender := Node3D.new()
	add_child(defender)
	defender.global_position = defender_at
	_nodes.append_array([bus, machine, tackle, carrier, defender])
	return {"tackle": tackle, "carrier": carrier, "defender": defender}


func _wrapper() -> TackleParticipant:
	# A mismatch that wraps without a move, so a whiff is the move's doing.
	return TackleParticipant.create(150.0, 9.0, 50.0, 50.0, 100.0, 100.0)


func _carrier_participant(mass_kg: float = 95.0) -> TackleParticipant:
	return TackleParticipant.create(mass_kg, 2.0, 0.0, 0.0)


func test_stiff_arm_makes_a_side_wrap_whiff_and_says_so() -> void:
	_tuning.stiff_arm_evade_chance_wrap = 1.0
	_moves.step(RUN, DT)
	_moves.start_stiff_arm(RUN)
	var s := _setup(Vector3(1.0, 0, 0.0))
	var beaten: Array = []
	(s["tackle"] as Tackle).move_beat_tackle.connect(func(_c: Node3D, _t: Node3D, move: int) -> void: beaten.append(move))
	var outcome := (s["tackle"] as Tackle).attempt_tackle(s["carrier"], _carrier_participant(), s["defender"],
			_wrapper(), Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_array(beaten).is_equal([CarrierMoves.State.STIFF_ARM])


func test_a_juke_that_beats_a_tackler_rewards_the_carrier() -> void:
	_tuning.juke_evade_chance = 1.0
	_moves.step(RUN, DT)
	_moves.start_juke(1, RUN)
	var s := _setup(Vector3(1.0, 0, 0.0))
	(s["tackle"] as Tackle).attempt_tackle(s["carrier"], _carrier_participant(), s["defender"],
			_wrapper(), Tackle.Attempt.WRAP)
	assert_int((s["carrier"] as MovingCarrier).rewards).is_equal(1)


func test_a_stiff_arm_that_beats_a_tackler_gets_no_ankle_breaker() -> void:
	_tuning.stiff_arm_evade_chance_wrap = 1.0
	_moves.step(RUN, DT)
	_moves.start_stiff_arm(RUN)
	var s := _setup(Vector3(1.0, 0, 0.0))
	(s["tackle"] as Tackle).attempt_tackle(s["carrier"], _carrier_participant(), s["defender"],
			_wrapper(), Tackle.Attempt.WRAP)
	assert_int((s["carrier"] as MovingCarrier).rewards).is_equal(0)


func test_stiff_arm_does_not_stop_a_tackler_straight_ahead() -> void:
	_tuning.stiff_arm_evade_chance_wrap = 1.0
	_moves.step(RUN, DT)
	_moves.start_stiff_arm(RUN)
	var s := _setup(Vector3(0.0, 0, 1.0))
	var beaten: Array = []
	(s["tackle"] as Tackle).move_beat_tackle.connect(func(_c: Node3D, _t: Node3D, _m: int) -> void: beaten.append(1))
	(s["tackle"] as Tackle).attempt_tackle(s["carrier"], _carrier_participant(), s["defender"],
			_wrapper(), Tackle.Attempt.WRAP)
	assert_array(beaten).is_empty()


func test_hurdle_makes_a_dive_tackle_whiff_but_a_big_hit_lands() -> void:
	_tuning.hurdle_evade_chance_dive = 1.0
	_moves.start_hurdle()
	var s := _setup(Vector3(0.0, 0, 1.0))
	var tackle: Tackle = s["tackle"]
	assert_int(tackle.attempt_tackle(s["carrier"], _carrier_participant(), s["defender"], _wrapper(),
			Tackle.Attempt.DIVE)).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# A standing big hit gets the normal contest: the hurdle never saves from it. (The
	# hurdled defender is on the turf now, #514, so a second defender makes the hit.)
	var second := Node3D.new()
	add_child(second)
	_nodes.append(second)
	second.global_position = Vector3(0.0, 0, 1.2)
	var big := tackle.attempt_tackle(s["carrier"], _carrier_participant(), second, _wrapper(),
			Tackle.Attempt.BIG_HIT)
	assert_int(big).is_not_equal(Tackle.Outcome.NONE)
	assert_float(_moves.evade_chance(Tackle.Attempt.BIG_HIT, 1.0)).is_equal(0.0)


func test_truck_beats_a_light_tackler_that_would_otherwise_win() -> void:
	_tuning.truck_evade_chance = 1.0
	_moves.start_truck()
	var s := _setup(Vector3(0.0, 0, 1.0))
	var light := TackleParticipant.create(60.0, 9.0, 50.0, 50.0, 100.0, 100.0)
	var outcome := (s["tackle"] as Tackle).attempt_tackle(s["carrier"], _carrier_participant(110.0), s["defender"],
			light, Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)


func test_truck_mass_reaches_the_chance_through_the_tackle() -> void:
	# 0.6 base chance. Over many seeded tries, a lighter tackler is beaten more.
	_moves.start_truck()
	var s := _setup(Vector3(0.0, 0, 1.0))
	var tackle: Tackle = s["tackle"]
	var counts := {"light": 0, "heavy": 0}
	for i in 200:
		tackle.rng.seed = i
		if tackle._evaded_by_move(s["carrier"], s["defender"], Tackle.Attempt.WRAP,
				_carrier_participant(100.0), TackleParticipant.create(80.0, 5.0)):
			counts["light"] += 1
		tackle.rng.seed = i
		if tackle._evaded_by_move(s["carrier"], s["defender"], Tackle.Attempt.WRAP,
				_carrier_participant(100.0), TackleParticipant.create(125.0, 5.0)):
			counts["heavy"] += 1
	assert_int(counts["light"]).is_greater(counts["heavy"])


# --- Style stiff arm toss (#391) ---

class TossableDefender:
	extends Node3D
	var launch := Vector3.ZERO
	var wall_moves := WallMoves.new()

	func apply_knockback(v: Vector3) -> void:
		launch = v


## Swings a wrap at a stiff arming carrier from the side; returns the defender.
func _stiff_arm_a_defender(style: bool, evade_chance: float, in_wall_move := false) -> TossableDefender:
	_tuning.stiff_arm_evade_chance_wrap = evade_chance
	_moves.reset()
	_moves.step(RUN, DT)
	_moves.start_stiff_arm(RUN, style)
	var s := _setup(Vector3.ZERO)
	var defender := TossableDefender.new()
	add_child(defender)
	defender.global_position = Vector3(1.0, 0.0, 0.0)
	if in_wall_move:
		defender.wall_moves.state = WallMoves.State.WALL_CATCH
	_nodes.append(defender)
	(s["tackle"] as Tackle).attempt_tackle(s["carrier"], _carrier_participant(), defender,
			_wrapper(), Tackle.Attempt.WRAP)
	return defender


func test_a_style_stiff_arm_tosses_the_beaten_tackler_away() -> void:
	var launch := _stiff_arm_a_defender(true, 1.0).launch
	assert_float(launch.x).is_equal_approx(_tuning.style_stiff_arm_toss_mps, 0.001)
	assert_float(launch.y).is_equal_approx(_tuning.style_stiff_arm_toss_pop_mps, 0.001)


func test_nothing_else_tosses_a_tackler() -> void:
	assert_vector(_stiff_arm_a_defender(false, 1.0).launch).is_equal(Vector3.ZERO)
	assert_vector(_stiff_arm_a_defender(true, 0.0).launch).is_equal(Vector3.ZERO)
	assert_vector(_stiff_arm_a_defender(true, 1.0, true).launch).is_equal(Vector3.ZERO)
	_tuning.style_stiff_arm_toss_mps = 0.0
	assert_vector(_stiff_arm_a_defender(true, 1.0).launch).is_equal(Vector3.ZERO)
