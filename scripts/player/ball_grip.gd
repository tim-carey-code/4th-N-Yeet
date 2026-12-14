# Fingers round a held ball (issue #734): the clips carry a relaxed hand or a fist,
# so whichever hand is on the ball opens each finger and curls it, joint by joint,
# out from the open hand until it meets the ball's surface. A finger that would
# miss the ball keeps the clip's pose, so a tucked hand does not close on air. The
# ball is treated as an ellipsoid with its nose on +Z. Looks only: PlayerVisual
# owns one and calls pose_bones() from the AnimationTree's mixer_applied.
class_name BallGrip
extends RefCounted

const FINGERS := ["Index", "Middle", "Ring", "Little", "Thumb"]
## Search steps between the last clear angle and the first touching one.
const REFINE_STEPS := 4

## Each joint's last drawn rotation (bone index to Quaternion), for the turn limit.
var _last := {}
## How long the ball has been in hand, for the fade-in.
var _held_s := 0.0
## Bone indices by name for the skeleton last posed, looked up once.
var _ids := {}
var _ids_for := 0


## How far `point` (ball space) is inside the ball grown by `margin`: below 1 is inside.
static func depth_at(point: Vector3, radius_m: float, half_length_m: float, margin_m: float) -> float:
	var r := radius_m + margin_m
	var h := half_length_m + margin_m
	return Vector3(point.x / r, point.y / r, point.z / h).length()


## How much a hand whose palm is at `palm` (ball space) takes the ball, 0 to 1.
static func hold_weight(palm: Vector3, radius_m: float, half_length_m: float, reach_m: float,
		fade_m: float) -> float:
	var depth := depth_at(palm, radius_m, half_length_m, 0.0)
	var gap := palm.length() * (1.0 - 1.0 / depth) if depth > 1.0 else 0.0
	return 1.0 - smoothstep(reach_m, reach_m + maxf(fade_m, 0.0001), gap)


## Lets go: the next hold fades in again and nothing is turn-limited from this one.
func release() -> void:
	_last.clear()
	_held_s = 0.0


func _bone(skeleton: Skeleton3D, bone_name: String) -> int:
	if _ids_for != skeleton.get_instance_id():
		_ids.clear()
		_ids_for = skeleton.get_instance_id()
	if not _ids.has(bone_name):
		_ids[bone_name] = skeleton.find_bone(bone_name)
	return _ids[bone_name]


## After a release or a throw the fingers ease back to the clip at the turn limit
## instead of snapping open the frame the ball leaves.
func _let_go(skeleton: Skeleton3D, tuning: BallTuning, delta: float) -> void:
	_held_s = 0.0
	var max_turn := deg_to_rad(tuning.grip_max_turn_dps) * delta
	for bone: int in _last.keys():
		var clip := skeleton.get_bone_pose_rotation(bone)
		var from: Quaternion = _last[bone]
		var angle := from.angle_to(clip)
		if tuning.grip_max_turn_dps <= 0.0 or angle <= max_turn:
			_last.erase(bone)
			continue
		var q := from.slerp(clip, max_turn / angle)
		_last[bone] = q
		skeleton.set_bone_pose_rotation(bone, q)


## Wraps both hands, where near enough, round the ball at `ball` (skeleton space),
## or lets go when `ball` is null. `delta` is the frame time.
func pose_bones(skeleton: Skeleton3D, ball: Variant, tuning: BallTuning, delta: float) -> void:
	if skeleton == null or tuning == null:
		release()
		return
	if ball == null:
		_let_go(skeleton, tuning, delta)
		return
	_held_s += delta
	var fade := smoothstep(0.0, 1.0, _held_s / tuning.grip_fade_in_s) if tuning.grip_fade_in_s > 0.0 else 1.0
	var held: Transform3D = (ball as Transform3D).orthonormalized()
	var to_ball := held.affine_inverse()
	for side: String in ["Left", "Right"]:
		var hand := _bone(skeleton, side + "Hand")
		if hand < 0:
			continue
		var pose := skeleton.get_bone_global_pose(hand)
		var basis := pose.basis.orthonormalized()
		# The palm faces the hand bone's +X on a left hand and -X on a right.
		var palm := basis.x if side == "Left" else -basis.x
		var weight := fade * hold_weight(
				to_ball * (pose.origin + basis.y * tuning.grip_palm_centre_m + palm * tuning.grip_palm_probe_m),
				tuning.ball_radius_m, tuning.ball_half_length_m, tuning.grip_reach_m, tuning.grip_fade_m)
		for finger: String in FINGERS:
			_wrap(skeleton, side + finger, finger == "Thumb", palm, held, weight, tuning, delta)


