# Tests for PlayPicker HUD, Coach Pick integration, play-clock auto-pick,
# flip toggle, try mode, translations, and 1280x800 Steam Deck fit (issue #92).
extends GdUnitTestSuite

const PICKER_SCENE := preload("res://scenes/match/hud/play_picker.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/ui/play_picker_tuning.tres"
const OFFENSE_DIR := "res://data/plays/offense"
const DEFENSE_DIR := "res://data/plays/defense"
const Phase := MatchStateMachine.Phase

var _bus: Node
var _picker: PlayPicker


func before() -> void:
	TranslationServer.set_locale("en")


func before_test() -> void:
	_bus = EventsScript.new()
	_picker = PICKER_SCENE.instantiate() as PlayPicker
	_picker.events = _bus
	_picker.rng.seed = 42
	add_child(_picker)


func after_test() -> void:
	if is_instance_valid(_picker):
		if _picker.is_inside_tree():
			remove_child(_picker)
		_picker.free()
	_bus.free()


func _load_plays(dir_path: String) -> Array[Play]:
	var plays: Array[Play] = []
	var files: Array[String] = []
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".tres"):
			files.append(f)
	files.sort()
	for f: String in files:
		var p := load(dir_path.path_join(f)) as Play
		if p != null:
			plays.append(p)
	return plays


func test_default_tuning_validates_and_catches_bad_values() -> void:
	var t := load(TUNING_PATH) as PlayPickerTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()

	var bad := t.duplicate() as PlayPickerTuning
	bad.columns = 0
	bad.title_font_size = 0
	bad.bottom_margin_frac = 0.5
	assert_int(bad.validate().size()).is_equal(3)


func test_phase_visibility_and_translated_buttons() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.setup(_bus, off_plays)
	assert_bool(_picker.visible).is_false()

	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, false)
	assert_bool(_picker.visible).is_true()
	assert_int(_picker.view).is_equal(PlayPicker.View.QUICK)
	assert_int(_picker.get_play_buttons().size()).is_equal(_picker.tuning.quick_pick_count)
	_picker.set_view(PlayPicker.View.FULL)
	assert_int(_picker.get_play_buttons().size()).is_equal(off_plays.size())
	for btn: Button in _picker.get_play_buttons():
		assert_bool(btn.text.contains("HUD_")).is_false()
	assert_bool(_picker.get_coach_button().text.contains("HUD_")).is_false()
	assert_bool(_picker.get_flip_button().text.contains("HUD_")).is_false()
	assert_bool(_picker.get_view_button().text.contains("HUD_")).is_false()

	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	assert_bool(_picker.visible).is_false()


func test_select_index_and_flip_toggle_emit_selected_play() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append([p, fl, tc]))

	_picker.open(off_plays)
	var first_shown := _picker.get_shown_plays()[0]
	var picked := _picker.select_index(0)
	assert_object(picked).is_same(first_shown)
	assert_bool(_picker.visible).is_false()
	assert_int(seen.size()).is_equal(1)
	assert_bool(seen[0][1]).is_false()
	assert_int(seen[0][2]).is_equal(-1)

	# Flip toggle produces a mirrored copy and reports flipped = true.
	_picker.open(off_plays)
	_picker.toggle_flip()
	assert_bool(_picker.is_flipped).is_true()
	var flipped := _picker.select_index(0)
	assert_object(flipped).is_not_null()
	assert_bool(flipped != off_plays[0]).is_true()
	assert_bool(seen[1][1]).is_true()


func test_coach_pick_and_play_clock_auto_pick() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var short_sit := CoachSituation.new()
	short_sit.down = 3
	short_sit.yards_to_go = 2.0
	short_sit.yards_to_goal = 30.0
	short_sit.yards_from_own_goal = 50.0

	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append([p, fl, tc]))
	_picker.open(off_plays, short_sit)

	# Play-clock expiry on PRE_SNAP does not auto-pick; PLAY_CALL does.
	_bus.match_play_clock_expired.emit(Phase.PRE_SNAP)
	assert_array(seen).is_empty()
	_bus.match_play_clock_expired.emit(Phase.PLAY_CALL)
	assert_int(seen.size()).is_equal(1)
	assert_bool(_picker.visible).is_false()
	assert_int((seen[0][0] as Play).category).is_equal(Play.Category.RUN)


