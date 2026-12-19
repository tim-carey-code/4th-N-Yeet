# Drives one AI defense in a live match (issue #91, docs/gdd/07): the defense
# twin of AIOffenseDriver (#72). The match scene (#28) calls setup() on the
# driver of the team without the ball before each snap, with the offense's
# bodies and play (human or AI offense alike). It follows Events.match_phase_changed:
# - PRE_SNAP: builds the defense play's brains (DefenseCoordinator, #25), puts
#   them where the real bodies stand, and pairs man coverage with the offense.
# - LIVE: snaps. Every physics frame the brains read the live offense through an
#   OffenseView (body positions and velocities, Ball.holder, the pass in the air
#   and where it comes down), step, and each brain's run direction goes to its
#   PlayerController.move_command. Tackle attempts go to the live Tackle node,
#   which blows the whistle on a down (Events.match_play_ended).
# - Anything else (WHISTLE, quarter ends): everyone stops.
# Human-controlled defenders are left alone: never steered, never auto-tackled.
# While the ball is loose or the other team holds it (fumble, takeaway, lateral
# pickup) TurnoverScramble runs the bodies: chase the ball, pursue and tackle the
# new carrier, or run the return with blockers (#229). An AI wall pin is a follow-up.
class_name AIDefenseDriver
extends Node

## Visual-only notification when a defender bites on a QB pump fake (#754).
signal defender_bit_pump_fake(defender: PlayerController, duration_s: float)

const EventsBus := preload("res://scripts/autoload/events.gd")
const CONTACT_GATE_TUNING := "res://data/match/contact_gate_tuning.tres"

## The bus to listen on. Null means the Events autoload. Set before entering the tree.
var events: EventsBus = null
var ball: Ball
var play: Play
var arena: ArenaData
var tuning: DefenseAITuning
## This defense's players by role. Each has a BallCatcher child.
var players: Dictionary[StringName, PlayerController] = {}
## The offense's players by role, and the play they run (for who can catch).
var offense_players: Dictionary[StringName, PlayerController] = {}
var offense_play: Play
## The AI offense, when it is one: its QB scramble status is read from it.
var offense_driver: AIOffenseDriver = null
## The live tackle resolver; null means tackles are never attempted.
var tackle: Tackle = null
var team: int = 1
var los_yd: float = 0.0
## The way the offense attacks (+1 toward the away goal line).
var offense_attack_dir: int = 1
var ball_x_yd: float = 0.0
var seed_value: int = 1
## Ratings per role for DefenseCoordinator.setup() (player data, #8).
var ratings: Dictionary = {}

var active: bool = false
var coordinator: DefenseCoordinator = null
var view := OffenseView.new()

var _connected_bus: EventsBus = null
var _watched_ball: Ball = null
var _watched_tackle: Tackle = null
var _target_role: StringName = &""
## True from the snap until the play is whistled.
var _live := false
var _scramble := TurnoverScramble.new()
var _resolving_direct_tackle := false
var _lunge_connected: Dictionary = {}
var _lunge_attempts: Dictionary = {}
## Press jams at the snap (man defenders lined up on a receiver).
var press := PressJam.new()


## Sets the next defensive play and makes this driver active. Call before PRE_SNAP.
func setup(p_play: Play, p_arena: ArenaData, p_tuning: DefenseAITuning, p_ball: Ball,
		p_players: Dictionary[StringName, PlayerController],
		p_offense_players: Dictionary[StringName, PlayerController], p_offense_play: Play,
		p_team: int, p_los_yd: float, p_offense_attack_dir: int, p_tackle: Tackle,
		p_ball_x_yd: float = 0.0, p_seed: int = 1, p_offense_driver: AIOffenseDriver = null) -> bool:
	if p_play == null or p_play.is_offense():
		push_error("AIDefenseDriver: needs a defensive play")
		deactivate()
		return false
	_disconnect_lunge_signals()
	_lunge_attempts.clear()
	play = p_play
	arena = p_arena
	tuning = p_tuning
	players = p_players
	offense_players = p_offense_players
	offense_play = p_offense_play
	team = p_team
	los_yd = p_los_yd
	offense_attack_dir = p_offense_attack_dir
	_watch_tackle(p_tackle)
	ball_x_yd = p_ball_x_yd
	seed_value = p_seed
	offense_driver = p_offense_driver
	_watch(p_ball)
	active = true
	return true


