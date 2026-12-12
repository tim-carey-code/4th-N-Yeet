# Tests for the drill metric maths (issue #616), on hand-made sample arrays.
extends GdUnitTestSuite

const NEVER := DrillMetrics.NEVER


func _f(values: Array) -> PackedFloat64Array:
	return PackedFloat64Array(values)


func test_frames_to_fraction() -> void:
	var speeds := _f([0.0, 2.0, 4.0, 6.0, 8.0, 9.0, 10.0])
	assert_int(DrillMetrics.frames_to_fraction(speeds, 10.0, 0.5)).is_equal(3)
	assert_int(DrillMetrics.frames_to_fraction(speeds, 10.0, 0.9)).is_equal(5)
	assert_int(DrillMetrics.frames_to_fraction(speeds, 10.0, 1.0)).is_equal(6)
	assert_int(DrillMetrics.frames_to_fraction(speeds, 12.0, 1.0)).is_equal(NEVER)


func test_frames_to_fraction_counts_from_the_start_frame() -> void:
	var speeds := _f([5.0, 5.0, 0.0, 3.0, 6.0])
	assert_int(DrillMetrics.frames_to_fraction(speeds, 6.0, 1.0, 2)).is_equal(2)


func test_frames_to_below_is_the_stop_time() -> void:
	var speeds := _f([8.0, 8.0, 6.0, 3.0, 0.9, 0.4, 0.0])
	assert_int(DrillMetrics.frames_to_below(speeds, 0.5, 2)).is_equal(3)
	assert_int(DrillMetrics.frames_to_below(_f([5.0, 5.0]), 0.5)).is_equal(NEVER)


func test_peak_and_lowest_within_a_range() -> void:
	var v := _f([1.0, 7.0, 3.0, 9.0, 2.0])
	assert_float(DrillMetrics.peak(v)).is_equal(9.0)
	assert_float(DrillMetrics.peak(v, 0, 2)).is_equal(7.0)
	assert_float(DrillMetrics.lowest(v, 1, 3)).is_equal(3.0)
	assert_float(DrillMetrics.peak(_f([]))).is_equal(0.0)


func test_path_length_and_displacement_ignore_height() -> void:
	var p := PackedVector3Array([Vector3(0, 0, 0), Vector3(3, 5, 0), Vector3(3, 0, 4)])
	assert_float(DrillMetrics.path_length(p)).is_equal_approx(7.0, 0.0001)
	assert_float(DrillMetrics.path_length(p, 1)).is_equal_approx(4.0, 0.0001)
	assert_float(DrillMetrics.displacement(p, 0, 2)).is_equal_approx(5.0, 0.0001)


func test_lateral_shift_is_distance_off_the_start_line() -> void:
	var p := PackedVector3Array([Vector3.ZERO, Vector3(1.5, 0, 6.0)])
	assert_float(DrillMetrics.lateral_shift(p, 0, 1, Vector3(0, 0, 1))).is_equal_approx(1.5, 0.0001)
	assert_float(DrillMetrics.lateral_shift(p, 0, 1, Vector3.ZERO)).is_equal(0.0)


func test_heading_is_zero_downfield_and_positive_toward_plus_x() -> void:
	assert_float(DrillMetrics.heading_deg(Vector3(0, 0, 5))).is_equal_approx(0.0, 0.001)
	assert_float(DrillMetrics.heading_deg(Vector3(5, 0, 0))).is_equal_approx(90.0, 0.001)
	assert_float(DrillMetrics.heading_deg(Vector3(0, 0, -5))).is_equal_approx(180.0, 0.001)
	assert_float(DrillMetrics.heading_deg(Vector3.ZERO)).is_equal(0.0)


func test_angle_between_wraps_around() -> void:
	assert_float(DrillMetrics.angle_between_deg(170.0, -170.0)).is_equal_approx(20.0, 0.001)
	assert_float(DrillMetrics.angle_between_deg(10.0, 40.0)).is_equal_approx(30.0, 0.001)


func test_frames_to_heading_within_tolerance() -> void:
	var headings := _f([0.0, 20.0, 50.0, 80.0, 88.0, 90.0])
	var speeds := _f([8.0, 7.0, 6.0, 5.0, 5.0, 5.0])
	# Within 5 degrees of 90 first happens at index 4 (88).
	assert_int(DrillMetrics.frames_to_heading(headings, speeds, 90.0, 5.0, 1)).is_equal(3)
	assert_int(DrillMetrics.frames_to_heading(headings, speeds, -90.0, 5.0)).is_equal(NEVER)


func test_frames_to_heading_skips_samples_too_slow_to_have_a_heading() -> void:
	var headings := _f([90.0, 90.0, 90.0])
	var speeds := _f([0.1, 0.2, 4.0])
	assert_int(DrillMetrics.frames_to_heading(headings, speeds, 90.0, 5.0)).is_equal(2)


func test_speed_kept_pct() -> void:
	assert_float(DrillMetrics.speed_kept_pct(8.0, 6.0)).is_equal_approx(75.0, 0.0001)
	assert_float(DrillMetrics.speed_kept_pct(0.0, 6.0)).is_equal(0.0)


func test_first_window_and_its_length() -> void:
	var flags := PackedByteArray([0, 0, 1, 1, 1, 0, 1])
	var w := DrillMetrics.first_window(flags)
	assert_that(w).is_equal(Vector2i(2, 4))
	assert_int(DrillMetrics.window_frames(w)).is_equal(3)
	assert_that(DrillMetrics.first_window(flags, 5)).is_equal(Vector2i(6, 6))
	var none := DrillMetrics.first_window(PackedByteArray([0, 0]))
	assert_that(none).is_equal(Vector2i(NEVER, NEVER))
	assert_int(DrillMetrics.window_frames(none)).is_equal(0)


func test_peak_height_is_above_the_start_height() -> void:
	var y := _f([0.9, 1.1, 1.9, 2.4, 1.5, 0.9])
	assert_float(DrillMetrics.peak_height(y)).is_equal_approx(1.5, 0.0001)
