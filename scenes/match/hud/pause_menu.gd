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
signal replay_requested
## The Controls cheat sheet opened or closed (#297); Match needs no handler.
signal controls_view_changed(showing: bool)
signal restart_requested
signal quit_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
## Camera setting key -> its options in order (#273).
const CAMERA_OPTIONS := {
	&"distance": MatchCamera.DISTANCE_NAMES,
	&"follow_mode": MatchCamera.FOLLOW_MODE_NAMES,
}

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
## The settings store. Null means the GameSettings autoload; tests pass their own.
var settings: Node = null

var _backdrop: ColorRect
var _panel: PanelContainer
var _vbox: VBoxContainer
var _scroll: ScrollContainer
var _content_box: VBoxContainer
var _title_label: Label
var _resume_btn: Button
var _timeout_btn: Button
var _settings_btn: Button
var _cam_distance_btn: Button
var _cam_follow_btn: Button
var _cam_row: HBoxContainer
var _photo_btn: Button
var _replay_btn: Button
var _tools_row: HBoxContainer
var _replay_available := false
var _controls_btn: Button
var _controls_back_btn: Button
var _controls_panel: PauseControlsPanel
var _controls_showing := false
var _restart_btn: Button
var _quit_btn: Button
var _timeout_available := false
# Live box score (#298): its own panel on the left, apart from the button menu.
var _stats_model := EndOfGameModel.new()
## The Molten Steel button prompt bar along the bottom (#796).
var _prompts: PromptBar
var _stats_panel: PanelContainer
var _stats_box: VBoxContainer
var _stats_title: Label
var _stats_grid: GridContainer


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
## timeout_available (the team has one left and the rules allow it now), and
## Instant Replay (#261) only when replay_available (a play has been recorded).
func open(timeout_available: bool, replay_available := false) -> void:
	_timeout_available = timeout_available
	_timeout_btn.visible = timeout_available
	_replay_available = replay_available
	_set_controls_view(false)
	_refresh_camera_texts()
	_wire_focus()
	apply_sizes(get_viewport_rect().size.y)
	visible = true
	_resume_btn.grab_focus()
	# The menu plates slam in (Molten Steel motion, #796).
	var fx := get_node_or_null(^"/root/UiFx")
	if fx != null:
		fx.slam_in(_panel)
		if _stats_panel.visible:
			fx.slam_in(_stats_panel)


## Sets the live box score shown beside the menu (#298). Pass null stats (for
## example in a standalone demo) to hide the panel. Call before open().
func show_stats(stats: MatchStats, score_0: int = 0, score_1: int = 0,
		home_name: String = "", away_name: String = "") -> void:
	_stats_model.set_result(score_0, score_1, home_name, away_name)
	_stats_model.set_stats(stats)
	if _stats_panel != null:
		_refresh_stats()


## True when the box score panel is showing its stats.
func is_stats_shown() -> bool:
	return _stats_panel != null and _stats_panel.visible


func get_stats_grid() -> GridContainer:
	return _stats_grid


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


## Shows the menu again after a sub-screen (Settings, Photo Mode when
## from_photo_mode, or Instant Replay when from_replay) closed, with that
## screen's button focused.
func show_again(from_photo_mode: bool = false, from_replay: bool = false) -> void:
	visible = true
	if from_replay and _replay_btn.visible:
		_replay_btn.grab_focus()
	else:
		(_photo_btn if from_photo_mode else _settings_btn).grab_focus()


func get_camera_distance_button() -> Button:
	return _cam_distance_btn


func get_camera_follow_button() -> Button:
	return _cam_follow_btn


## Moves a camera setting to its next (or previous) option and saves it; the
## live MatchCamera follows through Events.setting_changed (#273).
func cycle_camera_option(key: StringName, step: int = 1) -> void:
	var store := _settings()
	var names := CAMERA_OPTIONS[key] as Array
	var at := names.find(StringName(store.get_value(MatchCamera.SETTINGS_SECTION, key)))
	var next := (maxi(at, 0) + step + names.size()) % names.size()
	store.set_value(MatchCamera.SETTINGS_SECTION, key, names[next])
	_refresh_camera_texts()


func _settings() -> Node:
	return settings if settings != null else GameSettings


func _refresh_camera_texts() -> void:
	if _cam_distance_btn == null:
		return
	var store := _settings()
	_cam_distance_btn.text = _camera_row_text(&"HUD_CAMERA_DISTANCE", &"distance", store)
	_cam_follow_btn.text = _camera_row_text(&"HUD_CAMERA_FOLLOW", &"follow_mode", store)


