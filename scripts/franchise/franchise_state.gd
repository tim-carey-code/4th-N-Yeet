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
## One summary per finished season, oldest first (issue #302, see
## FranchiseHistory). Older saves have none.
var history: Array[Dictionary] = []
var records := FranchiseRecords.new()
var progress := FranchiseProgression.TeamProgress.new()
var roster: Array[FranchisePlayer] = []
## Drafted CPU team rosters, keyed by team_id -> Array[FranchisePlayer].
## Filled when the Street Draft ends, updated each offseason and Rookie Draft.
var cpu_rosters: Dictionary = {}
var offense_depth: Dictionary = {}
var defense_depth: Dictionary = {}
## Names of the players who retired at the last offseason.
var last_retired: Array[String] = []
## The preseason Street Draft of season 1 (issue #194). Stays after it is done
## as the draft's history; null only in runs from older saves.
var street_draft: FranchiseDraft.Session = null
## The offseason Rookie Draft, open from the playoffs' end until it is done.
var rookie_draft: FranchiseDraft.Session = null
## The recruit-after-win offer (GDD 09 optional rule): beat a playoff team and
## you may swap one bench player for this one of theirs. Valid until the next
## season starts (or used / declined).
var recruit_team: String = ""
var recruit_player: FranchisePlayer = null
## The Free Agents pool (issue #266): players the user cut, prospects nobody
## drafted and a baseline of low-tier depth players. Anyone here can be signed
## while the roster has room. Aged and retired in the offseason.
var free_agents: Array[FranchisePlayer] = []
var d_start: float = 0.0
var d_end: float = 0.0


## The roster spots that start on the field (roster_cap - bench_spots); the
## remaining bench spots sit behind the starters.
func starters_count() -> int:
	return tuning.roster_cap - tuning.bench_spots


## A new franchise. Returns null (and pushes errors) if the inputs don't fit the
## tuning: team count, user team or difficulty. Every team starts with an empty
## roster and fills all `roster_cap` spots in the Season 1 Street Draft.
static func create(p_tuning: FranchiseTuning, p_team_ids: Array[String], p_user_team: String,
		p_difficulty_id: String, p_seed: int) -> FranchiseState:
	var problems := p_tuning.validate() if p_tuning != null else PackedStringArray(["no tuning"])
	if p_tuning != null:
		if p_team_ids.size() != p_tuning.league_size:
			problems.append("the league needs %d teams, got %d" % [p_tuning.league_size, p_team_ids.size()])
		if not p_team_ids.has(p_user_team):
			problems.append("user team %s is not in the league" % p_user_team)
		if not p_tuning.season_one_d_start.has(p_difficulty_id):
			problems.append("no season-one Heat for difficulty %s" % p_difficulty_id)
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
	s.progress.scout_points = p_tuning.scout_points_start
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
## ({ "touchdowns", "style_points", "challenges" }). The user's regular-season
## and playoff games also count for the records. Simulated games have no player
## box score. Rejects unknown, played, or out-of-phase games, games before the
## Street Draft is done, negative points and ties in the playoffs.
func record_result(id: int, home_pts: int, away_pts: int, stats: Dictionary = {},
		match_stats: MatchStats = null) -> bool:
	var g := game(id)
	if g.is_empty() or g["played"] or not _kind_in_phase(g["kind"]):
		return false
	if g["kind"] == FranchiseSchedule.PRESEASON and _draft_is_open(street_draft):
		return false
	if home_pts < 0 or away_pts < 0:
		return false
	if home_pts == away_pts and (g["kind"] == FranchiseSchedule.SEMIFINAL or g["kind"] == FranchiseSchedule.CHAMPIONSHIP):
		return false
	g["played"] = true
	g["home_pts"] = home_pts
	g["away_pts"] = away_pts
	if g["home"] == user_team or g["away"] == user_team:
		var user_is_home: bool = g["home"] == user_team
		var user_pts := home_pts if user_is_home else away_pts
		var opp_pts := away_pts if user_is_home else home_pts
		if g["kind"] != FranchiseSchedule.PRESEASON:
			records.record_game_stats(season, id, match_stats, 0 if user_is_home else 1,
				roster, user_pts - opp_pts)
		var outcome := signi(user_pts - opp_pts)
		var xp := FranchiseProgression.game_xp(outcome, g["kind"], stats, tuning)
		FranchiseProgression.add_xp(progress, xp, tuning)
		progress.unspent_points += FranchiseProgression.game_attribute_points(outcome, tuning)
		progress.scout_points += FranchiseProgression.game_scout_points(outcome, g["kind"], stats, tuning)
		if g["kind"] == FranchiseSchedule.SEMIFINAL or g["kind"] == FranchiseSchedule.CHAMPIONSHIP:
			_maybe_open_recruit_offer(g)
	if g["kind"] == FranchiseSchedule.SEMIFINAL:
		_maybe_add_championship()
	elif g["kind"] == FranchiseSchedule.CHAMPIONSHIP:
		champion = FranchiseSchedule.winner(g)
	return true


