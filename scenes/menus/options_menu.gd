# The settings screen (issue #140, docs/gdd/12): a panel with four tabs,
# Gameplay, Video, Audio (issue #447) and Controls (issue #236). Video holds
# window mode, resolution and V-sync (applied by DisplayApplier through
# GameSettings); Audio holds the six volume sliders that AudioService follows.
# Each Gameplay and Video row edits one GameSettings
# value and is built from the setting's limits in
# data/settings/default_settings.tres, so a new setting needs a translation
# key and a line in GAMEPLAY_ROWS, not new UI code. Changes are saved by
# GameSettings (0.5 s debounce). Match rules read these options when a game
# starts, so the screen says changes apply from the next game. The Controls
# tab lists every action InputService registered from
# data/input/default_bindings.tres: clicking a row listens for the next key or
# pad button, binds it through InputService (which saves it) and warns when
# another action already uses it (decision 0013: warn, never block). Reset to
# Defaults puts every action back.
#
# Controller and keyboard only: up and down walk the tab buttons, the rows and
# Back; left and right (or accept) change the value; cancel or Back closes.
# While a row is listening it eats all input until a bindable key or button,
# or cancel (Escape / pad B). It keeps running while the tree is paused, so it
# works from the pause menu. Every word comes from translations/hud.csv;
# sizes come from data/ui/end_of_game_tuning.tres.
class_name OptionsMenu
extends Control

## The player closed the screen (Back or cancel).
signal closed

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
const InputServiceScript := preload("res://scripts/autoload/input_service.gd")
const SECTION := &"gameplay"
const VIDEO_SECTION := &"video"
const GAMEPLAY_TAB := &"gameplay"
const VIDEO_TAB := &"video"
const AUDIO_TAB := &"audio"
const CONTROLS_TAB := &"controls"
## Tab order, left to right, and the translation key of each tab's name.
const TABS: Array[StringName] = [GAMEPLAY_TAB, VIDEO_TAB, AUDIO_TAB, CONTROLS_TAB]
const TAB_TITLES := {
	GAMEPLAY_TAB: &"HUD_OPT_TAB_GAMEPLAY", VIDEO_TAB: &"HUD_OPT_TAB_VIDEO",
	AUDIO_TAB: &"HUD_OPT_TAB_AUDIO", CONTROLS_TAB: &"HUD_OPT_TAB_CONTROLS",
}
## The hint under each tab.
const _NOTES := {
	GAMEPLAY_TAB: &"HUD_OPT_NEXT_GAME_NOTE", VIDEO_TAB: &"HUD_OPT_VIDEO_NOTE",
	AUDIO_TAB: &"HUD_OPT_AUDIO_NOTE", CONTROLS_TAB: &"HUD_CTRL_HINT",
}
const AUDIO_SECTION := &"audio"
const VOLUME_STEP := 0.05
## The Gameplay tab, top to bottom. `shown_if` shows a row only when
## another setting has that value.
const GAMEPLAY_ROWS: Array[Dictionary] = [
	{"key": &"quarter_minutes", "title": &"HUD_OPT_QUARTER_LENGTH"},
	{"key": &"game_length", "title": &"HUD_OPT_GAME_LENGTH"},
	{"key": &"first_to_points", "title": &"HUD_OPT_FIRST_TO", "shown_if": [&"game_length", &"first_to"]},
	{"key": &"mercy_rule", "title": &"HUD_OPT_MERCY_RULE"},
	{"key": &"auto_switch", "title": &"HUD_OPT_AUTO_SWITCH"},
	{"key": &"screen_shake", "title": &"HUD_OPT_SCREEN_SHAKE"},
	{"key": &"hit_cam", "title": &"HUD_OPT_HIT_CAM"},
]
## The Video tab. `section` says which GameSettings section a row edits.
const VIDEO_ROWS: Array[Dictionary] = [
	{"key": &"window_mode", "title": &"HUD_OPT_WINDOW_MODE", "section": VIDEO_SECTION},
	{"key": &"resolution", "title": &"HUD_OPT_RESOLUTION", "section": VIDEO_SECTION,
		"shown_if": [&"window_mode", &"windowed"]},
	{"key": &"vsync", "title": &"HUD_OPT_VSYNC", "section": VIDEO_SECTION},
]
## The Audio tab: one slider per bus, in mixer order.
const AUDIO_ROWS: Array[Dictionary] = [
	{"key": &"master_volume", "title": &"HUD_OPT_VOL_MASTER"},
	{"key": &"music_volume", "title": &"HUD_OPT_VOL_MUSIC"},
	{"key": &"sfx_volume", "title": &"HUD_OPT_VOL_SFX"},
	{"key": &"announcer_volume", "title": &"HUD_OPT_VOL_ANNOUNCER"},
	{"key": &"crowd_volume", "title": &"HUD_OPT_VOL_CROWD"},
	{"key": &"ui_volume", "title": &"HUD_OPT_UI_VOLUME"},
]
## Stick axes are not in InputService.CONTROLLER_LABELS, so a stick binding is
## labelled with its stick's prompt text (LS/RS) plus a direction word.
const STICK_AXES := {
	&"left_x": &"left_stick", &"left_y": &"left_stick",
	&"right_x": &"right_stick", &"right_y": &"right_stick",
}
## Direction words per stick axis, + first then -.
const STICK_DIRS := {
	&"left_x": [&"HUD_CTRL_DIR_RIGHT", &"HUD_CTRL_DIR_LEFT"],
	&"left_y": [&"HUD_CTRL_DIR_DOWN", &"HUD_CTRL_DIR_UP"],
	&"right_x": [&"HUD_CTRL_DIR_RIGHT", &"HUD_CTRL_DIR_LEFT"],
	&"right_y": [&"HUD_CTRL_DIR_DOWN", &"HUD_CTRL_DIR_UP"],
}

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
## The settings store. Null means the GameSettings autoload; tests pass their own.
## Set it before the menu enters the tree.
var settings: Node = null
## The input system. Null means the InputService autoload; tests pass their own.
## Set it before the menu enters the tree.
var input_service: Node = null

