# Tests for the pass landing-spot turf ring (issue #198): shown only while a
# pass is in the air, on the landing spot, in the thrower's team color, and gone
# once the ball is caught or dead.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _ball: Ball
var _ring: PassLandingRing
var _nodes: Array[Node] = []


func before_test() -> void:
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.team = 0
	_ball.human_team = 0
	_ball.attack_dir = 1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ring = PassLandingRing.new()
	_ring.team_colors = [Color(1, 0, 0), Color(0, 0, 1)]
	add_child(_ring)
	_ring.set_process(false)
	_ring.bind_ball(_ball)


func after_test() -> void:
	for n in _nodes + [_ball, _ring]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _throw() -> BallCatcher:
	var qb := _catcher(Vector3(0, 0, -5))
	var wr := _catcher(Vector3(0, 0, 12))
	_ball.receivers_by_slot = [wr]
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.give_to(qb)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	assert_bool(_ball.throw_to_slot(0, false)).is_true()
	return wr


func _catcher(pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = 0
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func test_shipped_tuning_is_valid() -> void:
	var t := load("res://data/match/landing_ring_tuning.tres") as LandingRingTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()


func test_hidden_while_ball_is_held() -> void:
	_ring.refresh()
	assert_bool(_ring.visible).is_false()


func test_shows_on_the_landing_spot_in_team_color_while_in_flight() -> void:
	_throw()
	_ball.advance(STEP * 5)
	var spot := _ball.position_in(_ball.flight_time_left())
	_ring.refresh()
	assert_bool(_ring.visible).is_true()
	assert_float(_ring.global_position.x).is_equal_approx(spot.x, 0.001)
	assert_float(_ring.global_position.z).is_equal_approx(spot.z, 0.001)
	assert_float(_ring.global_position.y).is_equal_approx(_ring.tuning.turf_y_m, 0.0001)
	var mesh := _ring.get_node("Ring") as MeshInstance3D
	var color := (mesh.material_override as StandardMaterial3D).albedo_color
	assert_float(color.r).is_equal(1.0)
	assert_float(color.b).is_equal(0.0)


func test_ring_does_not_move_during_the_flight_and_shrinks() -> void:
	_throw()
	_ring.refresh()
	var first := _ring.global_position
	var first_scale := (_ring.get_node("Ring") as Node3D).scale.x
	_ball.advance(STEP * 20)
	_ring.refresh()
	assert_float(_ring.global_position.distance_to(first)).is_less(0.01)
	assert_float((_ring.get_node("Ring") as Node3D).scale.x).is_less(first_scale)


func test_hides_once_the_pass_is_caught() -> void:
	_throw()
	_ring.refresh()
	assert_bool(_ring.visible).is_true()
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_ball.advance(STEP)
	_ring.refresh()
	assert_bool(_ring.visible).is_false()


func test_it_never_changes_the_ball() -> void:
	_throw()
	var before := _ball.flight_time_left()
	_ring.refresh()
	_ring.refresh()
	assert_float(_ball.flight_time_left()).is_equal(before)


func test_ring_uses_the_brightest_kit_color_not_a_dark_primary() -> void:
	var kit := UniformColors.new()
	kit.primary = Color("2B2F33")
	kit.secondary = Color("E8590C")
	kit.trim = Color("A7ADB2")
	var c := PassLandingRing.ring_color(kit)
	assert_float(c.get_luminance()).is_greater(kit.primary.get_luminance())
	assert_object(c).is_equal(kit.trim)


func test_ring_is_in_the_tree_and_visible_in_a_real_match_pass() -> void:
	# The match builds the ring with its HUD and shows it while a pass flies.
	var m := (load("res://scenes/match/match.tscn") as PackedScene).instantiate() as Match
	m.events = _bus
	m.human_team = -1
	m.auto_run = false
	m.auto_start = false
	m.quarter_length_override_sec = 120.0
	m.seed_value = 3
	add_child(m)
	await await_idle_frame()
	m.start()
	assert_object(m.landing_ring).is_not_null()
	assert_bool(m.landing_ring.is_inside_tree()).is_true()
	var seen := false
	for i in 60 * 100:
		m.step(1.0 / 60.0)
		if m.ball.state == Ball.State.IN_FLIGHT:
			m.landing_ring.refresh()
			seen = m.landing_ring.visible and m.landing_ring.is_visible_in_tree()
			if seen:
				assert_float(m.landing_ring.global_position.y).is_equal_approx(m.landing_ring.tuning.turf_y_m, 0.0001)
				break
	remove_child(m)
	m.free()
	assert_bool(seen).is_true()
