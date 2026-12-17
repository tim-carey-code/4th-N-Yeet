# Tests for MatchStatsFeed inside a CPU match: stats follow the match's signals,
# agree with the scoreboard, repeat for the same seed, reset on rematch and
# leave no listeners behind (#170).
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match
var _tds := [0, 0]


func before_test() -> void:
	_tds = [0, 0]
	_bus = EventsScript.new()
	_bus.match_scored.connect(func(team: int, kind: int, _p: int, _a: int, _b: int) -> void:
		if kind == MatchScore.Kind.TOUCHDOWN:
			_tds[team] += 1)


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(seed_value := 1) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.quarter_length_override_sec = 60.0
	_match.seed_value = seed_value
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _run(frames: int, until: Callable) -> bool:
	for i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


func _play_game(seed_value: int) -> MatchStats:
	await _make(seed_value)
	_match.start()
	assert_bool(_run(60 * 60 * 60, func() -> bool: return _match.get_phase() == Phase.GAME_END)).is_true()
	return _match.stats_feed.stats


func test_a_full_game_fills_the_box_score_and_matches_the_scoreboard() -> void:
	var stats := await _play_game(7)
	assert_bool(stats.is_empty()).is_false()
	for team in 2:
		var td := stats.team_total(team, MatchStats.PASS_TD) + stats.team_total(team, MatchStats.RUSH_TD) \
				+ stats.team_total(team, MatchStats.DEF_TD)
		assert_int(td).is_equal(_tds[team])
		# Every completion is a catch for a teammate; yards on both lines agree.
		assert_int(stats.team_total(team, MatchStats.PASS_COMP)).is_equal(stats.team_total(team, MatchStats.REC))
		assert_int(stats.team_pass_yd(team)).is_equal(stats.team_total(team, MatchStats.REC_YD))
		assert_int(stats.team_total(team, MatchStats.PASS_COMP)).is_less_equal(stats.team_total(team, MatchStats.PASS_ATT))
	var plays := stats.team_total(0, MatchStats.PASS_ATT) + stats.team_total(1, MatchStats.PASS_ATT) \
			+ stats.team_total(0, MatchStats.RUSH_ATT) + stats.team_total(1, MatchStats.RUSH_ATT)
	assert_int(plays).is_greater(5)
	assert_int(stats.team_total(0, MatchStats.TACKLE) + stats.team_total(1, MatchStats.TACKLE)).is_greater(0)
	var potg := stats.player_of_the_game(0 if _match.rules.get_score(0) > _match.rules.get_score(1) else -1)
	assert_bool(potg.is_empty()).is_false()


func test_the_same_seed_gives_the_same_stats() -> void:
	var a := await _play_game(9)
	var snapshot: Dictionary = {}
	for k: int in a.get_player_keys():
		snapshot[k] = a.get_line(MatchStats.key_team(k), MatchStats.key_slot(k))
	remove_child(_match)
	_match.free()
	_match = null
	_bus.free()
	_bus = EventsScript.new()
	var b := await _play_game(9)
	assert_array(b.get_player_keys()).is_equal(snapshot.keys())
	for k: int in b.get_player_keys():
		assert_dict(b.get_line(MatchStats.key_team(k), MatchStats.key_slot(k))).is_equal(snapshot[k])


