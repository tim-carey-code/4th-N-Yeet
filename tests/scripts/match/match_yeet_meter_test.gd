# Tests for scripts/match/match_yeet_meter.gd and the Yeet Meter hooks in Tackle,
# PlayerMovement and BallCatcher (issue #164). Runs on a private Events bus.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")

var _bus: Node
var _node: MatchYeetMeter
var _tackle: Tackle
var _rosters: Array = []
var _signals: Array = []
var _freeable: Array[Node] = []


func before_test() -> void:
	_signals.clear()
	_bus = EventsScript.new()
	_bus.yeet_meter_changed.connect(func(t: int, v: float, a: bool) -> void: _signals.append(["changed", t, v, a]))
	_bus.yeet_meter_activated.connect(func(t: int) -> void: _signals.append(["activated", t]))
	_bus.yeet_meter_ended.connect(func(t: int) -> void: _signals.append(["ended", t]))
	_node = MatchYeetMeter.new()
	_node.events = _bus
	add_child(_node)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.rng.seed = 5
	add_child(_tackle)
	_node.bind_tackle(_tackle)
	_rosters = [[_body(0)], [_body(1)]]
	_node.bind_rosters(_rosters)
	_freeable.append_array([_node, _tackle])


func after_test() -> void:
	for n in _freeable:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_freeable.clear()
	_bus.free()


func _body(team: int) -> PlayerController:
	var body := PLAYER_SCENE.instantiate() as PlayerController
	body.events = _bus
	body.human_controlled = false
	var catcher := BallCatcher.new()
	catcher.team = team
	body.add_child(catcher)
	add_child(body)
	_freeable.append(body)
	return body


func _phase(p: int, previous := Phase.NONE) -> void:
	_bus.match_phase_changed.emit(p, previous, false)


func _fill(team: int) -> void:
	_node.meter.add_points(team, 100.0)


func test_a_touchdown_fills_the_scoring_teams_meter() -> void:
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_touchdown, 0.0001)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_other_scores_do_not_fill_it() -> void:
	_bus.match_scored.emit(0, MatchScore.Kind.SAFETY, 3, 3, 0)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_a_fill_is_announced_on_the_bus() -> void:
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_array(_signals).has_size(1)
	assert_int(_signals[0][1]).is_equal(0)
	assert_float(_signals[0][2]).is_equal_approx(_node.tuning.fill_touchdown / _node.tuning.max_value, 0.0001)
	assert_bool(_signals[0][3]).is_false()


func test_big_hits_fill_the_defenders_team() -> void:
	# The carrier is on team 0, so the hit is team 1's.
	_tackle.carrier_down.emit(_rosters[0][0], Tackle.Outcome.BIG_HIT)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_big_hit, 0.0001)
	_tackle.carrier_down.emit(_rosters[0][0], Tackle.Outcome.WRAP)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_big_hit, 0.0001)


func test_forced_fumbles_fill_the_tacklers_team() -> void:
	_tackle.forced_fumble.emit(_rosters[0][0], _rosters[1][0], Vector3.ZERO)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_forced_fumble, 0.0001)


func test_a_move_that_beats_a_tackler_fills_the_carriers_team() -> void:
	var carrier: PlayerController = _rosters[0][0]
	_beat_tackle(carrier, CarrierMoves.State.JUKE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_move_beat_tackle, 0.0001)
	_beat_tackle(carrier, CarrierMoves.State.HURDLE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_move_beat_tackle + _node.tuning.fill_hurdle_or_truck, 0.0001)
	# A dive is not a move that beats a tackle.
	_beat_tackle(carrier, CarrierMoves.State.DIVE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_move_beat_tackle + _node.tuning.fill_hurdle_or_truck, 0.0001)


func test_a_wall_juke_fills_the_carriers_team_with_style() -> void:
	_tackle.wall_iframes_beat_tackle.emit(_rosters[0][0], _rosters[1][0])
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_wall_juke * _node.tuning.style_fill_multiplier, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


func test_wall_catches_and_interceptions_fill_the_catchers_team() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	ball.wall_caught.emit(_rosters[1][0].get_catcher())
	ball.intercepted.emit(_rosters[0][0].get_catcher())
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_wall_catch, 0.0001)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_interception, 0.0001)


func test_add_sack_fills_the_sackers_team() -> void:
	_node.add_sack(1)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_sack, 0.0001)


func test_a_cpu_team_cashes_in_by_itself_when_lining_up_with_a_full_meter() -> void:
	_fill(0)
	_phase(Phase.PRE_SNAP, Phase.PLAY_CALL)
	assert_bool(_node.meter.is_active(0)).is_true()
	assert_bool(_node.meter.is_active(1)).is_false()
	assert_array(_signals.filter(func(s: Array) -> bool: return s[0] == "activated")).has_size(1)


