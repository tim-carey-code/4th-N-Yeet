# Tests for the difficulty levels and the 0..1 ramp (issue #169, docs/gdd/07 and
# docs/gdd/09).
extends GdUnitTestSuite

const LEVELS := "res://data/difficulty/difficulty_levels.tres"
const IDS: Array[StringName] = [&"rookie", &"pro", &"all_pro", &"legend"]


func _levels() -> DifficultyLevels:
	return load(LEVELS) as DifficultyLevels


func test_the_levels_and_all_four_profiles_validate() -> void:
	var levels := _levels()
	assert_array(Array(levels.validate())).is_empty()
	assert_int(levels.profiles.size()).is_equal(4)
	for i in IDS.size():
		assert_str(String(levels.profiles[i].id)).is_equal(String(IDS[i]))
		assert_array(Array(levels.profiles[i].validate())).is_empty()
	assert_str(String(levels.default_id)).is_equal("pro")


func test_pro_is_the_current_default_tuning() -> void:
	var levels := _levels()
	var pro := DifficultyRamp.for_id(levels, &"pro")
	assert_float(pro.defense.reaction_delay_s).is_equal_approx(levels.base_defense.reaction_delay_s, 0.0001)
	assert_float(pro.defense.pursuit_angle_quality).is_equal_approx(levels.base_defense.pursuit_angle_quality, 0.0001)
	assert_float(pro.offense.qb_read_accuracy).is_equal_approx(levels.base_offense.qb_read_accuracy, 0.0001)
	assert_int(pro.coach.tendency_window).is_equal(levels.base_coach.tendency_window)
	assert_bool(pro.coach.audible_enabled).is_equal(levels.base_coach.audible_enabled)


func test_harder_levels_react_faster_and_read_better() -> void:
	var levels := _levels()
	var prev: DifficultyRamp.Tunings = null
	for id in IDS:
		var t := DifficultyRamp.for_id(levels, id)
		if prev != null:
			assert_float(t.defense.reaction_delay_s).is_less(prev.defense.reaction_delay_s)
			assert_float(t.defense.pursuit_angle_quality).is_greater(prev.defense.pursuit_angle_quality)
			assert_float(t.offense.qb_read_accuracy).is_greater(prev.offense.qb_read_accuracy)
			assert_int(t.coach.tendency_window).is_greater_equal(prev.coach.tendency_window)
		prev = t


func test_harder_levels_move_more_in_the_pocket_and_roll_out_more() -> void:
	var levels := _levels()
	var prev: DifficultyRamp.Tunings = null
	for id in IDS:
		var t := DifficultyRamp.for_id(levels, id)
		assert_array(Array(t.offense.validate())).is_empty()
		if prev != null:
			assert_float(t.offense.qb_pocket_move_share).is_greater(prev.offense.qb_pocket_move_share)
			assert_float(t.offense.qb_rollout_chance).is_greater(prev.offense.qb_rollout_chance)
		prev = t
	# Pro is the shipped default, so its pocket numbers match the base tuning.
	var pro := DifficultyRamp.for_id(levels, &"pro")
	assert_float(pro.offense.qb_pocket_move_share).is_equal_approx(levels.base_offense.qb_pocket_move_share, 0.0001)
	assert_float(pro.offense.qb_rollout_chance).is_equal_approx(levels.base_offense.qb_rollout_chance, 0.0001)


func test_only_legend_audibles_and_rookie_tracks_no_tendencies() -> void:
	var levels := _levels()
	for id in IDS:
		assert_bool(DifficultyRamp.for_id(levels, id).coach.audible_enabled).is_equal(id == &"legend")
	assert_int(DifficultyRamp.for_id(levels, &"rookie").coach.tendency_window).is_equal(0)


func test_blend_at_a_level_gives_that_level_and_the_ends_are_rookie_and_legend() -> void:
	var levels := _levels()
	for p in levels.profiles:
		var t := DifficultyRamp.blend(levels, p.ramp_d)
		assert_float(t.defense.reaction_delay_s).is_equal_approx(p.reaction_delay_s, 0.0001)
		assert_float(t.defense.pursuit_angle_quality).is_equal_approx(p.pursuit_angle_quality, 0.0001)
		assert_float(t.offense.qb_read_accuracy).is_equal_approx(p.qb_read_accuracy, 0.0001)
		assert_int(t.coach.tendency_window).is_equal(p.tendency_window)
		assert_bool(t.coach.audible_enabled).is_equal(p.audible_enabled)
	var rookie := levels.profile(&"rookie")
	var legend := levels.profile(&"legend")
	assert_float(DifficultyRamp.blend(levels, 0.0).defense.reaction_delay_s).is_equal_approx(rookie.reaction_delay_s, 0.0001)
	assert_float(DifficultyRamp.blend(levels, 1.0).defense.reaction_delay_s).is_equal_approx(legend.reaction_delay_s, 0.0001)
	# Outside 0..1 is clamped to the ends.
	assert_float(DifficultyRamp.blend(levels, -0.5).offense.qb_read_accuracy).is_equal_approx(rookie.qb_read_accuracy, 0.0001)
	assert_float(DifficultyRamp.blend(levels, 1.5).offense.qb_read_accuracy).is_equal_approx(legend.qb_read_accuracy, 0.0001)


