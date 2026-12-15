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

## Emitted when a play is highlighted (focus or hover, flip toggled, picker opened),
## already flipped if flipped is true, so the match can show that formation on the
## field while the human chooses.
signal play_focused(play: Play, flipped: bool)

## Emitted when the player presses the manual Replay button from Play Call (#791).
signal replay_requested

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

## How the offensive play-picker tabs group plays (issue #422).
enum BrowseMode { PLAY_TYPE, FORMATION }

## Category filter tabs (issues #299, #422). ALL shows the whole playbook; the rest narrow it.
enum Filter { ALL, RUN, SHORT, DEEP, TRICK, WALL }

## Play-picker density view (#791): QUICK shows a few picks on face/number keys;
## FULL opens the complete filtered playbook.
enum View { QUICK, FULL }

const FILTER_KEYS := {
	Filter.ALL: &"HUD_TAB_ALL",
	Filter.RUN: &"HUD_TAB_RUN",
	Filter.SHORT: &"HUD_TAB_SHORT",
	Filter.DEEP: &"HUD_TAB_DEEP",
	Filter.TRICK: &"HUD_TAB_TRICK",
	Filter.WALL: &"HUD_TAB_WALL",
}

const MODE_KEYS := {
	BrowseMode.PLAY_TYPE: &"HUD_MODE_PLAY_TYPE",
	BrowseMode.FORMATION: &"HUD_MODE_FORMATION",
}

const TAB_COLUMNS := 3

@export var tuning: PlayPickerTuning = DEFAULT_TUNING
@export var coach_tuning: CoachAITuning = DEFAULT_COACH_TUNING

## Event bus to listen on. Null means the Events autoload; tests inject their own.
var events: EventsBus = null
var playbook: Array[Play] = []
## What the buttons show: the playbook, or on a try only the plays the chosen try
## can use (run try: no pass plays; pass try: pass plays only).
var _shown: Array[Play] = []
## Plays the try allows, before the tab filter (what Coach Pick falls back on).
var _eligible: Array[Play] = []
## How offensive plays are grouped in the tab bar (Play Type vs Formation).
var browse_mode: BrowseMode = BrowseMode.PLAY_TYPE
## The active category tab. Reset to ALL each time the picker opens.
var filter: Filter = Filter.ALL
## Selected formation display_name in FORMATION mode, or "" for All formations.
var formation_filter: String = ""
## Current picker view (defaults to QUICK on each non-try open, #791).
var view: View = View.QUICK
## True while a previous play is available to inspect via Instant Replay (#791).
var replay_available: bool = false
var _formation_names: Array[String] = []
var _mode_btn: Button
var _tab_row: GridContainer
var _tab_buttons: Array[Button] = []
## Not refreshed on PLAY_CALL: the match scene must set this, or call open() with a
## fresh CoachSituation, before each play call.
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
var _diagram: PlayDiagram
var _focused_idx: int = -1
var _scroll: ScrollContainer
var _grid: GridContainer
var _actions: GridContainer
var _coach_ai: CoachAI
var _coach_btn: Button
var _flip_btn: Button
var _view_btn: Button
var _replay_btn: Button
var _play_buttons: Array[Button] = []


func _enter_tree() -> void:
	_connect_bus()


func _exit_tree() -> void:
	_disconnect_bus()


func _connect_bus() -> void:
	_disconnect_bus()
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_play_clock_expired.connect(_on_play_clock_expired)


func _disconnect_bus() -> void:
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


## Handle Tab before Viewport GUI focus consumes it as ui_focus_next (#791).
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_try:
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_TAB:
		toggle_view()
		get_viewport().set_input_as_handled()


