# Tests for scenes/match/hud/yeet_meter_gauge.gd (issue #164).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _gauge: YeetMeterGauge


func before_test() -> void:
	TranslationServer.set_locale("en")
	_bus = EventsScript.new()
	_gauge = YeetMeterGauge.new()
	_gauge.events = _bus
	add_child(_gauge)


func after_test() -> void:
	remove_child(_gauge)
	_gauge.free()
	_bus.free()


func test_starts_empty_for_both_teams() -> void:
	assert_str(_gauge.get_status(0)).is_equal("0%")
	assert_str(_gauge.get_status(1)).is_equal("0%")
	assert_float(_gauge.get_bar(0).value).is_equal(0.0)


func test_shows_each_teams_fill() -> void:
	_bus.yeet_meter_changed.emit(1, 0.42, false)
	assert_str(_gauge.get_status(1)).is_equal("42%")
	assert_float(_gauge.get_bar(1).value).is_equal_approx(42.0, 0.001)
	assert_float(_gauge.get_bar(0).value).is_equal(0.0)


func test_a_full_meter_says_which_button_to_press() -> void:
	_bus.yeet_meter_changed.emit(0, 1.0, false)
	assert_str(_gauge.get_status(0)).starts_with("PRESS ")
	assert_str(_gauge.get_status(0)).is_not_equal("PRESS ")


func test_an_active_cash_in_says_yeet() -> void:
	_bus.yeet_meter_changed.emit(0, 0.0, true)
	assert_str(_gauge.get_status(0)).is_equal("YEET!")
	assert_float(_gauge.get_bar(0).value).is_equal(100.0)


