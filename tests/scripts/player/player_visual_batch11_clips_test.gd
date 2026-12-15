# Integration tests for the batch-11 wall and fence bounce clips in PlayerVisual
# (issue #756): both surfaces, both sides and both carrier hands, with the
# coded pose kept as the fallback.
class_name PlayerVisualBatch11ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0


func _body(left_handed := false) -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT if left_handed else PlayerData.Hand.RIGHT
	body.player_data = data
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _run(visual: PlayerVisual, frames: int) -> void:
	for i in frames:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func test_all_wall_bounce_clips_load_with_the_react_length() -> void:
	var visual := _visual(_body())
	for clip: StringName in [PlayerVisual.WALL_BOUNCE_REACT, PlayerVisual.WALL_BOUNCE_REACT_RIGHT,
			PlayerVisual.FENCE_BOUNCE_REACT, PlayerVisual.FENCE_BOUNCE_REACT_RIGHT]:
		assert_bool(visual.animation_player.has_animation(clip)) \
				.override_failure_message(String(clip)).is_true()
		if visual.animation_player.has_animation(clip):
			var anim := visual.animation_player.get_animation(clip)
			assert_float(anim.length).override_failure_message(String(clip)) \
					.is_equal_approx(visual.wall_react.duration_s, 1.0 / 30.0)
			assert_int(anim.loop_mode).is_equal(Animation.LOOP_NONE)
		assert_float(visual._clip_play_s(clip)).override_failure_message(String(clip)) \
				.is_equal_approx(visual.wall_react.duration_s, 0.001)


func test_each_impact_picks_surface_side_and_hand_and_tucks_the_ball_in_that_hand() -> void:
	var cases := [
		[false, false, Vector3.LEFT, "wall_bounce_react", "R"],
		[false, false, Vector3.RIGHT, "wall_bounce_react_right", "R"],
		[false, true, Vector3.LEFT, "wall_bounce_react_right", "L"],
		[false, true, Vector3.RIGHT, "wall_bounce_react", "L"],
		[true, false, Vector3.LEFT, "fence_bounce_react", "R"],
		[true, false, Vector3.RIGHT, "fence_bounce_react_right", "R"],
		[true, true, Vector3.LEFT, "fence_bounce_react_right", "L"],
		[true, true, Vector3.RIGHT, "fence_bounce_react", "L"],
	]
	for c: Array in cases:
		var body := _body(c[1])
		var visual := _visual(body)
		body.wall_impact.emit(8.0, c[2], c[0])
		_run(visual, 2)
		assert_str(String(visual.active_move_clip())).override_failure_message(str(c)).is_equal(c[3])
		assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)) \
				.override_failure_message("coded pose must be off while the clip draws it").is_true()
		# Frame 0 of the clip is the ready stance: the tucked ball wrist is the near hand.
		var hands := _hand_x(body, visual, visual.active_move_clip())
		var near := absf(hands[0])
		var far := absf(hands[1])
		if c[4] == "R":
			assert_float(hands[0]).override_failure_message("right-handed ball arm for %s" % str(c)).is_less(0.0)
			assert_float(near).is_less(far)
		else:
			assert_float(hands[1]).override_failure_message("left-handed ball arm for %s" % str(c)).is_greater(0.0)
			assert_float(far).is_less(near)
		# After the reaction the clip hands back to locomotion.
		_run(visual, int(visual.wall_react.duration_s / FRAME) + 4)
		assert_str(String(visual.active_move_clip())).is_empty()
		assert_bool(visual.is_in_wall_react()).is_false()


func test_wall_bounce_left_and_right_lean_away_from_the_side_of_the_wall() -> void:
	var body := _body()
	var visual := _visual(body)
	# Left wall, first authored side: the body folds toward +X (left).
	var left_lean := _head_x(body, visual, PlayerVisual.WALL_BOUNCE_REACT, 0.15)
	assert_float(left_lean).is_greater(0.02)
	# Right wall, right-authored source: the body folds the other way.
	var right_lean := _head_x(body, visual, PlayerVisual.WALL_BOUNCE_REACT_RIGHT, 0.15)
	assert_float(right_lean).is_less(-0.02)


func test_fence_bounce_whips_away_from_the_fence() -> void:
	var body := _body()
	var visual := _visual(body)
	# Wall on the left (+X): the whip moves the head away, toward -X.
	assert_float(_head_x(body, visual, PlayerVisual.FENCE_BOUNCE_REACT, 0.19)).is_less(-0.02)
	assert_float(_head_x(body, visual, PlayerVisual.FENCE_BOUNCE_REACT_RIGHT, 0.19)).is_greater(0.02)


