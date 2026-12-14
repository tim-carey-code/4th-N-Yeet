# Tests for Instant Replay recording (issue #261): the clip ring and blending,
# the recorder keeping this play and the last one, and it never touching the match.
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


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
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
	_match.human_team = -1
	_match.quarter_length_override_sec = 180.0
	_match.seed_value = 1
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _run_until(phase: int, frames := 2000) -> bool:
	for i in frames:
		if _match.get_phase() == phase:
			return true
		_match.step(STEP)
	return _match.get_phase() == phase


func _frame(x: float, yaw := 0.0) -> Array:
	return [Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.0, 0.0))]


# --- ReplayClip ---

func test_a_clip_keeps_only_max_frames_and_drops_the_oldest() -> void:
	var clip := ReplayClip.new(3)
	for i in 5:
		clip.add(float(i), _frame(float(i)))
	assert_int(clip.size()).is_equal(3)
	assert_float(clip.start_s()).is_equal(2.0)
	assert_float(clip.end_s()).is_equal(4.0)
	assert_float(clip.duration_s()).is_equal(2.0)
	assert_float((clip.sample(2.0)[0] as Transform3D).origin.x).is_equal(2.0)


func test_sampling_blends_positions_and_rotations_and_clamps() -> void:
	var clip := ReplayClip.new(10)
	clip.add(1.0, _frame(0.0, 0.0))
	clip.add(3.0, _frame(10.0, PI / 2.0))
	var mid := clip.sample(2.0)[0] as Transform3D
	assert_float(mid.origin.x).is_equal_approx(5.0, 0.0001)
	assert_float(mid.basis.get_euler().y).is_equal_approx(PI / 4.0, 0.001)
	assert_float((clip.sample(-5.0)[0] as Transform3D).origin.x).is_equal(0.0)
	assert_float((clip.sample(99.0)[0] as Transform3D).origin.x).is_equal(10.0)
	assert_array(ReplayClip.new(4).sample(1.0)).is_empty()


func test_replay_tuning_validates_and_catches_bad_values() -> void:
	var good := load("res://data/match/replay_tuning.tres") as ReplayTuning
	assert_array(Array(good.validate())).is_empty()
	var cases := {
		"sample_hz": 0.0, "max_clip_s": -1.0, "scrub_step_s": 0.0,
		"default_speed_index": 9, "stick_deadzone": 1.0,
		"orbit_pitch_max_deg": 95.0, "orbit_distance_max_m": 1.0,
	}
	for key: String in cases:
		var bad := good.duplicate() as ReplayTuning
		bad.set(key, cases[key])
		assert_array(Array(bad.validate())).override_failure_message("%s not caught" % key).is_not_empty()
	var no_speeds := good.duplicate() as ReplayTuning
	no_speeds.speeds = PackedFloat32Array()
	assert_array(Array(no_speeds.validate())).is_not_empty()


# --- ReplayRecorder ---

func test_the_recorder_samples_at_the_tuned_rate_and_keeps_the_ring_bounded() -> void:
	await _make()
	var tuning := (load("res://data/match/replay_tuning.tres") as ReplayTuning).duplicate() as ReplayTuning
	tuning.sample_hz = 30.0
	tuning.max_clip_s = 0.5
	var recorder := ReplayRecorder.new()
	recorder.tuning = tuning
	recorder.bind(_match.ball, _match.rosters)
	recorder.on_phase(Phase.LIVE)
	for i in 60:
		recorder.capture(STEP)
	# 60 steps is 1 s: 30 samples, but the ring only holds 0.5 s of them.
	assert_int(recorder.current.size()).is_equal(tuning.max_frames())
	assert_int(tuning.max_frames()).is_equal(15)
	var bodies := 0
	for roster: Array in _match.rosters:
		bodies += roster.size()
	# Every body, the ball and its mesh.
	assert_int((recorder.current.frames[0] as Array).size()).is_equal(bodies + 2)


func test_nothing_is_recorded_outside_live_and_capturing_changes_nothing() -> void:
	await _make()
	var recorder := ReplayRecorder.new()
	recorder.bind(_match.ball, _match.rosters)
	recorder.on_phase(Phase.PRE_SNAP)
	for i in 30:
		recorder.capture(STEP)
	assert_bool(recorder.has_clip()).is_false()
	recorder.on_phase(Phase.LIVE)
	var before := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	for i in 30:
		recorder.capture(STEP)
	var after := ReplayRecorder.snapshot(_match.ball, _match.rosters)
	assert_bool(recorder.has_clip()).is_true()
	for i in before.size():
		assert_bool((before[i] as Transform3D).is_equal_approx(after[i])).is_true()


## The post-play WHISTLE hold (#679) keeps the clip growing so the replay ends
## on the slide coming to rest, not on the contact frame; PLAY_CALL stops it
## and only the next snap (LIVE) starts a new clip.
func test_recording_runs_through_the_whistle_and_stops_at_play_call() -> void:
	await _make()
	var recorder := ReplayRecorder.new()
	recorder.bind(_match.ball, _match.rosters)
	recorder.on_phase(Phase.LIVE)
	for i in 60:
		recorder.capture(STEP)
	var clip := recorder.current
	var live_frames := clip.size()
	recorder.on_phase(Phase.WHISTLE)
	for i in 60:
		recorder.capture(STEP)
	assert_bool(recorder.is_recording()).is_true()
	assert_object(recorder.current).is_same(clip)
	assert_int(clip.size()).is_greater(live_frames)
	recorder.on_phase(Phase.PLAY_CALL)
	var held_frames := clip.size()
	recorder.on_phase(Phase.PRE_SNAP)
	for i in 60:
		recorder.capture(STEP)
	assert_bool(recorder.is_recording()).is_false()
	assert_object(recorder.current).is_same(clip)
	assert_int(clip.size()).is_equal(held_frames)
	# Only going live again starts a new clip; the old one becomes previous.
	recorder.on_phase(Phase.LIVE)
	assert_object(recorder.previous).is_same(clip)
	assert_object(recorder.current).is_not_same(clip)
	assert_int(clip.size()).is_equal(held_frames)


func test_a_match_records_live_play_and_keeps_the_last_play_through_the_whistle() -> void:
	await _make()
	_match.start()
	var recorder := _match.replay_recorder
	assert_bool(recorder.has_clip()).is_false()
	assert_bool(_run_until(Phase.LIVE)).is_true()
	assert_bool(recorder.has_clip()).is_false()
	# A CPU play can end within a couple of seconds, so stop well before that.
	for i in 40:
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(recorder.is_recording()).is_true()
	assert_object(recorder.previous).is_null()
	var first := recorder.current
	assert_int(first.size()).is_greater(15)
	# The play ends (the match moves on past the whistle within a frame or two);
	# its clip stays as the current one and nothing more is recorded.
	for i in PLAY_END_FRAMES:
		if not recorder.is_recording():
			break
		_match.step(STEP)
	assert_bool(recorder.is_recording()).is_false()
	assert_int(_match.get_phase()).is_not_equal(Phase.LIVE)
	assert_object(recorder.current).is_same(first)
	assert_object(recorder.previous).is_null()
	var frames := first.size()
	for i in 20:
		_match.step(STEP)
	assert_int(first.size()).is_equal(frames)
	# Through the play call and line-up to the next snap: it becomes the last play.
	assert_bool(_run_until(Phase.LIVE)).is_true()
	assert_object(recorder.previous).is_same(first)
	assert_int(first.size()).is_equal(frames)
	assert_object(recorder.current).is_not_same(first)
	_match.step(STEP)
	assert_bool(recorder.has_clip()).is_true()
