# Tests for the Street and Rookie drafts (issue #194, docs/gdd/09): the snake
# order, AI teams picking by need + best available, the roster cap around the
# user's picks, scouting with points, and determinism.
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"
const TEAMS: Array[String] = ["wreckers", "bandits", "t3", "t4", "t5", "t6", "t7", "t8"]


func _new(seed_value := 3, tuning: FranchiseTuning = null) -> FranchiseState:
	return FranchiseState.create(tuning if tuning != null else load(TUNING), TEAMS, "wreckers",
		"pro", seed_value)


func _run_draft(s: FranchiseState) -> void:
	while true:
		var d := s.active_draft()
		if d == null or d.is_done() or not d.is_user_turn():
			return
		if s.roster.size() >= s.tuning.roster_cap:
			assert_object(s.cut_player(s.roster.size() - 1)).is_not_null()
		assert_bool(s.user_draft_pick(d.unpicked()[0].id)).is_true()


## The team on the clock at this 0-based slot, per snake order.
func _snake_team(d: FranchiseDraft.Session, slot: int) -> String:
	var n := d.teams.size()
	var pos := slot % n
	if (slot / n) % 2 == 1:
		pos = n - 1 - pos
	return d.teams[pos]


## Plays every pending game until none is left. The user's games are wins (21:7
## or 7:0), so he always tops the standings and reaches the playoffs; AI games
## get a fixed score. Deterministic for a given state.
func _play_user_wins_all(s: FranchiseState) -> void:
	while not s.pending_games().is_empty():
		for g in s.pending_games():
			if g["home"] == s.user_team or g["away"] == s.user_team:
				var user_home: bool = g["home"] == s.user_team
				assert_bool(s.record_result(g["id"], 21 if user_home else 7,
					7 if user_home else 21, {"touchdowns": 2})).is_true()
			else:
				assert_bool(s.record_result(g["id"], 3, 7)).is_true()


## A run from the Street Draft through the playoffs into the offseason, where
## the Rookie Draft is open.
func _reach_offseason(seed_value := 3) -> FranchiseState:
	var s := _new(seed_value)
	_run_draft(s)
	for i in 3: # Preseason, regular season, playoffs: play, then advance.
		_play_user_wins_all(s)
		assert_bool(s.advance()).is_true()
	assert_int(s.phase).is_equal(FranchiseState.Phase.OFFSEASON)
	assert_object(s.rookie_draft).is_not_null()
	return s


func test_the_street_draft_snakes_through_every_team() -> void:
	var s := _new()
	var d := s.street_draft
	assert_int(d.teams.size()).is_equal(8)
	assert_int(d.rounds).is_equal(s.tuning.roster_cap)
	assert_int(d.total_picks()).is_equal(8 * s.tuning.roster_cap)
	assert_array(d.teams).contains(s.user_team)
	assert_str(d.kind).is_equal(FranchiseDraft.STREET)
	assert_int(d.pool.size()).is_equal(s.tuning.street_pool_size)
	_run_draft(s)
	d = s.street_draft
	assert_bool(d.is_done()).is_true()
	assert_int(d.picks.size()).is_equal(8 * s.tuning.roster_cap)
	# Every slot was picked by its snake-order team; the user picked once a round.
	var user_picks := 0
	for i in d.picks.size():
		assert_str(d.picks[i]["team"]).is_equal(_snake_team(d, i))
		if d.picks[i]["team"] == s.user_team:
			user_picks += 1
	assert_int(user_picks).is_equal(s.tuning.roster_cap)
	# All 10 roster spots are filled; the rest of the 96-player pool went undrafted.
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_int(d.unpicked().size()).is_equal(s.tuning.street_pool_size - 8 * s.tuning.roster_cap)
	assert_object(s.active_draft()).is_null()
	# Every CPU team also drafted 10 unique players.
	for t in d.teams:
		assert_int(d.team_picks(t).size()).is_equal(s.tuning.roster_cap)
	# Jerseys stay unique across all drafted players.
	var jerseys := {}
	for p in s.roster:
		assert_bool(jerseys.has(p.jersey)).override_failure_message("duplicate jersey %d" % p.jersey).is_false()
		jerseys[p.jersey] = true
	# Every drafted player is a real roster player with a full rating set.
	for p in s.roster:
		assert_str(p.display_name()).contains(" ")
		for r in PlayerData.RATING_NAMES:
			assert_int(p.get_rating(r)).is_between(s.tuning.prospect_rating_min,
				mini(s.tuning.prospect_rating_max + s.tuning.prospect_archetype_boost, s.tuning.rating_cap))


