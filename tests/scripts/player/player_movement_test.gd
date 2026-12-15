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


func test_a_burst_raises_top_speed_then_ends() -> void:
	_move.start_burst(1.2, 0.5)
	_run(DOWNFIELD, false, 1.0 + _tuning.time_to_top_speed_s)
	assert_float(_move.burst_scale()).is_equal(1.0)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.01)
	var fast := PlayerMovement.new(_tuning)
	fast.start_burst(1.2, 10.0)
	for i in roundi(_tuning.time_to_top_speed_s * 2.0 / DT):
		fast.step(DOWNFIELD, false, DT)
	assert_float(fast.get_speed()).is_equal_approx(_tuning.top_speed_mps * 1.2, 0.05)


func test_a_burst_of_no_scale_or_time_is_ignored_and_reset_clears_it() -> void:
	_move.start_burst(1.0, 1.0)
	_move.start_burst(1.2, 0.0)
	assert_float(_move.burst_scale()).is_equal(1.0)
	_move.start_burst(1.2, 1.0)
	assert_float(_move.burst_scale()).is_equal(1.2)
	_move.reset_burst()
	assert_float(_move.burst_scale()).is_equal(1.0)
	assert_float(_move.burst_time_left()).is_equal(0.0)


func test_add_turbo_clamps_and_reports_what_it_added() -> void:
	_move.turbo = 0.5
	assert_float(_move.add_turbo(0.2)).is_equal_approx(0.2, 0.0001)
	assert_float(_move.add_turbo(0.9)).is_equal_approx(0.3, 0.0001)
	assert_float(_move.turbo).is_equal(1.0)
	assert_float(_move.add_turbo(0.1)).is_equal(0.0)


func test_reaches_top_speed_in_time_from_data() -> void:
	_run(DOWNFIELD, false, _tuning.time_to_top_speed_s)
	assert_float(_move.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.01)


func test_not_at_top_speed_before_time_from_data() -> void:
	var accel_time := (1.0 - _tuning.launch_speed_share) * _tuning.time_to_top_speed_s
	_run(DOWNFIELD, false, accel_time * 0.5)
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
	_run(DOWNFIELD * _tuning.walk_speed_share * 0.9, false, 1.0)
	_run(DOWNFIELD * _tuning.walk_speed_share * 0.9, false, 1.0)
	assert_float(_move.turbo).is_greater(low)
	assert_float(_move.turbo).is_less_equal(low + 2.0 * _tuning.turbo_walk_refill_per_s + 0.01)


func test_refill_between_plays_fills_bar() -> void:
	_run(DOWNFIELD, true, 2.0)
	_move.refill_turbo()
	assert_float(_move.turbo).is_equal(1.0)


## Turn rate at top speed without turbo: the carve (#492) has already eased it down.
func _top_speed_turn_rate_deg_s() -> float:
	var turbo_top := _tuning.top_speed_mps * _tuning.turbo_multiplier
	var from := _tuning.top_speed_mps * _tuning.carve_start_speed_share
	var share := clampf((_tuning.top_speed_mps - from) / maxf(turbo_top - from, 0.001), 0.0, 1.0)
	return _tuning.cut_turn_rate_deg_s * lerpf(1.0, _tuning.sprint_turn_rate_scale, share)


func test_running_cuts_finish_quickly_with_more_speed_than_a_standing_start() -> void:
	for degrees: float in [45.0, 90.0]:
		var direction := DOWNFIELD.rotated(Vector3.UP, deg_to_rad(degrees))
		var steps := ceili(degrees / (_top_speed_turn_rate_deg_s() * DT))
		var from_rest := PlayerMovement.new(_tuning)
		_move.sync_velocity(DOWNFIELD * _tuning.top_speed_mps)
		for i in steps:
			_move.step(direction, false, DT)
			from_rest.step(direction, false, DT)
		assert_float(_move.velocity.normalized().dot(direction)).is_greater(0.999)
		assert_float(_move.get_speed()).is_greater(_tuning.top_speed_mps * 0.75)
		# Starts are quick (#711), so a standing start closes much of the gap on a wide
		# cut, but the running cut still comes out faster.
		assert_float(_move.get_speed()).is_greater(from_rest.get_speed() * 1.05)


func test_a_gentle_weave_keeps_nearly_full_speed() -> void:
	_move.sync_velocity(DOWNFIELD * _tuning.top_speed_mps)
	var direction := DOWNFIELD.rotated(Vector3.UP, deg_to_rad(-15.0))
	_run(direction, false, 2 * DT)
	assert_float(_move.velocity.normalized().dot(direction)).is_greater(0.999)
	assert_float(_move.get_speed()).is_greater(_tuning.top_speed_mps * 0.95)


