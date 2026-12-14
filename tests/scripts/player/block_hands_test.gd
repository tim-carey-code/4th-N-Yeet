# The blocker's hands reaching the held defender's chest (issue #730).
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")


func test_the_targets_sit_on_the_near_side_of_the_chest_left_then_right() -> void:
	# The blocker stands at the origin facing +Z, the defender 0.9 m ahead.
	var targets := BlockHands.wrist_targets(Vector3(0.0, 1.3, 0.9), Vector3.ZERO, 0.16, 0.1)
	assert_vector(targets[0]).is_equal_approx(Vector3(0.1, 1.3, 0.74), Vector3.ONE * 0.001)
	assert_vector(targets[1]).is_equal_approx(Vector3(-0.1, 1.3, 0.74), Vector3.ONE * 0.001)


func test_the_wrists_reach_a_target_inside_arm_length_and_stop_short_beyond_it() -> void:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	var skeleton := body.find_child("Skeleton3D", true, false) as Skeleton3D
	var world := skeleton.global_transform
	var hand := skeleton.find_bone("LeftHand")
	var upper := skeleton.find_bone("LeftUpperArm")
	var shoulder := world * skeleton.get_bone_global_pose(upper).origin
	var near: Array[Vector3] = [shoulder + Vector3(0.0, -0.1, 0.4), shoulder + Vector3(-0.4, -0.1, 0.4)]
	BlockHands.pose_bones(skeleton, world, near, 1.0, 0.98)
	assert_vector(world * skeleton.get_bone_global_pose(hand).origin).is_equal_approx(near[0], Vector3.ONE * 0.01)
	var far: Array[Vector3] = [shoulder + Vector3(0.0, 0.0, 3.0), near[1]]
	BlockHands.pose_bones(skeleton, world, far, 1.0, 0.98)
	var wrist := world * skeleton.get_bone_global_pose(hand).origin
	assert_float(wrist.distance_to(shoulder)).is_less(0.8)
	assert_float(wrist.z - shoulder.z).is_greater(0.4)


func test_the_hands_only_reach_for_a_defender_in_front_and_in_range() -> void:
	# Facing +Z (yaw 0).
	assert_float(BlockHands.reach_weight(Vector3.ZERO, 0.0, Vector3(0.0, 0.0, 0.7), 0.7, 1.0)).is_equal(1.0)
	assert_float(BlockHands.reach_weight(Vector3.ZERO, 0.0, Vector3(0.0, 0.0, -0.7), 0.7, 1.0)).is_equal(0.0)
	assert_float(BlockHands.reach_weight(Vector3.ZERO, 0.0, Vector3(0.0, 0.0, 1.6), 0.7, 1.0)).is_equal(0.0)