func test_the_user_can_only_pick_on_his_turn_from_the_board() -> void:
	var s := _new()
	var d := s.active_draft()
	while not d.is_user_turn():
		assert_bool(d.ai_pick(s.tuning)).is_true()
	# An unknown prospect never picks, not even on his turn.
	assert_bool(s.user_draft_pick(9999)).is_false()
	assert_int(s.roster.size()).is_equal(0)
	assert_bool(s.user_draft_pick(d.unpicked()[0].id)).is_true()
	assert_int(s.roster.size()).is_equal(1)
	# The AI picks ran after his pick: the draft is done or back on his turn.
	assert_int(d.picks.size()).is_greater(1)
	assert_bool(d.is_done() or d.is_user_turn()).is_true()
	# A picked prospect can't be picked twice.
	var his_first: int = d.picks.filter(func(pick: Dictionary) -> bool:
		return pick["team"] == s.user_team)[0]["prospect_id"]
	assert_bool(s.user_draft_pick(his_first)).is_false()


func test_ai_teams_pick_best_available_within_the_noise() -> void:
	var s := _new(5)
	var d := s.street_draft
	while not d.is_user_turn():
		assert_bool(d.ai_pick(s.tuning)).is_true()
	assert_int(d.picks.size()).is_equal(d.teams.find(s.user_team))
	# Every AI pick is within draft_ai_noise of the best score that was on the
	# board at its moment: nothing left now may beat it by more than the noise.
	for pick in d.picks:
		var picked := d.find_prospect(int(pick["prospect_id"]))
		assert_object(picked).is_not_null()
		for p in d.unpicked():
			assert_int(picked.draft_score() + s.tuning.draft_ai_noise) \
				.is_greater_equal(p.draft_score())


func test_a_full_draft_plays_the_same_for_the_same_seed() -> void:
	var a := _new(6)
	var b := _new(6)
	_run_draft(a)
	_run_draft(b)
	assert_str(JSON.stringify(a.street_draft.to_dict(), "", true)) \
		.is_equal(JSON.stringify(b.street_draft.to_dict(), "", true))
	assert_str(JSON.stringify(a.to_dict(), "", true)).is_equal(JSON.stringify(b.to_dict(), "", true))
	var c := _new(7)
	_run_draft(c)
	assert_str(JSON.stringify(c.street_draft.to_dict(), "", true)) \
		.is_not_equal(JSON.stringify(a.street_draft.to_dict(), "", true))


func test_the_roster_cap_blocks_rookie_picks_until_a_cut() -> void:
	var s := _reach_offseason(3)
	var d := s.rookie_draft
	# Top the roster back up to the cap (a retirement may have freed a spot):
	# the draft now waits for a cut (GDD 09: cutting a player to make room).
	while s.roster.size() < s.tuning.roster_cap:
		var filler := FranchisePlayer.new()
		filler.first_name = "Filler"
		filler.last_name = str(s.roster.size())
		filler.retirement_age = 99
		s.roster.append(filler)
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	while not d.is_user_turn():
		assert_bool(d.ai_pick(s.tuning)).is_true()
	var target: int = d.unpicked()[0].id
	assert_bool(s.user_draft_pick(target)).is_false()
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_object(s.active_draft()).is_not_null()
	# A cut makes room; the pick lands and the cap holds again.
	assert_object(s.cut_player(s.starters_count())).is_not_null()
	assert_bool(s.user_draft_pick(target)).is_true()
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_bool(d.is_picked(target)).is_true()


func test_first_scout_shows_a_grade_range_and_the_floor_stops_spending() -> void:
	var s := _new()
	var d := s.active_draft()
	var t := s.tuning
	var p := d.unpicked()[0]
	p.potential = 76
	assert_bool(s.scout_prospect(p.id)).is_true()
	assert_str(p.estimated_grade_range(t)).is_equal("C-B")
	assert_int(s.progress.scout_points).is_equal(t.scout_points_start - t.scout_cost_per_step)
	for i in range(1, 4):
		assert_bool(s.scout_prospect(p.id)).is_true()
	assert_bool(p.can_scout(t)).is_false()
	assert_bool(s.scout_prospect(p.id)).is_false()
	assert_int(p.scouted_points).is_equal(4)
	assert_int(s.progress.scout_points).is_equal(t.scout_points_start - 4 * t.scout_cost_per_step)
	assert_bool(s.scout_prospect(9999)).is_false()


func test_earning_scout_points_from_a_win() -> void:
	var s := _new()
	_run_draft(s)
	var t := s.tuning
	var before := s.progress.scout_points
	assert_bool(s.record_result(s.pending_games()[0]["id"], 21, 7, {"challenges": 2})).is_true()
	assert_int(s.progress.scout_points).is_equal(before + t.scout_points_per_win
		+ 2 * t.scout_points_per_challenge)


