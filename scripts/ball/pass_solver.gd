# Solves pass arcs (docs/gdd/04-field-walls-and-physics.md, "Passes fly on a solved
# arc"). At throw time we pick the landing point (the receiver's predicted spot) and
# solve the launch velocity, so passes are fair and predictable.
# - Bullets (hold) leave the hand at a fixed launch speed on the low, flat arc.
# - Lobs (tap) travel downfield at a fixed ground speed, with a minimum peak height
#   so short lobs still float over defenders (docs/decisions/0010).
# Pure math: no nodes, no scene. Y is up, in meters.
class_name PassSolver
extends RefCounted

## Below this horizontal distance a pass has no direction to solve for.
const MIN_DISTANCE_M: float = 0.01


## Launch velocity to hit `to` from `from` at launch `speed` under `gravity`
## (m/s^2, positive). high_arc picks the high root; otherwise the low (bullet) root.
static func solve(from: Vector3, to: Vector3, speed: float, gravity: float, high_arc: bool,
		air_drag: float = 0.0) -> PassSolution:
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
	var t := d / horizontal
	var vy := speed * sin(angle)

	if air_drag > 0.0:
		# Refine flight time `t` so the horizontal drag trajectory + gravity still hits `to` at `speed`.
		var cur_t := t
		for _i in 12:
			var decay := 1.0 - exp(-air_drag * cur_t)
			if decay <= 1e-6 or cur_t <= 1e-6:
				return PassSolution.invalid(to)
			var req_h := d * air_drag / decay
			var req_vy := (h + 0.5 * gravity * cur_t * cur_t) / cur_t
			var req_v2 := req_h * req_h + req_vy * req_vy
			var err := req_v2 - v2
			if absf(err) <= 0.01:
				horizontal = req_h
				vy = req_vy
				t = cur_t
				break
			var dt := 0.002
			var t_next := cur_t + dt
			var decay2 := 1.0 - exp(-air_drag * t_next)
			var req_h2 := d * air_drag / decay2
			var req_vy2 := (h + 0.5 * gravity * t_next * t_next) / t_next
			var deriv := (req_h2 * req_h2 + req_vy2 * req_vy2 - req_v2) / dt
			if absf(deriv) < 1e-6:
				return PassSolution.invalid(to)
			cur_t = cur_t - err / deriv
			if cur_t <= 0.0:
				return PassSolution.invalid(to)
			if _i == 11:
				var f_decay := 1.0 - exp(-air_drag * cur_t)
				horizontal = d * air_drag / maxf(f_decay, 1e-6)
				vy = (h + 0.5 * gravity * cur_t * cur_t) / cur_t
				if absf(horizontal * horizontal + vy * vy - v2) > maxf(v2 * 0.05, 1.0):
					return PassSolution.invalid(to)
				t = cur_t

	var s := PassSolution.new()
	s.valid = true
	s.velocity = Vector3(dir.x * horizontal, vy, dir.y * horizontal)
	s.flight_time = t
	s.target = to
	return s


## A lob to `to` that travels downfield at `ground_speed` (m/s), peaking at least
## `min_apex_m` above the ground (y = 0). When the plain arc would peak lower, the
## lob is floated higher and so travels downfield slower.
static func solve_lob(from: Vector3, to: Vector3, ground_speed: float, gravity: float, min_apex_m: float,
		air_drag: float = 0.0) -> PassSolution:
	var offset := to - from
	var flat := Vector2(offset.x, offset.z)
	var d := flat.length()
	var h := offset.y
	if d < MIN_DISTANCE_M or ground_speed <= 0.0 or gravity <= 0.0:
		return PassSolution.invalid(to)

	var t := d / ground_speed
	var vy := (h + 0.5 * gravity * t * t) / t
	var apex := from.y + maxf(vy, 0.0) * maxf(vy, 0.0) / (2.0 * gravity)
	# vy > gravity * t means the ball would arrive still rising, before its apex,
	# so the apex above is never reached: float it too.
	if apex < min_apex_m or vy > gravity * t:
		# Float it: peak at the floor, but never below the thrower or the target (so
		# the sqrt can't go negative and the catch is always on the way down), then
		# land on the way down.
		var peak := maxf(min_apex_m, maxf(from.y, to.y))
		vy = sqrt(2.0 * gravity * (peak - from.y))
		t = (vy + sqrt(2.0 * gravity * (peak - to.y))) / gravity
		if t <= 0.0:
			return PassSolution.invalid(to)

	var dir := flat / d
	var horizontal := d * air_drag / maxf(1.0 - exp(-air_drag * t), 1e-6) if air_drag > 0.0 else d / t
	var s := PassSolution.new()
	s.valid = true
	s.velocity = Vector3(dir.x * horizontal, vy, dir.y * horizontal)
	s.flight_time = t
	s.target = to
	return s


