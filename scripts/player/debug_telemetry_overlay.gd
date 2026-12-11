# In-match debug telemetry panel (issue #493): press F3 during a match to show
# a small on-screen readout of the human body's live movement feel —
#   - speed in m/s and % of top speed, the turbo bar, and the active speed
#     scales (Yeet cash-in, turbo, block/carry hold — the game's real
#     multipliers; there is no separate "burst" system);
#   - the carrier-move, wall-move and tackle wall-pin state with the time
#     left in the current window, plus the move-combo chain (#452);
#   - the ball's state and the body's team Yeet Meter value;
#   - a style feed: the body's big plays and refused moves as they happen,
#     each with the fill it pays the meter, broken down as base × style
#     multiplier, and the combo count at that moment.
#
# Companion to the F4 world-space visualizer (#197, which owned F3 until this
# panel took it): that one draws the engagement and reach radii over the
# field, this one puts the numbers on screen. Both are debug tools for
# playtesters: they only read the live nodes, so they never change gameplay or
# input. This panel is off until F3; while off it builds nothing and does not
# process (zero overhead). It reads the raw key instead of an input action, so
# project.godot is untouched (the PhotoMode pattern, #184), it keeps working
# while the tree is paused, and its controls ignore the mouse so it can never
# eat a click meant for the game.
#
# Every number comes from the live nodes and tuning the game itself uses —
# nothing is copied here — so the panel stays true during balance playtests.
# The feed listens to the same signals MatchYeetMeter feeds the meter from and
# computes each row's fill the same way YeetMeter.add_event() does
# (fill_for(event) × style_fill_multiplier), so the numbers agree by
# construction. Only the meter's max-value cap and the taunt-per-play cap can
# make the real award smaller than the row shows.
#
# Zero allocation spikes (acceptance criteria): the panel is built once per
# toggle-on, the feed is a fixed ring of six preallocated labels rewritten in
# place, and the per-frame status lines are constant-length strings written
# into fixed labels. No node is created or freed while the panel runs.
class_name DebugTelemetryOverlay
extends CanvasLayer

## The panel's toggle key. A raw key, not an input action: a debug tool must
## not touch project.godot or any gameplay mapping. F3 used to belong to the
## world-space visualizer (#197); it moved to F4 when this panel took F3.
const TOGGLE_KEY := KEY_F3
## Feed rows kept on screen. Presentation constant, not tuning.
const FEED_ROWS := 6
## Label font size. A debug tool reads at a desk, not on a couch: smaller than
## the HUD, still above the 9 px Deck floor.
const FONT_SIZE := 13
## Layer above every game layer: the panel draws over the HUD too.
const LAYER := 100

## Returns the PlayerController to sample, called every frame (HumanControl's
## current body changes during the game, and the provider may return null in
## a CPU-vs-CPU match). Set with bind(); a null provider or a null body just
## shows placeholders, so demos and tests can use it piecemeal.
var _body_provider: Callable
var _ball: Ball = null
var _tackle: Tackle = null
var _meter: YeetMeter = null

var _enabled := false
## The panel and its labels, built on toggle-on and freed on toggle-off.
## The fixed status labels live in the dict by name; the feed labels are
## _feed_labels[i], a preallocated ring rewritten in place.
var _panel: PanelContainer = null
var _labels: Dictionary = {}
var _feed_labels: Array[Label] = []
## The feed lines, newest first. Preallocated to FEED_ROWS and never resized.
var _feed: Array[String] = []
## The body whose signals feed the style feed; reconnected when the provider
## hands over a different body (a turnover switch), disconnected on teardown.
var _feed_body: PlayerController = null
var _feed_body_id := 0


func _ready() -> void:
	# Keep working while the game is paused (photo mode freezes the tree): the
	# panel only reads, it never advances anything.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = LAYER
	set_process(false)
	for i in FEED_ROWS:
		_feed.append("")


