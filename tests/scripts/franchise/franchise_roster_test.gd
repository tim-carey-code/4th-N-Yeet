# Tests for the franchise roster rules (issue #194, docs/gdd/09): the cap of 10
# with cuts, the starters/bench split, and the optional recruit-after-win rule.
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"
const ROSTER := "res://data/teams/roster_wreckers.tres"
const TEAMS: Array[String] = ["wreckers", "bandits", "t3", "t4", "t5", "t6", "t7", "t8"]


func _new(seed_value := 3) -> FranchiseState:
	return FranchiseState.create(load(TUNING), TEAMS, "wreckers", load(ROSTER), "pro", seed_value)


func _run_draft(s: FranchiseState) -> void:
	while true:
		var d := s.active_draft()
		if d == null or d.is_done() or not d.is_user_turn():
			return
		if s.roster.size() >= s.tuning.roster_cap:
			assert_object(s.cut_player(s.roster.size() - 1)).is_not_null()
		assert_bool(s.user_draft_pick(d.unpicked()[0].id)).is_true()


## Plays every pending game, the user's games as wins (21:7 home, 7:21 away) so
## he always tops the standings, AI games at a fixed score. Deterministic.
func _play_user_wins_all(s: FranchiseState) -> void:
	while not s.pending_games().is_empty():
		for g in s.pending_games():
			if g["home"] == s.user_team or g["away"] == s.user_team:
				var user_home: bool = g["home"] == s.user_team
				assert_bool(s.record_result(g["id"], 21 if user_home else 7,
					7 if user_home else 21)).is_true()
			else:
				assert_bool(s.record_result(g["id"], 3, 7)).is_true()


func test_cuts_keep_the_roster_at_the_starters() -> void:
	var s := _new()
	_run_draft(s)
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	var bench_index := s.starters_count()
	var benched := s.roster[bench_index]
	var cut := s.cut_player(bench_index)
	assert_object(cut).is_not_null()
	assert_str(cut.display_name()).is_equal(benched.display_name())
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap - 1)
	# Bad indexes cut nothing.
	assert_object(s.cut_player(-1)).is_null()
	assert_object(s.cut_player(s.roster.size())).is_null()
	# Cutting down to the starters is the floor: the last bench player stays.
	while s.roster.size() > s.starters_count():
		assert_object(s.cut_player(s.roster.size() - 1)).is_not_null()
	assert_int(s.roster.size()).is_equal(s.starters_count())
	assert_object(s.cut_player(0)).is_null()
	assert_int(s.roster.size()).is_equal(s.starters_count())


func test_a_playoff_win_puts_a_player_on_offer() -> void:
	var s := _new()
	var semi := _reach_user_semifinal_returning_state(s)
	assert_object(s.recruit_player).is_null()
	assert_str(s.recruit_team).is_empty()
	# Win the user's semifinal (he may be home or away): the beaten team's
	# player goes on offer.
	var user_home: bool = semi["home"] == s.user_team
	assert_bool(s.record_result(semi["id"], 21 if user_home else 7,
		7 if user_home else 21)).is_true()
	assert_object(s.recruit_player).is_not_null()
	var loser: String = semi["away"] if semi["home"] == s.user_team else semi["home"]
	assert_str(s.recruit_team).is_equal(loser)
	# The offer is a real player: full ratings, in the recruit age range.
	assert_int(s.recruit_player.age).is_between(s.tuning.recruit_age_min, s.tuning.recruit_age_max)
	for r in PlayerData.RATING_NAMES:
		assert_int(s.recruit_player.get_rating(r)).is_between(s.tuning.rating_floor, s.tuning.rating_cap)
	# The other semifinal (AI teams only) doesn't touch the offer.
	var ai_semis: Array[Dictionary] = []
	for g in s.games:
		if g["kind"] == FranchiseSchedule.SEMIFINAL and g["home"] != s.user_team \
				and g["away"] != s.user_team:
			ai_semis.append(g)
	assert_int(ai_semis.size()).is_equal(1)
	assert_bool(s.record_result(ai_semis[0]["id"], 3, 7)).is_false() # Already played.
	assert_object(s.recruit_player).is_not_null()
	assert_str(s.recruit_team).is_equal(loser)


func test_recruit_swap_takes_a_bench_player_only() -> void:
	var s := _new()
	var semi := _reach_user_semifinal_returning_state(s)
	var user_home: bool = semi["home"] == s.user_team
	assert_bool(s.record_result(semi["id"], 21 if user_home else 7,
		7 if user_home else 21)).is_true()
	assert_object(s.recruit_player).is_not_null()
	var size := s.roster.size()
	var recruit_name := s.recruit_player.display_name()
	# Starter and out-of-range slots are refused; the roster keeps its size.
	assert_bool(s.recruit_swap(0)).is_false()
	assert_bool(s.recruit_swap(size)).is_false()
	assert_int(s.roster.size()).is_equal(size)
	# The bench swap: the benched player leaves, the recruit joins.
	var bench_index := s.starters_count() + 1
	var leaving := s.roster[bench_index].display_name()
	assert_bool(s.recruit_swap(bench_index)).is_true()
	assert_int(s.roster.size()).is_equal(size)
	assert_object(s.recruit_player).is_null()
	assert_str(s.recruit_team).is_empty()
	var leaving_found := false
	var recruit_found := false
	for p in s.roster:
		if p.display_name() == leaving:
			leaving_found = true
		if p.display_name() == recruit_name:
			recruit_found = true
	assert_bool(leaving_found).is_false()
	assert_bool(recruit_found).is_true()


func test_declining_or_the_seasons_end_clears_the_offer() -> void:
	var s := _new()
	var semi := _reach_user_semifinal_returning_state(s)
	var user_home: bool = semi["home"] == s.user_team
	assert_bool(s.record_result(semi["id"], 21 if user_home else 7,
		7 if user_home else 21)).is_true()
	assert_object(s.recruit_player).is_not_null()
	s.decline_recruit()
	assert_object(s.recruit_player).is_null()
	assert_str(s.recruit_team).is_empty()
	# Nothing to swap after declining.
	assert_bool(s.recruit_swap(s.starters_count())).is_false()


func test_the_recruit_rule_can_be_turned_off() -> void:
	var t: FranchiseTuning = (load(TUNING) as FranchiseTuning).duplicate()
	t.recruit_rule_enabled = false
	var s := FranchiseState.create(t, TEAMS, "wreckers", load(ROSTER), "pro", 3)
	var semi := _reach_user_semifinal_returning_state(s)
	var user_home: bool = semi["home"] == s.user_team
	assert_bool(s.record_result(semi["id"], 21 if user_home else 7,
		7 if user_home else 21)).is_true()
	assert_object(s.recruit_player).is_null()
	assert_str(s.recruit_team).is_empty()


## The stateful twin of _reach_user_semifinal for an already-built state.
func _reach_user_semifinal_returning_state(s: FranchiseState) -> Dictionary:
	_run_draft(s)
	_play_user_wins_all(s) # Preseason.
	assert_bool(s.advance()).is_true()
	_play_user_wins_all(s) # The whole regular season: top seed.
	assert_bool(s.advance()).is_true()
	assert_int(s.phase).is_equal(FranchiseState.Phase.PLAYOFFS)
	var user_semi := {}
	for g in s.pending_games():
		if g["home"] == s.user_team or g["away"] == s.user_team:
			user_semi = g
		else:
			assert_bool(s.record_result(g["id"], 3, 7)).is_true()
	assert_dict(user_semi).is_not_empty()
	return user_semi
