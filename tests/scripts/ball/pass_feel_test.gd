# Tests for the passing rework (2026-12): passes are played where they meet the
# receiver's hands, a thrown ball points along its path, and an incomplete pass
# keeps falling and tumbles to rest instead of freezing in the air.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const OFFENSE := 0
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _qb: Node3D
var _nodes: Array[Node] = []
var _log: Array = []


func before_test() -> void:
	_log.clear()
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 3
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.team = OFFENSE
	_ball.human_team = OFFENSE
	_ball.line_of_scrimmage_z = 0.0
	_ball.attack_dir = 1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.caught.connect(func(c: BallCatcher) -> void: _log.append(["caught", c]))
	_ball.incomplete.connect(func() -> void: _log.append(["incomplete"]))
	_qb = _node(Node3D.new(), Vector3(0, 0, -5))


func after_test() -> void:
	for n in _nodes + [_ball]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _node(n: Node3D, pos: Vector3) -> Node3D:
	add_child(n)
	n.global_position = pos
	_nodes.append(n)
	return n


func _catcher(pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = OFFENSE
	c.catching = 100
	return _node(c, pos) as BallCatcher


func _snap() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func test_a_bullet_is_caught_where_it_meets_a_receiver_who_stopped_short() -> void:
	# He is running upfield when the bullet goes, then pulls up: the ball is led
	# past him, but it flies right by his hands on the way.
	var wr := _catcher(Vector3(0, 0, 12))
	wr.velocity = Vector3(0, 0, 6)
	_ball.receivers_by_slot = [wr]
	_snap()
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	wr.velocity = Vector3.ZERO
	var landing := _ball.position_in(_ball.flight_time_left())
	assert_float(landing.z - wr.global_position.z).is_greater(_ball.tuning.catch_radius_m)
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_ball.advance(STEP)
	assert_array(_log.back()).is_equal(["caught", wr])


func test_hands_check_off_keeps_the_old_miss() -> void:
	_ball.tuning.hands_reach_m = 0.0
	var wr := _catcher(Vector3(0, 0, 12))
	wr.velocity = Vector3(0, 0, 6)
	_ball.receivers_by_slot = [wr]
	_snap()
	_ball.throw_to_slot(0, false)
	wr.velocity = Vector3.ZERO
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_ball.advance(STEP)
	assert_array(_log.back()).is_equal(["incomplete"])


func test_a_pass_points_along_its_path() -> void:
	var wr := _catcher(Vector3(10, 0, 10))
	_ball.receivers_by_slot = [wr]
	_snap()
	_ball.throw_to_slot(0, true)
	for i in 10:
		_ball.advance(STEP)
		var along := _ball.arrival_velocity().normalized()
		# The model's long axis is local Z.
		assert_float(absf(_ball.global_basis.z.normalized().dot(along))).is_greater(0.99)


func test_an_incomplete_pass_falls_and_comes_to_rest_on_the_turf() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	floor_body.collision_layer = 1
	_node(floor_body, Vector3.ZERO)
	_ball.set_physics_process(true)
	var wr := _catcher(Vector3(0, 0, 15))
	_ball.receivers_by_slot = [wr]
	_snap()
	_ball.throw_to_slot(0, false)
	wr.global_position = Vector3(15, 0, 15)
	for i in 600:
		await get_tree().physics_frame
		if _ball.state == Ball.State.DEAD:
			break
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	var came_down_at := _ball.global_position.y
	assert_float(came_down_at).is_greater(1.0)
	for i in 240:
		await get_tree().physics_frame
	assert_float(_ball.global_position.y).is_less(0.4)
	# A dead ball is nobody's: still dead, still not held.
	assert_int(_ball.state).is_equal(Ball.State.DEAD)
	assert_object(_ball.holder).is_null()
	# The next snap puts it back in hand.
	_snap()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
