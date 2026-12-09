# The settings screen (issue #140, docs/gdd/12) contains gameplay settings
# and the live UI volume control. Gameplay rows are built from the setting's
# limits in data/settings/default_settings.tres, so a new setting needs a
# translation key and a line in GAMEPLAY_ROWS, not new UI code. Changes are
# saved by GameSettings (0.5 s debounce). Match rules read these options when a
# game starts, so the screen says changes apply from the next game.
#
# Controller and keyboard only: up and down walk the rows, left and right (or
# accept) change the value, cancel or Back closes. It keeps running while the
# tree is paused, so it works from the pause menu. Every word comes from
# translations/hud.csv; sizes come from data/ui/end_of_game_tuning.tres.
class_name OptionsMenu
extends Control

## The player closed the screen (Back or cancel).
signal closed

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
const SECTION := &"gameplay"
const AUDIO_SECTION := &"audio"
const UI_VOLUME := &"ui_volume"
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
]

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
## The settings store. Null means the GameSettings autoload; tests pass their own.
## Set it before the menu enters the tree.
var settings: Node = null

var _backdrop: ColorRect
var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _tab_label: Label
var _note_label: Label
var _back_btn: Button
var _ui_volume: HSlider
var _ui_volume_label: Label
var _rows: Dictionary = {}  # setting key -> OptionRow


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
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


func _unhandled_input(event: InputEvent) -> void:
	if visible and not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Shows the screen with the first row focused.
func open() -> void:
	refresh()
	apply_sizes(get_viewport_rect().size.y)
	visible = true
	_focus_first()


## Hides the screen and tells the owner.
func close() -> void:
	if not visible:
		return
	UiSfx.play(&"ui_cancel")
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_panel() -> PanelContainer:
	return _panel


func get_back_button() -> Button:
	return _back_btn


## The row for a setting key, or null.
func get_row(key: StringName) -> OptionRow:
	return _rows.get(key)


## The rows and Back that are showing, top to bottom.
func get_focusables() -> Array[Control]:
	var out: Array[Control] = []
	for row_def: Dictionary in GAMEPLAY_ROWS:
		var row: OptionRow = _rows[row_def["key"]]
		if row.visible:
			out.append(row)
	out.append(_ui_volume)
	out.append(_back_btn)
	return out


## Writes the settings into the rows and hides rows that do not apply.
func refresh() -> void:
	if _panel == null:
		return
	_title_label.text = _t(&"HUD_OPT_TITLE")
	_tab_label.text = _t(&"HUD_OPT_TAB_GAMEPLAY")
	_note_label.text = _t(&"HUD_OPT_NEXT_GAME_NOTE")
	_back_btn.text = _t(&"HUD_OPT_BACK")
	_ui_volume_label.text = _t(&"HUD_OPT_UI_VOLUME")
	_ui_volume.accessibility_name = _ui_volume_label.text
	if settings != null:
		_ui_volume.set_value_no_signal(float(settings.get_value(AUDIO_SECTION, UI_VOLUME)))
	for row_def: Dictionary in GAMEPLAY_ROWS:
		var key: StringName = row_def["key"]
		var row: OptionRow = _rows[key]
		row.visible = _row_applies(row_def)
		if settings != null and settings.has_setting(SECTION, key):
			row.set_texts(_t(row_def["title"]), _value_text(key, settings.get_value(SECTION, key)))
	_wire_focus()


## Steps a setting one choice (or one unit) up or down. wrap goes round the ends
## (accept); a stick or d-pad step stops at them.
func step(key: StringName, direction: int, wrap: bool) -> void:
	if settings == null or not settings.has_setting(SECTION, key):
		return
	var current: Variant = settings.get_value(SECTION, key)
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
	settings.set_value(SECTION, key, choices[j])
	refresh()


## Scales fonts, padding and button sizes for a viewport height (720 p = 1:1).
func apply_sizes(screen_height: float) -> void:
	if _panel == null or tuning == null:
		return
	var k := maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var small_px := maxi(tuning.min_font_px, roundi(tuning.title_font_size * k))
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_tab_label.add_theme_font_size_override(&"font_size", small_px)
	_note_label.add_theme_font_size_override(&"font_size", small_px)
	_ui_volume_label.add_theme_font_size_override(&"font_size", small_px)
	_ui_volume.add_theme_font_size_override(&"font_size", small_px)
	_vbox.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * k * 0.65))
	var corner := roundi(tuning.panel_corner_px * k)
	var btn_min := Vector2(tuning.button_min_size_px.x * k * 3.4, tuning.button_min_size_px.y * k)
	var buttons: Array[Button] = [_back_btn]
	for row: OptionRow in _rows.values():
		buttons.append(row)
	for btn: Button in buttons:
		btn.custom_minimum_size = btn_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
		for style_name: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
			var sb := btn.get_theme_stylebox(style_name) as StyleBoxFlat
			if sb != null:
				sb.set_corner_radius_all(corner)
	var box := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	if box != null:
		box.set_corner_radius_all(corner)
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k
	_panel.custom_minimum_size = Vector2.ZERO
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


func _row_applies(row_def: Dictionary) -> bool:
	if not row_def.has("shown_if") or settings == null:
		return true
	var cond: Array = row_def["shown_if"]
	return settings.has_setting(SECTION, cond[0]) and settings.get_value(SECTION, cond[0]) == cond[1]


## Every value a setting can take, in order, from its limits.
func _choices(key: StringName) -> Array:
	var current: Variant = settings.get_value(SECTION, key)
	var limits: Dictionary = settings.get_limits(SECTION, key)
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
	for row_def: Dictionary in GAMEPLAY_ROWS:
		var key: StringName = row_def["key"]
		var row := OptionRow.new()
		row.name = String(key)
		_style_button(row)
		row.stepped.connect(func(direction: int, wrap: bool) -> void: step(key, direction, wrap))
		_vbox.add_child(row)
		_rows[key] = row
	_note_label = _label(&"Note", tuning.text_color)
	var volume_row := HBoxContainer.new()
	_vbox.add_child(volume_row)
	_ui_volume_label = Label.new()
	_ui_volume_label.add_theme_color_override(&"font_color", tuning.text_color)
	volume_row.add_child(_ui_volume_label)
	_ui_volume = HSlider.new()
	_ui_volume.name = &"UiVolume"
	_ui_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui_volume.max_value = 1.0
	_ui_volume.step = VOLUME_STEP
	_ui_volume.focus_mode = Control.FOCUS_ALL
	_ui_volume.focus_entered.connect(UiSfx.play.bind(&"ui_focus"))
	_ui_volume.value_changed.connect(_on_ui_volume_changed)
	volume_row.add_child(_ui_volume)
	_back_btn = Button.new()
	_back_btn.name = &"Back"
	_style_button(_back_btn)
	UiSfx.bind_focus(_back_btn)
	_back_btn.pressed.connect(close)
	_vbox.add_child(_back_btn)
	refresh()


func _on_ui_volume_changed(value: float) -> void:
	if settings != null and settings.set_value(AUDIO_SECTION, UI_VOLUME, value):
		UiSfx.play(&"ui_confirm")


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


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
