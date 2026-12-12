# A small pure gate that decides whether a contact counts as an event (issue #555).
# A contact counts when all of these hold:
# - play is live,
# - the target is in a state that can be hit,
# - the approach speed is at or over the speed gate,
# - the approach is inside the cone (the mover's heading vs. the line to the target),
# - the (actor, target) pair is off cooldown.
# The gate keeps no clock of its own: callers pass now_s (play time in seconds), so it
# stays deterministic in tests and sims. Works for any team size (pairs are by id).
# Only a contact that passes every check starts the pair's cooldown, so a miss never
# locks the pair out.
class_name ContactGate
extends RefCounted

var tuning: ContactGateTuning
## Pair key -> now_s when the pair may fire again.
var _ready_at: Dictionary = {}


func _init(p_tuning: ContactGateTuning = null) -> void:
	tuning = p_tuning


## Forget every cooldown (a new play).
func reset() -> void:
	_ready_at.clear()


## True when the pair is off cooldown at now_s.
func pair_ready(actor_id: Variant, target_id: Variant, now_s: float) -> bool:
	return now_s >= float(_ready_at.get(_key(actor_id, target_id), -INF))


## Seconds left on the pair's cooldown (0 when ready).
func cooldown_left(actor_id: Variant, target_id: Variant, now_s: float) -> float:
	return maxf(float(_ready_at.get(_key(actor_id, target_id), -INF)) - now_s, 0.0)


## True when the approach speed clears the speed gate.
func speed_ok(approach_speed_mps: float) -> bool:
	return tuning != null and approach_speed_mps >= tuning.min_approach_speed_mps \
			and approach_speed_mps > 0.0


## True when the actor's heading is inside the cone around the line to the target.
## Both are planar (Vector2) directions; they need not be normalized. A zero heading
## or zero line fails the cone.
func angle_ok(heading: Vector2, to_target: Vector2) -> bool:
	if tuning == null or heading.length_squared() < 1e-9 or to_target.length_squared() < 1e-9:
		return false
	return angle_deg(heading, to_target) <= tuning.cone_half_angle_deg


## Unsigned angle in degrees between two planar directions (0 when either is zero).
## ContactEvent reports its angle with this, so the gate and the record agree.
static func angle_deg(heading: Vector2, to_target: Vector2) -> float:
	if heading.length_squared() < 1e-9 or to_target.length_squared() < 1e-9:
		return 0.0
	return absf(rad_to_deg(heading.angle_to(to_target)))


## Decides one contact. On true the pair's cooldown starts, so the same pair is
## suppressed until cooldown_s has passed.
func try_fire(actor_id: Variant, target_id: Variant, now_s: float, live: bool,
		target_allowed: bool, approach_speed_mps: float, heading: Vector2,
		to_target: Vector2) -> bool:
	if tuning == null or not live or not target_allowed:
		return false
	if not speed_ok(approach_speed_mps) or not angle_ok(heading, to_target):
		return false
	if not pair_ready(actor_id, target_id, now_s):
		return false
	_ready_at[_key(actor_id, target_id)] = now_s + tuning.cooldown_s
	return true


## Starts the pair's cooldown without the other checks, for a contact a caller
## already resolved by its own rules.
func mark(actor_id: Variant, target_id: Variant, now_s: float) -> void:
	if tuning != null:
		_ready_at[_key(actor_id, target_id)] = now_s + tuning.cooldown_s


static func _key(actor_id: Variant, target_id: Variant) -> String:
	return "%s>%s" % [actor_id, target_id]
