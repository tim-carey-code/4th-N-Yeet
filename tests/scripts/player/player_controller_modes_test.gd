# The #607/#608 movement tunings are switched on in PlayerController: role speed
# caps, direction cones, the capped turn rate, angle-banded cuts and momentum carry.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _nodes: Array = []


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(configure := Callable()) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = false
	b.set_physics_process(false)
	if configure.is_valid():
		configure.call(b)
	add_child(b)
	_nodes.append(b)
	return b


func _flat_speed(b: PlayerController) -> float:
	return Vector2(b.velocity.x, b.velocity.z).length()


func _run(b: PlayerController, dir: Vector3, seconds: float) -> float:
	b.move_command = dir
	for i in int(seconds / STEP):
		b.physics_step(STEP)
	return _flat_speed(b)


func test_a_default_body_has_the_movement_tunings_on() -> void:
	var b := _body()
	assert_object(b.movement.mode_tuning).is_not_null()
	assert_object(b.movement.cut_table).is_not_null()
	assert_object(b.movement.momentum_carry).is_not_null()
	assert_int(b.movement.mode).is_equal(MovementModeTuning.Mode.LIMITED_TURN)


func test_a_null_tuning_leaves_that_part_off() -> void:
	var b := _body(func(x: PlayerController) -> void:
		x.mode_tuning = null
		x.cut_table = null
		x.momentum_tuning = null)
	assert_object(b.movement.mode_tuning).is_null()
	assert_object(b.movement.cut_table).is_null()
	assert_object(b.movement.momentum_carry).is_null()


func test_a_body_without_the_ball_gets_the_default_cap_and_the_carrier_the_carrier_cap() -> void:
	var runner := _body()
	runner.physics_step(STEP)
	assert_float(runner.movement.role_speed_cap).is_equal(runner.mode_tuning.default_role_speed_cap)
	var carrier := _body(func(x: PlayerController) -> void: x.carrier_moves_need_ball = false)
	carrier.physics_step(STEP)
	assert_float(carrier.movement.role_speed_cap).is_equal(carrier.mode_tuning.carrier_speed_cap)


func test_facing_follows_the_body_which_looks_along_plus_z() -> void:
	var b := _body()
	b.physics_step(STEP)
	assert_vector(b.movement.facing_dir).is_equal_approx(Vector3(0, 0, 1), Vector3(0.001, 0.001, 0.001))
	b.rotation.y = PI * 0.5
	b.physics_step(STEP)
	assert_vector(b.movement.facing_dir).is_equal_approx(Vector3(1, 0, 0), Vector3(0.001, 0.001, 0.001))


func test_the_role_cap_limits_a_runner_below_top_speed() -> void:
	var runner := _body()
	var speed: float = _run(runner, Vector3(0, 0, 1), 1.5)
	var cap: float = runner.tuning.top_speed_mps * runner.mode_tuning.default_role_speed_cap
	assert_float(speed).is_less_equal(cap + 0.01)
	assert_float(speed).is_greater(cap * 0.9)


func test_a_carrier_may_run_faster_than_a_body_without_the_ball() -> void:
	var runner := _body()
	var carrier := _body(func(x: PlayerController) -> void: x.carrier_moves_need_ball = false)
	var runner_speed: float = _run(runner, Vector3(0, 0, 1), 1.5)
	var carrier_speed: float = _run(carrier, Vector3(0, 0, 1), 1.5)
	assert_float(carrier_speed).is_greater(runner_speed)


func test_with_the_mode_tuning_off_a_runner_reaches_full_top_speed() -> void:
	var free := _body(func(x: PlayerController) -> void: x.mode_tuning = null)
	var speed: float = _run(free, Vector3(0, 0, 1), 1.5)
	assert_float(speed).is_greater(free.tuning.top_speed_mps * 0.98)


func test_agility_follows_the_rating() -> void:
	var sharp := PlayerData.new()
	sharp.agility = 99
	var slow := PlayerData.new()
	slow.agility = 40
	var a := _body(func(x: PlayerController) -> void: x.player_data = sharp)
	var b := _body(func(x: PlayerController) -> void: x.player_data = slow)
	a.physics_step(STEP)
	b.physics_step(STEP)
	assert_float(a.movement.agility_share).is_equal_approx(1.0, 0.001)
	assert_float(b.movement.agility_share).is_equal_approx(0.0, 0.001)


func test_an_unrated_body_has_middle_agility() -> void:
	var b := _body()
	b.physics_step(STEP)
	assert_float(b.movement.agility_share).is_equal(0.5)


