# Fingers round a held ball (issue #734): the clips carry a relaxed hand or a fist,
# so whichever hand is on the ball opens and curls each joint until it meets the
# ball's surface. The ball is treated as an ellipsoid with its nose on +Z. Looks
# only. PlayerVisual calls pose_bones() from the AnimationTree's mixer_applied.
class_name BallGrip
extends RefCounted

const FINGERS := ["Index", "Middle", "Ring", "Little", "Thumb"]
## From the wrist toward the fingers: the middle of the palm.
const PALM_CENTRE_M := 0.07
## The last joint's tip past its own origin (no bone marks it).
const TIP_M := 0.022
## The hand lets go over this distance beyond the reach.
const FADE_M := 0.05
const MIN_CURL := deg_to_rad(-40.0)
const STEP := deg_to_rad(4.0)


## How far `point` (ball space) is inside the ball grown by `margin`: below 1 is inside.
static func depth_at(point: Vector3, radius_m: float, half_length_m: float, margin_m: float) -> float:
	var r := radius_m + margin_m
	var h := half_length_m + margin_m
	return Vector3(point.x / r, point.y / r, point.z / h).length()


## How much a hand whose palm is at `palm` (ball space) takes the ball, 0 to 1.
static func hold_weight(palm: Vector3, radius_m: float, half_length_m: float, reach_m: float) -> float:
	var depth := depth_at(palm, radius_m, half_length_m, 0.0)
	var gap := palm.length() * (1.0 - 1.0 / depth) if depth > 1.0 else 0.0
	return 1.0 - smoothstep(reach_m, reach_m + FADE_M, gap)


## Wraps both hands, where near enough, round the ball at `ball` (skeleton space).
static func pose_bones(skeleton: Skeleton3D, ball: Transform3D, tuning: BallTuning) -> void:
	if skeleton == null or tuning == null:
		return
	var to_ball := ball.orthonormalized().affine_inverse()
	for side: String in ["Left", "Right"]:
		var hand := skeleton.find_bone(side + "Hand")
		if hand < 0:
			continue
		var pose := skeleton.get_bone_global_pose(hand)
		var basis := pose.basis.orthonormalized()
		# The palm faces the hand bone's +X on a left hand and -X on a right.
		var palm := basis.x if side == "Left" else -basis.x
		var weight := hold_weight(to_ball * (pose.origin + basis.y * PALM_CENTRE_M + palm * 0.02),
				tuning.ball_radius_m, tuning.ball_half_length_m, tuning.grip_reach_m)
		if weight <= 0.0:
			continue
		for finger: String in FINGERS:
			_wrap(skeleton, side + finger, finger == "Thumb", palm, to_ball, weight, tuning)


static func _wrap(skeleton: Skeleton3D, prefix: String, thumb: bool, palm: Vector3, to_ball: Transform3D,
		weight: float, tuning: BallTuning) -> void:
	var names := ["Metacarpal", "Proximal", "Distal"] if thumb else ["Proximal", "Intermediate", "Distal"]
	var bones: Array[int] = []
	for n: String in names:
		bones.append(skeleton.find_bone(prefix + n))
	if bones.has(-1):
		return
	var clip: Array[Quaternion] = []
	for bone in bones:
		clip.append(skeleton.get_bone_pose_rotation(bone))
		# Open the hand first, so a fist in the clip does not start inside the ball.
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	var max_curl := deg_to_rad(tuning.grip_thumb_curl_deg if thumb else tuning.grip_max_curl_deg)
	for i in 3:
		var pose := skeleton.get_bone_global_pose(bones[i])
		var tip := skeleton.get_bone_global_pose(bones[i + 1]).origin if i < 2 \
				else pose.origin + pose.basis.orthonormalized().y * TIP_M
		var along := tip - pose.origin
		var axis := along.cross(palm)
		if axis.length_squared() < 0.0000001:
			continue
		axis = axis.normalized()
		var angle := max_curl
		while angle > MIN_CURL:
			var turned := along.rotated(axis, angle)
			if depth_at(to_ball * (pose.origin + turned), tuning.ball_radius_m, tuning.ball_half_length_m,
					tuning.grip_finger_radius_m) >= 1.0 \
					and depth_at(to_ball * (pose.origin + turned * 0.5), tuning.ball_radius_m,
					tuning.ball_half_length_m, tuning.grip_finger_radius_m) >= 1.0:
				break
			angle -= STEP
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bones[i])).basis.orthonormalized()
		var turned_basis := Basis(axis, angle) * pose.basis.orthonormalized()
		skeleton.set_bone_pose_rotation(bones[i], (parent.inverse() * turned_basis).get_rotation_quaternion())
	for i in 3:
		skeleton.set_bone_pose_rotation(bones[i],
				clip[i].slerp(skeleton.get_bone_pose_rotation(bones[i]), weight))
