# The Yeet Meters on the match HUD (issue #164, GDD 11): one bar per team,
# stacked in the bottom left corner so they clear the scoreboard (top) and the
# play picker (bottom right). Each row says what the meter is doing in words as
# well as color: charging shows the percentage, a full meter shows the button
# to press, a cash-in shows "YEET!". Listens to Events.yeet_meter_changed;
# every word goes through the hud translation table. Molten Steel look (#796): a
# plain steel plate, a thin slanted molten bar in the theme's dark well, Oswald
# prompt text; the status turns amber when the meter is ready.
# Live play (#790): during LiveHudTuning.compact_phases the panel hides and one thin
# molten bar (the human's team) sits under the small score bug, with the button tag at
# its end once it is full. Every bar pulses brighter as it gains points and flashes
# while it is full and waiting to be cashed in.
class_name YeetMeterGauge
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")
const TEAM_COUNT := 2

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")
@export var yeet_tuning: YeetMeterTuning = preload("res://data/rules/yeet_meter_tuning.tres")
@export var live_tuning: LiveHudTuning = preload("res://data/ui/live_hud_tuning.tres")

## The bus to listen on. Null means the Events autoload; tests pass their own.
## Set it before the gauge enters the tree.
var events: EventsBus = null
## The scoreboard whose live score bug the thin bar sits under (#790). Optional.
var scoreboard: Scoreboard = null
## The team the thin live bar shows (the human's team).
var live_team := 0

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
var _compact := false
var _started := false
## Seconds of fill pulse left, per team, and the fill last shown (to spot a gain).
var _pulse_left: Array[float] = [0.0, 0.0]
var _last_shown: Array[float] = [0.0, 0.0]
var _flash_t := 0.0
var _scale_k := 1.0
var _thin: Control
var _thin_tag: Label


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.yeet_meter_changed.connect(_on_meter_changed)
	_connected_bus.yeet_meter_ended.connect(_on_ended)
	_connected_bus.input_binding_changed.connect(_on_binding_changed)
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.yeet_meter_changed.disconnect(_on_meter_changed)
		_connected_bus.yeet_meter_ended.disconnect(_on_ended)
		_connected_bus.input_binding_changed.disconnect(_on_binding_changed)
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for problem in live_tuning.validate():
		push_error("live_hud_tuning: %s" % problem)
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	refresh()


func _process(delta: float) -> void:
	step(delta)


## Runs the pulses and the ready flash, and keeps the thin bar under the score bug.
## Public so tests can drive it.
func step(delta: float) -> void:
	if _rows.is_empty():
		return
	_flash_t += maxf(delta, 0.0)
	for t in TEAM_COUNT:
		_pulse_left[t] = maxf(_pulse_left[t] - maxf(delta, 0.0), 0.0)
		get_bar(t).modulate = Color.WHITE * bar_glow(t)
	if _thin != null:
		_thin.modulate = Color.WHITE * bar_glow(live_team)
		_thin.modulate.a = 1.0
		_place_thin()
		_thin.queue_redraw()


## How bright a team's bar is drawn now: 1 normally, up to fill_pulse_gain right after
## it gains points, and blinking up to ready_flash_gain while it is full and unspent.
func bar_glow(t: int) -> float:
	if t < 0 or t >= TEAM_COUNT:
		return 1.0
	var glow := 1.0
	if _pulse_left[t] > 0.0:
		glow = lerpf(1.0, live_tuning.fill_pulse_gain, _pulse_left[t] / live_tuning.fill_pulse_s)
	if is_ready(t):
		var wave := 0.5 + 0.5 * sin(_flash_t * TAU * live_tuning.ready_flash_hz)
		glow = maxf(glow, lerpf(1.0, live_tuning.ready_flash_gain, wave))
	return glow


## True when a team's meter is full and not yet cashed in (the bar flashes).
func is_ready(t: int) -> bool:
	return t >= 0 and t < TEAM_COUNT and not _active[t] and _fractions[t] >= 1.0


## True while a team's bar is pulsing from a gain.
func is_pulsing(t: int) -> bool:
	return t >= 0 and t < TEAM_COUNT and _pulse_left[t] > 0.0


## True while the panel is swapped for the thin live bar (#790).
func is_compact() -> bool:
	return _compact


## The thin live bar under the score bug, for tests and the style ticker.
func get_thin_bar() -> Control:
	return _thin


