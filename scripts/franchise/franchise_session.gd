# The Franchise run the menus work on (issue #195, docs/gdd/09): which save
# slot it lives in, the FranchiseState, the league data, and every action the
# screens offer. Node-free apart from the SaveService it is handed, so it is
# tested without scenes.
#
# Autosave (GDD 09: "after every game and draft"): every action that changes
# the run (a game result, a phase change, a draft pick or scout, a cut, an
# attribute point, a respec, the recruit offer) writes the slot straight away.
# The saves are a few KB of JSON, so there is no reason to batch them.
#
# Games: the user's games are played in the match scene (match_config() is what
# it is launched with, record_match() takes the final score and box score back)
# or quick-simmed. CPU-vs-CPU games are quick-simmed (FranchiseQuickSim) week by
# week: once the user's game of a week is in, the rest of that week is simmed.
class_name FranchiseSession
extends RefCounted

const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")
const DEFAULT_TUNING := preload("res://data/franchise/franchise_tuning.tres")
const DEFAULT_LEAGUE := preload("res://data/franchise/league.tres")
const DEFAULT_QUICK_SIM := preload("res://data/franchise/quick_sim_tuning.tres")
const DEFAULT_SETUP := preload("res://data/match/capsule_match.tres")
const DEFAULT_OVERALL_WEIGHTS := preload("res://data/players/overall_weights.tres")

## What the hub's main button does next (see next_action()).
enum Action { NONE, DRAFT_PICK, DRAFT_CUT, PLAY, SIM_OTHERS, ADVANCE }

## Slot summaries' "status".
const SLOT_EMPTY := "empty"
const SLOT_FRANCHISE := "franchise"
const SLOT_UNREADABLE := "unreadable"

var service: Node
var tuning: FranchiseTuning
var league: FranchiseLeague
var quick_sim: FranchiseQuickSim
var base_setup: MatchSetup
var slot: int = -1
var state: FranchiseState = null
## The last autosave's result (OK, or a SaveService error).
var last_save_error: Error = OK


func _init(p_service: Node, p_tuning: FranchiseTuning = null, p_league: FranchiseLeague = null,
		p_quick_sim: FranchiseQuickSim = null, p_setup: MatchSetup = null) -> void:
	service = p_service
	tuning = p_tuning if p_tuning != null else DEFAULT_TUNING
	league = p_league if p_league != null else DEFAULT_LEAGUE
	quick_sim = p_quick_sim if p_quick_sim != null else DEFAULT_QUICK_SIM
	base_setup = p_setup if p_setup != null else DEFAULT_SETUP


# --- Slots ---

func slot_count() -> int:
	return service.get_slot_count() if service != null else 0


## What a slot holds, for the slot picker: { "slot", "status" (SLOT_*), and
## for a franchise "team" (id), "season", "phase" (FranchiseState.Phase),
## "wins", "losses", "ties" }.
func slot_summary(p_slot: int) -> Dictionary:
	var out := {"slot": p_slot, "status": SLOT_EMPTY}
	var status: int = service.get_slot_status(p_slot)
	if status == SaveServiceScript.SlotStatus.EMPTY:
		return out
	var s := FranchiseSave.load_state(service, p_slot, tuning) \
		if status == SaveServiceScript.SlotStatus.OK else null
	if s == null:
		out["status"] = SLOT_UNREADABLE
		return out
	out["status"] = SLOT_FRANCHISE
	out["team"] = s.user_team
	out["season"] = s.season
	out["phase"] = s.phase
	var row := _standings_row(s, s.user_team)
	out["wins"] = int(row.get("wins", 0))
	out["losses"] = int(row.get("losses", 0))
	out["ties"] = int(row.get("ties", 0))
	return out


## The newest readable Franchise save, or an empty dictionary if none exists.
func latest_slot_summary() -> Dictionary:
	var latest := {}
	var latest_saved_at := 0
	if service == null:
		return latest
	for info: Dictionary in service.list_slots():
		if info["status"] != SaveServiceScript.SlotStatus.OK:
			continue
		var saved_at := int(info.get("saved_at", 0))
		if not latest.is_empty() and saved_at <= latest_saved_at:
			continue
		var summary := slot_summary(info["slot"])
		if summary["status"] == SLOT_FRANCHISE:
			latest = summary
			latest_saved_at = saved_at
	return latest


## Teams the user can pick, league order.
func team_ids() -> Array[String]:
	return league.ids()


## Difficulty ids a run can start on (those with a season-one Heat), in the
## difficulty levels' order.
func difficulty_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for p in tuning.difficulty_levels.profiles:
		if tuning.season_one_d_start.has(String(p.id)):
			out.append(p.id)
	return out


