# Tests for the Instant Replay viewer (issue #261): opening from the pause menu,
# playback controls, the two camera modes, restoring every transform on exit
# without touching the match, and the bar fitting 1280x800 / 1280x720.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
## Frames to wait for a CPU play to end. Which play the seed calls changes with the
## playbook, and a play that is never tackled still ends at max_play_s (20 s, 1200 frames).
const PLAY_END_FRAMES := 1500
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match


func before() -> void:
	TranslationServer.set_locale("en")


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	get_tree().paused = false
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make() -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = true
	_match.human_team = -1
	_match.quarter_length_override_sec = 180.0
	_match.seed_value = 1
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _run_until_live(frames := 2000) -> bool:
	for i in frames:
		if _match.get_phase() == Phase.LIVE:
			return true
		_match.step(STEP)
	return _match.get_phase() == Phase.LIVE


## A match paused partway through its first live play, with that play recorded.
func _live_paused(live_frames := 60) -> Match:
	await _make()
	_match.start()
	assert_bool(_run_until_live()).is_true()
	for i in live_frames:
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(_match.pause_game()).is_true()
	return _match


## Plays one whole play, then a second until it is live and paused: this play and
## the last play are both recorded.
func _two_plays_paused() -> Match:
	await _make()
	_match.start()
	assert_bool(_run_until_live()).is_true()
	for i in 30:
		_match.step(STEP)
	for i in PLAY_END_FRAMES:
		if not _match.replay_recorder.is_recording():
			break
		_match.step(STEP)
	assert_bool(_run_until_live()).is_true()
	for i in 30:
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(_match.pause_game()).is_true()
	return _match


func _open_replay() -> InstantReplay:
	_match.pause_menu.replay_requested.emit()
	return _match.instant_replay


func _props(obj: Object) -> Dictionary:
	var out := {}
	for p: Dictionary in obj.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[p["name"]] = str(obj.get(p["name"]))
	return out


## What the replay must never change: rules, clocks and stats.
func _state() -> Dictionary:
	return {
		"score": [_match.rules.get_score(0), _match.rules.get_score(1)],
		"offense": _match.rules.get_offense(),
		"spot": _match.rules.get_spot_yd(),
		"game_clock": _match.clock.get_game_clock_sec(),
		"play_clock": _match.clock.get_play_clock_sec(),
		"phase": _match.get_phase(),
		"plays": _match.plays_run,
		"stats": _props(_match.stats_feed.stats),
	}


func _assert_same_transforms(a: Array, b: Array) -> void:
	assert_int(a.size()).is_equal(b.size())
	for i in a.size():
		assert_bool((a[i] as Transform3D).is_equal_approx(b[i])).override_failure_message(
				"transform %d differs" % i).is_true()


# --- Pause menu ---

func test_the_pause_menu_lists_replay_only_once_a_play_is_recorded() -> void:
	await _make()
	_match.start()
	assert_bool(_match.pause_game()).is_true()
	assert_bool(_match.pause_menu.is_replay_listed()).is_false()
	_match.resume_game()
	assert_bool(_run_until_live()).is_true()
	for i in 20:
		_match.step(STEP)
	assert_bool(_match.pause_game()).is_true()
	assert_bool(_match.pause_menu.is_replay_listed()).is_true()


func test_asking_for_a_replay_with_nothing_recorded_just_brings_the_menu_back() -> void:
	await _make()
	_match.start()
	assert_bool(_match.pause_game()).is_true()
	var before := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	_match.pause_menu.replay_requested.emit()
	assert_bool(_match.instant_replay.is_active()).is_false()
	assert_bool(_match.pause_menu.is_open()).is_true()
	_assert_same_transforms(before, ReplayRecorder.snapshot(_match.ball, _match.rosters))


# --- Entering, playing and leaving ---

func test_entering_plays_back_and_exiting_restores_every_transform_and_leaves_the_match_alone() -> void:
	await _live_paused()
	var transforms_before := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	var state_before := _state()
	var replay := _open_replay()
	assert_bool(replay.is_active()).is_true()
	assert_bool(_match.pause_menu.is_open()).is_false()
	assert_bool(replay.is_playing()).is_true()
	# At the start of the clip the players are where the play began, not where it stopped.
	replay.seek(0.0)
	var at_start := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	var moved := false
	for i in at_start.size():
		if not (transforms_before[i] as Transform3D).origin.is_equal_approx((at_start[i] as Transform3D).origin):
			moved = true
	assert_bool(moved).is_true()
	# Every control, then the match is still exactly as it was.
	replay.advance(0.2)
	replay.scrub(1)
	replay.cycle_speed()
	replay.cycle_camera()
	replay.restart()
	replay.seek(replay.get_duration())
	assert_dict(_state()).is_equal(state_before)
	replay.exit()
	assert_bool(replay.is_active()).is_false()
	_assert_same_transforms(transforms_before, ReplayRecorder.snapshot(_match.ball, _match.rosters))
	assert_dict(_state()).is_equal(state_before)
	# Back to the pause menu, the match still paused.
	assert_bool(_match.is_game_paused()).is_true()
	assert_bool(_match.pause_menu.is_open()).is_true()