var _backdrop: ColorRect
var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _tab_label: Label
var _note_label: Label
var _back_btn: Button
## Screen size for the resolution list; (-1, -1) asks the display server.
## Tests set it. Resolutions bigger than the screen are not offered.
var screen_size := Vector2i(-1, -1)
var _sliders: Dictionary = {}  # audio setting key -> HSlider
var _slider_names: Dictionary = {}  # audio setting key -> Label
var _slider_values: Dictionary = {}  # audio setting key -> Label
var _boxes: Dictionary = {}  # tab -> its content Control
var _rows: Dictionary = {}  # setting key -> OptionRow
var _tab := GAMEPLAY_TAB
## The action waiting for a key while a binding row listens, or &"" for none.
var _listening_action := &""
var _tab_buttons: Dictionary = {}  # tab -> Button
var _tabs_box: HBoxContainer
var _controls_area: VBoxContainer
var _tab_scroll: ScrollContainer
var _tab_content: VBoxContainer
var _scroll: ScrollContainer
var _advanced_video_btn: Button
var _advanced_video_menu: AdvancedVideoMenu
var _bind_box: HBoxContainer
var _bind_columns: Array[VBoxContainer] = []
var _keybind_rows: Dictionary = {}  # action -> KeybindRow
var _reset_btn: Button
var _last_screen_height: float = -1.0
var _last_screen_width: float = -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	if input_service == null:
		input_service = get_node_or_null(^"/root/InputService")
	if tuning != null:
		for problem: String in tuning.validate():
			push_error("OptionsMenu: invalid tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		refresh()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		close_advanced_video()


func _unhandled_input(event: InputEvent) -> void:
	if visible and not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## While a binding row is listening, every input is ours: it cannot move the
## focus, step a row or close the menu. Runs before the GUI and before
## _unhandled_input, so marking the event handled ends both paths.
func _input(event: InputEvent) -> void:
	if not visible or _listening_action == &"":
		return
	get_viewport().set_input_as_handled()
	_listen(event)


## Feeds one input event to listening mode (tests call this directly, since
## headless runs do not produce real input events).
func handle_listen_event(event: InputEvent) -> void:
	_listen(event)


func _listen(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _wants_cancel(event):
		_stop_listening()
		return
	if (event is InputEventKey or event is InputEventMouseButton) and not event.is_pressed():
		return
	var service := _input_service()
	if not service.rebind_to_event(_listening_action, event):
		return  # cannot be bound (stick under the threshold, mouse move): keep waiting
	var binding := InputServiceScript.event_to_binding(event)
	var kind := InputServiceScript.kind_of_event(event)
	var conflicts: Array[StringName] = service.find_conflicts(_listening_action, kind, binding)
	_stop_listening()
	_warn_conflicts(conflicts)


## Cancel means the ui_cancel action (pad B too) or the Escape key itself.
## The key check is needed because ui_cancel stores a logical keycode, while
## key events carry a physical one, and the two do not always match.
func _wants_cancel(event: InputEvent) -> bool:
	if event.is_action_pressed(&"ui_cancel"):
		return true
	if event is InputEventKey and event.is_pressed():
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		return code == KEY_ESCAPE
	return false


## Stops waiting for a key and puts the rows back to the current bindings.
func _stop_listening() -> void:
	_listening_action = &""
	refresh()


func _warn_conflicts(conflicts: Array[StringName]) -> void:
	if conflicts.is_empty():
		return
	var names := PackedStringArray()
	for action: StringName in conflicts:
		names.append(_action_title(action))
	_note_label.text = _t(&"HUD_CTRL_CONFLICT_FMT").format({"actions": ", ".join(names)})


## Opens the Advanced Video testing screen (#692) over OptionsMenu.
func open_advanced_video() -> AdvancedVideoMenu:
	if _advanced_video_menu != null and is_instance_valid(_advanced_video_menu):
		return _advanced_video_menu
	var menu := AdvancedVideoMenu.new()
	menu.name = &"AdvancedVideoMenu"
	menu.settings = settings
	menu.closed.connect(func() -> void:
		_advanced_video_menu = null
		if is_instance_valid(_advanced_video_btn):
			_advanced_video_btn.grab_focus())
	add_child(menu)
	_advanced_video_menu = menu
	return menu


## Closes and frees the Advanced Video sub-screen if open.
func close_advanced_video() -> void:
	if _advanced_video_menu != null and is_instance_valid(_advanced_video_menu):
		_advanced_video_menu.queue_free()
	_advanced_video_menu = null


## Returns the Advanced Video button on the Video tab.
func get_advanced_video_button() -> Button:
	return _advanced_video_btn


## Shows the screen with the first row focused.
func open() -> void:
	refresh()
	apply_sizes(get_viewport_rect().size.y)
	visible = true
	_focus_first()


## Hides the screen and tells the owner. A listening row stops waiting.
func close() -> void:
	close_advanced_video()
	if not visible:
		return
	_listening_action = &""
	UiSfx.play(&"ui_cancel")
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_panel() -> PanelContainer:
	return _panel


func get_back_button() -> Button:
	return _back_btn


## The tab button for one of TABS.
func get_tab_button(tab: StringName) -> Button:
	return _tab_buttons.get(tab)


## The row for a setting key, or null.
func get_row(key: StringName) -> OptionRow:
	return _rows.get(key)


## The row that rebinds one action, or null.
func get_keybind_row(action: StringName) -> KeybindRow:
	return _keybind_rows.get(action)


## The Reset to Defaults button of the Controls tab.
func get_reset_button() -> Button:
	return _reset_btn


## True while a binding row waits for a key or button.
func is_listening() -> bool:
	return _listening_action != &""


## The action a binding row is waiting for, or &"" for none.
func get_listening_action() -> StringName:
	return _listening_action


## Shows the actions list of both tabs, top to bottom.
func get_actions_list() -> Array[StringName]:
	return _actions()


## Listening for a new binding for one action (row click or accept).
func start_listening(action: StringName) -> void:
	var service := _input_service()
	if service == null or _listening_action != &"" or not service.has_action(action):
		return
	_listening_action = action
	var row: KeybindRow = _keybind_rows[action]
	row.set_texts(_action_title(action), _t(&"HUD_CTRL_LISTENING"))


## Puts every binding back to the defaults (InputService saves that too).
func _on_reset_pressed() -> void:
	_input_service().reset_all()
	refresh()


## Shows the other tab and keeps the focus where it is (on the tab buttons).
func switch_tab(tab: StringName) -> void:
	if _tab == tab:
		return
	_tab = tab
	refresh()


## The tab buttons, the showing rows and Back, top to bottom.
func get_focusables() -> Array[Control]:
	var out: Array[Control] = []
	for tab: StringName in TABS:
		out.append(_tab_buttons[tab])
	if _tab == AUDIO_TAB:
		for row_def: Dictionary in AUDIO_ROWS:
			out.append(_sliders[row_def["key"]])
	elif _tab != CONTROLS_TAB:
		for row_def: Dictionary in _option_rows():
			var row: OptionRow = _rows[row_def["key"]]
			if row.visible and _tab_of(row_def) == _tab:
				out.append(row)
		if _tab == VIDEO_TAB and _advanced_video_btn != null and _advanced_video_btn.visible:
			out.append(_advanced_video_btn)
	elif _reset_btn != null:
		for action: StringName in _actions():
			out.append(_keybind_rows[action])
		out.append(_reset_btn)
	out.append(_back_btn)
	return out


## Writes the settings into the rows and hides rows that do not apply.
func refresh() -> void:
	if _panel == null:
		return
	_title_label.text = _t(&"HUD_OPT_TITLE")
	_tab_label.text = _t(TAB_TITLES[_tab])
	_note_label.text = _t(_NOTES[_tab])
	_back_btn.text = _t(&"HUD_OPT_BACK")
	_style_tabs()
	for tab: StringName in _boxes:
		(_boxes[tab] as Control).visible = tab == _tab
	if _tab_scroll != null:
		_tab_scroll.visible = _tab != CONTROLS_TAB
	for row_def: Dictionary in AUDIO_ROWS:
		var vkey: StringName = row_def["key"]
		var slider: HSlider = _sliders[vkey]
		(_slider_names[vkey] as Label).text = _t(row_def["title"])
		slider.accessibility_name = (_slider_names[vkey] as Label).text
		if settings != null:
			slider.set_value_no_signal(float(settings.get_value(AUDIO_SECTION, vkey)))
		(_slider_values[vkey] as Label).text = _percent_text(slider.value)
	for row_def: Dictionary in _option_rows():
		var key: StringName = row_def["key"]
		var section := _section_of(row_def)
		var row: OptionRow = _rows[key]
		row.visible = _row_applies(row_def)
		if settings != null and settings.has_setting(section, key):
			row.set_texts(_t(row_def["title"]), _value_text(key, settings.get_value(section, key)))
	if _advanced_video_btn != null:
		_advanced_video_btn.text = _t(&"HUD_OPT_ADVANCED_VIDEO_FMT").format({"count": AdvancedVideoApplier.SETTING_DEFS.size()})
	if _reset_btn != null:
		_reset_btn.text = _t(&"HUD_CTRL_RESET")
		for action: StringName in _actions():
			var row: KeybindRow = _keybind_rows[action]
			if _listening_action == action:
				row.set_texts(_action_title(action), _t(&"HUD_CTRL_LISTENING"))
			else:
				row.set_texts(_action_title(action), _bindings_text(action))
	_wire_focus()
	if _last_screen_height > 0.0:
		apply_sizes(_last_screen_height, _last_screen_width)


## Steps a setting one choice (or one unit) up or down. wrap goes round the ends
## (accept); a stick or d-pad step stops at them.
func step(key: StringName, direction: int, wrap: bool) -> void:
	var section := _section_of_key(key)
	if settings == null or not settings.has_setting(section, key):
		return
	var current: Variant = settings.get_value(section, key)
	var choices := _choices(key)
	if choices.is_empty():
		return
	var i := choices.find(current)
	if i < 0:
		i = 0
	var j := i + direction
	if wrap:
		j = posmod(j, choices.size())
	else:
		j = clampi(j, 0, choices.size() - 1)
	settings.set_value(section, key, choices[j])
	refresh()


## Scales fonts, padding and button sizes for a viewport size (720 p = 1:1).
func apply_sizes(screen_height: float, screen_width: float = -1.0) -> void:
	if _panel == null or tuning == null:
		return
	var w := screen_width if screen_width > 0.0 else (get_viewport_rect().size.x if is_inside_tree() else screen_height * (16.0 / 9.0))
	_last_screen_height = screen_height
	_last_screen_width = w
	var k := minf(maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX, maxf(w, 1.0) / 1280.0)
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var small_px := maxi(tuning.min_font_px, roundi(tuning.title_font_size * k))
	# Keybind rows are smaller than option rows: ten must fit a column beside
	# the title, tabs, note and buttons at 1280x720 and 1280x800.
	var bind_px := maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k))
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_tab_label.add_theme_font_size_override(&"font_size", small_px)
	_note_label.add_theme_font_size_override(&"font_size", small_px)
	var pad_x := tuning.panel_padding_px.x * k
	var pad_y := tuning.panel_padding_px.y * 0.75 * k
	var max_inner_w := maxf(w - pad_x * 2.0 - 24.0, 200.0)
	for vkey: StringName in _sliders:
		(_slider_names[vkey] as Label).add_theme_font_size_override(&"font_size", small_px)
		(_slider_values[vkey] as Label).add_theme_font_size_override(&"font_size", small_px)
		(_slider_names[vkey] as Label).custom_minimum_size.x = btn_min_x_for_labels(k)
		(_slider_values[vkey] as Label).custom_minimum_size.x = small_px * 3.2
		(_sliders[vkey] as HSlider).custom_minimum_size = Vector2(tuning.button_min_size_px.x * k * 2.2, small_px * 1.6)
	var sep := roundi(tuning.content_gap_px * k * 0.5)
	_vbox.add_theme_constant_override(&"separation", sep)
	for tab_key: StringName in [GAMEPLAY_TAB, VIDEO_TAB, AUDIO_TAB]:
		if _boxes.has(tab_key):
			(_boxes[tab_key] as VBoxContainer).add_theme_constant_override(&"separation", sep)
	var corner := roundi(tuning.panel_corner_px * k)
	var btn_w := minf(tuning.button_min_size_px.x * k * 3.4, max_inner_w)
	var btn_min := Vector2(btn_w, tuning.button_min_size_px.y * 0.78 * k)
	var tab_gap := roundi(tuning.button_gap_px * k)
	var tab_w := minf(tuning.button_min_size_px.x * k * 1.35, (max_inner_w - tab_gap * (TABS.size() - 1)) / float(TABS.size()))
	var tab_min := Vector2(tab_w, tuning.button_min_size_px.y * k * 0.64)
	var bind_w := minf(tuning.button_min_size_px.x * k * 1.7, (max_inner_w - 24.0) * 0.5)
	var bind_min := Vector2(bind_w, bind_px * 1.6)
	var reset_min := Vector2(tuning.button_min_size_px.x * k * 1.7, tuning.button_min_size_px.y * k * 0.7)
	_tabs_box.add_theme_constant_override(&"separation", tab_gap)
	for box: VBoxContainer in _bind_columns:
		box.add_theme_constant_override(&"separation", roundi(bind_px * 0.5))
	var buttons: Array[Button] = [_back_btn]
	if _advanced_video_btn != null:
		buttons.append(_advanced_video_btn)
	for row: OptionRow in _rows.values():
		buttons.append(row)
	for btn: Button in buttons:
		btn.custom_minimum_size = btn_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
		_round_corners(btn, corner)
	for tab: StringName in _tab_buttons:
		var tab_btn: Button = _tab_buttons[tab]
		tab_btn.custom_minimum_size = tab_min
		tab_btn.add_theme_font_size_override(&"font_size", small_px)
		_round_corners(tab_btn, corner)
	for row: KeybindRow in _keybind_rows.values():
		row.custom_minimum_size = bind_min
		row.add_theme_font_size_override(&"font_size", bind_px)
		_round_corners(row, corner)
	if _advanced_video_btn != null:
		_advanced_video_btn.text = _t(&"HUD_OPT_ADVANCED_VIDEO_FMT").format({"count": AdvancedVideoApplier.SETTING_DEFS.size()})
	if _reset_btn != null:
		_reset_btn.custom_minimum_size = reset_min
		_reset_btn.add_theme_font_size_override(&"font_size", btn_px)
		_round_corners(_reset_btn, corner)
	# Measure the room the scrolls get from the real layout instead of adding
	# up the pieces by hand: with both scrolls emptied, the panel's minimum
	# height is everything around them (title, tabs, note, reset, Back, gaps
	# and padding). A hand-built sum drifted ~13 px short at small heights.
	var box := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	if box != null:
		box.set_corner_radius_all(corner)
		box.content_margin_left = pad_x
		box.content_margin_right = pad_x
		box.content_margin_top = pad_y
		box.content_margin_bottom = pad_y
	if _tab_scroll != null:
		_tab_scroll.custom_minimum_size = Vector2.ZERO
	if _scroll != null:
		_scroll.custom_minimum_size.y = 0.0
	var chrome := _panel.get_combined_minimum_size().y
	var room := maxf(screen_height * 0.94 - chrome, 0.0)
	if _tab_scroll != null and _tab_content != null:
		var content_size := _tab_content.get_combined_minimum_size()
		_tab_scroll.custom_minimum_size = Vector2(minf(maxf(btn_w, content_size.x), max_inner_w), minf(content_size.y, maxf(room, btn_min.y * 2.0)))
	if _scroll != null:
		# The binding columns scroll when they are taller than the room left.
		_scroll.custom_minimum_size.y = minf(maxf(room, bind_px * 4.0), _bind_box.get_combined_minimum_size().y)
	_panel.custom_minimum_size = Vector2.ZERO
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