## Shortcuts while visible: flip_play (RB / X key), quick-pick 1-3 / X / Y,
## view toggle (Tab / LB / B), and manual replay (R / Back).
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if InputMap.has_action(&"flip_play") and event.is_action_pressed(&"flip_play"):
		toggle_flip()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if view == View.QUICK and not is_try:
			match k:
				KEY_1:
					if _shown.size() > 0:
						select_index(0)
						get_viewport().set_input_as_handled()
						return
				KEY_2:
					if _shown.size() > 1:
						select_index(1)
						get_viewport().set_input_as_handled()
						return
				KEY_3:
					if _shown.size() > 2:
						select_index(2)
						get_viewport().set_input_as_handled()
						return
				KEY_4:
					if _shown.size() > 3:
						select_index(3)
						get_viewport().set_input_as_handled()
						return
		if k == KEY_TAB and not is_try:
			toggle_view()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_R and replay_available:
			request_replay()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_BACK and replay_available:
			request_replay()
			get_viewport().set_input_as_handled()
			return
		if view == View.QUICK and not is_try:
			match jb:
				JOY_BUTTON_X:
					if _shown.size() > 1:
						select_index(1)
						get_viewport().set_input_as_handled()
						return
				JOY_BUTTON_Y:
					if _shown.size() > 2:
						select_index(2)
						get_viewport().set_input_as_handled()
						return
				JOY_BUTTON_LEFT_SHOULDER:
					set_view(View.FULL)
					get_viewport().set_input_as_handled()
					return
		else:
			if jb == JOY_BUTTON_B and not is_try:
				set_view(View.QUICK)
				get_viewport().set_input_as_handled()
				return
			if _tab_row != null and _tab_row.visible and jb == JOY_BUTTON_LEFT_SHOULDER:
				# Left bumper steps through the tabs (right bumper is already Flip).
				_step_tab()
				get_viewport().set_input_as_handled()


## Configures the event bus, playbook, and optional initial situation.
func setup(p_events: EventsBus, p_playbook: Array[Play] = [], p_situation: CoachSituation = null) -> void:
	events = p_events
	if is_inside_tree():
		_connect_bus()
	playbook = p_playbook.duplicate()
	if p_situation != null:
		situation = p_situation
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()


## Opens the picker for a playbook and situation, defaulting to Quick Play Call
## on normal downs (#791) and focusing the first play for controller use.
func open(p_playbook: Array[Play], p_situation: CoachSituation = null, p_is_try: bool = false,
		p_replay_available: bool = false) -> void:
	playbook = p_playbook.duplicate()
	if p_situation != null:
		situation = p_situation
	is_try = p_is_try
	replay_available = p_replay_available
	is_flipped = false
	view = View.FULL if is_try else View.QUICK
	browse_mode = BrowseMode.PLAY_TYPE
	filter = Filter.ALL
	formation_filter = ""
	if is_try:
		try_choice = CoachAI.TryChoice.RUN
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
	visible = true
	if not _play_buttons.is_empty():
		_play_buttons[0].grab_focus()
		if _focused_idx != 0:
			_focus_play(0)
	elif _coach_btn != null:
		_coach_btn.grab_focus()


## Selects up to `count` category-diverse top-scored plays from `eligible` using CoachAI.
static func pick_quick_plays(eligible: Array[Play], sit: CoachSituation, count: int,
		p_coach_tuning: CoachAITuning = DEFAULT_COACH_TUNING) -> Array[Play]:
	var clean: Array[Play] = []
	for p: Play in eligible:
		if p != null:
			clean.append(p)
	if count <= 0 or clean.size() <= count:
		return clean
	var ai := CoachAI.new(p_coach_tuning if p_coach_tuning != null else DEFAULT_COACH_TUNING)
	var use_sit := sit if sit != null else CoachSituation.new()
	var scored: Array[Dictionary] = []
	for i in clean.size():
		scored.append({"play": clean[i], "score": ai.score_play(clean[i], use_sit), "order": i})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) > float(b["score"])
		return int(a["order"]) < int(b["order"]))
	var out: Array[Play] = []
	var used_categories := {}
	var taken := {}
	# First pass: best play from each distinct Play.Category for balanced arcade choices.
	for entry: Dictionary in scored:
		if out.size() >= count:
			break
		var play := entry["play"] as Play
		if not used_categories.has(play.category):
			used_categories[play.category] = true
			taken[play] = true
			out.append(play)
	# Second pass: fill any remaining slots by overall score.
	for entry: Dictionary in scored:
		if out.size() >= count:
			break
		var play := entry["play"] as Play
		if not taken.has(play):
			taken[play] = true
			out.append(play)
	return out