func test_a_blend_between_levels_sits_between_them_and_stays_valid() -> void:
	var levels := _levels()
	var pro := levels.profile(&"pro")
	var all_pro := levels.profile(&"all_pro")
	var t := DifficultyRamp.blend(levels, (pro.ramp_d + all_pro.ramp_d) * 0.5)
	assert_float(t.defense.reaction_delay_s).is_between(all_pro.reaction_delay_s, pro.reaction_delay_s)
	assert_float(t.offense.qb_read_accuracy).is_between(pro.qb_read_accuracy, all_pro.qb_read_accuracy)
	assert_float(t.defense.pursuit_angle_quality).is_between(pro.pursuit_angle_quality, all_pro.pursuit_angle_quality)
	for i in 21:
		var b := DifficultyRamp.blend(levels, i / 20.0)
		assert_array(Array(b.offense.validate() + b.defense.validate() + b.coach.validate())).is_empty()


func test_blend_never_changes_the_base_tunings() -> void:
	var levels := _levels()
	var before := [levels.base_defense.reaction_delay_s, levels.base_offense.qb_read_accuracy,
		levels.base_coach.tendency_window, levels.base_coach.audible_enabled]
	var t := DifficultyRamp.blend(levels, 1.0)
	assert_object(t.defense).is_not_same(levels.base_defense)
	assert_object(t.coach).is_not_same(levels.base_coach)
	assert_array([levels.base_defense.reaction_delay_s, levels.base_offense.qb_read_accuracy,
		levels.base_coach.tendency_window, levels.base_coach.audible_enabled]).is_equal(before)


func test_an_unknown_id_uses_the_default_level() -> void:
	var levels := _levels()
	var t := DifficultyRamp.for_id(levels, &"nightmare")
	assert_float(t.defense.reaction_delay_s).is_equal_approx(levels.profile(&"pro").reaction_delay_s, 0.0001)


func test_season_d_follows_the_gdd_09_formula() -> void:
	# GDD 09 example: on Pro, season 1 goes from 0.30 to 0.50 over 9 games.
	assert_float(DifficultyRamp.season_d(0.3, 0.5, 0, 9)).is_equal_approx(0.3, 0.0001)
	assert_float(DifficultyRamp.season_d(0.3, 0.5, 4, 9)).is_equal_approx(0.4, 0.0001)
	assert_float(DifficultyRamp.season_d(0.3, 0.5, 8, 9)).is_equal_approx(0.5, 0.0001)
	# Past the season and outside 0..1 are clamped; a one-game season stays at the start.
	assert_float(DifficultyRamp.season_d(0.3, 0.5, 12, 9)).is_equal_approx(0.5, 0.0001)
	assert_float(DifficultyRamp.season_d(0.9, 1.4, 8, 9)).is_equal_approx(1.0, 0.0001)
	assert_float(DifficultyRamp.season_d(0.3, 0.5, 0, 1)).is_equal_approx(0.3, 0.0001)


func test_each_new_season_adds_the_step_up_to_the_cap() -> void:
	var levels := _levels()
	var next := DifficultyRamp.next_season(0.3, 0.5, levels)
	assert_float(next[0]).is_equal_approx(0.4, 0.0001)
	assert_float(next[1]).is_equal_approx(0.6, 0.0001)
	var capped := DifficultyRamp.next_season(0.85, 0.95, levels)
	assert_float(capped[0]).is_equal_approx(0.95, 0.0001)
	assert_float(capped[1]).is_equal_approx(1.0, 0.0001)


func test_bad_levels_are_reported() -> void:
	var levels := _levels().duplicate() as DifficultyLevels
	var out_of_order: Array[DifficultyProfile] = [levels.profile(&"legend"), levels.profile(&"rookie")]
	levels.profiles = out_of_order
	levels.default_id = &"pro"
	var errors := levels.validate()
	assert_bool(Array(errors).any(func(e: String) -> bool: return e.contains("rising ramp_d"))).is_true()
	assert_bool(Array(errors).any(func(e: String) -> bool: return e.contains("default_id"))).is_true()


func test_harder_levels_hunt_contain_and_cut_off_more_and_blend_straight() -> void:
	var levels := _levels()
	var want := {&"rookie": [0.0, 0.0, 0.0], &"pro": [0.0, 0.5, 0.0], &"all_pro": [0.6, 0.8, 0.5], &"legend": [1.0, 1.0, 1.0]}
	for id: StringName in want:
		var d := DifficultyRamp.for_id(levels, id).defense
		assert_float(d.hunt_level).is_equal_approx(want[id][0], 0.0001)
		assert_float(d.contain_level).is_equal_approx(want[id][1], 0.0001)
		assert_float(d.wall_cutoff_level).is_equal_approx(want[id][2], 0.0001)
		assert_array(Array(d.validate())).is_empty()
	# Halfway between Pro and All-Pro is the average, and the base resource is not changed.
	var pro_d := levels.profile(&"pro").ramp_d
	var ap_d := levels.profile(&"all_pro").ramp_d
	var mid := DifficultyRamp.blend(levels, (pro_d + ap_d) / 2.0).defense
	assert_float(mid.hunt_level).is_equal_approx(0.3, 0.0001)
	assert_float(mid.contain_level).is_equal_approx(0.65, 0.0001)
	assert_float(levels.base_defense.hunt_level).is_equal(0.0)


func test_bad_playmaking_levels_in_a_profile_are_reported() -> void:
	var p := (_levels().profile(&"pro")).duplicate() as DifficultyProfile
	p.hunt_level = 1.5
	assert_int(p.validate().size()).is_equal(1)
