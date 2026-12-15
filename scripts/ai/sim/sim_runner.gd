# Plays N full AI-vs-AI games headless and collects a SimResult (issue #26,
# docs/gdd/07). The match is the real one, on a private Events bus:
# MatchStateMachine (phases, tries, quarter ends), MatchRules (downs, spots,
# scoring, possession) and MatchClock (driven by each play's length). Each team
# has a CoachAI (#78) that calls its plays; every play runs through
# AIPlayHarness (#24 offense vs #25 defense), and the runner spots the ball for
# the rules at the whistle. Everything comes from SimConfig data, and every
# game and play gets its own seed from SimConfig.seed_value, so a run repeats.
#
# Command line: scenes/tools/ai_sim.tscn (see scripts/ai/sim/ai_sim_main.gd).
class_name SimRunner
extends Node

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

var config: SimConfig
var result: SimResult

var _bus: Node
var _msm: MatchStateMachine
var _rules: MatchRules
var _clock: MatchClock
var _coaches: Array[CoachAI] = []
var _rng := RandomNumberGenerator.new()
var _offense_plays: Array[Play] = []
var _defense_plays: Array[Play] = []
var _last_outcome: int = -1
## The Yeet Meter for this game (#789), or null when config.yeet_tuning is.
var _yeet: YeetMeter = null
var _yeet_cash_ins := 0
var _yeet_clashes := 0


## Plays config.games games. Returns null (and pushes errors) on bad config.
func run(p_config: SimConfig) -> SimResult:
	config = p_config
	var problems := config.validate() if config != null else PackedStringArray(["no config"])
	if not problems.is_empty():
		for p in problems:
			push_error("SimRunner: %s" % p)
		return null
	_offense_plays = config.get_offense_plays()
	_defense_plays = config.get_defense_plays()
	result = SimResult.new()
	for p in _offense_plays:
		result.offense_playbook.append(p.display_name)
	for p in _defense_plays:
		result.defense_playbook.append(p.display_name)
	result.config_name = config.display_name
	result.seed_value = config.seed_value
	result.games_requested = config.games
	var master := RandomNumberGenerator.new()
	master.seed = config.seed_value
	for g in config.games:
		play_game(g, master.randi())
	return result


## One full game. Team (g % 2) gets the first drive, so both sides start half
## the games.
func play_game(game_index: int, game_seed: int) -> void:
	_build_match(game_index % 2)
	_rng.seed = game_seed
	_coaches = [CoachAI.new(config.coach_tuning), CoachAI.new(config.coach_tuning)]
	_yeet = null
	_yeet_cash_ins = 0
	_yeet_clashes = 0
	if config.yeet_tuning != null:
		_yeet = YeetMeter.new(config.yeet_tuning)
		_yeet.activated.connect(func(_t: int) -> void: _yeet_cash_ins += 1)
		_yeet.clashed.connect(func(_t: int) -> void: _yeet_clashes += 1)
	_msm.start_match()
	var plays := 0
	var stuck := false
	while _msm.get_phase() != Phase.GAME_END:
		match _msm.get_phase():
			Phase.QUARTER_END, Phase.HALF_END:
				_msm.continue_match()
			Phase.PLAY_CALL:
				if plays >= config.max_plays_per_game:
					stuck = true
					break
				_play_one(game_index)
				plays += 1
			_:
				stuck = true
				break
	if stuck:
		result.add_issue("game %d (seed %d) stopped after %d plays in phase %s" % [
			game_index, game_seed, plays, Phase.keys()[_msm.get_phase()]])
	result.add_game({"game": game_index, "seed": game_seed, "score_0": _rules.get_score(0),
		"score_1": _rules.get_score(1), "plays": plays, "stuck": stuck,
		"overtime": _rules.is_overtime(), "yeet_cash_ins": _yeet_cash_ins,
		"yeet_clashes": _yeet_clashes})
	_free_match()