func _wrap(skeleton: Skeleton3D, prefix: String, thumb: bool, palm: Vector3, held: Transform3D,
		weight: float, tuning: BallTuning, delta: float) -> void:
	var names := ["Metacarpal", "Proximal", "Distal"] if thumb else ["Proximal", "Intermediate", "Distal"]
	var bones: Array[int] = []
	for n: String in names:
		bones.append(_bone(skeleton, prefix + n))
	if bones.has(-1):
		return
	var clip: Array[Quaternion] = []
	for bone in bones:
		clip.append(skeleton.get_bone_pose_rotation(bone))
	var target := clip.duplicate()
	var solving := weight > 0.0 or _finger_in_ball(skeleton, bones, clip, held, tuning)
	# A hand too far off to hold the ball can still have a finger of its clip in
	# it (the off hand on a ball held to the belly): that finger is solved too, and
	# takes only as much of the wrap as gets it out.
	if solving:
		var solved := _solve(skeleton, bones, thumb, palm, held, tuning)
		var wrap: Array = solved[0]
		var share := weight * (solved[1] as float)
		if wrap.size() == 3:
			# Part way between the clip and the wrap (fading in, or a finger at the
			# ball's edge), a clip fist could pass through the ball: take more of the
			# wrap, which is clear of it, until the finger is out.
			if share < 1.0 and _finger_in_ball(skeleton, bones, _blend(clip, wrap, share), held, tuning):
				var lo := share
				var hi := 1.0
				for _r in REFINE_STEPS + 1:
					var mid := (lo + hi) * 0.5
					if _finger_in_ball(skeleton, bones, _blend(clip, wrap, mid), held, tuning):
						lo = mid
					else:
						hi = mid
				share = hi
			target = _blend(clip, wrap, share)
		solving = share > 0.0
	# Each joint turns no faster than grip_max_turn_dps, so a finger that finds or
	# loses the ball eases there instead of snapping in one frame. Only joints the
	# grip moves, or is easing back, are limited: the clip's own motion is not.
	if not solving and not _last.has(bones[0]):
		for i in 3:
			skeleton.set_bone_pose_rotation(bones[i], clip[i])
		return
	var max_turn := deg_to_rad(tuning.grip_max_turn_dps) * delta
	var limited: Array[Quaternion] = []
	var settled := true
	for i in 3:
		var q: Quaternion = target[i]
		if _last.has(bones[i]) and tuning.grip_max_turn_dps > 0.0:
			var from: Quaternion = _last[bones[i]]
			var angle := from.angle_to(q)
			if angle > max_turn:
				q = from.slerp(q, max_turn / angle)
				settled = false
		limited.append(q)
	# Never leave a finger in the ball for the sake of the limit.
	if not settled and _finger_in_ball(skeleton, bones, limited, held, tuning) \
			and not _finger_in_ball(skeleton, bones, target, held, tuning):
		limited = target
		settled = true
	for i in 3:
		skeleton.set_bone_pose_rotation(bones[i], limited[i])
		if solving or not settled:
			_last[bones[i]] = limited[i]
		else:
			_last.erase(bones[i])  # eased back to the clip: the clip has it again


static func _blend(from: Array[Quaternion], to: Array, t: float) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for i in from.size():
		out.append(from[i].slerp(to[i], t))
	return out


## Poses the finger with `rotations` and says whether any of it is inside the ball.
static func _finger_in_ball(skeleton: Skeleton3D, bones: Array[int], rotations: Array[Quaternion],
		held: Transform3D, tuning: BallTuning) -> bool:
	for i in 3:
		skeleton.set_bone_pose_rotation(bones[i], rotations[i])
	var to_ball := held.affine_inverse()
	var chain: Array[Vector3] = []
	for bone in bones:
		chain.append(skeleton.get_bone_global_pose(bone).origin)
	var last := skeleton.get_bone_global_pose(bones[2])
	chain.append(last.origin + last.basis.orthonormalized().y * tuning.grip_tip_m)
	for k in chain.size():
		for p: Vector3 in ([chain[k]] if k == 0 else [chain[k], (chain[k] + chain[k - 1]) * 0.5]):
			if depth_at(to_ball * p, tuning.ball_radius_m, tuning.ball_half_length_m, 0.0) < 1.0:
				return true
	return false


