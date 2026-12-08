# Runs an entire all-AI offensive play from any Play resource (7v7 or 11v11)
# without assuming team size (issue #24, docs/gdd/07).
# Useful for live AI-controlled offenses, unit tests, and the headless sim (#26).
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
}

const DEFAULT_PASS_TUNING := preload("res://data/rules/pass_tuning.tres")

var play: Play
var arena: ArenaData
var tuning: OffenseAITuning
var pass_tuning: PassTuning = DEFAULT_PASS_TUNING
var los_yd: float = 10.0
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

## Total distance moved per role since the snap, to detect stuck players.
var distance_moved_yd: Dictionary[StringName, float] = {}


func setup(p_play: Play, p_arena: ArenaData, p_tuning: OffenseAITuning,
		p_los_yd: float = 10.0, p_attack_dir: int = 1, p_ball_x_yd: float = 0.0,
		seed_value: int = 1) -> bool:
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
		brain.speed_yd_s = tuning.default_player_speed_yd_s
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
	if status == PlayStatus.PRE_SNAP or status == PlayStatus.THROW_AWAY or status == PlayStatus.TOUCHDOWN:
		return status
	elapsed_s += delta
	var pass_speed_yd_s := pass_tuning.lob_speed / ArenaData.YARDS_TO_METERS if pass_tuning != null else tuning.default_player_speed_yd_s

	# Resolve ball flight arrival if a pass is in the air.
	if ball_in_flight:
		ball_flight_remaining_s -= delta
		if ball_flight_remaining_s <= 0.0:
			ball_in_flight = false
			ball_carrier_role = ball_target_role
			status = PlayStatus.PASS_CAUGHT

	var ctx := _build_context(defender_positions)
	for role: StringName in brains:
		var brain := brains[role]
		var prev_pos := brain.position_yd
		if brain is QBAI:
			var prev_dec := (brain as QBAI).last_decision
			var dec := (brain as QBAI).step_qb(delta, ctx, tuning)
			if dec != prev_dec:
				_handle_qb_decision(brain as QBAI, dec, pass_speed_yd_s)
		elif brain is ReceiverAI:
			(brain as ReceiverAI).step_receiver(delta, ctx, tuning)
		elif brain is CarrierAI:
			(brain as CarrierAI).step_carrier(delta, ctx, tuning)
		elif brain is BlockerAI:
			(brain as BlockerAI).step_blocker(delta, ctx, tuning)
		distance_moved_yd[role] = float(distance_moved_yd[role]) + prev_pos.distance_to(brain.position_yd)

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


func _handle_qb_decision(q: QBAI, dec: QBAI.Decision, pass_speed_yd_s: float) -> void:
	match dec:
		QBAI.Decision.HANDOFF:
			ball_carrier_role = q.target_role
			status = PlayStatus.HANDOFF_RUNNING
		QBAI.Decision.THROW:
			ball_carrier_role = &""
			ball_in_flight = true
			ball_target_role = q.target_role
			var rec := brains[q.target_role]
			var dist := q.position_yd.distance_to(rec.position_yd)
			ball_flight_remaining_s = maxf(dist / maxf(pass_speed_yd_s, 1.0), 0.1)
			ball_landing_yd = rec.position_yd + rec.velocity_yd * ball_flight_remaining_s
			ball_landing_yd.x = clampf(ball_landing_yd.x, -arena.field_width_yd / 2.0 - arena.apron_yd, arena.field_width_yd / 2.0 + arena.apron_yd)
			status = PlayStatus.PASS_IN_FLIGHT
		QBAI.Decision.SCRAMBLE:
			ball_carrier_role = q.role
			status = PlayStatus.QB_SCRAMBLING
		QBAI.Decision.THROW_AWAY:
			ball_carrier_role = &""
			ball_in_flight = false
			status = PlayStatus.THROW_AWAY


func _build_context(defender_positions: Array[Vector2]) -> OffenseContext:
	var ctx := OffenseContext.new()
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
	for role: StringName in brains:
		ctx.offense_positions[role] = brains[role].position_yd
	return ctx
