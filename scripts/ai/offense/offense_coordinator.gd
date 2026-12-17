# Runs an entire all-AI offensive play from any Play resource (7v7 or 11v11)
# without assuming team size (issues #24, #72, docs/gdd/07). The brains work in
# 2D field yards. The football is a BallPort:
# - HarnessBall (the default): headless bookkeeping for unit tests and the sim
#   (#26), with the same pass rules, PassSolver arcs and CatchResolver math as
#   the live Ball.
# - LiveBallPort: the real Ball, driven by AIOffenseDriver in a match. Throws go
#   through Ball.throw_to_slot(), outcomes come from Ball's signals, and the
#   play ends when the match leaves LIVE (end_play()).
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
	## A lateral changed the carrier (live Ball).
	LATERAL_RUNNING,
	## The ball is on the ground (live Ball).
	LOOSE_BALL,
	## The defense recovered a loose ball (live Ball).
	TURNOVER,
	## The match whistled the play dead (live: end_play()).
	WHISTLE,
}

## Statuses that end the play.
const TERMINAL := [PlayStatus.THROW_AWAY, PlayStatus.TOUCHDOWN, PlayStatus.INCOMPLETE,
	PlayStatus.INTERCEPTED, PlayStatus.TURNOVER, PlayStatus.WHISTLE]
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
var qb_throw_power := -1
## The role that takes the handoff on a run play, or &"" on a pass play.
var carry_role: StringName = &""
## Where the QB and the carrier meet for the handoff (field yards, #230).
var mesh_point_yd: Vector2 = Vector2.ZERO
## Set before setup(): a human plays the QB on pass plays (#28).
var human_qb := false
## The QB's 3 / 5 / 7-step drop depths and pace (issue #439).
var drop_tuning: QBDropTuning = preload("res://data/players/qb_drop_tuning.tres")
## Set before setup(): a run try, so the QB never throws (it scrambles instead).
var passes_disabled := false
## Set before setup(): a try or the last down, so the QB never throws it away (#234).
var must_complete := false
## True when the ball carrier is actively style-running, taunting, or in a style move (#481).
var carrier_is_styling: bool = false
## The football (HarnessBall unless set_port() gave another).
var port: BallPort = null
## Read-only copies of the port's state, refreshed every step (for the brains,
## the defense AI #25 and tests).
var ball_carrier_role: StringName = &""
var ball_in_flight: bool = false
var ball_landing_yd: Vector2 = Vector2.ZERO
var ball_time_left_s: float = 0.0
var ball_target_role: StringName = &""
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
	qb_throw_power = -1
	carry_role = &""
	elapsed_s = 0.0
	intercepted_by_index = -1
	status = PlayStatus.PRE_SNAP

	# Find carrier role if this play has a CARRY assignment (run play).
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
				if play.drop_steps > 0:
					# A 3 / 5 / 7-step drop (#439): its depth and pace come from the tuning.
					field_waypoints = PackedVector2Array()
					var depth := play.drop_depth_yd if play.drop_depth_yd > 0.0 else drop_tuning.depth_yd(play.drop_steps)
					for pt: Vector2 in play.drop_waypoints_in_formation_space(slot.role, depth):
						field_waypoints.append(Formation.to_field(pt, los_yd, attack_dir, ball_x_yd))
					q.drop_steps = play.drop_steps
					q.drop_speed_yd_s = drop_tuning.drop_speed_yd_s
				q.drop_waypoints_yd = field_waypoints
				q.read_order = play.read_order.duplicate()
				q.handoff_role = carry_role
				q.is_qb_run = play.is_qb_run
				q.human = human_qb
				qb = q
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
		if brain is QBAI:
			qb_throw_power = int(r.get("throw_power", -1))
		brain.speed_yd_s = float(r.get("speed_yd_s", tuning.default_player_speed_yd_s))
		brain.awareness = float(r.get("awareness", tuning.default_awareness))
		brain.catching = float(r.get("catching", tuning.default_catching))
		brains[slot.role] = brain
		distance_moved_yd[slot.role] = 0.0
	_plan_handoff_mesh()
	set_port(port if port != null else HarnessBall.new())
	return true


## Seconds the snap takes from the center to the QB (#739), 0 with no center.
func _snap_time_s() -> float:
	if qb == null or not brains.has(&"C"):
		return 0.0
	return SnapAirClips.snap_time_s(
			brains[&"C"].position_yd.distance_to(qb.position_yd) * ArenaData.YARDS_TO_METERS, ball_tuning)


