# Fingers round a held football (issue #734).
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TUNING := preload("res://data/rules/ball_tuning.tres")
const STEP := 1.0 / 60.0
const FINGERS := ["Index", "Middle", "Ring", "Little"]


func _skeleton() -> Skeleton3D:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	var skeleton := body.find_child("Skeleton3D", true, false) as Skeleton3D
	skeleton.reset_bone_poses()
	return skeleton


## A ball seated on one palm, nose across the fingers. `shift` moves it in the
## hand's own space.
func _ball_in_hand(skeleton: Skeleton3D, side := "Right", shift := Vector3.ZERO) -> Transform3D:
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone(side + "Hand"))
	var basis := hand.basis.orthonormalized()
	var palm := basis.x if side == "Left" else -basis.x
	var nose := basis.z
	return Transform3D(Basis(palm.cross(nose).normalized(), -palm, nose),
			hand.origin + basis * shift + basis.y * 0.05 + palm * (TUNING.ball_radius_m + TUNING.carry_palm_skin_m))


## Every finger and thumb joint of one hand, and the fingertip origins.
func _joints(skeleton: Skeleton3D, side: String) -> Array[int]:
	var out: Array[int] = []
	for f: String in FINGERS:
		for j: String in ["Proximal", "Intermediate", "Distal"]:
			out.append(skeleton.find_bone(side + f + j))
	for j: String in ["Metacarpal", "Proximal", "Distal"]:
		out.append(skeleton.find_bone(side + "Thumb" + j))
	return out


## Holds the ball long enough for the fade-in and the turn limit to settle.
func _hold(grip: BallGrip, skeleton: Skeleton3D, ball: Transform3D, tuning: BallTuning, frames := 30) -> void:
	var clip := {}
	for side: String in ["Left", "Right"]:
		for bone in _joints(skeleton, side):
			clip[bone] = skeleton.get_bone_pose_rotation(bone)
	for i in frames:
		for bone: int in clip:
			skeleton.set_bone_pose_rotation(bone, clip[bone])  # the clip, as the mixer would
		grip.pose_bones(skeleton, ball, tuning, STEP)


func _depth(skeleton: Skeleton3D, ball: Transform3D, bone: int) -> float:
	return BallGrip.depth_at(ball.affine_inverse() * skeleton.get_bone_global_pose(bone).origin,
			TUNING.ball_radius_m, TUNING.ball_half_length_m, 0.0)


func test_the_fingers_curl_onto_the_ball_without_going_into_it() -> void:
	for side: String in ["Right", "Left"]:
		var skeleton := _skeleton()
		var ball := _ball_in_hand(skeleton, side)
		var tip := skeleton.find_bone(side + "IndexDistal")
		var open := skeleton.get_bone_global_pose(tip).origin
		_hold(BallGrip.new(), skeleton, ball, TUNING)
		assert_float(skeleton.get_bone_global_pose(tip).origin.distance_to(open)) \
				.override_failure_message(side).is_greater(0.01)
		for bone in _joints(skeleton, side):
			assert_float(_depth(skeleton, ball, bone)).override_failure_message(
					"%s is inside the ball" % skeleton.get_bone_name(bone)).is_greater_equal(0.98)


func test_the_thumb_curls_toward_the_ball_and_never_bends_backwards() -> void:
	var skeleton := _skeleton()
	var ball := _ball_in_hand(skeleton)
	_hold(BallGrip.new(), skeleton, ball, TUNING)
	for j: String in ["Metacarpal", "Proximal", "Distal"]:
		var bone := skeleton.find_bone("RightThumb" + j)
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		# Within its curl one way and grip_min_curl_deg the other (the base may swing
		# out to grip_thumb_open_deg): no joint bends back into the ball's way.
		var limit := maxf(TUNING.grip_thumb_curl_deg,
				-(TUNING.grip_thumb_open_deg if j == "Metacarpal" else TUNING.grip_min_curl_deg))
		assert_float(rad_to_deg(rest.angle_to(skeleton.get_bone_pose_rotation(bone)))) \
				.override_failure_message(j).is_less_equal(limit + 0.5)
	var tip := skeleton.find_bone("RightThumbDistal")
	assert_float(_depth(skeleton, ball, tip)).is_greater_equal(0.98)


func test_a_finger_that_would_miss_the_ball_keeps_the_clip_pose() -> void:
	# A curl too small to reach the ball: the fingers do not close on air.
	var tuning := TUNING.duplicate() as BallTuning
	tuning.grip_max_curl_deg = 3.0
	tuning.grip_thumb_curl_deg = 3.0
	var skeleton := _skeleton()
	var ball := _ball_in_hand(skeleton, "Right", Vector3(0, 0, 0.02))
	var bone := skeleton.find_bone("RightRingIntermediate")
	var clip := skeleton.get_bone_pose_rotation(bone)
	_hold(BallGrip.new(), skeleton, ball, tuning)
	assert_bool(skeleton.get_bone_pose_rotation(bone).is_equal_approx(clip)).is_true()


func test_a_hand_away_from_the_ball_is_left_as_the_clip_has_it() -> void:
	var skeleton := _skeleton()
	var bone := skeleton.find_bone("LeftIndexProximal")
	var before := skeleton.get_bone_pose_rotation(bone)
	_hold(BallGrip.new(), skeleton, _ball_in_hand(skeleton), TUNING)
	assert_bool(skeleton.get_bone_pose_rotation(bone).is_equal_approx(before)).is_true()


