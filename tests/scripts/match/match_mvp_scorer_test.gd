# Tests for MatchMvpScorer and MvpTuning (issue #345).
extends GdUnitTestSuite

var _tuning: MvpTuning
var _scorer: MatchMvpScorer


func before_test() -> void:
	_tuning = (load("res://data/match/mvp_tuning.tres") as MvpTuning).duplicate()
	_scorer = MatchMvpScorer.new(_tuning)


func test_shipped_tuning_is_valid_and_bad_values_fail() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	var bad := _tuning.duplicate() as MvpTuning
	bad.pass_td_weight = -1.0
	bad.winner_bonus_scale = 0.8
	assert_int(bad.validate().size()).is_equal(2)


func test_mvp_picks_highest_impact_and_applies_winner_bonus() -> void:
	var stats := MatchStats.new()
	# Team 0 QB: 120 pass yd, 2 TDs
	stats.record(0, 0, MatchStats.PASS_YD, 120)
	stats.record(0, 0, MatchStats.PASS_TD, 2)
	# Team 1 QB: identical line
	stats.record(1, 0, MatchStats.PASS_YD, 120)
	stats.record(1, 0, MatchStats.PASS_TD, 2)
	# With Team 1 winning, Team 1 QB wins MVP via winner_bonus_scale.
	var mvp := _scorer.pick_mvp(stats, 1)
	assert_int(int(mvp["team"])).is_equal(1)
	assert_int(int(mvp["slot"])).is_equal(0)
	# Tied game: deterministic tiebreak favors team 0, slot 0.
	var tied_mvp := _scorer.pick_mvp(stats, -1)
	assert_int(int(tied_mvp["team"])).is_equal(0)


func test_interceptions_penalize_passer_and_reward_ballhawk_defender() -> void:
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.PASS_YD, 40)
	stats.record(0, 0, MatchStats.PASS_INT, 2)
	stats.record(1, 4, MatchStats.INTERCEPTION, 2)
	stats.record(1, 4, MatchStats.DEF_TD, 1)
	var mvp := _scorer.pick_mvp(stats, 1)
	assert_int(int(mvp["team"])).is_equal(1)
	assert_int(int(mvp["slot"])).is_equal(4)


func test_superlative_awards_pick_category_leaders() -> void:
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.PASS_YD, 150)
	stats.record(0, 0, MatchStats.PASS_TD, 2)
	stats.record(0, 2, MatchStats.RUSH_YD, 90)
	stats.record(0, 2, MatchStats.RUSH_TD, 1)
	stats.record(1, 1, MatchStats.BIG_HIT, 3)
	stats.record(1, 1, MatchStats.SACK, 2)
	stats.record(1, 5, MatchStats.INTERCEPTION, 2)
	var awards := _scorer.pick_awards(stats)
	assert_int(awards.size()).is_equal(4)
	assert_int(int(awards[0]["slot"])).is_equal(0) # AIR_RAID
	assert_int(int(awards[1]["slot"])).is_equal(2) # GROUND_POUNDER
	assert_int(int(awards[2]["slot"])).is_equal(1) # WRECKING_BALL
	assert_int(int(awards[3]["slot"])).is_equal(5) # BALLHAWK
