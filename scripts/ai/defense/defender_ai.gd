# Shared defender behavior (issue #25, docs/gdd/07). Each defender runs his
# assignment (man, zone, blitz) until:
# - a pass is in the air and lands near him: he goes for the ball;
# - the ball has a runner (handoff, catch, scramble): after the reaction delay
#   he pursues, aiming at the carrier's predicted intercept point.
# Subclasses fill in _assignment().
class_name DefenderAI
extends PlayerBrain

## Tackle ratings (0 to 100) and mass for tackle contests.
var tackling: float = 50.0
var hit_power: float = 50.0
var mass_kg: float = 95.0
## Seconds left on the ground after a missed tackle.
var recover_s: float = 0.0
## Short throttle (seconds) after a point-blank miss so one pass-through
## does not re-roll a tackle every physics frame.
var contact_grace_s: float = 0.0
## Where this defender is aiming this step (for tests and debugging).
var aim_yd: Vector2 = Vector2.ZERO
## Seconds left of a pump fake bite (#113): he breaks to bite_spot_yd, the spot
## the faked receiver was at, then goes back to his assignment.
var bite_s: float = 0.0
var bite_spot_yd: Vector2 = Vector2.ZERO
## Seconds before this defender may strip again (#464).
var strip_cooldown_left_s: float = 0.0
## Defender IQ: he read the carrier's current juke or spin, so he does not lunge
## into it and tracks where the carrier really is until the move is over.
var reads_move: bool = false
## Actual physics body velocity in field yards/s, synced by AIDefenseDriver when live bodies exist (#826).
var body_velocity_yd: Vector2 = Vector2.ZERO
var has_body_velocity: bool = false


func step_defender(delta: float, ctx: DefenseContext, tuning: DefenseAITuning) -> void:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return
	if contact_grace_s > 0.0:
		contact_grace_s = maxf(contact_grace_s - delta, 0.0)
	if strip_cooldown_left_s > 0.0:
		strip_cooldown_left_s = maxf(strip_cooldown_left_s - delta, 0.0)
	if recover_s > 0.0:
		recover_s = maxf(recover_s - delta, 0.0)
		velocity_yd = Vector2.ZERO
		return
	if bite_s > 0.0 and not ctx.run_known(0.0):
		bite_s = maxf(bite_s - delta, 0.0)
		if not ctx.ball_in_flight:
			state = State.REACT_TO_BALL
			_move_to(bite_spot_yd, delta, ctx)
			return
	if ctx.run_known(tuning.reaction_delay_s):
		state = State.PURSUE
		_move_to(pursuit_target(ctx, tuning), delta, ctx)
		return
	if ctx.ball_in_flight and _goes_for_ball(ctx, tuning):
		state = State.REACT_TO_BALL
		_move_to(_ball_aim_target(ctx, tuning), delta, ctx)
		return
	state = State.ASSIGNMENT
	_assignment(delta, ctx, tuning)


## Where a pursuer aims: the carrier's intercept point, from what the defender
## saw reaction_delay_s ago.
func pursuit_target(ctx: DefenseContext, tuning: DefenseAITuning) -> Vector2:
	if reads_move and ctx.carrier_shaking and ctx.offense_positions.has(ctx.carrier_role):
		return ctx.clamp_to_field(ctx.offense_positions[ctx.carrier_role])
	return _leverage(lead_target(ctx.carrier_role, ctx, tuning), ctx, tuning)


## Playmaking leverage on top of the intercept point (#464). Both are off at
## level 0, which leaves the aim exactly as it was.
## - Contain: an outside defender does not collapse inside a scrambling QB. Until
##   the QB is contain_release_depth_yd past the line he holds contain_outside_yd
##   (times the level) outside him, toward his own sideline.
## - Wall cutoff: against a carrier close to a sideline that allows wall moves he
##   aims wall_cutoff_lead_yd (times the level) toward that wall, so he is there
##   before the carrier can run the wall.
func _leverage(aim: Vector2, ctx: DefenseContext, tuning: DefenseAITuning) -> Vector2:
	var carrier := ctx.carrier_role
	if tuning.contain_level > 0.0 and ctx.qb_scrambling and carrier == ctx.qb_role \
			and not (self is ManCoverageAI) and absf(position_yd.x) >= tuning.contain_edge_min_x_yd \
			and ctx.offense_positions.has(carrier) \
			and ctx.depth_past_los(ctx.offense_positions[carrier]) < tuning.contain_release_depth_yd:
		return ctx.clamp_to_field(aim + Vector2(signf(position_yd.x) * tuning.contain_outside_yd * tuning.contain_level, 0.0))
	if tuning.wall_cutoff_level > 0.0 and ctx.offense_positions.has(carrier):
		var at: Vector2 = ctx.offense_positions[carrier]
		for side: int in ctx.wall_run_sides:
			if ctx.half_width_yd - float(side) * at.x <= tuning.wall_entry_yd:
				return ctx.clamp_to_field(aim + Vector2(float(side) * tuning.wall_cutoff_lead_yd * tuning.wall_cutoff_level, 0.0))
	return aim


