# Downs, first-down lines, possession and scoring from
# docs/gdd/03-rules-of-the-game.md and docs/decisions/0011-first-down-systems.md.
#
# How a play is judged: at the whistle, whatever ended the play (tackle, wall
# pin, score, incomplete pass) spots the ball with Events.match_ball_spotted.
# The rules then score it, move the downs and possession, and ask the
# MatchStateMachine for the outcome with Events.match_play_outcome_decided. When
# the next normal play call starts, they announce the new down and distance with
# Events.match_downs_changed.
#
# Yards are always counted from the goal line of the team with the ball at the
# snap (the offense): 0 is its own goal line and ArenaData.field_length_yd the
# goal line it attacks. A spot at or past either goal line is in that end zone.
#
# - Drives: the first drive goes to first_offense at RulesConfig.drive_start_yd,
#   the second half's first drive to the other team, and after a touchdown and
#   its try the team scored on gets the ball there too.
# - First downs: with fixed lines (capsule) the line to gain is the next painted
#   line past the ball; passing two lines on one play skips ahead. Without them
#   (11v11) it is first_down_distance_yd past the spot of the new 1st down,
#   rounded to the whole yard (the line of scrimmage). Past
#   the last line, or closer than that to the goal, the goal line is the target.
# - Downs: fail to reach the line in downs_per_series and the other team takes
#   over at the spot (reported as a TURNOVER).
# - Touchdown: the ball carried into the end zone it attacks. A takeaway
#   returned into the offense's end zone is a touchdown for the defense. The
#   scoring team runs the try (the next play).
# - Tries: the try is a normal play marked is_try. choose_try() picks run (the
#   default) or pass; it puts the ball at RulesConfig.run_try_spot_yd or
#   pass_try_spot_yd from the goal line (get_spot_yd). A run try scores 1 when
#   the carrier crosses the goal line. A pass try scores 2 only if a forward
#   pass was completed first (report_forward_pass_completed, from the ball's
#   `caught`); yards after the catch and laterals count. A takeaway returned to
#   the other end zone scores 2 for the defense on either try. A failed try
#   ends there, the team scored on starts at RulesConfig.drive_start_yd.
# - Safety: a carrier downed in his own end zone. The other team scores, then
#   starts a drive at RulesConfig.safety_restart_yd. Reported as a TURNOVER.
#   A defender downed in his own end zone after a takeaway is a touchback, not a
#   safety: no points, and his team starts at RulesConfig.drive_start_yd
#   (docs/decisions/0012).
#
# - Game length modes (issue #123, GDD 03): the numbers come from RulesConfig and
#   the player's options from apply_settings().
#   - First to X: the game ends the moment a team reaches first_to_points, even
#     on a touchdown (no try); no game clock. Overtime never happens.
#   - Mercy rule (off by default): after the quarter mercy_after_quarter, the
#     game ends at a whistle when a team leads by mercy_lead_points or more. A
#     touchdown's try is played first. Not in overtime.
#   - Overtime: a tie when regulation ends. Turns alternate between the teams,
#     the first going to the team that did not open the game. Each turn starts at
#     overtime_spot_yd from the goal line the team attacks, with a fresh set of
#     downs, and ends when the ball changes hands (turnover, failed downs,
#     safety, touchback) or after the try that follows its touchdown. A
#     defensive touchdown and its try end the round, counting as both turns.
#     When both teams have had a turn and the score differs, the game is over;
#     tied, another round starts. No game clock, the play clock still runs.
class_name MatchRules
extends Node

const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_RULES := "res://data/rules/default_rules.tres"
const DEFAULT_ARENA := "res://data/arenas/capsule_7v7.tres"
const Phase := MatchStateMachine.Phase
const Outcome := MatchStateMachine.Outcome

## Which try the scoring team runs.
enum TryKind { RUN, PASS }

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own. Set it before the rules enter the tree.
var events: EventsBus = null
## The numbers to use. Null loads data/rules/default_rules.tres.
var rules: RulesConfig = null
## The field, with its first-down system. Null loads the capsule arena.
var arena: ArenaData = null
## The team (0 or 1) with the first drive of the game. The other team gets the
## first drive of the second half. Set it before the match starts.
var first_offense := 0
## When true (Practice / Mini-Games), downs never turn over, possession stays on
## _offense, and each play resets to fixed_spot_yd (if > 0) or drive_start_yd.
var infinite_downs := false
var fixed_spot_yd := -1.0

