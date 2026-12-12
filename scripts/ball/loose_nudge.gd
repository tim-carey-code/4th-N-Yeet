# A fast runner brushing a loose ball adds some of their velocity to it (#556).
# Off by default: LateralTuning.runner_nudge_factor is 0.
class_name LooseNudge
extends RefCounted


## The velocity to add to a loose ball for one brush by a runner. Flat only.
## Zero when the feature is off, the runner is slower than the threshold, or
## the runner is moving away from the ball. Scales with speed and with how
## squarely the runner is heading at the ball (cosine of the angle).
static func nudge(runner_velocity: Vector3, runner_pos: Vector3, ball_pos: Vector3, t: LateralTuning) -> Vector3:
	if t == null or t.runner_nudge_factor <= 0.0:
		return Vector3.ZERO
	var v := Vector3(runner_velocity.x, 0.0, runner_velocity.z)
	var speed := v.length()
	if speed < t.runner_nudge_min_speed_mps or speed <= 0.0001:
		return Vector3.ZERO
	var to_ball := Vector3(ball_pos.x - runner_pos.x, 0.0, ball_pos.z - runner_pos.z)
	if to_ball.length() <= 0.0001:
		return v * t.runner_nudge_factor
	var alignment := v.normalized().dot(to_ball.normalized())
	if alignment <= 0.0:
		return Vector3.ZERO
	return v * (t.runner_nudge_factor * alignment)
