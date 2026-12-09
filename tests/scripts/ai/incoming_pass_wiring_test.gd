# Tests for IncomingPassWiring (issue #83): in a live match, a thrown pass sets
# PlayerController.incoming_ball on every player with a BallCatcher (both teams,
# human or AI) and settling the pass or leaving LIVE clears it, so an AI
# receiver at a wall wall-catches a pass over their head. Real field walls,
# capsule players, Ball and MatchStateMachine on a test bus, stepped by hand.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const OFFENSE := 0
const DEFENSE := 1

var _bus: Node
var _msm: MatchStateMachine
var _field: Field
var _ball: Ball
var _wiring: IncomingPassWiring
var _arena: ArenaData
var _nodes: Array[Node] = []
var _log: Array = []
var _dt: float
var _qb: PlayerController
var _receiver: PlayerController
var _defender: PlayerController
var _human: PlayerController


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_log.clear()
	_bus = EventsScript.new()
	_arena = (load(CAPSULE_7V7) as ArenaData).duplicate() as ArenaData
	var surfaces := PackedInt32Array(_arena.wall_surfaces)
	surfaces[ArenaData.Wall.LEFT_SIDE] = ArenaData.WallSurface.CONCRETE
	_arena.wall_surfaces = surfaces
	_field = Field.new()
	_field.arena = _arena
	add_child(_field)
	_msm = MatchStateMachine.new()
	_msm.events = _bus
	add_child(_msm)
	_ball = BALL_SCENE.instantiate() as Ball
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.human_team = -1
	_ball.team = OFFENSE
	_ball.attack_dir = 1
	_ball.line_of_scrimmage_z = 0.0
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.caught.connect(func(c: BallCatcher) -> void: _log.append(["caught", c]))
	_ball.wall_caught.connect(func(c: BallCatcher) -> void: _log.append(["wall_caught", c]))
	_ball.incomplete.connect(func() -> void: _log.append(["incomplete"]))
	_wiring = IncomingPassWiring.new()
	_wiring.events = _bus
	_wiring.ball = _ball
	add_child(_wiring)


func after_test() -> void:
	for n: Variant in [_wiring] + _nodes + [_ball, _msm, _field]:
		if is_instance_valid(n) and (n as Node).get_parent() != null:
			(n as Node).get_parent().remove_child(n)
			(n as Node).free()
	_nodes.clear()
	_bus.free()


func _player(team: int, pos: Vector3, human := false) -> PlayerController:
	var p := PLAYER_SCENE.instantiate() as PlayerController
	p.events = _bus
	p.human_controlled = human
	var c := BallCatcher.new()
	c.team = team
	p.add_child(c)
	add_child(p)
	p.set_physics_process(false)
	p.global_position = pos
	_nodes.append(p)
	return p


## QB behind the line in the middle, a receiver standing 0.8 m in from the left
## (+X) concrete wall downfield, a defender and a human-controlled teammate.
func _line_up() -> void:
	var half_width := _arena.total_width_m() / 2.0
	_qb = _player(OFFENSE, Vector3(0, 0, -5))
	_receiver = _player(OFFENSE, Vector3(half_width - 0.8, 0, 10))
	_defender = _player(DEFENSE, Vector3(-5, 0, 12))
	_human = _player(OFFENSE, Vector3(-8, 0, 2), true)
	await await_idle_frame()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ball.receivers_by_slot = [_receiver.get_catcher()]
	_ball.give_to(_qb)


func _snap() -> void:
	_msm.start_match()
	_msm.lock_play_calls()
	_msm.snap_ball()


## Steps every body and the ball together until the ball stops flying.
func _play_out() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		for n in _nodes:
			(n as PlayerController).physics_step(_dt)
		_ball.advance(_dt)


func _kinds() -> Array:
	return _log.map(func(e: Array) -> String: return e[0])