static func _defense_ratings(pd: PlayerData) -> Dictionary:
	return {
		"tackling": float(pd.tackling),
		"hit_power": float(pd.hit_power),
		"mass_kg": pd.mass_kg(),
	}


## This team has the ball now: stop and drop the play.
func deactivate() -> void:
	active = false
	_live = false
	_disconnect_lunge_signals()
	_lunge_attempts.clear()
	_stop_bodies()
	coordinator = null


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	_scramble.prepare(null)
	_disconnect_lunge_signals()
	_lunge_attempts.clear()
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	_watch(null)
	_watch_tackle(null)


func _physics_process(delta: float) -> void:
	step(delta)


## Builds the defense's brains on the bodies and pairs man coverage. Returns
## false on bad data or a missing player. Called on PRE_SNAP; tests may call it.
func prepare() -> bool:
	coordinator = null
	_live = false
	_target_role = &""
	_lunge_attempts.clear()
	if _watched_tackle != tackle:
		_watch_tackle(tackle)
	if play == null or arena == null or tuning == null:
		return false
	_scramble.prepare(ball)
	for slot: FormationSlot in play.formation.slots:
		if not players.has(slot.role) or not is_instance_valid(players[slot.role]):
			push_error("AIDefenseDriver: no player for role %s" % slot.role)
			return false
	var coord := DefenseCoordinator.new()
	if not coord.setup(play, arena, tuning, los_yd, offense_attack_dir, ball_x_yd, seed_value,
			AIOffenseDriver.build_role_ratings(players, ratings, _defense_ratings)):
		push_error("AIDefenseDriver: invalid defense play or tuning")
		return false
	coord.tackle_resolver = _resolve_tackle
	coord.strip_resolver = _resolve_strip
	coord.contact_gate = ContactGate.new(load(CONTACT_GATE_TUNING) as ContactGateTuning)
	coordinator = coord
	_sync_brains()
	coord.match_up_view(_fill_view())
	_plan_press()
	return true


## One frame of live play: read the bodies, think, steer.
func step(delta: float) -> void:
	if not active or coordinator == null or not _live:
		return
	if coordinator.status != DefenseCoordinator.Status.LIVE:
		_stop_bodies()
		return
	if _scramble.is_active(ball):
		_run_scramble(delta)
		return
	press.step(delta)
	_sync_brains()
	coordinator.step_view(delta, _fill_view())
	if coordinator.status != DefenseCoordinator.Status.LIVE:
		_stop_bodies()
		return
	for b in coordinator.brains:
		var body: PlayerController = players.get(b.role)
		if body == null or not is_instance_valid(body):
			continue
		# Slower starts for the CPU chasers only (#711); the human's own body keeps his.
		# A pursuer closing on the carrier cuts quicker (defender IQ).
		var accel := tuning.chaser_accel_scale
		if wants_pursuit_turbo(b, view, tuning):
			accel = maxf(accel, tuning.pursuit_accel_scale)
		set_chaser_accel(body, 1.0 if body.human_controlled else accel)
		if body.human_controlled:
			continue
		if body.is_in_tackle_lunge():
			body.swat_command = false
			body.turbo_command = false
			continue
		if press.holds_defender(body):
			continue
		var amount := b.velocity_yd.length() / b.speed_yd_s if b.speed_yd_s > 0.0 else 0.0
		var dir := b.velocity_yd.normalized() * minf(amount, 1.0)
		body.move_command = LiveBallPort.yd_dir_to_world(dir)
		body.swat_command = _wants_swat(b, body)
		body.turbo_command = wants_pursuit_turbo(b, view, tuning)


