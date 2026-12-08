# Look of the pass landing-spot ring (issue #198, docs/gdd/11). Values live in
# data/match/landing_ring_tuning.tres.
class_name LandingRingTuning
extends Resource

## Outer radius of the ring on the turf, in meters.
@export var outer_radius_m: float = 1.6
## Ring thickness, in meters.
@export var thickness_m: float = 0.3
## Height above the turf, in meters (just over the field so it never z-fights).
@export var turf_y_m: float = 0.02
## Ring alpha (0 to 1). Subtle, but readable on every arena.
@export_range(0.0, 1.0) var alpha: float = 0.95
## Alpha of the soft disc filling the ring (0 turns the disc off).
@export_range(0.0, 1.0) var fill_alpha: float = 0.4
## Ring color when a team has no uniform colors to take it from.
@export var fallback_color: Color = Color(1, 1, 1)
## The ring shrinks to this share of its size as the ball comes down, so it
## reads as a countdown. 1 turns the shrink off.
@export_range(0.2, 1.0) var shrink_to: float = 0.5


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if outer_radius_m <= 0.0:
		errors.append("outer_radius_m must be positive")
	if thickness_m <= 0.0 or thickness_m >= outer_radius_m:
		errors.append("thickness_m must be above 0 and below outer_radius_m")
	if turf_y_m < 0.0:
		errors.append("turf_y_m cannot be negative")
	return errors
