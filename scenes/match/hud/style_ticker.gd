# The style ticker (issue #515): as the human's team earns Yeet Meter points, a row
# with the trick's name and its points pops in top left, grows while the same trick
# keeps paying (a style run), then fades and flies into the team's Yeet bar, which
# fills when the row lands. A running style total sits above the rows.
# - It listens to Events.yeet_meter_awarded (from MatchYeetMeter).
# - The real meter fills at once, so the AI, cash-ins and sims are unchanged; the
#   Yeet gauge holds the points back on screen until a row lands (hold_back/release).
# - Trick names come from the hud translation table (HUD_STYLE_<KIND>).
# - During live play (#790, LiveHudTuning.compact_phases) the ticker stays quiet: the
#   big style callouts near the play show the trick and its points, and the points go
#   straight into the thin Yeet bar. The total keeps counting and shows between plays.
class_name StyleTicker
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")
enum RowPhase { POP, HOLD, FLY }

@export var tuning: StyleTickerTuning = preload("res://data/ui/style_ticker_tuning.tres")
@export var hud_tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")
@export var yeet_tuning: YeetMeterTuning = preload("res://data/rules/yeet_meter_tuning.tres")
@export var live_tuning: LiveHudTuning = preload("res://data/ui/live_hud_tuning.tres")

## The bus to listen on. Null means the Events autoload; tests pass their own.
## Set it before the ticker enters the tree.
var events: EventsBus = null
## The team whose awards show (the human's team).
var team := 0
## The Yeet gauge the rows fly into and that holds the points back until they land.
var gauge: YeetMeterGauge = null

var _rows: Array[Dictionary] = []
var _total := 0.0
var _total_label: Label
var _total_pulse := 0.0
var _scale_k := 1.0
var _connected_bus: EventsBus = null
var _compact := false


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.yeet_meter_awarded.connect(on_awarded)
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.yeet_meter_awarded.disconnect(on_awarded)
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	# Rows that never landed give their points back to the gauge.
	for row in _rows:
		_release(row)


