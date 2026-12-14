# Scrollable Advanced Video screen (#692): exposes live-applied lighting,
# AO, GI, reflection, anti-aliasing, filtering, post-processing, FOV, FPS, and Hz
# options from AdvancedVideoApplier.SETTING_DEFS.
#
# One row per option, grouped by category. An on/off option is a toggle, a number
# is a slider that snaps to the allowed values, and a named choice is a dropdown.
# Every change goes through GameSettings, which applies it live and saves it.
class_name AdvancedVideoMenu
extends Control

signal closed

enum Kind { TOGGLE, SLIDER, CHOICE }

const SECTION := AdvancedVideoApplier.SECTION
const ROW_HEIGHT := 40.0
const CONTROL_WIDTH := 300.0
const VALUE_WIDTH := 110.0
const SCREEN_MARGIN := 40
const PANEL_PADDING := 18

var settings: Node = null
var _controls: Dictionary = {}  # key -> Control (CheckButton, HSlider or OptionButton)
var _ordered_controls: Array[Control] = []
var _kinds: Dictionary = {}  # key -> Kind
var _value_labels: Dictionary = {}  # key -> Label (sliders only)
var _first_focus: Control = null
var _reset_btn: Button
var _back_btn: Button
var _hz_label: Label
var _refreshing := false


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	_build_ui()
	_refresh_all()
	if _first_focus != null:
		_first_focus.grab_focus()


func row_count() -> int:
	return _controls.size()


## The toggle, slider or dropdown that edits this option.
func get_control(key: StringName) -> Control:
	return _controls.get(key) as Control


func kind_of(key: StringName) -> int:
	return int(_kinds.get(key, -1))


## Moves an option to its next (delta 1) or previous (delta -1) allowed value,
## wrapping at the ends. Returns the new value.
func step_setting(key: StringName, delta: int) -> Variant:
	if settings == null or not settings.has_setting(SECTION, key):
		return null
	var cur: Variant = settings.get_value(SECTION, key)
	var opts := _options_for(key, cur)
	if opts.is_empty():
		return cur
	var next_val: Variant = opts[posmod(_index_of(opts, cur) + delta, opts.size())]
	_set_value(key, next_val)
	return next_val


func _options_for(key: StringName, cur: Variant) -> Array:
	if cur is bool:
		return [false, true]
	if settings != null and settings.has_method("get_limits"):
		var lim: Dictionary = settings.get_limits(SECTION, key)
		if lim.has("options"):
			return lim["options"] as Array
	return []


## Position of the value in the allowed list. A saved number that is not in the
## list falls to the nearest allowed one, anything else to the first.
func _index_of(opts: Array, cur: Variant) -> int:
	var idx := opts.find(cur)
	if idx >= 0:
		return idx
	if cur is int or cur is float:
		var best := 0
		var best_gap := INF
		for i in opts.size():
			if opts[i] is int or opts[i] is float:
				var gap := absf(float(opts[i]) - float(cur))
				if gap < best_gap:
					best_gap = gap
					best = i
		return best
	return 0


