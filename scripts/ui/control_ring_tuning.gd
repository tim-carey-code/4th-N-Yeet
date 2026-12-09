# Look of the ring drawn on the turf under the human-controlled player
# (issue #209). Values live in data/ui/control_ring_tuning.tres.
class_name ControlRingTuning
extends Resource

## Inner edge of the ring, in meters. The body capsule radius is 0.35.
@export var inner_radius_m: float = 0.45
## Width of the ring band, in meters.
@export var thickness_m: float = 0.12
## Height above the turf, in meters (clears the chalk lines).
@export var height_m: float = 0.03
## Straight pieces the circle is built from.
@export var segments: int = 48
## Ring colour per input slot (slot 0 is the first human). White is the
## strongest contrast on green turf for every kind of colour vision and is no
## team colour; the rest are Okabe-Ito colour-blind-safe colours for couch co-op.
@export var colors: PackedColorArray = PackedColorArray([
	Color(1, 1, 1), Color(0.941, 0.894, 0.259), Color(0.337, 0.706, 0.914), Color(0.8, 0.475, 0.655)])

@export_group("Turbo arc")
@export var turbo_gap_m := 0.05
@export var turbo_thickness_m := 0.11
@export_range(0.0, 1.0) var turbo_low_threshold := 0.15
@export var turbo_color := Color(0.18, 0.84, 0.86)
@export var turbo_active_color := Color(0.75, 1.0, 1.0)
@export var turbo_low_color := Color(1.0, 0.7, 0.22)
@export var turbo_track_color := Color(0.055, 0.14, 0.16)
@export var turbo_low_track_color := Color(0.36, 0.21, 0.075)


func color_for_slot(slot: int) -> Color:
	if colors.is_empty():
		return Color.WHITE
	return colors[posmod(slot, colors.size())]


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if inner_radius_m <= 0.0:
		errors.append("inner_radius_m must be positive")
	if thickness_m <= 0.0:
		errors.append("thickness_m must be positive")
	if height_m < 0.0:
		errors.append("height_m cannot be negative")
	if segments < 8:
		errors.append("segments must be at least 8")
	if colors.is_empty():
		errors.append("colors needs at least one color")
	if turbo_gap_m < 0.0 or turbo_thickness_m <= 0.0:
		errors.append("turbo gap must be nonnegative and thickness must be positive")
	if turbo_low_threshold < 0.0 or turbo_low_threshold > 1.0:
		errors.append("turbo_low_threshold must be between 0 and 1")
	return errors
