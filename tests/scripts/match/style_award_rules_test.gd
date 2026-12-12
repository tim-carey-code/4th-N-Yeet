# Tests for StyleAwardRules resource and data/rules/style_award_rules.tres (issue #481).
extends GdUnitTestSuite


func test_shipped_style_award_rules_are_valid() -> void:
	var rules: StyleAwardRules = load("res://data/rules/style_award_rules.tres")
	assert_object(rules).is_not_null()
	assert_array(Array(rules.validate())).is_empty()


func test_script_defaults_are_zero_and_fail_validation() -> void:
	var rules := StyleAwardRules.new()
	assert_float(rules.style_run_per_second).is_equal(0.0)
	assert_float(rules.style_run_max_per_play).is_equal(0.0)
	assert_float(rules.lateral_chain_bonus).is_equal(0.0)
	assert_float(rules.fourth_down_stop).is_equal(0.0)
	assert_float(rules.bank_pass).is_equal(0.0)
	assert_float(rules.style_pass).is_equal(0.0)
	assert_float(rules.wall_slam).is_equal(0.0)
	assert_float(rules.taunt_completed).is_equal(0.0)
	assert_float(rules.wall_juke).is_equal(0.0)
	assert_float(rules.style_move_multiplier).is_equal(0.0)
	assert_int(rules.validate().size()).is_greater(0)


func test_validate_catches_negative_awards_and_low_cap() -> void:
	var rules: StyleAwardRules = (load("res://data/rules/style_award_rules.tres") as StyleAwardRules).duplicate()
	rules.wall_slam = -1.0
	rules.fourth_down_stop = -2.0
	rules.style_run_max_per_play = rules.style_run_per_second * 0.5
	rules.style_move_multiplier = 0.8
	assert_int(rules.validate().size()).is_greater_equal(4)


func test_award_for_maps_every_award_enum() -> void:
	var rules: StyleAwardRules = load("res://data/rules/style_award_rules.tres")
	assert_float(rules.award_for(StyleAwardRules.Award.STYLE_RUN_PER_SECOND)).is_equal_approx(rules.style_run_per_second, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.LATERAL_CHAIN_BONUS)).is_equal_approx(rules.lateral_chain_bonus, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.FOURTH_DOWN_STOP)).is_equal_approx(rules.fourth_down_stop, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.BANK_PASS)).is_equal_approx(rules.bank_pass, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.WALL_SLAM)).is_equal_approx(rules.wall_slam, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.TAUNT_COMPLETED)).is_equal_approx(rules.taunt_completed, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.WALL_JUKE)).is_equal_approx(rules.wall_juke, 0.0001)
	assert_float(rules.award_for(StyleAwardRules.Award.STYLE_PASS)).is_equal_approx(rules.style_pass, 0.0001)
	assert_float(rules.award_for(-1)).is_equal(0.0)


func test_touchdown_bonus_values_are_validated() -> void:
	var rules := (load("res://data/rules/style_award_rules.tres") as StyleAwardRules).duplicate() as StyleAwardRules
	assert_float(rules.award_for(StyleAwardRules.Award.QUICK_SIX)).is_equal(rules.quick_six)
	assert_float(rules.award_for(StyleAwardRules.Award.STYLE_TOUCHDOWN)).is_equal(rules.style_touchdown)
	assert_float(rules.quick_six).is_greater(0.0)
	rules.quick_six_max_s = 0.0
	assert_int(rules.validate().size()).is_equal(1)
	rules.quick_six_max_s = 6.0
	rules.style_touchdown = -1.0
	assert_int(rules.validate().size()).is_equal(1)
