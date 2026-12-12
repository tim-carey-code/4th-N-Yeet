# Single angle-band entry for data-driven cuts in CutTableTuning (#608 / #625).
# Bands are half-open [min_angle_deg, max_angle_deg), except max_angle_deg >= 180.0
# which is inclusive at 180 degrees.
class_name CutBand
extends Resource

@export var id: StringName = &""
@export_range(0.0, 180.0) var min_angle_deg: float = 45.0
@export_range(0.0, 180.0) var max_angle_deg: float = 95.0
@export var duration_s: float = 0.08
@export_range(0.1, 1.0) var speed_scale: float = 0.7
@export var exit_boost_scale: float = 1.1
@export var exit_boost_duration_s: float = 0.2


func matches(angle_deg: float) -> bool:
	if max_angle_deg >= 180.0:
		return angle_deg >= min_angle_deg and angle_deg <= max_angle_deg
	return angle_deg >= min_angle_deg and angle_deg < max_angle_deg


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("cut band id cannot be empty")
	if not is_finite(min_angle_deg) or not is_finite(max_angle_deg) \
			or min_angle_deg < 0.0 or max_angle_deg > 180.0 or max_angle_deg <= min_angle_deg:
		errors.append("cut band angle range must satisfy 0 <= min < max <= 180")
	if not is_finite(duration_s) or duration_s < 0.0:
		errors.append("cut band duration_s cannot be negative")
	if not is_finite(speed_scale) or speed_scale <= 0.0 or speed_scale > 1.0:
		errors.append("cut band speed_scale must be in (0, 1]")
	if not is_finite(exit_boost_scale) or exit_boost_scale < 1.0:
		errors.append("cut band exit_boost_scale must be >= 1")
	if not is_finite(exit_boost_duration_s) or exit_boost_duration_s < 0.0:
		errors.append("cut band exit_boost_duration_s cannot be negative")
	return errors
