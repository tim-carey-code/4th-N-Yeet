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
	assert_str(_screen.get_quit_button().text).is_equal("MAIN MENU")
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


func _sample_stats() -> MatchStats:
	var st := MatchStats.new()
	st.record(0, 0, MatchStats.PASS_ATT, 18)
	st.record(0, 0, MatchStats.PASS_COMP, 12)
	st.record(0, 0, MatchStats.PASS_YD, 156)
	st.record(0, 0, MatchStats.PASS_TD, 2)
	st.record(0, 0, MatchStats.PASS_INT, 1)
	st.record(0, 2, MatchStats.REC, 5)
	st.record(0, 2, MatchStats.REC_YD, 90)
	st.record(0, 2, MatchStats.REC_TD, 2)
	st.record(0, 2, MatchStats.WALL_CATCH, 1)
	st.record(0, 3, MatchStats.RUSH_ATT, 4)
	st.record(0, 3, MatchStats.RUSH_YD, 22)
	st.record(1, 1, MatchStats.TACKLE, 6)
	st.record(1, 1, MatchStats.SACK, 2)
	st.record(1, 4, MatchStats.INTERCEPTION)
	return st


func test_model_box_score_rows_and_player_of_the_game_text() -> void:
	var m := EndOfGameModel.new()
	m.set_result(14, 7)
	assert_bool(m.has_stats()).is_false()
	assert_array(m.get_stat_rows()).is_empty()
	m.set_stats(_sample_stats())
	assert_bool(m.has_stats()).is_true()
	var rows := m.get_stat_rows()
	assert_int(rows.size()).is_equal(6)
	assert_array(Array(rows[0])).is_equal(["TOTAL YARDS", "178", "0"])
	assert_str(rows[1][1]).is_equal("12/18 for 156 YD")
	assert_array(Array(rows[2])).is_equal(["RUSHING YARDS", "22", "0"])
	assert_array(Array(rows[3])).is_equal(["TACKLES", "0", "6"])
	assert_array(Array(rows[4])).is_equal(["SACKS", "0", "2"])
	assert_array(Array(rows[5])).is_equal(["TURNOVERS", "1", "0"])
	# Home won, so the pick comes from the home team: the receiver with two TDs.
	assert_str(m.get_potg_header()).is_equal("PLAYER OF THE GAME")
	assert_str(m.get_potg_name()).is_equal("HOME #3")
	assert_str(m.get_potg_detail()).is_equal("5 REC 90 YD  2 TD  1 WALL CATCH")
	# Without the receiver, the QB is the pick and his passing line shows.
	var qb_only := MatchStats.new()
	qb_only.record(0, 0, MatchStats.PASS_ATT, 18)
	qb_only.record(0, 0, MatchStats.PASS_COMP, 12)
	qb_only.record(0, 0, MatchStats.PASS_YD, 156)
	qb_only.record(0, 0, MatchStats.PASS_TD, 2)
	m.set_stats(qb_only)
	assert_str(m.get_potg_name()).is_equal("HOME #1")
	assert_str(m.get_potg_detail()).is_equal("12/18 PASS 156 YD  2 TD")
	for r in rows:
		for cell: String in r:
			assert_bool(cell.begins_with("HUD_")).is_false()


func test_screen_shows_box_score_and_player_of_the_game() -> void:
	_screen.show_result(14, 7, "", "", _sample_stats())
	await get_tree().process_frame
	assert_bool(_screen.get_stats_grid().visible).is_true()
	assert_bool(_screen.get_potg_box().visible).is_true()
	# Header row (3) plus 6 stat rows of 3 cells.
	assert_int(_screen.get_stats_grid().get_child_count()).is_equal(21)
	assert_str(_screen.get_potg_name_label().text).is_equal("HOME #3")
	assert_str(_screen.get_potg_detail_label().text).is_not_empty()
	assert_bool(_screen.get_rematch_button().has_focus()).is_true()
	# Showing a result again rebuilds the rows instead of adding more.
	_screen.show_result(14, 7, "", "", _sample_stats())
	assert_int(_screen.get_stats_grid().get_child_count()).is_equal(21)


func test_screen_hides_box_score_without_stats() -> void:
	_screen.show_result(14, 7)
	assert_bool(_screen.get_stats_grid().visible).is_false()
	assert_bool(_screen.get_potg_box().visible).is_false()
	_screen.show_result(14, 7, "", "", MatchStats.new())
	assert_bool(_screen.get_stats_grid().visible).is_false()


func test_box_score_fits_steam_deck_1280x800_and_1280x720() -> void:
	_screen.show_result(35, 28, "", "", _sample_stats())
	for height in [800.0, 720.0]:
		_screen.apply_sizes(height)
		var panel_size := _screen.get_panel().get_combined_minimum_size()
		assert_float(panel_size.x).is_less(1280.0)
		assert_float(panel_size.y).is_less(height)
	_screen.apply_sizes(800.0)
	for cell: Node in _screen.get_stats_grid().get_children():
		assert_int((cell as Label).get_theme_font_size(&"font_size")).is_greater_equal(9)
	for lbl: Label in [_screen.get_potg_name_label(), _screen.get_potg_detail_label()]:
		assert_int(lbl.get_theme_font_size(&"font_size")).is_greater_equal(9)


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
	match_node.main_menu_handler = func() -> void: quit_calls[0] += 1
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

	# Main Menu invokes main_menu_handler.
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


