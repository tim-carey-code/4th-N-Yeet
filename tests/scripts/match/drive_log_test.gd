# Tests for DriveLog (issue #344).
extends GdUnitTestSuite

var _log: DriveLog


func before_test() -> void:
	TranslationServer.set_locale("en")
	_log = DriveLog.new()


func test_records_plays_totals_yards_and_finishes_drive() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Power Sweep", 18.0, 8.0, [&"first_down"])
	_log.record_play(1, 15.0, "Wall Fade", 22.0, 7.0, [&"wall_catch", &"touchdown"])
	var done := _log.finish_drive(DriveLog.Result.TOUCHDOWN, 165.0)
	assert_int(_log.drives_snapshot().size()).is_equal(1)
	assert_int(_log.total_plays()).is_equal(2)
	assert_float(float(done["net_yards"])).is_equal_approx(40.0, 0.001)
	assert_bool(DriveLog.summarize_drive(done) == "2 plays, 40 yd, TD").is_true()


func test_starting_new_drive_auto_closes_previous_and_filters_by_team() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Slant Flat", 6.0, 5.0)
	_log.start_drive(1, 10.0, 2, 180.0)
	_log.record_play(1, 15.0, "HB Dive", -2.0, 4.0)
	_log.finish_drive(DriveLog.Result.TURNOVER_ON_DOWNS)
	var done := _log.drives_snapshot()
	assert_int(done.size()).is_equal(2)
	assert_int(_log.drives_for_team(0).size()).is_equal(1)
	assert_int(_log.drives_for_team(1).size()).is_equal(1)
	assert_int(int(done[0]["result"])).is_equal(DriveLog.Result.INTERRUPTED)
	# The auto-closed drive keeps its own last recorded clock (180 - 5), not the
	# incoming quarter's clock.
	assert_float(float(done[0]["end_clock_s"])).is_equal_approx(175.0, 0.001)


func test_json_round_trip_preserves_drives_and_plays() -> void:
	_log.start_drive(0, 10.0, 1, 120.0)
	_log.record_play(1, 15.0, "Post Wheel", 40.0, 9.0, [&"touchdown"])
	_log.finish_drive(DriveLog.Result.TOUCHDOWN, 111.0)
	_log.start_drive(1, 10.0, 1, 111.0)
	_log.record_play(1, 15.0, "Quick Slants", 5.0, 6.0)
	var raw := JSON.stringify(_log.to_dict())
	var restored := DriveLog.from_dict(JSON.parse_string(raw))
	assert_int(restored.drives_snapshot().size()).is_equal(1)
	assert_int(restored.total_plays()).is_equal(2)
	assert_bool(DriveLog.summarize_drive(restored.drives_snapshot()[0]) == "1 play, 40 yd, TD").is_true()
	assert_bool(restored.active_drive().is_empty()).is_false()


func test_no_active_drive_is_a_safe_no_op() -> void:
	_log.record_play(1, 15.0, "Ghost Play", 10.0, 5.0)
	assert_dict(_log.finish_drive(DriveLog.Result.TOUCHDOWN)).is_empty()
	assert_int(_log.drive_count()).is_equal(0)
	assert_int(_log.total_plays()).is_equal(0)


func test_drive_count_includes_active_drive_and_reset_clears_all() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Power Sweep", 8.0, 6.0)
	_log.finish_drive(DriveLog.Result.TURNOVER_ON_DOWNS)
	_log.start_drive(1, 10.0, 2, 180.0)
	assert_int(_log.drive_count()).is_equal(2)
	_log.reset()
	assert_int(_log.drive_count()).is_equal(0)
	assert_int(_log.drives_snapshot().size()).is_equal(0)
	assert_dict(_log.active_drive()).is_empty()


