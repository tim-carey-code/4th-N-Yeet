# Playable demo for issue #29: wall run, wall jump and the chain-link bounce on
# the 7v7 field. In this demo arena the left sideline (+X) is concrete and the
# right sideline (-X) is a chain-link fence. Run it with:
#   godot --path . res://scenes/match/wall_moves_demo.tscn
# Move with WASD / left stick, turbo with Shift / RT, Jump with Space / A.
# Sprint at the concrete wall at under 45 degrees and press Jump to wall run;
# press Jump again during the run to wall jump. There is no standing jump yet:
# Jump away from a wall does nothing, and the readout says why (too slow, too
# steep, no wall in reach). The text on screen is a developer readout, not
# player-facing UI.
#
# For recording the PR demo, pass "-- --autopilot": a fixed script steers the
# player as an AI would (move_command, turbo_command, jump_command).
extends Node3D

## Camera offset from the player: off to the side away from the nearest
## sideline, behind and above, so wall runs are seen side-on.
const CAMERA_SIDE_M := 5.0
const CAMERA_BACK_M := 6.0
const CAMERA_UP_M := 3.0
const CAMERA_FOLLOW := 6.0
## Why Jump did nothing, by WallMoves.Check, for the readout.
const REFUSED_TEXT := {
	WallMoves.Check.NOT_ON_GROUND: "no wall run: feet must be on the turf",
	WallMoves.Check.NOT_A_WALL: "no wall in reach (no standing jump yet)",
	WallMoves.Check.CHAINLINK: "chain-link fence: no wall moves, it bounces you",
	WallMoves.Check.CORNER: "too close to a corner for a wall run",
	WallMoves.Check.TOO_SLOW: "too slow: sprint longer before the wall",
	WallMoves.Check.TOO_STEEP: "too straight at the wall: come in under 45 degrees",
	WallMoves.Check.MOVING_AWAY: "running away from the wall",
}
const HELP_TEXT := "WASD / left stick: move   Shift / RT: turbo\n" \
		+ "Space / A: sprint at the LEFT concrete wall at a shallow angle, press near it to wall run;\n" \
		+ "press again during the run to wall jump. The right wall is a chain-link fence."

## Autopilot presses Jump this close (meters from body to wall) to the wall.
const AUTOPILOT_JUMP_GAP_M := 0.3

@onready var _player: PlayerController = $PlayerCapsule
@onready var _field: Field = $Field
@onready var _camera: Camera3D = $Camera
@onready var _readout: Label = $Hud/Readout
@onready var _turbo_bar: ProgressBar = $Hud/TurboBar
@onready var _help: Label = $Hud/Help

var _autopilot := false
var _phase := 0
var _phase_time := 0.0
var _last_event := ""
var _event_time := 0.0


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	if _autopilot:
		_player.human_controlled = false
	_player.turbo_changed.connect(func(f: float) -> void: _turbo_bar.value = f)
	_player.wall_run_started.connect(func(_n: Vector3) -> void: _event("WALL RUN"))
	_player.wall_jumped.connect(func() -> void: _event("WALL JUMP"))
	_player.wall_run_refused.connect(func(r: int) -> void: _event("Jump: " + str(REFUSED_TEXT.get(r, "no wall run"))))
	_player.wall_run_ended.connect(func() -> void: _event("wall run over"))
	_player.fence_bounced.connect(func(s: float) -> void: _event("FENCE BOUNCE  %.1f m/s" % s))
	_turbo_bar.value = _player.get_turbo()
	_help.text = HELP_TEXT
	_camera.global_position = _camera_target()
	_camera.look_at(_player.global_position + Vector3.UP)


func _physics_process(delta: float) -> void:
	if _autopilot:
		_run_autopilot(delta)
	_event_time += delta
	var state := "on the turf"
	if _player.is_wall_running():
		state = "wall running"
	elif _player.is_airborne():
		state = "in the air"
	_readout.text = "%s   %.1f m/s   height %.2f m\n%s" % [state, _player.get_speed(),
			_player.global_position.y, _last_event if _event_time < 1.5 else ""]
	_camera.global_position = _camera.global_position.lerp(_camera_target(), minf(1.0, CAMERA_FOLLOW * delta))
	_camera.look_at(_player.global_position + Vector3.UP)


func _event(text: String) -> void:
	_last_event = text
	_event_time = 0.0


func _camera_target() -> Vector3:
	var side := -signf(_player.global_position.x) if absf(_player.global_position.x) > 1.0 else -1.0
	return _player.global_position + Vector3(side * CAMERA_SIDE_M, CAMERA_UP_M, -CAMERA_BACK_M)


## Gap between the player's body and the wall at the sideline on side_sign
## (+1 = left / +X, -1 = right / -X).
func _gap_to_side(side_sign: float) -> float:
	var half := _field.arena.total_width_m() / 2.0
	return half - side_sign * _player.global_position.x - 0.35


func _toward(side_sign: float, angle_deg: float, downfield: float = 1.0) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(side_sign * sin(a), 0.0, downfield * cos(a))


func _next_phase() -> void:
	_phase += 1
	_phase_time = 0.0


func _run_autopilot(delta: float) -> void:
	_phase_time += delta
	var p := _player
	match _phase:
		0:  # Sprint at the concrete wall at 20 degrees, Jump near it: wall run.
			p.move_command = _toward(1.0, 20.0)
			p.turbo_command = true
			if _gap_to_side(1.0) < AUTOPILOT_JUMP_GAP_M:
				p.jump_command = true
				_next_phase()
		1:  # Let go of Jump, then press it again mid-run: wall jump.
			p.jump_command = _phase_time > 0.25
			if p.is_airborne():
				_next_phase()
		2:  # Land, then head back to the wall for a full wall run.
			p.jump_command = false
			p.move_command = _toward(1.0, 25.0)
			if not p.is_airborne() and _gap_to_side(1.0) < AUTOPILOT_JUMP_GAP_M:
				p.jump_command = true
				_next_phase()
		3:  # Full run to the end; then cut across toward the fence.
			if _phase_time > 0.2:
				p.jump_command = false
			if not p.is_wall_running() and not p.is_airborne() and _phase_time > 0.3:
				p.move_command = _toward(-1.0, 90.0)
				_next_phase()
		4:  # Hit the chain-link fence: bounce.
			p.move_command = _toward(-1.0, 90.0)
			if _gap_to_side(-1.0) < AUTOPILOT_JUMP_GAP_M:
				p.jump_command = true  # Jump at a fence does nothing; it bounces.
				_next_phase()
		5:
			if _phase_time > 0.4:
				p.jump_command = false
				p.move_command = _toward(1.0, 30.0)
			if _phase_time > 1.5:
				p.move_command = Vector3.ZERO
				p.turbo_command = false
