# The scoreboard (issue #27, docs/gdd/11; redesigned in #528): one slim bar across
# the top with each team's logo and score, the quarter, the game clock and the down
# and distance. Between plays a small details row under it adds the ball spot, the
# play clock and the timeouts.
# - Clocks, quarter and timeouts come from an injected MatchClock (#30).
# - Phases come from Events.match_phase_changed.
# - Scores and downs come from the rules (#22): Events.match_scored and
#   Events.match_downs_changed call on_scored() and on_downs_changed().
# - On a try there is no down: the bar shows TRY instead of down and spot.
# - Each team's style total (#545) comes from Events.yeet_meter_awarded, shown under its
#   score once it has any, the same number the style ticker shows for the human's team.
# - Team logos come from the two TeamUniforms given to set_teams().
# Every word goes through the hud translation table.
class_name Scoreboard
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")
## The field, for ball-spot text (own / opp / midfield) and "& Goal".
@export var arena: ArenaData = preload("res://data/arenas/capsule_7v7.tres")
## The style ticker's tuning, for the points shown per meter point (#545).
@export var style_tuning: StyleTickerTuning = preload("res://data/ui/style_ticker_tuning.tres")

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
var _stack: VBoxContainer
var _bar: PanelContainer
var _details: PanelContainer
var _badges: Array[TeamBadge] = []
var _teams: Array[TeamUniforms] = []


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_timeout_used.connect(_on_timeout_used)
	_connected_bus.match_scored.connect(on_scored)
	_connected_bus.match_downs_changed.connect(on_downs_changed)
	_connected_bus.yeet_meter_awarded.connect(on_style_awarded)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus.match_timeout_used.disconnect(_on_timeout_used)
		_connected_bus.match_scored.disconnect(on_scored)
		_connected_bus.match_downs_changed.disconnect(on_downs_changed)
		_connected_bus.yeet_meter_awarded.disconnect(on_style_awarded)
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


## A team earned Yeet Meter points (Events.yeet_meter_awarded, #545): adds them to its
## style total, scaled like the style ticker's.
func on_style_awarded(team: int, _kind: StringName, amount: float, _style: bool) -> void:
	if amount > 0.0:
		model.add_style_points(team, amount * style_tuning.display_points_per_point)


## The label with this name, for tests and for the HUD to restyle.
func get_label(label_name: StringName) -> Label:
	return _labels.get(label_name)


## The bar with the logos, scores, quarter, clock and down: shown from the play call
## through live play.
func is_bar_shown() -> bool:
	return _bar.visible


## The details row (ball on, play clock, timeouts): shown only between plays.
func is_details_shown() -> bool:
	return _details.visible


## Sets the two teams whose logos show, [home, visitor]. Empty: the HOME and AWAY words.
func set_teams(teams: Array[TeamUniforms]) -> void:
	_teams = teams
	_apply_teams()


## The badge of a team (0 home, 1 visitor), for tests and restyling.
func get_badge(team: int) -> TeamBadge:
	return _badges[team] if team >= 0 and team < _badges.size() else null


## Writes the model into the labels.
func refresh() -> void:
	if _bar == null:
		return
	var quarter := HudFormat.period_text(model.quarter, model.quarters_per_game, model.overtime,
		model.first_to_points)
	_put(&"home_score", str(model.scores[0]))
	_put(&"away_score", str(model.scores[1]))
	for team in 2:
		var style_label := get_label(&"home_style" if team == 0 else &"away_style")
		style_label.text = tr(&"HUD_STYLE_TOTAL_FMT").format(
			{"points": StyleTicker.format_points(model.style_points[team])})
		style_label.visible = model.style_points[team] > 0.0
	_put(&"quarter", quarter)
	_put(&"game_clock", HudFormat.clock_text(model.game_clock_sec))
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
	# No game clock in "First to X" and overtime.
	get_label(&"game_clock").visible = not model.untimed
	var started := _phase != MatchStateMachine.Phase.NONE
	_bar.visible = started
	_details.visible = started and _phase != MatchStateMachine.Phase.LIVE


