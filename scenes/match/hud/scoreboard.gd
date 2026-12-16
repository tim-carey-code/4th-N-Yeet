# The scoreboard (issue #27, docs/gdd/11; redesigned in #528, Molten Steel in #796):
# a score bug across the top made of three steel plates, each team's logo and score
# on a plate with its team colour as a stripe under it, and the quarter, game clock
# and down and distance on the middle plate. Between plays a details plate under it
# adds the ball spot, the molten play clock (hotter under play_clock_warning_sec)
# and the timeouts. Look: art bible section 6, assets/ui/theme/README.md.
# - Clocks, quarter and timeouts come from an injected MatchClock (#30).
# - Phases come from Events.match_phase_changed.
# - Scores and downs come from the rules (#22): Events.match_scored and
#   Events.match_downs_changed call on_scored() and on_downs_changed().
# - On a try there is no down: the bar shows TRY instead of down and spot.
# - Each team's style total (#545) comes from Events.yeet_meter_awarded, shown under its
#   score once it has any, the same number the style ticker shows for the human's team.
# - Team logos come from the two TeamUniforms given to set_teams().
# - During live play (#790, LiveHudTuning.compact_phases) the board shrinks to a small
#   score bug top left (scores, quarter, clock, down and distance only); the details
#   plate and the style totals come back with the full board between plays.
# Every word goes through the hud translation table.
class_name Scoreboard
extends Control

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")
## The field, for ball-spot text (own / opp / midfield) and "& Goal".
@export var arena: ArenaData = preload("res://data/arenas/capsule_7v7.tres")
## The style ticker's tuning, for the points shown per meter point (#545).
@export var style_tuning: StyleTickerTuning = preload("res://data/ui/style_ticker_tuning.tres")
## When the board shrinks to the live score bug, and how small it gets (#790).
@export var live_tuning: LiveHudTuning = preload("res://data/ui/live_hud_tuning.tres")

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
var _bar: HBoxContainer
var _details: PanelContainer
var _plates: Array[PanelContainer] = []
var _badges: Array[TeamBadge] = []
var _teams: Array[TeamUniforms] = []
var _compact := false
var _screen_h := HudTuning.REFERENCE_HEIGHT_PX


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
	for problem in live_tuning.validate():
		push_error("live_hud_tuning: %s" % problem)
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
		style_label.visible = model.style_points[team] > 0.0 and not _compact
	_put(&"quarter", quarter)
	_put(&"game_clock", HudFormat.clock_text(model.game_clock_sec))
	_put(&"play_clock_title", tr(&"HUD_PLAY_CLOCK"))
	_put(&"play_clock", HudFormat.play_clock_text(model.play_clock_sec))
	# The play clock only runs while picking a play and on the line.
	var running := _phase == MatchStateMachine.Phase.PLAY_CALL or _phase == MatchStateMachine.Phase.PRE_SNAP
	var warn := running and model.play_clock_sec <= tuning.play_clock_warning_sec
	var pc := get_label(&"play_clock")
	pc.add_theme_color_override(&"font_color", tuning.warning_color if warn else tuning.play_clock_color)
	# Under the warning time the clock glows: a molten halo around the digits.
	pc.add_theme_color_override(&"font_shadow_color",
		Color(tuning.play_clock_color, 0.8) if warn else Color(0, 0, 0, 0))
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
	_details.visible = started and not _compact


func _on_phase_changed(phase: int, _previous: int, is_try: bool) -> void:
	_phase = phase
	_is_try = is_try
	_set_compact(live_tuning.is_compact(phase))
	refresh()


## True while the board is the small live score bug (#790).
func is_compact() -> bool:
	return _compact


## Where the score bug's plates are on screen, for the thin Yeet bar under it (#790).
func get_bug_rect() -> Rect2:
	return _bar.get_global_rect() if _bar != null else Rect2()


func _set_compact(on: bool) -> void:
	if on == _compact:
		return
	_compact = on
	refresh()
	apply_sizes(_screen_h)
	# The bug drops in from a little bigger and see-through, so the switch reads as a move.
	if is_inside_tree() and live_tuning.transition_s > 0.0:
		_stack.pivot_offset = Vector2(0.0, 0.0) if on else Vector2(_stack.size.x * 0.5, 0.0)
		_stack.scale = Vector2.ONE * 1.12
		_stack.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_stack, ^"scale", Vector2.ONE, live_tuning.transition_s) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_stack, ^"modulate:a", 1.0, live_tuning.transition_s * 0.6)


func _on_timeout_used(team: int, timeouts_left: int) -> void:
	model.set_timeouts(team, timeouts_left)