func test_high_agility_turns_sooner_and_retains_more_speed() -> void:
	var mapping := preload("res://data/players/rating_mapping.tres")
	var player := PlayerData.new()
	player.agility = PlayerData.RATING_MIN
	var low := PlayerMovement.new(mapping.movement_tuning_for(_tuning, player))
	player.agility = PlayerData.RATING_MAX
	var high := PlayerMovement.new(mapping.movement_tuning_for(_tuning, player))
	# Quick acceleration (#711) wins a carve's lost speed back inside the turn, which
	# would hide the retention: slow it right down here so only the turn shows.
	low.tuning.time_to_top_speed_s = 100.0
	high.tuning.time_to_top_speed_s = 100.0
	low.sync_velocity(DOWNFIELD * low.tuning.top_speed_mps)
	high.sync_velocity(low.velocity)
	for i in 5:
		low.step(Vector3.RIGHT, false, DT)
		high.step(Vector3.RIGHT, false, DT)
	assert_float(high.velocity.normalized().x).is_greater(low.velocity.normalized().x)
	# The carve (#492) widens the arc at speed, so the slow turner needs more steps.
	for i in 14:
		low.step(Vector3.RIGHT, false, DT)
		high.step(Vector3.RIGHT, false, DT)
	assert_float(low.velocity.normalized().x).is_greater(0.999)
	assert_float(high.get_speed()).is_greater(low.get_speed() + 0.5)


func test_reversal_brakes_and_pivots_without_sideways_drift() -> void:
	_move.sync_velocity(DOWNFIELD * _tuning.top_speed_mps)
	var skid_m := 0.0
	for i in 12:
		_move.step(-DOWNFIELD, false, DT)
		skid_m += maxf(0.0, _move.velocity.z) * DT
		assert_float(absf(_move.velocity.x)).is_less(0.001)
	assert_float(skid_m).is_less(1.0)
	assert_float(_move.velocity.z).is_less(0.0)


func test_ignores_vertical_direction() -> void:
	_run(Vector3(0, 1, 0), false, 1.0)
	assert_float(_move.get_speed()).is_equal(0.0)
	assert_float(_move.velocity.y).is_equal(0.0)


func test_first_step_launch_burst_off_the_line_and_out_of_reversal() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	assert_float(_tuning.launch_speed_share).is_greater(0.0)
	# Frame 1 from standstill starts at launch_speed_share of target speed (scaling with stick tilt).
	var v_full := _move.step(DOWNFIELD, false, DT)
	assert_float(v_full.length()).is_equal_approx(_tuning.top_speed_mps * _tuning.launch_speed_share, 0.01)
	var half_move := PlayerMovement.new(_tuning)
	var v_half := half_move.step(DOWNFIELD * 0.5, false, DT)
	assert_float(v_half.length()).is_equal_approx(_tuning.top_speed_mps * 0.5 * _tuning.launch_speed_share, 0.01)
	# Reversing from just above zero crosses stop_time and launches cleanly in the new direction.
	_move.sync_velocity(DOWNFIELD * 0.2)
	var rev := _move.step(-DOWNFIELD, false, DT)
	assert_float(rev.z).is_less(-_tuning.top_speed_mps * _tuning.launch_speed_share + 0.01)
	# Validation catches out-of-range launch_speed_share.
	_tuning.launch_speed_share = 0.8
	assert_int(_tuning.validate().size()).is_greater_equal(1)


func test_sync_velocity_keeps_wall_stop() -> void:
	_run(DOWNFIELD, false, 2.0)
	_move.sync_velocity(Vector3(0, -3, 0))
	assert_float(_move.get_speed()).is_equal(0.0)


func test_sharp_cut_over_90_deg_triggers_plant_then_cut_boost() -> void:
	_move.sync_velocity(DOWNFIELD * _tuning.top_speed_mps)
	var sharp := DOWNFIELD.rotated(Vector3.UP, deg_to_rad(120.0))
	# First step into the >90 deg cut enters the 0.1s Plant/Cut state and drops speed.
	var v1 := _move.step(sharp, false, DT)
	assert_bool(_move.is_planting()).is_true()
	assert_float(v1.length()).is_less(_tuning.top_speed_mps * 0.7)
	# Step through the 0.1s plant window: finishes planting and bursts out in the new direction.
	_run(sharp, false, _tuning.plant_duration_s)
	assert_bool(_move.is_planting()).is_false()
	assert_float(_move.burst_scale()).is_equal_approx(_tuning.cut_boost_scale, 0.001)
	assert_float(_move.velocity.normalized().dot(sharp)).is_greater(0.99)


func test_turbo_sprint_carves_wider_than_base_run() -> void:
	var base := PlayerMovement.new(_tuning)
	var turbo := PlayerMovement.new(_tuning)
	base.sync_velocity(DOWNFIELD * _tuning.top_speed_mps)
	turbo.sync_velocity(DOWNFIELD * (_tuning.top_speed_mps * _tuning.turbo_multiplier))
	var angled := DOWNFIELD.rotated(Vector3.UP, deg_to_rad(60.0))
	var v_base := base.step(angled, false, DT).normalized()
	var v_turbo := turbo.step(angled, true, DT).normalized()
	assert_float(DOWNFIELD.angle_to(v_turbo)).is_less(DOWNFIELD.angle_to(v_base))


