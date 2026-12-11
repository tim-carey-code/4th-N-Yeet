# The result of solving a pass: whether it can be thrown, and how.
class_name PassSolution
extends RefCounted

## False when the target is out of range for the speed, or the flight is too long.
var valid: bool = false
## Launch velocity, in m/s.
var velocity: Vector3 = Vector3.ZERO
## Seconds from release to arrival.
var flight_time: float = 0.0
## Where the ball arrives.
var target: Vector3 = Vector3.ZERO
## True when the pass banks off a sideline wall (#458).
var is_bank: bool = false
## World position where the ball strikes the wall (valid when is_bank is true).
var bounce_point: Vector3 = Vector3.ZERO
## Seconds from release until the wall bounce (valid when is_bank is true).
var bounce_time: float = 0.0
## Ball velocity immediately after bouncing off the wall (valid when is_bank is true).
var post_bounce_velocity: Vector3 = Vector3.ZERO


static func invalid(at: Vector3) -> PassSolution:
	var s := PassSolution.new()
	s.target = at
	return s
