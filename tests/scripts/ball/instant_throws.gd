# Test helper (#263): the shipped ball tuning has a throw windup, so a throw
# leaves the hand a moment after the call. Tests that are not about the windup
# call InstantThrows.apply(ball) to get the old release-on-the-call-frame
# behavior without touching the shared tuning resource.
class_name InstantThrows
extends RefCounted


## Gives the ball its own copy of the tuning with the windup at 0.
static func apply(ball: Ball) -> Ball:
	ball.tuning = ball.tuning.duplicate() as BallTuning
	ball.tuning.throw_windup_s = 0.0
	return ball
