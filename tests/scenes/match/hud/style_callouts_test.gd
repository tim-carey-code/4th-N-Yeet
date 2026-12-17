# Tests for scenes/match/hud/style_callouts.gd and StyleCalloutTuning (issue #790).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/ui/style_callout_tuning.tres"
const Phase := MatchStateMachine.Phase
const Tier := StyleCallouts.Tier

var _bus: Node
var _call: StyleCallouts
var _shown: Array = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	_bus = EventsScript.new()
	_call = StyleCallouts.new()
	_call.events = _bus
	_call.play_sounds = false
	_call.tuning = (load(TUNING_PATH) as StyleCalloutTuning).duplicate()
	add_child(_call)
	_call.set_process(false)
	_call.apply_sizes(800.0)
	_shown = []
	_call.callout_shown.connect(func(text: String, tier: int, cue: StringName) -> void:
		_shown.append([text, tier, cue]))


func after_test() -> void:
	remove_child(_call)
	_call.free()
	_bus.free()


func _style(text := "JUKE!", team := 0) -> void:
	_call.show_callout(text, null, Tier.STYLE, Color.WHITE, team)


func test_shipped_tuning_validates_and_bad_values_are_reported() -> void:
	var t := load(TUNING_PATH) as StyleCalloutTuning
	assert_array(Array(t.validate())).is_empty()
	var bad := t.duplicate() as StyleCalloutTuning
	bad.big_font_px = 0
	bad.punch_from_scale = 0.5
	bad.lowest_frac = 2.0
	assert_int(bad.validate().size()).is_equal(3)


func test_a_style_move_stamps_a_callout_that_punches_in_and_fades_out() -> void:
	_style()
	assert_int(_call.active_count()).is_equal(1)
	assert_str(_call.callout_text(0)).is_equal("JUKE!")
	var box := _call.callout_box(0)
	assert_float(box.scale.x).is_greater(2.0)
	_call.step(_call.tuning.punch_s)
	assert_float(box.scale.x).is_equal_approx(1.0, 0.01)
	assert_float(box.modulate.a).is_equal_approx(1.0, 0.001)
	_call.step(_call.tuning.style_hold_s + _call.tuning.out_s * 0.5)
	assert_float(box.modulate.a).is_less(1.0)
	_call.step(_call.tuning.out_s)
	assert_int(_call.active_count()).is_equal(0)


func test_the_slash_cuts_across_then_burns_out() -> void:
	_style()
	var slash := _call.callout_box(0).get_node(^"Slash") as Polygon2D
	assert_float(slash.scale.x).is_less(0.01)
	_call.step(_call.tuning.slash_s)
	assert_float(slash.scale.x).is_equal_approx(1.0, 0.001)
	_call.step(_call.tuning.slash_fade_s)
	assert_float(slash.modulate.a).is_equal_approx(0.0, 0.001)


func test_big_moments_are_at_least_three_times_the_old_popup_size() -> void:
	# The old 3D popups (#339) drew about 0.5 m tall from 12-20 m away: 20-25 px at 800 p.
	_call.show_callout("SACK!", null, Tier.BIG, Color.RED, 1)
	var label := _call.callout_label(0)
	assert_int(label.get_theme_font_size(&"font_size")).is_greater_equal(75)
	assert_int(_call.callout_tier(0)).is_equal(Tier.BIG)
	assert_int(_call.tuning.big_font_px).is_greater(_call.tuning.style_font_px)


func test_big_moments_last_longer_than_style_moves() -> void:
	_call.show_callout("SACK!", null, Tier.BIG, Color.RED, 1)
	_style("SPIN!", 0)
	_call.step(_call.tuning.punch_s + _call.tuning.style_hold_s + _call.tuning.out_s + 0.01)
	assert_int(_call.active_count()).is_equal(1)
	assert_str(_call.callout_text(0)).is_equal("SACK!")


func test_each_tier_asks_for_its_sound_cue() -> void:
	_style()
	_call.show_callout("PICKED!", null, Tier.BIG, Color.ORANGE, 1)
	assert_array(_shown).has_size(2)
	assert_str(String(_shown[0][2])).is_equal(String(_call.tuning.style_cue))
	assert_str(String(_shown[1][2])).is_equal(String(_call.tuning.big_cue))
	assert_str(String(_call.tuning.big_cue)).is_not_empty()


func test_an_award_puts_its_points_on_the_teams_callout() -> void:
	_style("JUKE!", 0)
	_bus.yeet_meter_awarded.emit(0, &"move_beat_tackle", 7.5, true)
	assert_str(_call.callout_points_text(0)).is_equal("+750 STYLE")
	_bus.yeet_meter_awarded.emit(0, &"move_beat_tackle", 2.5, true)
	assert_str(_call.callout_points_text(0)).is_equal("+1,000 STYLE")


func test_an_award_that_arrives_first_waits_for_the_callout() -> void:
	_bus.yeet_meter_awarded.emit(0, &"move_beat_tackle", 7.5, true)
	assert_int(_call.active_count()).is_equal(0)
	_call.step(_call.tuning.merge_window_s * 0.5)
	_style("SPIN!", 0)
	assert_int(_call.active_count()).is_equal(1)
	assert_str(_call.callout_points_text(0)).is_equal("+750 STYLE")
	_call.step(_call.tuning.merge_window_s)
	assert_int(_call.active_count()).is_equal(1)


