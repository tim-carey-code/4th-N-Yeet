# Catch reach IK (issue #553): how the receiver's hands reach for an incoming pass.
# Every value is a Guess, tuned by eye in a live match in
# data/players/catch_reach_tuning.tres; script defaults are zero or empty.
class_name CatchReachTuning
extends Resource

## Master switch. False builds no IK node at all and the arms play only their clips.
@export var enabled: bool = false
## The reach starts this many seconds before the ball arrives.
@export var reach_window_s: float = 0.0
## A pass only draws the hands when it lands within this many meters of the body.
@export var trigger_radius_m: float = 0.0
## The hands stretch no farther than this from the shoulder; a ball beyond it is
## reached for as far as the arm goes.
@export var max_reach_m: float = 0.0
## Gap between the two hands, meters, across the body's width.
@export var hand_spread_m: float = 0.0
## Seconds to blend the reach in and out.
@export var blend_in_s: float = 0.0
@export var blend_out_s: float = 0.0
## Share of the authored arm pose replaced by the IK at full blend, 0 to 1.
@export_range(0.0, 1.0) var max_influence: float = 0.0
## Where the elbows point, in the body's axes (facing +Z, +X is the body's left).
## The left elbow uses this; the right elbow mirrors it.
@export var elbow_pole: Vector3 = Vector3.ZERO
## Layer clips the reach may blend over. Any other clip on the upper-body layer
## (a throw, a stiff arm) owns the arms and the reach blends out.
@export var compatible_clips: Array[StringName] = []


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if reach_window_s < 0.0:
		errors.append("reach_window_s must not be negative")
	if trigger_radius_m < 0.0:
		errors.append("trigger_radius_m must not be negative")
	if max_reach_m <= 0.0:
		errors.append("max_reach_m must be above 0")
	if hand_spread_m < 0.0:
		errors.append("hand_spread_m must not be negative")
	if blend_in_s <= 0.0 or blend_out_s <= 0.0:
		errors.append("blend times must be above 0")
	if max_influence < 0.0 or max_influence > 1.0:
		errors.append("max_influence must be between 0 and 1")
	if elbow_pole.length_squared() < 0.0001:
		errors.append("elbow_pole is zero")
	return errors
