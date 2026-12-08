# Tests for MatchStats: stat accumulation, team totals, Player of the Game, reset (#170).
extends GdUnitTestSuite


func test_accumulates_stats_per_player_and_sums_team_totals() -> void:
	var s := MatchStats.new()
	assert_bool(s.is_empty()).is_true()
	s.record(0, 1, MatchStats.PASS_ATT, 3)
	s.record(0, 1, MatchStats.PASS_COMP, 2)
	s.record(0, 1, MatchStats.PASS_YD, 40)
	s.record(0, 3, MatchStats.REC_YD, 40)
	s.record(0, 4, MatchStats.RUSH_YD, 25)
	s.record(1, 2, MatchStats.RUSH_YD, 10)
	s.record(1, 2, MatchStats.TACKLE)
	s.record(1, 5, MatchStats.SACK)
	s.record(1, 1, MatchStats.PASS_INT)
	assert_int(s.get_line(0, 1)[MatchStats.PASS_YD]).is_equal(40)
	assert_int(s.team_pass_yd(0)).is_equal(40)
	assert_int(s.team_rush_yd(0)).is_equal(25)
	assert_int(s.team_total_yd(0)).is_equal(65)
	assert_int(s.team_total_yd(1)).is_equal(10)
	assert_int(s.team_total(0, MatchStats.PASS_ATT)).is_equal(3)
	assert_int(s.team_total(1, MatchStats.SACK)).is_equal(1)
	assert_int(s.team_turnovers(1)).is_equal(1)
	assert_int(s.team_turnovers(0)).is_equal(0)
	assert_array(s.get_player_keys()).is_equal([1, 3, 4, 101, 102, 105])


func test_negative_yards_and_bad_players_are_handled() -> void:
	var s := MatchStats.new()
	s.record(0, 2, MatchStats.RUSH_YD, -4)
	s.record(2, 0, MatchStats.TACKLE)
	s.record(0, -1, MatchStats.TACKLE)
	assert_int(s.team_rush_yd(0)).is_equal(-4)
	assert_int(s.get_player_keys().size()).is_equal(1)


func test_works_for_eleven_a_side_slots() -> void:
	var s := MatchStats.new()
	s.record(1, 10, MatchStats.TACKLE)
	assert_int(s.get_line(1, 10)[MatchStats.TACKLE]).is_equal(1)
	assert_int(s.player_of_the_game(1)["slot"]).is_equal(10)


func test_player_of_the_game_picks_most_points_from_the_winner() -> void:
	var s := MatchStats.new()
	# Team 0 wins. A big loser line must not beat the winner's best.
	s.record(0, 1, MatchStats.RUSH_YD, 40)
	s.record(0, 1, MatchStats.RUSH_TD)
	s.record(0, 2, MatchStats.TACKLE, 2)
	s.record(1, 3, MatchStats.REC_YD, 200)
	s.record(1, 3, MatchStats.REC_TD, 3)
	var winner := s.player_of_the_game(0)
	assert_int(winner["team"]).is_equal(0)
	assert_int(winner["slot"]).is_equal(1)
	# On a tie both teams compete, so the loser's big line wins.
	var tied := s.player_of_the_game(-1)
	assert_int(tied["team"]).is_equal(1)
	assert_int(tied["slot"]).is_equal(3)


func test_player_of_the_game_scores_every_kind_of_play() -> void:
	var s := MatchStats.new()
	s.record(0, 0, MatchStats.SACK)
	s.record(0, 1, MatchStats.INTERCEPTION)
	s.record(0, 2, MatchStats.WALL_CATCH)
	s.record(0, 3, MatchStats.FORCED_FUMBLE)
	var t := s.tuning
	assert_float(s.points_for(0, 0)).is_equal_approx(t.points_per_sack, 0.001)
	assert_float(s.points_for(0, 1)).is_equal_approx(t.points_per_interception, 0.001)
	assert_float(s.points_for(0, 2)).is_equal_approx(t.points_per_wall_catch, 0.001)
	assert_float(s.points_for(0, 3)).is_equal_approx(t.points_per_forced_fumble, 0.001)
	s.record(0, 4, MatchStats.PASS_INT, 3)
	assert_float(s.points_for(0, 4)).is_less(0.0)


func test_player_of_the_game_ties_go_to_the_lowest_team_then_slot() -> void:
	var s := MatchStats.new()
	s.record(1, 0, MatchStats.TACKLE)
	s.record(0, 4, MatchStats.TACKLE)
	s.record(0, 2, MatchStats.TACKLE)
	var pick := s.player_of_the_game(-1)
	assert_int(pick["team"]).is_equal(0)
	assert_int(pick["slot"]).is_equal(2)
	# Same input, same pick, every time.
	assert_dict(s.player_of_the_game(-1)).is_equal(pick)


func test_winner_without_stats_falls_back_to_anyone_and_empty_gives_nothing() -> void:
	var s := MatchStats.new()
	assert_dict(s.player_of_the_game(0)).is_empty()
	s.record(1, 2, MatchStats.TACKLE)
	assert_int(s.player_of_the_game(0)["team"]).is_equal(1)


func test_reset_clears_everything() -> void:
	var s := MatchStats.new()
	s.record(0, 1, MatchStats.TACKLE)
	s.reset()
	assert_bool(s.is_empty()).is_true()
	assert_int(s.team_total(0, MatchStats.TACKLE)).is_equal(0)
	assert_dict(s.player_of_the_game(-1)).is_empty()


func test_tuning_validates_and_catches_negative_weights() -> void:
	var t := load("res://data/match/match_stats_tuning.tres") as MatchStatsTuning
	assert_array(Array(t.validate())).is_empty()
	var bad := t.duplicate() as MatchStatsTuning
	bad.points_per_tackle = -1.0
	assert_int(bad.validate().size()).is_equal(1)
