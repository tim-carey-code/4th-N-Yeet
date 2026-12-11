# Coach AI v0: situational play calling, opponent tendency tracking, 1-pt/2-pt
# try choice, high-difficulty audibles, and the human's "Coach pick" helper
# (issue #78, docs/gdd/07-ai-play-calling-players-and-difficulty.md).
# Works with any Play array (offense or defense, 7v7 or 11v11).
class_name CoachAI
extends RefCounted

enum TryChoice { RUN, PASS }

const DEFAULT_TUNING := preload("res://data/difficulty/coach_ai_default.tres")

var tuning: CoachAITuning
var _opponent_history: Array[Play.Category] = []
var memory := CoachMemory.new()


func _init(p_tuning: CoachAITuning = DEFAULT_TUNING) -> void:
	tuning = p_tuning


func reset_history() -> void:
	_opponent_history.clear()
	memory.reset()


func get_opponent_history() -> Array[Play.Category]:
	return _opponent_history.duplicate()


## Records an opponent's called play into the bounded tendency window.
## Does nothing when tendency_window is 0 (Rookie difficulty).
func record_opponent_call(play: Play) -> void:
	if play == null:
		return
	record_opponent_category(play.category)
	if tuning != null:
		memory.record_opponent_play(play, tuning.tendency_window)


## Records the outcome of this coach's own called play into adaptive memory (#341).
func record_own_result(play: Play, yards_delta: float, turnover := false) -> void:
	if tuning == null:
		return
	memory.record_own_result(play, yards_delta, turnover, tuning.tendency_window)


## Records an opponent play category into the bounded tendency window.
func record_opponent_category(category: Play.Category) -> void:
	if tuning == null or tuning.tendency_window <= 0:
		return
	_opponent_history.append(category)
	while _opponent_history.size() > tuning.tendency_window:
		_opponent_history.pop_front()


## Share (0.0 to 1.0) of recent opponent calls matching category.
func tendency_share(category: Play.Category) -> float:
	if _opponent_history.is_empty():
		return 0.0
	var count := 0
	for seen: Play.Category in _opponent_history:
		if seen == category:
			count += 1
	return float(count) / float(_opponent_history.size())


## Scale factor (0.0 on Rookie, ~0.5 on Pro, 1.0+ on All-Pro/Legend)
## derived from tendency_window relative to tendency_scale_reference.
func tendency_window_scale() -> float:
	if tuning == null or tuning.tendency_window <= 0 or tuning.tendency_scale_reference <= 0:
		return 0.0
	return clampf(float(tuning.tendency_window) / float(tuning.tendency_scale_reference), 0.0, 1.5)


## Deterministic situational fit score for a play (before counter/random weights).
func situation_fit(play: Play, sit: CoachSituation) -> float:
	if play == null or sit == null or tuning == null:
		return 0.0
	if play.is_offense():
		return _offense_situation_fit(play, sit)
	return _defense_situation_fit(play, sit)


## Counter value of this play against tracked opponent tendencies,
## scaled by tendency_window_scale() (0 on Rookie, mild on Pro, sharp on All-Pro/Legend).
func counter_score(play: Play) -> float:
	if play == null or tuning == null or _opponent_history.is_empty():
		return 0.0
	var scale := tendency_window_scale()
	if scale <= 0.0:
		return 0.0
	var sec := tuning.secondary_counter_scale
	var base := 0.0
	match play.category:
		# Defense countering offense tendencies.
		Play.Category.MAN:
			base = tendency_share(Play.Category.SHORT) + sec * tendency_share(Play.Category.RUN)
		Play.Category.ZONE:
			base = tendency_share(Play.Category.DEEP) + tendency_share(Play.Category.TRICK)
		Play.Category.BLITZ:
			base = tendency_share(Play.Category.RUN) + sec * tendency_share(Play.Category.DEEP)
		Play.Category.SPECIAL:
			base = tendency_share(Play.Category.DEEP)
		# Offense countering defense tendencies.
		Play.Category.RUN:
			base = tendency_share(Play.Category.ZONE) + tendency_share(Play.Category.SPECIAL)
		Play.Category.SHORT:
			base = tendency_share(Play.Category.BLITZ) + sec * tendency_share(Play.Category.MAN)
		Play.Category.DEEP:
			base = tendency_share(Play.Category.MAN) + sec * tendency_share(Play.Category.BLITZ)
		Play.Category.TRICK:
			base = tendency_share(Play.Category.BLITZ) + tendency_share(Play.Category.MAN)
	base += _play_specific_counter_bonus(play)
	return base * scale


