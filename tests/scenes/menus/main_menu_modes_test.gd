# gdUnit4 tests for Main Menu launch wiring to Practice and Street Mini-Games (#482).
extends GdUnitTestSuite

const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")


func test_main_menu_launches_practice_mode() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	var launched: Array[Match] = []
	menu.launch_handler = func(game: Match) -> void:
		launched.append(game)
		auto_free(game)
	add_child(menu)
	await get_tree().process_frame

	assert_str(menu.get_practice_button().text).is_not_empty()
	menu.get_practice_button().pressed.emit()
	assert_int(launched.size()).is_equal(1)
	assert_object(launched[0].match_mode).is_not_null()
	assert_int(launched[0].match_mode.kind).is_equal(MatchMode.Kind.PRACTICE)


func test_main_menu_opens_mini_games_and_launches_selected_mode() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	var launched: Array[Match] = []
	menu.launch_handler = func(game: Match) -> void:
		launched.append(game)
		auto_free(game)
	add_child(menu)
	await get_tree().process_frame

	assert_str(menu.get_mini_games_button().text).is_not_empty()
	menu.get_mini_games_button().pressed.emit()
	assert_bool(menu.mini_game_menu.visible).is_true()
	var mode_buttons := menu.mini_game_menu.get_mode_buttons()
	assert_int(mode_buttons.size()).is_greater_equal(2)

	mode_buttons[0].pressed.emit()
	assert_int(launched.size()).is_equal(1)
	assert_object(launched[0].match_mode).is_not_null()
	assert_int(launched[0].match_mode.kind).is_equal(MatchMode.Kind.MINI_GAME)
	assert_object(launched[0].match_mode.mini_game).is_not_null()


func test_main_menu_opens_crush_the_carrier_in_its_own_scene() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	var launched: Array[Match] = []
	var scenes: Array[String] = []
	menu.launch_handler = func(game: Match) -> void:
		launched.append(game)
		auto_free(game)
	menu.scene_handler = func(path: String) -> void: scenes.append(path)
	add_child(menu)
	await get_tree().process_frame

	menu.get_mini_games_button().pressed.emit()
	var mode_buttons := menu.mini_game_menu.get_mode_buttons()
	mode_buttons[1].pressed.emit()
	assert_int(launched.size()).is_equal(0)
	assert_array(scenes).contains_exactly(["res://scenes/mini_games/crush_carrier.tscn"])
