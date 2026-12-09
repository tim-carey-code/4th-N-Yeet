# Tests for PreSnapAudibles and PreSnapTuning (issue #165): which plays the
# audible strip offers (presets first, current play left out, try filter) and
# the pre-snap line of scrimmage clamp.
extends GdUnitTestSuite

const SETUP := preload("res://data/match/capsule_match.tres")
const TUNING := preload("res://data/match/pre_snap_tuning.tres")


func _names(plays: Array[Play]) -> Array[String]:
	var out: Array[String] = []
	for p: Play in plays:
		out.append(p.display_name)
	return out


func _named(book: Array[Play], name: String) -> Play:
	for p: Play in book:
		if p.display_name == name:
			return p
	return null


func test_tuning_data_is_valid_and_holds_the_gdd_default_audibles() -> void:
	assert_array(TUNING.validate()).is_empty()
	assert_array(_names(TUNING.offense_audibles)).contains_exactly(
			["Slant Flat", "Inside Zone", "HB Screen", "Four Verts"])
	assert_array(_names(TUNING.defense_audibles)).contains_exactly(
			["Cover 1 Man", "Cover 3", "Cover 0 All Out", "Prevent"])
	assert_int(TUNING.audible_count).is_equal(4)


func test_bad_tuning_is_reported() -> void:
	var t := PreSnapTuning.new()
	t.offense_audibles = [_named(SETUP.defense_playbook, "Cover 3")]
	t.audible_count = 0
	assert_int(t.validate().size()).is_equal(2)


func test_presets_come_first_in_their_order() -> void:
	var current := _named(SETUP.offense_playbook, "Mesh")
	var out := PreSnapAudibles.choose(SETUP.offense_playbook, TUNING.offense_audibles, current, 4)
	assert_array(_names(out)).contains_exactly(["Slant Flat", "Inside Zone", "HB Screen", "Four Verts"])


func test_the_called_play_is_left_out_even_flipped_and_the_strip_fills_from_the_playbook() -> void:
	var current := _named(SETUP.offense_playbook, "Inside Zone").flipped()
	var out := PreSnapAudibles.choose(SETUP.offense_playbook, TUNING.offense_audibles, current, 4)
	assert_int(out.size()).is_equal(4)
	assert_array(_names(out)).not_contains(["Inside Zone"])
	assert_array(_names(out).slice(0, 3)).contains_exactly(["Slant Flat", "HB Screen", "Four Verts"])
	# Every play offered is the playbook's own resource.
	for p: Play in out:
		assert_bool(SETUP.offense_playbook.has(p)).is_true()


func test_presets_missing_from_the_playbook_are_skipped() -> void:
	var book: Array[Play] = [_named(SETUP.offense_playbook, "Mesh"), _named(SETUP.offense_playbook, "Smash"),
			_named(SETUP.offense_playbook, "Slant Flat")]
	var out := PreSnapAudibles.choose(book, TUNING.offense_audibles, null, 4)
	assert_array(_names(out)).contains_exactly(["Slant Flat", "Mesh", "Smash"])


func test_a_run_try_offers_no_pass_plays_and_a_pass_try_only_pass_plays() -> void:
	var run := PreSnapAudibles.choose(SETUP.offense_playbook, TUNING.offense_audibles, null, 4,
			CoachAI.TryChoice.RUN)
	assert_int(run.size()).is_greater(0)
	for p: Play in run:
		assert_bool(p.category in Play.PASS_CATEGORIES).is_false()
	assert_str(run[0].display_name).is_equal("Inside Zone")
	var pass_try := PreSnapAudibles.choose(SETUP.offense_playbook, TUNING.offense_audibles, null, 4,
			CoachAI.TryChoice.PASS)
	assert_int(pass_try.size()).is_equal(4)
	for p: Play in pass_try:
		assert_bool(p.category in Play.PASS_CATEGORIES).is_true()


func test_defense_plays_are_not_try_filtered() -> void:
	var out := PreSnapAudibles.choose(SETUP.defense_playbook, TUNING.defense_audibles, null, 4,
			CoachAI.TryChoice.PASS)
	assert_array(_names(out)).contains_exactly(["Cover 1 Man", "Cover 3", "Cover 0 All Out", "Prevent"])


func test_count_caps_the_strip() -> void:
	assert_int(PreSnapAudibles.choose(SETUP.defense_playbook, TUNING.defense_audibles, null, 2).size()).is_equal(2)


func test_clamp_keeps_a_defender_on_the_defense_side_for_both_directions() -> void:
	# Offense attacks +1 from the 30: the defense side is above 31.
	assert_vector(PreSnapAudibles.clamp_to_defense_side(Vector2(3.0, 29.0), 30.0, 1, 1.0)).is_equal(Vector2(3.0, 31.0))
	assert_vector(PreSnapAudibles.clamp_to_defense_side(Vector2(3.0, 35.0), 30.0, 1, 1.0)).is_equal(Vector2(3.0, 35.0))
	# Offense attacks -1 from the 30: the defense side is below 29.
	assert_vector(PreSnapAudibles.clamp_to_defense_side(Vector2(-2.0, 30.5), 30.0, -1, 1.0)).is_equal(Vector2(-2.0, 29.0))
	assert_vector(PreSnapAudibles.clamp_to_defense_side(Vector2(-2.0, 20.0), 30.0, -1, 1.0)).is_equal(Vector2(-2.0, 20.0))


func test_offense_clamp_keeps_a_player_on_the_offense_side_for_both_directions() -> void:
	# Team 0 attacks +1: the offense stays at or below the line (y <= 30).
	assert_vector(PreSnapAudibles.clamp_to_offense_side(Vector2(3.0, 32.0), 30.0, 1, 0.0)).is_equal(Vector2(3.0, 30.0))
	assert_vector(PreSnapAudibles.clamp_to_offense_side(Vector2(3.0, 25.0), 30.0, 1, 0.0)).is_equal(Vector2(3.0, 25.0))
	# Team 1 attacks -1: mirrored.
	assert_vector(PreSnapAudibles.clamp_to_offense_side(Vector2(-2.0, 28.0), 30.0, -1, 0.0)).is_equal(Vector2(-2.0, 30.0))
	assert_vector(PreSnapAudibles.clamp_to_offense_side(Vector2(-2.0, 33.0), 30.0, -1, 0.0)).is_equal(Vector2(-2.0, 33.0))
	# A gap keeps him back from the line.
	assert_vector(PreSnapAudibles.clamp_to_offense_side(Vector2(0.0, 30.0), 30.0, 1, 0.5)).is_equal(Vector2(0.0, 29.5))
