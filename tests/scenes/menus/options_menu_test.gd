# Tests for scenes/menus/options_menu.gd and option_row.gd (issue #140).
# Each test uses its own GameSettings and Events bus, so the real autoloads and
# the player's saved settings are untouched.
extends GdUnitTestSuite

const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const SETTINGS_FILE := "user://test_options_menu_settings.cfg"

var _settings: Node
var _bus: Node
var _menu: OptionsMenu


func before_test() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(SETTINGS_FILE)
	_bus = EventsScript.new()
	_settings = GameSettingsScript.new()
	_settings.events = _bus
	_settings.settings_path = SETTINGS_FILE
	_settings.save_delay = 0.0
	_settings.load_settings()
	_menu = (load("res://scenes/menus/options_menu.tscn") as PackedScene).instantiate()
	_menu.settings = _settings
	add_child(_menu)


func after_test() -> void:
	remove_child(_menu)
	_menu.free()
	_settings.free()
	_bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


func _value(key: StringName) -> Variant:
	return _settings.get_value(&"gameplay", key)


func test_hidden_until_opened_then_first_row_has_focus() -> void:
	assert_bool(_menu.is_open()).is_false()
	_menu.open()
	assert_bool(_menu.is_open()).is_true()
	assert_bool(_menu.get_row(&"quarter_minutes").has_focus()).is_true()


func test_rows_show_the_current_values_in_english() -> void:
	_menu.open()
	assert_str(_menu.get_row(&"quarter_minutes").text).contains("Quarter length").contains("3 min")
	assert_str(_menu.get_row(&"game_length").text).contains("Timed")
	assert_str(_menu.get_row(&"mercy_rule").text).contains("Off")


func test_quarter_length_steps_two_to_five_and_stops_at_the_ends() -> void:
	_menu.open()
	_menu.step(&"quarter_minutes", 1, false)
	_menu.step(&"quarter_minutes", 1, false)
	_menu.step(&"quarter_minutes", 1, false)
	assert_int(_value(&"quarter_minutes")).is_equal(5)
	for i in 6:
		_menu.step(&"quarter_minutes", -1, false)
	assert_int(_value(&"quarter_minutes")).is_equal(2)


func test_accept_wraps_round_the_ends() -> void:
	_menu.open()
	_menu.get_row(&"quarter_minutes").stepped.emit(-1, true)  # 3 -> 2
	_menu.get_row(&"quarter_minutes").stepped.emit(-1, true)  # 2 -> 5
	assert_int(_value(&"quarter_minutes")).is_equal(5)


func test_first_to_row_only_shows_in_first_to_mode() -> void:
	_menu.open()
	assert_bool(_menu.get_row(&"first_to_points").visible).is_false()
	_menu.step(&"game_length", 1, false)
	assert_str(String(_value(&"game_length"))).is_equal("first_to")
	assert_bool(_menu.get_row(&"first_to_points").visible).is_true()
	assert_str(_menu.get_row(&"game_length").text).contains("First to X")
	_menu.step(&"first_to_points", 1, false)
	assert_int(_value(&"first_to_points")).is_equal(28)
	_menu.step(&"first_to_points", 1, false)
	_menu.step(&"first_to_points", 1, false)
	assert_int(_value(&"first_to_points")).is_equal(35)
	assert_str(_menu.get_row(&"first_to_points").text).contains("35")


func test_mercy_rule_toggles() -> void:
	_menu.open()
	_menu.step(&"mercy_rule", 1, true)
	assert_bool(_value(&"mercy_rule")).is_true()
	assert_str(_menu.get_row(&"mercy_rule").text).contains("On")
	_menu.step(&"mercy_rule", 1, true)
	assert_bool(_value(&"mercy_rule")).is_false()


func test_changes_are_saved() -> void:
	_menu.open()
	_menu.step(&"quarter_minutes", 1, false)
	_settings.flush()
	assert_bool(_settings.has_unsaved_changes()).is_false()
	assert_bool(FileAccess.file_exists(SETTINGS_FILE)).is_true()


func test_rules_pick_up_the_options() -> void:
	_menu.open()
	_menu.step(&"game_length", 1, false)
	_menu.step(&"first_to_points", 1, false)
	_menu.step(&"mercy_rule", 1, true)
	var rules := MatchRules.new()
	rules.apply_settings(_settings)
	assert_int(rules.game_length).is_equal(RulesConfig.GameLength.FIRST_TO)
	assert_int(rules.first_to_points).is_equal(28)
	assert_bool(rules.mercy_enabled).is_true()
	rules.free()


func test_back_and_cancel_close_and_focus_walks_the_visible_rows() -> void:
	_menu.open()
	var list := _menu.get_focusables()
	# Timed: quarter length, game length, mercy rule, auto-switch, screen shake, Back.
	assert_int(list.size()).is_equal(6)
	var first := list[0]
	var last := list[5]
	assert_object(last).is_same(_menu.get_back_button())
	assert_object(last.get_node(last.get_focus_neighbor(SIDE_BOTTOM))).is_same(first)
	assert_object(first.get_node(first.get_focus_neighbor(SIDE_TOP))).is_same(last)
	var closes := [0]
	_menu.closed.connect(func() -> void: closes[0] += 1)
	_menu.get_back_button().pressed.emit()
	assert_bool(_menu.is_open()).is_false()
	assert_int(closes[0]).is_equal(1)


func test_fits_1280x800_and_text_is_at_least_9_px() -> void:
	_menu.open()
	_menu.step(&"game_length", 1, false)  # the tallest layout: every row showing
	_menu.apply_sizes(800.0)
	var size := _menu.get_panel().get_combined_minimum_size()
	assert_float(size.x).is_less(1280.0)
	assert_float(size.y).is_less(800.0)
	for c: Control in _menu.get_focusables():
		assert_int(c.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_auto_switch_row_toggles_the_setting() -> void:
	_menu.open()
	assert_bool(_value(&"auto_switch")).is_true()
	assert_str(_menu.get_row(&"auto_switch").text).contains("Auto-switch").contains("On")
	_menu.step(&"auto_switch", 1, true)
	assert_bool(_value(&"auto_switch")).is_false()
	assert_str(_menu.get_row(&"auto_switch").text).contains("Off")


func test_screen_shake_row_toggles_the_setting() -> void:
	assert_bool(_value(&"screen_shake")).is_true()
	assert_str(_menu.get_row(&"screen_shake").text).contains("Screen shake").contains("On")
	_menu.step(&"screen_shake", 1, true)
	assert_bool(_value(&"screen_shake")).is_false()
	assert_str(_menu.get_row(&"screen_shake").text).contains("Off")