func test_back_button_closes_the_replay_and_reopens_the_menu() -> void:
	await _live_paused()
	var replay := _open_replay()
	var exited := [false]
	replay.exited.connect(func() -> void: exited[0] = true)
	var buttons := replay.get_buttons()
	assert_int(buttons.size()).is_equal(8)
	buttons[buttons.size() - 1].pressed.emit()
	assert_bool(exited[0]).is_true()
	assert_bool(replay.is_active()).is_false()
	assert_bool(_match.pause_menu.is_open()).is_true()


func test_resuming_the_match_while_replaying_puts_everything_back() -> void:
	await _live_paused()
	var before := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	var replay := _open_replay()
	replay.seek(0.0)
	_match.resume_game()
	assert_bool(replay.is_active()).is_false()
	_assert_same_transforms(before, ReplayRecorder.snapshot(_match.ball, _match.rosters))
	# The match carries on.
	var clock := _match.clock.get_play_clock_sec()
	var live_clock := _match.clock.get_game_clock_sec()
	for i in 10:
		_match.step(STEP)
	assert_bool(_match.clock.get_game_clock_sec() != live_clock or _match.clock.get_play_clock_sec() != clock).is_true()


# --- Playback ---

func test_speeds_scrub_restart_and_the_end_of_the_clip() -> void:
	await _live_paused()
	var replay := _open_replay()
	var step_s := replay.tuning.scrub_step_s
	assert_float(replay.get_duration()).is_greater(step_s)
	replay.seek(0.0)
	assert_float(replay.get_speed()).is_equal(1.0)
	replay.advance(0.2)
	assert_float(replay.get_time()).is_equal_approx(0.2, 0.0001)
	assert_float(replay.cycle_speed()).is_equal(2.0)
	replay.advance(0.1)
	assert_float(replay.get_time()).is_equal_approx(0.4, 0.0001)
	# The speeds wrap round to the slowest.
	assert_float(replay.cycle_speed()).is_equal(0.25)
	replay.advance(0.4)
	assert_float(replay.get_time()).is_equal_approx(0.5, 0.0001)
	assert_float(replay.cycle_speed()).is_equal(0.5)
	assert_float(replay.cycle_speed()).is_equal(1.0)
	# The end of the clip stops playback; play starts over.
	replay.advance(1000.0)
	assert_float(replay.get_time()).is_equal(replay.get_duration())
	assert_bool(replay.is_playing()).is_false()
	replay.toggle_play()
	assert_float(replay.get_time()).is_equal(0.0)
	assert_bool(replay.is_playing()).is_true()
	# Scrubbing pauses and steps; it clamps at both ends.
	replay.scrub(1)
	assert_bool(replay.is_playing()).is_false()
	assert_float(replay.get_time()).is_equal_approx(step_s, 0.0001)
	replay.scrub(-1)
	replay.scrub(-1)
	assert_float(replay.get_time()).is_equal(0.0)
	replay.seek(replay.get_duration())
	replay.scrub(1)
	assert_float(replay.get_time()).is_equal(replay.get_duration())
	replay.restart()
	assert_float(replay.get_time()).is_equal(0.0)
	assert_bool(replay.is_playing()).is_true()
	replay.toggle_play()
	assert_bool(replay.is_playing()).is_false()
	replay.advance(0.5)
	assert_float(replay.get_time()).is_equal(0.0)


func test_the_replayed_frames_are_the_recorded_ones() -> void:
	await _live_paused()
	var replay := _open_replay()
	var clip := _match.replay_recorder.current
	for t in [0.0, 0.37, replay.get_duration() * 0.5, replay.get_duration()]:
		replay.seek(t)
		_assert_same_transforms(clip.sample(clip.start_s() + t),
				ReplayRecorder.snapshot(_match.ball, _match.rosters))


func test_switching_between_this_play_and_the_last_play() -> void:
	await _live_paused()
	var one := _open_replay()
	assert_bool(one.can_switch()).is_false()
	assert_bool(one.switch_clip()).is_false()
	one.exit()
	_match.resume_game()
	_match.free()
	_match = null
	await _two_plays_paused()
	var replay := _open_replay()
	var recorder := _match.replay_recorder
	assert_bool(replay.can_switch()).is_true()
	assert_int(replay.get_which()).is_equal(InstantReplay.Which.CURRENT)
	assert_float(replay.get_duration()).is_equal_approx(recorder.current.duration_s(), 0.0001)
	assert_bool(replay.switch_clip()).is_true()
	assert_int(replay.get_which()).is_equal(InstantReplay.Which.PREVIOUS)
	assert_float(replay.get_duration()).is_equal_approx(recorder.previous.duration_s(), 0.0001)
	assert_float(replay.get_time()).is_equal(0.0)
	assert_bool(replay.is_playing()).is_true()
	assert_bool(replay.switch_clip()).is_true()
	assert_int(replay.get_which()).is_equal(InstantReplay.Which.CURRENT)
	# It can open straight on the last play.
	replay.exit()
	assert_bool(replay.enter(InstantReplay.Which.PREVIOUS)).is_true()
	assert_int(replay.get_which()).is_equal(InstantReplay.Which.PREVIOUS)


