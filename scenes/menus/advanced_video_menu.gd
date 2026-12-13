# Scrollable Advanced Video testing screen (#692): exposes 53 live-applied
# lighting, AO, GI, reflection, anti-aliasing, filtering, post-processing,
# FOV, FPS, and Hz options from AdvancedVideoApplier.SETTING_DEFS.
class_name AdvancedVideoMenu
extends Control

signal closed

const SECTION := AdvancedVideoApplier.SECTION

var settings: Node = null
var _rows: Dictionary = {}  # key -> Button
var _row_values: Dictionary = {}  # key -> Label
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
	title.text = "ADVANCED VIDEO SETTINGS (%d OPTIONS)" % AdvancedVideoApplier.SETTING_DEFS.size()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)

	_hz_label = Label.new()
	var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 60.0
	_hz_label.text = "Display: %d Hz" % int(round(hz)) if hz > 0.0 else "Display: -- Hz"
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

	var last_cat := ""
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var cat: String = def["category"]
		if cat != last_cat:
			last_cat = cat
			var cat_lbl := Label.new()
			cat_lbl.text = cat.to_upper()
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
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hbox)

		var name_lbl := Label.new()
		name_lbl.text = "  " + String(def["label"])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(name_lbl)

		var val_lbl := Label.new()
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(val_lbl)

		list.add_child(btn)
		_rows[key] = btn
		_row_values[key] = val_lbl
		if _first_focus == null:
			_first_focus = btn

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	outer.add_child(footer)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset to Defaults"
	_reset_btn.pressed.connect(_on_reset)
	footer.add_child(_reset_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_back_btn = Button.new()
	_back_btn.text = "Back"
	_back_btn.pressed.connect(_close)
	footer.add_child(_back_btn)


func _on_row_gui_input(event: InputEvent, key: StringName) -> void:
	if event.is_action_pressed(&"ui_left", true):
		step_setting(key, -1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right", true):
		step_setting(key, 1)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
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
	var v: Variant = settings.get_value(SECTION, key)
	if v is bool:
		val_lbl.text = "< ON >  " if v else "< OFF >  "
	else:
		val_lbl.text = "< %s >  " % str(v)


func _on_reset() -> void:
	AdvancedVideoApplier.reset_all(settings)
	AdvancedVideoApplier.apply(settings)
	_refresh_all()


func _close() -> void:
	closed.emit()
	queue_free()
