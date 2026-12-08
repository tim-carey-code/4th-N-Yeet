# Tests for HumanTackle (issue #28): a human defender's tackle button.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _tackle: Tackle
var _tuning: DefenseAITuning
var _nodes: Array = []
var _downs := 0


func before_test() -> void:
	_downs = 0
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _downs += 1)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.tuning = (_tackle.tuning as TackleTuning).duplicate()
	add_child(_tackle)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_tuning = load("res://data/difficulty/defense_ai_default.tres")


func after_test() -> void:
	for n in _nodes + [_tackle]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(at_x: float) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = false
	add_child(b)
	b.global_position = Vector3(at_x, 0, 0)
	_nodes.append(b)
	return b


func test_out_of_reach_tries_nothing() -> void:
	var ht := HumanTackle.new()
	var far := _body(_tuning.dive_range_yd * ArenaData.YARDS_TO_METERS + 2.0)
	assert_int(ht.attempt(_body(0.0), far, _tackle, _tuning, true, false)).is_equal(Tackle.Outcome.NONE)
	assert_int(ht.attempt(_body(0.0), far, _tackle, _tuning, false, false)).is_equal(Tackle.Outcome.NONE)


func test_a_dive_reaches_further_than_a_wrap() -> void:
	var ht := HumanTackle.new()
	var between := (_tuning.wrap_range_yd + _tuning.dive_range_yd) / 2.0 * ArenaData.YARDS_TO_METERS
	assert_int(ht.attempt(_body(0.0), _body(between), _tackle, _tuning, false, false)).is_equal(Tackle.Outcome.NONE)
	assert_int(ht.attempt(_body(0.0), _body(between), _tackle, _tuning, true, false)).is_not_equal(Tackle.Outcome.NONE)


func test_a_miss_makes_the_human_wait_to_try_again() -> void:
	var ht := HumanTackle.new()
	var tackler := _body(0.0)
	var carrier := _body(0.5)
	var tries := 0
	# Retry until one try doesn't bring the carrier down (resolve odds are random).
	while tries < 50:
		tries += 1
		_tackle._down_this_play = false
		var o := ht.attempt(tackler, carrier, _tackle, _tuning, false, false)
		if o != Tackle.Outcome.NONE and not Tackle.is_down_outcome(o):
			break
	assert_float(ht.recover_s).is_equal_approx(_tuning.missed_tackle_recover_s, 0.0001)
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, false, false)).is_equal(Tackle.Outcome.NONE)
	ht.advance(_tuning.missed_tackle_recover_s + 0.01)
	_tackle._down_this_play = false
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, false, false)).is_not_equal(Tackle.Outcome.NONE)
