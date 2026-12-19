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
	InstantThrows.apply(_ball)
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	for i in range(1, _bodies.size()):
		_ball.receivers_by_slot.append(_bodies[i].get_catcher())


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


func test_the_other_teams_pass_in_the_air_goes_to_the_defender_nearest_where_it_lands() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_ball.global_position = Vector3(0, 0, 0)
	_ball._start_flight(Vector3(0, 1, 0), Vector3(20, 5, 0), 9.8, 1.0)
	_ball.state = Ball.State.IN_FLIGHT
	_ball.team = 1
	var landing := _ball.position_in(_ball.flight_time_left())
	var expected: PlayerController = _bodies[0]
	for b: PlayerController in _bodies:
		if Vector2(b.global_position.x - landing.x, b.global_position.z - landing.z).length() \
				< Vector2(expected.global_position.x - landing.x, expected.global_position.z - landing.z).length():
			expected = b
	assert_object(hc.choose(_ball, _bodies)).is_same(expected)
	assert_object(expected).is_not_same(_bodies[0])


## Starts a pass from x=0 that comes down at landing_x on the ground line.
func _throw_landing_at(landing_x: float, target: BallCatcher = null) -> void:
	_ball.global_position = Vector3(0, 0, 0)
	_ball._start_flight(Vector3(0, 1, 0), Vector3(landing_x, 4.9, 0), 9.8, 1.0, target)
	_ball.state = Ball.State.IN_FLIGHT


func test_the_humans_own_pass_keeps_control_on_the_qb_so_the_receiver_runs_his_route() -> void:
	# Issue #193. On offense: the QB (body 0) throws to the receiver (body 2,
	# x=20). Control stays on the QB, so the receiver stays the AI's and keeps
	# running to the landing spot.
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_ball.team = 0
	_throw_landing_at(20.0)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[0])
	_ball.advance(0.5)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[0])
	hc.apply(hc.current, _bodies)
	assert_bool(_bodies[2].human_controlled).is_false()


func test_the_switch_button_takes_the_receiver_of_the_humans_own_pass() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_ball.team = 0
	_bodies[0].global_position.x = 20.0
	_throw_landing_at(20.0)
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[2])
	# Once taken, he stays the human's for the rest of the flight.
	_ball.advance(0.5)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])


func test_switch_prefers_the_intended_receiver_when_two_are_equidistant() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_throw_landing_at(15.0, _bodies[2].get_catcher())
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[2])


func test_an_own_lateral_keeps_the_passer_until_a_manual_switch() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_throw_landing_at(20.0, _bodies[2].get_catcher())
	_ball.state = Ball.State.LATERAL
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[0])
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[2])
	_ball.give_to(_bodies[2].get_catcher())
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])


func test_with_auto_switch_off_the_other_teams_pass_keeps_the_defender() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.auto_switch = false
	hc.current = _bodies[0]
	_ball.team = 1
	_throw_landing_at(30.0)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[0])
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[3])
	# Another press keeps the closest defender when he is already selected.
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[3])


func test_a_manual_switch_on_defense_also_uses_a_laterals_landing_spot() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_ball.team = 1
	_throw_landing_at(20.0)
	_ball.state = Ball.State.LATERAL
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[2])


func test_a_pass_toward_a_defender_moves_control_past_the_switch_margin() -> void:
	# On defense: the human holds body 1 and the other team's pass comes down by
	# body 3. The margin rule would keep body 1; a ball in the air does not.
	var hc := HumanControl.new(0, 100.0)
	hc.current = _bodies[1]
	_ball.team = 1
	_throw_landing_at(30.0)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[3])


func test_a_pass_that_lands_caught_by_the_human_team_makes_the_catcher_the_carrier() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_throw_landing_at(20.0)
	# In the air: still the QB (issue #193). Caught: the catcher.
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[0])
	_ball.give_to(_bodies[2])
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])
	# A later carrier change (a lateral caught) follows the ball.
	_ball.give_to(_bodies[3])
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[3])


