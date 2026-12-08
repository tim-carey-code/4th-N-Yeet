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


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
