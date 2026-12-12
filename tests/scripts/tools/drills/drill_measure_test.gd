# Tests for DrillMeasure on hand-made traces (issue #616): the right frame
# counts and speeds come out, and never-happened reads -1.
extends GdUnitTestSuite


func _trace(speeds: Array, headings: Array = [], planting: Array = [], top: float = 10.0) -> DrillTrace:
	var t := DrillTrace.new()
	t.top_speed = top
	for i in speeds.size():
		t.speeds.append(speeds[i])
		t.headings_deg.append(headings[i] if i < headings.size() else 0.0)
		t.positions.append(Vector3(0.0, 0.0, float(i)))
		t.planting.append(planting[i] if i < planting.size() else 0)
	return t


func _def(commands: Array) -> DrillDefinition:
	var d := DrillDefinition.new()
	d.id = &"x"
	d.bodies.append(DrillBodySpec.new())
	for c: Array in commands:
		var cmd := DrillCommand.new()
		cmd.frame = c[0]
		cmd.command = c[1]
		cmd.value = c[2]
		cmd.strength = c[3] if c.size() > 3 else 1.0
		d.commands.append(cmd)
	return d


func test_top_speed_frames_and_peaks() -> void:
	var speeds := [0.0, 2.0, 5.0, 8.0, 9.5, 10.0, 10.0, 10.0, 12.0, 15.0]
	var t := _trace(speeds)
	t.turbo_scale = 1.5
	var m := DrillMeasure.measure(&"top_speed", t, _def([[0, &"move", 0.0], [7, &"turbo", 1.0]]))
	assert_int(m[&"frames_to_50pct"]).is_equal(2)
	assert_int(m[&"frames_to_90pct"]).is_equal(4)
	assert_int(m[&"frames_to_100pct"]).is_equal(5)
	assert_float(m[&"peak_speed"]).is_equal(10.0)
	assert_float(m[&"metres_to_90pct"]).is_equal_approx(4.0, 0.0001)
	assert_float(m[&"peak_speed_turbo"]).is_equal(15.0)
	assert_int(m[&"frames_to_100pct_turbo"]).is_equal(2)


func test_top_speed_never_reached_is_minus_one() -> void:
	var m := DrillMeasure.measure(&"top_speed", _trace([0.0, 1.0, 2.0]), _def([[0, &"move", 0.0]]))
	assert_int(m[&"frames_to_100pct"]).is_equal(-1)
	assert_float(m[&"metres_to_90pct"]).is_equal(0.0)
	assert_bool(m.has(&"peak_speed_turbo")).is_false()


func test_stop_counts_from_the_release_frame() -> void:
	var speeds := [8.0, 8.0, 8.0, 6.0, 3.0, 1.0, 0.4, 0.0]
	var m := DrillMeasure.measure(&"stop", _trace(speeds),
			_def([[0, &"move", 0.0], [2, &"move", 0.0, 0.0]]))
	assert_int(m[&"frames_to_stopped"]).is_equal(4)
	assert_float(m[&"stop_distance"]).is_equal_approx(4.0, 0.0001)


func test_cut_reaches_the_new_heading() -> void:
	var speeds := [8.0, 8.0, 7.0, 6.5, 6.0, 6.5]
	var headings := [0.0, 0.0, 30.0, 60.0, 88.0, 90.0]
	var m := DrillMeasure.measure(&"cut_90", _trace(speeds, headings),
			_def([[0, &"move", 0.0], [1, &"move", 90.0]]))
	assert_int(m[&"frames_to_heading"]).is_equal(3)
	assert_float(m[&"min_speed"]).is_equal(6.0)
	assert_float(m[&"exit_speed"]).is_equal(6.0)
	assert_float(m[&"speed_kept"]).is_equal_approx(75.0, 0.0001)


func test_cut_plant_window_and_never_planted() -> void:
	var speeds := [8.0, 8.0, 5.0, 5.0, 6.0, 7.0]
	var headings := [0.0, 0.0, 0.0, 90.0, 90.0, 90.0]
	var cmds := [[0, &"move", 0.0], [1, &"move", 90.0]]
	var planted := DrillMeasure.measure(&"cut_90", _trace(speeds, headings, [0, 0, 1, 1, 0, 0]), _def(cmds))
	assert_int(planted[&"plant_on_frame"]).is_equal(1)
	assert_int(planted[&"plant_off_frame"]).is_equal(3)
	var none := DrillMeasure.measure(&"cut_90", _trace(speeds, headings), _def(cmds))
	assert_int(none[&"plant_on_frame"]).is_equal(-1)
	assert_int(none[&"plant_off_frame"]).is_equal(-1)


func test_cut_45_has_no_plant_metrics() -> void:
	var m := DrillMeasure.measure(&"cut_45", _trace([8.0, 8.0, 8.0], [0.0, 0.0, 45.0]),
			_def([[0, &"move", 0.0], [1, &"move", 45.0]]))
	assert_bool(m.has(&"plant_on_frame")).is_false()
	assert_bool(m.has(&"frames_to_heading")).is_true()


func test_unknown_drill_measures_nothing() -> void:
	assert_dict(DrillMeasure.measure(&"nope", _trace([1.0]), _def([]))).is_empty()
