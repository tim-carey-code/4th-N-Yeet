class_name PlaylistPlayer
extends Node
## Plays a MusicPlaylist on the Music bus: songs back to back in a shuffled
## order, a crossfade between them, and no song repeats until all have played
## (a new shuffle never starts with the song that just ended). A short
## "Now playing" toast shows each title. The Music slider and the announcer
## duck act on the bus as before.

signal track_started(title: String)

const MUSIC_BUS := &"Music"
const SILENT_DB := -40.0

@export var playlist: MusicPlaylist
## Shuffle source. Tests seed it.
var rng := RandomNumberGenerator.new()

var _players: Array[AudioStreamPlayer] = []
var _active := -1
var _bag: Array[int] = []
var _last := -1
var _current: MusicTrack
var _toast: Label
var _stopping := false
## Seconds the current song has played (our own clock: it stops with the pause).
var _elapsed := 0.0


func _ready() -> void:
	rng.randomize()
	var bus := MUSIC_BUS if AudioServer.get_bus_index(MUSIC_BUS) >= 0 else &"Master"
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Player%d" % i
		p.bus = bus
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)
	_build_toast()
	if playlist != null and not playlist.tracks.is_empty():
		_play(next_index())


## The next song to play: the shuffled bag, refilled when empty so every song
## plays once per round, and never the song that just played.
func next_index() -> int:
	if playlist == null or playlist.tracks.is_empty():
		return -1
	if _bag.is_empty():
		for i in playlist.tracks.size():
			_bag.append(i)
		# Fisher-Yates with our own rng so tests can seed it.
		for i in range(_bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t := _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = t
		if _bag.size() > 1 and _bag[0] == _last:
			_bag.append(_bag.pop_front())
	_last = _bag.pop_front()
	return _last


func current_title() -> String:
	return _current.title if _current != null else ""


## Fades everything out and frees the node.
func fade_out(seconds: float = 1.0) -> void:
	_stopping = true
	var tw := create_tween().set_parallel(true)
	for p in _players:
		if p.playing:
			tw.tween_property(p, "volume_db", SILENT_DB, seconds)
	tw.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	if _stopping or _current == null:
		return
	_elapsed += delta
	if _elapsed >= _current.stream.get_length() - playlist.crossfade_sec:
		_play(next_index())


func _play(index: int) -> void:
	if index < 0:
		return
	var track := playlist.tracks[index]
	if track == null or track.stream == null:
		return
	var old := _players[_active] if _active >= 0 else null
	_active = 1 - _active if _active >= 0 else 0
	var p := _players[_active]
	_current = track
	_elapsed = 0.0
	p.stream = track.stream
	p.volume_db = SILENT_DB
	p.play()
	var fade := maxf(playlist.crossfade_sec, 0.05)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(p, "volume_db", playlist.level_db + track.gain_db, fade)
	if old != null and old.playing:
		tw.tween_property(old, "volume_db", SILENT_DB, fade)
		tw.chain().tween_callback(old.stop)
	track_started.emit(track.title)
	_show_toast(track.title)


func _build_toast() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_toast = Label.new()
	_toast.name = &"NowPlaying"
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_toast.offset_left = 24.0
	_toast.offset_bottom = -24.0
	_toast.offset_top = -56.0
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_toast)


func _show_toast(title: String) -> void:
	if _toast == null or playlist.toast_sec <= 0.0 or title.is_empty():
		return
	_toast.text = tr("HUD_NOW_PLAYING") % title
	var tw := create_tween()
	tw.tween_property(_toast, "modulate:a", 1.0, 0.3)
	tw.tween_interval(playlist.toast_sec)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.6)