## Starts a new run in the slot (overwriting what is there) and saves it.
func new_run(p_slot: int, team_id: String, difficulty_id: StringName, seed_value: int) -> bool:
	var s := FranchiseState.create(tuning, league.ids(), team_id, String(difficulty_id), seed_value)
	if s == null:
		return false
	state = s
	slot = p_slot
	return save() == OK


func load_run(p_slot: int) -> bool:
	var s := FranchiseSave.load_state(service, p_slot, tuning)
	if s == null:
		return false
	state = s
	slot = p_slot
	return true


func delete_run(p_slot: int) -> Error:
	if p_slot == slot:
		state = null
		slot = -1
	return service.delete_slot(p_slot)


## Autosave: writes the run to its slot.
func save() -> Error:
	if state == null or slot < 0:
		last_save_error = ERR_UNCONFIGURED
	else:
		last_save_error = FranchiseSave.save_state(service, slot, state)
	return last_save_error


# --- Hub ---

func team_name(id: String) -> String:
	return league.display_name(id)


## The user's next game in the current phase, {} if none.
func next_user_game() -> Dictionary:
	for g in state.pending_games():
		if _is_user_game(g):
			return g
	return {}


## The user's games this season in schedule order (preseason, regular, playoff).
func user_games() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in state.games:
		if _is_user_game(g):
			out.append(g)
	return out


## The opponent of the user in a game.
func opponent(g: Dictionary) -> String:
	return g["away"] if g["home"] == state.user_team else g["home"]


## What the hub's main button should do now.
func next_action() -> Action:
	if state == null:
		return Action.NONE
	var draft := state.active_draft()
	if draft != null:
		if draft.is_user_turn():
			return Action.DRAFT_CUT if state.roster.size() >= tuning.roster_cap else Action.DRAFT_PICK
		return Action.NONE
	if not next_user_game().is_empty():
		return Action.PLAY
	if not state.pending_games().is_empty():
		return Action.SIM_OTHERS
	return Action.ADVANCE


## Moves to the next phase (and autosaves). False when games or a draft are
## still open.
func advance() -> bool:
	if not state.advance():
		return false
	save()
	return true


## Quick-sims every pending CPU-vs-CPU game of the phase (when the user has no
## game left in it, e.g. knocked out of the playoffs), then autosaves. Returns
## how many games were simmed.
func sim_others() -> int:
	var n := _sim_cpu_games(1 << 30)
	if n > 0:
		save()
	return n


# --- Games ---

## How the match scene is launched for a user game: { "game_id", "setup"
## (MatchSetup with both kits), "human_team" (0 home, 1 visitor), "heat_d",
## "opponent_bonus", "rosters" ([home TeamRoster, visitor TeamRoster]),
## "seed" }. {} for a game that isn't the user's.
func match_config(game_id: int) -> Dictionary:
	if state == null or state.active_draft() != null or state.roster.size() < state.starters_count():
		return {}
	var g := state.game(game_id)
	if g.is_empty() or not _is_user_game(g):
		return {}
	var setup := base_setup.duplicate() as MatchSetup
	setup.home_team = league.uniforms(g["home"])
	setup.visitor_team = league.uniforms(g["away"])
	setup.all_teams = league.all_uniforms()
	return {
		"game_id": game_id,
		"setup": setup,
		"human_team": 0 if g["home"] == state.user_team else 1,
		"heat_d": state.heat_d(g),
		"opponent_bonus": state.opponent_rating_bonus(g),
		"rosters": [_roster_of(g["home"]), _roster_of(g["away"])],
		"seed": absi(hash([state.seed_value, state.season, "match", game_id])) % 1000000 + 1,
	}


## A finished match comes back: team 0 is the home team. stats is the match's
## MatchStats (null: no box score). Records the result with the user's XP
## stats, keeps a small box score on the game, quick-sims the rest of that
## week and autosaves. False when the game can't take this result (played
## already, or a tie in the playoffs).
func record_match(game_id: int, score_0: int, score_1: int, stats: MatchStats) -> bool:
	var g := state.game(game_id)
	if g.is_empty() or not _is_user_game(g):
		return false
	var user_index := 0 if g["home"] == state.user_team else 1
	var xp_stats := {"touchdowns": 0, "style_points": 0, "challenges": 0}
	if stats != null:
		xp_stats["touchdowns"] = touchdowns(stats, user_index)
	if not state.record_result(game_id, score_0, score_1, xp_stats, stats):
		return false
	if stats != null:
		g["box"] = {"home": _box_line(stats, 0), "away": _box_line(stats, 1)}
	_sim_cpu_games(int(g["week"]))
	save()
	return true


