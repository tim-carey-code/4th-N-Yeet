# gdUnit4 tests for TacklingClips (issue #754).
class_name TacklingClipsTest
extends GdUnitTestSuite


func test_lunge_clip_for_standing_wrap_and_big_hit() -> void:
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.WRAP, PlayerController.LungePhase.WINDUP))) \
		.is_equal("tackle_lunge_wrap")
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.WRAP, PlayerController.LungePhase.ACTIVE))) \
		.is_equal("tackle_lunge_wrap")
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.BIG_HIT, PlayerController.LungePhase.WINDUP))) \
		.is_equal("tackle_lunge_big_hit")
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.BIG_HIT, PlayerController.LungePhase.ACTIVE))) \
		.is_equal("tackle_lunge_big_hit")


func test_lunge_clip_for_recover_returns_whiff_stumble() -> void:
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.WRAP, PlayerController.LungePhase.RECOVER))) \
		.is_equal("tackle_whiff_stumble")
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.BIG_HIT, PlayerController.LungePhase.RECOVER))) \
		.is_equal("tackle_whiff_stumble")


func test_lunge_clip_for_ignores_dive_and_idle() -> void:
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.DIVE, PlayerController.LungePhase.ACTIVE))).is_empty()
	assert_str(String(TacklingClips.lunge_clip_for(
			Tackle.Attempt.WRAP, PlayerController.LungePhase.NONE))).is_empty()


func test_is_wrap_from_behind_checks_carrier_facing_dot() -> void:
	var fwd := Vector3(0.0, 0.0, 1.0)
	var carrier := Vector3(0.0, 0.0, 0.0)
	# Tackler directly behind (-Z) -> dot -1.0 < -0.3 -> true.
	assert_bool(TacklingClips.is_wrap_from_behind(
			fwd, carrier, Vector3(0.0, 0.0, -2.0), -0.3)).is_true()
	# Tackler in front (+Z) -> dot +1.0 -> false.
	assert_bool(TacklingClips.is_wrap_from_behind(
			fwd, carrier, Vector3(0.0, 0.0, 2.0), -0.3)).is_false()
	# Tackler at 90 degrees (side) -> dot 0.0 -> false.
	assert_bool(TacklingClips.is_wrap_from_behind(
			fwd, carrier, Vector3(2.0, 0.0, 0.0), -0.3)).is_false()
	# Degenerate zero distance or zero facing -> false.
	assert_bool(TacklingClips.is_wrap_from_behind(
			fwd, carrier, carrier, -0.3)).is_false()
	assert_bool(TacklingClips.is_wrap_from_behind(
			Vector3.ZERO, carrier, Vector3(0.0, 0.0, -1.0), -0.3)).is_false()


func test_pump_fake_bite_lifecycle_and_missing_clip_fallback() -> void:
	var clips := TacklingClips.new()
	assert_str(String(clips.active_bite_clip(true))).is_empty()
	clips.start_pump_fake_bite(0.0)
	assert_str(String(clips.active_bite_clip(true))).is_empty()

	clips.start_pump_fake_bite(0.4)
	assert_str(String(clips.active_bite_clip(true))).is_equal("pump_fake_bite")
	# Missing clip file returns empty so coded fallback stays active.
	assert_str(String(clips.active_bite_clip(false))).is_empty()

	clips.step(0.2)
	assert_str(String(clips.active_bite_clip(true))).is_equal("pump_fake_bite")
	clips.step(0.25)
	assert_str(String(clips.active_bite_clip(true))).is_empty()

	clips.start_pump_fake_bite(0.5)
	clips.reset()
	assert_str(String(clips.active_bite_clip(true))).is_empty()