## Switches between Quick Play Call and Full Playbook (#791).
func set_view(new_view: View) -> void:
	if is_try:
		return
	if new_view == view:
		return
	view = new_view
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
		if not _play_buttons.is_empty():
			_play_buttons[0].grab_focus()
			_focus_play(0)


func toggle_view() -> void:
	set_view(View.FULL if view == View.QUICK else View.QUICK)


func set_replay_available(available: bool) -> void:
	replay_available = available
	if _panel != null:
		_refresh_texts()
		_wire_focus()


func request_replay() -> bool:
	if not visible or not replay_available:
		return false
	replay_requested.emit()
	return true


func get_view_button() -> Button:
	return _view_btn


func get_replay_button() -> Button:
	return _replay_btn


## Hides the picker.
func close() -> void:
	visible = false


## Selects the idx-th play shown (see get_shown_plays), applying Play.flipped() when is_flipped is true.
func select_index(idx: int) -> Play:
	if idx < 0 or idx >= _shown.size() or _shown[idx] == null:
		return null
	var base_play := _shown[idx]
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
	var out_try := -1
	var previous_try := try_choice
	if is_try:
		if _coach_ai == null or _coach_ai.tuning != coach_tuning:
			_coach_ai = CoachAI.new(coach_tuning)
		try_choice = _coach_ai.pick_try_type(sit, rng)
		out_try = int(try_choice)
		if _panel != null:
			_rebuild_grid()
			_refresh_texts()
	var picked := CoachAI.coach_pick(_shown if not _shown.is_empty() else _eligible, sit, rng, coach_tuning)
	if picked == null:
		# Leave the picker as the human had it, not on a try the coach switched.
		if is_try and try_choice != previous_try:
			set_try_choice(previous_try)
		return null
	var final_play := picked.flipped() if is_flipped else picked
	close()
	play_selected.emit(final_play, is_flipped, out_try)
	return final_play


## Toggles play mirroring (GDD 06).
func toggle_flip() -> void:
	UiSfx.play(&"audible_chime")
	is_flipped = not is_flipped
	if _panel != null:
		_refresh_texts()
	_announce_focus()


## The play highlighted now (flipped if flip is on), or null when none is.
func get_focused_play() -> Play:
	if _focused_idx < 0 or _focused_idx >= _shown.size() or _shown[_focused_idx] == null:
		return null
	var base_play := _shown[_focused_idx]
	return base_play.flipped() if is_flipped else base_play


func get_diagram() -> PlayDiagram:
	return _diagram


func _focus_play(idx: int) -> void:
	_focused_idx = idx
	_announce_focus()


func _announce_focus() -> void:
	var focused := get_focused_play()
	if _diagram != null:
		_diagram.set_play(focused)
	if focused != null:
		play_focused.emit(focused, is_flipped)


## Sets 1-pt Run vs 2-pt Pass try selection.
func set_try_choice(choice: CoachAI.TryChoice) -> void:
	try_choice = choice
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)


## Switches between Play Type and Formation browsing and resets the active tab to All.
func set_browse_mode(new_mode: BrowseMode) -> void:
	if new_mode == browse_mode:
		return
	browse_mode = new_mode
	if browse_mode == BrowseMode.PLAY_TYPE:
		filter = Filter.ALL
	else:
		formation_filter = ""
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
		if not _play_buttons.is_empty():
			_focus_play(0)


## Toggles between Play Type and Formation browse modes.
func toggle_browse_mode() -> void:
	set_browse_mode(BrowseMode.FORMATION if browse_mode == BrowseMode.PLAY_TYPE else BrowseMode.PLAY_TYPE)


## Switches the category tab and rebuilds the play list. Focus returns to the first play.
func set_filter(new_filter: Filter) -> void:
	if browse_mode == BrowseMode.PLAY_TYPE and new_filter == filter:
		return
	browse_mode = BrowseMode.PLAY_TYPE
	filter = new_filter
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
		if not _play_buttons.is_empty():
			_focus_play(0)


