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

@export_group("Arcade Impact Award Weights")
@export var award_pass_td_weight: float = 25.0
@export var award_wall_catch_weight: float = 20.0
@export var award_rush_td_weight: float = 25.0
@export var award_big_hit_weight: float = 3.0
@export var award_sack_weight: float = 4.0
@export var award_forced_fumble_weight: float = 4.0
@export var award_interception_weight: float = 5.0
@export var award_def_td_weight: float = 6.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["pass_yd_weight", "pass_td_weight", "pass_int_penalty",
			"rush_yd_weight", "rush_td_weight", "rec_yd_weight", "rec_td_weight",
			"wall_catch_weight", "tackle_weight", "big_hit_weight", "sack_weight",
			"forced_fumble_weight", "interception_weight", "def_td_weight",
			"award_pass_td_weight", "award_wall_catch_weight", "award_rush_td_weight",
			"award_big_hit_weight", "award_sack_weight", "award_forced_fumble_weight",
			"award_interception_weight", "award_def_td_weight"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if winner_bonus_scale < 1.0:
		errors.append("winner_bonus_scale must be at least 1.0")
	return errors
