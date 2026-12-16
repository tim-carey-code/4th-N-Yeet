# Tests for scenes/match/hud/scoreboard.gd (issue #27, redesigned in #528).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const BANDITS := preload("res://data/teams/team_bandits.tres")
const WRECKERS := preload("res://data/teams/team_wreckers.tres")
const TEAM_COBRAS := preload("res://data/teams/team_cobras.tres")

var _bus: Node
var _clock: MatchClock
var _board: Scoreboard


func before_test() -> void:
	TranslationServer.set_locale("en")
	_bus = EventsScript.new()
	_clock = MatchClock.new()
	_clock.events = _bus
	_clock.auto_advance = false
	add_child(_clock)
	_board = (load("res://scenes/match/hud/scoreboard.tscn") as PackedScene).instantiate()
	_board.events = _bus
	_board.clock = _clock
	add_child(_board)
	_board.set_process(false)


func after_test() -> void:
	for n: Node in [_board, _clock]:
		if is_instance_valid(n):
			remove_child(n)
			n.free()
	_bus.free()


func _text(label_name: StringName) -> String:
	return _board.get_label(label_name).text


func _phase(p: int) -> void:
	_bus.match_phase_changed.emit(p, Phase.NONE, false)


func test_hidden_before_the_match() -> void:
	assert_bool(_board.is_bar_shown()).is_false()
	assert_bool(_board.is_details_shown()).is_false()


func test_bar_always_shows_but_details_only_between_plays() -> void:
	# Live play and the whistle after it are the small score bug (#790).
	for p in [Phase.PLAY_CALL, Phase.PRE_SNAP, Phase.QUARTER_END, Phase.GAME_END]:
		_phase(p)
		assert_bool(_board.is_bar_shown()).is_true()
		assert_bool(_board.is_details_shown()).is_true()
		assert_bool(_board.is_compact()).is_false()
	for p in [Phase.LIVE, Phase.WHISTLE]:
		_phase(p)
		assert_bool(_board.is_bar_shown()).is_true()
		assert_bool(_board.is_details_shown()).is_false()
		assert_bool(_board.is_compact()).is_true()


func test_live_play_shrinks_the_board_to_a_small_bug_top_left() -> void:
	_board.size = Vector2(1280.0, 800.0)
	_board.on_scored(0, 0, 0, 14, 10)
	_bus.yeet_meter_awarded.emit(0, &"wall_slam", 10.0, true)
	_phase(Phase.PLAY_CALL)
	_board.apply_sizes(800.0)
	var full_font := _board.get_label(&"home_score").get_theme_font_size(&"font_size")
	var full_w := (_board.get_node(^"Stack/Bar") as Control).get_combined_minimum_size().x
	assert_bool(_board.get_label(&"home_style").visible).is_true()
	_phase(Phase.LIVE)
	var stack := _board.get_node(^"Stack") as Control
	assert_int(_board.get_label(&"home_score").get_theme_font_size(&"font_size")).is_less(full_font)
	assert_float((_board.get_node(^"Stack/Bar") as Control).get_combined_minimum_size().x).is_less(full_w)
	assert_float(stack.position.x).is_less(1280.0 * 0.1)
	assert_bool(_board.get_label(&"home_style").visible).is_false()
	assert_str(_text(&"home_score")).is_equal("14")
	# Still readable on a Deck.
	for label_name: StringName in [&"home_score", &"quarter", &"game_clock", &"down_distance"]:
		assert_int(_board.get_label(label_name).get_theme_font_size(&"font_size")).is_greater_equal(9)
	_phase(Phase.PLAY_CALL)
	assert_int(_board.get_label(&"home_score").get_theme_font_size(&"font_size")).is_equal(full_font)
	assert_bool(_board.get_label(&"home_style").visible).is_true()


func test_clocks_quarter_and_timeouts_come_from_the_match_clock() -> void:
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, false)
	_board.poll_clock()
	assert_str(_text(&"quarter")).is_equal("1st")
	assert_str(_text(&"game_clock")).is_equal(HudFormat.clock_text(_clock.get_game_clock_sec()))
	assert_str(_text(&"play_clock")).is_equal(HudFormat.play_clock_text(_clock.get_play_clock_sec()))
	var t := _clock.rules.timeouts_per_half
	assert_str(_text(&"timeouts")).is_equal("TIMEOUTS %d-%d" % [t, t])
	_clock.advance(3.0)
	_board.poll_clock()
	assert_str(_text(&"play_clock")).is_equal(HudFormat.play_clock_text(_clock.get_play_clock_sec()))


