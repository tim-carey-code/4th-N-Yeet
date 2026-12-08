# Weights for picking the Player of the Game (issue #170). Each weight is the
# points one unit of that stat is worth; the player with the most points wins.
# Values live in data/match/match_stats_tuning.tres. Every number here is a
# guess for the game designer to tune (see the PR notes).
class_name MatchStatsTuning
extends Resource

@export_group("Player of the Game points")
## Per yard thrown, caught or run.
@export var points_per_pass_yd: float = 0.04
@export var points_per_rec_yd: float = 0.06
@export var points_per_rush_yd: float = 0.1
## Per completed pass (credited to the passer).
@export var points_per_completion: float = 0.5
@export var points_per_touchdown: float = 6.0
@export var points_per_catch: float = 0.5
@export var points_per_wall_catch: float = 2.0
@export var points_per_tackle: float = 1.0
@export var points_per_sack: float = 4.0
@export var points_per_forced_fumble: float = 4.0
@export var points_per_interception: float = 6.0
## Subtracted for each interception thrown.
@export var points_per_int_thrown: float = 4.0
## When a team won, only its players can be picked.
@export var winner_only: bool = true


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for prop: Dictionary in get_property_list():
		var n := String(prop["name"])
		if n.begins_with("points_per_") and float(get(n)) < 0.0:
			errors.append("%s cannot be negative" % n)
	return errors
