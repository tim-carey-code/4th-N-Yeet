# Optional Arcade Catch-Up / comeback pacing rule (issue #480).
# Off by default in competitive/sim settings (MatchSetup.arcade_catch_up = false,
# GameSettings gameplay/arcade_catch_up = false). When enabled and a team trails
# by at least min_deficit_points, computes gentle, clamped comeback modifiers
# scaled by score deficit up to max_deficit_points.
# Data file: data/rules/catch_up_tuning.tres.
class_name CatchUpTuning
extends Resource

## Minimum point deficit before comeback modifiers activate.
@export var min_deficit_points: int = 0
## Point deficit at which comeback modifiers reach their capped maximum.
## Must be >= min_deficit_points when positive.
@export var max_deficit_points: int = 0

@export_group("Offense assist (trailing team with ball)")
## Maximum additive break-tackle rating scale bonus (e.g. 0.12 = up to +12%).
@export var max_break_tackle_bonus: float = 0.0
## Maximum fumble-chance reduction factor (0.0 = none, 0.25 = up to 25% fewer fumbles).
@export var max_fumble_reduction: float = 0.0
## Maximum additive catch-chance scale bonus (e.g. 0.08 = up to +8%).
@export var max_catch_bonus: float = 0.0

@export_group("Defense assist (trailing team on defense)")
## Maximum additive forced-fumble scale bonus for a trailing defense.
@export var max_def_fumble_bonus: float = 0.0
## Maximum catch-chance reduction (breakup assist) against the leading offense.
@export var max_def_breakup_bonus: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if min_deficit_points < 0:
		errors.append("min_deficit_points cannot be negative")
	if max_deficit_points < 0:
		errors.append("max_deficit_points cannot be negative")
	if max_deficit_points > 0 and max_deficit_points < min_deficit_points:
		errors.append("max_deficit_points cannot be less than min_deficit_points")
	for key: String in ["max_break_tackle_bonus", "max_fumble_reduction",
			"max_catch_bonus", "max_def_fumble_bonus", "max_def_breakup_bonus"]:
		var val := float(get(key))
		if not is_finite(val) or val < 0.0 or val > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	return errors


## Normalized comeback intensity in [0.0, 1.0] for a team trailing by `deficit` points.
## Returns 0.0 when tied, leading, or below min_deficit_points.
func deficit_factor(deficit: int) -> float:
	if deficit <= 0 or deficit < min_deficit_points:
		return 0.0
	if max_deficit_points <= 0:
		return 1.0
	return clampf(float(deficit) / float(max_deficit_points), 0.0, 1.0)


## Clamped comeback multipliers for a team with `team_score` vs `opponent_score`.
## When `enabled` is false (or the team is not trailing by min_deficit_points),
## every multiplier is 1.0 and factor is 0.0.
func modifiers_for(enabled: bool, team_score: int, opponent_score: int) -> Dictionary:
	if not enabled:
		return _neutral_modifiers()
	var t := deficit_factor(opponent_score - team_score)
	if t <= 0.0:
		return _neutral_modifiers()
	return {
		"factor": t,
		"break_tackle_scale": 1.0 + clampf(max_break_tackle_bonus, 0.0, 1.0) * t,
		"offense_fumble_scale": maxf(0.0, 1.0 - clampf(max_fumble_reduction, 0.0, 1.0) * t),
		"offense_catch_scale": 1.0 + clampf(max_catch_bonus, 0.0, 1.0) * t,
		"defense_fumble_scale": 1.0 + clampf(max_def_fumble_bonus, 0.0, 1.0) * t,
		"defense_breakup_scale": maxf(0.0, 1.0 - clampf(max_def_breakup_bonus, 0.0, 1.0) * t),
	}


static func _neutral_modifiers() -> Dictionary:
	return {
		"factor": 0.0,
		"break_tackle_scale": 1.0,
		"offense_fumble_scale": 1.0,
		"offense_catch_scale": 1.0,
		"defense_fumble_scale": 1.0,
		"defense_breakup_scale": 1.0,
	}