func _play_specific_counter_bonus(play: Play) -> float:
	if play.is_offense():
		return 0.0
	var bonus := 0.0
	if play.wall_play:
		bonus += memory.wall_play_share() * tuning.wall_counter_bonus
	if play.category == Play.Category.ZONE and _is_deep_coverage_play(play):
		bonus += tendency_share(Play.Category.DEEP) * tuning.deep_coverage_counter_bonus
	if _is_spy_play(play):
		var scramble_or_pass := clampf(
				memory.qb_run_share() + 0.5 * (tendency_share(Play.Category.SHORT) + tendency_share(Play.Category.DEEP)),
				0.0, 1.0)
		bonus += scramble_or_pass * tuning.spy_counter_bonus
	if play.category == Play.Category.BLITZ or _is_box_look_play(play):
		bonus += tendency_share(Play.Category.RUN) * tuning.run_box_counter_bonus
	return bonus


## Deterministic weighted score: situation_fit * situation_weight +
## counter_score * counter_weight + memory adjustment * memory_weight (#341).
func score_play(play: Play, sit: CoachSituation) -> float:
	if play == null or sit == null or tuning == null:
		return -INF
	var adaptive := (memory.adjustment_for(play, tuning.spam_counter_scale, tuning.repeat_penalty_scale)
			* tuning.memory_weight) if tuning.memory_weight > 0.0 else 0.0
	return situation_fit(play, sit) * tuning.situation_weight \
			+ counter_score(play) * tuning.counter_weight + adaptive


## Scores every non-null play in playbook and returns the highest-scoring pick.
## Pass a seeded RandomNumberGenerator for varied but repeatable calls, or null for pure deterministic scoring.
func pick_play(playbook: Array[Play], sit: CoachSituation, rng: RandomNumberGenerator = null) -> Play:
	if playbook.is_empty() or sit == null or tuning == null:
		return null
	var best: Play = null
	var best_score := -INF
	# A run try forbids forward passes: only run plays, when the playbook has one.
	var runs_only := sit.run_try and _has_offense_run(playbook)
	# A pass try needs a forward pass: only pass plays, when the playbook has one.
	var passes_only := sit.is_try and not sit.run_try and _has_offense_pass(playbook)
	for play: Play in playbook:
		if play == null or (runs_only and not (play.is_offense() and play.category == Play.Category.RUN)):
			continue
		if passes_only and play.is_offense() and not (play.category in Play.PASS_CATEGORIES):
			continue
		var jitter := rng.randf() * tuning.randomness_weight if rng != null else 0.0
		var total := score_play(play, sit) + jitter
		if total > best_score:
			best_score = total
			best = play
	return best


## Fixed medium-skill recommendation for the human "Coach pick" button and
## play-clock auto-pick (GDD 07 / GDD 03). Does not mutate CPU tendency history.
static func coach_pick(playbook: Array[Play], sit: CoachSituation,
		rng: RandomNumberGenerator = null, medium_tuning: CoachAITuning = DEFAULT_TUNING) -> Play:
	var helper := CoachAI.new(medium_tuning)
	return helper.pick_play(playbook, sit, rng)


## Picks a 1-pt RUN try or 2-pt PASS try after a touchdown based on score diff and difficulty.
## sit.score_diff is the caller's score minus opponent's score right after the TD.
## Late in the game (sit.quarter / time_remaining_s against the tuning): tied or trailing
## goes for 2, a lead of protect_lead_margin or more takes the 1. Otherwise score gap only.
func pick_try_type(sit: CoachSituation, rng: RandomNumberGenerator = null) -> TryChoice:
	if sit == null or tuning == null:
		return TryChoice.RUN
	var pass_chance := tuning.try_pass_base_chance
	var late := sit.quarter >= tuning.late_quarter and sit.time_remaining_s <= tuning.late_clock_s
	var trailing_big := sit.score_diff <= -tuning.trail_aggressively_margin
	if (late and sit.score_diff <= 0) or trailing_big:
		pass_chance = tuning.try_pass_late_trailing_chance
	elif late and sit.score_diff >= tuning.protect_lead_margin:
		pass_chance = tuning.try_pass_late_leading_chance
	elif sit.score_diff <= -tuning.try_pass_trailing_min:
		pass_chance = tuning.try_pass_trailing_chance
	elif sit.score_diff > 0:
		pass_chance = tuning.try_pass_leading_chance
	if rng == null:
		return TryChoice.PASS if pass_chance >= 0.5 else TryChoice.RUN
	return TryChoice.PASS if rng.randf() < pass_chance else TryChoice.RUN


