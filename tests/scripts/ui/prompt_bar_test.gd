# Tests for scripts/ui/prompt_bar.gd (#796): the Molten Steel button prompt bar.
extends GdUnitTestSuite

var _bar: PromptBar


func before_test() -> void:
	TranslationServer.set_locale("en")
	_bar = PromptBar.new()
	add_child(_bar)


func after_test() -> void:
	if is_instance_valid(_bar):
		remove_child(_bar)
		_bar.free()


func test_uses_the_theme_prompt_bar_plate() -> void:
	assert_str(String(_bar.theme_type_variation)).is_equal(String(MoltenSteel.PROMPT_BAR))


func test_shows_one_chip_per_prompt_with_translated_words() -> void:
	_bar.set_prompts([PromptBar.button(&"a", &"HUD_PROMPT_SELECT"),
		PromptBar.button(&"b", &"HUD_PROMPT_RESUME")])
	assert_array(Array(_bar.get_texts())).contains_exactly(["SELECT", "RESUME"])
	assert_int(_bar.get_buttons().size()).is_equal(2)
	for label: String in _bar.get_buttons():
		assert_str(label).is_not_empty()


func test_an_action_prompt_shows_its_bound_button() -> void:
	_bar.set_prompts([PromptBar.action(&"flip_play", &"HUD_PROMPT_SELECT")])
	var service := get_tree().root.get_node_or_null(^"InputService")
	var expected: String = service.get_prompt_label(&"flip_play") if service != null else ""
	if expected == "":
		expected = "FLIP_PLAY"
	assert_array(Array(_bar.get_buttons())).contains_exactly([expected])


func test_docked_bar_sits_across_the_bottom() -> void:
	_bar.apply_size(800.0 / 720.0)
	assert_float(_bar.anchor_left).is_equal(0.0)
	assert_float(_bar.anchor_right).is_equal(1.0)
	assert_float(_bar.anchor_top).is_equal(1.0)
	assert_float(_bar.anchor_bottom).is_equal(1.0)


func test_set_prompts_replaces_the_old_ones() -> void:
	_bar.set_prompts([PromptBar.button(&"a", &"HUD_PROMPT_SELECT")])
	_bar.set_prompts([PromptBar.button(&"a", &"HUD_PROMPT_RESUME")])
	assert_array(Array(_bar.get_texts())).contains_exactly(["RESUME"])


func test_fixed_label_and_bare_bar_for_menu_shortcuts() -> void:
	# #795: left/right shows the same text on every device, and a bar with no
	# plate of its own can sit inside another bar or a button.
	_bar.set_prompts([PromptBar.button(&"dpad", &"HUD_PROMPT_SELECT", "", "‹ ›"),
		PromptBar.button(&"y", &"HUD_PROMPT_RESUME", "Tab")])
	assert_array(Array(_bar.get_buttons())).contains("‹ ›")
	assert_int(_bar.get_buttons().size()).is_equal(2)
	var bare := PromptBar.new()
	bare.plate = false
	bare.docked = false
	add_child(auto_free(bare))
	assert_bool(bare.get_theme_stylebox(&"panel") is StyleBoxEmpty).is_true()
