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
	assert_int(_log.drives.size()).is_equal(1)
	assert_int(_log.total_plays()).is_equal(2)
	assert_float(float(done["net_yards"])).is_equal_approx(40.0, 0.001)
	assert_bool(DriveLog.summarize_drive(done) == "2 plays, 40 yd, TD").is_true()


func test_starting_new_drive_auto_closes_previous_and_filters_by_team() -> void:
	_log.start_drive(0, 10.0, 1, 180.0)
	_log.record_play(1, 15.0, "Slant Flat", 6.0, 5.0)
	_log.start_drive(1, 10.0, 2, 180.0)
	_log.record_play(1, 15.0, "HB Dive", -2.0, 4.0)
	_log.finish_drive(DriveLog.Result.TURNOVER_ON_DOWNS)
	assert_int(_log.drives.size()).is_equal(2)
	assert_int(_log.drives_for_team(0).size()).is_equal(1)
	assert_int(_log.drives_for_team(1).size()).is_equal(1)
	assert_int(int(_log.drives[0]["result"])).is_equal(DriveLog.Result.INTERRUPTED)


func test_json_round_trip_preserves_drives_and_plays() -> void:
	_log.start_drive(0, 10.0, 1, 120.0)
	_log.record_play(1, 15.0, "Post Wheel", 40.0, 9.0, [&"touchdown"])
	_log.finish_drive(DriveLog.Result.TOUCHDOWN, 111.0)
	_log.start_drive(1, 10.0, 1, 111.0)
	_log.record_play(1, 15.0, "Quick Slants", 5.0, 6.0)
	var raw := JSON.stringify(_log.to_dict())
	var restored := DriveLog.from_dict(JSON.parse_string(raw))
	assert_int(restored.drives.size()).is_equal(1)
	assert_int(restored.total_plays()).is_equal(2)
	assert_bool(DriveLog.summarize_drive(restored.drives[0]) == "1 play, 40 yd, TD").is_true()
	assert_bool(restored.active_drive().is_empty()).is_false()
