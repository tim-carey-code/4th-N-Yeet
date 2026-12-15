# gdUnit4 tests for FocusWrap and the menus that use it (issue #779).
extends GdUnitTestSuite

const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")


func _buttons(n: int) -> Array[Button]:
	var out: Array[Button] = []
	for i in n:
		var b := auto_free(Button.new()) as Button
		add_child(b)
		out.append(b)
	return out


func _neighbor(b: Control, side: Side) -> Control:
	return b.get_node(b.get_focus_neighbor(side)) as Control


func test_up_on_first_goes_to_last_and_down_on_last_goes_to_first() -> void:
	var list := _buttons(4)
	FocusWrap.wrap_vertical(list)
	assert_object(_neighbor(list[0], SIDE_TOP)).is_same(list[3])
	assert_object(_neighbor(list[3], SIDE_BOTTOM)).is_same(list[0])
	assert_object(_neighbor(list[1], SIDE_TOP)).is_same(list[0])
	assert_object(_neighbor(list[1], SIDE_BOTTOM)).is_same(list[2])


func test_hidden_and_unfocusable_entries_are_skipped() -> void:
	var list := _buttons(4)
	list[3].visible = false
	list[1].focus_mode = Control.FOCUS_NONE
	FocusWrap.wrap_vertical(list)
	assert_object(_neighbor(list[0], SIDE_TOP)).is_same(list[2])
	assert_object(_neighbor(list[2], SIDE_BOTTOM)).is_same(list[0])


func test_single_item_is_left_alone() -> void:
	var list := _buttons(1)
	FocusWrap.wrap_vertical(list)
	assert_bool(list[0].get_focus_neighbor(SIDE_TOP).is_empty()).is_true()


func test_main_menu_wraps_first_to_last_and_back() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	add_child(menu)
	await get_tree().process_frame
	var first := menu.get_exhibition_button()
	assert_bool(first.has_focus()).is_true()
	var last := _neighbor(first, SIDE_TOP)
	assert_str(last.text).is_equal(menu.get_quit_button().text)
	assert_object(_neighbor(menu.get_quit_button(), SIDE_BOTTOM)).is_same(first)


func test_mini_game_menu_wraps_between_first_mode_and_back() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	add_child(menu)
	await get_tree().process_frame
	menu.get_mini_games_button().pressed.emit()
	var modes := menu.mini_game_menu.get_mode_buttons()
	var back := menu.mini_game_menu.get_back_button()
	assert_object(_neighbor(modes[0], SIDE_TOP)).is_same(back)
	assert_object(_neighbor(back, SIDE_BOTTOM)).is_same(modes[0])


func test_horizontal_ring_wraps_left_and_right_only() -> void:
	var list := _buttons(3)
	FocusWrap.wrap_horizontal(list)
	assert_object(_neighbor(list[0], SIDE_LEFT)).is_same(list[2])
	assert_object(_neighbor(list[2], SIDE_RIGHT)).is_same(list[0])
	assert_object(_neighbor(list[1], SIDE_RIGHT)).is_same(list[2])
	assert_str(String(list[0].get_focus_neighbor(SIDE_TOP))).is_empty()


func test_wrap_between_joins_top_and_bottom_groups_without_touching_the_middle() -> void:
	var top := _buttons(2)
	var bottom := _buttons(1)
	FocusWrap.wrap_between(top, bottom)
	assert_object(_neighbor(top[0], SIDE_TOP)).is_same(bottom[0])
	assert_object(_neighbor(top[1], SIDE_TOP)).is_same(bottom[0])
	assert_object(_neighbor(bottom[0], SIDE_BOTTOM)).is_same(top[0])
	assert_str(String(top[0].get_focus_neighbor(SIDE_BOTTOM))).is_empty()