## Where the ball goes for the rules after a play, in yards from the offense's
## own goal line: [spot_yd, defense_has_ball]. los_spot is where it was snapped.
static func spot_after(h: AIPlayHarness, los_spot: float, attack_dir: int, field_length: float) -> Array:
	match h.result:
		AIPlayHarness.Result.TACKLED:
			return [los_spot + h.yards_gained, false]
		AIPlayHarness.Result.SAFETY:
			# The harness called it in the end zone; keep float error from moving
			# it back onto the field.
			return [minf(los_spot + h.yards_gained, 0.0), false]
		AIPlayHarness.Result.TOUCHDOWN:
			return [field_length, false]
		AIPlayHarness.Result.INTERCEPTED:
			return [_to_spot(h.offense.ball_landing_yd.y, attack_dir, field_length), true]
		AIPlayHarness.Result.TIMEOUT:
			var role := h.offense.ball_carrier_role
			if role != &"" and h.offense.brains.has(role):
				return [_to_spot(h.offense.brains[role].position_yd.y, attack_dir, field_length), false]
	# Incomplete, throw-away, or a dead ball with nobody carrying: back to the line.
	return [los_spot, false]


## A forward pass was caught: the ball landed and an offensive player other
## than the QB has it (the harness's stand-in for Ball.caught).
static func pass_completed(h: AIPlayHarness) -> bool:
	var o := h.offense
	var qb_role: StringName = o.qb.role if o.qb != null else &""
	return o.ball_target_role != &"" and not o.ball_in_flight \
		and o.ball_carrier_role != &"" and o.ball_carrier_role != qb_role


## Field y (yards) as yards from the offense's own goal line.
static func _to_spot(field_y: float, attack_dir: int, field_length: float) -> float:
	return field_y if attack_dir == 1 else field_length - field_y