## Width of an audio slider's name label: the longest name must fit.
func btn_min_x_for_labels(k: float) -> float:
	return tuning.button_min_size_px.x * k * 1.5


func _on_viewport_resized() -> void:
	var vp := get_viewport_rect().size
	apply_sizes(vp.y, vp.x)


func _row_applies(row_def: Dictionary) -> bool:
	if not row_def.has("shown_if") or settings == null:
		return true
	var cond: Array = row_def["shown_if"]
	var section := _section_of(row_def)
	return settings.has_setting(section, cond[0]) and settings.get_value(section, cond[0]) == cond[1]


## Every row that steps through choices, on the Gameplay and Video tabs.
func _option_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(GAMEPLAY_ROWS)
	out.append_array(VIDEO_ROWS)
	return out


func _section_of(row_def: Dictionary) -> StringName:
	return row_def.get("section", SECTION)


func _tab_of(row_def: Dictionary) -> StringName:
	return VIDEO_TAB if _section_of(row_def) == VIDEO_SECTION else GAMEPLAY_TAB


func _section_of_key(key: StringName) -> StringName:
	for row_def: Dictionary in _option_rows():
		if row_def["key"] == key:
			return _section_of(row_def)
	return SECTION


func _percent_text(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


## The size of the screen the window is on, or ZERO when unknown (headless).
func _screen_size() -> Vector2i:
	if screen_size != Vector2i(-1, -1):
		return screen_size
	if DisplayServer.get_name() == "headless":
		return Vector2i.ZERO
	return DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())