func test_a_style_award_without_a_move_gets_its_own_callout() -> void:
	_bus.yeet_meter_awarded.emit(1, &"lateral", 5.0, true)
	_call.step(_call.tuning.merge_window_s)
	assert_int(_call.active_count()).is_equal(1)
	assert_str(_call.callout_text(0)).is_equal("LATERAL!")
	assert_str(_call.callout_points_text(0)).is_equal("+500 STYLE")


func test_quiet_and_plain_awards_never_make_their_own_callout() -> void:
	_bus.yeet_meter_awarded.emit(0, &"style_run", 0.2, true)
	_bus.yeet_meter_awarded.emit(0, &"touchdown", 30.0, false)
	_call.step(_call.tuning.merge_window_s)
	assert_int(_call.active_count()).is_equal(0)


func test_chained_style_moves_count_up_with_the_meter_multiplier() -> void:
	_style("JUKE!", 0)
	assert_str(_call.callout_chain_text(0)).is_empty()
	_call.step(0.5)
	_style("SPIN!", 0)
	assert_int(_call.chain_count(0)).is_equal(2)
	var two := _call.chain_multiplier(2)
	assert_float(two).is_greater(1.0)
	assert_str(_call.callout_chain_text(1)).contains("x2")
	assert_str(_call.callout_chain_text(1)).contains("x%s" % StyleCallouts._mult_text(two))
	assert_str(String(_shown[1][2])).is_equal(String(_call.tuning.chain_cue))
	_call.step(0.5)
	_style("HURDLE!", 0)
	assert_int(_call.chain_count(0)).is_equal(3)
	assert_str(_call.callout_chain_text(_call.active_count() - 1)).contains("x3")


func test_the_chain_breaks_after_its_window_and_on_a_new_play() -> void:
	_style("JUKE!", 0)
	_call.step(_call.tuning.chain_window_s + 0.1)
	assert_int(_call.chain_count(0)).is_equal(0)
	_style("SPIN!", 0)
	assert_int(_call.chain_count(0)).is_equal(1)
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.WHISTLE, false)
	assert_int(_call.chain_count(0)).is_equal(0)
	assert_int(_call.active_count()).is_equal(0)


func test_teams_chain_on_their_own() -> void:
	_style("JUKE!", 0)
	_style("SPIN!", 1)
	assert_int(_call.chain_count(0)).is_equal(1)
	assert_int(_call.chain_count(1)).is_equal(1)


func test_a_full_screen_ends_the_oldest_callout() -> void:
	for i in _call.tuning.max_active + 2:
		_style("MOVE %d" % i, -1)
	assert_int(_call.active_count()).is_equal(_call.tuning.max_active)
	assert_str(_call.callout_text(_call.active_count() - 1)).is_equal("MOVE %d" % (_call.tuning.max_active + 1))


func test_callouts_stay_on_a_steam_deck_screen_under_the_score_bug() -> void:
	_call.show_callout("STIFF ARM!", null, Tier.BIG, Color.RED, 0)
	_call.step(_call.tuning.punch_s)
	var box := _call.callout_box(0)
	var rect := Rect2(box.position, box.size)
	assert_bool(Rect2(Vector2.ZERO, Vector2(1280.0, 800.0)).encloses(rect)) \
			.override_failure_message("callout off screen: %s" % rect).is_true()
	assert_float(rect.position.y).is_greater_equal(_call.tuning.top_clear_px * 800.0 / 720.0 - 1.0)


func test_a_new_callout_lifts_an_older_one_out_of_its_way() -> void:
	_style("JUKE!", 0)
	_call.step(_call.tuning.punch_s)
	var first_y := _call.callout_box(0).position.y
	_style("SPIN!", 1)
	_call.step(0.0)
	assert_float(_call.callout_box(0).position.y).is_less(first_y)


func test_the_smallest_callout_text_is_at_least_9_px_at_deck_height() -> void:
	_style("JUKE!", 0)
	_bus.yeet_meter_awarded.emit(0, &"move_beat_tackle", 7.5, true)
	_style("SPIN!", 0)
	var box := _call.callout_box(1)
	for path: String in ["Name", "Chip/Points", "Chain"]:
		assert_int((box.get_node(path) as Label).get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_text_comes_from_the_translation_tables() -> void:
	for key: String in ["HUD_CALLOUT_POINTS_FMT", "HUD_CALLOUT_CHAIN_FMT"]:
		assert_str(tr(key)).is_not_equal(key)


func test_stops_listening_when_it_leaves_the_tree() -> void:
	remove_child(_call)
	_bus.yeet_meter_awarded.emit(0, &"lateral", 5.0, true)
	add_child(_call)
	_call.step(_call.tuning.merge_window_s)
	assert_int(_call.active_count()).is_equal(0)


func test_multipliers_drop_trailing_zeros() -> void:
	assert_str(StyleCallouts._mult_text(1.5)).is_equal("1.5")
	assert_str(StyleCallouts._mult_text(2.0)).is_equal("2")
	assert_str(StyleCallouts._mult_text(1.25)).is_equal("1.25")


func test_two_pending_style_awards_expiring_same_tick_merge_without_crashing() -> void:
	_bus.yeet_meter_awarded.emit(0, &"lateral", 5.0, true)
	_bus.yeet_meter_awarded.emit(0, &"lateral_chain", 10.0, true)
	_call.step(_call.tuning.merge_window_s + 0.01)
	assert_int(_call.active_count()).is_equal(1)
	assert_str(_call.callout_text(0)).is_equal("LATERAL!")
	assert_str(_call.callout_points_text(0)).is_equal("+1,500 STYLE")
