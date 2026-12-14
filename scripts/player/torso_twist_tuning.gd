# Torso twist layer (issue #714): how far and how fast a player's upper body turns
# toward a target while the legs keep their own heading. Every value is a Guess,
# tuned by eye in data/players/torso_twist_tuning.tres; script defaults are zero or
# empty.
class_name TorsoTwistTuning
extends Resource

## Master switch. False and the layer never touches a bone, whatever callers ask.
@export var enabled: bool = false
## The spine chain from the hips up. Each bone turns by its share of the twist, so
## the turn is spread over the back instead of snapping at one joint. A bone's
## share is added on top of the bones below it, so the top bone ends at the sum.
@export var bones: Array[StringName] = []
## One share per bone in `bones`, 0 to 1. They add up to at most 1.
@export var shares: PackedFloat32Array = PackedFloat32Array()
## The furthest the twist goes either way, degrees, before the shares.
@export var max_yaw_deg: float = 0.0
## Seconds for the twist to close most (63%) of the gap to a new target.
@export var follow_s: float = 0.0
## The twist never turns faster than this, degrees per second.
@export var max_turn_rate_deg_s: float = 0.0
## Seconds to blend the layer in (weight 0 to 1) and out (1 to 0).
@export var blend_in_s: float = 0.0
@export var blend_out_s: float = 0.0


func max_yaw() -> float:
	return deg_to_rad(max_yaw_deg)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if bones.is_empty():
		errors.append("bones is empty")
	if shares.size() != bones.size():
		errors.append("shares needs one entry per bone (%d bones, %d shares)" % [bones.size(), shares.size()])
	var total := 0.0
	for s in shares:
		if s < 0.0 or s > 1.0:
			errors.append("each share must be 0 to 1")
		total += s
	if total > 1.0001:
		errors.append("shares add up to %.3f, more than 1" % total)
	if max_yaw_deg <= 0.0 or max_yaw_deg > 90.0:
		errors.append("max_yaw_deg must be above 0 and at most 90")
	if follow_s < 0.0:
		errors.append("follow_s must not be negative")
	if max_turn_rate_deg_s <= 0.0:
		errors.append("max_turn_rate_deg_s must be above 0")
	if blend_in_s < 0.0 or blend_out_s < 0.0:
		errors.append("blends must not be negative")
	return errors