# --- Camera and HUD ---

func test_follow_keeps_the_match_cameras_view_and_orbit_stays_inside_its_limits() -> void:
	await _live_paused()
	var offset := _match.camera.global_position - _match.ball.global_position
	var replay := _open_replay()
	assert_int(replay.get_camera_mode()).is_equal(InstantReplay.CameraMode.FOLLOW)
	assert_bool(replay.get_camera().current).is_true()
	for t in [0.0, 0.4, replay.get_duration()]:
		replay.seek(t)
		var seen := replay.get_camera().global_position - _match.ball.global_position
		assert_bool(seen.is_equal_approx(offset)).override_failure_message("lost the offset at %f" % t).is_true()
	assert_int(replay.cycle_camera()).is_equal(InstantReplay.CameraMode.ORBIT)
	var tuning := replay.tuning
	var ball_at := _match.ball.global_position
	for i in 60:
		replay.orbit(0.1, Vector2(0.0, 1.0), 0.0)
	var up := replay.get_camera().global_position - ball_at
	assert_float(asin(up.y / up.length())).is_less_equal(deg_to_rad(tuning.orbit_pitch_max_deg) + 0.001)
	for i in 120:
		replay.orbit(0.1, Vector2(0.0, -1.0), 0.0)
	var down := replay.get_camera().global_position - ball_at
	assert_float(asin(down.y / down.length())).is_greater_equal(deg_to_rad(tuning.orbit_pitch_min_deg) - 0.001)
	for i in 200:
		replay.orbit(0.1, Vector2.ZERO, 1.0)
	assert_float(replay.get_camera().global_position.distance_to(ball_at)).is_less_equal(tuning.orbit_distance_max_m + 0.01)
	for i in 200:
		replay.orbit(0.1, Vector2.ZERO, -1.0)
	assert_float(replay.get_camera().global_position.distance_to(ball_at)).is_greater_equal(tuning.orbit_distance_min_m - 0.01)
	# Orbit follows the replayed ball: the camera keeps its distance as it moves.
	replay.seek(replay.get_duration())
	assert_float(replay.get_camera().global_position.distance_to(_match.ball.global_position)) \
			.is_equal_approx(tuning.orbit_distance_min_m, 0.01)
	assert_int(replay.cycle_camera()).is_equal(InstantReplay.CameraMode.FOLLOW)


func test_the_hud_hides_and_the_match_camera_and_hud_come_back() -> void:
	await _live_paused()
	assert_object(_match.hud).is_not_null()
	var hud_was := _match.hud.visible
	var replay := _open_replay()
	assert_bool(_match.hud.visible).is_false()
	replay.exit()
	assert_bool(_match.hud.visible).is_equal(hud_was)
	assert_bool(_match.camera.current).is_true()
	assert_object(replay.get_camera()).is_null()


# --- The bar ---

func test_the_replay_bar_fits_1280x800_and_1280x720_with_readable_text() -> void:
	await _live_paused()
	var replay := _open_replay()
	var bar := replay.get_bar()
	assert_object(bar).is_not_null()
	for height in [800.0, 720.0]:
		replay.apply_sizes(height)
		var size := bar.get_combined_minimum_size()
		assert_float(size.x).override_failure_message("bar too wide at %d: %f" % [height, size.x]).is_less_equal(1280.0)
		assert_float(size.y).is_less(height / 3.0)
		for b in replay.get_buttons():
			assert_int(b.get_theme_font_size(&"font_size")).is_greater_equal(9)
		for label in bar.find_children("*", "Label", true, false):
			assert_int((label as Label).get_theme_font_size(&"font_size")).is_greater_equal(9)
	# Text comes from the translation table, never a raw key.
	for b in replay.get_buttons():
		assert_str(b.text).is_not_empty()
		assert_bool(b.text.begins_with("HUD_")).is_false()
	for line: Label in [replay.get_hint(), replay.get_hint_keys()]:
		assert_str(line.text).is_not_empty()
		assert_bool(line.text.begins_with("HUD_")).is_false()


func test_freeing_match_during_open_replay_closes_cleanly() -> void:
	await _live_paused()
	var vp := _match.get_viewport()
	var replay := _open_replay()
	var on_resize := Callable(replay, &"_on_viewport_resized")
	assert_bool(vp.size_changed.is_connected(on_resize)).is_true()
	var saved_frame := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	# Remove and free the match while replay is active: _exit_tree -> close() disconnects viewport size_changed.
	remove_child(_match)
	assert_bool(vp.size_changed.is_connected(on_resize)).is_false()
	assert_bool(replay.is_active()).is_false()
	ReplayRecorder.apply(saved_frame, _match.ball, _match.rosters)
	_match.free()
	_match = null