func test_try_mode_emits_try_choice_and_coach_pick_respects_score() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var trailing := CoachSituation.new()
	trailing.down = 1
	trailing.yards_to_go = 10.0
	trailing.yards_to_goal = 10.0
	trailing.yards_from_own_goal = 70.0
	trailing.score_diff = -2
	trailing.quarter = 4
	trailing.time_remaining_s = 30.0
	trailing.is_try = true

	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append([p, fl, tc]))
	_picker.open(off_plays, trailing, true)
	_picker.set_try_choice(CoachAI.TryChoice.PASS)
	_picker.select_index(0)
	assert_int(seen[0][2]).is_equal(int(CoachAI.TryChoice.PASS))

	# Coach Pick on a trailing -2 try recommends a 2-pt PASS try (high probability).
	var t := _picker.coach_tuning.duplicate() as CoachAITuning
	t.try_pass_trailing_chance = 1.0
	_picker.coach_tuning = t
	_picker.open(off_plays, trailing, true)
	_picker.select_coach_pick()
	assert_int(seen[1][2]).is_equal(int(CoachAI.TryChoice.PASS))


func test_run_try_hides_pass_plays_and_pass_try_offers_only_pass_plays() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays, null, true)
	var run_shown := _picker.get_shown_plays()
	assert_bool(run_shown.is_empty()).is_false()
	for p: Play in run_shown:
		assert_bool(p.category in Play.PASS_CATEGORIES).is_false()
	assert_int(_picker.get_play_buttons().size()).is_equal(run_shown.size())

	_picker.set_try_choice(CoachAI.TryChoice.PASS)
	var pass_shown := _picker.get_shown_plays()
	assert_bool(pass_shown.is_empty()).is_false()
	for p: Play in pass_shown:
		assert_bool(p.category in Play.PASS_CATEGORIES).is_true()
	assert_int(_picker.get_play_buttons().size()).is_equal(pass_shown.size())
	assert_int(run_shown.size() + pass_shown.size()).is_equal(off_plays.size())

	# A normal down opens in Quick Play Call and expands to the full playbook on request.
	_picker.open(off_plays)
	assert_int(_picker.get_shown_plays().size()).is_equal(_picker.tuning.quick_pick_count)
	_picker.set_view(PlayPicker.View.FULL)
	assert_int(_picker.get_shown_plays().size()).is_equal(off_plays.size())


func test_try_pick_comes_from_the_shown_plays() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, _fl: bool, tc: int) -> void: seen.append([p, tc]))
	_picker.open(off_plays, null, true)
	_picker.set_try_choice(CoachAI.TryChoice.PASS)
	_picker.select_index(0)
	assert_bool((seen[0][0] as Play).category in Play.PASS_CATEGORIES).is_true()
	assert_int(seen[0][1]).is_equal(int(CoachAI.TryChoice.PASS))
	# The play clock running out picks a legal try: the play fits the try picked.
	for i in 12:
		_picker.open(off_plays, null, true)
		_bus.match_play_clock_expired.emit(Phase.PLAY_CALL)
		var got: Array = seen[seen.size() - 1]
		assert_bool(PlayPicker.play_fits_try(got[0], got[1])).is_true()