func test_a_pass_that_lands_incomplete_hands_control_to_the_nearest_to_the_loose_ball() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[0]
	_throw_landing_at(20.0)
	hc.choose(_ball, _bodies)
	_ball.state = Ball.State.DEAD
	_ball.global_position = Vector3(21.0, 0, 0)
	# Dead: the margin rule again. Body 2 is 1 m away, he already holds control.
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])
	# Dropped and loose: nearest to the ball, no margin.
	_ball.state = Ball.State.LOOSE
	_ball.global_position = Vector3(31.0, 0, 0)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[3])


func test_a_pass_the_other_team_catches_keeps_the_defender_until_one_is_clearly_closer() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.current = _bodies[2]
	_throw_landing_at(20.0)
	hc.choose(_ball, _bodies)
	# An interception: the other team's player (not on this roster) holds it.
	var thief := Node3D.new()
	add_child(thief)
	thief.global_position = Vector3(16.0, 0, 0)
	_ball.team = 1
	_ball.give_to(thief)
	# Body 2 is 4 m off, body 1 is 6 m off: only 2 m better, no switch.
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])
	thief.global_position = Vector3(12.0, 0, 0)
	_ball.global_position = thief.global_position
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[1])
	remove_child(thief)
	thief.free()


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


## A run play before the handoff (#230): the QB holds the ball but nobody has
## the stick, so the QB and the back can meet on their own.
func test_a_pending_handoff_leaves_the_stick_off_the_qb_until_the_back_has_the_ball() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.handoff_pending = true
	_ball.give_to(_bodies[0])
	assert_object(hc.choose(_ball, _bodies)).is_null()
	assert_object(hc.current).is_null()
	# The handoff happens: the back holds the ball and the human has him at once.
	hc.handoff_pending = false
	_ball.give_to(_bodies[1])
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[1])


func test_reset_clears_a_pending_handoff() -> void:
	var hc := HumanControl.new(0, 3.0)
	hc.handoff_pending = true
	hc.reset()
	assert_bool(hc.handoff_pending).is_false()


## An opponent carrier holding the ball at x (not one of the human's bodies).
func _opponent_carrier_at(x: float) -> PlayerController:
	var c := PlayerController.new()
	c.human_controlled = false
	c.add_child(BallCatcher.new())
	add_child(c)
	c.global_position = Vector3(x, 0, 0)
	_ball.give_to(c)
	return c


func test_auto_switch_keeps_a_defender_lining_up_a_hit() -> void:
	var c := _opponent_carrier_at(7.0)
	var hc := HumanControl.new(0, 2.0)
	hc.switch_lock_m = 4.0
	hc.current = _bodies[0]
	# Body 0 is 7 m away: no lock, so body 1 (3 m away, 4 m better) takes over.
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[1])
	# Body 1 is 3.5 m away, inside the lock: body 2, half a meter away, does not
	# take over even though it is clearly closer.
	c.global_position = Vector3(13.0, 0, 0)
	hc.current = _bodies[1]
	(_bodies[1] as PlayerController).global_position = Vector3(9.5, 0, 0)
	_bodies[2].global_position = Vector3(13.0, 0, 0.5)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[1])
	c.get_parent().remove_child(c)
	c.free()


func test_a_manual_switch_still_works_inside_the_lock() -> void:
	var c := _opponent_carrier_at(11.0)
	var hc := HumanControl.new(0, 2.0)
	hc.switch_lock_m = 4.0
	hc.current = _bodies[1]
	assert_object(hc.choose(_ball, _bodies, true)).is_same(_bodies[2])
	c.get_parent().remove_child(c)
	c.free()


func test_no_lock_by_default() -> void:
	var c := _opponent_carrier_at(13.0)
	var hc := HumanControl.new(0, 2.0)
	hc.current = _bodies[1]
	(_bodies[1] as PlayerController).global_position = Vector3(9.5, 0, 0)
	_bodies[2].global_position = Vector3(13.0, 0, 0.5)
	assert_object(hc.choose(_ball, _bodies)).is_same(_bodies[2])
	c.get_parent().remove_child(c)
	c.free()