func _exit_tree() -> void:
	_disconnect_feed()
	_clear_panel()
	_body_provider = Callable()
	_ball = null
	_tackle = null
	_meter = null


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo \
			and key.physical_keycode == TOGGLE_KEY:
		set_enabled(not _enabled)


func _process(_delta: float) -> void:
	refresh()


## Turns the panel on or off. On, it is built once and refreshes every frame.
## Off, the panel is freed, the feed stops listening, and processing stops:
## zero overhead until F3 again.
func set_enabled(p_enabled: bool) -> void:
	if _enabled == p_enabled:
		return
	_enabled = p_enabled
	if _enabled:
		_ensure_panel()
		set_process(true)
		refresh()
	else:
		set_process(false)
		_clear_panel()


func is_enabled() -> bool:
	return _enabled


## The systems the numbers come from. The provider is called every frame with
## no arguments and returns the PlayerController to sample (or null). May be
## called before or after add_child.
func bind(p_body_provider: Callable, p_ball: Ball, p_tackle: Tackle,
		p_meter: YeetMeter) -> void:
	_body_provider = p_body_provider
	_ball = p_ball
	_tackle = p_tackle
	_meter = p_meter


## Rebuilds the panel text from the live nodes. Runs every frame while
## enabled; public so tests can refresh without waiting for an engine frame.
func refresh() -> void:
	if not _enabled:
		return
	var body := _body_provider.call() as PlayerController if _body_provider.is_valid() else null
	_sync_feed(body)
	if body == null or not is_instance_valid(body):
		_show_placeholders()
		return
	_refresh_speed(body)
	_refresh_move(body)
	_refresh_wall(body)
	_refresh_tackle()
	_refresh_ball()
	_refresh_meter(body)


func _refresh_speed(body: PlayerController) -> void:
	var m := body.movement
	if m == null or m.tuning == null:
		_labels["Speed"].text = "SPD -"
		_labels["Turbo"].text = "TURBO -"
		_labels["Scales"].text = "-"
		return
	var speed := m.get_speed()
	var top := m.tuning.top_speed_mps
	var pct := speed / top * 100.0 if top > 0.0 else 0.0
	_labels["Speed"].text = "SPD %0.2f / %0.2f m/s  (%0.0f%% top)" % [speed, top, pct]
	_labels["Turbo"].text = "TURBO %0.0f%%%s" % [m.turbo * 100.0,
			"  active" if m.is_turbo_active() else ""]
	# The multipliers the current top speed is built from. Turbo's own
	# multiplier only bites while turbo runs; the others apply as they are.
	var turbo_scale := m.tuning.turbo_multiplier if m.is_turbo_active() else 1.0
	_labels["Scales"].text = "yeet x%0.2f  turbo x%0.2f  hold x%0.2f" \
			% [m.speed_scale, turbo_scale, m.hold_scale]


func _refresh_move(body: PlayerController) -> void:
	var mv := body.carrier_moves
	if mv == null:
		_labels["Move"].text = "MOVE -"
		return
	var line := "MOVE %s" % _carrier_state_name(mv.state)
	if mv.state != CarrierMoves.State.NONE:
		line += "  %0.2fs left" % mv.move_time_left_s()
		if mv.is_style_move:
			line += "  STYLE"
	if mv.combo_count > 0:
		line += "  combo %d (%0.1fs)" % [mv.combo_count, mv.combo_time_left()]
	_labels["Move"].text = line


func _refresh_wall(body: PlayerController) -> void:
	var wm := body.wall_moves
	if wm == null:
		_labels["Wall"].text = "WALL -"
		return
	var line := "WALL %s" % _wall_state_name(wm.state)
	if wm.state == WallMoves.State.WALL_RUN:
		line += "  %0.2fs" % wm.wall_run_time()
	_labels["Wall"].text = line


func _refresh_tackle() -> void:
	if _tackle == null:
		_labels["Tackle"].text = "PIN -"
		return
	var pin := _tackle.get_wall_pin_elapsed()
	_labels["Tackle"].text = "PIN %0.2fs" % pin if pin > 0.0 else "PIN -"


