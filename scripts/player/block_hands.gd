# Lockup hands (issue #730): the block clips are keyed for one distance between the
# two bodies, but Blocking holds them anywhere from touching to its engage range. This
# re-aims the blocker's arms so both hands sit on the held defender's chest, with a
# two-bone solve. Looks only: nothing reads it. PlayerVisual calls pose_bones() from
# the AnimationTree's mixer_applied while the blocker's lockup clip is on.
class_name BlockHands
extends RefCounted

## Widths of the fades in reach_weight, so the arms ease on and off the chest.
const FADE_DOT := 0.3
const FADE_M := 0.25


## Where the wrists go, in the world: `depth_m` in front of the defender's chest on
## the blocker's side, `spread_m` to each side of it. Left first.
static func wrist_targets(chest: Vector3, blocker: Vector3, depth_m: float, spread_m: float) -> Array[Vector3]:
	var forward := Vector3(chest.x - blocker.x, 0.0, chest.z - blocker.z)
	forward = forward.normalized() if forward.length_squared() > 0.000001 else Vector3.BACK
	# Facing +Z, +X is the body's left.
	var left := Vector3.UP.cross(forward)
	var middle := chest - forward * depth_m
	return [middle + left * spread_m, middle - left * spread_m]


## How much of the pin to use (0 to 1): none when the defender is not in front of the
## blocker (Blocking does not turn or place the pair, so he can be beside or behind
## him) or is out of arm's reach, fading between. `min_dot` is how far in front he
## must be (cosine), `max_gap_m` the flat distance the hands still reach.
static func reach_weight(blocker: Vector3, yaw: float, defender: Vector3, min_dot: float,
		max_gap_m: float) -> float:
	var to := Vector2(defender.x - blocker.x, defender.z - blocker.z)
	var gap := to.length()
	var dot := to.normalized().dot(Vector2(sin(yaw), cos(yaw))) if gap > 0.001 else 1.0
	return smoothstep(min_dot - FADE_DOT, min_dot, dot) * (1.0 - smoothstep(max_gap_m, max_gap_m + FADE_M, gap))


## Moves both wrists `weight` (0 to 1) of the way to `targets` (world, left first).
## The arm never stretches past `max_stretch` of its length. `world` is the
## skeleton's world transform as it is drawn.
static func pose_bones(skeleton: Skeleton3D, world: Transform3D, targets: Array[Vector3], weight: float,
		max_stretch: float) -> void:
	if skeleton == null or weight <= 0.0 or targets.size() < 2:
		return
	var to_local := world.affine_inverse()
	for i in 2:
		var side: String = "Left" if i == 0 else "Right"
		var upper := skeleton.find_bone("%sUpperArm" % side)
		var lower := skeleton.find_bone("%sLowerArm" % side)
		var hand := skeleton.find_bone("%sHand" % side)
		if upper < 0 or lower < 0 or hand < 0:
			return
		var wrist := skeleton.get_bone_global_pose(hand).origin
		var goal := wrist.lerp(to_local * targets[i], clampf(weight, 0.0, 1.0))
		FootLock.solve_leg(skeleton, upper, lower, hand, goal, max_stretch, true)