func test_a_human_team_waits_for_the_button() -> void:
	_node.human_team = 0
	_fill(0)
	_phase(Phase.PRE_SNAP, Phase.PLAY_CALL)
	assert_bool(_node.meter.is_active(0)).is_false()
	assert_bool(_node.meter.is_ready(0)).is_true()


func test_the_boost_reaches_speed_and_hands_and_leaves_with_the_cash_in() -> void:
	var body: PlayerController = _rosters[0][0]
	var other: PlayerController = _rosters[1][0]
	_fill(0)
	_node.meter.activate(0)
	assert_float(body.movement.speed_scale).is_equal_approx(1.08, 0.0001)
	assert_float(body.get_catcher().rating_scale).is_equal_approx(1.08, 0.0001)
	assert_float(other.movement.speed_scale).is_equal(1.0)
	_bus.match_downs_changed.emit(0, 1, 20.0, 30.0)
	_bus.match_downs_changed.emit(1, 1, 20.0, 30.0)
	assert_float(body.movement.speed_scale).is_equal(1.0)
	assert_float(body.get_catcher().rating_scale).is_equal(1.0)
	assert_array(_signals.filter(func(s: Array) -> bool: return s[0] == "ended")).has_size(1)


func test_the_boost_makes_a_player_run_faster() -> void:
	var body: PlayerController = _rosters[0][0]
	var base := body.movement.tuning.top_speed_mps
	body.movement.speed_scale = 1.1
	for i in 120:
		body.movement.step(Vector3.FORWARD, false, 1.0 / 60.0)
	assert_float(body.movement.get_speed()).is_equal_approx(base * 1.1, 0.01)


func test_the_boost_improves_a_catch() -> void:
	var c := BallCatcher.new()
	c.catching = 80
	add_child(c)
	_freeable.append(c)
	assert_float(c.effective_catching()).is_equal(80.0)
	c.rating_scale = 1.1
	assert_float(c.effective_catching()).is_equal_approx(88.0, 0.0001)
	c.catching = 99
	assert_float(c.effective_catching()).is_equal(100.0)


func test_idle_plays_decay_the_meter_through_the_phase_flow() -> void:
	_node.meter.add_points(0, 50.0)
	_phase(Phase.PLAY_CALL, Phase.WHISTLE)
	_phase(Phase.PLAY_CALL, Phase.WHISTLE)
	assert_float(_node.meter.get_value(0)).is_less(50.0)


func test_the_first_play_call_does_not_count_as_a_play() -> void:
	_node.meter.add_points(0, 50.0)
	_phase(Phase.PLAY_CALL, Phase.NONE)
	_phase(Phase.PLAY_CALL, Phase.NONE)
	assert_float(_node.meter.get_value(0)).is_equal(50.0)


# --- Tackle ---

func _live() -> void:
	_phase(Phase.LIVE, Phase.PRE_SNAP)


## A record the meter would receive from the body (#636).
func _record(kind: int, result: int, style := false, combo := 1) -> CarrierMoveRecord:
	return CarrierMoveRecord.new(kind, CarrierMoveRecord.NO_VARIANT, result, style, combo)


## A move that beat a tackle, as a body reports it.
func _beat_tackle(carrier: PlayerController, kind: int, style := false, combo := 1) -> void:
	carrier.move_recorded.emit(_record(kind, CarrierMoveRecord.Result.BEAT_TACKLE, style, combo))


## A taunt that ran its full duration, as a body reports it.
func _completed_taunt(carrier: PlayerController) -> void:
	carrier.move_recorded.emit(_record(CarrierMoves.State.TAUNT, CarrierMoveRecord.Result.COMPLETED, true))


func test_an_active_carrier_shrugs_off_every_one_on_one_tackle() -> void:
	_fill(0)
	_node.meter.activate(0)
	_live()
	var carrier: PlayerController = _rosters[0][0]
	var tackler: PlayerController = _rosters[1][0]
	# A tackle the carrier would lose every time.
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	var first := _tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 8.0),
			tackler, TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 90.0, 90.0))
	assert_int(first).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# Yeet mode (#789): the second, third and later ones bounce off too.
	for i in 3:
		assert_int(_tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 8.0),
				tackler, TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 90.0, 90.0))) \
				.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# A gang tackle still brings him down.
	assert_int(_tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 8.0),
			tackler, TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 90.0, 90.0), Tackle.Attempt.WRAP, 1)) \
			.is_equal(Tackle.Outcome.WRAP)


func test_the_active_team_has_unlimited_turbo_until_the_cash_in_ends() -> void:
	var body: PlayerController = _rosters[0][0]
	_fill(0)
	_node.meter.activate(0)
	assert_bool(body.movement.turbo_unlimited).is_true()
	for i in 600:
		body.movement.step(Vector3.FORWARD, true, 1.0 / 60.0)
	assert_float(body.movement.turbo).is_equal(1.0)
	assert_bool((_rosters[1][0] as PlayerController).movement.turbo_unlimited).is_false()
	_bus.match_downs_changed.emit(0, 1, 20.0, 30.0)
	_bus.match_downs_changed.emit(1, 1, 20.0, 30.0)
	assert_bool(body.movement.turbo_unlimited).is_false()
	for i in 60:
		body.movement.step(Vector3.FORWARD, true, 1.0 / 60.0)
	assert_float(body.movement.turbo).is_less(1.0)


