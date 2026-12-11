# Adaptive play-calling memory for CoachAI (issue #341).
# Pure RefCounted, deterministic, and bounded:
# - Tracks opponent play-name spam inside a sliding window so repeated calls of
#   the exact same play amplify the counter signal beyond raw category shares.
# - Tracks the coach's own called plays and their outcomes (yards gained,
#   turnovers, defensive stops) to penalize stuffed plays, reward effective
#   ones, and dampen back-to-back self-repetition.
class_name CoachMemory
extends RefCounted

## Recent opponent play ids (bounded by window_size).
var _opp_plays: Array[StringName] = []
## Recent opponent categories paired with _opp_plays.
var _opp_categories: Array[Play.Category] = []
## Recent opponent wall-play flags paired with _opp_plays.
var _opp_wall_plays: Array[bool] = []
## Recent opponent QB-run/scramble flags paired with _opp_plays.
var _opp_qb_runs: Array[bool] = []
## Recent own play ids (bounded by window_size).
var _own_plays: Array[StringName] = []
## play_id -> {calls: int, total_score: float} for own play efficiency.
var _own_stats: Dictionary = {}


func reset() -> void:
	_opp_plays.clear()
	_opp_categories.clear()
	_opp_wall_plays.clear()
	_opp_qb_runs.clear()
	_own_plays.clear()
	_own_stats.clear()


func record_opponent_play(play: Play, window_size: int) -> void:
	if play == null or window_size <= 0:
		return
	var id := _play_id(play)
	_opp_plays.append(id)
	_opp_categories.append(play.category)
	_opp_wall_plays.append(play.wall_play)
	_opp_qb_runs.append(play.category == Play.Category.RUN and _is_qb_run_name(play.display_name))
	while _opp_plays.size() > window_size:
		_opp_plays.pop_front()
		_opp_categories.pop_front()
		_opp_wall_plays.pop_front()
		_opp_qb_runs.pop_front()


## Records an own play's outcome. For offense, pass yards gained (turnover adds
## a heavy negative penalty); for defense, pass -yards_allowed (or +bonus on
## turnover/stop). Keeps running average per play id.
func record_own_result(play: Play, yards_delta: float, turnover: bool, window_size: int) -> void:
	if play == null or window_size <= 0:
		return
	var id := _play_id(play)
	_own_plays.append(id)
	while _own_plays.size() > window_size:
		_own_plays.pop_front()
	var impact := clampf(yards_delta / 10.0, -1.0, 1.5)
	if turnover:
		impact = -1.5 if play.is_offense() else 1.5
	var entry: Dictionary = _own_stats.get(id, {"calls": 0, "total": 0.0})
	entry["calls"] = int(entry["calls"]) + 1
	entry["total"] = float(entry["total"]) + impact
	_own_stats[id] = entry


## Spam intensity (0.0 to 1.0) for a given opponent category: measures how
## heavily the opponent is repeating the *same* play within that category.
## 0 when the opponent has fewer than 2 calls of any single play in category.
func opponent_spam_score(category: Play.Category) -> float:
	if _opp_plays.size() < 2:
		return 0.0
	var counts: Dictionary = {}
	var max_repeat := 0
	for i in _opp_plays.size():
		if _opp_categories[i] != category:
			continue
		var id := _opp_plays[i]
		var c := int(counts.get(id, 0)) + 1
		counts[id] = c
		if c > max_repeat:
			max_repeat = c
	if max_repeat < 2:
		return 0.0
	return clampf(float(max_repeat - 1) / float(maxi(_opp_plays.size() - 1, 1)), 0.0, 1.0)


## Share (0.0 to 1.0) of recent opponent calls that were wall plays.
func wall_play_share() -> float:
	if _opp_wall_plays.is_empty():
		return 0.0
	var count := 0
	for is_wall: bool in _opp_wall_plays:
		if is_wall:
			count += 1
	return float(count) / float(_opp_wall_plays.size())


## Share (0.0 to 1.0) of recent opponent calls that were QB run/scramble plays.
func qb_run_share() -> float:
	if _opp_qb_runs.is_empty():
		return 0.0
	var count := 0
	for is_qb_run: bool in _opp_qb_runs:
		if is_qb_run:
			count += 1
	return float(count) / float(_opp_qb_runs.size())


## Average efficiency of calling `play` so far, clamped to [-1.0, 1.0]. 0 if unseen.
func own_efficiency(play: Play) -> float:
	if play == null:
		return 0.0
	var id := _play_id(play)
	if not _own_stats.has(id):
		return 0.0
	var entry: Dictionary = _own_stats[id]
	var calls := int(entry["calls"])
	if calls <= 0:
		return 0.0
	return clampf(float(entry["total"]) / float(calls), -1.0, 1.0)


## Share (0.0 to 1.0) of recent own calls that were this exact play (repetition fatigue).
func own_repetition_share(play: Play) -> float:
	if play == null or _own_plays.is_empty():
		return 0.0
	var id := _play_id(play)
	var count := 0
	for seen in _own_plays:
		if seen == id:
			count += 1
	return float(count) / float(_own_plays.size())


## Net adaptive adjustment for calling `play`: combines own efficiency,
## self-repetition fatigue, and (when defending/countering) opponent spam boost.
func adjustment_for(play: Play, spam_bonus_scale: float, repeat_penalty_scale: float) -> float:
	if play == null:
		return 0.0
	var eff := own_efficiency(play)
	var fatigue := own_repetition_share(play) * repeat_penalty_scale
	var spam := _spam_counter(play) * spam_bonus_scale
	return eff + spam - fatigue


func _spam_counter(play: Play) -> float:
	if play.wall_play and not play.is_offense():
		return maxf(opponent_spam_score(Play.Category.DEEP), wall_play_share())
	if not play.is_offense() and _is_spy_name(play.display_name):
		return maxf(opponent_spam_score(Play.Category.DEEP),
				maxf(opponent_spam_score(Play.Category.SHORT), qb_run_share()))
	match play.category:
		Play.Category.MAN:
			return opponent_spam_score(Play.Category.SHORT)
		Play.Category.ZONE:
			return maxf(opponent_spam_score(Play.Category.DEEP), opponent_spam_score(Play.Category.TRICK))
		Play.Category.BLITZ:
			return opponent_spam_score(Play.Category.RUN)
		Play.Category.SPECIAL:
			return opponent_spam_score(Play.Category.DEEP)
		Play.Category.RUN:
			return maxf(opponent_spam_score(Play.Category.ZONE), opponent_spam_score(Play.Category.SPECIAL))
		Play.Category.SHORT:
			return opponent_spam_score(Play.Category.BLITZ)
		Play.Category.DEEP:
			return opponent_spam_score(Play.Category.MAN)
		Play.Category.TRICK:
			return maxf(opponent_spam_score(Play.Category.BLITZ), opponent_spam_score(Play.Category.MAN))
	return 0.0


static func _is_qb_run_name(name_str: String) -> bool:
	var lower := name_str.to_lower()
	return lower.contains("qb") or lower.contains("scramble")


static func _is_spy_name(name_str: String) -> bool:
	var lower := name_str.to_lower()
	return lower.contains("spy") or lower.contains("contain")


static func _play_id(play: Play) -> StringName:
	if play.display_name != "":
		return StringName(play.display_name)
	if play.resource_path != "":
		return StringName(play.resource_path)
	return StringName("cat_%d" % play.category)
