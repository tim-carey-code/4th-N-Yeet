# Tests for the cosmetic spiral spin on a thrown pass (issue #216): the ball
# model turns about its long axis (Z, the flight axis) while the pass is in
# flight, and the physics never change — the flight path and the landing point
# are the same with the spin on as with it off, and the model faces the flight
# axis again once the ball is caught, lands or the play ends.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const OFFENSE := 0
const STEP := 1.0 / 60.0
const BALL_SCENE := "res://scenes/match/ball.tscn"
## A rate that turns the model clearly within a few steps (about 3 rev/s).
const SPIN := 20.0

var _bus: Node
var _ball: Ball
var _qb: Node3D
var _nodes: Array[Node] = []


func before_test() -> void:
	_bus = EventsScript.new()
	_ball = (load(BALL_SCENE) as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.team = OFFENSE
	_ball.human_team = OFFENSE
	_ball.line_of_scrimmage_z = 0.0
	_ball.attack_dir = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.spiral_spin_rad_per_s = SPIN
	# These read the whole solved arc: no early play at the receiver's hands.
	_ball.tuning.hands_reach_m = 0.0
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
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
	return _node(c, pos) as BallCatcher


func _snap() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


## Throws a bullet to a receiver and steps the flight, recording the ball's
## position every step. Stops at the landing: the returned sample of the last
## step is the arrival point.
func _throw_and_record(receiver: BallCatcher) -> Array[Vector3]:
	_ball.receivers_by_slot = [receiver]
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	var path: Array[Vector3] = []
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return path
		_ball.advance(STEP)
		path.append(_ball.global_position)
	return path


func _mesh() -> Node3D:
	return _ball.get_node(^"Mesh")


func test_spin_rate_is_a_data_value_not_a_constant() -> void:
	# The shipped tuning resource carries the rate, so the designer can tune it
	# without touching a script (issue #216 acceptance).
	var t: BallTuning = load("res://data/rules/ball_tuning.tres")
	assert_float(t.spiral_spin_rad_per_s).is_greater(0.0)


func test_thrown_ball_spins_about_the_long_axis() -> void:
	_snap()
	var wr := _catcher(Vector3(0, 0, 25))
	_ball.receivers_by_slot = [wr]
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	var mesh := _mesh()
	# Mid-flight: the model has turned about Z, the long axis, by rate * time.
	for i in 30:
		_ball.advance(STEP)
	var angle := SPIN * 30.0 * STEP
	var b := mesh.basis
	assert_vector(b.z).is_equal_approx(Vector3.BACK, Vector3.ONE * 0.001)
	assert_vector(b.x).is_equal_approx(Vector3(cos(angle), sin(angle), 0.0), Vector3.ONE * 0.001)
	assert_vector(b.y).is_equal_approx(Vector3(-sin(angle), cos(angle), 0.0), Vector3.ONE * 0.001)


func test_ball_does_not_spin_while_held() -> void:
	_snap()
	var mesh := _mesh()
	_ball.advance(STEP)
	var carry_basis := mesh.basis
	for i in 30:
		_ball.advance(STEP)
	assert_bool(mesh.basis.is_equal_approx(carry_basis)).is_true()


func test_a_holder_without_a_rig_carries_the_mesh_on_the_dominant_side() -> void:
	var player := _node(PlayerController.new(), Vector3(3, 0, -8)) as PlayerController
	player.rotation.y = PI / 3.0
	player.player_data = PlayerData.new()
	var mesh := _mesh()
	var visual_center := player.global_position + Vector3.UP * _ball.tuning.catch_height_m
	_ball.give_to(player)
	var right := player.global_basis.inverse() * (mesh.global_position - visual_center)
	assert_float(right.x).is_less(0.0)
	player.player_data.dominant_hand = PlayerData.Hand.LEFT
	_ball.give_to(player)
	var left := player.global_basis.inverse() * (mesh.global_position - visual_center)
	assert_vector(left).is_equal_approx(Vector3(-right.x, right.y, right.z), Vector3.ONE * 0.0001)
	assert_vector(_ball.global_position).is_equal_approx(visual_center, Vector3.ONE * 0.0001)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_ball.fumble()
	assert_bool(mesh.transform.is_equal_approx(Transform3D.IDENTITY)).is_true()
	assert_vector(_ball.global_position).is_equal_approx(visual_center, Vector3.ONE * 0.0001)


func test_the_shipped_rig_supplies_both_animated_hand_positions() -> void:
	var scene := load("res://scenes/match/player_capsule.tscn") as PackedScene
	var player := _node(scene.instantiate() as PlayerController, Vector3(3, 0, -8)) as PlayerController
	player.player_data = PlayerData.new()
	var c := BallCatcher.new()
	player.add_child(c)
	var skeleton := player.get_node(^"Visual").find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for hand: PlayerData.Hand in [PlayerData.Hand.RIGHT, PlayerData.Hand.LEFT]:
		player.player_data.dominant_hand = hand
		_ball.give_to(c)
		var bone := skeleton.find_bone("LeftHand" if hand == PlayerData.Hand.LEFT else "RightHand")
		assert_int(bone).is_greater_equal(0)
		var palm := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
		# Seated on the palm (#734): along the fingers by carry_grip_m, and out of
		# the palm far enough that the hand is not inside the ball.
		var at := palm.orthonormalized().affine_inverse() * _mesh().global_position
		var out := at.x if hand == PlayerData.Hand.LEFT else -at.x
		assert_float(at.y).is_equal_approx(_ball.tuning.carry_grip_m, 0.0001)
		assert_float(at.z).is_equal_approx(0.0, 0.0001)
		assert_float(out).is_between(_ball.tuning.ball_radius_m + _ball.tuning.carry_palm_skin_m - 0.0001,
				_ball.tuning.ball_half_length_m + _ball.tuning.carry_palm_skin_m)
		# Whoever holds it, CPU or human, his visual is told, so his fingers wrap it.
		assert_object((player.get_node(^"Visual") as PlayerVisual).held_ball()).is_same(_ball)


func test_lateral_pitch_does_not_spin() -> void:
	# The issue covers throws; a pitch is a different read and stays unspun.
	# Laterals need a BallCatcher carrier to pitch from.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	var carrier := _catcher(Vector3(0, 0, -5))
	_ball.give_to(carrier)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var mate := _catcher(Vector3(2, 0, -9))
	var mesh := _mesh()
	assert_bool(_ball.lateral()).is_true()
	for i in 10:
		if _ball.state != Ball.State.LATERAL:
			break
		_ball.advance(STEP)
	assert_bool(mesh.basis.is_equal_approx(Basis.IDENTITY)).is_true()


func test_flight_path_is_unchanged_by_spin() -> void:
	# Same throw twice, spin off then on: every recorded position matches, and
	# the whole path matches PassSolver's arc, so nothing about the flight
	# moved (issue #216 acceptance).
	var wr := _catcher(Vector3(3, 0, 22))

	_ball.tuning.spiral_spin_rad_per_s = 0.0
	_snap()
	var plain := _throw_and_record(wr)

	_ball.tuning.spiral_spin_rad_per_s = SPIN
	_snap()
	var spun := _throw_and_record(wr)

	assert_int(spun.size()).is_greater(10)
	assert_int(spun.size()).is_equal(plain.size())
	for i in plain.size():
		assert_vector(spun[i]).is_equal_approx(plain[i], Vector3.ONE * 0.000001)
	# And the shared path is the solved arc: from the release point, through
	# gravity, to the aimed height above the receiver.
	var from := _qb.global_position + Vector3.UP * _ball.tuning.release_height_m
	var aim := wr.global_position + Vector3.UP * _ball.tuning.catch_height_m
	var solution := PassSolver.throw_to(from, aim, Vector3.ZERO, _ball.pass_tuning, false)
	assert_bool(solution.valid).is_true()
	var gravity := _ball.pass_tuning.ball_gravity()
	for i in plain.size():
		var t := minf((i + 1) * STEP, solution.flight_time)
		assert_vector(plain[i]).is_equal_approx(
			PassSolver.position_at(from, solution.velocity, gravity, t, _ball.pass_tuning.air_drag), Vector3.ONE * 0.0001)
	# The landing point is the aim point, spin or no spin.
	assert_vector(plain[plain.size() - 1]).is_equal_approx(aim, Vector3.ONE * 0.0001)
	assert_vector(spun[spun.size() - 1]).is_equal_approx(aim, Vector3.ONE * 0.0001)


func test_spin_resets_when_the_pass_is_caught() -> void:
	_ball.tuning.catch_base = 1.0
	_snap()
	var wr := _catcher(Vector3(0, 0, 12))
	_ball.receivers_by_slot = [wr]
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_ball.advance(STEP)
	assert_bool(_mesh().basis.is_equal_approx(Basis.IDENTITY)).is_true()


func test_spin_resets_when_the_pass_falls_incomplete() -> void:
	# Nobody home: the catch chance is zero, so the ball lands and dies.
	_ball.tuning.catch_base = 0.0
	_ball.tuning.interception_base = 0.0
	_snap()
	var wr := _catcher(Vector3(0, 0, 25))
	_ball.receivers_by_slot = [wr]
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_ball.advance(STEP)
	assert_bool(_mesh().basis.is_equal_approx(Basis.IDENTITY)).is_true()


func test_spin_resets_when_the_play_ends_mid_flight() -> void:
	_snap()
	var wr := _catcher(Vector3(0, 0, 25))
	_ball.receivers_by_slot = [wr]
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	_ball.advance(STEP)
	assert_bool(_mesh().basis.is_equal_approx(Basis.IDENTITY)).is_false()
	# The whistle while the ball is in the air stops the spin and resets it.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_mesh().basis.is_equal_approx(Basis.IDENTITY)).is_true()
