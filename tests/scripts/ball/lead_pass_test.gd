# Tests for lead passing (#275) on scripts/ball/ball.gd: the human QB's stick at
# the throw moves the landing point by up to pass_tuning.stick_lead_max_m,
# kept inside the walls. A zero lead (AI, neutral stick) is the plain throw.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := preload("res://data/arenas/capsule_7v7.tres")
const STEP := 1.0 / 60.0
## How close a landing must be to the expected spot, in meters (the solver
## accepts lead_tolerance_s of timing error).
const NEAR_M := 0.15

var _bus: Node
var _ball: Ball
var _qb: BallCatcher
var _wr: BallCatcher


func before_test() -> void:
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = 0
	_ball.human_team = 0
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_qb = _body(Vector3(0, 0, -5))
	_wr = _body(Vector3(0, 0, 15))
	_ball.receivers_by_slot = [_wr]
	_ball.pass_tuning = _ball.pass_tuning.duplicate()
	_ball.pass_tuning.stick_lead_max_m = 2.0
	_ball.pass_tuning.stick_lead_wall_inset_m = 1.0


func after_test() -> void:
	for n in [_ball, _qb, _wr]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_bus.free()


## Frees this fixture and builds a fresh one, to throw again from the start.
func _reset() -> void:
	after_test()
	before_test()


func _body(pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = 0
	add_child(c)
	c.global_position = pos
	return c


func _live() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


## Throws to slot 0 with this lead and returns where the pass comes down.
func _landing(is_lob: bool, lead: Vector3) -> Vector3:
	_live()
	assert_bool(_ball.throw_to_slot(0, is_lob, true, lead)).is_true()
	return _ball.position_in(_ball.flight_time_left() + 1.0)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func test_zero_lead_is_the_plain_throw() -> void:
	for is_lob in [true, false]:
		var plain := _landing(is_lob, Vector3.ZERO)
		var plain_time := _ball.flight_time_left()
		var plain_v := _ball._velocity
		_ball.give_to(_qb)
		_ball.state = Ball.State.HELD
		_ball._forward_pass_thrown = false
		assert_bool(_ball.throw_to_slot(0, is_lob)).is_true()
		assert_vector(_ball._velocity).is_equal(plain_v)
		assert_float(_ball.flight_time_left()).is_equal(plain_time)
		assert_vector(_ball.position_in(_ball.flight_time_left() + 1.0)).is_equal(plain)
		_reset()


func test_stick_directions_shift_the_landing_by_the_max() -> void:
	var max_m := _ball.pass_tuning.stick_lead_max_m
	for is_lob in [true, false]:
		for dir: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
			_reset()
			var plain := _flat(_landing(is_lob, Vector3.ZERO))
			_reset()
			var led := _flat(_landing(is_lob, dir))
			var shift := led - plain
			assert_float(shift.length()).is_equal_approx(max_m, NEAR_M)
			assert_float(shift.normalized().dot(dir)).is_greater(0.99)


func test_half_stick_shifts_half_as_far() -> void:
	var plain := _flat(_landing(true, Vector3.ZERO))
	_reset()
	var led := _flat(_landing(true, Vector3(0.5, 0, 0)))
	assert_float((led - plain).length()).is_equal_approx(1.0, NEAR_M)


func test_a_lead_over_full_length_is_capped_at_the_max() -> void:
	var plain := _flat(_landing(true, Vector3.ZERO))
	_reset()
	var led := _flat(_landing(true, Vector3(5, 0, 0)))
	assert_float((led - plain).length()).is_equal_approx(2.0, NEAR_M)


func test_a_lead_toward_the_wall_stops_inside_it() -> void:
	_ball.arena = ARENA
	var half_w := ARENA.total_width_m() / 2.0
	var inset := _ball.pass_tuning.stick_lead_wall_inset_m
	# The receiver is 0.5 m from where the inset line is, less than the 2 m lead.
	_wr.global_position = Vector3(half_w - inset - 0.5, 0.0, 15.0)
	var led := _landing(true, Vector3(1, 0, 0))
	assert_float(led.x).is_less_equal(half_w - inset + NEAR_M)
	assert_float(led.x).is_greater(half_w - inset - 1.0)


func test_no_arena_means_no_clamp() -> void:
	_ball.arena = null
	# Out past where any arena's wall would be, with the QB beside the receiver
	# so the throw stays inside the throw-power range (#265).
	_qb.global_position = Vector3(38.0, 0.0, -5.0)
	_wr.global_position = Vector3(40.0, 0.0, 15.0)
	var plain := _flat(_landing(true, Vector3.ZERO))
	_reset()
	_qb.global_position = Vector3(38.0, 0.0, -5.0)
	_wr.global_position = Vector3(40.0, 0.0, 15.0)
	var led := _flat(_landing(true, Vector3(1, 0, 0)))
	assert_float((led - plain).x).is_equal_approx(2.0, NEAR_M)


func test_max_zero_turns_the_lead_off() -> void:
	_ball.pass_tuning.stick_lead_max_m = 0.0
	var led := _landing(true, Vector3(1, 0, 0))
	_reset()
	_ball.pass_tuning.stick_lead_max_m = 0.0
	var plain := _landing(true, Vector3.ZERO)
	assert_vector(led).is_equal(plain)


func test_negative_lead_settings_fail_validation() -> void:
	var tuning := _ball.pass_tuning.duplicate() as PassTuning
	assert_array(tuning.validate()).is_empty()
	tuning.stick_lead_max_m = -0.1
	assert_array(tuning.validate()).has_size(1)
	tuning.stick_lead_max_m = 2.0
	tuning.stick_lead_wall_inset_m = -1.0
	assert_array(tuning.validate()).has_size(1)


func test_a_holder_with_no_stick_gives_no_lead() -> void:
	_live()
	assert_vector(_ball.human_lead_dir()).is_equal(Vector3.ZERO)


func test_an_ai_body_gives_no_lead() -> void:
	var body := auto_free(PlayerController.new()) as PlayerController
	body.human_controlled = false
	add_child(body)
	_ball.give_to(body)
	assert_vector(_ball.human_lead_dir()).is_equal(Vector3.ZERO)
	remove_child(body)
