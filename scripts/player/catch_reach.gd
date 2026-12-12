# Catch reach IK (issue #553): a receiver's two hands reach for the incoming ball.
# An analytic two-bone solve (shoulder, elbow, hand) per arm, written onto the
# arm bones after the animation tree like the other code poses (CarrierMotion,
# ThrowMotion). It turns only the upper and lower arm bones, so legs, the run, and
# the carried-ball hand attachment (CarrierMotion/CarrierPose) are not affected.
# Visual only: it moves bones, never the ball or the catch result.
#
# Why not Godot's TwoBoneIK3D? See docs/catch-reach-ik.md (spike note).
#
# PlayerVisual decides *when* (a pass about to arrive, the arms free) and calls
# step() each frame and pose_bones() from the tree's mixer_applied; the static
# helpers here are the testable maths.
class_name CatchReach
extends RefCounted

## Per side: shoulder-to-elbow bone, elbow-to-hand bone, hand bone. Index 0 is the
## body's left arm (+X when facing +Z).
const ARMS := [
	[&"LeftUpperArm", &"LeftLowerArm", &"LeftHand"],
	[&"RightUpperArm", &"RightLowerArm", &"RightHand"],
]
const EPSILON := 0.001

var tuning: CatchReachTuning
## 0 to 1 blend of the reach over the authored arm pose.
var weight := 0.0

var _goals: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _body_basis := Basis.IDENTITY


func _init(t: CatchReachTuning) -> void:
	tuning = t


## True while the reach changes the pose (blended in at all).
func is_active() -> bool:
	return tuning != null and tuning.enabled and weight > 0.0


## True when `skeleton` has every arm bone the solve needs.
static func has_arm_bones(skeleton: Skeleton3D) -> bool:
	if skeleton == null:
		return false
	for arm: Array in ARMS:
		for bone: StringName in arm:
			if skeleton.find_bone(String(bone)) < 0:
				return false
	return true


## The elbow direction for arm `i`, in the body's axes; the right arm mirrors X.
static func pole_for(pole: Vector3, arm_index: int) -> Vector3:
	return Vector3(pole.x * (1.0 if arm_index == 0 else -1.0), pole.y, pole.z)


## True when a pass should draw the hands now: it is within the window of arriving,
## lands close enough to this body, and the arms are free. `active_clip` is
## UpperBodyLayer.active_clip() (&"" when idle).
static func should_reach(time_left_s: float, landing_dist_m: float, active_clip: StringName, t: CatchReachTuning) -> bool:
	if t == null or not t.enabled or time_left_s <= 0.0:
		return false
	if time_left_s > t.reach_window_s or landing_dist_m > t.trigger_radius_m:
		return false
	return active_clip == &"" or t.compatible_clips.has(active_clip)


## The point a hand reaches for: the ball, held no farther than `max_reach_m` from
## the shoulder.
static func clamp_target(ball_pos: Vector3, shoulder_pos: Vector3, max_reach_m: float) -> Vector3:
	var gap := ball_pos - shoulder_pos
	if gap.length() <= max_reach_m:
		return ball_pos
	return shoulder_pos + gap.normalized() * max_reach_m


## Moves the blend toward 1 (`want`) or 0 and returns it.
static func step_weight(current: float, want: bool, delta: float, t: CatchReachTuning) -> float:
	var span := t.blend_in_s if want else t.blend_out_s
	return move_toward(current, 1.0 if want else 0.0, delta / maxf(span, 0.001))


## Where the elbow goes for a two-bone arm: shoulder `s`, upper length `l1`, lower
## length `l2`, hand target `t` (already within reach) and elbow hint `pole`. The
## elbow sits on the circle of points both bones can reach, on the pole's side.
static func solve_elbow(s: Vector3, l1: float, l2: float, t: Vector3, pole: Vector3) -> Vector3:
	var to_target := t - s
	var d := to_target.length()
	if d < EPSILON:
		return s + Vector3.UP * l1
	var u := to_target / d
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var height := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var side := (pole - s) - u * (pole - s).dot(u)
	if side.length_squared() < 0.000001:
		side = u.cross(Vector3.RIGHT) if absf(u.dot(Vector3.RIGHT)) < 0.9 else u.cross(Vector3.UP)
	return s + u * along + side.normalized() * height


## One frame: moves the blend, and (when `want`) the hand goals. `ball_pos` is where
## the ball is now (world); `body_basis` is the model's world basis (its X is the
## body's left).
func step(delta: float, want: bool, ball_pos: Vector3, body_basis: Basis) -> void:
	weight = step_weight(weight, want, delta, tuning)
	_body_basis = body_basis
	if not want:
		return
	for i in ARMS.size():
		var side := 1.0 if i == 0 else -1.0
		_goals[i] = ball_pos + body_basis.x.normalized() * side * tuning.hand_spread_m * 0.5


## Writes the reach onto the arm bones. Call after the tree has posed the skeleton.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not is_active() or skeleton == null:
		return
	var to_skeleton := skeleton.global_transform.affine_inverse()
	for i in ARMS.size():
		var arm: Array = ARMS[i]
		var upper := skeleton.find_bone(String(arm[0]))
		var lower := skeleton.find_bone(String(arm[1]))
		var hand := skeleton.find_bone(String(arm[2]))
		if upper < 0 or lower < 0 or hand < 0:
			continue
		var s := skeleton.get_bone_global_pose(upper).origin
		var e := skeleton.get_bone_global_pose(lower).origin
		var h := skeleton.get_bone_global_pose(hand).origin
		var l1 := s.distance_to(e)
		var l2 := e.distance_to(h)
		if l1 < EPSILON or l2 < EPSILON:
			continue
		var goal := clamp_target(to_skeleton * _goals[i], s, tuning.max_reach_m)
		# The arm cannot stretch past its length or fold flat.
		var gap := goal - s
		var d := clampf(gap.length(), absf(l1 - l2) + EPSILON, l1 + l2 - EPSILON)
		goal = s + gap.normalized() * d
		var pole := s + to_skeleton.basis * (_body_basis * pole_for(tuning.elbow_pole, i))
		var elbow := solve_elbow(s, l1, l2, goal, pole)
		var w := weight * tuning.max_influence
		CarrierMotion.aim_bone(skeleton, arm[0], arm[1], (elbow - s).normalized() * w)
		var e_now := skeleton.get_bone_global_pose(lower).origin
		CarrierMotion.aim_bone(skeleton, arm[1], arm[2], (goal - e_now).normalized() * w)
