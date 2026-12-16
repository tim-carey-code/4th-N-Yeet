# Tests for scenes/menus/options_menu.gd, option_row.gd and keybind_row.gd
# (issues #140 and #236). Each test uses its own GameSettings, InputService and
# Events bus, and a test-only defaults file with t_* action names, so the real
# autoloads, the player's saved settings and the real InputMap actions are
# untouched.
extends GdUnitTestSuite

const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const InputServiceScript := preload("res://scripts/autoload/input_service.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const SETTINGS_FILE := "user://test_options_menu_settings.cfg"
const INPUT_DEFAULTS_FILE := "user://test_options_menu_input_defaults.tres"

var _settings: Node
var _input: Node
var _bus: Node
var _menu: OptionsMenu


func before_test() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(SETTINGS_FILE)
	DirAccess.remove_absolute(INPUT_DEFAULTS_FILE)
	# The real action list from data/input/default_bindings.tres, renamed t_*,
	# so the tests see the real scale (30 actions) without touching the real
	# InputMap actions or the player's saved settings.
	var real := (load("res://data/input/default_bindings.tres") as InputDefaults).actions
	var renamed: Dictionary[StringName, Dictionary] = {}
	for action: StringName in real:
		renamed[StringName("t_" + String(action))] = (real[action] as Dictionary).duplicate()
	var actions := InputDefaults.new()
	actions.actions = renamed
	ResourceSaver.save(actions, INPUT_DEFAULTS_FILE)
	_bus = EventsScript.new()
	_settings = GameSettingsScript.new()
	_settings.events = _bus
	_settings.settings_path = SETTINGS_FILE
	_settings.save_delay = 0.0
	_settings.load_settings()
	_input = InputServiceScript.new()
	_input.events = _bus
	_input.settings = _settings
	_input.defaults_path = INPUT_DEFAULTS_FILE
	_input.initialize()
	_menu = (load("res://scenes/menus/options_menu.tscn") as PackedScene).instantiate()
	_menu.settings = _settings
	_menu.input_service = _input
	add_child(_menu)


func after_test() -> void:
	remove_child(_menu)
	_menu.free()
	_input.unregister_actions()
	_input.free()
	_settings.free()
	_bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)
	DirAccess.remove_absolute(INPUT_DEFAULTS_FILE)


func _value(key: StringName) -> Variant:
	return _settings.get_value(&"gameplay", key)


func _open_controls_tab() -> void:
	_menu.open()
	_menu.get_tab_button(&"controls").pressed.emit()


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _binding(action: StringName, kind: StringName) -> String:
	return String(_input.get_bindings(action, kind)[0])


func _note_text() -> String:
	return _menu.get_panel().get_node("Layout/Note").text


func _real_action_count() -> int:
	return (load("res://data/input/default_bindings.tres") as InputDefaults).actions.size()


func test_hidden_until_opened_then_first_focusable_has_focus() -> void:
	assert_bool(_menu.is_open()).is_false()
	_menu.open()
	assert_bool(_menu.is_open()).is_true()
	assert_bool(_menu.get_tab_button(&"gameplay").has_focus()).is_true()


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
	# Four tabs, six gameplay rows in Timed mode, and Back.
	assert_int(list.size()).is_equal(11)
	var first := list[0]
	var last := list.back() as Control
	assert_object(last).is_same(_menu.get_back_button())
	assert_object(last.get_node(last.get_focus_neighbor(SIDE_BOTTOM))).is_same(first)
	assert_object(first.get_node(first.get_focus_neighbor(SIDE_TOP))).is_same(last)
	var closes := [0]
	_menu.closed.connect(func() -> void: closes[0] += 1)
	_menu.get_back_button().pressed.emit()
	assert_bool(_menu.is_open()).is_false()
	assert_int(closes[0]).is_equal(1)


