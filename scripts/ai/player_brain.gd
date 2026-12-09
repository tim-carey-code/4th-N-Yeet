# Base per-player AI state machine (issue #24, docs/gdd/07).
# Shared foundation for offensive (#24) and defensive (#25) player brains.
# Coordinates are in field-space yards (see Formation.to_field):
#   x = sideways (0 at middle of field), y = downfield (0 = home goal).
class_name PlayerBrain
extends RefCounted

## States from docs/gdd/07-ai-play-calling-players-and-difficulty.md.
enum State {
	PRE_SNAP,
	ASSIGNMENT,
	REACT_TO_BALL,
	PURSUE,
	TACKLE_OR_BLOCK,
	CELEBRATE,
}

var role: StringName = &""
var state: State = State.PRE_SNAP
var position_yd: Vector2 = Vector2.ZERO
var velocity_yd: Vector2 = Vector2.ZERO
var speed_yd_s: float = 0.0
## Ratings (0 to 100). OffenseCoordinator.setup() fills them from the tuning
## defaults or a per-role override; 50 is only a fallback for bare brains.
var awareness: float = 50.0
var catching: float = 50.0


## Moves smoothly toward target_yd at speed_yd_s without overshooting.
## Returns true if within arrival_yd after the step.
func steer_toward(target_yd: Vector2, delta: float, arrival_yd: float) -> bool:
	var to_target := target_yd - position_yd
	var dist := to_target.length()
	if dist <= arrival_yd or delta <= 0.0 or speed_yd_s <= 0.0:
		velocity_yd = Vector2.ZERO
		return dist <= arrival_yd
	var step_dist := minf(speed_yd_s * delta, dist)
	var dir := to_target / dist
	position_yd += dir * step_dist
	velocity_yd = dir * (step_dist / delta)
	return position_yd.distance_to(target_yd) <= arrival_yd


## When a pass is in the air for this player, breaks off whatever he was doing
## and runs to the landing spot (issue #204, docs/gdd/07). any_target also
## answers a pass nobody is named for yet (receivers only: a blocker or a
## carrier leaves his job only when the ball is thrown to him). Returns true
## when he did, so the caller skips the rest of his step.
func attack_thrown_ball(delta: float, ctx: OffenseContext, tuning: OffenseAITuning,
		any_target := false) -> bool:
	if not ctx.ball_in_flight:
		return false
	if ctx.ball_target_role != role and not (any_target and ctx.ball_target_role == &""):
		return false
	state = State.REACT_TO_BALL
	if ctx.ball_time_left_s > 0.0:
		run_through_catch(ctx.ball_landing_yd, ctx.ball_time_left_s, delta)
	else:
		steer_toward(ctx.ball_landing_yd, delta, tuning.waypoint_arrival_yd * tuning.receiver_ball_arrival_factor)
	return true


## Runs to the landing spot at the speed that gets him there as the ball does
## (#232), so he catches on the move and never brakes to a stop on the spot.
## Early, he eases down to arrive right on time; he never runs past the spot.
func run_through_catch(landing_yd: Vector2, time_left_s: float, delta: float) -> void:
	var to_target := landing_yd - position_yd
	var dist := to_target.length()
	if dist <= 1e-4 or delta <= 0.0 or speed_yd_s <= 0.0:
		velocity_yd = Vector2.ZERO
		return
	var wanted := minf(dist / maxf(time_left_s, delta), speed_yd_s)
	var step_dist := minf(wanted * delta, dist)
	var dir := to_target / dist
	position_yd += dir * step_dist
	velocity_yd = dir * (step_dist / delta)


## Moves along a desired unit direction at speed_yd_s, clamped inside the walls.
func steer_direction(direction: Vector2, delta: float, half_width_yd: float,
		field_length_yd: float, end_zone_depth_yd: float) -> void:
	if direction.length_squared() < 1e-6 or delta <= 0.0 or speed_yd_s <= 0.0:
		velocity_yd = Vector2.ZERO
		return
	var dir := direction.normalized()
	var next_pos := position_yd + dir * speed_yd_s * delta
	next_pos.x = clampf(next_pos.x, -half_width_yd, half_width_yd)
	next_pos.y = clampf(next_pos.y, -end_zone_depth_yd, field_length_yd + end_zone_depth_yd)
	velocity_yd = (next_pos - position_yd) / delta
	position_yd = next_pos
