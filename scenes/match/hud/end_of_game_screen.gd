# Controller-first End-of-Game final score screen (issue #121).
# Shown when MatchStateMachine reaches GAME_END: displays the winner (or tie),
# final score, and Rematch / Quit buttons. All text comes from translations/hud.csv
# and sizes scale from data/ui/end_of_game_tuning.tres (1280x800 Steam Deck ready).
class_name EndOfGameScreen
extends Control

signal rematch_requested
signal quit_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")

@export var tuning: EndOfGameTuning = DEFAULT_TUNING

## The victory song ("Run It Back", Tim's Suno track), played when the human wins.
const VICTORY_SONG := preload("res://assets/audio/music/run_it_back.ogg")

## The team a human plays (0 or 1), or -1 for none. The song plays only when
## this team wins; the Match sets it.
var human_team := -1

var model := EndOfGameModel.new()

var _backdrop: ColorRect
var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _headline_label: Label
var _score_label: Label
var _details_scroll: ScrollContainer
var _details: VBoxContainer
var _badges: VBoxContainer
var _drive_chart: VBoxContainer
var _stats_grid: GridContainer
var _potg_box: VBoxContainer
var _potg_header_label: Label
var _potg_name_label: Label
var _potg_detail_label: Label
var _actions: HBoxContainer
var _rematch_btn: Button
var _quit_btn: Button
## The Molten Steel button prompt bar along the bottom (#796).
var _prompts: PromptBar
var _victory: MusicLoop = null


func _ready() -> void:
	if tuning != null:
		for problem: String in tuning.validate():
			push_error("EndOfGameScreen: invalid end_of_game_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)


## Shows the final score screen and focuses Rematch for controller-only play.
## Optional stats and drives add the box score, awards and drive chart.
func show_result(score_0: int, score_1: int, home_name: String = "", away_name: String = "",
		stats: MatchStats = null, drives: Array[Dictionary] = []) -> void:
	model.set_result(score_0, score_1, home_name, away_name)
	model.set_stats(stats)
	model.set_drives(drives)
	if _panel != null:
		_details_scroll.scroll_vertical = 0
		_refresh_texts()
		apply_sizes(get_viewport_rect().size.y)
	visible = true
	_play_victory_song()
	if _rematch_btn != null and _rematch_btn.visible:
		_rematch_btn.grab_focus()
	elif _quit_btn != null:
		_quit_btn.grab_focus()
	# The result plate slams in (Molten Steel motion, #796).
	var fx := get_node_or_null(^"/root/UiFx")
	if fx != null and _panel != null:
		fx.slam_in(_panel)


## Hides Rematch (a Franchise game can't be replayed, issue #195): Quit is the
## only button and keeps the focus.
func set_rematch_allowed(allowed: bool) -> void:
	if _rematch_btn == null:
		return
	var move_focus := not allowed and _rematch_btn.has_focus()
	_rematch_btn.visible = allowed
	if move_focus:
		_quit_btn.grab_focus()
	var other := _rematch_btn if allowed else _quit_btn
	for side: Side in [SIDE_LEFT, SIDE_RIGHT]:
		_link(_quit_btn, side, other)


func close() -> void:
	visible = false
	if _victory != null:
		_victory.queue_free()
		_victory = null


## True when the human's team won (a tie or a CPU-vs-CPU game is not a win).
func is_human_win() -> bool:
	return human_team >= 0 and model.winner_team == human_team


func _play_victory_song() -> void:
	if _victory != null:
		_victory.queue_free()
		_victory = null
	if not is_human_win():
		return
	_victory = MusicLoop.new()
	_victory.name = &"VictorySong"
	_victory.stream = VICTORY_SONG
	_victory.fade_in_sec = 0.0
	add_child(_victory)


func trigger_rematch() -> void:
	rematch_requested.emit()


func trigger_quit() -> void:
	quit_requested.emit()


func get_panel() -> PanelContainer:
	return _panel


func get_title_label() -> Label:
	return _title_label


func get_headline_label() -> Label:
	return _headline_label


func get_score_label() -> Label:
	return _score_label


func get_stats_grid() -> GridContainer:
	return _stats_grid


func get_potg_name_label() -> Label:
	return _potg_name_label


func get_potg_detail_label() -> Label:
	return _potg_detail_label


func get_potg_box() -> VBoxContainer:
	return _potg_box


func get_rematch_button() -> Button:
	return _rematch_btn


func get_quit_button() -> Button:
	return _quit_btn


## Scales fonts, padding, and button sizes for a viewport height (720 p = 1:1).
func apply_sizes(screen_height: float) -> void:
	if _panel == null or tuning == null:
		return
	var k := maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var title_px := maxi(tuning.min_font_px, roundi(tuning.title_font_size * k))
	var headline_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var score_px := maxi(tuning.min_font_px, roundi(tuning.score_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))

	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_headline_label.add_theme_font_size_override(&"font_size", headline_px)
	_score_label.add_theme_font_size_override(&"font_size", score_px)
	_vbox.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * k))
	_apply_stats_sizes(k)
	_details.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * k))
	for section: VBoxContainer in [_badges, _drive_chart]:
		section.add_theme_constant_override(&"separation", roundi(tuning.stats_gap_px.y * k))
		for label: Label in section.get_children():
			label.add_theme_font_size_override(&"font_size",
					maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k)))
	_actions.add_theme_constant_override(&"separation", roundi(tuning.button_gap_px * k))

	var btn_min := Vector2(tuning.button_min_size_px.x * k, tuning.button_min_size_px.y * k)
	var corner := roundi(tuning.panel_corner_px * k)
	for btn: Button in [_rematch_btn, _quit_btn]:
		btn.custom_minimum_size = btn_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
		for style_name: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
			var sb := btn.get_theme_stylebox(style_name) as SteelPlateStyle
			if sb != null:
				sb.set_corner_radius_all(corner)

	var box := _panel.get_theme_stylebox(&"panel") as SteelPlateStyle
	if box != null:
		box.set_corner_radius_all(corner)
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k

	_panel.custom_minimum_size = Vector2(tuning.panel_min_size_px.x * k, tuning.panel_min_size_px.y * k)
	_prompts.apply_size(k)
	_fit_details(screen_height)
	_center_panel()


