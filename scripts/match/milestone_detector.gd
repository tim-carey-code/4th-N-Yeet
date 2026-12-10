# Post-game arcade milestone badges (issue #358): Century Passer / Rusher /
# Receiver, Hat Trick, Pick Six and Shutout. A pure RefCounted check of the
# finished game's MatchStats and final scores: it reads them and changes nothing
# (no Match, no MatchStats side effects), so the end screen can call it freely.
#
# A player is a (team, slot) pair as in MatchStats. A team badge (Shutout) has
# slot -1, listed first within its team. The result is deterministic: sorted by team, then slot, then badge.
# Titles go through the HUD translation keys (HUD_BADGE_*).
class_name MilestoneDetector
extends RefCounted

enum Badge { CENTURY_PASSER, CENTURY_RUSHER, CENTURY_RECEIVER, HAT_TRICK, PICK_SIX, SHUTOUT }

## Translation key per badge, in Badge order.
const TITLE_KEYS: Array[StringName] = [
	&"HUD_BADGE_CENTURY_PASSER", &"HUD_BADGE_CENTURY_RUSHER", &"HUD_BADGE_CENTURY_RECEIVER",
	&"HUD_BADGE_HAT_TRICK", &"HUD_BADGE_PICK_SIX", &"HUD_BADGE_SHUTOUT",
]
## Slot of a team badge.
const TEAM_SLOT := -1

var tuning: MilestoneTuning = preload("res://data/match/milestone_tuning.tres")


## The badges earned: an Array of {"badge", "team", "slot", "title_key"}.
## `scores` is the final score per team, indexed by team (empty: no Shutout).
func evaluate(stats: MatchStats, scores: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if stats == null or tuning == null:
		return out
	for key: int in stats.get_player_keys():
		var team := MatchStats.key_team(key)
		var slot := MatchStats.key_slot(key)
		var line := stats.get_line(team, slot)
		for badge: int in _player_badges(line):
			out.append(_entry(badge, team, slot))
	for team in MatchStats.TEAM_COUNT:
		if _is_shutout(team, scores):
			out.append(_entry(Badge.SHUTOUT, team, TEAM_SLOT))
	out.sort_custom(_before)
	return out


## The badges one player earned, from a stat line, in Badge order.
func _player_badges(line: Dictionary) -> Array[int]:
	var badges: Array[int] = []
	if _n(line, MatchStats.PASS_YD) >= tuning.century_pass_yd:
		badges.append(Badge.CENTURY_PASSER)
	if _n(line, MatchStats.RUSH_YD) >= tuning.century_rush_yd:
		badges.append(Badge.CENTURY_RUSHER)
	if _n(line, MatchStats.REC_YD) >= tuning.century_rec_yd:
		badges.append(Badge.CENTURY_RECEIVER)
	var tds := _n(line, MatchStats.PASS_TD) + _n(line, MatchStats.RUSH_TD) \
			+ _n(line, MatchStats.REC_TD) + _n(line, MatchStats.DEF_TD)
	if tds >= tuning.hat_trick_tds:
		badges.append(Badge.HAT_TRICK)
	# The stats record a return touchdown as def_td; with an interception from
	# the same player it is read as a pick six.
	if _n(line, MatchStats.DEF_TD) >= tuning.pick_six_def_tds \
			and _n(line, MatchStats.INTERCEPTION) >= tuning.pick_six_ints:
		badges.append(Badge.PICK_SIX)
	return badges


## A shutout: the other team scored nothing and this team scored. A scoreless
## game is nobody's shutout.
func _is_shutout(team: int, scores: Array) -> bool:
	if scores.size() < MatchStats.TEAM_COUNT:
		return false
	var other := 1 - team
	return int(scores[other]) == 0 and int(scores[team]) > 0


## Translated title of a badge entry, for the end screen.
static func title_of(entry: Dictionary) -> String:
	return String(TranslationServer.translate(entry["title_key"]))


static func _entry(badge: int, team: int, slot: int) -> Dictionary:
	return {"badge": badge, "team": team, "slot": slot, "title_key": TITLE_KEYS[badge]}


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a["team"] != b["team"]:
		return a["team"] < b["team"]
	if a["slot"] != b["slot"]:
		return a["slot"] < b["slot"]
	return a["badge"] < b["badge"]


static func _n(line: Dictionary, stat: StringName) -> int:
	return int(line.get(stat, 0))
