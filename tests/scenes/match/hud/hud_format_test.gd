# Tests for scenes/match/hud/hud_format.gd: HUD text (issue #27).
extends GdUnitTestSuite


func before() -> void:
	TranslationServer.set_locale("en")


func test_game_clock() -> void:
	assert_str(HudFormat.clock_text(0.0)).is_equal("0:00")
	assert_str(HudFormat.clock_text(0.4)).is_equal("0:01")
	assert_str(HudFormat.clock_text(9.4)).is_equal("0:10")
	assert_str(HudFormat.clock_text(59.9)).is_equal("1:00")
	assert_str(HudFormat.clock_text(60.0)).is_equal("1:00")
	assert_str(HudFormat.clock_text(300.0)).is_equal("5:00")
	assert_str(HudFormat.clock_text(-3.0)).is_equal("0:00")


func test_play_clock() -> void:
	assert_str(HudFormat.play_clock_text(40.0)).is_equal("40")
	assert_str(HudFormat.play_clock_text(4.2)).is_equal("5")
	assert_str(HudFormat.play_clock_text(0.0)).is_equal("0")


func test_quarters_and_overtime() -> void:
	assert_str(HudFormat.quarter_text(1, 4)).is_equal("1st")
	assert_str(HudFormat.quarter_text(4, 4)).is_equal("4th")
	assert_str(HudFormat.quarter_text(5, 4)).is_equal("OT")


func test_down_and_distance() -> void:
	assert_str(HudFormat.down_distance_text(3, 13.0, 20.0, 80.0)).is_equal("3rd & 7")
	assert_str(HudFormat.down_distance_text(1, 25.0, 40.0, 80.0)).is_equal("1st & 15")
	assert_str(HudFormat.down_distance_text(4, 39.7, 40.0, 80.0)).is_equal("4th & Inches")
	assert_str(HudFormat.down_distance_text(2, 65.0, 80.0, 80.0)).is_equal("2nd & Goal")
	assert_str(HudFormat.down_distance_text(1, 95.0, 105.0, 100.0)).is_equal("1st & Goal")


func test_ball_spot_on_both_field_sizes() -> void:
	assert_str(HudFormat.spot_text(23.0, 80.0)).is_equal("OWN 23")
	assert_str(HudFormat.spot_text(68.0, 80.0)).is_equal("OPP 12")
	assert_str(HudFormat.spot_text(40.0, 80.0)).is_equal("MIDFIELD")
	assert_str(HudFormat.spot_text(50.0, 100.0)).is_equal("MIDFIELD")
	assert_str(HudFormat.spot_text(40.0, 100.0)).is_equal("OWN 40")
	assert_str(HudFormat.spot_text(97.0, 100.0)).is_equal("OPP 3")
	# Never "0": a ball on the goal line's edge still reads 1.
	assert_str(HudFormat.spot_text(79.6, 80.0)).is_equal("OPP 1")
	assert_str(HudFormat.spot_text(0.2, 80.0)).is_equal("OWN 1")


func test_every_hud_key_used_in_code_is_in_the_table() -> void:
	var keys := {}
	for line in FileAccess.get_file_as_string("res://translations/hud.csv").split("\n"):
		if line.begins_with("HUD_"):
			keys[line.get_slice(",", 0)] = true
	# Whole quoted keys only; numbered keys ("HUD_DOWN_%d") are checked below.
	var re := RegEx.create_from_string("\"(HUD_[A-Z0-9_]+)\"")
	for path: String in ["res://scenes/match/hud/hud_format.gd", "res://scenes/match/hud/scoreboard.gd"]:
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			var key := m.get_string(1)
			assert_bool(keys.has(key)).override_failure_message("%s is missing from translations/hud.csv" % key).is_true()
	for i in range(1, 5):
		assert_bool(keys.has("HUD_QUARTER_%d" % i) and keys.has("HUD_DOWN_%d" % i)).is_true()
	# Every key in the table translates in the running game.
	for key: String in keys:
		assert_str(tr(key)).is_not_equal(key)


func test_period_text_says_ot_first_to_or_the_quarter() -> void:
	assert_str(HudFormat.period_text(2, 4, false, 0)).is_equal("2nd")
	assert_str(HudFormat.period_text(5, 4, true, 0)).is_equal("OT")
	assert_str(HudFormat.period_text(1, 4, false, 28)).is_equal("FIRST TO 28")
	# Overtime wins over a First to X target.
	assert_str(HudFormat.period_text(1, 4, true, 28)).is_equal("OT")
