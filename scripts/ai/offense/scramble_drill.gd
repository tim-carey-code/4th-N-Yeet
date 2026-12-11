# The scramble drill's "Get Open" brain (issue #474): where a receiver should
# settle when his route is over or the QB has left the pocket. Pure and static,
# in field yards, so it runs the same in the live game and the headless sim.
#
# He tries candidate spots on a ring around himself and keeps the best:
# - Space: the distance from the spot to the nearest defender, capped at the clearance.
# - A deep receiver (past deep_depth_yd) works back toward the nearer sideline and
#   crosses against the way the QB is running. A short receiver mirrors the QB's
#   lateral move and stays within qb_tether_yd of him.
# - Spots stay in bounds, and a spot or the run to it that passes within
#   defender_clearance_yd of a defender is dropped while any other spot is clear.
class_name ScrambleDrill
extends RefCounted


## True when this receiver should run the drill this step: the drill is on, the
## ball is still live behind the line in the QB's hands (a thrown ball or a run
## past the line has its own jobs), and either his route is done or the QB is
## scrambling out of the pocket.
static func should_run(ctx: OffenseContext, tuning: OffenseAITuning, route_done: bool) -> bool:
	var t := tuning.scramble_drill if tuning != null else null
	if t == null or not t.enabled or ctx.ball_in_flight or ctx.passes_disabled:
		return false
	if ctx.ball_carrier_role != &"" and ctx.ball_carrier_role != ctx.qb_role:
		return false
	return route_done or ctx.qb_scrambling


## The spot to get open at, or `from` when nothing is better.

static func pick_target(from: Vector2, ctx: OffenseContext, t: ScrambleDrillTuning) -> Vector2:
	var qb := ctx.qb_position_yd
	var qb_vel: Vector2 = ctx.offense_velocities.get(ctx.qb_role, Vector2.ZERO)
	var depth := (from.y - ctx.los_yd) * float(ctx.attack_dir)
	var deep := depth >= t.deep_depth_yd
	var limit_x := maxf(ctx.half_width_yd - t.sideline_margin_yd, 0.0)
	var side := 1.0 if from.x >= 0.0 else -1.0
	var qb_lateral := signf(qb_vel.x)
	var best := Vector2(clampf(from.x, -limit_x, limit_x), from.y)
	var best_score := -INF
	var best_clear := false
	for i in t.candidate_count:
		var angle := TAU * float(i) / float(t.candidate_count)
		var spot := from + Vector2(cos(angle), sin(angle)) * t.reach_yd
		spot.x = clampf(spot.x, -limit_x, limit_x)
		spot.y = clampf(spot.y, -ctx.end_zone_depth_yd, ctx.field_length_yd + ctx.end_zone_depth_yd)
		var over_tether := 0.0 if deep else maxf(spot.distance_to(qb) - t.qb_tether_yd, 0.0)
		var near := _nearest_defender_to_path(from, spot, ctx.defender_positions)
		var clear := near >= t.defender_clearance_yd
		var score := t.open_weight * minf(spot_open(spot, ctx), t.defender_clearance_yd)
		var move_x := spot.x - from.x
		if deep:
			# Back toward the sideline he is already nearer to, and across the QB's run.
			score += t.sideline_weight * (move_x * side) / maxf(t.reach_yd, 0.001)
			score -= t.qb_move_weight * (move_x * qb_lateral) / maxf(t.reach_yd, 0.001)
		else:
			score += t.qb_move_weight * (move_x * qb_lateral) / maxf(t.reach_yd, 0.001)
		# A short receiver pulls back toward the QB: each yard past the tether costs a yard of score.
		score -= over_tether
		# A clear spot always beats a blocked one.
		if (clear and not best_clear) or (clear == best_clear and score > best_score):
			best = spot
			best_score = score
			best_clear = clear
	return best


## Distance from a spot to the nearest defender (INF with none).
static func spot_open(spot: Vector2, ctx: OffenseContext) -> float:
	return ctx.nearest_defender_distance(spot)


## The closest any defender comes to the straight run from `a` to `b`.
static func _nearest_defender_to_path(a: Vector2, b: Vector2, defenders: Array[Vector2]) -> float:
	var best := INF
	var ab := b - a
	var len_sq := ab.length_squared()
	for d: Vector2 in defenders:
		var t := 0.0 if len_sq < 1e-6 else clampf((d - a).dot(ab) / len_sq, 0.0, 1.0)
		best = minf(best, d.distance_to(a + ab * t))
	return best
