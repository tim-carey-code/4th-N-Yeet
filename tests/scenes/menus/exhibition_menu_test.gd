# Tests for the Exhibition setup screen, its model and the main menu (issue #163).
# Each test uses its own GameSettings and Events bus, so the player's saved
# settings are untouched.
extends GdUnitTestSuite

const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const SETTINGS_FILE := "user://test_exhibition_settings.cfg"

var _settings: Node
var _bus: Node
var _menu: ExhibitionMenu


func before_test() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(SETTINGS_FILE)
	_bus = EventsScript.new()
	_settings = GameSettingsScript.new()
	_settings.events = _bus
	_settings.settings_path = SETTINGS_FILE
	_settings.save_delay = 0.0
	_settings.load_settings()
	_menu = (load("res://scenes/menus/exhibition_menu.tscn") as PackedScene).instantiate()
	_menu.settings = _settings
	add_child(_menu)
	_menu.open()


func after_test() -> void:
	remove_child(_menu)
	_menu.free()
	_settings.free()
	_bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


func test_opens_with_kick_off_focused_and_data_defaults() -> void:
	# One press from here starts a default game (#795).
	assert_bool(_menu.get_start_button().has_focus()).is_true()
	assert_str(_menu.get_start_button().text).is_equal("KICK OFF")
	assert_str(_menu.get_row(&"home").text).contains("Home team").contains("Wreckers")
	assert_str(_menu.get_row(&"visitor").text).contains("Bandits")
	assert_str(_menu.get_row(&"side").text).contains("Home")
	assert_str(_menu.get_row(&"difficulty").text).contains("Pro")


func test_focus_walks_rows_then_more_and_kick_off_and_wraps() -> void:
	var list := _menu.get_focusables()
	# Folded: home, visitor, side, difficulty, MORE OPTIONS, KICK OFF.
	assert_int(list.size()).is_equal(6)
	var first := list[0]
	var last := list[list.size() - 1]
	assert_object(first).is_same(_menu.get_row(&"home"))
	assert_object(last).is_same(_menu.get_start_button())
	assert_object(list[list.size() - 2]).is_same(_menu.get_more_button())
	assert_object(last.get_node(last.get_focus_neighbor(SIDE_BOTTOM))).is_same(first)
	assert_object(first.get_node(first.get_focus_neighbor(SIDE_TOP))).is_same(last)
	# Up from KICK OFF is one press to MORE OPTIONS, two to Difficulty.
	assert_object(last.get_node(last.get_focus_neighbor(SIDE_TOP))).is_same(_menu.get_more_button())


func test_more_options_shows_the_kit_and_length_rows_and_hides_the_face_off() -> void:
	assert_bool(_menu.get_row(&"home_kit").visible).is_false()
	assert_bool(_menu.get_team_plates()[0].is_visible_in_tree()).is_true()
	_menu.get_more_button().grab_focus()
	_menu.get_more_button().pressed.emit()
	assert_bool(_menu.expanded).is_true()
	assert_bool(_menu.get_more_button().has_focus()).is_true()
	# Timed game: home, visitor, side, difficulty, two kits, game length, quarter, mercy,
	# MORE OPTIONS, KICK OFF.
	assert_int(_menu.get_focusables().size()).is_equal(11)
	assert_bool(_menu.get_row(&"home_kit").visible).is_true()
	assert_bool(_menu.get_team_plates()[0].is_visible_in_tree()).is_false()
	assert_str(_menu.get_more_button().text).is_equal("FEWER OPTIONS")
	_menu.toggle_more_options()
	assert_bool(_menu.get_row(&"home_kit").visible).is_false()
	# Opening the screen again starts folded with KICK OFF focused.
	_menu.toggle_more_options()
	_menu.open()
	assert_bool(_menu.expanded).is_false()
	assert_bool(_menu.get_start_button().has_focus()).is_true()


