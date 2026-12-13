# Tests for the wall catch math (issue #32): WallMoves.check_wall_catch(),
# start_wall_catch() and should_wall_catch(), the BallCatcher leap reach and
# CatchResolver.wall_catcher(). Numbers come from the tuning data.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/players/wall_move_tuning.tres"
const MOVE_TUNING_PATH := "res://data/players/movement_tuning.tres"
const BALL_TUNING_PATH := "res://data/rules/ball_tuning.tres"
## Wall along Z on the +X side: its normal points back at the player (-X).
const NORMAL := Vector3(-1, 0, 0)
const CONCRETE := ArenaData.WallSurface.CONCRETE
const OFFENSE := 0
const DEFENSE := 1

var _tuning: WallMoveTuning
var _gravity: float
var _wall: WallMoves
var _ball_tuning: BallTuning
var _nodes: Array[Node] = []


func before_test() -> void:
	_tuning = (load(TUNING_PATH) as WallMoveTuning).duplicate() as WallMoveTuning
	_gravity = (load(MOVE_TUNING_PATH) as MovementTuning).gravity_mps2
	_wall = WallMoves.new(_tuning, _gravity)
	_ball_tuning = load(BALL_TUNING_PATH) as BallTuning


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _catcher(team: int, pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func _check(velocity: Vector3, surface: int = CONCRETE, allowed: bool = true, on_ground: bool = true) -> WallMoves.Check:
	return _wall.check_wall_catch(velocity, NORMAL, surface, allowed, on_ground)


## A ball moving in a straight line at height y along +Z, passing x = 0 at
## z = 0 when t = pass_s.
func _straight_ball(y: float, pass_s: float, speed := 20.0) -> Callable:
	return func(t: float) -> Vector3: return Vector3(0, y, (t - pass_s) * speed)


func test_data_file_is_valid_and_reach_bonus_is_the_gdd_value() -> void:
	var tuning := load(TUNING_PATH) as WallMoveTuning
	assert_array(Array(tuning.validate())).is_empty()
	assert_float(tuning.wall_catch_reach_bonus_m).is_equal_approx(1.2, 0.001)


func test_bad_wall_catch_values_are_invalid() -> void:
	_tuning.wall_catch_range_m = 0.0
	assert_array(Array(_tuning.validate())).is_not_empty()
	_tuning.wall_catch_range_m = 1.0
	_tuning.wall_catch_reach_bonus_m = -0.1
	assert_array(Array(_tuning.validate())).is_not_empty()


func test_allowed_on_concrete_and_padded_at_any_speed() -> void:
	for surface: int in [ArenaData.WallSurface.CONCRETE, ArenaData.WallSurface.PADDED]:
		assert_int(_check(Vector3(3, 0, 2), surface)).is_equal(WallMoves.Check.OK)
		assert_int(_check(Vector3.ZERO, surface)).is_equal(WallMoves.Check.OK)
	# Straight into the wall is fine for a catch (unlike a wall run).
	assert_int(_check(Vector3(8, 0, 0))).is_equal(WallMoves.Check.OK)


func test_refused_on_chainlink_in_corners_off_walls_and_in_the_air() -> void:
	assert_int(_check(Vector3(3, 0, 2), ArenaData.WallSurface.CHAINLINK)).is_equal(WallMoves.Check.CHAINLINK)
	assert_int(_check(Vector3(3, 0, 2), CONCRETE, false)).is_equal(WallMoves.Check.CORNER)
	assert_int(_check(Vector3(3, 0, 2), Field.NOT_A_WALL)).is_equal(WallMoves.Check.NOT_A_WALL)
	assert_int(_check(Vector3(3, 0, 2), CONCRETE, true, false)).is_equal(WallMoves.Check.NOT_ON_GROUND)


func test_refused_heading_away_or_while_busy() -> void:
	assert_int(_check(Vector3(-8, 0, 1))).is_equal(WallMoves.Check.MOVING_AWAY)
	_wall.state = WallMoves.State.WALL_CATCH
	assert_int(_check(Vector3(3, 0, 2))).is_equal(WallMoves.Check.BUSY)


func test_leap_reach_adds_the_bonus_from_data_without_counting_the_rise() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO)
	assert_float(c.hands_top_y()).is_equal_approx(c.reach_m, 0.0001)
	c.begin_leap(_tuning.wall_catch_reach_bonus_m)
	assert_bool(c.is_leaping()).is_true()
	assert_float(c.hands_top_y()).is_equal_approx(c.reach_m + 1.2, 0.0001)
	# The body rising during the leap does not add more reach.
	c.global_position = Vector3(0, 0.5, 0)
	assert_float(c.hands_top_y()).is_equal_approx(c.reach_m + 1.2, 0.0001)
	c.end_leap()
	assert_float(c.hands_top_y()).is_equal_approx(0.5 + c.reach_m, 0.0001)


