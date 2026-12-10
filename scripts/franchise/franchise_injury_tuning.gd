# Tuning for optional Franchise multi-week injury & rehab tracking (issue #360).
# Data lives in data/franchise/injury_tuning.tres.
class_name FranchiseInjuryTuning
extends Resource

## Toggleable option (off keeps the injury-free arcade default in GDD 03).
@export var enabled: bool = true
@export_range(0.0, 0.5) var base_injury_chance_per_game: float = 0.06
@export var minor_weeks_out: int = 1
@export var moderate_weeks_out: int = 2
@export var major_weeks_out: int = 4
## Temporary rating penalty while playing through a Questionable/Bruised knock.
@export var bruised_rating_penalty: int = -3


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if base_injury_chance_per_game < 0.0 or base_injury_chance_per_game > 0.5:
		errors.append("base_injury_chance_per_game must be between 0 and 0.5")
	if minor_weeks_out <= 0 or moderate_weeks_out < minor_weeks_out or major_weeks_out < moderate_weeks_out:
		errors.append("injury week durations must increase strictly from > 0")
	if bruised_rating_penalty > 0:
		errors.append("bruised_rating_penalty must be 0 or negative")
	return errors
