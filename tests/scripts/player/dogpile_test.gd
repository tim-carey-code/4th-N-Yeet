# Tests for the dogpile (Haymaker): after a tackle, nearby CPU defenders run in
# and dive on the downed carrier, and his teammates walk over to the pile.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

var _bus: Node
var _tackle: Tackle
var _pile: Dogpile
var _nodes: Array = []


func before_test() -> void:
	_bus = EventsScript.new()
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.tuning = (load("res://data/rules/tackle_tuning.tres") as TackleTuning).duplicate()
	add_child(_tackle)
	_tackle.set_physics_process(false)
	_pile = Dogpile.new()
	_pile.events = _bus
	_pile.tuning = (load("res://data/players/dogpile_tuning.tres") as DogpileTuning).duplicate()
	_pile.tuning.dive_stagger_s = 0.0
	add_child(_pile)
	_pile.set_physics_process(false)


func after_test() -> void:
	for n in _nodes + [_pile, _tackle]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(x: float, z := 0.0, human := false) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = human
	b.set_physics_process(false)
	add_child(b)
	b.global_position = Vector3(x, 0, z)
	b.tackle = _tackle
	_nodes.append(b)
	return b


## Carrier at the origin, tackled by `tackler`; then the whistle.
func _down(carrier: PlayerController, tackler: PlayerController, rosters: Array) -> void:
	_pile.bind(_tackle, rosters)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.WRAP)
	_tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)


func test_tuning_is_valid_and_on() -> void:
	var t: DogpileTuning = load("res://data/players/dogpile_tuning.tres")
	assert_array(t.validate()).is_empty()
	assert_bool(t.enabled).is_true()
	assert_int(t.max_divers).is_greater(0)


func test_close_defenders_run_in_and_dive_and_teammates_walk_over() -> void:
	var carrier := _body(0.0)
	var mate_near := _body(0.0, 5.0)
	var mate_far := _body(0.0, 20.0)
	var tackler := _body(0.7)
	var def_near := _body(5.0)
	var def_far := _body(-15.0)
	_down(carrier, tackler, [[carrier, mate_near, mate_far], [tackler, def_near, def_far]])
	assert_bool(_pile.is_active()).is_true()
	assert_array(_pile.divers()).is_equal([def_near])
	assert_array(_pile.crowd()).is_equal([mate_near])
	_pile.step()
	# The diver sprints at the carrier; the far defender and the tackler are left alone.
	assert_float(def_near.move_command.x).is_less(-0.9)
	assert_bool(def_near.turbo_command).is_true()
	assert_bool(def_near.is_in_tackle_lunge()).is_false()
	assert_float(def_far.move_command.length()).is_equal(0.0)
	assert_float(mate_near.move_command.z).is_less(-0.9)
	# In range he leaves his feet in a dive.
	def_near.global_position = Vector3(_pile.tuning.dive_from_m - 0.1, 0, 0)
	_pile.step()
	assert_bool(_pile.has_dived(def_near)).is_true()
	assert_bool(def_near.is_in_tackle_lunge()).is_true()
	assert_int(def_near.lunge_attempt()).is_equal(Tackle.Attempt.DIVE)
	assert_float(def_near.move_command.length()).is_equal(0.0)
	# The crowd stops over the pile.
	mate_near.global_position = Vector3(0, 0, _pile.tuning.crowd_stop_m - 0.1)
	_pile.step()
	assert_float(mate_near.move_command.length()).is_equal(0.0)


func test_the_dive_never_tackles_anyone() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var def_near := _body(1.5)
	_down(carrier, tackler, [[carrier], [tackler, def_near]])
	var downs: Array = []
	_tackle.carrier_down.connect(func(c: Node3D, _o: int) -> void: downs.append(c))
	var resolved: Array = []
	_tackle.tackle_resolved.connect(func(_c: Node3D, _t: Node3D, o: int) -> void: resolved.append(o))
	_pile.step()
	for i in 30:
		def_near.physics_step(1.0 / 60.0)
	assert_bool(_pile.has_dived(def_near)).is_true()
	assert_array(downs).is_empty()
	assert_array(resolved).is_empty()


