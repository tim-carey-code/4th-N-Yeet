# The match HUD (issue #27): the scoreboard and the receiver icons on one
# CanvasLayer. The match scene (#28) instances it and calls setup() before
# adding it to the tree.
# Live play (#790, Haymaker): in LiveHudTuning.compact_phases the HUD is almost nothing:
# a small score bug top left with a thin Yeet bar, the turbo arc on the player's ring,
# receiver icons on pass plays and the style callouts. The full scoreboard, the Yeet
# panel and the momentum panel come back between plays.
class_name Hud
extends CanvasLayer

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var live_tuning: LiveHudTuning = preload("res://data/ui/live_hud_tuning.tres")

var _bus: EventsBus = null


## Wires the HUD to the match. events may be null (the Events autoload).
func setup(events: EventsBus, clock: MatchClock, ball: Ball, camera: Camera3D, arena: ArenaData,
		rules: MatchRules = null, teams: Array[TeamUniforms] = []) -> void:
	var board := get_node(^"Scoreboard") as Scoreboard
	board.events = events
	board.clock = clock
	board.rules = rules
	board.set_teams(teams)
	if arena != null:
		board.arena = arena
	var icons := get_node(^"ReceiverIcons") as ReceiverIcons
	icons.ball = ball
	icons.camera = camera
	icons.arena = arena
	# Both teams' Yeet Meters (#164), bottom left.
	var gauge := YeetMeterGauge.new()
	gauge.name = "YeetMeters"
	gauge.events = events
	gauge.scoreboard = board
	add_child(gauge)
	# The style ticker (#515): trick rows top left that fly into the Yeet bar.
	var ticker := StyleTicker.new()
	ticker.name = "StyleTicker"
	ticker.events = events
	ticker.gauge = gauge
	add_child(ticker)
	# Game momentum (#378), bottom centre; Match feeds it.
	var momentum := MomentumMeter.new()
	momentum.name = "Momentum"
	add_child(momentum)
	# Style callouts (#790): JUKE!, SACK! and the like, stamped near the play.
	var callouts := StyleCallouts.new()
	callouts.name = "StyleCallouts"
	callouts.events = events
	callouts.camera = camera
	add_child(callouts)
	# The grab prompt (Haymaker): "mash to break free" over a grabbed human carrier.
	# Match hands it the Tackle with set_tackle().
	var grab := GrabPrompt.new()
	grab.name = "GrabPrompt"
	grab.camera = camera
	add_child(grab)
	# An arrow at the screen edge when the controlled player is off screen (#524); added
	# last so it draws over the other HUD panels.
	var arrow := OffscreenArrow.new()
	arrow.name = "OffscreenArrow"
	arrow.camera = camera
	add_child(arrow)
	_bus = events
	if is_inside_tree():
		_listen()


func _enter_tree() -> void:
	_listen()


func _exit_tree() -> void:
	var bus := _bus_or_events()
	if bus != null and bus.match_phase_changed.is_connected(_on_phase_changed):
		bus.match_phase_changed.disconnect(_on_phase_changed)


func _listen() -> void:
	var bus := _bus_or_events()
	if bus != null and not bus.match_phase_changed.is_connected(_on_phase_changed):
		bus.match_phase_changed.connect(_on_phase_changed)


func _bus_or_events() -> EventsBus:
	if _bus != null:
		return _bus
	return get_node_or_null(^"/root/Events") as EventsBus


## Live play hides the momentum panel; it comes back between plays (#790).
func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	var momentum := get_momentum_meter()
	if momentum != null:
		momentum.visible = not live_tuning.is_compact(phase)


## True while the HUD is in its small live-play form.
func is_live_compact() -> bool:
	var board := get_node_or_null(^"Scoreboard") as Scoreboard
	return board != null and board.is_compact()


## Hands the grab prompt the match's Tackle (Haymaker).
func set_tackle(tackle: Tackle) -> void:
	var grab := get_grab_prompt()
	if grab != null:
		grab.tackle = tackle


## Hands the grab prompt the defense drivers, so a jammed human receiver sees it too.
func set_press_drivers(drivers: Array) -> void:
	var grab := get_grab_prompt()
	if grab != null:
		grab.press_drivers = drivers


func get_grab_prompt() -> GrabPrompt:
	return get_node_or_null(^"GrabPrompt") as GrabPrompt


func get_style_callouts() -> StyleCallouts:
	return get_node_or_null(^"StyleCallouts") as StyleCallouts


func get_offscreen_arrow() -> OffscreenArrow:
	return get_node_or_null(^"OffscreenArrow") as OffscreenArrow


func get_scoreboard() -> Scoreboard:
	return get_node(^"Scoreboard") as Scoreboard


func get_receiver_icons() -> ReceiverIcons:
	return get_node(^"ReceiverIcons") as ReceiverIcons


## Which team's style points the ticker shows (the human's team).
func set_style_team(team: int) -> void:
	var ticker := get_style_ticker()
	if ticker != null:
		ticker.team = team
	var gauge := get_yeet_gauge()
	if gauge != null:
		gauge.live_team = team
		gauge.refresh()


func get_style_ticker() -> StyleTicker:
	return get_node_or_null(^"StyleTicker") as StyleTicker


func get_yeet_gauge() -> YeetMeterGauge:
	return get_node_or_null(^"YeetMeters") as YeetMeterGauge


func get_momentum_meter() -> MomentumMeter:
	return get_node_or_null(^"Momentum") as MomentumMeter