## Switches to Formation mode (if needed) and filters to the named formation ("" = All).
func set_formation_filter(formation_name: String) -> void:
	if browse_mode == BrowseMode.FORMATION and formation_filter == formation_name:
		return
	browse_mode = BrowseMode.FORMATION
	formation_filter = formation_name
	if _panel != null:
		_rebuild_grid()
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
		if not _play_buttons.is_empty():
			_focus_play(0)


func _step_tab() -> void:
	if browse_mode == BrowseMode.PLAY_TYPE:
		set_filter(((int(filter) + 1) % Filter.size()) as Filter)
	elif not _tab_buttons.is_empty():
		var current := 0
		if not formation_filter.is_empty():
			var idx := _formation_names.find(formation_filter)
			if idx >= 0:
				current = idx + 1
		var next := (current + 1) % _tab_buttons.size()
		set_formation_filter("" if next == 0 else _formation_names[next - 1])


## True when the play belongs under this Play Type tab.
static func play_matches_filter(play: Play, f: Filter) -> bool:
	match f:
		Filter.RUN:
			return play.category == Play.Category.RUN
		Filter.SHORT:
			return play.category == Play.Category.SHORT
		Filter.DEEP:
			return play.category == Play.Category.DEEP
		Filter.TRICK:
			return play.category == Play.Category.TRICK
		Filter.WALL:
			return play.wall_play
	return true


## True when the play's formation matches the selected formation name ("" matches all).
static func play_matches_formation(play: Play, formation_name: String) -> bool:
	if formation_name.is_empty():
		return true
	return play.formation != null and play.formation.display_name == formation_name


func get_tab_buttons() -> Array[Button]:
	return _tab_buttons.duplicate()


func get_mode_button() -> Button:
	return _mode_btn


func get_formation_names() -> Array[String]:
	return _formation_names.duplicate()


## The plays on offer now, in button order.
func get_shown_plays() -> Array[Play]:
	return _shown.duplicate()


