# Tests for scripts/match/scoring.gd.
extends GdUnitTestSuite

const Kind := MatchScore.Kind

var _score: MatchScore


func before_test() -> void:
	_score = MatchScore.new(load("res://data/rules/default_rules.tres") as RulesConfig)


func test_starts_at_zero() -> void:
	assert_int(_score.get_points(0)).is_equal(0)
	assert_int(_score.get_points(1)).is_equal(0)


func test_touchdown_is_6_and_safety_is_2() -> void:
	assert_int(_score.add(0, Kind.TOUCHDOWN)).is_equal(6)
	assert_int(_score.add(1, Kind.SAFETY)).is_equal(2)
	assert_int(_score.add(0, Kind.SAFETY)).is_equal(2)
	assert_int(_score.get_points(0)).is_equal(8)
	assert_int(_score.get_points(1)).is_equal(2)


func test_unknown_team_or_kind_adds_nothing() -> void:
	assert_int(_score.add(2, Kind.TOUCHDOWN)).is_equal(0)
	assert_int(_score.add(-1, Kind.TOUCHDOWN)).is_equal(0)
	assert_int(_score.add(0, 99)).is_equal(0)
	assert_int(_score.get_points(0)).is_equal(0)
	assert_int(_score.get_points(5)).is_equal(0)


func test_reset() -> void:
	_score.add(0, Kind.TOUCHDOWN)
	_score.reset()
	assert_int(_score.get_points(0)).is_equal(0)


func test_tries_are_1_and_2_and_a_defensive_return_is_2() -> void:
	assert_int(_score.add(0, Kind.TRY_RUN)).is_equal(1)
	assert_int(_score.add(0, Kind.TRY_PASS)).is_equal(2)
	assert_int(_score.add(1, Kind.TRY_RETURN)).is_equal(2)
	assert_int(_score.get_points(0)).is_equal(3)
	assert_int(_score.get_points(1)).is_equal(2)