## True when a pursuer should turbo (defender IQ): he is chasing the carrier and
## the carrier is within pursuit_turbo_range_yd (times iq_level). The human
## carrier turbos too, so without it one cut past a defender is a touchdown.
static func wants_pursuit_turbo(brain: DefenderAI, offense: OffenseView, t: DefenseAITuning) -> bool:
	if t == null or t.iq_level <= 0.0 or t.pursuit_turbo_range_yd <= 0.0:
		return false
	if brain.state != PlayerBrain.State.PURSUE or offense.carrier_role == &"":
		return false
	var at: Variant = offense.positions.get(offense.carrier_role)
	if at == null:
		return false
	return brain.position_yd.distance_to(at) <= t.pursuit_turbo_range_yd * t.iq_level


## True while the carrier's juke, spin or wall jump can make a tackler whiff: the
## move itself, a juke's freeze window, the move's evade frames, or the first
## wall_jump_iframe_s after a wall jump.
static func carrier_is_shaking(carrier_body: PlayerController, wall_jump_iframe_s := 0.0) -> bool:
	if carrier_body == null:
		return false
	if wall_jump_iframe_s > 0.0 and carrier_body.seconds_since_wall_jump() < wall_jump_iframe_s:
		return true
	var moves := carrier_body.carrier_moves
	if moves == null:
		return false
	var move := moves.evading_move()
	return move == CarrierMoves.State.JUKE or move == CarrierMoves.State.SPIN


## The early QB run read (defender IQ): a QB with the ball inside qb_run_read_yd
## (times iq_level) of the line, running at it at qb_run_read_speed_yd_s or more,
## is treated as a scramble, so the coverage peels off before he is past them.
static func qb_run_read(qb_y: float, qb_vel_y: float, line_yd: float, attack_dir: int,
		t: DefenseAITuning) -> bool:
	if t == null or t.iq_level <= 0.0 or t.qb_run_read_yd <= 0.0:
		return false
	var depth := (qb_y - line_yd) * attack_dir
	return depth > -t.qb_run_read_yd * t.iq_level and qb_vel_y * attack_dir >= t.qb_run_read_speed_yd_s


## True when an AI defender reacting to an incoming pass is within swat range
## during the final swat_lead_s of flight (#417).
func _wants_swat(brain: DefenderAI, body: PlayerController) -> bool:
	if brain.state != PlayerBrain.State.REACT_TO_BALL or tuning.swat_lead_s <= 0.0:
		return false
	if ball == null or not is_instance_valid(ball) or not ball.is_in_flight() or ball.holding_team() == team:
		return false
	var time_left := ball.flight_time_left()
	if time_left <= 0.0 or time_left > tuning.swat_lead_s:
		return false
	if body.defense_tuning == null:
		return false
	var at := ball.position_in(time_left)
	return Vector2(at.x - body.global_position.x, at.z - body.global_position.z).length() <= body.defense_tuning.swat_range_m


