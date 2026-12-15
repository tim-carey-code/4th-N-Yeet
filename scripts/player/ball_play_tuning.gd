# When the batch 10 ball play clips show (issue #755). Every value is a Guess,
# tuned by eye in data/players/ball_play_tuning.tres; script defaults are zero.
class_name BallPlayTuning
extends Resource

## A ball still this high above the receiver's feet as the catch clip starts is
## taken high, over his head.
@export var high_catch_height_m: float = 0.0
## A fumble recovered at this speed or faster is scooped on the run; slower, he
## falls on it.
@export var scoop_min_speed_mps: float = 0.0
## A man who fell on the ball and moves faster than this drops the clip and runs.
@export var recover_cancel_speed_mps: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if high_catch_height_m <= 0.0:
		errors.append("high_catch_height_m must be above 0")
	if scoop_min_speed_mps <= 0.0:
		errors.append("scoop_min_speed_mps must be above 0")
	if recover_cancel_speed_mps < scoop_min_speed_mps:
		errors.append("recover_cancel_speed_mps must be at least scoop_min_speed_mps")
	return errors
