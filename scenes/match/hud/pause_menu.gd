# Minimal pause menu (issue #122): Resume, Timeout (only when legal), Restart
# game, Quit to desktop. Controller and keyboard driven; text comes from
# translations/hud.csv; sizes come from the same tuning as the end-of-game
# screen (data/ui/end_of_game_tuning.tres) so both menus look alike and fit
# 1280x800.
#
# It keeps running while the tree is paused (process_mode ALWAYS) so it can hear
# the pause action to close itself. It never pauses anything itself: Match owns
# that and reacts to these signals. Settings opens the options screen (#140); Quit returns to the main menu (#183).
class_name PauseMenu
extends Control

## The pause action was pressed (Match opens or closes the menu).
signal toggle_requested
signal resume_requested
signal timeout_requested
signal settings_requested
signal photo_mode_requested
## The Controls cheat sheet opened or closed (#297); Match needs no handler.
signal controls_view_changed(showing: bool)
signal restart_requested
signal quit_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")

@export var tuning: EndOfGameTuning = DEFAULT_TUNING

var _backdrop: ColorRect
var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _resume_btn: Button
var _timeout_btn: Button
var _settings_btn: Button
var _photo_btn: Button
var _controls_btn: Button
var _controls_back_btn: Button
var _controls_panel: PauseControlsPanel
var _controls_showing := false
var _restart_btn: Button
var _quit_btn: Button
var _timeout_available := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if tuning != null:
		for problem: String in tuning.validate():
			push_error("PauseMenu: invalid tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		_refresh_texts()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if InputMap.has_action(&"pause") and event.is_action_pressed(&"pause"):
		if visible:
			UiSfx.play(&"ui_cancel")
		toggle_requested.emit()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed(&"ui_cancel"):
		UiSfx.play(&"ui_cancel")
		if _controls_showing:
			show_controls(false)
		else:
			resume_requested.emit()
		get_viewport().set_input_as_handled()


## Shows the menu with Resume focused. Timeout is listed only when
## timeout_available (the team has one left and the rules allow it now).
func open(timeout_available: bool) -> void:
	_timeout_available = timeout_available
	_timeout_btn.visible = timeout_available
	_set_controls_view(false)
	_wire_focus()
	apply_sizes(get_viewport_rect().size.y)
	visible = true
	_resume_btn.grab_focus()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func is_timeout_listed() -> bool:
	return _timeout_btn != null and _timeout_btn.visible


func get_panel() -> PanelContainer:
	return _panel


func get_resume_button() -> Button:
	return _resume_btn


func get_timeout_button() -> Button:
	return _timeout_btn


func get_settings_button() -> Button:
	return _settings_btn


## Shows the menu again after a sub-screen (Settings, or Photo Mode when
## from_photo_mode) closed, with that screen's button focused.
func show_again(from_photo_mode: bool = false) -> void:
	visible = true
	(_photo_btn if from_photo_mode else _settings_btn).grab_focus()


func get_controls_button() -> Button:
	return _controls_btn


func get_controls_panel() -> PauseControlsPanel:
	return _controls_panel


func is_controls_showing() -> bool:
	return _controls_showing


## Swaps the button list for the Controls cheat sheet (#297), or back.
func show_controls(showing: bool) -> void:
	_set_controls_view(showing)
	_wire_focus()
	apply_sizes(get_viewport_rect().size.y)
	(_controls_back_btn if showing else _controls_btn).grab_focus()
	controls_view_changed.emit(showing)


func _set_controls_view(showing: bool) -> void:
	_controls_showing = showing
	_controls_panel.visible = showing
	_controls_back_btn.visible = showing
	for b: Button in [_resume_btn, _settings_btn, _controls_btn, _photo_btn, _restart_btn, _quit_btn]:
		b.visible = not showing
	_timeout_btn.visible = _timeout_available and not showing


func get_photo_button() -> Button:
	return _photo_btn


func get_restart_button() -> Button:
	return _restart_btn


func get_quit_button() -> Button:
	return _quit_btn


## The buttons that are showing, top to bottom.
func get_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for b: Button in [_resume_btn, _timeout_btn, _settings_btn, _controls_btn, _photo_btn, _restart_btn, _quit_btn, _controls_back_btn]:
		if b.visible:
			out.append(b)
	return out


## Scales fonts, padding and button sizes for a viewport height (720 p = 1:1).
func apply_sizes(screen_height: float) -> void:
	if _panel == null or tuning == null:
		return
	var k := maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_vbox.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * k))
	var corner := roundi(tuning.panel_corner_px * k)
	var btn_min := Vector2(tuning.button_min_size_px.x * k * 1.6, tuning.button_min_size_px.y * k)
	_controls_panel.apply_font(maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k)))
	for btn: Button in [_resume_btn, _timeout_btn, _settings_btn, _controls_btn, _controls_back_btn, _photo_btn, _restart_btn, _quit_btn]:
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

	_title_label = Label.new()
	_title_label.name = &"Title"
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override(&"font_color", tuning.accent_color)
	_vbox.add_child(_title_label)

	_resume_btn = _add_button(&"Resume", resume_requested)
	_timeout_btn = _add_button(&"Timeout", timeout_requested)
	_settings_btn = _add_button(&"Settings", settings_requested)
	_controls_btn = _add_button(&"Controls", controls_view_changed, show_controls.bind(true))
	_photo_btn = _add_button(&"PhotoMode", photo_mode_requested)
	_restart_btn = _add_button(&"Restart", restart_requested)
	_quit_btn = _add_button(&"Quit", quit_requested)
	_controls_panel = PauseControlsPanel.new()
	_controls_panel.name = &"ControlsPanel"
	_controls_panel.visible = false
	_vbox.add_child(_controls_panel)
	_controls_back_btn = _add_button(&"ControlsBack", controls_view_changed, show_controls.bind(false), &"ui_cancel")
	_controls_back_btn.visible = false
	_timeout_btn.visible = false
	_wire_focus()
	_refresh_texts()


