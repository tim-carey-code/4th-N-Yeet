# Tests for scripts/match/play.gd and play_assignment.gd.
extends GdUnitTestSuite


func test_fixture_play_is_valid() -> void:
	assert_array(Array(FormationFixtures.slant_flat().validate())).is_empty()


func test_flip_mirrors_routes_and_slots() -> void:
	var play := FormationFixtures.slant_flat()
	var flipped := play.flipped()
	assert_array(Array(flipped.validate())).is_empty()
	assert_vector(flipped.formation.slot_for(&"WR1").offset_yd).is_equal(Vector2(15, 0))
	assert_vector(flipped.assignment_for(&"WR1").waypoints_yd[1]).is_equal(Vector2(9, -8))
	assert_vector(flipped.assignment_for(&"HB").waypoints_yd[0]).is_equal(Vector2(-6, 4))
	# Same receivers, same read order.
	assert_array(flipped.read_order).is_equal(play.read_order)
	# The original is untouched.
	assert_vector(play.assignment_for(&"WR1").waypoints_yd[1]).is_equal(Vector2(-9, -8))


func test_flip_twice_gives_back_the_original() -> void:
	var play := FormationFixtures.slant_flat()
	var back := play.flipped().flipped()
	for a: PlayAssignment in play.assignments:
		assert_array(Array(back.assignment_for(a.role).waypoints_yd)).is_equal(Array(a.waypoints_yd))


func test_flip_mirrors_zone_landmark() -> void:
	var a := FormationFixtures.assignment(&"CB1", PlayAssignment.Kind.ZONE)
	a.zone_landmark_yd = Vector2(-12, 10)
	assert_vector(a.mirrored().zone_landmark_yd).is_equal(Vector2(12, 10))


func test_validate_catches_role_not_in_formation() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"SL").role = &"TE"
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_unassigned_slot() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignments.remove_at(0)
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_ineligible_read() -> void:
	var play := FormationFixtures.slant_flat()
	play.read_order.append(&"G")
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_category_on_wrong_side() -> void:
	var play := FormationFixtures.slant_flat()
	play.category = Play.Category.BLITZ
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_defensive_kind_on_offense() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"C").kind = PlayAssignment.Kind.MAN
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_route_without_waypoints() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"WR2").waypoints_yd = PackedVector2Array()
	assert_array(Array(play.validate())).is_not_empty()


func test_defensive_play_validates() -> void:
	var play := Play.new()
	play.display_name = "Test Cover 1"
	play.category = Play.Category.MAN
	play.formation = FormationFixtures.cover_7()
	var list: Array[PlayAssignment] = []
	for slot: FormationSlot in play.formation.slots:
		var a := FormationFixtures.assignment(slot.role, PlayAssignment.Kind.MAN)
		a.target_role = &"WR1"
		list.append(a)
	play.assignments = list
	assert_array(Array(play.validate())).is_empty()
	play.assignments[0].target_role = &""
	assert_array(Array(play.validate())).is_not_empty()


func test_no_formation_is_an_error() -> void:
	var play := Play.new()
	assert_array(Array(play.validate())).is_not_empty()