func test_try_row_labels_are_translated_and_fit_1280x800() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays, null, true)
	_picker.apply_sizes(800.0)
	assert_str(_picker._try_run_btn.text).is_equal(PlayPicker._t(&"HUD_TRY_RUN"))
	assert_str(_picker._try_pass_btn.text).is_equal(PlayPicker._t(&"HUD_TRY_PASS"))
	assert_str(_picker._try_run_btn.text).is_not_equal("HUD_TRY_RUN")
	for choice: CoachAI.TryChoice in [CoachAI.TryChoice.RUN, CoachAI.TryChoice.PASS]:
		_picker.set_try_choice(choice)
		var size := _picker.get_panel().get_combined_minimum_size()
		assert_float(size.x).is_less(1280.0 * 0.95)
		assert_float(size.y).is_less(800.0 * 0.65)
		assert_int(_picker._try_run_btn.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_disconnects_when_leaving_tree() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.setup(_bus, off_plays)
	remove_child(_picker)
	assert_bool(_bus.match_phase_changed.is_connected(_picker._on_phase_changed)).is_false()
	assert_bool(_bus.match_play_clock_expired.is_connected(_picker._on_play_clock_expired)).is_false()
	add_child(_picker)
	assert_bool(_bus.match_phase_changed.is_connected(_picker._on_phase_changed)).is_true()


func test_fits_steam_deck_1280x800_and_readable_fonts() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays)
	_picker.apply_sizes(800.0)
	var panel_size := _picker.get_panel().get_combined_minimum_size()
	assert_float(panel_size.x).is_less(1280.0 * 0.95)
	assert_float(panel_size.y).is_less(800.0 * 0.65)
	var t := _picker.tuning
	# Unclamped font sizes at 800 p must already clear the 9 px floor.
	assert_float(t.title_font_size * 800.0 / PlayPickerTuning.REFERENCE_HEIGHT_PX).is_greater_equal(9.0)
	assert_float(t.button_font_size * 800.0 / PlayPickerTuning.REFERENCE_HEIGHT_PX).is_greater_equal(9.0)
	assert_int(t.min_font_px).is_greater_equal(9)
	for btn: Button in _picker.get_play_buttons():
		assert_int(btn.get_theme_font_size(&"font_size")).is_greater_equal(9)


func _big_playbook(count: int) -> Array[Play]:
	var base := _load_plays(OFFENSE_DIR)
	var out: Array[Play] = []
	for i in count:
		out.append(base[i % base.size()])
	return out


func test_large_playbook_still_fits_1280x800() -> void:
	_picker.open(_big_playbook(30), null, true)
	_picker.apply_sizes(800.0)
	# A try shows only the plays that fit the try (run try first).
	assert_int(_picker.get_play_buttons().size()).is_equal(_picker.get_shown_plays().size())
	assert_int(_picker.get_play_buttons().size()).is_greater(0)
	var panel_size := _picker.get_panel().get_combined_minimum_size()
	assert_float(panel_size.x).is_less(1280.0)
	assert_float(panel_size.y).is_less(800.0)


func _neighbor(from: Button, side: Side) -> Button:
	return from.get_node(from.get_focus_neighbor(side)) as Button


func test_open_grabs_focus_and_every_button_is_reachable() -> void:
	_picker.open(_big_playbook(8), null, true)
	await get_tree().process_frame
	var plays := _picker.get_play_buttons()
	assert_bool(plays[0].has_focus()).is_true()
	var all: Array[Button] = [_picker._try_run_btn, _picker._try_pass_btn, _picker.get_coach_button(), _picker.get_flip_button()]
	all.append_array(plays)
	# Flood fill over the explicit neighbors from the first play card.
	var seen := {}
	var queue: Array[Button] = [plays[0]]
	while not queue.is_empty():
		var b: Button = queue.pop_back()
		if seen.has(b):
			continue
		seen[b] = true
		for side: Side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			queue.append(_neighbor(b, side))
	for b: Button in all:
		assert_bool(seen.has(b)).is_true()
	# Down from the last play lands on the action row: whichever action button
	# shares its column (Coach Pick in column 0, Flip in column 1 of two).
	var actions: Array[Button] = [_picker.get_coach_button(), _picker.get_flip_button()]
	assert_bool(_neighbor(plays[plays.size() - 1], SIDE_BOTTOM) in actions).is_true()


func test_setup_after_entering_tree_reconnects_to_new_bus() -> void:
	var other := EventsScript.new()
	_picker.setup(other, _load_plays(OFFENSE_DIR))
	assert_bool(_bus.match_phase_changed.is_connected(_picker._on_phase_changed)).is_false()
	other.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, false)
	assert_bool(_picker.visible).is_true()
	remove_child(_picker)
	other.free()
	add_child(_picker)


func test_coach_pick_with_flip_on_emits_flipped_play() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append([p, fl, tc]))
	_picker.open(off_plays)
	_picker.toggle_flip()
	var out := _picker.select_coach_pick()
	assert_object(out).is_not_null()
	assert_int(seen.size()).is_equal(1)
	assert_bool(seen[0][1]).is_true()


