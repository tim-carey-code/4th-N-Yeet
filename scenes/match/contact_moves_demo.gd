# Playable demo for issue #119: the ball carrier's stiff arm, hurdle and truck
# on the 7v7 field, with three stand-in defenders: a wrapper beside you (stiff
# arm him), a diver (jump over him) and a light tackler (turbo + stiff arm).
# Run it with:
#   godot --path . res://scenes/match/contact_moves_demo.tscn
# Move with WASD / left stick. Stiff arm with F / Y, truck with Shift + F
# (turbo + stiff arm), jump (hurdle) with Space / A. Each defender swings when
# you get close; the readout says what the move did to it. The text on screen is a
# developer readout, not player-facing UI. There is no ball in this demo: the
# body counts as the carrier (carrier_moves_need_ball is off) and a dive
# ends the demo play when it lands.
#
# For recording the PR demo, pass "-- --autopilot": a fixed script presses the
# move commands as an AI would. The demo raises every evade chance to 100% so
# the recording shows the effect on the first try; real values are in
# data/players/carrier_move_tuning.tres.
#
# Add "--style" to the autopilot for the style versions (#391); by hand, hold
# Ctrl / LT with the move. The defenders are real bodies, so a style stiff arm
# tosses the first one.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const CAMERA_OFFSET := Vector3(5.0, 4.0, -8.0)
## Defenders: a wrap attempt starts when the carrier is this close, in meters.
const SWING_RANGE_M := 1.3
const DEFENDER_SPOTS := [Vector3(1.1, 0, -4), Vector3(0, 0, 8), Vector3(0, 0, 20)]
## What each defender swings and how heavy he is, in kilograms.
const SWINGS := [[Tackle.Attempt.WRAP, 110.0], [Tackle.Attempt.DIVE, 100.0], [Tackle.Attempt.WRAP, 70.0]]
## The autopilot starts the right move when a defender is this close, in meters.
const TRIGGER_RANGE_M := 3.4

const AUTOPILOT_MOVES := ["stiff_arm", "jump", "truck"]
const OUTCOME_TEXT := {
	Tackle.Outcome.BROKEN_TACKLE: "WHIFF (you got away)",
	Tackle.Outcome.STUMBLE: "stumbled",
	Tackle.Outcome.WRAP: "WRAPPED",
	Tackle.Outcome.BIG_HIT: "BIG HIT",
	Tackle.Outcome.NONE: "no tackle",
}

@onready var _player: PlayerController = $PlayerCapsule
@onready var _camera: Camera3D = $Camera
@onready var _readout: Label = $Hud/Readout

var _tackle: Tackle
var _defenders: Array[Node3D] = []
var _swung: Array[bool] = [false, false, false]
var _autopilot := false
var _time := 0.0
var _acted: Array[bool] = [false, false, false]
var _last := ""
var _last_time := 0.0


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	_player.carrier_moves_need_ball = false
	_player.style_command = OS.get_cmdline_user_args().has("--style")
	if _autopilot:
		_player.human_controlled = false
		_player.move_command = Vector3(0, 0, 1)
		var t := _player.carrier_tuning.duplicate() as CarrierMoveTuning
		t.stiff_arm_evade_chance_wrap = 1.0
		t.hurdle_evade_chance_dive = 1.0
		t.truck_evade_chance = 1.0
		_player.carrier_tuning = t
		_player.carrier_moves.tuning = t
	_tackle = Tackle.new()
	_tackle.rng.seed = 3
	add_child(_tackle)
	_player.tackle = _tackle
	# The Tackle only works in a live play.
	Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	for spot: Vector3 in DEFENDER_SPOTS:
		_defenders.append(_make_defender(spot))
	_player.stiff_armed.connect(func() -> void: _say("STIFF ARM"))
	_player.trucked.connect(func() -> void: _say("TRUCK"))
	_player.hurdled.connect(func() -> void: _say("HURDLE"))
	_player.carrier_move_refused.connect(func(r: int) -> void: _say("refused (cooldown or too slow): %d" % r))
	_tackle.tackle_resolved.connect(_on_tackle)
	_follow()


func _physics_process(delta: float) -> void:
	_time += delta
	if _autopilot:
		_run_autopilot()
	for i in _defenders.size():
		var d := _defenders[i]
		var gap := _gap(d)
		if not _swung[i] and gap <= SWING_RANGE_M:
			_swung[i] = true
			_swing(d)
	var move: String = CarrierMoves.State.keys()[_player.carrier_moves.state]
	_readout.text = "%s   %.1f m/s   arm cd %.1f\n%s" % [move, _player.get_speed(),
			_player.carrier_moves.arm_cooldown_left(),
			_last if _time - _last_time < 2.0 else ""]
	_follow()


func _run_autopilot() -> void:
	_player.stiff_arm_command = false
	_player.jump_command = false
	_player.turbo_command = false
	for i in _defenders.size():
		var gap := _gap(_defenders[i])
		if not _acted[i] and gap <= TRIGGER_RANGE_M:
			_acted[i] = true
			match AUTOPILOT_MOVES[i]:
				"stiff_arm": _player.stiff_arm_command = true
				"jump": _player.jump_command = true
				"truck":
					_player.turbo_command = true
					_player.stiff_arm_command = true
	# Turbo stays held while the truck is on, so it is not dropped mid-move.
	if _player.carrier_moves.state == CarrierMoves.State.TRUCK:
		_player.turbo_command = true


func _gap(d: Node3D) -> float:
	return Vector2(_player.global_position.x - d.global_position.x,
			_player.global_position.z - d.global_position.z).length()


func _swing(defender: Node3D) -> void:
	var swing: Array = SWINGS[_defenders.find(defender)]
	var carrier := TackleParticipant.create(100.0, _player.get_speed())
	var tackler := TackleParticipant.create(swing[1], 6.0, 50.0, 50.0, 70.0, 70.0)
	_tackle.attempt_tackle(_player, carrier, defender, tackler, swing[0])


func _on_tackle(_carrier: Node3D, _tackler: Node3D, outcome: int) -> void:
	_say("defender swings: " + str(OUTCOME_TEXT.get(outcome, "?")))


func _say(text: String) -> void:
	_last = text
	_last_time = _time


func _make_defender(spot: Vector3) -> Node3D:
	var d := PLAYER_SCENE.instantiate() as PlayerController
	d.human_controlled = false
	d.tackle = _tackle
	add_child(d)
	# Let the carrier run through them, as the plain stand-ins did.
	d.add_collision_exception_with(_player)
	d.global_position = spot + Vector3(0, 0.1, 0)
	return d


func _follow() -> void:
	_camera.global_position = _camera.global_position.lerp(_player.global_position + CAMERA_OFFSET, 0.15)
	_camera.look_at(_player.global_position + Vector3(0.0, 1.0, 2.0))
