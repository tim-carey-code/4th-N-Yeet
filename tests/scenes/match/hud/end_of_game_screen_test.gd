# Tests for EndOfGameModel, EndOfGameScreen, translations, 1280x800 Deck fit,
# controller focus navigation, and Match end-of-game rematch/quit wiring (#121).
extends GdUnitTestSuite

const END_SCREEN_SCENE := preload("res://scenes/match/hud/end_of_game_screen.tscn")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/ui/end_of_game_tuning.tres"
const Phase := MatchStateMachine.Phase

var _screen: EndOfGameScreen


func before() -> void:
	TranslationServer.set_locale("en")


func before_test() -> void:
	_screen = END_SCREEN_SCENE.instantiate() as EndOfGameScreen
	add_child(_screen)


func after_test() -> void:
	if is_instance_valid(_screen):
		if _screen.is_inside_tree():
			remove_child(_screen)
		_screen.free()


func test_default_tuning_validates_and_catches_bad_values() -> void:
	var t := load(TUNING_PATH) as EndOfGameTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()

	var bad := t.duplicate() as EndOfGameTuning
	bad.panel_min_size_px = Vector2i(0, 100)
	bad.button_min_size_px = Vector2i(100, 0)
	bad.min_font_px = 6
	assert_int(bad.validate().size()).is_equal(3)


func test_model_reports_home_win_away_win_and_tie() -> void:
	var m := EndOfGameModel.new()
	m.set_result(21, 14)
	assert_int(m.result).is_equal(EndOfGameModel.Result.HOME_WIN)
	assert_int(m.winner_team).is_equal(0)
	assert_bool(m.is_tie()).is_false()
	assert_str(m.get_headline()).is_equal("HOME WINS!")
	assert_str(m.get_score_line()).contains("21").contains("14")
	assert_bool(m.get_headline().contains("HUD_")).is_false()

	m.set_result(7, 24)
	assert_int(m.result).is_equal(EndOfGameModel.Result.AWAY_WIN)
	assert_int(m.winner_team).is_equal(1)
	assert_bool(m.is_tie()).is_false()
	assert_str(m.get_headline()).is_equal("AWAY WINS!")

	m.set_result(14, 14)
	assert_int(m.result).is_equal(EndOfGameModel.Result.TIE)
	assert_int(m.winner_team).is_equal(-1)
	assert_bool(m.is_tie()).is_true()
	assert_str(m.get_headline()).is_equal("TIE GAME")

	m.set_result(28, 20, "BANDITS", "WRECKERS")
	assert_str(m.get_headline()).is_equal("BANDITS WINS!")
	assert_str(m.get_score_line()).contains("BANDITS 28").contains("20 WRECKERS")


func test_screen_starts_hidden_and_shows_translated_result_with_focus() -> void:
	assert_bool(_screen.visible).is_false()
	_screen.show_result(14, 14)
	await get_tree().process_frame
	assert_bool(_screen.visible).is_true()
	assert_str(_screen.get_title_label().text).is_equal("FINAL")
	assert_str(_screen.get_headline_label().text).is_equal("TIE GAME")
	assert_str(_screen.get_score_label().text).contains("14")
	assert_str(_screen.get_rematch_button().text).is_equal("REMATCH")
	assert_str(_screen.get_quit_button().text).is_equal("QUIT")
	assert_bool(_screen.get_rematch_button().has_focus()).is_true()

	# Controller navigation toggles cleanly between Rematch and Quit and never escapes.
	var rematch_btn := _screen.get_rematch_button()
	var quit_btn := _screen.get_quit_button()
	assert_object(rematch_btn.get_node(rematch_btn.get_focus_neighbor(SIDE_RIGHT))).is_same(quit_btn)
	assert_object(rematch_btn.get_node(rematch_btn.get_focus_neighbor(SIDE_LEFT))).is_same(quit_btn)
	assert_object(rematch_btn.get_node(rematch_btn.get_focus_neighbor(SIDE_TOP))).is_same(rematch_btn)
	assert_object(quit_btn.get_node(quit_btn.get_focus_neighbor(SIDE_LEFT))).is_same(rematch_btn)
	assert_object(quit_btn.get_node(quit_btn.get_focus_neighbor(SIDE_BOTTOM))).is_same(quit_btn)


func test_rematch_and_quit_signals() -> void:
	var events_fired: Array[StringName] = []
	_screen.rematch_requested.connect(func() -> void: events_fired.append(&"rematch"))
	_screen.quit_requested.connect(func() -> void: events_fired.append(&"quit"))
	_screen.show_result(20, 6)
	_screen.get_rematch_button().pressed.emit()
	_screen.get_quit_button().pressed.emit()
	assert_array(events_fired).contains_exactly([&"rematch", &"quit"])


func test_fits_steam_deck_1280x800_and_readable_fonts() -> void:
	_screen.show_result(35, 28)
	_screen.apply_sizes(800.0)
	var panel_size := _screen.get_panel().get_combined_minimum_size()
	assert_float(panel_size.x).is_less(1280.0 * 0.9)
	assert_float(panel_size.y).is_less(800.0 * 0.8)
	var t := _screen.tuning
	assert_int(t.min_font_px).is_greater_equal(9)
	for lbl: Label in [_screen.get_title_label(), _screen.get_headline_label(), _screen.get_score_label()]:
		assert_int(lbl.get_theme_font_size(&"font_size")).is_greater_equal(9)
	for btn: Button in [_screen.get_rematch_button(), _screen.get_quit_button()]:
		assert_int(btn.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_match_shows_end_screen_on_game_end_and_rematch_preserves_settings() -> void:
	var bus: Node = EventsScript.new()
	var match_node := MATCH_SCENE.instantiate() as Match
	match_node.events = bus
	match_node.auto_start = false
	match_node.auto_run = false
	match_node.with_hud = true
	match_node.human_team = -1
	match_node.quarter_length_override_sec = 30.0
	match_node.seed_value = 7
	var quit_calls := [0]
	match_node.quit_handler = func() -> void: quit_calls[0] += 1
	add_child(match_node)
	await get_tree().process_frame

	assert_object(match_node.end_screen).is_not_null()
	assert_bool(match_node.end_screen.visible).is_false()

	# Reach GAME_END and confirm the end-of-game screen opens with the final score.
	match_node.start()
	bus.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	assert_bool(match_node.end_screen.visible).is_true()
	assert_int(match_node.end_screen.model.score_0).is_equal(match_node.rules.get_score(0))
	assert_int(match_node.end_screen.model.score_1).is_equal(match_node.rules.get_score(1))
	assert_bool(match_node.end_screen.model.is_tie()).is_true()

	# Quit invokes quit_handler.
	match_node.end_screen.trigger_quit()
	assert_int(quit_calls[0]).is_equal(1)

	# Rematch replaces the match with a fresh instance using the same setup & settings.
	var reloaded := match_node.rematch()
	assert_object(reloaded).is_not_null()
	assert_bool(reloaded != match_node).is_true()
	assert_object(reloaded.setup).is_same(match_node.setup)
	assert_int(reloaded.human_team).is_equal(-1)
	assert_float(reloaded.quarter_length_override_sec).is_equal(30.0)
	assert_bool(reloaded.with_hud).is_true()
	assert_int(reloaded.seed_value).is_equal(8)
	assert_bool(reloaded.end_screen.visible).is_false()
	assert_int(reloaded.rules.get_score(0)).is_equal(0)
	assert_int(reloaded.rules.get_score(1)).is_equal(0)

	remove_child(reloaded)
	reloaded.free()
	if is_instance_valid(match_node):
		match_node.free()
	bus.free()
