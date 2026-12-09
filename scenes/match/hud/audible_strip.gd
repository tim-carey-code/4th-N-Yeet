# Pre-snap HUD for the human (issue #165, docs/gdd/05 and 06): a compact
# quick-swap strip of up to 4 audibles, a button hint while the team is lined
# up, and a short callout when the play is flipped or audibled. Built in code;
# the match scene opens it, fills it and listens for audible_chosen. Sizes and
# colours come from the play picker's tuning (data/ui/play_picker_tuning.tres)
# so both pre-snap panels look alike.
class_name AudibleStrip
extends Control

## The human picked this play on the strip. The strip has already closed.
signal audible_chosen(play: Play)
## The strip closed without a pick (cancel, the audible button again, the snap).
signal dismissed

const DEFAULT_TUNING := preload("res://data/ui/play_picker_tuning.tres")

@export var tuning: PlayPickerTuning = DEFAULT_TUNING
## Seconds a callout stays up.
var callout_s := 1.5

var _plays: Array[Play] = []
var _open := false
var _panel: PanelContainer
var _title: Label
var _row: HBoxContainer
var _buttons: Array[Button] = []
var _hint: Label
var _callout: Label
var _callout_left := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()


func _process(delta: float) -> void:
	tick(delta)


## Counts down the callout (the match also calls this when stepped by hand).
func tick(delta: float) -> void:
	if _callout_left > 0.0:
		_callout_left -= delta
		if _callout_left <= 0.0 and _callout != null:
			_callout.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if _open and event.is_action_pressed(&"ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()


## Shows the strip with these plays (at most the first 4 are expected) and
## focuses the first. Returns false, and stays closed, with no play to offer.
func open(plays: Array[Play]) -> bool:
	_plays = plays.duplicate()
	if _plays.is_empty():
		close()
		return false
	_rebuild()
	_open = true
	_panel.visible = true
	_hint.visible = false
	_buttons[0].grab_focus()
	return true


## The player closed the strip without choosing an audible.
func cancel() -> void:
	if _open:
		UiSfx.play(&"ui_cancel")
	close()


## Hides the strip. Emits dismissed if it was open.
func close() -> void:
	var was_open := _open
	_open = false
	if _panel != null:
		_panel.visible = false
		for b: Button in _buttons:
			if b.has_focus():
				b.release_focus()
		_hint.visible = _hint.text != ""
	if was_open:
		dismissed.emit()


func is_open() -> bool:
	return _open


## The plays on the strip now, in button order.
func get_plays() -> Array[Play]:
	return _plays.duplicate()


func get_buttons() -> Array[Button]:
	return _buttons.duplicate()


## Picks the idx-th play on the strip, closes it and emits audible_chosen.
func choose(idx: int) -> Play:
	if not _open or idx < 0 or idx >= _plays.size():
		return null
	var play := _plays[idx]
	_open = false
	_panel.visible = false
	_hint.visible = _hint.text != ""
	audible_chosen.emit(play)
	return play


## The button hint shown while the human's team is lined up (empty hides it).
func set_hint(text: String) -> void:
	if _hint == null:
		return
	_hint.text = text
	_hint.visible = text != "" and not _open


func get_hint() -> String:
	return _hint.text if _hint != null else ""


## Shows text in the callout for callout_s seconds.
func show_callout(text: String) -> void:
	if _callout == null:
		return
	UiSfx.play(&"audible_chime")
	_callout.text = text
	_callout.visible = true
	_callout_left = callout_s


## The callout on screen now, or empty.
func get_callout() -> String:
	return _callout.text if _callout != null and _callout.visible else ""


func _build() -> void:
	if tuning == null:
		tuning = DEFAULT_TUNING
	_callout = Label.new()
	_callout.name = &"Callout"
	_callout.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.add_theme_color_override(&"font_color", tuning.text_color)
	_callout.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_callout.add_theme_constant_override(&"outline_size", 6)
	_callout.visible = false
	add_child(_callout)

	_hint = Label.new()
	_hint.name = &"Hint"
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override(&"font_color", tuning.text_color)
	_hint.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override(&"outline_size", 4)
	_hint.visible = false
	add_child(_hint)

	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color
	_panel.add_theme_stylebox_override(&"panel", box)
	_panel.visible = false
	add_child(_panel)
	var vbox := VBoxContainer.new()
	vbox.name = &"Layout"
	_panel.add_child(vbox)
	_title = Label.new()
	_title.name = &"Title"
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override(&"font_color", tuning.text_color)
	vbox.add_child(_title)
	_row = HBoxContainer.new()
	_row.name = &"Row"
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_row)


func _rebuild() -> void:
	for b: Button in _buttons:
		_row.remove_child(b)
		b.free()
	_buttons.clear()
	_title.text = tr(&"HUD_AUDIBLE_TITLE")
	for i in _plays.size():
		var b := _make_button(i, _plays[i])
		_row.add_child(b)
		_buttons.append(b)
	var n := _buttons.size()
	if n == 0:
		return
	for i in n:
		var b := _buttons[i]
		b.focus_neighbor_left = b.get_path_to(_buttons[maxi(0, i - 1)])
		b.focus_neighbor_right = b.get_path_to(_buttons[mini(n - 1, i + 1)])
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)
	_apply_sizes()


func _make_button(i: int, play: Play) -> Button:
	var b := Button.new()
	UiSfx.bind_focus(b)
	b.name = "Audible%d" % i
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_ALL
	b.text = play.display_name
	var normal := StyleBoxFlat.new()
	normal.bg_color = tuning.button_color
	normal.set_corner_radius_all(tuning.panel_corner_px)
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	focused.set_corner_radius_all(tuning.panel_corner_px)
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", focused)
	b.add_theme_stylebox_override(&"focus", focused)
	b.add_theme_stylebox_override(&"pressed", focused)
	b.add_theme_color_override(&"font_color", tuning.text_color)
	var idx := i
	b.pressed.connect(func() -> void: choose(idx))
	return b


## Bottom centre strip, hint just above it, callout high in the middle; sizes
## scale with the viewport height like the play picker (720 p = 1:1).
func _apply_sizes() -> void:
	if is_inside_tree():
		apply_sizes(get_viewport_rect().size.y)


## Lays the strip out for a viewport this many pixels high.
func apply_sizes(h: float) -> void:
	if _panel == null or tuning == null:
		return
	var k := maxf(h, 1.0) / PlayPickerTuning.REFERENCE_HEIGHT_PX
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var title_px := maxi(tuning.min_font_px, roundi(tuning.title_font_size * k))
	_title.add_theme_font_size_override(&"font_size", title_px)
	_hint.add_theme_font_size_override(&"font_size", btn_px)
	_callout.add_theme_font_size_override(&"font_size", roundi(title_px * 1.5))
	for b: Button in _buttons:
		b.add_theme_font_size_override(&"font_size", btn_px)
		b.custom_minimum_size = Vector2(tuning.card_min_size_px.x * k, tuning.card_min_size_px.y * k * 0.8)
	_row.add_theme_constant_override(&"separation", roundi(tuning.grid_gap_px.x * k))
	var box := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	if box != null:
		box.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -h * tuning.bottom_margin_frac
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_bottom = -h * tuning.bottom_margin_frac
	_callout.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_callout.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_callout.offset_top = h * 0.18