func _camera_row_text(title: StringName, key: StringName, store: Node) -> String:
	var value := StringName(store.get_value(MatchCamera.SETTINGS_SECTION, key))
	return "%s: %s" % [_t(title), _t(StringName("HUD_CAMERA_%s" % String(value).to_upper()))]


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
	for b: Button in [_resume_btn, _settings_btn, _cam_distance_btn, _cam_follow_btn, _controls_btn, _photo_btn, _restart_btn, _quit_btn]:
		b.visible = not showing
	_timeout_btn.visible = _timeout_available and not showing
	_replay_btn.visible = _replay_available and not showing
	_cam_row.visible = not showing
	_tools_row.visible = not showing
	# The box score would overlap the controls cheat sheet (#298).
	if _stats_panel != null:
		_stats_panel.visible = _stats_model.stats != null and not showing


func get_photo_button() -> Button:
	return _photo_btn


func get_replay_button() -> Button:
	return _replay_btn


## True when Instant Replay is listed.
func is_replay_listed() -> bool:
	return _replay_btn != null and _replay_btn.visible


func get_restart_button() -> Button:
	return _restart_btn


func get_quit_button() -> Button:
	return _quit_btn


## The buttons that are showing, top to bottom.
func get_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for b: Button in [_resume_btn, _timeout_btn, _settings_btn, _cam_distance_btn, _cam_follow_btn, _controls_btn, _photo_btn, _replay_btn, _restart_btn, _quit_btn, _controls_back_btn]:
		if b.visible:
			out.append(b)
	return out


## Scales fonts, padding and button sizes for a viewport size (720 p = 1:1).
func apply_sizes(screen_height: float, screen_width: float = -1.0) -> void:
	if _panel == null or tuning == null:
		return
	var w := screen_width if screen_width > 0.0 else (get_viewport_rect().size.x if is_inside_tree() else screen_height * (16.0 / 9.0))
	var k := minf(maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX, maxf(w, 1.0) / 1280.0)
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var gap := roundi(tuning.content_gap_px * 0.75 * k)
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_vbox.add_theme_constant_override(&"separation", gap)
	_content_box.add_theme_constant_override(&"separation", gap)
	var corner := roundi(tuning.panel_corner_px * k)
	var pad_x := tuning.panel_padding_px.x * k
	var pad_y := tuning.panel_padding_px.y * 0.75 * k
	var btn_w := minf(tuning.button_min_size_px.x * k * 1.6, maxf(w - pad_x * 2.0 - 16.0, 120.0))
	var btn_min := Vector2(btn_w, tuning.button_min_size_px.y * 0.85 * k)
	_controls_panel.apply_font(maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k)))
	for btn: Button in [_resume_btn, _timeout_btn, _settings_btn, _cam_distance_btn, _cam_follow_btn, _controls_btn, _controls_back_btn, _photo_btn, _replay_btn, _restart_btn, _quit_btn]:
		btn.custom_minimum_size = btn_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
		for style_name: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
			var sb := btn.get_theme_stylebox(style_name) as SteelPlateStyle
			if sb != null:
				sb.set_corner_radius_all(corner)
	var box := _panel.get_theme_stylebox(&"panel") as SteelPlateStyle
	if box != null:
		box.set_corner_radius_all(corner)
		box.content_margin_left = pad_x
		box.content_margin_right = pad_x
		box.content_margin_top = pad_y
		box.content_margin_bottom = pad_y
	_apply_stats_sizes(k)
	_prompts.apply_size(k)
	var title_h := _title_label.get_combined_minimum_size().y
	var prompts_h := _prompts.get_combined_minimum_size().y
	var avail_h := maxf(screen_height * 0.94 - prompts_h - title_h - gap - pad_y * 2.0, btn_min.y)
	var content_size := _content_box.get_combined_minimum_size()
	_scroll.custom_minimum_size = Vector2(maxf(btn_w, content_size.x), minf(content_size.y, avail_h))
	_panel.custom_minimum_size = Vector2.ZERO
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	# Centred in the space above the prompt bar.
	_panel.offset_top -= prompts_h * 0.5
	_panel.offset_bottom -= prompts_h * 0.5


## The button prompt bar along the bottom of the menu.
func get_prompt_bar() -> PromptBar:
	return _prompts


