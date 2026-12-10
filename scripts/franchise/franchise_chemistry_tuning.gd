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
## Offseason morale retention multiplier (truncated toward 0 so ±1 decays to 0).
@export var offseason_morale_decay: float = 0.5
## Win/loss streak length needed for `team_streak_rating_shift` (±).
@export var streak_threshold: int = 3
@export var team_streak_rating_shift: int = 1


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
	if offseason_morale_decay < 0.0 or offseason_morale_decay > 1.0:
		errors.append("offseason_morale_decay must be between 0.0 and 1.0")
	if streak_threshold <= 0 or team_streak_rating_shift < 0:
		errors.append("streak_threshold must be positive and team_streak_rating_shift >= 0")
	return errors