## Like solve(), but aims where a receiver moving at constant velocity will be when
## the ball arrives. See _lead() for how the lead is refined and checked.
static func solve_lead(from: Vector3, receiver_pos: Vector3, receiver_vel: Vector3,
		speed: float, gravity: float, high_arc: bool, iterations: int,
		tolerance_s: float, target_range_m: float = INF, air_drag: float = 0.0) -> PassSolution:
	var solver := func(target: Vector3) -> PassSolution:
		return solve(from, target, speed, gravity, high_arc, air_drag)
	return _lead(solver, from, receiver_pos, receiver_vel, speed, iterations, tolerance_s, target_range_m)


## Like solve_lob(), but aims where a moving receiver will be when the ball arrives.
static func solve_lob_lead(from: Vector3, receiver_pos: Vector3, receiver_vel: Vector3,
		ground_speed: float, gravity: float, min_apex_m: float, iterations: int,
		tolerance_s: float, target_range_m: float = INF, air_drag: float = 0.0) -> PassSolution:
	var solver := func(target: Vector3) -> PassSolution:
		return solve_lob(from, target, ground_speed, gravity, min_apex_m, air_drag)
	return _lead(solver, from, receiver_pos, receiver_vel, ground_speed, iterations, tolerance_s, target_range_m)


## A lob or bullet to a receiver. A human pass can land at the range limit;
## AI reads can instead require the lead target to be reachable.
static func throw_to(from: Vector3, receiver_pos: Vector3, receiver_vel: Vector3,
		tuning: PassTuning, is_lob: bool, max_range_m: float = INF,
		allow_underthrow := false) -> PassSolution:
	var g := tuning.ball_gravity()
	var target_limit := max_range_m if allow_underthrow else INF
	var s: PassSolution
	if is_lob:
		s = solve_lob_lead(from, receiver_pos, receiver_vel, tuning.lob_speed, g,
				tuning.lob_min_apex_m, tuning.lead_iterations, tuning.lead_tolerance_s, target_limit, tuning.air_drag)
	else:
		s = solve_lead(from, receiver_pos, receiver_vel, tuning.bullet_speed, g,
				false, tuning.lead_iterations, tuning.lead_tolerance_s, target_limit, tuning.air_drag)
	if s.valid:
		var offset := Vector2(s.target.x - from.x, s.target.z - from.z)
		var out_of_range := not allow_underthrow and offset.length() > max_range_m
		var hangs_too_long := tuning.max_flight_time > 0.0 and s.flight_time > tuning.max_flight_time
		s.valid = not out_of_range and not hangs_too_long
	return s


## Ball position `t` seconds after release, for checks and camera tracking.
static func position_at(from: Vector3, velocity: Vector3, gravity: float, t: float, air_drag: float = 0.0) -> Vector3:
	if air_drag <= 0.0:
		return from + velocity * t + Vector3(0.0, -0.5 * gravity * t * t, 0.0)
	var decay := (1.0 - exp(-air_drag * t)) / air_drag
	return Vector3(from.x + velocity.x * decay, from.y + velocity.y * t - 0.5 * gravity * t * t, from.z + velocity.z * decay)


## Ball velocity `t` seconds after release.
static func velocity_at(velocity: Vector3, gravity: float, t: float, air_drag: float = 0.0) -> Vector3:
	var horiz := exp(-air_drag * t) if air_drag > 0.0 else 1.0
	return Vector3(velocity.x * horiz, velocity.y - gravity * t, velocity.z * horiz)