func test_a_cash_in_against_a_hot_team_cancels_both_and_is_announced() -> void:
	var clashes: Array[int] = []
	_bus.yeet_meter_clashed.connect(func(t: int) -> void: clashes.append(t))
	_fill(0)
	_node.meter.activate(0)
	_fill(1)
	assert_bool(_node.meter.activate(1)).is_true()
	assert_bool(_node.meter.is_active(0)).is_false()
	assert_bool(_node.meter.is_active(1)).is_false()
	assert_float(_node.meter.get_value(1)).is_equal(0.0)
	assert_array(clashes).is_equal([1] as Array[int])
	assert_float((_rosters[0][0] as PlayerController).movement.speed_scale).is_equal(1.0)


func test_a_hot_team_does_not_fill_its_meter_during_its_own_yeet_mode() -> void:
	_fill(0)
	_node.meter.activate(0)
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 6, 6)
	assert_float(_node.meter.get_value(1)).is_greater(0.0)


func test_the_active_teams_carrier_breaks_tackles_ten_percent_better() -> void:
	_fill(0)
	_node.meter.activate(0)
	_node.meter.consume_unstoppable(0)
	_live()
	# A contest that reports the carrier rating it was given.
	var seen: Array[float] = []
	var original := _tackle.tuning
	_tackle.tuning = original.duplicate()
	var carrier := TackleParticipant.create(95.0, 8.0, 50.0)
	for i in 3:
		_tackle._down_this_play = false
		_tackle.attempt_tackle(_rosters[0][0], carrier, _rosters[1][0], TackleParticipant.create(95.0, 8.0))
		# The caller's participant keeps its own rating however many defenders try.
		seen.append(carrier.break_tackle)
	assert_array(seen).is_equal([50.0, 50.0, 50.0])


func test_the_boost_is_ten_percent_in_the_contest_not_compounding() -> void:
	_fill(0)
	_node.meter.activate(0)
	_node.meter.consume_unstoppable(0)
	_live()
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.big_hit_fumble_chance = 0.0
	# The rating boost alone: the #789 break-every-tackle rule would hide it.
	_tackle.tuning.yeet_break_every_one_on_one = false
	var plain := TackleParticipant.create(95.0, 8.0, 50.0)
	var rated_55 := TackleParticipant.create(95.0, 8.0, 55.0)
	var tackler := TackleParticipant.create(95.0, 8.0)
	for i in 30:
		# Boosted 50 (used 3 times, as three defenders would) matches a plain 55.
		var boosted: Array[int] = []
		for n in 3:
			_tackle.rng.seed = 100 + i
			_tackle._down_this_play = false
			boosted.append(_tackle.attempt_tackle(_rosters[0][0], plain, _rosters[1][0], tackler))
		_tackle.yeet = null
		_tackle.rng.seed = 100 + i
		_tackle._down_this_play = false
		var expected := _tackle.attempt_tackle(_rosters[0][0], rated_55, _rosters[1][0], tackler)
		_tackle.yeet = _node.meter
		assert_array(boosted).is_equal([expected, expected, expected])


func test_a_team_without_a_cash_in_is_not_changed() -> void:
	_live()
	var carrier := TackleParticipant.create(95.0, 8.0, 50.0)
	_tackle.attempt_tackle(_rosters[0][0], carrier, _rosters[1][0], TackleParticipant.create(95.0, 8.0))
	assert_float(carrier.break_tackle).is_equal(50.0)


func test_an_active_defenders_first_strip_always_works() -> void:
	_fill(1)
	_node.meter.activate(1)
	_live()
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.strip_base_chance = 0.0
	_tackle.tuning.strip_advantage_shift = 0.0
	var fumbles := [0]
	_tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, _v: Vector3) -> void: fumbles[0] += 1)
	var first := _tackle.attempt_strip(_rosters[0][0], TackleParticipant.create(95.0, 8.0),
			_rosters[1][0], TackleParticipant.create(95.0, 8.0))
	assert_int(first).is_equal(Tackle.Outcome.FUMBLE)
	_tackle._down_this_play = false
	var second := _tackle.attempt_strip(_rosters[0][0], TackleParticipant.create(95.0, 8.0),
			_rosters[1][0], TackleParticipant.create(95.0, 8.0))
	assert_int(second).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(fumbles[0]).is_equal(1)