func _refresh_ball() -> void:
	if _ball == null:
		_labels["Ball"].text = "BALL -"
		return
	var line := "BALL %s" % _ball_state_name(_ball.state)
	if _ball.holder != null and is_instance_valid(_ball.holder):
		var catcher := _catcher_of(_ball.holder)
		if catcher != null:
			line += "  t%d" % catcher.team
	_labels["Ball"].text = line


func _refresh_meter(body: PlayerController) -> void:
	if _meter == null:
		_labels["Meter"].text = "METER -"
		return
	var catcher := _catcher_of(body)
	if catcher == null:
		_labels["Meter"].text = "METER -"
		return
	var flags := ""
	if _meter.is_active(catcher.team):
		flags = "  ACTIVE"
	elif _meter.is_ready(catcher.team):
		flags = "  READY"
	_labels["Meter"].text = "METER t%d  %0.0f / %0.0f (%0.0f%%)%s" \
			% [catcher.team, _meter.get_value(catcher.team), _meter.tuning.max_value,
			_meter.get_fraction(catcher.team) * 100.0, flags]


func _show_placeholders() -> void:
	_labels["Speed"].text = "SPD - (no body)"
	_labels["Turbo"].text = "TURBO -"
	_labels["Scales"].text = "-"
	_labels["Move"].text = "MOVE -"
	_labels["Wall"].text = "WALL -"
	_labels["Tackle"].text = "PIN -"
	_labels["Ball"].text = "BALL -"
	_labels["Meter"].text = "METER -"


## The panel lives on one child, built on toggle-on and freed on toggle-off.
func _ensure_panel() -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	_panel = PanelContainer.new()
	_panel.name = "DebugPanel"
	# A debug overlay must never take a click away from the game.
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(8.0, 8.0)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.name = "Lines"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_labels = {}
	_add_line(box, "Title", "DEBUG TELEMETRY  #493   F3 panel · F4 rings")
	_add_line(box, "Speed", "SPD -")
	_add_line(box, "Turbo", "TURBO -")
	_add_line(box, "Scales", "-")
	_add_line(box, "Move", "MOVE -")
	_add_line(box, "Wall", "WALL -")
	_add_line(box, "Tackle", "PIN -")
	_add_line(box, "Ball", "BALL -")
	_add_line(box, "Meter", "METER -")
	_add_line(box, "FeedTitle", "STYLE FEED")
	_feed_labels.clear()
	for i in FEED_ROWS:
		_feed_labels.append(_add_line(box, "Feed%d" % i, ""))