## Moves to the next phase when the current one is done. Returns false, and
## changes nothing, while games are still to play or a draft waits for picks
## (the Street Draft before the regular season, the Rookie Draft in the
## offseason).
func advance() -> bool:
	if not pending_games().is_empty():
		return false
	match phase:
		Phase.PRESEASON:
			if _draft_is_open(street_draft):
				return false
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
			_record_history()
			records.commit_season_leaders(season)
			last_retired.clear()
			var offseason_rng := _rng("offseason")
			for p in FranchiseOffseason.run(roster, offseason_rng, tuning):
				last_retired.append(p.display_name())
				_remove_from_depth(p.jersey)
			FranchiseOffseason.run(free_agents, _rng("free_agent_offseason"), tuning)
			_trim_free_agents()
			_top_up_free_agents(tuning.free_agent_floor, "free_agents_offseason")
			for team_id: String in cpu_rosters:
				FranchiseOffseason.run(cpu_rosters[team_id], _rng("cpu_offseason_%s" % team_id), tuning)
			var next := DifficultyRamp.next_season(d_start, d_end, tuning.difficulty_levels)
			d_start = next[0]
			d_end = next[1]
			if tuning.rookie_rounds > 0:
				rookie_draft = _new_draft(FranchiseDraft.ROOKIE, tuning.rookie_rounds,
					tuning.rookie_pool_size, "rookie_pool", "rookie_order")
			phase = Phase.OFFSEASON
		Phase.OFFSEASON:
			if _draft_is_open(rookie_draft):
				return false
			recruit_team = ""
			recruit_player = null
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


## The draft waiting for picks right now (the season-1 Street Draft or an
## offseason Rookie Draft), null when none is open.
func active_draft() -> FranchiseDraft.Session:
	if _draft_is_open(street_draft):
		return street_draft
	if _draft_is_open(rookie_draft):
		return rookie_draft
	return null


## The user takes a board prospect on his turn. AI teams then pick until it is
## his turn again or the draft is done. Returns false, and changes nothing,
## when no draft is open, it is not his turn, the prospect is not on the board,
## or his roster is at the cap (cut a player first).
func user_draft_pick(prospect_id: int) -> bool:
	var session := active_draft()
	if session == null or roster.size() >= tuning.roster_cap:
		return false
	var prospect := session.find_prospect(prospect_id)
	if prospect == null:
		return false
	if not session.user_pick(prospect_id):
		return false
	roster.append(_drafted_player(prospect))
	session.advance_to_user_or_done(tuning, _cpu_archetype_counts())
	if session.is_done():
		_apply_cpu_draft_picks(session)
		_release_undrafted(session)
	return true


## Spends scout points on an available prospect. The first step shows a grade
## estimate. Further steps narrow the rating and potential windows.
func scout_prospect(prospect_id: int) -> bool:
	var session := active_draft()
	if session == null or session.is_picked(prospect_id):
		return false
	var p := session.find_prospect(prospect_id)
	if p == null or progress.scout_points < tuning.scout_cost_per_step:
		return false
	if not p.can_scout(tuning):
		return false
	progress.scout_points -= tuning.scout_cost_per_step
	p.scouted_points += 1
	return true


