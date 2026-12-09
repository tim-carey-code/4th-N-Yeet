# Match wiring for block engagement (issue #231): the match builds a Blocking
# node, hands it to the Tackle, and blocks happen in a real CPU-vs-CPU game.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _match: Match


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()
	# A big hit's hit-stop may still be slowing time when the match is freed.
	Engine.time_scale = 1.0


func test_blocks_happen_in_a_cpu_match() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.quarter_length_override_sec = 60.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	assert_object(_match.blocking).is_not_null()
	assert_object(_match.tackle.blocking).is_same(_match.blocking)
	var engaged := [0]
	_match.blocking.block_engaged.connect(func(_b: PlayerController, _d: PlayerController, _s: float) -> void:
		engaged[0] += 1)
	assert_bool(_match.start()).is_true()
	for i in 60 * 40:
		_match.step(STEP)
		if engaged[0] >= 3:
			break
	assert_int(engaged[0]).is_greater_equal(3)
	# Between plays nobody is left slowed.
	for i in 60 * 30:
		_match.step(STEP)
		if _match.get_phase() != MatchStateMachine.Phase.LIVE:
			break
	for roster: Array in _match.rosters:
		for body: PlayerController in roster:
			assert_float(body.movement.hold_scale).is_equal(1.0)
