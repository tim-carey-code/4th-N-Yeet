class_name MusicLoop
extends Node
## A looping song on the Music bus: the main menu's song and the in-match loop
## (Tim's Suno tracks, assets/audio/music/).
##
## The song files are imported with loop on. Fades in so it does not pop on the first frame. The Music slider in Settings
## and the announcer duck already act on that bus (AudioService). The song stops
## when the node leaves the tree, so starting a match (which frees the menu)
## ends the menu song.

const MUSIC_BUS := &"Music"

## The song. Set before adding the node to the tree.
@export var stream: AudioStream
## Resting level in dB. Guess for the in-match loop (set by the match).
@export var level_db := 0.0
## Fade-in length in seconds. Guess; 0 starts at full level.
@export var fade_in_sec := 1.5

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = &"Player"
	_player.stream = stream
	_player.bus = MUSIC_BUS if AudioServer.get_bus_index(MUSIC_BUS) >= 0 else &"Master"
	add_child(_player)
	_player.volume_db = -40.0 if fade_in_sec > 0.0 else level_db
	_player.play()
	if fade_in_sec > 0.0:
		create_tween().tween_property(_player, "volume_db", level_db, fade_in_sec)


func is_playing() -> bool:
	return _player != null and _player.playing


## Fades the song out and frees the node.
func fade_out(seconds: float = 1.0) -> void:
	if _player == null:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(_player, "volume_db", -40.0, seconds)
	tw.tween_callback(queue_free)
