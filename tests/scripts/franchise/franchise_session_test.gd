# Tests for the Franchise session the menus drive (issue #195, docs/gdd/09):
# the league data, slots, autosave after every change, quick sims, match
# launch configs with Heat, and match results coming back with a box score.
# Uses its own SaveService, Events bus, config and save folder in user://.
extends GdUnitTestSuite

const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CONFIG_FILE := "user://test_franchise_session_config.tres"
const SAVE_DIR := "user://test_franchise_session_saves"

var _service: Node
var _bus: Node
var _saves: Array[int] = []


func before_test() -> void:
	var cfg := SaveConfig.new()
	cfg.slot_count = 3
	ResourceSaver.save(cfg, CONFIG_FILE)
	_clear_dir()
	_saves.clear()
	_bus = EventsScript.new()
	_bus.save_completed.connect(func(slot: int) -> void: _saves.append(slot))
	_service = SaveServiceScript.new()
	_service.events = _bus
	_service.config_path = CONFIG_FILE
	_service.save_dir = SAVE_DIR
	_service.load_config()


func after_test() -> void:
	_service.free()
	_bus.free()
	_clear_dir()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CONFIG_FILE))


func _clear_dir() -> void:
	var dir := ProjectSettings.globalize_path(SAVE_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _session(slot := 0, team := "wreckers", seed_value := 7) -> FranchiseSession:
	var s := FranchiseSession.new(_service)
	assert_bool(s.new_run(slot, team, &"pro", seed_value)).is_true()
	return s


## Makes the user's draft picks (best board order) until no draft waits.
func _finish_draft(s: FranchiseSession) -> void:
	var guard := 0
	while s.state.active_draft() != null and guard < 50:
		guard += 1
		if s.state.roster.size() >= s.tuning.roster_cap:
			assert_bool(s.cut_player(s.state.roster.size() - 1)).is_true()
		var board := s.state.active_draft().unpicked()
		assert_bool(s.draft_pick(board[0].id)).is_true()


# --- League ---

func test_the_league_has_eight_valid_teams() -> void:
	var league: FranchiseLeague = FranchiseSession.DEFAULT_LEAGUE
	var tuning: FranchiseTuning = FranchiseSession.DEFAULT_TUNING
	assert_array(league.validate(tuning)).is_empty()
	assert_int(league.ids().size()).is_equal(8)
	assert_str(league.display_name("wreckers")).is_equal("Wreckers")
	assert_object(league.roster_for("wreckers", 1, tuning)).is_same(load("res://data/teams/roster_wreckers.tres"))


func test_generated_rosters_are_seeded_full_and_valid() -> void:
	var league: FranchiseLeague = FranchiseSession.DEFAULT_LEAGUE
	var tuning: FranchiseTuning = FranchiseSession.DEFAULT_TUNING
	var a := league.roster_for("cobras", 42, tuning)
	var b := league.roster_for("cobras", 42, tuning)
	var c := league.roster_for("cobras", 43, tuning)
	assert_int(a.players.size()).is_equal(tuning.roster_cap)
	assert_array(a.validate(tuning.roster_cap)).is_empty()
	assert_str(a.players[0].display_name()).is_equal(b.players[0].display_name())
	assert_int(a.players[3].speed).is_equal(b.players[3].speed)
	assert_bool(a.players[0].display_name() != c.players[0].display_name()
		or a.players[0].speed != c.players[0].speed).is_true()
	# Positions follow the hand-made template slot by slot.
	var template := league.position_template
	for i in a.players.size():
		assert_str(String(a.players[i].offense_position)).is_equal(String(template.players[i].offense_position))


func test_every_team_can_start_a_run() -> void:
	for id in FranchiseSession.DEFAULT_LEAGUE.ids():
		var s := FranchiseSession.new(_service)
		assert_bool(s.new_run(1, id, &"rookie", 3)).override_failure_message("team %s" % id).is_true()


# --- Slots and autosave ---

func test_depth_swaps_are_independent_and_autosave_bench_promotions() -> void:
	var s := _session()
	_finish_draft(s)
	var offense := s.depth_formation(Formation.Side.OFFENSE)
	var defense := s.depth_formation(Formation.Side.DEFENSE)
	var before := s.depth_roster()
	var bench := offense.slot_count()
	_saves.clear()
	assert_bool(s.swap_depth(Formation.Side.OFFENSE, 1, bench)).is_true()
	assert_bool(s.swap_depth(Formation.Side.DEFENSE, 0, 1)).is_true()
	assert_array(_saves).is_equal([0, 0])

	var reloaded := FranchiseSession.new(_service)
	assert_bool(reloaded.load_run(0)).is_true()
	var roster := reloaded.depth_roster()
	var off_order := roster.depth_order(offense)
	var def_order := roster.depth_order(defense)
	assert_int(off_order[1]).is_equal(bench)
	assert_int(off_order[bench]).is_equal(1)
	assert_int(def_order[0]).is_equal(1)
	assert_int(def_order[1]).is_equal(0)
	for i in before.players.size():
		assert_bool(off_order.has(i)).is_true()
		assert_bool(def_order.has(i)).is_true()

	var promoted_jersey := roster.players[bench].jersey
	assert_bool(reloaded.cut_player(bench)).is_true()
	assert_bool(reloaded.state.offense_depth.values().has(promoted_jersey)).is_false()


func test_depth_chart_defaults_to_roster_slots_in_saves_without_assignments() -> void:
	var s := _session()
	while s.state.active_draft() != null:
		s.draft_pick(s.state.active_draft().unpicked()[0].id)
	var old_save := s.state.to_dict()
	old_save.erase("offense_depth")
	old_save.erase("defense_depth")
	s.state = FranchiseState.from_dict(old_save, s.tuning)
	var formation := s.depth_formation(Formation.Side.OFFENSE)
	var order := s.depth_roster().depth_order(formation)
	for i in formation.slot_count():
		assert_int(order[i]).is_equal(i)


func test_cpu_team_roster_uses_its_ten_drafted_players() -> void:
	var s := _session()
	while s.state.active_draft() != null:
		s.draft_pick(s.state.active_draft().unpicked()[0].id)
	var cpu_id := ""
	for t in s.state.team_ids:
		if t != s.state.user_team:
			cpu_id = t
			break
	var cpu_roster := s._roster_of(cpu_id)
	var picks := s.state.street_draft.team_picks(cpu_id)
	assert_int(picks.size()).is_equal(s.tuning.roster_cap)
	assert_int(cpu_roster.players.size()).is_equal(s.tuning.roster_cap)
	for i in picks.size():
		assert_str(cpu_roster.players[i].display_name()).is_equal("%s %s" % [picks[i].first_name, picks[i].last_name])


func test_every_team_takes_ten_drafted_players_with_unique_jerseys() -> void:
	# Several seeds, since random prospect jerseys only sometimes clash.
	for seed_value in [1, 2, 3, 4, 5, 6]:
		var s := _session(0, "wreckers", seed_value)
		_finish_draft(s)
		var d := s.state.street_draft
		for t in s.state.team_ids:
			assert_int(d.team_picks(t).size()).is_equal(10)
			var roster := s._roster_of(t)
			assert_int(roster.players.size()).is_equal(10)
			var jerseys := {}
			for p in roster.players:
				assert_bool(jerseys.has(p.jersey)).override_failure_message(
					"seed %d, %s: duplicate jersey %d" % [seed_value, t, p.jersey]).is_false()
				jerseys[p.jersey] = true


func test_a_finished_three_round_street_draft_still_gives_cpu_teams_ten_players() -> void:
	var s := _session()
	_finish_draft(s)
	# An old save: the Street Draft ran 3 rounds (24 picks), not 10.
	var d := s.state.street_draft
	d.rounds = 3
	d.picks = d.picks.slice(0, 3 * d.teams.size())
	assert_bool(d.is_done()).is_true()
	for t in s.state.team_ids:
		if t == s.state.user_team:
			continue
		assert_int(s._roster_of(t).players.size()).is_equal(s.tuning.roster_cap)


func test_new_run_saves_and_the_slot_summary_shows_it() -> void:
	var s := _session(1)
	assert_array(_saves).contains([1])
	var summary := s.slot_summary(1)
	assert_str(summary["status"]).is_equal(FranchiseSession.SLOT_FRANCHISE)
	assert_str(summary["team"]).is_equal("wreckers")
	assert_int(summary["season"]).is_equal(1)
	assert_int(summary["phase"]).is_equal(FranchiseState.Phase.PRESEASON)
	assert_str(s.slot_summary(0)["status"]).is_equal(FranchiseSession.SLOT_EMPTY)


func test_a_corrupt_slot_reads_as_unreadable_and_can_be_deleted() -> void:
	var s := _session(2)
	var f := FileAccess.open(SAVE_DIR.path_join("slot_2.json"), FileAccess.WRITE)
	f.store_string("{nope")
	f.close()
	var bak := SAVE_DIR.path_join("slot_2.json.bak")
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(bak))
	assert_str(s.slot_summary(2)["status"]).is_equal(FranchiseSession.SLOT_UNREADABLE)
	assert_int(s.delete_run(2)).is_equal(OK)
	assert_str(s.slot_summary(2)["status"]).is_equal(FranchiseSession.SLOT_EMPTY)
	assert_object(s.state).is_null()