func _play_one(game_index: int) -> void:
	var arena := config.arena
	var length := arena.field_length_yd
	var offense := _rules.get_offense()
	var defense := 1 - offense
	var is_try := _msm.is_try()
	var points_before := [_rules.get_score(offense), _rules.get_score(defense)]
	var sit := CoachSituation.new()
	sit.score_diff = _rules.get_score(offense) - _rules.get_score(defense)
	sit.time_remaining_s = _clock.get_game_clock_sec()
	sit.quarter = _clock.get_quarter()
	sit.is_try = is_try
	sit.yeet_mode_active = _yeet != null and _yeet.is_active(offense)
	var wants_pass := false
	if is_try:
		# The rules own the try: choose_try() puts the ball on the run or pass
		# try spot (RulesConfig), and only a pass try can score 2.
		wants_pass = _coaches[offense].pick_try_type(sit, _rng) == CoachAI.TryChoice.PASS
		_rules.choose_try(MatchRules.TryKind.PASS if wants_pass else MatchRules.TryKind.RUN)
	var spot := _rules.get_spot_yd()
	var line_to_gain := length if is_try else _rules.get_line_to_gain_yd()
	var down := 1 if is_try else _rules.get_down()
	sit.down = down
	sit.yards_to_go = line_to_gain - spot
	sit.yards_to_goal = length - spot
	sit.yards_from_own_goal = spot
	var book := _offense_plays
	if is_try:
		var picked := _offense_plays.filter(func(p: Play) -> bool:
			return (p.category != Play.Category.RUN) == wants_pass)
		if not picked.is_empty():
			book = Array(picked, TYPE_OBJECT, &"Resource", Play)
	var off_play := _coaches[offense].pick_play(book, sit, _rng)
	var def_sit := CoachSituation.new()
	def_sit.down = sit.down
	def_sit.yards_to_go = sit.yards_to_go
	def_sit.yards_to_goal = sit.yards_to_goal
	def_sit.yards_from_own_goal = sit.yards_from_own_goal
	def_sit.score_diff = -sit.score_diff
	def_sit.time_remaining_s = sit.time_remaining_s
	def_sit.quarter = sit.quarter
	def_sit.is_try = is_try
	var def_play := _coaches[defense].pick_play(_defense_plays, def_sit, _rng)
	_coaches[offense].record_opponent_call(def_play)
	_coaches[defense].record_opponent_call(off_play)

	_msm.lock_play_calls()
	# As in MatchYeetMeter: CPU teams cash in as they line up with a full meter.
	if _yeet != null:
		_yeet.set_offense(offense)
		for team in 2:
			_yeet.activate(team)
	var yeet_off := _yeet != null and _yeet.is_active(offense)
	var yeet_def := _yeet != null and _yeet.is_active(defense)
	_msm.snap_ball()
	var dir := 1 if offense == 0 else -1
	var play_seed := _rng.randi()
	var h := AIPlayHarness.new()
	h.offense.must_complete = is_try or down >= config.rules.downs_per_series
	var ok := h.setup(off_play, def_play, arena, config.offense_tuning, config.defense_tuning,
		spot if dir == 1 else length - spot, dir, play_seed)
	if ok:
		h.defense.yeet_offense_active = yeet_off
		h.defense.yeet_defense_active = yeet_def
		h.run(config.step_s, config.max_play_s)
		_clock.advance(h.elapsed_s)
	else:
		result.add_issue("game %d: %s vs %s could not start (seed %d)" % [
			game_index, off_play.display_name, def_play.display_name, play_seed])
	_msm.end_play()
	if ok and pass_completed(h):
		_rules.report_forward_pass_completed()
	var spotted := spot_after(h, spot, dir, length) if ok else [spot, false]
	if ok:
		var is_turnover := bool(spotted[1])
		_coaches[offense].record_own_result(off_play, h.yards_gained, is_turnover)
		_coaches[defense].record_own_result(def_play, -h.yards_gained, is_turnover)
	_last_outcome = -1
	_bus.match_ball_spotted.emit(spotted[0], spotted[1])
	if _yeet != null and ok:
		_feed_yeet(h, offense, defense, bool(spotted[1]))
	if ok and h.result == AIPlayHarness.Result.TIMEOUT:
		result.add_issue("game %d: TIMEOUT, %s vs %s at the %.0f (seed %d)" % [
			game_index, off_play.display_name, def_play.display_name, spot, play_seed])
	var try_kind := ("PASS" if wants_pass else "RUN") if is_try else ""
	_record_play(h if ok else null, off_play, def_play, is_try, down, spot, line_to_gain, spotted, game_index,
		play_seed, try_kind, _rules.get_score(offense) - points_before[0],
		_rules.get_score(defense) - points_before[1])
	if _yeet != null:
		result.plays[-1]["yeet_offense"] = yeet_off
		result.plays[-1]["yeet_defense"] = yeet_def
		# The next snap's offense ends a cash-in whose possession is over, then
		# the play counts toward the play cap (MatchYeetMeter does both).
		_yeet.set_offense(_rules.get_offense())
		_yeet.end_play()


## Fills the meter from what the harness can see (#789). The sim has no style
## moves, wall plays or fumbles, so it fills less than a real match.
func _feed_yeet(h: AIPlayHarness, offense: int, defense: int, takeaway: bool) -> void:
	if h.result == AIPlayHarness.Result.TOUCHDOWN:
		_yeet.add_event(offense, YeetMeter.Event.TOUCHDOWN)
	if h.result == AIPlayHarness.Result.INTERCEPTED or takeaway:
		_yeet.on_turnover(offense)
	if h.result == AIPlayHarness.Result.INTERCEPTED:
		_yeet.add_event(defense, YeetMeter.Event.INTERCEPTION)
	for entry: Array in h.defense.tackle_log:
		var outcome: int = entry[2]
		if outcome == Tackle.Outcome.BIG_HIT:
			_yeet.add_event(defense, YeetMeter.Event.BIG_HIT)
		elif outcome == Tackle.Outcome.BROKEN_TACKLE:
			_yeet.add_event(offense, YeetMeter.Event.MOVE_BEAT_TACKLE)
	var o := h.offense
	var qb_role: StringName = o.qb.role if o.qb != null else &""
	if qb_role != &"" and o.ball_carrier_role == qb_role and o.ball_target_role == &"" \
			and h.result == AIPlayHarness.Result.TACKLED and h.yards_gained < 0.0:
		_yeet.add_event(defense, YeetMeter.Event.SACK)


