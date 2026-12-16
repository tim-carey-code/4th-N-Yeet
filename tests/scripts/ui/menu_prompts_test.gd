# Tests for MenuPrompts (pad X / Y shortcuts and prompt text) and the
# TeamPlate text colour pick, used by the #795 front-end screens.
extends GdUnitTestSuite

const TUNING := preload("res://data/ui/front_end_tuning.tres")


func _pad(button: JoyButton, pressed := true) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = pressed
	return ev


func test_pad_x_and_y_match_only_their_own_shortcut() -> void:
	assert_bool(MenuPrompts.is_shortcut(_pad(JOY_BUTTON_X), &"x", TUNING)).is_true()
	assert_bool(MenuPrompts.is_shortcut(_pad(JOY_BUTTON_X), &"y", TUNING)).is_false()
	assert_bool(MenuPrompts.is_shortcut(_pad(JOY_BUTTON_Y), &"y", TUNING)).is_true()
	assert_bool(MenuPrompts.is_shortcut(_pad(JOY_BUTTON_Y, false), &"y", TUNING)).is_false()
	assert_bool(MenuPrompts.is_shortcut(_pad(JOY_BUTTON_A), &"x", TUNING)).is_false()


func test_keyboard_keys_from_the_tuning_work_as_shortcuts() -> void:
	var key := InputEventKey.new()
	key.keycode = TUNING.key_x
	key.pressed = true
	assert_bool(MenuPrompts.is_shortcut(key, &"x", TUNING)).is_true()
	assert_bool(MenuPrompts.is_shortcut(key, &"y", TUNING)).is_false()
	key.echo = true
	assert_bool(MenuPrompts.is_shortcut(key, &"x", TUNING)).is_false()


func test_key_labels_name_the_tuning_keys() -> void:
	assert_str(MenuPrompts.key_label(&"x", TUNING)).is_equal(OS.get_keycode_string(TUNING.key_x))
	assert_str(MenuPrompts.key_label(&"y", TUNING)).is_equal(OS.get_keycode_string(TUNING.key_y))
	assert_str(MenuPrompts.key_label(&"x", null)).is_empty()


func test_team_text_colour_is_the_brighter_kit_colour_and_never_too_dark() -> void:
	var kit := UniformColors.new()
	kit.primary = Color("2B2F33")
	kit.secondary = Color("E8590C")
	assert_bool(TeamPlate.team_text_color(kit).is_equal_approx(Color("E8590C"))).is_true()
	kit.primary = Color("101010")
	kit.secondary = Color("151515")
	assert_float(TeamPlate.team_text_color(kit).get_luminance()).is_greater(0.2)
