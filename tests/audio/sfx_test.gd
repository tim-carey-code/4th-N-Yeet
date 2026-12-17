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
## The issue's budget was 5 MB and 2 s; the real sounds of #250 raise it to 8 MB, 4 s (the
## touchdown crowd roar runs 3.5 s). Beds are exempt from the length limit.
## The forged set of #925 adds two or three takes per frequent cue: 12 MB.
const MAX_TOTAL_BYTES := 12 * 1024 * 1024
const MAX_CUE_SECONDS := 4.0
## Issue #227: placeholder WAVs stay soft, so even max_voices overlapping
## cues (plus the catalog's cue levels) cannot slam the SFX bus into clipping.
## 0.5 is -6 dBFS; the softest useful cue would still be far above the floor.
const MAX_WAV_PEAK := 0.5
const MIN_WAV_PEAK := 0.05
const SFX_DIR := "res://assets/audio/sfx/"
## Extra takes of a cue (#925), played in turn through an AudioStreamRandomizer.
const TAKES_DIR := "res://assets/audio/sfx/takes/"
const REQUIRED := [&"whistle", &"snap", &"throw", &"catch", &"tackle", &"big_hit",
		&"wall_hit", &"crowd_bed", &"score_sting",
		# On-field gameplay cues (#247).
		&"fumble", &"incomplete", &"lateral", &"block_hit", &"move_beat", &"juke", &"spin",
		&"dive", &"hurdle", &"wall_jump", &"fence_bounce",
		# Footsteps, landings and wall touches (#550).
		&"footstep_turf", &"land_turf", &"wall_touch"]

const UI_CUES := [&"ui_focus", &"ui_confirm", &"ui_cancel",
		&"audible_chime", &"play_clock_tick", &"yeet_cash_in"]


class Recorder:
	extends RefCounted
	var log: Array[String] = []
	var ducks: Array = []

	func play_sfx(cue_id: StringName) -> bool:
		log.append(String(cue_id))
		return true

	func start_loop(cue_id: StringName) -> bool:
		log.append("loop+" + cue_id)
		return true

	func stop_loop(cue_id: StringName) -> void:
		log.append("loop-" + cue_id)

	func duck_for_hit(music_db: float, crowd_db: float, _attack: float, hold: float,
			_release: float) -> void:
		ducks.append([music_db, crowd_db, hold])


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


func test_ui_cues_route_to_the_bus_controlled_by_options() -> void:
	var bus := auto_free(EventsScript.new()) as Node
	var settings := auto_free(GameSettingsScript.new()) as Node
	settings.events = bus
	settings.settings_path = SETTINGS_FILE
	settings.load_settings()
	var audio := auto_free(AudioServiceScript.new()) as Node
	audio.events = bus
	audio.settings = settings
	add_child(audio)
	var menu := auto_free(OptionsMenu.new()) as OptionsMenu
	menu.settings = settings
	add_child(menu)
	var slider := menu.find_child("UiVolume", true, false) as HSlider
	var ui_bus := AudioServer.get_bus_index(&"UI")
	slider.value = 0.25
	assert_float(AudioServer.get_bus_volume_db(ui_bus)).is_equal_approx(linear_to_db(0.25), 0.01)
	for cue_id: StringName in UI_CUES:
		assert_bool(audio.play_sfx(cue_id)).is_true()
		assert_str(_catalog.find_cue(cue_id).bus).is_equal("UI")
		var voice := audio.get_children().back() as AudioStreamPlayer
		assert_str(voice.bus).is_equal("UI")
	slider.value = 0.0
	assert_float(AudioServer.get_bus_volume_db(ui_bus)).is_equal(AudioServiceScript.SILENT_DB)
	settings.set_value(&"audio", &"ui_volume", 1.0)
	AudioService.apply_volumes()
	DirAccess.remove_absolute(SETTINGS_FILE)


func test_ui_cues_can_play_while_the_match_is_paused() -> void:
	var tree := get_tree()
	tree.paused = true
	UiSfx.clear_recent()
	UiSfx.play(&"ui_cancel")
	var voice := AudioService.get_node_or_null(^"PausedUiVoice") as AudioStreamPlayer
	assert_object(voice).is_not_null()
	if voice != null:
		assert_bool(voice.playing).is_true()
		assert_str(voice.bus).is_equal("UI")
		voice.stop()
		UiSfx.play(&"unknown_ui_cue")
		assert_bool(voice.playing).is_false()
		UiSfx.play(&"ui_focus")
		assert_bool(voice.playing).is_true()
		voice.free()
	tree.paused = false


