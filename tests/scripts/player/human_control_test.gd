# Tests for HumanControl (issue #28): which body the human plays.
extends GdUnitTestSuite

var _bodies: Array = []
var _ball: Ball


func before_test() -> void:
	_bodies.clear()
	for i in 4:
		var b := PlayerController.new()
		b.human_controlled = false
		b.add_child(BallCatcher.new())
		add_child(b)
		b.global_position = Vector3(i * 10.0, 0, 0)
		_bodies.append(b)
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)


func after_test() -> void:
	for n in _bodies + [_ball]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()


func _ball_at(x: float) -> void:
	_ball.state = Ball.State.LOOSE
	_ball.holder = null
	_ball.global_position = Vector3(x, 0, 0)


func test_the_carrier_is_always_the_one() -> void:
	var hc := HumanControl.new(0, 3.0)
	_ball.give_to(_bodies[3])
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[3])


func test_a_loose_ball_goes_to_the_nearest_teammate() -> void:
	var hc := HumanControl.new(0, 3.0)
	_ball_at(11.0)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[1])


func test_control_sticks_until_another_is_clearly_closer() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	# A ball held by the other team: a dead ball isn't loose, so use a state
	# that keeps the margin rule (DEAD).
	_ball.state = Ball.State.DEAD
	_ball.holder = null
	_ball.global_position = Vector3(5.5, 0, 0)
	# Body 1 is 4.5 away, body 0 is 5.5: only 1 m better, so no switch.
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[0])
	_ball.global_position = Vector3(8.0, 0, 0)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[1])


func test_switch_jumps_to_the_nearest_other_body() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[1]
	_ball.state = Ball.State.DEAD
	_ball.holder = null
	_ball.global_position = Vector3(11.0, 0, 0)
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[2])


func test_apply_sets_exactly_one() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.apply(_bodies[2], _bodies)
	assert_int(_bodies.filter(func(b: PlayerController) -> bool: return b.human_controlled).size()).is_equal(1)
	assert_bool((_bodies[2] as PlayerController).human_controlled).is_true()
	hc.apply(null, _bodies)
	assert_int(_bodies.filter(func(b: PlayerController) -> bool: return b.human_controlled).size()).is_equal(0)


func test_a_pass_in_the_air_goes_to_the_teammate_nearest_where_it_lands() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_ball.global_position = Vector3(0, 0, 0)
	_ball._start_flight(Vector3(0, 1, 0), Vector3(20, 5, 0), 9.8, 1.0)
	_ball.state = Ball.State.IN_FLIGHT
	var landing := _ball.position_in(_ball.flight_time_left())
	var expected: PlayerController = _bodies[0]
	for b: PlayerController in _bodies:
		if Vector2(b.global_position.x - landing.x, b.global_position.z - landing.z).length() \
				< Vector2(expected.global_position.x - landing.x, expected.global_position.z - landing.z).length():
			expected = b
	assert_object(hc.choose(_ball, _bodies)).is_same(expected)
	assert_object(expected).is_not_same(_bodies[0])


func test_reset_forgets_the_last_body() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[2]
	hc.reset()
	assert_object(hc.current).is_null()


# --- Issue #120: auto-switch option and pre-snap cycling ---

func test_with_auto_switch_off_the_defender_stays_until_the_button() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.auto_switch = false
	hc.current = _bodies[0]
	# The other team holds the ball, right next to body 3.
	var carrier := PlayerController.new()
	carrier.human_controlled = false
	add_child(carrier)
	carrier.global_position = Vector3(30, 0, 0)
	_bodies.append(carrier)
	_ball.give_to(carrier)
	var roster := _bodies.slice(0, 4)
	assert_object(hc.choose(_ball, roster)).is_same(_bodies[0])
	# The button still switches, to the nearest other defender.
	assert_object(hc.choose(_ball, roster, true)).is_same(_bodies[3])
	# And with the option on, control moves by itself.
	hc.auto_switch = true
	hc.current = _bodies[0]
	assert_object(hc.choose(_ball, roster)).is_same(_bodies[3])


func test_auto_switch_off_still_gives_the_ball_carrier() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.auto_switch = false
	hc.current = _bodies[0]
	_ball.give_to(_bodies[2])
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])


func test_cycle_walks_through_the_defenders_and_wraps() -> void:
	var hc := HumanControl.new(0, 3.0)
	assert_object(hc.cycle(_bodies)).is_same(_bodies[0])
	assert_object(hc.cycle(_bodies)).is_same(_bodies[1])
	hc.current = _bodies[3]
	assert_object(hc.cycle(_bodies)).is_same(_bodies[0])
	assert_object(hc.cycle([])).is_null()