func test_changing_reach_bonus_changes_the_reach() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO)
	c.begin_leap(2.0)
	assert_float(c.hands_top_y()).is_equal_approx(c.reach_m + 2.0, 0.0001)


func test_wall_catcher_only_for_leaping_receivers_above_standing_reach() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO)
	var over_head := Vector3(0.5, c.reach_m + 0.6, 0)
	assert_object(CatchResolver.wall_catcher(over_head, OFFENSE, [c], _ball_tuning)).is_null()
	c.begin_leap(_tuning.wall_catch_reach_bonus_m)
	assert_object(CatchResolver.wall_catcher(over_head, OFFENSE, [c], _ball_tuning)).is_same(c)
	# In standing reach it is an ordinary catch, not a wall catch.
	assert_object(CatchResolver.wall_catcher(Vector3(0, 1.5, 0), OFFENSE, [c], _ball_tuning)).is_null()
	# Too high even for the leap.
	assert_object(CatchResolver.wall_catcher(Vector3(0, c.reach_m + 1.3, 0), OFFENSE, [c], _ball_tuning)).is_null()
	# Too far to the side.
	assert_object(CatchResolver.wall_catcher(Vector3(_ball_tuning.catch_radius_m + 0.1, c.reach_m + 0.6, 0),
			OFFENSE, [c], _ball_tuning)).is_null()
	# The other team's pass.
	assert_object(CatchResolver.wall_catcher(over_head, DEFENSE, [c], _ball_tuning)).is_null()


func test_wall_catch_at_leap_apex_covers_the_band_just_over_standing_reach() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO)
	c.begin_leap(_tuning.wall_catch_reach_bonus_m)
	# Body at the leap's apex: standing reach must stay at the plant spot.
	c.global_position = Vector3(0, _tuning.standing_jump_height_m, 0)
	assert_float(c.standing_top_y()).is_equal_approx(c.reach_m, 0.0001)
	var ball := Vector3(0, 2.9, 0)
	assert_object(CatchResolver.wall_catcher(ball, OFFENSE, [c], _ball_tuning)).is_same(c)
	assert_object(CatchResolver.nearest_eligible(ball, [c], _ball_tuning, OFFENSE, true)).is_same(c)


func test_leaping_receiver_is_eligible_for_the_ordinary_contest_too() -> void:
	var c := _catcher(OFFENSE, Vector3.ZERO)
	var high := Vector3(0, c.reach_m + 0.6, 0)
	assert_object(CatchResolver.nearest_eligible(high, [c], _ball_tuning, OFFENSE, true)).is_null()
	c.begin_leap(_tuning.wall_catch_reach_bonus_m)
	assert_object(CatchResolver.nearest_eligible(high, [c], _ball_tuning, OFFENSE, true)).is_same(c)


func test_the_leap_rises_the_standing_jump_and_lands_after_its_airtime() -> void:
	var up := _wall.jump_up_speed(0.0)
	assert_float(up).is_equal_approx(sqrt(2.0 * _gravity * _tuning.standing_jump_height_m), 0.0001)
	assert_float(_wall.wall_catch_airtime()).is_equal_approx(2.0 * up / _gravity, 0.0001)


## The leap meets a pass flying over at leap height near the top of the leap, and
## refuses one it cannot reach in time or one that is out of reach.
func test_the_leap_meets_a_pass_near_the_top_of_the_leap_and_refuses_the_unreachable() -> void:
	var reach := 2.6
	var air := _wall.wall_catch_airtime()
	var r := _ball_tuning.catch_radius_m
	var over := func(t: float) -> Vector3: return Vector3(0.0, reach + 0.6, (t - air * 0.5) * 8.0)
	var t := _wall.wall_catch_intercept_time(Vector3.ZERO, reach, r, over, 2.0)
	assert_float(t).is_greater(0.0)
	assert_float(absf(t - air * 0.5)).is_less(0.15)
	# Over even the leap's reach.
	var too_high := func(t: float) -> Vector3: return Vector3(0.0, reach + 1.5, 0.0)
	assert_float(_wall.wall_catch_intercept_time(Vector3.ZERO, reach, r, too_high, 2.0)).is_less(0.0)
	# Far across the field: out of the spring's reach in the time.
	var wide := func(t: float) -> Vector3: return Vector3(30.0, reach + 0.6, 0.0)
	assert_float(_wall.wall_catch_intercept_time(Vector3.ZERO, reach, r, wide, 2.0)).is_less(0.0)
