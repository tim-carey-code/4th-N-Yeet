# Numbers for the wall and fence reaction pose (issue #551). All values are GUESSES
# for the designer/technical-artist to tune by eye in data/players/wall_react_tuning.tres.
class_name WallReactTuning
extends Resource

## Impact speed (m/s into the wall) that plays the weakest reaction, and the speed at
## which the reaction reaches full strength. Strength scales linearly between them.
@export var min_impact_mps: float = 0.0
@export var full_impact_mps: float = 0.0
## Seconds the whole reaction takes, and the share of it spent snapping in (the rest
## is the recovery back to the normal pose).
@export var duration_s: float = 0.0
@export_range(0.05, 0.95) var attack_fraction: float = 0.3
## Seconds before another reaction may start, so grinding along a wall does not stutter.
@export var cooldown_s: float = 0.0
## Fence bounce at full strength: the body whips back away from the fence (degrees)
## and shifts away (meters).
@export var fence_whip_deg: float = 0.0
@export var fence_shift_m: float = 0.0
## Hard wall at full strength: the body folds into the wall (degrees), is squashed
## (fraction of height) and drops (meters).
@export var wall_brace_deg: float = 0.0
@export var wall_squash: float = 0.0
@export var wall_drop_m: float = 0.0
## Highest flat speed (m/s of the planar velocity, not get_speed(), which stays
## high while pushing into a wall) at which the authored bounce clips play: above
## it the body is still moving and its planted feet would skate, so the coded
## pose is used instead. Checked at the impact and every frame of the reaction.
@export var clip_max_speed_mps: float = 1.5


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if min_impact_mps <= 0.0 or full_impact_mps <= min_impact_mps:
		errors.append("full_impact_mps must be above min_impact_mps, which must be above 0")
	if duration_s <= 0.0:
		errors.append("duration_s must be above 0")
	if cooldown_s < 0.0:
		errors.append("cooldown_s cannot be negative")
	for pair: Array in [["fence_whip_deg", fence_whip_deg], ["fence_shift_m", fence_shift_m],
			["wall_brace_deg", wall_brace_deg], ["wall_squash", wall_squash], ["wall_drop_m", wall_drop_m],
			["clip_max_speed_mps", clip_max_speed_mps]]:
		if float(pair[1]) < 0.0:
			errors.append("%s cannot be negative" % pair[0])
	if wall_squash >= 1.0:
		errors.append("wall_squash must be under 1")
	return errors
