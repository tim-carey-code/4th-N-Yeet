# Offensive blocker AI (issue #24, docs/gdd/07): picks the most dangerous
# rusher in its protection zone and moves to intercept and engage them. The
# lane-sealing itself is steer_block(), which a receiver also uses once he pivots
# to downfield blocking (issue #256).
class_name BlockerAI
extends PlayerBrain

## Current rusher position being tracked (Vector2.INF when no threat in zone).
var target_rusher_yd: Vector2 = Vector2.INF


## Picks the most dangerous rusher in the blocker's zone: defenders inside
## blocker_zone_radius_yd of the blocker, scored by proximity to the protected
## anchor (QB or carrier) plus proximity to the blocker. zone_radius_yd below 0
## uses tuning.blocker_zone_radius_yd.
static func pick_most_dangerous_rusher(blocker_pos: Vector2, anchor_pos: Vector2,
		defenders: Array[Vector2], tuning: OffenseAITuning, zone_radius_yd := -1.0) -> Vector2:
	var radius := tuning.blocker_zone_radius_yd if zone_radius_yd < 0.0 else zone_radius_yd
	var best := Vector2.INF
	var best_score := INF
	for d: Vector2 in defenders:
		var dist_to_blocker := blocker_pos.distance_to(d)
		if dist_to_blocker > radius:
			continue
		var dist_to_anchor := anchor_pos.distance_to(d)
		var score := dist_to_anchor * tuning.blocker_anchor_weight + dist_to_blocker * tuning.blocker_self_weight
		if score < best_score:
			best_score = score
			best = d
	return best


func step_blocker(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> void:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return
	# A pass thrown to him (a pass-blocking HB or TE): go get it (issue #204).
	if attack_thrown_ball(delta, ctx, tuning):
		return
	# He has the ball (a catch or a lateral): run for open space, as a receiver does.
	if ctx.ball_carrier_role == role:
		state = State.ASSIGNMENT
		target_rusher_yd = Vector2.INF
		var dir := CarrierAI.compute_potential_direction(
			position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
		steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
		return
	target_rusher_yd = steer_block(self, delta, ctx, tuning)


## One step of blocking for any brain (a blocker, or a receiver who pivoted to
## downfield blocking, #256): picks the most dangerous rusher in the zone and
## moves to seal the lane, or guards ahead of the protected player when there is
## none. Sets the brain's state (TACKLE_OR_BLOCK once engaged) and returns the
## chosen rusher, or Vector2.INF for none. zone_radius_yd below 0 uses
## tuning.blocker_zone_radius_yd.
static func steer_block(brain: PlayerBrain, delta: float, ctx: OffenseContext,
		tuning: OffenseAITuning, zone_radius_yd := -1.0) -> Vector2:
	var anchor := ctx.qb_position_yd
	if ctx.ball_carrier_role != &"" and ctx.offense_positions.has(ctx.ball_carrier_role):
		anchor = ctx.offense_positions[ctx.ball_carrier_role]
	var rusher := pick_most_dangerous_rusher(brain.position_yd, anchor, ctx.defender_positions,
			tuning, zone_radius_yd)
	if rusher == Vector2.INF:
		# No rusher in zone: slide gently to stay between the LOS/anchor and center.
		brain.state = PlayerBrain.State.ASSIGNMENT
		var guard_spot := Vector2(brain.position_yd.x, anchor.y + float(ctx.attack_dir) * tuning.blocker_guard_depth_yd)
		guard_spot.y = clampf(guard_spot.y, -ctx.end_zone_depth_yd, ctx.field_length_yd + ctx.end_zone_depth_yd)
		brain.steer_toward(guard_spot, delta, tuning.waypoint_arrival_yd)
		return rusher
	# Meet the rusher slightly toward the anchor to seal the lane.
	var to_anchor := (anchor - rusher).normalized() if anchor.distance_to(rusher) > 0.01 else Vector2.ZERO
	var intercept := rusher + to_anchor * (tuning.blocker_engage_distance_yd * tuning.blocker_seal_factor)
	if brain.steer_toward(intercept, delta, tuning.blocker_engage_distance_yd):
		brain.state = PlayerBrain.State.TACKLE_OR_BLOCK
	else:
		brain.state = PlayerBrain.State.ASSIGNMENT
	return rusher
