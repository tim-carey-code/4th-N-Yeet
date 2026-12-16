# HUD for Crush the Carrier: round timer, a live leaderboard (who holds the
# ball is marked), a short feed of hits and escapes, and the end-of-round
# standings with the human's place and medal.
class_name CrushCarrierHud
extends Control

signal play_again_requested
signal quit_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
## Seconds a feed line stays up, and how many show at once.
const FEED_SEC := 2.2
const FEED_MAX := 4
## The marker shown beside the ball carrier's name.
const BALL_MARK := "●"

@export var tuning: EndOfGameTuning = DEFAULT_TUNING

var _score: CrushCarrierScore
var _names: Array[String] = []
var _colors: Array[Color] = []
var _human := 0
var _carrier := -1
var _time_left := 0.0

var _top: PanelContainer
var _timer_label: Label
var _you_label: Label
var _hint_label: Label
var _board: PanelContainer
var _rows: Array[Label] = []
var _feed: VBoxContainer
var _feed_ages: Array[float] = []
var _summary_backdrop: ColorRect
var _summary_panel: PanelContainer
var _summary_title: Label
var _summary_medal: Label
var _summary_rows: VBoxContainer
var _play_again_btn: Button
var _quit_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()


func bind(score: CrushCarrierScore, names: Array[String], colors: Array[Color], human: int) -> void:
	_score = score
	_names = names
	_colors = colors
	_human = human
	for row in _rows:
		row.queue_free()
	_rows.clear()
	var box := _board.get_child(0) as VBoxContainer
	for i in _names.size():
		var row := _make_label(box, _colors[i] if i < _colors.size() else tuning.text_color)
		_rows.append(row)
	_apply_sizes()
	refresh()


func set_time_left(sec: float) -> void:
	_time_left = sec
	refresh()


func set_carrier(index: int) -> void:
	_carrier = index
	refresh()


