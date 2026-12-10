## The user's franchise records, independent of scenes and save I/O.
class_name FranchiseRecords
extends RefCounted

const PASSING_YARDS := "passing_yards"
const RUSHING_YARDS := "rushing_yards"
const PASSING_TOUCHDOWNS := "passing_touchdowns"
const TOUCHDOWNS := "touchdowns"
const SACKS := "sacks"
const INTERCEPTIONS := "interceptions"
const WIN_MARGIN := "win_margin"

const PLAYER_STATS := {
	PASSING_YARDS: [MatchStats.PASS_YD],
	RUSHING_YARDS: [MatchStats.RUSH_YD],
	PASSING_TOUCHDOWNS: [MatchStats.PASS_TD],
	# TDs scored by the player. Passing TDs have their own record.
	TOUCHDOWNS: [MatchStats.RUSH_TD, MatchStats.REC_TD, MatchStats.DEF_TD],
	SACKS: [MatchStats.SACK],
	INTERCEPTIONS: [MatchStats.INTERCEPTION],
}

var _game_records: Dictionary = {}
var _season_records: Dictionary = {}
var _seasons: Dictionary = {}
var _career_players: Dictionary = {}
var _career_records: Dictionary = {}


## Records one game for the user's team. Simmed games can supply a score margin
## with null stats. The same game ID can be used again in a later season.
func record_game_stats(season: int, game_id: int, stats: MatchStats, team: int,
		roster: Array[FranchisePlayer], win_margin: int) -> bool:
	if season < 1 or game_id < 0 or team < 0 or team >= MatchStats.TEAM_COUNT:
		return false
	var season_key := str(season)
	var entry: Dictionary = _seasons.get(season_key, {
		"players": {}, "leaders": {}, "games": {}, "committed": false,
	})
	var games: Dictionary = entry["games"]
	var game_key := str(game_id)
	if entry["committed"] or games.has(game_key):
		return false
	_seasons[season_key] = entry
	games[game_key] = true

	var players: Dictionary = entry["players"]
	if stats != null:
		for stats_key in stats.get_player_keys():
			var slot := MatchStats.key_slot(stats_key)
			if MatchStats.key_team(stats_key) != team or slot >= roster.size() or roster[slot] == null:
				continue
			var player := roster[slot]
			var name := player.display_name()
			var key := _player_key(name, player.jersey)
			var line := stats.get_line(team, slot)
			for metric in PLAYER_STATS:
				var value := 0
				for stat in PLAYER_STATS[metric]:
					value += int(line.get(stat, 0))
				if value == 0:
					continue
				_set_record(_game_records, metric, _result(value, name, player.jersey, season, game_id))
				_add_total(players, key, name, player.jersey, metric, value)
				_add_total(_career_players, key, name, player.jersey, metric, value)
		_update_leaders(entry["leaders"], players, season)
		_update_leaders(_career_records, _career_players, 0)

	# A margin is one game, including when shown among the season leaders.
	# Draws and losses never earn a biggest win record.
	var margin := _result(win_margin, "", -1, season, game_id)
	_set_record(_game_records, WIN_MARGIN, margin)
	_set_record(entry["leaders"], WIN_MARGIN, margin)
	return true


## Freezes this season's leaders and compares them to earlier seasons.
func commit_season_leaders(season: int) -> Dictionary:
	var entry: Dictionary = _seasons.get(str(season), {})
	if entry.is_empty():
		return {}
	if not entry["committed"]:
		entry["committed"] = true
		var leaders: Dictionary = entry["leaders"]
		for metric in leaders:
			_set_record(_season_records, metric, leaders[metric])
	return season_leaders(season)


func game_records() -> Dictionary:
	return _game_records.duplicate(true)


func season_records() -> Dictionary:
	return _season_records.duplicate(true)


func season_leaders(season: int) -> Dictionary:
	var entry: Dictionary = _seasons.get(str(season), {})
	return (entry.get("leaders", {}) as Dictionary).duplicate(true)


func career_records() -> Dictionary:
	return _career_records.duplicate(true)


func career_totals(name: String, jersey: int) -> Dictionary:
	var player: Dictionary = _career_players.get(_player_key(name, jersey), {})
	return (player.get("totals", {}) as Dictionary).duplicate()


func to_dict() -> Dictionary:
	return {
		"game_records": _game_records.duplicate(true),
		"season_records": _season_records.duplicate(true),
		"seasons": _seasons.duplicate(true),
		"career_players": _career_players.duplicate(true),
		"career_records": _career_records.duplicate(true),
	}


static func from_dict(data: Dictionary) -> FranchiseRecords:
	var records := FranchiseRecords.new()
	records._game_records = _read_dictionary(data.get("game_records"))
	records._season_records = _read_dictionary(data.get("season_records"))
	records._seasons = _read_dictionary(data.get("seasons"))
	records._career_players = _read_dictionary(data.get("career_players"))
	records._career_records = _read_dictionary(data.get("career_records"))
	return records


static func _player_key(name: String, jersey: int) -> String:
	return JSON.stringify([name, jersey])


static func _result(value: int, name: String, jersey: int, season: int, game_id: int) -> Dictionary:
	var entry := {"value": value}
	if jersey >= 0:
		entry["name"] = name
		entry["jersey"] = jersey
	if season > 0:
		entry["season"] = season
	if game_id >= 0:
		entry["game_id"] = game_id
	return entry


static func _add_total(players: Dictionary, key: String, name: String, jersey: int,
		metric: String, value: int) -> void:
	var player: Dictionary = players.get(key, {"name": name, "jersey": jersey, "totals": {}})
	players[key] = player
	var totals: Dictionary = player["totals"]
	totals[metric] = int(totals.get(metric, 0)) + value


static func _set_record(records: Dictionary, metric: String, candidate: Dictionary) -> void:
	var previous: Dictionary = records.get(metric, {})
	if int(candidate["value"]) > int(previous.get("value", 0)):
		records[metric] = candidate


## Reevaluates current totals, since a negative yardage game can drop a leader.
## Ties favor the incumbent, then a stable name-and-jersey key among new leaders.
static func _update_leaders(leaders: Dictionary, players: Dictionary, season: int) -> void:
	var keys := players.keys()
	keys.sort()
	for metric in PLAYER_STATS:
		var previous: Dictionary = leaders.get(metric, {})
		leaders.erase(metric)
		if not previous.is_empty():
			var player: Dictionary = players.get(_player_key(previous["name"], previous["jersey"]), {})
			if not player.is_empty():
				_consider_total(leaders, metric, player, season)
		for key in keys:
			_consider_total(leaders, metric, players[key], season)


static func _consider_total(leaders: Dictionary, metric: String, player: Dictionary, season: int) -> void:
	var value := int((player["totals"] as Dictionary).get(metric, 0))
	_set_record(leaders, metric, _result(value, player["name"], player["jersey"], season, -1))


## Godot JSON reads numbers as floats. Restore the integer counters at the boundary.
static func _read_dictionary(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for key in value:
			var item: Variant = value[key]
			if item is Dictionary:
				out[str(key)] = _read_dictionary(item)
			elif item is float:
				out[str(key)] = int(item)
			else:
				out[str(key)] = item
	return out