func test_pad_x_randomizes_and_pad_y_toggles_more_options() -> void:
	var before := [_menu.model.home_index, _menu.model.visitor_index, _menu.model.side,
			_menu.model.home_kit_choice, _menu.model.visitor_kit_choice]
	var changed := false
	for seed_value in 10:
		_menu.rng.seed = seed_value
		_menu._unhandled_input(_pad(JOY_BUTTON_X))
		var now := [_menu.model.home_index, _menu.model.visitor_index, _menu.model.side,
				_menu.model.home_kit_choice, _menu.model.visitor_kit_choice]
		changed = changed or now != before
	assert_bool(changed).is_true()
	assert_bool(_menu.get_start_button().has_focus()).is_true()
	_menu._unhandled_input(_pad(JOY_BUTTON_Y))
	assert_bool(_menu.expanded).is_true()
	_menu._unhandled_input(_pad(JOY_BUTTON_Y))
	assert_bool(_menu.expanded).is_false()
	# The keyboard keys from the tuning do the same.
	var key := InputEventKey.new()
	key.keycode = _menu.front_end.key_y
	key.pressed = true
	_menu._unhandled_input(key)
	assert_bool(_menu.expanded).is_true()


func test_prompt_bar_names_every_shortcut() -> void:
	assert_str(_menu.get_prompt_text()).contains("SELECT").contains("CHANGE") \
			.contains("RANDOMIZE").contains("MORE OPTIONS").contains("BACK")
	_menu.toggle_more_options()
	assert_str(_menu.get_prompt_text()).contains("FEWER OPTIONS")


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = true
	return ev


func test_team_and_side_rows_step_through_data_and_wrap() -> void:
	_menu.step(&"home", 1, false)
	assert_str(_menu.get_row(&"home").text).contains("Bandits")
	_menu.step(&"home", 1, false)
	assert_str(_menu.get_row(&"home").text).contains("Rattlers")
	# Stepping through the rest of the league wraps back to the first team.
	for i in _menu.match_setup.all_teams.size() - 2:
		_menu.step(&"home", 1, false)
	assert_str(_menu.get_row(&"home").text).contains("Wreckers")
	_menu.step(&"side", 1, false)
	assert_str(_menu.get_row(&"side").text).contains("Visitor")
	_menu.step(&"side", 1, false)
	assert_str(_menu.get_row(&"side").text).contains("Watch CPU vs CPU")
	_menu.step(&"side", 1, false)
	assert_str(_menu.get_row(&"side").text).contains("Home")


func test_game_length_rows_edit_the_shared_settings() -> void:
	_menu.toggle_more_options()
	_menu.step(&"game_length", 1, false)
	assert_that(_settings.get_value(&"gameplay", &"game_length")).is_equal(&"first_to")
	assert_bool(_menu.get_row(&"first_to_points").visible).is_true()
	assert_bool(_menu.get_row(&"quarter_minutes").visible).is_true()
	_menu.step(&"first_to_points", 1, false)
	assert_int(_settings.get_value(&"gameplay", &"first_to_points")).is_equal(28)
	_menu.step(&"mercy_rule", 1, true)
	assert_bool(_settings.get_value(&"gameplay", &"mercy_rule")).is_true()
	_menu.step(&"difficulty", 1, false)
	assert_that(_settings.get_value(&"gameplay", &"difficulty")).is_equal(&"all_pro")
	assert_str(_menu.get_row(&"difficulty").text).contains("All-Pro")


func test_first_to_row_hidden_for_a_timed_game() -> void:
	_menu.toggle_more_options()
	assert_bool(_menu.get_row(&"first_to_points").visible).is_false()