## Solves a bank pass (#458) off the vertical sideline plane `x = wall_x` to a
## moving receiver. Reflects the receiver's predicted landing spot across
## `x = wall_x` (scaled by `1 / bank_pass_restitution` on the post-bounce normal
## travel so the bounced trajectory arrives at the exact lead spot and time).
static func solve_bank_pass(from: Vector3, target_pos: Vector3, target_vel: Vector3,
		wall_x: float, speed: float, tuning: PassTuning, throw_power: int,
		wall_height_m: float = INF) -> PassSolution:
	if tuning == null or speed <= 0.0:
		return PassSolution.invalid(target_pos)
	var restitution := tuning.bank_pass_restitution
	if restitution < 0.1 or restitution > 1.0:
		return PassSolution.invalid(target_pos)
	var dx_from := wall_x - from.x
	if absf(dx_from) < MIN_DISTANCE_M:
		return PassSolution.invalid(target_pos)

	var g := tuning.ball_gravity()
	if g <= 0.0:
		return PassSolution.invalid(target_pos)

	var solver := func(land: Vector3) -> PassSolution:
		var dx_land := wall_x - land.x
		if dx_from * dx_land <= 0.0 or absf(dx_land) < MIN_DISTANCE_M:
			return PassSolution.invalid(land)
		var mirrored := Vector3(wall_x + dx_land / restitution, land.y, land.z)
		var s := solve(from, mirrored, speed, g, false, tuning.air_drag)
		if s.valid:
			s.target = land
		return s

	var sol := _lead(solver, from, target_pos, target_vel, speed,
			tuning.lead_iterations, tuning.lead_tolerance_s, INF)
	if not sol.valid:
		return sol

	var max_range := tuning.max_range_m(throw_power)
	var mirrored_x := wall_x + (wall_x - sol.target.x) / restitution
	var total_flat := Vector2(mirrored_x - from.x, sol.target.z - from.z)
	if total_flat.length() > max_range or (tuning.max_flight_time > 0.0 and sol.flight_time > tuning.max_flight_time):
		return PassSolution.invalid(sol.target)
	if absf(sol.velocity.x) < 1e-6:
		return PassSolution.invalid(sol.target)

	var bounce_t := 0.0
	if tuning.air_drag > 0.0:
		var ratio := tuning.air_drag * (wall_x - from.x) / sol.velocity.x
		if ratio >= 1.0:
			return PassSolution.invalid(sol.target)
		bounce_t = -log(1.0 - ratio) / tuning.air_drag
	else:
		bounce_t = (wall_x - from.x) / sol.velocity.x
	if bounce_t <= 0.0 or bounce_t >= sol.flight_time:
		return PassSolution.invalid(sol.target)

	var bounce_pos := position_at(from, sol.velocity, g, bounce_t, tuning.air_drag)
	bounce_pos.x = wall_x
	if bounce_pos.y < 0.0 or bounce_pos.y > wall_height_m:
		return PassSolution.invalid(sol.target)
	var v_at_bounce := velocity_at(sol.velocity, g, bounce_t, tuning.air_drag)
	sol.is_bank = true
	sol.bounce_time = bounce_t
	sol.bounce_point = bounce_pos
	sol.post_bounce_velocity = Vector3(-restitution * v_at_bounce.x, v_at_bounce.y, v_at_bounce.z)
	return sol


## Shared lead logic. Finds the arrival time t where the ball, aimed at the
## receiver's spot after t seconds, takes exactly t seconds to get there.
## `solver` maps a target to a PassSolution. Starts from a straight-line estimate
## and runs up to `iterations` secant steps on (flight_time(t) - t). The pass is
## only thrown once that gap is within `tolerance_s`; otherwise it's rejected
## rather than thrown at a guess.
static func _lead(solver: Callable, from: Vector3, receiver_pos: Vector3, receiver_vel: Vector3,
		speed: float, iterations: int, tolerance_s: float, target_range_m: float) -> PassSolution:
	if speed <= 0.0:
		return PassSolution.invalid(receiver_pos)
	var t0 := Vector2(receiver_pos.x - from.x, receiver_pos.z - from.z).length() / speed
	var s0: PassSolution = solver.call(_limit_target(from, receiver_pos + receiver_vel * t0, target_range_m))
	if not s0.valid:
		return s0
	var gap0 := s0.flight_time - t0
	if absf(gap0) <= tolerance_s:
		return s0
	var t1 := s0.flight_time
	for i in maxi(iterations, 1):
		var s1: PassSolution = solver.call(_limit_target(from, receiver_pos + receiver_vel * t1, target_range_m))
		if not s1.valid:
			return s1
		var gap1 := s1.flight_time - t1
		if absf(gap1) <= tolerance_s:
			return s1
		var slope := gap1 - gap0
		var t2 := t1 - gap1 * (t1 - t0) / slope if absf(slope) > 1e-9 else s1.flight_time
		if t2 <= 0.0:
			t2 = s1.flight_time
		t0 = t1
		gap0 = gap1
		t1 = t2
	return PassSolution.invalid(receiver_pos + receiver_vel * t1)


## Keep the predicted lead point inside the horizontal range, with its height intact.
static func _limit_target(from: Vector3, target: Vector3, range_m: float) -> Vector3:
	if is_inf(range_m):
		return target
	var offset := Vector2(target.x - from.x, target.z - from.z).limit_length(range_m)
	return Vector3(from.x + offset.x, target.y, from.z + offset.y)
