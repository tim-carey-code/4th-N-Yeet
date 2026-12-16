extends Node
## Audio buses and the announcer queue (autoload "AudioService").
##
## Buses (docs/gdd/13-art-animation-and-audio-pipeline.md): Master, Music, SFX,
## Announcer, Crowd, UI. Everything but Master sends to Master. The buses are
## created here at startup if the project's bus layout does not have them, so
## no layout file is needed. Each bus follows its slider in GameSettings
## (section "audio", key "<bus>_volume", 0.0 to 1.0) and updates live through
## Events.setting_changed / settings_reloaded.
##
## Announcer queue: queue_announcer_line() plays lines one at a time, in order.
## While any line plays the Music and Crowd buses are ducked
## (data/audio/audio_tuning.tres, each bus has its own depth). The duck is
## added on top of the player's sliders, so the sliders still work during a
## line.
##
## Sound effects: play_sfx(cue_id) plays a one-shot from the catalog
## (data/audio/sfx_catalog.tres) on the cue's bus; start_loop / stop_loop run a
## bed such as the crowd. A cue not in the catalog is reported and skipped.
##
## Startup order: GameSettings loads before this autoload, so _ready() reads the
## volumes once and then listens for changes.

const TUNING_PATH := "res://data/audio/audio_tuning.tres"
const CATALOG_PATH := "res://data/audio/sfx_catalog.tres"
const SETTINGS_SECTION := &"audio"
const MASTER := &"Master"
## Bus name -> GameSettings key. Order is bus order.
const BUS_SETTINGS := {
	&"Master": &"master_volume",
	&"Music": &"music_volume",
	&"SFX": &"sfx_volume",
	&"Announcer": &"announcer_volume",
	&"Crowd": &"crowd_volume",
	&"UI": &"ui_volume",
}
## What a volume of 0 means: silent.
const SILENT_DB := -80.0
## Buses that duck under announcer lines, each with its own depth in tuning.
const DUCKED_BUSES: Array[StringName] = [&"Music", &"Crowd"]
const EventsBus := preload("res://scripts/autoload/events.gd")

var tuning_path: String = TUNING_PATH
var catalog_path: String = CATALOG_PATH
## The bus to emit on / the settings to follow. Null means the Events and
## GameSettings autoloads; tests pass their own.
var events: EventsBus = null
var settings: Node = null

var _tuning: AudioTuning
var _catalog: SfxCatalog
## One-shot voices, oldest first, and the running loops by cue id.
var _voices: Array[AudioStreamPlayer] = []
var _loops: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _player: AudioStreamPlayer
## Waiting lines: { "stream": AudioStream, "id": StringName }.
var _queue: Array[Dictionary] = []
var _current_id: StringName = &""
var _playing := false
## The duck on each ducked bus, in dB: bus name -> { "current": float,
## "target": float } (0 = no duck).
var _ducks: Dictionary = {}
## The crowd swell (a short rise of the crowd bed's own level, issue #249):
## its top in dB (0 = none), seconds since it started, and its shape.
var _swell_peak := 0.0
var _swell_t := 0.0
var _swell_attack := 0.0
var _swell_hold := 0.0
var _swell_release := 0.0
var _swell_db := 0.0
## The brief duck a big hit puts on the Music and Crowd buses: each bus's depth in
## dB (negative, 0 = none), seconds since it started, and its shape. Added on top of
## the announcer duck and the sliders.
var _hit_duck_depth := {&"Music": 0.0, &"Crowd": 0.0}
var _hit_duck_t := 0.0
var _hit_duck_attack := 0.0
var _hit_duck_hold := 0.0
var _hit_duck_release := 0.0
var _hit_duck_now := 0.0


func _ready() -> void:
	_load_tuning()
	_load_catalog()
	ensure_buses()
	for bus_name: StringName in DUCKED_BUSES:
		_ducks[bus_name] = {"current": 0.0, "target": 0.0}
	_player = AudioStreamPlayer.new()
	_player.bus = &"Announcer"
	_player.finished.connect(_on_player_finished)
	add_child(_player)
	var bus := _bus()
	bus.setting_changed.connect(_on_setting_changed)
	bus.settings_reloaded.connect(apply_volumes)
	apply_volumes()
	set_process(false)


