# Playable demo for issue #493: a CPU-vs-CPU match with the telemetry panel
# (F3) and the world-space visualizer (F4) both on. Run it with:
#   godot --path . res://scenes/match/debug_telemetry_demo.tscn
# The overlays switch on OVERLAY_DELAY_S in, once a play is live. The panel
# samples whoever holds the ball (a route runner while it flies), so the
# numbers follow the most interesting body, human or CPU. F3 and F4 toggle the
# overlays any time (the Match owns the keys); R (or Start) restarts the game.
#
# Documentation helper: run with DEMOSHOT_PATH=<file> (and optional
# DEMOSHOT_FRAME=<n>, default 420) to save one screenshot at that frame and
# quit — how the demos/ PNGs for this issue were captured.
extends Node3D

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
## The overlays come on once a play is running, not on an empty formation.
const OVERLAY_DELAY_S := 3.0
## The frame the documentation screenshot is taken at (about 7 s in, mid-play).
const DEMOSHOT_FRAME_DEFAULT := 420

var _match: Match
var _time := 0.0
var _shot_path := ""
var _shot_frame := DEMOSHOT_FRAME_DEFAULT
var _frames := 0


func _ready() -> void:
	_shot_path = OS.get_environment("DEMOSHOT_PATH")
	var frame_env := OS.get_environment("DEMOSHOT_FRAME")
	if frame_env.is_valid_int():
		_shot_frame = frame_env.to_int()
	_spawn_match()


func _physics_process(delta: float) -> void:
	if _match == null or not is_instance_valid(_match):
		return
	_time += delta
	_frames += 1
	if _time >= OVERLAY_DELAY_S and not _match.debug_telemetry.is_enabled():
		# Rebind the panel to the demo's own sampler: the match's default is
		# the human body, and a CPU-vs-CPU game has none.
		_match.debug_telemetry.bind(_sample_body, _match.ball, _match.tackle,
				_match.yeet_meter.meter)
		_match.debug_telemetry.set_enabled(true)
		_match.debug_visualizer.set_enabled(true)
	if not _shot_path.is_empty() and _frames >= _shot_frame:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot_path)
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	var restart: bool = (event is InputEventKey and event.pressed and event.physical_keycode == KEY_R) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if restart:
		_spawn_match()


## A fresh CPU-vs-CPU game; the old one is freed with its overlays.
func _spawn_match() -> void:
	for child in get_children():
		var old := child as Match
		if old != null:
			remove_child(old)
			old.free()
	_match = MATCH_SCENE.instantiate() as Match
	_match.name = "Match"
	# CPU vs CPU, so plays run themselves and the telemetry follows the action.
	_match.human_team = -1
	add_child(_match)
	_time = 0.0
	_frames = 0


## The body the panel samples in this demo: the ball carrier while someone
## holds the ball, else the fastest-moving home body (a route runner). A small
## scan of the roster, demo only — the match itself never calls this.
func _sample_body() -> PlayerController:
	if _match.ball.holder != null and is_instance_valid(_match.ball.holder):
		return _match.ball.holder as PlayerController
	var best: PlayerController = null
	var best_speed := 0.0
	for body: PlayerController in _match.rosters[0]:
		if body == null or not is_instance_valid(body) or body.movement == null:
			continue
		var speed := body.movement.get_speed()
		if speed > best_speed:
			best_speed = speed
			best = body
	return best
