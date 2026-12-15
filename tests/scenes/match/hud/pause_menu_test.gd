# Tests for the minimal pause menu (#122): menu layout and focus, the match
# freezing and resuming exactly, timeout listing and Restart / Quit wiring.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const MENU_SCENE := preload("res://scenes/match/hud/pause_menu.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const RulesConfigScript := preload("res://scripts/match/rules_config.gd")

var _nodes: Array[Node] = []


func before() -> void:
	TranslationServer.set_locale("en")


func after_test() -> void:
	get_tree().paused = false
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


## A hand-stepped match with a HUD. timeouts: per-half timeouts in the rules.
func _match(timeouts := 0, human_team := 0, auto_run := false) -> Match:
	var m := MATCH_SCENE.instantiate() as Match
	m.events = EventsScript.new()
	m.auto_start = false
	m.auto_run = auto_run
	m.human_team = human_team
	m.quarter_length_override_sec = 60.0
	m.seed_value = 3
	var setup := m.setup.duplicate() as MatchSetup
	setup.rules = m.setup.rules.duplicate() as RulesConfig
	setup.rules.timeouts_per_half = timeouts
	m.setup = setup
	add_child(m)
	_nodes.append(m)
	_nodes.append(m.events)
	return m


func test_menu_lists_resume_restart_quit_and_hides_timeout_by_default() -> void:
	var menu := _menu()
	await get_tree().process_frame
	assert_bool(menu.visible).is_false()
	menu.open(false)
	assert_bool(menu.is_open()).is_true()
	assert_bool(menu.is_timeout_listed()).is_false()
	assert_int(menu.get_buttons().size()).is_equal(8)
	assert_str(menu.get_resume_button().text).is_equal("RESUME")
	assert_str(menu.get_settings_button().text).is_equal("SETTINGS")
	assert_str(menu.get_photo_button().text).is_equal("PHOTO MODE")
	assert_str(menu.get_restart_button().text).is_equal("RESTART GAME")
	assert_str(menu.get_quit_button().text).is_equal("QUIT TO MAIN MENU")
	assert_bool(menu.get_resume_button().has_focus()).is_true()


func test_menu_shows_timeout_when_available_and_focus_wraps() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(true)
	assert_bool(menu.is_timeout_listed()).is_true()
	assert_str(menu.get_timeout_button().text).is_equal("TIMEOUT")
	var list := menu.get_buttons()
	assert_int(list.size()).is_equal(9)
	# Down walks the list and wraps; up wraps the other way.
	var first := list[0]
	var last := list[8]
	assert_object(last.get_node(last.get_focus_neighbor(SIDE_BOTTOM))).is_same(first)
	assert_object(first.get_node(first.get_focus_neighbor(SIDE_TOP))).is_same(last)
	assert_object(first.get_node(first.get_focus_neighbor(SIDE_BOTTOM))).is_same(list[1])


func test_menu_signals_and_pause_action_toggle() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(true)
	var got: Array[StringName] = []
	menu.resume_requested.connect(func() -> void: got.append(&"resume"))
	menu.timeout_requested.connect(func() -> void: got.append(&"timeout"))
	menu.restart_requested.connect(func() -> void: got.append(&"restart"))
	menu.quit_requested.connect(func() -> void: got.append(&"quit"))
	menu.toggle_requested.connect(func() -> void: got.append(&"toggle"))
	menu.get_resume_button().pressed.emit()
	menu.get_timeout_button().pressed.emit()
	menu.get_restart_button().pressed.emit()
	menu.get_quit_button().pressed.emit()
	var press := InputEventAction.new()
	press.action = &"ui_cancel"
	press.pressed = true
	menu._unhandled_input(press)
	assert_array(got).contains_exactly([&"resume", &"timeout", &"restart", &"quit", &"resume"])


