# Tests for the pause menu Controls cheat sheet (#297): it fills from
# InputService, follows rebinds and glyph style, and the menu swaps views.
extends GdUnitTestSuite

const MENU_SCENE := preload("res://scenes/match/hud/pause_menu.tscn")

var _nodes: Array[Node] = []


func before() -> void:
	TranslationServer.set_locale("en")


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n.is_inside_tree():
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _menu() -> PauseMenu:
	var m := MENU_SCENE.instantiate() as PauseMenu
	add_child(m)
	_nodes.append(m)
	return m


func test_panel_shows_live_bindings_from_the_input_service() -> void:
	var menu := _menu()
	await get_tree().process_frame
	var panel := menu.get_controls_panel()
	var service := get_node("/root/InputService")
	assert_str(panel.value_text(&"turbo")).is_equal(service.get_prompt_label(&"turbo"))
	assert_str(panel.value_text(&"swat")).is_equal(service.get_prompt_label(&"swat"))
	assert_str(panel.name_text(&"throw_away")).is_equal("Throw away")


func test_panel_follows_a_rebind() -> void:
	var menu := _menu()
	await get_tree().process_frame
	var panel := menu.get_controls_panel()
	var service := get_node("/root/InputService")
	var old: PackedStringArray = service.get_bindings(&"swat", &"keyboard")
	service.set_bindings(&"swat", &"keyboard", PackedStringArray(["key:K"]))
	panel.refresh()
	if service.get_glyph_style() == &"keyboard":
		assert_str(panel.value_text(&"swat")).is_equal("K")
	service.set_bindings(&"swat", &"keyboard", old)


func test_panel_has_offense_defense_headings() -> void:
	var menu := _menu()
	await get_tree().process_frame
	var heads := menu.get_controls_panel().heading_texts()
	assert_str(heads[0]).is_equal("OFFENSE")
	assert_str(heads[1]).is_equal("DEFENSE")


func test_controls_button_swaps_the_view_and_back_returns() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(true)
	assert_bool(menu.get_controls_panel().visible).is_false()
	menu.get_controls_button().pressed.emit()
	assert_bool(menu.is_controls_showing()).is_true()
	assert_bool(menu.get_controls_panel().visible).is_true()
	assert_bool(menu.get_resume_button().visible).is_false()
	assert_bool(menu.get_timeout_button().visible).is_false()
	menu.show_controls(false)
	assert_bool(menu.get_resume_button().visible).is_true()
	assert_bool(menu.is_timeout_listed()).is_true()
	assert_bool(menu.get_controls_panel().visible).is_false()


func test_reopening_the_menu_starts_on_the_button_list() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(false)
	menu.show_controls(true)
	menu.open(false)
	assert_bool(menu.is_controls_showing()).is_false()