## Every value a setting can take, in order, from its limits.
func _choices(key: StringName) -> Array:
	var section := _section_of_key(key)
	var current: Variant = settings.get_value(section, key)
	var limits: Dictionary = settings.get_limits(section, key)
	if limits.has("options") and key == &"resolution":
		# Only sizes the screen can hold, plus the saved one so it never vanishes.
		var fits: Array = []
		for option: Variant in limits["options"]:
			if option == current or DisplayApplier.fits_screen(
					DisplayApplier.parse_resolution(str(option)), _screen_size()):
				fits.append(option)
		return fits
	if limits.has("options"):
		return (limits["options"] as Array).duplicate()
	if typeof(current) == TYPE_BOOL:
		return [false, true]
	if limits.has("min") and limits.has("max") and typeof(current) == TYPE_INT:
		var out: Array = []
		for v in range(int(limits["min"]), int(limits["max"]) + 1):
			out.append(v)
		return out
	return []


func _value_text(key: StringName, value: Variant) -> String:
	if typeof(value) == TYPE_BOOL:
		return _t(&"HUD_OPT_ON" if value else &"HUD_OPT_OFF")
	if key == &"resolution":
		return str(value).replace("x", " x ")
	if key == &"quarter_minutes":
		return _t(&"HUD_OPT_MINUTES_FMT").format({"minutes": value})
	if typeof(value) == TYPE_STRING_NAME or typeof(value) == TYPE_STRING:
		return _t(StringName("HUD_OPT_VALUE_%s" % String(value).to_upper()))
	return str(value)