func _sample_drives(count: int) -> Array[Dictionary]:
	var log := DriveLog.new()
	for i in count:
		log.start_drive(i % 2, 10.0 + i, 1, 80.0)
		log.record_play(1, 15.0, "Sweep", 12.0, 63.0)
		log.finish_drive(DriveLog.Result.TOUCHDOWN if i % 2 == 0 else DriveLog.Result.INTERCEPTION)
	return log.drives_snapshot()


func test_model_formats_earned_badges_and_drives_in_order() -> void:
	var m := EndOfGameModel.new()
	m.set_result(21, 0, "BANDITS", "WRECKERS")
	m.set_stats(_sample_stats())
	m.set_drives(_sample_drives(2))
	assert_array(Array(m.get_badge_rows())).contains_exactly([
		"BANDITS — SHUTOUT", "BANDITS #1 — CENTURY PASSER",
	])
	var drives := m.get_drive_rows()
	assert_str(drives[0]).contains("#1  BANDITS").contains("own 10 yd").contains("1:03").contains("1 play, 12 yd, TD")
	assert_str(drives[1]).contains("#2  WRECKERS").contains("own 11 yd").contains("INT")


func test_recap_sections_hide_independently_and_refresh_on_language_change() -> void:
	_screen.show_result(7, 7, "", "", null, _sample_drives(1))
	var badges := _screen.find_child("MilestoneBadges", true, false) as VBoxContainer
	var chart := _screen.find_child("DriveChart", true, false) as VBoxContainer
	assert_bool(badges.visible).is_false()
	assert_bool(chart.visible).is_true()
	_screen.show_result(7, 0, "", "", _sample_stats(), _sample_drives(1))
	var translation := Translation.new()
	translation.locale = "fr"
	translation.add_message(&"HUD_RECAP_BADGES", &"RÉCOMPENSES")
	translation.add_message(&"HUD_RECAP_DRIVES", &"SÉRIES")
	translation.add_message(&"HUD_DRIVE_RES_TD", &"ESSAI")
	TranslationServer.add_translation(translation)
	TranslationServer.set_locale("fr")
	await get_tree().process_frame
	assert_str((badges.get_child(0) as Label).text).is_equal("RÉCOMPENSES")
	assert_str((chart.get_child(0) as Label).text).is_equal("SÉRIES")
	assert_str((chart.get_child(1) as Label).text).contains("ESSAI")
	TranslationServer.set_locale("en")
	TranslationServer.remove_translation(translation)

	_screen.show_result(7, 0, "", "", _sample_stats())
	assert_bool(badges.visible).is_true()
	assert_bool(chart.visible).is_false()
	_screen.show_result(0, 0)
	assert_bool(badges.visible).is_false()
	assert_bool(chart.visible).is_false()


func test_long_recap_is_controller_scrollable_with_franchise_quit_in_view() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child(viewport)
	_screen.free()
	_screen = END_SCREEN_SCENE.instantiate() as EndOfGameScreen
	viewport.add_child(_screen)
	_screen.set_rematch_allowed(false)
	_screen.show_result(28, 0, "", "", _sample_stats(), _sample_drives(30))
	await get_tree().process_frame
	await get_tree().process_frame

	var scroll := _screen.find_child("DetailsScroll", true, false) as ScrollContainer
	var quit := _screen.get_quit_button()
	assert_bool(quit.has_focus()).is_true()
	assert_bool(_screen.get_rematch_button().visible).is_false()
	assert_object(quit.get_node(quit.get_focus_neighbor(SIDE_TOP))).is_same(scroll)
	assert_bool(scroll.get_v_scroll_bar().visible).is_true()
	for height in [800, 720]:
		viewport.size = Vector2i(1280, height)
		await get_tree().process_frame
		await get_tree().process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
		assert_bool(bounds.encloses(_screen.get_panel().get_global_rect())).is_true()
		assert_bool(bounds.encloses(quit.get_global_rect())).is_true()
		assert_bool(bounds.encloses(_screen.get_score_label().get_global_rect())).is_true()
		for row: Label in _screen.find_child("DriveChart", true, false).get_children():
			assert_int(row.get_theme_font_size(&"font_size")).is_greater_equal(9)

	var up := InputEventAction.new()
	up.action = &"ui_up"
	up.pressed = true
	viewport.push_input(up)
	assert_bool(scroll.has_focus()).is_true()
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	viewport.push_input(down)
	assert_int(scroll.scroll_vertical).is_greater(0)
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	viewport.push_input(back)
	assert_bool(quit.has_focus()).is_true()
	_screen.reparent(self)
	viewport.free()


## Molten Steel (#796): chrome headline, scoreboard face for the score, and a
## bottom prompt bar.
func test_molten_steel_type_and_prompt_bar() -> void:
	_screen.show_result(21, 17)
	assert_str(String(_screen.get_headline_label().theme_type_variation)).is_equal(String(MoltenSteel.HEADLINE))
	assert_str(String(_screen.get_score_label().theme_type_variation)).is_equal(String(MoltenSteel.SCORE))
	assert_array(Array(_screen.get_prompt_bar().get_texts())).contains_exactly(["SELECT"])
