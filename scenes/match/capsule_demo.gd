# Playable demo for issue #17: the 7v7 field, one human-controlled capsule and
# a follow camera. Run it with: godot --path . res://scenes/match/capsule_demo.tscn
# Move with WASD / left stick, turbo with Shift / RT. The bar at the top is
# the turbo meter. Press R (or Start) to refill turbo as if a new play began.
#
# For recording the PR demo, pass "-- --autopilot": a fixed script presses the
# same input actions a player would.
extends Node3D

## Camera offset from the player: behind (-Z) and above, looking downfield.
const CAMERA_OFFSET := Vector3(0.0, 9.0, -11.0)
## Autopilot script: [seconds from start, action, pressed].
const AUTOPILOT := [
	[0.5, &"move_up", true],
	[2.5, &"turbo", true],
	[5.0, &"turbo", false],
	[5.0, &"move_up", false],
	[5.0, &"move_right", true],
	[6.2, &"move_right", false],
	[6.2, &"move_left", true],
	[7.4, &"move_left", false],
	[7.4, &"move_down", true],
	[7.4, &"turbo", true],
	[9.4, &"turbo", false],
	[9.4, &"move_down", false],
]

@onready var _player: PlayerController = $PlayerCapsule
@onready var _camera: Camera3D = $Camera
@onready var _turbo_bar: ProgressBar = $Hud/TurboBar

var _autopilot := false
var _time := 0.0
var _next := 0


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	_player.turbo_changed.connect(_on_turbo_changed)
	_on_turbo_changed(_player.get_turbo())
	_follow()


func _physics_process(delta: float) -> void:
	if _autopilot:
		_time += delta
		while _next < AUTOPILOT.size() and AUTOPILOT[_next][0] <= _time:
			var step: Array = AUTOPILOT[_next]
			if step[2]:
				Input.action_press(step[1])
			else:
				Input.action_release(step[1])
			_next += 1
	_follow()


func _unhandled_input(event: InputEvent) -> void:
	var restart: bool = (event is InputEventKey and event.pressed and event.physical_keycode == KEY_R) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if restart:
		_player.refill_turbo()


func _follow() -> void:
	_camera.global_position = _player.global_position + CAMERA_OFFSET
	_camera.look_at(_player.global_position + Vector3(0.0, 1.0, 4.0))


func _on_turbo_changed(fraction: float) -> void:
	_turbo_bar.value = fraction
