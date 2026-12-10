extends GdUnitTestSuite

const Record := preload("res://scripts/franchise/franchise_records.gd")


func _player(name_in: String, jersey: int) -> FranchisePlayer:
	var player := FranchisePlayer.new()
	player.first_name = name_in
	player.last_name = "Rook"
	player.jersey = jersey
	return player


func test_game_records_break_and_ties_keep_the_first_holder() -> void:
	var records := Record.new()
	var roster: Array[FranchisePlayer] = [_player("Zed", 8), _player("Ace", 12)]
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.PASS_YD, 999)
	stats.record(1, 0, MatchStats.PASS_YD, 120)
	stats.record(1, 1, MatchStats.PASS_YD, 120)
	stats.record(1, 99, MatchStats.PASS_YD, 999)
	assert_bool(records.record_game_stats(1, 1, stats, 1, roster, 7)).is_true()
	assert_dict(records.game_records()[Record.PASSING_YARDS]).is_equal({
		"value": 120, "name": "Zed Rook", "jersey": 8, "season": 1, "game_id": 1,
	})

	stats.reset()
	stats.record(1, 1, MatchStats.PASS_YD, 120)
	assert_bool(records.record_game_stats(1, 2, stats, 1, roster, 7)).is_true()
	assert_int(records.game_records()[Record.PASSING_YARDS]["jersey"]).is_equal(8)
	assert_int(records.game_records()[Record.WIN_MARGIN]["game_id"]).is_equal(1)

	stats.record(1, 1, MatchStats.PASS_YD, 1)
	assert_bool(records.record_game_stats(1, 3, stats, 1, roster, 10)).is_true()
	assert_int(records.game_records()[Record.PASSING_YARDS]["jersey"]).is_equal(12)
	assert_int(records.game_records()[Record.WIN_MARGIN]["value"]).is_equal(10)
	assert_int(records.game_records()[Record.WIN_MARGIN]["game_id"]).is_equal(3)


func test_stat_categories_and_career_totals_use_the_recorded_player_identity() -> void:
	var records := Record.new()
	var player := _player("Ace", 12)
	var roster: Array[FranchisePlayer] = [player]
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.RUSH_YD, 60)
	stats.record(0, 0, MatchStats.RUSH_TD, 2)
	stats.record(0, 0, MatchStats.REC_TD, 1)
	stats.record(0, 0, MatchStats.DEF_TD, 1)
	stats.record(0, 0, MatchStats.PASS_TD, 3)
	stats.record(0, 0, MatchStats.SACK, 2)
	stats.record(0, 0, MatchStats.INTERCEPTION, 1)
	assert_bool(records.record_game_stats(1, 1, stats, 0, roster, -4)).is_true()
	var game := records.game_records()
	assert_bool(game.has(Record.WIN_MARGIN)).is_false()
	assert_int(game[Record.RUSHING_YARDS]["value"]).is_equal(60)
	assert_int(game[Record.TOUCHDOWNS]["value"]).is_equal(4)
	assert_int(game[Record.PASSING_TOUCHDOWNS]["value"]).is_equal(3)
	assert_int(game[Record.SACKS]["value"]).is_equal(2)
	assert_int(game[Record.INTERCEPTIONS]["value"]).is_equal(1)
	records.commit_season_leaders(1)

	var replacement := _player("Bo", 5)
	roster = [replacement, player]
	stats.reset()
	stats.record(0, 1, MatchStats.RUSH_YD, 20)
	assert_bool(records.record_game_stats(2, 1, stats, 0, roster, 0)).is_true()
	assert_int(records.career_totals("Ace Rook", 12)[Record.RUSHING_YARDS]).is_equal(80)
	assert_int(records.career_records()[Record.RUSHING_YARDS]["value"]).is_equal(80)
	assert_int(records.season_leaders(2)[Record.RUSHING_YARDS]["value"]).is_equal(20)
	assert_dict(records.career_totals("Bo Rook", 5)).is_empty()


func test_signed_yardage_can_change_the_leader_and_completed_season_ties_are_retained() -> void:
	var records := Record.new()
	var roster: Array[FranchisePlayer] = [_player("Zed", 8), _player("Ace", 12)]
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.RUSH_YD, 25)
	stats.record(0, 1, MatchStats.RUSH_YD, 20)
	records.record_game_stats(1, 1, stats, 0, roster, 0)

	stats.reset()
	stats.record(0, 0, MatchStats.RUSH_YD, -5)
	records.record_game_stats(1, 2, stats, 0, roster, 0)
	assert_int(records.season_leaders(1)[Record.RUSHING_YARDS]["jersey"]).is_equal(8)
	assert_int(records.career_records()[Record.RUSHING_YARDS]["value"]).is_equal(20)
	records.record_game_stats(1, 3, stats, 0, roster, 0)
	assert_int(records.commit_season_leaders(1)[Record.RUSHING_YARDS]["jersey"]).is_equal(12)

	stats.reset()
	stats.record(0, 0, MatchStats.RUSH_YD, 20)
	records.record_game_stats(2, 1, stats, 0, roster, 0)
	records.commit_season_leaders(2)
	assert_int(records.season_records()[Record.RUSHING_YARDS]["season"]).is_equal(1)
	assert_int(records.season_records()[Record.RUSHING_YARDS]["jersey"]).is_equal(12)


func test_json_round_trip_keeps_totals_tiebreaks_and_completed_games() -> void:
	var records := Record.new()
	var roster: Array[FranchisePlayer] = [_player("Zed", 8), _player("Ace", 12)]
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.SACK, 1)
	records.record_game_stats(1, 1, stats, 0, roster, 21)
	records.commit_season_leaders(1)
	records.record_game_stats(2, 1, stats, 0, roster, 3)

	var json := JSON.stringify(records.to_dict(), "", true)
	var restored := Record.from_dict(JSON.parse_string(json))
	assert_str(JSON.stringify(restored.to_dict(), "", true)).is_equal(json)
	assert_bool(restored.record_game_stats(1, 2, stats, 0, roster, 99)).is_false()
	assert_bool(restored.record_game_stats(2, 1, stats, 0, roster, 99)).is_false()
	stats.reset()
	stats.record(0, 1, MatchStats.SACK, 1)
	assert_bool(restored.record_game_stats(2, 2, stats, 0, roster, 3)).is_true()
	assert_int(restored.season_leaders(2)[Record.SACKS]["jersey"]).is_equal(8)
	assert_int(restored.career_totals("Zed Rook", 8)[Record.SACKS]).is_equal(2)