func _fit_details(screen_height: float) -> void:
	var k := maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var header_height := _title_label.get_combined_minimum_size().y \
			+ _headline_label.get_combined_minimum_size().y + _score_label.get_combined_minimum_size().y
	var gaps := 4 * _vbox.get_theme_constant(&"separation")
	var padding := 2.0 * tuning.panel_padding_px.y * k
	var chrome := header_height + _actions.get_combined_minimum_size().y + gaps + padding
	var prompts_h := _prompts.get_combined_minimum_size().y if _prompts != null else 0.0
	var available := maxf(0.0, screen_height - prompts_h - chrome - padding)
	var content := _details.get_combined_minimum_size().y
	_details_scroll.custom_minimum_size.y = minf(content, available)
	var scrollable := _details_scroll.visible and content > available
	if not scrollable and _details_scroll.has_focus():
		_quit_btn.grab_focus()
	_details_scroll.focus_mode = Control.FOCUS_ALL if scrollable else Control.FOCUS_NONE
	for btn: Button in [_rematch_btn, _quit_btn]:
		_link(btn, SIDE_TOP, _details_scroll if scrollable else btn)


func _center_panel() -> void:
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	# Centred in the space above the prompt bar.
	if _prompts != null:
		var lift := _prompts.get_combined_minimum_size().y * 0.5
		_panel.offset_top -= lift
		_panel.offset_bottom -= lift


## The button prompt bar along the bottom of the screen.
func get_prompt_bar() -> PromptBar:
	return _prompts