func test_soft_impacts_use_no_clip_and_a_missing_clip_keeps_the_coded_pose() -> void:
	var body := _body()
	var visual := _visual(body)
	body.wall_impact.emit(visual.wall_react.min_impact_mps - 0.5, Vector3.LEFT, false)
	_run(visual, 2)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual.is_in_wall_react()).is_false()

	visual._move_clips_ready[PlayerVisual.WALL_BOUNCE_REACT] = false
	body.wall_impact.emit(8.0, Vector3.LEFT, false)
	_run(visual, 4)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual.is_in_wall_react()).is_true()
	assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()
	# The coded pose recovers on its own.
	_run(visual, int(visual.wall_react.duration_s / FRAME) + 2)
	assert_bool(visual.is_in_wall_react()).is_false()
	assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_a_moving_impact_uses_the_coded_pose_not_the_clip() -> void:
	var body := _body()
	var visual := _visual(body)
	# The fence bounce pushes the body back, so it is usually still moving: the
	# clip's planted feet would skate, so the coded pose draws the reaction.
	body.velocity = Vector3(3.0, 0.0, 0.0)
	body.wall_impact.emit(8.0, Vector3.LEFT, false)
	_run(visual, 4)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual.is_in_wall_react()).is_true()
	assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()
	_run(visual, int(visual.wall_react.duration_s / FRAME) + 2)
	assert_bool(visual.is_in_wall_react()).is_false()
	assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_a_stopped_impact_plays_the_clip() -> void:
	var body := _body()
	var visual := _visual(body)
	assert_float(visual._flat_speed()).is_equal(0.0)
	body.wall_impact.emit(8.0, Vector3.LEFT, false)
	_run(visual, 2)
	assert_str(String(visual.active_move_clip())).is_equal("wall_bounce_react")
	assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_a_clip_in_play_drops_to_the_coded_pose_when_the_body_moves_off() -> void:
	var body := _body()
	var visual := _visual(body)
	body.wall_impact.emit(8.0, Vector3.LEFT, false)
	_run(visual, 2)
	assert_str(String(visual.active_move_clip())).is_equal("wall_bounce_react")
	# A shove mid-reaction: the feet would skate, so the coded pose takes over.
	body.velocity = Vector3(0.0, 0.0, 2.5)
	_run(visual, 2)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual.is_in_wall_react()).is_true()
	assert_bool(visual._react_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_a_second_impact_after_the_cooldown_restarts_the_clip() -> void:
	var body := _body()
	var visual := _visual(body)
	body.wall_impact.emit(8.0, Vector3.LEFT, false)
	_run(visual, 2)
	assert_str(String(visual.active_move_clip())).is_equal("wall_bounce_react")
	_run(visual, int((visual.wall_react.duration_s + visual.wall_react.cooldown_s) / FRAME) + 4)
	assert_str(String(visual.active_move_clip())).is_empty()
	body.wall_impact.emit(8.0, Vector3.LEFT, false)
	_run(visual, 2)
	assert_str(String(visual.active_move_clip())).is_equal("wall_bounce_react")
	assert_float(visual._clip_play_s("wall_bounce_react")) \
			.is_equal_approx(visual.wall_react.duration_s, 0.001)


## X of the head and hips in the body's own frame while `clip` plays at `time_s`.
func _head_x(body: PlayerController, visual: PlayerVisual, clip: StringName, time_s: float) -> float:
	return _bone_x(body, visual, clip, time_s, "Head") - _bone_x(body, visual, clip, time_s, "Hips")


func _bone_x(body: PlayerController, visual: PlayerVisual, clip: StringName, time_s: float,
		bone: String) -> float:
	visual.animation_tree.active = false
	visual.animation_player.play(clip)
	visual.animation_player.seek(time_s, true)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var to_body := body.global_transform.affine_inverse() * skeleton.global_transform
	return (to_body * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin).x


## X of the right and left hands at the clip's first frame in the body's frame.
func _hand_x(body: PlayerController, visual: PlayerVisual, clip: StringName) -> Array[float]:
	visual.animation_tree.active = false
	visual.animation_player.play(clip)
	visual.animation_player.seek(0.0, true)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var to_body := body.global_transform.affine_inverse() * skeleton.global_transform
	return [
		(to_body * skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin).x,
		(to_body * skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin).x,
	]
