# The Exhibition setup screen (issue #163, docs/gdd/17 Phase 2): pick the home
# and visitor teams, which side you play (or watch CPU vs CPU), difficulty and
# game length, then kick off. Controller and keyboard first: up and down walk
# the rows, left and right (or accept) change a value, cancel or BACK returns.
# Teams come from the MatchSetup data, every word from translations/hud.csv and
# sizes from data/ui/end_of_game_tuning.tres. The choices live in ExhibitionSetup.
class_name ExhibitionMenu
extends Control

## The player confirmed: the config holds "setup" (MatchSetup), "human_team"
## (0, 1 or -1 to watch) and "difficulty".
signal confirmed(config: Dictionary)
## The player backed out.
signal back_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
const DEFAULT_MATCH := preload("res://data/match/capsule_match.tres")
## Team, side and setting rows, top to bottom. `setting` rows edit GameSettings.
const ROWS: Array[Dictionary] = [
	{"key": &"home", "title": &"HUD_MENU_EXH_HOME"},
	{"key": &"visitor", "title": &"HUD_MENU_EXH_VISITOR"},
	{"key": &"side", "title": &"HUD_MENU_EXH_SIDE"},
	{"key": &"difficulty", "title": &"HUD_OPT_DIFFICULTY", "setting": true},
	{"key": &"game_length", "title": &"HUD_OPT_GAME_LENGTH", "setting": true},
	{"key": &"first_to_points", "title": &"HUD_OPT_FIRST_TO", "setting": true},
	{"key": &"quarter_minutes", "title": &"HUD_OPT_QUARTER_LENGTH", "setting": true},
	{"key": &"mercy_rule", "title": &"HUD_OPT_MERCY_RULE", "setting": true},
]
const SIDE_KEYS: Array[StringName] = [&"HUD_MENU_EXH_SIDE_HOME", &"HUD_MENU_EXH_SIDE_VISITOR", &"HUD_MENU_EXH_SIDE_CPU"]

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
@export var match_setup: MatchSetup = DEFAULT_MATCH
## The settings store. Null means the GameSettings autoload; tests pass their own.
## Set it before the menu enters the tree.
var settings: Node = null
var model: ExhibitionSetup

var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _start_btn: Button
var _back_btn: Button
var _rows: Dictionary = {}  # key -> OptionRow


func _ready() -> void:
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	model = ExhibitionSetup.new(match_setup, settings)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


## Shows the screen with the first row focused.
func open() -> void:
	visible = true
	refresh()
	apply_sizes(get_viewport_rect().size.y)
	_focus_first()


func get_row(key: StringName) -> OptionRow:
	return _rows.get(key)


func get_start_button() -> Button:
	return _start_btn


func get_back_button() -> Button:
	return _back_btn


func get_panel() -> PanelContainer:
	return _panel


## The rows showing, then Start and Back, top to bottom.
func get_focusables() -> Array[Control]:
	var out: Array[Control] = []
	for row_def: Dictionary in ROWS:
		var row: OptionRow = _rows[row_def["key"]]
		if row.visible:
			out.append(row)
	out.append(_start_btn)
	out.append(_back_btn)
	return out


## Steps a row one choice up or down. wrap goes round the ends (accept).
func step(key: StringName, direction: int, wrap: bool) -> void:
	match key:
		&"home":
			model.step_team(true, direction)
		&"visitor":
			model.step_team(false, direction)
		&"side":
			model.step_side(direction)
		_:
			model.step_setting(key, direction, wrap)
	refresh()


## Confirms the choices (Start).
func confirm() -> void:
	confirmed.emit(model.launch_config())


func refresh() -> void:
	if _panel == null:
		return
	_title_label.text = _t(&"HUD_MENU_EXH_TITLE")
	_start_btn.text = _t(&"HUD_MENU_EXH_START")
	_back_btn.text = _t(&"HUD_MENU_EXH_BACK")
	for row_def: Dictionary in ROWS:
		var key: StringName = row_def["key"]
		var row: OptionRow = _rows[key]
		var is_setting: bool = row_def.get("setting", false)
		row.visible = not is_setting or (model.get_setting(key) != null and model.setting_applies(key))
		if row.visible:
			row.set_texts(_t(row_def["title"]), _value_text(key))
	_wire_focus()


## Scales fonts, padding and rows for a viewport height (720 p = 1:1). Rows are
## 3/4 of a button's height so every row fits 1280x800.
func apply_sizes(screen_height: float) -> void:
	if _panel == null or tuning == null:
		return
	var k := maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_vbox.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * 0.4 * k))
	var corner := roundi(tuning.panel_corner_px * k)
	var btn_min := Vector2(tuning.button_min_size_px.x * k * 3.4, tuning.button_min_size_px.y * 0.75 * k)
	var buttons: Array[Button] = [_start_btn, _back_btn]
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
		box.content_margin_top = tuning.panel_padding_px.y * 0.6 * k
		box.content_margin_bottom = tuning.panel_padding_px.y * 0.6 * k
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


func _value_text(key: StringName) -> String:
	match key:
		&"home":
			return model.home_team().team_name
		&"visitor":
			return model.visitor_team().team_name
		&"side":
			return _t(SIDE_KEYS[model.side])
	var value: Variant = model.get_setting(key)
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


## Up and down walk the showing rows and wrap round; left and right belong to
## the rows' own stepping.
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
	var backdrop := ColorRect.new()
	backdrop.name = &"Backdrop"
	backdrop.color = tuning.panel_color
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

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

	_title_label = Label.new()
	_title_label.name = &"Title"
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override(&"font_color", tuning.accent_color)
	_vbox.add_child(_title_label)
	for row_def: Dictionary in ROWS:
		var key: StringName = row_def["key"]
		var row := OptionRow.new()
		row.name = String(key)
		_style_button(row)
		row.stepped.connect(func(direction: int, wrap: bool) -> void: step(key, direction, wrap))
		_vbox.add_child(row)
		_rows[key] = row
	_start_btn = Button.new()
	_start_btn.name = &"Start"
	_style_button(_start_btn)
	UiSfx.bind(_start_btn)
	_start_btn.pressed.connect(confirm)
	_vbox.add_child(_start_btn)
	_back_btn = Button.new()
	_back_btn.name = &"Back"
	_style_button(_back_btn)
	UiSfx.bind_focus(_back_btn)
	_back_btn.pressed.connect(_back)
	_vbox.add_child(_back_btn)
	refresh()


func _back() -> void:
	UiSfx.play(&"ui_cancel")
	back_requested.emit()


func _style_button(btn: Button) -> void:
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = tuning.button_color
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"focus", focused)
	btn.add_theme_stylebox_override(&"pressed", focused)
	btn.add_theme_color_override(&"font_color", tuning.text_color)


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
