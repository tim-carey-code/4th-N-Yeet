# Street Mini-Game picker overlay opened from MainMenu (issue #482).
class_name MiniGameMenu
extends Control

signal mode_selected(mode: MatchMode)
signal back_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")

@export var tuning: EndOfGameTuning = DEFAULT_TUNING

var modes: Array[MatchMode] = []
var _panel: PanelContainer
var _vbox: VBoxContainer
var _scroll: ScrollContainer
var _title_label: Label
var _mode_buttons: Array[Button] = []
var _back_btn: Button
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		back_requested.emit()
		get_viewport().set_input_as_handled()


func open(available_modes: Array[MatchMode]) -> void:
	modes = available_modes
	_rebuild_mode_buttons()
	refresh()
	_apply_sizes()
	visible = true
	_wire_focus()
	if not _mode_buttons.is_empty():
		_mode_buttons[0].grab_focus()
	else:
		_back_btn.grab_focus()


## Up on the first mode goes to Back, down on Back goes to the first mode.
func _wire_focus() -> void:
	var list: Array = _mode_buttons.duplicate()
	list.append(_back_btn)
	FocusWrap.wrap_vertical(list)


func get_mode_buttons() -> Array[Button]:
	return _mode_buttons


func get_back_button() -> Button:
	return _back_btn


func refresh() -> void:
	if _title_label == null:
		return
	_title_label.text = String(tr(&"HUD_MENU_MAIN_MINI_GAMES"))
	for i in mini(_mode_buttons.size(), modes.size()):
		_mode_buttons[i].text = String(tr(modes[i].title_key))
	_back_btn.text = String(tr(&"HUD_MINIGAME_BACK"))


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.6)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = tuning.panel_color
	style.set_content_margin_all(24)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)

	_vbox = VBoxContainer.new()
	_panel.add_child(_vbox)
	_title_label = Label.new()
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override(&"font_color", tuning.accent_color)
	_vbox.add_child(_title_label)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_vbox.add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list_box)

	_back_btn = _make_btn(_vbox, func() -> void: back_requested.emit())


func _rebuild_mode_buttons() -> void:
	for btn: Button in _mode_buttons:
		btn.queue_free()
	_mode_buttons.clear()
	for m: MatchMode in modes:
		if m == null:
			continue
		var chosen := m
		var btn := _make_btn(_list_box, func() -> void: mode_selected.emit(chosen))
		_mode_buttons.append(btn)


func _make_btn(parent: Container, on_pressed: Callable) -> Button:
	var btn := Button.new()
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
	UiSfx.bind(btn)
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


func _apply_sizes() -> void:
	if _title_label == null:
		return
	var vp := get_viewport_rect().size
	var k := minf(maxf(vp.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX, maxf(vp.x, 1.0) / 1280.0)
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var gap := roundi(tuning.content_gap_px * 0.75 * k)
	var pad := 24.0 * k
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_vbox.add_theme_constant_override(&"separation", gap)
	_list_box.add_theme_constant_override(&"separation", gap)
	var style := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	if style != null:
		style.set_content_margin_all(pad)
	var btn_w := minf(tuning.button_min_size_px.x * 2.2 * k, maxf(vp.x - pad * 2.0 - 24.0, 140.0))
	var btn_h := tuning.button_min_size_px.y * k
	for btn: Button in _mode_buttons + [_back_btn]:
		btn.custom_minimum_size = Vector2(btn_w, btn_h)
		btn.add_theme_font_size_override(&"font_size", btn_px)
	var chrome := _title_label.get_combined_minimum_size().y + btn_h + gap * 2.0 + pad * 2.0
	var avail_h := maxf(vp.y * 0.92 - chrome, btn_h)
	var list_size := _list_box.get_combined_minimum_size()
	_scroll.custom_minimum_size = Vector2(btn_w, minf(list_size.y, avail_h))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
