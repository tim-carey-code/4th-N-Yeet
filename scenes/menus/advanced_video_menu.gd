# Scrollable Advanced Video screen (#692): exposes live-applied lighting,
# AO, GI, reflection, anti-aliasing, filtering, post-processing, FOV, FPS, and Hz
# options from AdvancedVideoApplier.SETTING_DEFS.
class_name AdvancedVideoMenu
extends Control

signal closed

const SECTION := AdvancedVideoApplier.SECTION

var settings: Node = null
var _rows: Dictionary = {}  # key -> Button
var _row_values: Dictionary = {}  # key -> Label
var _row_prev_btns: Dictionary = {}  # key -> Button
var _row_next_btns: Dictionary = {}  # key -> Button
var _first_focus: Control = null
var _reset_btn: Button
var _back_btn: Button
var _hz_label: Label


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_preset(PRESET_FULL_RECT)
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	_build_ui()
	_refresh_all()
	if _first_focus != null:
		_first_focus.grab_focus()


func row_count() -> int:
	return _rows.size()


func get_row_button(key: StringName) -> Button:
	return _rows.get(key) as Button


func get_prev_button(key: StringName) -> Button:
	return _row_prev_btns.get(key) as Button


func get_next_button(key: StringName) -> Button:
	return _row_next_btns.get(key) as Button


func step_setting(key: StringName, delta: int) -> Variant:
	if settings == null or not settings.has_setting(SECTION, key):
		return null
	var cur: Variant = settings.get_value(SECTION, key)
	var opts := _options_for(key, cur)
	if opts.is_empty():
		return cur
	var idx := opts.find(cur)
	if idx < 0:
		idx = 0
	var next_idx := posmod(idx + delta, opts.size())
	var next_val: Variant = opts[next_idx]
	settings.set_value(SECTION, key, next_val)
	_refresh_row(key)
	if key == &"tonemap_mode":
		_refresh_row(&"tonemap_white")
	return next_val


func _options_for(key: StringName, cur: Variant) -> Array:
	if cur is bool:
		return [false, true]
	if settings != null and settings.has_method("get_limits"):
		var lim: Dictionary = settings.get_limits(SECTION, key)
		if lim.has("options"):
			return lim["options"] as Array
	return []


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.04, 0.07, 0.86)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var panel := PanelContainer.new()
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
	title.add_theme_font_size_override("font_size", 22)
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
	scroll.follow_focus = true
	outer.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	var last_cat := &""
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var cat_key: StringName = def["category_key"]
		if cat_key != last_cat:
			last_cat = cat_key
			var cat_lbl := Label.new()
			cat_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			cat_lbl.text = _t(cat_key).to_upper()
			cat_lbl.add_theme_font_size_override("font_size", 15)
			cat_lbl.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
			list.add_child(cat_lbl)
		var key: StringName = def["key"]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_ALL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.pressed.connect(step_setting.bind(key, 1))
		btn.gui_input.connect(_on_row_gui_input.bind(key))

		var hbox := HBoxContainer.new()
		hbox.set_anchors_preset(PRESET_FULL_RECT)
		hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		hbox.add_theme_constant_override("separation", 4)
		btn.add_child(hbox)

		var name_lbl := Label.new()
		name_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		name_lbl.text = "  " + _t(def["label_key"])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(name_lbl)

		var prev_btn := Button.new()
		prev_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		prev_btn.text = "<"
		prev_btn.flat = true
		prev_btn.focus_mode = Control.FOCUS_NONE
		prev_btn.custom_minimum_size = Vector2(28, 0)
		prev_btn.pressed.connect(step_setting.bind(key, -1))
		hbox.add_child(prev_btn)

		var val_lbl := Label.new()
		val_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val_lbl.custom_minimum_size = Vector2(110, 0)
		val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(val_lbl)

		var next_btn := Button.new()
		next_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		next_btn.text = "> "
		next_btn.flat = true
		next_btn.focus_mode = Control.FOCUS_NONE
		next_btn.custom_minimum_size = Vector2(28, 0)
		next_btn.pressed.connect(step_setting.bind(key, 1))
		hbox.add_child(next_btn)

		list.add_child(btn)
		_rows[key] = btn
		_row_values[key] = val_lbl
		_row_prev_btns[key] = prev_btn
		_row_next_btns[key] = next_btn
		if _first_focus == null:
			_first_focus = btn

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


func _on_row_gui_input(event: InputEvent, key: StringName) -> void:
	if event.is_action_pressed(&"ui_left", true):
		step_setting(key, -1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right", true):
		step_setting(key, 1)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			step_setting(key, -1)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _refresh_all() -> void:
	for key: StringName in _rows:
		_refresh_row(key)


func _refresh_row(key: StringName) -> void:
	var val_lbl := _row_values.get(key) as Label
	if val_lbl == null or settings == null or not settings.has_setting(SECTION, key):
		return
	if key == &"tonemap_white":
		var tm_mode := StringName(settings.get_value(SECTION, &"tonemap_mode"))
		if tm_mode in [&"linear", &"agx"]:
			val_lbl.text = _t(&"HUD_ADV_VALUE_NA")
			val_lbl.modulate.a = 0.45
			return
	val_lbl.modulate.a = 1.0
	var v: Variant = settings.get_value(SECTION, key)
	if v is bool:
		val_lbl.text = _t(&"HUD_OPT_ON" if v else &"HUD_OPT_OFF")
	else:
		val_lbl.text = str(v)


func _on_reset() -> void:
	AdvancedVideoApplier.reset_all(settings)
	AdvancedVideoApplier.apply(settings)
	_refresh_all()


func _close() -> void:
	closed.emit()
	queue_free()


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
