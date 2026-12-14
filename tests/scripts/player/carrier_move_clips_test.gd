# Unit tests for CarrierMoveClips (issue #753, batch 8).
class_name CarrierMoveClipsTest
extends GdUnitTestSuite

const FRAME := 1.0 / 60.0


func test_juke_clip_for_picks_by_variant_and_side() -> void:
	assert_str(String(CarrierMoveClips.juke_clip_for(CarrierMoves.JukeVariant.SIDE_STEP, -1))) \
			.is_equal("juke_left")
	assert_str(String(CarrierMoveClips.juke_clip_for(CarrierMoves.JukeVariant.SIDE_STEP, 1))) \
			.is_equal("juke_right")
	assert_str(String(CarrierMoveClips.juke_clip_for(CarrierMoves.JukeVariant.SIDE_HOP, -1))) \
			.is_equal(String(CarrierMoveClips.JUKE_HOP_LEFT))
	assert_str(String(CarrierMoveClips.juke_clip_for(CarrierMoves.JukeVariant.SIDE_HOP, 1))) \
			.is_equal(String(CarrierMoveClips.JUKE_HOP_RIGHT))
	assert_str(String(CarrierMoveClips.juke_clip_for(CarrierMoves.JukeVariant.HEAD_FAKE, -1))) \
			.is_equal(String(CarrierMoveClips.HEAD_FAKE_LEFT))
	assert_str(String(CarrierMoveClips.juke_clip_for(CarrierMoves.JukeVariant.HEAD_FAKE, 1))) \
			.is_equal(String(CarrierMoveClips.HEAD_FAKE_RIGHT))


func test_trucked_fall_transitions_to_get_up_and_clears() -> void:
	var c := CarrierMoveClips.new()
	assert_bool(c.is_trucked_down()).is_false()
	assert_str(String(c.active_fall_clip(true, true))).is_empty()

	c.start_trucked_fall(0.6, 0.4)
	assert_bool(c.is_trucked_down()).is_true()
	assert_str(String(c.active_fall_clip(true, true))) \
			.is_equal(String(CarrierMoveClips.TRUCKED_FALL))

	# Advance past fall duration into get_up.
	c.step(0.61)
	assert_bool(c.is_trucked_down()).is_true()
	assert_str(String(c.active_fall_clip(true, true))).is_equal("get_up")

	# Fallback when clips are missing.
	assert_str(String(c.active_fall_clip(true, false))).is_empty()

	# Advance past get_up duration.
	c.step(0.41)
	assert_bool(c.is_trucked_down()).is_false()
	assert_str(String(c.active_fall_clip(true, true))).is_empty()


func test_helpers_identify_hop_and_carrier_move_clips() -> void:
	assert_bool(CarrierMoveClips.is_juke_hop(CarrierMoveClips.JUKE_HOP_LEFT)).is_true()
	assert_bool(CarrierMoveClips.is_juke_hop(CarrierMoveClips.JUKE_HOP_RIGHT)).is_true()
	assert_bool(CarrierMoveClips.is_juke_hop(CarrierMoveClips.TRUCK_SHOULDER)).is_false()
	assert_bool(CarrierMoveClips.is_carrier_move_clip(CarrierMoveClips.TRUCK_SHOULDER)).is_true()
	assert_bool(CarrierMoveClips.is_carrier_move_clip(CarrierMoveClips.HEAD_FAKE_LEFT)).is_true()
	assert_bool(CarrierMoveClips.is_carrier_move_clip(CarrierMoveClips.TRUCKED_FALL)).is_false()
