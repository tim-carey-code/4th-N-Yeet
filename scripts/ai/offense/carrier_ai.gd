# Ball carrier AI using a potential field (issue #24, docs/gdd/07).
# Follows designed CARRY waypoints first, then steers through open lanes:
# the opponent's end zone pulls forward, nearby defenders push away, and walls
# apply soft inward repulsion so carriers never get stuck.
class_name CarrierAI
extends PlayerBrain

var waypoints_yd: PackedVector2Array = PackedVector2Array()
var current_waypoint: int = 0
var design_path_complete: bool = false
## Run play: he comes up to this spot to meet the QB before the handoff (#230).
var mesh_point_yd: Vector2 = Vector2.ZERO
var has_mesh := false
## Option run (#477): while the QB holds the ball he trails outside and behind him
## (pitch_side is +1 or -1 in field x), ready for the pitch.
var pitch_trail := false
var pitch_side := 1.0
var pitch_width_yd := 0.0
var pitch_depth_yd := 0.0
var pitch_speed_scale := 1.0
var _pitch_path_trimmed := false
## Flea Flicker (#831): role of QB to pitch back to after taking the handoff behind LOS.
var pitch_back_role: StringName = &""
var pitch_back_delay_s: float = 0.0
var wants_pitch_back: bool = false
var _pitch_back_timer_s: float = 0.0
var _pitched_back: bool = false


## Computes the unit steering direction from the carrier potential field.
static func compute_potential_direction(pos_yd: Vector2, attack_dir: int,
		defenders: Array[Vector2], half_width_yd: float, tuning: OffenseAITuning) -> Vector2:
	# Pull downfield toward the opponent's end zone.
	var force := Vector2(0.0, float(attack_dir) * tuning.carrier_goal_pull)
	# Push away from nearby defenders (inverse-square falloff).
	for d: Vector2 in defenders:
		var away := pos_yd - d
		var dist := away.length()
		if dist >= tuning.carrier_defender_range_yd:
			continue
		if dist < 0.01:
			# Directly on top of defender: sidestep away from the nearest wall.
			away = Vector2(-1.0 if pos_yd.x >= 0.0 else 1.0, float(attack_dir)).normalized()
			dist = tuning.carrier_repulsion_softening
		var strength := tuning.carrier_defender_repulsion / (dist * dist + tuning.carrier_repulsion_softening)
		force += (away / dist) * strength
	# Soft inward push near sidelines/walls so carriers stay in play.
	var dist_left := half_width_yd + pos_yd.x
	if dist_left < tuning.carrier_wall_margin_yd:
		var ratio := (tuning.carrier_wall_margin_yd - dist_left) / tuning.carrier_wall_margin_yd
		force.x += ratio * tuning.carrier_wall_repulsion
	var dist_right := half_width_yd - pos_yd.x
	if dist_right < tuning.carrier_wall_margin_yd:
		var ratio := (tuning.carrier_wall_margin_yd - dist_right) / tuning.carrier_wall_margin_yd
		force.x -= ratio * tuning.carrier_wall_repulsion
	# Defenders in front should steer the carrier laterally into open lanes,
	# never push them backward toward their own end zone (issue #75).
	var dir_y := float(attack_dir)
	if force.y * dir_y < tuning.carrier_goal_pull:
		force.y = dir_y * tuning.carrier_goal_pull
	if force.length_squared() < 1e-6:
		return Vector2(0.0, dir_y)
	return force.normalized()


func step_carrier(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> void:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return
	# A pass thrown to him: leave the path for the landing spot (issue #204).
	if attack_thrown_ball(delta, ctx, tuning):
		return
	var is_carrying := ctx.ball_carrier_role == role
	if pitch_back_role != &"" and not _pitched_back and is_carrying:
		_pitch_back_timer_s += delta
		var target_behind: bool = ctx.offense_positions.has(pitch_back_role) \
				and (ctx.offense_positions[pitch_back_role].y - position_yd.y) * float(ctx.attack_dir) <= 0.0
		if _pitch_back_timer_s >= pitch_back_delay_s and ctx.is_behind_line(position_yd) and target_behind:
			wants_pitch_back = true
			_pitched_back = true
			velocity_yd = Vector2.ZERO
			return
	if pitch_trail:
		if not is_carrying and ctx.ball_carrier_role == ctx.qb_role and ctx.qb_role != &"":
			var spot := ctx.qb_position_yd + Vector2(pitch_side * pitch_width_yd,
					-float(ctx.attack_dir) * pitch_depth_yd)
			# Never trail outside the walls when the QB runs the edge along a sideline.
			spot.x = clampf(spot.x, -(ctx.half_width_yd - 1.0), ctx.half_width_yd - 1.0)
			var base_speed := speed_yd_s
			speed_yd_s = base_speed * pitch_speed_scale
			steer_toward(spot, delta, tuning.waypoint_arrival_yd * 0.5)
			speed_yd_s = base_speed
			return
		if is_carrying and not _pitch_path_trimmed:
			# Pitched or handed the ball: skip the designed points he has already passed.
			_pitch_path_trimmed = true
			while current_waypoint < waypoints_yd.size() \
					and (waypoints_yd[current_waypoint].y - position_yd.y) * float(ctx.attack_dir) <= 0.0:
				current_waypoint += 1
			if current_waypoint >= waypoints_yd.size():
				design_path_complete = true
	# Before the handoff he walks to the mesh point and waits for the ball there.
	if has_mesh:
		if is_carrying:
			has_mesh = false
		elif ctx.ball_carrier_role == ctx.qb_role and ctx.qb_role != &"":
			# A quicker first step than a normal walk (#382), so the handoff
			# beats the penetration.
			var base_speed := speed_yd_s
			speed_yd_s = base_speed * tuning.handoff_carrier_speed_scale
			steer_toward(mesh_point_yd, delta, tuning.handoff_distance_yd * tuning.handoff_approach_factor)
			speed_yd_s = base_speed
			return
	if not design_path_complete and current_waypoint < waypoints_yd.size():
		var target := waypoints_yd[current_waypoint]
		if is_carrying:
			# Blend designed hole with defender avoidance once holding the ball.
			var to_wp := (target - position_yd).normalized() if position_yd.distance_to(target) > 0.01 else Vector2(0.0, float(ctx.attack_dir))
			var pot := compute_potential_direction(position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
			steer_direction((to_wp + pot * tuning.carrier_path_avoid_blend).normalized(), delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
			if position_yd.distance_to(target) <= tuning.waypoint_arrival_yd:
				current_waypoint += 1
				if current_waypoint >= waypoints_yd.size():
					design_path_complete = true
		else:
			if steer_toward(target, delta, tuning.waypoint_arrival_yd):
				current_waypoint += 1
				if current_waypoint >= waypoints_yd.size():
					design_path_complete = true
		return
	var dir := compute_potential_direction(position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
	steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
