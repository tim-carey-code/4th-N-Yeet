# Tests for scripts/match/arena_data.gd and the arena files in data/arenas/.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"


func test_yards_convert_to_meters() -> void:
	assert_float(ArenaData.yd_to_m(1.0)).is_equal_approx(0.9144, 0.00001)
	assert_float(ArenaData.yd_to_m(80.0)).is_equal_approx(73.152, 0.001)
	assert_float(ArenaData.yd_to_m(0.0)).is_equal(0.0)


func test_capsule_7v7_has_gdd_values() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	assert_object(arena).is_not_null()
	# Tightened in #278 so the sideline walls come into play.
	assert_float(arena.field_length_yd).is_equal(50.0)
	assert_float(arena.field_width_yd).is_equal(32.0)
	assert_float(arena.end_zone_depth_yd).is_equal(8.0)
	assert_float(arena.apron_yd).is_equal(1.0)
	assert_float(arena.wall_height_m).is_equal(3.0)
	assert_float(arena.corner_no_wall_moves_m).is_equal(2.0)
	assert_bool(arena.uses_fixed_lines()).is_false()
	assert_float(arena.first_down_distance_yd).is_equal(15.0)


func test_capsule_7v7_sizes_in_meters() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	# GDD 04: 50 yd x 32 yd is 45.7 m x 29.3 m, 66 yd (60.4 m) with the end zones.
	assert_float(arena.field_length_m()).is_equal_approx(45.72, 0.001)
	assert_float(arena.field_width_m()).is_equal_approx(29.261, 0.001)
	assert_float(arena.total_length_m()).is_equal_approx(60.350, 0.001)
	assert_float(arena.total_width_m()).is_equal_approx(31.090, 0.001)


func test_fixed_first_down_lines_convert_to_meters() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.first_down_distance_yd = 0.0
	arena.first_down_lines_yd = PackedFloat32Array([20.0, 40.0, 60.0])
	var lines := arena.first_down_lines_m()
	assert_int(lines.size()).is_equal(3)
	# Own 20 is 18.288 m from the goal line.
	assert_float(lines[0]).is_equal_approx(18.288, 0.001)


func test_standard_11v11_loads_with_bigger_field() -> void:
	var small: ArenaData = load(CAPSULE_7V7)
	var big: ArenaData = load(STANDARD_11V11)
	assert_object(big).is_not_null()
	assert_float(big.field_length_yd).is_equal(100.0)
	assert_float(big.field_width_yd).is_equal_approx(53.3, 0.001)
	assert_float(big.field_length_m()).is_greater(small.field_length_m())
	assert_float(big.field_width_m()).is_greater(small.field_width_m())
	# Every first-down line sits inside the field.
	for yards: float in big.first_down_lines_yd:
		assert_float(yards).is_between(0.0, big.field_length_yd)


func test_both_arenas_validate() -> void:
	assert_array(Array((load(CAPSULE_7V7) as ArenaData).validate())).is_empty()
	assert_array(Array((load(STANDARD_11V11) as ArenaData).validate())).is_empty()


func test_validate_catches_lines_out_of_order() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.first_down_lines_yd = PackedFloat32Array([30, 70, 50])
	assert_array(Array(arena.validate())).is_not_empty()


func test_validate_catches_line_outside_field() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.first_down_lines_yd = PackedFloat32Array([30, 50, 85])
	assert_array(Array(arena.validate())).is_not_empty()


func test_validate_catches_empty_arena() -> void:
	assert_array(Array(ArenaData.new().validate())).is_not_empty()


func test_arenas_have_a_surface_for_every_wall() -> void:
	var capsule: ArenaData = load(CAPSULE_7V7)
	assert_array(Array(capsule.wall_surfaces)).is_equal([
		ArenaData.WallSurface.CONCRETE, ArenaData.WallSurface.CONCRETE,
		ArenaData.WallSurface.PADDED, ArenaData.WallSurface.PADDED])
	assert_int((load(STANDARD_11V11) as ArenaData).wall_surfaces.size()).is_equal(ArenaData.Wall.size())


func test_validate_catches_bad_wall_surfaces() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.wall_surfaces = PackedInt32Array([0, 0, 1])
	assert_array(Array(arena.validate())).is_not_empty()
	arena.wall_surfaces = PackedInt32Array([0, 0, 1, 7])
	assert_array(Array(arena.validate())).is_not_empty()


func test_validate_catches_corners_covering_a_wall() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.corner_no_wall_moves_m = 20.0
	assert_array(Array(arena.validate())).is_not_empty()
	arena.corner_no_wall_moves_m = 0.0
	assert_array(Array(arena.validate())).is_not_empty()


func test_first_down_systems_from_decision_0011() -> void:
	# The capsule moved from fixed lines to 15 yd to gain in #278.
	var capsule: ArenaData = load(CAPSULE_7V7)
	assert_bool(capsule.uses_fixed_lines()).is_false()
	assert_float(capsule.first_down_distance_yd).is_equal(15.0)
	assert_float(capsule.yard_marker_spacing_yd).is_equal(10.0)
	var big: ArenaData = load(STANDARD_11V11)
	assert_bool(big.uses_fixed_lines()).is_false()
	assert_float(big.first_down_distance_yd).is_equal(10.0)
	assert_float(big.yard_marker_spacing_yd).is_equal(10.0)


