# Tests for the Molten Steel main menu rebuild (issue #795): PLAY NOW kicks off
# in one press, Y swaps the side you play, the Training page and its Back, the
# team plates and the live 3D backdrop.
extends GdUnitTestSuite

const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const SETTINGS_FILE := "user://test_main_menu_front_end_settings.cfg"

var _settings: Node
var _bus: Node


func before_test() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(SETTINGS_FILE)
	_bus = EventsScript.new()
	_settings = GameSettingsScript.new()
	_settings.events = _bus
	_settings.settings_path = SETTINGS_FILE
	_settings.save_delay = 0.0
	_settings.load_settings()


func after_test() -> void:
	_settings.free()
	_bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


func _menu(launched: Array[Match]) -> MainMenu:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	menu.settings = _settings
	menu.launch_handler = func(game: Match) -> void:
		launched.append(game)
		auto_free(game)
	add_child(menu)
	return menu


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = true
	return ev


func test_play_now_is_focused_and_kicks_off_in_one_press() -> void:
	var launched: Array[Match] = []
	var menu := _menu(launched)
	await get_tree().process_frame
	assert_bool(menu.get_play_now_button().has_focus()).is_true()
	menu.get_play_now_button().pressed.emit()
	assert_int(launched.size()).is_equal(1)
	assert_int(launched[0].human_team).is_equal(0)
	assert_str(launched[0].setup.home_team.team_name).is_equal("Wreckers")
	assert_int(launched[0].team_rosters.size()).is_equal(2)


func test_main_page_has_fewer_bigger_choices() -> void:
	var menu := _menu([])
	await get_tree().process_frame
	var buttons := menu.get_page_buttons()
	# PLAY NOW, EXHIBITION, STREET MINI-GAMES, FRANCHISE, TRAINING, SETTINGS, QUIT
	# (+ CONTINUE with a save).
	assert_int(buttons.size()).is_less_equal(8)
	assert_object(buttons[0]).is_same(menu.get_play_now_button())
	assert_bool(menu.get_mini_games_button().is_visible_in_tree()).is_true()
	assert_bool(menu.get_practice_button().is_visible_in_tree()).is_false()
	assert_bool(menu.get_tutorial_button().is_visible_in_tree()).is_false()
	# PLAY NOW is the biggest button on the screen.
	var play_h := menu.get_play_now_button().custom_minimum_size.y
	for btn: Button in buttons.slice(1):
		assert_float(btn.custom_minimum_size.y).is_less(play_h)


func test_y_swaps_the_side_you_play_on_play_now() -> void:
	var launched: Array[Match] = []
	var menu := _menu(launched)
	await get_tree().process_frame
	var plates := menu.get_team_plates()
	assert_bool(plates[0].is_you()).is_true()
	assert_bool(plates[1].is_you()).is_false()
	menu._unhandled_input(_pad(JOY_BUTTON_Y))
	# The swap is remembered for next time.
	assert_int(_settings.get_value(&"exhibition", &"side")).is_equal(int(ExhibitionSetup.Role.VISITOR))
	assert_bool(plates[0].is_you()).is_false()
	assert_bool(plates[1].is_you()).is_true()
	assert_bool(menu.get_play_now_button().has_focus()).is_true()
	menu.get_play_now_button().pressed.emit()
	assert_int(launched[0].human_team).is_equal(1)
	menu.swap_sides()
	assert_bool(plates[0].is_you()).is_true()


func test_plates_show_both_teams_with_logos_and_overalls() -> void:
	var menu := _menu([])
	await get_tree().process_frame
	var plates := menu.get_team_plates()
	assert_str(plates[0].get_name_label().text).is_equal("WRECKERS")
	assert_str(plates[1].get_name_label().text).is_equal("BANDITS")
	assert_str(plates[0].get_info_label().text).contains("HOME").contains("OVR")
	assert_str(plates[1].get_info_label().text).contains("VISITOR").contains("OVR")
	assert_str(menu.get_prompt_text()).contains("SELECT").contains("SWAP TEAMS")


