# Tests for scripts/player/stance_tuning.gd and data/players/stance_tuning.tres (issue #525).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/players/stance_tuning.tres"


func _tuning() -> StanceTuning:
	return load(TUNING_PATH) as StanceTuning


func test_the_shipped_tuning_is_valid() -> void:
	assert_array(Array(_tuning().validate())).is_empty()


func test_role_key_drops_trailing_digits_only() -> void:
	assert_str(StanceTuning.role_key(&"WR2")).is_equal("WR")
	assert_str(StanceTuning.role_key(&"LB10")).is_equal("LB")
	assert_str(StanceTuning.role_key(&"G")).is_equal("G")
	assert_str(StanceTuning.role_key(&"QB")).is_equal("QB")
	# A role that is all digits keeps its first character, never an empty key.
	assert_str(StanceTuning.role_key(&"12")).is_equal("1")


func test_every_7v7_formation_role_has_a_stance() -> void:
	var t := _tuning()
	for role: StringName in [&"QB", &"HB", &"C", &"G", &"WR1", &"WR2", &"SL",
			&"DL1", &"DL2", &"LB1", &"LB2", &"CB1", &"CB2", &"S"]:
		assert_str(String(t.stance_for(role))).is_not_empty()


func test_lines_take_the_three_point_qb_is_set_and_skill_players_crouch() -> void:
	var t := _tuning()
	assert_str(String(t.stance_for(&"C"))).is_equal("three_point")
	assert_str(String(t.stance_for(&"G"))).is_equal("three_point")
	assert_str(String(t.stance_for(&"DL1"))).is_equal("three_point")
	assert_str(String(t.stance_for(&"QB"))).is_equal("qb_set")
	assert_str(String(t.stance_for(&"WR2"))).is_equal("two_point")
	assert_str(String(t.stance_for(&"CB1"))).is_equal("two_point")


func test_an_unknown_role_has_no_stance() -> void:
	assert_str(String(_tuning().stance_for(&"XYZ"))).is_empty()
	assert_str(String(_tuning().stance_for(&""))).is_empty()


func test_bad_values_are_reported() -> void:
	var t := _tuning().duplicate() as StanceTuning
	t.role_stances = {"C": &"karate"}
	assert_int(t.validate().size()).is_equal(1)
	t.role_stances = {"C": &"three_point"}
	t.qb_knee_bend_deg = -1.0
	t.qb_arm_reach = 2.0
	assert_int(t.validate().size()).is_equal(2)
	t.qb_knee_bend_deg = 40.0
	t.qb_arm_reach = 1.0
	t.blend_in_s = 0.0
	assert_int(t.validate().size()).is_equal(1)


func test_script_defaults_are_off() -> void:
	var t := StanceTuning.new()
	assert_array(Array(t.validate())).is_empty()
	assert_str(String(t.stance_for(&"C"))).is_empty()