## Where to run to cut off an offensive player (#228). The defender sees him as
## he was reaction_delay_s ago, so that sighting is moved forward along his
## velocity to where he is by now. Aiming from the old spot made defenders
## chase his tail. From there the intercept point leads him by
## pursuit_angle_quality, and the aim stays inside the walls.
func lead_target(target_role: StringName, ctx: DefenseContext, tuning: DefenseAITuning) -> Vector2:
	var seen := ctx.delayed(target_role, tuning.reaction_delay_s)
	var seen_vel: Vector2 = seen[1]
	var now_yd := ctx.clamp_to_field(seen[0] + seen_vel * tuning.reaction_delay_s)
	return ctx.clamp_to_field(Pursuit.intercept_point(position_yd, speed_yd_s, now_yd, seen_vel,
		tuning.pursuit_angle_quality, tuning.pursuit_lookahead_max_s))


## Aims at the landing spot, or slightly toward the thrower's side to undercut
## the pass lane when breaking on a ball within attack range (#417).
func _ball_aim_target(ctx: DefenseContext, tuning: DefenseAITuning) -> Vector2:
	if tuning.pass_undercut_yd <= 0.0 or not _near_landing(ctx, tuning.ball_attack_radius_yd):
		return ctx.ball_landing_yd
	if ctx.qb_role == &"" or not ctx.offense_positions.has(ctx.qb_role):
		return ctx.ball_landing_yd
	var to_qb: Vector2 = ctx.offense_positions[ctx.qb_role] - ctx.ball_landing_yd
	var dist := to_qb.length()
	if dist <= 0.001:
		return ctx.ball_landing_yd
	return ctx.ball_landing_yd + (to_qb / dist) * minf(tuning.pass_undercut_yd, dist * 0.5)


func _goes_for_ball(ctx: DefenseContext, tuning: DefenseAITuning) -> bool:
	return _near_landing(ctx, tuning.ball_attack_radius_yd)


## True if the pass will land within radius_yd of this defender.
func _near_landing(ctx: DefenseContext, radius_yd: float) -> bool:
	return position_yd.distance_to(ctx.ball_landing_yd) <= radius_yd


## The longer break (#264): a coverage defender far from the landing spot only
## breaks once he has read the throw (reaction_delay_s), within the coverage
## break radius. Near the ball he still breaks at once (ball_attack_radius_yd).
func _breaks_on_far_ball(ctx: DefenseContext, tuning: DefenseAITuning) -> bool:
	return ctx.ball_read(tuning.reaction_delay_s) \
		and _near_landing(ctx, tuning.coverage_ball_break_radius_yd)


## The assignment itself; subclasses override.
func _assignment(_delta: float, _ctx: DefenseContext, _tuning: DefenseAITuning) -> void:
	velocity_yd = Vector2.ZERO


func _move_to(target: Vector2, delta: float, ctx: DefenseContext, arrival := 0.0) -> bool:
	aim_yd = ctx.clamp_to_field(target)
	return steer_toward(aim_yd, delta, arrival)


## A pump fake to a receiver at spot_yd (#113): this defender bites, if he is not
## blitzing and is within the tuning radius, when the roll (0 to 1) is under the
## chance. Returns true if he bit.
func try_bite(spot_yd: Vector2, roll: float, tuning: DefenseAITuning) -> bool:
	if self is BlitzAI or tuning.pump_fake_bite_s <= 0.0:
		return false
	if position_yd.distance_to(spot_yd) > tuning.pump_fake_bite_radius_yd:
		return false
	if roll >= tuning.pump_fake_bite_chance:
		return false
	bite_s = tuning.pump_fake_bite_s
	bite_spot_yd = spot_yd
	return true
