# Data-driven weights for Game MVP & Arcade Impact Awards (issue #345).
# Data lives in data/match/mvp_tuning.tres.
class_name MvpTuning
extends Resource

@export var pass_yd_weight: float = 0.05
@export var pass_td_weight: float = 4.0
@export var pass_int_penalty: float = 3.0
@export var rush_yd_weight: float = 0.12
@export var rush_td_weight: float = 6.0
@export var rec_yd_weight: float = 0.12
@export var rec_td_weight: float = 6.0
@export var wall_catch_weight: float = 2.5
@export var tackle_weight: float = 1.0
@export var big_hit_weight: float = 2.0
@export var sack_weight: float = 4.0
@export var forced_fumble_weight: float = 4.5
@export var interception_weight: float = 5.5
@export var def_td_weight: float = 7.0
## Multiplier applied to players on the winning team (e.g. 1.15 = +15% MVP edge).
@export var winner_bonus_scale: float = 1.15


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["pass_yd_weight", "pass_td_weight", "pass_int_penalty",
			"rush_yd_weight", "rush_td_weight", "rec_yd_weight", "rec_td_weight",
			"wall_catch_weight", "tackle_weight", "big_hit_weight", "sack_weight",
			"forced_fumble_weight", "interception_weight", "def_td_weight"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if winner_bonus_scale < 1.0:
		errors.append("winner_bonus_scale must be at least 1.0")
	return errors
