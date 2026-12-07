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


static func invalid(at: Vector3) -> PassSolution:
	var s := PassSolution.new()
	s.target = at
	return s