func test_start_hands_the_chosen_setup_to_the_match() -> void:
	var got: Array = []
	_menu.confirmed.connect(func(config: Dictionary) -> void: got.append(config))
	_menu.step(&"home", 1, false)      # Bandits home
	_wrap_visitor_to_first_team()      # Wreckers visitor
	_menu.step(&"side", 1, false)      # human plays the visitor
	_menu.get_start_button().pressed.emit()
	assert_int(got.size()).is_equal(1)
	var setup: MatchSetup = got[0]["setup"]
	assert_str(setup.home_team.team_name).is_equal("Bandits")
	assert_str(setup.visitor_team.team_name).is_equal("Wreckers")
	assert_int(got[0]["human_team"]).is_equal(1)
	assert_that(got[0]["difficulty"]).is_equal(&"pro")
	assert_array(setup.validate()).is_empty()
	# The shared data resource is not edited.
	assert_str(_menu.match_setup.home_team.team_name).is_equal("Wreckers")


## The visitor row starts on the second team; step it round the whole league.
func _wrap_visitor_to_first_team() -> void:
	for i in _menu.match_setup.all_teams.size() - 1:
		_menu.step(&"visitor", 1, false)


func test_watch_cpu_vs_cpu_has_no_human_team() -> void:
	_menu.step(&"side", -1, false)
	assert_int(_menu.model.human_team()).is_equal(-1)


func test_mirror_match_resolves_dark_home_and_light_visitor() -> void:
	_wrap_visitor_to_first_team()      # the visitor starts as Bandits, wraps to Wreckers
	assert_str(_menu.model.visitor_team().team_name).is_equal("Wreckers")
	var kits := _menu.model.kits()
	var wreckers := _menu.match_setup.home_team
	assert_object(kits[0]).is_same(wreckers.home)
	# Not the same kit twice: the visitor wears another team's light set.
	assert_object(kits[1]).is_not_same(kits[0])
	assert_object(kits[1]).is_same(_menu.match_setup.visitor_team.away)


func test_back_and_cancel_emit_back_requested() -> void:
	var backs := [0]
	_menu.back_requested.connect(func() -> void: backs[0] += 1)
	_menu.get_back_button().pressed.emit()
	assert_int(backs[0]).is_equal(1)


