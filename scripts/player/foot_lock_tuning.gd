# Foot lock (issue #704): when a planted foot counts as down and how hard it is
# held to the turf. Every value is a Guess, set by eye and by measuring foot slide
# in a captured match; they live in data/players/foot_lock_tuning.tres and the
# script defaults leave the lock off.
class_name FootLockTuning
extends Resource

## Master switch. False and the lock never touches a bone.
@export var enabled: bool = false
## A foot whose toe joint drops below this height above the turf (m) is down.
@export var contact_height_m: float = 0.0
## A locked foot lets go once its toe joint rises above this height (m).
@export var release_height_m: float = 0.0
## A foot only locks while the body is at or below this speed (m/s): above it no
## leg is long enough to hold a foot still for a whole contact.
@export var max_lock_speed_mps: float = 0.0
## The furthest the leg stretches to reach its locked foot, as a share of the
## straight leg, 0 to 1. Past it the foot drags instead of the knee snapping straight.
@export_range(0.5, 1.0) var max_stretch: float = 1.0
## How fast a foot that let go eases back onto the clip (m/s).
@export var release_mps: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(contact_height_m) or contact_height_m <= 0.0:
		errors.append("contact_height_m must be above 0")
	if not is_finite(release_height_m) or release_height_m < contact_height_m:
		errors.append("release_height_m must be at least contact_height_m")
	if not is_finite(max_lock_speed_mps) or max_lock_speed_mps <= 0.0:
		errors.append("max_lock_speed_mps must be above 0")
	if not is_finite(max_stretch) or max_stretch < 0.5 or max_stretch > 1.0:
		errors.append("max_stretch must be 0.5 to 1")
	if not is_finite(release_mps) or release_mps <= 0.0:
		errors.append("release_mps must be above 0")
	return errors