func test_a_pursuing_defender_closes_on_a_same_rating_carrier_in_the_open() -> void:
	var carrier := _body(func(x: PlayerController) -> void:
		x.carrier_moves_need_ball = false
		x.global_position = Vector3(0.0, 0.0, 3.0))
	var defender := _body(func(x: PlayerController) -> void:
		x.is_pursuing = true
		x.global_position = Vector3(0.0, 0.0, 0.0))
	carrier.move_command = Vector3(0.0, 0.0, 1.0)
	carrier.turbo_command = true
	defender.move_command = Vector3(0.0, 0.0, 1.0)
	defender.turbo_command = true
	var initial_gap := carrier.global_position.z - defender.global_position.z
	for _i in int(2.5 / STEP):
		carrier.physics_step(STEP)
		defender.physics_step(STEP)
	var final_gap := carrier.global_position.z - defender.global_position.z
	assert_float(defender.movement.role_speed_cap).is_equal_approx(
			defender.mode_tuning.pursuit_speed_cap, 0.001)
	assert_float(final_gap).is_less(initial_gap)


## A live ball held by an offense catcher; returns [ball, defender] with the defender
## (team 1) wired to it, so is_defending_carrier() reads the real ball state.
func _live_ball_and_defender() -> Array:
	var ball := (load("res://scenes/match/ball.tscn") as PackedScene).instantiate() as Ball
	ball.events = _bus
	ball.team = 0
	ball.human_team = 0
	ball.line_of_scrimmage_z = 0.0
	ball.attack_dir = 1
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)
	_nodes.append(ball)
	var qb := BallCatcher.new()
	qb.team = 0
	add_child(qb)
	qb.global_position = Vector3(0.0, 0.0, -5.0)
	_nodes.append(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var defender := _body(func(x: PlayerController) -> void:
		x.ball = ball
		var c := BallCatcher.new()
		c.team = 1
		x.add_child(c))
	return [ball, defender]


func test_coverage_does_not_get_the_pursuit_cap_while_the_passer_can_still_throw() -> void:
	var pair := _live_ball_and_defender()
	var ball := pair[0] as Ball
	var defender := pair[1] as PlayerController
	assert_bool(ball.can_throw()).is_true()
	assert_bool(defender.is_defending_carrier()).is_false()
	defender.physics_step(STEP)
	assert_float(defender.movement.role_speed_cap).is_equal_approx(
			defender.mode_tuning.default_role_speed_cap, 0.001)


func test_defenders_chase_once_no_forward_pass_can_be_thrown() -> void:
	var pair := _live_ball_and_defender()
	var ball := pair[0] as Ball
	var defender := pair[1] as PlayerController
	ball.forward_passes_disabled = true  # a handoff or a run across the line
	assert_bool(ball.can_throw()).is_false()
	assert_bool(defender.is_defending_carrier()).is_true()
	defender.physics_step(STEP)
	assert_float(defender.movement.role_speed_cap).is_equal_approx(
			defender.mode_tuning.pursuit_speed_cap, 0.001)


func test_dive_landing_only_ends_play_while_still_holding_ball() -> void:
	var pair := _live_ball_and_defender()
	var ball := pair[0] as Ball
	var carrier := _body(func(x: PlayerController) -> void:
		x.ball = ball
		var c := BallCatcher.new()
		c.team = 0
		x.add_child(c))
	var teammate := _body(func(x: PlayerController) -> void:
		x.ball = ball
		var c := BallCatcher.new()
		c.team = 0
		x.add_child(c))
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	ball.give_to(carrier)

	var landed := [0]
	var ended := [0]
	carrier.dive_landed.connect(func() -> void: landed[0] += 1)
	_bus.match_play_ended.connect(func() -> void: ended[0] += 1)

	carrier.carrier_moves.start_dive(Vector3.BACK)
	# Lose the ball mid-dive before landing: landing must not whistle the play dead.
	ball.give_to(teammate)
	for i in 120:
		carrier.physics_step(STEP)
		if landed[0] > 0:
			break
	assert_int(landed[0]).is_equal(1)
	assert_int(ended[0]).is_equal(0)

	# Keep the ball through landing: landing DOES whistle the play dead.
	carrier.carrier_moves.reset()
	ball.give_to(carrier)
	carrier.carrier_moves.start_dive(Vector3.BACK)
	for i in 120:
		carrier.physics_step(STEP)
		if landed[0] > 1:
			break
	assert_int(landed[0]).is_equal(2)
	assert_int(ended[0]).is_equal(1)