func test_auto_pick_ignored_when_hidden_or_after_manual_pick() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append(p))
	_picker.setup(_bus, off_plays)
	# Hidden: expiry does nothing.
	_bus.match_play_clock_expired.emit(Phase.PLAY_CALL)
	assert_array(seen).is_empty()
	# Manual pick closes the picker, so a later expiry cannot double-emit.
	_picker.open(off_plays)
	_picker.select_index(1)
	_bus.match_play_clock_expired.emit(Phase.PLAY_CALL)
	assert_int(seen.size()).is_equal(1)


func test_auto_pick_in_try_mode_reports_try_choice() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append(tc))
	_picker.setup(_bus, off_plays)
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, true)
	_bus.match_play_clock_expired.emit(Phase.PLAY_CALL)
	assert_int(seen.size()).is_equal(1)
	assert_bool(seen[0] == int(CoachAI.TryChoice.RUN) or seen[0] == int(CoachAI.TryChoice.PASS)).is_true()


func test_clock_expiry_in_other_phase_while_visible_does_not_pick() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append(p))
	_picker.open(off_plays)
	_bus.match_play_clock_expired.emit(Phase.PRE_SNAP)
	assert_array(seen).is_empty()
	assert_bool(_picker.visible).is_true()


func test_flip_play_action_toggles_flip_only_while_visible() -> void:
	var added := not InputMap.has_action(&"flip_play")
	if added:
		InputMap.add_action(&"flip_play")
	var ev := InputEventAction.new()
	ev.action = &"flip_play"
	ev.pressed = true
	_picker._unhandled_input(ev)
	assert_bool(_picker.is_flipped).is_false()
	_picker.open(_load_plays(OFFENSE_DIR))
	_picker._unhandled_input(ev)
	assert_bool(_picker.is_flipped).is_true()
	if added:
		InputMap.erase_action(&"flip_play")


# --- Issue #114: the picker leaves the formations in view ---

func test_picker_sits_at_the_lower_right_and_leaves_the_formations_visible() -> void:
	_picker.open(_load_plays(OFFENSE_DIR))
	for res: Vector2 in [Vector2(1280, 800), Vector2(1280, 720)]:
		_picker.apply_sizes(res.y)
		var panel := _picker.get_panel()
		var size := panel.get_combined_minimum_size()
		var left_edge := res.x + panel.offset_right - size.x
		assert_float(left_edge).is_greater(res.x * 0.55)
		assert_float(size.y).is_less(res.y * 0.75)
		assert_float(panel.offset_bottom).is_less_equal(0.0)


func test_play_focused_follows_focus_flip_and_open() -> void:
	var seen: Array = []
	_picker.play_focused.connect(func(p: Play, f: bool) -> void: seen.append([p, f]))
	var plays := _load_plays(OFFENSE_DIR)
	_picker.open(plays)
	_picker.set_view(PlayPicker.View.FULL)
	seen.clear()
	_picker._focus_play(0)
	assert_int(seen.size()).is_greater(0)
	assert_object(seen.back()[0]).is_equal(plays[0])
	assert_bool(seen.back()[1]).is_false()
	_picker._focus_play(2)
	assert_str((seen.back()[0] as Play).display_name).is_equal(plays[2].display_name)
	assert_object(_picker.get_diagram().play).is_equal(seen.back()[0])
	_picker.toggle_flip()
	assert_bool(seen.back()[1]).is_true()
	assert_object(_picker.get_focused_play().formation.slots[0]).is_not_null()
	# Flipped formation is the mirror image.
	assert_float(_picker.get_focused_play().formation.slots[1].offset_yd.x) \
		.is_equal(-plays[2].formation.slots[1].offset_yd.x)


func test_picker_text_stays_readable_with_the_diagram() -> void:
	_picker.open(_load_plays(OFFENSE_DIR))
	_picker.apply_sizes(720.0)
	for btn: Button in _picker.get_play_buttons():
		assert_int(btn.get_theme_font_size(&"font_size")).is_greater_equal(9)
	assert_float(_picker.get_diagram().custom_minimum_size.y).is_greater(0.0)


# --- Category filter tabs (issue #299) ---

func _shown_names() -> Array[String]:
	var names: Array[String] = []
	for p: Play in _picker.get_shown_plays():
		names.append(p.display_name)
	return names


