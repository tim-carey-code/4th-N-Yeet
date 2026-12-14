# Fingers round a held football (issue #734).
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TUNING := preload("res://data/rules/ball_tuning.tres")


func _skeleton() -> Skeleton3D:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	var skeleton := body.find_child("Skeleton3D", true, false) as Skeleton3D
	skeleton.reset_bone_poses()
	return skeleton


## A ball seated on the right palm, nose across the fingers.
func _ball_in_right_hand(skeleton: Skeleton3D) -> Transform3D:
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("RightHand"))
	var basis := hand.basis.orthonormalized()
	var palm := -basis.x
	var nose := basis.z
	return Transform3D(Basis(palm.cross(nose).normalized(), -palm, nose),
			hand.origin + basis.y * 0.08 + palm * (TUNING.ball_radius_m + TUNING.carry_palm_skin_m))


func test_the_fingers_curl_onto_the_ball_without_going_into_it() -> void:
	var skeleton := _skeleton()
	var ball := _ball_in_right_hand(skeleton)
	var tip := skeleton.find_bone("RightIndexDistal")
	var open := skeleton.get_bone_global_pose(tip).origin
	BallGrip.pose_bones(skeleton, ball, TUNING)
	var held := skeleton.get_bone_global_pose(tip).origin
	assert_float(held.distance_to(open)).is_greater(0.01)
	for finger: String in ["Index", "Middle", "Ring", "Little"]:
		var at := skeleton.get_bone_global_pose(skeleton.find_bone("Right%sDistal" % finger)).origin
		assert_float(BallGrip.depth_at(ball.affine_inverse() * at, TUNING.ball_radius_m,
				TUNING.ball_half_length_m, 0.0)).override_failure_message(finger).is_greater_equal(0.98)


func test_a_hand_away_from_the_ball_is_left_as_the_clip_has_it() -> void:
	var skeleton := _skeleton()
	var bone := skeleton.find_bone("LeftIndexProximal")
	var before := skeleton.get_bone_pose_rotation(bone)
	BallGrip.pose_bones(skeleton, _ball_in_right_hand(skeleton), TUNING)
	assert_bool(skeleton.get_bone_pose_rotation(bone).is_equal_approx(before)).is_true()


func test_a_hand_takes_hold_only_near_the_ball() -> void:
	var near := Vector3(TUNING.ball_radius_m, 0.0, 0.0)
	assert_float(BallGrip.hold_weight(near, TUNING.ball_radius_m, TUNING.ball_half_length_m, 0.05)).is_equal(1.0)
	assert_float(BallGrip.hold_weight(near * 3.0, TUNING.ball_radius_m, TUNING.ball_half_length_m, 0.05)).is_equal(0.0)