func test_files_fit_the_budget() -> void:
	var total := 0
	for cue in _catalog.cues:
		for wav in _wavs(cue):
			assert_bool(wav.stereo).is_false()
			if not cue.loop:
				assert_float(wav.get_length()).is_less(MAX_CUE_SECONDS)
			total += FileAccess.get_file_as_bytes(wav.resource_path).size()
	assert_int(total).is_less(MAX_TOTAL_BYTES)


func test_wav_peaks_stay_soft() -> void:
	# Issue #227: every generated cue peaks well under full scale (they sat at
	# about -2 dBFS before). The import compresses streams to QOA, so the raw
	# 16-bit PCM is read from the .wav source files, like the budget test does.
	for cue in _catalog.cues:
		for wav in _wavs(cue):
			var info := _wav_info(wav.resource_path)
			assert_dict(info).is_not_empty()
			assert_bool(info["pcm"]).is_true()
			assert_int(info["bits"]).is_equal(16)
			assert_int(info["channels"]).is_equal(1)
			assert_float(info["peak"]).is_greater(MIN_WAV_PEAK)
			assert_float(info["peak"]).is_less_equal(MAX_WAV_PEAK)


## The WAV files of a cue: its one stream, or every take of its randomizer (#925).
func _wavs(cue: SfxCue) -> Array[AudioStreamWAV]:
	var out: Array[AudioStreamWAV] = []
	var rnd := cue.stream as AudioStreamRandomizer
	if rnd == null:
		var wav := cue.stream as AudioStreamWAV
		assert_object(wav).is_not_null()
		out.append(wav)
		return out
	assert_int(rnd.streams_count).is_greater(1)
	for i in rnd.streams_count:
		var take := rnd.get_stream(i) as AudioStreamWAV
		assert_object(take).is_not_null()
		out.append(take)
	return out


## Parses one generated WAV (RIFF/PCM): sample width, channel count and peak.
## An empty Dictionary means the file is missing or not a RIFF/WAVE file.
func _wav_info(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	f.seek(8)
	if f.get_32() != 0x45564157:  # "WAVE"
		return {}
	var info := {"pcm": false, "bits": 0, "channels": 0, "peak": 0.0}
	while f.get_position() + 8 <= f.get_length():
		var id := f.get_buffer(4).get_string_from_ascii()
		var size := f.get_32()
		if id == "fmt ":
			var fmt := f.get_buffer(size)
			info["pcm"] = fmt.decode_u16(0) == 1
			info["channels"] = fmt.decode_u16(2)
			info["bits"] = fmt.decode_u16(14)
		elif id == "data":
			var samples := f.get_buffer(size)
			for i in range(0, samples.size() - 1, 2):
				info["peak"] = maxf(info["peak"], absf(float(samples.decode_s16(i))) / 32768.0)
		else:
			f.seek(f.get_position() + size + (size & 1))
	return info


func test_every_wav_on_disk_is_in_the_catalog_and_listed_in_the_readme() -> void:
	var readme := FileAccess.get_file_as_string(SFX_DIR + "README.md")
	var in_catalog := {}
	for cue in _catalog.cues:
		for wav in _wavs(cue):
			in_catalog[wav.resource_path] = true
		assert_str(readme).contains("`%s`" % cue.id)
	for dir in [SFX_DIR, TAKES_DIR]:
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() == "wav":
				assert_bool(in_catalog.has(dir + file)).is_true()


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
	assert_array(rec.log).is_equal(["loop+crowd_bed", "snap", "whistle", "score_sting", "whistle_score", "loop-crowd_bed"])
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
	_hit(tackle, Tackle.Outcome.WRAP, HitTier.Tier.SOLID)
	_hit(tackle, Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	tackle.wall_pinned.emit(null, null)
	tackle.carrier_down.emit(null, Tackle.Outcome.WALL_PIN)
	assert_array(rec.log).is_equal(["throw", "catch", "catch", "tackle", "big_hit", "wall_hit", "tackle"])
	ball.free()
	tackle.free()
	sfx.free()
	parts[1].free()


## A hit as the Tackle reports it: contact_made, then carrier_down.
func _hit(tackle: Tackle, outcome: int, tier: int) -> void:
	tackle.contact_made.emit(ContactEvent.tackle(null, null, outcome, tier, 10.0))
	tackle.carrier_down.emit(null, outcome)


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


# --- On-field gameplay cues (#247) ---

func test_every_gameplay_cue_is_soft_short_and_on_the_sfx_bus() -> void:
	for cue_id: StringName in [&"fumble", &"incomplete", &"lateral", &"block_hit", &"move_beat",
			&"juke", &"spin", &"dive", &"hurdle", &"wall_jump", &"fence_bounce"]:
		var cue := _catalog.find_cue(cue_id)
		assert_object(cue).is_not_null()
		assert_str(String(cue.bus)).is_equal("SFX")
		assert_bool(cue.loop).is_false()
		# Quieter than the big hit: they fire often.
		assert_float(cue.volume_db).is_less_equal(-8.0)
		for wav in _wavs(cue):
			assert_float(wav.get_length()).is_less(1.0)
			assert_float(_wav_info(wav.resource_path)["peak"]).is_less_equal(MAX_WAV_PEAK)


func _gameplay_parts() -> Dictionary:
	var parts := _sfx()
	var sfx: MatchSfx = parts[0]
	var now := [0.0]
	sfx.cooldown_clock = func() -> float: return now[0]
	return {"sfx": sfx, "bus": parts[1], "rec": parts[2], "now": now}


func test_ball_fumble_incomplete_and_lateral_cues() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var ball := Ball.new()
	sfx.bind_ball(ball)
	ball.fumbled.emit()
	ball.incomplete.emit()
	ball.lateraled.emit(null, null)
	# A throw-away: the throw, then the incomplete thud.
	ball.thrown_away.emit(Vector3.ZERO)
	ball.incomplete.emit()
	assert_array(rec.log).is_equal(["fumble", "incomplete", "lateral", "throw", "incomplete"])
	ball.free()
	sfx.free()
	p["bus"].free()


func test_a_forced_fumble_makes_one_fumble_sound() -> void:
	# The match answers Tackle.forced_fumble with ball.fumble(): one `fumbled`.
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var ball := Ball.new()
	var tackle := Tackle.new()
	sfx.bind_ball(ball)
	sfx.bind_tackle(tackle)
	tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, _v: Vector3) -> void: ball.fumbled.emit())
	tackle.forced_fumble.emit(null, null, Vector3.ZERO)
	assert_array(rec.log).is_equal(["fumble"])
	ball.free()
	tackle.free()
	sfx.free()
	p["bus"].free()