func test_team_of_reads_the_catcher() -> void:
	assert_int(MatchYeetMeter.team_of(_rosters[1][0])).is_equal(1)
	var plain := Node3D.new()
	assert_int(MatchYeetMeter.team_of(plain)).is_equal(-1)
	plain.free()
	assert_int(MatchYeetMeter.team_of(null)).is_equal(-1)


func test_a_completed_style_pass_fills_the_catchers_team_as_a_style_play() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	ball.style_passed.emit(_rosters[0][0].get_catcher(), 15.0)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.style_rules.style_pass, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


func test_leaving_the_tree_lets_go_of_the_ball_and_tackle() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	assert_bool(ball.wall_caught.get_connections().size() > 0).is_true()
	remove_child(_node)
	assert_int(ball.wall_caught.get_connections().size()).is_equal(0)
	assert_int(ball.intercepted.get_connections().size()).is_equal(0)
	assert_int(ball.lateral_caught.get_connections().size()).is_equal(0)
	assert_int(ball.style_passed.get_connections().size()).is_equal(0)
	assert_int(ball.recovered.get_connections().size()).is_equal(0)
	assert_int((_rosters[0][0] as PlayerController).move_recorded.get_connections().size()).is_equal(0)
	assert_int(_tackle.carrier_down.get_connections().size()).is_equal(0)
	assert_int(_tackle.forced_fumble.get_connections().size()).is_equal(0)
	assert_int(_tackle.wall_iframes_beat_tackle.get_connections().size()).is_equal(0)
	assert_object(_tackle.yeet).is_null()
	assert_bool(_tackle.team_of.is_valid()).is_false()
	add_child(_node)


func test_a_tackle_that_would_not_down_the_carrier_keeps_the_unstoppable_charge() -> void:
	_fill(0)
	_node.meter.activate(0)
	_live()
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.broken_tackle_base = 1.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	for i in 5:
		_tackle._down_this_play = false
		_tackle.attempt_tackle(_rosters[0][0], TackleParticipant.create(95.0, 8.0),
				_rosters[1][0], TackleParticipant.create(95.0, 8.0))
	assert_bool(_node.meter.consume_unstoppable(0)).is_true()


func test_a_called_sack_fills_the_sackers_team() -> void:
	var sacks := SackDetector.new()
	add_child(sacks)
	_freeable.append(sacks)
	_node.bind_sacks(sacks)
	sacks.sacked.emit(_body(0), _body(1), 3.0)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.fill_sack, 0.0001)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_a_caught_lateral_fills_the_catchers_team_but_a_pitch_alone_does_not() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	ball.lateraled.emit(_rosters[0][0].get_catcher(), _rosters[0][0].get_catcher())
	assert_float(_node.meter.get_value(0)).is_equal(0.0)
	ball.lateral_caught.emit(_rosters[0][0].get_catcher())
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_lateral, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


func test_a_completed_taunt_fills_the_carriers_team() -> void:
	_completed_taunt(_rosters[0][0])
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_taunt, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


## A taunt is only one move record among many: a cancelled one, or any move that
## simply finished, pays nothing (#636).
func test_only_a_beat_or_a_finished_taunt_pays() -> void:
	var carrier: PlayerController = _rosters[0][0]
	carrier.move_recorded.emit(_record(CarrierMoves.State.JUKE, CarrierMoveRecord.Result.COMPLETED, true, 3))
	carrier.move_recorded.emit(_record(CarrierMoves.State.JUKE, CarrierMoveRecord.Result.INTERRUPTED, true, 3))
	carrier.move_recorded.emit(_record(CarrierMoves.State.TAUNT, CarrierMoveRecord.Result.INTERRUPTED, true))
	assert_float(_node.meter.get_value(0)).is_equal(0.0)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


func test_a_styled_move_that_beats_a_tackler_pays_the_style_multiplier() -> void:
	var carrier: PlayerController = _rosters[0][0]
	# The real move builds the record, so its style flag comes from CarrierMoves.
	carrier.carrier_moves.start_spin(Vector3(0, 0, 8), true)
	carrier.carrier_moves.record_beat_tackle()
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_move_beat_tackle * _node.tuning.style_fill_multiplier, 0.0001)


func test_a_chained_move_that_beats_a_tackler_fills_more_than_a_lone_move() -> void:
	var lone: PlayerController = _rosters[0][0]
	lone.carrier_moves.start_spin(Vector3(0, 0, 8))
	lone.carrier_moves.record_beat_tackle()
	var lone_fill := _node.meter.get_value(0)
	var chained: PlayerController = _rosters[1][0]
	chained.carrier_moves.start_juke(1, Vector3(0, 0, 8))
	chained.carrier_moves.start_spin(Vector3(0, 0, 8))
	chained.carrier_moves.start_spin(Vector3(0, 0, 8))
	assert_int(chained.carrier_moves.combo_count).is_equal(3)
	chained.carrier_moves.record_beat_tackle()
	assert_float(_node.meter.get_value(1)).is_equal_approx(
			lone_fill * _node.meter.combo_multiplier(3), 0.0001)