func _focus_first() -> void:
	var list := get_focusables()
	if not list.is_empty():
		list[0].grab_focus()


## Up and down walk the showing rows and wrap round.
func _wire_focus() -> void:
	var list := get_focusables()
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].set_focus_neighbor(SIDE_TOP, list[i].get_path_to(prev))
		list[i].set_focus_neighbor(SIDE_BOTTOM, list[i].get_path_to(next))
		list[i].set_focus_neighbor(SIDE_LEFT, list[i].get_path_to(list[i]))
		list[i].set_focus_neighbor(SIDE_RIGHT, list[i].get_path_to(list[i]))


func _build() -> void:
	if tuning == null:
		tuning = DEFAULT_TUNING
	_backdrop = ColorRect.new()
	_backdrop.name = &"Backdrop"
	_backdrop.color = tuning.backdrop_color
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color
	_panel.add_theme_stylebox_override(&"panel", box)
	add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.name = &"Layout"
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_vbox)

	_title_label = _label(&"Title", tuning.accent_color)
	_tab_label = _label(&"Tab", tuning.text_color)
	_tabs_box = HBoxContainer.new()
	_tabs_box.name = &"Tabs"
	_tabs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_child(_tabs_box)
	for tab: StringName in TABS:
		var btn := Button.new()
		btn.name = String(tab).capitalize() + "Tab"
		_style_button(btn)
		btn.pressed.connect(func() -> void: switch_tab(tab))
		_tabs_box.add_child(btn)
		_tab_buttons[tab] = btn
	_tab_scroll = ScrollContainer.new()
	_tab_scroll.name = &"TabScroll"
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.follow_focus = true
	_vbox.add_child(_tab_scroll)
	_tab_content = VBoxContainer.new()
	_tab_content.name = &"TabContent"
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_scroll.add_child(_tab_content)
	for tab: StringName in [GAMEPLAY_TAB, VIDEO_TAB]:
		var tab_box := VBoxContainer.new()
		tab_box.name = String(tab).capitalize() + "Rows"
		_tab_content.add_child(tab_box)
		_boxes[tab] = tab_box
		for row_def: Dictionary in _option_rows():
			if _tab_of(row_def) != tab:
				continue
			var key: StringName = row_def["key"]
			var row := OptionRow.new()
			row.name = String(key)
			_style_button(row)
			row.stepped.connect(func(direction: int, wrap: bool) -> void: step(key, direction, wrap))
			tab_box.add_child(row)
			_rows[key] = row
		if tab == VIDEO_TAB:
			_advanced_video_btn = Button.new()
			_advanced_video_btn.name = &"AdvancedVideo"
			_advanced_video_btn.text = _t(&"HUD_OPT_ADVANCED_VIDEO_FMT").format({"count": AdvancedVideoApplier.SETTING_DEFS.size()})
			_style_button(_advanced_video_btn)
			UiSfx.bind_focus(_advanced_video_btn)
			_advanced_video_btn.pressed.connect(open_advanced_video)
			tab_box.add_child(_advanced_video_btn)
	var audio_box := VBoxContainer.new()
	audio_box.name = &"AudioRows"
	_tab_content.add_child(audio_box)
	_boxes[AUDIO_TAB] = audio_box
	for row_def: Dictionary in AUDIO_ROWS:
		var key: StringName = row_def["key"]
		var line := HBoxContainer.new()
		audio_box.add_child(line)
		var name_label := Label.new()
		name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		name_label.add_theme_color_override(&"font_color", tuning.text_color)
		line.add_child(name_label)
		var slider := HSlider.new()
		slider.name = String(key).capitalize().replace(" ", "")
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.max_value = 1.0
		slider.step = VOLUME_STEP
		slider.focus_mode = Control.FOCUS_ALL
		slider.focus_entered.connect(UiSfx.play.bind(&"ui_focus"))
		slider.value_changed.connect(_on_volume_changed.bind(key))
		line.add_child(slider)
		var value_label := Label.new()
		value_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_color_override(&"font_color", tuning.text_color)
		line.add_child(value_label)
		_sliders[key] = slider
		_slider_names[key] = name_label
		_slider_values[key] = value_label

	_controls_area = VBoxContainer.new()
	_controls_area.name = &"ControlsArea"
	_boxes[CONTROLS_TAB] = _controls_area
	_vbox.add_child(_controls_area)
	if _input_service() != null:
		# The action list is longer than one screen (30 actions), so the two
		# columns scroll. Follow focus keeps the walked row visible on a pad.
		_scroll = ScrollContainer.new()
		_scroll.name = &"BindScroll"
		_scroll.follow_focus = true
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_controls_area.add_child(_scroll)
		_bind_box = HBoxContainer.new()
		_bind_box.name = &"BindColumns"
		_bind_box.alignment = BoxContainer.ALIGNMENT_CENTER
		_scroll.add_child(_bind_box)
		var actions := _actions()
		var half := ceili(actions.size() / 2.0)
		for column: int in 2:
			var list := VBoxContainer.new()
			list.name = &"BindColumn%d" % (column + 1)
			list.alignment = BoxContainer.ALIGNMENT_CENTER
			_bind_box.add_child(list)
			_bind_columns.append(list)
		for i in actions.size():
			var action: StringName = actions[i]
			var row := KeybindRow.new()
			row.name = String(action)
			row.action = action
			_style_button(row)
			row.rebind_requested.connect(start_listening)
			_bind_columns[0 if i < half else 1].add_child(row)
			_keybind_rows[action] = row
		_reset_btn = Button.new()
		_reset_btn.name = &"Reset"
		_style_button(_reset_btn)
		_reset_btn.pressed.connect(_on_reset_pressed)
		_controls_area.add_child(_reset_btn)
	_note_label = _label(&"Note", tuning.text_color)
	_back_btn = Button.new()
	_back_btn.name = &"Back"
	_style_button(_back_btn)
	UiSfx.bind_focus(_back_btn)
	_back_btn.pressed.connect(close)
	_vbox.add_child(_back_btn)
	refresh()