func test_move_beat_tackle_cue_has_a_cooldown() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var now: Array = p["now"]
	var tackle := Tackle.new()
	sfx.bind_tackle(tackle)
	tackle.move_beat_tackle.emit(null, null, 0)
	tackle.move_beat_tackle.emit(null, null, 0)
	assert_array(rec.log).is_equal(["move_beat"])
	now[0] += sfx.tuning.move_cue_cooldown_sec + 0.01
	tackle.move_beat_tackle.emit(null, null, 0)
	assert_array(rec.log).is_equal(["move_beat", "move_beat"])
	tackle.free()
	sfx.free()
	p["bus"].free()


func test_five_blocks_at_the_snap_make_one_soft_pop() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var now: Array = p["now"]
	var blocking := Blocking.new()
	sfx.bind_blocking(blocking)
	for i in 5:
		blocking.contact_made.emit(ContactEvent.block(null, null, 1.0))
	assert_array(rec.log).is_equal(["block_hit"])
	now[0] += sfx.tuning.block_hit_cooldown_sec + 0.01
	blocking.contact_made.emit(ContactEvent.block(null, null, 1.0))
	assert_array(rec.log).is_equal(["block_hit", "block_hit"])
	blocking.free()
	sfx.free()
	p["bus"].free()


func test_player_moves_and_wall_moves_play_their_cues() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var now: Array = p["now"]
	var body := PlayerController.new()
	sfx.bind_player(body)
	for sig: Array in [["juke", func() -> void: body.juked.emit(1)],
			["spin", func() -> void: body.spun.emit()],
			["dive", func() -> void: body.dove.emit()],
			["hurdle", func() -> void: body.hurdled.emit()],
			["wall_jump", func() -> void: body.wall_jumped.emit()],
			["fence_bounce", func() -> void: body.fence_bounced.emit(6.0)]]:
		(sig[1] as Callable).call()
		now[0] += 1.0
	assert_array(rec.log).is_equal(["juke", "spin", "dive", "hurdle", "wall_jump", "fence_bounce"])
	body.free()
	sfx.free()
	p["bus"].free()


