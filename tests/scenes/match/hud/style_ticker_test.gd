# Tests for scenes/match/hud/style_ticker.gd and style_ticker_tuning.gd (issue #515).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/ui/style_ticker_tuning.tres"

var _bus: Node
var _gauge: YeetMeterGauge
var _ticker: StyleTicker
var _tuning: StyleTickerTuning


func before_test() -> void:
	TranslationServer.set_locale("en")
	_bus = EventsScript.new()
	_gauge = YeetMeterGauge.new()
	_gauge.events = _bus
	add_child(_gauge)
	_ticker = StyleTicker.new()
	_ticker.events = _bus
	_ticker.gauge = _gauge
	add_child(_ticker)
	_tuning = _ticker.tuning


func after_test() -> void:
	for n: Node in [_ticker, _gauge]:
		if is_instance_valid(n):
			remove_child(n)
			n.free()
	_bus.free()


func _award(kind: StringName, amount := 30.0, style := false, team := 0) -> void:
	_bus.yeet_meter_awarded.emit(team, kind, amount, style)


func _run(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		_ticker.step(0.05)


func test_shipped_tuning_validates_and_bad_values_are_reported() -> void:
	var t := load(TUNING_PATH) as StyleTickerTuning
	assert_array(Array(t.validate())).is_empty()
	assert_bool(StyleTickerTuning.new().validate().is_empty()).is_false()
	var bad := t.duplicate() as StyleTickerTuning
	bad.max_rows = 0
	bad.fly_s = -1.0
	assert_int(bad.validate().size()).is_equal(2)


func test_an_award_pops_a_row_with_the_trick_name_and_points() -> void:
	_award(&"touchdown", 30.0)
	assert_int(_ticker.row_count()).is_equal(1)
	assert_str(_ticker.row_label(0).text).is_equal("Touchdown!  +3,000")
	assert_int(_ticker.row_phase(0)).is_equal(StyleTicker.RowPhase.POP)
	assert_float(_ticker.row_label(0).modulate.a).is_equal(0.0)
	_run(_tuning.pop_in_s + 0.05)
	assert_float(_ticker.row_label(0).modulate.a).is_equal_approx(1.0, 0.001)
	assert_int(_ticker.row_phase(0)).is_equal(StyleTicker.RowPhase.HOLD)


func test_the_same_trick_again_grows_the_same_row() -> void:
	_award(&"style_run", 2.0, true)
	_run(0.3)
	_award(&"style_run", 3.0, true)
	assert_int(_ticker.row_count()).is_equal(1)
	assert_float(_ticker.row_points(0)).is_equal_approx(500.0, 0.01)
	assert_str(_ticker.row_label(0).text).is_equal("Style Run!  +500")


func test_a_repeat_while_holding_restarts_the_hold() -> void:
	_award(&"big_hit", 20.0)
	_run(_tuning.pop_in_s + _tuning.hold_s - 0.2)
	_award(&"big_hit", 20.0)
	_run(0.5)
	assert_int(_ticker.row_phase(0)).is_equal(StyleTicker.RowPhase.HOLD)


func test_other_tricks_get_their_own_rows_and_the_total_adds_up() -> void:
	_award(&"wall_slam", 15.0, true)
	_award(&"big_hit", 20.0)
	assert_int(_ticker.row_count()).is_equal(2)
	assert_float(_ticker.total_points()).is_equal_approx(3500.0, 0.01)
	assert_str(_ticker.total_text()).is_equal("STYLE 3,500")


func test_only_the_shown_teams_awards_appear() -> void:
	_award(&"touchdown", 30.0, false, 1)
	assert_int(_ticker.row_count()).is_equal(0)
	assert_float(_ticker.total_points()).is_equal(0.0)
	_ticker.team = 1
	_award(&"touchdown", 30.0, false, 1)
	assert_int(_ticker.row_count()).is_equal(1)


func test_a_full_ticker_sends_its_oldest_row_away_at_once() -> void:
	for kind in [&"touchdown", &"big_hit", &"sack", &"taunt"]:
		_award(kind, 10.0)
	assert_int(_ticker.row_count()).is_equal(4)
	assert_int(_ticker.row_phase(0)).is_equal(StyleTicker.RowPhase.FLY)
	assert_int(_ticker.row_phase(1)).is_not_equal(StyleTicker.RowPhase.FLY)


func test_a_row_flies_off_after_its_hold_and_is_gone_after_the_fly_time() -> void:
	_award(&"touchdown", 30.0)
	_run(_tuning.pop_in_s + _tuning.hold_s + 0.1)
	assert_int(_ticker.row_phase(0)).is_equal(StyleTicker.RowPhase.FLY)
	assert_float(_ticker.row_label(0).modulate.a).is_less(1.0)
	_run(_tuning.fly_s + 0.1)
	assert_int(_ticker.row_count()).is_equal(0)


func test_the_yeet_bar_fills_only_when_the_row_lands() -> void:
	_bus.yeet_meter_changed.emit(0, 0.3, false)
	_award(&"big_hit", 20.0)
	_bus.yeet_meter_changed.emit(0, 0.5, false)
	assert_str(_gauge.get_status(0)).is_equal("30%")
	_run(_tuning.pop_in_s + _tuning.hold_s + _tuning.fly_s * 0.5)
	assert_str(_gauge.get_status(0)).is_equal("30%")
	_run(_tuning.fly_s * 0.6)
	assert_int(_ticker.row_count()).is_equal(0)
	assert_str(_gauge.get_status(0)).is_equal("50%")
	assert_float(_gauge.pending_fraction(0)).is_equal_approx(0.0, 0.0001)


func test_leaving_the_tree_gives_held_points_back() -> void:
	_bus.yeet_meter_changed.emit(0, 0.5, false)
	_award(&"big_hit", 20.0)
	assert_str(_gauge.get_status(0)).is_equal("30%")
	remove_child(_ticker)
	assert_str(_gauge.get_status(0)).is_equal("50%")
	add_child(_ticker)


func test_stops_listening_when_it_leaves_the_tree() -> void:
	remove_child(_ticker)
	assert_bool(_bus.yeet_meter_awarded.is_connected(_ticker.on_awarded)).is_false()
	add_child(_ticker)
	assert_bool(_bus.yeet_meter_awarded.is_connected(_ticker.on_awarded)).is_true()


func test_unknown_kinds_say_style_and_every_known_kind_has_a_name() -> void:
	_award(&"made_up_trick", 5.0)
	assert_str(_ticker.row_label(0).text).starts_with("Style!")
	for kind in YeetMeter.EVENT_KINDS.values() + MatchYeetMeter.AWARD_KINDS.values():
		var key := "HUD_STYLE_%s" % String(kind).to_upper()
		assert_str(tr(key)).override_failure_message(key).is_not_equal(key)


func test_points_are_formatted_with_thousands_separators() -> void:
	assert_str(StyleTicker.format_points(0.0)).is_equal("0")
	assert_str(StyleTicker.format_points(999.4)).is_equal("999")
	assert_str(StyleTicker.format_points(3000.0)).is_equal("3,000")
	assert_str(StyleTicker.format_points(1234567.0)).is_equal("1,234,567")


func test_text_fits_a_steam_deck_screen() -> void:
	_award(&"hurdle_or_truck", 30.0, true)
	_ticker.apply_sizes(800.0)
	assert_float(_ticker.row_label(0).get_minimum_size().x).is_less(1280.0 * 0.4)


func test_live_play_keeps_the_ticker_quiet_and_fills_the_bar_at_once() -> void:
	# #790: the callouts near the play show the trick; no rows top left during a play.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	assert_bool(_ticker.is_quiet()).is_true()
	_bus.yeet_meter_awarded.emit(0, &"wall_juke", 5.0, true)
	assert_int(_ticker.row_count()).is_equal(0)
	assert_float(_ticker.total_points()).is_equal(500.0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_bool(_ticker.is_quiet()).is_false()
	_bus.yeet_meter_awarded.emit(0, &"wall_juke", 5.0, true)
	assert_int(_ticker.row_count()).is_equal(1)
