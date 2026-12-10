# Data-driven tuning for Game Momentum & Crowd Hype Swells (issue #359).
# Data lives in data/match/momentum_tuning.tres.
class_name MomentumTuning
extends Resource

## Momentum shifts in [-1.0 (Team 1) .. +1.0 (Team 0)].
@export var touchdown_swing: float = 0.35
@export var turnover_swing: float = 0.40
@export var sack_swing: float = 0.18
@export var big_hit_swing: float = 0.15
@export var fourth_down_stop_swing: float = 0.25
@export var explosive_play_yd: float = 15.0
@export var explosive_play_swing: float = 0.14
## Decay per neutral play back toward 0.0.
@export_range(0.0, 0.5) var decay_per_play: float = 0.06
## Absolute momentum thresholds for crowd hype tiers.
@export_range(0.0, 1.0) var warming_threshold: float = 0.25
@export_range(0.0, 1.0) var electric_threshold: float = 0.55
@export_range(0.0, 1.0) var deafening_threshold: float = 0.80
## Extra crowd swell (dB) added to every swell at each hype tier, QUIET to DEAFENING
## (#378). GUESS values until the audio designer signs them off.
@export var hype_swell_db: PackedFloat32Array = PackedFloat32Array([0.0, 1.5, 3.0, 4.5])


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["touchdown_swing", "turnover_swing", "sack_swing", "big_hit_swing",
			"fourth_down_stop_swing", "explosive_play_yd", "explosive_play_swing"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if decay_per_play < 0.0 or decay_per_play > 0.5:
		errors.append("decay_per_play must be between 0 and 0.5")
	if not (warming_threshold < electric_threshold and electric_threshold < deafening_threshold and deafening_threshold <= 1.0):
		errors.append("hype thresholds must increase strictly up to 1.0")
	if hype_swell_db.size() != 4:
		errors.append("hype_swell_db needs one value per hype tier (4)")
	for db: float in hype_swell_db:
		if db < 0.0 or db > 12.0:
			errors.append("hype_swell_db values must be between 0 and 12")
	return errors
