# Tests for the Yeet Meter inside the match scene (issue #164): a CPU-vs-CPU game
# with the meter wired in still plays through, the meter is announced on the
# bus, and a full meter is cashed in and boosts the team that has it.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match
var _changes := 0
var _activations: Array = []
var _ends: Array = []


func before_test() -> void:
	_changes = 0
	_activations.clear()
	_ends.clear()
	_bus = EventsScript.new()
	_bus.yeet_meter_changed.connect(func(_t: int, _v: float, _a: bool) -> void: _changes += 1)
	_bus.yeet_meter_activated.connect(func(t: int) -> void: _activations.append(t))
	_bus.yeet_meter_ended.connect(func(t: int) -> void: _ends.append(t))


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(quarter_s := 30.0, seed_value := 1) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.quarter_length_override_sec = quarter_s
	_match.seed_value = seed_value
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _run(frames: int, until: Callable) -> bool:
	for i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


func test_the_match_builds_a_meter_tied_to_its_tackle_and_rosters() -> void:
	await _make()
	assert_object(_match.yeet_meter).is_not_null()
	assert_object(_match.tackle.yeet).is_same(_match.yeet_meter.meter)
	assert_float(_match.yeet_meter.meter.get_value(0)).is_equal(0.0)


func test_a_full_game_plays_through_with_the_meter_wired_in() -> void:
	await _make(40.0, 3)
	var done := [false]
	_match.finished.connect(func(_a: int, _b: int) -> void: done[0] = true)
	_match.start()
	assert_bool(_run(60 * 60 * 20, func() -> bool: return done[0])).is_true()
	# A full CPU game has touchdowns and big hits, so the meters moved.
	assert_int(_changes).is_greater(0)


func test_a_full_meter_is_cashed_in_at_the_line_and_boosts_that_team() -> void:
	await _make()
	_match.start()
	_match.yeet_meter.meter.add_points(0, 100.0)
	assert_bool(_run(600, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()
	assert_array(_activations).is_equal([0])
	for body: PlayerController in _match.rosters[0]:
		assert_float(body.movement.speed_scale).is_equal_approx(1.08, 0.0001)
	for body: PlayerController in _match.rosters[1]:
		assert_float(body.movement.speed_scale).is_equal(1.0)


func test_the_boost_is_gone_once_the_possession_changes() -> void:
	await _make(60.0, 2)
	_match.start()
	_match.yeet_meter.meter.add_points(0, 100.0)
	assert_bool(_run(60 * 60 * 10, func() -> bool: return not _ends.is_empty())).is_true()
	assert_int(_ends[0]).is_equal(0)
	for body: PlayerController in _match.rosters[0]:
		assert_float(body.movement.speed_scale).is_equal(1.0)
