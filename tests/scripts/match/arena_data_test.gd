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
