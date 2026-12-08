# What the scoreboard shows (issue #27). The Scoreboard fills it from Events
# and the MatchClock; tests drive it directly.
class_name ScoreboardModel
extends RefCounted

## Something shown changed.
signal changed

var scores: Array[int] = [0, 0]
var timeouts_left: Array[int] = [0, 0]
var quarter := 1
var quarters_per_game := 4
var game_clock_sec := 0.0
var play_clock_sec := 0.0
## The team with the ball (0 home, 1 away); -1 before the first down is set.
var offense := -1
var down := 1
var spot_yd := 0.0
var line_to_gain_yd := 0.0
var has_downs := false


func set_scores(score_0: int, score_1: int) -> void:
	if scores[0] == score_0 and scores[1] == score_1:
		return
	scores = [score_0, score_1]
	changed.emit()


func set_timeouts(team: int, left: int) -> void:
	if team < 0 or team > 1 or timeouts_left[team] == left:
		return
	timeouts_left[team] = left
	changed.emit()


func set_downs(p_offense: int, p_down: int, p_spot_yd: float, p_line_yd: float) -> void:
	offense = p_offense
	down = p_down
	spot_yd = p_spot_yd
	line_to_gain_yd = p_line_yd
	has_downs = true
	changed.emit()


## Clocks change every frame; this only signals when the shown text would.
func set_clocks(p_quarter: int, p_game_sec: float, p_play_sec: float) -> void:
	var before := [quarter, HudFormat.clock_text(game_clock_sec), HudFormat.play_clock_text(play_clock_sec)]
	quarter = p_quarter
	game_clock_sec = p_game_sec
	play_clock_sec = p_play_sec
	if before != [quarter, HudFormat.clock_text(game_clock_sec), HudFormat.play_clock_text(play_clock_sec)]:
		changed.emit()