func test_colors_tell_charging_ready_and_active_apart() -> void:
	var fills: Array[Color] = []
	for state: Array in [[0.5, false], [1.0, false], [0.0, true]]:
		_bus.yeet_meter_changed.emit(0, state[0], state[1])
		fills.append((_gauge.get_bar(0).get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color)
	assert_bool(fills[0] != fills[1] and fills[1] != fills[2] and fills[0] != fills[2]).is_true()


func test_names_come_from_the_translation_table() -> void:
	_gauge.refresh()
	assert_str((_gauge.get_panel().get_node(^"Rows/Team0/Name") as Label).text).is_equal("HOME YEET")
	assert_str((_gauge.get_panel().get_node(^"Rows/Team1/Name") as Label).text).is_equal("AWAY YEET")


func test_ignores_unknown_teams() -> void:
	_bus.yeet_meter_changed.emit(5, 1.0, true)
	assert_str(_gauge.get_status(0)).is_equal("0%")


func test_fits_the_steam_deck_screen_without_covering_the_scoreboard() -> void:
	_gauge.size = Vector2(1280.0, 800.0)
	_gauge.apply_sizes(800.0)
	var panel := _gauge.get_panel()
	panel.reset_size()
	await await_idle_frame()
	var rect := Rect2(panel.global_position, panel.size)
	var screen := Vector2(1280.0, 800.0)
	assert_bool(Rect2(Vector2.ZERO, screen).encloses(rect)).override_failure_message("gauge off screen: %s" % rect).is_true()
	# Bottom left: well below the scoreboard at the top and clear of the right-hand picker.
	assert_float(rect.position.y).is_greater(screen.y * 0.5)
	assert_float(rect.end.x).is_less(screen.x * 0.5)


func test_the_smallest_text_is_at_least_9_px_at_deck_height() -> void:
	_gauge.apply_sizes(800.0)
	for path: String in ["Rows/Team0/Name", "Rows/Team0/Status"]:
		var label := _gauge.get_panel().get_node(path) as Label
		assert_int(label.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_the_yeet_translation_keys_exist() -> void:
	for key: String in ["HUD_YEET_FMT", "HUD_YEET_READY_FMT", "HUD_YEET_ACTIVE",
			"HUD_YEET_OVERCHARGE_FMT", "HUD_YEET_SUPER_READY_FMT", "HUD_YEET_SUPER_ACTIVE"]:
		assert_str(tr(key)).is_not_equal(key)


func test_tier2_overcharge_and_super_yeet_display() -> void:
	_bus.yeet_meter_changed.emit(0, 1.42, false)
	assert_str(_gauge.get_status(0)).starts_with("142% (")
	assert_str(_gauge.get_status(0)).contains("T1")
	assert_float(_gauge.get_bar(0).value).is_equal_approx(42.0, 0.001)

	_bus.yeet_meter_changed.emit(0, 2.0, false)
	assert_str(_gauge.get_status(0)).starts_with("SUPER ")
	assert_float(_gauge.get_bar(0).value).is_equal(100.0)

	_bus.yeet_meter_changed.emit(0, 0.0, true)
	assert_str(_gauge.get_status(0)).is_equal("SUPER YEET!")
	assert_float(_gauge.get_bar(0).value).is_equal(100.0)

	_bus.yeet_meter_ended.emit(0)
	assert_str(_gauge.get_status(0)).is_equal("0%")


func test_tier2_gauge_reads_custom_multiplier_from_tuning() -> void:
	var custom := _gauge.yeet_tuning.duplicate() as YeetMeterTuning
	custom.tier2_max_multiplier = 1.5
	_gauge.yeet_tuning = custom
	_bus.yeet_meter_changed.emit(0, 1.25, false)
	assert_float(_gauge.get_bar(0).value).is_equal_approx(50.0, 0.001)
	assert_str(_gauge.get_status(0)).starts_with("125% (")
	_bus.yeet_meter_changed.emit(0, 1.5, false)
	assert_str(_gauge.get_status(0)).starts_with("SUPER ")
	assert_float(_gauge.get_bar(0).value).is_equal(100.0)
	_bus.yeet_meter_changed.emit(0, 0.0, true)
	assert_str(_gauge.get_status(0)).is_equal("SUPER YEET!")


func test_tier2_colors_are_distinct() -> void:
	var colors: Array[Color] = []
	_bus.yeet_meter_changed.emit(0, 1.0, false)
	colors.append((_gauge.get_bar(0).get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color)
	_bus.yeet_meter_changed.emit(0, 1.5, false)
	colors.append((_gauge.get_bar(0).get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color)
	_bus.yeet_meter_changed.emit(0, 2.0, false)
	colors.append((_gauge.get_bar(0).get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color)
	_bus.yeet_meter_changed.emit(0, 0.0, true)
	colors.append((_gauge.get_bar(0).get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color)
	for i in colors.size():
		for j in range(i + 1, colors.size()):
			assert_bool(colors[i] != colors[j]).is_true()


# --- style ticker hold-back (issue #515) ---

func test_held_back_points_stay_off_the_bar_until_released() -> void:
	_bus.yeet_meter_changed.emit(0, 0.5, false)
	_gauge.hold_back(0, 20.0)
	assert_str(_gauge.get_status(0)).is_equal("30%")
	assert_float(_gauge.get_bar(0).value).is_equal_approx(30.0, 0.001)
	_gauge.release(0, 20.0)
	assert_str(_gauge.get_status(0)).is_equal("50%")
	assert_float(_gauge.pending_fraction(0)).is_equal(0.0)


func test_a_ready_meter_always_shows_true() -> void:
	_bus.yeet_meter_changed.emit(0, 1.0, false)
	_gauge.hold_back(0, 30.0)
	assert_str(_gauge.get_status(0)).starts_with("PRESS ")


func test_holding_back_more_than_the_fill_shows_empty_not_negative() -> void:
	_bus.yeet_meter_changed.emit(1, 0.1, false)
	_gauge.hold_back(1, 50.0)
	assert_float(_gauge.get_bar(1).value).is_equal(0.0)
	assert_str(_gauge.get_status(1)).is_equal("0%")


func test_release_never_goes_below_nothing_pending() -> void:
	_gauge.release(0, 99.0)
	assert_float(_gauge.pending_fraction(0)).is_equal(0.0)


func test_holding_back_one_team_leaves_the_other() -> void:
	_bus.yeet_meter_changed.emit(0, 0.4, false)
	_bus.yeet_meter_changed.emit(1, 0.4, false)
	_gauge.hold_back(0, 40.0)
	assert_str(_gauge.get_status(0)).is_equal("0%")
	assert_str(_gauge.get_status(1)).is_equal("40%")


# Live play (#790): the panel swaps for one thin bar; bars pulse and flash.

func _phase(p: int) -> void:
	_bus.match_phase_changed.emit(p, MatchStateMachine.Phase.NONE, false)


func test_live_play_swaps_the_panel_for_a_thin_bar_and_back() -> void:
	_phase(MatchStateMachine.Phase.PRE_SNAP)
	assert_bool(_gauge.is_compact()).is_false()
	assert_bool(_gauge.get_panel().visible).is_true()
	assert_bool(_gauge.get_thin_bar().visible).is_false()
	_phase(MatchStateMachine.Phase.LIVE)
	assert_bool(_gauge.is_compact()).is_true()
	assert_bool(_gauge.get_panel().visible).is_false()
	assert_bool(_gauge.get_thin_bar().visible).is_true()
	_phase(MatchStateMachine.Phase.PLAY_CALL)
	assert_bool(_gauge.get_panel().visible).is_true()
	assert_bool(_gauge.get_thin_bar().visible).is_false()


func test_the_thin_bar_is_thin_and_sits_top_left() -> void:
	_gauge.size = Vector2(1280.0, 800.0)
	_gauge.apply_sizes(800.0)
	_phase(MatchStateMachine.Phase.LIVE)
	_gauge.step(0.0)
	var bar := _gauge.get_thin_bar()
	assert_float(bar.size.y).is_less_equal(12.0)
	assert_float(bar.position.y).is_less(800.0 * 0.2)
	assert_float(bar.position.x).is_less(1280.0 * 0.3)


func test_a_gain_pulses_the_bar_then_it_settles() -> void:
	_bus.yeet_meter_changed.emit(0, 0.4, false)
	assert_bool(_gauge.is_pulsing(0)).is_true()
	assert_float(_gauge.bar_glow(0)).is_greater(1.0)
	assert_bool(_gauge.is_pulsing(1)).is_false()
	_gauge.step(_gauge.live_tuning.fill_pulse_s + 0.01)
	assert_bool(_gauge.is_pulsing(0)).is_false()
	assert_float(_gauge.bar_glow(0)).is_equal_approx(1.0, 0.001)
	# A drop does not pulse.
	_bus.yeet_meter_changed.emit(0, 0.1, false)
	assert_bool(_gauge.is_pulsing(0)).is_false()


func test_a_full_meter_flashes_until_it_is_cashed_in() -> void:
	_bus.yeet_meter_changed.emit(0, 1.0, false)
	_gauge.step(_gauge.live_tuning.fill_pulse_s + 0.01)
	assert_bool(_gauge.is_ready(0)).is_true()
	var glows: Array[float] = []
	for i in 12:
		_gauge.step(0.05)
		glows.append(_gauge.bar_glow(0))
	assert_float(glows.max()).is_greater(1.5)
	assert_float(glows.min()).is_less(1.3)
	_bus.yeet_meter_changed.emit(0, 0.0, true)
	assert_bool(_gauge.is_ready(0)).is_false()


func test_the_thin_bar_tag_shows_the_button_when_full_and_yeet_when_active() -> void:
	_gauge.live_team = 1
	_phase(MatchStateMachine.Phase.LIVE)
	var tag := _gauge.get_thin_bar().get_node(^"Tag") as Label
	assert_bool(tag.visible).is_false()
	_bus.yeet_meter_changed.emit(1, 1.0, false)
	assert_bool(tag.visible).is_true()
	assert_str(tag.text).is_not_empty()
	_bus.yeet_meter_changed.emit(1, 1.0, true)
	assert_str(tag.text).is_equal(tr(&"HUD_YEET_ACTIVE"))


func test_ticker_rows_fly_to_the_thin_bar_during_live_play() -> void:
	_gauge.live_team = 0
	_phase(MatchStateMachine.Phase.LIVE)
	_gauge.step(0.0)
	assert_object(_gauge.fly_target_rect(0)).is_equal(_gauge.get_thin_bar().get_global_rect())
	assert_object(_gauge.fly_target_rect(1)).is_equal(_gauge.get_bar(1).get_global_rect())


func test_live_tuning_validates() -> void:
	var t := load("res://data/ui/live_hud_tuning.tres") as LiveHudTuning
	assert_array(Array(t.validate())).is_empty()
	assert_bool(t.is_compact(MatchStateMachine.Phase.LIVE)).is_true()
	assert_bool(t.is_compact(MatchStateMachine.Phase.PLAY_CALL)).is_false()
	var bad := t.duplicate() as LiveHudTuning
	bad.bug_scale = 1.5
	bad.fill_pulse_gain = 0.5
	assert_int(bad.validate().size()).is_equal(2)