## Cuts a roster player (any index) into the Free Agents pool, where he can be
## signed again. Returns the player, or null for a bad index or when he is the
## last one keeping the team fieldable: the roster never drops under the
## starters count.
func cut_player(index: int) -> FranchisePlayer:
	if index < 0 or index >= roster.size() or roster.size() <= starters_count():
		return null
	var p := roster[index]
	roster.remove_at(index)
	_remove_from_depth(p.jersey)
	free_agents.append(p)
	_trim_free_agents()
	return p


## Signs a free agent onto the roster, his jersey bumped until it is free.
## Returns false, and changes nothing, for a bad index, a full roster, or while
## a draft is open (the draft fills the roster spots).
func sign_free_agent(index: int) -> bool:
	if index < 0 or index >= free_agents.size() or roster.size() >= tuning.roster_cap:
		return false
	if active_draft() != null:
		return false
	var p := free_agents[index]
	free_agents.remove_at(index)
	p.jersey = _free_jersey(p.jersey)
	roster.append(p)
	return true


## Swaps the bench player at bench_index for the recruit-after-win offer
## (GDD 09: beat a playoff team, swap one bench player for one of theirs).
## Returns false, and changes nothing, without an offer or for a non-bench
## index. The roster size never changes, so the cap holds.
func recruit_swap(bench_index: int) -> bool:
	if recruit_player == null or bench_index < starters_count() or bench_index >= roster.size():
		return false
	_remove_from_depth(roster[bench_index].jersey)
	roster.remove_at(bench_index)
	recruit_player.jersey = _free_jersey(recruit_player.jersey)
	roster.append(recruit_player)
	recruit_team = ""
	recruit_player = null
	return true


## Turns down the recruit-after-win offer.
func decline_recruit() -> void:
	recruit_team = ""
	recruit_player = null


func to_dict() -> Dictionary:
	var players: Array = []
	for p in roster:
		players.append(p.to_dict())
	var game_list: Array = []
	for g in games:
		game_list.append(g.duplicate(true))
	var cpu_dicts := {}
	for team_id: String in cpu_rosters:
		var list: Array = []
		for p: FranchisePlayer in cpu_rosters[team_id]:
			list.append(p.to_dict())
		cpu_dicts[team_id] = list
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
		"history": history.duplicate(true),
		"records": records.to_dict(),
		"progress": progress.to_dict(),
		"roster": players,
		"cpu_rosters": cpu_dicts,
		"offense_depth": offense_depth.duplicate(),
		"defense_depth": defense_depth.duplicate(),
		"last_retired": Array(last_retired),
		"free_agents": free_agents.map(func(p: FranchisePlayer) -> Dictionary: return p.to_dict()),
		"street_draft": street_draft.to_dict() if street_draft != null else {},
		"rookie_draft": rookie_draft.to_dict() if rookie_draft != null else {},
		"recruit_team": recruit_team,
		"recruit_player": recruit_player.to_dict() if recruit_player != null else {},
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
		var loaded := {"id": int(game_dict["id"]), "week": int(game_dict["week"]),
			"kind": str(game_dict["kind"]), "home": str(game_dict["home"]), "away": str(game_dict["away"]),
			"played": bool(game_dict["played"]), "home_pts": int(game_dict["home_pts"]),
			"away_pts": int(game_dict["away_pts"])}
		# Optional box score of a played user game (issue #195); older saves
		# have none, so no version bump.
		if game_dict.get("box") is Dictionary:
			loaded["box"] = (game_dict["box"] as Dictionary).duplicate(true)
		s.games.append(loaded)
	for t in d.get("seeds", []):
		s.seeds.append(str(t))
	s.champion = str(d.get("champion", ""))
	for e in d.get("history", []):
		var entry: Variant = FranchiseHistory.entry_from_dict(e) if e is Dictionary else null
		if entry != null:
			s.history.append(entry)
	if d.get("records") is Dictionary:
		s.records = FranchiseRecords.from_dict(d["records"])
	s.progress = FranchiseProgression.TeamProgress.from_dict(d.get("progress", {}))
	for p in d.get("roster", []):
		s.roster.append(FranchisePlayer.from_dict(p))
	var saved_cpu: Variant = d.get("cpu_rosters", {})
	if saved_cpu is Dictionary:
		for team_id in saved_cpu:
			var list: Array[FranchisePlayer] = []
			for entry in saved_cpu[team_id]:
				if entry is Dictionary:
					list.append(FranchisePlayer.from_dict(entry))
			s.cpu_rosters[str(team_id)] = list
	s.offense_depth = _read_depth(d.get("offense_depth"))
	s.defense_depth = _read_depth(d.get("defense_depth"))
	for n in d.get("last_retired", []):
		s.last_retired.append(str(n))
	# Older saves have no pool: an empty one, topped up at the next offseason.
	for fa in d.get("free_agents", []):
		s.free_agents.append(FranchisePlayer.from_dict(fa))
	var street: Dictionary = d.get("street_draft", {})
	if not street.is_empty():
		s.street_draft = FranchiseDraft.Session.from_dict(street)
	var rookie: Dictionary = d.get("rookie_draft", {})
	if not rookie.is_empty():
		s.rookie_draft = FranchiseDraft.Session.from_dict(rookie)
	s.recruit_team = str(d.get("recruit_team", ""))
	var offer: Dictionary = d.get("recruit_player", {})
	if not offer.is_empty():
		s.recruit_player = FranchisePlayer.from_dict(offer)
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
	# Season 1 opens with a full-roster Street Draft (10 rounds per team).
	# Seasons 2+ keep last year's sessions as history.
	if season == 1 and street_draft == null:
		street_draft = _new_draft(FranchiseDraft.STREET, tuning.roster_cap,
			tuning.street_pool_size, "street_pool", "street_order")


