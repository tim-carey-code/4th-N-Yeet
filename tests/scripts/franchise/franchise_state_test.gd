# Tests for a whole Franchise run (issue #181, docs/gdd/09): preseason, a full
# round robin, top-4 playoffs, the offseason and the next season's Heat.
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"
const ROSTER := "res://data/teams/roster_wreckers.tres"
const TEAMS: Array[String] = ["wreckers", "bandits", "t3", "t4", "t5", "t6", "t7", "t8"]


func _new(difficulty := "pro", seed_value := 9) -> FranchiseState:
	return FranchiseState.create(load(TUNING), TEAMS, "wreckers", load(ROSTER), difficulty, seed_value)


## Plays every pending game of the phase with seeded scores (no ties in the
## playoffs), the user scoring 2 TDs in each of his games.
func _play_phase(s: FranchiseState, rng: RandomNumberGenerator) -> void:
	for g in s.pending_games():
		var hp := rng.randi_range(0, 6) * 7
		var ap := rng.randi_range(0, 6) * 7
		if hp == ap and g["kind"] != FranchiseSchedule.REGULAR:
			hp += 3
		assert_bool(s.record_result(g["id"], hp, ap, {"touchdowns": 2})).is_true()
	# Semifinals add the championship: play that too.
	if not s.pending_games().is_empty():
		_play_phase(s, rng)


## Picks the first board prospect whenever it is the user's turn, cutting a
## bench player first when the roster is at the cap, until the draft is done.
func _run_draft(s: FranchiseState) -> void:
	while true:
		var d := s.active_draft()
		if d == null or d.is_done() or not d.is_user_turn():
			return
		if s.roster.size() >= s.tuning.roster_cap:
			assert_object(s.cut_player(s.roster.size() - 1)).is_not_null()
		assert_bool(s.user_draft_pick(d.unpicked()[0].id)).is_true()


func test_a_bad_start_is_refused() -> void:
	var short_league: Array[String] = ["wreckers", "bandits"]
	assert_object(FranchiseState.create(load(TUNING), short_league, "wreckers", load(ROSTER), "pro", 1)).is_null()
	assert_object(FranchiseState.create(load(TUNING), TEAMS, "nobody", load(ROSTER), "pro", 1)).is_null()
	assert_object(FranchiseState.create(load(TUNING), TEAMS, "wreckers", load(ROSTER), "impossible", 1)).is_null()
	# A roster without enough starters (the Street Draft only fills the bench).
	var thin := TeamRoster.new()
	thin.players.append((load(ROSTER) as TeamRoster).players[0])
	assert_object(FranchiseState.create(load(TUNING), TEAMS, "wreckers", thin, "pro", 1)).is_null()


func test_a_new_franchise_starts_in_the_preseason_with_a_full_schedule() -> void:
	var s := _new()
	assert_int(s.phase).is_equal(FranchiseState.Phase.PRESEASON)
	assert_int(s.season).is_equal(1)
	# The starters only: the Street Draft fills the bench (GDD 09).
	var starters := (load(ROSTER) as TeamRoster).players.size() - s.tuning.bench_spots
	assert_int(s.roster.size()).is_equal(starters)
	assert_int(s.starters_count()).is_equal(s.tuning.roster_cap - s.tuning.bench_spots)
	var pre := s.pending_games()
	assert_int(pre.size()).is_equal(1)
	assert_str(pre[0]["home"]).is_equal("wreckers")
	assert_str(pre[0]["away"]).is_not_equal("wreckers")
	var regular := s.games.filter(func(g: Dictionary) -> bool: return g["kind"] == FranchiseSchedule.REGULAR)
	assert_int(regular.size()).is_equal(28)
	var user_games := regular.filter(func(g: Dictionary) -> bool:
		return g["home"] == "wreckers" or g["away"] == "wreckers")
	assert_int(user_games.size()).is_equal(7)
	for p in s.roster:
		assert_int(p.retirement_age).is_between(31, 38)
		assert_int(p.potential).is_less_equal(99)
	# The Street Draft is open: 30 prospects on the board, 24 picks to come.
	assert_object(s.active_draft()).is_not_null()
	assert_int(s.street_draft.pool.size()).is_equal(s.tuning.street_pool_size)
	assert_int(s.street_draft.total_picks()).is_equal(8 * s.tuning.bench_spots)


