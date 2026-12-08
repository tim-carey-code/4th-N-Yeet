# Controller-first Play Picker HUD (issue #92, feeds #28 playable capsule match).
# Displays any Array[Play] (6 starter plays or larger 7v7/11v11 playbooks),
# a "Coach pick" button powered by CoachAI.coach_pick(), a Flip toggle
# (Play.flipped()), and 1-pt Run / 2-pt Pass try selection after touchdowns.
# Listens to Events.match_phase_changed (visible on PLAY_CALL) and
# Events.match_play_clock_expired (auto-picks via CoachAI.coach_pick()).
class_name PlayPicker
extends Control

## Emitted when the player (or play-clock auto-pick) selects a play.
## play is already flipped if flipped is true. try_choice is CoachAI.TryChoice
## on a conversion try, or -1 on a normal down.
signal play_selected(play: Play, flipped: bool, try_choice: int)

const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_TUNING := preload("res://data/ui/play_picker_tuning.tres")
const DEFAULT_COACH_TUNING := preload("res://data/difficulty/coach_ai_default.tres")

const CATEGORY_KEYS := {
	Play.Category.RUN: &"HUD_CAT_RUN",
	Play.Category.SHORT: &"HUD_CAT_SHORT",
	Play.Category.DEEP: &"HUD_CAT_DEEP",
	Play.Category.TRICK: &"HUD_CAT_TRICK",
	Play.Category.MAN: &"HUD_CAT_MAN",
	Play.Category.ZONE: &"HUD_CAT_ZONE",
	Play.Category.BLITZ: &"HUD_CAT_BLITZ",
	Play.Category.SPECIAL: &"HUD_CAT_SPECIAL",
}

@export var tuning: PlayPickerTuning = DEFAULT_TUNING
@export var coach_tuning: CoachAITuning = DEFAULT_COACH_TUNING

## Event bus to listen on. Null means the Events autoload; tests inject their own.
var events: EventsBus = null
var playbook: Array[Play] = []
var situation: CoachSituation = CoachSituation.new()
var rng := RandomNumberGenerator.new()
var is_flipped: bool = false
var is_try: bool = false
var try_choice: CoachAI.TryChoice = CoachAI.TryChoice.RUN

var _connected_bus: EventsBus = null
var _panel: PanelContainer
var _title: Label
var _try_row: HBoxContainer
var _try_run_btn: Button
var _try_pass_btn: Button
var _grid: GridContainer
var _coach_btn: Button
var _flip_btn: Button
var _play_buttons: Array[Button] = []


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_play_clock_expired.connect(_on_play_clock_expired)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus.match_play_clock_expired.disconnect(_on_play_clock_expired)
		_connected_bus = null


