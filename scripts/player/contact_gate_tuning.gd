# Tuning for ContactGate (issue #555). Values live in data/match/contact_gate_tuning.tres.
# EVERY number in that file is a first GUESS for the game-designer to tune by feel.
# Script defaults are 0.0 on purpose, so a missing field shows up in validate().
class_name ContactGateTuning
extends Resource

## Approach speed (m/s) a contact needs before it counts. Below it nothing happens.
@export var min_approach_speed_mps: float = 0.0
## Half-angle (degrees) of the cone around the mover's line to the target. A contact
## whose approach is more than this far off that line does not count.
@export_range(0.0, 180.0) var cone_half_angle_deg: float = 0.0
## Seconds before the same pair (actor, target) can fire again.
@export var cooldown_s: float = 0.0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if min_approach_speed_mps < 0.0:
		errors.append("min_approach_speed_mps cannot be negative")
	if cone_half_angle_deg <= 0.0 or cone_half_angle_deg > 180.0:
		errors.append("cone_half_angle_deg must be between 0 and 180")
	if cooldown_s <= 0.0:
		errors.append("cooldown_s must be positive")
	return errors
