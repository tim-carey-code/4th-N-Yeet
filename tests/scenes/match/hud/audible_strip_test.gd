# Tests for the pre-snap AudibleStrip HUD (issue #165): open, choose, cancel,
# hint, callout and the 1280x800 fit.
extends GdUnitTestSuite

const SETUP := preload("res://data/match/capsule_match.tres")

var _strip: AudibleStrip
var _chosen: Array = []
var _dismissed := 0


func before() -> void:
	TranslationServer.set_locale("en")


func before_test() -> void:
	_chosen.clear()
	_dismissed = 0
	_strip = AudibleStrip.new()
	add_child(_strip)
	_strip.audible_chosen.connect(func(p: Play) -> void: _chosen.append(p))
	_strip.dismissed.connect(func() -> void: _dismissed += 1)


func after_test() -> void:
	if is_instance_valid(_strip):
		remove_child(_strip)
		_strip.free()


func _four() -> Array[Play]:
	var out: Array[Play] = []
	out.assign(SETUP.defense_playbook.slice(0, 4))
	return out


func test_open_shows_one_button_per_play_and_focuses_the_first() -> void:
	assert_bool(_strip.open(_four())).is_true()
	assert_bool(_strip.is_open()).is_true()
	var buttons := _strip.get_buttons()
	assert_int(buttons.size()).is_equal(4)
	assert_str(buttons[0].text).is_equal(SETUP.defense_playbook[0].display_name)
	assert_bool(buttons[0].has_focus()).is_true()


func test_open_with_nothing_to_offer_stays_closed() -> void:
	assert_bool(_strip.open([])).is_false()
	assert_bool(_strip.is_open()).is_false()


func test_choose_emits_the_play_and_closes() -> void:
	_strip.open(_four())
	var picked := _strip.choose(2)
	assert_object(picked).is_same(SETUP.defense_playbook[2])
	assert_array(_chosen).contains_exactly([picked])
	assert_bool(_strip.is_open()).is_false()
	assert_int(_dismissed).is_equal(0)
	# Closed: no second pick.
	assert_object(_strip.choose(0)).is_null()


func test_pressing_a_button_chooses_it() -> void:
	_strip.open(_four())
	_strip.get_buttons()[1].pressed.emit()
	assert_array(_chosen).contains_exactly([SETUP.defense_playbook[1]])


func test_close_and_cancel_dismiss_without_a_pick() -> void:
	_strip.open(_four())
	_strip.close()
	assert_int(_dismissed).is_equal(1)
	_strip.close()
	assert_int(_dismissed).is_equal(1)
	_strip.open(_four())
	var ev := InputEventAction.new()
	ev.action = &"ui_cancel"
	ev.pressed = true
	_strip._unhandled_input(ev)
	assert_bool(_strip.is_open()).is_false()
	assert_int(_dismissed).is_equal(2)
	assert_array(_chosen).is_empty()


func test_the_hint_hides_while_the_strip_is_open() -> void:
	_strip.set_hint("Y AUDIBLE")
	var hint := _strip.get_node("Hint") as Label
	assert_bool(hint.visible).is_true()
	_strip.open(_four())
	assert_bool(hint.visible).is_false()
	_strip.close()
	assert_bool(hint.visible).is_true()
	_strip.set_hint("")
	assert_bool(hint.visible).is_false()


func test_the_callout_shows_then_times_out() -> void:
	_strip.callout_s = 1.0
	_strip.show_callout("FLIPPED: Cover 3")
	assert_str(_strip.get_callout()).is_equal("FLIPPED: Cover 3")
	_strip.tick(0.5)
	assert_str(_strip.get_callout()).is_equal("FLIPPED: Cover 3")
	_strip.tick(0.6)
	assert_str(_strip.get_callout()).is_empty()


func test_translations_exist() -> void:
	for key: StringName in [&"HUD_AUDIBLE_TITLE", &"HUD_AUDIBLE_CALLOUT_FMT", &"HUD_FLIP_CALLOUT_FMT",
			&"HUD_PRE_SNAP_HINT_FMT"]:
		assert_str(tr(key)).is_not_equal(String(key))


func test_the_strip_fits_a_1280x800_screen() -> void:
	_strip.open(_four())
	_strip.apply_sizes(800.0)
	var size := (_strip.get_node("Panel") as Control).get_combined_minimum_size()
	assert_float(size.x).is_less(1280.0 * 0.95)
	assert_float(size.y).is_less(800.0 * 0.3)