## Run play: on a standard run the QB and carrier walk to a shared mesh point (#230).
## On a designed toss play (#384) the carrier swings wide immediately on snap and
## the QB pitches after toss_release_delay_s instead of meeting at a mesh point.
func _plan_handoff_mesh() -> void:
	if qb == null or carry_role == &"" or not brains.has(carry_role):
		return
	if play != null and play.is_option_play:
		qb.is_option_play = true
		qb.has_mesh = false
		var edge := qb.drop_waypoints_yd[qb.drop_waypoints_yd.size() - 1].x - qb.position_yd.x \
				if not qb.drop_waypoints_yd.is_empty() else 0.0
		if absf(edge) < 0.5:
			edge = brains[carry_role].position_yd.x - qb.position_yd.x
		qb.option_side = -1.0 if edge < 0.0 else 1.0
		var back := brains[carry_role] as CarrierAI
		if back != null:
			back.has_mesh = false
			back.pitch_trail = true
			back.pitch_side = qb.option_side
			back.pitch_width_yd = tuning.option_pitch_width_yd
			back.pitch_depth_yd = tuning.option_pitch_depth_yd
			back.pitch_speed_scale = tuning.option_back_speed_scale
		return
	if play != null and play.is_toss_play:
		qb.is_toss_play = true
		# The CPU counts the toss from the catch of the snap (#739).
		qb.toss_timer_s = -_snap_time_s()
		qb.has_mesh = false
		var toss_carrier := brains[carry_role] as CarrierAI
		if toss_carrier != null:
			toss_carrier.has_mesh = false
		return
	# The handoff waits until the QB has caught the snap (#739).
	qb.handoff_wait_s = _snap_time_s()
	mesh_point_yd = qb.position_yd.lerp(brains[carry_role].position_yd, tuning.handoff_mesh_share)
	qb.mesh_point_yd = mesh_point_yd
	qb.has_mesh = true
	var carrier := brains[carry_role] as CarrierAI
	if carrier != null:
		carrier.mesh_point_yd = mesh_point_yd
		carrier.has_mesh = true
		if not play.read_order.is_empty():
			qb.is_flea_flicker = true
			carrier.pitch_back_role = qb.role
			carrier.pitch_back_delay_s = tuning.toss_release_delay_s


## True on a run play from the snap until the QB has handed the ball off.
func handoff_pending() -> bool:
	# An option run (#477) has no handoff: the QB keeps the stick and decides.
	return carry_role != &"" and qb != null and status == PlayStatus.IN_PROGRESS \
			and ball_carrier_role == qb.role and not (play != null and play.is_option_play)


## Uses this football from now on, with the ball in the QB's hands.
func set_port(p_port: BallPort) -> void:
	port = p_port
	port.coord = self
	port.reset(qb.role if qb != null else &"")
	_pull_port()


## Live play: puts each brain where its body really is (field yards).
func sync_positions(positions_yd: Dictionary) -> void:
	for role: StringName in positions_yd:
		if brains.has(role):
			brains[role].position_yd = positions_yd[role]


## Live play: the match whistled the play dead. Every brain stops.
func end_play() -> void:
	if status == PlayStatus.PRE_SNAP or status in TERMINAL:
		return
	# What the ball did just before the whistle (a drop is INCOMPLETE) wins.
	_apply_outcomes()
	if status not in TERMINAL:
		status = PlayStatus.WHISTLE
	for role: StringName in brains:
		brains[role].velocity_yd = Vector2.ZERO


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
			var ca := brain as CarrierAI
			ca.step_carrier(delta, ctx, tuning)
			if ca.wants_pitch_back:
				ca.wants_pitch_back = false
				if port.toss_to(ca.pitch_back_role, ctx):
					status = PlayStatus.LATERAL_RUNNING
					_pull_port()
		elif brain is BlockerAI:
			(brain as BlockerAI).step_blocker(delta, ctx, tuning)
		distance_moved_yd[role] = float(distance_moved_yd[role]) + prev_pos.distance_to(brain.position_yd)

	port.step(delta, defender_positions)
	_apply_outcomes()
	return status


