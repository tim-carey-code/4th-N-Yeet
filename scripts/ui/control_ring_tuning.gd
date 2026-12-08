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
	return errors
