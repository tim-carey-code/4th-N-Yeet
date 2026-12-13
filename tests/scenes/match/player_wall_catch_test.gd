# Tests for the wall catch on the real capsule player, field and ball (issue
# #32): scenes/match/player_capsule.tscn with a BallCatcher child, on
# scenes/match/field.gd walls, with scenes/match/ball.tscn in the air. The
# player and ball are stepped by hand, together.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const BALL_TUNING := preload("res://data/rules/ball_tuning.tres")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const OFFENSE := 0

var _bus: Node
var _field: Field
var _player: PlayerController
var _catcher: BallCatcher
var _ball: Ball
var _dt: float
var _half_width: float
var _half_length: float
var _log: Array = []


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()
	_log.clear()


func after_test() -> void:
	for node: Variant in [_player, _ball, _field]:
		if is_instance_valid(node):
			if (node as Node).is_inside_tree():
				(node as Node).get_parent().remove_child(node)
			(node as Node).free()
	_player = null
	_ball = null
	_field = null
	_bus.free()


## Builds the 7v7 field (left sideline surface optional) and an AI player with
## a BallCatcher at (x, z), x measured in from the left (+X) wall, running at
## full speed in direction (zero: standing).
func _setup(x_from_left_wall: float, z: float, direction: Vector3, left_surface: int = -1) -> void:
	var arena := (load(CAPSULE_7V7) as ArenaData).duplicate() as ArenaData
	if left_surface >= 0:
		var surfaces := PackedInt32Array(arena.wall_surfaces)
		surfaces[ArenaData.Wall.LEFT_SIDE] = left_surface
		arena.wall_surfaces = surfaces
		# A chain-link sideline makes the shipped hotspot on it invalid (issue #516
		# validation), so the surface-override fixtures run hotspot-free.
		arena.hotspots = []
	_field = Field.new()
	_field.arena = arena
	add_child(_field)
	_half_width = arena.total_width_m() / 2.0
	_half_length = arena.total_length_m() / 2.0
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.human_controlled = false
	_catcher = BallCatcher.new()
	_catcher.team = OFFENSE
	_player.add_child(_catcher)
	add_child(_player)
	_player.set_physics_process(false)
	_player.global_position = Vector3(_half_width - x_from_left_wall, 0.0, z)
	await await_idle_frame()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dir := direction.normalized() if direction != Vector3.ZERO else Vector3.ZERO
	_player.move_command = dir
	_player.movement.velocity = dir * _player.tuning.top_speed_mps
	_player.velocity = _player.movement.velocity
	_player.physics_step(_dt)


