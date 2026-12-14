# Tuning parameters for decaying entry-velocity carry across cuts and action
# transitions (#608 / #626). Values in .tres are game-designer GUESS defaults.
class_name MomentumCarryTuning
extends Resource

## Maximum horizontal carry speed captured at transition entry (m/s).
@export var max_carry_mps: float = 9.5
## Duration (seconds) of the linear fade window.
@export var window_s: float = 0.25
## Per-60Hz-step geometric retention factor applied to the carried vector.
@export_range(0.1, 1.0) var decay_per_60hz_step: float = 0.88
## Default surface multiplier (1.0 = normal turf).
@export_range(0.1, 2.0) var surface_factor: float = 1.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(max_carry_mps) or max_carry_mps <= 0.0:
		errors.append("max_carry_mps must be positive")
	if not is_finite(window_s) or window_s <= 0.0:
		errors.append("window_s must be positive")
	if not is_finite(decay_per_60hz_step) or decay_per_60hz_step <= 0.0 or decay_per_60hz_step > 1.0:
		errors.append("decay_per_60hz_step must be in (0, 1]")
	if not is_finite(surface_factor) or surface_factor <= 0.0:
		errors.append("surface_factor must be positive")
	return errors