func test_elapsed_accumulates_across_quarter_break() -> void:
	# Clock resets to 180 at the quarter break; the drive spans both quarters.
	_log.start_drive(0, 10.0, 1, 120.0)
	_log.record_play(1, 15.0, "Slant Flat", 6.0, 30.0)
	_log.record_play(2, 9.0, "HB Dive", 4.0, 40.0)
	_log.record_play(3, 5.0, "Quick Slants", 2.0, 25.0)
	var done := _log.finish_drive(DriveLog.Result.TOUCHDOWN, 175.0)
	assert_float(float(done["elapsed_s"])).is_equal_approx(95.0, 0.001)


func test_returned_drive_is_a_copy_not_the_stored_history() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Post Wheel", 40.0, 9.0)
	var done := _log.finish_drive(DriveLog.Result.TOUCHDOWN)
	done["net_yards"] = 999.0
	(done["plays"] as Array).clear()
	assert_float(float(_log.drives_snapshot()[0]["net_yards"])).is_equal_approx(40.0, 0.001)
	assert_int((_log.drives_snapshot()[0]["plays"] as Array).size()).is_equal(1)


func test_active_drive_snapshot_is_read_only() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Power Sweep", 18.0, 8.0)
	var snapshot := _log.active_drive()
	snapshot["net_yards"] = 999.0
	snapshot["result"] = DriveLog.Result.TOUCHDOWN
	assert_float(float(_log.active_drive()["net_yards"])).is_equal_approx(18.0, 0.001)
	assert_int(int(_log.active_drive()["result"])).is_equal(DriveLog.Result.IN_PROGRESS)


func test_from_dict_ignores_malformed_input() -> void:
	var restored := DriveLog.from_dict({
		"drives": ["not-a-dict", {"drive_number": 1, "team": 0}, 42],
		"active": "not-a-dict",
		"junk": true,
	})
	assert_int(restored.drives_snapshot().size()).is_equal(1)
	assert_dict(restored.active_drive()).is_empty()
	var empty := DriveLog.from_dict({"drives": 7, "active": 3})
	assert_int(empty.drive_count()).is_equal(0)
	# The partial drive record is normalized with defaults instead of kept
	# broken: reads are safe and plays can never hit a missing key.
	assert_int(restored.drive_count()).is_equal(1)
	assert_int(restored.total_plays()).is_equal(0)
	assert_bool(DriveLog.summarize_drive(restored.drives_snapshot()[0]) == "0 plays, 0 yd, LIVE").is_true()
	restored.record_play(1, 15.0, "Ghost Play", 4.0, 3.0)
	assert_int(restored.total_plays()).is_equal(0)


func test_completed_drive_read_paths_are_copies_not_history() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Power Sweep", 18.0, 8.0)
	_log.finish_drive(DriveLog.Result.TOUCHDOWN)
	var filtered := _log.drives_for_team(0)
	filtered[0]["net_yards"] = 999.0
	(filtered[0]["plays"] as Array).clear()
	_log.drives_snapshot().clear()
	assert_int(_log.total_plays()).is_equal(1)
	assert_float(float(_log.drives_snapshot()[0]["net_yards"])).is_equal_approx(18.0, 0.001)
	assert_int((_log.drives_snapshot()[0]["plays"] as Array).size()).is_equal(1)
	var saved := _log.to_dict()
	assert_int((saved["drives"] as Array).size()).is_equal(1)
	assert_int(((saved["drives"] as Array)[0]["plays"] as Array).size()).is_equal(1)