## One fixed label. The text is rewritten in place every frame; the node is
## created once per toggle-on.
func _add_line(box: VBoxContainer, line_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = line_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	box.add_child(label)
	_labels[line_name] = label
	return label


## Frees the panel. Also the teardown behind set_enabled(false) and
## _exit_tree(): nothing is left in the scene.
func _clear_panel() -> void:
	_disconnect_feed()
	_feed_labels.clear()
	_labels = {}
	if _panel != null and is_instance_valid(_panel):
		_panel.free()
	_panel = null


## Point the style feed at the provider's body. Reconnects only when the body
## actually changed (a turnover switch), so refresh() stays cheap. The feed
## listens only while the panel is on: no handlers run while it is closed.
func _sync_feed(body: PlayerController) -> void:
	var id := body.get_instance_id() if body != null and is_instance_valid(body) else 0
	if id == _feed_body_id:
		return
	_disconnect_feed()
	_feed_body_id = id
	_feed_body = body
	if body == null or not is_instance_valid(body):
		return
	body.taunt_completed.connect(_on_taunt_completed)
	body.carrier_move_refused.connect(_on_move_refused)
	# The tackle signals are shared by every body, so the handlers filter by
	# the body they belong to.
	if _tackle != null:
		_tackle.move_beat_tackle.connect(_on_move_beat_tackle)
		_tackle.wall_iframes_beat_tackle.connect(_on_wall_iframes_beat_tackle)
	if _ball != null:
		_ball.wall_caught.connect(_on_wall_caught)
		_ball.intercepted.connect(_on_intercepted)
		_ball.lateral_caught.connect(_on_lateral_caught)


func _disconnect_feed() -> void:
	if _feed_body != null and is_instance_valid(_feed_body):
		_feed_body.taunt_completed.disconnect(_on_taunt_completed)
		_feed_body.carrier_move_refused.disconnect(_on_move_refused)
	_feed_body = null
	_feed_body_id = 0
	if _tackle != null:
		if _tackle.move_beat_tackle.is_connected(_on_move_beat_tackle):
			_tackle.move_beat_tackle.disconnect(_on_move_beat_tackle)
		if _tackle.wall_iframes_beat_tackle.is_connected(_on_wall_iframes_beat_tackle):
			_tackle.wall_iframes_beat_tackle.disconnect(_on_wall_iframes_beat_tackle)
	if _ball != null:
		if _ball.wall_caught.is_connected(_on_wall_caught):
			_ball.wall_caught.disconnect(_on_wall_caught)
		if _ball.intercepted.is_connected(_on_intercepted):
			_ball.intercepted.disconnect(_on_intercepted)
		if _ball.lateral_caught.is_connected(_on_lateral_caught):
			_ball.lateral_caught.disconnect(_on_lateral_caught)


## One feed row, newest first, into the fixed ring. The labels are rewritten
## in place; nothing is allocated per event beyond the row string itself.
func _push_feed(line: String) -> void:
	_feed.pop_back()
	_feed.push_front(line)
	for i in FEED_ROWS:
		_feed_labels[i].text = _feed[i]


## The fill row for one meter event: the same math as YeetMeter.add_event().
## styled mirrors what MatchYeetMeter would pass: is_style_evade() for a move
## that beat a tackle, always true for a wall juke.
func _push_meter_feed(row: String, event: int, styled: bool) -> void:
	var fill := 0.0
	var mult := 1.0
	if _meter != null:
		fill = _meter.fill_for(event)
		mult = _meter.tuning.style_fill_multiplier if styled else 1.0
	var line := row
	if styled and _meter != null:
		line += "  x%0.1f" % mult
	line += "  +%0.1f" % (fill * mult)
	if _meter == null:
		line += "  (no meter)"
	var mv := _feed_body.carrier_moves if _feed_body != null and is_instance_valid(_feed_body) else null
	if mv != null and mv.combo_count > 1:
		line += "  combo %d" % mv.combo_count
	_push_feed(line)


func _on_move_beat_tackle(carrier: Node3D, _tackler: Node3D, move: int) -> void:
	if carrier == null or not is_instance_valid(carrier) or carrier != _feed_body:
		return
	var moves := carrier.get("carrier_moves") as CarrierMoves
	var styled := moves != null and moves.is_style_evade()
	var event := YeetMeter.Event.MOVE_BEAT_TACKLE
	var move_name := _carrier_state_name(move)
	if move == CarrierMoves.State.HURDLE or move == CarrierMoves.State.TRUCK:
		event = YeetMeter.Event.HURDLE_OR_TRUCK
	_push_meter_feed("%s (%s)" % [_event_name(event), move_name], event, styled)


## A wall jump's i-frames beat a tackle (#277): always the wall juke fill,
## always styled, the way MatchYeetMeter pays it.
func _on_wall_iframes_beat_tackle(carrier: Node3D, _tackler: Node3D) -> void:
	if carrier == null or not is_instance_valid(carrier) or carrier != _feed_body:
		return
	_push_meter_feed(_event_name(YeetMeter.Event.WALL_JUKE),
			YeetMeter.Event.WALL_JUKE, true)


func _on_taunt_completed(player: PlayerController) -> void:
	if player != _feed_body:
		return
	# The per-play taunt cap is private to YeetMeter, so a capped taunt's row
	# still shows its full fill.
	_push_meter_feed(_event_name(YeetMeter.Event.TAUNT),
			YeetMeter.Event.TAUNT, false)


func _on_wall_caught(catcher: BallCatcher) -> void:
	_on_catch_feed(catcher, YeetMeter.Event.WALL_CATCH)


func _on_intercepted(catcher: BallCatcher) -> void:
	_on_catch_feed(catcher, YeetMeter.Event.INTERCEPTION)


func _on_lateral_caught(catcher: BallCatcher) -> void:
	_on_catch_feed(catcher, YeetMeter.Event.LATERAL)


## A catch by the sampled body's own catcher. Never styled: the meter pays
## catches plain (MatchYeetMeter passes no style flag for them).
func _on_catch_feed(catcher: BallCatcher, event: int) -> void:
	if catcher == null or _feed_body == null \
			or not is_instance_valid(_feed_body) or catcher != _catcher_of(_feed_body):
		return
	_push_meter_feed(_event_name(event), event, false)


func _on_move_refused(reason: int) -> void:
	_push_feed("REFUSED %s" % _check_name(reason))


func _event_name(event: int) -> String:
	match event:
		YeetMeter.Event.TOUCHDOWN: return "TOUCHDOWN"
		YeetMeter.Event.WALL_CATCH: return "WALL CATCH"
		YeetMeter.Event.MOVE_BEAT_TACKLE: return "MOVE BEAT TACKLE"
		YeetMeter.Event.HURDLE_OR_TRUCK: return "HURDLE/TRUCK"
		YeetMeter.Event.BIG_HIT: return "BIG HIT"
		YeetMeter.Event.FORCED_FUMBLE: return "FORCED FUMBLE"
		YeetMeter.Event.INTERCEPTION: return "INTERCEPTION"
		YeetMeter.Event.SACK: return "SACK"
		YeetMeter.Event.WALL_JUKE: return "WALL JUKE"
		YeetMeter.Event.LATERAL: return "LATERAL"
		YeetMeter.Event.TAUNT: return "TAUNT"
	return "?"


func _carrier_state_name(state: int) -> String:
	match state:
		CarrierMoves.State.JUKE: return "JUKE"
		CarrierMoves.State.SPIN: return "SPIN"
		CarrierMoves.State.DIVE: return "DIVE"
		CarrierMoves.State.STIFF_ARM: return "STIFF ARM"
		CarrierMoves.State.HURDLE: return "HURDLE"
		CarrierMoves.State.TRUCK: return "TRUCK"
		CarrierMoves.State.TAUNT: return "TAUNT"
	return "NONE"


func _wall_state_name(state: int) -> String:
	match state:
		WallMoves.State.WALL_RUN: return "WALL RUN"
		WallMoves.State.AIRBORNE: return "AIRBORNE"
		WallMoves.State.WALL_CATCH: return "WALL CATCH"
	return "NONE"


func _ball_state_name(state: int) -> String:
	match state:
		Ball.State.HELD: return "HELD"
		Ball.State.IN_FLIGHT: return "IN FLIGHT"
		Ball.State.LATERAL: return "LATERAL"
		Ball.State.LOOSE: return "LOOSE"
	return "DEAD"


func _check_name(reason: int) -> String:
	if reason == PlayerController.NOT_CARRYING:
		return "NO BALL"
	match reason:
		CarrierMoves.Check.BUSY: return "BUSY"
		CarrierMoves.Check.COOLDOWN: return "COOLDOWN"
		CarrierMoves.Check.TOO_SLOW: return "TOO SLOW"
	# An unmapped reason still reads, as its raw value.
	return str(reason)


## The body's BallCatcher child, found by the same child scan
## DebugVisualizer._catcher_of() uses; PlayerController keeps its own
## reference private.
func _catcher_of(body: Node3D) -> BallCatcher:
	for child in body.get_children():
		var catcher := child as BallCatcher
		if catcher != null:
			return catcher
	return null