## True if any active route/carry/dropback player moved less than min_move_yd.
func has_stuck_mover(min_move_yd: float = 0.5) -> bool:
	for a: PlayAssignment in play.assignments:
		if a.kind in PlayAssignment.WAYPOINT_KINDS:
			# A QB who handed off a run play has done his job after a short walk to the mesh point (#382).
			if carry_role != &"" and qb != null and a.role == qb.role and not handoff_pending():
				continue
			if float(distance_moved_yd.get(a.role, 0.0)) < min_move_yd:
				return true
	return false


func _handle_qb_decision(q: QBAI, dec: QBAI.Decision, ctx: OffenseContext) -> void:
	match dec:
		QBAI.Decision.HANDOFF:
			port.hand_to(q.target_role)
			status = PlayStatus.HANDOFF_RUNNING
		QBAI.Decision.TOSS:
			if port.toss_to(q.target_role, ctx):
				status = PlayStatus.LATERAL_RUNNING
			else:
				port.hand_to(q.target_role)
				status = PlayStatus.HANDOFF_RUNNING
		QBAI.Decision.THROW:
			# The port applies the pass rules (behind the line, the pass physics
			# must reach). If it says no, the QB keeps reading.
			if not port.throw_to(q.target_role, q.throw_is_lob, ctx):
				q.cancel_throw()
				return
			status = PlayStatus.PASS_IN_FLIGHT
		QBAI.Decision.SCRAMBLE:
			port.hand_to(q.role)
			status = PlayStatus.QB_SCRAMBLING
		QBAI.Decision.THROW_AWAY:
			if not port.throw_away():
				q.cancel_throw()
				return
			status = PlayStatus.THROW_AWAY
	_pull_port()


## Turns what the ball did into the play status.
func _apply_outcomes() -> void:
	_pull_port()
	var outcome := port.take_outcome()
	while outcome != BallPort.Outcome.NONE and status not in TERMINAL:
		match outcome:
			BallPort.Outcome.CAUGHT:
				status = PlayStatus.PASS_CAUGHT
			BallPort.Outcome.INCOMPLETE:
				status = PlayStatus.INCOMPLETE
			BallPort.Outcome.INTERCEPTED:
				intercepted_by_index = port.intercepted_by_index
				status = PlayStatus.INTERCEPTED
			BallPort.Outcome.LATERALED:
				status = PlayStatus.LATERAL_RUNNING
			BallPort.Outcome.LOOSE:
				status = PlayStatus.LOOSE_BALL
			BallPort.Outcome.TURNOVER:
				status = PlayStatus.TURNOVER
			BallPort.Outcome.TOUCHDOWN:
				status = PlayStatus.TOUCHDOWN
				for role: StringName in brains:
					brains[role].state = PlayerBrain.State.CELEBRATE
			BallPort.Outcome.THROW_CANCELLED:
				if qb != null and qb.last_decision == QBAI.Decision.THROW:
					qb.cancel_throw()
				if status == PlayStatus.PASS_IN_FLIGHT:
					# A throw on the run that didn't come off: he is still scrambling.
					status = PlayStatus.QB_SCRAMBLING if qb != null \
							and qb.last_decision == QBAI.Decision.SCRAMBLE else PlayStatus.IN_PROGRESS
		outcome = port.take_outcome()


func _pull_port() -> void:
	port.refresh()
	ball_carrier_role = port.carrier_role
	ball_in_flight = port.in_flight
	ball_landing_yd = port.landing_yd
	ball_time_left_s = port.flight_left_s
	ball_target_role = port.target_role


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
	ctx.ball_time_left_s = ball_time_left_s
	ctx.ball_target_role = ball_target_role
	ctx.ball_carrier_role = ball_carrier_role
	ctx.qb_position_yd = qb.position_yd if qb != null else Vector2(ball_x_yd, los_yd)
	ctx.qb_role = qb.role if qb != null else &""
	ctx.qb_throw_power = port.throw_power()
	ctx.qb_scrambling = status == PlayStatus.QB_SCRAMBLING
	ctx.defender_positions = defender_positions
	ctx.rng = rng
	ctx.passes_disabled = passes_disabled or port.has_crossed_los()
	ctx.is_run_play = play != null and play.category == Play.Category.RUN
	ctx.carrier_is_styling = carrier_is_styling
	ctx.must_complete = must_complete
	ctx.claimed_rushers.clear()
	ctx.offense_positions.clear()
	ctx.offense_velocities.clear()
	for role: StringName in brains:
		ctx.offense_positions[role] = brains[role].position_yd
		ctx.offense_velocities[role] = brains[role].velocity_yd
	return ctx
