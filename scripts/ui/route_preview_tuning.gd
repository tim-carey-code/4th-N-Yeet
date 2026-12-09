# Look of the route arrows drawn on the turf before the snap (issue #276).
# Values live in data/ui/route_preview_tuning.tres; the numbers are guesses for
# the ui-ux engineer and art director to tune by eye.
class_name RoutePreviewTuning
extends Resource

## Height above the turf, in meters (clears the chalk lines and the control ring).
@export var height_m: float = 0.06
## Width of a route line, in meters.
@export var line_width_m: float = 0.14
## Length of an arrowhead, in meters.
@export var arrow_length_m: float = 0.7
## Width of an arrowhead's base, in meters.
@export var arrow_width_m: float = 0.6
## The first read's route. White is the strongest contrast on green turf for every
## kind of colour vision, like the control ring.
@export var primary_color: Color = Color(1, 1, 1, 1)
## Every other receiver's route (Okabe-Ito sky blue).
@export var secondary_color: Color = Color(0.337, 0.706, 0.914, 1)
## The ball carrier's run path (Okabe-Ito orange).
@export var run_color: Color = Color(0.902, 0.624, 0.0, 1)


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if height_m <= 0.0:
		errors.append("height_m must be positive")
	if line_width_m <= 0.0:
		errors.append("line_width_m must be positive")
	if arrow_length_m <= 0.0 or arrow_width_m <= 0.0:
		errors.append("the arrowhead sizes must be positive")
	return errors
