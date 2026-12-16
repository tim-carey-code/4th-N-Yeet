# Tests for BodySpacing (Haymaker): overlapping player bodies are pushed apart,
# a block holds its pair at the block gap, and the ball carrier bowls through.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

var _bus: Node
var _spacing: BodySpacing
var _nodes: Array = []


func before_test() -> void:
	_bus = EventsScript.new()
	_spacing = BodySpacing.new()
	_spacing.events = _bus
	_spacing.require_floor = false
	_spacing.set_physics_process(false)
	add_child(_spacing)


func after_test() -> void:
	for n in _nodes + [_spacing]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(x: float, z := 0.0) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = false
	b.set_physics_process(false)
	add_child(b)
	b.global_position = Vector3(x, 0, z)
	_nodes.append(b)
	return b


func _flat(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x,
			a.global_position.z - b.global_position.z).length()


func test_tuning_file_is_valid() -> void:
	var t: BodySpacingTuning = load("res://data/players/body_spacing_tuning.tres")
	assert_array(t.validate()).is_empty()
	assert_float(t.block_gap_m).is_greater_equal(t.opponent_gap_m)
	assert_float(t.opponent_gap_m).is_greater(t.teammate_gap_m)


func test_overlapping_opponents_are_pushed_to_the_gap() -> void:
	var a := _body(0.0)
	var b := _body(0.2)
	_spacing.separate([a, b] as Array[PlayerController], [0, 1] as Array[int], null)
	assert_float(_flat(a, b)).is_equal_approx(_spacing.tuning.opponent_gap_m, 0.01)
	# An even push: both moved the same amount, away from each other.
	assert_float(a.global_position.x).is_less(0.0)
	assert_float(b.global_position.x).is_greater(0.2)
	assert_float(-a.global_position.x).is_equal_approx(b.global_position.x - 0.2, 0.01)


func test_bodies_apart_are_not_moved() -> void:
	var a := _body(0.0)
	var b := _body(1.0)
	_spacing.separate([a, b] as Array[PlayerController], [0, 1] as Array[int], null)
	assert_float(a.global_position.x).is_equal(0.0)
	assert_float(b.global_position.x).is_equal(1.0)


func test_teammates_use_the_smaller_gap() -> void:
	var a := _body(0.0)
	var b := _body(0.1)
	_spacing.separate([a, b] as Array[PlayerController], [0, 0] as Array[int], null)
	assert_float(_flat(a, b)).is_equal_approx(_spacing.tuning.teammate_gap_m, 0.01)


func test_holder_and_teammate_may_meet_for_a_handoff() -> void:
	var qb := _body(0.0)
	var rb := _body(0.2)
	_spacing.separate([qb, rb] as Array[PlayerController], [0, 0] as Array[int], qb)
	assert_float(_flat(qb, rb)).is_equal_approx(0.2, 0.001)


func test_carrier_bowls_the_defender_aside() -> void:
	var carrier := _body(0.0)
	var defender := _body(0.3)
	_spacing.separate([carrier, defender] as Array[PlayerController], [0, 1] as Array[int], carrier)
	var carrier_moved := absf(carrier.global_position.x)
	var defender_moved := absf(defender.global_position.x - 0.3)
	assert_float(carrier_moved).is_less(defender_moved)
	assert_float(_flat(carrier, defender)).is_equal_approx(_spacing.tuning.opponent_gap_m, 0.01)


func test_same_spot_splits_sideways() -> void:
	var a := _body(0.0)
	var b := _body(0.0)
	_spacing.separate([a, b] as Array[PlayerController], [0, 1] as Array[int], null)
	assert_float(_flat(a, b)).is_equal_approx(_spacing.tuning.opponent_gap_m, 0.01)


func test_a_pile_settles_with_no_deep_overlap() -> void:
	var bodies: Array[PlayerController] = []
	var teams: Array[int] = []
	for i in 6:
		bodies.append(_body(0.05 * i, 0.03 * (i % 2)))
		teams.append(i % 2)
	for _frame in 30:
		_spacing.separate(bodies, teams, null)
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			assert_float(_flat(bodies[i], bodies[j])).is_greater(0.45)


func test_only_runs_in_live_play() -> void:
	_spacing.bind(null, [[_body(0.0)], [_body(0.1)]])
	_spacing.step_match()
	assert_float(_flat(_nodes[0], _nodes[1])).is_equal_approx(0.1, 0.001)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	assert_bool(_spacing.is_live()).is_true()
	_spacing.step_match()
	assert_float(_flat(_nodes[0], _nodes[1])).is_equal_approx(_spacing.tuning.opponent_gap_m, 0.01)