func test_controls_tab_hides_gameplay_rows_and_lists_every_action() -> void:
	_menu.open()
	var row := _menu.get_row(&"auto_switch")
	assert_bool(row.is_visible_in_tree()).is_true()
	_menu.get_tab_button(&"controls").pressed.emit()
	assert_bool(row.is_visible_in_tree()).is_false()
	assert_bool(_menu.get_focusables().has(row)).is_false()
	assert_bool(_menu.get_tab_button(&"controls").text.contains("CONTROLS")).is_true()
	assert_bool(_menu.get_row(&"quarter_minutes").is_visible_in_tree()).is_false()
	assert_int(_menu.get_actions_list().size()).is_equal(_real_action_count())
	for action: StringName in _menu.get_actions_list():
		assert_object(_menu.get_keybind_row(action)).is_not_null()
	# No translation for the renamed test actions, so the name is the action in
	# words; the bindings show as "key | pad" (xbox prompts: LS for the left stick).
	assert_str(_menu.get_keybind_row(&"t_move_left").text).contains("T Move Left").contains("A").contains("LS Left")
	assert_str(_menu.get_keybind_row(&"t_turbo").text).contains("T Turbo").contains("RT")


func test_every_action_in_the_default_bindings_has_a_translation() -> void:
	var real := (load("res://data/input/default_bindings.tres") as InputDefaults).actions
	for action: StringName in real:
		var key := StringName("HUD_CTRL_%s" % String(action).to_upper())
		assert_str(String(TranslationServer.translate(key))).is_not_equal(String(key))


func test_clicking_a_binding_enters_listening_and_shows_the_prompt() -> void:
	_open_controls_tab()
	var row := _menu.get_keybind_row(&"t_move_left")
	row.pressed.emit()
	assert_bool(_menu.is_listening()).is_true()
	assert_str(String(_menu.get_listening_action())).is_equal("t_move_left")
	assert_str(row.text).contains("Press a key")
	# Only one row waits at a time: another row's click is ignored.
	_menu.get_keybind_row(&"t_turbo").pressed.emit()
	assert_bool(_menu.is_listening()).is_true()
	assert_str(String(_menu.get_listening_action())).is_equal("t_move_left")


func test_pressing_a_key_rebinds_updates_the_input_map_and_persists() -> void:
	_open_controls_tab()
	var row := _menu.get_keybind_row(&"t_move_left")
	row.pressed.emit()
	_menu.handle_listen_event(_key(KEY_P))
	assert_bool(_menu.is_listening()).is_false()
	assert_str(_binding(&"t_move_left", &"keyboard")).is_equal("key:P")
	assert_bool(_key(KEY_P).is_action_pressed(&"t_move_left")).is_true()
	assert_str(row.text).contains("P  |  ")
	assert_str(String(_settings.get_value(&"controls", &"bindings"))).contains("t_move_left")
	_settings.flush()
	var saved := FileAccess.open(SETTINGS_FILE, FileAccess.READ)
	var text := saved.get_as_text()
	saved.close()
	assert_str(text).contains("t_move_left")


func test_a_gamepad_button_binds_to_the_controller_kind() -> void:
	_open_controls_tab()
	_menu.get_keybind_row(&"t_pass_1").pressed.emit()
	var press := InputEventJoypadButton.new()
	press.button_index = JOY_BUTTON_Y
	press.pressed = true
	_menu.handle_listen_event(press)
	assert_str(_binding(&"t_pass_1", &"controller")).is_equal("joy_button:y")
	assert_str(_menu.get_keybind_row(&"t_pass_1").text).contains("1  |  Y")


func test_escape_cancels_without_changing_the_binding() -> void:
	_open_controls_tab()
	var row := _menu.get_keybind_row(&"t_move_left")
	row.pressed.emit()
	_menu.handle_listen_event(_key(KEY_ESCAPE))
	assert_bool(_menu.is_listening()).is_false()
	assert_str(_binding(&"t_move_left", &"keyboard")).is_equal("key:A")
	assert_bool(_key(KEY_A).is_action_pressed(&"t_move_left")).is_true()
	assert_str(row.text).contains("A").contains("LS Left")
	assert_str(String(_settings.get_value(&"controls", &"bindings"))).is_empty()


func test_rebinding_to_a_used_key_warns_but_binds() -> void:
	_open_controls_tab()
	_menu.get_keybind_row(&"t_turbo").pressed.emit()
	_menu.handle_listen_event(_key(KEY_SPACE))  # t_snap and t_jump use Space
	assert_str(_binding(&"t_turbo", &"keyboard")).is_equal("key:Space")
	assert_str(_note_text()).contains("Also used by").contains("T Snap").contains("T Jump")


