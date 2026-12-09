# Per-team and per-player match statistics and the Player of the Game pick
# (issue #170, docs/gdd/09 and 11). A plain RefCounted: no nodes, no signals.
# MatchStatsFeed (match_stats_feed.gd) listens to the match and calls record().
#
# A player is a (team, slot) pair, the slot being the roster index, so 7v7 and
# 11v11 both work and nothing here knows a team size. Stats are plain counters
# named by the STAT_* constants. Everything is deterministic: the Player of the
# Game tie-break is fewer slots first (team 0 before team 1, low slot first).
class_name MatchStats
extends RefCounted

const PASS_ATT := &"pass_att"
const PASS_COMP := &"pass_comp"
const PASS_YD := &"pass_yd"
const PASS_TD := &"pass_td"
const PASS_INT := &"pass_int"
const RUSH_ATT := &"rush_att"
const RUSH_YD := &"rush_yd"
const RUSH_TD := &"rush_td"
const REC := &"rec"
const REC_YD := &"rec_yd"
const REC_TD := &"rec_td"
const WALL_CATCH := &"wall_catch"
const TACKLE := &"tackle"
const SACK := &"sack"
const FORCED_FUMBLE := &"forced_fumble"
const INTERCEPTION := &"interception"
## A tackler put the carrier down with a big hit (live box score, #298).
const BIG_HIT := &"big_hit"
## A touchdown scored on a return (interception or fumble), not a run or catch.
const DEF_TD := &"def_td"

const TEAM_COUNT := 2

var tuning: MatchStatsTuning = preload("res://data/match/match_stats_tuning.tres")

## player key (team * KEY_STRIDE + slot) -> {stat name -> count}
var _lines: Dictionary = {}

const KEY_STRIDE := 100


static func player_key(team: int, slot: int) -> int:
	return team * KEY_STRIDE + slot


static func key_team(key: int) -> int:
	return key / KEY_STRIDE


static func key_slot(key: int) -> int:
	return key % KEY_STRIDE


## Adds amount to a player's stat. Ignores teams outside 0 and 1 and negative slots.
func record(team: int, slot: int, stat: StringName, amount: int = 1) -> void:
	if team < 0 or team >= TEAM_COUNT or slot < 0 or slot >= KEY_STRIDE:
		return
	var key := player_key(team, slot)
	var line: Dictionary = _lines.get(key, {})
	line[stat] = int(line.get(stat, 0)) + amount
	_lines[key] = line


## Forgets everything (a rematch starts from zero).
func reset() -> void:
	_lines.clear()


func is_empty() -> bool:
	return _lines.is_empty()


## A player's stats, name -> count (a copy; empty if the player did nothing).
func get_line(team: int, slot: int) -> Dictionary:
	return (_lines.get(player_key(team, slot), {}) as Dictionary).duplicate()


## Player keys that have any stat, sorted (team, then slot).
func get_player_keys() -> Array[int]:
	var keys: Array[int] = []
	for k: Variant in _lines.keys():
		keys.append(int(k))
	keys.sort()
	return keys


## One stat summed over a team's players.
func team_total(team: int, stat: StringName) -> int:
	var total := 0
	for k: int in get_player_keys():
		if key_team(k) == team:
			total += int((_lines[k] as Dictionary).get(stat, 0))
	return total


func team_pass_yd(team: int) -> int:
	return team_total(team, PASS_YD)


func team_rush_yd(team: int) -> int:
	return team_total(team, RUSH_YD)


func team_total_yd(team: int) -> int:
	return team_pass_yd(team) + team_rush_yd(team)


## Passes the team threw that the other team caught.
func team_turnovers(team: int) -> int:
	return team_total(team, PASS_INT)


## Player of the Game points for one player line (tuning weights).
func points_for(team: int, slot: int) -> float:
	var l := get_line(team, slot)
	var t := tuning
	var p := 0.0
	p += t.points_per_pass_yd * _n(l, PASS_YD)
	p += t.points_per_rec_yd * _n(l, REC_YD)
	p += t.points_per_rush_yd * _n(l, RUSH_YD)
	p += t.points_per_completion * _n(l, PASS_COMP)
	p += t.points_per_touchdown * (_n(l, PASS_TD) + _n(l, RUSH_TD) + _n(l, REC_TD) + _n(l, DEF_TD))
	p += t.points_per_catch * _n(l, REC)
	p += t.points_per_wall_catch * _n(l, WALL_CATCH)
	p += t.points_per_tackle * _n(l, TACKLE)
	p += t.points_per_sack * _n(l, SACK)
	p += t.points_per_forced_fumble * _n(l, FORCED_FUMBLE)
	p += t.points_per_interception * _n(l, INTERCEPTION)
	p -= t.points_per_int_thrown * _n(l, PASS_INT)
	return p


## The Player of the Game: {"team", "slot", "points"}, or an empty dictionary if
## nobody has any stats. winning_team is 0 or 1, or -1 for a tie (then both
## teams compete). Highest points wins; a tie goes to the lower team, then the
## lower slot, so the pick never changes between runs.
func player_of_the_game(winning_team: int = -1) -> Dictionary:
	var best: Dictionary = {}
	for k: int in get_player_keys():
		var team := key_team(k)
		if tuning.winner_only and winning_team >= 0 and team != winning_team:
			continue
		var pts := points_for(team, key_slot(k))
		if best.is_empty() or pts > float(best["points"]) + 0.000001:
			best = {"team": team, "slot": key_slot(k), "points": pts}
	if best.is_empty() and winning_team >= 0 and tuning.winner_only:
		return player_of_the_game(-1)
	return best


static func _n(line: Dictionary, stat: StringName) -> int:
	return int(line.get(stat, 0))