func test_training_page_opens_and_b_comes_back_to_training() -> void:
	var menu := _menu([])
	await get_tree().process_frame
	menu.get_training_button().pressed.emit()
	assert_int(menu.page).is_equal(MainMenu.Page.TRAINING)
	assert_bool(menu.get_practice_button().has_focus()).is_true()
	assert_bool(menu.get_play_now_button().is_visible_in_tree()).is_false()
	assert_str(menu.get_prompt_text()).contains("BACK")
	# The Training page wraps too: up from Practice goes to Back.
	var practice := menu.get_practice_button()
	assert_object(practice.get_node(practice.get_focus_neighbor(SIDE_TOP))).is_same(menu.get_training_back_button())
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	assert_int(menu.page).is_equal(MainMenu.Page.MAIN)
	assert_bool(menu.get_training_button().has_focus()).is_true()


func test_closing_exhibition_returns_focus_to_its_button() -> void:
	var menu := _menu([])
	await get_tree().process_frame
	menu.get_exhibition_button().pressed.emit()
	assert_bool(menu.get_layout().visible).is_false()
	assert_bool(menu.exhibition.get_start_button().has_focus()).is_true()
	menu.exhibition.get_back_button().pressed.emit()
	assert_bool(menu.get_layout().visible).is_true()
	assert_bool(menu.get_exhibition_button().has_focus()).is_true()


func test_live_backdrop_has_the_field_two_players_in_kits_and_a_moving_camera() -> void:
	var menu := _menu([])
	await get_tree().process_frame
	var backdrop := menu.backdrop
	assert_object(backdrop).is_not_null()
	assert_object(backdrop.field).is_not_null()
	assert_int(backdrop.players.size()).is_equal(2)
	var tank := backdrop.players[0].find_child("BodyMesh", true, false) as MeshInstance3D
	assert_int((tank.material_override as ShaderMaterial).get_shader_parameter("jersey_number")).is_equal(23)
	assert_object(backdrop.players[0].find_child("Gear_Helmet", true, false)).is_null()
	assert_bool(backdrop.camera.current).is_true()
	var a := backdrop.camera_position_at(0.0)
	var b := backdrop.camera_position_at(backdrop.tuning.camera_swing_period_s * 0.25)
	assert_float(a.distance_to(b)).is_greater(0.5)


func _key(keycode: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	return ev


func test_tab_shortcut_swaps_sides_through_viewport_focus_and_ignores_subpages() -> void:
	var menu := _menu([])
	await get_tree().process_frame
	var plates := menu.get_team_plates()
	assert_bool(menu.get_play_now_button().has_focus()).is_true()
	assert_bool(plates[0].is_you()).is_true()
	# Tab must swap sides via _input before Viewport GUI focus consumes ui_focus_next (#854).
	get_viewport().push_input(_key(menu.front_end.key_y))
	await get_tree().process_frame
	assert_bool(plates[0].is_you()).is_false()
	assert_bool(plates[1].is_you()).is_true()
	assert_bool(menu.get_play_now_button().has_focus()).is_true()
	# Ignored while Options overlay is open or on the Training subpage.
	menu.options.open()
	get_viewport().push_input(_key(menu.front_end.key_y))
	await get_tree().process_frame
	assert_bool(plates[1].is_you()).is_true()
	menu.options.close()
	menu.get_training_button().pressed.emit()
	assert_int(menu.page).is_equal(MainMenu.Page.TRAINING)
	get_viewport().push_input(_key(menu.front_end.key_y))
	await get_tree().process_frame
	assert_bool(plates[1].is_you()).is_true()


func test_menu_without_backdrop_still_works() -> void:
	var menu := MENU_SCENE.instantiate() as MainMenu
	menu.with_backdrop = false
	menu.settings = _settings
	add_child(auto_free(menu))
	await get_tree().process_frame
	assert_object(menu.backdrop).is_null()
	assert_bool(menu.get_play_now_button().has_focus()).is_true()