func _apply_stats_sizes(k: float) -> void:
	var stats_px := maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k))
	_stats_grid.add_theme_constant_override(&"h_separation", roundi(tuning.stats_gap_px.x * k))
	_stats_grid.add_theme_constant_override(&"v_separation", roundi(tuning.stats_gap_px.y * k))
	var i := 0
	for cell: Node in _stats_grid.get_children():
		var lbl := cell as Label
		lbl.add_theme_font_size_override(&"font_size", stats_px)
		var w := tuning.stats_column_px.x if i % 3 == 0 else (tuning.stats_column_px.y if i % 3 == 1 else tuning.stats_column_px.z)
		lbl.custom_minimum_size.x = w * k
		i += 1
	_potg_header_label.add_theme_font_size_override(&"font_size",
			maxi(tuning.min_font_px, roundi(tuning.potg_header_font_size * k)))
	_potg_name_label.add_theme_font_size_override(&"font_size",
			maxi(tuning.min_font_px, roundi(tuning.potg_name_font_size * k)))
	_potg_detail_label.add_theme_font_size_override(&"font_size",
			maxi(tuning.min_font_px, roundi(tuning.potg_detail_font_size * k)))
	_potg_box.add_theme_constant_override(&"separation", roundi(tuning.stats_gap_px.y * k))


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
	var box := MoltenSteel.panel_style()
	_panel.add_theme_stylebox_override(&"panel", box)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	_panel.minimum_size_changed.connect(_center_panel)

	_vbox = VBoxContainer.new()
	_vbox.name = &"Layout"
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_vbox)

	# Molten Steel type (#796): FINAL in tracked prompt text, the result as a chrome
	# headline with a molten glow, the score in the scoreboard face.
	_title_label = _make_label(&"Title", tuning.text_color)
	_title_label.theme_type_variation = MoltenSteel.PROMPT
	_title_label.remove_theme_color_override(&"font_color")
	_vbox.add_child(_title_label)

	_headline_label = _make_label(&"Headline", tuning.accent_color)
	_headline_label.theme_type_variation = MoltenSteel.HEADLINE
	_headline_label.remove_theme_color_override(&"font_color")
	_vbox.add_child(_headline_label)

	_score_label = _make_label(&"Score", tuning.text_color)
	_score_label.theme_type_variation = MoltenSteel.SCORE
	_score_label.remove_theme_color_override(&"font_color")
	_vbox.add_child(_score_label)

	_details_scroll = ScrollContainer.new()
	_details_scroll.name = &"DetailsScroll"
	_details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details_scroll.gui_input.connect(_on_details_input)
	_details_scroll.focus_entered.connect(_details_scroll.queue_redraw)
	_details_scroll.focus_exited.connect(_details_scroll.queue_redraw)
	_details_scroll.draw.connect(_draw_details_focus)
	_vbox.add_child(_details_scroll)

	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_scroll.add_child(_details)

	_stats_grid = GridContainer.new()
	_stats_grid.name = &"BoxScore"
	_stats_grid.columns = 3
	_stats_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_details.add_child(_stats_grid)

	_potg_box = VBoxContainer.new()
	_potg_box.name = &"PlayerOfTheGame"
	_details.add_child(_potg_box)
	_potg_header_label = _make_label(&"PotgHeader", tuning.accent_color)
	_potg_box.add_child(_potg_header_label)
	_potg_name_label = _make_label(&"PotgName", tuning.text_color)
	_potg_name_label.theme_type_variation = MoltenSteel.HEADLINE
	_potg_name_label.remove_theme_color_override(&"font_color")
	_potg_box.add_child(_potg_name_label)
	_potg_detail_label = _make_label(&"PotgDetail", tuning.text_color)
	_potg_box.add_child(_potg_detail_label)

	_badges = VBoxContainer.new()
	_badges.name = &"MilestoneBadges"
	_details.add_child(_badges)
	_drive_chart = VBoxContainer.new()
	_drive_chart.name = &"DriveChart"
	_details.add_child(_drive_chart)

	_actions = HBoxContainer.new()
	_actions.name = &"Actions"
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_child(_actions)

	_rematch_btn = _make_button(&"Rematch")
	UiSfx.bind(_rematch_btn)
	_rematch_btn.pressed.connect(trigger_rematch)
	_actions.add_child(_rematch_btn)

	_quit_btn = _make_button(&"Quit")
	UiSfx.bind(_quit_btn, &"ui_cancel")
	_quit_btn.pressed.connect(trigger_quit)
	_actions.add_child(_quit_btn)

	_prompts = PromptBar.new()
	add_child(_prompts)
	_prompts.set_prompts([PromptBar.button(&"a", &"HUD_PROMPT_SELECT")])

	_wire_focus()
	_refresh_texts()


func _wire_focus() -> void:
	_link(_rematch_btn, SIDE_LEFT, _quit_btn)
	_link(_rematch_btn, SIDE_RIGHT, _quit_btn)
	_link(_rematch_btn, SIDE_TOP, _rematch_btn)
	_link(_rematch_btn, SIDE_BOTTOM, _rematch_btn)
	_link(_quit_btn, SIDE_LEFT, _rematch_btn)
	_link(_quit_btn, SIDE_RIGHT, _rematch_btn)
	_link(_quit_btn, SIDE_TOP, _quit_btn)
	_link(_quit_btn, SIDE_BOTTOM, _quit_btn)