func _step(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_player.physics_step(_dt)


## A ball (certain catches) flying a flat bullet along +Z that passes over the
## player at height_m above the turf, pass_after_s from now, and lands past_m
## beyond them. lead_m moves the whole path that far ahead along +Z.
func _throw_over_player(height_m: float, pass_after_s: float, past_m := 6.0, lead_m := 0.0) -> void:
	_ball = BALL_SCENE.instantiate() as Ball
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.tuning.catch_base = 1.0
	_ball.tuning.interception_base = 1.0
	_ball.team = OFFENSE
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_ball.caught.connect(func(c: BallCatcher) -> void: _log.append(["caught", c]))
	_ball.wall_caught.connect(func(c: BallCatcher) -> void: _log.append(["wall_caught", c]))
	_ball.intercepted.connect(func(c: BallCatcher) -> void: _log.append(["intercepted", c]))
	_ball.incomplete.connect(func() -> void: _log.append(["incomplete"]))
	var p := _player.global_position
	var speed := 15.0
	var from := Vector3(p.x, height_m, p.z + lead_m - speed * pass_after_s)
	var to := Vector3(p.x, height_m, p.z + lead_m + past_m)
	var flight := (to.z - from.z) / speed
	# A straight line at this height: no gravity on the test ball.
	_ball._start_flight(from, Vector3(0, 0, speed), 0.0, flight)
	_ball.state = Ball.State.IN_FLIGHT
	_player.incoming_ball = _ball


## Steps player and ball together until the ball stops flying.
func _play_out() -> void:
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			return
		_player.physics_step(_dt)
		_ball.advance(_dt)


func _over_head() -> float:
	return _catcher.reach_m + _player.wall_tuning.wall_catch_reach_bonus_m * 0.5


func test_manual_wall_catch_on_concrete_raises_reach_until_landing() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 1), ArenaData.WallSurface.CONCRETE)
	var started: Array[Vector3] = []
	var landed := [0]
	_player.wall_catch_started.connect(func(n: Vector3) -> void: started.append(n))
	_player.wall_catch_landed.connect(func() -> void: landed[0] += 1)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)
	assert_bool(_player.is_wall_catching()).is_true()
	assert_int(started.size()).is_equal(1)
	assert_vector(started[0]).is_equal_approx(Vector3(-1, 0, 0), Vector3(0.01, 0.01, 0.01))
	assert_float(_catcher.hands_top_y()).is_equal_approx(_catcher.reach_m + _player.wall_tuning.wall_catch_reach_bonus_m, 0.01)
	_step(_player.wall_moves.wall_catch_airtime() + 0.2)
	assert_bool(_player.is_wall_catching()).is_false()
	assert_bool(_catcher.is_leaping()).is_false()
	assert_int(landed[0]).is_equal(1)
	assert_float(_player.global_position.y).is_less(0.05)


func test_wall_catch_on_padded_wall() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 1), ArenaData.WallSurface.PADDED)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_true()


func test_no_wall_catch_on_chainlink() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 1), ArenaData.WallSurface.CHAINLINK)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CHAINLINK)
	assert_bool(_player.is_wall_catching()).is_false()
	assert_bool(_catcher.is_leaping()).is_false()


func test_no_wall_catch_within_corner_zone() -> void:
	var corner := (load(CAPSULE_7V7) as ArenaData).corner_no_wall_moves_m
	await _setup(0.8, 0.0, Vector3(1, 0, 0), ArenaData.WallSurface.CONCRETE)
	# Move to 1 m short of the +Z end wall, inside the corner zone.
	_player.global_position = Vector3(_half_width - 0.8, 0.0, _half_length - corner * 0.5)
	await get_tree().physics_frame
	_player.physics_step(_dt)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CORNER)
	assert_bool(_player.is_wall_catching()).is_false()


func test_no_wall_catch_out_of_range() -> void:
	var range_m := (load("res://data/players/wall_move_tuning.tres") as WallMoveTuning).wall_catch_range_m
	await _setup(range_m + 1.0, 0.0, Vector3(1, 0, 0), ArenaData.WallSurface.CONCRETE)
	_player.move_command = Vector3.ZERO
	_player.movement.velocity = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.NOT_A_WALL)
	assert_bool(_player.is_wall_catching()).is_false()


## A standing player 1 m from an end zone's back wall, facing it.
func _at_back_wall(end_sign: float) -> void:
	await _setup(_half_width_for_setup(), 0.0, Vector3.ZERO)
	_player.global_position = Vector3(0.0, 0.0, end_sign * (_half_length - 1.0))
	_player.rotation.y = 0.0 if end_sign > 0.0 else PI
	await get_tree().physics_frame
	_player.physics_step(_dt)


func _half_width_for_setup() -> float:
	return (load(CAPSULE_7V7) as ArenaData).total_width_m() / 2.0


func test_away_end_zone_back_wall_is_a_wall_catch_surface() -> void:
	await _at_back_wall(1.0)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)
	assert_bool(_player.is_wall_catching()).is_true()


func test_home_end_zone_back_wall_is_a_wall_catch_surface() -> void:
	await _at_back_wall(-1.0)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)
	assert_bool(_player.is_wall_catching()).is_true()


func test_end_zone_wall_catch_over_the_back_line() -> void:
	await _at_back_wall(1.0)
	_throw_over_player(_over_head(), 0.3)
	_play_out()
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])


