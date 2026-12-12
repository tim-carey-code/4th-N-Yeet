# Tests for the post-tackle ground-hold timer before Play Call (issue #421):
# holds PLAY_CALL with the game clock stopped so both tackled carrier and tackler
# stay visibly on the turf, resets both to standing on lineup, and skips when 0.0.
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


func _make(hold_s: float) -> void:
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
	_match.setup.touchdown_celebration_s = 0.0
	_match.setup.tackle_down_hold_s = hold_s
	_match.quarter_length_override_sec = 300.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame


func test_capsule_match_default_tackle_down_hold_and_validation() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	assert_array(Array(setup.validate())).is_empty()
	assert_float(setup.tackle_down_hold_s).is_between(1.5, 2.0)

	var bad := setup.duplicate() as MatchSetup
	bad.tackle_down_hold_s = -0.5
	assert_array(Array(bad.validate())).is_not_empty()


func test_tackle_holds_play_call_with_both_players_down_then_resets_on_lineup() -> void:
	await _make(1.8)
	var carrier: PlayerController = _match.rosters[0][0]
	var tackler: PlayerController = _match.rosters[1][0]
	var carrier_vis := carrier.get_node("Visual") as PlayerVisual
	var tackler_vis := tackler.get_node("Visual") as PlayerVisual
	# Ensure visuals have bound to _match.tackle.
	carrier_vis._physics_process(STEP)
	tackler_vis._physics_process(STEP)

	_match.tackle.tackle_attempted.emit(carrier, tackler, Tackle.Attempt.WRAP)
	_match.tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.WRAP)
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	assert_float(_match._tackle_hold_left_s).is_equal_approx(1.8, 0.001)

	_match._phase = MatchStateMachine.Phase.PLAY_CALL
	_match._calls_pending = true
	var clock_before := _match.clock.get_game_clock_sec()

	# Step 1.5 s: still holding in PLAY_CALL, game clock stopped, both players on turf.
	for i in 90:
		_match._tick(STEP)
		carrier_vis._physics_process(STEP)
		tackler_vis._physics_process(STEP)
	assert_bool(_match._calls_pending).is_true()
	assert_float(_match.clock.get_game_clock_sec()).is_equal(clock_before)
	assert_int(carrier_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.DOWNED)
	assert_int(tackler_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.DOWNED)

	# Step past 1.8 s: Play Call proceeds, _line_up resets both players cleanly to standing.
	for i in 30:
		_match._tick(STEP)
		carrier_vis._physics_process(STEP)
		tackler_vis._physics_process(STEP)
	assert_bool(_match._calls_pending).is_false()
	assert_int(carrier_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.NONE)
	assert_int(tackler_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.NONE)


func test_zero_tackle_down_hold_skips_the_pause() -> void:
	await _make(0.0)
	var carrier: PlayerController = _match.rosters[0][0]
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	assert_float(_match._tackle_hold_left_s).is_equal(0.0)
	_match._phase = MatchStateMachine.Phase.PLAY_CALL
	_match._calls_pending = true
	_match._tick(STEP)
	assert_bool(_match._calls_pending).is_false()


func test_tackled_carrier_and_tackler_stay_at_tackle_spot_during_hold() -> void:
	await _make(1.8)
	_match.offense_team = 0
	_match.los_field_yd = 20.0
	var carrier: PlayerController = _match.rosters[0][0]
	var tackler: PlayerController = _match.rosters[1][0]
	var down_spot := LiveBallPort.yd_to_world(Vector2(4.0, 38.0), _match.setup.arena)
	var tackler_spot := LiveBallPort.yd_to_world(Vector2(-2.0, 12.0), _match.setup.arena)
	carrier.global_position = down_spot
	tackler.global_position = tackler_spot

	_match.tackle.tackle_attempted.emit(carrier, tackler, Tackle.Attempt.WRAP)
	_match.tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.WRAP)
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_match._phase = MatchStateMachine.Phase.PLAY_CALL
	_match._calls_pending = true

	# Stepping through the tackle hold must NOT clamp either player back to the old LOS.
	for i in 60:
		_match._tick(STEP)
		_match._clamp_to_los()
	assert_bool(_match._calls_pending).is_true()
	assert_float(carrier.global_position.distance_to(down_spot)).is_less(0.01)
	assert_float(tackler.global_position.distance_to(tackler_spot)).is_less(0.01)
