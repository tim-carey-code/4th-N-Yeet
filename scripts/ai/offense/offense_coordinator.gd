# Runs an entire all-AI offensive play from any Play resource (7v7 or 11v11)
# without assuming team size (issue #24, docs/gdd/07). A headless 2D harness in
# field yards for unit tests and the sim (#26): it is not wired to the live Ball
# or MatchStateMachine yet (follow-up issue), so it keeps its own snap, status
# and ball carrier. Passes still follow the real rules: only from behind the
# line of scrimmage, on the arc PassSolver gives, and decided on arrival by
# CatchResolver.roll() (catch, incomplete or interception), so a sim's
# completion rate matches the live game's. Touchdowns here are the harness's
# own end condition; in the live game the rules (#22) score.
class_name OffenseCoordinator
extends RefCounted

enum PlayStatus {
	PRE_SNAP,
	IN_PROGRESS,
	HANDOFF_RUNNING,
	PASS_IN_FLIGHT,
	PASS_CAUGHT,
	QB_SCRAMBLING,
	THROW_AWAY,
	TOUCHDOWN,
	INCOMPLETE,
	INTERCEPTED,
}

## Statuses that end the play.
const TERMINAL := [PlayStatus.THROW_AWAY, PlayStatus.TOUCHDOWN, PlayStatus.INCOMPLETE,
	PlayStatus.INTERCEPTED]
const DEFAULT_PASS_TUNING := preload("res://data/rules/pass_tuning.tres")
const DEFAULT_BALL_TUNING := preload("res://data/rules/ball_tuning.tres")

var play: Play
var arena: ArenaData
var tuning: OffenseAITuning
var pass_tuning: PassTuning = DEFAULT_PASS_TUNING
var ball_tuning: BallTuning = DEFAULT_BALL_TUNING
var los_yd: float = 0.0
var attack_dir: int = 1
var ball_x_yd: float = 0.0
var rng := RandomNumberGenerator.new()

var status: PlayStatus = PlayStatus.PRE_SNAP
var brains: Dictionary[StringName, PlayerBrain] = {}
var qb: QBAI = null
var ball_carrier_role: StringName = &""
var ball_in_flight: bool = false
var ball_landing_yd: Vector2 = Vector2.ZERO
var ball_target_role: StringName = &""
var ball_flight_remaining_s: float = 0.0
var elapsed_s: float = 0.0
## Which defender (index into the step's defender_positions) intercepted, or -1.
var intercepted_by_index: int = -1
var _ctx := OffenseContext.new()

## Total distance moved per role since the snap, to detect stuck players.
var distance_moved_yd: Dictionary[StringName, float] = {}