func test_timeout_used_updates_the_board() -> void:
	_board.model.set_timeouts(0, 3)
	_board.model.set_timeouts(1, 3)
	_bus.match_timeout_used.emit(1, 2)
	assert_str(_text(&"timeouts")).is_equal("TIMEOUTS 3-2")


func test_play_clock_warning_color() -> void:
	var t: HudTuning = _board.tuning
	var pc := _board.get_label(&"play_clock")
	_phase(Phase.PRE_SNAP)
	_board.model.set_clocks(1, 120.0, t.play_clock_warning_sec + 3.0)
	assert_object(pc.get_theme_color(&"font_color")).is_equal(t.play_clock_color)
	assert_float(pc.get_theme_color(&"font_shadow_color").a).is_equal(0.0)
	_board.model.set_clocks(1, 120.0, t.play_clock_warning_sec)
	assert_object(pc.get_theme_color(&"font_color")).is_equal(t.warning_color)
	# Hotter under the warning time: a molten glow round the digits.
	assert_float(pc.get_theme_color(&"font_shadow_color").a).is_greater(0.0)
	# Not running (after the whistle): no warning even at a low value.
	_phase(Phase.WHISTLE)
	assert_object(pc.get_theme_color(&"font_color")).is_equal(t.play_clock_color)


## Molten Steel score bug (#796): each team's plate carries its team colour as a
## stripe, the board uses the theme's scoreboard face, and the panels are steel plates.
func test_score_bug_is_molten_steel() -> void:
	var teams: Array[TeamUniforms] = [WRECKERS, BANDITS]
	_board.set_teams(teams)
	assert_object(_board.team_stripe_color(0)).is_equal(WRECKERS.home.secondary)
	assert_object(_board.team_stripe_color(1)).is_equal(BANDITS.home.secondary)
	for label_name: StringName in [&"home_score", &"away_score", &"game_clock", &"down_distance", &"play_clock"]:
		assert_str(String(_board.get_label(label_name).theme_type_variation)).is_equal(String(MoltenSteel.SCORE))
	assert_object(_board.get_team_plate(0).get_theme_stylebox(&"panel")).is_instanceof(SteelPlateStyle)
	assert_object((_board.get_node(^"Stack/Details") as PanelContainer).get_theme_stylebox(&"panel")).is_instanceof(SteelPlateStyle)
	# No teams: the fallback stripes still tell the two plates apart.
	var none: Array[TeamUniforms] = []
	_board.set_teams(none)
	assert_object(_board.team_stripe_color(0)).is_not_equal(_board.team_stripe_color(1))


func test_scores_and_downs() -> void:
	assert_bool(_board.get_label(&"down_distance").visible).is_false()
	_board.on_scored(1, 0, 7, 0, 7)
	assert_str(_text(&"home_score")).is_equal("0")
	assert_str(_text(&"away_score")).is_equal("7")
	_board.on_downs_changed(0, 3, 13.0, 20.0)
	assert_str(_text(&"down_distance")).is_equal("3rd & 7")
	assert_str(_text(&"ball_on")).is_equal("BALL ON OWN 13")
	assert_bool(_board.get_label(&"down_distance").visible).is_true()


func test_rules_signals_update_the_board() -> void:
	_bus.match_scored.emit(0, 0, 7, 7, 0)
	assert_str(_text(&"home_score")).is_equal("7")
	assert_str(_text(&"away_score")).is_equal("0")
	_bus.match_scored.emit(1, 0, 3, 7, 3)
	assert_str(_text(&"away_score")).is_equal("3")
	_bus.match_downs_changed.emit(1, 2, 30.0, 35.0)
	assert_str(_text(&"down_distance")).is_equal("2nd & 5")
	_bus.match_downs_changed.emit(0, 1, 40.0, 50.0)
	assert_str(_text(&"down_distance")).is_equal("1st & Goal")


