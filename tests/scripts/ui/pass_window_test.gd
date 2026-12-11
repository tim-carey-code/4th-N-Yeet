# Tests for PassWindow (issue #479): the open, wall, double-covered and
# out-of-range flags a receiver's pass icon shows.
extends GdUnitTestSuite

var _t: HudTuning
var _arena: ArenaData
var _qb := Vector3(0, 0, -5)


func before_test() -> void:
	_t = preload("res://data/ui/hud_tuning.tres")
	_arena = preload("res://data/arenas/capsule_7v7.tres").duplicate() as ArenaData


func _eval(receiver: Vector3, defenders: Array, max_range := 40.0, wall_range := 1.5) -> int:
	return PassWindow.evaluate(_qb, receiver, defenders, _arena, max_range, wall_range, _t)


func test_shipped_pass_window_tuning_is_valid() -> void:
	assert_array(Array(_t.validate())).is_empty()
	var bad := _t.duplicate() as HudTuning
	bad.open_pulse_scale = 0.5
	assert_array(Array(bad.validate())).is_not_empty()
	bad = _t.duplicate() as HudTuning
	bad.open_separation_m = 0.0
	assert_array(Array(bad.validate())).is_not_empty()


func test_a_receiver_with_nobody_near_is_wide_open() -> void:
	assert_int(_eval(Vector3(0, 0, 10), [])).is_equal(PassWindow.OPEN)
	assert_int(_eval(Vector3(0, 0, 10), [Vector3(0, 0, 10 + _t.open_separation_m + 0.1)])).is_equal(PassWindow.OPEN)


func test_a_defender_inside_the_separation_closes_the_window() -> void:
	assert_int(_eval(Vector3(0, 0, 10), [Vector3(0, 0, 10 + _t.open_separation_m - 0.1)])).is_equal(0)


func test_two_defenders_close_by_double_cover_him_and_never_open() -> void:
	var near := _t.double_cover_radius_m - 0.1
	var flags := _eval(Vector3(0, 0, 10), [Vector3(near, 0, 10), Vector3(-near, 0, 10)])
	assert_int(flags & PassWindow.COVERED).is_equal(PassWindow.COVERED)
	assert_int(flags & PassWindow.OPEN).is_equal(0)
	# One close defender and one farther out is not double coverage.
	var one := _eval(Vector3(0, 0, 10), [Vector3(near, 0, 10), Vector3(_t.double_cover_radius_m + 1.0, 0, 10)])
	assert_int(one & PassWindow.COVERED).is_equal(0)


func test_height_is_ignored_in_the_distances() -> void:
	assert_int(_eval(Vector3(0, 0, 10), [Vector3(0, 9, 11)]) & PassWindow.OPEN).is_equal(0)


func test_beyond_the_throw_range_is_out_of_range() -> void:
	assert_int(_eval(Vector3(0, 0, 10), [], 14.9) & PassWindow.OUT_OF_RANGE).is_equal(PassWindow.OUT_OF_RANGE)
	assert_int(_eval(Vector3(0, 0, 10), [], 15.1) & PassWindow.OUT_OF_RANGE).is_equal(0)
	# Out of range still says whether he is open.
	assert_int(_eval(Vector3(0, 0, 10), [], 5.0)).is_equal(PassWindow.OPEN | PassWindow.OUT_OF_RANGE)


func test_a_receiver_at_a_sideline_wall_is_in_the_wall_window() -> void:
	var edge := _arena.total_width_m() / 2.0
	assert_int(_eval(Vector3(edge - 1.0, 0, 0), []) & PassWindow.WALL).is_equal(PassWindow.WALL)
	assert_int(_eval(Vector3(-edge + 1.0, 0, 0), []) & PassWindow.WALL).is_equal(PassWindow.WALL)
	assert_int(_eval(Vector3(edge - 3.0, 0, 0), []) & PassWindow.WALL).is_equal(0)
	assert_int(_eval(Vector3(0, 0, 10), []) & PassWindow.WALL).is_equal(0)


func test_the_end_walls_count_too() -> void:
	var end := _arena.total_length_m() / 2.0
	assert_bool(PassWindow.in_wall_window(Vector3(0, 0, end - 1.0), _arena, 1.5)).is_true()
	assert_bool(PassWindow.in_wall_window(Vector3(0, 0, -end + 1.0), _arena, 1.5)).is_true()


func test_no_wall_window_at_chainlink_corners_or_past_the_wall() -> void:
	var edge := _arena.total_width_m() / 2.0
	var surfaces := PackedInt32Array(_arena.wall_surfaces)
	surfaces[ArenaData.Wall.LEFT_SIDE] = ArenaData.WallSurface.CHAINLINK
	_arena.wall_surfaces = surfaces
	assert_bool(PassWindow.in_wall_window(Vector3(edge - 1.0, 0, 0), _arena, 1.5)).is_false()
	# The other sideline still works.
	assert_bool(PassWindow.in_wall_window(Vector3(-edge + 1.0, 0, 0), _arena, 1.5)).is_true()
	# Inside a corner's no-wall-moves zone there is no wall move.
	var end := _arena.total_length_m() / 2.0
	assert_bool(PassWindow.in_wall_window(Vector3(-edge + 1.0, 0, end - _arena.corner_no_wall_moves_m * 0.5), _arena, 1.5)).is_false()
	# Outside the walls, or with no arena, never.
	assert_bool(PassWindow.in_wall_window(Vector3(edge + 1.0, 0, 0), _arena, 1.5)).is_false()
	assert_bool(PassWindow.in_wall_window(Vector3(-edge + 1.0, 0, 0), null, 1.5)).is_false()


func test_flags_combine_and_the_bits_are_distinct() -> void:
	var bits := [PassWindow.OPEN, PassWindow.WALL, PassWindow.COVERED, PassWindow.OUT_OF_RANGE]
	var all := 0
	for b: int in bits:
		assert_int(all & b).is_equal(0)
		all |= b
	var edge := _arena.total_width_m() / 2.0
	var flags := _eval(Vector3(edge - 1.0, 0, 20), [], 10.0)
	assert_int(flags).is_equal(PassWindow.OPEN | PassWindow.WALL | PassWindow.OUT_OF_RANGE)