func test_reset_to_defaults_restores_every_binding() -> void:
	_open_controls_tab()
	_menu.get_keybind_row(&"t_turbo").pressed.emit()
	_menu.handle_listen_event(_key(KEY_SPACE))
	_menu.get_reset_button().pressed.emit()
	assert_str(_binding(&"t_turbo", &"keyboard")).is_equal("key:Shift")
	assert_str(_binding(&"t_move_left", &"keyboard")).is_equal("key:A")
	assert_bool(_key(KEY_SHIFT).is_action_pressed(&"t_turbo")).is_true()
	assert_str(String(_settings.get_value(&"controls", &"bindings"))).is_empty()
	assert_str(_menu.get_keybind_row(&"t_turbo").text).contains("Shift")
	assert_bool(_key(KEY_SPACE).is_action_pressed(&"t_snap")).is_true()


func test_closing_while_listening_stops_listening() -> void:
	_open_controls_tab()
	_menu.get_keybind_row(&"t_move_left").pressed.emit()
	assert_bool(_menu.is_listening()).is_true()
	_menu.close()
	assert_bool(_menu.is_listening()).is_false()


func test_controls_tab_focus_walks_rows_reset_and_back() -> void:
	_open_controls_tab()
	var list := _menu.get_focusables()
	# Four tabs, one row per real action, Reset, Back.
	assert_int(list.size()).is_equal(4 + _real_action_count() + 2)
	assert_object(list[list.size() - 2]).is_same(_menu.get_reset_button())
	var last := list[list.size() - 1]
	assert_object(last).is_same(_menu.get_back_button())
	assert_object(last.get_node(last.get_focus_neighbor(SIDE_BOTTOM))).is_same(list[0])
	# Down from the last row reaches Reset, not Back.
	var row := list[list.size() - 3]
	assert_object(row.get_node(row.get_focus_neighbor(SIDE_BOTTOM))).is_same(_menu.get_reset_button())


func test_the_binding_columns_scroll_when_taller_than_the_screen() -> void:
	_open_controls_tab()
	var scroll: ScrollContainer = _menu.get_panel().get_node("Layout/ControlsArea/BindScroll")
	var columns := scroll.get_child(0) as Control
	var content: float = columns.get_combined_minimum_size().y
	# 30 actions in two columns are taller than both 400 px and 1280x720 screens,
	# so BindScroll constrains the height and scrolls to keep the panel inside the screen.
	for height: float in [400.0, 720.0]:
		_menu.apply_sizes(height, 1280.0)
		content = columns.get_combined_minimum_size().y
		assert_float(scroll.custom_minimum_size.y).is_less(content)
		var size := _menu.get_panel().get_combined_minimum_size()
		assert_float(size.y).is_less_equal(height)


func test_the_binding_columns_do_not_scroll_when_a_short_list_fits_720p() -> void:
	const SHORT_DEFAULTS_FILE := "user://test_options_menu_short_defaults.tres"
	DirAccess.remove_absolute(SHORT_DEFAULTS_FILE)
	var real := (load("res://data/input/default_bindings.tres") as InputDefaults).actions
	var short_actions: Dictionary[StringName, Dictionary] = {}
	for action: StringName in real:
		if short_actions.size() >= 6:
			break
		short_actions[StringName("ts_" + String(action))] = (real[action] as Dictionary).duplicate()
	var actions := InputDefaults.new()
	actions.actions = short_actions
	ResourceSaver.save(actions, SHORT_DEFAULTS_FILE)
	var short_input := InputServiceScript.new()
	short_input.events = _bus
	short_input.settings = _settings
	short_input.defaults_path = SHORT_DEFAULTS_FILE
	short_input.initialize()
	var short_menu := (load("res://scenes/menus/options_menu.tscn") as PackedScene).instantiate() as OptionsMenu
	short_menu.settings = _settings
	short_menu.input_service = short_input
	add_child(short_menu)
	short_menu.open()
	short_menu.get_tab_button(&"controls").pressed.emit()
	short_menu.apply_sizes(720.0, 1280.0)
	var scroll: ScrollContainer = short_menu.get_panel().get_node("Layout/ControlsArea/BindScroll")
	var columns := scroll.get_child(0) as Control
	assert_float(scroll.custom_minimum_size.y).is_equal_approx(columns.get_combined_minimum_size().y, 0.5)
	assert_float(short_menu.get_panel().get_combined_minimum_size().y).is_less_equal(720.0)
	remove_child(short_menu)
	short_menu.free()
	short_input.unregister_actions()
	short_input.free()
	DirAccess.remove_absolute(SHORT_DEFAULTS_FILE)


