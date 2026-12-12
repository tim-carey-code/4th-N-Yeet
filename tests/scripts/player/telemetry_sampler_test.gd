# Tests for TelemetrySampler (issue #616): the read-only snapshot shared by the
# F3 panel and the headless drill logger. It reads the same live values the
# panel shows, tolerates missing nodes, reuses itself without leftovers, and
# never writes to what it reads.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")

const HOME := 0

var _bus: Node
var _match: Match


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make() -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = HOME
	add_child(_match)
	await await_idle_frame()
	return _match


func test_reads_speed_turbo_and_scales_from_the_live_body() -> void:
	var m := await _make()
	var body := m.rosters[HOME][0] as PlayerController
	var top := body.movement.tuning.top_speed_mps
	body.movement.velocity = Vector3(top * 0.5, 0.0, 0.0)
	body.movement.turbo = 0.5
	var t := TelemetrySampler.new()
	t.sample(body, m.ball, null)
	assert_bool(t.has_body).is_true()
	assert_bool(t.has_movement).is_true()
	assert_float(t.speed).is_equal_approx(body.movement.get_speed(), 0.0001)
	assert_float(t.top_speed).is_equal(top)
	assert_float(t.speed_fraction).is_equal_approx(0.5, 0.0001)
	assert_float(t.turbo).is_equal(0.5)
	assert_bool(t.turbo_active).is_equal(body.movement.is_turbo_active())
	assert_float(t.speed_scale).is_equal(body.movement.speed_scale)
	assert_float(t.hold_scale).is_equal(body.movement.hold_scale)
	assert_float(t.turbo_scale).is_equal(
			body.movement.tuning.turbo_multiplier if t.turbo_active else 1.0)


func test_reads_position_velocity_and_heading() -> void:
	var m := await _make()
	var body := m.rosters[HOME][0] as PlayerController
	body.movement.velocity = Vector3(5.0, 0.0, 0.0)
	var t := TelemetrySampler.new()
	t.sample(body, null, null)
	assert_that(t.position).is_equal(body.global_position)
	assert_that(t.velocity).is_equal(Vector3(5.0, 0.0, 0.0))
	assert_float(t.heading_deg).is_equal_approx(90.0, 0.001)
	body.movement.velocity = Vector3.ZERO
	t.sample(body, null, null)
	assert_float(t.heading_deg).is_equal(0.0)


func test_reads_the_move_state_and_window() -> void:
	var m := await _make()
	var body := m.rosters[HOME][0] as PlayerController
	body.carrier_moves.start_juke(1, Vector3(6.0, 0.0, 0.0), true)
	var t := TelemetrySampler.new()
	t.sample(body, null, null)
	assert_bool(t.has_moves).is_true()
	assert_int(t.move_state).is_equal(CarrierMoves.State.JUKE)
	assert_float(t.move_time_left_s).is_equal_approx(body.carrier_moves.move_time_left_s(), 0.0001)
	assert_float(t.move_time_left_s).is_greater(0.0)
	assert_bool(t.is_style_move).is_true()


func test_reads_ball_state_and_holder_team() -> void:
	var m := await _make()
	var body := m.rosters[HOME][0] as PlayerController
	m.ball.give_to(body)
	var t := TelemetrySampler.new()
	t.sample(body, m.ball, null)
	assert_bool(t.has_ball).is_true()
	assert_int(t.ball_state).is_equal(Ball.State.HELD)
	assert_int(t.ball_holder_team).is_equal(HOME)


func test_missing_nodes_leave_defaults_and_no_flags() -> void:
	var t := TelemetrySampler.new()
	t.sample(null, null, null)
	assert_bool(t.has_body).is_false()
	assert_bool(t.has_movement).is_false()
	assert_bool(t.has_moves).is_false()
	assert_bool(t.has_wall).is_false()
	assert_bool(t.has_tackle).is_false()
	assert_bool(t.has_ball).is_false()
	assert_int(t.ball_holder_team).is_equal(TelemetrySampler.NO_TEAM)
	assert_float(t.speed).is_equal(0.0)


func test_sampling_nothing_after_a_body_clears_the_old_values() -> void:
	var m := await _make()
	var body := m.rosters[HOME][0] as PlayerController
	body.movement.velocity = Vector3(0.0, 0.0, 4.0)
	body.carrier_moves.start_juke(1, Vector3(6.0, 0.0, 0.0), true)
	var t := TelemetrySampler.new()
	t.sample(body, null, null)
	assert_float(t.speed).is_greater(0.0)
	t.sample(null, null, null)
	assert_float(t.speed).is_equal(0.0)
	assert_int(t.move_state).is_equal(CarrierMoves.State.NONE)
	assert_bool(t.is_style_move).is_false()
	assert_that(t.velocity).is_equal(Vector3.ZERO)


func test_sample_never_writes_what_it_reads() -> void:
	var m := await _make()
	var body := m.rosters[HOME][0] as PlayerController
	m.ball.give_to(body)
	body.movement.velocity = Vector3(3.0, 0.0, 2.0)
	body.movement.turbo = 0.7
	body.carrier_moves.start_juke(1, Vector3(6.0, 0.0, 0.0), false)
	var before := [body.movement.velocity, body.movement.turbo, body.carrier_moves.state,
			body.carrier_moves.move_time_left_s(), m.ball.state, body.global_position]
	var t := TelemetrySampler.new()
	for i in 5:
		t.sample(body, m.ball, null)
	var after := [body.movement.velocity, body.movement.turbo, body.carrier_moves.state,
			body.carrier_moves.move_time_left_s(), m.ball.state, body.global_position]
	assert_array(after).is_equal(before)


func test_panel_lines_match_the_sampler_for_the_same_body() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var body := m.rosters[HOME][0] as PlayerController
	var top := body.movement.tuning.top_speed_mps
	body.movement.velocity = Vector3(0.0, 0.0, top * 0.8)
	body.movement.turbo = 0.25
	m.human_control.current = body
	vis.refresh()
	var t := TelemetrySampler.new()
	t.sample(body, m.ball, null)
	var speed_label := vis.get_node(^"DebugPanel/Lines/Speed") as Label
	assert_str(speed_label.text).is_equal("SPD %0.2f / %0.2f m/s  (%0.0f%% top)"
			% [t.speed, t.top_speed, t.speed_fraction * 100.0])
	var turbo_label := vis.get_node(^"DebugPanel/Lines/Turbo") as Label
	assert_str(turbo_label.text).contains("%0.0f%%" % (t.turbo * 100.0))
