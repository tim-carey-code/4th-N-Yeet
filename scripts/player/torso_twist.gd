# Torso twist layer (issue #714): turns a player's upper body toward a target while
# his legs keep running their own way. A QB sliding across the pocket keeps his
# chest and eyes upfield; a receiver can look back for the ball over his shoulder.
#
# Procedural, not a clip: it turns the spine chain (TorsoTwistTuning.bones, each by
# its share) about the body's vertical axis, on top of whatever the clips and the
# other code poses wrote. Looks only: facing, movement and the ball's flight never
# read it.
#
# PlayerVisual owns one (`PlayerVisual.torso_twist`), steps it each physics frame
# and calls pose_bones() from the AnimationTree's mixer_applied, before the other
# code poses, like CarrierMotion and CatchReach. Not a SkeletonModifier3D on
# purpose: Godot reverts a modifier's pose after each skeleton update, and the
# carried ball reads the hand bone in _process, so it would float where the
# untwisted hand was.
#
# Callers (the QB pocket facing in #705 is the first) say what they want:
#   visual.torso_twist.look_toward(upfield_dir)   # or set_target_yaw(rad)
#   visual.torso_twist.set_weight(1.0)            # blends in
#   visual.torso_twist.release()                  # blends out
# Nothing moves until a caller sets a weight. Yaw is in the body's own axes, so a
# left-handed player (whose clips are mirrored, #632) twists the same way.
class_name TorsoTwist
extends RefCounted

var tuning: TorsoTwistTuning

## The yaw on screen (radians, + is toward the body's left), before the weight.
var yaw := 0.0
## 0 to 1 blend of the twist over the pose below it.
var weight := 0.0

var _target_yaw := 0.0
var _target_weight := 0.0
## World direction to keep the chest toward; zero when a yaw was set instead.
var _look_dir := Vector3.ZERO


func _init(t: TorsoTwistTuning) -> void:
	tuning = t


## Twist toward `yaw_rad` in the body's axes (+ turns toward the body's left, -
## toward his right). Held within TorsoTwistTuning.max_yaw_deg.
func set_target_yaw(yaw_rad: float) -> void:
	_look_dir = Vector3.ZERO
	_target_yaw = clamp_yaw(yaw_rad, tuning)


## Keep the chest toward a world direction (only its flat part counts), however
## the body turns. Re-read every step against the body's facing.
func look_toward(world_dir: Vector3) -> void:
	var flat := Vector3(world_dir.x, 0.0, world_dir.z)
	if flat.length_squared() < 0.000001:
		return
	_look_dir = flat.normalized()


## The weight to blend toward, 0 (off) to 1 (the full twist).
func set_weight(w: float) -> void:
	_target_weight = clampf(w, 0.0, 1.0)


## Blends the twist out; the yaw is kept so it fades from where it was.
func release() -> void:
	_target_weight = 0.0


func target_yaw() -> float:
	return _target_yaw


func target_weight() -> float:
	return _target_weight


## The yaw the top of the chain turns by now: the eased yaw times the weight.
func applied_yaw() -> float:
	return yaw * weight


## True while the twist changes the pose.
func is_active() -> bool:
	return tuning != null and tuning.enabled and weight > 0.0 and absf(yaw) > 0.0001


## `yaw_rad` held within the tuned limit either way.
static func clamp_yaw(yaw_rad: float, t: TorsoTwistTuning) -> float:
	return clampf(yaw_rad, -t.max_yaw(), t.max_yaw())


## The yaw that turns a body with `body_basis` (model faces +Z, +X is his left)
## toward flat world direction `world_dir`. A direction straight behind could
## flip between the left and right limit each frame, so past the limit on the far
## side it keeps to the side `current_yaw` is already on.
static func yaw_toward(world_dir: Vector3, body_basis: Basis, current_yaw: float, t: TorsoTwistTuning) -> float:
	var b := body_basis.orthonormalized()
	var local := b.inverse() * world_dir
	if Vector2(local.x, local.z).length_squared() < 0.000001:
		return current_yaw
	var raw := atan2(local.x, local.z)
	if absf(raw) > t.max_yaw() and absf(current_yaw) > 0.0001 and signf(raw) != signf(current_yaw):
		return clamp_yaw(signf(current_yaw) * absf(raw), t)
	return clamp_yaw(raw, t)


## One step of easing `current` toward `target`: closes the gap with time constant
## `follow_s`, never faster than the tuned turn rate.
static func step_yaw(current: float, target: float, delta: float, t: TorsoTwistTuning) -> float:
	var eased := target if t.follow_s <= 0.0 else lerpf(current, target, 1.0 - exp(-delta / t.follow_s))
	var max_step := deg_to_rad(t.max_turn_rate_deg_s) * delta
	return current + clampf(eased - current, -max_step, max_step)


## One step of the weight toward `target` at the tuned blend in or out rate.
static func step_weight(current: float, target: float, delta: float, t: TorsoTwistTuning) -> float:
	var span := t.blend_in_s if target > current else t.blend_out_s
	if span <= 0.0:
		return target
	return move_toward(current, target, delta / span)


## One frame: re-aims a look direction against the body's facing (`body_basis`,
## the model's world basis), then eases the yaw and weight. While `suppressed`
## (PlayerVisual: a dive or a tackle owns the body) the weight blends out, but the
## caller's target weight is kept and comes back after.
func step(delta: float, body_basis: Basis, suppressed: bool = false) -> void:
	if tuning == null:
		return
	if _look_dir != Vector3.ZERO:
		_target_yaw = yaw_toward(_look_dir, body_basis, yaw, tuning)
	var want := 0.0 if suppressed else _target_weight
	weight = step_weight(weight, want, delta, tuning)
	yaw = step_yaw(yaw, _target_yaw, delta, tuning)
	if weight <= 0.0 and want <= 0.0:
		# Fully out: start the next twist from straight ahead.
		yaw = 0.0


## Writes the twist onto the spine chain. Call after the tree has posed the
## skeleton. Each bone turns about the skeleton's vertical (the body's up) by its
## share, on top of the bones below it.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not is_active() or skeleton == null:
		return
	var total := applied_yaw()
	for i in mini(tuning.bones.size(), tuning.shares.size()):
		var share := tuning.shares[i]
		if share <= 0.0:
			continue
		CarrierMotion.turn_bone(skeleton, tuning.bones[i], Quaternion(Vector3.UP, total * share))