func test_board_stops_listening_when_it_leaves_the_tree() -> void:
	remove_child(_board)
	assert_bool(_bus.match_scored.is_connected(_board.on_scored)).is_false()
	assert_bool(_bus.match_downs_changed.is_connected(_board.on_downs_changed)).is_false()
	_bus.match_scored.emit(0, 0, 7, 21, 0)
	assert_str(_text(&"home_score")).is_equal("0")
	add_child(_board)
	_bus.match_scored.emit(0, 0, 7, 21, 0)
	assert_str(_text(&"home_score")).is_equal("21")


func test_every_label_text_is_translated() -> void:
	_board.on_downs_changed(0, 1, 30.0, 40.0)
	_board.poll_clock()
	for label_name: StringName in [&"quarter", &"play_clock_title", &"down_distance", &"ball_on",
			&"timeouts"]:
		assert_bool(_text(label_name).contains("HUD_")).override_failure_message(_text(label_name)).is_false()
	for team in 2:
		assert_bool(_board.get_badge(team).tag_text().contains("HUD_")).is_false()


func test_tuning_validates() -> void:
	var t: HudTuning = load("res://data/ui/hud_tuning.tres")
	assert_array(Array(t.validate())).is_empty()
	# One shape and color for every pass button.
	var passes := 0
	while InputMap.has_action(StringName("pass_%d" % (passes + 1))):
		passes += 1
	assert_int(t.icon_shapes.size()).is_greater_equal(passes)
	assert_int(t.icon_colors.size()).is_greater_equal(passes)
	var bad: HudTuning = t.duplicate()
	bad.icon_shapes = PackedInt32Array([0, 0, 9])
	assert_int(bad.validate().size()).is_equal(2)



func test_try_shows_try_instead_of_the_old_down() -> void:
	_board.on_downs_changed(0, 2, 70.0, 80.0)
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.WHISTLE, true)
	assert_str(_text(&"down_distance")).is_equal("TRY")
	assert_bool(_board.get_label(&"down_distance").visible).is_true()
	assert_bool(_board.get_label(&"ball_on").visible).is_false()
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.WHISTLE, false)
	assert_str(_text(&"down_distance")).is_equal("2nd & Goal")


func test_board_fits_a_steam_deck_screen() -> void:
	# Widest likely values at 1280x800.
	_phase(Phase.PLAY_CALL)
	_board.on_scored(0, 0, 0, 99, 99)
	_board.on_downs_changed(0, 4, 40.0, 50.0)
	_board.model.set_timeouts(0, 3)
	_board.model.set_timeouts(1, 3)
	_board.model.set_clocks(5, 900.0, 40.0)
	_bus.yeet_meter_awarded.emit(0, &"wall_slam", 9999.0, true)
	_bus.yeet_meter_awarded.emit(1, &"wall_slam", 9999.0, true)
	_board.apply_sizes(800.0)
	var width := (_board.get_node(^"Stack/Bar") as Control).get_combined_minimum_size().x
	assert_float(width).is_less(1280.0 * 0.9)
	assert_float((_board.get_node(^"Stack/Details") as Control).get_combined_minimum_size().x).is_less(1280.0 * 0.9)
	_board.apply_sizes(1080.0)
	assert_float((_board.get_node(^"Stack/Bar") as Control).get_combined_minimum_size().x).is_less(1920.0 * 0.9)


func test_style_totals_are_hidden_until_a_team_has_points() -> void:
	_phase(Phase.PLAY_CALL)
	assert_bool(_board.get_label(&"home_style").visible).is_false()
	assert_bool(_board.get_label(&"away_style").visible).is_false()
	_bus.yeet_meter_awarded.emit(0, &"wall_slam", 0.0, true)
	_bus.yeet_meter_awarded.emit(1, &"wall_slam", -5.0, true)
	assert_bool(_board.get_label(&"home_style").visible).is_false()
	assert_bool(_board.get_label(&"away_style").visible).is_false()


func test_style_total_shows_under_the_team_that_earned_it() -> void:
	_phase(Phase.PLAY_CALL)
	_bus.yeet_meter_awarded.emit(0, &"wall_slam", 12.0, true)
	var points := 12.0 * _board.style_tuning.display_points_per_point
	assert_bool(_board.get_label(&"home_style").visible).is_true()
	assert_str(_text(&"home_style")).is_equal("STYLE %s" % StyleTicker.format_points(points))
	assert_bool(_board.get_label(&"away_style").visible).is_false()
	_bus.yeet_meter_awarded.emit(1, &"big_hit", 5.0, false)
	assert_bool(_board.get_label(&"away_style").visible).is_true()
	assert_str(_text(&"away_style")).is_equal("STYLE %s" % StyleTicker.format_points(
		5.0 * _board.style_tuning.display_points_per_point))


