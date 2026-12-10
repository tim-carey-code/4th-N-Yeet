# Tests for MilestoneDetector (#358): each badge at and just under its
# threshold, shutouts from the final score, deterministic order, and that
# evaluating changes nothing.
extends GdUnitTestSuite

var _stats: MatchStats
var _det: MilestoneDetector


func before_test() -> void:
	_stats = MatchStats.new()
	_det = MilestoneDetector.new()


func _badges(scores: Array = []) -> Array:
	return _det.evaluate(_stats, scores).map(func(e: Dictionary) -> Array: return [e["badge"], e["team"], e["slot"]])


func test_shipped_tuning_is_valid_and_bad_values_are_reported() -> void:
	assert_array(Array(_det.tuning.validate())).is_empty()
	var bad := _det.tuning.duplicate() as MilestoneTuning
	bad.hat_trick_tds = 0
	assert_array(Array(bad.validate())).is_not_empty()


func test_century_badges_need_the_threshold_exactly() -> void:
	_stats.record(0, 1, MatchStats.PASS_YD, _det.tuning.century_pass_yd - 1)
	_stats.record(0, 2, MatchStats.RUSH_YD, _det.tuning.century_rush_yd)
	_stats.record(1, 3, MatchStats.REC_YD, _det.tuning.century_rec_yd)
	assert_array(_badges()).is_equal([
		[MilestoneDetector.Badge.CENTURY_RUSHER, 0, 2],
		[MilestoneDetector.Badge.CENTURY_RECEIVER, 1, 3]])
	_stats.record(0, 1, MatchStats.PASS_YD, 1)
	assert_array(_badges()[0]).is_equal([MilestoneDetector.Badge.CENTURY_PASSER, 0, 1])


func test_hat_trick_counts_every_kind_of_touchdown_for_one_player() -> void:
	_stats.record(0, 4, MatchStats.RUSH_TD, 1)
	_stats.record(0, 4, MatchStats.REC_TD, 1)
	assert_array(_badges()).is_empty()
	_stats.record(0, 4, MatchStats.DEF_TD, 1)
	assert_array(_badges()).is_equal([[MilestoneDetector.Badge.HAT_TRICK, 0, 4]])
	# Touchdowns split across two players are not a hat trick.
	var other := MatchStats.new()
	other.record(1, 1, MatchStats.RUSH_TD, 2)
	other.record(1, 2, MatchStats.RUSH_TD, 2)
	assert_array(_det.evaluate(other)).is_empty()


func test_pick_six_needs_a_return_touchdown_and_an_interception_by_the_same_player() -> void:
	_stats.record(1, 5, MatchStats.DEF_TD, 1)
	assert_array(_badges()).is_empty()
	_stats.record(1, 5, MatchStats.INTERCEPTION, 1)
	assert_array(_badges()).is_equal([[MilestoneDetector.Badge.PICK_SIX, 1, 5]])
	var picks := MatchStats.new()
	picks.record(1, 5, MatchStats.INTERCEPTION, 2)
	assert_array(_det.evaluate(picks)).is_empty()


func test_shutout_goes_to_the_team_that_held_the_other_to_zero() -> void:
	assert_array(_badges([21, 0])).is_equal([[MilestoneDetector.Badge.SHUTOUT, 0, MilestoneDetector.TEAM_SLOT]])
	assert_array(_badges([0, 7])).is_equal([[MilestoneDetector.Badge.SHUTOUT, 1, MilestoneDetector.TEAM_SLOT]])
	assert_array(_badges([14, 7])).is_empty()


func test_a_scoreless_game_or_no_scores_has_no_shutout() -> void:
	assert_array(_badges([0, 0])).is_empty()
	assert_array(_badges([])).is_empty()
	assert_array(_badges([7])).is_empty()


func test_results_are_sorted_by_team_slot_and_badge() -> void:
	_stats.record(1, 2, MatchStats.RUSH_YD, 120)
	_stats.record(0, 7, MatchStats.PASS_YD, 150)
	_stats.record(0, 3, MatchStats.RUSH_TD, 3)
	_stats.record(0, 3, MatchStats.RUSH_YD, 100)
	var out := _badges([24, 0])
	# The team badge (slot -1) leads its team.
	assert_array(out).is_equal([
		[MilestoneDetector.Badge.SHUTOUT, 0, MilestoneDetector.TEAM_SLOT],
		[MilestoneDetector.Badge.CENTURY_RUSHER, 0, 3],
		[MilestoneDetector.Badge.HAT_TRICK, 0, 3],
		[MilestoneDetector.Badge.CENTURY_PASSER, 0, 7],
		[MilestoneDetector.Badge.CENTURY_RUSHER, 1, 2]])


func test_evaluating_changes_nothing_and_repeats() -> void:
	_stats.record(0, 1, MatchStats.PASS_YD, 200)
	_stats.record(0, 1, MatchStats.PASS_TD, 3)
	var before := _stats.get_line(0, 1)
	var first := _det.evaluate(_stats, [14, 0])
	var second := _det.evaluate(_stats, [14, 0])
	assert_array(first).is_equal(second)
	assert_dict(_stats.get_line(0, 1)).is_equal(before)
	assert_array(_stats.get_player_keys()).is_equal([1])


func test_null_stats_gives_nothing() -> void:
	assert_array(_det.evaluate(null, [7, 0])).is_empty()


func test_titles_are_translated_and_every_badge_has_a_key() -> void:
	TranslationServer.set_locale("en")
	assert_int(MilestoneDetector.TITLE_KEYS.size()).is_equal(MilestoneDetector.Badge.size())
	for key: StringName in MilestoneDetector.TITLE_KEYS:
		assert_str(String(TranslationServer.translate(key))).is_not_equal(String(key))
	var entry := {"title_key": &"HUD_BADGE_PICK_SIX"}
	assert_str(MilestoneDetector.title_of(entry)).is_equal("PICK SIX")
