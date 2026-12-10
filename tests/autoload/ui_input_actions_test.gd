# Tests for the built-in UI actions as configured in project.godot (issue #407).
# Godot 4.7 ships ui_accept with Enter / Kp Enter / Space and ui_cancel with
# Escape only: pad A never activated a focused menu item and pad B never went
# back. project.godot overrides both actions with the built-in keys plus the
# pad buttons (A on ui_accept, B on ui_cancel, device -1 = every pad), and
# these tests keep that list honest: the pad buttons work end to end and the
# keyboard keys are still there. The functional tests use a raw joypad button
# event on device 0, exactly what a real Xbox pad delivers.
extends GdUnitTestSuite

const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")


func _has_key(action: StringName, code: Key) -> bool:
	assert_bool(InputMap.has_action(action)).is_true()
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).keycode == code:
			return true
	return false


func _has_pad_button(action: StringName, button: JoyButton) -> bool:
	assert_bool(InputMap.has_action(action)).is_true()
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == button:
			return true
	return false


## A raw joypad button tap on device 0, exactly what a real Xbox pad delivers.
## A focused Button fires on the release of ui_accept, so push press + release.
func _pad_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.device = 0
	ev.pressed = pressed
	return ev


func _tap_pad(button: JoyButton) -> void:
	var press := InputEventJoypadButton.new()
	press.button_index = button
	press.device = 0
	press.pressed = true
	get_viewport().push_input(press)
	var release := InputEventJoypadButton.new()
	release.button_index = button
	release.device = 0
	get_viewport().push_input(release)


func test_ui_accept_keeps_enter_kp_enter_and_space() -> void:
	assert_bool(_has_key(&"ui_accept", KEY_ENTER)).is_true()
	assert_bool(_has_key(&"ui_accept", KEY_KP_ENTER)).is_true()
	assert_bool(_has_key(&"ui_accept", KEY_SPACE)).is_true()


func test_ui_accept_matches_the_pad_a_button_on_any_pad() -> void:
	assert_bool(_has_pad_button(&"ui_accept", JOY_BUTTON_A)).is_true()
	for device in [0, 3]:
		var pad := _pad_event(JOY_BUTTON_A, true)
		pad.device = device
		assert_bool(pad.is_action_pressed(&"ui_accept")).is_true()


func test_ui_cancel_keeps_escape_and_matches_the_pad_b_button() -> void:
	assert_bool(_has_key(&"ui_cancel", KEY_ESCAPE)).is_true()
	assert_bool(_has_pad_button(&"ui_cancel", JOY_BUTTON_B)).is_true()
	assert_bool(_pad_event(JOY_BUTTON_B, true).is_action_pressed(&"ui_cancel")).is_true()


func test_pad_x_and_stick_motion_do_not_accept_or_cancel() -> void:
	var pad_x := _pad_event(JOY_BUTTON_X, true)
	assert_bool(pad_x.is_action_pressed(&"ui_accept")).is_false()
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = 1.0
	assert_bool(stick.is_action_pressed(&"ui_cancel")).is_false()


func test_keyboard_accept_and_cancel_still_match_like_a_real_keyboard() -> void:
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	assert_bool(enter.is_action_pressed(&"ui_accept")).is_true()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	assert_bool(escape.is_action_pressed(&"ui_cancel")).is_true()


func test_pad_a_opens_the_focused_main_menu_entry() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	add_child(menu)
	await get_tree().process_frame
	assert_bool(menu.get_exhibition_button().has_focus()).is_true()
	assert_bool(menu.exhibition.visible).is_false()
	_tap_pad(JOY_BUTTON_A)
	await get_tree().process_frame
	assert_bool(menu.exhibition.visible).is_true()
	assert_bool(menu.get_exhibition_button().has_focus()).is_false()


func test_pad_b_closes_the_open_options_screen_from_the_main_menu() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	add_child(menu)
	await get_tree().process_frame
	menu.options.open()
	_tap_pad(JOY_BUTTON_B)
	await get_tree().process_frame
	assert_bool(menu.options.is_open()).is_false()
	assert_bool(menu.get_exhibition_button().has_focus()).is_true()