## Quick-sims the user's game instead of playing it (no XP stats beyond the
## result), then the rest of the week, and autosaves.
func sim_user_game(game_id: int) -> bool:
	var g := state.game(game_id)
	if g.is_empty() or not _is_user_game(g) or g["played"]:
		return false
	var bonus := state.opponent_rating_bonus(g)
	var home_strength := _strength(g["home"]) + (0.0 if g["home"] == state.user_team else float(bonus))
	var away_strength := _strength(g["away"]) + (0.0 if g["away"] == state.user_team else float(bonus))
	var pts := quick_sim.result(home_strength, away_strength, _game_rng(game_id), _allows_tie(g))
	if not state.record_result(game_id, pts[0], pts[1], {}):
		return false
	_sim_cpu_games(int(g["week"]))
	save()
	return true


## Touchdowns a team scored in a match (runs, catches and returns; a pass TD is
## the catch's too, so it is not counted twice).
static func touchdowns(stats: MatchStats, team: int) -> int:
	return stats.team_total(team, MatchStats.RUSH_TD) + stats.team_total(team, MatchStats.REC_TD) \
		+ stats.team_total(team, MatchStats.DEF_TD)


# --- Draft, roster and progression (each autosaves) ---

func depth_formation(side: Formation.Side) -> Formation:
	var plays := base_setup.offense_playbook if side == Formation.Side.OFFENSE else base_setup.defense_playbook
	return plays[0].formation if not plays.is_empty() else null


func depth_roster() -> TeamRoster:
	return _roster_of(state.user_team)


func swap_depth(side: Formation.Side, from_slot: int, to_slot: int) -> bool:
	var formation := depth_formation(side)
	if formation == null:
		return false
	var roster := depth_roster()
	if not roster.swap_depth(formation, from_slot, to_slot):
		return false
	var previous_offense := state.offense_depth
	var previous_defense := state.defense_depth
	state.offense_depth = roster.offense_depth
	state.defense_depth = roster.defense_depth
	if save() == OK:
		return true
	state.offense_depth = previous_offense
	state.defense_depth = previous_defense
	return false


func draft_pick(prospect_id: int) -> bool:
	return _saved(state.user_draft_pick(prospect_id))


func draft_scout(prospect_id: int) -> bool:
	return _saved(state.scout_prospect(prospect_id))


func cut_player(index: int) -> bool:
	return _saved(state.cut_player(index) != null)


func sign_free_agent(index: int) -> bool:
	return _saved(state.sign_free_agent(index))


func raise_rating(player_index: int, rating: StringName) -> bool:
	if player_index < 0 or player_index >= state.roster.size():
		return false
	return _saved(FranchiseProgression.try_raise(state.progress, state.roster[player_index], rating, tuning))


func respec(player_index: int) -> bool:
	if player_index < 0 or player_index >= state.roster.size():
		return false
	return _saved(FranchiseProgression.respec(state.progress, state.roster[player_index], tuning))


func recruit_swap(bench_index: int) -> bool:
	return _saved(state.recruit_swap(bench_index))


func decline_recruit() -> void:
	state.decline_recruit()
	save()


## A player's Overall-ish number for lists: the mean of his ratings, rounded.
static func player_average(p: FranchisePlayer) -> int:
	var total := 0
	for r in PlayerData.RATING_NAMES:
		total += p.get_rating(r)
	return roundi(float(total) / float(PlayerData.RATING_NAMES.size()))


## The difficulty level nearest a Heat d, for the schedule's label.
func heat_level_name(d: float) -> String:
	var best: DifficultyProfile = null
	for p in tuning.difficulty_levels.profiles:
		if best == null or absf(p.ramp_d - d) < absf(best.ramp_d - d):
			best = p
	return best.display_name if best != null else ""


# --- Internals ---

func _saved(changed: bool) -> bool:
	if changed:
		save()
	return changed


func _is_user_game(g: Dictionary) -> bool:
	return g["home"] == state.user_team or g["away"] == state.user_team


func _allows_tie(g: Dictionary) -> bool:
	return g["kind"] == FranchiseSchedule.REGULAR or g["kind"] == FranchiseSchedule.PRESEASON


