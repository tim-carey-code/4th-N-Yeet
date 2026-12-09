# Tests for the AudioService autoload (scripts/autoload/audio_service.gd).
# Each test builds its own AudioService, GameSettings and Events bus, so the
# real autoloads are untouched. The buses are global in AudioServer, so
# the volumes are reset after each test. Tests call _on_player_finished() and
# _process() directly, so the real AudioStreamPlayer.finished signal and real
# playback are not exercised (not reliable in headless CI).
extends GdUnitTestSuite

const AudioServiceScript := preload("res://scripts/autoload/audio_service.gd")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const SETTINGS_FILE := "user://test_audio_settings.cfg"
const TUNING_FILE := "user://test_audio_tuning.tres"
const BAD_TUNING_FILE := "user://test_audio_tuning_bad.tres"

var _audio: Node
var _settings: Node
var _bus: Node
var _events: Array = []


func before_test() -> void:
	DirAccess.remove_absolute(SETTINGS_FILE)
	var tuning := AudioTuning.new()
	tuning.duck_db = -10.0
	tuning.crowd_duck_db = -5.0
	tuning.duck_fade_in = 0.0
	tuning.duck_fade_out = 0.0
	tuning.max_queued_lines = 3
	ResourceSaver.save(tuning, TUNING_FILE)
	_events.clear()
	_bus = EventsScript.new()
	_bus.announcer_line_started.connect(func(id: StringName) -> void: _events.append("start:" + id))
	_bus.announcer_line_finished.connect(func(id: StringName) -> void: _events.append("end:" + id))
	_settings = GameSettingsScript.new()
	_settings.events = _bus
	_settings.settings_path = SETTINGS_FILE
	_settings.load_settings()
	_audio = AudioServiceScript.new()
	_audio.events = _bus
	_audio.settings = _settings
	_audio.tuning_path = TUNING_FILE
	add_child(_audio)


func after_test() -> void:
	_audio.free()
	_settings.free()
	_bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)
	for bus_name: StringName in AudioServiceScript.BUS_SETTINGS:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus_name), 0.0)


func test_six_buses_exist_and_send_to_master() -> void:
	for bus_name: StringName in AudioServiceScript.BUS_SETTINGS:
		var idx := AudioServer.get_bus_index(bus_name)
		assert_int(idx).is_greater_equal(0)
		if bus_name != &"Master":
			assert_str(AudioServer.get_bus_send(idx)).is_equal("Master")


func test_ensure_buses_twice_adds_nothing() -> void:
	var count := AudioServer.bus_count
	_audio.ensure_buses()
	assert_int(AudioServer.bus_count).is_equal(count)


func test_master_bus_has_a_safety_limiter() -> void:
	# Issue #227: overlapping voices (max_voices = 8) must not clip Master.
	# The limiter lives in default_bus_layout.tres, which the engine loads at
	# startup, so it is on the global Master bus in every run including CI.
	var idx := AudioServer.get_bus_index(&"Master")
	assert_int(idx).is_greater_equal(0)
	var limited := false
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectHardLimiter:
			limited = true
	assert_bool(limited).is_true()


func test_every_bus_has_a_setting() -> void:
	for bus_name: StringName in AudioServiceScript.BUS_SETTINGS:
		assert_bool(_settings.has_setting(&"audio", AudioServiceScript.BUS_SETTINGS[bus_name])).is_true()


func test_default_volumes_are_full() -> void:
	for bus_name: StringName in AudioServiceScript.BUS_SETTINGS:
		assert_float(_audio.get_bus_volume_db(bus_name)).is_equal_approx(0.0, 0.001)


func test_volume_to_db() -> void:
	assert_float(AudioServiceScript.volume_to_db(1.0)).is_equal_approx(0.0, 0.001)
	assert_float(AudioServiceScript.volume_to_db(0.5)).is_equal_approx(-6.0206, 0.001)
	assert_float(AudioServiceScript.volume_to_db(0.0)).is_equal(AudioServiceScript.SILENT_DB)