## At higher difficulty (audible_enabled), reads the defensive look and switches
## to a hot counter play from playbook when the called play runs into a bad look.
func check_audible(current_play: Play, playbook: Array[Play], sit: CoachSituation) -> Play:
	if current_play == null or sit == null or tuning == null:
		return current_play
	if not tuning.audible_enabled or not current_play.is_offense():
		return current_play
	# Heavy box against a called run -> audible to a quick short pass (e.g., HB Screen / Slant-Flat).
	if current_play.category == Play.Category.RUN and sit.defenders_in_box >= tuning.audible_heavy_box_min:
		var hot_short := _best_in_category(playbook, Play.Category.SHORT, sit)
		if hot_short != null:
			return hot_short
	# Deep 2-high shell against a called deep shot -> audible to a run (or short checkdown).
	if current_play.category == Play.Category.DEEP and sit.deep_safeties >= tuning.audible_deep_shell_min:
		var hot_run := _best_in_category(playbook, Play.Category.RUN, sit)
		if hot_run != null:
			return hot_run
		var hot_short := _best_in_category(playbook, Play.Category.SHORT, sit)
		if hot_short != null:
			return hot_short
	return current_play


func _offense_situation_fit(play: Play, sit: CoachSituation) -> float:
	var cat := play.category
	var score := 0.0
	var is_short := sit.yards_to_go <= tuning.short_yardage_yd
	var is_long := sit.down >= tuning.passing_down and sit.yards_to_go >= tuning.long_yardage_yd
	var in_red_zone := sit.yards_to_goal <= tuning.red_zone_yd
	var backed_up := sit.yards_from_own_goal <= tuning.backed_up_yd
	var late_game := sit.quarter >= tuning.late_quarter and sit.time_remaining_s <= tuning.late_clock_s
	var protecting := late_game and sit.score_diff >= tuning.protect_lead_margin
	var trailing_late := late_game and sit.score_diff < 0
	var trailing_big := sit.score_diff <= -tuning.trail_aggressively_margin
	var desperation := trailing_late or trailing_big

	if cat == Play.Category.TRICK:
		score -= tuning.rare_category_penalty
		if desperation:
			score += tuning.primary_fit_bonus + tuning.desperation_trick_bonus
		elif sit.down >= tuning.fourth_down and is_long:
			score += tuning.primary_fit_bonus
		if sit.down >= tuning.fourth_down and desperation:
			score += tuning.fourth_down_desperation_bonus
		if protecting or backed_up:
			score -= tuning.mismatch_penalty
		return score

	if sit.is_try:
		if cat == Play.Category.RUN or cat == Play.Category.SHORT:
			score += tuning.primary_fit_bonus
		elif cat == Play.Category.DEEP:
			score -= tuning.mismatch_penalty
		return score

	if protecting:
		if cat == Play.Category.RUN:
			score += tuning.primary_fit_bonus + tuning.protect_lead_run_bonus
		elif cat == Play.Category.SHORT:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.DEEP:
			score -= tuning.mismatch_penalty
		return score

	if is_short:
		if cat == Play.Category.RUN:
			score += tuning.primary_fit_bonus
		elif cat == Play.Category.SHORT:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.DEEP:
			score -= tuning.mismatch_penalty
	elif is_long:
		if cat == Play.Category.DEEP:
			score += tuning.primary_fit_bonus
		elif cat == Play.Category.SHORT:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.RUN:
			score -= tuning.mismatch_penalty
	else:
		if cat == Play.Category.SHORT or cat == Play.Category.RUN:
			score += tuning.secondary_fit_bonus

	if in_red_zone:
		if cat == Play.Category.SHORT:
			score += tuning.primary_fit_bonus
		elif cat == Play.Category.RUN:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.DEEP:
			score -= tuning.mismatch_penalty

	if backed_up and (cat == Play.Category.RUN or cat == Play.Category.SHORT):
		score += tuning.secondary_fit_bonus

	if desperation:
		if cat == Play.Category.DEEP:
			score += tuning.primary_fit_bonus + tuning.desperation_deep_bonus
		elif cat == Play.Category.SHORT:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.RUN:
			score -= tuning.mismatch_penalty
		if play.wall_play:
			score += tuning.desperation_wall_bonus
		if sit.down >= tuning.fourth_down and (cat == Play.Category.DEEP or cat == Play.Category.SHORT):
			score += tuning.fourth_down_desperation_bonus

	if sit.down >= tuning.fourth_down and cat == Play.Category.SHORT:
		score += tuning.secondary_fit_bonus

	return score


