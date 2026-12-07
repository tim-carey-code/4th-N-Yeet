# Solves pass arcs (docs/gdd/04-field-walls-and-physics.md, "Passes fly on a solved
# arc"). At throw time we pick the landing point (the receiver's predicted spot) and
# solve the launch velocity for a fixed speed, so passes are fair and predictable.
# Pure math: no nodes, no scene. Y is up, in meters.
class_name PassSolver
extends RefCounted

## Below this horizontal distance a pass has no direction to solve for.
const MIN_DISTANCE_M: float = 0.01


## Launch velocity to hit `to` from `from` at `speed` under `gravity` (m/s^2, positive).
## high_arc picks the lob (high) root; otherwise the bullet (low) root.
static func solve(from: Vector3, to: Vector3, speed: float, gravity: float, high_arc: bool) -> PassSolution:
	var offset := to - from
	var flat := Vector2(offset.x, offset.z)
	var d := flat.length()
	var h := offset.y
	if d < MIN_DISTANCE_M or speed <= 0.0 or gravity <= 0.0:
		return PassSolution.invalid(to)

	var v2 := speed * speed
	var disc := v2 * v2 - gravity * (gravity * d * d + 2.0 * h * v2)
	if disc < 0.0:
		return PassSolution.invalid(to)

	var root := sqrt(disc)
	var tan_angle := (v2 + root) / (gravity * d) if high_arc else (v2 - root) / (gravity * d)
	var angle := atan(tan_angle)
	var horizontal := speed * cos(angle)
	var dir := flat / d

	var s := PassSolution.new()
	s.valid = true
	s.velocity = Vector3(dir.x * horizontal, speed * sin(angle), dir.y * horizontal)
	s.flight_time = d / horizontal
	s.target = to
	return s


## Like solve(), but aims where a receiver moving at constant velocity will be when
## the ball arrives. Refines the flight time `iterations` times, starting from the
## receiver's spot after a straight-line flight, then checks the lead has settled:
## if one more refinement would move the arrival time by more than `tolerance_s`,
## the pass is rejected rather than thrown at a guess.
static func solve_lead(from: Vector3, receiver_pos: Vector3, receiver_vel: Vector3,
		speed: float, gravity: float, high_arc: bool, iterations: int,
		tolerance_s: float) -> PassSolution:
	if speed <= 0.0:
		return PassSolution.invalid(receiver_pos)
	var t := Vector2(receiver_pos.x - from.x, receiver_pos.z - from.z).length() / speed
	var s := PassSolution.invalid(receiver_pos)
	for i in maxi(iterations, 1):
		s = solve(from, receiver_pos + receiver_vel * t, speed, gravity, high_arc)
		if not s.valid:
			return s
		t = s.flight_time
	var check := solve(from, receiver_pos + receiver_vel * t, speed, gravity, high_arc)
	if not check.valid or absf(check.flight_time - s.flight_time) > tolerance_s:
		return PassSolution.invalid(s.target)
	return s


## A lob (tap) or bullet (hold) to a receiver, using the tuning data.
static func throw_to(from: Vector3, receiver_pos: Vector3, receiver_vel: Vector3,
		tuning: PassTuning, is_lob: bool) -> PassSolution:
	var speed := tuning.lob_speed if is_lob else tuning.bullet_speed
	var s := solve_lead(from, receiver_pos, receiver_vel, speed, tuning.ball_gravity(),
		is_lob, tuning.lead_iterations, tuning.lead_tolerance_s)
	if s.valid and tuning.max_flight_time > 0.0 and s.flight_time > tuning.max_flight_time:
		s.valid = false
	return s


## Ball position `t` seconds after release, for checks and camera tracking.
static func position_at(from: Vector3, velocity: Vector3, gravity: float, t: float) -> Vector3:
	return from + velocity * t + Vector3(0.0, -0.5 * gravity * t * t, 0.0)
