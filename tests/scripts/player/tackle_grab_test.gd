# Tests for the grab and break free (Haymaker): a wrap grabs the carrier first; he
# mashes free, pitches a lateral, or goes down when the window ends; more
# defenders pile on and the scrum goes down together.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/rules/tackle_tuning.tres"
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _tackle: Tackle
var _nodes: Array = []
var _downs: Array = []
var _resolved: Array = []
var _grabs: Array = []
var _ends: Array = []


func before_test() -> void:
	_downs.clear()
	_resolved.clear()
	_grabs.clear()
	_ends.clear()
	_bus = EventsScript.new()
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.grab_requires_floor = false
	_tackle.tuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	# Every contest is a wrap, never a fumble.
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.grab_cpu_escape_chance = 0.0
	_tackle.tuning.grab_cpu_throw_chance = 0.0
	add_child(_tackle)
	_tackle.set_physics_process(false)
	_tackle.carrier_down.connect(func(c: Node3D, o: int) -> void: _downs.append([c, o]))
	_tackle.tackle_resolved.connect(func(_c: Node3D, _t: Node3D, o: int) -> void: _resolved.append(o))
	_tackle.grab_started.connect(func(c: Node3D, t: Node3D, w: float) -> void: _grabs.append([c, t, w]))
	_tackle.grab_ended.connect(func(_c: Node3D, _t: Node3D, e: bool) -> void: _ends.append(e))
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)


func after_test() -> void:
	for n in _nodes + [_tackle]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(x: float, human := false) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = human
	b.carrier_moves_need_ball = false
	b.set_physics_process(false)
	add_child(b)
	b.global_position = Vector3(x, 0, 0)
	_nodes.append(b)
	return b


func _wrap(carrier: PlayerController, tackler: PlayerController) -> Tackle.Outcome:
	return _tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0),
			tackler, TackleParticipant.create(95.0, 6.0))


func test_tuning_has_grabs_on() -> void:
	var t: TackleTuning = load(TUNING_PATH)
	assert_array(t.validate()).is_empty()
	assert_float(t.grab_window_s).is_greater(0.0)
	assert_int(t.grab_presses_needed).is_greater(0)


func test_a_one_on_one_wrap_grabs_first_then_downs_when_the_window_ends() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	assert_int(_wrap(carrier, tackler)).is_equal(Tackle.Outcome.NONE)
	assert_bool(_tackle.is_grabbed(carrier)).is_true()
	assert_bool(_tackle.is_grabbing(tackler)).is_true()
	assert_int(_grabs.size()).is_equal(1)
	assert_array(_downs).is_empty()
	# Both are slowed while the grab lasts.
	assert_float(_tackle.hold_scale_for(carrier)).is_equal(_tackle.tuning.grab_speed_scale)
	assert_float(_tackle.hold_scale_for(tackler)).is_equal(_tackle.tuning.grab_speed_scale)
	for i in int(_tackle.tuning.grab_window_s / STEP) + 2:
		_tackle.step_grab(STEP)
	assert_int(_downs.size()).is_equal(1)
	assert_int(_downs[0][1]).is_equal(Tackle.Outcome.WRAP)
	assert_bool(_tackle.is_grabbed(carrier)).is_false()
	assert_float(_tackle.hold_scale_for(carrier)).is_equal(1.0)
	assert_array(_ends).is_equal([false])


func test_mashing_breaks_free() -> void:
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	for i in _tackle.tuning.grab_presses_needed - 1:
		_tackle.grab_mash()
	assert_bool(_tackle.is_grabbed(carrier)).is_true()
	assert_float(_tackle.grab_progress()).is_greater(0.5)
	_tackle.grab_mash()
	assert_bool(_tackle.is_grabbed(carrier)).is_false()
	assert_array(_ends).is_equal([true])
	assert_int(_resolved.back()).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# Thrown off: the grabber is knocked away from the carrier.
	assert_float(tackler.velocity.x).is_greater(0.0)
	for i in int(_tackle.tuning.grab_window_s / STEP) + 2:
		_tackle.step_grab(STEP)
	assert_array(_downs).is_empty()