func _on_volume_changed(value: float, key: StringName) -> void:
	(_slider_values[key] as Label).text = _percent_text(value)
	if settings != null and settings.set_value(AUDIO_SECTION, key, value):
		UiSfx.play(&"ui_confirm")


## The active tab lights up in the accent colour; the other stays dim.
func _style_tabs() -> void:
	for tab: StringName in _tab_buttons:
		var btn: Button = _tab_buttons[tab]
		var active := tab == _tab
		var title := _t(TAB_TITLES[tab])
		btn.text = "[ %s ]" % title if active else "  %s  " % title
		btn.add_theme_color_override(&"font_color", tuning.accent_color if active else tuning.text_color)


func _label(label_name: StringName, color: Color) -> Label:
	var l := Label.new()
	l.name = String(label_name)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override(&"font_color", color)
	_vbox.add_child(l)
	return l


func _style_button(btn: Button) -> void:
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = tuning.button_color
	normal.set_corner_radius_all(tuning.panel_corner_px)
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	focused.set_corner_radius_all(tuning.panel_corner_px)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"focus", focused)
	btn.add_theme_stylebox_override(&"pressed", focused)
	btn.add_theme_color_override(&"font_color", tuning.text_color)


func _round_corners(btn: Button, corner: int) -> void:
	for style_name: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
		var sb := btn.get_theme_stylebox(style_name) as StyleBoxFlat
		if sb != null:
			sb.set_corner_radius_all(corner)


