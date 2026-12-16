# Verifies that every menu and modal overlay fits inside the viewport at
# common 16:9, 16:10 and 4:3 resolutions without clipping off-screen.
class_name MenuViewportFitTest
extends GdUnitTestSuite

const MAIN_SCENE := preload("res://scenes/menus/main_menu.tscn")
const EXHIBITION_SCENE := preload("res://scenes/menus/exhibition_menu.tscn")
const OPTIONS_SCENE := preload("res://scenes/menus/options_menu.tscn")
const FRANCHISE_SCENE := preload("res://scenes/menus/franchise_menu.tscn")
const PAUSE_SCENE := preload("res://scenes/match/hud/pause_menu.tscn")
const END_SCREEN_SCENE := preload("res://scenes/match/hud/end_of_game_screen.tscn")
const PLAY_PICKER_SCENE := preload("res://scenes/match/hud/play_picker.tscn")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const InputServiceScript := preload("res://scripts/autoload/input_service.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")

const VIEWPORTS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1280, 800),
	Vector2i(1152, 648),
	Vector2i(1024, 768),
]


func _make_settings() -> Node:
	var settings: Node = auto_free(GameSettingsScript.new())
	add_child(settings)
	return settings


func _make_viewport(vp_size: Vector2i) -> SubViewport:
	var vp := auto_free(SubViewport.new()) as SubViewport
	vp.size = vp_size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	return vp


func _assert_fits_viewport(ctrl: Control, vp_size: Vector2i, label: String) -> void:
	var rect := ctrl.get_rect()
	var tag := "%s @ %dx%d (rect=%s)" % [label, vp_size.x, vp_size.y, rect]
	assert_float(rect.position.x).override_failure_message(tag).is_greater_equal(-1.0)
	assert_float(rect.position.y).override_failure_message(tag).is_greater_equal(-1.0)
	assert_float(rect.end.x).override_failure_message(tag).is_less_equal(float(vp_size.x) + 1.0)
	assert_float(rect.end.y).override_failure_message(tag).is_less_equal(float(vp_size.y) + 1.0)


func _assert_fits_viewport_global(ctrl: Control, vp_size: Vector2i, label: String) -> void:
	var rect := ctrl.get_global_rect()
	var tag := "%s @ %dx%d (rect=%s)" % [label, vp_size.x, vp_size.y, rect]
	assert_bool(Rect2(Vector2(-1.0, -1.0), Vector2(vp_size) + Vector2(2.0, 2.0)).encloses(rect)).override_failure_message(tag).is_true()


func test_main_menu_fits_all_viewports() -> void:
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var save_svc: Node = auto_free(SaveServiceScript.new())
		var settings := _make_settings()
		var menu := MAIN_SCENE.instantiate() as MainMenu
		menu.save_service = save_svc
		menu.settings = settings
		vp.add_child(menu)
		menu.get_continue_franchise_button().visible = true
		menu.get_dev_lab_button().visible = true
		menu._apply_sizes()
		await get_tree().process_frame
		# Every part of the layout fits: nothing pushes it past the screen.
		var layout := menu.get_layout()
		var need := layout.get_combined_minimum_size()
		assert_float(need.x).override_failure_message("MainMenu width @ %s" % vp_size).is_less_equal(float(vp_size.x))
		assert_float(need.y).override_failure_message("MainMenu height @ %s" % vp_size).is_less_equal(float(vp_size.y))
		for btn: Button in menu.get_page_buttons():
			_assert_fits_viewport_global(btn, vp_size, "MainMenu[%s]" % btn.name)
		menu.open_training()
		await get_tree().process_frame
		for btn: Button in menu.get_page_buttons():
			_assert_fits_viewport_global(btn, vp_size, "MainMenu Training[%s]" % btn.name)