func test_signals_credit_the_right_players() -> void:
	await _make(3)
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var feed := _match.stats_feed
	var off := _match.offense_team
	var def := 1 - off
	var qb_body := _match.ball.holder as PlayerController
	var qb_slot := (_match.rosters[off] as Array).find(qb_body)
	assert_int(qb_slot).is_greater_equal(0)
	var receiver_body: PlayerController = (_match.rosters[off] as Array)[(qb_slot + 1) % 5]
	var receiver_slot: int = (_match.rosters[off] as Array).find(receiver_body)
	var defender_body: PlayerController = (_match.rosters[def] as Array)[2]

	_match.ball.thrown.emit(receiver_body.get_catcher(), true)
	_match.ball.wall_caught.emit(receiver_body.get_catcher())
	_match.ball.caught.emit(receiver_body.get_catcher())
	assert_int(feed.stats.get_line(off, qb_slot)[MatchStats.PASS_ATT]).is_equal(1)
	assert_int(feed.stats.get_line(off, qb_slot)[MatchStats.PASS_COMP]).is_equal(1)
	assert_int(feed.stats.get_line(off, receiver_slot)[MatchStats.REC]).is_equal(1)
	assert_int(feed.stats.get_line(off, receiver_slot)[MatchStats.WALL_CATCH]).is_equal(1)

	_match.ball.intercepted.emit(defender_body.get_catcher())
	assert_int(feed.stats.get_line(def, 2)[MatchStats.INTERCEPTION]).is_equal(1)
	assert_int(feed.stats.get_line(off, qb_slot)[MatchStats.PASS_INT]).is_equal(1)

	_match.tackle.forced_fumble.emit(receiver_body, defender_body, Vector3.ZERO)
	assert_int(feed.stats.get_line(def, 2)[MatchStats.FORCED_FUMBLE]).is_equal(1)

	_match.tackle.tackle_resolved.emit(receiver_body, defender_body, Tackle.Outcome.WRAP)
	_match.tackle.carrier_down.emit(receiver_body, Tackle.Outcome.WRAP)
	assert_int(feed.stats.get_line(def, 2)[MatchStats.TACKLE]).is_equal(1)
	assert_int(feed.stats.get_line(def, 2).get(MatchStats.BIG_HIT, 0)).is_equal(0)


func test_a_big_hit_tackle_is_counted_for_the_live_box_score() -> void:
	await _make(3)
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var off := _match.offense_team
	var def := 1 - off
	var carrier: PlayerController = (_match.rosters[off] as Array)[1]
	var defender: PlayerController = (_match.rosters[def] as Array)[2]
	_match.tackle.tackle_resolved.emit(carrier, defender, Tackle.Outcome.BIG_HIT)
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.BIG_HIT)
	assert_int(_match.stats_feed.stats.team_total(def, MatchStats.BIG_HIT)).is_equal(1)


func test_a_tackled_passer_behind_the_line_is_a_sack() -> void:
	await _make(3)
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var feed := _match.stats_feed
	_match.sack_detector.play_is_pass = func() -> bool: return true
	var off := _match.offense_team
	var qb_body := _match.ball.holder as PlayerController
	var defender_body: PlayerController = (_match.rosters[1 - off] as Array)[1]
	# Put the passer four yards behind the line of scrimmage.
	var behind := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(_match.to_team_yd(_match.los_field_yd, off) - 4.0, off)), _match.setup.arena)
	qb_body.global_position = behind
	_match.tackle.tackle_resolved.emit(qb_body, defender_body, Tackle.Outcome.BIG_HIT)
	_match.tackle.carrier_down.emit(qb_body, Tackle.Outcome.BIG_HIT)
	assert_int(feed.stats.get_line(1 - off, 1)[MatchStats.SACK]).is_equal(1)
	assert_int(feed.stats.get_line(1 - off, 1)[MatchStats.TACKLE]).is_equal(1)


func test_rematch_starts_with_empty_stats() -> void:
	await _play_game(5)
	assert_bool(_match.stats_feed.stats.is_empty()).is_false()
	var next := _match.rematch()
	assert_object(next).is_not_null()
	_match = next
	await await_idle_frame()
	assert_bool(_match.stats_feed.stats.is_empty()).is_true()
	_match.stats_feed.reset()
	assert_bool(_match.stats_feed.stats.is_empty()).is_true()


func test_feed_stops_listening_when_it_leaves_the_tree() -> void:
	await _make(1)
	var before: int = _bus.match_phase_changed.get_connections().size()
	_match.remove_child(_match.stats_feed)
	var after: int = _bus.match_phase_changed.get_connections().size()
	assert_int(after).is_equal(before - 1)
	_match.stats_feed.free()
	_match.stats_feed = null


