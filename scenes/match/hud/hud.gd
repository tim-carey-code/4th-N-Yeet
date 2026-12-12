# The match HUD (issue #27): the scoreboard and the receiver icons on one
# CanvasLayer. The match scene (#28) instances it and calls setup() before
# adding it to the tree.
class_name Hud
extends CanvasLayer

const EventsBus := preload("res://scripts/autoload/events.gd")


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
	# An arrow at the screen edge when the controlled player is off screen (#524); added
	# last so it draws over the other HUD panels.
	var arrow := OffscreenArrow.new()
	arrow.name = "OffscreenArrow"
	arrow.camera = camera
	add_child(arrow)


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


func get_style_ticker() -> StyleTicker:
	return get_node_or_null(^"StyleTicker") as StyleTicker


func get_yeet_gauge() -> YeetMeterGauge:
	return get_node_or_null(^"YeetMeters") as YeetMeterGauge


func get_momentum_meter() -> MomentumMeter:
	return get_node_or_null(^"Momentum") as MomentumMeter