# --- The move record path, end to end (#636) ---

func test_a_real_tackle_the_move_beats_scores_through_the_body() -> void:
	_live()
	var carrier: PlayerController = _rosters[0][0]
	var defender: PlayerController = _rosters[1][0]
	carrier.global_position = Vector3.ZERO
	defender.global_position = Vector3(0.0, 0.0, 1.0)
	carrier.carrier_moves.start_spin(Vector3(0, 0, 8), true)
	var outcome := _tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 8.0),
			defender, TackleParticipant.create(95.0, 8.0), Tackle.Attempt.BIG_HIT)
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_move_beat_tackle * _node.style_rules.style_move_multiplier, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


func test_the_tackles_legacy_signal_alone_no_longer_scores() -> void:
	_tackle.move_beat_tackle.emit(_rosters[0][0], _rosters[1][0], CarrierMoves.State.JUKE)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_a_wall_slam_tackle_fills_the_tacklers_team_as_a_style_play() -> void:
	_tackle.wall_slam_tackle.emit(_rosters[0][0], _rosters[1][0], ArenaData.Wall.LEFT_SIDE)
	assert_float(_node.meter.get_value(1)).is_equal_approx(
			_node.style_rules.wall_slam * _node.style_rules.style_move_multiplier, 0.0001)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_the_ball_learns_which_teams_have_an_active_meter() -> void:
	var ball := (load("res://scenes/match/ball.tscn") as PackedScene).instantiate() as Ball
	ball.events = _bus
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	assert_array(ball.yeet_active_teams).is_equal([false, false])
	_fill(1)
	_node.meter.activate(1)
	assert_array(ball.yeet_active_teams).is_equal([false, true])


func test_fourth_down_stop_awards_defense_on_turnover_on_downs() -> void:
	var rules: StyleAwardRules = _node.style_rules
	assert_object(rules).is_not_null()
	_bus.match_downs_changed.emit(0, 4, 40.0, 50.0)
	_bus.match_downs_changed.emit(1, 1, 40.0, 50.0)
	assert_float(_node.meter.get_value(1)).is_equal_approx(rules.fourth_down_stop, 0.0001)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_taunt_wall_juke_and_styled_move_read_from_style_rules() -> void:
	var custom := _node.style_rules.duplicate() as StyleAwardRules
	custom.taunt_completed = 9.0
	custom.wall_juke = 11.0
	custom.style_move_multiplier = 2.0
	_node.style_rules = custom
	_completed_taunt(_rosters[0][0])
	assert_float(_node.meter.get_value(0)).is_equal_approx(9.0, 0.0001)
	_tackle.wall_iframes_beat_tackle.emit(_rosters[0][0], _rosters[1][0])
	assert_float(_node.meter.get_value(0)).is_equal_approx(9.0 + 11.0 * 2.0, 0.0001)
	var carrier: PlayerController = _rosters[0][0]
	carrier.carrier_moves.start_spin(Vector3(0, 0, 8), true)
	carrier.carrier_moves.record_beat_tackle()
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			9.0 + 11.0 * 2.0 + _node.tuning.fill_move_beat_tackle * 2.0, 0.0001)


func test_wall_pinned_signal_awards_wall_slam_from_style_rules() -> void:
	_tackle.wall_pinned.emit(_rosters[0][0], _rosters[1][0])
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.style_rules.wall_slam, 0.0001)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)


func test_lateral_chain_pays_bonus_on_second_lateral_and_resets_next_play() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	_phase(Phase.PRE_SNAP, Phase.PLAY_CALL)
	_phase(Phase.LIVE, Phase.PRE_SNAP)
	ball.lateral_caught.emit(_rosters[0][0].get_catcher())
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_lateral, 0.0001)
	ball.lateral_caught.emit(_rosters[0][0].get_catcher())
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_lateral * 2.0 + _node.style_rules.lateral_chain_bonus, 0.0001)
	# Next play resets the lateral chain counter.
	_phase(Phase.PLAY_CALL, Phase.LIVE)
	_phase(Phase.PRE_SNAP, Phase.PLAY_CALL)
	_phase(Phase.LIVE, Phase.PRE_SNAP)
	var before := _node.meter.get_value(0)
	ball.lateral_caught.emit(_rosters[0][0].get_catcher())
	assert_float(_node.meter.get_value(0)).is_equal_approx(before + _node.tuning.fill_lateral, 0.0001)


func test_style_running_accumulates_points_up_to_per_play_cap() -> void:
	var carrier: PlayerController = _rosters[0][0]
	_phase(Phase.PRE_SNAP, Phase.PLAY_CALL)
	_phase(Phase.LIVE, Phase.PRE_SNAP)
	carrier._style_run = true
	_node._physics_process(1.0)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.style_rules.style_run_per_second, 0.0001)
	# Running long enough hits the per-play cap without exceeding it.
	for i in 10:
		_node._physics_process(1.0)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.style_rules.style_run_max_per_play, 0.0001)