func _defense_situation_fit(play: Play, sit: CoachSituation) -> float:
	var cat := play.category
	var score := 0.0
	var is_short := sit.yards_to_go <= tuning.short_yardage_yd
	var is_long := sit.down >= tuning.passing_down and sit.yards_to_go >= tuning.long_yardage_yd
	var in_red_zone := sit.yards_to_goal <= tuning.red_zone_yd
	var opp_backed_up := sit.yards_from_own_goal <= tuning.backed_up_yd
	var late_game := sit.quarter >= tuning.late_quarter and sit.time_remaining_s <= tuning.late_clock_s
	var protecting := late_game and sit.score_diff >= tuning.protect_lead_margin

	if cat == Play.Category.SPECIAL:
		score -= tuning.rare_category_penalty

	if protecting:
		if cat == Play.Category.ZONE:
			score += tuning.primary_fit_bonus
			if _is_deep_coverage_play(play):
				score += tuning.protect_lead_coverage_bonus
		elif cat == Play.Category.SPECIAL:
			score += tuning.secondary_fit_bonus + tuning.rare_category_penalty
		elif cat == Play.Category.BLITZ:
			score -= tuning.mismatch_penalty
		return score

	if is_short or in_red_zone or sit.is_try:
		if cat == Play.Category.MAN:
			score += tuning.primary_fit_bonus
		elif cat == Play.Category.BLITZ:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.SPECIAL:
			score -= tuning.mismatch_penalty
	elif is_long:
		if cat == Play.Category.ZONE:
			score += tuning.primary_fit_bonus
		elif cat == Play.Category.SPECIAL:
			score += tuning.secondary_fit_bonus
		elif cat == Play.Category.BLITZ:
			score -= tuning.mismatch_penalty
	else:
		if cat == Play.Category.ZONE or cat == Play.Category.MAN:
			score += tuning.secondary_fit_bonus

	if opp_backed_up and cat == Play.Category.BLITZ:
		score += tuning.primary_fit_bonus

	return score


func _has_offense_run(playbook: Array[Play]) -> bool:
	for play: Play in playbook:
		if play != null and play.is_offense() and play.category == Play.Category.RUN:
			return true
	return false


func _has_offense_pass(playbook: Array[Play]) -> bool:
	for play: Play in playbook:
		if play != null and play.is_offense() and play.category in Play.PASS_CATEGORIES:
			return true
	return false


func _best_in_category(playbook: Array[Play], category: Play.Category, sit: CoachSituation) -> Play:
	var best: Play = null
	var best_score := -INF
	for play: Play in playbook:
		if play == null or play.category != category:
			continue
		var s := score_play(play, sit)
		if s > best_score:
			best_score = s
			best = play
	return best


static func _name_has_any(play: Play, keywords: PackedStringArray) -> bool:
	var lower := play.display_name.to_lower()
	for kw: String in keywords:
		if lower.contains(kw):
			return true
	return false


static func _is_deep_coverage_play(play: Play) -> bool:
	return _name_has_any(play, PackedStringArray(["prevent", "cover 2", "cover_2"]))


static func _is_spy_play(play: Play) -> bool:
	return _name_has_any(play, PackedStringArray(["spy", "contain"]))


static func _is_box_look_play(play: Play) -> bool:
	return _name_has_any(play, PackedStringArray(["goal line", "goal_line", "box"]))