func setup(p_play: Play, p_arena: ArenaData, p_tuning: OffenseAITuning,
		p_los_yd: float = 10.0, p_attack_dir: int = 1, p_ball_x_yd: float = 0.0,
		seed_value: int = 1, ratings: Dictionary = {}) -> bool:
	if p_play == null or p_arena == null or p_tuning == null:
		return false
	if not p_play.validate().is_empty() or not p_arena.validate().is_empty() or not p_tuning.validate().is_empty():
		return false
	play = p_play
	arena = p_arena
	tuning = p_tuning
	los_yd = p_los_yd
	attack_dir = p_attack_dir
	ball_x_yd = p_ball_x_yd
	rng.seed = seed_value
	brains.clear()
	distance_moved_yd.clear()
	qb = null
	ball_carrier_role = &""
	ball_in_flight = false
	ball_landing_yd = Vector2.ZERO
	ball_target_role = &""
	ball_flight_remaining_s = 0.0
	elapsed_s = 0.0
	intercepted_by_index = -1
	status = PlayStatus.PRE_SNAP

	# Find carrier role if this play has a CARRY assignment (run play).
	var carry_role := &""
	for a: PlayAssignment in play.assignments:
		if a.kind == PlayAssignment.Kind.CARRY:
			carry_role = a.role
			break

	for slot: FormationSlot in play.formation.slots:
		var a := play.assignment_for(slot.role)
		var start_pos := Formation.to_field(slot.offset_yd, los_yd, attack_dir, ball_x_yd)
		var field_waypoints := PackedVector2Array()
		for pt: Vector2 in play.waypoints_in_formation_space(slot.role):
			field_waypoints.append(Formation.to_field(pt, los_yd, attack_dir, ball_x_yd))
		var brain: PlayerBrain
		match a.kind:
			PlayAssignment.Kind.QB_DROP:
				var q := QBAI.new()
				q.drop_waypoints_yd = field_waypoints
				q.read_order = play.read_order.duplicate()
				q.handoff_role = carry_role
				qb = q
				ball_carrier_role = slot.role
				brain = q
			PlayAssignment.Kind.ROUTE:
				var r := ReceiverAI.new()
				r.waypoints_yd = field_waypoints
				brain = r
			PlayAssignment.Kind.CARRY:
				var c := CarrierAI.new()
				c.waypoints_yd = field_waypoints
				brain = c
			_:
				brain = BlockerAI.new()
		brain.role = slot.role
		brain.position_yd = start_pos
		# Ratings: per-role override (player data, #8) or the tuning defaults.
		var r: Dictionary = ratings.get(slot.role, {})
		brain.speed_yd_s = float(r.get("speed_yd_s", tuning.default_player_speed_yd_s))
		brain.awareness = float(r.get("awareness", tuning.default_awareness))
		brain.catching = float(r.get("catching", tuning.default_catching))
		brains[slot.role] = brain
		distance_moved_yd[slot.role] = 0.0
	return true


func snap() -> void:
	if status != PlayStatus.PRE_SNAP:
		return
	status = PlayStatus.IN_PROGRESS
	for role: StringName in brains:
		brains[role].state = PlayerBrain.State.ASSIGNMENT


func step(delta: float, defender_positions: Array[Vector2] = []) -> PlayStatus:
	if status == PlayStatus.PRE_SNAP or status in TERMINAL:
		return status
	elapsed_s += delta

	var ctx := _build_context(defender_positions)
	# A pass thrown this step starts counting down next step, so the harness
	# flight lasts PassSolver's flight_time.
	var was_in_flight := ball_in_flight
	for role: StringName in brains:
		var brain := brains[role]
		var prev_pos := brain.position_yd
		if brain is QBAI:
			var prev_dec := (brain as QBAI).last_decision
			var dec := (brain as QBAI).step_qb(delta, ctx, tuning)
			if dec != prev_dec:
				_handle_qb_decision(brain as QBAI, dec, ctx)
		elif brain is ReceiverAI:
			(brain as ReceiverAI).step_receiver(delta, ctx, tuning)
		elif brain is CarrierAI:
			(brain as CarrierAI).step_carrier(delta, ctx, tuning)
		elif brain is BlockerAI:
			(brain as BlockerAI).step_blocker(delta, ctx, tuning)
		distance_moved_yd[role] = float(distance_moved_yd[role]) + prev_pos.distance_to(brain.position_yd)

	# The pass arrives after everyone has moved this step: whoever is there now
	# contests it.
	if ball_in_flight and was_in_flight:
		ball_flight_remaining_s -= delta
		if ball_flight_remaining_s <= 0.0:
			_resolve_arrival(defender_positions)
			return status

	# Check touchdown if the carrier crossed the opponent's goal line.
	if ball_carrier_role != &"" and brains.has(ball_carrier_role):
		var cy := brains[ball_carrier_role].position_yd.y
		if (attack_dir == 1 and cy >= arena.field_length_yd) or (attack_dir == -1 and cy <= 0.0):
			status = PlayStatus.TOUCHDOWN
			for role: StringName in brains:
				brains[role].state = PlayerBrain.State.CELEBRATE
	return status


## True if any active route/carry/dropback player moved less than min_move_yd.
func has_stuck_mover(min_move_yd: float = 0.5) -> bool:
	for a: PlayAssignment in play.assignments:
		if a.kind in PlayAssignment.WAYPOINT_KINDS:
			if float(distance_moved_yd.get(a.role, 0.0)) < min_move_yd:
				return true
	return false