func test_every_draft_pick_and_scout_autosaves() -> void:
	var s := _session()
	var draft := s.state.active_draft()
	assert_object(draft).is_not_null()
	assert_bool(draft.is_user_turn()).is_true()
	assert_int(s.next_action()).is_equal(FranchiseSession.Action.DRAFT_PICK)
	var id := draft.unpicked()[0].id
	var before := _saves.size()
	assert_bool(s.draft_scout(id)).is_true()
	assert_int(_saves.size()).is_equal(before + 1)
	assert_bool(s.draft_pick(id)).is_true()
	assert_int(_saves.size()).is_equal(before + 2)
	var loaded := FranchiseSession.new(_service)
	assert_bool(loaded.load_run(0)).is_true()
	assert_int(loaded.state.roster.size()).is_equal(s.state.roster.size())


func test_a_full_draft_then_preseason_game_then_regular_season() -> void:
	var s := _session()
	_finish_draft(s)
	assert_int(s.state.roster.size()).is_equal(s.tuning.roster_cap)
	assert_int(s.next_action()).is_equal(FranchiseSession.Action.PLAY)
	var g := s.next_user_game()
	assert_str(g["kind"]).is_equal(FranchiseSchedule.PRESEASON)
	assert_bool(s.sim_user_game(int(g["id"]))).is_true()
	assert_int(s.next_action()).is_equal(FranchiseSession.Action.ADVANCE)
	assert_bool(s.advance()).is_true()
	assert_int(s.state.phase).is_equal(FranchiseState.Phase.REGULAR)