func test_pack_moves_play_their_staged_cues() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var now: Array = p["now"]
	var body := PlayerController.new()
	sfx.bind_player(body)
	for sig: Array in [["jump", func() -> void: body.jumped.emit()],
			["swat", func() -> void: body.swatted.emit()],
			["stiff_arm", func() -> void: body.stiff_armed.emit()],
			["truck", func() -> void: body.trucked.emit()],
			["ankle_break", func() -> void: body.ankle_broken.emit()],
			["bark_taunt", func() -> void: body.taunted.emit()],
			["bark_celebrate", func() -> void: body.celebrated.emit(0)]]:
		(sig[1] as Callable).call()
		now[0] += 1.0
	assert_array(rec.log).is_equal(["jump", "swat", "stiff_arm", "truck", "ankle_break",
			"bark_taunt", "bark_celebrate"])
	for id: StringName in [&"jump", &"swat", &"stiff_arm", &"truck", &"ankle_break",
			&"bark_taunt", &"bark_celebrate", &"whistle_score", &"crowd_roar_td"]:
		assert_object(_catalog.find_cue(id)).is_not_null()
	body.free()
	sfx.free()
	p["bus"].free()


func test_a_juke_then_a_spin_inside_the_cooldown_each_play_but_repeats_do_not() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var body := PlayerController.new()
	sfx.bind_player(body)
	body.juked.emit(0)
	body.juked.emit(1)
	body.spun.emit()
	assert_array(rec.log).is_equal(["juke", "spin"])
	body.free()
	sfx.free()
	p["bus"].free()


func test_audio_tuning_loads_with_the_new_cooldowns() -> void:
	var t := load("res://data/audio/audio_tuning.tres") as AudioTuning
	assert_float(t.block_hit_cooldown_sec).is_greater(0.0)
	assert_float(t.move_cue_cooldown_sec).is_greater(0.0)


func test_play_clock_ticks_once_per_displayed_second_across_phase_change() -> void:
	var parts := _sfx()
	var sfx: MatchSfx = parts[0]
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	var clock := MatchClock.new()
	clock.events = bus
	clock.auto_advance = false
	add_child(clock)
	sfx.clock = clock
	bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, false)
	sfx._process(0.0)
	assert_array(rec.log).is_equal(["loop+crowd_bed"])
	clock.advance(clock.get_play_clock_sec() - 5.0)
	sfx._process(0.0)
	bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	sfx._process(0.0)
	for second in range(4, 0, -1):
		clock.advance(1.0)
		sfx._process(0.0)
		sfx._process(0.0)
		assert_int(rec.log.size()).is_equal(7 - second)
	clock.advance(1.0)
	sfx._process(0.0)
	bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	sfx._process(0.0)
	assert_array(rec.log).is_equal(["loop+crowd_bed", "play_clock_tick", "play_clock_tick",
		"play_clock_tick", "play_clock_tick", "play_clock_tick", "snap"])
	sfx.free()
	clock.free()
	bus.free()


func test_only_yeet_meter_activation_plays_cash_in() -> void:
	var parts := _sfx()
	var sfx: MatchSfx = parts[0]
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.yeet_meter_changed.emit(1, 1.0, false)
	bus.yeet_meter_activated.emit(1)
	bus.yeet_meter_ended.emit(1)
	# The cash-in plays once and the fire loop burns only while Yeet mode is on (#925).
	assert_array(rec.log).is_equal(["yeet_cash_in", "loop+yeet_mode_loop", "loop-yeet_mode_loop"])
	sfx.free()
	bus.free()


# --- Tackle tiers, stumble and whiff (#471) ---

func test_tackle_tier_cues_are_in_the_catalog_and_get_louder_with_the_tier() -> void:
	for cue_id: StringName in [&"tackle_light", &"big_hit_monster", &"hit_thud", &"stumble", &"tackle_whiff"]:
		var cue := _catalog.find_cue(cue_id)
		assert_object(cue).is_not_null()
		assert_str(String(cue.bus)).is_equal("SFX")
		for wav in _wavs(cue):
			assert_float(wav.get_length()).is_less(MAX_CUE_SECONDS)
			assert_float(_wav_info(wav.resource_path)["peak"]).is_less_equal(MAX_WAV_PEAK)
			assert_float(_wav_info(wav.resource_path)["peak"]).is_greater_equal(MIN_WAV_PEAK)
	var db := []
	for tier in HitTier.COUNT:
		db.append(_catalog.find_cue(MatchSfx.HIT_CUES[tier]).volume_db)
	for i in HitTier.COUNT - 1:
		assert_float(db[i + 1]).is_greater_equal(db[i])
	# The contact cues fire often, so they stay quiet.
	assert_float(_catalog.find_cue(&"stumble").volume_db).is_less_equal(-8.0)
	assert_float(_catalog.find_cue(&"tackle_whiff").volume_db).is_less_equal(-8.0)