func test_filter_tabs_narrow_offense_plays() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.setup(_bus, off_plays)
	_picker.open(off_plays)
	_picker.set_view(PlayPicker.View.FULL)
	assert_int(_picker.get_tab_buttons().size()).is_equal(6)
	assert_bool(_picker.get_tab_buttons()[0].visible).is_true()
	assert_int(_picker.get_shown_plays().size()).is_equal(off_plays.size())

	_picker.set_filter(PlayPicker.Filter.RUN)
	assert_array(_picker.get_shown_plays()).is_not_empty()
	for p: Play in _picker.get_shown_plays():
		assert_int(p.category).is_equal(Play.Category.RUN)
	_picker.set_filter(PlayPicker.Filter.SHORT)
	assert_array(_picker.get_shown_plays()).is_not_empty()
	for p: Play in _picker.get_shown_plays():
		assert_int(p.category).is_equal(Play.Category.SHORT)
	_picker.set_filter(PlayPicker.Filter.DEEP)
	assert_array(_picker.get_shown_plays()).is_not_empty()
	for p: Play in _picker.get_shown_plays():
		assert_int(p.category).is_equal(Play.Category.DEEP)
	_picker.set_filter(PlayPicker.Filter.TRICK)
	assert_array(_picker.get_shown_plays()).is_not_empty()
	for p: Play in _picker.get_shown_plays():
		assert_int(p.category).is_equal(Play.Category.TRICK)
	_picker.set_filter(PlayPicker.Filter.WALL)
	assert_array(_shown_names()).contains(["Wall Fade"])
	for p: Play in _picker.get_shown_plays():
		assert_bool(p.wall_play).is_true()
	assert_int(_picker.get_play_buttons().size()).is_equal(_picker.get_shown_plays().size())


func test_filter_selection_and_diagram_follow_tab() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays)
	_picker.set_view(PlayPicker.View.FULL)
	_picker.set_filter(PlayPicker.Filter.SHORT)
	var focused := _picker.get_focused_play()
	assert_object(focused).is_not_null()
	assert_int(focused.category).is_equal(Play.Category.SHORT)
	var chosen := _picker.select_index(0)
	assert_int(chosen.category).is_equal(Play.Category.SHORT)


func test_open_resets_filter_and_tabs_hidden_on_defense() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays)
	_picker.set_view(PlayPicker.View.FULL)
	_picker.set_filter(PlayPicker.Filter.RUN)
	_picker.open(off_plays)
	assert_int(_picker.view).is_equal(PlayPicker.View.QUICK)
	assert_int(_picker.filter).is_equal(PlayPicker.Filter.ALL)

	var def_plays := _load_plays(DEFENSE_DIR)
	_picker.open(def_plays)
	_picker.set_view(PlayPicker.View.FULL)
	assert_bool(_picker.get_tab_buttons()[0].is_visible_in_tree()).is_false()
	assert_int(_picker.get_shown_plays().size()).is_equal(def_plays.size())


func test_tab_labels_are_translated() -> void:
	_picker.open(_load_plays(OFFENSE_DIR))
	_picker.set_view(PlayPicker.View.FULL)
	for tab: Button in _picker.get_tab_buttons():
		assert_bool(tab.text.contains("HUD_")).is_false()
		assert_str(tab.text).is_not_empty()
	var mode_btn := _picker.get_mode_button()
	assert_bool(mode_btn.text.contains("HUD_")).is_false()
	assert_str(mode_btn.text).is_not_empty()
	var type_text := mode_btn.text
	_picker.toggle_browse_mode()
	assert_bool(mode_btn.text.contains("HUD_")).is_false()
	assert_str(mode_btn.text).is_not_equal(type_text)


# --- Issue #422: Formation browse mode, 6 play-type tabs, focus & 1280x800/720 fit ---

