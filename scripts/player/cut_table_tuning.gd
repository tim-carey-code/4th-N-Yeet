# Angle-banded cut table for PlayerMovement (#608 / #625).
# All band parameters in data/players/cut_table_tuning.tres are game-designer GUESS values.
class_name CutTableTuning
extends Resource

## Minimum horizontal speed (m/s) required to trigger a table-driven cut.
@export var min_speed_mps: float = 3.5
## Ordered, contiguous angle bands checked when turning.
@export var bands: Array[CutBand] = []


func pick_band(angle_deg: float) -> CutBand:
	var a := absf(angle_deg)
	for band in bands:
		if band != null and band.matches(a):
			return band
	return null


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(min_speed_mps) or min_speed_mps < 0.0:
		errors.append("min_speed_mps cannot be negative")
	for i in bands.size():
		var band := bands[i]
		if band == null:
			errors.append("bands[%d] cannot be null" % i)
			continue
		for err in band.validate():
			errors.append("bands[%d]: %s" % [i, err])
		if i > 0 and bands[i - 1] != null:
			var prev := bands[i - 1]
			if band.min_angle_deg < prev.max_angle_deg - 0.001:
				errors.append("bands[%d] overlaps bands[%d]" % [i, i - 1])
			elif band.min_angle_deg > prev.max_angle_deg + 0.001:
				errors.append("gap between bands[%d] and bands[%d]" % [i - 1, i])
	return errors
