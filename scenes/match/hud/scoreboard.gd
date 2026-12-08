# The scoreboard (issue #27, docs/gdd/11): scores, quarter, game clock, play
# clock, down and distance, ball spot and timeouts. Between plays it shows the
# full board; during live play only a small score bug.
# - Clocks, quarter and timeouts come from an injected MatchClock (#30).
# - Phases come from Events.match_phase_changed.
# - Scores and downs come from the rules (#22): Events.match_scored and
#   Events.match_downs_changed call on_scored() and on_downs_changed().
# - On a try there is no down: the board shows TRY instead of down and spot.
# Every word goes through the hud translation table.
class_name Scoreboard
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")
## The field, for ball-spot text (own / opp / midfield) and "& Goal".
@export var arena: ArenaData = preload("res://data/arenas/capsule_7v7.tres")

## The bus to listen on. Null means the Events autoload; tests pass their own.
## Set it before the scoreboard enters the tree.
var events: EventsBus = null
## The match clocks to read each frame. Null leaves the clock values alone.
var clock: MatchClock = null
## The rules, for overtime and "First to X" (#140). Null means a timed game.
var rules: MatchRules = null
var model := ScoreboardModel.new()

var _phase: int = MatchStateMachine.Phase.NONE
var _is_try := false
var _connected_bus: EventsBus = null
var _labels: Dictionary = {}
var _board: PanelContainer
var _bug: PanelContainer


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_timeout_used.connect(_on_timeout_used)
	_connected_bus.match_scored.connect(on_scored)
	_connected_bus.match_downs_changed.connect(on_downs_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus.match_timeout_used.disconnect(_on_timeout_used)
		_connected_bus.match_scored.disconnect(on_scored)
		_connected_bus.match_downs_changed.disconnect(on_downs_changed)
		_connected_bus = null


func _ready() -> void:
	for problem in tuning.validate():
		push_error("hud_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	model.changed.connect(refresh)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		refresh()


func _process(_delta: float) -> void:
	poll_clock()


## Reads the clocks, quarter and timeouts from the MatchClock.
func poll_clock() -> void:
	if clock == null or not is_instance_valid(clock):
		return
	if clock.rules != null:
		model.quarters_per_game = clock.rules.quarters_per_game
	for team in 2:
		model.set_timeouts(team, clock.get_timeouts_left(team))
	if rules != null and is_instance_valid(rules):
		var first_to := rules.first_to_points if rules.game_length == RulesConfig.GameLength.FIRST_TO else 0
		model.set_game_mode(rules.is_overtime(), rules.is_untimed(), first_to)
	model.set_clocks(clock.get_quarter(), clock.get_game_clock_sec(), clock.get_play_clock_sec())


## A team scored (Events.match_scored from the rules, #22).
func on_scored(_team: int, _kind: int, _points: int, score_0: int, score_1: int) -> void:
	model.set_scores(score_0, score_1)


## New down, spot and line to gain (Events.match_downs_changed from the rules, #22).
func on_downs_changed(offense: int, down: int, spot_yd: float, line_to_gain_yd: float) -> void:
	model.set_downs(offense, down, spot_yd, line_to_gain_yd)


## The label with this name, for tests and for the HUD to restyle.
func get_label(label_name: StringName) -> Label:
	return _labels.get(label_name)


func is_board_shown() -> bool:
	return _board.visible


func is_bug_shown() -> bool:
	return _bug.visible


## Writes the model into the labels.
func refresh() -> void:
	if _board == null:
		return
	var home := tr(&"HUD_HOME")
	var away := tr(&"HUD_AWAY")
	var quarter := HudFormat.period_text(model.quarter, model.quarters_per_game, model.overtime,
		model.first_to_points)
	var game_clock := HudFormat.clock_text(model.game_clock_sec)
	_put(&"home_name", home)
	_put(&"home_score", str(model.scores[0]))
	_put(&"away_name", away)
	_put(&"away_score", str(model.scores[1]))
	_put(&"quarter", quarter)
	_put(&"game_clock", game_clock)
	_put(&"play_clock_title", tr(&"HUD_PLAY_CLOCK"))
	_put(&"play_clock", HudFormat.play_clock_text(model.play_clock_sec))
	# The play clock only runs while picking a play and on the line.
	var running := _phase == MatchStateMachine.Phase.PLAY_CALL or _phase == MatchStateMachine.Phase.PRE_SNAP
	var warn := running and model.play_clock_sec <= tuning.play_clock_warning_sec
	get_label(&"play_clock").add_theme_color_override(&"font_color",
		tuning.warning_color if warn else tuning.text_color)
	_put(&"timeouts", tr(&"HUD_TIMEOUTS_FMT").format(
		{"home": model.timeouts_left[0], "away": model.timeouts_left[1]}))
	var downs_known := model.has_downs and not _is_try
	if _is_try:
		_put(&"down_distance", tr(&"HUD_TRY"))
	elif downs_known:
		_put(&"down_distance", HudFormat.down_distance_text(model.down, model.spot_yd,
			model.line_to_gain_yd, arena.field_length_yd))
	_put(&"ball_on", tr(&"HUD_BALL_ON_FMT").format(
		{"spot": HudFormat.spot_text(model.spot_yd, arena.field_length_yd)}) if downs_known else "")
	get_label(&"down_distance").visible = downs_known or _is_try
	get_label(&"ball_on").visible = downs_known
	# No game clock in "First to X" and overtime: hide it and use the bug without it.
	get_label(&"game_clock").visible = not model.untimed
	_put(&"bug", tr(&"HUD_SCORE_BUG_NO_CLOCK_FMT" if model.untimed else &"HUD_SCORE_BUG_FMT").format({"home": home, "home_score": model.scores[0],
		"away": away, "away_score": model.scores[1], "quarter": quarter, "clock": game_clock}))
	_board.visible = _phase != MatchStateMachine.Phase.NONE and _phase != MatchStateMachine.Phase.LIVE
	_bug.visible = _phase == MatchStateMachine.Phase.LIVE


func _on_phase_changed(phase: int, _previous: int, is_try: bool) -> void:
	_phase = phase
	_is_try = is_try
	refresh()


func _on_timeout_used(team: int, timeouts_left: int) -> void:
	model.set_timeouts(team, timeouts_left)


func _build() -> void:
	# Two centered rows so the board stays narrow on a 16:10 Steam Deck screen:
	# score and clocks on top, the down and the spot under them.
	_board = _panel(&"Board")
	var rows := VBoxContainer.new()
	rows.name = &"Rows"
	_board.add_child(rows)
	for row_labels: Array in [
			[&"home_name", &"home_score", &"away_name", &"away_score", &"quarter", &"game_clock",
				&"play_clock_title", &"play_clock"],
			[&"down_distance", &"ball_on", &"timeouts"]]:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		rows.add_child(row)
		for label_name: StringName in row_labels:
			row.add_child(_label(label_name))
	_bug = _panel(&"Bug")
	_bug.add_child(_label(&"bug"))


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


## Sizes everything for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	var k := screen_height / HudTuning.REFERENCE_HEIGHT_PX
	var margin := screen_height * tuning.margin_frac
	for label_name: StringName in _labels:
		var font_px := tuning.score_bug_font_size if label_name == &"bug" else tuning.scoreboard_font_size
		_labels[label_name].add_theme_font_size_override(&"font_size", maxi(1, roundi(font_px * k)))
		_labels[label_name].add_theme_constant_override(&"outline_size", roundi(tuning.text_outline_px * k))
	for panel: PanelContainer in [_board, _bug]:
		var box := panel.get_theme_stylebox(&"panel") as StyleBoxFlat
		box.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k
	for row in _board.get_node(^"Rows").get_children():
		(row as HBoxContainer).add_theme_constant_override(&"separation", roundi(tuning.label_gap_px * k))
	# Board: top center. Bug: top left.
	_board.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_board.offset_top = margin
	_board.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bug.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
	_bug.position = Vector2(margin, margin)


func _panel(panel_name: StringName) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = panel_name
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color
	p.add_theme_stylebox_override(&"panel", box)
	add_child(p)
	return p


func _label(label_name: StringName) -> Label:
	var l := Label.new()
	l.name = String(label_name)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # text is translated in refresh()
	l.add_theme_color_override(&"font_color", tuning.text_color)
	l.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_labels[label_name] = l
	return l


func _put(label_name: StringName, text: String) -> void:
	_labels[label_name].text = text