func _ready() -> void:
	if tuning != null:
		for problem: String in tuning.validate():
			push_error("PlayPicker: invalid play_picker_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		_refresh_texts()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if InputMap.has_action(&"flip_play") and event.is_action_pressed(&"flip_play"):
		toggle_flip()
		get_viewport().set_input_as_handled()


## Configures the event bus, playbook, and optional initial situation.
func setup(p_events: EventsBus, p_playbook: Array[Play] = [], p_situation: CoachSituation = null) -> void:
	events = p_events
	playbook = p_playbook.duplicate()
	if p_situation != null:
		situation = p_situation
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()


## Opens the picker for a playbook and situation, focusing the first play for controller use.
func open(p_playbook: Array[Play], p_situation: CoachSituation = null, p_is_try: bool = false) -> void:
	playbook = p_playbook.duplicate()
	if p_situation != null:
		situation = p_situation
	is_try = p_is_try
	is_flipped = false
	if is_try:
		try_choice = CoachAI.TryChoice.RUN
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
	visible = true
	if not _play_buttons.is_empty():
		_play_buttons[0].grab_focus()
	elif _coach_btn != null:
		_coach_btn.grab_focus()


## Hides the picker.
func close() -> void:
	visible = false


## Selects the play at idx, applying Play.flipped() when is_flipped is true.
func select_index(idx: int) -> Play:
	if idx < 0 or idx >= playbook.size() or playbook[idx] == null:
		return null
	var base_play := playbook[idx]
	var chosen := base_play.flipped() if is_flipped else base_play
	var out_try := int(try_choice) if is_try else -1
	close()
	play_selected.emit(chosen, is_flipped, out_try)
	return chosen


## Picks a play using CoachAI.coach_pick() (and CoachAI.pick_try_type() on tries).
func select_coach_pick() -> Play:
	if playbook.is_empty():
		return null
	var sit := situation if situation != null else CoachSituation.new()
	var picked := CoachAI.coach_pick(playbook, sit, rng, coach_tuning)
	if picked == null:
		return null
	var out_try := -1
	if is_try:
		var helper := CoachAI.new(coach_tuning)
		try_choice = helper.pick_try_type(sit, rng)
		out_try = int(try_choice)
	var final_play := picked.flipped() if is_flipped else picked
	close()
	play_selected.emit(final_play, is_flipped, out_try)
	return final_play


## Toggles play mirroring (GDD 06).
func toggle_flip() -> void:
	is_flipped = not is_flipped
	if _panel != null:
		_refresh_texts()


## Sets 1-pt Run vs 2-pt Pass try selection.
func set_try_choice(choice: CoachAI.TryChoice) -> void:
	try_choice = choice
	if _panel != null:
		_refresh_texts()


func get_play_buttons() -> Array[Button]:
	return _play_buttons.duplicate()


func get_coach_button() -> Button:
	return _coach_btn


func get_flip_button() -> Button:
	return _flip_btn


func get_panel() -> PanelContainer:
	return _panel


## Scales fonts, card sizes, and margins for a viewport height (720 p = 1:1).
func apply_sizes(screen_height: float) -> void:
	if _panel == null or tuning == null:
		return
	var k := maxf(screen_height, 1.0) / PlayPickerTuning.REFERENCE_HEIGHT_PX
	var title_px := maxi(9, roundi(tuning.title_font_size * k))
	var btn_px := maxi(9, roundi(tuning.button_font_size * k))
	_title.add_theme_font_size_override(&"font_size", title_px)
	var card_min := Vector2(tuning.card_min_size_px.x * k, tuning.card_min_size_px.y * k)
	for btn: Button in _play_buttons:
		btn.custom_minimum_size = card_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
	for action_btn: Button in [_coach_btn, _flip_btn, _try_run_btn, _try_pass_btn]:
		action_btn.add_theme_font_size_override(&"font_size", btn_px)
		action_btn.custom_minimum_size = Vector2(card_min.x * 0.85, card_min.y * 0.7)
	_grid.columns = maxi(1, tuning.columns)
	_grid.add_theme_constant_override(&"h_separation", roundi(tuning.grid_gap_px.x * k))
	_grid.add_theme_constant_override(&"v_separation", roundi(tuning.grid_gap_px.y * k))
	var box := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	if box != null:
		box.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_panel.offset_bottom = -screen_height * tuning.bottom_margin_frac
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _on_phase_changed(phase: int, _previous: int, p_is_try: bool) -> void:
	if phase == MatchStateMachine.Phase.PLAY_CALL:
		if not playbook.is_empty():
			open(playbook, situation, p_is_try)
	else:
		close()


func _on_play_clock_expired(phase: int) -> void:
	if phase == MatchStateMachine.Phase.PLAY_CALL and visible and not playbook.is_empty():
		select_coach_pick()


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color if tuning != null else Color(0.05, 0.07, 0.12, 0.9)
	_panel.add_theme_stylebox_override(&"panel", box)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = &"Layout"
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(vbox)

	_title = Label.new()
	_title.name = &"Title"
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if tuning != null:
		_title.add_theme_color_override(&"font_color", tuning.text_color)
	vbox.add_child(_title)

	_try_row = HBoxContainer.new()
	_try_row.name = &"TryRow"
	_try_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_try_row)

	_try_run_btn = _make_button(&"TryRun", tuning.button_color if tuning != null else Color.DARK_SLATE_GRAY)
	_try_run_btn.pressed.connect(func() -> void: set_try_choice(CoachAI.TryChoice.RUN))
	_try_row.add_child(_try_run_btn)

	_try_pass_btn = _make_button(&"TryPass", tuning.button_color if tuning != null else Color.DARK_SLATE_GRAY)
	_try_pass_btn.pressed.connect(func() -> void: set_try_choice(CoachAI.TryChoice.PASS))
	_try_row.add_child(_try_pass_btn)

	_grid = GridContainer.new()
	_grid.name = &"PlayGrid"
	_grid.columns = tuning.columns if tuning != null else 3
	vbox.add_child(_grid)

	var actions := HBoxContainer.new()
	actions.name = &"Actions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(actions)

	_coach_btn = _make_button(&"CoachPick", tuning.coach_button_color if tuning != null else Color.TEAL)
	_coach_btn.pressed.connect(select_coach_pick)
	actions.add_child(_coach_btn)

	_flip_btn = _make_button(&"Flip", tuning.button_color if tuning != null else Color.DARK_SLATE_GRAY)
	_flip_btn.pressed.connect(toggle_flip)
	actions.add_child(_flip_btn)

	_rebuild_grid()
	_refresh_texts()