func test_restored_log_can_be_read_and_continued() -> void:
	_log.start_drive(0, 10.0, 1, 120.0)
	_log.record_play(1, 15.0, "Post Wheel", 40.0, 9.0, [&"touchdown"])
	_log.finish_drive(DriveLog.Result.TOUCHDOWN, 111.0)
	_log.start_drive(1, 10.0, 1, 111.0)
	_log.record_play(1, 15.0, "Quick Slants", 5.0, 6.0)
	var restored := DriveLog.from_dict(JSON.parse_string(JSON.stringify(_log.to_dict())))
	assert_int(restored.total_plays()).is_equal(2)
	assert_int(restored.drives_for_team(0).size()).is_equal(1)
	assert_bool(DriveLog.summarize_drive(restored.drives_snapshot()[0]) == "1 play, 40 yd, TD").is_true()
	# Continue the restored active drive, then open a fresh one: no missing
	# keys, no drive_number collision with the restored history.
	restored.record_play(2, 10.0, "HB Dive", 3.0, 5.0)
	restored.finish_drive(DriveLog.Result.TURNOVER_ON_DOWNS)
	restored.start_drive(0, 10.0, 2, 90.0)
	restored.record_play(1, 15.0, "Slant Flat", 6.0, 5.0)
	assert_int(restored.drive_count()).is_equal(3)
	assert_int(restored.total_plays()).is_equal(4)
	assert_int(int(restored.active_drive()["drive_number"])).is_equal(3)


func test_partial_restore_derives_totals_from_retained_plays() -> void:
	var restored := DriveLog.from_dict({"active": {"start_clock_s": 120.0,
			"plays": [{"yards": 12.0, "elapsed_s": 7.0}]}})
	restored.record_play(2, 3.0, "Run", 4.0, 3.0)
	var drive := restored.active_drive()
	assert_float(float(drive["net_yards"])).is_equal_approx(16.0, 0.001)
	assert_float(float(drive["elapsed_s"])).is_equal_approx(10.0, 0.001)
	assert_float(float(drive["end_clock_s"])).is_equal_approx(110.0, 0.001)


func test_supplied_totals_are_preserved_over_play_sums() -> void:
	var restored := DriveLog.from_dict({"active": {"net_yards": 30.0, "elapsed_s": 20.0,
			"plays": [{"yards": 12.0, "elapsed_s": 7.0}]}})
	assert_float(float(restored.active_drive()["net_yards"])).is_equal_approx(30.0, 0.001)
	assert_float(float(restored.active_drive()["elapsed_s"])).is_equal_approx(20.0, 0.001)


func test_null_or_wrong_typed_fields_do_not_drop_valid_data() -> void:
	var raw := '{"drives":[{"drive_number":1,"team":0,"net_yards":null,"plays":[{"yards":9.0,"flags":["touchdown",null,5],"play_name":null}]}],' \
			+ '"active":{"drive_number":2,"team":1,"net_yards":null,"quarter":"x","plays":[{"yards":6.0,"elapsed_s":4.0,"flags":["sack",null]}]}}'
	var restored := DriveLog.from_dict(JSON.parse_string(raw))
	assert_int(restored.drives_snapshot().size()).is_equal(1)
	assert_int(restored.total_plays()).is_equal(2)
	var done := restored.drives_snapshot()[0]
	assert_float(float(done["net_yards"])).is_equal_approx(9.0, 0.001)
	assert_array(((done["plays"] as Array)[0] as Dictionary)["flags"]).contains_exactly(["touchdown"])
	assert_str(((done["plays"] as Array)[0] as Dictionary)["play_name"]).is_equal("")
	var active := restored.active_drive()
	assert_bool(active.is_empty()).is_false()
	assert_float(float(active["net_yards"])).is_equal_approx(6.0, 0.001)
	assert_int(int(active["quarter"])).is_equal(1)
	assert_array(((active["plays"] as Array)[0] as Dictionary)["flags"]).contains_exactly(["sack"])


