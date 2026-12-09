# Tuning for Franchise player morale, hot/cold streaks and team chemistry (#343).
# Data lives in data/franchise/chemistry_tuning.tres.
class_name FranchiseChemistryTuning
extends Resource

## Player morale range (-max_morale .. +max_morale).
@export var max_morale: int = 10
## Morale threshold for HOT and ON_FIRE states; -cold_threshold for COLD.
@export var cold_threshold: int = -4
@export var hot_threshold: int = 4
@export var on_fire_threshold: int = 8

## Per-game morale deltas.
@export var win_delta: int = 2
@export var loss_delta: int = -2
@export var td_bonus_delta: int = 1
@export var bench_delta: int = -1

## Temporary match rating shift for each form tier (never mutates base ratings).
@export var cold_rating_shift: int = -2
@export var hot_rating_shift: int = 1
@export var on_fire_rating_shift: int = 3

## Team chemistry bonus (+1 per `seasons_per_chem_point` consecutive seasons on
## the roster, capped at `max_chemistry_bonus`).
@export var seasons_per_chem_point: int = 2
@export var max_chemistry_bonus: int = 2


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if max_morale <= 0:
		errors.append("max_morale must be positive")
	if cold_threshold >= 0 or cold_threshold < -max_morale:
		errors.append("cold_threshold must be between -max_morale and -1")
	if hot_threshold <= 0 or on_fire_threshold <= hot_threshold or on_fire_threshold > max_morale:
		errors.append("hot_threshold < on_fire_threshold <= max_morale required")
	if seasons_per_chem_point <= 0 or max_chemistry_bonus < 0:
		errors.append("chemistry thresholds must be valid")
	return errors