var _score: MatchScore
var _offense := 0
var _down := 1
var _spot := 0.0
var _line_to_gain := 0.0
var _phase: int = Phase.NONE
var _is_try := false
var _try_kind: int = TryKind.RUN
## A forward pass was completed on this play (a pass try needs one).
var _pass_completed := false
## The ball was already spotted at this whistle.
var _spotted := false
var _connected_bus: EventsBus = null

## How the game ends (RulesConfig.GameLength) and its options. Start from the
## rules' defaults; apply_settings() or a test can change them before the match.
var game_length: int = RulesConfig.GameLength.TIMED
var first_to_points := 0
var mercy_enabled := false

var _game_over := false
## Regulation ended tied: overtime starts at the next PLAY_CALL.
var _overtime_pending := false
var _in_overtime := false
## Turns finished in overtime, and the team with the first turn.
var _ot_turns_done := 0
var _ot_first := 0
## A defensive touchdown (and its try) is being played in overtime.
var _ot_defensive_td := false


func _enter_tree() -> void:
	if rules == null:
		rules = load(DEFAULT_RULES) as RulesConfig
	if arena == null:
		arena = load(DEFAULT_ARENA) as ArenaData
	_score = MatchScore.new(rules)
	game_length = rules.game_length
	first_to_points = rules.first_to_points
	mercy_enabled = rules.mercy_rule_enabled
	_connected_bus = _bus()
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_ball_spotted.connect(spot_ball)


func _exit_tree() -> void:
	if is_instance_valid(_connected_bus):
		if _connected_bus.match_phase_changed.is_connected(_on_phase_changed):
			_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		if _connected_bus.match_ball_spotted.is_connected(spot_ball):
			_connected_bus.match_ball_spotted.disconnect(spot_ball)
	_connected_bus = null


## The team (0 or 1) with the ball, or running the try.
func get_offense() -> int:
	return _offense


## The down of the next normal play, from 1 to downs_per_series.
func get_down() -> int:
	return _down


## Where the ball is, in yards from the offense's own goal line.
func get_spot_yd() -> float:
	return _spot


## The line to gain, in yards from the offense's own goal line. Equal to the
## field length when the goal line is the target.
func get_line_to_gain_yd() -> float:
	return _line_to_gain


## Spots the ball for Practice / Mini-Game mode without advancing downs.
func set_practice_spot(offense_team: int, spot_yd: float) -> void:
	var clamped := clampf(spot_yd, 1.0, arena.field_length_yd - 1.0)
	fixed_spot_yd = clamped
	_new_series(offense_team, clamped)
	_bus().match_downs_changed.emit(_offense, _down, _spot, _line_to_gain)


func get_yards_to_go() -> float:
	return _line_to_gain - _spot


## The try being played: a TryKind. Only meaningful while is_try.
func get_try_kind() -> int:
	return _try_kind


## Picks the try for the try play now being called (the run try until chosen).
## Moves the ball to that try's spot. Returns false, and changes nothing, when
## it isn't PLAY_CALL of a try or the kind is unknown.
func choose_try(kind: int) -> bool:
	if _phase != Phase.PLAY_CALL or not _is_try or not TryKind.values().has(kind):
		return false
	_set_try_spot(kind)
	return true


## A forward pass was completed this play (Ball.caught). Counts toward a pass
## try. Cleared at the next snap.
func report_forward_pass_completed() -> void:
	_pass_completed = true


## Takes the player's game length options from the GameSettings node
## (gameplay/game_length, first_to_points, mercy_rule). Missing keys keep the
## rules' defaults.
func apply_settings(settings: Node) -> void:
	if settings == null:
		return
	if settings.has_setting(&"gameplay", &"game_length"):
		var mode := str(settings.get_value(&"gameplay", &"game_length"))
		game_length = RulesConfig.GameLength.FIRST_TO if mode == "first_to" else RulesConfig.GameLength.TIMED
	if settings.has_setting(&"gameplay", &"first_to_points"):
		first_to_points = int(settings.get_value(&"gameplay", &"first_to_points"))
	if settings.has_setting(&"gameplay", &"mercy_rule"):
		mercy_enabled = bool(settings.get_value(&"gameplay", &"mercy_rule"))


## The game is over by the rules (a "First to X" target or an overtime result).
## The period ends (clock, mercy rule, tie) go through decide_period_end().
func is_game_over() -> bool:
	return _game_over


func is_overtime() -> bool:
	return _in_overtime


