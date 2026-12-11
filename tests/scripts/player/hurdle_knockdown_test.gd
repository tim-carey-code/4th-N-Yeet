# Tests for the hurdle knockdown (issue #514): a hurdle that beats a tackle puts
# the tackler on the turf, then he gets up slowly. Numbers come from
# data/rules/tackle_tuning.tres.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/players/carrier_move_tuning.tres"
const TACKLE_PATH := "res://data/rules/tackle_tuning.tres"
const DT := 0.05
const RUN := Vector3(0, 0, 8.0)

var _bus: Node
var _tackle: Tackle
var _machine: MatchStateMachine
var _moves: CarrierMoves
var _carrier: MovingCarrier
var _defender: Body
var _nodes: Array[Node] = []


class Mover extends RefCounted:
	var hold_scale := 1.0


class Body extends Node3D:
	var movement := Mover.new()


class MovingCarrier extends Node3D:
	var carrier_moves: CarrierMoves


func before_test() -> void:
	var move_tuning := (load(TUNING_PATH) as CarrierMoveTuning).duplicate() as CarrierMoveTuning
	move_tuning.hurdle_evade_chance_dive = 1.0
	move_tuning.stiff_arm_evade_chance_wrap = 1.0
	_moves = CarrierMoves.new(move_tuning)
	_bus = EventsScript.new()
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	add_child(_machine)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.rng.seed = 7
	_tackle.tuning = (load(TACKLE_PATH) as TackleTuning).duplicate() as TackleTuning
	_tackle.tuning.hurdle_knockdown_s = 1.0
	_tackle.tuning.hurdle_getup_s = 0.4
	_tackle.tuning.hurdle_getup_speed_scale = 0.35
	add_child(_tackle)
	_machine.start_match()
	_machine.lock_play_calls()
	_machine.snap_ball()
	_carrier = MovingCarrier.new()
	_carrier.carrier_moves = _moves
	add_child(_carrier)
	_defender = Body.new()
	add_child(_defender)
	_defender.global_position = Vector3(0.0, 0.0, 1.0)
	_nodes.append_array([_machine, _tackle, _carrier, _defender])


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	if is_instance_valid(_bus):
		_bus.free()


func _wrapper() -> TackleParticipant:
	return TackleParticipant.create(150.0, 9.0, 50.0, 50.0, 100.0, 100.0)


func _carrier_participant() -> TackleParticipant:
	return TackleParticipant.create(95.0, 2.0, 0.0, 0.0)


func _hurdle_the_defender() -> int:
	_moves.start_hurdle()
	return _tackle.attempt_tackle(_carrier, _carrier_participant(), _defender, _wrapper(), Tackle.Attempt.DIVE)


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_tackle._physics_process(DT)


func test_data_file_is_valid() -> void:
	assert_array(Array(_tackle.tuning.validate())).is_empty()


func test_bad_values_are_invalid() -> void:
	_tackle.tuning.hurdle_getup_speed_scale = 1.5
	assert_bool(_tackle.tuning.validate().is_empty()).is_false()
	_tackle.tuning.hurdle_getup_speed_scale = 0.0
	assert_bool(_tackle.tuning.validate().is_empty()).is_false()
	_tackle.tuning.hurdle_knockdown_s = -1.0
	assert_bool(_tackle.tuning.validate().is_empty()).is_false()


func test_a_hurdle_that_beats_a_dive_puts_the_tackler_down() -> void:
	var hurdled: Array = []
	_tackle.tackler_hurdled.connect(func(c: Node3D, t: Node3D) -> void: hurdled.append([c, t]))
	var outcome := _hurdle_the_defender()
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_array(hurdled).is_equal([[_carrier, _defender]])
	assert_bool(_tackle.is_hurdled(_defender)).is_true()
	assert_float(_defender.movement.hold_scale).is_equal(0.0)


func test_a_downed_tackler_cannot_tackle() -> void:
	_hurdle_the_defender()
	_moves.reset()
	var outcome := _tackle.attempt_tackle(_carrier, _carrier_participant(), _defender, _wrapper(), Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.NONE)


func test_he_stays_down_then_gets_up_slowly_then_is_free() -> void:
	var ups: Array = []
	_tackle.tackler_up.connect(func(t: Node3D) -> void: ups.append(t))
	_hurdle_the_defender()
	_tick(0.8)
	assert_bool(_tackle.is_hurdled(_defender)).is_true()
	_tick(0.35)
	assert_bool(_tackle.is_hurdled(_defender)).is_false()
	assert_bool(_tackle.is_getting_up_from_hurdle(_defender)).is_true()
	assert_float(_defender.movement.hold_scale).is_equal_approx(0.35, 0.001)
	_tick(0.5)
	assert_bool(_tackle.is_getting_up_from_hurdle(_defender)).is_false()
	assert_float(_defender.movement.hold_scale).is_equal(1.0)
	assert_array(ups).is_equal([_defender])


func test_off_by_default() -> void:
	_tackle.tuning.hurdle_knockdown_s = 0.0
	_hurdle_the_defender()
	assert_bool(_tackle.is_getting_up_from_hurdle(_defender)).is_false()
	assert_float(_defender.movement.hold_scale).is_equal(1.0)


func test_another_move_that_beats_a_tackle_does_not_knock_down() -> void:
	_defender.global_position = Vector3(1.0, 0.0, 0.0)
	_moves.step(RUN, DT)
	_moves.start_stiff_arm(RUN)
	var outcome := _tackle.attempt_tackle(_carrier, _carrier_participant(), _defender, _wrapper(), Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_bool(_tackle.is_getting_up_from_hurdle(_defender)).is_false()


func test_a_new_phase_puts_him_back_on_his_feet() -> void:
	_hurdle_the_defender()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_tackle.is_getting_up_from_hurdle(_defender)).is_false()
	assert_float(_defender.movement.hold_scale).is_equal(1.0)