## True when a try of this kind can use the play: a run try has no forward pass,
## a pass try is a pass play (Play.PASS_CATEGORIES).
static func play_fits_try(play: Play, choice: CoachAI.TryChoice) -> bool:
	var is_pass := play.category in Play.PASS_CATEGORIES
	return is_pass if choice == CoachAI.TryChoice.PASS else not is_pass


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
	var title_px := maxi(tuning.min_font_px, roundi(tuning.title_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	_title.add_theme_font_size_override(&"font_size", title_px)
	var card_min := Vector2(tuning.card_min_size_px.x * k, tuning.card_min_size_px.y * k)
	for btn: Button in _play_buttons:
		btn.custom_minimum_size = card_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
	for action_btn: Button in [_coach_btn, _flip_btn, _try_run_btn, _try_pass_btn, _view_btn, _replay_btn]:
		action_btn.add_theme_font_size_override(&"font_size", btn_px)
		action_btn.custom_minimum_size = Vector2(card_min.x * tuning.action_button_scale.x, card_min.y * tuning.action_button_scale.y)
	if _actions != null:
		_actions.add_theme_constant_override(&"h_separation", roundi(tuning.grid_gap_px.x * k))
		_actions.add_theme_constant_override(&"v_separation", roundi(tuning.grid_gap_px.y * 0.6 * k))
	var tab_px := maxi(tuning.min_font_px, roundi(btn_px * 0.78))
	var tab_min := Vector2(card_min.x * tuning.tab_button_scale.x, card_min.y * tuning.tab_button_scale.y)
	if _mode_btn != null:
		_mode_btn.add_theme_font_size_override(&"font_size", tab_px)
		_mode_btn.custom_minimum_size = tab_min
	for tab: Button in _tab_buttons:
		tab.add_theme_font_size_override(&"font_size", tab_px)
		tab.custom_minimum_size = tab_min
	_tab_row.add_theme_constant_override(&"h_separation", roundi(tuning.grid_gap_px.x * 0.6 * k))
	_tab_row.add_theme_constant_override(&"v_separation", roundi(tuning.grid_gap_px.y * 0.4 * k))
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
	var grid_size := _grid.get_combined_minimum_size()
	var scroll_bar_w := _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	_scroll.custom_minimum_size = Vector2(
		grid_size.x + scroll_bar_w, minf(grid_size.y, screen_height * tuning.grid_max_height_frac))
	_diagram.custom_minimum_size = Vector2(0.0, tuning.diagram_height_px * k)
	# Lower right, so the formations on the field stay in view (issue #114).
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	_panel.offset_bottom = -screen_height * tuning.bottom_margin_frac
	_panel.offset_right = -screen_height * tuning.side_margin_frac
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _on_phase_changed(phase: int, _previous: int, p_is_try: bool) -> void:
	if phase == MatchStateMachine.Phase.PLAY_CALL:
		if not playbook.is_empty():
			open(playbook, situation, p_is_try, replay_available)
	else:
		close()


func _on_play_clock_expired(phase: int) -> void:
	if phase == MatchStateMachine.Phase.PLAY_CALL and visible and not playbook.is_empty():
		select_coach_pick()


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


func _build() -> void:
	if tuning == null:
		tuning = DEFAULT_TUNING
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color
	_panel.add_theme_stylebox_override(&"panel", box)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = &"Layout"
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.name = &"Header"
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(header)

	_title = Label.new()
	_title.name = &"Title"
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_color_override(&"font_color", tuning.text_color)
	header.add_child(_title)

	_mode_btn = _make_button(&"BrowseMode", tuning.button_color)
	UiSfx.bind(_mode_btn)
	_mode_btn.pressed.connect(toggle_browse_mode)
	header.add_child(_mode_btn)

	_tab_row = GridContainer.new()
	_tab_row.name = &"TabRow"
	_tab_row.columns = TAB_COLUMNS
	_tab_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(_tab_row)

	_try_row = HBoxContainer.new()
	_try_row.name = &"TryRow"
	_try_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_try_row)

	_try_run_btn = _make_button(&"TryRun", tuning.button_color)
	UiSfx.bind(_try_run_btn)
	_try_run_btn.toggle_mode = true
	_try_run_btn.pressed.connect(func() -> void: set_try_choice(CoachAI.TryChoice.RUN))
	_try_row.add_child(_try_run_btn)

	_try_pass_btn = _make_button(&"TryPass", tuning.button_color)
	UiSfx.bind(_try_pass_btn)
	_try_pass_btn.toggle_mode = true
	_try_pass_btn.pressed.connect(func() -> void: set_try_choice(CoachAI.TryChoice.PASS))
	_try_row.add_child(_try_pass_btn)

	_diagram = PlayDiagram.new()
	_diagram.name = &"Diagram"
	_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_diagram)

	_grid = GridContainer.new()
	_grid.name = &"PlayGrid"
	_grid.columns = tuning.columns
	_scroll = ScrollContainer.new()
	_scroll.name = &"PlayScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_grid)
	vbox.add_child(_scroll)

	_actions = GridContainer.new()
	_actions.name = &"Actions"
	_actions.columns = 2
	_actions.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(_actions)

	_coach_btn = _make_button(&"CoachPick", tuning.coach_button_color)
	UiSfx.bind(_coach_btn)
	_coach_btn.pressed.connect(select_coach_pick)
	_actions.add_child(_coach_btn)

	_flip_btn = _make_button(&"Flip", tuning.button_color)
	UiSfx.bind_focus(_flip_btn)
	_flip_btn.pressed.connect(toggle_flip)
	_actions.add_child(_flip_btn)

	_view_btn = _make_button(&"ToggleView", tuning.button_color)
	UiSfx.bind(_view_btn)
	_view_btn.pressed.connect(toggle_view)
	_actions.add_child(_view_btn)

	_replay_btn = _make_button(&"ReplayLast", tuning.button_color)
	UiSfx.bind(_replay_btn)
	_replay_btn.pressed.connect(request_replay)
	_actions.add_child(_replay_btn)

	_rebuild_grid()
	_refresh_texts()