func _rebuild_grid() -> void:
	for btn: Button in _play_buttons:
		if is_instance_valid(btn):
			_grid.remove_child(btn)
			btn.free()
	_play_buttons.clear()
	for i in playbook.size():
		var play := playbook[i]
		if play == null:
			continue
		var btn := _make_button(StringName("Play%d" % i), tuning.button_color if tuning != null else Color.DARK_SLATE_GRAY)
		var idx := i
		btn.pressed.connect(func() -> void: select_index(idx))
		_grid.add_child(btn)
		_play_buttons.append(btn)


func _refresh_texts() -> void:
	var is_off := not playbook.is_empty() and playbook[0] != null and playbook[0].is_offense()
	if is_try:
		_title.text = _t(&"HUD_PICK_TRY")
	elif is_off:
		_title.text = _t(&"HUD_PICK_PLAY_OFFENSE")
	else:
		_title.text = _t(&"HUD_PICK_PLAY_DEFENSE")

	_try_row.visible = is_try
	var run_mark := "* " if try_choice == CoachAI.TryChoice.RUN else ""
	var pass_mark := "* " if try_choice == CoachAI.TryChoice.PASS else ""
	_try_run_btn.text = run_mark + _t(&"HUD_TRY_RUN")
	_try_pass_btn.text = pass_mark + _t(&"HUD_TRY_PASS")

	_coach_btn.text = _t(&"HUD_COACH_PICK")
	_flip_btn.text = _t(&"HUD_FLIP_ON") if is_flipped else _t(&"HUD_FLIP_OFF")

	var btn_i := 0
	for play: Play in playbook:
		if play == null or btn_i >= _play_buttons.size():
			continue
		var cat_key: StringName = CATEGORY_KEYS.get(play.category, &"HUD_CAT_RUN")
		_play_buttons[btn_i].text = "%s\n[%s]" % [play.display_name, _t(cat_key)]
		btn_i += 1


func _make_button(btn_name: StringName, bg_color: Color) -> Button:
	var btn := Button.new()
	btn.name = String(btn_name)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_color
	normal.set_corner_radius_all(tuning.panel_corner_px if tuning != null else 8)
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color if tuning != null else Color.ORANGE_RED
	focused.set_corner_radius_all(tuning.panel_corner_px if tuning != null else 8)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"focus", focused)
	if tuning != null:
		btn.add_theme_color_override(&"font_color", tuning.text_color)
	return btn


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