func test_without_a_leap_an_overthrown_ball_is_incomplete() -> void:
	await _setup(_half_width_for_setup(), 0.0, Vector3.ZERO)
	_throw_over_player(_over_head(), 0.3)
	_play_out()
	assert_bool(_player.is_wall_catching()).is_false()
	assert_array(_log).contains_exactly([["incomplete"]])


func test_ai_receiver_at_the_wall_auto_wall_catches_an_overthrown_ball() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	var started := [0]
	_player.wall_catch_started.connect(func(_n: Vector3) -> void: started[0] += 1)
	_throw_over_player(_over_head(), 0.3)
	_play_out()
	assert_int(started[0]).is_equal(1)
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])
	assert_object(_ball.holder).is_same(_catcher)


func test_ai_receiver_leaps_on_concrete_for_a_pass_at_normal_catch_height() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	_throw_over_player(BALL_TUNING.catch_height_m, 0.2, 0.0)
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_true()
	_play_out()
	assert_array(_log).contains_exactly([["caught", _catcher]])


func test_ai_receiver_does_not_leap_at_normal_catch_height_by_a_fence() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CHAINLINK)
	_throw_over_player(BALL_TUNING.catch_height_m, 0.2, 0.0)
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_false()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CHAINLINK)


func test_ai_receiver_does_not_leap_at_normal_catch_height_away_from_a_wall() -> void:
	await _setup(_half_width_for_setup(), 0.0, Vector3.ZERO)
	_throw_over_player(BALL_TUNING.catch_height_m, 0.2, 0.0)
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_false()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.NOT_A_WALL)


func test_pass_just_over_standing_reach_is_wall_caught_at_leap_apex() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	# 2.9 m: over the 2.6 m standing reach, under where the body's rise would
	# put a "standing" reach measured from the airborne feet (3.1 m).
	var apex_s := _player.wall_moves.wall_catch_airtime() / 2.0
	_throw_over_player(2.9, apex_s)
	_player.wall_catch_command = true
	_play_out()
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])


func test_needless_leap_at_a_chest_high_pass_is_not_a_wall_catch() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	# Lands right on the receiver, mid-leap.
	_throw_over_player(1.5, 0.3, 0.0)
	_player.wall_catch_command = true
	_play_out()
	assert_array(_log).contains_exactly([["caught", _catcher]])


func test_ai_receiver_waits_until_the_ball_is_in_leap_range() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 1.5)
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_false()
	_play_out()
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])


func test_ai_receiver_away_from_walls_does_not_leap() -> void:
	await _setup(_half_width_for_setup(), 0.0, Vector3.ZERO)
	_throw_over_player(_over_head(), 0.3)
	_play_out()
	assert_bool(_player.is_wall_catching()).is_false()
	assert_array(_log).contains_exactly([["incomplete"]])


func test_ai_defender_wall_catches_and_intercepts_an_overhead_pass_in_flight() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	_catcher.team = OFFENSE + 1
	_throw_over_player(_over_head(), 0.3)
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_true()
	_play_out()
	assert_array(_log).contains_exactly([["intercepted", _catcher]])
	assert_float(_ball._t).is_less(_ball._flight_time)


func test_an_ordinary_defensive_leap_does_not_end_a_pass_early() -> void:
	await _setup(_half_width_for_setup(), 0.0, Vector3.ZERO)
	_catcher.team = OFFENSE + 1
	_throw_over_player(_over_head(), 0.3)
	_catcher.begin_leap(_player.wall_tuning.wall_catch_reach_bonus_m)
	_ball.advance(0.3)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_array(_log).is_empty()


func test_jump_with_a_pass_in_the_air_wall_catches_instead_of_wall_running() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 2), ArenaData.WallSurface.CONCRETE)
	# A ball far off, so the AI's own decision does not leap first.
	_throw_over_player(_over_head(), 3.0)
	_player.jump_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_running()).is_false()
	assert_bool(_player.is_wall_catching()).is_true()


