# Tests for CutTableTuning, MomentumCarry, and PlayerMovement integration (#608).
extends GdUnitTestSuite

const MOVE_TUNING_PATH := "res://data/players/movement_tuning.tres"
const CUT_TABLE_PATH := "res://data/players/cut_table_tuning.tres"
const CARRY_TUNING_PATH := "res://data/players/momentum_carry_tuning.tres"
const DT := 1.0 / 60.0
const DOWNFIELD := Vector3(0, 0, 1)

var _move_tuning: MovementTuning
var _cut_table: CutTableTuning
var _carry_tuning: MomentumCarryTuning


func before_test() -> void:
	_move_tuning = (load(MOVE_TUNING_PATH) as MovementTuning).duplicate() as MovementTuning
	_cut_table = (load(CUT_TABLE_PATH) as CutTableTuning).duplicate() as CutTableTuning
	_carry_tuning = (load(CARRY_TUNING_PATH) as MomentumCarryTuning).duplicate() as MomentumCarryTuning


func test_resources_load_and_validate() -> void:
	assert_array(Array(_cut_table.validate())).is_empty()
	assert_array(Array(_carry_tuning.validate())).is_empty()
	var bad_carry := _carry_tuning.duplicate() as MomentumCarryTuning
	bad_carry.window_s = 0.0
	assert_array(Array(bad_carry.validate())).is_not_empty()


func test_cut_table_selects_band_by_angle() -> void:
	assert_object(_cut_table.pick_band(20.0)).is_null()
	assert_str(String(_cut_table.pick_band(60.0).id)).is_equal("sharp_cut")
	assert_str(String(_cut_table.pick_band(110.0).id)).is_equal("hard_cut")
	assert_str(String(_cut_table.pick_band(150.0).id)).is_equal("pivot_cut")


func test_momentum_carry_captures_decays_mirrors_and_ends_at_window() -> void:
	var carry := MomentumCarry.new(_carry_tuning)
	carry.capture(Vector3(12.0, 0.0, 0.0))
	assert_bool(carry.is_active()).is_true()

	var first := carry.step(DT)
	assert_float(first.x).is_greater(0.0)
	assert_float(first.x).is_less_equal(_carry_tuning.max_carry_mps)

	carry.mirror_x()
	var mirrored := carry.step(DT)
	assert_float(mirrored.x).is_less(0.0)

	for _i in 20:
		carry.step(DT)
	assert_bool(carry.is_active()).is_false()
	assert_vector(carry.step(DT)).is_equal(Vector3.ZERO)


func test_player_movement_uses_cut_table_and_momentum_carry_when_attached() -> void:
	var m := PlayerMovement.new(_move_tuning)
	m.cut_table = _cut_table
	m.momentum_carry = MomentumCarry.new(_carry_tuning)
	for _i in 45:
		m.step(DOWNFIELD, false, DT)
	# Cut 105 deg (hard_cut band).
	var out := m.step(Vector3(1, 0, -0.26).normalized(), false, DT)
	assert_bool(m.is_planting()).is_true()
	assert_str(String(m.active_cut_band_id())).is_equal("hard_cut")
	assert_float(out.z).is_greater(0.0)

	for _i in 12:
		m.step(Vector3(1, 0, -0.26).normalized(), false, DT)
	assert_bool(m.is_planting()).is_false()
	assert_str(String(m.active_cut_band_id())).is_equal("")
