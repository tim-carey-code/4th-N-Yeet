# Unit tests for CarrierRunClips (issue #752, batch 7).
class_name CarrierRunClipsTest
extends GdUnitTestSuite

const FRAME := 1.0 / 60.0


func test_carrier_blend_eases_in_and_out_over_duration() -> void:
	var c := CarrierRunClips.new()
	assert_float(c.carrier_blend).is_equal(0.0)
	assert_bool(c.is_carrier_active()).is_false()

	# Halfway through CARRIER_BLEND_S.
	c.step_carrier_blend(CarrierRunClips.CARRIER_BLEND_S * 0.5, true, true)
	assert_float(c.carrier_blend).is_equal_approx(0.5, 0.001)
	assert_bool(c.is_carrier_active()).is_false()

	# Completes ease-in.
	c.step_carrier_blend(CarrierRunClips.CARRIER_BLEND_S * 0.5, true, true)
	assert_float(c.carrier_blend).is_equal_approx(1.0, 0.001)
	assert_bool(c.is_carrier_active()).is_true()

	# Eases back out when ball is gone.
	c.step_carrier_blend(CarrierRunClips.CARRIER_BLEND_S, false, true)
	assert_float(c.carrier_blend).is_equal_approx(0.0, 0.001)
	assert_bool(c.is_carrier_active()).is_false()


func test_carrier_blend_stays_zero_when_clips_missing() -> void:
	var c := CarrierRunClips.new()
	c.step_carrier_blend(CarrierRunClips.CARRIER_BLEND_S, true, false)
	assert_float(c.carrier_blend).is_equal(0.0)
	assert_bool(c.is_carrier_active()).is_false()


func test_turn_scale_fits_yaw_rate_and_clamps() -> void:
	# 90 deg in 0.4 s requires PI/2 / 0.4 rad/s for 1.0x.
	var exact_rate := (PI * 0.5) / 0.4
	assert_float(CarrierRunClips.turn_scale_for(exact_rate, 0.4)).is_equal_approx(1.0, 0.001)
	assert_float(CarrierRunClips.turn_scale_for(0.1, 0.4)).is_equal(CarrierRunClips.TURN_MIN_SCALE)
	assert_float(CarrierRunClips.turn_scale_for(20.0, 0.4)).is_equal(CarrierRunClips.TURN_MAX_SCALE)


func test_step_turn_triggers_left_and_right_below_run_start() -> void:
	var c := CarrierRunClips.new()
	# Below yaw threshold: no turn.
	c.step_turn(FRAME, 0.0, 0.5, true, false, 0.3, 0.4, 0.4)
	assert_str(String(c.turn_clip)).is_empty()

	# Positive yaw rate: left turn.
	c.step_turn(FRAME, 0.0, 3.0, true, false, 0.3, 0.4, 0.4)
	assert_str(String(c.turn_clip)).is_equal(String(CarrierRunClips.TURN_IN_PLACE_LEFT_90))
	assert_float(c.turn_scale).is_equal_approx(CarrierRunClips.turn_scale_for(3.0, 0.4), 0.001)

	# Reversing yaw rate switches immediately to right turn.
	c.step_turn(FRAME, 0.0, -3.5, true, false, 0.3, 0.4, 0.4)
	assert_str(String(c.turn_clip)).is_equal(String(CarrierRunClips.TURN_IN_PLACE_RIGHT_90))
	assert_float(c.turn_age_s).is_equal(0.0)

	# Speeding past RUN_START_FROM_MPS clears the turn.
	c.step_turn(FRAME, 0.35, -3.5, true, false, 0.3, 0.4, 0.4)
	assert_str(String(c.turn_clip)).is_empty()


func test_gait_length_clip_maps_when_carrier_active() -> void:
	assert_str(String(CarrierRunClips.gait_length_clip(&"Jog", false))).is_equal("Jog")
	assert_str(String(CarrierRunClips.gait_length_clip(&"Sprint", false))).is_equal("Sprint")
	assert_str(String(CarrierRunClips.gait_length_clip(&"Jog", true))) \
			.is_equal(String(CarrierRunClips.CARRIER_JOG))
	assert_str(String(CarrierRunClips.gait_length_clip(&"Sprint", true))) \
			.is_equal(String(CarrierRunClips.CARRIER_SPRINT))