func test_a_full_season_runs_through_the_playoffs_into_season_two() -> void:
	var s := _new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	# The Street Draft closes before the preseason game can be played.
	assert_bool(s.record_result(s.pending_games()[0]["id"], 14, 10)).is_false()
	_run_draft(s)
	assert_object(s.active_draft()).is_null()
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_bool(s.record_result(s.pending_games()[0]["id"], 14, 10, {"touchdowns": 1})).is_true()
	assert_bool(s.advance()).is_true()
	for row in s.standings():
		assert_int(int(row["wins"]) + int(row["losses"]) + int(row["ties"])).is_equal(0)
	assert_int(s.progress.xp_total).is_greater(0)
	assert_int(s.progress.scout_points).is_greater_equal(0)
	# Regular season: can't advance until every game is in.
	assert_bool(s.advance()).is_false()
	_play_phase(s, rng)
	var table := s.standings()
	for row in table:
		assert_int(int(row["wins"]) + int(row["losses"]) + int(row["ties"])).is_equal(7)
	assert_bool(s.advance()).is_true()
	assert_int(s.phase).is_equal(FranchiseState.Phase.PLAYOFFS)
	assert_array(s.seeds).is_equal([table[0]["team"], table[1]["team"], table[2]["team"], table[3]["team"]])
	# Semifinals first; the championship appears once both are played.
	var semis := s.pending_games()
	assert_int(semis.size()).is_equal(2)
	assert_bool(s.record_result(semis[0]["id"], 14, 14)).override_failure_message("playoff tie allowed").is_false()
	_play_phase(s, rng)
	var finals := s.games.filter(func(g: Dictionary) -> bool: return g["kind"] == FranchiseSchedule.CHAMPIONSHIP)
	assert_int(finals.size()).is_equal(1)
	assert_str(s.champion).is_equal(FranchiseSchedule.winner(finals[0]))
	assert_bool(s.seeds.has(s.champion)).is_true()
	# Offseason: everyone a year older (or retired), Heat up by the season step.
	var ages := {}
	for p in s.roster:
		ages[p.display_name()] = p.age
	assert_bool(s.advance()).is_true()
	assert_int(s.phase).is_equal(FranchiseState.Phase.OFFSEASON)
	for p in s.roster:
		assert_int(p.age).is_equal(ages[p.display_name()] + 1)
	assert_int(s.roster.size() + s.last_retired.size()).is_equal(ages.size())
	assert_float(s.d_start).is_equal_approx(0.4, 0.0001)
	assert_float(s.d_end).is_equal_approx(0.6, 0.0001)
	# The Rookie Draft is open (2 rounds); it closes before season two starts.
	assert_object(s.active_draft()).is_not_null()
	assert_int(s.rookie_draft.rounds).is_equal(s.tuning.rookie_rounds)
	assert_bool(s.advance()).is_false()
	_run_draft(s)
	assert_object(s.active_draft()).is_null()
	# Season two starts fresh.
	assert_bool(s.advance()).is_true()
	assert_int(s.season).is_equal(2)
	assert_int(s.phase).is_equal(FranchiseState.Phase.PRESEASON)
	assert_str(s.champion).is_empty()
	assert_array(s.seeds).is_empty()
	assert_int(s.pending_games().size()).is_equal(1)


func test_heat_runs_from_d_start_to_d_end_on_pro() -> void:
	var s := _new()
	assert_float(s.d_start).is_equal_approx(0.3, 0.0001)
	assert_float(s.d_end).is_equal_approx(0.5, 0.0001)
	var pre := s.pending_games()[0]
	assert_float(s.heat_d(pre)).is_equal_approx(0.3, 0.0001)
	var by_week := {}
	for g in s.games:
		by_week[int(g["week"])] = g
	# Week 1 is game 0, week 7 is game 6 of 9.
	assert_float(s.heat_d(by_week[1])).is_equal_approx(0.3, 0.0001)
	assert_float(s.heat_d(by_week[7])).is_equal_approx(0.3 + 0.2 * 6.0 / 8.0, 0.0001)
	# The championship (week 9) is the last ramp game: d_end.
	var final := FranchiseSchedule.new_game(99, 9, FranchiseSchedule.CHAMPIONSHIP, "a", "b")
	assert_float(s.heat_d(final)).is_equal_approx(0.5, 0.0001)
	assert_int(s.opponent_rating_bonus(by_week[1])).is_equal(0)
	assert_int(s.opponent_rating_bonus(by_week[3])).is_equal(1)
	assert_int(s.opponent_rating_bonus(final)).is_equal(4)