## [the wrapped rotations of one finger's three joints, how much the finger takes
## the ball (0 to 1)]. A finger whose first joint misses the ball even at full curl
## lets go as the miss grows past grip_miss_fade_m, so it keeps the clip's pose
## instead of closing on air, with no jump where it stops touching. The joints are
## left posed as solved.
static func _solve(skeleton: Skeleton3D, bones: Array[int], thumb: bool, palm: Vector3, held: Transform3D,
		tuning: BallTuning) -> Array:
	var to_ball := held.affine_inverse()
	for bone in bones:
		# Open the hand first: the search runs out from the open finger.
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	var max_curl := deg_to_rad(tuning.grip_thumb_curl_deg if thumb else tuning.grip_max_curl_deg)
	var reach := 1.0
	var step := deg_to_rad(maxf(tuning.grip_step_deg, 0.5))
	var out: Array[Quaternion] = []
	for i in 3:
		var pose := skeleton.get_bone_global_pose(bones[i])
		# The rest of the finger from this joint out, still open: it turns with the
		# joint as one piece, so the joint stops where any part of it meets the ball.
		var chain: Array[Vector3] = [pose.origin]
		for j in range(i + 1, 3):
			chain.append(skeleton.get_bone_global_pose(bones[j]).origin)
		var last := skeleton.get_bone_global_pose(bones[2])
		chain.append(last.origin + last.basis.orthonormalized().y * tuning.grip_tip_m)
		var points: Array[Vector3] = []
		for k in range(1, chain.size()):
			points.append((chain[k - 1] + chain[k]) * 0.5 - pose.origin)
			points.append(chain[k] - pose.origin)
		var along := chain[1] - pose.origin
		# A finger curls toward the palm; the thumb, which faces across the palm,
		# curls toward the ball itself.
		var toward := palm
		if thumb:
			toward = held.origin - pose.origin
			toward -= along * (toward.dot(along) / maxf(along.length_squared(), 0.000001))
		var axis := along.cross(toward)
		if axis.length_squared() < 0.0000001:
			out.append(skeleton.get_bone_pose_rotation(bones[i]))
			continue
		axis = axis.normalized()
		# The thumb's base swings it away from the ball; the other joints only straighten.
		var min_curl := deg_to_rad(tuning.grip_thumb_open_deg if thumb and i == 0 else tuning.grip_min_curl_deg)
		var angle := 0.0
		if _touches(points, 0.0, axis, pose.origin, to_ball, tuning):
			# Already in the ball open: straighten back to the first clear angle.
			angle = _edge(points, 0.0, min_curl, step, axis, pose.origin, to_ball, tuning, false)
		else:
			angle = _edge(points, 0.0, max_curl, step, axis, pose.origin, to_ball, tuning, true)
			if i == 0 and angle >= max_curl and not _touches(points, max_curl, axis, pose.origin, to_ball, tuning):
				var gap := _gap_m(points, max_curl, axis, pose.origin, to_ball, tuning)
				reach = 1.0 - smoothstep(0.0, maxf(tuning.grip_miss_fade_m, 0.0001), gap)
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bones[i])).basis.orthonormalized()
		var turned := Basis(axis, angle) * pose.basis.orthonormalized()
		var q := (parent.inverse() * turned).get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bones[i], q)
		out.append(q)
	return [out, reach]


## Steps from `from` toward `to` and returns the last angle on the starting side of
## the ball's surface, refined between steps. `curling` true looks for the first
## touch; false (straightening out of the ball) for the first clear angle, and
## returns `to` when it never clears.
static func _edge(points: Array[Vector3], from: float, to: float, step: float, axis: Vector3, origin: Vector3,
		to_ball: Transform3D, tuning: BallTuning, curling: bool) -> float:
	var dir := signf(to - from)
	var angle := from
	while (to - angle) * dir > 0.0:
		var next := angle + dir * minf(step, (to - angle) * dir)
		if _touches(points, next, axis, origin, to_ball, tuning) == curling:
			var keep := angle
			var flip := next
			for _r in REFINE_STEPS:
				var mid := (keep + flip) * 0.5
				if _touches(points, mid, axis, origin, to_ball, tuning) == curling:
					flip = mid
				else:
					keep = mid
			return keep if curling else flip
		angle = next
	return to


## How far (meters, roughly) the turned points stay outside the grown ball.
static func _gap_m(points: Array[Vector3], angle: float, axis: Vector3, origin: Vector3, to_ball: Transform3D,
		tuning: BallTuning) -> float:
	var depth := INF
	for p in points:
		depth = minf(depth, depth_at(to_ball * (origin + p.rotated(axis, angle)), tuning.ball_radius_m,
				tuning.ball_half_length_m, tuning.grip_finger_radius_m))
	return maxf(depth - 1.0, 0.0) * (tuning.ball_radius_m + tuning.grip_finger_radius_m)


static func _touches(points: Array[Vector3], angle: float, axis: Vector3, origin: Vector3, to_ball: Transform3D,
		tuning: BallTuning) -> bool:
	for p in points:
		if depth_at(to_ball * (origin + p.rotated(axis, angle)), tuning.ball_radius_m, tuning.ball_half_length_m,
				tuning.grip_finger_radius_m) < 1.0:
			return true
	return false
