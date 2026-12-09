# Numbers that tie the character animations to ground speed (issue #124).
# The game-designer/technical-artist own data/players/player_visual_tuning.tres.
# Reference speeds were measured from the clips (planted-foot travel in
# Godot 4.7.2) and are estimates: tune them by eye in the capsule demo.
class_name PlayerVisualTuning
extends Resource

## Ground speed in m/s at which the `Jog` clip's planted foot does not slide.
## Measured about 4.0 to 4.5 m/s from the clip.
@export var jog_speed_mps: float = 0.0
## Ground speed in m/s at which the `Sprint` clip does not slide. Estimated
## from the clip's stride and cadence (about 5.8 m/s).
@export var sprint_speed_mps: float = 0.0
## Slowest and fastest clip playback rate used to match a speed. Above the
## sprint speed the clip speeds up (top speed 8 m/s, turbo 9.6 m/s).
@export var min_time_scale: float = 0.0
@export var max_time_scale: float = 0.0
## Share of the expected stride the planted foot may slide by, as a number. Used
## by the test; the visual cannot do better than the clamp above.
@export var foot_slide_tolerance: float = 0.0
## Wall jump sequence (#259), drawn on the model with no clips yet. How far the
## body leans out from the wall while the feet plant on it, in degrees.
@export var wall_lean_deg: float = 0.0
## Wall steps per second during a wall run, and how far each step lifts the body.
@export var wall_step_hz: float = 0.0
@export var wall_step_bob_m: float = 0.0
## The spring off the wall: the body stretches up by this share and settles back
## over spring_s seconds.
@export var spring_stretch: float = 0.0
@export var spring_s: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if jog_speed_mps <= 0.0:
		errors.append("jog_speed_mps must be above 0")
	if sprint_speed_mps <= jog_speed_mps:
		errors.append("sprint_speed_mps must be above jog_speed_mps")
	if min_time_scale <= 0.0 or max_time_scale < 1.0 or min_time_scale > 1.0:
		errors.append("time scale limits need 0 < min <= 1 <= max")
	if wall_lean_deg < 0.0 or wall_lean_deg >= 90.0:
		errors.append("wall_lean_deg must be 0 to under 90")
	if wall_step_hz <= 0.0 or wall_step_bob_m < 0.0:
		errors.append("wall steps need a positive rate and a bob of 0 or more")
	if spring_stretch < 0.0 or spring_s <= 0.0:
		errors.append("spring needs a stretch of 0 or more and a positive time")
	return errors