func test_fits_1280x800_and_text_is_at_least_9_px() -> void:
	_menu.toggle_more_options()
	_menu.step(&"game_length", 1, false)  # the tallest layout: every row showing
	_menu.apply_sizes(800.0, 1280.0)
	var size := _menu.get_panel().get_combined_minimum_size()
	assert_float(size.x).is_less(1280.0)
	assert_float(size.y).is_less(800.0)
	for c: Control in _menu.get_focusables():
		assert_int(c.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_main_menu_flow_exhibition_back_and_launch() -> void:
	var main := (load("res://scenes/menus/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	main.settings = _settings
	var launched: Array = []
	main.launch_handler = func(game: Match) -> void: launched.append(game)
	add_child(main)
	assert_bool(main.get_play_now_button().has_focus()).is_true()
	main.get_exhibition_button().pressed.emit()
	assert_bool(main.exhibition.is_visible_in_tree()).is_true()
	main.exhibition.get_back_button().pressed.emit()
	assert_bool(main.exhibition.is_visible_in_tree()).is_false()
	assert_bool(main.get_exhibition_button().has_focus()).is_true()
	main.get_exhibition_button().pressed.emit()
	main.exhibition.step(&"side", -1, false)  # watch
	main.exhibition.get_start_button().pressed.emit()
	assert_int(launched.size()).is_equal(1)
	var game: Match = launched[0]
	assert_int(game.human_team).is_equal(-1)
	assert_str(game.setup.home_team.team_name).is_equal("Wreckers")
	game.free()
	remove_child(main)
	main.free()


func test_main_menu_has_a_tutorial_button_that_starts_the_drills() -> void:
	var main := (load("res://scenes/menus/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	main.settings = _settings
	var started: Array = []
	main.tutorial_handler = func(tutorial: Tutorial) -> void: started.append(tutorial)
	add_child(main)
	assert_str(main.get_tutorial_button().text).is_equal("TUTORIAL")
	main.get_tutorial_button().pressed.emit()
	assert_int(started.size()).is_equal(1)
	var tutorial: Tutorial = started[0]
	# Exit and completion come back to this menu.
	assert_str(tutorial.return_scene).is_equal(MainMenu.MAIN_MENU_PATH)
	assert_bool(ResourceLoader.exists(tutorial.return_scene)).is_true()
	tutorial.free()
	remove_child(main)
	main.free()


func test_main_menu_play_now_kicks_off_the_last_picks_in_one_press() -> void:
	var main := auto_free((load("res://scenes/menus/main_menu.tscn") as PackedScene).instantiate()) as MainMenu
	main.settings = _settings
	var games: Array[Match] = []
	main.launch_handler = func(game: Match) -> void:
		games.append(game)
		game.auto_run = false
		add_child(auto_free(game))
	add_child(main)
	main.get_exhibition_button().pressed.emit()
	main.exhibition.step(&"side", 1, false)      # play the visitor
	main.exhibition.step(&"home", 1, false)      # Bandits at home
	main.exhibition.step(&"home_kit", 1, false)  # in their home set
	main.exhibition.get_back_button().pressed.emit()
	assert_str(main.get_quick_play_button().text).is_equal("PLAY NOW")
	# The plates already show the remembered matchup.
	assert_str(main.get_team_plates()[0].get_name_label().text).is_equal("BANDITS")
	assert_bool(main.get_team_plates()[1].is_you()).is_true()
	main.get_quick_play_button().pressed.emit()
	await get_tree().process_frame
	assert_int(games.size()).is_equal(1)
	var game := games[0]
	assert_bool(main.exhibition.visible).is_false()
	assert_int(game.human_team).is_equal(1)
	assert_int(game.get_phase()).is_equal(MatchStateMachine.Phase.PLAY_CALL)
	assert_str(game.setup.home_team.team_name).is_equal("Bandits")
	assert_object(game.setup.home_kit).is_same(game.setup.home_team.home)
	assert_object(game.setup.visitor_team).is_same(main.exhibition.match_setup.visitor_team)
	assert_int(game.team_rosters.size()).is_equal(2)


func test_last_picks_are_saved_and_survive_a_new_menu() -> void:
	_menu.step(&"home", 1, false)       # Bandits
	_menu.step(&"visitor_kit", 1, false)
	_menu.step(&"side", 1, false)       # visitor
	assert_str(_settings.get_value(&"exhibition", &"home_team")).is_equal("Bandits")
	_settings.save_settings()
	# A fresh screen on the same settings starts from those picks.
	var again := (load("res://scenes/menus/exhibition_menu.tscn") as PackedScene).instantiate() as ExhibitionMenu
	again.settings = _settings
	add_child(auto_free(again))
	again.open()
	assert_str(again.model.home_team().team_name).is_equal("Bandits")
	assert_int(again.model.visitor_kit_choice).is_equal(ExhibitionSetup.Kit.HOME)
	assert_int(again.model.human_team()).is_equal(1)
	# A team that no longer exists falls back to the data default.
	_settings.set_value(&"exhibition", &"home_team", "Nobody")
	again.open()
	assert_str(again.model.home_team().team_name).is_equal("Wreckers")


func test_kit_rows_step_auto_home_away_and_pass_into_the_match_setup() -> void:
	assert_str(_menu.get_row(&"home_kit").text).contains("Auto")
	assert_object(_menu.model.build_match_setup().home_kit).is_null()
	_menu.step(&"home_kit", 1, false)
	assert_str(_menu.get_row(&"home_kit").text).contains("Home set")
	_menu.step(&"visitor_kit", 1, false)
	_menu.step(&"visitor_kit", 1, false)
	assert_str(_menu.get_row(&"visitor_kit").text).contains("Away set")
	var setup: MatchSetup = _menu.model.launch_config()["setup"]
	assert_object(setup.home_kit).is_same(setup.home_team.home)
	assert_object(setup.visitor_kit).is_same(setup.visitor_team.away)
	_menu.step(&"visitor_kit", 1, false)
	assert_str(_menu.get_row(&"visitor_kit").text).contains("Auto")


func test_picked_away_kit_is_worn_by_the_home_team() -> void:
	_menu.step(&"home_kit", -1, false)     # Auto -> Away set (light)
	_menu.step(&"visitor_kit", 1, false)   # Home set (dark)
	var kits := _menu.model.kits()
	assert_object(kits[0]).is_same(_menu.match_setup.home_team.away)
	assert_object(kits[1]).is_same(_menu.model.visitor_team().home)


func test_two_light_kits_clash_and_the_home_side_keeps_its_automatic_set() -> void:
	_menu.step(&"home_kit", -1, false)     # Away set vs the visitor's automatic away set
	var kits := _menu.model.kits()
	assert_object(kits[0]).is_same(_menu.match_setup.home_team.home)
	assert_object(kits[1]).is_same(_menu.model.visitor_team().away)


func test_clashing_picks_fall_back_to_the_matchup_rule() -> void:
	# Both teams in the same kit: the visitor goes back to its automatic light set.
	_menu.step(&"home_kit", 1, false)      # Wreckers home set (dark)
	_menu.step(&"visitor_kit", 1, false)   # Bandits home set
	_menu.step(&"home", 1, false)          # home becomes Bandits: both Bandits home sets
	var kits := _menu.model.kits()
	assert_object(kits[0]).is_same(_menu.model.home_team().home)
	assert_object(kits[1]).is_not_same(kits[0])
	assert_bool(MatchSetup.kits_clash(kits[0], kits[1], _menu.match_setup.kit_clash_distance)).is_false()


func test_preview_shows_both_teams_numbers_and_colours() -> void:
	var summary_home := _menu.model.rating_summary(true)
	var summary_visitor := _menu.model.rating_summary(false)
	assert_object(summary_home).is_not_null()
	assert_int(summary_home.overall).is_between(40, 99)
	var values: Array = _menu.get_preview_stat(&"overall")["values"]
	assert_str((values[0] as Label).text).is_equal(str(summary_home.overall))
	assert_str((values[1] as Label).text).is_equal(str(summary_visitor.overall))
	# The plates carry the names, logos and overalls too.
	var plates := _menu.get_team_plates()
	assert_str(plates[0].get_name_label().text).is_equal("WRECKERS")
	assert_str(plates[0].get_info_label().text).contains(str(summary_home.overall))
	assert_str(plates[1].get_info_label().text).contains(str(summary_visitor.overall))
	assert_bool(plates[0].is_you()).is_true()
	assert_bool(plates[1].is_you()).is_false()
	# Switching the visitor to a generated-roster team still gives numbers.
	_menu.step(&"visitor", 1, false)
	assert_object(_menu.model.rating_summary(false)).is_not_null()


func test_start_hands_both_rosters_to_the_match() -> void:
	var config := _menu.model.launch_config()
	var rosters: Array = config["rosters"]
	assert_int(rosters.size()).is_equal(2)
	assert_str((rosters[0] as TeamRoster).team_name).is_equal("Wreckers")


func test_randomize_picks_two_different_teams_kits_and_a_playing_side() -> void:
	var n := _menu.match_setup.all_teams.size()
	assert_int(n).is_greater_equal(2)
	var seen_home := {}
	var seen_kits := {}
	for seed_value in 60:
		_menu.rng.seed = seed_value
		_menu.get_randomize_button().pressed.emit()
		var m := _menu.model
		assert_bool(m.home_index != m.visitor_index).is_true()
		assert_bool(m.side == ExhibitionSetup.Role.CPU_VS_CPU).is_false()
		seen_home[m.home_index] = true
		seen_kits[m.home_kit_choice] = true
	# Over many presses the choices really vary.
	assert_int(seen_home.size()).is_greater(1)
	assert_int(seen_kits.size()).is_greater(1)


func test_randomize_refreshes_rows_and_preview_and_keeps_focus_valid() -> void:
	var before := _menu.get_row(&"home").text + _menu.get_row(&"visitor").text
	_menu.get_row(&"side").grab_focus()
	var changed := false
	for seed_value in 20:
		_menu.rng.seed = seed_value
		_menu.randomize_matchup()
		var text := _menu.get_row(&"home").text + _menu.get_row(&"visitor").text
		changed = changed or text != before
		assert_str(_menu.get_row(&"home").text).contains(_menu.model.home_team().team_name)
		assert_str(_menu.get_row(&"visitor").text).contains(_menu.model.visitor_team().team_name)
		var plates := _menu.get_team_plates()
		assert_str(plates[0].get_name_label().text).is_equal(_menu.model.home_team().team_name.to_upper())
		assert_str(plates[1].get_name_label().text).is_equal(_menu.model.visitor_team().team_name.to_upper())
		assert_bool(plates[_menu.model.human_team()].is_you()).is_true()
	assert_bool(changed).is_true()
	assert_bool(_menu.get_row(&"side").has_focus()).is_true()
	assert_str(_menu.get_prompt_text()).contains("RANDOMIZE")


func test_randomize_with_one_team_keeps_the_same_team() -> void:
	var setup := ExhibitionSetup.new(_menu.match_setup, _settings)
	setup.base = setup.base.duplicate() as MatchSetup
	setup.base.all_teams = [_menu.match_setup.all_teams[0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	setup.randomize_matchup(rng)
	assert_int(setup.home_index).is_equal(0)
	assert_int(setup.visitor_index).is_equal(0)


func test_randomize_is_repeatable_for_a_seed_and_launches_cleanly() -> void:
	var picks: Array = []
	var launched: Array[Dictionary] = []
	_menu.confirmed.connect(func(config: Dictionary) -> void: launched.append(config))
	for run in 2:
		_menu.rng.seed = 42
		_menu.randomize_matchup()
		picks.append([_menu.model.home_index, _menu.model.visitor_index,
				_menu.model.home_kit_choice, _menu.model.visitor_kit_choice, _menu.model.side])
	assert_array(picks[0]).is_equal(picks[1])
	_menu.get_start_button().pressed.emit()
	assert_int(launched.size()).is_equal(1)
	var setup: MatchSetup = launched[0]["setup"]
	assert_object(setup.home_team).is_not_same(setup.visitor_team)
	assert_int(launched[0]["human_team"]).is_not_equal(-1)
	assert_int((launched[0]["rosters"] as Array).size()).is_equal(2)


func test_tale_of_the_tape_shows_edge_and_star_players_and_updates_on_change() -> void:
	TranslationServer.set_locale("en")
	_menu.refresh()
	var preview: Dictionary = _menu.last_matchup_preview
	assert_bool(preview.has("home") and preview.has("away")).is_true()
	assert_str(_menu.get_preview_edge_label().text).is_not_empty()
	var stars := _menu.get_preview_star_labels()
	assert_int(stars.size()).is_equal(2)
	assert_str(stars[0].text).contains(String(preview["home"]["star_name"]))
	assert_str(stars[1].text).contains(String(preview["away"]["star_name"]))
	_menu.step(&"visitor", 1, true)
	var after: Dictionary = _menu.last_matchup_preview
	assert_str(stars[1].text).contains(String(after["away"]["star_name"]))


func test_tab_shortcut_toggles_more_options_through_viewport_focus() -> void:
	await get_tree().process_frame
	assert_bool(_menu.get_start_button().has_focus()).is_true()
	assert_bool(_menu.expanded).is_false()
	var tab := InputEventKey.new()
	tab.keycode = _menu.front_end.key_y
	tab.pressed = true
	# Tab must toggle More Options via _input before Viewport GUI focus consumes ui_focus_next (#854).
	get_viewport().push_input(tab)
	await get_tree().process_frame
	assert_bool(_menu.expanded).is_true()
	assert_bool(_menu.get_start_button().has_focus()).is_true()
	get_viewport().push_input(tab)
	await get_tree().process_frame
	assert_bool(_menu.expanded).is_false()
