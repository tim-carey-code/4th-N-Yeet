# Tuning for game-long player fatigue and 40% auto-sub (issue #354, GDD 05).
# Data lives in data/players/fatigue_tuning.tres.
class_name FatigueTuning
extends Resource

## Fatigue (0..1 energy lost) per second of active Turbo use.
@export var turbo_fatigue_per_s: float = 0.045
## Base energy cost of playing one live snap on the field.
@export var base_play_fatigue: float = 0.03
## Energy recovered between plays for players staying on the field.
@export var on_field_recovery_per_play: float = 0.015
## Energy recovered per play while resting on the bench (GDD 05: bench recovers fully).
@export var bench_recovery_per_play: float = 0.35

## Energy level (0..1) below which speed and turbo-refill penalties begin.
@export_range(0.0, 1.0) var penalty_threshold: float = 0.50
## Minimum top-speed multiplier at 0.0 energy.
@export_range(0.5, 1.0) var min_speed_scale: float = 0.85
## Minimum turbo-refill multiplier at 0.0 energy.
@export_range(0.1, 1.0) var min_turbo_refill_scale: float = 0.50

## Energy threshold below which auto-sub swaps in a fresher bench player (GDD 05: 40%).
@export_range(0.0, 1.0) var auto_sub_threshold: float = 0.40
## Minimum energy advantage a bench player needs over the tired starter to sub in.
@export_range(0.0, 1.0) var auto_sub_min_gain: float = 0.15

## WHISTLE tired clip (#758): energy at or below this plays whistle_tired instead
## of Idle_A during the post-play hold. GUESS (issue #758): tune after playtests,
## and a tune below penalty_threshold keeps the tired look to players the fatigue
## system already penalises.
@export_range(0.0, 1.0) var whistle_tired_energy_max: float = 0.45


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if turbo_fatigue_per_s < 0.0 or base_play_fatigue < 0.0 \
			or on_field_recovery_per_play < 0.0 or bench_recovery_per_play < 0.0:
		errors.append("fatigue drain and recovery rates cannot be negative")
	if penalty_threshold < 0.0 or penalty_threshold > 1.0:
		errors.append("penalty_threshold must be between 0 and 1")
	if min_speed_scale < 0.5 or min_speed_scale > 1.0:
		errors.append("min_speed_scale must be between 0.5 and 1.0")
	if min_turbo_refill_scale < 0.1 or min_turbo_refill_scale > 1.0:
		errors.append("min_turbo_refill_scale must be between 0.1 and 1.0")
	if auto_sub_threshold < 0.0 or auto_sub_threshold > 1.0:
		errors.append("auto_sub_threshold must be between 0 and 1")
	if auto_sub_min_gain < 0.0 or auto_sub_min_gain > 1.0:
		errors.append("auto_sub_min_gain must be between 0 and 1")
	if whistle_tired_energy_max < 0.0 or whistle_tired_energy_max > 1.0:
		errors.append("whistle_tired_energy_max must be between 0 and 1")
	return errors
