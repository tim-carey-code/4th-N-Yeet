# Tests for the post-play WHISTLE hold (issue #679): the whistle frame captures
# the spot, the match holds post_play_hold_s in WHISTLE for every ending except
# a score, the game clock stays stopped and the play clock is untouched, the
# paired slide survives, and 0 keeps the old single-tick pace. Replaces the
# #421 PLAY_CALL tackle hold, which the hold retires.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const PRACTICE_MODE := preload("res://data/rules/mode_practice.tres")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match
## Spots the ball reported during a test, in team yards.
var _spotted: Array[float] = []


func before_test() -> void:
	_bus = EventsScript.new()
	# One connection per test: _make() reuses this bus across its calls, so
	# connecting there would double-count every spot.
	_bus.match_ball_spotted.connect(func(spot: float, _defense: bool) -> void:
		_spotted.append(spot))


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(hold_s: float, practice_mode := false) -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1 if not practice_mode else 0
	_match.match_mode = PRACTICE_MODE.duplicate() as MatchMode if practice_mode else null
	_match.setup = _match.setup.duplicate() as MatchSetup
	_match.setup.touchdown_celebration_s = 0.0
	_match.setup.post_play_hold_s = hold_s
	_match.quarter_length_override_sec = 300.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame


func _reset_spotted() -> void:
	_spotted.clear()


## Starts the match and steps it into LIVE (a Practice offense is snapped by
## hand, since no human presses the snap button here).
func _run_to_live(frames := 600) -> void:
	_match.start()
	for i in frames:
		if _match.get_phase() == Phase.PRE_SNAP and _match.human_team == _match.offense_team \
				and not _match.is_pre_snap_shifting():
			_match.state_machine.snap_ball()
		if _match.get_phase() == Phase.LIVE:
			return
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


## Whistles the live play dead the way the match does (LIVE -> WHISTLE).
func _whistle_live() -> void:
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	_match._bus().match_play_ended.emit()


## Steps until the phase leaves `phase` (or frames run out).
func _step_until_leaves(phase: int, frames := 300) -> void:
	for i in frames:
		if _match.get_phase() != phase:
			return
		_match.step(STEP)


## Steps the tackled bodies' tackle-motion visuals (the match's body physics
## steps do not advance them on their own, as in the #421 test this replaces).
func _step_tackle_visuals(carrier_vis: PlayerVisual, tackler_vis: PlayerVisual) -> void:
	carrier_vis._physics_process(STEP)
	tackler_vis._physics_process(STEP)


func test_capsule_match_default_post_play_hold_and_validation() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	assert_array(Array(setup.validate())).is_empty()
	assert_float(setup.post_play_hold_s).is_between(0.8, 1.5)

	var bad := setup.duplicate() as MatchSetup
	bad.post_play_hold_s = -0.5
	assert_array(Array(bad.validate())).is_not_empty()


func test_tackle_holds_whistle_with_both_players_down_then_resolves() -> void:
	await _make(1.8)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	var tackler: PlayerController = _match.rosters[1][0]
	_match.tackle.tackle_attempted.emit(carrier, tackler, Tackle.Attempt.WRAP)
	_match.tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.WRAP)
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_whistle_live()

	# The capture runs on the first WHISTLE tick; then the hold counts down.
	_match.step(STEP)
	# A dogpile forming (Haymaker) adds its extra beat.
	var extra := _match.dogpile.tuning.extra_hold_s if _match.dogpile.is_active() else 0.0
	assert_float(_match._post_play_hold_left_s).is_equal_approx(1.8 + extra - STEP, 0.001)
	var carrier_vis := carrier.get_node("Visual") as PlayerVisual
	var tackler_vis := tackler.get_node("Visual") as PlayerVisual
	# Still WHISTLE well before 1.8 s, game clock stopped, both players down.
	var clock_before := _match.clock.get_game_clock_sec()
	for i in 100:
		_match.step(STEP)
		_step_tackle_visuals(carrier_vis, tackler_vis)
		if i >= 70 and i % 10 == 0:
			assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
			assert_int(carrier_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.DOWNED)
			assert_int(tackler_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.DOWNED)
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
	assert_float(_match.clock.get_game_clock_sec()).is_equal(clock_before)
	assert_float(_match._post_play_hold_left_s).is_greater(0.0)

	# When the hold runs out the ball is spotted and PLAY_CALL begins; the next
	# play's lineup resets both bodies to standing.
	_step_until_leaves(Phase.WHISTLE)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	for i in 3:
		_match.step(STEP)
		_step_tackle_visuals(carrier_vis, tackler_vis)
	assert_int(carrier_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.NONE)
	assert_int(tackler_vis.tackle_motion.phase).is_equal(TackleMotion.Phase.NONE)
	assert_int(_spotted.size()).is_equal(1)


func test_paired_slide_survives_into_the_hold() -> void:
	await _make(1.8)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	var tackler: PlayerController = _match.rosters[1][0]
	# A WRAP with the paired slide still going at the whistle (#572, #575).
	_match.tackle.tackle_attempted.emit(carrier, tackler, Tackle.Attempt.WRAP)
	_match.tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.WRAP)
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	carrier.start_tackle_slide(Vector3(0.0, 0.0, 4.0), 4.0)
	tackler.start_tackle_slide(Vector3(0.0, 0.0, 4.0), 4.0, carrier)
	_whistle_live()
	_match.step(STEP)
	# 0.5 s into the hold the slide is still going: the PLAY_CALL cut is gone.
	for i in 30:
		_match.step(STEP)
	assert_bool(carrier.is_tackle_sliding()).is_true()
	assert_bool(tackler.is_tackle_sliding()).is_true()
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)