## No game clock: "First to X", and overtime.
func is_untimed() -> bool:
	return game_length == RulesConfig.GameLength.FIRST_TO or _in_overtime or _overtime_pending


## What ends at this whistle, given what the clock said (a MatchClock.PeriodEnd)
## and the quarter just played. Applies the mercy rule, and sends a tie at the end
## of regulation to overtime (as a QUARTER end: the next play call is the first
## overtime turn). try_next is true when a touchdown's try comes next, which
## postpones the mercy rule and the tie check to the try's whistle.
func decide_period_end(period_end: int, quarter: int, try_next: bool) -> int:
	if _game_over:
		return MatchClock.PeriodEnd.GAME
	if _in_overtime or try_next or game_length == RulesConfig.GameLength.FIRST_TO:
		return period_end
	var lead := absi(get_score(0) - get_score(1))
	if mercy_enabled and lead >= rules.mercy_lead_points and rules.mercy_lead_points > 0 \
			and quarter >= rules.mercy_after_quarter \
			and (quarter > rules.mercy_after_quarter or period_end != MatchClock.PeriodEnd.NONE):
		_game_over = true
		return MatchClock.PeriodEnd.GAME
	if period_end == MatchClock.PeriodEnd.GAME and lead == 0:
		_overtime_pending = true
		return MatchClock.PeriodEnd.QUARTER
	return period_end


## A team's points. 0 for an unknown team.
func get_score(team: int) -> int:
	return _score.get_points(team) if _score != null else 0


## Judges the play just whistled. Also runs on Events.match_ball_spotted.
## spot_yd is where the ball died, from the offense's own goal line;
## defense_has_ball is true when the defense ended the play holding it (an
## interception or a recovered fumble). Only once per whistle, in WHISTLE.
## Returns false, and changes nothing, otherwise.
func spot_ball(spot_yd: float, defense_has_ball: bool) -> bool:
	if _phase != Phase.WHISTLE or _spotted:
		push_warning("MatchRules: ball spotted outside a whistle or twice; ignored")
		return false
	_spotted = true
	var outcome: int
	if _is_try:
		outcome = _judge_try(spot_yd, defense_has_ball)
	else:
		outcome = _judge_play(spot_yd, defense_has_ball)
	_bus().match_play_outcome_decided.emit(outcome)
	return true


func _judge_play(spot_yd: float, defense_has_ball: bool) -> int:
	var goal := arena.field_length_yd
	if infinite_downs:
		var reset_yd := fixed_spot_yd if fixed_spot_yd > 0.0 else rules.drive_start_yd
		if not defense_has_ball and spot_yd >= goal:
			_add_score(_offense, MatchScore.Kind.TOUCHDOWN)
			_new_series(_offense, reset_yd)
			return Outcome.TOUCHDOWN
		_new_series(_offense, reset_yd)
		return Outcome.NORMAL
	var defense := 1 - _offense
	if defense_has_ball:
		if spot_yd <= 0.0:
			_ot_defensive_td = _in_overtime
			_add_score(defense, MatchScore.Kind.TOUCHDOWN)
			_begin_try(defense)
			return Outcome.TOUCHDOWN
		if spot_yd >= goal:
			# Downed in his own end zone after the takeaway: a touchback, no
			# points; the defense starts a drive like any other.
			_end_drive(defense, rules.drive_start_yd)
			return Outcome.TURNOVER
		_end_drive(defense, goal - spot_yd)
		return Outcome.TURNOVER
	if spot_yd >= goal:
		_add_score(_offense, MatchScore.Kind.TOUCHDOWN)
		_begin_try(_offense)
		return Outcome.TOUCHDOWN
	if spot_yd <= 0.0:
		_add_score(defense, MatchScore.Kind.SAFETY)
		_end_drive(defense, rules.safety_restart_yd)
		return Outcome.TURNOVER
	if spot_yd >= _line_to_gain:
		_new_series(_offense, spot_yd)
		return Outcome.NORMAL
	_down += 1
	_spot = spot_yd
	if _down > rules.downs_per_series:
		_end_drive(defense, goal - spot_yd)
		return Outcome.TURNOVER
	return Outcome.NORMAL


