# Tests for the front-end loop (issue #183): the game boots into the Main Menu, and
# Pause / End-of-Game both return to it with the tree unpaused.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")
const Phase := MatchStateMachine.Phase


func after_test() -> void:
	get_tree().paused = false


func _match() -> Match:
	var m := MATCH_SCENE.instantiate() as Match
	m.events = auto_free(EventsScript.new())
	m.auto_start = false
	m.auto_run = true
	m.with_hud = true
	m.human_team = 0
	m.quarter_length_override_sec = 60.0
	m.seed_value = 3
	add_child(m)
	auto_free(m)
	return m


func test_project_boots_into_the_main_menu() -> void:
	assert_str(ProjectSettings.get_setting("application/run/main_scene")).is_equal("res://scenes/menus/main_menu.tscn")


func test_main_menu_focuses_its_first_button() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	add_child(menu)
	await get_tree().process_frame
	assert_bool(menu.get_exhibition_button().has_focus()).is_true()


func test_pause_quit_returns_to_the_menu_unpaused() -> void:
	var m := _match()
	await get_tree().process_frame
	var calls := [0, true]
	m.main_menu_handler = func() -> void:
		calls[0] += 1
		calls[1] = get_tree().paused
	m.start()
	m.pause_game()
	assert_bool(get_tree().paused).is_true()
	m.pause_menu.get_quit_button().pressed.emit()
	assert_int(calls[0]).is_equal(1)
	assert_bool(calls[1]).is_false()
	assert_bool(m.is_game_paused()).is_false()


func test_end_of_game_quit_returns_to_the_menu_unpaused() -> void:
	var m := _match()
	await get_tree().process_frame
	var calls := [0, true]
	m.main_menu_handler = func() -> void:
		calls[0] += 1
		calls[1] = get_tree().paused
	m.start()
	m.events.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	m.end_screen.trigger_quit()
	assert_int(calls[0]).is_equal(1)
	assert_bool(calls[1]).is_false()
	assert_bool(get_tree().paused).is_false()
