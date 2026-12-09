# Tests that Blocking counts receivers who pivoted to downfield blocking (#256)
# as blockers, and holds defenders for them like it does for linemen (#231).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _blocking: Blocking
var _driver: AIOffenseDriver
var _coord: OffenseCoordinator
var _nodes: Array = []
var _players: Dictionary[StringName, PlayerController] = {}


func before_test() -> void:
	_bus = EventsScript.new()
	_blocking = Blocking.new()
	_blocking.events = _bus
	_blocking.set_physics_process(false)
	add_child(_blocking)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	var t: OffenseAITuning = load("res://data/difficulty/offense_ai_default.tres")
	_coord = OffenseCoordinator.new()
	assert_bool(_coord.setup(load("res://data/plays/offense/curl_flat.tres"),
			load("res://data/arenas/capsule_7v7.tres"), t, 20.0, 1, 0.0, 3)).is_true()
	# A bare driver: play_blockers() only reads active, coordinator and players.
	_driver = AIOffenseDriver.new()
	_driver.active = true
	_driver.coordinator = _coord
	_players = {}
	for role: StringName in _coord.brains:
		var b := PlayerController.new()
		b.events = _bus
		b.human_controlled = false
		add_child(b)
		_nodes.append(b)
		_players[role] = b
	_driver.players = _players
	_blocking.offense_drivers = [_driver]


func after_test() -> void:
	for n in _nodes + [_blocking]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_driver.free()
	_bus.free()


## Every body but this one far from the origin, so only he is near the defender.
func _move_others_away(role: StringName) -> void:
	var i := 0
	for r: StringName in _players:
		if r != role:
			_players[r].global_position = Vector3(30.0 + i, 0, 30.0)
			i += 1


func _receiver_role() -> StringName:
	for role: StringName in _coord.brains:
		if _coord.brains[role] is ReceiverAI:
			return role
	return &""


func _blocker_role() -> StringName:
	for role: StringName in _coord.brains:
		if _coord.brains[role] is BlockerAI:
			return role
	return &""


func test_a_receiver_on_his_route_is_not_a_blocker() -> void:
	var role := _receiver_role()
	assert_bool(role != &"").is_true()
	assert_array(_blocking.play_blockers(0)).not_contains([_players[role]])


func test_a_pivoted_receiver_is_a_blocker_and_real_blockers_still_are() -> void:
	var role := _receiver_role()
	(_coord.brains[role] as ReceiverAI).pivoted_to_block = true
	var blockers := _blocking.play_blockers(0)
	assert_array(blockers).contains([_players[role]])
	assert_array(blockers).contains([_players[_blocker_role()]])


func test_a_human_controlled_pivoted_receiver_is_not_a_blocker() -> void:
	var role := _receiver_role()
	(_coord.brains[role] as ReceiverAI).pivoted_to_block = true
	_players[role].human_controlled = true
	assert_array(_blocking.play_blockers(0)).not_contains([_players[role]])


func test_a_pivoted_receiver_holds_a_defender() -> void:
	var role := _receiver_role()
	(_coord.brains[role] as ReceiverAI).pivoted_to_block = true
	var rec := _players[role]
	rec.global_position = Vector3(0, 0, 0)
	var defender := PlayerController.new()
	defender.events = _bus
	defender.human_controlled = false
	add_child(defender)
	_nodes.append(defender)
	defender.global_position = Vector3(0, 0, 1.0)
	_move_others_away(role)
	var blockers := _blocking.play_blockers(0)
	var defenders: Array[PlayerController] = [defender]
	_blocking.step(STEP, blockers, defenders, Vector3(0, 0, -20))
	assert_bool(_blocking.is_held(defender)).is_true()
	assert_object(_blocking.blocker_of(defender)).is_same(rec)


func test_a_receiver_still_on_his_route_holds_nobody() -> void:
	var role := _receiver_role()
	_players[role].global_position = Vector3(0, 0, 0)
	var defender := PlayerController.new()
	defender.events = _bus
	defender.human_controlled = false
	add_child(defender)
	_nodes.append(defender)
	defender.global_position = Vector3(0, 0, 1.0)
	_move_others_away(role)
	var defenders: Array[PlayerController] = [defender]
	_blocking.step(STEP, _blocking.play_blockers(0), defenders, Vector3(0, 0, -20))
	assert_bool(_blocking.is_held(defender)).is_false()
