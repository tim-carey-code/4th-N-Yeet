# Demo for issue #32: the wall catch on the 7v7 field. In this demo arena the
# left sideline (+X) is concrete and the right sideline (-X) is a chain-link
# fence. Run it with:
#   godot --path . res://scenes/match/wall_catch_demo.tscn
# The demo throws a deliberately overthrown pass each play (the game has no
# throw errors yet): about 3.3 m high where it reaches the receiver, over the
# 2.6 m standing reach but inside the 3.8 m wall catch reach.
#   Play 1: fade up the concrete wall. The AI receiver wall runs, springs off and catches.
#   Play 2: fade up the chain-link fence. No wall catch: the ball sails over.
#   Play 3: corner route to the end zone's back wall: wall catch there too.
# Without "-- --autopilot" you steer the receiver (WASD / left stick, turbo
# Shift / RT) and press Jump (Space / A) while running along the wall for the wall
# catch (a wall run, then the spring toward the pass); with it, the
# receiver runs the routes and decides by itself. The text on screen is a
# developer readout, not player-facing UI.
extends Node3D

const CAMERA_SIDE_M := 4.5
const CAMERA_BACK_M := 6.0
const CAMERA_UP_M := 2.0
const CAMERA_FOLLOW := 5.0
## Where the overthrow reaches the receiver, above the turf. Over standing
## reach, inside the wall catch reach.
const OVERTHROW_HEIGHT_M := 3.3
## Seconds into each play when the QB throws.
const THROW_AT_S := 0.9
const PLAY_LENGTH_S := 4.0
const OFFENSE := 0
## Per play: receiver start (x from the field center, z), route direction
## before and after the break, seconds to the break, and the QB spot.
const PLAYS := [
	{"start": Vector3(16, 0, -10), "route": Vector3(0.4, 0, 1), "after": Vector3(0.1, 0, 1),
		"break_s": 0.6, "qb": Vector3(4, 0, -18), "name": "Play 1: fade up the CONCRETE wall"},
	{"start": Vector3(-16, 0, -10), "route": Vector3(-0.4, 0, 1), "after": Vector3(-0.1, 0, 1),
		"break_s": 0.6, "qb": Vector3(-4, 0, -18), "name": "Play 2: fade up the CHAIN-LINK fence"},
	{"start": Vector3(3, 0, 34), "route": Vector3(0.1, 0, 1), "after": Vector3(0, 0, 1),
		"break_s": 0.6, "qb": Vector3(0, 0, 18), "name": "Play 3: to the END ZONE back wall"},
]

@onready var _player: PlayerController = $Receiver
@onready var _catcher: BallCatcher = $Receiver/Catcher
@onready var _qb: Node3D = $Qb
@onready var _ball: Ball = $Ball
@onready var _camera: Camera3D = $Camera
@onready var _readout: Label = $Hud/Readout
@onready var _help: Label = $Hud/Help

var _autopilot := false
var _play := -1
var _time := 0.0
var _thrown := false
var _last_event := ""


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	_player.human_controlled = not _autopilot
	_player.incoming_ball = _ball
	_player.wall_catch_started.connect(func(_n: Vector3) -> void: _last_event = "WALL RUN, SPRING")
	_ball.wall_caught.connect(func(_c: BallCatcher) -> void: _last_event = "WALL CATCH!")
	_ball.caught.connect(func(_c: BallCatcher) -> void:
		if _last_event != "WALL CATCH!":
			_last_event = "caught")
	_ball.incomplete.connect(func() -> void: _last_event = "incomplete: over his head, no wall catch")
	_help.text = "Overthrown passes on purpose. Readout shows hand reach: 2.6 m standing, " \
			+ "+%.1f m in a wall catch leap." % _player.wall_tuning.wall_catch_reach_bonus_m
	_next_play()


func _physics_process(delta: float) -> void:
	_time += delta
	var play: Dictionary = PLAYS[_play]
	if _autopilot:
		var dir: Vector3 = play["route"] if _time < play["break_s"] else play["after"]
		_player.move_command = dir.normalized()
		_player.turbo_command = true
	if not _thrown and _time >= THROW_AT_S:
		_throw()
	if _time >= PLAY_LENGTH_S:
		_next_play()
	var state := "leaping" if _player.is_wall_catching() else "running"
	_readout.text = "%s\n%s   hands reach %.1f m\n%s" % [play["name"], state,
			_catcher.hands_top_y(), _last_event]
	_camera.global_position = _camera.global_position.lerp(_camera_target(), minf(1.0, CAMERA_FOLLOW * delta))
	_camera.look_at(_player.global_position + Vector3.UP * 1.5)


func _next_play() -> void:
	_play = (_play + 1) % PLAYS.size()
	var play: Dictionary = PLAYS[_play]
	_time = 0.0
	_thrown = false
	_last_event = ""
	Events.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_player.global_position = play["start"]
	_player.velocity = Vector3.ZERO
	_player.movement.velocity = Vector3.ZERO
	if _player.is_wall_catching() or _player.is_airborne():
		_player.wall_moves.land()
		_catcher.end_leap()
	_qb.global_position = play["qb"]
	_ball.team = OFFENSE
	_ball.line_of_scrimmage_z = play["qb"].z + 5.0
	_ball.give_to(_qb)
	Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_camera.global_position = _camera_target()


## A lob that reaches the receiver's predicted spot at OVERTHROW_HEIGHT_M (led
## at top speed along the route, kept inside the walls).
func _throw() -> void:
	_thrown = true
	var play: Dictionary = PLAYS[_play]
	var run: Vector3 = (play["after"] as Vector3).normalized() * _player.tuning.top_speed_mps \
			* _player.tuning.turbo_multiplier
	var half_w := ($Field as Field).arena.total_width_m() / 2.0 - 0.6
	var half_l := ($Field as Field).arena.total_length_m() / 2.0 - 0.6
	var from := _qb.global_position + Vector3.UP * _ball.tuning.release_height_m
	var g := _ball.pass_tuning.ball_gravity()
	var s: PassSolution = null
	var lead := 1.0
	for i in 4:
		var aim := _player.global_position + run * lead
		aim.x = clampf(aim.x, -half_w, half_w)
		aim.z = clampf(aim.z, -half_l, half_l)
		aim.y = OVERTHROW_HEIGHT_M
		s = PassSolver.solve_lob(from, aim, _ball.pass_tuning.lob_speed, g, _ball.pass_tuning.lob_min_apex_m)
		if s.valid:
			lead = s.flight_time
	if s == null or not s.valid:
		push_warning("WallCatchDemo: no lob for %s" % play["name"])
		return
	_ball.launch_solved_pass(from, s.velocity, g, s.flight_time)


func _camera_target() -> Vector3:
	var p := _player.global_position
	var side := -signf(p.x) if absf(p.x) > 1.0 else -1.0
	return p + Vector3(side * CAMERA_SIDE_M, CAMERA_UP_M, -CAMERA_BACK_M)
