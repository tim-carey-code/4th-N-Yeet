# Evaluates MatchStats to crown the Game MVP and compute arcade superlative
# awards (Air Raid, Ground Pounder, Wrecking Ball, Ballhawk) (issue #345).
# Pure RefCounted and deterministic (ties break by lowest team, then slot).
class_name MatchMvpScorer
extends RefCounted

enum Award { AIR_RAID, GROUND_POUNDER, WRECKING_BALL, BALLHAWK }

const DEFAULT_TUNING := preload("res://data/match/mvp_tuning.tres")

var tuning: MvpTuning


func _init(p_tuning: MvpTuning = DEFAULT_TUNING) -> void:
	tuning = p_tuning if p_tuning != null else DEFAULT_TUNING


## Computes a player's impact score from their MatchStats line.
func score_line(line: Dictionary, on_winning_team := false) -> float:
	if line.is_empty() or tuning == null:
		return 0.0
	var s := 0.0
	s += float(line.get(MatchStats.PASS_YD, 0)) * tuning.pass_yd_weight
	s += float(line.get(MatchStats.PASS_TD, 0)) * tuning.pass_td_weight
	s -= float(line.get(MatchStats.PASS_INT, 0)) * tuning.pass_int_penalty
	s += float(line.get(MatchStats.RUSH_YD, 0)) * tuning.rush_yd_weight
	s += float(line.get(MatchStats.RUSH_TD, 0)) * tuning.rush_td_weight
	s += float(line.get(MatchStats.REC_YD, 0)) * tuning.rec_yd_weight
	s += float(line.get(MatchStats.REC_TD, 0)) * tuning.rec_td_weight
	s += float(line.get(MatchStats.WALL_CATCH, 0)) * tuning.wall_catch_weight
	s += float(line.get(MatchStats.TACKLE, 0)) * tuning.tackle_weight
	s += float(line.get(MatchStats.BIG_HIT, 0)) * tuning.big_hit_weight
	s += float(line.get(MatchStats.SACK, 0)) * tuning.sack_weight
	s += float(line.get(MatchStats.FORCED_FUMBLE, 0)) * tuning.forced_fumble_weight
	s += float(line.get(MatchStats.INTERCEPTION, 0)) * tuning.interception_weight
	s += float(line.get(MatchStats.DEF_TD, 0)) * tuning.def_td_weight
	if on_winning_team and s > 0.0:
		s *= tuning.winner_bonus_scale
	return s


## Returns all players with recorded stats sorted by descending impact score:
## [{team: int, slot: int, score: float}]. `winning_team` = -1 for ties.
func rank_players(stats: MatchStats, winning_team := -1) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	if stats == null:
		return ranked
	for key: int in stats.get_player_keys():
		var team := MatchStats.key_team(key)
		var slot := MatchStats.key_slot(key)
		var line := stats.get_line(team, slot)
		ranked.append({
			"team": team,
			"slot": slot,
			"score": score_line(line, winning_team >= 0 and team == winning_team),
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) > float(b["score"])
		if int(a["team"]) != int(b["team"]):
			return int(a["team"]) < int(b["team"])
		return int(a["slot"]) < int(b["slot"]))
	return ranked


## Returns the top-ranked player dictionary, or {} if stats is empty.
func pick_mvp(stats: MatchStats, winning_team := -1) -> Dictionary:
	var ranked := rank_players(stats, winning_team)
	return ranked[0] if not ranked.is_empty() else {}


## Picks up to 4 arcade superlative awards (Air Raid, Ground Pounder,
## Wrecking Ball, Ballhawk). Each award is omitted if no player posted a > 0 score.
func pick_awards(stats: MatchStats) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if stats == null:
		return out
	for award: Award in [Award.AIR_RAID, Award.GROUND_POUNDER, Award.WRECKING_BALL, Award.BALLHAWK]:
		var best_team := -1
		var best_slot := -1
		var best_val := 0.0
		for key: int in stats.get_player_keys():
			var team := MatchStats.key_team(key)
			var slot := MatchStats.key_slot(key)
			var val := _award_metric(award, stats.get_line(team, slot))
			if val > best_val:
				best_val = val
				best_team = team
				best_slot = slot
		if best_team >= 0:
			out.append({"award": award, "team": best_team, "slot": best_slot, "value": best_val})
	return out


func _award_metric(award: Award, line: Dictionary) -> float:
	match award:
		Award.AIR_RAID:
			return float(line.get(MatchStats.PASS_YD, 0)) \
					+ float(line.get(MatchStats.PASS_TD, 0)) * tuning.award_pass_td_weight \
					+ float(line.get(MatchStats.REC_YD, 0)) \
					+ float(line.get(MatchStats.WALL_CATCH, 0)) * tuning.award_wall_catch_weight
		Award.GROUND_POUNDER:
			return float(line.get(MatchStats.RUSH_YD, 0)) \
					+ float(line.get(MatchStats.RUSH_TD, 0)) * tuning.award_rush_td_weight
		Award.WRECKING_BALL:
			return float(line.get(MatchStats.BIG_HIT, 0)) * tuning.award_big_hit_weight \
					+ float(line.get(MatchStats.SACK, 0)) * tuning.award_sack_weight \
					+ float(line.get(MatchStats.FORCED_FUMBLE, 0)) * tuning.award_forced_fumble_weight \
					+ float(line.get(MatchStats.TACKLE, 0))
		Award.BALLHAWK:
			return float(line.get(MatchStats.INTERCEPTION, 0)) * tuning.award_interception_weight \
					+ float(line.get(MatchStats.DEF_TD, 0)) * tuning.award_def_td_weight
	return 0.0