func _link(from: Control, side: Side, to: Control) -> void:
	from.set_focus_neighbor(side, from.get_path_to(to))


func _refresh_texts() -> void:
	_title_label.text = model.get_title()
	_headline_label.text = model.get_headline()
	_score_label.text = model.get_score_line()
	_refresh_stats()
	_refresh_recap_section(_badges, &"HUD_RECAP_BADGES", model.get_badge_rows())
	_refresh_recap_section(_drive_chart, &"HUD_RECAP_DRIVES", model.get_drive_rows())
	_details_scroll.visible = _stats_grid.visible or _badges.visible or _drive_chart.visible
	_rematch_btn.text = _t(&"HUD_REMATCH")
	_quit_btn.text = _t(&"HUD_QUIT")


## Rebuilds the box score grid (header row, then one row per stat) and the
## Player of the Game block; both hide when there are no stats.
func _refresh_stats() -> void:
	for cell: Node in _stats_grid.get_children():
		_stats_grid.remove_child(cell)
		cell.free()
	var show_stats := model.has_stats()
	_stats_grid.visible = show_stats
	_potg_box.visible = show_stats and not model.get_player_of_the_game().is_empty()
	if not show_stats:
		return
	_add_cell("", HORIZONTAL_ALIGNMENT_LEFT, tuning.accent_color)
	_add_cell(model.get_home_label(), HORIZONTAL_ALIGNMENT_CENTER, tuning.accent_color)
	_add_cell(model.get_away_label(), HORIZONTAL_ALIGNMENT_CENTER, tuning.accent_color)
	for row: PackedStringArray in model.get_stat_rows():
		_add_cell(row[0], HORIZONTAL_ALIGNMENT_LEFT, tuning.text_color)
		_add_cell(row[1], HORIZONTAL_ALIGNMENT_CENTER, tuning.text_color)
		_add_cell(row[2], HORIZONTAL_ALIGNMENT_CENTER, tuning.text_color)
	_potg_header_label.text = model.get_potg_header()
	_potg_name_label.text = model.get_potg_name()
	_potg_detail_label.text = model.get_potg_detail()


func _refresh_recap_section(section: VBoxContainer, title_key: StringName, rows: PackedStringArray) -> void:
	for child: Node in section.get_children():
		section.remove_child(child)
		child.queue_free()
	section.visible = not rows.is_empty()
	if rows.is_empty():
		return
	var title := _make_label(&"Heading", tuning.accent_color)
	title.text = _t(title_key)
	section.add_child(title)
	for row in rows:
		var label := _make_label(&"Row", tuning.text_color)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = row
		section.add_child(label)


func _on_details_input(event: InputEvent) -> void:
	var bar := _details_scroll.get_v_scroll_bar()
	if event.is_action_pressed(&"ui_down", true) and bar.value < bar.max_value - bar.page:
		_details_scroll.scroll_vertical += roundi(bar.page / 3.0)
	elif event.is_action_pressed(&"ui_up", true):
		_details_scroll.scroll_vertical -= roundi(bar.page / 3.0)
	elif event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"ui_cancel") \
			or event.is_action_pressed(&"ui_down"):
		_quit_btn.grab_focus()
	elif event.is_action_pressed(&"ui_left"):
		(_rematch_btn if _rematch_btn.visible else _quit_btn).grab_focus()
	else:
		return
	_details_scroll.accept_event()


func _draw_details_focus() -> void:
	if _details_scroll.has_focus():
		_details_scroll.draw_rect(Rect2(Vector2.ZERO, _details_scroll.size), tuning.accent_color, false, 2.0)


func _add_cell(text: String, align: HorizontalAlignment, color: Color) -> void:
	var lbl := _make_label(&"Cell", color)
	lbl.text = text
	lbl.horizontal_alignment = align
	_stats_grid.add_child(lbl)


func _make_label(label_name: StringName, color: Color) -> Label:
	var lbl := Label.new()
	lbl.name = String(label_name)
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override(&"font_color", color)
	return lbl


func _make_button(btn_name: StringName) -> Button:
	var btn := Button.new()
	btn.name = String(btn_name)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	MoltenSteel.style_button(btn)
	return btn


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
