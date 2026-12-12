# Street Mini-Game HUD & End-of-Round Summary (issue #482).
class_name MiniGameHud
extends Control

signal play_again_requested
signal quit_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")

@export var tuning: EndOfGameTuning = DEFAULT_TUNING

var _session: MiniGameSession
var _banner: PanelContainer
var _title_label: Label
var _score_label: Label
var _progress_label: Label
var _summary_backdrop: ColorRect
var _summary_panel: PanelContainer
var _summary_title: Label
var _summary_tier: Label
var _summary_score: Label
var _summary_details: Label
var _play_again_btn: Button
var _quit_btn: Button
var _last_summary: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()
	_refresh_live()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _banner != null:
		_refresh_live()
		if not _last_summary.is_empty():
			_refresh_summary()


func bind(session: MiniGameSession) -> void:
	_session = session
	if _session != null:
		_session.score_changed.connect(func(_s: int, _d: int, _r: StringName) -> void: _refresh_live())
		_session.rep_completed.connect(func(_done: int, _t: int) -> void: _refresh_live())
	_refresh_live()


func _process(_delta: float) -> void:
	if _session != null and not _session.is_finished:
		_refresh_live()


func show_summary(summary: Dictionary) -> void:
	_last_summary = summary
	_refresh_summary()
	_summary_backdrop.visible = true
	_summary_panel.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_play_again_btn.grab_focus()


func is_summary_visible() -> bool:
	return _summary_panel != null and _summary_panel.visible


func get_play_again_button() -> Button:
	return _play_again_btn


func get_quit_button() -> Button:
	return _quit_btn


func _build() -> void:
	_banner = PanelContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var banner_style := StyleBoxFlat.new()
	banner_style.bg_color = Color(tuning.panel_color.r, tuning.panel_color.g, tuning.panel_color.b, 0.88)
	banner_style.set_content_margin_all(10)
	_banner.add_theme_stylebox_override(&"panel", banner_style)
	add_child(_banner)

	var vbox := VBoxContainer.new()
	_banner.add_child(vbox)
	_title_label = _make_label(vbox, tuning.accent_color)
	_score_label = _make_label(vbox, tuning.text_color)
	_progress_label = _make_label(vbox, tuning.text_color)

	_summary_backdrop = ColorRect.new()
	_summary_backdrop.color = Color(0.0, 0.0, 0.0, 0.65)
	_summary_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_summary_backdrop.visible = false
	add_child(_summary_backdrop)

	_summary_panel = PanelContainer.new()
	_summary_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_summary_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_summary_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = tuning.panel_color
	panel_style.set_content_margin_all(24)
	_summary_panel.add_theme_stylebox_override(&"panel", panel_style)
	_summary_panel.visible = false
	add_child(_summary_panel)

	var svbox := VBoxContainer.new()
	_summary_panel.add_child(svbox)
	_summary_title = _make_label(svbox, tuning.accent_color, HORIZONTAL_ALIGNMENT_CENTER)
	_summary_tier = _make_label(svbox, tuning.accent_color, HORIZONTAL_ALIGNMENT_CENTER)
	_summary_score = _make_label(svbox, tuning.text_color, HORIZONTAL_ALIGNMENT_CENTER)
	_summary_details = _make_label(svbox, tuning.text_color, HORIZONTAL_ALIGNMENT_CENTER)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	svbox.add_child(actions)
	_play_again_btn = _make_btn(actions, func() -> void: play_again_requested.emit())
	_quit_btn = _make_btn(actions, func() -> void: quit_requested.emit())


func _make_label(parent: Container, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.horizontal_alignment = align
	lbl.add_theme_color_override(&"font_color", color)
	parent.add_child(lbl)
	return lbl


func _make_btn(parent: Container, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = tuning.button_color
	normal.set_content_margin_all(10)
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	focused.set_content_margin_all(10)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"focus", focused)
	btn.add_theme_stylebox_override(&"pressed", focused)
	btn.add_theme_color_override(&"font_color", tuning.text_color)
	UiSfx.bind(btn)
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


func _refresh_live() -> void:
	if _title_label == null or _session == null or _session.rule == null:
		return
	var r := _session.rule
	_title_label.text = String(tr(r.title_key))
	_score_label.text = String(tr(&"HUD_MINIGAME_SCORE_FMT")).format({"score": _session.score})
	if r.end_condition == MiniGameRule.EndCondition.TIMED:
		_progress_label.text = String(tr(&"HUD_MINIGAME_TIME_FMT")).format({
			"sec": ceili(_session.time_remaining_sec),
		})
	else:
		_progress_label.text = String(tr(&"HUD_MINIGAME_REPS_FMT")).format({
			"done": _session.reps_completed,
			"total": r.target_reps,
		})


func _refresh_summary() -> void:
	if _last_summary.is_empty():
		return
	var title := String(tr(_session.rule.title_key)) if _session != null and _session.rule != null else ""
	_summary_title.text = String(tr(&"HUD_MINIGAME_SUMMARY_TITLE_FMT")).format({"title": title})
	_summary_tier.text = String(tr(_last_summary.get("tier_key", &"HUD_MINIGAME_TIER_NONE")))
	_summary_score.text = String(tr(&"HUD_MINIGAME_FINAL_SCORE_FMT")).format({
		"score": _last_summary.get("score", 0),
	})
	var is_offense := _session != null and _session.rule != null and _session.rule.human_on_offense
	if is_offense:
		_summary_details.text = String(tr(&"HUD_MINIGAME_OFF_SUMMARY_FMT")).format({
			"catches": _last_summary.get("completions", 0),
			"walls": _last_summary.get("wall_catches", 0),
			"tds": _last_summary.get("touchdowns", 0),
		})
	else:
		_summary_details.text = String(tr(&"HUD_MINIGAME_DEF_SUMMARY_FMT")).format({
			"tackles": _last_summary.get("tackles", 0),
			"hits": _last_summary.get("big_hits", 0),
			"fumbles": _last_summary.get("fumbles", 0),
			"sacks": _last_summary.get("sacks", 0),
		})
	_play_again_btn.text = String(tr(&"HUD_MINIGAME_PLAY_AGAIN"))
	_quit_btn.text = String(tr(&"HUD_MINIGAME_QUIT"))


func _apply_sizes() -> void:
	var k := maxf(get_viewport_rect().size.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var hud_px := maxi(tuning.min_font_px, roundi(16.0 * k))
	_title_label.add_theme_font_size_override(&"font_size", hud_px)
	_score_label.add_theme_font_size_override(&"font_size", hud_px)
	_progress_label.add_theme_font_size_override(&"font_size", hud_px)
	_summary_title.add_theme_font_size_override(&"font_size", maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k)))
	_summary_tier.add_theme_font_size_override(&"font_size", maxi(tuning.min_font_px, roundi(tuning.button_font_size * k)))
	_summary_score.add_theme_font_size_override(&"font_size", maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k)))
	_summary_details.add_theme_font_size_override(&"font_size", maxi(tuning.min_font_px, roundi(tuning.button_font_size * k)))
	for btn: Button in [_play_again_btn, _quit_btn]:
		btn.custom_minimum_size = Vector2(tuning.button_min_size_px.x * k, tuning.button_min_size_px.y * k)
		btn.add_theme_font_size_override(&"font_size", maxi(tuning.min_font_px, roundi(tuning.button_font_size * k)))
