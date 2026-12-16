# Zone coverage (issue #25, docs/gdd/07): drops to a landmark, then sticks to
# the most dangerous receiver in its area. When that receiver leaves the area
# he is handed off and the defender picks the next one (or returns home).
class_name ZoneAI
extends DefenderAI

## The zone's landmark, in field yards.
var landmark_yd: Vector2 = Vector2.ZERO
## The receiver this defender has picked up, or empty.
var covering_role: StringName = &""
var reached_landmark: bool = false
## Roles handed off so far (for tests).
var handed_off: Array[StringName] = []


## He breaks on the ball (#264) at once if it is thrown to the receiver he has or
## lands near him; once he has read the throw if it lands in his zone (deep
## thirds included) or within the coverage break radius.
func _goes_for_ball(ctx: DefenseContext, tuning: DefenseAITuning) -> bool:
	if covering_role != &"" and covering_role == ctx.ball_target_role:
		return true
	if super._goes_for_ball(ctx, tuning):
		return true
	if ctx.ball_read(tuning.reaction_delay_s) \
			and ctx.ball_landing_yd.distance_to(landmark_yd) <= tuning.zone_release_yd:
		return true
	return _breaks_on_far_ball(ctx, tuning)


func _assignment(delta: float, ctx: DefenseContext, tuning: DefenseAITuning) -> void:
	if not reached_landmark:
		reached_landmark = _move_to(landmark_yd, delta, ctx, tuning.arrival_yd)
		return
	update_coverage(ctx, tuning)
	if covering_role == &"":
		_move_to(shaded_landmark(ctx, tuning), delta, ctx, tuning.arrival_yd)
		return
	if tuning.iq_level > 0.0 and tuning.coverage_lead_s > 0.0:
		_move_to(ManCoverageAI.cover_spot(covering_role, ctx, tuning), delta, ctx)
		return
	var rec: Vector2 = ctx.offense_positions[covering_role]
	_move_to(rec + Vector2(0.0, tuning.man_trail_yd * ctx.offense_attack_dir), delta, ctx)


## Defender IQ: with nobody in his zone he does not stand on an empty landmark.
## He cheats toward the nearest receiver within zone_shade_radius_yd, up to
## zone_shade_yd (times iq_level) and never past halfway, so a receiver sitting
## just outside the zone is not left wide open.
func shaded_landmark(ctx: DefenseContext, tuning: DefenseAITuning) -> Vector2:
	var reach := tuning.zone_shade_yd * tuning.iq_level
	if reach <= 0.0 or tuning.zone_shade_radius_yd <= 0.0:
		return landmark_yd
	var best := Vector2.ZERO
	var best_d := INF
	for role: StringName in ctx.eligible_roles:
		if not ctx.offense_positions.has(role) or role == ctx.qb_role:
			continue
		var p: Vector2 = ctx.offense_positions[role]
		var d := p.distance_to(landmark_yd)
		if d < best_d and d <= tuning.zone_shade_radius_yd:
			best_d = d
			best = p
	if best_d == INF or best_d <= 0.001:
		return landmark_yd
	return ctx.clamp_to_field(landmark_yd + (best - landmark_yd) / best_d * minf(reach, best_d * 0.5))


## Hands off a receiver who left the zone, and picks up the most dangerous one
## in it: deepest past the line, then closest to the landmark.
func update_coverage(ctx: DefenseContext, tuning: DefenseAITuning) -> void:
	if covering_role != &"":
		var gone := not ctx.offense_positions.has(covering_role)
		if gone or ctx.offense_positions[covering_role].distance_to(landmark_yd) > tuning.zone_release_yd:
			handed_off.append(covering_role)
			covering_role = &""
	if covering_role != &"":
		return
	var best := &""
	var best_score := -INF
	for role: StringName in ctx.eligible_roles:
		if not ctx.offense_positions.has(role):
			continue
		var p: Vector2 = ctx.offense_positions[role]
		var d := p.distance_to(landmark_yd)
		if d > tuning.zone_radius_yd:
			continue
		var score := ctx.depth_past_los(p) * tuning.zone_depth_weight \
			+ (tuning.zone_radius_yd - d) * tuning.zone_closeness_weight
		if score > best_score:
			best_score = score
			best = role
	covering_role = best