func _process(delta: float) -> void:
	var settled := true
	for bus_name: StringName in _ducks:
		var duck: Dictionary = _ducks[bus_name]
		var rate := _duck_rate(bus_name)
		if rate == INF:
			duck["current"] = duck["target"]
		else:
			duck["current"] = move_toward(duck["current"], duck["target"], rate * delta)
		_apply_bus(bus_name)
		if not is_equal_approx(duck["current"], duck["target"]):
			settled = false
	if _swell_peak > 0.0:
		_swell_t += delta
		_set_swell_db(_swell_level(_swell_t))
		if _swell_t >= _swell_attack + _swell_hold + _swell_release:
			_swell_peak = 0.0
			_set_swell_db(0.0)
		else:
			settled = false
	if _hit_duck_active():
		_hit_duck_t += delta
		_hit_duck_now = _hit_duck_level(_hit_duck_t)
		if _hit_duck_t >= _hit_duck_attack + _hit_duck_hold + _hit_duck_release:
			_hit_duck_depth = {&"Music": 0.0, &"Crowd": 0.0}
			_hit_duck_now = 0.0
		for bus_name: StringName in _hit_duck_depth:
			_apply_bus(bus_name)
		settled = settled and not _hit_duck_active()
	if settled:
		set_process(false)


## Adds any of the six buses the layout lacks. Safe to call again. A bus that
## already exists is left as it is (its order and send are not enforced), so a
## future bus layout file takes over.
func ensure_buses() -> void:
	for bus_name: StringName in BUS_SETTINGS:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, MASTER)


## Pushes every volume from GameSettings onto its bus.
func apply_volumes() -> void:
	for bus_name: StringName in BUS_SETTINGS:
		_apply_bus(bus_name)


## The decibel value a 0.0 to 1.0 slider maps to (0 is silent).
static func volume_to_db(volume: float) -> float:
	if volume <= 0.0:
		return SILENT_DB
	return maxf(linear_to_db(volume), SILENT_DB)


## Adds a line to the announcer queue; it plays after the lines before it.
## Returns false if the stream is null or the queue is full (line dropped).
func queue_announcer_line(stream: AudioStream, line_id: StringName = &"") -> bool:
	if stream == null:
		push_error("AudioService: announcer line %s has no stream" % line_id)
		return false
	if _queue.size() >= _tuning.max_queued_lines:
		push_warning("AudioService: announcer queue full, dropped line %s" % line_id)
		return false
	_queue.append({"stream": stream, "id": line_id})
	if not _playing:
		_play_next()
	return true


## Stops the current line and moves on to the next one in the queue.
func skip_announcer_line() -> void:
	if _playing:
		_player.stop()
		_finish_current()


## Empties the queue. The line that is playing finishes unless stop_current.
func clear_announcer_queue(stop_current: bool = false) -> void:
	_queue.clear()
	if stop_current:
		skip_announcer_line()


func is_announcer_playing() -> bool:
	return _playing


## Lines waiting, not counting the one playing.
func get_queued_line_count() -> int:
	return _queue.size()


## The music duck right now in dB (0 when music is at the player's level).
func get_music_duck_db() -> float:
	return _duck_db(&"Music")


## The crowd duck right now in dB (0 when the crowd is at the player's level).
func get_crowd_duck_db() -> float:
	return _duck_db(&"Crowd")


## Raises the crowd bed by `db` (clamped to 0 or more) over `attack` seconds,
## holds it for `hold`, then settles back over `release`. It changes the bed
## loop's own level, not the Crowd bus, so reaction stingers are not boosted and
## the announcer duck (on the bus) still applies on top. A swell that starts
## during another one rises from where the first is and keeps the higher top.
func swell_crowd(db: float, attack: float, hold: float, release: float) -> void:
	db = maxf(db, 0.0)
	if db <= 0.0:
		return
	var from := _swell_db
	_swell_peak = maxf(db, from)
	_swell_attack = maxf(attack, 0.0)
	_swell_hold = maxf(hold, 0.0)
	_swell_release = maxf(release, 0.0)
	_swell_t = _swell_attack * from / _swell_peak if _swell_attack > 0.0 else 0.0
	_set_swell_db(_swell_level(_swell_t))
	if is_inside_tree():
		set_process(true)


## A big hit briefly pushes the Music and Crowd buses down (depths in dB, 0 or
## less) so the hit reads: a fast fade in, a hold, then back. A second hit while
## one runs restarts the shape at the deeper of the two depths.
func duck_for_hit(music_db: float, crowd_db: float, attack: float, hold: float,
		release: float) -> void:
	music_db = minf(music_db, 0.0)
	crowd_db = minf(crowd_db, 0.0)
	if music_db >= 0.0 and crowd_db >= 0.0:
		return
	_hit_duck_depth = {
		&"Music": minf(music_db, _hit_duck_depth[&"Music"] if _hit_duck_active() else 0.0),
		&"Crowd": minf(crowd_db, _hit_duck_depth[&"Crowd"] if _hit_duck_active() else 0.0),
	}
	_hit_duck_attack = maxf(attack, 0.0)
	_hit_duck_hold = maxf(hold, 0.0)
	_hit_duck_release = maxf(release, 0.0)
	_hit_duck_t = _hit_duck_attack * _hit_duck_now if _hit_duck_attack > 0.0 else 0.0
	_hit_duck_now = _hit_duck_level(_hit_duck_t)
	for bus_name: StringName in _hit_duck_depth:
		_apply_bus(bus_name)
	if is_inside_tree():
		set_process(true)