## Adds a line to the hit feed (newest at the top).
func push_feed(text: String, color: Color) -> void:
	var lbl := _make_label(_feed, color, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.text = text
	_feed.move_child(lbl, 0)
	_feed_ages.insert(0, 0.0)
	while _feed.get_child_count() > FEED_MAX:
		var last := _feed.get_child(_feed.get_child_count() - 1)
		_feed.remove_child(last)
		last.queue_free()
		_feed_ages.pop_back()
	_apply_sizes()


func feed_count() -> int:
	return _feed.get_child_count() if _feed != null else 0


func _process(delta: float) -> void:
	for i in range(_feed_ages.size() - 1, -1, -1):
		_feed_ages[i] += delta
		var lbl := _feed.get_child(i) as Label
		if _feed_ages[i] >= FEED_SEC:
			_feed.remove_child(lbl)
			lbl.queue_free()
			_feed_ages.remove_at(i)
		elif lbl != null:
			lbl.modulate.a = clampf((FEED_SEC - _feed_ages[i]) / 0.4, 0.0, 1.0)


func refresh() -> void:
	if _timer_label == null:
		return
	_timer_label.text = String(tr(&"HUD_MINIGAME_TIME_FMT")).format({"sec": ceili(maxf(_time_left, 0.0))})
	_hint_label.text = String(tr(&"HUD_CRUSH_CARRYING" if _carrier == _human else &"HUD_CRUSH_HINT"))
	if _score == null:
		return
	_you_label.text = String(tr(&"HUD_CRUSH_YOU_FMT")).format({
		"score": _score.scores[_human],
		"place": _score.place_of(_human),
		"count": _score.scores.size(),
	})
	var order := _score.standings()
	for slot in mini(order.size(), _rows.size()):
		var i := order[slot]
		var row := _rows[slot]
		var mark := BALL_MARK + " " if i == _carrier else "   "
		row.text = "%s%s  %d" % [mark, _names[i], _score.scores[i]]
		row.add_theme_color_override(&"font_color", _colors[i] if i < _colors.size() else tuning.text_color)


func show_summary(medal_key: StringName) -> void:
	for c in _summary_rows.get_children():
		c.queue_free()
	var order := _score.standings() if _score != null else ([] as Array[int])
	for slot in order.size():
		var i := order[slot]
		var row := _make_label(_summary_rows, _colors[i] if i < _colors.size() else tuning.text_color,
				HORIZONTAL_ALIGNMENT_CENTER)
		row.text = "%d.  %s   %d" % [_score.place_of(i), _names[i], _score.scores[i]]
	var winner := order[0] if not order.is_empty() else -1
	if winner == _human:
		_summary_title.text = String(tr(&"HUD_CRUSH_YOU_WIN"))
	elif winner >= 0:
		_summary_title.text = String(tr(&"HUD_CRUSH_WINNER_FMT")).format({"name": _names[winner]})
	_summary_medal.text = String(tr(medal_key))
	_play_again_btn.text = String(tr(&"HUD_MINIGAME_PLAY_AGAIN"))
	_quit_btn.text = String(tr(&"HUD_MINIGAME_QUIT"))
	_summary_backdrop.visible = true
	_summary_panel.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_sizes()
	_play_again_btn.grab_focus()


func is_summary_visible() -> bool:
	return _summary_panel != null and _summary_panel.visible


func get_play_again_button() -> Button:
	return _play_again_btn


func get_quit_button() -> Button:
	return _quit_btn


func get_board_rows() -> Array[Label]:
	return _rows


func _build() -> void:
	_top = PanelContainer.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.add_theme_stylebox_override(&"panel", _panel_style(0.85, 10))
	add_child(_top)
	var top_box := VBoxContainer.new()
	_top.add_child(top_box)
	_timer_label = _make_label(top_box, tuning.accent_color, HORIZONTAL_ALIGNMENT_CENTER)
	_you_label = _make_label(top_box, tuning.text_color, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_label = _make_label(top_box, tuning.text_color, HORIZONTAL_ALIGNMENT_CENTER)

	_board = PanelContainer.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_board.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_board.add_theme_stylebox_override(&"panel", _panel_style(0.8, 10))
	add_child(_board)
	_board.add_child(VBoxContainer.new())

	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.set_anchors_preset(Control.PRESET_CENTER)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_feed.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_feed)

	_summary_backdrop = ColorRect.new()
	_summary_backdrop.color = Color(0.0, 0.0, 0.0, 0.65)
	_summary_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_summary_backdrop.visible = false
	add_child(_summary_backdrop)

	_summary_panel = PanelContainer.new()
	_summary_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_summary_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_summary_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_summary_panel.add_theme_stylebox_override(&"panel", _panel_style(1.0, 24))
	_summary_panel.visible = false
	add_child(_summary_panel)
	var svbox := VBoxContainer.new()
	_summary_panel.add_child(svbox)
	_summary_title = _make_label(svbox, tuning.accent_color, HORIZONTAL_ALIGNMENT_CENTER)
	_summary_medal = _make_label(svbox, tuning.accent_color, HORIZONTAL_ALIGNMENT_CENTER)
	_summary_rows = VBoxContainer.new()
	svbox.add_child(_summary_rows)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	svbox.add_child(actions)
	_play_again_btn = _make_btn(actions, func() -> void: play_again_requested.emit())
	_quit_btn = _make_btn(actions, func() -> void: quit_requested.emit())


func _panel_style(alpha: float, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tuning.panel_color.r, tuning.panel_color.g, tuning.panel_color.b, alpha)
	style.set_content_margin_all(margin)
	return style


func _make_label(parent: Container, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.horizontal_alignment = align
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_color_override(&"font_color", color)
	lbl.add_theme_color_override(&"font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override(&"outline_size", 4)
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


func _apply_sizes() -> void:
	if _timer_label == null:
		return
	var k := maxf(get_viewport_rect().size.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var small := maxi(tuning.min_font_px, roundi(16.0 * k))
	var big := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var mid := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	_timer_label.add_theme_font_size_override(&"font_size", big)
	_you_label.add_theme_font_size_override(&"font_size", mid)
	_hint_label.add_theme_font_size_override(&"font_size", small)
	for row in _rows:
		row.add_theme_font_size_override(&"font_size", small)
	for lbl: Node in _feed.get_children():
		(lbl as Label).add_theme_font_size_override(&"font_size", mid)
	_summary_title.add_theme_font_size_override(&"font_size", big)
	_summary_medal.add_theme_font_size_override(&"font_size", mid)
	for lbl: Node in _summary_rows.get_children():
		(lbl as Label).add_theme_font_size_override(&"font_size", mid)
	for btn: Button in [_play_again_btn, _quit_btn]:
		btn.custom_minimum_size = Vector2(tuning.button_min_size_px.x * k, tuning.button_min_size_px.y * k)
		btn.add_theme_font_size_override(&"font_size", mid)
	# The feed sits a little above the middle of the screen.
	_feed.position.y = -get_viewport_rect().size.y * 0.18
