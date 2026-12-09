# Tests for the Exhibition matchup preview numbers (issue #296).
extends GdUnitTestSuite

const WEIGHTS := preload("res://data/players/overall_weights.tres")
const WRECKERS := preload("res://data/teams/roster_wreckers.tres")


func test_summary_is_the_starters_mean_of_overall_and_speed() -> void:
	var summary := TeamRatingSummary.of(WRECKERS, 7, WEIGHTS)
	var off := 0.0
	var def := 0.0
	var spd := 0.0
	for p in WRECKERS.starters(7):
		off += p.overall_offense(WEIGHTS)
		def += p.overall_defense(WEIGHTS)
		spd += p.speed
	assert_int(summary.offense).is_equal(roundi(off / 7.0))
	assert_int(summary.defense).is_equal(roundi(def / 7.0))
	assert_int(summary.speed).is_equal(roundi(spd / 7.0))
	assert_int(summary.overall).is_equal(roundi((off + def) / 14.0))


func test_bench_players_are_not_counted() -> void:
	var few := TeamRatingSummary.of(WRECKERS, 3, WEIGHTS)
	var all := TeamRatingSummary.of(WRECKERS, 7, WEIGHTS)
	assert_bool(few.speed == all.speed and few.offense == all.offense and few.defense == all.defense).is_false()


func test_empty_or_missing_roster_gives_zeros() -> void:
	assert_int(TeamRatingSummary.of(null, 7, WEIGHTS).overall).is_equal(0)
	assert_int(TeamRatingSummary.of(TeamRoster.new(), 7, WEIGHTS).speed).is_equal(0)


func test_entries_run_overall_offense_defense_speed() -> void:
	var keys: Array = []
	for e: Array in TeamRatingSummary.new().entries():
		keys.append(e[0])
	assert_array(keys).is_equal([&"overall", &"offense", &"defense", &"speed"])