func _input_service() -> Node:
	return input_service


## Every gameplay action, in the order data/input/default_bindings.tres lists
## them (move, turbo, passes, ...), so a new action needs no menu change.
func _actions() -> Array[StringName]:
	var service := _input_service()
	return [] if service == null else service.get_actions()


## The row title for one action: its translation, or the action name in words
## (so an action without a translation yet still reads fine).
func _action_title(action: StringName) -> String:
	var key := StringName("HUD_CTRL_%s" % String(action).to_upper())
	var text := _t(key)
	if text != String(key):
		return text
	var words := String(action).split("_", false)
	for i in words.size():
		words[i] = words[i].capitalize()
	return " ".join(words)


## "key | pad" prompt text for one action, from InputService's tables.
func _bindings_text(action: StringName) -> String:
	var parts := PackedStringArray()
	for kind: StringName in [InputServiceScript.KEYBOARD, InputServiceScript.CONTROLLER]:
		var label := _binding_label(action, kind)
		if label != "":
			parts.append(label)
	return "  |  ".join(parts)


## Prompt text for the first binding of one action and device kind.
func _binding_label(action: StringName, kind: StringName) -> String:
	var service := _input_service()
	var bindings: PackedStringArray = service.get_bindings(action, kind)
	if bindings.is_empty():
		return ""
	var binding := bindings[0]
	if binding.begins_with("mouse:"):
		return _t(&"HUD_CTRL_MOUSE_FMT").format({"button": binding.get_slice(":", 1)})
	if binding.begins_with("joy_axis:"):
		var axis := StringName(binding.get_slice(":", 1).left(-1))
		if STICK_AXES.has(axis):
			var dirs: Array = STICK_DIRS[axis]
			var word: StringName = dirs[0] if binding.ends_with("+") else dirs[1]
			var stick := InputServiceScript.label_for("joy_button:%s" % STICK_AXES[axis], service.get_controller_style())
			return "%s %s" % [stick, _t(word)]
	var style: StringName = InputServiceScript.DEVICE_KEYBOARD if kind == InputServiceScript.KEYBOARD else service.get_controller_style()
	return InputServiceScript.label_for(binding, style)


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