func test_the_rookie_draft_runs_two_rounds_in_the_offseason() -> void:
	var s := _reach_offseason(3)
	var d := s.rookie_draft
	assert_str(d.kind).is_equal(FranchiseDraft.ROOKIE)
	assert_int(d.rounds).is_equal(s.tuning.rookie_rounds)
	assert_int(d.pool.size()).is_equal(s.tuning.rookie_pool_size)
	assert_int(d.total_picks()).is_equal(2 * 8)
	# Season 2 waits for the draft.
	assert_bool(s.advance()).is_false()
	_run_draft(s)
	assert_bool(d.is_done()).is_true()
	assert_int(d.picks.size()).is_equal(2 * 8)
	assert_int(d.unpicked().size()).is_equal(s.tuning.rookie_pool_size - 2 * 8)
	assert_bool(s.advance()).is_true()
	assert_int(s.season).is_equal(2)
	assert_object(s.active_draft()).is_null()


func test_tuning_validates_street_pool_and_duplicate_archetype_penalty() -> void:
	var t := (load(TUNING) as FranchiseTuning).duplicate() as FranchiseTuning
	assert_array(t.validate()).is_empty()
	t.street_pool_size = t.league_size * t.roster_cap - 1
	assert_array(t.validate()).contains(["street_pool_size must cover a pick for every team and roster spot"])
	t.street_pool_size = t.league_size * t.roster_cap
	t.draft_ai_duplicate_archetype_penalty = -1
	assert_array(t.validate()).contains(["draft_ai_duplicate_archetype_penalty must be 0 or more"])


func test_ai_duplicate_archetype_penalty_spreads_drafted_archetypes() -> void:
	var t := (load(TUNING) as FranchiseTuning).duplicate() as FranchiseTuning
	t.draft_ai_noise = 0
	var make_pool := func() -> Array[FranchiseProspects.Prospect]:
		var pool: Array[FranchiseProspects.Prospect] = []
		for i in 4:
			var p := FranchiseProspects.Prospect.new()
			p.id = i + 1
			p.first_name = "Fast"
			p.last_name = str(i)
			p.archetype = PlayerData.Archetype.SPEEDSTER
			p.potential = 90
			for r in PlayerData.RATING_NAMES:
				p.ratings[String(r)] = 70
			pool.append(p)
		for i in 4:
			var p := FranchiseProspects.Prospect.new()
			p.id = 10 + i
			p.first_name = "Hands"
			p.last_name = str(i)
			p.archetype = PlayerData.Archetype.POSSESSION
			p.potential = 88
			for r in PlayerData.RATING_NAMES:
				p.ratings[String(r)] = 70
			pool.append(p)
		return pool
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	# Without penalty, CPU takes two SPEEDSTERs (score 250 vs 246).
	t.draft_ai_duplicate_archetype_penalty = 0
	var d0 := FranchiseDraft.Session.create(FranchiseDraft.STREET, 1, ["cpu", "user"], "user", 2, make_pool.call(), 1, rng)
	d0.teams = ["cpu", "user"]
	d0.ai_pick(t)
	d0.user_pick(d0.unpicked()[0].id)
	d0.user_pick(d0.unpicked()[0].id)
	d0.ai_pick(t)
	assert_int(d0.team_picks("cpu")[0].archetype).is_equal(PlayerData.Archetype.SPEEDSTER)
	assert_int(d0.team_picks("cpu")[1].archetype).is_equal(PlayerData.Archetype.SPEEDSTER)
	# With penalty = 6, duplicate SPEEDSTER drops to 244 < 246, so CPU diversifies.
	t.draft_ai_duplicate_archetype_penalty = 6
	var d1 := FranchiseDraft.Session.create(FranchiseDraft.STREET, 1, ["cpu", "user"], "user", 2, make_pool.call(), 1, rng)
	d1.teams = ["cpu", "user"]
	d1.ai_pick(t)
	d1.user_pick(d1.unpicked()[0].id)
	d1.user_pick(d1.unpicked()[0].id)
	d1.ai_pick(t)
	assert_int(d1.team_picks("cpu")[0].archetype).is_equal(PlayerData.Archetype.SPEEDSTER)
	assert_int(d1.team_picks("cpu")[1].archetype).is_equal(PlayerData.Archetype.POSSESSION)
	# Existing roster archetypes carry into later drafts (e.g. Rookie Draft).
	var d2 := FranchiseDraft.Session.create(FranchiseDraft.ROOKIE, 1, ["cpu", "user"], "user", 1, make_pool.call(), 1, rng)
	d2.teams = ["cpu", "user"]
	d2.ai_pick(t, {"cpu": {PlayerData.Archetype.SPEEDSTER: 1}})
	assert_int(d2.team_picks("cpu")[0].archetype).is_equal(PlayerData.Archetype.POSSESSION)