func test_heat_is_capped_at_one() -> void:
	var s := _new("legend")
	for i in 3:
		var next := DifficultyRamp.next_season(s.d_start, s.d_end, s.tuning.difficulty_levels)
		s.d_start = next[0]
		s.d_end = next[1]
	assert_float(s.d_end).is_equal_approx(1.0, 0.0001)
	assert_float(s.d_start).is_less_equal(1.0)


func test_results_outside_the_phase_or_twice_are_refused() -> void:
	var s := _new()
	var regular := s.games.filter(func(g: Dictionary) -> bool: return g["kind"] == FranchiseSchedule.REGULAR)
	assert_bool(s.record_result(regular[0]["id"], 7, 0)).is_false()
	var pre: Dictionary = s.pending_games()[0]
	assert_bool(s.record_result(pre["id"], -1, 0)).is_false()
	# The Street Draft blocks the preseason game (GDD 09: draft first).
	assert_object(s.active_draft()).is_not_null()
	assert_bool(s.record_result(pre["id"], 21, 14)).is_false()
	_run_draft(s)
	assert_bool(s.record_result(pre["id"], 21, 14)).is_true()
	assert_bool(s.record_result(pre["id"], 21, 14)).is_false()
	assert_bool(s.record_result(9999, 1, 0)).is_false()


func test_user_games_award_attribute_points_alongside_xp() -> void:
	var s := _new()
	_run_draft(s)
	var preseason := s.pending_games()[0]
	assert_bool(s.record_result(preseason["id"], 0, 7)).is_true()
	assert_int(s.progress.unspent_points).is_equal(1)
	assert_int(s.progress.level).is_equal(1)
	assert_bool(s.advance()).is_true()

	var pending := s.pending_games()
	var ai_game: Dictionary = pending.filter(func(g: Dictionary) -> bool:
		return g["home"] != s.user_team and g["away"] != s.user_team)[0]
	assert_bool(s.record_result(ai_game["id"], 7, 0)).is_true()
	assert_int(s.progress.unspent_points).is_equal(1)

	var user_games := pending.filter(func(g: Dictionary) -> bool:
		return g["home"] == s.user_team or g["away"] == s.user_team)
	var away_game: Dictionary = user_games.filter(func(g: Dictionary) -> bool:
		return g["away"] == s.user_team)[0]
	assert_bool(s.record_result(away_game["id"], 0, 7)).is_true()
	assert_int(s.progress.unspent_points).is_equal(3)
	assert_bool(s.record_result(away_game["id"], 0, 7)).is_false()
	assert_int(s.progress.unspent_points).is_equal(3)
	var tie_game: Dictionary = s.pending_games().filter(func(g: Dictionary) -> bool:
		return g["home"] == s.user_team or g["away"] == s.user_team)[0]
	assert_bool(s.record_result(tie_game["id"], 7, 7)).is_true()
	assert_int(s.progress.unspent_points).is_equal(5)
	assert_int(s.progress.level).is_equal(1)

	# 180 XP so far. The next loss earns 1 point plus the level-up point.
	var home_game: Dictionary = s.pending_games().filter(func(g: Dictionary) -> bool:
		return g["home"] == s.user_team)[0]
	assert_bool(s.record_result(home_game["id"], 0, 7)).is_true()
	assert_int(s.progress.unspent_points).is_equal(7)
	assert_int(s.progress.level).is_equal(2)


func test_the_same_seed_plays_the_same_franchise() -> void:
	var a := _new("pro", 4)
	var b := _new("pro", 4)
	assert_str(JSON.stringify(a.to_dict(), "", true)).is_equal(JSON.stringify(b.to_dict(), "", true))
	var c := _new("pro", 5)
	assert_str(JSON.stringify(a.to_dict(), "", true)).is_not_equal(JSON.stringify(c.to_dict(), "", true))
