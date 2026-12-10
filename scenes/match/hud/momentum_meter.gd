# The game momentum meter on the match HUD (issue #378, #359): one centre-out
# bar, the away team's half on the left and the home team's on the right, with the
# crowd hype tier in words (colour is never the only cue). Bottom centre, so it
# clears the scoreboard (top), the Yeet meters (bottom left) and the play picker
# (bottom right). Fed by Match.momentum_changed; every word goes through the hud
# translation table.
class_name MomentumMeter
extends Control

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")

var _value := 0.0
var _tier := MomentumTracker.Hype.QUIET
var _panel: PanelContainer
var _title: Label
var _status: Label
var _away_bar: ProgressBar
var _home_bar: ProgressBar


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		refresh()


## Momentum from -1 (away) to +1 (home) and its hype tier (MomentumTracker.Hype).
func set_momentum(value: float, tier: int) -> void:
	_value = clampf(value, -1.0, 1.0)
	_tier = tier
	refresh()


func get_panel() -> PanelContainer:
	return _panel


func get_status() -> String:
	return _status.text if _status != null else ""


func get_home_bar() -> ProgressBar:
	return _home_bar


func get_away_bar() -> ProgressBar:
	return _away_bar


func refresh() -> void:
	if _status == null:
		return
	_title.text = tr(&"HUD_MOMENTUM")
	_home_bar.value = maxf(_value, 0.0) * 100.0
	_away_bar.value = maxf(-_value, 0.0) * 100.0
	if is_zero_approx(_value):
		_status.text = tr(&"HUD_MOMENTUM_EVEN")
		return
	var team := tr(&"HUD_HOME" if _value > 0.0 else &"HUD_AWAY")
	var tier_key: StringName = [&"HUD_HYPE_QUIET", &"HUD_HYPE_WARMING", &"HUD_HYPE_ELECTRIC",
			&"HUD_HYPE_DEAFENING"][clampi(_tier, 0, 3)]
	_status.text = tr(&"HUD_MOMENTUM_FMT").format({"team": team, "tier": tr(tier_key)})


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = tuning.panel_color
	_panel.add_theme_stylebox_override(&"panel", box_style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.name = &"Rows"
	_panel.add_child(box)
	_title = _label(&"Title")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	var bars := HBoxContainer.new()
	bars.name = &"Bars"
	bars.add_theme_constant_override(&"separation", 2)
	box.add_child(bars)
	_away_bar = _bar(&"AwayBar", tuning.yeet_active_color, ProgressBar.FILL_END_TO_BEGIN)
	_home_bar = _bar(&"HomeBar", tuning.yeet_charge_color, ProgressBar.FILL_BEGIN_TO_END)
	bars.add_child(_away_bar)
	bars.add_child(_home_bar)
	_status = _label(&"Status")
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)


func _bar(bar_name: StringName, color: Color, fill: ProgressBar.FillMode) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = String(bar_name)
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.fill_mode = fill
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.6)
	bar.add_theme_stylebox_override(&"background", back)
	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = color
	bar.add_theme_stylebox_override(&"fill", fill_style)
	return bar


func _label(label_name: StringName) -> Label:
	var l := Label.new()
	l.name = String(label_name)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # translated in refresh()
	l.add_theme_color_override(&"font_color", tuning.text_color)
	l.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


## Sizes everything for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	var k := screen_height / HudTuning.REFERENCE_HEIGHT_PX
	var box_style := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	box_style.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
	box_style.content_margin_left = tuning.panel_padding_px.x * k * 0.5
	box_style.content_margin_right = tuning.panel_padding_px.x * k * 0.5
	box_style.content_margin_top = tuning.panel_padding_px.y * k * 0.5
	box_style.content_margin_bottom = tuning.panel_padding_px.y * k * 0.5
	for l: Label in [_title, _status]:
		l.add_theme_font_size_override(&"font_size", maxi(1, roundi(tuning.yeet_font_size * k)))
		l.add_theme_constant_override(&"outline_size", roundi(tuning.text_outline_px * k))
	_status.custom_minimum_size.x = 220.0 * k
	var half := Vector2(tuning.yeet_bar_size_px) * k
	half.x = 110.0 * k
	_away_bar.custom_minimum_size = half
	_home_bar.custom_minimum_size = half
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_panel.offset_bottom = -screen_height * tuning.yeet_bottom_margin_frac
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
