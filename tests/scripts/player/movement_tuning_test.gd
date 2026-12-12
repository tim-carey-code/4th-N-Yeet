# Tests for scripts/player/movement_tuning.gd and its data file (issue #17).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/players/movement_tuning.tres"


func test_data_file_is_valid() -> void:
	var tuning := load(TUNING_PATH) as MovementTuning
	assert_object(tuning).is_not_null()
	assert_array(Array(tuning.validate())).is_empty()


func test_data_file_matches_gdd_starting_values() -> void:
	var tuning := load(TUNING_PATH) as MovementTuning
	assert_float(tuning.top_speed_mps).is_equal_approx(8.0, 0.001)
	assert_float(tuning.time_to_top_speed_s).is_equal_approx(0.65, 0.001)
	assert_float(tuning.launch_speed_share).is_equal_approx(0.28, 0.001)
	assert_float(tuning.time_to_stop_s).is_equal_approx(0.25, 0.001)
	assert_float(tuning.turbo_multiplier).is_equal_approx(1.32, 0.001)
	assert_float(tuning.turbo_drain_per_s).is_equal_approx(0.25, 0.001)


func test_acceleration_comes_from_top_speed_and_time() -> void:
	var tuning := MovementTuning.new()
	tuning.top_speed_mps = 8.0
	tuning.time_to_top_speed_s = 2.0
	tuning.time_to_stop_s = 0.5
	assert_float(tuning.acceleration()).is_equal_approx(4.0, 0.0001)
	assert_float(tuning.deceleration()).is_equal_approx(16.0, 0.0001)


func test_empty_tuning_is_invalid() -> void:
	var errors := MovementTuning.new().validate()
	assert_bool(errors.has("top speed must be positive")).is_true()
	assert_bool(errors.has("time to top speed must be positive")).is_true()
	assert_bool(errors.has("time to stop must be positive")).is_true()
	assert_bool(errors.has("turbo drain must be positive")).is_true()


func test_turbo_multiplier_below_one_is_invalid() -> void:
	var tuning := (load(TUNING_PATH) as MovementTuning).duplicate() as MovementTuning
	tuning.turbo_multiplier = 0.9
	assert_bool(tuning.validate().has("turbo multiplier must be at least 1")).is_true()


func test_pocket_relock_dot_must_sit_behind_the_scramble_release() -> void:
	var tuning := (load(TUNING_PATH) as MovementTuning).duplicate() as MovementTuning
	assert_float(tuning.pocket_relock_dot).is_less(PlayerController.POCKET_BACKWARD_DOT)
	assert_float(MovementTuning.new().pocket_relock_dot).is_less(PlayerController.POCKET_BACKWARD_DOT)
	const MSG := "pocket relock dot must be between -1 and the pocket backward dot"
	tuning.pocket_relock_dot = 0.0
	assert_bool(tuning.validate().has(MSG)).is_true()
	tuning.pocket_relock_dot = -1.5
	assert_bool(tuning.validate().has(MSG)).is_true()


func test_invalid_cut_and_reversal_values_are_reported() -> void:
	var tuning := (load(TUNING_PATH) as MovementTuning).duplicate() as MovementTuning
	tuning.cut_turn_rate_deg_s = 0.0
	tuning.cut_speed_retention = 1.1
	tuning.reversal_angle_deg = 90.0
	tuning.reversal_brake_multiplier = 0.5
	assert_int(tuning.validate().size()).is_equal(4)