func test_knockout_drop_clears_ball_carry_state_and_rolls_back_catch_stats() -> void:
	await _make(3)
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var feed := _match.stats_feed
	var off := _match.offense_team
	var def := 1 - off
	var qb_body := _match.ball.holder as PlayerController
	var qb_slot := (_match.rosters[off] as Array).find(qb_body)
	var wr_body: PlayerController = (_match.rosters[off] as Array)[(qb_slot + 1) % 5]
	var wr_slot := (_match.rosters[off] as Array).find(wr_body)
	var def_body: PlayerController = (_match.rosters[def] as Array)[2]

	# Put the receiver 12 yards downfield, throw, and complete the catch before the hit.
	wr_body.global_position = LiveBallPort.yd_to_world(
			Vector2(0.0, _match.to_field_yd(_match.to_team_yd(_match.los_field_yd, off) + 12.0, off)),
			_match.setup.arena)
	_match.ball.thrown.emit(wr_body.get_catcher(), false)
	_match.ball.give_to(wr_body.get_catcher())
	_match.ball.caught.emit(wr_body.get_catcher())
	assert_int(feed.stats.get_line(off, qb_slot)[MatchStats.PASS_COMP]).is_equal(1)
	assert_int(feed.stats.get_line(off, wr_slot)[MatchStats.REC]).is_equal(1)

	var incompletes := [0]
	_match.ball.incomplete.connect(func() -> void: incompletes[0] += 1)
	_match.tackle.knockout_drop.emit(wr_body, def_body)
	_bus.match_play_ended.emit()
	_run(60, func() -> bool: return _match.get_phase() != Phase.WHISTLE)

	assert_int(incompletes[0]).is_equal(1)
	assert_int(_match.ball.state).is_equal(Ball.State.DEAD)
	assert_object(_match.ball.holder).is_null()
	assert_object(_match.ball._carry_skeleton).is_null()
	assert_object(_match.ball._carry_body).is_null()
	assert_int(feed.stats.get_line(off, qb_slot)[MatchStats.PASS_ATT]).is_equal(1)
	assert_int(feed.stats.get_line(off, qb_slot)[MatchStats.PASS_COMP]).is_equal(0)
	assert_int(feed.stats.get_line(off, wr_slot)[MatchStats.REC]).is_equal(0)
	assert_int(feed.stats.get_line(off, qb_slot).get(MatchStats.PASS_YD, 0)).is_equal(0)
	assert_int(feed.stats.get_line(off, wr_slot).get(MatchStats.REC_YD, 0)).is_equal(0)


func test_human_throw_away_records_incomplete_pass_attempt_without_qb_rush() -> void:
	await _make(3)
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var off := _match.offense_team
	var qb_body := _match.ball.holder as PlayerController
	assert_object(qb_body).is_not_null()
	assert_bool(_match.ball.throw_away()).is_true()
	assert_bool(_run(60 * 5, func() -> bool: return _match.get_phase() == Phase.WHISTLE)).is_true()
	var stats := _match.stats_feed.stats
	assert_int(stats.team_total(off, MatchStats.PASS_ATT)).is_equal(1)
	assert_int(stats.team_total(off, MatchStats.PASS_COMP)).is_equal(0)
	assert_int(stats.team_pass_yd(off)).is_equal(0)
	assert_int(stats.team_total(off, MatchStats.RUSH_ATT)).is_equal(0)
	assert_int(stats.team_rush_yd(off)).is_equal(0)


func test_cpu_live_port_throw_away_emits_thrown_away_and_books_pass_attempt() -> void:
	await _make(3)
	_match.start()
	assert_bool(_run(60 * 60, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var off := _match.offense_team
	var port := _match.offense_drivers[off].port
	var signals := {"thrown_away": 0, "incomplete": 0}
	_match.ball.thrown_away.connect(func(_at: Vector3) -> void: signals["thrown_away"] += 1)
	_match.ball.incomplete.connect(func() -> void: signals["incomplete"] += 1)
	assert_bool(port.throw_away()).is_true()
	port.flush_whistle()
	assert_int(signals["thrown_away"]).is_equal(1)
	assert_int(signals["incomplete"]).is_equal(1)
	assert_object(_match.ball.holder).is_null()
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
	var stats := _match.stats_feed.stats
	assert_int(stats.team_total(off, MatchStats.PASS_ATT)).is_equal(1)
	assert_int(stats.team_total(off, MatchStats.RUSH_ATT)).is_equal(0)
	assert_int(stats.team_rush_yd(off)).is_equal(0)