func _rebuild_grid() -> void:
	for btn: Button in _play_buttons:
		if is_instance_valid(btn):
			_grid.remove_child(btn)
			btn.free()
	_play_buttons.clear()
	_shown.clear()
	for play: Play in playbook:
		if play != null and (not is_try or play_fits_try(play, try_choice)):
			_shown.append(play)
	# A playbook with no play for this try (run try with only pass plays, or the
	# reverse) still has to be playable: show everything. On a run try the ball
	# has forward passes off, so a pass play's throw is simply not allowed.
	if _shown.is_empty():
		for play: Play in playbook:
			if play != null:
				_shown.append(play)
	_eligible = _shown.duplicate()
	_rebuild_tabs()
	if view == View.QUICK and not is_try:
		var count := tuning.quick_pick_count if tuning != null else 3
		_shown = pick_quick_plays(_eligible, situation, count, coach_tuning)
	elif _tabs_available():
		if browse_mode == BrowseMode.PLAY_TYPE and filter != Filter.ALL:
			_shown = _shown.filter(func(p: Play) -> bool: return play_matches_filter(p, filter))
		elif browse_mode == BrowseMode.FORMATION and not formation_filter.is_empty():
			_shown = _shown.filter(func(p: Play) -> bool: return play_matches_formation(p, formation_filter))
	for i in _shown.size():
		var btn := _make_button(StringName("Play%d" % i), tuning.button_color)
		var idx := i
		UiSfx.bind(btn)
		btn.pressed.connect(func() -> void: select_index(idx))
		btn.focus_entered.connect(func() -> void: _focus_play(idx))
		btn.mouse_entered.connect(func() -> void: _focus_play(idx))
		_grid.add_child(btn)
		_play_buttons.append(btn)
	_focused_idx = -1
	if _diagram != null:
		_diagram.set_play(null)
	_wire_focus()


func _rebuild_tabs() -> void:
	for tab: Button in _tab_buttons:
		if is_instance_valid(tab):
			_tab_row.remove_child(tab)
			tab.queue_free()
	_tab_buttons.clear()
	_formation_names.clear()
	var seen_forms := {}
	for play: Play in _eligible:
		if play != null and play.formation != null and not play.formation.display_name.is_empty():
			if not seen_forms.has(play.formation.display_name):
				seen_forms[play.formation.display_name] = true
				_formation_names.append(play.formation.display_name)
	_formation_names.sort()
	if not formation_filter.is_empty() and not seen_forms.has(formation_filter):
		formation_filter = ""

	if browse_mode == BrowseMode.PLAY_TYPE:
		for f: int in Filter.size():
			var tab := _make_button(StringName("Tab%d" % f), tuning.button_color)
			UiSfx.bind(tab)
			tab.toggle_mode = true
			tab.pressed.connect(func() -> void: set_filter(f as Filter))
			_tab_row.add_child(tab)
			_tab_buttons.append(tab)
	else:
		var all_tab := _make_button(&"Tab0", tuning.button_color)
		UiSfx.bind(all_tab)
		all_tab.toggle_mode = true
		all_tab.pressed.connect(func() -> void: set_formation_filter(""))
		_tab_row.add_child(all_tab)
		_tab_buttons.append(all_tab)
		for i in _formation_names.size():
			var form_name := _formation_names[i]
			var tab := _make_button(StringName("Tab%d" % (i + 1)), tuning.button_color)
			UiSfx.bind(tab)
			tab.toggle_mode = true
			tab.pressed.connect(func() -> void: set_formation_filter(form_name))
			_tab_row.add_child(tab)
			_tab_buttons.append(tab)


## Tabs only help on a normal offensive call: a try has its own Run / Pass row and
## defensive plays are not run / pass plays.
func _tabs_available() -> bool:
	return view == View.FULL and not is_try and not playbook.is_empty() and playbook[0] != null and playbook[0].is_offense()


