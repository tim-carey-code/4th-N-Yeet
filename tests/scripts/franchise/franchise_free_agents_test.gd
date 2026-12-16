# Tests for the Franchise Free Agents pool (issue #266): cut players land in it,
# undrafted prospects join it when a draft ends, a baseline of low-tier depth is
# generated, signing needs a roster spot, the offseason ages and retires the
# pool and tops it back up, and the pool survives a save round trip.
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"
const TEAMS: Array[String] = ["wreckers", "bandits", "t3", "t4", "t5", "t6", "t7", "t8"]


func _new(seed_value := 9) -> FranchiseState:
	return FranchiseState.create(load(TUNING), TEAMS, "wreckers", "pro", seed_value)


## Picks the first board prospect on every user turn until the draft is done.
func _run_draft(s: FranchiseState) -> void:
	while true:
		var d := s.active_draft()
		if d == null or d.is_done() or not d.is_user_turn():
			return
		if s.roster.size() >= s.tuning.roster_cap:
			assert_object(s.cut_player(s.roster.size() - 1)).is_not_null()
		assert_bool(s.user_draft_pick(d.unpicked()[0].id)).is_true()


## Plays every pending game of the phase (no playoff ties).
func _play_phase(s: FranchiseState) -> void:
	for g in s.pending_games():
		var home_pts := 21 if int(g["id"]) % 2 == 0 else 14
		assert_bool(s.record_result(g["id"], home_pts, 7)).is_true()
	if not s.pending_games().is_empty():
		_play_phase(s)


## From a new franchise to the start of the offseason (Rookie Draft open).
func _to_offseason(s: FranchiseState) -> void:
	_run_draft(s)
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	assert_int(s.phase).is_equal(FranchiseState.Phase.OFFSEASON)


func test_a_new_franchise_has_no_free_agents_until_the_street_draft_ends() -> void:
	var s := _new()
	assert_int(s.free_agents.size()).is_equal(0)
	_run_draft(s)
	var left := s.street_draft.unpicked()
	# The undrafted prospects are the pool: 96 - 8 teams x 10 picks = 16.
	assert_int(left.size()).is_equal(s.tuning.street_pool_size - s.tuning.league_size * s.tuning.roster_cap)
	assert_int(s.free_agents.size()).is_equal(left.size())
	# Same seed, same pool.
	var again := _new()
	_run_draft(again)
	assert_array(again.free_agents.map(func(p: FranchisePlayer) -> String: return p.display_name())) \
		.is_equal(s.free_agents.map(func(p: FranchisePlayer) -> String: return p.display_name()))


func test_signing_is_refused_while_a_draft_is_open() -> void:
	var s := _new()
	s.free_agents.append(FranchisePlayer.from_prospect(s.street_draft.unpicked()[0]))
	assert_object(s.active_draft()).is_not_null()
	assert_bool(s.sign_free_agent(0)).is_false()
	assert_int(s.roster.size()).is_equal(0)
	assert_int(s.free_agents.size()).is_equal(1)


func test_free_agents_do_not_share_a_name_with_the_roster() -> void:
	var s := _new()
	_run_draft(s)
	assert_int(s.roster.size()).is_greater(0)
	assert_int(s.free_agents.size()).is_greater(0)
	var names := {}
	for p in s.roster:
		names[p.display_name()] = true
	for p in s.free_agents:
		assert_bool(names.has(p.display_name())).is_false()
		names[p.display_name()] = true


func test_a_cut_player_joins_the_free_agents() -> void:
	var s := _new()
	_run_draft(s)
	var before := s.free_agents.size()
	var cut_name := s.roster[s.roster.size() - 1].display_name()
	var cut := s.cut_player(s.roster.size() - 1)
	assert_object(cut).is_not_null()
	assert_str(cut.display_name()).is_equal(cut_name)
	# The pool is at its cap after the draft, so the weakest player leaves.
	assert_int(s.free_agents.size()).is_equal(mini(before + 1, s.tuning.free_agent_cap))
	assert_int(s.free_agents.size()).is_less_equal(s.tuning.free_agent_cap)


func test_a_refused_cut_adds_nobody() -> void:
	var s := _new()
	# Mid-draft empty roster rejects cuts without adding anyone.
	assert_object(s.cut_player(-1)).is_null()
	assert_object(s.cut_player(0)).is_null()
	assert_int(s.free_agents.size()).is_equal(0)
	_run_draft(s)
	while s.roster.size() > s.starters_count():
		assert_object(s.cut_player(s.roster.size() - 1)).is_not_null()
	var before := s.free_agents.size()
	assert_object(s.cut_player(-1)).is_null()
	assert_object(s.cut_player(99)).is_null()
	# Cutting at the starters floor is refused and adds nobody.
	assert_object(s.cut_player(0)).is_null()
	assert_int(s.free_agents.size()).is_equal(before)


func test_undrafted_street_prospects_become_free_agents() -> void:
	var s := _new()
	var draft := s.street_draft
	assert_bool(draft.is_done()).is_false()
	_run_draft(s)
	assert_bool(draft.is_done()).is_true()
	var left := draft.unpicked()
	assert_int(left.size()).is_greater(0)
	assert_int(s.free_agents.size()).is_equal(left.size())
	var names := s.free_agents.map(func(p: FranchisePlayer) -> String: return p.display_name())
	for prospect in left:
		assert_bool(names.has(prospect.display_name())).is_true()