func _ready() -> void:
	for problem in tuning.validate():
		push_error("style_ticker_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_total_label = _make_label(tuning.total_color)
	_total_label.name = "Total"
	_total_label.visible = false
	add_child(_total_label)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _total_label != null:
		_refresh_texts()


func _process(delta: float) -> void:
	step(delta)


## Number of rows on screen, flying ones included.
func row_count() -> int:
	return _rows.size()


## The label of a row, for tests.
func row_label(index: int) -> Label:
	return _rows[index]["label"]


## The phase of a row (RowPhase), for tests.
func row_phase(index: int) -> int:
	return _rows[index]["phase"]


## The points shown on a row.
func row_points(index: int) -> float:
	return _rows[index]["points"]


## The running style total of this team's awards.
func total_points() -> float:
	return _total


func total_text() -> String:
	return _total_label.text


## An award from the meter. Only this team's show.
func on_awarded(award_team: int, kind: StringName, amount: float, style: bool) -> void:
	if award_team != team or amount <= 0.0:
		return
	var points := amount * tuning.display_points_per_point
	_total += points
	_total_pulse = tuning.pop_in_s
	if _compact:
		# Live play: the callouts show it; the bar takes the points at once.
		_refresh_texts()
		return
	var row := _find_open_row(kind)
	if row.is_empty():
		row = _add_row(kind, style)
	row["points"] += points
	row["meter"] += amount
	row["held_s"] = 0.0
	row["style"] = row["style"] or style
	if gauge != null:
		gauge.hold_back(team, amount)
	_refresh_texts()


## Moves the rows along by delta seconds. Public so tests can drive it.
func step(delta: float) -> void:
	if delta <= 0.0 or tuning == null:
		return
	if _total_pulse > 0.0:
		_total_pulse = maxf(_total_pulse - delta, 0.0)
	_place_total()
	var finished: Array[Dictionary] = []
	for i in _rows.size():
		var row := _rows[i]
		var label: Label = row["label"]
		var slot := _slot_position(i)
		match row["phase"]:
			RowPhase.POP:
				row["t"] += delta
				var p := clampf(row["t"] / tuning.pop_in_s, 0.0, 1.0)
				label.modulate.a = p
				label.scale = Vector2.ONE * lerpf(0.85, 1.0, p)
				if p >= 1.0:
					row["phase"] = RowPhase.HOLD
			RowPhase.HOLD:
				row["held_s"] += delta
				if row["held_s"] >= tuning.hold_s:
					_start_fly(row)
			RowPhase.FLY:
				row["t"] += delta
				var p := clampf(row["t"] / tuning.fly_s, 0.0, 1.0)
				var eased := p * p
				label.modulate.a = 1.0 - p
				label.scale = Vector2.ONE * lerpf(1.0, 0.6, p)
				label.position = (row["from"] as Vector2).lerp(_fly_target(row), eased)
				if p >= 1.0:
					finished.append(row)
				continue
		if row["phase"] != RowPhase.FLY:
			label.position = label.position.lerp(slot, 1.0 - exp(-14.0 * delta))
	for row in finished:
		_land(row)


## Sizes the text and margins for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	_scale_k = screen_height / HudTuning.REFERENCE_HEIGHT_PX
	if _total_label != null:
		_style_label(_total_label, tuning.total_font_size_px)
	for row in _rows:
		_style_label(row["label"], tuning.font_size_px)
	_place_total()


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


func _find_open_row(kind: StringName) -> Dictionary:
	for row in _rows:
		if row["kind"] == kind and row["phase"] != RowPhase.FLY:
			return row
	return {}


func _add_row(kind: StringName, style: bool) -> Dictionary:
	# A full ticker sends its oldest row off at once.
	var open := 0
	for r in _rows:
		if r["phase"] != RowPhase.FLY:
			open += 1
	if open >= tuning.max_rows:
		for r in _rows:
			if r["phase"] != RowPhase.FLY:
				_start_fly(r)
				break
	var label := _make_label(tuning.style_color if style else tuning.text_color)
	label.modulate.a = 0.0
	add_child(label)
	_style_label(label, tuning.font_size_px)
	var row := {"kind": kind, "label": label, "points": 0.0, "meter": 0.0, "style": style,
			"phase": RowPhase.POP, "t": 0.0, "held_s": 0.0, "from": Vector2.ZERO}
	label.position = _slot_position(_rows.size()) + Vector2(0.0, 12.0 * _scale_k)
	_rows.append(row)
	return row


func _start_fly(row: Dictionary) -> void:
	row["phase"] = RowPhase.FLY
	row["t"] = 0.0
	row["from"] = (row["label"] as Label).position


## A row arrived at the Yeet bar: the bar takes the points and flashes.
func _land(row: Dictionary) -> void:
	_release(row, true)
	(row["label"] as Label).queue_free()
	_rows.erase(row)


func _release(row: Dictionary, pulse := false) -> void:
	if gauge != null and is_instance_valid(gauge) and row["meter"] > 0.0:
		gauge.release(team, row["meter"], tuning.gauge_pulse_s if pulse else 0.0)
	row["meter"] = 0.0


func _fly_target(row: Dictionary) -> Vector2:
	var label: Label = row["label"]
	if gauge != null and is_instance_valid(gauge) and gauge.is_inside_tree():
		# The thin live bar during play (#790), otherwise the team's bar in the panel.
		var rect := gauge.fly_target_rect(team)
		if rect.size.x > 0.0:
			return rect.get_center() - get_global_rect().position - label.size * 0.5
	return (row["from"] as Vector2) + Vector2(0.0, 60.0 * _scale_k)


func _slot_position(index: int) -> Vector2:
	var margin := get_viewport_rect().size.y * hud_tuning.margin_frac
	var top := margin + tuning.top_offset_px * _scale_k
	if _total_label != null:
		top += _total_label.size.y + tuning.row_gap_px * _scale_k
	var row_h := tuning.font_size_px * 1.4 * _scale_k + tuning.row_gap_px * _scale_k
	return Vector2(margin, top + row_h * index)


func _place_total() -> void:
	if _total_label == null:
		return
	var margin := get_viewport_rect().size.y * hud_tuning.margin_frac
	_total_label.position = Vector2(margin, margin + tuning.top_offset_px * _scale_k)
	_total_label.pivot_offset = Vector2.ZERO
	var pulse := 1.0 + 0.15 * (_total_pulse / maxf(tuning.pop_in_s, 0.001))
	_total_label.scale = Vector2.ONE * pulse


## True while live play keeps the ticker quiet (#790).
func is_quiet() -> bool:
	return _compact


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_compact = live_tuning.is_compact(phase)
	if _compact:
		# Rows still on screen go to the bar now.
		for row in _rows:
			if row["phase"] != RowPhase.FLY:
				_start_fly(row)
	if _total_label != null:
		_refresh_texts()


func _refresh_texts() -> void:
	_total_label.visible = _total > 0.0 and not _compact
	_total_label.text = tr(&"HUD_STYLE_TOTAL_FMT").format({"points": format_points(_total)})
	for row in _rows:
		var label: Label = row["label"]
		label.text = tr(&"HUD_STYLE_ROW_FMT").format({
			"name": _trick_name(row["kind"]), "points": format_points(row["points"])})
		label.pivot_offset = label.get_minimum_size() * 0.5


## "3000" is shown as "3,000"; points are whole numbers.
static func format_points(points: float) -> String:
	var digits := str(int(roundf(points)))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return out


func _trick_name(kind: StringName) -> String:
	var key := StringName("HUD_STYLE_%s" % String(kind).to_upper())
	var text := tr(key)
	return text if text != String(key) else tr(&"HUD_STYLE_DEFAULT")


func _make_label(color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # translated in _refresh_texts()
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	return l


func _style_label(l: Label, font_px: int) -> void:
	l.add_theme_font_size_override(&"font_size", maxi(1, roundi(font_px * _scale_k)))
	l.add_theme_constant_override(&"outline_size", roundi(tuning.outline_px * _scale_k))
	l.pivot_offset = l.size * 0.5