func _record_play(h: AIPlayHarness, off_play: Play, def_play: Play, is_try: bool, down: int,
		spot: float, line_to_gain: float, spotted: Array, game_index: int, play_seed: int,
		try_kind: String, points: int, defense_points: int) -> void:
	var result_name := "SETUP_FAILED"
	var pass_attempt := false
	var complete := false
	var sack := false
	var yards := 0.0
	if h != null:
		result_name = AIPlayHarness.Result.keys()[h.result]
		var o := h.offense
		var qb_role: StringName = o.qb.role if o.qb != null else &""
		# A throw-away counts as an incomplete attempt, as in real stats.
		pass_attempt = o.ball_target_role != &"" or h.result == AIPlayHarness.Result.THROW_AWAY
		complete = pass_completed(h)
		sack = off_play.category != Play.Category.RUN and not pass_attempt and qb_role != &"" \
			and o.ball_carrier_role == qb_role \
			and h.result in [AIPlayHarness.Result.TACKLED, AIPlayHarness.Result.SAFETY] and h.yards_gained < 0.0
		if not spotted[1]:
			yards = float(spotted[0]) - spot
	var outcome: String = MatchStateMachine.Outcome.keys()[_last_outcome] if _last_outcome >= 0 else "NONE"
	var takeaway: bool = spotted[1]
	var safety := not is_try and not takeaway and float(spotted[0]) <= 0.0
	var turnover_on_downs := not is_try and not takeaway and not safety and outcome == "TURNOVER" \
		and down >= config.rules.downs_per_series
	# A win for the offense: a score, a first down, or success_yards gained on
	# a play that keeps the ball.
	var success: bool = not takeaway and (result_name == "TOUCHDOWN" or (not is_try and not safety
		and not turnover_on_downs and (yards >= config.success_yards or float(spotted[0]) >= line_to_gain)))
	result.add_play({
		"game": game_index,
		"seed": play_seed,
		"is_try": is_try,
		"try_kind": try_kind,
		"points": points,
		"defense_points": defense_points,
		"down": down,
		"spot": snappedf(spot, 0.01),
		"offense_play": off_play.display_name,
		"defense_play": def_play.display_name,
		"pass_play": off_play.category != Play.Category.RUN,
		"result": result_name,
		"outcome": outcome,
		"takeaway": takeaway,
		"safety": safety,
		"turnover_on_downs": turnover_on_downs,
		"yards": snappedf(yards, 0.01),
		"pass_attempt": pass_attempt,
		"complete": complete,
		"sack": sack,
		"success": success,
	})


func _build_match(first_offense: int) -> void:
	_bus = EventsScript.new()
	_bus.match_play_resolved.connect(func(outcome: int, _was_try: bool) -> void: _last_outcome = outcome)
	_clock = MatchClock.new()
	_clock.events = _bus
	_clock.rules = config.rules
	_clock.auto_advance = false
	_rules = MatchRules.new()
	_rules.events = _bus
	_rules.rules = config.rules
	_rules.arena = config.arena
	_rules.first_offense = first_offense
	_msm = MatchStateMachine.new()
	_msm.events = _bus
	_msm.clock = _clock
	# As in scenes/match/match.gd: the rules decide overtime and game over. The
	# player's GameSettings are not applied; the sim plays RulesConfig's defaults.
	_msm.rules = _rules
	add_child(_clock)
	add_child(_rules)
	add_child(_msm)


func _free_match() -> void:
	for n: Node in [_msm, _rules, _clock]:
		remove_child(n)
		n.free()
	_bus.free()
	_msm = null
	_rules = null
	_clock = null
	_bus = null