func test_at_most_max_divers_nearest_first() -> void:
	_pile.tuning.max_divers = 2
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var a := _body(3.0)
	var b := _body(-4.0)
	var c := _body(0.0, 6.0)
	_down(carrier, tackler, [[carrier], [tackler, c, b, a]])
	assert_array(_pile.divers()).is_equal([a, b])


func test_humans_are_never_steered() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var human := _body(3.0, 0.0, true)
	_down(carrier, tackler, [[carrier], [tackler, human]])
	assert_bool(_pile.is_active()).is_false()
	_pile.step()
	assert_float(human.move_command.length()).is_equal(0.0)


func test_off_or_with_no_down_nothing_happens() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var d := _body(3.0)
	_pile.tuning.enabled = false
	_down(carrier, tackler, [[carrier], [tackler, d]])
	assert_bool(_pile.is_active()).is_false()
	# A whistle with no tackle (an incomplete pass): no pile.
	_pile.tuning.enabled = true
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.WHISTLE, false)
	_bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	assert_bool(_pile.is_active()).is_false()


func test_the_next_phase_stops_the_pile() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var d := _body(5.0)
	_down(carrier, tackler, [[carrier], [tackler, d]])
	_pile.step()
	assert_float(d.move_command.length()).is_greater(0.5)
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.WHISTLE, false)
	assert_bool(_pile.is_active()).is_false()
	assert_float(d.move_command.length()).is_equal(0.0)
	assert_bool(d.turbo_command).is_false()


func test_defenders_already_on_a_grab_pile_stay_put() -> void:
	_tackle.grab_requires_floor = false
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var piler := _body(-0.7)
	_pile.bind(_tackle, [[carrier], [tackler, piler]])
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_tackle.tuning.grab_cpu_escape_chance = 0.0
	_tackle.tuning.grab_cpu_throw_chance = 0.0
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0), tackler, TackleParticipant.create(95.0, 6.0))
	_tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0), piler, TackleParticipant.create(95.0, 6.0))
	assert_bool(_tackle.is_piling(piler)).is_true()
	for i in 60:
		_tackle.step_grab(1.0 / 60.0)
	_bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	assert_array(_pile.divers()).not_contains([piler])


func test_divers_take_slots_around_the_pile() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var a := _body(4.0, 0.5)
	var b := _body(4.0, -0.5)
	var c := _body(5.0)
	_down(carrier, tackler, [[carrier], [tackler, a, b, c]])
	var points: Array = []
	for d in [a, b, c]:
		var p: Vector3 = _pile.slot_point(d)
		assert_float(Vector2(p.x, p.z).length()).is_equal_approx(_pile.tuning.slot_radius_m, 0.001)
		points.append(p)
	# Three different slots, a third of the ring apart.
	for i in 3:
		for j in range(i + 1, 3):
			assert_float((points[i] as Vector3).distance_to(points[j])).is_greater(_pile.tuning.slot_radius_m)


func test_divers_leave_their_feet_on_staggered_beats() -> void:
	_pile.tuning.dive_stagger_s = 0.15
	_pile.rng.seed = 7
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var a := _body(2.0, 0.3)
	var b := _body(-2.0, 0.3)
	var c := _body(0.0, 2.0)
	_down(carrier, tackler, [[carrier], [tackler, a, b, c]])
	var dived_at := {}
	for i in 12:
		_pile.step(1.0 / 60.0)
		for d in [a, b, c]:
			if _pile.has_dived(d) and not dived_at.has(d):
				dived_at[d] = i
	# All in range, so all dive within the stagger, but not all on one frame.
	assert_int(dived_at.size()).is_equal(3)
	var frames: Array = dived_at.values()
	assert_bool(frames.min() != frames.max()).is_true()