func test_super_yeet_boosts_players_and_emits_super_signal() -> void:
	var super_events: Array[int] = []
	_node.meter.super_activated.connect(func(t: int) -> void: super_events.append(t))
	var body: PlayerController = _rosters[0][0]
	body.human_controlled = true
	_node.meter.add_points(0, 200.0)
	_node.meter.activate(0)
	assert_bool(_node.meter.is_super_active(0)).is_true()
	assert_float(body.movement.speed_scale).is_equal_approx(1.0 + _node.tuning.tier2_human_speed_bonus, 0.0001)
	assert_float(body.get_catcher().rating_scale).is_equal_approx(1.0 + _node.tuning.tier2_rating_bonus, 0.0001)
	assert_array(super_events).is_equal([0])


func test_interception_drains_offense_tier2_overcharge() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	_node.meter.set_offense(0)
	_node.meter.add_points(0, 165.0)
	ball.intercepted.emit(_rosters[1][0].get_catcher())
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.max_value, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal_approx(
			_node.tuning.fill_interception + _node.tuning.tier2_turnover_opponent_bonus, 0.0001)


func test_lost_fumble_drains_tier2_overcharge_but_own_recovery_does_not() -> void:
	var ball := Ball.new()
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	_node.meter.set_offense(0)
	_node.meter.add_points(0, 165.0)
	ball.recovered.emit(_rosters[0][0].get_catcher(), false)
	assert_float(_node.meter.get_value(0)).is_equal_approx(165.0, 0.0001)
	ball.recovered.emit(_rosters[1][0].get_catcher(), true)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.max_value, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal_approx(_node.tuning.tier2_turnover_opponent_bonus, 0.0001)


func test_a_bank_pass_fills_the_catching_teams_meter() -> void:
	var ball := (load("res://scenes/match/ball.tscn") as PackedScene).instantiate() as Ball
	ball.events = _bus
	add_child(ball)
	_freeable.append(ball)
	_node.bind_ball(ball)
	ball.bank_passed.emit(_rosters[0][0].get_catcher(), ball.pass_tuning.bank_pass_style_bonus)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.style_rules.bank_pass, 0.0001)
	assert_float(_node.meter.get_value(1)).is_equal(0.0)


# --- awarded signal on the bus (issue #515) ---

func test_awards_reach_the_events_bus_with_their_kind() -> void:
	var awards: Array = []
	_bus.yeet_meter_awarded.connect(func(t: int, k: StringName, a: float, s: bool) -> void: awards.append([t, k, a, s]))
	_node.meter.add_event(0, YeetMeter.Event.BIG_HIT)
	_node.award_style(1, StyleAwardRules.Award.TAUNT_COMPLETED)
	assert_array(awards).has_size(2)
	assert_str(awards[0][1]).is_equal("big_hit")
	assert_str(awards[1][1]).is_equal("taunt")
	assert_bool(awards[1][3]).is_true()


func test_every_style_award_has_a_kind_key() -> void:
	for award in StyleAwardRules.Award.values():
		assert_bool(MatchYeetMeter.AWARD_KINDS.has(award)).is_true()


# --- Quick Six and Style TD bonuses (#537) ---

func _award_kinds() -> Array:
	var kinds: Array = []
	_bus.yeet_meter_awarded.connect(func(t: int, k: StringName, _a: float, _s: bool) -> void: kinds.append([t, k]))
	return kinds


func _go_live() -> void:
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)


func test_a_touchdown_soon_after_the_snap_pays_a_quick_six() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node._tick_play_clock(_node.style_rules.quick_six_max_s - 0.5)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).contains([[1, &"quick_six"]])


func test_a_slow_touchdown_pays_no_quick_six() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node._tick_play_clock(_node.style_rules.quick_six_max_s + 0.5)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).not_contains([[1, &"quick_six"]])


func test_the_play_clock_only_runs_while_the_ball_is_live() -> void:
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	_node._tick_play_clock(3.0)
	assert_float(_node.live_seconds()).is_equal(0.0)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_node._tick_play_clock(1.5)
	assert_float(_node.live_seconds()).is_equal_approx(1.5, 0.0001)
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.WHISTLE, false)
	assert_float(_node.live_seconds()).is_equal(0.0)


func test_a_touchdown_after_a_style_play_pays_a_style_td() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node.award_style(1, StyleAwardRules.Award.TAUNT_COMPLETED)
	_node._tick_play_clock(_node.style_rules.quick_six_max_s + 5.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).contains([[1, &"style_td"]])
	assert_array(kinds).not_contains([[1, &"quick_six"]])


func test_a_plain_touchdown_pays_no_style_td() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node._tick_play_clock(_node.style_rules.quick_six_max_s + 5.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).not_contains([[1, &"style_td"]])


