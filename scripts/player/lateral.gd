# Lateral rules (issue #31, docs/gdd/03 and 05): who a carrier can pitch to,
# the catch chance, and the simple AI rule. Pure static logic so live play,
# tests and headless sims share it.
# - Unlimited backward or sideways pitches, any time, by anyone. Never forward.
# - The pitch goes to the nearest trailing or level teammate in range.
class_name Lateral
extends RefCounted


## The nearest teammate of the carrier that the carrier can pitch to, or null.
## holding_dir is the way the carrier's team attacks (+1 toward +Z, -1 toward -Z).
static func pick_target(carrier: BallCatcher, catchers: Array, holding_dir: int,
		tuning: LateralTuning) -> BallCatcher:
	if not _usable(carrier):
		return null
	var best: BallCatcher = null
	var best_d := INF
	for node: Variant in catchers:
		if not _usable(node):
			continue
		var c := node as BallCatcher
		if not can_take(carrier, c, holding_dir, tuning):
			continue
		var d := c.global_position.distance_to(carrier.global_position)
		if d < best_d:
			best = c
			best_d = d
	return best


## True if the carrier can pitch to this teammate: a live teammate who is level or
## behind (never ahead of the carrier) and within range.
static func can_take(carrier: BallCatcher, candidate: BallCatcher, holding_dir: int,
		tuning: LateralTuning) -> bool:
	if not _usable(carrier) or not _usable(candidate) or candidate == carrier \
			or candidate.team != carrier.team:
		return false
	var ahead := (candidate.global_position.z - carrier.global_position.z) * holding_dir
	return ahead <= tuning.level_tolerance_m \
			and candidate.global_position.distance_to(carrier.global_position) <= tuning.max_range_m


## Where to aim a pitch so it arrives where a running teammate will be, not where he is
## now (#477). Solves the flight time for the lob, moves the aim along his velocity by
## that time, and caps the lead at tuning.lead_max_time_s of his run. Falls back to his
## current spot (no lead) if he is standing, the lead is off or the solve fails.
static func lead_aim(from: Vector3, target_pos: Vector3, target_vel: Vector3,
		tuning: LateralTuning, pass_tuning: PassTuning) -> Vector3:
	var vel := _flat(target_vel)
	if tuning.lead_max_time_s <= 0.0 or vel.length_squared() < 0.0001:
		return target_pos
	var solution := PassSolver.solve_lob_lead(from, target_pos, vel, tuning.pitch_speed_mps,
			pass_tuning.ball_gravity(), from.y + tuning.pitch_min_rise_m,
			pass_tuning.lead_iterations, pass_tuning.lead_tolerance_s, tuning.max_range_m)
	if not solution.valid:
		return target_pos
	var lead := _flat(solution.target - target_pos).limit_length(vel.length() * tuning.lead_max_time_s)
	return target_pos + lead


## How far upfield of the release point a pitch may land (#477): never forward of where
## the carrier will be when the ball arrives, so a runner pitching to a teammate who runs
## upfield with him can lead him. A standing or backpedalling carrier gets 0.
static func forward_allowance_m(carrier_vel: Vector3, holding_dir: int, flight_time_s: float,
		tuning: LateralTuning) -> float:
	var forward_speed := maxf(carrier_vel.z * float(holding_dir), 0.0)
	return minf(forward_speed * maxf(flight_time_s, 0.0), tuning.max_forward_allow_m)


## Scatter the landing on the field plane without aiming forward of where the carrier
## will be (release point plus allow_forward_m, 0 for a carrier who is not running upfield).
static func pitch_target(from: Vector3, aim: Vector3, holding_dir: int, pressured: bool,
		tuning: LateralTuning, rng: RandomNumberGenerator, allow_forward_m := 0.0) -> Vector3:
	# Clamp both the level tolerance and the scatter to the legal side of the
	# release point. Projection can only reduce the scatter from the legal aim.
	var limit_z := from.z + allow_forward_m * float(holding_dir)
	if (aim.z - limit_z) * holding_dir > 0.0:
		aim.z = limit_z
	var distance_share := minf(_flat(aim - from).length() / tuning.max_range_m, 1.0)
	var radius := tuning.pitch_scatter_m * distance_share
	if pressured:
		radius *= tuning.pitch_pressure_multiplier
	if radius <= 0.0:
		return aim
	var angle := rng.randf() * TAU
	var offset := radius * sqrt(rng.randf())
	var target := aim + Vector3(cos(angle) * offset, 0.0, sin(angle) * offset)
	if (target.z - limit_z) * holding_dir > 0.0:
		target.z = limit_z
	return target


## Chance (0 to 1) that this catcher holds on to a lateral.
static func catch_chance(catcher: BallCatcher, tuning: LateralTuning) -> float:
	return clampf(tuning.catch_base + tuning.catch_rating_weight * catcher.catching / 100.0, 0.0, 1.0)


## Chance (0 to 1) that a designed toss-sweep pitch connects cleanly (#384).
## Nearly 100% unless the QB has very low throw_accuracy (<= threshold) or the
## defense has an active Yeet Meter (1-5% mishandle risk).
static func designed_toss_catch_chance(qb_throw_accuracy: int, defense_yeet_active: bool,
		tuning: LateralTuning) -> float:
	if tuning == null:
		return 1.0
	var chance := tuning.toss_catch_base
	if qb_throw_accuracy >= 0 and qb_throw_accuracy <= tuning.toss_low_accuracy_threshold:
		var deficit := 1.0
		if tuning.toss_low_accuracy_threshold > 0:
			deficit = clampf(float(tuning.toss_low_accuracy_threshold - qb_throw_accuracy + 1)
					/ float(tuning.toss_low_accuracy_threshold), 0.1, 1.0)
		chance -= tuning.toss_low_accuracy_penalty * deficit
	if defense_yeet_active:
		chance -= tuning.toss_defense_yeet_penalty
	return clampf(chance, 0.0, 1.0)


## True if an opponent is within the threat radius of the carrier.
static func is_threatened(carrier: BallCatcher, catchers: Array, tuning: LateralTuning) -> bool:
	if not _usable(carrier):
		return false
	for node: Variant in catchers:
		if not _usable(node):
			continue
		var c := node as BallCatcher
		if c != null and c.team != carrier.team \
				and _flat(c.global_position - carrier.global_position).length() <= tuning.ai_threat_radius_m:
			return true
	return false


## The simple AI rule: pitch when about to be tackled and someone can take it.
## Rolls the rng only when both are true, so sims stay repeatable.
static func ai_wants_lateral(carrier: BallCatcher, catchers: Array, holding_dir: int,
		tuning: LateralTuning, rng: RandomNumberGenerator) -> bool:
	if not is_threatened(carrier, catchers, tuning):
		return false
	if pick_target(carrier, catchers, holding_dir, tuning) == null:
		return false
	return rng.randf() < tuning.ai_lateral_chance


static func _usable(node: Variant) -> bool:
	return typeof(node) == TYPE_OBJECT and is_instance_valid(node) and node is BallCatcher \
		and (node as Node).is_inside_tree()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