## The hit duck right now on a bus in dB (0 when none).
func get_hit_duck_db(bus_name: StringName) -> float:
	return _hit_duck_depth.get(bus_name, 0.0) * _hit_duck_now


func _hit_duck_active() -> bool:
	return _hit_duck_t < _hit_duck_attack + _hit_duck_hold + _hit_duck_release \
			and (_hit_duck_depth[&"Music"] < 0.0 or _hit_duck_depth[&"Crowd"] < 0.0)


## The 0..1 weight of the shape at t seconds.
func _hit_duck_level(t: float) -> float:
	if t < _hit_duck_attack:
		return t / _hit_duck_attack
	if t < _hit_duck_attack + _hit_duck_hold:
		return 1.0
	if _hit_duck_release <= 0.0:
		return 0.0
	return clampf(1.0 - (t - _hit_duck_attack - _hit_duck_hold) / _hit_duck_release, 0.0, 1.0)


## The swell on the crowd bed right now in dB (0 when none).
func get_crowd_swell_db() -> float:
	return _swell_db


func _swell_level(t: float) -> float:
	if t < _swell_attack:
		return _swell_peak * t / _swell_attack
	if t < _swell_attack + _swell_hold:
		return _swell_peak
	if _swell_release <= 0.0:
		return 0.0
	return _swell_peak * clampf(1.0 - (t - _swell_attack - _swell_hold) / _swell_release, 0.0, 1.0)


func _set_swell_db(db: float) -> void:
	_swell_db = db
	for cue_id: StringName in _loops:
		_apply_loop_level(cue_id)


## A Crowd-bus loop plays at its catalog level plus the swell.
func _apply_loop_level(cue_id: StringName) -> void:
	var player: AudioStreamPlayer = _loops[cue_id]
	var cue := _catalog.find_cue(cue_id)
	if player != null and cue != null and cue.bus == &"Crowd":
		player.volume_db = cue.volume_db + _swell_db


func _duck_db(bus_name: StringName) -> float:
	var duck: Dictionary = _ducks.get(bus_name, {})
	return duck.get("current", 0.0)


func get_bus_volume_db(bus_name: StringName) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	return AudioServer.get_bus_volume_db(idx) if idx != -1 else SILENT_DB


## Plays a one-shot cue from the catalog. Returns false (and reports) if the
## cue is unknown or has no stream. A new cue over max_voices cuts the oldest.
func play_sfx(cue_id: StringName) -> bool:
	var cue := _catalog.find_cue(cue_id)
	if cue == null or cue.stream == null:
		push_warning("AudioService: no sound for cue %s" % cue_id)
		return false
	var voice := _free_voice()
	_setup_voice(voice, cue, cue.stream)
	voice.play()
	return true


## Starts a looping cue (a bed). Does nothing if it already runs.
func start_loop(cue_id: StringName) -> bool:
	if _loops.has(cue_id):
		return true
	var cue := _catalog.find_cue(cue_id)
	if cue == null or cue.stream == null:
		push_warning("AudioService: no sound for loop %s" % cue_id)
		return false
	var stream := cue.stream
	if stream is AudioStreamWAV:
		var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
		stream = wav
	var player := AudioStreamPlayer.new()
	add_child(player)
	_setup_voice(player, cue, stream)
	_loops[cue_id] = player
	_apply_loop_level(cue_id)
	player.play()
	return true


func stop_loop(cue_id: StringName) -> void:
	var player: AudioStreamPlayer = _loops.get(cue_id)
	_loops.erase(cue_id)
	if player != null:
		player.stop()
		player.queue_free()


func is_loop_running(cue_id: StringName) -> bool:
	return _loops.has(cue_id)


## One-shot cues sounding right now.
func get_active_sfx_count() -> int:
	var count := 0
	for voice in _voices:
		if voice.playing:
			count += 1
	return count


func get_sfx_catalog() -> SfxCatalog:
	return _catalog


func _setup_voice(voice: AudioStreamPlayer, cue: SfxCue, stream: AudioStream) -> void:
	voice.stream = stream
	voice.bus = cue.bus if AudioServer.get_bus_index(cue.bus) != -1 else &"SFX"
	voice.volume_db = cue.volume_db
	voice.pitch_scale = 1.0 + _rng.randf_range(-cue.pitch_jitter, cue.pitch_jitter)


