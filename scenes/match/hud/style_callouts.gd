# Style callouts (issue #790, Haymaker): short, loud words stamped on screen near the
# play. A style move that lands (JUKE!, SPIN!, WALL JUKE!) gets a chrome callout with a
# molten glow; a big moment (SACK!, PICKED!, BIG HIT!, FUMBLE!, WALL CATCH!) gets a
# bigger one in its own colour that shakes when it lands. Each one punches in from big
# with a white-hot slash behind it, holds, then drifts up and fades. Look: art bible
# section 6 ("callouts stamp in with a white-hot slash").
# - Events come from WorldPopupFeed (Tackle, Ball, SackDetector, wall hotspots), which
#   routes them here instead of its small 3D popups when the HUD is up (#790).
# - Events.yeet_meter_awarded adds a "+750 STYLE" chip to the callout of the same team
#   made within merge_window_s. A style award with no callout (a lateral, a taunt, a
#   bank pass) gets its own callout named from the hud table (HUD_STYLE_<KIND>).
# - Style callouts of one team within chain_window_s of each other build a chain: the
#   newest says "CHAIN x3" and the meter's chained-move multiplier
#   (YeetMeter.combo_multiplier). The chain ends with the play.
# - Each callout plays a sound cue named in the tuning (from Tim's sound list). A cue
#   that is not in the sfx catalog yet stays silent; callout_shown always fires.
# Every word goes through the translation tables. Numbers: data/ui/style_callout_tuning.tres.
class_name StyleCallouts
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")
enum Tier { STYLE, BIG }

## A callout appeared: its words, its tier (Tier) and the sound cue it asked for.
signal callout_shown(text: String, tier: int, cue: StringName)

@export var tuning: StyleCalloutTuning = preload("res://data/ui/style_callout_tuning.tres")
@export var ticker_tuning: StyleTickerTuning = preload("res://data/ui/style_ticker_tuning.tres")
@export var yeet_tuning: YeetMeterTuning = preload("res://data/rules/yeet_meter_tuning.tres")

## The bus to listen on. Null means the Events autoload; tests pass their own.
## Set it before the callouts enter the tree.
var events: EventsBus = null
## The match camera, to put a callout over the player. Null centres callouts.
var camera: Camera3D = null
## False in tests: never look up the AudioService autoload.
var play_sounds := true

var _active: Array[Dictionary] = []
## Awards waiting for a callout: {team, kind, points, style, age}.
var _pending: Array[Dictionary] = []
## Per team: seconds since its last style callout, and its chain length.
var _since_style: Array[float] = [INF, INF]
var _chain: Array[int] = [0, 0]
var _scale_k := 1.0
var _combo: YeetMeter
var _connected_bus: EventsBus = null


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.yeet_meter_awarded.connect(on_awarded)
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.yeet_meter_awarded.disconnect(on_awarded)
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


