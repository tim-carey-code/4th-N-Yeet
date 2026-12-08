# One Franchise run (issue #181, docs/gdd/09), node-free. A season goes:
#   PRESEASON: one game against a random league team (XP, not in the standings),
#   REGULAR:   a round robin, one game against every team,
#   PLAYOFFS:  the top playoff_teams by the standings, semifinals then the
#              championship (no ties),
#   OFFSEASON: the user's roster ages, grows, declines and retires; Heat rises,
# then the next season starts. The caller plays the games (the match scene for
# the user's games, a sim or a quick result for the others) and reports each one
# with record_result(); advance() moves to the next phase when the current one is
# done. Everything is seeded and JSON-safe (to_dict / from_dict) for saves.
#
# Heat (GDD 09): d runs from d_start to d_end over the season's ramp_games games
# (7 regular + 2 playoff), the preseason game at d_start. Each new season adds the
# difficulty levels' season_step to both ends, capped at d_max. Opponent ratings
# rise by +1 every opponent_bonus_every_games games.
class_name FranchiseState
extends RefCounted

enum Phase { PRESEASON, REGULAR, PLAYOFFS, OFFSEASON }

var tuning: FranchiseTuning
var team_ids: Array[String] = []
var user_team: String = ""
## Difficulty level id the run was started on (e.g. "pro").
var difficulty_id: String = ""
var seed_value: int = 0
var season: int = 1
var phase: Phase = Phase.PRESEASON
## This season's games: the preseason game, the regular season, then the
## playoff games once they are known (see FranchiseSchedule).
var games: Array[Dictionary] = []
## Playoff seeds, best first. Empty before the playoffs.
var seeds: Array[String] = []
var champion: String = ""
var progress := FranchiseProgression.TeamProgress.new()
var roster: Array[FranchisePlayer] = []
## Names of the players who retired at the last offseason.
var last_retired: Array[String] = []
var d_start: float = 0.0
var d_end: float = 0.0


## A new franchise. Returns null (and pushes errors) if the inputs don't fit the
## tuning: team count, user team, roster or difficulty.
static func create(p_tuning: FranchiseTuning, p_team_ids: Array[String], p_user_team: String,
		user_roster: TeamRoster, p_difficulty_id: String, p_seed: int) -> FranchiseState:
	var problems := p_tuning.validate() if p_tuning != null else PackedStringArray(["no tuning"])
	if p_tuning != null:
		if p_team_ids.size() != p_tuning.league_size:
			problems.append("the league needs %d teams, got %d" % [p_tuning.league_size, p_team_ids.size()])
		if not p_team_ids.has(p_user_team):
			problems.append("user team %s is not in the league" % p_user_team)
		if not p_tuning.season_one_d_start.has(p_difficulty_id):
			problems.append("no season-one Heat for difficulty %s" % p_difficulty_id)
	if user_roster == null or user_roster.players.is_empty():
		problems.append("the user team has no roster")
	var unique := {}
	for t in p_team_ids:
		unique[t] = true
	if unique.size() != p_team_ids.size():
		problems.append("team ids must be unique")
	if not problems.is_empty():
		for e in problems:
			push_error("FranchiseState: %s" % e)
		return null
	var s := FranchiseState.new()
	s.tuning = p_tuning
	s.team_ids = p_team_ids.duplicate()
	s.user_team = p_user_team
	s.difficulty_id = p_difficulty_id
	s.seed_value = p_seed
	var rng := s._rng("roster")
	for pd in user_roster.players:
		s.roster.append(FranchisePlayer.from_player_data(pd, rng, p_tuning))
	s.d_start = float(p_tuning.season_one_d_start[p_difficulty_id])
	s.d_end = minf(s.d_start + p_tuning.season_d_span, p_tuning.difficulty_levels.d_max)
	s._start_season()
	return s


## The games of the current phase not played yet.
func pending_games() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in games:
		if not g["played"] and _kind_in_phase(g["kind"]):
			out.append(g)
	return out


func game(id: int) -> Dictionary:
	for g in games:
		if int(g["id"]) == id:
			return g
	return {}


## Reports a game's final score. stats are the user team's numbers for XP
## ({ "touchdowns", "style_points", "challenges" }) and only count when the user
## played. Returns false, and changes nothing, for an unknown or played game, a
## game outside the current phase, negative points, or a tie where none is
## allowed (playoffs).
func record_result(id: int, home_pts: int, away_pts: int, stats: Dictionary = {}) -> bool:
	var g := game(id)
	if g.is_empty() or g["played"] or not _kind_in_phase(g["kind"]):
		return false
	if home_pts < 0 or away_pts < 0:
		return false
	if home_pts == away_pts and (g["kind"] == FranchiseSchedule.SEMIFINAL or g["kind"] == FranchiseSchedule.CHAMPIONSHIP):
		return false
	g["played"] = true
	g["home_pts"] = home_pts
	g["away_pts"] = away_pts
	if g["home"] == user_team or g["away"] == user_team:
		var user_pts := home_pts if g["home"] == user_team else away_pts
		var opp_pts := away_pts if g["home"] == user_team else home_pts
		var xp := FranchiseProgression.game_xp(signi(user_pts - opp_pts), g["kind"], stats, tuning)
		FranchiseProgression.add_xp(progress, xp, tuning)
	if g["kind"] == FranchiseSchedule.SEMIFINAL:
		_maybe_add_championship()
	elif g["kind"] == FranchiseSchedule.CHAMPIONSHIP:
		champion = FranchiseSchedule.winner(g)
	return true