func _game_rng(game_id: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([state.seed_value, state.season, "quick_sim", game_id])
	return rng


## Assigns every starter slot in offense and defense to the best-fit available
## player according to `weights`, storing assignments on the roster's depth maps.
static func assign_best_depth(roster: TeamRoster, offense: Formation, defense: Formation,
		weights: OverallWeights) -> void:
	if roster == null or roster.players.is_empty() or weights == null:
		return
	for pair in [[offense, true], [defense, false]]:
		var formation: Formation = pair[0]
		var is_offense: bool = pair[1]
		if formation == null:
			continue
		var candidates: Array[Dictionary] = []
		for slot_idx in formation.slots.size():
			var role := String(formation.slots[slot_idx].role)
			var slot_pos := StringName(role.rstrip("0123456789"))
			for player_idx in roster.players.size():
				var pd := roster.players[player_idx]
				if pd == null:
					continue
				candidates.append({
					"slot": slot_idx,
					"player": player_idx,
					"role": role,
					"pos": slot_pos,
					"score": pd.overall(slot_pos, weights),
				})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["score"] != b["score"]:
				return a["score"] > b["score"]
			if a["slot"] != b["slot"]:
				return a["slot"] < b["slot"]
			return a["player"] < b["player"])
		var chart := roster.offense_depth if is_offense else roster.defense_depth
		var used_slots := {}
		var used_players := {}
		for c in candidates:
			var slot_idx: int = c["slot"]
			var player_idx: int = c["player"]
			if used_slots.has(slot_idx) or used_players.has(player_idx):
				continue
			used_slots[slot_idx] = true
			used_players[player_idx] = true
			var pd := roster.players[player_idx]
			chart[c["role"]] = pd.jersey
			if is_offense:
				pd.offense_position = c["pos"]
			else:
				pd.defense_position = c["pos"]


## The roster a team takes into a match: the user's franchise roster, its
## persistent drafted CPU roster (or 10-round Street Draft picks for saves before
## `cpu_rosters`), or a seeded league roster for older saves.
func _roster_of(team_id: String) -> TeamRoster:
	if team_id == state.user_team:
		var roster := league.roster_from_franchise(state.roster, team_name(team_id))
		roster.offense_depth = state.offense_depth.duplicate()
		roster.defense_depth = state.defense_depth.duplicate()
		return roster
	if state.cpu_rosters.has(team_id):
		var saved_players: Array[FranchisePlayer] = state.cpu_rosters[team_id]
		if saved_players.size() >= state.starters_count():
			var roster := league.roster_from_franchise(saved_players, team_name(team_id))
			assign_best_depth(roster, depth_formation(Formation.Side.OFFENSE),
				depth_formation(Formation.Side.DEFENSE), DEFAULT_OVERALL_WEIGHTS)
			return roster
	if state.street_draft != null and state.street_draft.is_done():
		# Saves from the old 3-round Street Draft hold too few picks: those teams
		# keep their generated league roster.
		var drafted := state.street_draft.team_picks(team_id)
		if drafted.size() >= tuning.roster_cap:
			var cpu_roster: Array[FranchisePlayer] = []
			var taken := {}
			for prospect in drafted:
				var p := FranchisePlayer.from_prospect(prospect)
				while taken.has(p.jersey):
					p.jersey = (p.jersey + 1) % (PlayerData.JERSEY_MAX + 1)
				taken[p.jersey] = true
				cpu_roster.append(p)
			var roster := league.roster_from_franchise(cpu_roster, team_name(team_id))
			assign_best_depth(roster, depth_formation(Formation.Side.OFFENSE),
				depth_formation(Formation.Side.DEFENSE), DEFAULT_OVERALL_WEIGHTS)
			return roster
	return league.roster_for(team_id, state.seed_value, tuning)


func _strength(team_id: String) -> float:
	return FranchiseLeague.strength(_roster_of(team_id), state.starters_count())


## Quick-sims pending CPU-vs-CPU games of the current phase up to max_week,
## including a championship the semifinals just made. Returns the count.
func _sim_cpu_games(max_week: int) -> int:
	var n := 0
	var progress := true
	while progress:
		progress = false
		for g in state.pending_games():
			if _is_user_game(g) or int(g["week"]) > max_week:
				continue
			var pts := quick_sim.result(_strength(g["home"]), _strength(g["away"]),
				_game_rng(int(g["id"])), _allows_tie(g))
			if state.record_result(int(g["id"]), pts[0], pts[1]):
				n += 1
				progress = true
	return n


static func _box_line(stats: MatchStats, team: int) -> Dictionary:
	return {
		"touchdowns": touchdowns(stats, team),
		"pass_yd": stats.team_pass_yd(team),
		"rush_yd": stats.team_rush_yd(team),
		"turnovers": stats.team_turnovers(team),
		"wall_catches": stats.team_total(team, MatchStats.WALL_CATCH),
	}


static func _standings_row(s: FranchiseState, team_id: String) -> Dictionary:
	for row in s.standings():
		if row["team"] == team_id:
			return row
	return {}
