# The headless football for the offense AI harness (issue #72, moved out of
# OffenseCoordinator from #24). Passes follow the real rules: only from behind
# the line of scrimmage, on the arc PassSolver gives, and decided on arrival by
# CatchResolver.roll() (catch, incomplete or interception), so a sim's
# completion rate matches the live game's. Touchdowns here are the harness's own
# end condition; in the live game the rules (#22) score.
class_name HarnessBall
extends BallPort

var flight_remaining_s: float = 0.0
var _thrown_this_step := false
var _ball_crossed_los := false


func reset(start_carrier: StringName) -> void:
	super.reset(start_carrier)
	flight_remaining_s = 0.0
	_thrown_this_step = false
	_ball_crossed_los = false


func has_crossed_los() -> bool:
	if not _ball_crossed_los and coord.brains.has(carrier_role):
		var carrier_y := coord.brains[carrier_role].position_yd.y
		_ball_crossed_los = (carrier_y - coord.los_yd) * coord.attack_dir > 0.0
	return _ball_crossed_los


func hand_to(role: StringName) -> void:
	# Sample the outgoing carrier before changing who holds the ball.
	has_crossed_los()
	super.hand_to(role)
	has_crossed_los()


func throw_to(role: StringName, is_lob: bool, ctx: OffenseContext) -> bool:
	var qb := coord.qb
	# Same line-of-scrimmage rule as Ball.throw_to_slot(); the pass must reach.
	if has_crossed_los() or not ctx.is_behind_line(qb.position_yd):
		return false
	var solution := ctx.solve_throw(qb.position_yd, role, is_lob)
	if not solution.valid:
		return false
	carrier_role = &""
	in_flight = true
	target_role = role
	flight_remaining_s = solution.flight_time
	flight_left_s = flight_remaining_s
	landing_yd = Vector2(solution.target.x, solution.target.z) / ArenaData.YARDS_TO_METERS
	# A pass thrown this step starts counting down next step, so the flight
	# lasts PassSolver's flight_time.
	_thrown_this_step = true
	return true


func step(delta: float, defender_positions: Array[Vector2]) -> void:
	has_crossed_los()
	var counting := in_flight and not _thrown_this_step
	_thrown_this_step = false
	# The pass arrives after everyone has moved this step: whoever is there now
	# contests it.
	if counting:
		flight_remaining_s -= delta
		flight_left_s = maxf(flight_remaining_s, 0.0)
		if flight_remaining_s <= 0.0:
			_resolve_arrival(defender_positions)
			return
	# Touchdown when the carrier crosses the goal line he attacks.
	if carrier_role != &"" and coord.brains.has(carrier_role):
		var cy := coord.brains[carrier_role].position_yd.y
		if (coord.attack_dir == 1 and cy >= coord.arena.field_length_yd) or (coord.attack_dir == -1 and cy <= 0.0):
			_push(Outcome.TOUCHDOWN)


## Who gets the pass where it lands: the nearest offensive player and the
## nearest defender within the catch radius contest it with CatchResolver.roll().
func _resolve_arrival(defender_positions: Array[Vector2]) -> void:
	in_flight = false
	flight_left_s = 0.0
	var radius_yd := coord.ball_tuning.catch_radius_m / ArenaData.YARDS_TO_METERS
	var receiver_role := &""
	var best_r := INF
	for role: StringName in coord.brains:
		if coord.brains[role] == coord.qb:
			continue
		var d := coord.brains[role].position_yd.distance_to(landing_yd)
		if d <= radius_yd and d < best_r:
			best_r = d
			receiver_role = role
	var defender := -1
	var best_d := INF
	for i in defender_positions.size():
		var d := defender_positions[i].distance_to(landing_yd)
		if d <= radius_yd and d < best_d:
			best_d = d
			defender = i
	var receiver_catching: float = coord.brains[receiver_role].catching if receiver_role != &"" else -1.0
	var defender_catching: float = coord.tuning.default_defender_catching if defender >= 0 else -1.0
	var receiver_frac: float = best_r / radius_yd if receiver_role != &"" else 0.0
	var defender_frac: float = best_d / radius_yd if defender >= 0 else 0.0
	var result := CatchResolver.roll(receiver_catching, defender_catching, coord.ball_tuning, coord.rng,
			receiver_frac, defender_frac)
	# A tipped pass (#476): a defender at the spot gets a hand on the incomplete
	# ball and it is contested once more, with the receiver's chance scaled.
	var pt := coord.pass_tuning
	if result == CatchResolver.Result.INCOMPLETE and defender >= 0 and pt != null and pt.tip_enabled \
			and coord.rng.randf() < pt.tip_chance:
		result = CatchResolver.roll(receiver_catching, defender_catching, coord.ball_tuning, coord.rng,
				receiver_frac, defender_frac, pt.tip_catch_scale)
	match result:
		CatchResolver.Result.CATCH:
			carrier_role = receiver_role
			_push(Outcome.CAUGHT)
		CatchResolver.Result.INTERCEPTION:
			carrier_role = &""
			intercepted_by_index = defender
			_push(Outcome.INTERCEPTED)
		_:
			carrier_role = &""
			_push(Outcome.INCOMPLETE)