func _apply_stats_sizes(k: float) -> void:
	var px := maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k))
	_stats_title.add_theme_font_size_override(&"font_size", px)
	_stats_box.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * 0.5 * k))
	_stats_grid.add_theme_constant_override(&"h_separation", roundi(tuning.stats_gap_px.x * 0.4 * k))
	_stats_grid.add_theme_constant_override(&"v_separation", roundi(tuning.stats_gap_px.y * k))
	for i in _stats_grid.get_child_count():
		var lbl := _stats_grid.get_child(i) as Label
		lbl.add_theme_font_size_override(&"font_size", px)
		var col := tuning.stats_column_px
		var w := col.x if i % 3 == 0 else (col.y if i % 3 == 1 else col.z)
		lbl.custom_minimum_size.x = w * k * (0.6 if i % 3 == 0 else 0.62)
	var box := _stats_panel.get_theme_stylebox(&"panel") as SteelPlateStyle
	if box != null:
		box.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
		box.content_margin_left = tuning.panel_padding_px.x * 0.5 * k
		box.content_margin_right = tuning.panel_padding_px.x * 0.5 * k
		box.content_margin_top = tuning.panel_padding_px.y * 0.6 * k
		box.content_margin_bottom = tuning.panel_padding_px.y * 0.6 * k
	# Pinned to the left edge, vertically centred; the button panel stays centred.
	_stats_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, roundi(24.0 * k))
	_stats_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


func _on_viewport_resized() -> void:
	var vp := get_viewport_rect().size
	apply_sizes(vp.y, vp.x)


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
	var box := MoltenSteel.panel_style()
	_panel.add_theme_stylebox_override(&"panel", box)
	add_child(_panel)

	_stats_panel = PanelContainer.new()
	_stats_panel.name = &"StatsPanel"
	var stats_box_style := MoltenSteel.panel_style()
	_stats_panel.add_theme_stylebox_override(&"panel", stats_box_style)
	_stats_panel.visible = false
	add_child(_stats_panel)
	_stats_box = VBoxContainer.new()
	_stats_box.name = &"StatsLayout"
	_stats_panel.add_child(_stats_box)
	_stats_title = Label.new()
	_stats_title.name = &"StatsTitle"
	_stats_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_stats_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_title.theme_type_variation = MoltenSteel.HEADLINE
	_stats_box.add_child(_stats_title)
	_stats_grid = GridContainer.new()
	_stats_grid.name = &"BoxScore"
	_stats_grid.columns = 3
	_stats_box.add_child(_stats_grid)

	_vbox = VBoxContainer.new()
	_vbox.name = &"Layout"
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_vbox)

	_title_label = Label.new()
	_title_label.name = &"Title"
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.theme_type_variation = MoltenSteel.HEADLINE
	_vbox.add_child(_title_label)

	_scroll = ScrollContainer.new()
	_scroll.name = &"Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_vbox.add_child(_scroll)

	_content_box = VBoxContainer.new()
	_content_box.name = &"Content"
	_content_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content_box)

	_resume_btn = _add_button(&"Resume", resume_requested)
	_timeout_btn = _add_button(&"Timeout", timeout_requested)
	_settings_btn = _add_button(&"Settings", settings_requested)
	_cam_distance_btn = _add_button(&"CameraDistance", controls_view_changed, cycle_camera_option.bind(&"distance", 1))
	_cam_follow_btn = _add_button(&"CameraFollow", controls_view_changed, cycle_camera_option.bind(&"follow_mode", 1))
	# Both options share one row so the menu still fits 1280x800.
	_cam_row = HBoxContainer.new()
	_cam_row.name = &"CameraRow"
	_content_box.add_child(_cam_row)
	for btn: Button in [_cam_distance_btn, _cam_follow_btn]:
		btn.get_parent().remove_child(btn)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cam_row.add_child(btn)
	_controls_btn = _add_button(&"Controls", controls_view_changed, show_controls.bind(true))
	_photo_btn = _add_button(&"PhotoMode", photo_mode_requested)
	_replay_btn = _add_button(&"InstantReplay", replay_requested)
	_replay_btn.visible = false
	# Photo Mode and Instant Replay share one row, so the menu stays as tall as
	# it was and still fits 1280x800.
	_tools_row = HBoxContainer.new()
	_tools_row.name = &"ToolsRow"
	_content_box.add_child(_tools_row)
	for btn: Button in [_photo_btn, _replay_btn]:
		btn.get_parent().remove_child(btn)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tools_row.add_child(btn)
	_restart_btn = _add_button(&"Restart", restart_requested)
	_quit_btn = _add_button(&"Quit", quit_requested)
	_controls_panel = PauseControlsPanel.new()
	_controls_panel.name = &"ControlsPanel"
	_controls_panel.visible = false
	_content_box.add_child(_controls_panel)
	_controls_back_btn = _add_button(&"ControlsBack", controls_view_changed, show_controls.bind(false), &"ui_cancel")
	_controls_back_btn.visible = false
	_timeout_btn.visible = false
	_prompts = PromptBar.new()
	add_child(_prompts)
	_prompts.set_prompts([PromptBar.button(&"a", &"HUD_PROMPT_SELECT"),
		PromptBar.button(&"b", &"HUD_PROMPT_RESUME")])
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
	if _cam_distance_btn.visible:
		_cam_distance_btn.set_focus_neighbor(SIDE_RIGHT, _cam_distance_btn.get_path_to(_cam_follow_btn))
		_cam_follow_btn.set_focus_neighbor(SIDE_LEFT, _cam_follow_btn.get_path_to(_cam_distance_btn))
	if _replay_btn.visible and _photo_btn.visible:
		_photo_btn.set_focus_neighbor(SIDE_RIGHT, _photo_btn.get_path_to(_replay_btn))
		_replay_btn.set_focus_neighbor(SIDE_LEFT, _replay_btn.get_path_to(_photo_btn))