## Up and down walk the visible buttons and wrap round.
func _wire_focus() -> void:
	var list := get_buttons()
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].set_focus_neighbor(SIDE_TOP, list[i].get_path_to(prev))
		list[i].set_focus_neighbor(SIDE_BOTTOM, list[i].get_path_to(next))
		list[i].set_focus_neighbor(SIDE_LEFT, list[i].get_path_to(list[i]))
		list[i].set_focus_neighbor(SIDE_RIGHT, list[i].get_path_to(list[i]))


func _refresh_texts() -> void:
	_title_label.text = _t(&"HUD_PAUSED")
	_resume_btn.text = _t(&"HUD_RESUME")
	_timeout_btn.text = _t(&"HUD_TIMEOUT")
	_settings_btn.text = _t(&"HUD_SETTINGS")
	_controls_btn.text = _t(&"HUD_CONTROLS")
	_controls_back_btn.text = _t(&"HUD_CONTROLS_BACK")
	_photo_btn.text = _t(&"HUD_PHOTO_MODE")
	_restart_btn.text = _t(&"HUD_RESTART")
	_quit_btn.text = _t(&"HUD_QUIT_TO_MENU")


## handler replaces the default of emitting sig; sfx overrides the click sound.
func _add_button(btn_name: StringName, sig: Signal, handler := Callable(), sfx := &"") -> Button:
	var btn := Button.new()
	btn.name = String(btn_name)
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
	if sfx.is_empty():
		sfx = &"ui_cancel" if sig == resume_requested else &"ui_confirm"
	UiSfx.bind(btn, sfx)
	if handler.is_valid():
		btn.pressed.connect(handler)
	else:
		btn.pressed.connect(func() -> void: sig.emit())
	_vbox.add_child(btn)
	return btn


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