func test_menu_fits_1280x800_with_readable_text() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(true)
	menu.apply_sizes(800.0)
	var panel := menu.get_panel().get_combined_minimum_size()
	assert_float(panel.x).is_less(1280.0)
	assert_float(panel.y).is_less(800.0)
	for b in menu.get_buttons():
		assert_int(b.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_pause_freezes_the_match_and_resume_restores_it_exactly() -> void:
	var m := _match()
	await get_tree().process_frame
	m.start()
	for i in 30:
		m.step(1.0 / 60.0)
	var clock_before := m.clock.get_game_clock_sec()
	var play_clock_before := m.clock.get_play_clock_sec()
	var phase_before := m.get_phase()
	var plays_before := m.plays_run
	var ball_before := m.ball.global_position
	assert_bool(m.pause_game()).is_true()
	assert_bool(m.is_game_paused()).is_true()
	assert_bool(m.pause_menu.is_open()).is_true()
	# A second pause does nothing, and stepping while paused changes nothing.
	assert_bool(m.pause_game()).is_false()
	for i in 600:
		m.step(1.0 / 60.0)
	assert_float(m.clock.get_game_clock_sec()).is_equal(clock_before)
	assert_float(m.clock.get_play_clock_sec()).is_equal(play_clock_before)
	assert_int(m.get_phase()).is_equal(phase_before)
	assert_int(m.plays_run).is_equal(plays_before)
	assert_vector(m.ball.global_position).is_equal(ball_before)
	m.resume_game()
	assert_bool(m.is_game_paused()).is_false()
	assert_bool(m.pause_menu.is_open()).is_false()
	# The state is the same as at the pause, and the match moves again.
	assert_float(m.clock.get_game_clock_sec()).is_equal(clock_before)
	assert_int(m.get_phase()).is_equal(phase_before)
	for i in 600:
		m.step(1.0 / 60.0)
	assert_float(m.clock.get_play_clock_sec()).is_less(play_clock_before)


func test_real_run_pause_pauses_the_scene_tree() -> void:
	var m := _match(0, -1, true)
	await get_tree().process_frame
	m.start()
	await get_tree().physics_frame
	m.pause_game()
	assert_bool(get_tree().paused).is_true()
	assert_bool(m.pause_menu.can_process()).is_true()
	assert_bool(m.clock.can_process()).is_false()
	m.resume_game()
	assert_bool(get_tree().paused).is_false()
	assert_bool(m.clock.can_process()).is_true()


func test_pause_refused_before_start_and_after_game_end() -> void:
	var m := _match()
	await get_tree().process_frame
	assert_bool(m.pause_game()).is_false()
	m.start()
	m.events.match_phase_changed.emit(MatchStateMachine.Phase.GAME_END, MatchStateMachine.Phase.WHISTLE, false)
	assert_bool(m.pause_game()).is_false()
	assert_bool(m.is_game_paused()).is_false()


func test_pause_action_event_toggles_the_match() -> void:
	var m := _match()
	await get_tree().process_frame
	m.start()
	m.pause_menu.toggle_requested.emit()
	assert_bool(m.is_game_paused()).is_true()
	m.pause_menu.toggle_requested.emit()
	assert_bool(m.is_game_paused()).is_false()


func test_timeout_hidden_when_none_left_and_used_when_chosen() -> void:
	var none := _match(0)
	await get_tree().process_frame
	none.start()
	none.pause_game()
	assert_bool(none.pause_menu.is_timeout_listed()).is_false()
	none.resume_game()

	var m := _match(2)
	await get_tree().process_frame
	m.start()
	assert_int(m.clock.get_timeouts_left(0)).is_equal(2)
	m.pause_game()
	assert_bool(m.pause_menu.is_timeout_listed()).is_true()
	var used: Array[int] = []
	m.events.match_timeout_used.connect(func(team: int, _left: int) -> void: used.append(team))
	m.pause_menu.get_timeout_button().pressed.emit()
	assert_array(used).contains_exactly([0])
	assert_int(m.clock.get_timeouts_left(0)).is_equal(1)
	# Choosing it closes the menu and resumes play.
	assert_bool(m.is_game_paused()).is_false()


func test_no_timeout_entry_in_a_cpu_only_game() -> void:
	var m := _match(2, -1)
	await get_tree().process_frame
	m.start()
	m.pause_game()
	assert_bool(m.pause_menu.is_timeout_listed()).is_false()


func test_restart_starts_a_fresh_unpaused_match_and_quit_returns_to_the_main_menu() -> void:
	var m := _match()
	var quits := [0]
	m.main_menu_handler = func() -> void: quits[0] += 1
	await get_tree().process_frame
	m.start()
	m.pause_game()
	m.pause_menu.get_quit_button().pressed.emit()
	assert_int(quits[0]).is_equal(1)
	m.pause_menu.get_restart_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	# The old match is gone; one fresh match took its place, not paused.
	assert_bool(get_tree().paused).is_false()
	var fresh: Match = null
	for n in get_children():
		if n is Match and n != m:
			fresh = n
			_nodes.append(n)
	assert_object(fresh).is_not_null()
	assert_bool(fresh.is_game_paused()).is_false()
	assert_bool(fresh.pause_menu.is_open()).is_false()
	assert_int(fresh.seed_value).is_equal(4)


func test_settings_button_emits_and_show_again_refocuses_it() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(false)
	var asked := [0]
	menu.settings_requested.connect(func() -> void: asked[0] += 1)
	menu.get_settings_button().pressed.emit()
	assert_int(asked[0]).is_equal(1)
	menu.close()
	menu.show_again()
	assert_bool(menu.is_open()).is_true()
	assert_bool(menu.get_settings_button().has_focus()).is_true()


func test_photo_mode_button_signals_and_returns_focus() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(false)
	var got: Array[StringName] = []
	menu.photo_mode_requested.connect(func() -> void: got.append(&"photo"))
	menu.get_photo_button().pressed.emit()
	assert_array(got).contains_exactly([&"photo"])
	menu.close()
	menu.show_again(true)
	assert_bool(menu.get_photo_button().has_focus()).is_true()


func test_photo_mode_from_pause_freezes_the_clock_and_returns_to_the_menu() -> void:
	var m := _match()
	await get_tree().process_frame
	m.start()
	for i in 30:
		m.step(1.0 / 60.0)
	m.pause_game()
	var clock_before := m.clock.get_game_clock_sec()
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	var saturation := env.adjustment_saturation
	m.pause_menu.get_photo_button().pressed.emit()
	assert_bool(m.photo_mode.is_active()).is_true()
	assert_bool(m.pause_menu.is_open()).is_false()
	assert_bool(m.photo_mode.get_camera().current).is_true()
	m.photo_mode.next_filter()
	m.photo_mode.toggle_hud()
	m.photo_mode.exit()
	assert_bool(m.photo_mode.is_active()).is_false()
	assert_bool(m.pause_menu.is_open()).is_true()
	assert_bool(m.camera.current).is_true()
	assert_float(env.adjustment_saturation).is_equal(saturation)
	assert_bool(m.hud.visible).is_true()
	assert_float(m.clock.get_game_clock_sec()).is_equal(clock_before)


func test_resuming_while_in_photo_mode_restores_everything() -> void:
	var m := _match()
	await get_tree().process_frame
	m.start()
	m.pause_game()
	m.pause_menu.get_photo_button().pressed.emit()
	m.photo_mode.toggle_hud()
	m.resume_game()
	assert_bool(m.photo_mode.is_active()).is_false()
	assert_bool(m.camera.current).is_true()
	assert_bool(m.hud.visible).is_true()


func _grid_texts(menu: PauseMenu) -> PackedStringArray:
	var out := PackedStringArray()
	for cell: Node in menu.get_stats_grid().get_children():
		out.append((cell as Label).text)
	return out


func test_box_score_hides_without_stats() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(false)
	assert_bool(menu.is_stats_shown()).is_false()
	menu.show_stats(null)
	assert_bool(menu.is_stats_shown()).is_false()


func test_box_score_renders_live_stats() -> void:
	var menu := _menu()
	await get_tree().process_frame
	var stats := MatchStats.new()
	stats.record(0, 0, MatchStats.PASS_ATT, 4)
	stats.record(0, 0, MatchStats.PASS_COMP, 3)
	stats.record(0, 0, MatchStats.PASS_YD, 40)
	stats.record(0, 1, MatchStats.RUSH_YD, 12)
	stats.record(1, 2, MatchStats.SACK, 2)
	stats.record(1, 2, MatchStats.BIG_HIT, 1)
	stats.record(0, 0, MatchStats.PASS_INT, 1)
	menu.show_stats(stats, 14, 7)
	menu.open(false)
	assert_bool(menu.is_stats_shown()).is_true()
	var t := _grid_texts(menu)
	# Header row, then POINTS, TOTAL YARDS, PASSING, RUSHING, TACKLES, SACKS, TURNOVERS, BIG HITS.
	assert_int(t.size()).is_equal(27)
	assert_array(Array(t.slice(0, 3))).is_equal(["", "HOME", "AWAY"])
	assert_array(Array(t.slice(3, 6))).is_equal(["POINTS", "14", "7"])
	assert_array(Array(t.slice(6, 9))).is_equal(["TOTAL YARDS", "52", "0"])
	assert_array(Array(t.slice(9, 12))).is_equal(["PASSING", "3/4  40 YD", "0/0  0 YD"])
	assert_array(Array(t.slice(12, 15))).is_equal(["RUSHING YARDS", "12", "0"])
	assert_array(Array(t.slice(18, 21))).is_equal(["SACKS", "0", "2"])
	assert_array(Array(t.slice(21, 24))).is_equal(["TURNOVERS", "1", "0"])
	assert_array(Array(t.slice(24, 27))).is_equal(["BIG HITS", "0", "1"])
	# Updating while open refreshes the numbers.
	menu.show_stats(stats, 21, 7)
	assert_str(_grid_texts(menu)[4]).is_equal("21")


func test_pausing_a_match_shows_its_live_box_score() -> void:
	var m := _match()
	await get_tree().process_frame
	m.start()
	m.stats_feed.stats.record(0, 0, MatchStats.RUSH_YD, 9)
	m.pause_game()
	assert_bool(m.pause_menu.is_stats_shown()).is_true()
	assert_str(_grid_texts(m.pause_menu)[7]).is_equal("9")


func test_box_score_hides_while_the_controls_sheet_is_open() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.show_stats(MatchStats.new(), 0, 0)
	menu.open(false)
	assert_bool(menu.is_stats_shown()).is_true()
	menu._set_controls_view(true)
	assert_bool(menu.is_stats_shown()).is_false()
	menu._set_controls_view(false)
	assert_bool(menu.is_stats_shown()).is_true()


func test_camera_rows_cycle_save_and_reach_the_live_camera() -> void:
	var store: Node = auto_free(load("res://scripts/autoload/game_settings.gd").new())
	store.defaults_path = "res://data/settings/default_settings.tres"
	store.settings_path = "user://test_pause_camera_settings.cfg"
	store.events = EventsScript.new()
	auto_free(store.events)
	store.load_settings()
	var menu := _menu()
	menu.settings = store
	menu.open(false)
	assert_str(menu.get_camera_distance_button().text).is_equal("Camera: Standard")
	assert_str(menu.get_camera_follow_button().text).is_equal("Pass camera: Field")
	menu.cycle_camera_option(&"distance", 1)
	menu.cycle_camera_option(&"follow_mode", -1)
	assert_str(String(store.get_value(&"camera", &"distance"))).is_equal("wide")
	assert_str(String(store.get_value(&"camera", &"follow_mode"))).is_equal("ball_lock")
	assert_str(menu.get_camera_distance_button().text).is_equal("Camera: Wide")
	assert_str(menu.get_camera_follow_button().text).is_equal("Pass camera: Ball lock")
	# A camera listening on the same bus picks the change up at once.
	var cam := auto_free(MatchCamera.new()) as MatchCamera
	cam.settings = store
	cam.tuning = load("res://data/match/camera_tuning.tres")
	store.events.setting_changed.connect(cam._on_setting_changed)
	store.set_value(&"camera", &"distance", &"close")
	assert_int(cam.distance).is_equal(MatchCamera.Distance.CLOSE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_pause_camera_settings.cfg"))


# --- Instant Replay (#261) ---

func test_instant_replay_is_listed_only_when_a_play_is_recorded() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(false)
	assert_bool(menu.is_replay_listed()).is_false()
	assert_int(menu.get_buttons().size()).is_equal(8)
	menu.open(false, true)
	assert_bool(menu.is_replay_listed()).is_true()
	assert_int(menu.get_buttons().size()).is_equal(9)
	assert_str(menu.get_replay_button().text).is_equal("INSTANT REPLAY")
	# It sits between Photo Mode and Restart.
	var buttons := menu.get_buttons()
	assert_int(buttons.find(menu.get_replay_button())).is_equal(buttons.find(menu.get_photo_button()) + 1)


func test_instant_replay_button_emits_and_show_again_refocuses_it() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(false, true)
	var count := [0]
	menu.replay_requested.connect(func() -> void: count[0] += 1)
	menu.get_replay_button().pressed.emit()
	assert_int(count[0]).is_equal(1)
	menu.close()
	menu.show_again(false, true)
	assert_bool(menu.is_open()).is_true()
	assert_bool(menu.get_replay_button().has_focus()).is_true()


func test_instant_replay_is_hidden_on_the_controls_sheet_and_the_menu_still_fits() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open(true, true)
	for height in [800.0, 720.0]:
		menu.apply_sizes(height)
		var panel := menu.get_panel().get_combined_minimum_size()
		assert_float(panel.y).is_less(height)
		for b in menu.get_buttons():
			assert_int(b.get_theme_font_size(&"font_size")).is_greater_equal(9)
	menu.show_controls(true)
	assert_bool(menu.is_replay_listed()).is_false()
	menu.show_controls(false)
	assert_bool(menu.is_replay_listed()).is_true()


## Molten Steel (#796): a bottom prompt bar (select, resume) and the menu still fits
## above it at 1280x800.
func test_prompt_bar_along_the_bottom_and_menu_clears_it() -> void:
	var m := _menu()
	m.open(true)
	m.apply_sizes(800.0, 1280.0)
	var bar := m.get_prompt_bar()
	assert_object(bar).is_not_null()
	assert_array(Array(bar.get_texts())).contains_exactly(["SELECT", "RESUME"])
	var panel_bottom := m.get_panel().get_global_rect().end.y
	assert_float(panel_bottom).is_less_equal(800.0 - bar.get_combined_minimum_size().y + 1.0)