func test_undrafted_rookies_become_free_agents_after_the_rookie_draft() -> void:
	var s := _new()
	_to_offseason(s)
	var draft := s.rookie_draft
	_run_draft(s)
	assert_bool(draft.is_done()).is_true()
	var left := draft.unpicked()
	assert_int(left.size()).is_greater(0)
	var names := s.free_agents.map(func(p: FranchisePlayer) -> String: return p.display_name())
	for prospect in left:
		assert_bool(names.has(prospect.display_name())).is_true()
	assert_int(s.free_agents.size()).is_less_equal(s.tuning.free_agent_cap)


func test_signing_a_free_agent_moves_him_to_the_roster() -> void:
	var s := _new()
	_run_draft(s)
	var cut := s.cut_player(s.roster.size() - 1)
	var index := s.free_agents.find(cut)
	assert_int(index).is_greater_equal(0)
	var before := s.free_agents.size()
	assert_bool(s.sign_free_agent(index)).is_true()
	assert_int(s.free_agents.size()).is_equal(before - 1)
	assert_bool(s.roster.has(cut)).is_true()
	assert_bool(s.free_agents.has(cut)).is_false()
	# Every jersey on the roster stays unique.
	var jerseys := {}
	for p in s.roster:
		assert_bool(jerseys.has(p.jersey)).is_false()
		jerseys[p.jersey] = true


func test_signing_is_blocked_at_the_roster_cap() -> void:
	var s := _new()
	_run_draft(s)
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	var before := s.free_agents.size()
	assert_bool(s.sign_free_agent(0)).is_false()
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_int(s.free_agents.size()).is_equal(before)
	assert_bool(s.sign_free_agent(-1)).is_false()
	assert_bool(s.sign_free_agent(999)).is_false()


func test_the_pool_never_grows_past_its_cap_and_the_weakest_leave_first() -> void:
	var s := _new()
	_run_draft(s)
	# Fill the pool with strong players; the cut goes in on top of the cap.
	for p in s.free_agents:
		for r in PlayerData.RATING_NAMES:
			p.set_rating(r, 90)
	while s.free_agents.size() < s.tuning.free_agent_cap:
		s.free_agents.append(s.free_agents[0])
	var weak := s.roster[s.roster.size() - 1]
	for r in PlayerData.RATING_NAMES:
		weak.set_rating(r, 45)
	s.cut_player(s.roster.size() - 1)
	assert_int(s.free_agents.size()).is_equal(s.tuning.free_agent_cap)
	assert_bool(s.free_agents.has(weak)).is_false()


func test_the_offseason_ages_and_retires_free_agents_and_tops_up_the_pool() -> void:
	var s := _new()
	_run_draft(s)
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	# Two free agents: one stays on, one is at his retirement age next year.
	var stays := s.free_agents[0]
	stays.retirement_age = 99
	var retires := s.free_agents[1]
	retires.retirement_age = retires.age + 1
	var stays_age := stays.age
	var kept := s.free_agents.size() - 1
	assert_bool(s.advance()).is_true()
	assert_int(s.phase).is_equal(FranchiseState.Phase.OFFSEASON)
	assert_int(stays.age).is_equal(stays_age + 1)
	assert_bool(s.free_agents.has(stays)).is_true()
	assert_bool(s.free_agents.has(retires)).is_false()
	assert_int(s.free_agents.size()).is_greater_equal(mini(kept, s.tuning.free_agent_floor))
	assert_int(s.free_agents.size()).is_less_equal(s.tuning.free_agent_cap)


func test_an_empty_pool_is_refilled_to_the_floor_in_the_offseason() -> void:
	var s := _new()
	_run_draft(s)
	s.free_agents.clear()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	assert_int(s.free_agents.size()).is_equal(s.tuning.free_agent_floor)


func test_the_pool_round_trips_through_a_save() -> void:
	var s := _new()
	_run_draft(s)
	s.cut_player(s.roster.size() - 1)
	var copy := FranchiseState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())), s.tuning)
	assert_int(copy.free_agents.size()).is_equal(s.free_agents.size())
	for i in s.free_agents.size():
		assert_dict(copy.free_agents[i].to_dict()).is_equal(s.free_agents[i].to_dict())


func test_an_older_save_without_a_pool_loads_with_an_empty_one() -> void:
	var s := _new()
	var data := s.to_dict()
	data.erase("free_agents")
	var copy := FranchiseState.from_dict(data, s.tuning)
	assert_object(copy).is_not_null()
	assert_int(copy.free_agents.size()).is_equal(0)


func test_the_tuning_validates_the_free_agent_values() -> void:
	var t := (load(TUNING) as FranchiseTuning).duplicate() as FranchiseTuning
	assert_array(t.validate()).is_empty()
	t.free_agent_cap = 2
	assert_array(t.validate()).is_not_empty()
	t.free_agent_cap = 16
	t.free_agent_rating_max = t.free_agent_rating_min - 1
	assert_array(t.validate()).is_not_empty()


func test_undrafted_shortfall_tops_up_and_offseason_uses_distinct_seed() -> void:
	var t := (load(TUNING) as FranchiseTuning).duplicate() as FranchiseTuning
	t.street_pool_size = t.league_size * t.roster_cap
	var s := FranchiseState.create(t, TEAMS, "wreckers", "pro", 12)
	_run_draft(s)
	assert_int(s.free_agents.size()).is_equal(t.free_agent_start_size)
	var post_draft_names := s.free_agents.map(func(p: FranchisePlayer) -> String: return p.display_name())
	s.free_agents.clear()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	_play_phase(s)
	assert_bool(s.advance()).is_true()
	assert_int(s.free_agents.size()).is_equal(t.free_agent_floor)
	var offseason_names := s.free_agents.map(func(p: FranchisePlayer) -> String: return p.display_name())
	assert_array(offseason_names).is_not_equal(post_draft_names.slice(0, offseason_names.size()))