func test_a_user_week_also_sims_the_other_games_of_that_week() -> void:
	var s := _session()
	_finish_draft(s)
	s.sim_user_game(int(s.next_user_game()["id"]))
	s.advance()
	var g := s.next_user_game()
	var week := int(g["week"])
	assert_bool(s.sim_user_game(int(g["id"]))).is_true()
	for other in s.state.games:
		if other["kind"] == FranchiseSchedule.REGULAR and int(other["week"]) == week:
			assert_bool(other["played"]).is_true()
		elif other["kind"] == FranchiseSchedule.REGULAR and int(other["week"]) > week:
			assert_bool(other["played"]).is_false()


func test_a_whole_season_runs_through_the_session_into_season_two() -> void:
	var s := _session(0, "bandits", 11)
	var guard := 0
	while s.state.season == 1 and guard < 200:
		guard += 1
		match s.next_action():
			FranchiseSession.Action.DRAFT_PICK, FranchiseSession.Action.DRAFT_CUT:
				_finish_draft(s)
			FranchiseSession.Action.PLAY:
				assert_bool(s.sim_user_game(int(s.next_user_game()["id"]))).is_true()
			FranchiseSession.Action.SIM_OTHERS:
				assert_int(s.sim_others()).is_greater(0)
			FranchiseSession.Action.ADVANCE:
				assert_bool(s.advance()).is_true()
			_:
				fail("stuck at %s" % s.next_action())
				return
	assert_int(s.state.season).is_equal(2)
	assert_str(s.state.champion).is_equal("")
	var loaded := FranchiseSession.new(_service)
	assert_bool(loaded.load_run(0)).is_true()
	assert_int(loaded.state.season).is_equal(2)
	assert_object(loaded.state.rookie_draft).is_not_null()
	assert_bool(loaded.state.rookie_draft.is_done()).is_true()


