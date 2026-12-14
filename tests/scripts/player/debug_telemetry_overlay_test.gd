# Tests for the in-match debug telemetry panel (issue #493): the F3 toggle
# builds and frees the panel, the status lines read the live body (speed, % of
# top speed, turbo, the move / wall / pin state windows), the style feed rows
# carry the same fill the meter pays (base × style multiplier, from the live
# tuning), the feed follows a turnover to the newly controlled body, and the
# panel never writes to the gameplay it reads.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")

const HOME := 0
const AWAY := 1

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
	# A human side, so HumanControl exists and the panel has a body to sample.
	_match.human_team = HOME
	add_child(_match)
	await await_idle_frame()
	return _match


func _panel(vis: DebugTelemetryOverlay) -> Node:
	return vis.get_node_or_null(^"DebugPanel")


func _line(vis: DebugTelemetryOverlay, line_name: StringName) -> String:
	var label := vis.get_node_or_null(NodePath("DebugPanel/Lines/%s" % line_name)) as Label
	return label.text if label != null else ""


func _feed_top(vis: DebugTelemetryOverlay) -> String:
	return _line(vis, &"Feed0")


func _f_key_down(key: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	ev.pressed = true
	return ev


func _control(vis: DebugTelemetryOverlay, body: PlayerController) -> void:
	_match.human_control.current = body
	vis.refresh()


func test_f3_toggles_the_panel_and_frees_it() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	assert_bool(vis.is_enabled()).is_false()
	assert_bool(vis.is_processing()).is_false()
	assert_object(_panel(vis)).is_null()
	vis._unhandled_input(_f_key_down(KEY_F3))
	assert_bool(vis.is_enabled()).is_true()
	assert_bool(vis.is_processing()).is_true()
	assert_object(_panel(vis)).is_not_null()
	vis._unhandled_input(_f_key_down(KEY_F3))
	assert_bool(vis.is_enabled()).is_false()
	assert_bool(vis.is_processing()).is_false()
	# Nothing left behind, like the #197 visualizer.
	assert_object(_panel(vis)).is_null()


func test_f4_does_not_toggle_the_panel() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	# F4 is the world-space visualizer's key (#197); the panel owns only F3.
	vis._unhandled_input(_f_key_down(KEY_F4))
	assert_bool(vis.is_enabled()).is_false()


func test_both_overlays_are_on_the_match() -> void:
	var m := await _make()
	# Wiring: the match owns both debug tools, bound and off by default.
	assert_object(m.debug_visualizer).is_not_null()
	assert_object(m.debug_telemetry).is_not_null()
	assert_bool(m.debug_telemetry.is_enabled()).is_false()
	assert_bool(m.debug_visualizer.is_enabled()).is_false()


func test_speed_lines_read_the_live_body() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var body := m.rosters[HOME][0] as PlayerController
	# Half of the body's own top speed: the panel reads the movement, the
	# tuning stays untouched.
	var top := body.movement.tuning.top_speed_mps
	body.movement.velocity = Vector3(top * 0.5, 0.0, 0.0)
	body.movement.turbo = 0.5
	_control(vis, body)
	var text := _line(vis, &"Speed")
	assert_str(text).contains("SPD")
	assert_str(text).contains("50%")
	assert_str(_line(vis, &"Turbo")).contains("50%")


func test_move_line_shows_the_state_window_and_style() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var body := m.rosters[HOME][0] as PlayerController
	# A style juke: the line names the state, its remaining window and STYLE.
	body.carrier_moves.start_juke(1, Vector3(6.0, 0.0, 0.0), true)
	_control(vis, body)
	var text := _line(vis, &"Move")
	assert_str(text).contains("JUKE")
	assert_str(text).contains("left")
	assert_str(text).contains("STYLE")
	# With no move, no window and no STYLE marker.
	body.carrier_moves.state = CarrierMoves.State.NONE
	body.carrier_moves.is_style_move = false
	vis.refresh()
	assert_str(_line(vis, &"Move")).contains("NONE")


func test_tackle_and_ball_lines_read_the_live_nodes() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var body := m.rosters[HOME][0] as PlayerController
	m.ball.give_to(body)
	_control(vis, body)
	assert_str(_line(vis, &"Ball")).contains("HELD")
	assert_str(_line(vis, &"Ball")).contains("t0")
	# The meter line reads the live meter for the body's team.
	assert_str(_line(vis, &"Meter")).contains("METER t0")


func test_feed_row_carries_the_meter_fill_and_style_multiplier() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var body := m.rosters[HOME][0] as PlayerController
	var away := m.rosters[AWAY][0] as PlayerController
	_control(vis, body)
	# A style spin, then the two things a winning move does: the legacy tackle
	# signal the overlay's feed reads, and the move record MatchYeetMeter scores
	# instead (#636). The row must show the fill that add_event() would pay: base
	# fill times the style multiplier, both from the live tuning.
	body.carrier_moves.start_spin(Vector3(6.0, 0.0, 0.0), true)
	var meter := m.yeet_meter.meter
	var expected := meter.fill_for(YeetMeter.Event.MOVE_BEAT_TACKLE) \
			* meter.tuning.style_fill_multiplier
	m.tackle.move_beat_tackle.emit(body, away, CarrierMoves.State.SPIN)
	body.carrier_moves.record_beat_tackle()
	var text := _feed_top(vis)
	assert_str(text).contains("SPIN")
	assert_str(text).contains("MOVE BEAT TACKLE")
	assert_str(text).contains("x%0.1f" % meter.tuning.style_fill_multiplier)
	assert_str(text).contains("+%0.1f" % expected)
	# The real meter grew by the same amount: the row and the meter agree.
	assert_float(meter.get_value(HOME)).is_equal_approx(expected, 0.01)


func test_feed_follows_a_turnover_to_the_new_body() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var home := m.rosters[HOME][0] as PlayerController
	var away := m.rosters[AWAY][0] as PlayerController
	_control(vis, home)
	_control(vis, away)
	# The feed now belongs to the away body: its (plain) spin pays the fill.
	away.carrier_moves.start_spin(Vector3(6.0, 0.0, 0.0), false)
	m.tackle.move_beat_tackle.emit(away, home, CarrierMoves.State.SPIN)
	var text := _feed_top(vis)
	assert_str(text).contains("+%0.1f" % m.yeet_meter.meter.fill_for(
			YeetMeter.Event.MOVE_BEAT_TACKLE))
	# The old body's events no longer land in the feed.
	home.carrier_moves.start_spin(Vector3(6.0, 0.0, 0.0), false)
	m.tackle.move_beat_tackle.emit(home, away, CarrierMoves.State.SPIN)
	assert_str(_feed_top(vis)).is_equal(text)


func test_refused_moves_show_the_reason() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	_control(vis, m.rosters[HOME][0] as PlayerController)
	(m.rosters[HOME][0] as PlayerController).carrier_move_refused.emit(
			CarrierMoves.Check.COOLDOWN)
	assert_str(_feed_top(vis)).contains("REFUSED COOLDOWN")


func test_feed_ignores_other_bodies() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	_control(vis, m.rosters[HOME][0] as PlayerController)
	var away := m.rosters[AWAY][0] as PlayerController
	away.carrier_moves.start_spin(Vector3(6.0, 0.0, 0.0), false)
	m.tackle.move_beat_tackle.emit(away, m.rosters[HOME][0], CarrierMoves.State.SPIN)
	assert_str(_feed_top(vis)).is_empty()


func test_feed_does_not_record_while_off() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	var body := m.rosters[HOME][0] as PlayerController
	var away := m.rosters[AWAY][0] as PlayerController
	# While off, nobody listens: the feed stays empty when the panel opens.
	body.carrier_moves.start_spin(Vector3(6.0, 0.0, 0.0), false)
	m.tackle.move_beat_tackle.emit(body, away, CarrierMoves.State.SPIN)
	vis.set_enabled(true)
	_control(vis, body)
	assert_str(_feed_top(vis)).is_empty()


func test_refresh_never_writes_the_gameplay_it_reads() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	var body := m.rosters[HOME][0] as PlayerController
	body.movement.velocity = Vector3(5.0, 0.0, 0.0)
	body.movement.turbo = 0.75
	body.carrier_moves.start_juke(1, Vector3(6.0, 0.0, 0.0), true)
	_control(vis, body)
	vis.refresh()
	vis.refresh()
	# Read-only: the movement, move state and turbo are exactly as they were.
	assert_float(body.movement.get_speed()).is_equal_approx(5.0, 0.0001)
	assert_float(body.movement.turbo).is_equal_approx(0.75, 0.0001)
	assert_int(body.carrier_moves.state as int).is_equal(CarrierMoves.State.JUKE)


func test_no_body_shows_placeholders() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	# CPU-vs-CPU style: no controlled body, no crash, just placeholders.
	_match.human_control.current = null
	vis.refresh()
	assert_str(_line(vis, &"Speed")).contains("no body")
	assert_str(_line(vis, &"Move")).contains("MOVE -")


func test_unbound_panel_shows_placeholders() -> void:
	var vis := DebugTelemetryOverlay.new()
	add_child(vis)
	vis.set_enabled(true)
	vis.refresh()
	assert_str(_line(vis, &"Ball")).contains("BALL -")
	assert_str(_line(vis, &"Tackle")).contains("PIN -")
	vis.free()


func test_exit_tree_cleans_up() -> void:
	var m := await _make()
	var vis := m.debug_telemetry
	vis.set_enabled(true)
	_control(vis, m.rosters[HOME][0] as PlayerController)
	assert_bool(vis.is_enabled()).is_true()
	# after_test frees the whole match; the panel cleans up in _exit_tree.
	remove_child(m)
	m.free()
	_match = null