func test_the_grip_fades_in_and_no_joint_turns_faster_than_the_limit() -> void:
	var skeleton := _skeleton()
	var ball := _ball_in_hand(skeleton)
	var joints := _joints(skeleton, "Right")
	var clip := {}
	for bone in joints:
		clip[bone] = skeleton.get_bone_pose_rotation(bone)
	var grip := BallGrip.new()
	var last := clip.duplicate()
	var max_turn := deg_to_rad(TUNING.grip_max_turn_dps) * STEP
	for i in 20:
		for bone in joints:
			skeleton.set_bone_pose_rotation(bone, clip[bone])
		grip.pose_bones(skeleton, ball, TUNING, STEP)
		for bone in joints:
			var q := skeleton.get_bone_pose_rotation(bone)
			assert_float((last[bone] as Quaternion).angle_to(q)).is_less_equal(max_turn + 0.0001)
			last[bone] = q
	# The first frame of a hold is still close to the clip.
	var fresh := BallGrip.new()
	for bone in joints:
		skeleton.set_bone_pose_rotation(bone, clip[bone])
	fresh.pose_bones(skeleton, ball, TUNING, STEP)
	for bone in joints:
		assert_float(rad_to_deg((clip[bone] as Quaternion).angle_to(skeleton.get_bone_pose_rotation(bone)))) \
				.is_less(10.0)


func test_the_wrap_moves_smoothly_as_the_ball_shifts_in_the_hand() -> void:
	# The solve itself, with no turn limit or fade, must not flip between a full
	# curl and the contact angle from one frame to the next (the review's flicker).
	var tuning := TUNING.duplicate() as BallTuning
	tuning.grip_max_turn_dps = 0.0
	tuning.grip_fade_in_s = 0.0
	var skeleton := _skeleton()
	var joints := _joints(skeleton, "Right")
	var clip := {}
	for bone in joints:
		clip[bone] = skeleton.get_bone_pose_rotation(bone)
	var grip := BallGrip.new()
	var last := {}
	var worst := 0.0
	for i in 40:
		var ball := _ball_in_hand(skeleton, "Right", Vector3(0.0, 0.002 * i - 0.04, 0.001 * i))
		for bone in joints:
			skeleton.set_bone_pose_rotation(bone, clip[bone])
		grip.pose_bones(skeleton, ball, tuning, STEP)
		for bone in joints:
			var q := skeleton.get_bone_pose_rotation(bone)
			if last.has(bone):
				worst = maxf(worst, rad_to_deg((last[bone] as Quaternion).angle_to(q)))
			last[bone] = q
	assert_float(worst).is_less(15.0)


func test_letting_go_returns_the_hand_to_the_clip() -> void:
	var skeleton := _skeleton()
	var bone := skeleton.find_bone("RightMiddleProximal")
	var clip := skeleton.get_bone_pose_rotation(bone)
	var grip := BallGrip.new()
	_hold(grip, skeleton, _ball_in_hand(skeleton), TUNING)
	# It eases back at the turn limit, then is the clip's again.
	var held := skeleton.get_bone_pose_rotation(bone)
	var max_turn := deg_to_rad(TUNING.grip_max_turn_dps) * STEP
	for i in 30:
		skeleton.set_bone_pose_rotation(bone, clip)
		grip.pose_bones(skeleton, null, TUNING, STEP)
		var q := skeleton.get_bone_pose_rotation(bone)
		assert_float(held.angle_to(q)).is_less_equal(max_turn + 0.0001)
		held = q
	assert_bool(skeleton.get_bone_pose_rotation(bone).is_equal_approx(clip)).is_true()


func test_a_hand_takes_hold_only_near_the_ball() -> void:
	var near := Vector3(TUNING.ball_radius_m, 0.0, 0.0)
	assert_float(BallGrip.hold_weight(near, TUNING.ball_radius_m, TUNING.ball_half_length_m, 0.05, 0.05)) \
			.is_equal(1.0)
	assert_float(BallGrip.hold_weight(near * 3.0, TUNING.ball_radius_m, TUNING.ball_half_length_m, 0.05, 0.05)) \
			.is_equal(0.0)


## #740: the tucked ball lies along the forearm with its nose in the palm. The hand
## takes hold of it, the fingers curl over the nose, and none ends up inside.
func test_a_tucked_ball_with_its_nose_in_the_palm_is_wrapped_by_either_hand() -> void:
	for side: String in ["Right", "Left"]:
		var skeleton := _skeleton()
		var hand := skeleton.get_bone_global_pose(skeleton.find_bone(side + "Hand"))
		var basis := hand.basis.orthonormalized()
		var palm := basis.x if side == "Left" else -basis.x
		var nose_at := hand.origin + basis.y * TUNING.grip_palm_centre_m
		# Nose toward the fingers, lying back along the hand, tail toward the wrist.
		var z := basis.y
		var ball := Transform3D(Basis(z.cross(-palm).normalized(), -palm, z).orthonormalized(),
				nose_at - z * TUNING.ball_half_length_m + palm * TUNING.ball_radius_m * 0.6)
		var weight := BallGrip.hold_weight(ball.affine_inverse() * (hand.origin + basis.y * TUNING.grip_palm_centre_m
				+ palm * TUNING.grip_palm_probe_m), TUNING.ball_radius_m, TUNING.ball_half_length_m,
				TUNING.grip_reach_m, TUNING.grip_fade_m)
		assert_float(weight).override_failure_message(side).is_greater(0.0)
		var grip := BallGrip.new()
		_hold(grip, skeleton, ball, TUNING)
		for bone in _joints(skeleton, side):
			assert_float(_depth(skeleton, ball, bone)).override_failure_message(side).is_greater_equal(0.95)
