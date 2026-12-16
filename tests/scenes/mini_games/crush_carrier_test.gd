# gdUnit4 tests for the Crush the Carrier scene: the free-for-all round, ball
# pickup, scoring while carrying, a hit that pops the ball loose, and the end.
extends GdUnitTestSuite

const SCENE := preload("res://scenes/mini_games/crush_carrier.tscn")
const TUNING := preload("res://data/rules/crush_carrier_tuning.tres")
const DT := 1.0 / 60.0


func _spawn(round_sec := 90.0) -> CrushCarrier:
	var game := SCENE.instantiate() as CrushCarrier
	game.with_presentation = false
	game.auto_run = false
	game.seed_value = 11
	var t := TUNING.duplicate() as CrushCarrierTuning
	t.round_sec = round_sec
	game.tuning = t
	game.main_menu_handler = func() -> void: pass
	add_child(game)
	auto_free(game)
	return game


## Hand steps; the loose ball is a rigid body, so the physics server must tick too.
func _run(game: CrushCarrier, seconds: float) -> void:
	for i in roundi(seconds / DT):
		game.step(DT)
		await get_tree().physics_frame


## Puts the ball in one player's hands right now.
func _give(game: CrushCarrier, i: int) -> void:
	game.ball.give_to(game.bodies[i].get_catcher())


func test_round_starts_with_everyone_on_a_ring_and_the_ball_loose() -> void:
	var game := _spawn()
	assert_int(game.bodies.size()).is_equal(TUNING.player_count)
	assert_int(game.ball.state).is_equal(Ball.State.LOOSE)
	assert_int(game.carrier_index()).is_equal(-1)
	for body in game.bodies:
		var flat := Vector2(body.global_position.x, body.global_position.z).length()
		assert_float(flat).is_equal_approx(TUNING.spawn_radius_m, 0.2)
	assert_bool(game.bodies[0].human_controlled).is_true()
	for i in range(1, game.bodies.size()):
		assert_bool(game.bodies[i].human_controlled).is_false()


func test_cpu_players_race_for_the_loose_ball_and_someone_picks_it_up() -> void:
	var game := _spawn()
	await _run(game, 4.0)
	assert_int(game.carrier_index()).is_greater(0)


func test_holding_the_ball_scores_over_time() -> void:
	var game := _spawn()
	_give(game, 2)
	assert_int(game.carrier_index()).is_equal(2)
	game.step(DT)
	var before := game.score.scores[2]
	await _run(game, 1.0)
	assert_int(game.score.scores[2]).is_greater(before)


func test_a_tackle_pops_the_ball_loose_and_pays_the_hitter() -> void:
	var game := _spawn()
	var t := game.tackle.tuning.duplicate() as TackleTuning
	# Rig the contest: a sure wrap, no fumble, no moves.
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.big_hit_base = 0.0
	t.wrap_base = 1.0
	t.wrap_fumble_chance = 0.0
	t.big_hit_fumble_chance = 0.0
	game.tackle.tuning = t
	_give(game, 1)
	game.step(DT)
	var carrier := game.bodies[1]
	var hitter := game.bodies[2]
	hitter.global_position = carrier.global_position + Vector3(0.8, 0.0, 0.0)
	var c := TackleParticipant.create(90.0, 0.0)
	var h := TackleParticipant.create(95.0, 6.0)
	var outcome := game.tackle.attempt_tackle(carrier, c, hitter, h, Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.WRAP)
	assert_int(game.score.scores[2]).is_greater_equal(TUNING.points_wrap)
	assert_bool(game.is_down(1)).is_true()
	assert_bool(game.can_pick_up(1)).is_false()
	await get_tree().process_frame  # the pop is deferred
	assert_int(game.ball.state).is_equal(Ball.State.LOOSE)
	# The tackler's pickup lock runs out before the carrier's.
	await _run(game, TUNING.tackler_pickup_lock_sec + 0.1)
	assert_bool(game.can_pick_up(2) or game.carrier_index() == 2).is_true()
	# The next hit counts again: the Tackle was re-armed.
	await _run(game, TUNING.carrier_down_sec)
	assert_bool(game.is_down(1)).is_false()


func test_time_up_ends_the_round_once() -> void:
	var game := _spawn(1.0)
	var finals: Array = []
	game.round_finished.connect(func(scores: Array[int]) -> void: finals.append(scores))
	await _run(game, 1.5)
	assert_bool(game.finished).is_true()
	assert_int(finals.size()).is_equal(1)
	assert_int((finals[0] as Array).size()).is_equal(TUNING.player_count)
	game.play_again()
	assert_bool(game.finished).is_false()
	assert_float(game.time_left).is_equal(1.0)
	assert_int(game.score.scores[0]).is_equal(0)