func test_with_piles_off_a_second_defender_finishes_it() -> void:
	_tackle.tuning.grab_pile_hold_s = 0.0
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var second := _body(-0.7)
	_wrap(carrier, tackler)
	assert_int(_wrap(carrier, tackler)).is_equal(Tackle.Outcome.NONE)
	assert_array(_downs).is_empty()
	assert_int(_wrap(carrier, second)).is_equal(Tackle.Outcome.WRAP)
	assert_int(_downs.size()).is_equal(1)
	assert_bool(_tackle.is_grabbed(carrier)).is_false()


func test_a_second_defender_piles_on_and_the_scrum_goes_down_after_the_hold() -> void:
	var piles: Array = []
	_tackle.pile_joined.connect(func(_c: Node3D, d: Node3D, n: int) -> void: piles.append([d, n]))
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var second := _body(-0.7)
	var third := _body(0.0)
	_wrap(carrier, tackler)
	# Burn most of the window first: the pile's hold is what is left, not more.
	_tackle.step_grab(0.1)
	assert_int(_wrap(carrier, second)).is_equal(Tackle.Outcome.NONE)
	assert_bool(_tackle.is_piling(second)).is_true()
	assert_bool(_tackle.is_grabbed(carrier)).is_true()
	assert_float(_tackle.grab_left_s()).is_equal_approx(_tackle.tuning.grab_pile_hold_s, 0.001)
	assert_float(_tackle.hold_scale_for(second)).is_equal(_tackle.tuning.grab_speed_scale)
	# A piled defender can't tackle again; a third joins too.
	assert_int(_wrap(carrier, second)).is_equal(Tackle.Outcome.NONE)
	assert_int(_wrap(carrier, third)).is_equal(Tackle.Outcome.NONE)
	assert_array(piles).is_equal([[second, 1], [third, 2]])
	assert_array(_downs).is_empty()
	for i in int(_tackle.tuning.grab_pile_hold_s / STEP) + 2:
		_tackle.step_grab(STEP)
	assert_int(_downs.size()).is_equal(1)
	assert_int(_downs[0][1]).is_equal(Tackle.Outcome.WRAP)
	assert_array(_tackle.last_pile()).is_equal([second, third])
	assert_float(_tackle.hold_scale_for(second)).is_equal(1.0)
	# The next snap forgets the pile.
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.WHISTLE, false)
	assert_array(_tackle.last_pile()).is_empty()


func test_a_full_pile_finishes_the_tackle() -> void:
	_tackle.tuning.grab_pile_max = 1
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	assert_int(_wrap(carrier, _body(-0.7))).is_equal(Tackle.Outcome.NONE)
	assert_int(_wrap(carrier, _body(0.0))).is_equal(Tackle.Outcome.WRAP)
	assert_int(_downs.size()).is_equal(1)


func test_a_pile_takes_more_presses_to_break_and_knocks_everyone_off() -> void:
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	var second := _body(-0.7)
	_wrap(carrier, tackler)
	_wrap(carrier, second)
	var needed := _tackle.tuning.grab_presses_needed + _tackle.tuning.grab_pile_extra_presses
	assert_int(_tackle.grab_presses_now()).is_equal(needed)
	for i in needed - 1:
		_tackle.grab_mash()
	assert_bool(_tackle.is_grabbed(carrier)).is_true()
	_tackle.grab_mash()
	assert_array(_ends).is_equal([true])
	assert_float(tackler.velocity.x).is_greater(0.0)
	assert_float(second.velocity.x).is_less(0.0)


func test_a_cpu_grabber_throws_at_once_when_the_pile_arrives() -> void:
	_tackle.tuning.grab_cpu_throw_chance = 1.0
	var thrown: Array = []
	_tackle.player_thrown.connect(func(c: Node3D, _t: Node3D) -> void: thrown.append(c))
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	assert_int(_wrap(carrier, _body(-0.7))).is_equal(Tackle.Outcome.NONE)
	assert_array(thrown).is_equal([carrier])
	assert_int(_downs.size()).is_equal(1)
	assert_int(_downs[0][1]).is_equal(Tackle.Outcome.BIG_HIT)


func test_a_gang_wrap_grabs_too() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var outcome := _tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0),
			tackler, TackleParticipant.create(95.0, 6.0), Tackle.Attempt.WRAP, 1)
	assert_int(outcome).is_equal(Tackle.Outcome.NONE)
	assert_int(_grabs.size()).is_equal(1)


