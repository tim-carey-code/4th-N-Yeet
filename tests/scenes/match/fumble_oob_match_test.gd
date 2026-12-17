# Match-level tests for NFL fumble-out-of-bounds spotting & safeties (#690).
class_name FumbleOobMatchTest
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const Phase := MatchStateMachine.Phase
const STEP := 1.0 / 60.0

var _match: Match


func _make_live_match() -> Match:
	_match = auto_free(MATCH_SCENE.instantiate()) as Match
	_match.auto_start = false
	_match.human_team = -1
	_match.quarter_length_override_sec = 90.0
	_match.seed_value = 7
	_match.setup = _match.setup.duplicate() as MatchSetup
	_match.setup.touchdown_celebration_s = 0.0
	_match.setup.post_play_hold_s = 0.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	_match.start()
	assert_bool(_run(600, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	return _match


func _run(frames: int, until: Callable) -> bool:
	for _i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


func test_forward_fumble_oob_keeps_possession_at_fumble_spot() -> void:
	await _make_live_match()
	var off_team := _match.offense_team
	var carrier: PlayerController = _match.rosters[off_team][0]
	var fumble_pos := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(25.0, off_team)), _match.setup.arena)
	carrier.global_position = Vector3(fumble_pos.x, 0.0, fumble_pos.z)
	_match.ball.give_to(carrier)
	_match.ball.fumble(Vector3(10.0, 0.0, 0.0))

	var loose: RigidBody3D = _match.ball.get_node("Loose")
	var half_w := _match.setup.arena.total_width_m() * 0.5
	var forward_z := fumble_pos.z + float(_match.ball.attack_dir) * 8.0
	loose.global_position = Vector3(half_w + 1.0, 0.5, forward_z)
	_match.ball.advance(STEP)
	assert_bool(_run(120, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()

	assert_int(_match.offense_team).is_equal(off_team)
	assert_float(_match.to_team_yd(_match.los_field_yd, _match.offense_team)).is_equal_approx(25.0, 0.5)


func test_backward_fumble_oob_spots_at_exit_point() -> void:
	await _make_live_match()
	var off_team := _match.offense_team
	var carrier: PlayerController = _match.rosters[off_team][0]
	var fumble_pos := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(25.0, off_team)), _match.setup.arena)
	carrier.global_position = Vector3(fumble_pos.x, 0.0, fumble_pos.z)
	_match.ball.give_to(carrier)
	_match.ball.fumble(Vector3(10.0, 0.0, 0.0))

	var loose: RigidBody3D = _match.ball.get_node("Loose")
	var half_w := _match.setup.arena.total_width_m() * 0.5
	var exit_pos := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(18.0, off_team)), _match.setup.arena)
	loose.global_position = Vector3(half_w + 1.0, 0.5, exit_pos.z)
	_match.ball.advance(STEP)
	assert_bool(_run(120, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()

	assert_int(_match.offense_team).is_equal(off_team)
	assert_float(_match.to_team_yd(_match.los_field_yd, _match.offense_team)).is_equal_approx(18.0, 0.5)


func test_backward_fumble_out_of_own_end_zone_is_a_safety() -> void:
	await _make_live_match()
	var off_team := _match.offense_team
	var def_team := 1 - off_team
	var carrier: PlayerController = _match.rosters[off_team][0]
	var fumble_pos := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(3.0, off_team)), _match.setup.arena)
	carrier.global_position = Vector3(fumble_pos.x, 0.0, fumble_pos.z)
	_match.ball.give_to(carrier)
	_match.ball.fumble(Vector3.ZERO)

	var loose: RigidBody3D = _match.ball.get_node("Loose")
	var half_l := _match.setup.arena.total_length_m() * 0.5
	var back_dir := -float(_match.ball.attack_dir)
	loose.global_position = Vector3(0.0, 0.5, back_dir * (half_l + 1.0))
	_match.ball.advance(STEP)
	assert_bool(_run(120, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()

	assert_int(_match.rules.get_score(def_team)).is_equal(2)
	assert_int(_match.offense_team).is_equal(def_team)


func test_whistle_while_pass_in_flight_spots_incomplete_even_after_down_spot_set() -> void:
	await _make_live_match()
	var off_team := _match.offense_team
	var los := _match.to_team_yd(_match.los_field_yd, off_team)
	var qb: PlayerController = _match.rosters[off_team][0]
	var dir := Match.attack_dir_of(off_team)
	# Simulate an earlier tackle hit coordinate before the ball left the passer's hand.
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(los - 10.0, off_team)), _match.setup.arena)
	_match._down_carrier = qb
	_match._down_spot = qb.global_position
	_match._has_down_spot = true
	var b := _match.ball
	b._start_flight(qb.global_position + Vector3(0, 2, 0), Vector3(0, 0, 10.0 * dir), 0.0, 5.0)
	b.state = Ball.State.IN_FLIGHT
	b.holder = null
	_match._bus().match_play_ended.emit()
	assert_bool(_run(120, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()

	assert_int(_match.offense_team).is_equal(off_team)
	assert_float(_match.to_team_yd(_match.los_field_yd, off_team)).is_equal_approx(los, 0.01)


func test_whistle_while_defense_fumble_loose_preserves_loose_spot_and_defense_possession() -> void:
	await _make_live_match()
	var off_team := _match.offense_team
	var def_team := 1 - off_team
	var def_player: PlayerController = _match.rosters[def_team][0]
	var fumble_pos := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(35.0, off_team)), _match.setup.arena)
	def_player.global_position = fumble_pos
	_match.ball.give_to(def_player)
	_match.ball.fumble(Vector3.ZERO)
	# Even if an old offense _down_spot existed, a loose-ball whistle resolves the loose ball.
	_match._down_spot = LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(5.0, off_team)), _match.setup.arena)
	_match._has_down_spot = true
	_match._bus().match_play_ended.emit()
	assert_bool(_run(120, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()

	assert_int(_match.offense_team).is_equal(def_team)
	assert_float(_match.to_team_yd(_match.los_field_yd, off_team)).is_equal_approx(35.0, 0.6)