func test_each_hit_tier_plays_its_own_cue_and_monster_adds_a_thud() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var tackle := Tackle.new()
	sfx.bind_tackle(tackle)
	for tier in HitTier.COUNT:
		rec.log.clear()
		_hit(tackle, Tackle.Outcome.BIG_HIT, tier)
		var expected: Array = [String(MatchSfx.HIT_CUES[tier])]
		if tier == HitTier.Tier.MONSTER:
			expected.append("hit_thud")
		assert_array(rec.log).is_equal(expected)
	rec.log.clear()
	_hit(tackle, Tackle.Outcome.WRAP, HitTier.Tier.LIGHT)
	assert_array(rec.log).is_equal(["tackle_light"])
	tackle.free()
	sfx.free()
	p["bus"].free()


func test_only_heavy_and_monster_hits_duck_music_and_crowd_and_deeper_for_bigger() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var tackle := Tackle.new()
	sfx.bind_tackle(tackle)
	for tier in HitTier.COUNT:
		rec.ducks.clear()
		_hit(tackle, Tackle.Outcome.BIG_HIT, tier)
		if tier < HitTier.Tier.HEAVY:
			assert_array(rec.ducks).is_empty()
		else:
			assert_int(rec.ducks.size()).is_equal(1)
	var heavy := _duck_for(tackle, rec, HitTier.Tier.HEAVY)
	var monster := _duck_for(tackle, rec, HitTier.Tier.MONSTER)
	assert_float(monster[0]).is_less(heavy[0])
	assert_float(monster[1]).is_less(heavy[1])
	assert_float(monster[2]).is_greater(heavy[2])
	tackle.free()
	sfx.free()
	p["bus"].free()


func _duck_for(tackle: Tackle, rec: Recorder, tier: int) -> Array:
	rec.ducks.clear()
	_hit(tackle, Tackle.Outcome.BIG_HIT, tier)
	return rec.ducks[0]


func test_audio_service_ducks_music_and_crowd_briefly_and_recovers() -> void:
	var audio := auto_free(AudioServiceScript.new()) as Node
	audio.ensure_buses()
	audio._hit_duck_depth = {&"Music": 0.0, &"Crowd": 0.0}
	audio.duck_for_hit(-6.0, -9.0, 0.0, 0.5, 0.5)
	assert_float(audio.get_hit_duck_db(&"Music")).is_equal(-6.0)
	assert_float(audio.get_hit_duck_db(&"Crowd")).is_equal(-9.0)
	audio._process(0.25)
	assert_float(audio.get_hit_duck_db(&"Crowd")).is_equal(-9.0)
	audio._process(0.5)
	assert_float(audio.get_hit_duck_db(&"Crowd")).is_between(-9.0, 0.0)
	audio._process(0.5)
	assert_float(audio.get_hit_duck_db(&"Music")).is_equal(0.0)
	assert_float(audio.get_hit_duck_db(&"Crowd")).is_equal(0.0)


func test_stumble_and_whiff_cues_are_rate_limited() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var now: Array = p["now"]
	var tackle := Tackle.new()
	sfx.bind_tackle(tackle)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.STUMBLE)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.STUMBLE)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.BROKEN_TACKLE)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.BROKEN_TACKLE)
	assert_array(rec.log).is_equal(["stumble", "tackle_whiff"])
	now[0] += sfx.tuning.contact_cue_cooldown_sec + 0.01
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.STUMBLE)
	assert_array(rec.log).is_equal(["stumble", "tackle_whiff", "stumble"])
	tackle.free()
	sfx.free()
	p["bus"].free()


func test_a_whiff_a_carrier_move_caused_plays_only_the_move_beat_cue() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var now: Array = p["now"]
	var tackle := Tackle.new()
	sfx.bind_tackle(tackle)
	tackle.move_beat_tackle.emit(null, null, 0)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.BROKEN_TACKLE)
	assert_array(rec.log).is_equal(["move_beat"])
	# The next, plain whiff is heard.
	now[0] += 1.0
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.BROKEN_TACKLE)
	assert_array(rec.log).is_equal(["move_beat", "tackle_whiff"])
	tackle.free()
	sfx.free()
	p["bus"].free()


func test_a_wrap_or_hit_does_not_play_a_contact_cue() -> void:
	var p := _gameplay_parts()
	var sfx: MatchSfx = p["sfx"]
	var rec: Recorder = p["rec"]
	var tackle := Tackle.new()
	sfx.bind_tackle(tackle)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.WRAP)
	tackle.tackle_resolved.emit(null, null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_empty()
	tackle.free()
	sfx.free()
	p["bus"].free()