## A draft session: a generated pool, a seeded snake order and the AI picks up
## to the user's first turn.
func _new_draft(kind: String, rounds: int, pool_size: int, pool_purpose: String,
		order_purpose: String) -> FranchiseDraft.Session:
	var pool := FranchiseProspects.generate_pool(pool_size, _rng(pool_purpose), tuning)
	var session := FranchiseDraft.Session.create(kind, season, team_ids, user_team,
		rounds, pool, seed_value, _rng(order_purpose))
	session.advance_to_user_or_done(tuning, _cpu_archetype_counts())
	return session


## The recruit-after-win offer: beat a playoff team (GDD 09 optional rule) and
## one of theirs goes on the board until the season ends.
func _maybe_open_recruit_offer(game_dict: Dictionary) -> void:
	if not tuning.recruit_rule_enabled or recruit_player != null:
		return
	var winner := FranchiseSchedule.winner(game_dict)
	if winner != user_team:
		return
	recruit_team = game_dict["away"] if game_dict["home"] == user_team else game_dict["home"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, season, "recruit", int(game_dict["id"])])
	var prospect := FranchiseProspects.generate_one(-1, rng, tuning,
		tuning.recruit_age_min, tuning.recruit_age_max)
	recruit_player = _drafted_player(prospect)


## A prospect becomes a roster player, his jersey bumped until it is free.
func _drafted_player(prospect: FranchiseProspects.Prospect) -> FranchisePlayer:
	return _from_prospect_for_roster(prospect, roster)


func _from_prospect_for_roster(prospect: FranchiseProspects.Prospect,
		team_players: Array[FranchisePlayer]) -> FranchisePlayer:
	var p := FranchisePlayer.from_prospect(prospect)
	p.jersey = _free_jersey_in(team_players, p.jersey)
	return p


