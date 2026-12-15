# Wall and fence bounce clip choice (issue #756): surface, wall side and
# handedness pick the authored side whose runtime mirror leaves the ball in
# the carrier's own arm.
class_name WallBounceClipTest
extends GdUnitTestSuite

const LEFT_AWAY := Vector3.LEFT
const RIGHT_AWAY := Vector3.RIGHT


func test_wall_and_fence_clips_are_registered_ball_hand_oneshots() -> void:
	for clip: StringName in [PlayerVisual.WALL_BOUNCE_REACT, PlayerVisual.WALL_BOUNCE_REACT_RIGHT,
			PlayerVisual.FENCE_BOUNCE_REACT, PlayerVisual.FENCE_BOUNCE_REACT_RIGHT]:
		var entry: Dictionary = PlayerVisual.MOVE_CLIPS[clip]
		assert_bool(entry.get("ball_hand", false)).override_failure_message(String(clip)).is_true()
		assert_bool(entry.get("loop", true)).override_failure_message(String(clip)).is_false()
		assert_bool(WallBounceClip.is_clip(clip)).is_true()
	assert_bool(WallBounceClip.is_clip(&"wall_run")).is_false()


func test_the_clip_picks_surface_and_the_authored_side_for_each_hand() -> void:
	# Right-handed: a wall on the left is the authored clip; a wall on the right is its _right copy.
	assert_str(String(WallBounceClip.clip_for(false, LEFT_AWAY, false))).is_equal("wall_bounce_react")
	assert_str(String(WallBounceClip.clip_for(false, RIGHT_AWAY, false))).is_equal("wall_bounce_react_right")
	assert_str(String(WallBounceClip.clip_for(true, LEFT_AWAY, false))).is_equal("fence_bounce_react")
	assert_str(String(WallBounceClip.clip_for(true, RIGHT_AWAY, false))).is_equal("fence_bounce_react_right")
	# Left-handed: the load-time mirror swaps the body side too, so the other source is used.
	assert_str(String(WallBounceClip.clip_for(false, LEFT_AWAY, true))).is_equal("wall_bounce_react_right")
	assert_str(String(WallBounceClip.clip_for(false, RIGHT_AWAY, true))).is_equal("wall_bounce_react")
	assert_str(String(WallBounceClip.clip_for(true, LEFT_AWAY, true))).is_equal("fence_bounce_react_right")
	assert_str(String(WallBounceClip.clip_for(true, RIGHT_AWAY, true))).is_equal("fence_bounce_react")


func test_a_wall_directly_behind_or_ahead_takes_the_left_authored_side() -> void:
	assert_str(String(WallBounceClip.clip_for(false, Vector3.ZERO, false))).is_equal("wall_bounce_react")
	assert_str(String(WallBounceClip.clip_for(false, Vector3(0, 0, 1), false))).is_equal("wall_bounce_react")