## Where a style ticker row should fly to for a team: the thin live bar during play,
## otherwise that team's bar in the panel.
func fly_target_rect(t: int) -> Rect2:
	if _compact and t == live_team and _thin != null and _thin.visible:
		return _thin.get_global_rect()
	return get_bar(t).get_global_rect()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_started = phase != MatchStateMachine.Phase.NONE
	_compact = live_tuning.is_compact(phase)
	if _panel != null:
		_panel.visible = not _compact
	if _thin != null:
		_thin.visible = _compact and _started
		_place_thin()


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
	if pulse_s > 0.0:
		_pulse_left[team] = maxf(_pulse_left[team], pulse_s)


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
		row["color"] = color
		# A gain on the shown bar pulses it (#790).
		if fill > _last_shown[team] + 0.0001:
			_pulse_left[team] = maxf(_pulse_left[team], live_tuning.fill_pulse_s)
		_last_shown[team] = fill
	_refresh_thin()


## The button tag at the end of the thin bar: the button once full, YEET! while active.
func _refresh_thin() -> void:
	if _thin_tag == null:
		return
	var text := ""
	if _active[live_team]:
		text = tr(&"HUD_YEET_ACTIVE")
	elif _fractions[live_team] >= 1.0:
		text = _button_label()
	_thin_tag.text = text
	_thin_tag.visible = text != ""
	_thin.queue_redraw()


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
		_rows.append({"name": name_label, "bar": bar, "status": status, "color": tuning.yeet_charge_color})
	# The thin live bar (#790): drawn by hand, a slanted molten fill in a dark well.
	_thin = Control.new()
	_thin.name = &"ThinBar"
	_thin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thin.visible = false
	_thin.draw.connect(_draw_thin)
	add_child(_thin)
	_thin_tag = Label.new()
	_thin_tag.name = &"Tag"
	_thin_tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # set in _refresh_thin()
	_thin_tag.theme_type_variation = MoltenSteel.PROMPT
	_thin_tag.add_theme_color_override(&"font_color", tuning.yeet_ready_color)
	_thin_tag.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	_thin_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_thin_tag.visible = false
	_thin.add_child(_thin_tag)


func _draw_thin() -> void:
	if _rows.is_empty():
		return
	var sz := _thin.size
	var grow := 1.0
	if _pulse_left[live_team] > 0.0:
		grow = lerpf(1.0, live_tuning.fill_pulse_grow, _pulse_left[live_team] / live_tuning.fill_pulse_s)
	var h := sz.y * grow
	var top := (sz.y - h) * 0.5
	var slant := h * tuning.bar_slant
	var well := PackedVector2Array([Vector2(slant, top), Vector2(sz.x, top),
			Vector2(sz.x - slant, top + h), Vector2(0.0, top + h)])
	_thin.draw_colored_polygon(well, Color(0.051, 0.055, 0.063, 0.85))
	var fill := clampf(get_bar(live_team).value / 100.0, 0.0, 1.0)
	if fill <= 0.0:
		return
	var w := maxf(sz.x * fill, slant * 2.0)
	var color: Color = _rows[live_team]["color"]
	var bar := PackedVector2Array([Vector2(slant, top), Vector2(w, top),
			Vector2(w - slant, top + h), Vector2(0.0, top + h)])
	_thin.draw_colored_polygon(bar, color)
	# A hot top edge, like the panel bar's light border.
	_thin.draw_line(Vector2(slant, top + 0.5), Vector2(w, top + 0.5), Color(1, 1, 1, 0.55), 1.0)


func _place_thin() -> void:
	if _thin == null or not _thin.visible:
		return
	var k := _scale_k
	var bug := scoreboard.get_bug_rect() if scoreboard != null and is_instance_valid(scoreboard) else Rect2()
	var margin := get_viewport_rect().size.y * tuning.margin_frac
	var width := live_tuning.thin_bar_size_px.x * k
	if width <= 0.0:
		width = bug.size.x if bug.size.x > 0.0 else 220.0 * k
	var origin := Vector2(margin, margin)
	if bug.size.x > 0.0:
		origin = Vector2(bug.position.x, bug.end.y + live_tuning.thin_bar_gap_px * k)
	_thin.position = origin
	_thin.size = Vector2(width, live_tuning.thin_bar_size_px.y * k)
	if _thin_tag.visible:
		_thin_tag.reset_size()
		_thin_tag.position = Vector2(width + 6.0 * k, (_thin.size.y - _thin_tag.size.y) * 0.5)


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
	_scale_k = k
	var margin := screen_height * tuning.margin_frac
	if _thin_tag != null:
		_thin_tag.add_theme_font_size_override(&"font_size", maxi(9, roundi(live_tuning.thin_tag_font_px * k)))
		_thin_tag.add_theme_constant_override(&"outline_size", roundi(tuning.text_outline_px * k * 0.5))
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
