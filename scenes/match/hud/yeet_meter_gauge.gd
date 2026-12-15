# The Yeet Meters on the match HUD (issue #164, GDD 11): one bar per team,
# stacked in the bottom left corner so they clear the scoreboard (top) and the
# play picker (bottom right). Each row says what the meter is doing in words as
# well as color: charging shows the percentage, a full meter shows the button
# to press, a cash-in shows "YEET!". Listens to Events.yeet_meter_changed;
# every word goes through the hud translation table. Molten Steel look (#796): a
# plain steel plate, a thin slanted molten bar in the theme's dark well, Oswald
# prompt text; the status turns amber when the meter is ready.
class_name YeetMeterGauge
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")
const TEAM_COUNT := 2

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")
@export var yeet_tuning: YeetMeterTuning = preload("res://data/rules/yeet_meter_tuning.tres")

## The bus to listen on. Null means the Events autoload; tests pass their own.
## Set it before the gauge enters the tree.
var events: EventsBus = null

var _fractions: Array[float] = [0.0, 0.0]
## Meter points (as a share of a full meter) the style ticker is still flying in, per
## team. The bar and the percentage leave them out until the row lands (#515).
var _pending: Array[float] = [0.0, 0.0]
var _active: Array[bool] = [false, false]
var _super_active: Array[bool] = [false, false]
var _box: VBoxContainer
var _panel: PanelContainer
var _rows: Array[Dictionary] = []
var _connected_bus: EventsBus = null


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.yeet_meter_changed.connect(_on_meter_changed)
	_connected_bus.yeet_meter_ended.connect(_on_ended)
	_connected_bus.input_binding_changed.connect(_on_binding_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.yeet_meter_changed.disconnect(_on_meter_changed)
		_connected_bus.yeet_meter_ended.disconnect(_on_ended)
		_connected_bus.input_binding_changed.disconnect(_on_binding_changed)
		_connected_bus = null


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


## The status text of a team's row ("42%", the button to press, or "YEET!").
func get_status(team: int) -> String:
	return (_rows[team]["status"] as Label).text


## The style ticker took `meter_points` (on the meter's own scale) of a team's meter:
## the bar leaves them out until release(). A ready or active meter always shows true.
func hold_back(team: int, meter_points: float) -> void:
	if team < 0 or team >= TEAM_COUNT:
		return
	_pending[team] += meter_points / _meter_max()
	refresh()


## A ticker row landed: the bar takes its points and flashes for `pulse_s` seconds.
func release(team: int, meter_points: float, pulse_s := 0.0) -> void:
	if team < 0 or team >= TEAM_COUNT:
		return
	_pending[team] = maxf(_pending[team] - meter_points / _meter_max(), 0.0)
	refresh()
	if pulse_s > 0.0 and not _rows.is_empty():
		var bar := get_bar(team)
		bar.modulate = Color(1.8, 1.8, 1.8)
		create_tween().tween_property(bar, "modulate", Color.WHITE, pulse_s)


## The meter share still held back for a team.
func pending_fraction(team: int) -> float:
	return _pending[team]


func _meter_max() -> float:
	return maxf(yeet_tuning.max_value, 0.001) if yeet_tuning != null else 100.0


## What the bar shows: the real fill less the held-back share, except a ready or
## active meter, which always shows true so the button prompt is never late.
func _shown_fraction(team: int) -> float:
	var real := _fractions[team]
	if _active[team] or real >= 1.0:
		return real
	return maxf(real - _pending[team], 0.0)


## The meter bar of a team's row, for tests and restyling.
func get_bar(team: int) -> ProgressBar:
	return _rows[team]["bar"]


func get_panel() -> PanelContainer:
	return _panel


func _tier2_multiplier() -> float:
	if yeet_tuning != null and yeet_tuning.tier2_enabled and yeet_tuning.tier2_max_multiplier > 1.0:
		return yeet_tuning.tier2_max_multiplier
	return 1.0


func _on_meter_changed(team: int, value: float, is_active: bool) -> void:
	if team < 0 or team >= TEAM_COUNT:
		return
	var max_mult := _tier2_multiplier()
	var prev_fill := _fractions[team]
	var was_active := _active[team]
	_fractions[team] = clampf(value, 0.0, max_mult)
	_active[team] = is_active
	if not is_active:
		_super_active[team] = false
	elif not was_active and max_mult > 1.0 and prev_fill >= max_mult - 0.0001:
		_super_active[team] = true
	refresh()


func _on_ended(team: int) -> void:
	if team < 0 or team >= TEAM_COUNT:
		return
	_active[team] = false
	_super_active[team] = false
	refresh()


func _on_binding_changed(_action: StringName) -> void:
	refresh()


## Writes the meters into the rows.
func refresh() -> void:
	if _rows.is_empty():
		return
	var max_mult := _tier2_multiplier()
	for team in TEAM_COUNT:
		var row: Dictionary = _rows[team]
		var fill := _shown_fraction(team)
		(row["name"] as Label).text = tr(&"HUD_YEET_FMT").format({"team": tr(&"HUD_HOME" if team == 0 else &"HUD_AWAY")})
		var bar := row["bar"] as ProgressBar
		bar.value = minf(fill, 1.0) * 100.0
		var status := "%d%%" % roundi(fill * 100.0)
		var color := tuning.yeet_charge_color
		if _active[team]:
			# The meter was spent on the cash-in: show the bar lit while it lasts.
			bar.value = 100.0
			if _super_active[team]:
				status = tr(&"HUD_YEET_SUPER_ACTIVE")
				color = tuning.yeet_super_active_color
			else:
				status = tr(&"HUD_YEET_ACTIVE")
				color = tuning.yeet_active_color
		elif max_mult > 1.0 and fill >= max_mult - 0.0001:
			bar.value = 100.0
			status = tr(&"HUD_YEET_SUPER_READY_FMT").format({"button": _button_label()})
			color = tuning.yeet_super_ready_color
		elif max_mult > 1.0 and fill > 1.0:
			bar.value = ((fill - 1.0) / (max_mult - 1.0)) * 100.0
			status = tr(&"HUD_YEET_OVERCHARGE_FMT").format({
				"pct": roundi(fill * 100.0),
				"button": _button_label(),
			})
			color = tuning.yeet_overcharge_color
		elif fill >= 1.0:
			status = tr(&"HUD_YEET_READY_FMT").format({"button": _button_label()})
			color = tuning.yeet_ready_color
		var status_label := row["status"] as Label
		status_label.text = status
		# Ready or active: the words take the bar's colour so the prompt reads at a glance.
		var loud := _active[team] or fill >= 1.0
		status_label.add_theme_color_override(&"font_color", color if loud else tuning.text_color)
		(bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color = color


func _button_label() -> String:
	var service := get_node_or_null(^"/root/InputService")
	if service != null and service.has_method(&"get_prompt_label"):
		var label: String = service.get_prompt_label(&"yeet")
		if label != "":
			return label
	return "Y"


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override(&"panel", MoltenSteel.panel_style(false))
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.name = &"Rows"
	_panel.add_child(_box)
	for team in TEAM_COUNT:
		var row := HBoxContainer.new()
		row.name = "Team%d" % team
		_box.add_child(row)
		var name_label := _label(&"Name")
		var bar := ProgressBar.new()
		bar.name = &"Bar"
		bar.show_percentage = false
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# The background is the theme's dark well; the fill is a slanted molten bar.
		var fill_style := StyleBoxFlat.new()
		fill_style.border_color = Color(1, 1, 1, 0.45)
		fill_style.border_width_top = 1
		bar.add_theme_stylebox_override(&"fill", fill_style)
		var status := _label(&"Status")
		row.add_child(name_label)
		row.add_child(bar)
		row.add_child(status)
		_rows.append({"name": name_label, "bar": bar, "status": status})


func _label(label_name: StringName) -> Label:
	var l := Label.new()
	l.name = String(label_name)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # translated in refresh()
	l.theme_type_variation = MoltenSteel.PROMPT
	l.add_theme_color_override(&"font_color", tuning.text_color)
	l.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


## Sizes everything for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	var k := screen_height / HudTuning.REFERENCE_HEIGHT_PX
	var margin := screen_height * tuning.margin_frac
	var box_style := _panel.get_theme_stylebox(&"panel") as SteelPlateStyle
	box_style.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
	box_style.content_margin_left = tuning.panel_padding_px.x * k * 0.5
	box_style.content_margin_right = tuning.panel_padding_px.x * k * 0.5
	box_style.content_margin_top = tuning.panel_padding_px.y * k * 0.5
	box_style.content_margin_bottom = tuning.panel_padding_px.y * k * 0.5
	_box.add_theme_constant_override(&"separation", roundi(4.0 * k))
	for row: Dictionary in _rows:
		for key: String in ["name", "status"]:
			var l := row[key] as Label
			l.add_theme_font_size_override(&"font_size", maxi(1, roundi(tuning.yeet_font_size * k)))
			l.add_theme_constant_override(&"outline_size", roundi(tuning.text_outline_px * k * 0.5))
		(row["name"] as Label).custom_minimum_size.x = 120.0 * k
		(row["status"] as Label).custom_minimum_size.x = 110.0 * k
		var bar := row["bar"] as ProgressBar
		bar.custom_minimum_size = Vector2(tuning.yeet_bar_size_px) * k
		(bar.get_theme_stylebox(&"fill") as StyleBoxFlat).skew = Vector2(-tuning.bar_slant * 0.25, 0.0)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	_panel.offset_left = margin
	_panel.offset_bottom = -screen_height * tuning.yeet_bottom_margin_frac
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
