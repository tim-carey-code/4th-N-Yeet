# The touchdown celebration pause (issue #394): the scorer and his teammates celebrate and
# the next play call waits, and with the pause at 0 the old pace is kept.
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
	Engine.time_scale = 1.0


func _make(celebration_s: float) -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.setup = _match.setup.duplicate() as MatchSetup
	_match.setup.touchdown_celebration_s = celebration_s
	_match.quarter_length_override_sec = 300.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame


func _score_a_touchdown() -> PlayerController:
	var scorer: PlayerController = _match.rosters[0][0]
	_match.ball.give_to(scorer)
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	return scorer


func test_a_touchdown_makes_the_scorer_celebrate_and_holds_the_next_play_call() -> void:
	await _make(2.0)
	var celebrated: Array[PlayerController] = []
	for body: PlayerController in _match.rosters[0]:
		body.celebrated.connect(func(_k: int) -> void: celebrated.append(body))
	var scorer := _score_a_touchdown()
	assert_bool(celebrated.has(scorer)).is_true()
	assert_float(_match._celebration_left_s).is_equal(2.0)


func test_no_celebration_for_other_scores_or_when_the_pause_is_zero() -> void:
	await _make(2.0)
	_match.ball.give_to(_match.rosters[0][0])
	_bus.match_scored.emit(0, MatchScore.Kind.SAFETY, 2, 2, 0)
	assert_float(_match._celebration_left_s).is_equal(0.0)
	await _make(0.0)
	_score_a_touchdown()
	assert_float(_match._celebration_left_s).is_equal(0.0)


func test_the_play_call_waits_out_the_pause_then_goes_ahead() -> void:
	await _make(1.0)
	_match._phase = MatchStateMachine.Phase.PLAY_CALL
	_match._calls_pending = true
	_match._celebration_left_s = 1.0
	for i in 50:
		_match._tick(STEP)
	assert_bool(_match._calls_pending).is_true()
	for i in 20:
		_match._tick(STEP)
	assert_bool(_match._calls_pending).is_false()