## Explicit focus neighbors: mode toggle + tab grid (or try row when shown),
## then the play grid, then the 2-column action grid (Coach Pick / Flip / View / Replay).
func _wire_focus() -> void:
	var cols := maxi(1, tuning.columns)
	var n := _play_buttons.size()
	var tabs_on := _tabs_available()
	var top_above_plays: Array[Button] = []
	if is_try:
		top_above_plays.append_array([_try_run_btn, _try_pass_btn])
	elif tabs_on and not _tab_buttons.is_empty():
		var tcols := maxi(1, TAB_COLUMNS)
		var tn := _tab_buttons.size()
		var last_row_start := ((tn - 1) / tcols) * tcols
		for t in range(last_row_start, tn):
			top_above_plays.append(_tab_buttons[t])

	var bottom_row1: Array[Button] = [_coach_btn, _flip_btn]
	var bottom_row2: Array[Button] = []
	if not is_try and _view_btn != null:
		bottom_row2.append(_view_btn)
	if replay_available and _replay_btn != null:
		bottom_row2.append(_replay_btn)
	for i in n:
		var b := _play_buttons[i]
		_link(b, SIDE_LEFT, _play_buttons[i - 1] if i % cols > 0 else b)
		_link(b, SIDE_RIGHT, _play_buttons[i + 1] if i % cols < cols - 1 and i + 1 < n else b)
		var above: Button = _play_buttons[i - cols] if i >= cols else _nearest(top_above_plays, i % cols, b)
		var below: Button = _play_buttons[i + cols] if i + cols < n else _nearest(bottom_row1, i % cols, b)
		_link(b, SIDE_TOP, above)
		_link(b, SIDE_BOTTOM, below)

	var first: Button = _play_buttons[0] if n > 0 else null
	var last_row: Button = _play_buttons[maxi(0, n - 1)] if n > 0 else null
	if is_try:
		for j in top_above_plays.size():
			var b: Button = top_above_plays[j]
			_link(b, SIDE_LEFT, top_above_plays[maxi(0, j - 1)])
			_link(b, SIDE_RIGHT, top_above_plays[mini(top_above_plays.size() - 1, j + 1)])
			_link(b, SIDE_TOP, b)
			_link(b, SIDE_BOTTOM, first if first != null else _coach_btn)
	elif tabs_on:
		var tcols := maxi(1, TAB_COLUMNS)
		var tn := _tab_buttons.size()
		var plays_top_row: Array[Button] = []
		for p_i in mini(cols, n):
			plays_top_row.append(_play_buttons[p_i])
		_link(_mode_btn, SIDE_LEFT, _mode_btn)
		_link(_mode_btn, SIDE_RIGHT, _mode_btn)
		_link(_mode_btn, SIDE_TOP, _mode_btn)
		_link(_mode_btn, SIDE_BOTTOM, _tab_buttons[0] if tn > 0 else (first if first != null else _coach_btn))
		for t in tn:
			var tb := _tab_buttons[t]
			_link(tb, SIDE_LEFT, _tab_buttons[t - 1] if t % tcols > 0 else tb)
			_link(tb, SIDE_RIGHT, _tab_buttons[t + 1] if t % tcols < tcols - 1 and t + 1 < tn else tb)
			_link(tb, SIDE_TOP, _tab_buttons[t - tcols] if t >= tcols else _mode_btn)
			var below_tab: Button = _tab_buttons[t + tcols] if t + tcols < tn else _nearest(plays_top_row, t % tcols, _coach_btn)
			_link(tb, SIDE_BOTTOM, below_tab)

	var top_target: Button = last_row if last_row != null else (top_above_plays[0] if not top_above_plays.is_empty() else _coach_btn)
	for j in bottom_row1.size():
		var b: Button = bottom_row1[j]
		_link(b, SIDE_LEFT, bottom_row1[maxi(0, j - 1)])
		_link(b, SIDE_RIGHT, bottom_row1[mini(bottom_row1.size() - 1, j + 1)])
		_link(b, SIDE_TOP, top_target)
		_link(b, SIDE_BOTTOM, _nearest(bottom_row2, j, b))
	for j in bottom_row2.size():
		var b: Button = bottom_row2[j]
		_link(b, SIDE_LEFT, bottom_row2[maxi(0, j - 1)])
		_link(b, SIDE_RIGHT, bottom_row2[mini(bottom_row2.size() - 1, j + 1)])
		_link(b, SIDE_TOP, _nearest(bottom_row1, j, top_target))
		_link(b, SIDE_BOTTOM, b)


