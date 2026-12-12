# Feel numbers for knockable street props (issue #557). Values live in
# data/match/prop_tuning.tres. All of them are GUESS values until played.
class_name PropTuning
extends Resource

## Radius of the touch sensor around a prop, in meters. A player or the ball
## inside it wakes the prop. GUESS: a little wider than a cone's base.
@export_range(0.1, 2.0) var sensor_radius_m: float = 0.45
## Slowest touch that wakes a prop, in m/s, so a runner standing still beside a
## sleeping prop does not wake it. GUESS.
@export_range(0.0, 10.0) var min_touch_speed_mps: float = 0.5
## Share of the toucher's speed that passes to the prop. GUESS.
@export_range(0.0, 2.0) var push_transfer: float = 0.8
## Fastest the shove may send a prop, in m/s. GUESS.
@export_range(0.5, 30.0) var max_push_speed_mps: float = 9.0
## Upward pop added to the shove, in m/s, so a prop tumbles and does not just
## slide. GUESS.
@export_range(0.0, 10.0) var pop_speed_mps: float = 2.0


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if sensor_radius_m <= 0.0:
		errors.append("sensor radius must be positive")
	if max_push_speed_mps <= 0.0:
		errors.append("max push speed must be positive")
	return errors