func test_validate_needs_exactly_one_first_down_system() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	assert_array(Array(arena.validate())).is_empty()
	arena.first_down_lines_yd = PackedFloat32Array([20.0])
	assert_array(Array(arena.validate())).is_not_empty()
	arena.first_down_distance_yd = 0.0
	assert_array(Array(arena.validate())).is_empty()
	arena.first_down_lines_yd = PackedFloat32Array()
	assert_array(Array(arena.validate())).is_not_empty()
	arena.first_down_distance_yd = 0.0
	assert_array(Array(arena.validate())).is_not_empty()


func test_validate_needs_positive_yard_line_spacing() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.yard_marker_spacing_yd = 0.0
	assert_array(Array(arena.validate())).is_not_empty()


# --- Wall hotspots (issue #516) ---

func test_shipped_hotspots_sit_on_both_wall_run_sidelines() -> void:
	for path: String in [CAPSULE_7V7, STANDARD_11V11]:
		var arena: ArenaData = load(path)
		assert_int(arena.hotspots.size()).is_equal(2)
		for spot: WallHotspot in arena.hotspots:
			assert_int(spot.side).is_between(ArenaData.Wall.LEFT_SIDE, ArenaData.Wall.RIGHT_SIDE)
			assert_float(spot.width_yd).is_greater(0.0)
		assert_array(Array(arena.validate())).is_empty()


func test_shipped_hotspots_straddle_midfield_clear_of_the_corners() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	var corner := arena.corner_no_wall_moves_m
	for spot: WallHotspot in arena.hotspots:
		var span := arena.hotspot_span_m(spot)
		var mid := arena.wall_length_m(spot.side) / 2.0
		# Centered on midfield, so it reads the same from either end (decision 0014).
		assert_float((span.x + span.y) / 2.0).is_equal_approx(mid, 0.001)
		assert_float(span.x).is_greater(corner)
		assert_float(span.y).is_less(arena.wall_length_m(spot.side) - corner)


func test_wall_length_m_covers_side_and_end_walls() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	assert_float(arena.wall_length_m(ArenaData.Wall.LEFT_SIDE)).is_equal_approx(arena.total_length_m(), 0.001)
	assert_float(arena.wall_length_m(ArenaData.Wall.RIGHT_SIDE)).is_equal_approx(arena.total_length_m(), 0.001)
	assert_float(arena.wall_length_m(ArenaData.Wall.HOME_END)).is_equal_approx(arena.total_width_m(), 0.001)
	assert_float(arena.wall_length_m(-1)).is_equal(0.0)


func _with_hotspot(spot: WallHotspot) -> ArenaData:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.hotspots = [spot]
	return arena


func _midfield_spot(side: int = ArenaData.Wall.LEFT_SIDE) -> WallHotspot:
	var spot := WallHotspot.new()
	spot.side = side
	spot.center_yd = 33.0
	spot.width_yd = 6.0
	return spot


func test_a_valid_hotspot_passes_validation() -> void:
	assert_array(Array(_with_hotspot(_midfield_spot()).validate())).is_empty()
	# End walls work too: the home end wall is 34 yd inside, corner zones 2 m at each end.
	var spot := _midfield_spot(ArenaData.Wall.HOME_END)
	spot.center_yd = 17.0
	spot.width_yd = 4.0
	assert_array(Array(_with_hotspot(spot).validate())).is_empty()


func test_validate_rejects_a_hotspot_on_a_chain_link_wall() -> void:
	var arena := _with_hotspot(_midfield_spot(ArenaData.Wall.RIGHT_SIDE))
	var surfaces := PackedInt32Array(arena.wall_surfaces)
	surfaces[ArenaData.Wall.RIGHT_SIDE] = ArenaData.WallSurface.CHAINLINK
	arena.wall_surfaces = surfaces
	var errors := Array(arena.validate())
	assert_array(errors).is_not_empty()
	assert_str(errors[0]).contains("chain-link")


func test_validate_rejects_hotspots_reaching_into_a_corner_zone() -> void:
	# Touching the home-end corner zone: the span starts at 0 m, corner zone is 2 m.
	var near := _midfield_spot()
	near.center_yd = 3.0
	assert_array(Array(_with_hotspot(near).validate())).is_not_empty()
	# Too close to the away-end corner: the capsule side wall is 66 yd inside.
	var far := _midfield_spot()
	far.center_yd = 63.0
	assert_array(Array(_with_hotspot(far).validate())).is_not_empty()


func test_validate_rejects_hotspots_that_do_not_fit_their_wall() -> void:
	var spot := _midfield_spot()
	spot.center_yd = 63.0
	spot.width_yd = 8.0
	assert_array(Array(_with_hotspot(spot).validate())).is_not_empty()


func test_validate_reports_a_broken_hotspot() -> void:
	var arena := _with_hotspot(null)
	assert_array(Array(arena.validate())).is_not_empty()
	var zero_width := _midfield_spot()
	zero_width.width_yd = 0.0
	assert_array(Array(_with_hotspot(zero_width).validate())).is_not_empty()
	var bad_side := _midfield_spot()
	bad_side.side = 9
	var errors := Array(_with_hotspot(bad_side).validate())
	assert_array(errors).is_not_empty()
	assert_str(errors[0]).contains("not a wall")


func test_validate_rejects_overlapping_hotspots_on_one_wall() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	var other := _midfield_spot()
	other.center_yd = 36.0
	arena.hotspots = [_midfield_spot(), other]
	var errors := Array(arena.validate())
	assert_array(errors).is_not_empty()
	assert_str(errors[0]).contains("overlap")
	# Non-overlapping spots on the same wall are fine.
	other.center_yd = 45.0
	assert_array(Array(arena.validate())).is_empty()