func _ready() -> void:
	for problem in tuning.validate():
		push_error("style_callout_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo = YeetMeter.new(yeet_tuning, 1)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func _process(delta: float) -> void:
	step(delta)


## Callouts on screen now.
func active_count() -> int:
	return _active.size()


## The words of a callout (0 is the oldest still showing).
func callout_text(index: int) -> String:
	return (_active[index]["name"] as Label).text


func callout_tier(index: int) -> int:
	return _active[index]["tier"]


## The points chip text of a callout, or "" when it has none yet.
func callout_points_text(index: int) -> String:
	var chip: PanelContainer = _active[index]["chip"]
	return (chip.get_child(0) as Label).text if chip.visible else ""


## The chain line of a callout, or "" when it is not part of a chain.
func callout_chain_text(index: int) -> String:
	var chain: Label = _active[index]["chain"]
	return chain.text if chain.visible else ""


## The name label of a callout, for size checks.
func callout_label(index: int) -> Label:
	return _active[index]["name"]


## The whole callout (name, chip and chain), for placement checks.
func callout_box(index: int) -> Control:
	return _active[index]["box"]


## The chain length of a team right now (0 when none).
func chain_count(team: int) -> int:
	return _chain[team] if team >= 0 and team < _chain.size() else 0


## The meter multiplier a chain of this length shows (the meter's chained-move rule).
func chain_multiplier(count: int) -> float:
	return _combo.combo_multiplier(count) if _combo != null else 1.0


## A style move or big moment: words, where it happened, its tier and colour, and the
## team that earned it (-1 if unknown). Returns the callout's root control.
func show_callout(text: String, world_pos: Variant, tier: int, color: Color, team := -1) -> Control:
	if text.is_empty() or tuning == null:
		return null
	while _active.size() >= tuning.max_active:
		_remove_at(0)
	var entry := _build_callout(text, tier, color)
	entry["team"] = team
	_active.append(entry)
	var box: Control = entry["box"]
	add_child(box)
	_layout_entry(entry)
	box.position = _place(world_pos, box.size)
	entry["base"] = box.position
	_push_older_up(entry)
	var cue := tuning.big_cue if tier == Tier.BIG else tuning.style_cue
	if tier == Tier.STYLE and team >= 0 and team < _chain.size():
		_chain[team] = _chain[team] + 1 if _since_style[team] <= tuning.chain_window_s else 1
		_since_style[team] = 0.0
		if _chain[team] >= 2:
			_set_chain(entry, _chain[team])
			if tuning.chain_cue != &"":
				cue = tuning.chain_cue
	# Awards already waiting for this team land on this callout.
	if team >= 0:
		for i in range(_pending.size() - 1, -1, -1):
			if _pending[i]["team"] == team:
				_add_points(entry, _pending[i]["points"])
				_pending.remove_at(i)
	_play(cue)
	callout_shown.emit(text, tier, cue)
	_animate(entry)
	return box


## An award from the meter: points go on the team's newest young callout, or wait
## merge_window_s for one; a style award that finds none gets its own callout.
func on_awarded(team: int, kind: StringName, amount: float, style: bool) -> void:
	if amount <= 0.0 or team < 0 or tuning == null:
		return
	var points := amount * ticker_tuning.display_points_per_point
	var entry := _young_callout(team)
	if not entry.is_empty():
		_add_points(entry, points)
		return
	for p in _pending:
		if p["team"] == team and p["kind"] == kind:
			p["points"] += points
			return
	_pending.append({"team": team, "kind": kind, "points": points, "style": style, "age": 0.0})


## Moves everything along by delta seconds. Public so tests can drive it.
func step(delta: float) -> void:
	if tuning == null:
		return
	var dt := maxf(delta, 0.0)
	for t in _since_style.size():
		_since_style[t] += dt
		if _since_style[t] > tuning.chain_window_s:
			_chain[t] = 0
	_tick_pending(dt)
	for i in range(_active.size() - 1, -1, -1):
		var entry := _active[i]
		entry["age"] += dt
		if not _animate(entry):
			_remove_at(i)


## Clears every callout and waiting award (a new play call).
func clear() -> void:
	for i in range(_active.size() - 1, -1, -1):
		_remove_at(i)
	_pending.clear()
	for t in _chain.size():
		_chain[t] = 0
		_since_style[t] = INF


## Sizes the text for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	_scale_k = screen_height / HudTuning.REFERENCE_HEIGHT_PX
	for entry in _active:
		_layout_entry(entry)


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if phase == MatchStateMachine.Phase.PLAY_CALL or phase == MatchStateMachine.Phase.PRE_SNAP:
		clear()


func _tick_pending(dt: float) -> void:
	var remaining: Array[Dictionary] = []
	var due: Array[Dictionary] = []
	for p: Dictionary in _pending:
		p["age"] += dt
		if p["age"] < tuning.merge_window_s:
			remaining.append(p)
		else:
			due.append(p)
	_pending = remaining
	for p: Dictionary in due:
		var entry := _young_callout(p["team"], tuning.merge_window_s * 2.0)
		if not entry.is_empty():
			_add_points(entry, p["points"])
		elif p["style"] and not tuning.quiet_kinds.has(p["kind"]):
			var own := show_callout(_award_name(p["kind"]), null, Tier.STYLE, tuning.style_color, p["team"])
			if own != null:
				_add_points(_active[_active.size() - 1], p["points"])


## The team's newest callout no older than max_age (default: the merge window).
func _young_callout(team: int, max_age := -1.0) -> Dictionary:
	var limit := tuning.merge_window_s if max_age < 0.0 else max_age
	for i in range(_active.size() - 1, -1, -1):
		var entry := _active[i]
		if entry["team"] == team and entry["age"] <= limit:
			return entry
	return {}


func _award_name(kind: StringName) -> String:
	var key := StringName("HUD_STYLE_%s" % String(kind).to_upper())
	var text := tr(key)
	return (text if text != String(key) else tr(&"HUD_STYLE_DEFAULT")).to_upper()


func _add_points(entry: Dictionary, points: float) -> void:
	entry["points"] += points
	var chip: PanelContainer = entry["chip"]
	(chip.get_child(0) as Label).text = tr(&"HUD_CALLOUT_POINTS_FMT").format(
			{"points": StyleTicker.format_points(entry["points"])})
	chip.visible = true
	_layout_entry(entry)


func _set_chain(entry: Dictionary, count: int) -> void:
	var chain: Label = entry["chain"]
	var mult := chain_multiplier(count)
	chain.text = tr(&"HUD_CALLOUT_CHAIN_FMT").format({"count": count, "mult": _mult_text(mult)})
	chain.visible = true
	_layout_entry(entry)


## "1.5", "2", "1.25": a multiplier without trailing zeros.
static func _mult_text(mult: float) -> String:
	var text := "%.2f" % mult
	while text.ends_with("0"):
		text = text.left(-1)
	return text.trim_suffix(".")


func _build_callout(text: String, tier: int, color: Color) -> Dictionary:
	var box := VBoxContainer.new()
	box.name = &"Callout"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override(&"separation", 0)
	# The slash is drawn first, so it sits behind the words; containers skip Node2Ds.
	var slash := Polygon2D.new()
	slash.name = &"Slash"
	slash.color = tuning.slash_color
	box.add_child(slash)
	var name_label := Label.new()
	name_label.name = &"Name"
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # already translated
	name_label.theme_type_variation = MoltenSteel.HEADLINE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text = text
	name_label.add_theme_color_override(&"font_color", color)
	name_label.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	name_label.add_theme_color_override(&"font_shadow_color", tuning.glow_color)
	name_label.add_theme_constant_override(&"shadow_offset_x", 0)
	name_label.add_theme_constant_override(&"shadow_offset_y", 0)
	box.add_child(name_label)
	var chip := PanelContainer.new()
	chip.name = &"Chip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = tuning.chip_color
	chip.add_theme_stylebox_override(&"panel", chip_style)
	var chip_label := Label.new()
	chip_label.name = &"Points"
	chip_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # set in _add_points()
	chip_label.theme_type_variation = MoltenSteel.SCORE
	chip_label.add_theme_color_override(&"font_color", tuning.chip_text_color)
	chip_label.add_theme_constant_override(&"outline_size", 0)
	chip.add_child(chip_label)
	chip.visible = false
	box.add_child(chip)
	var chain := Label.new()
	chain.name = &"Chain"
	chain.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # set in _set_chain()
	chain.theme_type_variation = MoltenSteel.HEADLINE
	chain.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chain.add_theme_color_override(&"font_color", tuning.chain_color)
	chain.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	chain.visible = false
	box.add_child(chain)
	return {"box": box, "name": name_label, "chip": chip, "chain": chain, "slash": slash,
			"tier": tier, "age": 0.0, "points": 0.0, "team": -1, "base": Vector2.ZERO,
			"lift": 0.0}


func _layout_entry(entry: Dictionary) -> void:
	var k := _scale_k
	var tier: int = entry["tier"]
	var name_label: Label = entry["name"]
	var font_px := tuning.big_font_px if tier == Tier.BIG else tuning.style_font_px
	name_label.add_theme_font_size_override(&"font_size", maxi(9, roundi(font_px * k)))
	name_label.add_theme_constant_override(&"outline_size", roundi(tuning.outline_px * k))
	name_label.add_theme_constant_override(&"shadow_outline_size", roundi(tuning.glow_px * k))
	var chip: PanelContainer = entry["chip"]
	var chip_label := chip.get_child(0) as Label
	chip_label.add_theme_font_size_override(&"font_size", maxi(9, roundi(tuning.points_font_px * k)))
	var chip_style := chip.get_theme_stylebox(&"panel") as StyleBoxFlat
	chip_style.content_margin_left = 12.0 * k
	chip_style.content_margin_right = 12.0 * k
	chip_style.content_margin_top = 1.0 * k
	chip_style.content_margin_bottom = 1.0 * k
	chip_style.skew = Vector2(0.25, 0.0)
	var chain: Label = entry["chain"]
	chain.add_theme_font_size_override(&"font_size", maxi(9, roundi(tuning.chain_font_px * k)))
	chain.add_theme_constant_override(&"outline_size", roundi(tuning.outline_px * k * 0.6))
	var box: VBoxContainer = entry["box"]
	box.reset_size()
	box.size = box.get_combined_minimum_size()
	box.pivot_offset = box.size * 0.5
	# The slash: a long thin parallelogram through the middle of the words.
	var text_size := name_label.get_combined_minimum_size()
	var center := Vector2(box.size.x * 0.5, text_size.y * 0.5)
	var half_len := text_size.x * tuning.slash_length * 0.5
	var half_h := text_size.y * tuning.slash_thickness * 0.5
	var lean := half_h * 1.6
	var slash: Polygon2D = entry["slash"]
	slash.polygon = PackedVector2Array([
		center + Vector2(-half_len + lean, -half_h), center + Vector2(half_len + lean, -half_h),
		center + Vector2(half_len - lean, half_h), center + Vector2(-half_len - lean, half_h)])
	slash.position = Vector2.ZERO


## Runs one callout's punch-in, hold and fade. False when it is done.
func _animate(entry: Dictionary) -> bool:
	var age: float = entry["age"]
	var tier: int = entry["tier"]
	var hold := tuning.big_hold_s if tier == Tier.BIG else tuning.style_hold_s
	var life := tuning.punch_s + hold + tuning.out_s
	if age >= life:
		return false
	var box: Control = entry["box"]
	var k := _scale_k
	# Punch in: from punch_from_scale down to 1 with a little overshoot.
	var p := clampf(age / tuning.punch_s, 0.0, 1.0)
	var s := lerpf(tuning.punch_from_scale, 1.0, _ease_out_back(p))
	box.scale = Vector2.ONE * s
	box.rotation = deg_to_rad(tuning.tilt_deg)
	var alpha := clampf(p * 2.0, 0.0, 1.0)
	var offset := Vector2(0.0, -float(entry["lift"]))
	var out_start := tuning.punch_s + hold
	if age > out_start:
		var q := clampf((age - out_start) / tuning.out_s, 0.0, 1.0)
		alpha = 1.0 - q
		offset.y -= tuning.rise_px * k * q
	if tier == Tier.BIG and tuning.big_shake_s > 0.0:
		var since_land := age - tuning.punch_s
		if since_land >= 0.0 and since_land < tuning.big_shake_s:
			var fade := 1.0 - since_land / tuning.big_shake_s
			offset += Vector2(sin(age * 97.0), cos(age * 83.0)) * tuning.big_shake_px * k * fade
	box.position = (entry["base"] as Vector2) + offset
	box.modulate.a = alpha
	# The slash cuts across in slash_s, then burns out.
	var slash: Polygon2D = entry["slash"]
	var cut := clampf(age / tuning.slash_s, 0.0, 1.0)
	slash.scale = Vector2(cut, 1.0)
	var center := box.size * Vector2(0.5, 0.0)
	slash.position = center * (1.0 - cut)
	var burn := clampf((age - tuning.slash_s) / tuning.slash_fade_s, 0.0, 1.0)
	slash.modulate.a = 1.0 - burn
	return true


static func _ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	var u := t - 1.0
	return 1.0 + c3 * u * u * u + c1 * u * u


## Where a callout of this size goes: over the player, kept on screen and under the
## score bug.
func _place(world_pos: Variant, box_size: Vector2) -> Vector2:
	var view := get_viewport_rect().size
	var k := _scale_k
	var spot := Vector2(view.x * 0.5, view.y * 0.38)
	if world_pos is Vector3 and camera != null and is_instance_valid(camera) and camera.is_inside_tree():
		var head := (world_pos as Vector3) + Vector3.UP * tuning.anchor_height_m
		if not camera.is_position_behind(head):
			spot = camera.unproject_position(head) - Vector2(0.0, tuning.lift_px * k)
	var edge := view.y * tuning.edge_margin_frac
	var half := box_size * 0.5
	var min_y := tuning.top_clear_px * k + half.y
	var max_y := maxf(view.y * tuning.lowest_frac, min_y)
	spot.x = clampf(spot.x, edge + half.x, maxf(view.x - edge - half.x, edge + half.x))
	spot.y = clampf(spot.y, min_y, max_y)
	return spot - half


## A new callout landing on top of older ones lifts them out of its way.
func _push_older_up(newest: Dictionary) -> void:
	var box: Control = newest["box"]
	var rect := Rect2(box.position, box.size)
	for entry in _active:
		if entry == newest:
			continue
		var other: Control = entry["box"]
		var other_rect := Rect2((entry["base"] as Vector2) - Vector2(0.0, entry["lift"]), other.size)
		if other_rect.intersects(rect):
			entry["lift"] = float(entry["lift"]) + (other_rect.end.y - rect.position.y)


func _remove_at(index: int) -> void:
	var box: Control = _active[index]["box"]
	_active.remove_at(index)
	if is_instance_valid(box):
		box.queue_free()
		if box.get_parent() == self:
			remove_child(box)


func _play(cue: StringName) -> void:
	if cue == &"" or not play_sounds or not is_inside_tree():
		return
	var audio := get_node_or_null(^"/root/AudioService")
	if audio == null or not audio.has_method(&"get_sfx_catalog"):
		return
	var catalog: Variant = audio.get_sfx_catalog()
	if catalog == null:
		return
	var found: Variant = catalog.find_cue(cue)
	if found != null and found.stream != null:
		audio.play_sfx(cue)
