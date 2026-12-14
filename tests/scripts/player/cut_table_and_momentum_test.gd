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


func test_resources_load_and_validate_and_reject_gaps_or_overlaps() -> void:
	assert_array(Array(_cut_table.validate())).is_empty()
	assert_array(Array(_carry_tuning.validate())).is_empty()

	var bad_carry := _carry_tuning.duplicate() as MomentumCarryTuning
	bad_carry.window_s = 0.0
	assert_array(Array(bad_carry.validate())).is_not_empty()

	var gap_table := _cut_table.duplicate(true) as CutTableTuning
	gap_table.bands[0].max_angle_deg = 90.0
	assert_array(Array(gap_table.validate())).is_not_empty()

	var overlap_table := _cut_table.duplicate(true) as CutTableTuning
	overlap_table.bands[0].max_angle_deg = 100.0
	assert_array(Array(overlap_table.validate())).is_not_empty()


func test_cut_table_selects_half_open_bands_without_boundary_gaps() -> void:
	assert_object(_cut_table.pick_band(20.0)).is_null()
	assert_str(String(_cut_table.pick_band(94.995).id)).is_equal("sharp_cut")
	assert_str(String(_cut_table.pick_band(95.0).id)).is_equal("hard_cut")
	assert_str(String(_cut_table.pick_band(140.0).id)).is_equal("pivot_cut")
	assert_str(String(_cut_table.pick_band(180.0).id)).is_equal("pivot_cut")


func test_momentum_carry_captures_decays_mirrors_and_scales_surface() -> void:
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

	# Surface scale < 1.0 reduces both captured carry speed and active window length.
	var wet := MomentumCarry.new(_carry_tuning)
	wet.capture(Vector3(8.0, 0.0, 0.0), 0.5)
	var wet_first := wet.step(DT)
	assert_float(wet_first.x).is_less(4.0)
	for _i in 8:
		wet.step(DT)
	assert_bool(wet.is_active()).is_false()


func test_player_movement_cut_and_carry_curve_and_stock_plant_fallback() -> void:
	var m := PlayerMovement.new(_move_tuning)
	m.cut_table = _cut_table
	m.momentum_carry = MomentumCarry.new(_carry_tuning)
	for _i in 45:
		m.step(DOWNFIELD, false, DT)
	# Cut 105 deg (hard_cut band): momentum carry keeps forward +z drift that fades out.
	var cut_dir := Vector3(1, 0, -0.26).normalized()
	var t0 := m.step(cut_dir, false, DT)
	assert_bool(m.is_planting()).is_true()
	assert_str(String(m.active_cut_band_id())).is_equal("hard_cut")
	assert_float(t0.z).is_greater(0.0)

	var t1 := m.step(cut_dir, false, DT)
	assert_float(t1.z).is_less(t0.z)

	for _i in 10:
		m.step(cut_dir, false, DT)
	assert_bool(m.is_planting()).is_false()
	assert_str(String(m.active_cut_band_id())).is_equal("")

	# Stick released mid-cut still decelerates toward zero without hanging in plant.
	m.step(Vector3(-0.26, 0, -1).normalized(), false, DT)
	assert_bool(m.is_planting()).is_true()
	var released := m.step(Vector3.ZERO, false, DT)
	assert_float(released.length()).is_less(_move_tuning.top_speed_mps)

	# When cut_table has no matching band (min_angle > cut), fall back to stock MovementTuning plant.
	var high_table := _cut_table.duplicate(true) as CutTableTuning
	high_table.bands[0].min_angle_deg = 120.0
	high_table.bands[0].max_angle_deg = 130.0
	high_table.bands[1].min_angle_deg = 130.0
	var fb := PlayerMovement.new(_move_tuning)
	fb.cut_table = high_table
	for _i in 45:
		fb.step(DOWNFIELD, false, DT)
	fb.step(Vector3(1, 0, -0.26).normalized(), false, DT)
	assert_bool(fb.is_planting()).is_true()
	assert_str(String(fb.active_cut_band_id())).is_equal("")