func test_jump_without_a_pass_still_wall_runs() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 2), ArenaData.WallSurface.CONCRETE)
	_player.jump_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_catching()).is_false()
	assert_bool(_player.is_wall_running()).is_true()


## A receiver running along the wall with a pass on the way wall runs, springs
## off and snaps to the pass, and catches it over his head.
func test_a_receiver_running_the_wall_runs_then_springs_and_catches_the_pass() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 4), ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 0.65, 0.0, 2.6)
	var sprang := [0]
	_player.wall_jumped.connect(func() -> void: sprang[0] += 1)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_running()).is_true()
	assert_bool(_player.is_wall_catching()).is_false()
	assert_int(sprang[0]).is_equal(0)
	_play_out()
	assert_int(sprang[0]).is_equal(1)
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])


## The spring never starts before the shortest run, and the reach is measured
## from the turf the run began on, not from the wall run's height.
func test_the_spring_waits_for_the_shortest_run_and_reach_is_from_the_turf() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 4), ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 0.65, 0.0, 2.6)
	var start_y := _player.global_position.y
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_running()).is_true()
	for i in roundi(_player.wall_tuning.wall_catch_run_min_s / _dt) - 3:
		_player.physics_step(_dt)
		_ball.advance(_dt)
	assert_bool(_player.is_wall_running()).is_true()
	for i in 600:
		if _player.is_wall_catching():
			break
		_player.physics_step(_dt)
		_ball.advance(_dt)
	assert_bool(_player.is_wall_catching()).is_true()
	assert_float(_catcher.hands_top_y()).is_equal_approx(
			start_y + _catcher.reach_m + _player.wall_tuning.wall_catch_reach_bonus_m, 0.01)


## No time for a run: the pass is nearly there, so he plants and leaps in place.
func test_a_pass_that_is_nearly_there_plants_and_leaps_instead_of_running() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 4), ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 0.15, 0.0)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_running()).is_false()
	assert_bool(_player.is_wall_catching()).is_true()


## Standing at the wall there is no run to make: plant and leap, as before.
func test_a_standing_receiver_plants_and_leaps_even_with_time_to_spare() -> void:
	await _setup(0.8, 0.0, Vector3.ZERO, ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 0.7, 0.0)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_running()).is_false()
	assert_bool(_player.is_wall_catching()).is_true()


## The CPU receiver on the run decides early enough to wall run first, not just
## to leap once the ball is on him.
func test_ai_receiver_running_the_wall_starts_a_wall_run_and_then_catches() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 4), ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 0.7, 0.0, 5.0)
	var sprang := [0]
	_player.wall_jumped.connect(func() -> void: sprang[0] += 1)
	var ran_first := false
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_player.physics_step(_dt)
		_ball.advance(_dt)
		if _player.is_wall_running():
			ran_first = true
	assert_bool(ran_first).is_true()
	assert_int(sprang[0]).is_equal(1)
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])


## A human pressing catch well before the ball arrives gets a long wall run that
## waits for the pass, not the plain jump.
func test_an_early_press_stretches_the_wall_run_and_still_catches() -> void:
	await _setup(0.8, 0.0, Vector3(1, 0, 4), ArenaData.WallSurface.CONCRETE)
	_throw_over_player(_over_head(), 1.3, 0.0, 8.0)
	var sprang := [0]
	_player.wall_jumped.connect(func() -> void: sprang[0] += 1)
	_player.wall_catch_command = true
	_player.physics_step(_dt)
	assert_bool(_player.is_wall_running()).is_true()
	var run_s := 0.0
	for i in 600:
		if _ball.state != Ball.State.IN_FLIGHT:
			break
		_player.physics_step(_dt)
		_ball.advance(_dt)
		if _player.is_wall_running():
			run_s += _dt
	assert_float(run_s).is_greater(_player.wall_tuning.wall_run_duration_s + 0.2)
	assert_int(sprang[0]).is_equal(1)
	assert_array(_log).contains_exactly([["wall_caught", _catcher], ["caught", _catcher]])
