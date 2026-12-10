# Tracks live game momentum in [-1.0 .. +1.0] (+1.0 = Team 0, -1.0 = Team 1)
# and maps it to crowd hype tiers for audio/camera/HUD swells (issue #359).
class_name MomentumTracker
extends RefCounted

enum Hype { QUIET, WARMING, ELECTRIC, DEAFENING }
enum Event { TOUCHDOWN, TURNOVER, SACK, BIG_HIT, FOURTH_DOWN_STOP, EXPLOSIVE_PLAY }

const DEFAULT_TUNING := preload("res://data/match/momentum_tuning.tres")

var tuning: MomentumTuning
var value: float = 0.0


func _init(p_tuning: MomentumTuning = DEFAULT_TUNING) -> void:
	tuning = p_tuning if p_tuning != null else DEFAULT_TUNING


func reset() -> void:
	value = 0.0


## Which team currently owns momentum (0, 1, or -1 if neutral).
func leading_team() -> int:
	if is_zero_approx(value):
		return -1
	return 0 if value > 0.0 else 1


func hype_tier() -> Hype:
	var mag := absf(value)
	if mag >= tuning.deafening_threshold:
		return Hype.DEAFENING
	if mag >= tuning.electric_threshold:
		return Hype.ELECTRIC
	if mag >= tuning.warming_threshold:
		return Hype.WARMING
	return Hype.QUIET


func record_event(team: int, event: Event) -> float:
	if team != 0 and team != 1 or tuning == null:
		return value
	var sign_dir := 1.0 if team == 0 else -1.0
	var swing := _swing_for(event)
	value = clampf(value + sign_dir * swing, -1.0, 1.0)
	return value


func decay_play() -> float:
	if tuning == null or is_zero_approx(value):
		return value
	if value > 0.0:
		value = maxf(value - tuning.decay_per_play, 0.0)
	else:
		value = minf(value + tuning.decay_per_play, 0.0)
	return value


func _swing_for(event: Event) -> float:
	match event:
		Event.TOUCHDOWN: return tuning.touchdown_swing
		Event.TURNOVER: return tuning.turnover_swing
		Event.SACK: return tuning.sack_swing
		Event.BIG_HIT: return tuning.big_hit_swing
		Event.FOURTH_DOWN_STOP: return tuning.fourth_down_stop_swing
		Event.EXPLOSIVE_PLAY: return tuning.explosive_play_swing
	return 0.0
