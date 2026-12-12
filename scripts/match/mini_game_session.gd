# Tracks live scoring, timer/reps, and end-of-round summary for a MiniGameRule
# played inside Match (issue #482).
class_name MiniGameSession
extends RefCounted

signal score_changed(new_score: int, delta: int, reason_key: StringName)
signal rep_completed(reps_done: int, target_reps: int)
signal round_finished(summary: Dictionary)

var rule: MiniGameRule
var score: int = 0
var reps_completed: int = 0
var time_remaining_sec: float = 0.0
var completions: int = 0
var wall_catches: int = 0
var touchdowns: int = 0
var tackles: int = 0
var big_hits: int = 0
var fumbles: int = 0
var sacks: int = 0
var is_finished: bool = false


func _init(p_rule: MiniGameRule = null) -> void:
	rule = p_rule
	start()


func start() -> void:
	score = 0
	reps_completed = 0
	completions = 0
	wall_catches = 0
	touchdowns = 0
	tackles = 0
	big_hits = 0
	fumbles = 0
	sacks = 0
	is_finished = false
	if rule != null and rule.end_condition == MiniGameRule.EndCondition.TIMED:
		time_remaining_sec = rule.duration_sec
	else:
		time_remaining_sec = 0.0


## Advances the round timer while live. Returns true when time runs out and finishes the round.
func advance(delta: float, is_live: bool) -> bool:
	if is_finished or rule == null or not is_live or delta <= 0.0:
		return false
	if rule.end_condition != MiniGameRule.EndCondition.TIMED:
		return false
	time_remaining_sec = maxf(time_remaining_sec - delta, 0.0)
	if time_remaining_sec <= 0.0:
		finish()
		return true
	return false


func record_completion(is_wall_catch: bool = false) -> int:
	if is_finished or rule == null:
		return 0
	completions += 1
	var pts := rule.points_per_completion
	var reason := &"HUD_MINIGAME_EVT_CATCH"
	if is_wall_catch:
		wall_catches += 1
		pts += rule.points_per_wall_catch
		reason = &"HUD_MINIGAME_EVT_WALL_CATCH"
	return _add_score(pts, reason)


func record_touchdown() -> int:
	if is_finished or rule == null:
		return 0
	touchdowns += 1
	return _add_score(rule.points_per_touchdown, &"HUD_MINIGAME_EVT_TD")


func record_tackle(is_big_hit: bool = false) -> int:
	if is_finished or rule == null:
		return 0
	tackles += 1
	var pts := rule.points_per_tackle
	var reason := &"HUD_MINIGAME_EVT_TACKLE"
	if is_big_hit:
		big_hits += 1
		pts += rule.points_per_big_hit
		reason = &"HUD_MINIGAME_EVT_BIG_HIT"
	return _add_score(pts, reason)


func record_fumble() -> int:
	if is_finished or rule == null:
		return 0
	fumbles += 1
	return _add_score(rule.points_per_fumble, &"HUD_MINIGAME_EVT_FUMBLE")


func record_sack() -> int:
	if is_finished or rule == null:
		return 0
	sacks += 1
	return _add_score(rule.points_per_sack, &"HUD_MINIGAME_EVT_SACK")


## Marks one play/rep completed. Returns true if the target rep count was reached.
func complete_rep() -> bool:
	if is_finished or rule == null:
		return false
	reps_completed += 1
	rep_completed.emit(reps_completed, rule.target_reps)
	if rule.end_condition == MiniGameRule.EndCondition.REPS and reps_completed >= rule.target_reps:
		finish()
		return true
	return false


func finish() -> Dictionary:
	if not is_finished:
		is_finished = true
		var out := summary()
		round_finished.emit(out)
		return out
	return summary()


func summary() -> Dictionary:
	var tier := rule.tier_key_for_score(score) if rule != null else &"HUD_MINIGAME_TIER_NONE"
	return {
		"score": score,
		"reps": reps_completed,
		"completions": completions,
		"wall_catches": wall_catches,
		"touchdowns": touchdowns,
		"tackles": tackles,
		"big_hits": big_hits,
		"fumbles": fumbles,
		"sacks": sacks,
		"tier_key": tier,
	}


func _add_score(pts: int, reason_key: StringName) -> int:
	if pts <= 0:
		return 0
	score += pts
	score_changed.emit(score, pts, reason_key)
	return pts