## The live offense, as the defense brains see it.
func _fill_view() -> OffenseView:
	view.set_roles_from_play(offense_play)
	view.positions.clear()
	view.velocities.clear()
	for role: StringName in offense_players:
		var body := offense_players[role]
		if not is_instance_valid(body):
			continue
		view.positions[role] = LiveBallPort.world_to_yd(body.global_position, arena)
		var v := body.velocity / ArenaData.YARDS_TO_METERS
		view.velocities[role] = Vector2(-v.x, v.z)
	view.carrier_role = &""
	view.ball_in_flight = false
	view.ball_target_role = &""
	view.qb_scrambling = false
	view.carrier_turbo = 1.0
	view.carrier_taunting = false
	view.carrier_styling = false
	view.carrier_shaking = false
	if ball == null or not is_instance_valid(ball):
		return view
	if ball.state == Ball.State.HELD:
		view.carrier_role = _offense_role_of(ball.holder)
	elif ball.is_in_flight() and ball.holding_team() != team:
		view.ball_in_flight = true
		view.ball_landing_yd = LiveBallPort.world_to_yd(ball.position_in(ball.flight_time_left()), arena)
		if ball.state == Ball.State.IN_FLIGHT:
			view.ball_target_role = _target_role
	if view.carrier_role != &"":
		var carrier_body: PlayerController = offense_players.get(view.carrier_role)
		if carrier_body != null and is_instance_valid(carrier_body):
			view.carrier_turbo = Tackle.carrier_turbo(carrier_body)
			view.carrier_taunting = Tackle.carrier_is_taunting(carrier_body)
			view.carrier_styling = Tackle.carrier_is_styling(carrier_body)
			var iframe_s := tackle.tuning.wall_jump_iframe_s if tackle != null and tackle.tuning != null else 0.0
			view.carrier_shaking = carrier_is_shaking(carrier_body, iframe_s)
	if view.carrier_role != &"" and view.carrier_role == view.qb_role:
		var oc := offense_driver.coordinator if offense_driver != null and offense_driver.active else null
		var qb_body: PlayerController = offense_players.get(view.qb_role)
		var human_qb := (qb_body != null and is_instance_valid(qb_body) and qb_body.human_controlled) \
				or (oc != null and oc.qb != null and oc.qb.human)
		var qb_at: Vector2 = view.positions.get(view.qb_role, Vector2(0.0, los_yd))
		var qb_vel: Vector2 = view.velocities.get(view.qb_role, Vector2.ZERO)
		var early := qb_run_read(qb_at.y, qb_vel.y, los_yd, offense_attack_dir, tuning)
		if oc != null and not human_qb:
			view.qb_scrambling = oc.status == OffenseCoordinator.PlayStatus.QB_SCRAMBLING or early
		else:
			# A human QB: scrambling once he crosses this play's line of
			# scrimmage (our own los_yd, not the Ball's, which only the AI
			# offense sets). GUESS, GDD silent: a human QB rolling out behind
			# the line never counts as scrambling (issue #91 for the designer).
			var qb_y: float = view.positions.get(view.qb_role, Vector2(0.0, los_yd)).y
			view.qb_scrambling = (qb_y - los_yd) * offense_attack_dir > 0.0 or early
	return view


## Where a CPU tackle lunge aims: at the carrier's spot lunge_lead_max_s x
## iq_level seconds ahead of his run at most (the lunge's travel time), so a
## smart defender meets a crossing carrier instead of diving at his heels. Pure.
static func cpu_lunge_aim(tackler_pos: Vector3, carrier_pos: Vector3, carrier_velocity: Vector3,
		lunge_speed_mps: float, t: DefenseAITuning) -> Vector3:
	var to := Vector3(carrier_pos.x - tackler_pos.x, 0.0, carrier_pos.z - tackler_pos.z)
	if t == null or t.lunge_lead_max_s <= 0.0 or t.iq_level <= 0.0:
		return to
	var lead := PlayerController.lunge_aim_dir(tackler_pos, carrier_pos, carrier_velocity,
			lunge_speed_mps, t.lunge_lead_max_s * t.iq_level)
	return lead if lead != Vector3.ZERO else to


