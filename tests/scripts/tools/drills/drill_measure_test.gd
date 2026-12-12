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
		t.move_states.append(0)
		t.wall_states.append(0)
		t.evading.append(0)
		t.on_floor.append(1)
		t.dive_recover_s.append(0.0)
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


func test_juke_window_cooldown_and_evade_frames() -> void:
	var t := _trace([8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0])
	for i in [2, 3, 4]:
		t.move_states[i] = CarrierMoves.State.JUKE
	for i in [8, 9]:
		t.move_states[i] = CarrierMoves.State.JUKE
	for i in [2, 3]:
		t.evading[i] = 1
	var m := DrillMeasure.measure(&"juke", t, _def([[1, &"juke", 1.0]]))
	assert_int(m[&"move_frames"]).is_equal(3)
	assert_int(m[&"cooldown_frames"]).is_equal(6)
	assert_int(m[&"evade_start_frame"]).is_equal(0)
	assert_int(m[&"evade_end_frame"]).is_equal(1)
	assert_float(m[&"entry_speed"]).is_equal(8.0)


func test_move_that_never_starts_gives_no_metrics() -> void:
	var t := _trace([8.0, 8.0, 8.0])
	assert_dict(DrillMeasure.measure(&"spin", t, _def([[1, &"spin", 1.0]]))).is_empty()


func test_hurdle_airtime_and_height() -> void:
	var t := _trace([8.0, 8.0, 8.0, 8.0, 8.0, 8.0])
	for i in [2, 3, 4]:
		t.on_floor[i] = 0
	t.positions[3] = Vector3(0.0, 0.5, 3.0)
	var m := DrillMeasure.measure(&"hurdle", t, _def([[1, &"jump", 1.0]]))
	assert_int(m[&"airtime_frames"]).is_equal(3)
	assert_float(m[&"peak_height"]).is_equal_approx(0.5, 0.0001)


func test_wall_run_window() -> void:
	var t := _trace([7.0, 7.0, 7.0, 7.0, 7.0, 6.0])
	for i in [1, 2, 3]:
		t.wall_states[i] = WallMoves.State.WALL_RUN
	var m := DrillMeasure.measure(&"wall_run", t, _def([]))
	assert_int(m[&"run_frames"]).is_equal(3)
	assert_float(m[&"entry_speed"]).is_equal(7.0)
	assert_float(m[&"exit_speed"]).is_equal(7.0)


func test_tackle_without_contact_reads_minus_one() -> void:
	var m := DrillMeasure.measure(&"tackle_back", _trace([8.0, 8.0]), _def([]))
	assert_int(m[&"frames_to_contact"]).is_equal(-1)


func test_pursuit_missed_flag() -> void:
	var t := _trace([8.0, 8.0, 8.0])
	assert_int(DrillMeasure.measure(&"pursuit_angle", t, _def([]))[&"missed"]).is_equal(1)
	t.contact_frame = 2
	assert_int(DrillMeasure.measure(&"pursuit_angle", t, _def([]))[&"missed"]).is_equal(0)


func test_pursuit_intercept_distance_is_the_defenders_path() -> void:
	# #670 cleanup: the metric measures the pursuing defender (body 1), not the
	# carrier (body 0). The defender runs 1 m per frame for 3 frames to contact;
	# the carrier runs a different path entirely and must not touch the number.
	var t := _trace([8.0, 8.0, 8.0])
	for i in 3:
		t.other_positions.append(Vector3(0.0, 0.0, float(i)))
		t.positions[i] = Vector3(5.0, 0.0, float(10 + i))
	t.contact_frame = 2
	var m := DrillMeasure.measure(&"pursuit_angle", t, _def([]))
	assert_float(m[&"intercept_distance"]).is_equal_approx(2.0, 0.0001)
	# A miss runs the full defender path to the timeout.
	var t2 := _trace([8.0, 8.0, 8.0])
	for i in 3:
		t2.other_positions.append(Vector3(0.0, 0.0, float(i)))
	var m2 := DrillMeasure.measure(&"pursuit_angle", t2, _def([]))
	assert_float(m2[&"intercept_distance"]).is_equal_approx(2.0, 0.0001)


func test_wall_catch_window_airtime_and_landing() -> void:
	# leap starts on entry 2 (still on the floor there), airborne 3-5, caught
	# on 5, first grounded sample on 6.
	var t := _trace([8.0, 8.0, 8.0, 6.0, 5.0, 4.0, 5.5, 5.5])
	t.leap_frame = 2
	t.caught_frame = 5
	for i in [3, 4, 5]:
		t.on_floor[i] = 0
	var m := DrillMeasure.measure(&"wall_catch", t, _def([]))
	assert_int(m[&"catch_window_frames"]).is_equal(4)
	assert_int(m[&"airtime_frames"]).is_equal(3)
	assert_float(m[&"landing_speed"]).is_equal(5.5)


func test_wall_catch_that_never_catches_reads_minus_one() -> void:
	var t := _trace([8.0, 8.0, 8.0, 6.0, 6.0, 6.0])
	t.leap_frame = 1
	for i in [2, 3, 4]:
		t.on_floor[i] = 0
	var m := DrillMeasure.measure(&"wall_catch", t, _def([]))
	assert_int(m[&"catch_window_frames"]).is_equal(-1)
	assert_int(m[&"airtime_frames"]).is_equal(3)


func test_wall_catch_without_a_leap_measures_nothing() -> void:
	var t := _trace([8.0, 8.0])
	assert_dict(DrillMeasure.measure(&"wall_catch", t, _def([]))).is_empty()
