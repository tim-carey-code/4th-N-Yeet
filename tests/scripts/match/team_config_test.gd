# Tests for scripts/match/team_config.gd and the format files in data/rules/.
extends GdUnitTestSuite


func test_7v7_format_matches_gdd() -> void:
	var format: TeamConfig = load("res://data/rules/format_7v7.tres")
	assert_object(format).is_not_null()
	assert_int(format.players_on_field).is_equal(7)
	assert_int(format.bench_size).is_equal(3)
	assert_int(format.roster_size()).is_equal(10)


func test_11v11_format_loads() -> void:
	var format: TeamConfig = load("res://data/rules/format_11v11.tres")
	assert_object(format).is_not_null()
	assert_int(format.players_on_field).is_equal(11)
	assert_int(format.roster_size()).is_equal(format.players_on_field + format.bench_size)


func test_roster_size_adds_bench() -> void:
	var format := TeamConfig.new()
	format.players_on_field = 5
	format.bench_size = 2
	assert_int(format.roster_size()).is_equal(7)
