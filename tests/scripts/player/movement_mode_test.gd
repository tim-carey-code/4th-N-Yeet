# Tests for MovementModeTuning and PlayerMovement mode/cap/cone integration (#607).
extends GdUnitTestSuite

const MOVE_TUNING_PATH := "res://data/players/movement_tuning.tres"
const MODE_TUNING_PATH := "res://data/players/movement_mode_tuning.tres"
const RATING_MAP_PATH := "res://data/players/rating_mapping.tres"
const DT := 1.0 / 60.0
const DOWNFIELD := Vector3(0, 0, 1)

var _move_tuning: MovementTuning
var _mode_tuning: MovementModeTuning
var _rating_map: RatingMapping


func before_test() -> void:
	_move_tuning = (load(MOVE_TUNING_PATH) as MovementTuning).duplicate() as MovementTuning
	_mode_tuning = (load(MODE_TUNING_PATH) as MovementModeTuning).duplicate() as MovementModeTuning
	_rating_map = load(RATING_MAP_PATH) as RatingMapping


func test_mode_tuning_resource_loads_and_validates() -> void:
	assert_array(Array(_mode_tuning.validate())).is_empty()
	assert_float(_mode_tuning.speed_cap_for_role(false, true)).is_equal_approx(_mode_tuning.pursuit_speed_cap, 0.001)
	var bad := _mode_tuning.duplicate() as MovementModeTuning
	bad.forward_cone_deg = 130.0
	bad.side_cone_deg = 120.0
	assert_array(Array(bad.validate())).is_not_empty()


func test_stop_mode_decelerates_even_with_stick_input() -> void:
	var m := PlayerMovement.new(_move_tuning)
	m.mode_tuning = _mode_tuning
	for _i in 45:
		m.step(DOWNFIELD, false, DT)
	var speed_before := m.get_speed()
	assert_float(speed_before).is_greater(4.0)

	m.mode = MovementModeTuning.Mode.STOP
	for _i in 10:
		m.step(DOWNFIELD, false, DT)
	assert_float(m.get_speed()).is_less(speed_before)


func test_limited_turn_mode_caps_turn_rate_and_scales_with_agility_and_speed() -> void:
	var low_agi := _mode_tuning.turn_cap_deg_s(0.0, 0.0)
	var high_agi := _mode_tuning.turn_cap_deg_s(1.0, 0.0)
	var high_agi_fast := _mode_tuning.turn_cap_deg_s(1.0, 1.0)
	assert_float(high_agi).is_greater(low_agi)
	assert_float(high_agi_fast).is_equal_approx(high_agi * _mode_tuning.limited_turn_speed_floor_scale, 0.01)

	var m := PlayerMovement.new(_move_tuning)
	m.mode_tuning = _mode_tuning
	m.mode = MovementModeTuning.Mode.LIMITED_TURN
	m.agility_share = 0.0
	_move_tuning.plant_duration_s = 0.0
	m.velocity = DOWNFIELD * _move_tuning.top_speed_mps
	var out := m.step(Vector3(1, 0, 0), false, DT)
	var turned_deg := rad_to_deg(DOWNFIELD.angle_to(out.normalized()))
	var expected_max := _mode_tuning.turn_cap_deg_s(0.0, 1.0) * DT + 0.05
	assert_float(turned_deg).is_less_equal(expected_max)


func test_apply_role_speed_cap_and_directional_cones_scale_top_speed() -> void:
	var m := PlayerMovement.new(_move_tuning)
	m.mode_tuning = _mode_tuning
	m.apply_role_speed_cap(false)
	assert_float(m.role_speed_cap).is_equal_approx(_mode_tuning.default_role_speed_cap, 0.001)
	m.facing_dir = DOWNFIELD
	# Sideways (90 deg) should cap at top_speed * default_role_speed_cap * side_speed_scale.
	for _i in 90:
		m.step(Vector3(1, 0, 0), false, DT)
	var expected_side := _move_tuning.top_speed_mps * _mode_tuning.default_role_speed_cap * _mode_tuning.side_speed_scale
	assert_float(m.get_speed()).is_equal_approx(expected_side, 0.05)

	# Carrier cap + backpedal (180 deg).
	var back := PlayerMovement.new(_move_tuning)
	back.mode_tuning = _mode_tuning
	back.apply_role_speed_cap(true)
	assert_float(back.role_speed_cap).is_equal_approx(_mode_tuning.carrier_speed_cap, 0.001)
	back.facing_dir = DOWNFIELD
	for _i in 90:
		back.step(-DOWNFIELD, false, DT)
	var expected_back := _move_tuning.top_speed_mps * _mode_tuning.carrier_speed_cap * _mode_tuning.backpedal_speed_scale
	assert_float(back.get_speed()).is_equal_approx(expected_back, 0.05)


func test_set_agility_rating_caps_without_double_multiplying_rating_mapping() -> void:
	var pd := PlayerData.new()
	pd.agility = PlayerData.RATING_MIN
	var rated_tuning := _rating_map.movement_tuning_for(_move_tuning, pd)
	rated_tuning.plant_duration_s = 0.0

	var m := PlayerMovement.new(rated_tuning)
	m.mode_tuning = _mode_tuning
	m.mode = MovementModeTuning.Mode.LIMITED_TURN
	m.set_agility_rating(pd.agility)
	assert_float(m.agility_share).is_equal_approx(0.0, 0.001)

	# With RatingMapping at min agility (540 deg/s) and LIMITED_TURN cap at full speed (216 deg/s),
	# the cap is minf(540, 216) = 216 deg/s rather than multiplying both.
	m.velocity = DOWNFIELD * rated_tuning.top_speed_mps
	var out := m.step(Vector3(1, 0, 0), false, DT)
	var turned_deg := rad_to_deg(DOWNFIELD.angle_to(out.normalized()))
	var expected_cap := _mode_tuning.turn_cap_deg_s(0.0, 1.0) * DT
	assert_float(turned_deg).is_equal_approx(expected_cap, 0.1)