func test_with_gang_grabs_off_a_gang_tackle_or_dive_finishes_at_once() -> void:
	_tackle.tuning.grab_gang_tackles = false
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var outcome := _tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0),
			tackler, TackleParticipant.create(95.0, 6.0), Tackle.Attempt.WRAP, 1)
	assert_int(outcome).is_equal(Tackle.Outcome.WRAP)
	assert_int(_downs.size()).is_equal(1)
	assert_int(_grabs.size()).is_equal(0)


func test_a_dive_finishes_at_once() -> void:
	# A dive adds whiff weight on an unseeded roll: take it out so it always wraps.
	_tackle.tuning.dive_attempt_whiff_bonus = 0.0
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var outcome := _tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0),
			tackler, TackleParticipant.create(95.0, 6.0), Tackle.Attempt.DIVE, 0)
	assert_int(outcome).is_equal(Tackle.Outcome.WRAP)
	assert_int(_grabs.size()).is_equal(0)


func test_a_cpu_carrier_can_break_free_on_his_own() -> void:
	_tackle.tuning.grab_cpu_escape_chance = 1.0
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	for i in int(_tackle.tuning.grab_window_s / STEP) + 2:
		_tackle.step_grab(STEP)
	assert_array(_downs).is_empty()
	assert_array(_ends).is_equal([true])


func test_grabs_off_at_zero_window_downs_at_once() -> void:
	_tackle.tuning.grab_window_s = 0.0
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	assert_int(_wrap(carrier, tackler)).is_equal(Tackle.Outcome.WRAP)
	assert_int(_downs.size()).is_equal(1)


func test_the_whistle_clears_a_grab() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	_bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	assert_bool(_tackle.is_grabbed(carrier)).is_false()
	assert_float(_tackle.hold_scale_for(carrier)).is_equal(1.0)


func test_the_grabber_throws_the_carrier_as_a_big_hit() -> void:
	var thrown: Array = []
	_tackle.player_thrown.connect(func(c: Node3D, t: Node3D) -> void: thrown.append([c, t]))
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	assert_int(_tackle.grab_throw()).is_equal(Tackle.Outcome.BIG_HIT)
	assert_int(thrown.size()).is_equal(1)
	assert_int(_downs.size()).is_equal(1)
	assert_int(_downs[0][1]).is_equal(Tackle.Outcome.BIG_HIT)
	assert_int(_tackle.grab_throw()).is_equal(Tackle.Outcome.NONE)
	# Hoisted overhead until the release frame, then launched away from the thrower.
	assert_bool(_tackle.is_hoisted(carrier)).is_true()
	assert_float(carrier.velocity.x).is_greater_equal(0.0)
	for i in int(_tackle.tuning.grab_throw_release_s / STEP) + 2:
		_tackle.step_throw(STEP)
	assert_bool(_tackle.is_hoisted(carrier)).is_false()
	assert_float(carrier.velocity.x).is_less(0.0)


func test_with_no_hoist_the_throw_launches_at_once() -> void:
	_tackle.tuning.grab_throw_release_s = 0.0
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	_tackle.grab_throw()
	assert_bool(_tackle.is_hoisted(carrier)).is_false()
	assert_float(carrier.velocity.x).is_less(0.0)


func test_a_new_play_drops_a_hoisted_carrier_without_launching_him() -> void:
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	_tackle.grab_throw()
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.WHISTLE, false)
	assert_bool(_tackle.is_hoisted(carrier)).is_false()
	_tackle.step_throw(1.0)
	assert_float(carrier.velocity.x).is_greater_equal(0.0)


func test_a_human_grabber_throws_by_pressing_tackle_again() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7, true)
	_wrap(carrier, tackler)
	var defense: DefenseAITuning = load("res://data/difficulty/defense_ai_default.tres")
	var outcome := HumanTackle.new().attempt(tackler, carrier, _tackle, defense, false, false)
	assert_int(outcome).is_equal(Tackle.Outcome.BIG_HIT)
	assert_int(_downs.size()).is_equal(1)


func test_a_cpu_grabber_can_throw_on_his_own() -> void:
	_tackle.tuning.grab_cpu_throw_chance = 1.0
	var carrier := _body(0.0, true)
	var tackler := _body(0.7)
	_wrap(carrier, tackler)
	for i in int(_tackle.tuning.grab_window_s / STEP) + 2:
		_tackle.step_grab(STEP)
	assert_int(_downs.size()).is_equal(1)
	assert_int(_downs[0][1]).is_equal(Tackle.Outcome.BIG_HIT)
