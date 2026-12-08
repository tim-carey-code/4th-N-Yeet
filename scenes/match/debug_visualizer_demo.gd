# Playable demo for issue #197: a CPU-vs-CPU match with the debug overlay on.
# Run it with:
#   godot --path . res://scenes/match/debug_visualizer_demo.tscn
# The overlay switches on OVERLAY_DELAY_S in, once a play is live, so the
# capsules, catch rings and wall ranges sit on moving players. F3 toggles the
# overlay any time (the Match owns the key); R (or Start) restarts the game.
extends Node3D

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
## The overlay comes on once a play is running, not on an empty formation.
const OVERLAY_DELAY_S := 3.0

var _match: Match
var _time := 0.0


func _ready() -> void:
	_spawn_match()


func _physics_process(delta: float) -> void:
	if _match == null or not is_instance_valid(_match):
		return
	_time += delta
	if _time >= OVERLAY_DELAY_S and not _match.debug_visualizer.is_enabled():
		_match.debug_visualizer.set_enabled(true)


func _unhandled_input(event: InputEvent) -> void:
	var restart: bool = (event is InputEventKey and event.pressed and event.physical_keycode == KEY_R) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if restart:
		_spawn_match()


## A fresh CPU-vs-CPU game; the old one is freed with its overlay.
func _spawn_match() -> void:
	for child in get_children():
		var old := child as Match
		if old != null:
			remove_child(old)
			old.free()
	_match = MATCH_SCENE.instantiate() as Match
	_match.name = "Match"
	# CPU vs CPU, so plays run themselves and the radii follow a live carrier.
	_match.human_team = -1
	add_child(_match)
	_time = 0.0
