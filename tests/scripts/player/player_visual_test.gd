# Checks for the character model on the player body (issue #124): the capsule
# keeps the collision, the animation tree follows speed and state, and the
# playback rate matches stride to ground speed.
class_name PlayerVisualTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")

var _tuning: PlayerVisualTuning = preload("res://data/players/player_visual_tuning.tres")


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func test_tuning_is_valid() -> void:
	assert_array(_tuning.validate()).is_empty()


func test_capsule_still_owns_collision_and_has_no_capsule_mesh() -> void:
	var body := _player()
	var shape := body.get_node("Shape") as CollisionShape3D
	assert_object(shape.shape).is_instanceof(CapsuleShape3D)
	assert_object(body.get_node_or_null("Mesh")).is_null()
	assert_object(body.find_child("BodyMesh", true, false)).is_not_null()
	# The model is visual only: no physics bodies came with it.
	assert_array(_visual(body).find_children("*", "CollisionObject3D", true, false)).is_empty()


func test_tree_runs_on_the_model_player() -> void:
	var visual := _visual(_player())
	assert_bool(visual.animation_tree.active).is_true()
	for clip in [PlayerVisual.IDLE, PlayerVisual.JOG, PlayerVisual.SPRINT]:
		assert_bool(visual.animation_player.has_animation(clip)).is_true()


func test_blend_position_follows_speed() -> void:
	var visual := _visual(_player())
	var last := -1.0
	for speed in [0.0, 2.0, _tuning.jog_speed_mps, _tuning.sprint_speed_mps]:
		visual.apply(speed, false, false)
		var param := visual.animation_tree.get(PlayerVisual.BLEND_PARAM) as float
		assert_float(param).is_equal_approx(speed, 0.0001)
		assert_float(param).is_greater(last)
		last = param


func test_driving_the_controller_changes_the_parameters() -> void:
	var body := _player()
	var visual := _visual(body)
	visual.apply(0.0, false, false)
	var idle_param := visual.animation_tree.get(PlayerVisual.BLEND_PARAM) as float
	body.move_command = Vector3(0.0, 0.0, 1.0)
	body.turbo_command = true
	for i in 90:
		body.physics_step(1.0 / 60.0)
		visual._physics_process(1.0 / 60.0)
	assert_float(visual.animation_tree.get(PlayerVisual.BLEND_PARAM)).is_greater(idle_param + 4.0)


func test_stride_matches_ground_speed_at_jog_and_sprint() -> void:
	assert_float(PlayerVisual.scale_for_speed(0.0, _tuning)).is_equal(1.0)
	assert_float(PlayerVisual.scale_for_speed(_tuning.jog_speed_mps, _tuning)).is_equal_approx(1.0, 0.001)
	assert_float(PlayerVisual.scale_for_speed(_tuning.sprint_speed_mps, _tuning)).is_equal_approx(1.0, 0.001)


func test_time_scale_stays_inside_the_limits_and_grows_with_speed() -> void:
	var last := 0.0
	for tenth in range(0, 110):
		var speed := tenth / 10.0
		var scale := PlayerVisual.scale_for_speed(speed, _tuning)
		assert_float(scale).is_between(_tuning.min_time_scale, _tuning.max_time_scale)
		if speed >= _tuning.jog_speed_mps:
			assert_float(scale).is_greater_equal(last - 0.0001)
			last = scale
	assert_float(PlayerVisual.scale_for_speed(9.6, _tuning)).is_greater(1.3)


func test_airborne_holds_the_pose_and_down_drops_to_idle() -> void:
	var visual := _visual(_player())
	visual.apply(8.0, true, false)
	assert_float(visual.animation_tree.get(PlayerVisual.SCALE_PARAM)).is_equal(0.0)
	visual.apply(8.0, false, true)
	assert_float(visual.animation_tree.get(PlayerVisual.BLEND_PARAM)).is_equal(0.0)
	assert_float(visual.animation_tree.get(PlayerVisual.SCALE_PARAM)).is_equal(1.0)


func test_jog_pose_differs_from_idle_pose() -> void:
	var visual := _visual(_player())
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var foot := skeleton.find_bone("LeftFoot")
	visual.apply(0.0, false, false)
	visual.animation_tree.advance(0.5)
	var idle_pose := skeleton.get_bone_pose(foot)
	visual.apply(_tuning.jog_speed_mps, false, false)
	visual.animation_tree.advance(0.5)
	var jog_pose := skeleton.get_bone_pose(foot)
	assert_bool(idle_pose.origin.is_equal_approx(jog_pose.origin) and idle_pose.basis.is_equal_approx(jog_pose.basis)).is_false()


func test_wall_run_pose_leans_out_from_the_wall() -> void:
	# The wall is on the body's -X side, so its normal points to +X.
	var pose := PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.0, _tuning)
	var head := pose.basis * Vector3.UP
	assert_float(head.x).is_greater(0.3)
	assert_float(rad_to_deg(Vector3.UP.angle_to(head))).is_equal_approx(_tuning.wall_lean_deg, 0.01)


func test_wall_steps_bob_and_the_spring_settles() -> void:
	var peak := PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.5 / _tuning.wall_step_hz, _tuning)
	assert_float(peak.origin.y).is_equal_approx(_tuning.wall_step_bob_m, 0.0001)
	var start := PlayerVisual.spring_pose(0.0, _tuning)
	assert_float(start.basis.y.y).is_equal_approx(1.0 + _tuning.spring_stretch, 0.0001)
	var done := PlayerVisual.spring_pose(_tuning.spring_s, _tuning)
	assert_float(done.basis.y.y).is_equal_approx(1.0, 0.0001)