func test_formation_mode_lists_distinct_formations_and_filters() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays)
	_picker.set_view(PlayPicker.View.FULL)
	assert_int(_picker.browse_mode).is_equal(PlayPicker.BrowseMode.PLAY_TYPE)

	_picker.toggle_browse_mode()
	assert_int(_picker.browse_mode).is_equal(PlayPicker.BrowseMode.FORMATION)
	var formations := _picker.get_formation_names()
	assert_array(formations).contains(["Bunch", "Gun Empty", "Gun Spread", "Gun Trips", "Pistol"])
	assert_int(_picker.get_tab_buttons().size()).is_equal(1 + formations.size())
	assert_int(_picker.get_shown_plays().size()).is_equal(off_plays.size())

	for form_name: String in formations:
		_picker.set_formation_filter(form_name)
		var shown := _picker.get_shown_plays()
		assert_array(shown).is_not_empty()
		for p: Play in shown:
			assert_str(p.formation.display_name).is_equal(form_name)
		assert_object(_picker.get_focused_play()).is_not_null()
		assert_object(_picker.get_diagram().play).is_equal(_picker.get_focused_play())

	_picker.set_formation_filter("")
	assert_int(_picker.get_shown_plays().size()).is_equal(off_plays.size())

	# Open resets browse_mode back to PLAY_TYPE.
	_picker.open(off_plays)
	assert_int(_picker.browse_mode).is_equal(PlayPicker.BrowseMode.PLAY_TYPE)


func test_controller_focus_reaches_mode_and_tabs_in_both_modes() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	for mode: PlayPicker.BrowseMode in [PlayPicker.BrowseMode.PLAY_TYPE, PlayPicker.BrowseMode.FORMATION]:
		_picker.open(off_plays)
		_picker.set_view(PlayPicker.View.FULL)
		_picker.set_browse_mode(mode)
		var plays := _picker.get_play_buttons()
		var all: Array[Button] = [_picker.get_mode_button(), _picker.get_coach_button(),
				_picker.get_flip_button(), _picker.get_view_button()]
		all.append_array(_picker.get_tab_buttons())
		all.append_array(plays)
		var seen := {}
		var queue: Array[Button] = [plays[0]]
		while not queue.is_empty():
			var b: Button = queue.pop_back()
			if seen.has(b):
				continue
			seen[b] = true
			for side: Side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
				queue.append(_neighbor(b, side))
		for b: Button in all:
			assert_bool(seen.has(b)).is_true()


func test_fits_1280x800_and_1280x720_in_both_browse_modes() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	for mode: PlayPicker.BrowseMode in [PlayPicker.BrowseMode.PLAY_TYPE, PlayPicker.BrowseMode.FORMATION]:
		_picker.open(off_plays)
		_picker.set_browse_mode(mode)
		for res: Vector2 in [Vector2(1280, 800), Vector2(1280, 720)]:
			_picker.apply_sizes(res.y)
			var panel := _picker.get_panel()
			var size := panel.get_combined_minimum_size()
			var left_edge := res.x + panel.offset_right - size.x
			assert_float(size.x).is_less(res.x * 0.95)
			assert_float(size.y).is_less(res.y * 0.65)
			assert_float(left_edge).is_greater(res.x * 0.55)
			assert_int(_picker.get_mode_button().get_theme_font_size(&"font_size")).is_greater_equal(9)
			for tab: Button in _picker.get_tab_buttons():
				assert_int(tab.get_theme_font_size(&"font_size")).is_greater_equal(9)
			for btn: Button in _picker.get_play_buttons():
				assert_int(btn.get_theme_font_size(&"font_size")).is_greater_equal(9)


# --- Issue #791: Quick Play Call, Full Playbook toggle, and Manual Replay ---

func test_quick_play_call_picks_diverse_plays_and_shortcuts() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var def_plays := _load_plays(DEFENSE_DIR)
	var seen: Array[Play] = []
	_picker.play_selected.connect(func(p: Play, _fl: bool, _tc: int) -> void: seen.append(p))

	# 7v7 and 11v11 offense playbooks default to 3 distinct-category quick picks.
	for book: Array[Play] in [off_plays, _big_playbook(30), def_plays]:
		_picker.open(book)
		var quick := _picker.get_shown_plays()
		assert_int(_picker.view).is_equal(PlayPicker.View.QUICK)
		assert_int(quick.size()).is_equal(_picker.tuning.quick_pick_count)
		var cats := {}
		for p: Play in quick:
			cats[p.category] = true
		assert_int(cats.size()).is_equal(_picker.tuning.quick_pick_count)
		assert_bool(_picker.get_mode_button().is_visible_in_tree()).is_false()

	# Face buttons (X/Y) and number keys (1/2/3) pick immediately.
	_picker.open(off_plays)
	var expect := _picker.get_shown_plays()
	var key_ev := InputEventKey.new()
	key_ev.pressed = true
	key_ev.keycode = KEY_2
	_picker._unhandled_input(key_ev)
	assert_object(seen[0]).is_same(expect[1])

	_picker.open(off_plays)
	expect = _picker.get_shown_plays()
	var pad_y := InputEventJoypadButton.new()
	pad_y.pressed = true
	pad_y.button_index = JOY_BUTTON_Y
	_picker._unhandled_input(pad_y)
	assert_object(seen[1]).is_same(expect[2])


