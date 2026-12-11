# Tests for the in-match debug overlay (issue #197): the F4 toggle (F3 went to
# the telemetry panel, #493), one shape
# set per player on the field, that every radius comes from the live tuning
# data (nothing copied into the overlay), that defenders get the strip ring
# only while a carrier holds the ball, and that switching it off leaves
# nothing behind.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const BALL_TUNING_PATH := "res://data/rules/ball_tuning.tres"
const TACKLE_TUNING_PATH := "res://data/rules/tackle_tuning.tres"
const WALL_TUNING_PATH := "res://data/players/wall_move_tuning.tres"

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
	add_child(_match)
	await await_idle_frame()
	return _match


## Bodies per team, from the data (never a hard-coded team size).
func _players_per_team(match_under_test: Match) -> int:
	return match_under_test.setup.team_config.players_on_field


func _body(match_under_test: Match, team: int, index := 0) -> PlayerController:
	return match_under_test.rosters[team][index]


## The capsule radius the scene's body uses, read the way the overlay reads it.
func _body_radius(match_under_test: Match) -> float:
	for child in _body(match_under_test, HOME).get_children():
		var shape_node := child as CollisionShape3D
		if shape_node != null and shape_node.shape is CapsuleShape3D:
			return (shape_node.shape as CapsuleShape3D).radius
	return 0.0


func _f4_down() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F4
	ev.pressed = true
	return ev


func test_f4_toggles_the_overlay() -> void:
	var m := await _make()
	var vis := m.debug_visualizer
	assert_bool(vis.is_enabled()).is_false()
	assert_bool(vis.is_processing()).is_false()
	vis._unhandled_input(_f4_down())
	assert_bool(vis.is_enabled()).is_true()
	assert_bool(vis.is_processing()).is_true()
	vis._unhandled_input(_f4_down())
	assert_bool(vis.is_enabled()).is_false()
	assert_bool(vis.is_processing()).is_false()


func test_other_keys_do_not_toggle() -> void:
	var m := await _make()
	var vis := m.debug_visualizer
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F5
	ev.pressed = true
	vis._unhandled_input(ev)
	assert_bool(vis.is_enabled()).is_false()


func test_one_shape_set_per_player() -> void:
	var m := await _make()
	var per_team := _players_per_team(m)
	var vis := m.debug_visualizer
	vis.set_enabled(true)
	var stats := vis.stats()
	assert_int(stats["capsules"]).is_equal(per_team * 2)
	assert_int(stats["catch_discs"]).is_equal(per_team * 2)
	assert_int(stats["reach_lines"]).is_equal(per_team * 2)
	# Two wall rings per body: wall run and wall catch.
	assert_int(stats["wall_rings"]).is_equal(per_team * 2 * 2)
	# No carrier, no strip rings.
	assert_int(stats["strip_rings"]).is_equal(0)
	# The overlay is real drawn geometry: one line surface on a mesh child.
	var lines := vis.get_node_or_null(^"DebugLines") as MeshInstance3D
	assert_object(lines).is_not_null()
	assert_int(lines.mesh.get_surface_count()).is_greater(0)


func test_strip_rings_follow_the_carrier() -> void:
	var m := await _make()
	var per_team := _players_per_team(m)
	var vis := m.debug_visualizer
	vis.set_enabled(true)

	# A home carrier: the strip ring goes on every away body only.
	m.ball.give_to(_body(m, HOME))
	vis.rebuild()
	assert_int(vis.stats()["strip_rings"]).is_equal(per_team)

	# An away carrier: the ring flips to the home team.
	m.ball.give_to(_body(m, AWAY))
	vis.rebuild()
	assert_int(vis.stats()["strip_rings"]).is_equal(per_team)

	# Loose ball: no strip rings.
	m.ball.holder = null
	vis.rebuild()
	assert_int(vis.stats()["strip_rings"]).is_equal(0)


func test_radii_come_from_the_live_tuning() -> void:
	var m := await _make()
	var vis := m.debug_visualizer

	# Swap in duplicates with known values; the shared .tres is never mutated.
	var ball_tuning := (load(BALL_TUNING_PATH) as BallTuning).duplicate() as BallTuning
	ball_tuning.catch_radius_m = 1.25
	m.ball.tuning = ball_tuning
	var tackle_tuning := (load(TACKLE_TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	tackle_tuning.strip_range_yd = 2.0
	m.tackle.tuning = tackle_tuning
	var wall_tuning := (load(WALL_TUNING_PATH) as WallMoveTuning).duplicate() as WallMoveTuning
	wall_tuning.wall_reach_m = 0.6
	wall_tuning.wall_catch_range_m = 1.4
	for team in m.rosters:
		for body: PlayerController in team:
			body.wall_tuning = wall_tuning

	vis.set_enabled(true)
	# A carrier is on the field: the strip ring draws and reports its radius.
	m.ball.give_to(_body(m, HOME))
	vis.rebuild()
	var stats := vis.stats()
	var radius := _body_radius(m)
	assert_float(stats["catch_radius_m"]).is_equal_approx(1.25, 0.0001)
	assert_float(stats["strip_radius_m"]).is_equal_approx(2.0 * ArenaData.YARDS_TO_METERS, 0.0001)
	# Wall rings reach past the hull, the reach the wall rays are cast at.
	assert_float(stats["wall_run_radius_m"]).is_equal_approx(radius + 0.6, 0.0001)
	assert_float(stats["wall_catch_radius_m"]).is_equal_approx(radius + 1.4, 0.0001)


func test_disabled_leaves_nothing_behind() -> void:
	var m := await _make()
	var vis := m.debug_visualizer
	vis.set_enabled(true)
	assert_object(vis.get_node_or_null(^"DebugLines")).is_not_null()
	vis.set_enabled(false)
	assert_object(vis.get_node_or_null(^"DebugLines")).is_null()
	# Nothing redraws while off, even on an explicit rebuild.
	vis.rebuild()
	assert_object(vis.get_node_or_null(^"DebugLines")).is_null()
	assert_bool(vis.stats().is_empty()).is_true()


func test_unbound_overlay_draws_nothing() -> void:
	var vis := DebugVisualizer.new()
	add_child(vis)
	vis.set_enabled(true)
	assert_int(vis.stats()["capsules"]).is_equal(0)
	assert_int(vis.stats()["catch_discs"]).is_equal(0)
	vis.free()


func test_exit_tree_cleans_up() -> void:
	var m := await _make()
	var vis := m.debug_visualizer
	vis.set_enabled(true)
	assert_bool(vis.is_enabled()).is_true()
	# after_test frees the whole match; the overlay cleans up in _exit_tree.
	remove_child(m)
	m.free()
	_match = null


func test_running_blocks_are_drawn() -> void:
	var m: Match = await _make()
	var viz := m.debug_visualizer
	viz.set_enabled(true)
	viz.rebuild()
	assert_int(viz.stats()["block_links"]).is_equal(0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var blocker := _body(m, HOME)
	var defender := _body(m, AWAY)
	blocker.global_position = Vector3(0, 0, 0)
	defender.global_position = Vector3(0, 0, 0.7)
	var blockers: Array[PlayerController] = [blocker]
	var defenders: Array[PlayerController] = [defender]
	m.blocking.step(1.0 / 60.0, blockers, defenders, Vector3(0, 0, -20))
	assert_bool(m.blocking.is_held(defender)).is_true()
	viz.rebuild()
	assert_int(viz.stats()["block_links"]).is_equal(1)
