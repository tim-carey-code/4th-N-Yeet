# Tests for scripts/match/formation.gd and formation_slot.gd.
extends GdUnitTestSuite


func test_slot_count_comes_from_data() -> void:
	assert_int(FormationFixtures.gun_spread_7().slot_count()).is_equal(7)
	assert_int(FormationFixtures.pro_set_11().slot_count()).is_equal(11)


func test_fixture_formations_are_valid() -> void:
	assert_array(Array(FormationFixtures.gun_spread_7().validate())).is_empty()
	assert_array(Array(FormationFixtures.pro_set_11().validate())).is_empty()
	assert_array(Array(FormationFixtures.cover_7().validate())).is_empty()


func test_lines_up_at_own_10_attacking_up_field() -> void:
	var f := FormationFixtures.gun_spread_7()
	var positions := f.positions_at(10.0, 1)
	# Center on the ball, QB 5 yd behind it, WR1 15 yd to the team's left.
	assert_vector(positions[0]).is_equal(Vector2(0, 10))
	assert_vector(positions[2]).is_equal(Vector2(0, 5))
	assert_vector(positions[4]).is_equal(Vector2(-15, 10))


func test_lines_up_attacking_the_other_way() -> void:
	var f := FormationFixtures.gun_spread_7()
	# Opponent's 30 on an 80 yd field, attacking toward y = 0.
	var positions := f.positions_at(30.0, -1)
	assert_vector(positions[2]).is_equal(Vector2(0, 35))
	# The team's left is field +x when it faces the other way.
	assert_vector(positions[4]).is_equal(Vector2(15, 30))


func test_lines_up_off_center_ball() -> void:
	var positions := FormationFixtures.gun_spread_7().positions_at(50.0, 1, 6.0)
	assert_vector(positions[0]).is_equal(Vector2(6, 50))
	assert_vector(positions[6]).is_equal(Vector2(21, 50))


func test_11_slot_formation_lines_up() -> void:
	var positions := FormationFixtures.pro_set_11().positions_at(25.0, 1)
	assert_int(positions.size()).is_equal(11)
	for p: Vector2 in positions:
		assert_float(p.y).is_less_equal(25.0)


func test_mirror_flips_sideways_only() -> void:
	var f := FormationFixtures.gun_spread_7()
	var m := f.mirrored()
	assert_int(m.slot_count()).is_equal(f.slot_count())
	assert_vector(m.slot_for(&"WR1").offset_yd).is_equal(Vector2(15, 0))
	assert_vector(m.slot_for(&"QB").offset_yd).is_equal(Vector2(0, 5))
	# The original is untouched.
	assert_vector(f.slot_for(&"WR1").offset_yd).is_equal(Vector2(-15, 0))


func test_mirror_twice_gives_back_the_original() -> void:
	var f := FormationFixtures.pro_set_11()
	var back := f.mirrored().mirrored()
	for i in f.slot_count():
		assert_vector(back.slots[i].offset_yd).is_equal(f.slots[i].offset_yd)
		assert_str(String(back.slots[i].role)).is_equal(String(f.slots[i].role))


func test_validate_catches_repeated_role() -> void:
	var f := FormationFixtures.gun_spread_7()
	f.slots[1].role = &"C"
	assert_array(Array(f.validate())).is_not_empty()


func test_validate_catches_shared_receiver_button() -> void:
	var f := FormationFixtures.gun_spread_7()
	f.slot_for(&"WR2").receiver_button = 2
	assert_array(Array(f.validate())).is_not_empty()


func test_validate_catches_button_on_ineligible_player() -> void:
	var f := FormationFixtures.gun_spread_7()
	f.slot_for(&"G").receiver_button = 5
	assert_array(Array(f.validate())).is_not_empty()


func test_validate_catches_empty_formation() -> void:
	var f := FormationFixtures.formation("Empty", Formation.Side.OFFENSE, [])
	assert_array(Array(f.validate())).is_not_empty()


func test_validate_checks_expected_slot_count() -> void:
	assert_array(Array(FormationFixtures.gun_spread_7().validate(7))).is_empty()
	assert_array(Array(FormationFixtures.gun_spread_7().validate(11))).is_not_empty()


func test_validate_catches_offense_past_the_line() -> void:
	var f := FormationFixtures.gun_spread_7()
	f.slot_for(&"WR1").offset_yd = Vector2(-15, -1)
	assert_array(Array(f.validate())).is_not_empty()


func test_validate_catches_two_players_on_one_spot() -> void:
	var f := FormationFixtures.gun_spread_7()
	f.slot_for(&"HB").offset_yd = Vector2(0, 5)
	assert_array(Array(f.validate())).is_not_empty()


func test_validate_catches_eligible_defender() -> void:
	var f := FormationFixtures.cover_7()
	f.slot_for(&"S").eligible_receiver = true
	assert_array(Array(f.validate())).is_not_empty()


func test_null_slot_is_reported_not_crashed() -> void:
	var f := FormationFixtures.gun_spread_7()
	f.slots[3] = null
	assert_array(Array(f.validate())).is_not_empty()
	assert_object(f.slot_for(&"WR2")).is_not_null()
	assert_int(f.mirrored().slot_count()).is_equal(6)
