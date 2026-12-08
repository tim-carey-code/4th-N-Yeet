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
	assert_int(_picker.get_play_buttons().size()).is_equal(off_plays.size())
	for btn: Button in _picker.get_play_buttons():
		assert_bool(btn.text.contains("HUD_")).is_false()
	assert_bool(_picker.get_coach_button().text.contains("HUD_")).is_false()
	assert_bool(_picker.get_flip_button().text.contains("HUD_")).is_false()

	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	assert_bool(_picker.visible).is_false()


func test_select_index_and_flip_toggle_emit_selected_play() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var seen: Array = []
	_picker.play_selected.connect(func(p: Play, fl: bool, tc: int) -> void: seen.append([p, fl, tc]))

	_picker.open(off_plays)
	var picked := _picker.select_index(0)
	assert_object(picked).is_same(off_plays[0])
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
	for btn: Button in _picker.get_play_buttons():
		assert_int(btn.get_theme_font_size(&"font_size")).is_greater_equal(9)