# --- Match launch and results ---

func test_match_config_carries_kits_side_heat_and_rosters() -> void:
	var s := _session()
	_finish_draft(s)
	var g := s.next_user_game()
	var cfg := s.match_config(int(g["id"]))
	var setup: MatchSetup = cfg["setup"]
	var user_home: bool = g["home"] == "wreckers"
	assert_int(cfg["human_team"]).is_equal(0 if user_home else 1)
	assert_str(setup.home_team.team_name).is_equal(s.team_name(g["home"]))
	assert_str(setup.visitor_team.team_name).is_equal(s.team_name(g["away"]))
	assert_int(setup.all_teams.size()).is_equal(8)
	assert_array(setup.validate()).is_empty()
	assert_float(cfg["heat_d"]).is_equal_approx(s.state.heat_d(g), 0.0001)
	assert_int(cfg["opponent_bonus"]).is_equal(s.state.opponent_rating_bonus(g))
	var rosters: Array = cfg["rosters"]
	var user_roster: TeamRoster = rosters[0 if user_home else 1]
	assert_int(user_roster.players.size()).is_equal(s.state.roster.size())
	assert_str(user_roster.players[0].display_name()).is_equal(s.state.roster[0].display_name())
	# The base setup is never changed.
	assert_object(FranchiseSession.DEFAULT_SETUP.home_team).is_not_same(null)
	assert_bool(setup != FranchiseSession.DEFAULT_SETUP).is_true()
	assert_dict(s.match_config(-5)).is_empty()


func test_record_match_takes_touchdowns_for_xp_and_keeps_a_box_score() -> void:
	var s := _session()
	_finish_draft(s)
	var g := s.next_user_game()
	var user_index := 0 if g["home"] == "wreckers" else 1
	var stats := MatchStats.new()
	stats.record(user_index, 2, MatchStats.REC_TD, 2)
	stats.record(user_index, 0, MatchStats.PASS_TD, 2)
	stats.record(user_index, 3, MatchStats.RUSH_TD, 1)
	stats.record(1 - user_index, 1, MatchStats.RUSH_TD, 1)
	assert_int(FranchiseSession.touchdowns(stats, user_index)).is_equal(3)
	var xp_before := s.state.progress.xp_total
	var us := 21
	var them := 7
	var before := _saves.size()
	assert_bool(s.record_match(int(g["id"]), us if user_index == 0 else them,
		them if user_index == 0 else us, stats)).is_true()
	assert_int(_saves.size()).is_equal(before + 1)
	assert_int(s.state.progress.xp_total - xp_before).is_equal(
		s.tuning.xp_win + 3 * s.tuning.xp_per_touchdown)
	var loaded := FranchiseSession.new(_service)
	loaded.load_run(0)
	var box: Dictionary = loaded.state.game(int(g["id"]))["box"]
	assert_int(int(box["home" if user_index == 0 else "away"]["touchdowns"])).is_equal(3)
	# A played game can't be recorded twice.
	assert_bool(s.record_match(int(g["id"]), 1, 0, null)).is_false()


func test_a_tied_playoff_match_is_not_recorded() -> void:
	var s := _session()
	_finish_draft(s)
	s.sim_user_game(int(s.next_user_game()["id"]))
	s.advance()
	while s.state.phase == FranchiseState.Phase.REGULAR:
		var g := s.next_user_game()
		if g.is_empty():
			s.advance()
		else:
			s.sim_user_game(int(g["id"]))
	if s.next_user_game().is_empty():
		return # Missed the playoffs with this seed: nothing to check.
	var semi := s.next_user_game()
	assert_bool(s.record_match(int(semi["id"]), 14, 14, null)).is_false()
	assert_bool(s.state.game(int(semi["id"]))["played"]).is_false()