func _nearest(row: Array[Button], col: int, fallback: Button) -> Button:
	if row.is_empty():
		return fallback
	return row[mini(col, row.size() - 1)]


func _link(from: Control, side: Side, to: Control) -> void:
	from.set_focus_neighbor(side, from.get_path_to(to))


func _refresh_texts() -> void:
	var is_off := not playbook.is_empty() and playbook[0] != null and playbook[0].is_offense()
	if is_try:
		_title.text = _t(&"HUD_PICK_TRY")
	elif view == View.QUICK:
		_title.text = "%s · %s" % [_t(&"HUD_QUICK_CALL"), _t(&"HUD_PICK_PLAY_OFFENSE" if is_off else &"HUD_PICK_PLAY_DEFENSE")]
	elif is_off:
		_title.text = _t(&"HUD_PICK_PLAY_OFFENSE")
	else:
		_title.text = _t(&"HUD_PICK_PLAY_DEFENSE")

	_try_row.visible = is_try
	var tabs_on := _tabs_available()
	_tab_row.visible = tabs_on
	if _mode_btn != null:
		_mode_btn.visible = tabs_on
		_mode_btn.text = _t(MODE_KEYS[browse_mode])
	if browse_mode == BrowseMode.PLAY_TYPE:
		for f in _tab_buttons.size():
			_tab_buttons[f].text = _t(FILTER_KEYS[f])
			_tab_buttons[f].set_pressed_no_signal(f == int(filter))
	else:
		if not _tab_buttons.is_empty():
			_tab_buttons[0].text = _t(&"HUD_TAB_ALL")
			_tab_buttons[0].set_pressed_no_signal(formation_filter.is_empty())
		for i in _formation_names.size():
			var tab_i := i + 1
			if tab_i < _tab_buttons.size():
				_tab_buttons[tab_i].text = _formation_names[i].to_upper()
				_tab_buttons[tab_i].set_pressed_no_signal(_formation_names[i] == formation_filter)
	_try_run_btn.text = _t(&"HUD_TRY_RUN")
	_try_pass_btn.text = _t(&"HUD_TRY_PASS")
	_try_run_btn.set_pressed_no_signal(try_choice == CoachAI.TryChoice.RUN)
	_try_pass_btn.set_pressed_no_signal(try_choice == CoachAI.TryChoice.PASS)

	_coach_btn.text = _t(&"HUD_COACH_PICK")
	_flip_btn.text = _t(&"HUD_FLIP_ON") if is_flipped else _t(&"HUD_FLIP_OFF")
	if _view_btn != null:
		_view_btn.visible = not is_try
		_view_btn.text = _t(&"HUD_FULL_PLAYBOOK") if view == View.QUICK else _t(&"HUD_BACK_QUICK")
	if _replay_btn != null:
		_replay_btn.visible = replay_available
		_replay_btn.text = _t(&"HUD_REPLAY_LAST")

	const QUICK_HINTS := ["1/A", "2/X", "3/Y", "4"]
	var btn_i := 0
	for play: Play in _shown:
		if btn_i >= _play_buttons.size():
			break
		var cat_key: StringName = CATEGORY_KEYS.get(play.category, &"HUD_CAT_RUN")
		if view == View.QUICK and not is_try and btn_i < QUICK_HINTS.size():
			_play_buttons[btn_i].text = "[%s] %s\n[%s]" % [QUICK_HINTS[btn_i], play.display_name, _t(cat_key)]
		else:
			_play_buttons[btn_i].text = "%s\n[%s]" % [play.display_name, _t(cat_key)]
		btn_i += 1


func _make_button(btn_name: StringName, bg_color: Color) -> Button:
	var btn := Button.new()
	btn.name = String(btn_name)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_color
	normal.set_corner_radius_all(tuning.panel_corner_px)
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	focused.set_corner_radius_all(tuning.panel_corner_px)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"focus", focused)
	var selected := StyleBoxFlat.new()
	selected.bg_color = tuning.selected_color
	selected.set_corner_radius_all(tuning.panel_corner_px)
	btn.add_theme_stylebox_override(&"pressed", selected)
	btn.add_theme_color_override(&"font_color", tuning.text_color)
	return btn


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
