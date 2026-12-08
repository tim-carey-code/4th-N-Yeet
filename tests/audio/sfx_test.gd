# Tests for the match sound effects (issue #131): the shipped catalog and its
# files, AudioService.play_sfx / loops, and MatchSfx's event-to-cue mapping.
# Real playback is not asserted (not reliable in headless CI); players are
# checked through their state.
extends GdUnitTestSuite

const AudioServiceScript := preload("res://scripts/autoload/audio_service.gd")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const SETTINGS_FILE := "user://test_sfx_settings.cfg"
## The issue's budget: total under 5 MB, each cue under 2 s except beds.
const MAX_TOTAL_BYTES := 5 * 1024 * 1024
const MAX_CUE_SECONDS := 2.0
const SFX_DIR := "res://assets/audio/sfx/"
const REQUIRED := [&"whistle", &"snap", &"throw", &"catch", &"tackle", &"big_hit",
		&"wall_hit", &"crowd_bed", &"score_sting"]


class Recorder:
	extends RefCounted
	var log: Array[String] = []

	func play_sfx(cue_id: StringName) -> bool:
		log.append(String(cue_id))
		return true

	func start_loop(cue_id: StringName) -> bool:
		log.append("loop+" + cue_id)
		return true

	func stop_loop(cue_id: StringName) -> void:
		log.append("loop-" + cue_id)


var _catalog: SfxCatalog


func before_test() -> void:
	_catalog = load("res://data/audio/sfx_catalog.tres") as SfxCatalog


func test_catalog_is_valid_and_has_every_required_cue() -> void:
	assert_array(_catalog.validate()).is_empty()
	for cue_id: StringName in REQUIRED:
		assert_object(_catalog.find_cue(cue_id)).is_not_null()


func test_cues_are_on_known_buses() -> void:
	for cue in _catalog.cues:
		assert_bool(AudioServiceScript.BUS_SETTINGS.has(cue.bus)).is_true()


func test_files_fit_the_budget() -> void:
	var total := 0
	for cue in _catalog.cues:
		var wav := cue.stream as AudioStreamWAV
		assert_object(wav).is_not_null()
		assert_bool(wav.stereo).is_false()
		if not cue.loop:
			assert_float(wav.get_length()).is_less(MAX_CUE_SECONDS)
		total += FileAccess.get_file_as_bytes(cue.stream.resource_path).size()
	assert_int(total).is_less(MAX_TOTAL_BYTES)


func test_every_wav_on_disk_is_in_the_catalog_and_listed_in_the_readme() -> void:
	var readme := FileAccess.get_file_as_string(SFX_DIR + "README.md")
	var in_catalog := {}
	for cue in _catalog.cues:
		in_catalog[cue.stream.resource_path.get_file()] = true
		assert_str(readme).contains("`%s`" % cue.id)
	for file in DirAccess.get_files_at(SFX_DIR):
		if file.get_extension() == "wav":
			assert_bool(in_catalog.has(file)).is_true()


func test_play_sfx_and_loops_on_audio_service() -> void:
	var bus := EventsScript.new()
	var settings := GameSettingsScript.new()
	settings.events = bus
	settings.settings_path = SETTINGS_FILE
	settings.load_settings()
	var audio := AudioServiceScript.new()
	audio.events = bus
	audio.settings = settings
	add_child(audio)
	assert_bool(audio.play_sfx(&"snap")).is_true()
	assert_int(audio.get_active_sfx_count()).is_equal(1)
	assert_bool(audio.start_loop(&"crowd_bed")).is_true()
	assert_bool(audio.is_loop_running(&"crowd_bed")).is_true()
	audio.stop_loop(&"crowd_bed")
	assert_bool(audio.is_loop_running(&"crowd_bed")).is_false()
	audio.free()
	settings.free()
	bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


func test_voices_are_capped() -> void:
	var bus := EventsScript.new()
	var settings := GameSettingsScript.new()
	settings.events = bus
	settings.settings_path = SETTINGS_FILE
	settings.load_settings()
	var audio := AudioServiceScript.new()
	audio.events = bus
	audio.settings = settings
	add_child(audio)
	for i in 30:
		audio.play_sfx(&"crowd_bed")
	assert_int(audio.get_active_sfx_count()).is_less_equal(audio.get_sfx_catalog().max_voices)
	audio.free()
	settings.free()
	bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


func test_unknown_cue_is_refused() -> void:
	var bus := EventsScript.new()
	var settings := GameSettingsScript.new()
	settings.events = bus
	settings.settings_path = SETTINGS_FILE
	settings.load_settings()
	var audio := AudioServiceScript.new()
	audio.events = bus
	audio.settings = settings
	add_child(audio)
	assert_bool(audio.play_sfx(&"no_such_cue")).is_false()
	audio.free()
	settings.free()
	bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


func _sfx() -> Array:
	var bus := EventsScript.new()
	var rec := Recorder.new()
	var sfx := MatchSfx.new()
	sfx.events = bus
	sfx.audio = rec
	add_child(sfx)
	return [sfx, bus, rec]


func test_match_sfx_phase_cues() -> void:
	var parts := _sfx()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, false)
	bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	bus.match_scored.emit(0, 0, 6, 6, 0)
	bus.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	assert_array(rec.log).is_equal(["loop+crowd_bed", "snap", "whistle", "score_sting", "loop-crowd_bed"])
	parts[0].free()
	bus.free()


func test_match_sfx_ball_and_tackle_cues() -> void:
	var parts := _sfx()
	var sfx: MatchSfx = parts[0]
	var rec: Recorder = parts[2]
	var ball := Ball.new()
	var tackle := Tackle.new()
	sfx.bind_ball(ball)
	sfx.bind_tackle(tackle)
	ball.thrown.emit(null, false)
	ball.caught.emit(null)
	# A wall catch fires wall_caught and caught together: one catch sound only.
	ball.wall_caught.emit(null)
	ball.caught.emit(null)
	tackle.carrier_down.emit(null, Tackle.Outcome.WRAP)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	tackle.wall_pinned.emit(null, null)
	assert_array(rec.log).is_equal(["throw", "catch", "catch", "tackle", "big_hit", "wall_hit"])
	ball.free()
	tackle.free()
	sfx.free()
	parts[1].free()


func test_match_sfx_disconnects_events_on_exit() -> void:
	var parts := _sfx()
	var sfx: MatchSfx = parts[0]
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	remove_child(sfx)
	rec.log.clear()
	bus.match_scored.emit(0, 0, 6, 6, 0)
	assert_array(rec.log).is_empty()
	assert_bool(bus.match_scored.is_connected(sfx._on_scored)).is_false()
	sfx.free()
	bus.free()