func test_exhibition_menu_fits_all_viewports() -> void:
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var settings := _make_settings()
		settings.set_value(&"gameplay", &"game_length", &"first_to")
		var menu := EXHIBITION_SCENE.instantiate() as ExhibitionMenu
		menu.settings = settings
		vp.add_child(menu)
		menu.open()
		menu.apply_sizes(float(vp_size.y), float(vp_size.x))
		await get_tree().process_frame
		_assert_fits_viewport(menu.get_panel(), vp_size, "ExhibitionMenu")
		_assert_fits_viewport(menu.get_prompt_bar(), vp_size, "ExhibitionMenu prompts")
		# MORE OPTIONS open: every row showing still fits, above the prompt bar.
		menu.toggle_more_options()
		await get_tree().process_frame
		_assert_fits_viewport(menu.get_panel(), vp_size, "ExhibitionMenu[more]")
		assert_float(menu.get_panel().get_rect().end.y).is_less_equal(menu.get_prompt_bar().get_rect().position.y + 1.0)


func test_options_menu_all_tabs_fit_all_viewports() -> void:
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var settings := _make_settings()
		settings.set_value(&"gameplay", &"game_length", &"first_to")
		settings.set_value(&"video", &"window_mode", &"windowed")
		var input_svc: Node = auto_free(InputServiceScript.new())
		var menu := OPTIONS_SCENE.instantiate() as OptionsMenu
		menu.settings = settings
		menu.input_service = input_svc
		vp.add_child(menu)
		menu.open()
		for tab: StringName in OptionsMenu.TABS:
			menu.switch_tab(tab)
			menu.apply_sizes(float(vp_size.y), float(vp_size.x))
			await get_tree().process_frame
			_assert_fits_viewport(menu.get_panel(), vp_size, "OptionsMenu[%s]" % tab)


func test_mini_game_menu_fits_all_viewports() -> void:
	var modes: Array[MatchMode] = []
	for i in 8:
		var m := MatchMode.new()
		m.id = StringName("mode_%d" % i)
		m.title_key = &"HUD_MENU_MAIN_MINI_GAMES"
		modes.append(m)
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var menu := MiniGameMenu.new()
		vp.add_child(menu)
		menu.open(modes)
		await get_tree().process_frame
		var panel := menu.get_back_button().get_parent().get_parent() as Control
		_assert_fits_viewport(panel, vp_size, "MiniGameMenu")


func test_pause_menu_fits_all_viewports() -> void:
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var settings := _make_settings()
		var menu := PAUSE_SCENE.instantiate() as PauseMenu
		menu.settings = settings
		vp.add_child(menu)
		menu.open(true, true)
		menu.apply_sizes(float(vp_size.y), float(vp_size.x))
		await get_tree().process_frame
		_assert_fits_viewport(menu.get_panel(), vp_size, "PauseMenu[Main]")
		menu.show_controls(true)
		menu.apply_sizes(float(vp_size.y), float(vp_size.x))
		await get_tree().process_frame
		_assert_fits_viewport(menu.get_panel(), vp_size, "PauseMenu[Controls]")


func test_end_of_game_screen_fits_all_viewports() -> void:
	var stats := MatchStats.new()
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var screen := END_SCREEN_SCENE.instantiate() as EndOfGameScreen
		vp.add_child(screen)
		screen.show_result(28, 21, "Bandits", "Wreckers", stats)
		screen.apply_sizes(float(vp_size.y))
		await get_tree().process_frame
		_assert_fits_viewport(screen.get_panel(), vp_size, "EndOfGameScreen")


func test_franchise_menu_fits_all_viewports() -> void:
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var save_svc: Node = auto_free(SaveServiceScript.new())
		var menu := FRANCHISE_SCENE.instantiate() as FranchiseMenu
		menu.save_service = save_svc
		vp.add_child(menu)
		await get_tree().process_frame
		_assert_fits_viewport(menu, vp_size, "FranchiseMenu")


func test_play_picker_fits_all_viewports() -> void:
	var plays: Array[Play] = []
	for f: String in DirAccess.get_files_at("res://data/plays/offense"):
		if f.ends_with(".tres"):
			var p := load("res://data/plays/offense".path_join(f)) as Play
			if p != null:
				plays.append(p)
	for vp_size: Vector2i in VIEWPORTS:
		var vp := _make_viewport(vp_size)
		var bus: Node = auto_free(EventsScript.new())
		var picker := PLAY_PICKER_SCENE.instantiate() as PlayPicker
		picker.events = bus
		vp.add_child(picker)
		picker.open(plays)
		picker.apply_sizes(float(vp_size.y))
		await get_tree().process_frame
		_assert_fits_viewport(picker.get_panel(), vp_size, "PlayPicker")