func _kind_for(cur: Variant) -> Kind:
	if cur is bool:
		return Kind.TOGGLE
	if cur is String or cur is StringName:
		return Kind.CHOICE
	return Kind.SLIDER


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.04, 0.07, 0.97)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, SCREEN_MARGIN)
	add_child(margin)

	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.1, 0.15, 1.0)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(PANEL_PADDING)
	panel.add_theme_stylebox_override(&"panel", box)
	margin.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)

	var title := Label.new()
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.text = _t(&"HUD_ADV_VIDEO_TITLE_FMT").format({"count": AdvancedVideoApplier.SETTING_DEFS.size()})
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 24)
	header.add_child(title)

	_hz_label = Label.new()
	_hz_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 60.0
	if hz > 0.0:
		_hz_label.text = _t(&"HUD_ADV_VIDEO_HZ_FMT").format({"hz": int(round(hz))})
	else:
		_hz_label.text = _t(&"HUD_ADV_VIDEO_HZ_UNKNOWN")
	_hz_label.add_theme_font_size_override("font_size", 16)
	header.add_child(_hz_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	outer.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	var last_cat := &""
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var key: StringName = def["key"]
		if settings == null or not settings.has_setting(SECTION, key):
			continue
		var cat_key: StringName = def["category_key"]
		if cat_key != last_cat:
			last_cat = cat_key
			var cat_lbl := Label.new()
			cat_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			cat_lbl.text = _t(cat_key).to_upper()
			cat_lbl.add_theme_font_size_override("font_size", 16)
			cat_lbl.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
			list.add_child(cat_lbl)
		_build_row(list, def)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	outer.add_child(footer)

	_reset_btn = Button.new()
	_reset_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_reset_btn.text = _t(&"HUD_CTRL_RESET")
	_reset_btn.pressed.connect(_on_reset)
	footer.add_child(_reset_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_back_btn = Button.new()
	_back_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_back_btn.text = _t(&"HUD_OPT_BACK")
	_back_btn.pressed.connect(_close)
	footer.add_child(_back_btn)

	_wire_focus()


func _build_row(list: VBoxContainer, def: Dictionary) -> void:
	var key: StringName = def["key"]
	var cur: Variant = settings.get_value(SECTION, key)
	var kind := _kind_for(cur)
	var opts := _options_for(key, cur)

	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.add_theme_constant_override("separation", 12)
	list.add_child(row)

	var name_lbl := Label.new()
	name_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_lbl.text = "  " + _t(def["label_key"])
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_lbl.add_theme_font_size_override("font_size", 18)
	row.add_child(name_lbl)

	var control: Control
	match kind:
		Kind.TOGGLE:
			var check := CheckButton.new()
			check.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			check.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
			check.toggled.connect(_on_toggled.bind(key))
			control = check
		Kind.SLIDER:
			var slider := HSlider.new()
			slider.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.min_value = 0.0
			slider.max_value = float(maxi(opts.size() - 1, 0))
			slider.step = 1.0
			slider.scrollable = false  # the wheel scrolls the list, not the slider
			slider.value_changed.connect(_on_slider_changed.bind(key))
			control = slider
		_:
			var choice := OptionButton.new()
			choice.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			choice.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
			for opt: Variant in opts:
				choice.add_item(_choice_text(opt))
			choice.item_selected.connect(_on_choice_selected.bind(key))
			choice.gui_input.connect(_on_choice_gui_input.bind(key))
			control = choice
	control.focus_mode = Control.FOCUS_ALL
	control.focus_entered.connect(UiSfx.play.bind(&"ui_focus"))
	row.add_child(control)

	if kind == Kind.SLIDER:
		var val_lbl := Label.new()
		val_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		val_lbl.custom_minimum_size = Vector2(VALUE_WIDTH, 0)
		val_lbl.add_theme_font_size_override("font_size", 18)
		row.add_child(val_lbl)
		_value_labels[key] = val_lbl

	_controls[key] = control
	_ordered_controls.append(control)
	_kinds[key] = kind
	if _first_focus == null:
		_first_focus = control


func _set_value(key: StringName, value: Variant) -> void:
	if key == &"quality_preset":
		if AdvancedVideoApplier.apply_quality_preset(settings, value):
			_refresh_all()
			return
		settings.set_value(SECTION, key, value)
		_refresh_row(key)
		return
	settings.set_value(SECTION, key, value)
	if AdvancedVideoApplier.is_preset_key(key) and StringName(str(settings.get_value(SECTION, &"quality_preset"))) != &"custom":
		settings.set_value(SECTION, &"quality_preset", &"custom")
		_refresh_row(&"quality_preset")
	_refresh_row(key)
	if key == &"tonemap_mode":
		_refresh_row(&"tonemap_white")


func _on_toggled(pressed: bool, key: StringName) -> void:
	if not _refreshing:
		_set_value(key, pressed)


func _on_slider_changed(value: float, key: StringName) -> void:
	if _refreshing:
		return
	var opts := _options_for(key, settings.get_value(SECTION, key))
	if not opts.is_empty():
		_set_value(key, opts[clampi(int(round(value)), 0, opts.size() - 1)])


func _on_choice_selected(index: int, key: StringName) -> void:
	if _refreshing:
		return
	var opts := _options_for(key, settings.get_value(SECTION, key))
	if index >= 0 and index < opts.size():
		_set_value(key, opts[index])


## Left and right step a dropdown while it is closed (a slider already does).
func _on_choice_gui_input(event: InputEvent, key: StringName) -> void:
	if event.is_action_pressed(&"ui_left", true):
		step_setting(key, -1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right", true):
		step_setting(key, 1)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _refresh_all() -> void:
	for key: StringName in _controls:
		_refresh_row(key)


func _refresh_row(key: StringName) -> void:
	var control := _controls.get(key) as Control
	if control == null or settings == null or not settings.has_setting(SECTION, key):
		return
	var cur: Variant = settings.get_value(SECTION, key)
	var opts := _options_for(key, cur)
	_refreshing = true
	match int(_kinds[key]):
		Kind.TOGGLE:
			var check := control as CheckButton
			check.button_pressed = bool(cur)
			check.text = _t(&"HUD_OPT_ON" if cur else &"HUD_OPT_OFF")
		Kind.SLIDER:
			var slider := control as HSlider
			var idx := _index_of(opts, cur)
			slider.value = float(idx)
			var val_lbl := _value_labels[key] as Label
			var display_val: Variant = opts[idx] if not opts.is_empty() else cur
			val_lbl.text = _slider_value_text(key, display_val)
			# Tonemap white only matters for the modes that use it.
			var tm_mode := StringName(settings.get_value(SECTION, &"tonemap_mode"))
			var unused := key == &"tonemap_white" and tm_mode in [&"linear", &"agx"]
			slider.editable = not unused
			slider.modulate.a = 0.45 if unused else 1.0
			val_lbl.modulate.a = 0.45 if unused else 1.0
			if unused:
				val_lbl.text = _t(&"HUD_ADV_VALUE_NA")
		_:
			(control as OptionButton).select(_index_of(opts, cur))
	_refreshing = false


func _on_reset() -> void:
	AdvancedVideoApplier.reset_all(settings)
	_refresh_all()


func _wire_focus() -> void:
	if _ordered_controls.is_empty():
		return
	var first := _ordered_controls[0]
	var last := _ordered_controls[_ordered_controls.size() - 1]
	for i in _ordered_controls.size():
		var ctrl := _ordered_controls[i]
		var prev := _back_btn if i == 0 else _ordered_controls[i - 1]
		var next := _reset_btn if i == _ordered_controls.size() - 1 else _ordered_controls[i + 1]
		ctrl.set_focus_neighbor(SIDE_TOP, ctrl.get_path_to(prev))
		ctrl.set_focus_neighbor(SIDE_BOTTOM, ctrl.get_path_to(next))
		if not (ctrl is HSlider):
			ctrl.set_focus_neighbor(SIDE_LEFT, ctrl.get_path_to(ctrl))
			ctrl.set_focus_neighbor(SIDE_RIGHT, ctrl.get_path_to(ctrl))
	_reset_btn.set_focus_neighbor(SIDE_TOP, _reset_btn.get_path_to(last))
	_reset_btn.set_focus_neighbor(SIDE_BOTTOM, _reset_btn.get_path_to(first))
	_reset_btn.set_focus_neighbor(SIDE_LEFT, _reset_btn.get_path_to(_reset_btn))
	_reset_btn.set_focus_neighbor(SIDE_RIGHT, _reset_btn.get_path_to(_back_btn))
	_back_btn.set_focus_neighbor(SIDE_TOP, _back_btn.get_path_to(last))
	_back_btn.set_focus_neighbor(SIDE_BOTTOM, _back_btn.get_path_to(first))
	_back_btn.set_focus_neighbor(SIDE_LEFT, _back_btn.get_path_to(_reset_btn))
	_back_btn.set_focus_neighbor(SIDE_RIGHT, _back_btn.get_path_to(_back_btn))


static func _slider_value_text(key: StringName, val: Variant) -> String:
	if key == &"max_fps" and int(val) == 0:
		return _t(&"HUD_ADV_VALUE_UNCAPPED")
	if (key in [&"camera_fov", &"shadow_max_distance"] and int(val) <= 0) \
			or (key in [&"sun_elevation_deg", &"sun_azimuth_deg"] and int(val) < 0) \
			or (key == &"tonemap_exposure" and float(val) <= 0.0):
		return _t(&"HUD_ADV_VALUE_DEFAULT")
	return str(val)


static func _choice_text(opt: Variant) -> String:
	var raw := String(opt)
	var key := StringName("HUD_ADV_CHOICE_%s" % raw.to_upper())
	var tr := _t(key)
	if tr != String(key):
		return tr
	return raw.replace("_", " ").capitalize()


func _close() -> void:
	closed.emit()
	queue_free()


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