func _handle_qb_decision(q: QBAI, dec: QBAI.Decision, ctx: OffenseContext) -> void:
	match dec:
		QBAI.Decision.HANDOFF:
			ball_carrier_role = q.target_role
			status = PlayStatus.HANDOFF_RUNNING
		QBAI.Decision.THROW:
			# Same rules as Ball.throw_to_slot(): behind the line, and the pass
			# physics must reach. Otherwise the QB keeps reading.
			var solution := ctx.solve_throw(q.position_yd, q.target_role, q.throw_is_lob)
			if not ctx.is_behind_line(q.position_yd) or not solution.valid:
				q.cancel_throw()
				return
			ball_carrier_role = &""
			ball_in_flight = true
			ball_target_role = q.target_role
			ball_flight_remaining_s = solution.flight_time
			ball_landing_yd = Vector2(solution.target.x, solution.target.z) / ArenaData.YARDS_TO_METERS
			status = PlayStatus.PASS_IN_FLIGHT
		QBAI.Decision.SCRAMBLE:
			ball_carrier_role = q.role
			status = PlayStatus.QB_SCRAMBLING
		QBAI.Decision.THROW_AWAY:
			ball_carrier_role = &""
			ball_in_flight = false
			status = PlayStatus.THROW_AWAY


## Who gets the pass where it lands: the nearest offensive player and the
## nearest defender within the catch radius contest it with CatchResolver.roll().
func _resolve_arrival(defender_positions: Array[Vector2]) -> void:
	ball_in_flight = false
	var radius_yd := ball_tuning.catch_radius_m / ArenaData.YARDS_TO_METERS
	var receiver_role := &""
	var best_r := INF
	for role: StringName in brains:
		if brains[role] == qb:
			continue
		var d := brains[role].position_yd.distance_to(ball_landing_yd)
		if d <= radius_yd and d < best_r:
			best_r = d
			receiver_role = role
	var defender := -1
	var best_d := INF
	for i in defender_positions.size():
		var d := defender_positions[i].distance_to(ball_landing_yd)
		if d <= radius_yd and d < best_d:
			best_d = d
			defender = i
	var result := CatchResolver.roll(
		brains[receiver_role].catching if receiver_role != &"" else -1.0,
		tuning.default_defender_catching if defender >= 0 else -1.0, ball_tuning, rng)
	match result:
		CatchResolver.Result.CATCH:
			ball_carrier_role = receiver_role
			status = PlayStatus.PASS_CAUGHT
		CatchResolver.Result.INTERCEPTION:
			ball_carrier_role = &""
			intercepted_by_index = defender
			status = PlayStatus.INTERCEPTED
		_:
			ball_carrier_role = &""
			status = PlayStatus.INCOMPLETE


func _build_context(defender_positions: Array[Vector2]) -> OffenseContext:
	var ctx := _ctx
	ctx.pass_tuning = pass_tuning
	ctx.ball_tuning = ball_tuning
	ctx.los_yd = los_yd
	ctx.attack_dir = attack_dir
	ctx.ball_x_yd = ball_x_yd
	ctx.field_length_yd = arena.field_length_yd
	ctx.end_zone_depth_yd = arena.end_zone_depth_yd
	ctx.half_width_yd = arena.field_width_yd / 2.0 + arena.apron_yd
	ctx.elapsed_s = elapsed_s
	ctx.ball_in_flight = ball_in_flight
	ctx.ball_landing_yd = ball_landing_yd
	ctx.ball_target_role = ball_target_role
	ctx.ball_carrier_role = ball_carrier_role
	ctx.qb_position_yd = qb.position_yd if qb != null else Vector2(ball_x_yd, los_yd)
	ctx.defender_positions = defender_positions
	ctx.rng = rng
	ctx.offense_positions.clear()
	ctx.offense_velocities.clear()
	for role: StringName in brains:
		ctx.offense_positions[role] = brains[role].position_yd
		ctx.offense_velocities[role] = brains[role].velocity_yd
	return ctx
