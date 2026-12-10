# Pure screen model for the End-of-Game final score screen (issue #121).
# Decides winner vs tie and formats translated strings; tests drive it directly.
class_name EndOfGameModel
extends RefCounted

enum Result { HOME_WIN, AWAY_WIN, TIE }

var score_0: int = 0
var score_1: int = 0
var result: Result = Result.TIE
## Winning team index (0 home, 1 away), or -1 on a tie.
var winner_team: int = -1
## Optional display names; empty falls back to HUD_HOME / HUD_AWAY translations.
var home_name: String = ""
var away_name: String = ""
## Match statistics for the box score and Player of the Game (#170); null shows
## the final score alone.
var stats: MatchStats = null
var _drives: Array[Dictionary] = []

## Most stat pieces shown under the Player of the Game's name.
const MAX_DETAIL_PIECES := 4


## Sets the final score and optional team display names, recomputing the result.
func set_result(p_score_0: int, p_score_1: int, p_home_name: String = "", p_away_name: String = "") -> void:
	score_0 = p_score_0
	score_1 = p_score_1
	home_name = p_home_name
	away_name = p_away_name
	if score_0 > score_1:
		result = Result.HOME_WIN
		winner_team = 0
	elif score_1 > score_0:
		result = Result.AWAY_WIN
		winner_team = 1
	else:
		result = Result.TIE
		winner_team = -1


## Sets the stats to show (see MatchStats). Pass null to hide the box score.
func set_stats(p_stats: MatchStats) -> void:
	stats = p_stats


func set_drives(drives: Array[Dictionary]) -> void:
	_drives = drives.duplicate(true)


func get_badge_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	for badge: Dictionary in MilestoneDetector.new().evaluate(stats, [score_0, score_1]):
		var team := int(badge["team"])
		var slot := int(badge["slot"])
		var recipient := player_label(team, slot) if slot != MilestoneDetector.TEAM_SLOT \
				else (get_home_label() if team == 0 else get_away_label())
		rows.append(_t(&"HUD_RECAP_BADGE_FMT").format({
			"recipient": recipient,
			"badge": MilestoneDetector.title_of(badge),
		}))
	return rows


func get_drive_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	for drive: Dictionary in _drives:
		var elapsed := roundi(float(drive["elapsed_s"]))
		rows.append(_t(&"HUD_RECAP_DRIVE_FMT").format({
			"number": drive["drive_number"],
			"team": get_home_label() if int(drive["team"]) == 0 else get_away_label(),
			"spot": _t(&"HUD_RECAP_START_YD_FMT").format({"yards": roundi(float(drive["start_yd"]))}),
			"time": "%d:%02d" % [floori(elapsed / 60.0), elapsed % 60],
			"summary": DriveLog.summarize_drive(drive),
		}))
	return rows


## True when there is a box score to show.
func has_stats() -> bool:
	return stats != null and not stats.is_empty()


## Box score rows, one [label, home value, away value] per row, translated.
func get_stat_rows() -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	if stats == null:
		return rows
	rows.append(_row(&"HUD_STAT_TOTAL_YD", str(stats.team_total_yd(0)), str(stats.team_total_yd(1))))
	rows.append(_row(&"HUD_STAT_PASSING", _passing(0), _passing(1)))
	rows.append(_row(&"HUD_STAT_RUSHING_YD", str(stats.team_rush_yd(0)), str(stats.team_rush_yd(1))))
	rows.append(_row(&"HUD_STAT_TACKLES", str(stats.team_total(0, MatchStats.TACKLE)), str(stats.team_total(1, MatchStats.TACKLE))))
	rows.append(_row(&"HUD_STAT_SACKS", str(stats.team_total(0, MatchStats.SACK)), str(stats.team_total(1, MatchStats.SACK))))
	rows.append(_row(&"HUD_STAT_TURNOVERS", str(stats.team_turnovers(0)), str(stats.team_turnovers(1))))
	return rows


## Live box score rows for the pause menu (#298): points first, then the final
## box score rows, then big hits. Shows zeros before anything is recorded.
func get_live_rows() -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	rows.append(_row(&"HUD_STAT_POINTS", str(score_0), str(score_1)))
	if stats == null:
		return rows
	for row: PackedStringArray in get_stat_rows():
		# Short passing line so the narrow pause panel fits beside the menu.
		if row[0] == _t(&"HUD_STAT_PASSING"):
			row = _row(&"HUD_STAT_PASSING", _passing(0, &"HUD_STAT_COMP_ATT_SHORT_FMT"), _passing(1, &"HUD_STAT_COMP_ATT_SHORT_FMT"))
		rows.append(row)
	rows.append(_row(&"HUD_STAT_BIG_HITS", str(stats.team_total(0, MatchStats.BIG_HIT)), str(stats.team_total(1, MatchStats.BIG_HIT))))
	return rows


