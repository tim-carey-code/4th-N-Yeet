# Integration tests for batch 7 ball carrier locomotion and turn-in-place
# wiring in PlayerVisual (issue #752).
class_name PlayerVisualBatch7ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const FRAME := 1.0 / 60.0


func _body() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _frames(body: PlayerController, count: int) -> void:
	for i in count:
		var visual := _visual(body)
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func test_carrier_clips_load_and_tree_has_carrier_locomotion_blend() -> void:
	var visual := _visual(_body())
	for clip: StringName in [
		CarrierRunClips.CARRIER_IDLE,
		CarrierRunClips.CARRIER_JOG,
		CarrierRunClips.CARRIER_SPRINT,
		CarrierRunClips.TURN_IN_PLACE_LEFT_90,
		CarrierRunClips.TURN_IN_PLACE_RIGHT_90,
	]:
		assert_bool(visual.animation_player.has_animation(clip)) \
				.override_failure_message(String(clip)).is_true()
	var root := visual.animation_tree.tree_root as AnimationNodeBlendTree
	assert_object(root.get_node(&"carrier_locomotion")).is_not_null()
	assert_object(root.get_node(&"locomotion_blend")).is_not_null()


func test_held_ball_blends_carrier_locomotion_and_marks_ball_tucked() -> void:
	var body := _body()
	var visual := _visual(body)
	var ball := auto_free(BALL_SCENE.instantiate()) as Ball
	add_child(ball)

	_frames(body, 2)
	assert_float(float(visual.animation_tree.get(PlayerVisual.CARRIER_BLEND_PARAM))).is_equal(0.0)
	assert_bool(visual.is_ball_tucked()).is_false()

	visual.set_held_ball(ball)
	_frames(body, 10)
	assert_float(float(visual.animation_tree.get(PlayerVisual.CARRIER_BLEND_PARAM))) \
			.is_equal_approx(1.0, 0.001)
	assert_bool(visual.is_ball_tucked()).is_true()

	visual.set_held_ball(null)
	_frames(body, 10)
	assert_float(float(visual.animation_tree.get(PlayerVisual.CARRIER_BLEND_PARAM))).is_equal(0.0)
	assert_bool(visual.is_ball_tucked()).is_false()


func test_carrier_jog_keeps_stride_time_scale_and_fires_footstep_events() -> void:
	var body := _body()
	var visual := _visual(body)
	var ball := auto_free(BALL_SCENE.instantiate()) as Ball
	add_child(ball)
	visual.set_held_ball(ball)
	body.movement.velocity = Vector3(0.0, 0.0, visual.tuning.jog_speed_mps)
	var fired: Array[StringName] = []
	visual.anim_event.connect(func(e: AnimEvent, _pos: Vector3, _spd: float) -> void:
		fired.append(e.cue_id))

	_frames(body, 45)
	assert_float(float(visual.animation_tree.get(PlayerVisual.CARRIER_SPACE_PARAM))) \
			.is_equal_approx(visual.tuning.jog_speed_mps, 0.01)
	assert_float(visual.time_scale).is_equal_approx(1.0, 0.05)
	assert_bool(fired.has(&"footstep_turf")).is_true()


func test_turn_in_place_triggers_from_yaw_rate_while_slow() -> void:
	var body := _body()
	var visual := _visual(body)
	_frames(body, 2)
	body.rotation.y += 4.0 * FRAME
	_frames(body, 1)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(CarrierRunClips.TURN_IN_PLACE_LEFT_90))
	body.rotation.y -= 4.0 * FRAME
	_frames(body, 1)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(CarrierRunClips.TURN_IN_PLACE_RIGHT_90))


func test_missing_carrier_clips_fall_back_to_plain_locomotion() -> void:
	var body := _body()
	var visual := _visual(body)
	var lib := visual.animation_player.get_animation_library(&"")
	lib.remove_animation(CarrierRunClips.CARRIER_IDLE)
	lib.remove_animation(CarrierRunClips.CARRIER_JOG)
	lib.remove_animation(CarrierRunClips.CARRIER_SPRINT)
	visual._move_clips_ready.erase(CarrierRunClips.CARRIER_IDLE)
	visual._move_clips_ready.erase(CarrierRunClips.CARRIER_JOG)
	visual._move_clips_ready.erase(CarrierRunClips.CARRIER_SPRINT)

	var ball := auto_free(BALL_SCENE.instantiate()) as Ball
	add_child(ball)
	visual.set_held_ball(ball)
	_frames(body, 10)
	assert_float(float(visual.animation_tree.get(PlayerVisual.CARRIER_BLEND_PARAM))).is_equal(0.0)
	assert_bool(visual.is_ball_tucked()).is_false()