## Updates persistent CPU rosters with picks made in a finished draft.
func _apply_cpu_draft_picks(session: FranchiseDraft.Session) -> void:
	for team_id: String in team_ids:
		if team_id == user_team:
			continue
		var picked := session.team_picks(team_id)
		if session.kind == FranchiseDraft.STREET:
			if picked.size() < tuning.roster_cap:
				continue
			var team_players: Array[FranchisePlayer] = []
			for prospect in picked:
				team_players.append(_from_prospect_for_roster(prospect, team_players))
			cpu_rosters[team_id] = team_players
		elif session.kind == FranchiseDraft.ROOKIE and cpu_rosters.has(team_id):
			var team_players: Array[FranchisePlayer] = cpu_rosters[team_id]
			for prospect in picked:
				team_players.append(_from_prospect_for_roster(prospect, team_players))
			while team_players.size() > tuning.roster_cap:
				var weakest := 0
				for i in team_players.size():
					if _average(team_players[i]) < _average(team_players[weakest]):
						weakest = i
				team_players.remove_at(weakest)
			var missing := tuning.roster_cap - team_players.size()
			if missing > 0:
				var seen := _used_player_names()
				for fp in FranchiseProspects.generate_free_agents(missing, 0,
						_rng("cpu_fill_%s" % team_id), tuning, seen):
					fp.jersey = _free_jersey_in(team_players, fp.jersey)
					team_players.append(fp)


func _cpu_archetype_counts() -> Dictionary:
	var out: Dictionary = {}
	for team_id: String in cpu_rosters:
		var counts: Dictionary = {}
		for p: FranchisePlayer in cpu_rosters[team_id]:
			counts[p.archetype] = int(counts.get(p.archetype, 0)) + 1
		out[team_id] = counts
	return out


func _used_player_names() -> Dictionary:
	var seen := {}
	for p in roster:
		seen[p.display_name()] = true
	for p in free_agents:
		seen[p.display_name()] = true
	for team_id: String in cpu_rosters:
		for p: FranchisePlayer in cpu_rosters[team_id]:
			seen[p.display_name()] = true
	return seen


## Every prospect a finished draft left on the board becomes a free agent. The
## pool is topped up to its start size when the leftovers fall short.
func _release_undrafted(session: FranchiseDraft.Session) -> void:
	for prospect in session.unpicked():
		free_agents.append(FranchisePlayer.from_prospect(prospect))
	_trim_free_agents()
	_top_up_free_agents(tuning.free_agent_start_size, "free_agents_%s" % session.kind)


## Generates low-tier free agents until the pool holds at least `size`.
func _top_up_free_agents(size: int, purpose: String = "free_agents") -> void:
	var missing := size - free_agents.size()
	if missing <= 0:
		return
	var seen := _used_player_names()
	free_agents.append_array(FranchiseProspects.generate_free_agents(missing, 0,
		_rng(purpose), tuning, seen))


## Drops the weakest free agents while the pool is over its cap.
func _trim_free_agents() -> void:
	while free_agents.size() > tuning.free_agent_cap:
		var weakest := 0
		for i in free_agents.size():
			if _average(free_agents[i]) < _average(free_agents[weakest]):
				weakest = i
		free_agents.remove_at(weakest)


func _average(p: FranchisePlayer) -> int:
	var total := 0
	for r in PlayerData.RATING_NAMES:
		total += p.get_rating(r)
	return total / PlayerData.RATING_NAMES.size()


func _free_jersey(jersey: int) -> int:
	return _free_jersey_in(roster, jersey)


func _free_jersey_in(team_players: Array[FranchisePlayer], jersey: int) -> int:
	var taken := {}
	for p in team_players:
		taken[p.jersey] = true
	while taken.has(jersey):
		jersey = (jersey + 1) % (PlayerData.JERSEY_MAX + 1)
	return jersey


func _remove_from_depth(jersey: int) -> void:
	for chart in [offense_depth, defense_depth]:
		for role in chart.keys():
			if chart[role] == jersey:
				chart.erase(role)


static func _read_depth(value: Variant) -> Dictionary:
	var chart := {}
	if value is Dictionary:
		for role in value:
			var jersey: Variant = value[role]
			if jersey is int or jersey is float:
				chart[str(role)] = int(jersey)
	return chart


func _draft_is_open(session: FranchiseDraft.Session) -> bool:
	return session != null and not session.is_done()


## Files this season's summary once; a season already in the history stays.
func _record_history() -> void:
	for e in history:
		if int(e["season"]) == season:
			return
	history.append(FranchiseHistory.summarize(self))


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