func test_the_quick_six_alone_does_not_count_as_the_style_play() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node._tick_play_clock(1.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).contains([[1, &"quick_six"]])
	assert_array(kinds).not_contains([[1, &"style_td"]])


func test_the_other_teams_style_play_does_not_earn_a_style_td() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node.award_style(0, StyleAwardRules.Award.TAUNT_COMPLETED)
	_node._tick_play_clock(_node.style_rules.quick_six_max_s + 5.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).not_contains([[1, &"style_td"]])


func test_style_tracking_resets_for_the_next_play() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node.award_style(1, StyleAwardRules.Award.TAUNT_COMPLETED)
	assert_bool(_node.had_style_play(1)).is_true()
	_bus.match_phase_changed.emit(Phase.PLAY_CALL, Phase.WHISTLE, false)
	assert_bool(_node.had_style_play(1)).is_false()
	_go_live()
	_node._tick_play_clock(_node.style_rules.quick_six_max_s + 5.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).not_contains([[1, &"style_td"]])


func test_other_scores_pay_neither_bonus() -> void:
	var kinds := _award_kinds()
	_go_live()
	_node.award_style(0, StyleAwardRules.Award.TAUNT_COMPLETED)
	_node._tick_play_clock(1.0)
	_bus.match_scored.emit(0, MatchScore.Kind.SAFETY, 3, 3, 0)
	assert_array(kinds).not_contains([[0, &"quick_six"]])
	assert_array(kinds).not_contains([[0, &"style_td"]])


func test_zero_values_turn_both_bonuses_off() -> void:
	var rules := _node.style_rules.duplicate() as StyleAwardRules
	rules.quick_six = 0.0
	rules.quick_six_max_s = 0.0
	rules.style_touchdown = 0.0
	_node.style_rules = rules
	var kinds := _award_kinds()
	_go_live()
	_node.award_style(1, StyleAwardRules.Award.TAUNT_COMPLETED)
	_node._tick_play_clock(1.0)
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).not_contains([[1, &"quick_six"]])
	assert_array(kinds).not_contains([[1, &"style_td"]])


func test_a_score_with_no_live_play_is_not_a_quick_six() -> void:
	var kinds := _award_kinds()
	_bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 0, 6)
	assert_array(kinds).not_contains([[1, &"quick_six"]])


# --- Wall hotspots (issue #516) ---

func test_a_hotspot_hit_fills_the_carriers_team_once_per_play() -> void:
	var carrier: PlayerController = _rosters[0][0]
	carrier.hotspot_hit.emit(carrier)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_hotspot, 0.0001)
	# One award per play: a second contact on the same play pays nothing.
	carrier.hotspot_hit.emit(carrier)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_hotspot, 0.0001)