func test_apply_sizes_assumes_16_9_width_when_screen_width_is_omitted() -> void:
	_open_controls_tab()
	_menu.apply_sizes(720.0)
	var title := _menu.get_panel().get_node("Layout/Title") as Label
	assert_int(title.get_theme_font_size(&"font_size")).is_equal(_menu.tuning.headline_font_size)
	var default_size := _menu.get_panel().get_combined_minimum_size()
	_menu.apply_sizes(720.0, 1280.0)
	var explicit_size := _menu.get_panel().get_combined_minimum_size()
	assert_float(default_size.x).is_equal_approx(explicit_size.x, 0.5)
	assert_float(default_size.y).is_equal_approx(explicit_size.y, 0.5)


func test_the_panel_fits_the_screen_at_every_short_height() -> void:
	_open_controls_tab()
	for height: float in [360.0, 400.0, 480.0, 540.0]:
		_menu.apply_sizes(height)
		assert_float(_menu.get_panel().get_combined_minimum_size().y).is_less_equal(height)


func test_fits_1280x800_and_text_is_at_least_9_px() -> void:
	_menu.open()
	_menu.step(&"game_length", 1, false)  # the tallest layout: every row showing
	_menu.apply_sizes(800.0, 1280.0)
	var size := _menu.get_panel().get_combined_minimum_size()
	assert_float(size.x).is_less(1280.0)
	assert_float(size.y).is_less(800.0)
	for c: Control in _menu.get_focusables():
		assert_int(c.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_controls_tab_fits_1280x800_and_1280x720() -> void:
	_open_controls_tab()
	_menu.apply_sizes(800.0, 1280.0)
	var size := _menu.get_panel().get_combined_minimum_size()
	assert_float(size.x).is_less(1280.0)
	assert_float(size.y).is_less(800.0)
	for c: Control in _menu.get_focusables():
		assert_int(c.get_theme_font_size(&"font_size")).is_greater_equal(9)
	_menu.apply_sizes(720.0, 1280.0)
	size = _menu.get_panel().get_combined_minimum_size()
	assert_float(size.x).is_less(1280.0)
	assert_float(size.y).is_less(720.0)


func test_auto_switch_row_toggles_the_setting() -> void:
	_menu.open()
	assert_bool(_value(&"auto_switch")).is_true()
	assert_str(_menu.get_row(&"auto_switch").text).contains("Auto-switch").contains("On")
	_menu.step(&"auto_switch", 1, true)
	assert_bool(_value(&"auto_switch")).is_false()
	assert_str(_menu.get_row(&"auto_switch").text).contains("Off")


func test_hit_cam_row_toggles_the_setting() -> void:
	assert_bool(_value(&"hit_cam")).is_true()
	assert_str(_menu.get_row(&"hit_cam").text).contains("Hit cam").contains("On")
	_menu.step(&"hit_cam", 1, true)
	assert_bool(_value(&"hit_cam")).is_false()
	assert_str(_menu.get_row(&"hit_cam").text).contains("Off")


func test_screen_shake_row_toggles_the_setting() -> void:
	assert_bool(_value(&"screen_shake")).is_true()
	assert_str(_menu.get_row(&"screen_shake").text).contains("Screen shake").contains("On")
	_menu.step(&"screen_shake", 1, true)
	assert_bool(_value(&"screen_shake")).is_false()
	assert_str(_menu.get_row(&"screen_shake").text).contains("Off")


# --- Video and Audio tabs (issue #447) ---

func test_video_tab_shows_mode_resolution_and_vsync_and_walks_focus() -> void:
	_menu.open()
	_menu.switch_tab(&"video")
	assert_bool(_menu.get_row(&"window_mode").is_visible_in_tree()).is_true()
	assert_bool(_menu.get_row(&"resolution").is_visible_in_tree()).is_true()
	assert_bool(_menu.get_row(&"vsync").is_visible_in_tree()).is_true()
	assert_bool(_menu.get_row(&"auto_switch").is_visible_in_tree()).is_false()
	assert_str(_menu.get_row(&"resolution").text).contains("1280 x 800")
	assert_str(_menu.get_row(&"window_mode").text).contains("Windowed")
	assert_bool(_menu.get_focusables().has(_menu.get_advanced_video_button())).is_true()
	# Four tabs, three rows, Advanced Video button, Back.
	assert_int(_menu.get_focusables().size()).is_equal(9)


func test_window_mode_steps_and_saves_and_hides_resolution_when_fullscreen() -> void:
	_menu.open()
	_menu.step(&"window_mode", 1, false)
	assert_str(String(_settings.get_value(&"video", &"window_mode"))).is_equal("borderless")
	_menu.step(&"window_mode", 1, false)
	assert_str(String(_settings.get_value(&"video", &"window_mode"))).is_equal("fullscreen")
	_menu.switch_tab(&"video")
	assert_bool(_menu.get_row(&"resolution").visible).is_false()
	assert_bool(_menu.get_focusables().has(_menu.get_row(&"resolution"))).is_false()
	_menu.step(&"window_mode", 1, true)  # wraps back to windowed
	assert_bool(_menu.get_row(&"resolution").visible).is_true()


func test_resolution_list_skips_sizes_bigger_than_the_screen() -> void:
	_menu.screen_size = Vector2i(1366, 768)
	_menu.open()
	_menu.step(&"resolution", 1, false)  # 1280x800 -> next that fits
	assert_str(String(_settings.get_value(&"video", &"resolution"))).is_equal("1366x768")
	_menu.step(&"resolution", 1, false)  # nothing bigger fits
	assert_str(String(_settings.get_value(&"video", &"resolution"))).is_equal("1366x768")


func test_a_saved_resolution_bigger_than_the_screen_stays_in_the_list() -> void:
	_settings.set_value(&"video", &"resolution", &"3840x2160")
	_menu.screen_size = Vector2i(1920, 1080)
	_menu.open()
	_menu.step(&"resolution", -1, false)
	assert_str(String(_settings.get_value(&"video", &"resolution"))).is_equal("1920x1080")


func test_vsync_row_toggles() -> void:
	_menu.open()
	_menu.step(&"vsync", 1, true)
	assert_bool(_settings.get_value(&"video", &"vsync")).is_false()


func test_audio_tab_has_six_sliders_that_write_the_settings() -> void:
	_menu.open()
	_menu.switch_tab(&"audio")
	for key: StringName in [&"master_volume", &"music_volume", &"sfx_volume",
			&"announcer_volume", &"crowd_volume", &"ui_volume"]:
		var slider := _menu.find_child(String(key).capitalize().replace(" ", ""), true, false) as HSlider
		assert_object(slider).is_not_null()
		assert_bool(slider.is_visible_in_tree()).is_true()
		slider.value = 0.5
		assert_float(float(_settings.get_value(&"audio", key))).is_equal(0.5)
	# Four tabs, six sliders, Back.
	assert_int(_menu.get_focusables().size()).is_equal(11)
	assert_str((_menu.find_child("MasterVolume", true, false) as HSlider).get_parent().get_child(2).text).is_equal("50%")


func test_audio_sliders_show_the_saved_volume_when_reopened() -> void:
	_settings.set_value(&"audio", &"crowd_volume", 0.25)
	_menu.open()
	_menu.switch_tab(&"audio")
	assert_float((_menu.find_child("CrowdVolume", true, false) as HSlider).value).is_equal(0.25)


func test_video_and_audio_tabs_fit_1280x800_and_1280x720_with_9px_text() -> void:
	for tab: StringName in [&"video", &"audio"]:
		_menu.open()
		_menu.switch_tab(tab)
		for height: float in [800.0, 720.0]:
			_menu.apply_sizes(height, 1280.0)
			var size := _menu.get_panel().get_combined_minimum_size()
			assert_float(size.x).is_less(1280.0)
			assert_float(size.y).is_less(height)
		for c: Control in _menu.get_focusables():
			assert_int(c.get_theme_font_size(&"font_size")).is_greater_equal(9)