func _on_phase_changed(phase: int, _previous: int, is_try: bool) -> void:
	_phase = phase
	_is_try = is_try
	refresh()


func _on_timeout_used(team: int, timeouts_left: int) -> void:
	model.set_timeouts(team, timeouts_left)


func _build() -> void:
	# A centered stack: the bar on top, the details row under it between plays.
	_stack = VBoxContainer.new()
	_stack.name = &"Stack"
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_stack)
	_bar = _panel(&"Bar")
	var bar_row := HBoxContainer.new()
	bar_row.name = &"BarRow"
	bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_child(bar_row)
	_badges.clear()
	var home_badge := _badge(&"HomeBadge", &"HUD_HOME")
	var away_badge := _badge(&"AwayBadge", &"HUD_AWAY")
	_badges.append(home_badge)
	_badges.append(away_badge)
	bar_row.add_child(home_badge)
	bar_row.add_child(_score_column(&"HomeScoreCol", &"home_score", &"home_style"))
	for label_name: StringName in [&"quarter", &"game_clock", &"down_distance"]:
		bar_row.add_child(_label(label_name))
	bar_row.add_child(_score_column(&"AwayScoreCol", &"away_score", &"away_style"))
	bar_row.add_child(away_badge)
	_details = _panel(&"Details")
	var details_row := HBoxContainer.new()
	details_row.name = &"DetailsRow"
	details_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_details.add_child(details_row)
	for label_name: StringName in [&"ball_on", &"play_clock_title", &"play_clock", &"timeouts"]:
		details_row.add_child(_label(label_name))
	_apply_teams()


## A score with the team's style total under it (#545).
func _score_column(col_name: StringName, score_name: StringName, style_name: StringName) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = col_name
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override(&"separation", 0)
	var score := _label(score_name)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(score)
	var style := _label(style_name)
	style.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style.add_theme_color_override(&"font_color", style_tuning.total_color)
	style.visible = false
	col.add_child(style)
	return col


func _badge(badge_name: StringName, fallback: StringName) -> TeamBadge:
	var b := TeamBadge.new()
	b.name = badge_name
	b.fallback_key = fallback
	b.tuning = tuning
	return b


func _apply_teams() -> void:
	for i in _badges.size():
		_badges[i].team = _teams[i] if i < _teams.size() else null


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


## Sizes everything for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	var k := screen_height / HudTuning.REFERENCE_HEIGHT_PX
	var margin := screen_height * tuning.margin_frac
	for label_name: StringName in _labels:
		var font_px := tuning.scoreboard_font_size
		if label_name == &"home_score" or label_name == &"away_score":
			font_px = tuning.scoreboard_score_font_size
		elif label_name == &"home_style" or label_name == &"away_style":
			font_px = tuning.scoreboard_style_font_size
		elif _details.is_ancestor_of(_labels[label_name]):
			font_px = tuning.scoreboard_detail_font_size
		_labels[label_name].add_theme_font_size_override(&"font_size", maxi(1, roundi(font_px * k)))
		_labels[label_name].add_theme_constant_override(&"outline_size", roundi(tuning.text_outline_px * k))
	for badge in _badges:
		badge.apply_size(tuning.scoreboard_logo_px * k, roundi(tuning.text_outline_px * k * 0.5))
	for panel: PanelContainer in [_bar, _details]:
		var box := panel.get_theme_stylebox(&"panel") as StyleBoxFlat
		box.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k
	for row in [_bar.get_node(^"BarRow"), _details.get_node(^"DetailsRow")]:
		(row as HBoxContainer).add_theme_constant_override(&"separation", roundi(tuning.label_gap_px * k))
	_stack.add_theme_constant_override(&"separation", roundi(tuning.label_gap_px * k * 0.3))
	# Top center, growing both ways; each panel keeps its own width.
	_stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_stack.offset_top = margin
	_stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_details.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _panel(panel_name: StringName) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = panel_name
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color
	p.add_theme_stylebox_override(&"panel", box)
	_stack.add_child(p)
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