## Scores the try, then gives the team that was scored on the next drive.
## A takeaway returned to the other end zone scores for the defense on either
## try; otherwise the try team scores by crossing the goal line (a pass try also
## needs a completed forward pass).
func _judge_try(spot_yd: float, defense_has_ball: bool) -> int:
	var scorer := -1
	var kind := MatchScore.Kind.TRY_RUN
	if defense_has_ball:
		if spot_yd <= 0.0:
			scorer = 1 - _offense
			kind = MatchScore.Kind.TRY_RETURN
	elif spot_yd >= arena.field_length_yd:
		if _try_kind == TryKind.RUN:
			scorer = _offense
		elif _pass_completed:
			scorer = _offense
			kind = MatchScore.Kind.TRY_PASS
	var outcome: int = Outcome.TOUCHDOWN if scorer >= 0 else (Outcome.TURNOVER if defense_has_ball else Outcome.NORMAL)
	if scorer >= 0:
		_add_score(scorer, kind)
	_end_drive(1 - _offense, rules.drive_start_yd)
	return outcome


## A drive ends and team gets the ball at spot_yd. In overtime this ends a turn
## instead (see _end_overtime_turn).
func _end_drive(team: int, spot_yd: float) -> void:
	if _in_overtime:
		_end_overtime_turn()
	else:
		_new_series(team, spot_yd)


func _end_overtime_turn() -> void:
	_ot_turns_done += 1
	if _ot_defensive_td:
		# The defense scored on the other team's turn: the round is done.
		_ot_defensive_td = false
		_ot_turns_done += _ot_turns_done % 2
	if _ot_turns_done % 2 == 0 and get_score(0) != get_score(1):
		_game_over = true
		return
	var team := _ot_first if _ot_turns_done % 2 == 0 else 1 - _ot_first
	_new_series(team, arena.field_length_yd - rules.overtime_spot_yd)


func _begin_overtime() -> void:
	_overtime_pending = false
	_in_overtime = true
	_ot_turns_done = 0
	_ot_defensive_td = false
	_ot_first = 1 - first_offense
	_new_series(_ot_first, arena.field_length_yd - rules.overtime_spot_yd)


func _begin_try(team: int) -> void:
	_offense = team
	_down = 1
	_line_to_gain = arena.field_length_yd
	_set_try_spot(TryKind.RUN)


func _set_try_spot(kind: int) -> void:
	_try_kind = kind
	var from_goal := rules.run_try_spot_yd if kind == TryKind.RUN else rules.pass_try_spot_yd
	_spot = arena.field_length_yd - from_goal


## A fresh set of downs for team, with the ball at spot_yd from its own goal line.
## Without fixed lines (11v11) the ball goes on the nearest whole yard, which is
## the line of scrimmage, kept off both goal lines (docs/decisions/0011).
func _new_series(team: int, spot_yd: float) -> void:
	_offense = team
	_down = 1
	if not arena.uses_fixed_lines():
		spot_yd = clampf(roundf(spot_yd), 1.0, arena.field_length_yd - 1.0)
	_spot = spot_yd
	_line_to_gain = _line_to_gain_from(spot_yd)


func _line_to_gain_from(spot_yd: float) -> float:
	var goal := arena.field_length_yd
	if not arena.uses_fixed_lines():
		return minf(spot_yd + arena.first_down_distance_yd, goal)
	for line: float in arena.first_down_lines_yd:
		if line > spot_yd:
			return line
	return goal


func _add_score(team: int, kind: int) -> void:
	var points := _score.add(team, kind)
	_bus().match_scored.emit(team, kind, points, _score.get_points(0), _score.get_points(1))
	if game_length == RulesConfig.GameLength.FIRST_TO and _score.get_points(team) >= first_to_points:
		_game_over = true


func _on_phase_changed(phase: int, previous: int, is_try: bool) -> void:
	_phase = phase
	_is_try = is_try
	match phase:
		Phase.PRE_SNAP:
			_pass_completed = false
		Phase.WHISTLE:
			_spotted = false
		Phase.PLAY_CALL:
			if previous == Phase.NONE:
				_score.reset()
				_game_over = false
				_overtime_pending = false
				_in_overtime = false
				var start_yd := fixed_spot_yd if fixed_spot_yd > 0.0 else rules.drive_start_yd
				_new_series(first_offense, start_yd)
			elif _overtime_pending:
				_begin_overtime()
			elif previous == Phase.HALF_END:
				_new_series(1 - first_offense, rules.drive_start_yd)
			if not is_try:
				_bus().match_downs_changed.emit(_offense, _down, _spot, _line_to_gain)


func _bus() -> EventsBus:
	if events != null:
		return events
	return get_node("/root/Events") as EventsBus