func test_slider_change_updates_its_bus_live() -> void:
	_settings.set_value(&"audio", &"sfx_volume", 0.5)
	assert_float(_audio.get_bus_volume_db(&"SFX")).is_equal_approx(-6.0206, 0.001)
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(0.0, 0.001)


func test_zero_volume_is_silent() -> void:
	_settings.set_value(&"audio", &"master_volume", 0.0)
	assert_float(_audio.get_bus_volume_db(&"Master")).is_equal(AudioServiceScript.SILENT_DB)


func test_reload_applies_saved_volumes() -> void:
	_settings.set_value(&"audio", &"ui_volume", 0.25)
	assert_float(_audio.get_bus_volume_db(&"UI")).is_equal_approx(-12.0412, 0.001)
	_settings.reset_all()
	assert_float(_audio.get_bus_volume_db(&"UI")).is_equal_approx(0.0, 0.001)
	var file := ConfigFile.new()
	file.set_value("audio", "ui_volume", 0.25)
	file.save(SETTINGS_FILE)
	_settings.load_settings()
	assert_float(_audio.get_bus_volume_db(&"UI")).is_equal_approx(-12.0412, 0.001)


func test_other_sections_are_ignored() -> void:
	_bus.setting_changed.emit(&"video", &"master_volume", 0.1)
	assert_float(_audio.get_bus_volume_db(&"Master")).is_equal_approx(0.0, 0.001)


func test_one_line_plays_and_ducks_music() -> void:
	assert_bool(_audio.queue_announcer_line(_stream(), &"a")).is_true()
	assert_bool(_audio.is_announcer_playing()).is_true()
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(-10.0, 0.001)
	_audio._on_player_finished()
	assert_bool(_audio.is_announcer_playing()).is_false()
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(0.0, 0.001)
	assert_array(_events).is_equal(["start:a", "end:a"])


func test_lines_play_one_at_a_time_in_order() -> void:
	_audio.queue_announcer_line(_stream(), &"a")
	_audio.queue_announcer_line(_stream(), &"b")
	assert_int(_audio.get_queued_line_count()).is_equal(1)
	assert_array(_events).is_equal(["start:a"])
	_audio._on_player_finished()
	assert_array(_events).is_equal(["start:a", "end:a", "start:b"])
	assert_float(_audio.get_music_duck_db()).is_equal_approx(-10.0, 0.001)
	_audio._on_player_finished()
	assert_array(_events).is_equal(["start:a", "end:a", "start:b", "end:b"])
	assert_float(_audio.get_music_duck_db()).is_equal(0.0)


func test_duck_adds_to_the_music_slider() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.5)
	_audio.queue_announcer_line(_stream(), &"a")
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(-16.0206, 0.001)
	_settings.set_value(&"audio", &"music_volume", 1.0)
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(-10.0, 0.001)


func test_one_line_also_ducks_the_crowd() -> void:
	_audio.queue_announcer_line(_stream(), &"a")
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(-5.0, 0.001)
	assert_float(_audio.get_crowd_duck_db()).is_equal_approx(-5.0, 0.001)
	_audio._on_player_finished()
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(0.0, 0.001)
	assert_float(_audio.get_crowd_duck_db()).is_equal_approx(0.0, 0.001)


func test_crowd_duck_adds_to_the_crowd_slider() -> void:
	_settings.set_value(&"audio", &"crowd_volume", 0.5)
	_audio.queue_announcer_line(_stream(), &"a")
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(-11.0206, 0.001)


func test_zero_crowd_duck_leaves_the_crowd_alone() -> void:
	var tuning := AudioTuning.new()
	tuning.duck_db = -10.0
	tuning.crowd_duck_db = 0.0
	tuning.duck_fade_in = 0.0
	tuning.duck_fade_out = 0.0
	_audio._tuning = tuning
	_audio.queue_announcer_line(_stream(), &"a")
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(0.0, 0.001)
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(-10.0, 0.001)