func _refresh_texts() -> void:
	_title_label.text = _t(&"HUD_PAUSED")
	_resume_btn.text = _t(&"HUD_RESUME")
	_timeout_btn.text = _t(&"HUD_TIMEOUT")
	_settings_btn.text = _t(&"HUD_SETTINGS")
	_controls_btn.text = _t(&"HUD_CONTROLS")
	_controls_back_btn.text = _t(&"HUD_CONTROLS_BACK")
	_photo_btn.text = _t(&"HUD_PHOTO_MODE")
	_replay_btn.text = _t(&"HUD_REPLAY")
	_restart_btn.text = _t(&"HUD_RESTART")
	_quit_btn.text = _t(&"HUD_QUIT_TO_MENU")
	_refresh_camera_texts()
	_refresh_stats()


## Rebuilds the box score grid: header row, then one row per stat. The whole
## panel hides when there are no stats to show (standalone demos).
func _refresh_stats() -> void:
	for cell: Node in _stats_grid.get_children():
		_stats_grid.remove_child(cell)
		cell.free()
	_stats_title.text = _t(&"HUD_BOX_SCORE")
	_stats_panel.visible = _stats_model.stats != null and not _controls_showing
	if _stats_model.stats == null:
		return
	_add_cell("", HORIZONTAL_ALIGNMENT_LEFT, tuning.accent_color)
	_add_cell(_stats_model.get_home_label(), HORIZONTAL_ALIGNMENT_CENTER, tuning.accent_color)
	_add_cell(_stats_model.get_away_label(), HORIZONTAL_ALIGNMENT_CENTER, tuning.accent_color)
	for row: PackedStringArray in _stats_model.get_live_rows():
		_add_cell(row[0], HORIZONTAL_ALIGNMENT_LEFT, tuning.text_color)
		_add_cell(row[1], HORIZONTAL_ALIGNMENT_CENTER, tuning.text_color)
		_add_cell(row[2], HORIZONTAL_ALIGNMENT_CENTER, tuning.text_color)
	apply_sizes(get_viewport_rect().size.y)


func _add_cell(text: String, align: HorizontalAlignment, color: Color) -> void:
	var lbl := Label.new()
	lbl.name = &"Cell"
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.horizontal_alignment = align
	lbl.add_theme_color_override(&"font_color", color)
	lbl.text = text
	_stats_grid.add_child(lbl)


## handler replaces the default of emitting sig; sfx overrides the click sound.
func _add_button(btn_name: StringName, sig: Signal, handler := Callable(), sfx := &"") -> Button:
	var btn := Button.new()
	btn.name = String(btn_name)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	MoltenSteel.style_button(btn)
	if sfx.is_empty():
		sfx = &"ui_cancel" if sig == resume_requested else &"ui_confirm"
	UiSfx.bind(btn, sfx)
	if handler.is_valid():
		btn.pressed.connect(handler)
	else:
		btn.pressed.connect(func() -> void: sig.emit())
	_content_box.add_child(btn)
	return btn


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
