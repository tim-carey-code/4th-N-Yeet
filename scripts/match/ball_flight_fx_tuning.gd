# Look of the ball's ground shadow and flight trail (issue #289). Values live in
# data/match/ball_flight_fx_tuning.tres.
class_name BallFlightFxTuning
extends Resource

## Shadow height above the turf, in meters (under the landing ring's).
@export var shadow_y_m: float = 0.015
## Shadow radius when the ball is on the ground, in meters.
@export var shadow_radius_m: float = 0.3
## Shadow radius gain per meter of altitude.
@export var shadow_growth_per_m: float = 0.04
## Shadow alpha on the ground, fading to the high alpha at max_altitude_m.
@export_range(0.0, 1.0) var shadow_alpha_low: float = 0.55
@export_range(0.0, 1.0) var shadow_alpha_high: float = 0.2
## Altitude, in meters, at which the shadow is at its faintest.
@export var max_altitude_m: float = 12.0
## Loose balls only get a shadow above this altitude, in meters.
@export var loose_min_altitude_m: float = 0.1
## How long a trail point lives, in seconds.
@export var trail_duration_s: float = 0.45
## Trail width at the ball, in meters (tapers to 0 at the tail).
@export var trail_width_m: float = 0.16
## Trail alpha at the ball (fades to 0 at the tail).
@export_range(0.0, 1.0) var trail_alpha: float = 0.45
@export var trail_color: Color = Color(1, 1, 1)
## Most points a trail keeps.
@export var trail_max_points: int = 40
## Passing rework (2026-12): the trail is a bright core inside a soft glow,
## tinted by what is flying, drawn additive so it reads at a distance. GUESS
## values for Tim's playtest. The glow is trail_width_m wide; the core is this
## share of it.
@export_range(0.0, 1.0) var trail_core_share: float = 0.35
## Core alpha at the ball (the glow uses trail_alpha).
@export_range(0.0, 1.0) var trail_core_alpha: float = 0.9
## Additive blend (glows on dark turf); off = plain alpha blend, the old look.
@export var trail_additive: bool = true
## Trail tint per flight kind (Ball.flight_kind). trail_color is the fallback.
@export var trail_bullet_color: Color = Color(1.0, 0.55, 0.15)
@export var trail_lob_color: Color = Color(0.45, 0.85, 1.0)
@export var trail_pitch_color: Color = Color(1, 1, 1)
@export var trail_tip_color: Color = Color(1.0, 0.3, 0.25)
## The trail is widest at this ball speed (m/s) and thins below it, down to
## trail_min_width_share of trail_width_m on a slow ball.
@export var trail_full_speed_mps: float = 24.0
@export_range(0.0, 1.0) var trail_min_width_share: float = 0.45


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if shadow_radius_m <= 0.0:
		errors.append("shadow_radius_m must be positive")
	if shadow_y_m < 0.0:
		errors.append("shadow_y_m cannot be negative")
	if max_altitude_m <= 0.0:
		errors.append("max_altitude_m must be positive")
	if trail_duration_s <= 0.0:
		errors.append("trail_duration_s must be positive")
	if trail_width_m <= 0.0:
		errors.append("trail_width_m must be positive")
	if trail_full_speed_mps <= 0.0:
		errors.append("trail_full_speed_mps must be positive")
	if trail_max_points < 2:
		errors.append("trail_max_points must be at least 2")
	return errors