func test_competitive_records_autosave_and_finalize_when_the_season_ends() -> void:
	var s := _session()
	_finish_draft(s)
	var first := s.next_user_game()
	var preseason_side := 0 if first["home"] == s.state.user_team else 1
	var exhibition_stats := MatchStats.new()
	exhibition_stats.record(preseason_side, 0, MatchStats.PASS_YD, 999)
	assert_bool(s.record_match(int(first["id"]), 30, 0, exhibition_stats)).is_true()
	assert_dict(s.state.records.game_records()).is_empty()
	assert_bool(s.advance()).is_true()

	var game := s.next_user_game()
	var side := 0 if game["home"] == s.state.user_team else 1
	var passer := s.state.roster[0]
	var name := passer.display_name()
	var jersey := passer.jersey
	var stats := MatchStats.new()
	stats.record(side, 0, MatchStats.PASS_YD, 125)
	stats.record(1 - side, 0, MatchStats.PASS_YD, 999)
	assert_bool(s.record_match(int(game["id"]), 21 if side == 0 else 7,
		7 if side == 0 else 21, stats)).is_true()
	var loaded := FranchiseSession.new(_service)
	assert_bool(loaded.load_run(0)).is_true()
	var records := loaded.state.records
	assert_int(records.game_records()[FranchiseRecords.PASSING_YARDS]["value"]).is_equal(125)
	assert_int(records.game_records()[FranchiseRecords.WIN_MARGIN]["value"]).is_equal(14)
	assert_int(records.season_leaders(1)[FranchiseRecords.PASSING_YARDS]["jersey"]).is_equal(jersey)
	assert_dict(records.season_records()).is_empty()

	for i in loaded.state.games.size() + loaded.tuning.playoff_teams + 3:
		if loaded.state.phase == FranchiseState.Phase.OFFSEASON:
			break
		match loaded.next_action():
			FranchiseSession.Action.PLAY:
				assert_bool(loaded.sim_user_game(int(loaded.next_user_game()["id"]))).is_true()
			FranchiseSession.Action.SIM_OTHERS:
				assert_int(loaded.sim_others()).is_greater(0)
			FranchiseSession.Action.ADVANCE:
				assert_bool(loaded.advance()).is_true()
			_:
				fail("Could not finish the season")
				return
	assert_int(loaded.state.phase).is_equal(FranchiseState.Phase.OFFSEASON)
	assert_bool(loaded.load_run(0)).is_true()
	records = loaded.state.records
	assert_int(records.career_totals(name, jersey)[FranchiseRecords.PASSING_YARDS]).is_equal(125)
	assert_int(records.season_records()[FranchiseRecords.PASSING_YARDS]["season"]).is_equal(1)
	assert_int(records.season_records()[FranchiseRecords.PASSING_YARDS]["value"]).is_equal(125)
	var best_margin := 0
	for result in loaded.user_games():
		if result["kind"] != FranchiseSchedule.PRESEASON:
			var home_margin := int(result["home_pts"]) - int(result["away_pts"])
			var user_margin := home_margin if result["home"] == loaded.state.user_team else -home_margin
			best_margin = maxi(best_margin, user_margin)
	assert_int(records.season_records()[FranchiseRecords.WIN_MARGIN]["value"]).is_equal(best_margin)

	var old_save := loaded.state.to_dict()
	old_save.erase("records")
	var legacy := FranchiseState.from_dict(old_save, loaded.tuning)
	assert_dict(legacy.records.game_records()).is_empty()
	assert_dict(legacy.records.season_records()).is_empty()
	assert_dict(legacy.records.career_records()).is_empty()


# --- Quick sim ---

func test_quick_sim_never_ties_when_ties_are_not_allowed_and_favours_the_stronger_team() -> void:
	var sim: FranchiseQuickSim = FranchiseSession.DEFAULT_QUICK_SIM
	assert_array(sim.validate()).is_empty()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var strong_wins := 0
	for i in 400:
		var r := sim.result(75.0, 60.0, rng, false)
		assert_bool(r[0] != r[1]).is_true()
		assert_int(r[0] % sim.points_per_score).is_equal(0)
		if r[0] > r[1]:
			strong_wins += 1
	assert_int(strong_wins).is_greater(300)


func test_heat_level_name_follows_the_ramp() -> void:
	var s := FranchiseSession.new(_service)
	assert_str(s.heat_level_name(0.0)).is_equal("Rookie")
	assert_str(s.heat_level_name(0.35)).is_equal("Pro")
	assert_str(s.heat_level_name(1.0)).is_equal("Legend")


