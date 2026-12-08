# Tests for scripts/player/player_movement.gd: speed, acceleration and the
# turbo bar (issue #17). Numbers are read from the tuning data, not hard-coded.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/players/movement_tuning.tres"
const DT := 1.0 / 60.0
const DOWNFIELD := Vector3(0, 0, 1)

var _tuning: MovementTuning
var _move: PlayerMovement


func before_test() -> void:
	_tuning = (load(TUNING_PATH) as MovementTuning).duplicate() as MovementTuning
	_move = PlayerMovement.new(_tuning)


func _run(direction: Vector3, turbo: bool, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_move.step(direction, turbo, DT)


func test_reaches_top_speed_in_time_from_data() -> void:
	_run(DOWNFIELD, false, _tuning.time_to_top_speed_s)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.01)


func test_not_at_top_speed_before_time_from_data() -> void:
	_run(DOWNFIELD, false, _tuning.time_to_top_speed_s * 0.75)
	assert_float(_move.get_speed()).is_less(_tuning.top_speed_mps - 1.0)


func test_changing_time_to_top_speed_changes_acceleration() -> void:
	_tuning.time_to_top_speed_s = 0.8
	_run(DOWNFIELD, false, 0.8)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.01)


func test_never_passes_top_speed_without_turbo() -> void:
	_run(DOWNFIELD, false, 5.0)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.001)


func test_half_stick_runs_at_half_speed() -> void:
	_run(DOWNFIELD * 0.5, false, 3.0)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps * 0.5, 0.01)


func test_stops_when_input_released() -> void:
	_run(DOWNFIELD, false, 2.0)
	_run(Vector3.ZERO, false, _tuning.time_to_stop_s + DT)
	assert_float(_move.get_speed()).is_equal(0.0)


func test_turbo_gives_multiplier_boost() -> void:
	_run(DOWNFIELD, true, 2.0)
	assert_bool(_move.is_turbo_active()).is_true()
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps * _tuning.turbo_multiplier, 0.01)


func test_turbo_drains_at_rate_from_data() -> void:
	_run(DOWNFIELD, true, 1.0)
	assert_float(_move.turbo).is_equal_approx(1.0 - _tuning.turbo_drain_per_s, 0.01)
	_run(DOWNFIELD, true, 2.0)
	assert_float(_move.turbo).is_equal_approx(1.0 - 3.0 * _tuning.turbo_drain_per_s, 0.01)


func test_empty_turbo_bar_gives_no_boost() -> void:
	_run(DOWNFIELD, true, 1.0 / _tuning.turbo_drain_per_s + 0.5)
	assert_float(_move.turbo).is_equal(0.0)
	assert_bool(_move.is_turbo_active()).is_false()
	_run(DOWNFIELD, true, 2.0)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.01)


func test_turbo_does_not_drain_standing_still() -> void:
	_run(Vector3.ZERO, true, 1.0)
	assert_float(_move.turbo).is_equal(1.0)


func test_turbo_does_not_refill_while_running() -> void:
	_run(DOWNFIELD, true, 1.0)
	var after_turbo := _move.turbo
	_run(DOWNFIELD, false, 1.0)
	assert_float(_move.turbo).is_equal(after_turbo)


func test_turbo_refills_slowly_while_walking() -> void:
	_run(DOWNFIELD, true, 2.0)
	var low := _move.turbo
	_run(DOWNFIELD * _tuning.walk_speed_share, false, 1.0)
	_run(DOWNFIELD * _tuning.walk_speed_share, false, 1.0)
	assert_float(_move.turbo).is_greater(low)
	assert_float(_move.turbo).is_less_equal(low + 2.0 * _tuning.turbo_walk_refill_per_s + 0.01)


func test_refill_between_plays_fills_bar() -> void:
	_run(DOWNFIELD, true, 2.0)
	_move.refill_turbo()
	assert_float(_move.turbo).is_equal(1.0)


func test_cut_turns_sideways_speed_off_quickly() -> void:
	_run(DOWNFIELD, false, 2.0)
	_run(Vector3(1, 0, 0), false, _tuning.time_to_stop_s + DT)
	assert_float(absf(_move.velocity.z)).is_less(0.01)
	assert_float(_move.velocity.x).is_greater(0.0)


func test_ignores_vertical_direction() -> void:
	_run(Vector3(0, 1, 0), false, 1.0)
	assert_float(_move.get_speed()).is_equal(0.0)
	assert_float(_move.velocity.y).is_equal(0.0)


func test_sync_velocity_keeps_wall_stop() -> void:
	_run(DOWNFIELD, false, 2.0)
	_move.sync_velocity(Vector3(0, -3, 0))
	assert_float(_move.get_speed()).is_equal(0.0)
