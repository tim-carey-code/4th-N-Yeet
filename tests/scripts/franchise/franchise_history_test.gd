# Tests for the Franchise season history and Trophy Room (issue #302): a
# summary is filed once per season at the end of the playoffs, finishes are
# right, totals add up and saves round-trip (older saves load with none).
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"
const ROSTER := "res://data/teams/roster_wreckers.tres"
const TEAMS: Array[String] = ["wreckers", "bandits", "t3", "t4", "t5", "t6", "t7", "t8"]


func _new() -> FranchiseState:
	return FranchiseState.create(load(TUNING), TEAMS, "wreckers", load(ROSTER), "pro", 9)


func _play_phase(s: FranchiseState, rng: RandomNumberGenerator) -> void:
	for g in s.pending_games():
		var hp := rng.randi_range(0, 6) * 7
		var ap := rng.randi_range(0, 6) * 7
		if hp == ap:
			hp += 3
		s.record_result(g["id"], hp, ap)
	if not s.pending_games().is_empty():
		_play_phase(s, rng)


func _run_draft(s: FranchiseState) -> void:
	while true:
		var d := s.active_draft()
		if d == null or d.is_done() or not d.is_user_turn():
			return
		if s.roster.size() >= s.tuning.roster_cap:
			s.cut_player(s.roster.size() - 1)
		s.user_draft_pick(d.unpicked()[0].id)


## Plays a whole season up to the end of the playoffs (champion known).
func _to_playoffs_end(s: FranchiseState, rng: RandomNumberGenerator) -> void:
	if s.season == 1:
		_run_draft(s)
	_play_phase(s, rng)
	assert_bool(s.advance()).is_true()
	_play_phase(s, rng)
	assert_bool(s.advance()).is_true()
	_play_phase(s, rng)
	assert_str(s.champion).is_not_empty()
	assert_int(s.phase).is_equal(FranchiseState.Phase.PLAYOFFS)


func test_history_starts_empty() -> void:
	assert_array(_new().history).is_empty()


func test_each_season_is_filed_once_at_the_end_of_the_playoffs() -> void:
	var s := _new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	_to_playoffs_end(s, rng)
	assert_array(s.history).is_empty()
	assert_bool(s.advance()).is_true()
	assert_int(s.history.size()).is_equal(1)
	var e := s.history[0]
	assert_int(e["season"]).is_equal(1)
	assert_str(e["champion"]).is_equal(s.champion)
	assert_int(int(e["wins"]) + int(e["losses"]) + int(e["ties"])).is_equal(7)
	assert_bool(FranchiseHistory.FINISHES.has(e["finish"])).is_true()
	# Season 2 adds a second entry, the first stays.
	_run_draft(s)
	assert_bool(s.advance()).is_true()
	assert_int(s.season).is_equal(2)
	_to_playoffs_end(s, rng)
	assert_bool(s.advance()).is_true()
	assert_int(s.history.size()).is_equal(2)
	assert_int(s.history[0]["season"]).is_equal(1)
	assert_int(s.history[1]["season"]).is_equal(2)


func test_finish_covers_champion_final_semifinal_and_missed() -> void:
	var s := _new()
	s.seeds = ["wreckers", "bandits", "t3", "t4"]
	assert_str(FranchiseHistory.finish_of(s)).is_equal(FranchiseHistory.SEMIFINAL)
	s.seeds = ["bandits", "t3", "t4", "t5"]
	assert_str(FranchiseHistory.finish_of(s)).is_equal(FranchiseHistory.MISSED)
	s.seeds = ["wreckers", "bandits", "t3", "t4"]
	s.games.append(FranchiseSchedule.new_game(90, 9, FranchiseSchedule.CHAMPIONSHIP, "wreckers", "bandits"))
	s.champion = "bandits"
	assert_str(FranchiseHistory.finish_of(s)).is_equal(FranchiseHistory.RUNNER_UP)
	s.champion = "wreckers"
	assert_str(FranchiseHistory.finish_of(s)).is_equal(FranchiseHistory.CHAMPION)


func test_totals_add_up() -> void:
	var h: Array[Dictionary] = [
		{"season": 1, "wins": 5, "losses": 2, "ties": 0, "finish": "champion", "champion": "a", "seed": 1},
		{"season": 2, "wins": 3, "losses": 3, "ties": 1, "finish": "missed", "champion": "b", "seed": 0}]
	assert_array(FranchiseHistory.all_time_record(h)).is_equal([8, 5, 1])
	assert_int(FranchiseHistory.championships(h)).is_equal(1)


func test_history_survives_save_and_load_and_old_saves_load_empty() -> void:
	var s := _new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	_to_playoffs_end(s, rng)
	s.advance()
	var data := JSON.parse_string(JSON.stringify(s.to_dict())) as Dictionary
	var loaded := FranchiseState.from_dict(data, load(TUNING))
	assert_array(loaded.history).is_equal(s.history)
	data.erase("history")
	assert_array(FranchiseState.from_dict(data, load(TUNING)).history).is_empty()
	data["history"] = [{"nope": 1}, "junk", {"season": 3, "finish": "bogus"}]
	var mended := FranchiseState.from_dict(data, load(TUNING))
	assert_int(mended.history.size()).is_equal(1)
	assert_str(mended.history[0]["finish"]).is_equal(FranchiseHistory.MISSED)