func test_match_config_is_empty_while_street_draft_is_open() -> void:
	var s := _session()
	var g := s.next_user_game()
	assert_dict(s.match_config(int(g["id"]))).is_empty()
	_finish_draft(s)
	assert_dict(s.match_config(int(g["id"]))).is_not_empty()


func test_cpu_drafted_roster_assigns_best_fit_depth_chart() -> void:
	var s := _session()
	_finish_draft(s)
	var cpu_id := ""
	for t in s.state.team_ids:
		if t != s.state.user_team:
			cpu_id = t
			break
	var players: Array[FranchisePlayer] = s.state.cpu_rosters[cpu_id]
	# Make draft pick #0 a pure blocker and draft pick #9 (last pick) an elite QB.
	var blocker := players[0]
	var ace_qb := players[players.size() - 1]
	for r in PlayerData.RATING_NAMES:
		blocker.set_rating(r, 50)
		ace_qb.set_rating(r, 50)
	blocker.set_rating(&"blocking", 95)
	blocker.set_rating(&"strength", 95)
	ace_qb.set_rating(&"throw_accuracy", 96)
	ace_qb.set_rating(&"throw_power", 94)
	ace_qb.set_rating(&"awareness", 92)
	ace_qb.set_rating(&"speed", 88)
	ace_qb.set_rating(&"agility", 88)
	ace_qb.set_rating(&"carrying", 88)
	var roster := s._roster_of(cpu_id)
	assert_int(int(roster.offense_depth.get("QB", -1))).is_equal(ace_qb.jersey)
	var offense := s.depth_formation(Formation.Side.OFFENSE)
	var qb_slot := -1
	for i in offense.slots.size():
		if offense.slots[i].role == &"QB":
			qb_slot = i
			break
	assert_int(qb_slot).is_greater_equal(0)
	var order := roster.depth_order(offense)
	assert_int(roster.players[order[qb_slot]].jersey).is_equal(ace_qb.jersey)


func test_cpu_rosters_age_and_integrate_rookie_draft_picks_in_season_two() -> void:
	var s := _session(0, "wreckers", 9)
	_finish_draft(s)
	assert_int(s.state.cpu_rosters.size()).is_equal(s.tuning.league_size - 1)
	var cpu_id := ""
	for t in s.state.team_ids:
		if t != s.state.user_team:
			cpu_id = t
			break
	var tracked: FranchisePlayer = (s.state.cpu_rosters[cpu_id] as Array[FranchisePlayer])[0]
	tracked.retirement_age = 99
	var initial_age := tracked.age
	var reloaded := FranchiseSession.new(_service)
	assert_bool(reloaded.load_run(0)).is_true()
	assert_int(reloaded.state.cpu_rosters.size()).is_equal(s.tuning.league_size - 1)
	while reloaded.state.phase != FranchiseState.Phase.OFFSEASON:
		match reloaded.next_action():
			FranchiseSession.Action.PLAY:
				assert_bool(reloaded.sim_user_game(int(reloaded.next_user_game()["id"]))).is_true()
			FranchiseSession.Action.SIM_OTHERS:
				assert_int(reloaded.sim_others()).is_greater(0)
			FranchiseSession.Action.ADVANCE:
				assert_bool(reloaded.advance()).is_true()
	var aged: FranchisePlayer = (reloaded.state.cpu_rosters[cpu_id] as Array[FranchisePlayer])[0]
	assert_int(aged.age).is_equal(initial_age + 1)
	# Boost remaining unpicked rookie prospects so CPU's rookie picks beat existing bench players.
	for prospect in reloaded.state.rookie_draft.unpicked():
		for r in PlayerData.RATING_NAMES:
			prospect.ratings[String(r)] = 95
	_finish_draft(reloaded)
	assert_bool(reloaded.advance()).is_true()
	assert_int(reloaded.state.season).is_equal(2)
	var rookie_picks := reloaded.state.rookie_draft.team_picks(cpu_id)
	assert_int(rookie_picks.size()).is_equal(reloaded.tuning.rookie_rounds)
	var s2_roster := reloaded._roster_of(cpu_id)
	assert_int(s2_roster.players.size()).is_equal(reloaded.tuning.roster_cap)
	var names := {}
	for p in s2_roster.players:
		names[p.display_name()] = true
	for pick in rookie_picks:
		assert_bool(names.has(pick.display_name())).is_true()
