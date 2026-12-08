# Receiver AI (issue #24, docs/gdd/07): runs route waypoints in order, then
# breaks off to attack the ball when it is thrown. Once carrying the ball after
# a catch, switches to the carrier potential field.
class_name ReceiverAI
extends PlayerBrain

var waypoints_yd: PackedVector2Array = PackedVector2Array()
var current_waypoint: int = 0
var route_complete: bool = false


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
	if ctx.ball_in_flight and (ctx.ball_target_role == &"" or ctx.ball_target_role == role):
		state = State.REACT_TO_BALL
		steer_toward(ctx.ball_landing_yd, delta, tuning.waypoint_arrival_yd * tuning.receiver_ball_arrival_factor)
		return
	state = State.ASSIGNMENT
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