func test_throw_tells_every_player_on_both_teams() -> void:
	await _line_up()
	_snap()
	assert_object(_receiver.incoming_ball).is_null()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	for p: PlayerController in [_qb, _receiver, _defender, _human]:
		assert_object(p.incoming_ball).is_same(_ball)
	assert_int(_wiring.told_players().size()).is_equal(4)
	# Only the throwing team's players count it as their pass in the air.
	assert_bool(_receiver.pass_incoming()).is_true()
	assert_bool(_human.pass_incoming()).is_true()
	assert_bool(_defender.pass_incoming()).is_false()


func test_ai_receiver_at_a_wall_wall_catches_an_overthrown_pass() -> void:
	await _line_up()
	# No overthrows in the game yet: aim the pass over the receiver's
	# standing reach, inside the wall catch's extra reach.
	var c := _receiver.get_catcher()
	_ball.tuning.catch_height_m = c.reach_m + _receiver.wall_tuning.wall_catch_reach_bonus_m * 0.5
	var leaps := [0]
	_receiver.wall_catch_started.connect(func(_n: Vector3) -> void: leaps[0] += 1)
	_snap()
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_play_out()
	assert_int(leaps[0]).is_equal(1)
	assert_array(_kinds()).contains_exactly(["wall_caught", "caught"])
	assert_object(_log[0][1]).is_same(c)
	assert_object(_ball.holder).is_same(c)
	# Settled: nobody has a pass in the air any more.
	for p: PlayerController in [_qb, _receiver, _defender, _human]:
		assert_object(p.incoming_ball).is_null()


func test_ai_receiver_at_a_wall_leaps_for_a_normal_pass() -> void:
	await _line_up()
	var leaps := [0]
	_receiver.wall_catch_started.connect(func(_n: Vector3) -> void: leaps[0] += 1)
	_snap()
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_play_out()
	assert_int(leaps[0]).is_equal(1)
	assert_object(_ball.holder).is_same(_receiver.get_catcher())


func test_without_the_wiring_the_same_pass_is_not_wall_caught() -> void:
	_wiring.get_parent().remove_child(_wiring)
	_wiring.free()
	_wiring = null
	await _line_up()
	var c := _receiver.get_catcher()
	_ball.tuning.catch_height_m = c.reach_m + _receiver.wall_tuning.wall_catch_reach_bonus_m * 0.5
	_snap()
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_play_out()
	assert_array(_kinds()).contains_exactly(["incomplete"])


func test_incomplete_pass_clears_it() -> void:
	await _line_up()
	# Far over everyone's reach: the pass falls incomplete.
	_ball.tuning.catch_height_m = 6.0
	_snap()
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_play_out()
	assert_array(_kinds()).contains_exactly(["incomplete"])
	for p: PlayerController in [_qb, _receiver, _defender, _human]:
		assert_object(p.incoming_ball).is_null()
	assert_array(_wiring.told_players()).is_empty()


func test_leaving_live_clears_it_between_plays() -> void:
	await _line_up()
	_snap()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_object(_receiver.incoming_ball).is_same(_ball)
	# The play is whistled while the ball is still in the air.
	_msm.end_play()
	for p: PlayerController in [_qb, _receiver, _defender, _human]:
		assert_object(p.incoming_ball).is_null()


func test_human_receiver_gets_it_so_jump_can_wall_catch() -> void:
	await _line_up()
	_ball.receivers_by_slot = [_human.get_catcher()]
	_snap()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_object(_human.incoming_ball).is_same(_ball)
	assert_bool(_human.pass_incoming()).is_true()


func test_leaves_another_balls_incoming_alone() -> void:
	await _line_up()
	var other := BALL_SCENE.instantiate() as Ball
	_nodes.append(other)
	_snap()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	_defender.incoming_ball = other
	_msm.end_play()
	assert_object(_defender.incoming_ball).is_same(other)
	_nodes.erase(other)
	other.free()