func _build() -> void:
	# A centered stack: the score bug on top, the details plate under it between plays.
	_stack = VBoxContainer.new()
	_stack.name = &"Stack"
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_stack)
	_bar = HBoxContainer.new()
	_bar.name = &"Bar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_stack.add_child(_bar)
	_badges.clear()
	_plates.clear()
	var home_badge := _badge(&"HomeBadge", &"HUD_HOME")
	var away_badge := _badge(&"AwayBadge", &"HUD_AWAY")
	_badges.append(home_badge)
	_badges.append(away_badge)
	# Home plate: logo then score; away plate: score then logo, so the scores face in.
	var home_row := _plate_row(&"HomePlate", &"HomeRow", MoltenSteel.team_plate_style(Color(0, 0, 0, 0)))
	home_row.add_child(home_badge)
	home_row.add_child(_score_column(&"HomeScoreCol", &"home_score", &"home_style"))
	var bar_row := _plate_row(&"Center", &"BarRow", MoltenSteel.panel_style(false))
	bar_row.add_child(_label(&"quarter", MoltenSteel.SCORE))
	bar_row.add_child(_label(&"game_clock", MoltenSteel.SCORE))
	bar_row.add_child(_label(&"down_distance", MoltenSteel.SCORE, tuning.down_color))
	var away_row := _plate_row(&"AwayPlate", &"AwayRow", MoltenSteel.team_plate_style(Color(0, 0, 0, 0)))
	away_row.add_child(_score_column(&"AwayScoreCol", &"away_score", &"away_style"))
	away_row.add_child(away_badge)
	_details = PanelContainer.new()
	_details.name = &"Details"
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details.add_theme_stylebox_override(&"panel", MoltenSteel.panel_style(true))
	_stack.add_child(_details)
	var details_row := HBoxContainer.new()
	details_row.name = &"DetailsRow"
	details_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_details.add_child(details_row)
	details_row.add_child(_label(&"ball_on", MoltenSteel.PROMPT, tuning.detail_color))
	details_row.add_child(_label(&"play_clock_title", MoltenSteel.PROMPT, tuning.detail_color))
	details_row.add_child(_label(&"play_clock", MoltenSteel.SCORE, tuning.play_clock_color))
	details_row.add_child(_label(&"timeouts", MoltenSteel.PROMPT, tuning.detail_color))
	_apply_teams()


## A steel plate in the score bug holding one row; returns the row.
func _plate_row(plate_name: StringName, row_name: StringName, style: SteelPlateStyle) -> HBoxContainer:
	var plate := PanelContainer.new()
	plate.name = plate_name
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override(&"panel", style)
	_bar.add_child(plate)
	_plates.append(plate)
	var row := HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.add_child(row)
	return row


## The plate of a team (0 home, 1 visitor), for tests and restyling.
func get_team_plate(team: int) -> PanelContainer:
	if _plates.size() < 3 or team < 0 or team > 1:
		return null
	return _plates[0] if team == 0 else _plates[2]


## A score with the team's style total under it (#545).
func _score_column(col_name: StringName, score_name: StringName, style_name: StringName) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = col_name
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override(&"separation", 0)
	var score := _label(score_name, MoltenSteel.SCORE)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(score)
	var style := _label(style_name, MoltenSteel.PROMPT, style_tuning.total_color)
	style.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	# Each team plate carries its team colour (the home kit's bright secondary, since the
	# primary is the dark body colour) as a stripe under it (art bible section 6).
	for i in mini(_badges.size(), 2):
		var plate := get_team_plate(i)
		if plate == null:
			continue
		var style := plate.get_theme_stylebox(&"panel") as SteelPlateStyle
		var t: TeamUniforms = _teams[i] if i < _teams.size() else null
		style.stripe_color = t.home.secondary if t != null and t.home != null else tuning.stripe_fallback_colors[i]


## The stripe colour under a team's plate.
func team_stripe_color(team: int) -> Color:
	return (get_team_plate(team).get_theme_stylebox(&"panel") as SteelPlateStyle).stripe_color


func _on_viewport_resized() -> void:
	apply_sizes(get_viewport_rect().size.y)


## Sizes everything for a window this many pixels high (720 p is 1:1).
func apply_sizes(screen_height: float) -> void:
	_screen_h = screen_height
	var k := screen_height / HudTuning.REFERENCE_HEIGHT_PX
	if _compact:
		k *= live_tuning.bug_scale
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
		_labels[label_name].add_theme_constant_override(&"outline_size", roundi(tuning.text_outline_px * k * 0.5))
		_labels[label_name].add_theme_constant_override(&"shadow_outline_size", roundi(tuning.text_outline_px * k * 1.5))
	for badge in _badges:
		badge.apply_size(tuning.scoreboard_logo_px * k, roundi(tuning.text_outline_px * k * 0.5))
	var boxes: Array[SteelPlateStyle] = [_details.get_theme_stylebox(&"panel") as SteelPlateStyle]
	for plate in _plates:
		boxes.append(plate.get_theme_stylebox(&"panel") as SteelPlateStyle)
	for box in boxes:
		box.set_corner_radius_all(roundi(tuning.panel_corner_px * k))
		box.stripe_px = tuning.team_stripe_px * k if box.stripe_px > 0.0 else 0.0
		box.content_margin_left = tuning.panel_padding_px.x * k
		box.content_margin_right = tuning.panel_padding_px.x * k
		box.content_margin_top = tuning.panel_padding_px.y * k
		box.content_margin_bottom = tuning.panel_padding_px.y * k + box.stripe_px
	for plate in _plates:
		(plate.get_child(0) as HBoxContainer).add_theme_constant_override(&"separation", roundi(tuning.label_gap_px * k))
	(_details.get_node(^"DetailsRow") as HBoxContainer).add_theme_constant_override(&"separation", roundi(tuning.label_gap_px * k))
	_bar.add_theme_constant_override(&"separation", roundi(tuning.plate_gap_px * k))
	_stack.add_theme_constant_override(&"separation", roundi(tuning.label_gap_px * k * 0.3))
	if _compact:
		# Live play: a small bug in the top left corner, out of the way of the field.
		_stack.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
		_stack.offset_left = margin
		_stack.offset_top = margin
		_stack.grow_horizontal = Control.GROW_DIRECTION_END
		_stack.reset_size()
		return
	# Top center, growing both ways; each panel keeps its own width.
	_stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_stack.offset_top = margin
	_stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_details.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## A label on the board: a theme variation (MoltenSteel.SCORE for numbers, PROMPT for
## small words) and, when given, its own colour.
func _label(label_name: StringName, variation: StringName = MoltenSteel.SCORE,
		color: Color = Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.name = String(label_name)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # text is translated in refresh()
	l.theme_type_variation = variation
	if color.a > 0.0:
		l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_labels[label_name] = l
	return l


func _put(label_name: StringName, text: String) -> void:
	_labels[label_name].text = text