func _free_voice() -> AudioStreamPlayer:
	for voice in _voices:
		if not voice.playing:
			_voices.erase(voice)
			_voices.append(voice)
			return voice
	if _voices.size() < _catalog.max_voices:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
		return voice
	var oldest: AudioStreamPlayer = _voices.pop_front()
	oldest.stop()
	_voices.append(oldest)
	return oldest


func _play_next() -> void:
	# A listener of announcer_line_finished may have queued a line, which
	# already started the next one; don't start another over it.
	if _playing:
		return
	if _queue.is_empty():
		_playing = false
		_set_ducks(false)
		return
	var line: Dictionary = _queue.pop_front()
	_playing = true
	_current_id = line["id"]
	_set_ducks(true)
	_player.stream = line["stream"]
	_player.play()
	_bus().announcer_line_started.emit(_current_id)


func _finish_current() -> void:
	var finished_id := _current_id
	_current_id = &""
	_playing = false
	_bus().announcer_line_finished.emit(finished_id)
	_play_next()


func _on_player_finished() -> void:
	if _playing:
		_finish_current()


## Ducks every ducked bus (true) or opens them all again (false). Each bus
## moves to its own depth from tuning; a depth of 0 means that bus stays open.
func _set_ducks(ducking: bool) -> void:
	var fading := false
	for bus_name: StringName in _ducks:
		var duck: Dictionary = _ducks[bus_name]
		duck["target"] = _duck_depth(bus_name) if ducking else 0.0
		if is_inside_tree() and not is_equal_approx(duck["current"], duck["target"]) \
				and _duck_rate(bus_name) != INF:
			fading = true
		else:
			duck["current"] = duck["target"]
	if fading:
		set_process(true)
	for bus_name: StringName in _ducks:
		_apply_bus(bus_name)


## This bus's duck depth from tuning, in dB (a negative number or 0).
func _duck_depth(bus_name: StringName) -> float:
	return _tuning.duck_db if bus_name == &"Music" else _tuning.crowd_duck_db


## dB per second for this bus's duck, or INF when the fade time is zero.
func _duck_rate(bus_name: StringName) -> float:
	var duck: Dictionary = _ducks[bus_name]
	var seconds := _tuning.duck_fade_in if duck["target"] < duck["current"] else _tuning.duck_fade_out
	if seconds <= 0.0:
		return INF
	return absf(_duck_depth(bus_name)) / seconds


func _apply_bus(bus_name: StringName) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var value: Variant = _settings().get_value(SETTINGS_SECTION, BUS_SETTINGS[bus_name])
	var db := volume_to_db(float(value)) if value != null else 0.0
	if _ducks.has(bus_name) and db > SILENT_DB:
		db = maxf(db + _ducks[bus_name]["current"], SILENT_DB)
	if _hit_duck_depth.has(bus_name) and db > SILENT_DB:
		db = maxf(db + get_hit_duck_db(bus_name), SILENT_DB)
	AudioServer.set_bus_volume_db(idx, db)


func _on_setting_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section != SETTINGS_SECTION:
		return
	for bus_name: StringName in BUS_SETTINGS:
		if BUS_SETTINGS[bus_name] == key:
			_apply_bus(bus_name)


func _load_tuning() -> void:
	if ResourceLoader.exists(tuning_path):
		_tuning = load(tuning_path) as AudioTuning
	if _tuning == null:
		push_error("AudioService: missing or invalid tuning at %s, using built-in values" % tuning_path)
		_tuning = AudioTuning.new()
	if _tuning.duck_db > 0.0 or _tuning.crowd_duck_db > 0.0 or _tuning.max_queued_lines < 1:
		push_error("AudioService: tuning at %s has a positive duck_db or crowd_duck_db or max_queued_lines below 1, clamped" % tuning_path)
		_tuning.duck_db = minf(_tuning.duck_db, 0.0)
		_tuning.crowd_duck_db = minf(_tuning.crowd_duck_db, 0.0)
		_tuning.max_queued_lines = maxi(_tuning.max_queued_lines, 1)


func _load_catalog() -> void:
	if ResourceLoader.exists(catalog_path):
		_catalog = load(catalog_path) as SfxCatalog
	if _catalog == null:
		push_error("AudioService: missing or invalid SFX catalog at %s, no sound effects" % catalog_path)
		_catalog = SfxCatalog.new()
	for problem in _catalog.validate():
		push_error("AudioService: SFX catalog %s: %s" % [catalog_path, problem])


func _bus() -> EventsBus:
	return events if events != null else Events


func _settings() -> Node:
	return settings if settings != null else GameSettings