## The Player of the Game: {"team", "slot", "points"}, or empty when none.
func get_player_of_the_game() -> Dictionary:
	if stats == null:
		return {}
	return stats.player_of_the_game(winner_team)


func get_potg_header() -> String:
	return _t(&"HUD_PLAYER_OF_THE_GAME")


## "HOME #3" for the Player of the Game; empty when there is none.
func get_potg_name() -> String:
	var p := get_player_of_the_game()
	if p.is_empty():
		return ""
	return player_label(int(p["team"]), int(p["slot"]))


## The Player of the Game's best numbers, for example "12/18 PASS 156 YD  2 TD".
func get_potg_detail() -> String:
	var p := get_player_of_the_game()
	if p.is_empty():
		return ""
	var l := stats.get_line(int(p["team"]), int(p["slot"]))
	var pieces := PackedStringArray()
	if _n(l, MatchStats.PASS_ATT) > 0:
		pieces.append(_t(&"HUD_STAT_PASSING_FMT").format({
			"comp": _n(l, MatchStats.PASS_COMP), "att": _n(l, MatchStats.PASS_ATT),
			"yd": _n(l, MatchStats.PASS_YD)}))
	if _n(l, MatchStats.RUSH_ATT) > 0:
		pieces.append(_t(&"HUD_STAT_RUSHING_FMT").format({
			"att": _n(l, MatchStats.RUSH_ATT), "yd": _n(l, MatchStats.RUSH_YD)}))
	if _n(l, MatchStats.REC) > 0:
		pieces.append(_t(&"HUD_STAT_RECEIVING_FMT").format({
			"n": _n(l, MatchStats.REC), "yd": _n(l, MatchStats.REC_YD)}))
	var tds := _n(l, MatchStats.PASS_TD) + _n(l, MatchStats.RUSH_TD) \
			+ _n(l, MatchStats.REC_TD) + _n(l, MatchStats.DEF_TD)
	_add(pieces, &"HUD_STAT_TD_FMT", tds)
	_add(pieces, &"HUD_STAT_WALL_CATCH_FMT", _n(l, MatchStats.WALL_CATCH))
	_add(pieces, &"HUD_STAT_INTERCEPTION_FMT", _n(l, MatchStats.INTERCEPTION))
	_add(pieces, &"HUD_STAT_SACK_FMT", _n(l, MatchStats.SACK))
	_add(pieces, &"HUD_STAT_FORCED_FUMBLE_FMT", _n(l, MatchStats.FORCED_FUMBLE))
	_add(pieces, &"HUD_STAT_TACKLE_FMT", _n(l, MatchStats.TACKLE))
	_add(pieces, &"HUD_STAT_INT_THROWN_FMT", _n(l, MatchStats.PASS_INT))
	var shown := pieces.slice(0, MAX_DETAIL_PIECES)
	return "  ".join(shown)


## "HOME #3": the team's name and the roster slot as a 1-based number.
func player_label(team: int, slot: int) -> String:
	return _t(&"HUD_PLAYER_FMT").format({
		"team": get_home_label() if team == 0 else get_away_label(),
		"num": slot + 1})


func is_tie() -> bool:
	return result == Result.TIE


func get_home_label() -> String:
	return home_name if not home_name.is_empty() else _t(&"HUD_HOME")


func get_away_label() -> String:
	return away_name if not away_name.is_empty() else _t(&"HUD_AWAY")


func get_title() -> String:
	return _t(&"HUD_FINAL")


## Translated winner banner ("HOME WINS!") or tie banner ("TIE GAME").
func get_headline() -> String:
	match result:
		Result.HOME_WIN:
			return _t(&"HUD_TEAM_WINS_FMT").format({"team": get_home_label()})
		Result.AWAY_WIN:
			return _t(&"HUD_TEAM_WINS_FMT").format({"team": get_away_label()})
		_:
			return _t(&"HUD_TIE_GAME")


## Translated final score line ("HOME 21  -  14 AWAY").
func get_score_line() -> String:
	return _t(&"HUD_FINAL_SCORE_FMT").format({
		"home": get_home_label(),
		"home_score": score_0,
		"away": get_away_label(),
		"away_score": score_1,
	})


func _passing(team: int, fmt_key: StringName = &"HUD_STAT_COMP_ATT_FMT") -> String:
	return _t(fmt_key).format({
		"comp": stats.team_total(team, MatchStats.PASS_COMP),
		"att": stats.team_total(team, MatchStats.PASS_ATT),
		"yd": stats.team_pass_yd(team)})


func _row(label_key: StringName, home: String, away: String) -> PackedStringArray:
	return PackedStringArray([_t(label_key), home, away])


static func _add(pieces: PackedStringArray, key: StringName, n: int) -> void:
	if n > 0:
		pieces.append(_t(key).format({"n": n}))


static func _n(line: Dictionary, stat: StringName) -> int:
	return int(line.get(stat, 0))


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
