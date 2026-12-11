# Receiver AI (issue #24, docs/gdd/07): runs route waypoints in order, then
# breaks off to attack the ball when it is thrown. Once carrying the ball after
# a catch, switches to the carrier potential field. Once another player has the
# ball and is past the line of scrimmage (a run after the handoff, a scramble, a
# catch and run), he stops running his route and blocks downfield for him
# (issue #256), using the same lane sealing as a blocker.
class_name ReceiverAI
extends PlayerBrain

var waypoints_yd: PackedVector2Array = PackedVector2Array()
var current_waypoint: int = 0
var route_complete: bool = false
## True once he has pivoted to downfield blocking (#256). Stays set for the play;
## Blocking then holds defenders for him as it does for a blocker.
var pivoted_to_block: bool = false
## The defender he is blocking (Vector2.INF for none), for tests.
var target_rusher_yd: Vector2 = Vector2.INF
## Where the scramble drill (#474) has him headed (Vector2.INF for none), and
## when he next looks for a better spot.
var drill_target_yd: Vector2 = Vector2.INF
var _drill_retarget_at_s := 0.0


func step_receiver(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> void:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return
	# After catching the ball, run for open space.
	if ctx.ball_carrier_role == role:
		state = State.ASSIGNMENT
		var dir := CarrierAI.compute_potential_direction(
			position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
		steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
		return
	# When the ball is thrown, break off the route to attack the landing spot.
	if attack_thrown_ball(delta, ctx, tuning, true):
		return
	# Carrier is actively styling: peel back to escort-block the closest pursuit defender (#481).
	if ctx.carrier_is_styling and ctx.ball_carrier_role != &"" and ctx.ball_carrier_role != role and not ctx.ball_in_flight:
		pivoted_to_block = true
		target_rusher_yd = BlockerAI.steer_block(self, delta, ctx, tuning)
		return
	# The ball carrier is past the line: block for him instead of running a route.
	if pivoted_to_block or _carrier_past_line(ctx):
		pivoted_to_block = true
		target_rusher_yd = BlockerAI.steer_block(self, delta, ctx, tuning, tuning.downfield_block_zone_radius_yd)
		return
	state = State.ASSIGNMENT
	# The QB is out of the pocket (or the route is done and he still has it): get open (#474).
	if ScrambleDrill.should_run(ctx, tuning, route_complete or current_waypoint >= waypoints_yd.size()):
		_get_open(delta, ctx, tuning.scramble_drill)
		return
	if not route_complete and current_waypoint < waypoints_yd.size():
		var target := waypoints_yd[current_waypoint]
		target.x = clampf(target.x, -ctx.half_width_yd, ctx.half_width_yd)
		target.y = clampf(target.y, -ctx.end_zone_depth_yd, ctx.field_length_yd + ctx.end_zone_depth_yd)
		if steer_toward(target, delta, tuning.waypoint_arrival_yd):
			current_waypoint += 1
			if current_waypoint >= waypoints_yd.size():
				route_complete = true
		return
	# Route finished and ball still in QB's hands: scramble-drill into open space.
	var open_dir := CarrierAI.compute_potential_direction(
		position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
	steer_direction(open_dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)


## One step of the scramble drill: keep the spot he picked, and look again once
## he gets there or his reaction time (shorter for high awareness) is up.
func _get_open(delta: float, ctx: OffenseContext, t: ScrambleDrillTuning) -> void:
	if drill_target_yd == Vector2.INF or ctx.elapsed_s >= _drill_retarget_at_s:
		drill_target_yd = ScrambleDrill.pick_target(position_yd, ctx, t)
		_drill_retarget_at_s = ctx.elapsed_s + t.reaction_for(awareness)
	if steer_toward(drill_target_yd, delta, t.arrival_yd):
		drill_target_yd = Vector2.INF


## True when another offensive player has the ball and is already past the line
## of scrimmage in the attack direction.
func _carrier_past_line(ctx: OffenseContext) -> bool:
	var carrier := ctx.ball_carrier_role
	if carrier == &"" or carrier == role or not ctx.offense_positions.has(carrier):
		return false
	var at: Vector2 = ctx.offense_positions[carrier]
	return (at.y - ctx.los_yd) * float(ctx.attack_dir) > 0.0