func _resolve_tackle(role: StringName, carrier: TackleParticipant, tackler: TackleParticipant,
		attempt: Tackle.Attempt) -> Tackle.Outcome:
	if tackle == null:
		return Tackle.Outcome.NONE
	if _watched_tackle != tackle:
		_watch_tackle(tackle)
	var tackler_body: PlayerController = players.get(role)
	var carrier_body: PlayerController = offense_players.get(view.carrier_role)
	if tackler_body == null or carrier_body == null:
		return Tackle.Outcome.NONE
	var nearby := Tackle.count_nearby_defenders(carrier_body, tackler_body, players.values(),
			tackle.tuning.gang_tackle_radius_m) if tackle.tuning != null else 0
	if tackler_body.human_controlled:
		if not tackler_body.is_on_floor():
			return Tackle.Outcome.NONE
		if tackler_body.wall_moves != null and tackler_body.wall_moves.state != WallMoves.State.NONE:
			return Tackle.Outcome.NONE
		var d := Vector2(tackler_body.global_position.x - carrier_body.global_position.x,
				tackler_body.global_position.z - carrier_body.global_position.z).length()
		if d > tuning.human_overlap_yd * ArenaData.YARDS_TO_METERS:
			return Tackle.Outcome.NONE
		tackler.speed_mps = Vector2(tackler_body.velocity.x, tackler_body.velocity.z).length()
		_resolving_direct_tackle = true
		var human_outcome := tackle.attempt_tackle(carrier_body, carrier, tackler_body, tackler, Tackle.Attempt.WRAP, nearby)
		_resolving_direct_tackle = false
		return human_outcome
	if tackler_body.is_in_tackle_lunge() or tackler_body.is_lunge_recovering():
		return Tackle.Outcome.NONE
	if tackle.tuning != null and tackle.tuning.lunge_active_s > 0.0 and tackle.tuning.lunge_speed_mps > 0.0:
		var to_carrier := Vector3(carrier_body.global_position.x - tackler_body.global_position.x,
				0.0, carrier_body.global_position.z - tackler_body.global_position.z)
		var dist_yd := to_carrier.length() / ArenaData.YARDS_TO_METERS
		var wants_lunge := attempt == Tackle.Attempt.DIVE \
				or (tuning != null and dist_yd > tuning.wrap_range_yd)
		if wants_lunge:
			if tackle.blocking != null and tackle.blocking.blocks_tackle(tackler_body, carrier_body):
				return Tackle.Outcome.NONE
			if tackle.is_hurdled(tackler_body):
				return Tackle.Outcome.NONE
			_ensure_lunge_miss_connected(tackler_body)
			var aim := cpu_lunge_aim(tackler_body.global_position, carrier_body.global_position,
					carrier_body.velocity, tackle.tuning.lunge_speed_mps, tuning)
			if tackler_body.start_tackle_lunge(aim, carrier_body, tackle, tuning, attempt, nearby):
				_lunge_attempts[tackler_body.get_instance_id()] = attempt
			return Tackle.Outcome.NONE
	_resolving_direct_tackle = true
	var outcome := tackle.attempt_tackle(carrier_body, carrier, tackler_body, tackler, attempt, nearby)
	_resolving_direct_tackle = false
	return outcome


## A defender's strip (#464) on the live Tackle node. Humans are never auto-stripped for.
func _resolve_strip(role: StringName, carrier: TackleParticipant, tackler: TackleParticipant) -> Tackle.Outcome:
	if tackle == null:
		return Tackle.Outcome.NONE
	var tackler_body: PlayerController = players.get(role)
	var carrier_body: PlayerController = offense_players.get(view.carrier_role)
	if tackler_body == null or carrier_body == null or tackler_body.human_controlled:
		return Tackle.Outcome.NONE
	return tackle.attempt_strip(carrier_body, carrier, tackler_body, tackler)


## Puts each brain where its body really is.
func _sync_brains() -> void:
	for b in coordinator.brains:
		var body: PlayerController = players.get(b.role)
		if body != null and is_instance_valid(body):
			b.position_yd = LiveBallPort.world_to_yd(body.global_position, arena)
			b.body_velocity_yd = Vector2(-body.velocity.x, body.velocity.z) / ArenaData.YARDS_TO_METERS
			b.has_body_velocity = true


