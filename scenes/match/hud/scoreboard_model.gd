# What the scoreboard shows (issue #27). The Scoreboard fills it from Events
# and the MatchClock; tests drive it directly.
class_name ScoreboardModel
extends RefCounted

## Something shown changed.
signal changed

var scores: Array[int] = [0, 0]
var timeouts_left: Array[int] = [0, 0]
## Each team's style points this game, in the ticker's display points (#545).
var style_points: Array[float] = [0.0, 0.0]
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
## Overtime is being played (the rules, #123): the board says OT.
var overtime := false
## No game clock: "First to X" and overtime (MatchRules.is_untimed()).
var untimed := false
## The target of a "First to X" game; 0 in a timed game.
var first_to_points := 0


func set_scores(score_0: int, score_1: int) -> void:
	if scores[0] == score_0 and scores[1] == score_1:
		return
	scores = [score_0, score_1]
	changed.emit()


## Adds style points to a team's total. Zero or less and unknown teams are ignored.
func add_style_points(team: int, points: float) -> void:
	if team < 0 or team > 1 or points <= 0.0:
		return
	style_points[team] += points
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
	var same := p_quarter == quarter and _whole(p_game_sec) == _whole(game_clock_sec) \
		and _whole(p_play_sec) == _whole(play_clock_sec)
	quarter = p_quarter
	game_clock_sec = p_game_sec
	play_clock_sec = p_play_sec
	if not same:
		changed.emit()


## Whole seconds as shown (rounded up, like HudFormat).
static func _whole(sec: float) -> int:
	return ceili(maxf(sec, 0.0) - 0.0001)


## Game length mode from the rules (#140). Signals only when something changed.
func set_game_mode(p_overtime: bool, p_untimed: bool, p_first_to_points: int) -> void:
	if overtime == p_overtime and untimed == p_untimed and first_to_points == p_first_to_points:
		return
	overtime = p_overtime
	untimed = p_untimed
	first_to_points = p_first_to_points
	changed.emit()