func test_a_hotspot_hit_opens_the_combo_window_for_that_carrier() -> void:
	var carrier: PlayerController = _rosters[0][0]
	var combos: Array = []
	_node.hotspot_combo_paid.connect(func(c: Node3D, m: int) -> void: combos.append([c, m]))
	carrier.hotspot_hit.emit(carrier)
	_beat_tackle(carrier, CarrierMoves.State.HURDLE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(
			_node.tuning.fill_hotspot + _node.tuning.fill_hurdle_or_truck + _node.tuning.hotspot_combo_bonus, 0.0001)
	assert_array(combos).has_size(1)
	assert_object(combos[0][0]).is_same(carrier)
	assert_int(combos[0][1]).is_equal(CarrierMoves.State.HURDLE)
	# The window closed with the combo: a second move pays only its own fill.
	var before := _node.meter.get_value(0)
	_beat_tackle(carrier, CarrierMoves.State.JUKE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(before + _node.tuning.fill_move_beat_tackle, 0.0001)
	assert_array(combos).has_size(1)


func test_the_combo_bonus_is_announced_as_a_style_play() -> void:
	var carrier: PlayerController = _rosters[0][0]
	var awards := _award_kinds()
	carrier.hotspot_hit.emit(carrier)
	_beat_tackle(carrier, CarrierMoves.State.HURDLE)
	assert_array(awards).contains([[0, &"hotspot"]])
	assert_array(awards).contains([[0, &"hotspot_combo"]])
	assert_bool(_node.had_style_play(0)).is_true()


func test_the_combo_window_belongs_to_its_carrier_only() -> void:
	var carrier: PlayerController = _rosters[0][0]
	var other: PlayerController = _rosters[1][0]
	carrier.hotspot_hit.emit(carrier)
	var before := _node.meter.get_value(1)
	_beat_tackle(other, CarrierMoves.State.SPIN)
	assert_float(_node.meter.get_value(1)).is_equal_approx(before + _node.tuning.fill_move_beat_tackle, 0.0001)


func test_the_combo_window_expires_after_its_seconds() -> void:
	var carrier: PlayerController = _rosters[0][0]
	var combos: Array = []
	_node.hotspot_combo_paid.connect(func(_c: Node3D, _m: int) -> void: combos.append(1))
	carrier.hotspot_hit.emit(carrier)
	_node._physics_process(_node.hotspot_tuning.hotspot_combo_s + 0.1)
	var before := _node.meter.get_value(0)
	_beat_tackle(carrier, CarrierMoves.State.JUKE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(before + _node.tuning.fill_move_beat_tackle, 0.0001)
	assert_array(combos).is_empty()


func test_a_move_that_cannot_beat_a_tackle_never_pays_the_combo() -> void:
	var carrier: PlayerController = _rosters[0][0]
	var combos: Array = []
	_node.hotspot_combo_paid.connect(func(_c: Node3D, _m: int) -> void: combos.append(1))
	carrier.hotspot_hit.emit(carrier)
	# A dive is not a move that beats a tackle: nothing at all.
	_beat_tackle(carrier, CarrierMoves.State.DIVE)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_hotspot, 0.0001)
	assert_array(combos).is_empty()


func test_a_zero_combo_window_turns_the_combo_off() -> void:
	var custom := _node.hotspot_tuning.duplicate() as WallHotspotTuning
	custom.hotspot_combo_s = 0.0
	_node.hotspot_tuning = custom
	var carrier: PlayerController = _rosters[0][0]
	var combos: Array = []
	_node.hotspot_combo_paid.connect(func(_c: Node3D, _m: int) -> void: combos.append(1))
	carrier.hotspot_hit.emit(carrier)
	_beat_tackle(carrier, CarrierMoves.State.JUKE)
	assert_array(combos).is_empty()


func test_the_hotspot_award_and_window_reset_next_play() -> void:
	var carrier: PlayerController = _rosters[0][0]
	carrier.hotspot_hit.emit(carrier)
	_phase(Phase.PLAY_CALL, Phase.LIVE)
	assert_bool(_node._hotspot_paid_this_play).is_false()
	assert_float(_node._hotspot_combo_left_s).is_equal(0.0)
	assert_object(_node._hotspot_carrier).is_null()
	# The next play can earn it again.
	carrier.hotspot_hit.emit(carrier)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_hotspot * 2.0, 0.0001)


func test_a_hotspot_hit_without_a_team_pays_nothing() -> void:
	var plain := Node3D.new()
	_node._on_hotspot_hit(plain)
	plain.free()
	assert_float(_node.meter.get_value(0)).is_equal(0.0)
	assert_bool(_node._hotspot_paid_this_play).is_false()


func test_unbinding_lets_go_of_the_hotspot_signal() -> void:
	var carrier: PlayerController = _rosters[0][0]
	remove_child(_node)
	assert_int(carrier.hotspot_hit.get_connections().size()).is_equal(0)
	add_child(_node)


# --- Style edge (decision 0022) ---

func test_a_style_beat_is_announced_for_the_juice_and_a_plain_one_is_not() -> void:
	var paid: Array = []
	_node.style_beat_paid.connect(func(c: Node3D, m: int, p: float) -> void: paid.append([c, m, p]))
	var carrier: PlayerController = _rosters[0][0]
	_beat_tackle(carrier, CarrierMoves.State.JUKE)
	assert_array(paid).is_empty()
	_beat_tackle(carrier, CarrierMoves.State.SPIN, true)
	assert_int(paid.size()).is_equal(1)
	assert_object(paid[0][0]).is_same(carrier)
	assert_int(paid[0][1]).is_equal(CarrierMoves.State.SPIN)
	assert_float(paid[0][2]).is_equal_approx(
			_node.tuning.fill_move_beat_tackle * _node.style_rules.style_move_multiplier, 0.0001)


func test_a_style_beat_pays_double_a_plain_one() -> void:
	assert_float(_node.style_rules.style_move_multiplier).is_equal(2.0)
	assert_float(_node.tuning.style_fill_multiplier).is_equal(2.0)


func test_a_style_beat_during_your_own_yeet_mode_still_banks_some_meter() -> void:
	_fill(0)
	_node.meter.activate(0)
	var carrier: PlayerController = _rosters[0][0]
	_beat_tackle(carrier, CarrierMoves.State.JUKE)
	assert_float(_node.meter.get_value(0)).is_equal(0.0)
	_beat_tackle(carrier, CarrierMoves.State.JUKE, true)
	assert_float(_node.meter.get_value(0)).is_equal_approx(_node.tuning.fill_move_beat_tackle
			* _node.style_rules.style_move_multiplier * _node.tuning.style_active_fill_share, 0.0001)


func test_freeing_events_bus_before_yeet_meter_exits_tree_cleanly() -> void:
	var bus := EventsScript.new()
	var ym := MatchYeetMeter.new()
	ym.events = bus
	add_child(ym)
	bus.free()
	remove_child(ym)
	ym.free()
