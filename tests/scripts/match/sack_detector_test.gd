# Tests for SackDetector (issue #226) inside a CPU match stepped by hand:
# the QB down behind the line before a throw on a pass play is a sack and is
# credited in the box score; past the line, after a throw, on a run play, a
# back or receiver behind the line, or a QB who crossed the line and came back
# is not. A full game's sack stats match the detector's calls.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match
## Each sacked emit: [passer, tackler, loss_yd].
var _calls: Array = []


func before_test() -> void:
	_calls = []
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()
	Engine.time_scale = 1.0


func _make(seed_value := 3) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	# match.tscn has a human team; with one, the play never snaps.
	_match.human_team = -1
	_match.quarter_length_override_sec = 60.0
	_match.seed_value = seed_value
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	_match.sack_detector.sacked.connect(func(p: Node3D, t: Node3D, loss: float) -> void:
		_calls.append([p, t, loss]))
	return _match


func _run(frames: int, until: Callable) -> bool:
	for i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


## Starts a match and runs it to the first snap. Returns the QB.
func _to_snap(pass_play := true) -> PlayerController:
	await _make()
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	_match.sack_detector.play_is_pass = func() -> bool: return pass_play
	return _match.ball.holder as PlayerController


## Puts a body `yd` yards past the line of scrimmage (negative: behind it),
## on the offense's own side of the field.
func _place(body: Node3D, yd: float) -> void:
	var off := _match.offense_team
	var team_y := _match.to_team_yd(_match.los_field_yd, off) + yd
	body.global_position = LiveBallPort.yd_to_world(
			Vector2(0.0, _match.to_field_yd(team_y, off)), _match.setup.arena)


func _defender(slot := 1) -> PlayerController:
	return (_match.rosters[1 - _match.offense_team] as Array)[slot]


func _tackle(carrier: Node3D, tackler: Node3D, outcome := Tackle.Outcome.WRAP) -> void:
	_match.tackle.tackle_resolved.emit(carrier, tackler, outcome)
	_match.tackle.carrier_down.emit(carrier, outcome)


func test_qb_down_behind_the_line_is_a_sack_and_is_credited() -> void:
	var qb := await _to_snap()
	var off := _match.offense_team
	var qb_slot := (_match.rosters[off] as Array).find(qb)
	_place(qb, -4.0)
	_tackle(qb, _defender(1), Tackle.Outcome.BIG_HIT)
	assert_int(_calls.size()).is_equal(1)
	assert_object(_calls[0][0]).is_same(qb)
	assert_object(_calls[0][1]).is_same(_defender(1))
	assert_float(_calls[0][2]).is_equal_approx(4.0, 0.2)
	assert_bool(_match.sack_detector.was_sacked()).is_true()
	var stats := _match.stats_feed.stats
	assert_int(stats.get_line(1 - off, 1)[MatchStats.SACK]).is_equal(1)
	assert_int(stats.get_line(1 - off, 1)[MatchStats.TACKLE]).is_equal(1)
	# Whistle it as the Tackle would: a sacked QB gets no rushing attempt.
	_bus.match_play_ended.emit()
	assert_bool(_run(60 * 10, func() -> bool: return _match.get_phase() != Phase.LIVE)).is_true()
	assert_int(stats.get_line(off, qb_slot).get(MatchStats.RUSH_ATT, 0)).is_equal(0)


func test_a_sack_during_the_throw_windup_cancels_the_throw_and_is_credited() -> void:
	var qb := await _to_snap()
	var ball := _match.ball
	var thrown_log := []
	ball.thrown.connect(func(_r: BallCatcher, _lob: bool) -> void: thrown_log.append(1))
	var cancelled := [0]
	ball.throw_cancelled.connect(func(_t: Node3D) -> void: cancelled[0] += 1)
	_place(qb, -4.0)
	var slot := 0
	while slot < ball.receivers_by_slot.size() and not ball.throw_to_slot(slot, true):
		slot += 1
	assert_bool(ball.is_winding_up()).override_failure_message("no throw could start").is_true()
	_match.step(STEP)
	_tackle(qb, _defender(1), Tackle.Outcome.BIG_HIT)
	_bus.match_play_ended.emit()
	assert_int(cancelled[0]).is_equal(1)
	assert_bool(ball.is_winding_up()).is_false()
	assert_int(_calls.size()).is_equal(1)
	assert_bool(_match.sack_detector.was_sacked()).is_true()
	for i in 20:
		_match.step(STEP)
	assert_int(thrown_log.size()).is_equal(0)


func test_a_wall_pin_behind_the_line_is_a_sack() -> void:
	var qb := await _to_snap()
	_place(qb, -2.0)
	_match.tackle.wall_pinned.emit(qb, _defender(2))
	_match.tackle.carrier_down.emit(qb, Tackle.Outcome.WRAP)
	assert_int(_calls.size()).is_equal(1)
	assert_object(_calls[0][1]).is_same(_defender(2))


