# Tests for scripts/match/play.gd and play_assignment.gd.
extends GdUnitTestSuite


func _mirror(points: PackedVector2Array) -> Array:
	var out: Array = []
	for p: Vector2 in points:
		out.append(Vector2(-p.x, p.y))
	return out


func test_fixture_play_is_valid() -> void:
	assert_array(Array(FormationFixtures.slant_flat().validate())).is_empty()
	assert_array(Array(FormationFixtures.slant_flat().validate(7))).is_empty()


func test_route_points_are_relative_and_toward_the_middle() -> void:
	var play := FormationFixtures.slant_flat()
	# WR1 lines up 15 yd left; its slant goes 3 yd up, then 4 in and 8 up.
	var wr1 := play.waypoints_in_formation_space(&"WR1")
	assert_vector(wr1[0]).is_equal(Vector2(-15, -3))
	assert_vector(wr1[1]).is_equal(Vector2(-11, -8))
	# WR2 runs the same numbers from the right side, so it breaks left.
	var wr2 := play.waypoints_in_formation_space(&"WR2")
	assert_vector(wr2[1]).is_equal(Vector2(11, -8))
	# The QB is on the ball: +x is the team's right, so a straight drop stays at x = 0.
	assert_vector(play.waypoints_in_formation_space(&"QB")[0]).is_equal(Vector2(0, 8))


func test_flip_mirrors_every_route() -> void:
	var play := FormationFixtures.slant_flat()
	var flipped := play.flipped()
	assert_array(Array(flipped.validate())).is_empty()
	for a: PlayAssignment in play.assignments:
		var original := play.waypoints_in_formation_space(a.role)
		assert_array(Array(flipped.waypoints_in_formation_space(a.role))).is_equal(_mirror(original))
	assert_array(flipped.read_order).is_equal(play.read_order)


func test_flip_mirrors_a_route_from_the_ball() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"QB").waypoints_yd = PackedVector2Array([Vector2(5, -2)])
	var flipped := play.flipped()
	assert_vector(flipped.waypoints_in_formation_space(&"QB")[0]).is_equal(Vector2(-5, 7))


func test_flip_leaves_the_original_alone() -> void:
	var play := FormationFixtures.slant_flat()
	var before := play.waypoints_in_formation_space(&"WR1")
	play.flipped()
	assert_array(Array(play.waypoints_in_formation_space(&"WR1"))).is_equal(Array(before))
	assert_vector(play.formation.slot_for(&"WR1").offset_yd).is_equal(Vector2(-15, 0))


func test_flip_twice_gives_back_the_original() -> void:
	var play := FormationFixtures.slant_flat()
	var back := play.flipped().flipped()
	for a: PlayAssignment in play.assignments:
		assert_array(Array(back.waypoints_in_formation_space(a.role))).is_equal(Array(play.waypoints_in_formation_space(a.role)))


func test_flip_mirrors_zone_landmark() -> void:
	var a := FormationFixtures.assignment(&"CB1", PlayAssignment.Kind.ZONE)
	a.zone_landmark_yd = Vector2(-12, 10)
	assert_vector(a.mirrored(false).zone_landmark_yd).is_equal(Vector2(12, 10))


func test_null_assignment_does_not_crash() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignments.append(null)
	assert_array(Array(play.validate())).is_not_empty()
	assert_object(play.assignment_for(&"WR1")).is_not_null()
	assert_int(play.flipped().assignments.size()).is_equal(7)


func test_null_slot_does_not_crash() -> void:
	var play := FormationFixtures.slant_flat()
	play.formation.slots[0] = null
	assert_array(Array(play.validate())).is_not_empty()
	assert_int(play.formation.positions_at(20.0, 1).size()).is_equal(6)
	assert_int(play.flipped().formation.slot_count()).is_equal(6)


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


func test_validate_catches_repeated_read() -> void:
	var play := FormationFixtures.slant_flat()
	play.read_order.append(&"WR1")
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_read_of_a_blocker() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"HB").kind = PlayAssignment.Kind.BLOCK
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_pass_play_without_reads() -> void:
	var play := FormationFixtures.slant_flat()
	play.read_order.clear()
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_category_on_wrong_side() -> void:
	var play := FormationFixtures.slant_flat()
	play.category = Play.Category.BLITZ
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_unknown_category() -> void:
	var play := FormationFixtures.slant_flat()
	play.set("category", 42)
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_defensive_kind_on_offense() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"C").kind = PlayAssignment.Kind.MAN
	assert_array(Array(play.validate())).is_not_empty()


func test_validate_catches_moving_kind_without_waypoints() -> void:
	var play := FormationFixtures.slant_flat()
	play.assignment_for(&"WR2").waypoints_yd = PackedVector2Array()
	assert_array(Array(play.validate())).is_not_empty()
	var drop := FormationFixtures.slant_flat()
	drop.assignment_for(&"QB").waypoints_yd = PackedVector2Array()
	assert_array(Array(drop.validate())).is_not_empty()


func test_validate_checks_team_size() -> void:
	assert_array(Array(FormationFixtures.slant_flat().validate(11))).is_not_empty()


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
