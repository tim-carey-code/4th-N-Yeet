# Thresholds for the post-game milestone badges (issue #358). Each number is the
# count a player (or team) must reach to earn the badge. Values live in
# data/match/milestone_tuning.tres and are guesses for the game designer to tune.
class_name MilestoneTuning
extends Resource

## Passing yards for Century Passer, and the same for rushing and receiving.
@export var century_pass_yd: int = 100
@export var century_rush_yd: int = 100
@export var century_rec_yd: int = 100
## Touchdowns scored by one player (pass, run, catch or return) for a Hat Trick.
@export var hat_trick_tds: int = 3
## Interceptions a player takes and returns for a touchdown (def_td) for a Pick Six.
@export var pick_six_ints: int = 1
@export var pick_six_def_tds: int = 1


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for prop: String in ["century_pass_yd", "century_rush_yd", "century_rec_yd", "hat_trick_tds",
			"pick_six_ints", "pick_six_def_tds"]:
		if int(get(prop)) < 1:
			errors.append("%s must be at least 1" % prop)
	return errors