func test_spot_is_frozen_at_the_whistle_frame() -> void:
	await _make(1.8)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	var down_spot := LiveBallPort.yd_to_world(Vector2(3.0, 42.0), _match.setup.arena)
	# Hold the ball so its drop at the whistle cannot read as an incomplete
	# (a live pass that already fell earlier in the play must not leak in).
	_match.ball.give_to(carrier)
	_match._incomplete = false
	carrier.global_position = down_spot
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_whistle_live()
	# The capture frame: note where the ball ended, then let the "slide" carry
	# the body somewhere else during the hold.
	_match.step(STEP)
	var at_capture := LiveBallPort.world_to_yd(down_spot, _match.setup.arena).y
	_reset_spotted()
	carrier.global_position = LiveBallPort.yd_to_world(Vector2(-4.0, 15.0), _match.setup.arena)
	_step_until_leaves(Phase.WHISTLE)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_spotted.size()).is_equal(1)
	assert_float(_spotted[0]).is_equal_approx(_match.to_team_yd(at_capture, _match.offense_team), 0.001)


## One entry per ending: how to make the live play whistle into that ending.
func _ending_setups() -> Array[Callable]:
	return [_set_incomplete_ending, _set_throw_away_ending, _set_in_flight_ending, _set_plain_ending]


func _set_incomplete_ending() -> void:
	_match._incomplete = true


func _set_throw_away_ending() -> void:
	var oc := _match.offense_drivers[_match.offense_team].coordinator
	if oc != null:
		oc.status = OffenseCoordinator.PlayStatus.THROW_AWAY


func _set_in_flight_ending() -> void:
	_match._whistled_in_flight = true


func _set_plain_ending() -> void:
	pass


func test_every_ending_holds_for_the_full_time() -> void:
	for setup_end: Callable in _ending_setups():
		await _make(1.8)
		await _run_to_live()
		_reset_spotted()
		setup_end.call()
		_whistle_live()
		_match.step(STEP)
		# A good part of the way into the hold the match is still in WHISTLE.
		for i in 100:
			_match.step(STEP)
		assert_int(_match.get_phase()).override_failure_message("ending case %s" % setup_end.get_method()) \
				.is_equal(Phase.WHISTLE)
		_step_until_leaves(Phase.WHISTLE)
		assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
		assert_int(_spotted.size()).is_equal(1)


func test_touchdown_does_not_hold() -> void:
	await _make(1.8)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	# A scoring whistle: the spot ends at or past the goal the offense attacks,
	# the way _record_drive_play() decides a touchdown.
	carrier.global_position = LiveBallPort.yd_to_world(
			Vector2(2.0, _match.setup.arena.field_length_yd + 0.5), _match.setup.arena)
	# Hold the ball so its drop at the whistle cannot read as an incomplete
	# (a live pass that already fell earlier in the play must not leak in).
	_match.ball.give_to(carrier)
	_match._incomplete = false
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_whistle_live()
	_reset_spotted()
	_match.step(STEP)
	assert_float(_match._post_play_hold_left_s).is_equal(0.0)
	assert_int(_match._whistle_reason).is_equal(Match.WhistleReason.SCORE)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_spotted.size()).is_equal(1)


func test_zero_hold_keeps_the_old_single_tick_pace() -> void:
	await _make(0.0)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_whistle_live()
	_reset_spotted()
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_spotted.size()).is_equal(1)


func test_game_clock_frozen_during_hold_and_play_clock_full_at_play_call() -> void:
	await _make(1.8)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_whistle_live()
	_match.step(STEP)
	# The game clock never moves during the hold (the rules charge a runoff
	# afterwards, at the resolution, as before #679).
	var clock_before := _match.clock.get_game_clock_sec()
	for i in 100:
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
	assert_float(_match.clock.get_game_clock_sec()).is_equal(clock_before)
	# Then the play clock starts fresh at PLAY_CALL; the hold never ate into it.
	_step_until_leaves(Phase.WHISTLE)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	var play_clock := _match.clock.get_play_clock_sec()
	assert_float(play_clock).is_greater(_match.setup.rules.play_clock_sec - 2.0 * STEP)


func test_pause_freezes_the_hold_and_practice_reset_clears_it() -> void:
	await _make(1.8, true)
	await _run_to_live()
	var carrier: PlayerController = _match.rosters[0][0]
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_whistle_live()
	_reset_spotted()
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
	# Pause: nothing moves and the hold waits.
	_match._game_paused = true
	var hold_left := _match._post_play_hold_left_s
	for i in 30:
		_match.step(STEP)
	assert_float(_match._post_play_hold_left_s).is_equal(hold_left)
	_match._game_paused = false
	# A Practice reset during the hold clears it and never spots the ball.
	_match.practice_reset_play(true)
	assert_float(_match._post_play_hold_left_s).is_equal(0.0)
	assert_bool(_match._spot_pending).is_false()
	for i in 30:
		_match.step(STEP)
	assert_int(_spotted.size()).is_equal(0)
	assert_int(_match.get_phase()).is_not_equal(Phase.GAME_END)