func test_qb_down_past_the_line_is_a_normal_tackle() -> void:
	var qb := await _to_snap()
	_place(qb, 3.0)
	_tackle(qb, _defender())
	assert_int(_calls.size()).is_equal(0)
	assert_bool(_match.sack_detector.was_sacked()).is_false()
	assert_int(_match.stats_feed.stats.get_line(1 - _match.offense_team, 1)[MatchStats.TACKLE]).is_equal(1)
	assert_int(_match.stats_feed.stats.get_line(1 - _match.offense_team, 1).get(MatchStats.SACK, 0)).is_equal(0)


func test_a_back_or_receiver_behind_the_line_is_not_a_sack() -> void:
	var qb := await _to_snap()
	var off_roster: Array = _match.rosters[_match.offense_team]
	var other: PlayerController = off_roster[(off_roster.find(qb) + 1) % off_roster.size()]
	_place(other, -3.0)
	_tackle(other, _defender())
	assert_int(_calls.size()).is_equal(0)
	assert_int(_match.stats_feed.stats.get_line(1 - _match.offense_team, 1).get(MatchStats.SACK, 0)).is_equal(0)


func test_after_a_throw_it_is_not_a_sack() -> void:
	var qb := await _to_snap()
	var off_roster: Array = _match.rosters[_match.offense_team]
	var receiver: PlayerController = off_roster[(off_roster.find(qb) + 1) % off_roster.size()]
	_match.ball.thrown.emit(receiver.get_catcher(), false)
	_place(qb, -3.0)
	_tackle(qb, _defender())
	assert_int(_calls.size()).is_equal(0)


func test_on_a_run_play_it_is_not_a_sack() -> void:
	var qb := await _to_snap(false)
	_place(qb, -3.0)
	_tackle(qb, _defender())
	assert_int(_calls.size()).is_equal(0)


func test_a_qb_who_crossed_the_line_is_a_runner() -> void:
	var qb := await _to_snap()
	_place(qb, 2.0)
	_match.sack_detector.poll()
	_place(qb, -2.0)
	_tackle(qb, _defender())
	assert_int(_calls.size()).is_equal(0)


func test_no_defender_no_sack() -> void:
	var qb := await _to_snap()
	var off_roster: Array = _match.rosters[_match.offense_team]
	var teammate: PlayerController = off_roster[(off_roster.find(qb) + 1) % off_roster.size()]
	_place(qb, -3.0)
	# No tackle_resolved at all (the carrier went down on his own).
	_match.tackle.carrier_down.emit(qb, Tackle.Outcome.WRAP)
	# A teammate is never the sacker.
	_tackle(qb, teammate)
	assert_int(_calls.size()).is_equal(0)


func test_one_sack_per_play() -> void:
	var qb := await _to_snap()
	_place(qb, -3.0)
	_tackle(qb, _defender())
	_tackle(qb, _defender())
	assert_int(_calls.size()).is_equal(1)


func test_a_full_game_box_score_matches_the_detector() -> void:
	await _make(11)
	var counted := [0, 0]
	_match.sack_detector.sacked.connect(func(_p: Node3D, t: Node3D, _l: float) -> void:
		# The box score leaves tries out.
		if _match.stats_feed._active:
			counted[SackDetector.team_of(t)] += 1)
	_match.start()
	assert_bool(_run(60 * 60 * 60, func() -> bool: return _match.get_phase() == Phase.GAME_END)).is_true()
	var stats := _match.stats_feed.stats
	for team in 2:
		assert_int(stats.team_total(team, MatchStats.SACK)).is_equal(counted[team])
	for call: Array in _calls:
		assert_float(call[2]).is_greater(0.0)


func test_sack_detected_when_ball_holder_at_snap_is_catcher() -> void:
	var qb := await _to_snap()
	var catcher := qb.get_catcher()
	assert_object(catcher).is_not_null()
	_match.ball.give_to(catcher)
	_match.sack_detector._on_phase_changed(Phase.LIVE, Phase.PRE_SNAP, false)
	_place(qb, -3.5)
	_tackle(qb, _defender(1))
	assert_int(_calls.size()).is_equal(1)
	assert_bool(_match.sack_detector.was_sacked()).is_true()


func test_sack_tracked_when_qb_recovers_as_catcher_behind_los() -> void:
	var qb := await _to_snap()
	var catcher := qb.get_catcher()
	assert_object(catcher).is_not_null()
	_match.ball.give_to(catcher)
	_place(qb, -2.5)
	assert_bool(_match.sack_detector.is_sack(catcher)).is_false()
	_tackle(catcher, _defender(1))
	assert_int(_calls.size()).is_equal(1)
	assert_bool(_match.sack_detector.was_sacked()).is_true()


func test_crossing_los_tracked_when_qb_holds_via_catcher() -> void:
	var qb := await _to_snap()
	var catcher := qb.get_catcher()
	assert_object(catcher).is_not_null()
	_match.ball.give_to(catcher)
	_place(qb, 2.0)
	_match.sack_detector.poll()
	_place(qb, -2.0)
	_tackle(qb, _defender(1))
	assert_int(_calls.size()).is_equal(0)