## Moves to the next phase when the current one is done. Returns false, and
## changes nothing, while games are still to play.
func advance() -> bool:
	if not pending_games().is_empty():
		return false
	match phase:
		Phase.PRESEASON:
			phase = Phase.REGULAR
		Phase.REGULAR:
			seeds.clear()
			var table := standings()
			for i in tuning.playoff_teams:
				seeds.append(table[i]["team"])
			games.append_array(FranchiseSchedule.semifinals(seeds, games.size(), _last_week() + 1))
			phase = Phase.PLAYOFFS
		Phase.PLAYOFFS:
			if champion == "":
				return false
			last_retired.clear()
			for p in FranchiseOffseason.run(roster, _rng("offseason"), tuning):
				last_retired.append(p.display_name())
			var next := DifficultyRamp.next_season(d_start, d_end, tuning.difficulty_levels)
			d_start = next[0]
			d_end = next[1]
			phase = Phase.OFFSEASON
		Phase.OFFSEASON:
			season += 1
			_start_season()
	return true


## Regular-season standings, best first (see FranchiseStandings).
func standings() -> Array[Dictionary]:
	return FranchiseStandings.table(team_ids, games)


## Where a game sits on the season's Heat ramp: 0 for the preseason game and the
## first regular-season game, then one per week; playoff games follow the last
## regular week.
func game_index(g: Dictionary) -> int:
	return maxi(int(g["week"]) - 1, 0)


## Heat (difficulty d, 0..1) for a game of this season.
func heat_d(g: Dictionary) -> float:
	return DifficultyRamp.season_d(d_start, d_end, game_index(g), tuning.ramp_games)


## Overall-rating bonus for the opponents in a game (+1 every few games).
func opponent_rating_bonus(g: Dictionary) -> int:
	return game_index(g) / tuning.opponent_bonus_every_games


func to_dict() -> Dictionary:
	var players: Array = []
	for p in roster:
		players.append(p.to_dict())
	var game_list: Array = []
	for g in games:
		game_list.append(g.duplicate())
	return {
		"team_ids": Array(team_ids),
		"user_team": user_team,
		"difficulty_id": difficulty_id,
		"seed": seed_value,
		"season": season,
		"phase": Phase.keys()[phase],
		"games": game_list,
		"seeds": Array(seeds),
		"champion": champion,
		"progress": progress.to_dict(),
		"roster": players,
		"last_retired": Array(last_retired),
		"d_start": d_start,
		"d_end": d_end,
	}


## A run from to_dict() data. Returns null if the data doesn't fit.
static func from_dict(d: Dictionary, p_tuning: FranchiseTuning) -> FranchiseState:
	var phase_name := str(d.get("phase", ""))
	if p_tuning == null or not Phase.keys().has(phase_name) or not d.has("team_ids") or not d.has("games"):
		push_error("FranchiseState: save data is incomplete")
		return null
	var s := FranchiseState.new()
	s.tuning = p_tuning
	for t in d["team_ids"]:
		s.team_ids.append(str(t))
	s.user_team = str(d.get("user_team", ""))
	s.difficulty_id = str(d.get("difficulty_id", ""))
	s.seed_value = int(d.get("seed", 0))
	s.season = int(d.get("season", 1))
	s.phase = Phase.keys().find(phase_name) as Phase
	for g in d["games"]:
		var game_dict: Dictionary = g
		s.games.append({"id": int(game_dict["id"]), "week": int(game_dict["week"]),
			"kind": str(game_dict["kind"]), "home": str(game_dict["home"]), "away": str(game_dict["away"]),
			"played": bool(game_dict["played"]), "home_pts": int(game_dict["home_pts"]),
			"away_pts": int(game_dict["away_pts"])})
	for t in d.get("seeds", []):
		s.seeds.append(str(t))
	s.champion = str(d.get("champion", ""))
	s.progress = FranchiseProgression.TeamProgress.from_dict(d.get("progress", {}))
	for p in d.get("roster", []):
		s.roster.append(FranchisePlayer.from_dict(p))
	for n in d.get("last_retired", []):
		s.last_retired.append(str(n))
	s.d_start = float(d.get("d_start", 0.0))
	s.d_end = float(d.get("d_end", 0.0))
	return s


func _start_season() -> void:
	games.clear()
	seeds.clear()
	champion = ""
	phase = Phase.PRESEASON
	var rng := _rng("preseason")
	var others := team_ids.filter(func(t: String) -> bool: return t != user_team)
	games.append(FranchiseSchedule.new_game(0, 0, FranchiseSchedule.PRESEASON, user_team,
		others[rng.randi_range(0, others.size() - 1)]))
	for g in FranchiseSchedule.round_robin(team_ids, _rng("schedule").randi()):
		g["id"] = games.size()
		g["week"] = int(g["week"]) + 1
		games.append(g)


func _maybe_add_championship() -> void:
	var winners: Array[String] = []
	for g in games:
		if g["kind"] == FranchiseSchedule.CHAMPIONSHIP:
			return
		if g["kind"] == FranchiseSchedule.SEMIFINAL:
			if not g["played"]:
				return
			winners.append(FranchiseSchedule.winner(g))
	games.append(FranchiseSchedule.championship(winners[0], winners[1], seeds, games.size(), _last_week() + 1))


func _kind_in_phase(kind: String) -> bool:
	match phase:
		Phase.PRESEASON:
			return kind == FranchiseSchedule.PRESEASON
		Phase.REGULAR:
			return kind == FranchiseSchedule.REGULAR
		Phase.PLAYOFFS:
			return kind == FranchiseSchedule.SEMIFINAL or kind == FranchiseSchedule.CHAMPIONSHIP
	return false


func _last_week() -> int:
	var w := 0
	for g in games:
		w = maxi(w, int(g["week"]))
	return w


## A fresh rng for one purpose in this season, from the run's seed, so a loaded
## save carries on exactly as the original would.
func _rng(purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, season, purpose])
	return rng
