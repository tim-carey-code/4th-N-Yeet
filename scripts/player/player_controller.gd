# A football player's body: a kinematic CharacterBody3D moved by our own code
# (docs/gdd/04: players are kinematic), with speed, acceleration and turbo from
# a MovementTuning resource (issue #17). Scene: scenes/match/player_capsule.tscn.
#
# A human-controlled player reads the gameplay input actions that
# InputService registers (move_left/right/up/down, turbo). action_prefix is
# for local couch co-op: slot 0 uses the plain names; a later player slot can
# use per-slot actions such as "p2_move_left" (issue #50, still open). An
# AI-controlled player sets move_command and turbo_command instead.
#
# Without input_camera, "up" runs downfield (+Z) and "right" runs toward -X,
# the home team's right sideline (field axes, scenes/match/field.gd). With a
# camera, input is camera-relative.
#
# The turbo bar refills when the match goes back to PLAY_CALL (between plays)
# and slowly while walking. Fatigue is not here yet.
class_name PlayerController
extends CharacterBody3D

## The turbo bar changed (fraction 0.0 to 1.0). For the HUD's turbo meter.
signal turbo_changed(fraction: float)

const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_TUNING := preload("res://data/players/movement_tuning.tres")
## Below this speed in m/s the player keeps its facing instead of turning.
const FACING_MIN_MPS := 0.5

@export var tuning: MovementTuning = DEFAULT_TUNING
## True: read the input actions. False: follow move_command/turbo_command (AI).
@export var human_controlled := true
## Put in front of every action name (couch co-op, see the header).
@export var action_prefix := ""
## When set, input directions turn with this camera's view.
@export var input_camera: Camera3D

## AI or script steering: wanted run direction on the field plane, length 0 to 1.
var move_command := Vector3.ZERO
## AI or script turbo button.
var turbo_command := false
## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null

var movement: PlayerMovement
var _warned_missing_actions := false


func _ready() -> void:
	var errors := tuning.validate() if tuning != null else PackedStringArray(["no tuning"])
	for e in errors:
		push_error("PlayerController: invalid movement tuning: %s" % e)
	movement = PlayerMovement.new(tuning)
	_bus().match_phase_changed.connect(_on_match_phase_changed)


func _exit_tree() -> void:
	if _bus().match_phase_changed.is_connected(_on_match_phase_changed):
		_bus().match_phase_changed.disconnect(_on_match_phase_changed)


func _physics_process(delta: float) -> void:
	physics_step(delta)


## One movement step: read input (or the AI command), update speed and turbo,
## then move the body. Public so tests can step it.
func physics_step(delta: float) -> void:
	var before := movement.turbo
	var dir := read_move_input() if human_controlled else move_command
	var held := read_turbo_input() if human_controlled else turbo_command
	var flat := movement.step(dir, held, delta)
	var fall := velocity.y
	if is_on_floor():
		fall = 0.0
	else:
		fall -= tuning.gravity_mps2 * delta
	velocity = Vector3(flat.x, fall, flat.z)
	move_and_slide()
	movement.sync_velocity(velocity)
	if movement.get_speed() >= FACING_MIN_MPS:
		rotation.y = atan2(movement.velocity.x, movement.velocity.z)
	if movement.turbo != before:
		turbo_changed.emit(movement.turbo)


## The wanted run direction from the move actions, on the field plane.
func read_move_input() -> Vector3:
	var names := _actions()
	for n in names:
		if not InputMap.has_action(n):
			if not _warned_missing_actions:
				_warned_missing_actions = true
				push_warning("PlayerController: input action %s is missing" % n)
			return Vector3.ZERO
	var stick := Input.get_vector(names[0], names[1], names[2], names[3])
	return stick_to_world(stick)


func read_turbo_input() -> bool:
	var action := StringName(action_prefix + "turbo")
	return InputMap.has_action(action) and Input.is_action_pressed(action)


## Turns a stick vector (x right, y down, as Input.get_vector returns) into a
## direction on the field plane.
func stick_to_world(stick: Vector2) -> Vector3:
	if input_camera == null:
		return Vector3(-stick.x, 0.0, -stick.y)
	var forward := -input_camera.global_basis.z
	var right := input_camera.global_basis.x
	forward.y = 0.0
	right.y = 0.0
	if forward.length_squared() < 0.0001 or right.length_squared() < 0.0001:
		return Vector3(-stick.x, 0.0, -stick.y)
	return right.normalized() * stick.x + forward.normalized() * -stick.y


func get_speed() -> float:
	return movement.get_speed()


## Turbo bar, 0.0 to 1.0.
func get_turbo() -> float:
	return movement.turbo


func is_turbo_active() -> bool:
	return movement.is_turbo_active()


func refill_turbo() -> void:
	if movement.turbo != 1.0:
		movement.refill_turbo()
		turbo_changed.emit(movement.turbo)


func _actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for n in ["move_left", "move_right", "move_up", "move_down"]:
		out.append(StringName(action_prefix + n))
	return out


func _bus() -> EventsBus:
	return events if events != null else Events


func _on_match_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if phase == MatchStateMachine.Phase.PLAY_CALL:
		refill_turbo()
