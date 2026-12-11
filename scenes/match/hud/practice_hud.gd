# Practice sandbox HUD overlay (issue #482): shows current spot & side and
# provides instant play-reset, new-play, spot-ball, and swap-sides controls.
class_name PracticeHud
extends Control

signal reset_play_requested(keep_plays: bool)
signal nudge_spot_requested(delta_yd: float)
signal swap_sides_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")

@export var tuning: EndOfGameTuning = DEFAULT_TUNING

var _panel: PanelContainer
var _status_label: Label
var _reset_btn: Button
var _new_play_btn: Button
var _spot_back_btn: Button
var _spot_fwd_btn: Button
var _swap_btn: Button
var _spot_yd: float = 25.0
var _human_on_offense: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()
	_refresh_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		_refresh_texts()


func set_state(spot_yd: float, human_on_offense: bool) -> void:
	_spot_yd = spot_yd
	_human_on_offense = human_on_offense
	_refresh_texts()


func get_reset_button() -> Button:
	return _reset_btn


func get_new_play_button() -> Button:
	return _new_play_btn


func get_spot_back_button() -> Button:
	return _spot_back_btn


func get_spot_fwd_button() -> Button:
	return _spot_fwd_btn


func get_swap_button() -> Button:
	return _swap_btn


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = Color(tuning.panel_color.r, tuning.panel_color.g, tuning.panel_color.b, 0.88)
	box_style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override(&"panel", box_style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	_panel.add_child(vbox)

	_status_label = Label.new()
	_status_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_status_label.add_theme_color_override(&"font_color", tuning.accent_color)
	vbox.add_child(_status_label)

	var row := HBoxContainer.new()
	vbox.add_child(row)
	_reset_btn = _make_btn(row, func() -> void: reset_play_requested.emit(true))
	_new_play_btn = _make_btn(row, func() -> void: reset_play_requested.emit(false))
	_spot_back_btn = _make_btn(row, func() -> void: nudge_spot_requested.emit(-5.0))
	_spot_fwd_btn = _make_btn(row, func() -> void: nudge_spot_requested.emit(5.0))
	_swap_btn = _make_btn(row, func() -> void: swap_sides_requested.emit())


func _make_btn(parent: Container, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_NONE
	var normal := StyleBoxFlat.new()
	normal.bg_color = tuning.button_color
	normal.set_content_margin_all(6)
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	focused.set_content_margin_all(6)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"pressed", focused)
	btn.add_theme_color_override(&"font_color", tuning.text_color)
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


func _refresh_texts() -> void:
	if _status_label == null:
		return
	var side_key := &"HUD_PRACTICE_SIDE_OFF" if _human_on_offense else &"HUD_PRACTICE_SIDE_DEF"
	_status_label.text = String(tr(&"HUD_PRACTICE_STATUS_FMT")).format({
		"side": tr(side_key),
		"yard": roundi(_spot_yd),
	})
	_reset_btn.text = String(tr(&"HUD_PRACTICE_RESET"))
	_new_play_btn.text = String(tr(&"HUD_PRACTICE_NEW_PLAY"))
	_spot_back_btn.text = String(tr(&"HUD_PRACTICE_SPOT_BACK"))
	_spot_fwd_btn.text = String(tr(&"HUD_PRACTICE_SPOT_FWD"))
	_swap_btn.text = String(tr(&"HUD_PRACTICE_SWAP"))


func _apply_sizes() -> void:
	var k := maxf(get_viewport_rect().size.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var font_px := maxi(tuning.min_font_px, roundi(14.0 * k))
	_status_label.add_theme_font_size_override(&"font_size", font_px)
	for btn: Button in [_reset_btn, _new_play_btn, _spot_back_btn, _spot_fwd_btn, _swap_btn]:
		btn.add_theme_font_size_override(&"font_size", font_px)