## The offense role holding the ball, or empty.
func _offense_role_of(holder: Node) -> StringName:
	if holder == null or not is_instance_valid(holder):
		return &""
	for role: StringName in offense_players:
		var body := offense_players[role]
		if holder == body or holder.get_parent() == body:
			return role
	return &""


## A fumble or a takeaway (#229): see TurnoverScramble.
func _run_scramble(delta: float) -> void:
	var mine: Array[PlayerController] = []
	for role: StringName in players:
		var body: PlayerController = players[role]
		if is_instance_valid(body):
			# A loose ball is a race anyone can win: everyone gets his own acceleration back.
			set_chaser_accel(body, 1.0)
			if not body.human_controlled:
				body.swat_command = false
			mine.append(body)
	_scramble.step(delta, ball, mine, team, TurnoverScramble.bodies_in_tree(get_tree(), team, true),
			tuning, tackle)


func _watch(p_ball: Ball) -> void:
	if _watched_ball != null and is_instance_valid(_watched_ball) \
			and _watched_ball.thrown.is_connected(_on_thrown):
		_watched_ball.thrown.disconnect(_on_thrown)
		_watched_ball.pump_faked.disconnect(_on_pump_faked)
	ball = p_ball
	_watched_ball = p_ball
	if p_ball != null:
		p_ball.thrown.connect(_on_thrown)
		p_ball.pump_faked.connect(_on_pump_faked)


func _watch_tackle(p_tackle: Tackle) -> void:
	if _watched_tackle != null and is_instance_valid(_watched_tackle) \
			and _watched_tackle.tackle_resolved.is_connected(_on_tackle_resolved):
		_watched_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
	tackle = p_tackle
	_watched_tackle = p_tackle
	if p_tackle != null and not p_tackle.tackle_resolved.is_connected(_on_tackle_resolved):
		p_tackle.tackle_resolved.connect(_on_tackle_resolved)


func _defense_role_of(body: Node) -> StringName:
	if body == null or not is_instance_valid(body):
		return &""
	for role: StringName in players:
		if players[role] == body:
			return role
	return &""


func _brain_for(role: StringName) -> DefenderAI:
	if coordinator == null:
		return null
	for b in coordinator.brains:
		if b.role == role:
			return b
	return null


func _ensure_lunge_miss_connected(body: PlayerController) -> void:
	var id := body.get_instance_id()
	if _lunge_connected.has(id):
		return
	var cb := _on_tackle_lunge_missed.bind(body)
	if not body.tackle_lunge_missed.is_connected(cb):
		body.tackle_lunge_missed.connect(cb)
	_lunge_connected[id] = [body, cb]


func _disconnect_lunge_signals() -> void:
	for id: int in _lunge_connected:
		var entry: Array = _lunge_connected[id]
		var body: PlayerController = entry[0]
		var cb: Callable = entry[1]
		if is_instance_valid(body) and body.tackle_lunge_missed.is_connected(cb):
			body.tackle_lunge_missed.disconnect(cb)
	_lunge_connected.clear()


func _on_tackle_lunge_missed(attempt: int, tackle_node: Tackle, defense_tuning: DefenseAITuning,
		body: PlayerController) -> void:
	if is_instance_valid(body):
		_lunge_attempts.erase(body.get_instance_id())
	if coordinator == null or not is_instance_valid(body):
		return
	var role := _defense_role_of(body)
	var brain := _brain_for(role)
	if brain == null:
		return
	var d_tuning := defense_tuning if defense_tuning != null else tuning
	if d_tuning == null:
		return
	var cd := d_tuning.missed_tackle_recover_s
	var t_node := tackle_node if tackle_node != null else tackle
	if attempt == Tackle.Attempt.DIVE and t_node != null and t_node.tuning != null:
		cd = maxf(cd, t_node.tuning.dive_tackle_cooldown_s)
	brain.recover_s = maxf(brain.recover_s, cd)