func test_style_totals_add_up_with_thousands_separators() -> void:
	_phase(Phase.PLAY_CALL)
	var k := _board.style_tuning.display_points_per_point
	_bus.yeet_meter_awarded.emit(0, &"lateral", 6.0, true)
	_bus.yeet_meter_awarded.emit(0, &"wall_catch", 7.0, true)
	assert_str(_text(&"home_style")).is_equal("STYLE %s" % StyleTicker.format_points(13.0 * k))
	_bus.yeet_meter_awarded.emit(0, &"wall_slam", 100.0, true)
	assert_str(_text(&"home_style")).is_equal("STYLE %s" % StyleTicker.format_points(113.0 * k))
	assert_str(_text(&"home_style")).contains(",")


func _rules() -> MatchRules:
	var r := MatchRules.new()
	r.events = _bus
	add_child(r)
	_board.rules = r
	return r


func test_timed_game_shows_the_clock_and_the_quarter() -> void:
	var r := _rules()
	_phase(Phase.PLAY_CALL)
	_board.poll_clock()
	assert_bool(_board.get_label(&"game_clock").visible).is_true()
	assert_str(_text(&"quarter")).is_equal("1st")
	remove_child(r)
	r.free()


func test_first_to_hides_the_game_clock_and_shows_the_target() -> void:
	var r := _rules()
	r.game_length = RulesConfig.GameLength.FIRST_TO
	r.first_to_points = 28
	_phase(Phase.PLAY_CALL)
	_board.poll_clock()
	assert_bool(_board.get_label(&"game_clock").visible).is_false()
	assert_str(_text(&"quarter")).is_equal("FIRST TO 28")
	remove_child(r)
	r.free()


func test_overtime_says_ot_and_hides_the_game_clock() -> void:
	var r := _rules()
	_phase(Phase.PLAY_CALL)  # the rules also hear the phase, so set overtime after it
	r._in_overtime = true
	_board.poll_clock()
	assert_str(_text(&"quarter")).is_equal("OT")
	assert_bool(_board.get_label(&"game_clock").visible).is_false()
	remove_child(r)
	r.free()


func test_without_teams_the_badges_say_home_and_away() -> void:
	assert_str(_board.get_badge(0).tag_text()).is_equal("HOME")
	assert_str(_board.get_badge(1).tag_text()).is_equal("AWAY")
	assert_bool(_board.get_badge(0).shows_logo()).is_false()


func test_teams_with_logos_show_their_logos() -> void:
	var teams: Array[TeamUniforms] = [BANDITS, WRECKERS]
	_board.set_teams(teams)
	assert_bool(_board.get_badge(0).shows_logo()).is_true()
	assert_bool(_board.get_badge(1).shows_logo()).is_true()
	assert_str(_board.get_badge(0).tag_text()).is_empty()


func test_a_team_without_a_logo_shows_its_tag_in_its_colour() -> void:
	var teams: Array[TeamUniforms] = [TEAM_COBRAS, WRECKERS]
	_board.set_teams(teams)
	var badge := _board.get_badge(0)
	assert_bool(badge.shows_logo()).is_false()
	assert_str(badge.tag_text()).is_equal(TEAM_COBRAS.abbreviation)
	assert_object(badge.plate_color()).is_equal(TEAM_COBRAS.home.primary)
	assert_bool(_board.get_badge(1).shows_logo()).is_true()


func test_both_logo_files_load_and_are_transparent() -> void:
	for team: TeamUniforms in [BANDITS, WRECKERS]:
		assert_object(team.logo).is_not_null()
		var img := team.logo.get_image()
		assert_int(img.get_pixel(0, 0).a8).is_equal(0)
		assert_int(img.get_width()).is_equal(256)


func test_bar_stays_up_during_live_play_with_the_live_score() -> void:
	_phase(Phase.LIVE)
	_board.on_scored(0, 0, 7, 14, 3)
	assert_bool(_board.is_bar_shown()).is_true()
	assert_str(_text(&"home_score")).is_equal("14")
	assert_str(_text(&"away_score")).is_equal("3")