## Heading change in one step at a given speed (turbo as asked), turning toward 60 degrees off.
func _turn_in_one_step(tuning: MovementTuning, speed: float, turbo: bool) -> float:
	var m := PlayerMovement.new(tuning)
	m.sync_velocity(DOWNFIELD * speed)
	var angled := DOWNFIELD.rotated(Vector3.UP, deg_to_rad(60.0))
	return DOWNFIELD.angle_to(m.step(angled, turbo, DT).normalized())


func test_below_the_carve_start_a_runner_turns_at_the_full_cut_rate() -> void:
	var slow := _tuning.top_speed_mps * _tuning.carve_start_speed_share * 0.9
	var full := deg_to_rad(_tuning.cut_turn_rate_deg_s) * DT
	assert_float(_turn_in_one_step(_tuning, slow, false)).is_equal_approx(full, 0.001)


func test_the_carve_widens_from_half_speed_to_turbo() -> void:
	var half := _turn_in_one_step(_tuning, _tuning.top_speed_mps * _tuning.carve_start_speed_share, false)
	var top := _turn_in_one_step(_tuning, _tuning.top_speed_mps, false)
	var turbo_speed := _tuning.top_speed_mps * _tuning.turbo_multiplier
	var turbo := _turn_in_one_step(_tuning, turbo_speed, true)
	assert_float(top).is_less(half)
	assert_float(turbo).is_less(top)
	var expected := deg_to_rad(_tuning.cut_turn_rate_deg_s * _tuning.sprint_turn_rate_scale) * DT
	assert_float(turbo).is_equal_approx(expected, 0.001)


func test_a_carve_start_of_one_keeps_non_turbo_running_at_the_full_rate() -> void:
	_tuning.carve_start_speed_share = 1.0
	var full := deg_to_rad(_tuning.cut_turn_rate_deg_s) * DT
	assert_float(_turn_in_one_step(_tuning, _tuning.top_speed_mps, false)).is_equal_approx(full, 0.001)


func test_high_agility_carves_tighter_at_turbo_through_the_mapping() -> void:
	var mapping := preload("res://data/players/rating_mapping.tres")
	var player := PlayerData.new()
	player.agility = PlayerData.RATING_MIN
	var low := mapping.movement_tuning_for(_tuning, player)
	player.agility = PlayerData.RATING_MAX
	var high := mapping.movement_tuning_for(_tuning, player)
	assert_float(high.sprint_turn_rate_scale).is_greater(low.sprint_turn_rate_scale)
	var speed := _tuning.top_speed_mps * _tuning.turbo_multiplier
	assert_float(_turn_in_one_step(high, speed, true)).is_greater(_turn_in_one_step(low, speed, true))


func test_a_mapping_with_no_carve_range_keeps_the_base_scale() -> void:
	var mapping := (preload("res://data/players/rating_mapping.tres") as RatingMapping).duplicate() as RatingMapping
	mapping.sprint_turn_rate_scale_min = 0.0
	mapping.sprint_turn_rate_scale_max = 0.0
	var player := PlayerData.new()
	assert_float(mapping.movement_tuning_for(_tuning, player).sprint_turn_rate_scale) \
			.is_equal(_tuning.sprint_turn_rate_scale)
	assert_array(mapping.validate()).is_empty()


func test_validate_rejects_a_bad_carve_start_and_a_bad_agility_carve_range() -> void:
	_tuning.carve_start_speed_share = 1.5
	assert_bool(_tuning.validate().is_empty()).is_false()
	var mapping := (preload("res://data/players/rating_mapping.tres") as RatingMapping).duplicate() as RatingMapping
	mapping.sprint_turn_rate_scale_min = 0.6
	mapping.sprint_turn_rate_scale_max = 0.4
	assert_bool(mapping.validate().is_empty()).is_false()


func test_accel_scale_slows_the_start_but_not_top_speed_or_the_stop() -> void:
	var slow := PlayerMovement.new(_tuning)
	slow.accel_scale = 0.5
	for i in 6:
		_move.step(DOWNFIELD, false, DT)
		slow.step(DOWNFIELD, false, DT)
	assert_float(slow.get_speed()).is_less(_move.get_speed())
	for i in roundi(4.0 / DT):
		slow.step(DOWNFIELD, false, DT)
	assert_float(slow.get_speed()).is_equal_approx(_tuning.top_speed_mps, 0.001)
	# Braking is the stop deceleration, untouched by the scale.
	slow.step(Vector3.ZERO, false, DT)
	assert_float(slow.get_speed()).is_equal_approx(_tuning.top_speed_mps - _tuning.deceleration() * DT, 0.001)