func test_non_finite_saved_numbers_restore_to_finite_fallbacks() -> void:
	# A JSON "1e999" overflows to inf when the save file is parsed. Every
	# restored field must come back finite: SaveService refuses non-finite
	# numbers with ERR_INVALID_DATA, so one inf used to brick the whole
	# slot save (nothing in the log could be saved again).
	var raw := '{"drives":[{"drive_number":1e999,"team":1e999,"quarter":1e999,"start_yd":1e999,' \
			+ '"start_clock_s":1e999,"end_clock_s":1e999,"elapsed_s":1e999,"net_yards":1e999,"result":1e999,' \
			+ '"plays":[{"down":1e999,"to_go_yd":1e999,"yards":1e999,"elapsed_s":1e999}]}],' \
			+ '"active":{"start_yd":1e999,"start_clock_s":1e999,"end_clock_s":1e999,' \
			+ '"elapsed_s":-1e999,"net_yards":1e999}}'
	var restored := DriveLog.from_dict(JSON.parse_string(raw))
	var done := restored.drives_snapshot()[0]
	assert_int(int(done["drive_number"])).is_equal(0)
	assert_int(int(done["team"])).is_equal(0)
	assert_int(int(done["quarter"])).is_equal(1)
	assert_float(float(done["start_yd"])).is_equal_approx(0.0, 0.001)
	assert_float(float(done["start_clock_s"])).is_equal_approx(0.0, 0.001)
	assert_float(float(done["end_clock_s"])).is_equal_approx(0.0, 0.001)
	assert_float(float(done["elapsed_s"])).is_equal_approx(0.0, 0.001)
	assert_float(float(done["net_yards"])).is_equal_approx(0.0, 0.001)
	assert_int(int(done["result"])).is_equal(DriveLog.Result.IN_PROGRESS)
	var play: Dictionary = (done["plays"] as Array)[0]
	assert_int(int(play["down"])).is_equal(0)
	assert_float(float(play["to_go_yd"])).is_equal_approx(0.0, 0.001)
	assert_float(float(play["yards"])).is_equal_approx(0.0, 0.001)
	assert_float(float(play["elapsed_s"])).is_equal_approx(0.0, 0.001)
	var active := restored.active_drive()
	assert_float(float(active["start_yd"])).is_equal_approx(0.0, 0.001)
	assert_float(float(active["start_clock_s"])).is_equal_approx(0.0, 0.001)
	assert_float(float(active["end_clock_s"])).is_equal_approx(0.0, 0.001)
	assert_float(float(active["elapsed_s"])).is_equal_approx(0.0, 0.001)
	assert_float(float(active["net_yards"])).is_equal_approx(0.0, 0.001)
	# The same rule holds for hand-built INF/NAN values, not just parsed JSON.
	var with_nan := DriveLog.from_dict({"active": {"net_yards": NAN, "elapsed_s": INF}})
	assert_float(float(with_nan.active_drive()["net_yards"])).is_equal_approx(0.0, 0.001)
	assert_float(float(with_nan.active_drive()["elapsed_s"])).is_equal_approx(0.0, 0.001)


func test_auto_close_across_quarter_break_uses_supplied_end_clock() -> void:
	_log.start_drive(0, 10.0, 1, 20.0)
	_log.record_play(1, 15.0, "Slant Flat", 6.0, 15.0)
	_log.start_drive(1, 30.0, 2, 180.0, 12.0)
	assert_float(float(_log.drives_snapshot()[0]["end_clock_s"])).is_equal_approx(12.0, 0.001)
	assert_int(int(_log.drives_snapshot()[0]["result"])).is_equal(DriveLog.Result.INTERRUPTED)


func test_from_dict_normalizes_a_partial_active_record() -> void:
	var restored := DriveLog.from_dict({"active": {"drive_number": 7, "team": 1}})
	assert_bool(restored.active_drive().is_empty()).is_false()
	restored.record_play(1, 15.0, "HB Dive", 4.0, 3.0)
	assert_int(restored.total_plays()).is_equal(1)
	assert_float(float(restored.active_drive()["net_yards"])).is_equal_approx(4.0, 0.001)
	assert_float(float(restored.active_drive()["end_clock_s"])).is_equal_approx(0.0, 0.001)
	restored.finish_drive(DriveLog.Result.FUMBLE)
	restored.start_drive(0, 10.0, 1, 120.0)
	assert_int(int(restored.active_drive()["drive_number"])).is_equal(8)
