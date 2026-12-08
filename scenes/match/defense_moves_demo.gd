# Demo for issue #120: the defender's strip and swat on the 7v7 field.
# Run it with:
#   godot --path . res://scenes/match/defense_moves_demo.tscn
# Act 1: the blue defender chases the carrier and strips the ball (RB / U on a
# pad or keyboard; the demo's autopilot presses it as an AI would). Act 2: a
# pass comes down near the defender and he swats it (Y / L). Pass "-- --autopilot"
# for the fixed script used for the PR recording. The strip chance is raised
# to 100% so the recording shows the effect; the real numbers are in
# data/rules/tackle_tuning.tres. The on-screen text is a developer readout.
extends Node3D

const CAMERA_OFFSET := Vector3(6.0, 4.0, -7.0)
const SWAT_AFTER_S := 4.0

@onready var _carrier: PlayerController = $Carrier
@onready var _defender: PlayerController = $Defender
@onready var _ball: Ball = $Ball
@onready var _camera: Camera3D = $Camera
@onready var _readout: Label = $Hud/Readout

var _tackle: Tackle
var _human_tackle := HumanTackle.new()
var _defense_ai: DefenseAITuning = load("res://data/difficulty/defense_ai_default.tres")
var _time := 0.0
var _text := "chasing the carrier"
var _passed := false
var _swat_done := false
var _focus: Node3D


func _ready() -> void:
	var catcher := BallCatcher.new()
	catcher.team = 0
	_carrier.add_child(catcher)
	var d_catcher := BallCatcher.new()
	d_catcher.team = 1
	_defender.add_child(d_catcher)
	_carrier.human_controlled = false
	_defender.human_controlled = false
	_carrier.carrier_moves_need_ball = true
	_defender.carrier_moves_need_ball = true
	_carrier.ball = _ball
	_defender.ball = _ball
	_ball.team = 0
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.interception_base = 1.0
	_ball.tuning.uncontested_interception_bonus = 1.0
	_tackle = Tackle.new()
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.strip_base_chance = 1.0
	_tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, v: Vector3) -> void:
		_ball.fumble(v)
		_text = "STRIP: the ball is loose")
	add_child(_tackle)
	Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_ball.give_to(_carrier)
	_carrier.move_command = Vector3(0, 0, 1)
	_ball.intercepted.connect(func(_c: BallCatcher) -> void: _text = "SWAT: picked off (the resolver decided)")
	_ball.incomplete.connect(func() -> void: _text = "SWAT: knocked away, incomplete")
	_ball.caught.connect(func(_c: BallCatcher) -> void: _text = "pass caught, no swat")
	_focus = _carrier


func _physics_process(delta: float) -> void:
	_time += delta
	_human_tackle.advance(delta)
	if _time < SWAT_AFTER_S:
		_act_one()
	else:
		_act_two()
	_readout.text = _text
	var at := _focus.global_position
	_camera.global_position = _camera.global_position.lerp(at + CAMERA_OFFSET, 0.15)
	_camera.look_at(at + Vector3(0.0, 1.0, 1.0))


func _act_one() -> void:
	if _ball.state == Ball.State.HELD:
		var to := _carrier.global_position + Vector3(0, 0, 0.6) - _defender.global_position
		to.y = 0.0
		_defender.move_command = to.normalized()
		_defender.turbo_command = true
		_human_tackle.strip(_defender, _carrier, _tackle, _defense_ai)
	else:
		_defender.move_command = Vector3.ZERO
		_carrier.move_command = Vector3.ZERO
		_defender.turbo_command = false


func _act_two() -> void:
	if not _passed:
		_passed = true
		_ball._set_loose(false)
		_carrier.global_position = Vector3(-6, 0.1, -3)
		_defender.global_position = Vector3(0, 0.1, 6)
		_defender.velocity = Vector3.ZERO
		_defender.move_command = Vector3.ZERO
		_focus = _defender
		var from := Vector3(-6, 1.8, -3)
		var to := Vector3(1.5, 2.3, 6)
		_ball.team = 0
		_ball._start_flight(from, (to - from) / 0.9, 0.0, 0.9)
		_ball.state = Ball.State.IN_FLIGHT
		_text = "pass in the air"
	if not _swat_done and _ball.state == Ball.State.IN_FLIGHT and _ball.flight_time_left() < 0.55:
		_swat_done = true
		_defender.swat_command = true
	elif _swat_done:
		_defender.swat_command = false