func test_crowd_duck_fades_over_time() -> void:
	var tuning := AudioTuning.new()
	tuning.duck_db = -10.0
	tuning.crowd_duck_db = -6.0
	tuning.duck_fade_in = 1.0
	_audio._tuning = tuning
	_audio.queue_announcer_line(_stream(), &"a")
	assert_float(_audio.get_crowd_duck_db()).is_equal(0.0)
	_audio._process(0.5)
	assert_float(_audio.get_crowd_duck_db()).is_equal_approx(-3.0, 0.001)
	assert_float(_audio.get_music_duck_db()).is_equal_approx(-5.0, 0.001)
	_audio._process(1.0)
	assert_float(_audio.get_crowd_duck_db()).is_equal_approx(-6.0, 0.001)
	assert_float(_audio.get_music_duck_db()).is_equal_approx(-10.0, 0.001)
	assert_bool(_audio.is_processing()).is_false()


func test_duck_fades_over_time() -> void:
	var tuning := AudioTuning.new()
	tuning.duck_db = -10.0
	tuning.duck_fade_in = 1.0
	_audio._tuning = tuning
	_audio.queue_announcer_line(_stream(), &"a")
	assert_float(_audio.get_music_duck_db()).is_equal(0.0)
	_audio._process(0.5)
	assert_float(_audio.get_music_duck_db()).is_equal_approx(-5.0, 0.001)
	_audio._process(1.0)
	assert_float(_audio.get_music_duck_db()).is_equal_approx(-10.0, 0.001)
	assert_bool(_audio.is_processing()).is_false()


func test_full_queue_drops_new_lines() -> void:
	_audio.queue_announcer_line(_stream(), &"playing")
	for i in 3:
		assert_bool(_audio.queue_announcer_line(_stream(), &"q")).is_true()
	assert_bool(_audio.queue_announcer_line(_stream(), &"extra")).is_false()
	assert_int(_audio.get_queued_line_count()).is_equal(3)


func test_line_queued_from_finished_handler_plays_once() -> void:
	_bus.announcer_line_finished.connect(func(id: StringName) -> void:
		if id == &"a":
			_audio.queue_announcer_line(_stream(), &"c"))
	_audio.queue_announcer_line(_stream(), &"a")
	_audio.queue_announcer_line(_stream(), &"b")
	_audio._on_player_finished()
	assert_array(_events).is_equal(["start:a", "end:a", "start:b"])
	_audio._on_player_finished()
	assert_array(_events).is_equal(["start:a", "end:a", "start:b", "end:b", "start:c"])
	assert_int(_audio.get_queued_line_count()).is_equal(0)


func test_bad_tuning_is_clamped() -> void:
	var tuning := AudioTuning.new()
	tuning.duck_db = 6.0
	tuning.max_queued_lines = 0
	ResourceSaver.save(tuning, BAD_TUNING_FILE)
	_audio.tuning_path = BAD_TUNING_FILE
	_audio._load_tuning()
	assert_bool(_audio.queue_announcer_line(_stream(), &"a")).is_true()
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(0.0, 0.001)


func test_null_stream_is_refused() -> void:
	assert_bool(_audio.queue_announcer_line(null, &"x")).is_false()
	assert_bool(_audio.is_announcer_playing()).is_false()


func test_skip_moves_to_next_line() -> void:
	_audio.queue_announcer_line(_stream(), &"a")
	_audio.queue_announcer_line(_stream(), &"b")
	_audio.skip_announcer_line()
	assert_array(_events).is_equal(["start:a", "end:a", "start:b"])


func test_clear_queue_lets_current_line_finish() -> void:
	_audio.queue_announcer_line(_stream(), &"a")
	_audio.queue_announcer_line(_stream(), &"b")
	_audio.clear_announcer_queue()
	assert_bool(_audio.is_announcer_playing()).is_true()
	_audio._on_player_finished()
	assert_bool(_audio.is_announcer_playing()).is_false()
	assert_array(_events).is_equal(["start:a", "end:a"])


