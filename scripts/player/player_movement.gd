# Speed, acceleration and turbo bar for one player (issue #17), with no scene
# nodes, so the controller, AI and headless sims all share the same math and
# tests can step it frame by frame. Values come from a MovementTuning resource
# (docs/gdd/04, 05). Works on the field plane only: y is left to the body.
class_name PlayerMovement
extends RefCounted

var tuning: MovementTuning
## Horizontal velocity in m/s (y is always 0).
var velocity := Vector3.ZERO
## Turbo bar, 0.0 (empty) to 1.0 (full).
var turbo := 1.0
## Multiplies top speed (and turbo speed): 1.0 normally, 1.1 during a Yeet
## Meter cash-in (issue #164).
var speed_scale := 1.0
## Caps speed while a block holds this player up (issue #231): 1.0 normally;
## Blocking sets it below 1 for a held defender and his blocker. Unlike
## speed_scale it bites at once, so a defender stops on contact.
var hold_scale := 1.0

var _turbo_active := false


func _init(p_tuning: MovementTuning = null) -> void:
	tuning = p_tuning


## Advances one step. direction is the wanted run direction on the field plane
## (length 0 to 1; a half-tilted stick runs at half speed). turbo_held is the
## turbo button. Returns the new horizontal velocity.
func step(direction: Vector3, turbo_held: bool, delta: float) -> Vector3:
	direction.y = 0.0
	direction = direction.limit_length(1.0)
	var amount := direction.length()
	_turbo_active = turbo_held and turbo > 0.0 and amount > 0.0
	var target_speed := tuning.top_speed_mps * speed_scale * amount
	if _turbo_active:
		target_speed *= tuning.turbo_multiplier
	var accel := tuning.acceleration() * delta
	var decel := tuning.deceleration() * delta
	if amount <= 0.0:
		velocity = velocity.move_toward(Vector3.ZERO, decel)
	else:
		# Speed along the wanted direction rises at the acceleration rate (or
		# brakes at the stop rate when running the other way); sideways speed
		# bleeds off at the stop rate so cuts feel sharp.
		var dir := direction / amount
		var along := velocity.dot(dir)
		var sideways := (velocity - dir * along).move_toward(Vector3.ZERO, decel)
		if along < target_speed:
			along = minf(along + (decel if along < 0.0 else accel), target_speed)
		else:
			along = maxf(along - decel, target_speed)
		velocity = dir * along + sideways
	if hold_scale < 1.0:
		var cap := tuning.top_speed_mps * speed_scale * hold_scale
		if _turbo_active:
			cap *= tuning.turbo_multiplier
		velocity = velocity.limit_length(cap)
	_update_turbo(delta)
	return velocity


## Speed on the field plane, in m/s.
func get_speed() -> float:
	return velocity.length()


## True when the last step ran with turbo (held, bar not empty, moving).
func is_turbo_active() -> bool:
	return _turbo_active


## Fills the turbo bar (between plays, docs/gdd/05).
func refill_turbo() -> void:
	turbo = 1.0


## Takes on a velocity the body really moved at (after walls stop it), so the
## next step accelerates from there.
func sync_velocity(actual: Vector3) -> void:
	velocity = Vector3(actual.x, 0.0, actual.z)


func _update_turbo(delta: float) -> void:
	if _turbo_active:
		turbo = maxf(turbo - tuning.turbo_drain_per_s * delta, 0.0)
	elif get_speed() <= tuning.top_speed_mps * tuning.walk_speed_share:
		turbo = minf(turbo + tuning.turbo_walk_refill_per_s * delta, 1.0)
