# Catch in stride (issue #232): is this catch clean or hard? Pure math, so the
# match, the AI and tests share it.
class_name CatchStride
extends RefCounted


## True when the receiver catches on the move: fast enough, the ball arriving
## along his run (not across or against it), nobody on him, no wall leap.
## receiver_velocity and ball_velocity are on the field plane (y is ignored);
## ball_velocity is the ball's travel direction as it arrives.
static func is_in_stride(receiver_velocity: Vector3, ball_velocity: Vector3, contested: bool,
		wall_catch: bool, tuning: CatchStrideTuning) -> bool:
	if contested or wall_catch:
		return false
	var run := Vector2(receiver_velocity.x, receiver_velocity.z)
	var ball := Vector2(ball_velocity.x, ball_velocity.z)
	if run.length() < tuning.in_stride_min_speed_mps or ball.length_squared() < 1e-6:
		return false
	return absf(rad_to_deg(run.angle_to(ball))) <= tuning.in_stride_max_angle_deg


## True when any catcher not on catcher's team is within the tuning's contest
## radius of him, on the field plane.
static func is_contested(catcher: BallCatcher, others: Array, tuning: CatchStrideTuning) -> bool:
	for node: Variant in others:
		if typeof(node) != TYPE_OBJECT or not is_instance_valid(node):
			continue
		var c := node as BallCatcher
		if c == null or c == catcher or c.team == catcher.team or not c.is_inside_tree():
			continue
		var gap := Vector2(c.global_position.x - catcher.global_position.x,
			c.global_position.z - catcher.global_position.z)
		if gap.length() <= tuning.contest_radius_m:
			return true
	return false