func test_quick_view_toggles_to_full_playbook_and_fits_1280x800() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays, null, false, true)
	assert_int(_picker.view).is_equal(PlayPicker.View.QUICK)
	for res: Vector2 in [Vector2(1280, 800), Vector2(1280, 720)]:
		_picker.apply_sizes(res.y)
		var panel := _picker.get_panel()
		var size := panel.get_combined_minimum_size()
		var left_edge := res.x + panel.offset_right - size.x
		assert_float(left_edge).is_greater(res.x * 0.55)
		assert_float(size.y).is_less(res.y * 0.65)

	var tab_key := InputEventKey.new()
	tab_key.pressed = true
	tab_key.keycode = KEY_TAB
	_picker._unhandled_input(tab_key)
	assert_int(_picker.view).is_equal(PlayPicker.View.FULL)
	assert_int(_picker.get_shown_plays().size()).is_equal(off_plays.size())

	var pad_b := InputEventJoypadButton.new()
	pad_b.pressed = true
	pad_b.button_index = JOY_BUTTON_B
	_picker._unhandled_input(pad_b)
	assert_int(_picker.view).is_equal(PlayPicker.View.QUICK)
	assert_int(_picker.get_shown_plays().size()).is_equal(_picker.tuning.quick_pick_count)


func test_manual_replay_button_visibility_and_request_signal() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var requests := [0]
	_picker.replay_requested.connect(func() -> void: requests[0] += 1)

	_picker.open(off_plays, null, false, false)
	assert_bool(_picker.get_replay_button().visible).is_false()
	assert_bool(_picker.request_replay()).is_false()
	assert_int(requests[0]).is_equal(0)

	_picker.open(off_plays, null, false, true)
	assert_bool(_picker.get_replay_button().visible).is_true()
	assert_bool(_picker.get_replay_button().text.contains("HUD_")).is_false()
	var r_key := InputEventKey.new()
	r_key.pressed = true
	r_key.keycode = KEY_R
	_picker._unhandled_input(r_key)
	assert_int(requests[0]).is_equal(1)

	var back_pad := InputEventJoypadButton.new()
	back_pad.pressed = true
	back_pad.button_index = JOY_BUTTON_BACK
	_picker._unhandled_input(back_pad)
	assert_int(requests[0]).is_equal(2)


func test_tab_key_through_viewport_toggles_view_while_play_button_has_focus() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays, null, false, false)
	await get_tree().process_frame
	assert_bool(_picker.get_play_buttons()[0].has_focus()).is_true()
	var tab_key := InputEventKey.new()
	tab_key.pressed = true
	tab_key.keycode = KEY_TAB
	get_viewport().push_input(tab_key)
	assert_int(_picker.view).is_equal(PlayPicker.View.FULL)
	assert_int(_picker.get_shown_plays().size()).is_equal(off_plays.size())


func test_filter_browse_mode_and_try_switches_preserve_button_focus() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	_picker.open(off_plays)
	_picker.set_view(PlayPicker.View.FULL)
	_picker.set_filter(PlayPicker.Filter.SHORT)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(_picker.get_play_buttons()[0])
	_picker.set_browse_mode(PlayPicker.BrowseMode.FORMATION)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(_picker.get_play_buttons()[0])
	var formations := _picker.get_formation_names()
	if not formations.is_empty():
		_picker.set_formation_filter(formations[0])
		assert_object(get_viewport().gui_get_focus_owner()).is_same(_picker.get_play_buttons()[0])
	_picker.open(off_plays, null, true)
	_picker.set_try_choice(CoachAI.TryChoice.PASS)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(_picker.get_play_buttons()[0])