func test_clear_with_stop_silences_at_once() -> void:
	_audio.queue_announcer_line(_stream(), &"a")
	_audio.queue_announcer_line(_stream(), &"b")
	_audio.clear_announcer_queue(true)
	assert_bool(_audio.is_announcer_playing()).is_false()
	assert_float(_audio.get_bus_volume_db(&"Music")).is_equal_approx(0.0, 0.001)


func test_swell_rises_holds_and_settles_on_the_crowd_bed() -> void:
	assert_bool(_audio.start_loop(&"crowd_bed")).is_true()
	var bed: AudioStreamPlayer = _audio._loops[&"crowd_bed"]
	var base := bed.volume_db
	_audio.swell_crowd(4.0, 0.5, 1.0, 1.0)
	assert_float(_audio.get_crowd_swell_db()).is_equal_approx(0.0, 0.001)
	_audio._process(0.25)
	assert_float(bed.volume_db).is_equal_approx(base + 2.0, 0.001)
	_audio._process(1.25)
	assert_float(bed.volume_db).is_equal_approx(base + 4.0, 0.001)
	_audio._process(0.5)
	assert_float(bed.volume_db).is_equal_approx(base + 2.0, 0.001)
	_audio._process(0.5)
	assert_float(_audio.get_crowd_swell_db()).is_equal_approx(0.0, 0.001)
	assert_float(bed.volume_db).is_equal_approx(base, 0.001)
	_audio.stop_loop(&"crowd_bed")


func test_a_second_swell_does_not_stack_or_dip() -> void:
	_audio.swell_crowd(3.0, 0.0, 2.0, 1.0)
	assert_float(_audio.get_crowd_swell_db()).is_equal_approx(3.0, 0.001)
	_audio.swell_crowd(2.0, 0.0, 2.0, 1.0)
	assert_float(_audio.get_crowd_swell_db()).is_equal_approx(3.0, 0.001)
	_audio.swell_crowd(-5.0, 0.0, 2.0, 1.0)
	assert_float(_audio.get_crowd_swell_db()).is_equal_approx(3.0, 0.001)


func test_announcer_duck_still_applies_during_a_swell() -> void:
	_audio.start_loop(&"crowd_bed")
	var bed: AudioStreamPlayer = _audio._loops[&"crowd_bed"]
	var base := bed.volume_db
	_audio.swell_crowd(4.0, 0.0, 5.0, 1.0)
	_audio.queue_announcer_line(_stream(), &"a")
	# The bus ducks by crowd_duck_db (-5) and the bed keeps its swell on top.
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(-5.0, 0.001)
	assert_float(bed.volume_db).is_equal_approx(base + 4.0, 0.001)
	_audio._on_player_finished()
	assert_float(_audio.get_bus_volume_db(&"Crowd")).is_equal_approx(0.0, 0.001)
	assert_float(bed.volume_db).is_equal_approx(base + 4.0, 0.001)
	_audio.stop_loop(&"crowd_bed")


func test_a_reaction_stinger_is_not_swelled_and_stays_on_the_crowd_bus() -> void:
	_audio.swell_crowd(4.0, 0.0, 5.0, 1.0)
	assert_bool(_audio.play_sfx(&"crowd_cheer")).is_true()
	var voice := _audio.get_children().back() as AudioStreamPlayer
	assert_str(voice.bus).is_equal("Crowd")
	var cue: SfxCue = _audio.get_sfx_catalog().find_cue(&"crowd_cheer")
	assert_float(voice.volume_db).is_equal_approx(cue.volume_db, 0.001)
	voice.stop()


func _stream() -> AudioStream:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 8000
	wav.data = PackedByteArray([0, 0, 0, 0])
	return wav