func _on_tackle_resolved(carrier_node: Node3D, tackler_node: Node3D, outcome: int) -> void:
	if _resolving_direct_tackle or not active or coordinator == null \
			or coordinator.status != DefenseCoordinator.Status.LIVE:
		return
	var role := _defense_role_of(tackler_node)
	if role == &"":
		return
	var id := tackler_node.get_instance_id()
	if _lunge_attempts.has(id):
		var attempt: int = _lunge_attempts[id]
		_lunge_attempts.erase(id)
		coordinator.tackle_log.append([role, attempt, outcome])
		if coordinator.contact_gate != null and view.carrier_role != &"":
			coordinator.contact_gate.mark(role, view.carrier_role, coordinator.elapsed_s)
	if Tackle.is_down_outcome(outcome):
		coordinator.status = DefenseCoordinator.Status.TACKLED
		coordinator.tackled_by_role = role
		coordinator.tackle_outcome = outcome as Tackle.Outcome
		if carrier_node != null and is_instance_valid(carrier_node) and arena != null:
			coordinator.tackle_spot_yd = LiveBallPort.world_to_yd(carrier_node.global_position, arena)


func _on_thrown(receiver: BallCatcher, _is_lob: bool) -> void:
	_target_role = _offense_role_of(receiver)


## The QB faked (#113): the defenders near that receiver may bite.
func _on_pump_faked(receiver: BallCatcher) -> void:
	if not active or coordinator == null or not _live:
		return
	var role := _offense_role_of(receiver)
	if role == &"" or not view.positions.has(role):
		return
	var prev_bite := {}
	for b in coordinator.brains:
		prev_bite[b.role] = b.bite_s
	coordinator.pump_fake(view.positions[role])
	for b in coordinator.brains:
		if b.bite_s > 0.0 and b.bite_s > float(prev_bite.get(b.role, 0.0)):
			var body := players.get(b.role) as PlayerController
			if body == null:
				continue
			defender_bit_pump_fake.emit(body, b.bite_s)
			var visual := body.get_node_or_null("Visual") as PlayerVisual
			if visual != null:
				visual.play_pump_fake_bite(b.bite_s)


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if not active:
		return
	match phase:
		MatchStateMachine.Phase.PRE_SNAP:
			prepare()
		MatchStateMachine.Phase.LIVE:
			if coordinator != null:
				coordinator.snap()
				_live = true
				_start_press()
		_:
			_live = false
			press.reset()
			_stop_bodies()


func _man_pairs() -> Array:
	var pairs: Array = []
	if coordinator == null:
		return pairs
	for b in coordinator.brains:
		if not b is ManCoverageAI:
			continue
		var rec: PlayerController = offense_players.get((b as ManCoverageAI).target_role)
		var def: PlayerController = players.get(b.role)
		if rec != null and def != null:
			pairs.append({"defender": def, "receiver": rec})
	return pairs


func _attack_world() -> Vector3:
	return LiveBallPort.yd_dir_to_world(Vector2(0.0, float(offense_attack_dir)))


## Before the snap: some CPU man defenders step up on their receivers to press.
func _plan_press() -> void:
	press.reset()
	press.seed_rng(seed_value)
	press.plan(_man_pairs(), _attack_world())


## At the snap: planned presses in reach jam their receivers.
func _start_press() -> void:
	press.start(_man_pairs(), _attack_world())


## Sets a defender's acceleration share (#711). 1.0 hands the body back its own.
static func set_chaser_accel(body: PlayerController, scale: float) -> void:
	if body != null and body.movement != null:
		body.movement.accel_scale = scale


func _stop_bodies() -> void:
	press.reset()
	for role: StringName in players:
		var body := players[role]
		if is_instance_valid(body):
			set_chaser_accel(body, 1.0)
		if is_instance_valid(body) and not body.human_controlled:
			body.move_command = Vector3.ZERO
			body.swat_command = false
			body.turbo_command = false
