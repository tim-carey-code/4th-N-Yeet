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
var _target_role: StringName = &""
## True from the snap until the play is whistled.
var _live := false
var _scramble := TurnoverScramble.new()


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
	play = p_play
	arena = p_arena
	tuning = p_tuning
	players = p_players
	offense_players = p_offense_players
	offense_play = p_offense_play
	team = p_team
	los_yd = p_los_yd
	offense_attack_dir = p_offense_attack_dir
	tackle = p_tackle
	ball_x_yd = p_ball_x_yd
	seed_value = p_seed
	offense_driver = p_offense_driver
	_watch(p_ball)
	active = true
	return true


## This team has the ball now: stop and drop the play.
func deactivate() -> void:
	active = false
	_live = false
	_stop_bodies()
	coordinator = null


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	_scramble.prepare(null)
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	_watch(null)


func _physics_process(delta: float) -> void:
	step(delta)


## Builds the defense's brains on the bodies and pairs man coverage. Returns
## false on bad data or a missing player. Called on PRE_SNAP; tests may call it.
func prepare() -> bool:
	coordinator = null
	_live = false
	_target_role = &""
	if play == null or arena == null or tuning == null:
		return false
	_scramble.prepare(ball)
	for slot: FormationSlot in play.formation.slots:
		if not players.has(slot.role) or not is_instance_valid(players[slot.role]):
			push_error("AIDefenseDriver: no player for role %s" % slot.role)
			return false
	var coord := DefenseCoordinator.new()
	if not coord.setup(play, arena, tuning, los_yd, offense_attack_dir, ball_x_yd, seed_value, ratings):
		push_error("AIDefenseDriver: invalid defense play or tuning")
		return false
	coord.tackle_resolver = _resolve_tackle
	coord.strip_resolver = _resolve_strip
	coord.contact_gate = ContactGate.new(load(CONTACT_GATE_TUNING) as ContactGateTuning)
	coordinator = coord
	_sync_brains()
	coord.match_up_view(_fill_view())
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
	_sync_brains()
	coordinator.step_view(delta, _fill_view())
	if coordinator.status != DefenseCoordinator.Status.LIVE:
		_stop_bodies()
		return
	for b in coordinator.brains:
		var body: PlayerController = players.get(b.role)
		if body == null or not is_instance_valid(body) or body.human_controlled:
			continue
		var amount := b.velocity_yd.length() / b.speed_yd_s if b.speed_yd_s > 0.0 else 0.0
		var dir := b.velocity_yd.normalized() * minf(amount, 1.0)
		body.move_command = LiveBallPort.yd_dir_to_world(dir)
		body.swat_command = _wants_swat(b, body)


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
	if view.carrier_role != &"" and view.carrier_role == view.qb_role:
		var oc := offense_driver.coordinator if offense_driver != null and offense_driver.active else null
		if oc != null:
			view.qb_scrambling = oc.status == OffenseCoordinator.PlayStatus.QB_SCRAMBLING
		else:
			# A human QB: scrambling once he crosses this play's line of
			# scrimmage (our own los_yd, not the Ball's, which only the AI
			# offense sets). GUESS, GDD silent: a human QB rolling out behind
			# the line never counts as scrambling (issue #91 for the designer).
			var qb_y: float = view.positions.get(view.qb_role, Vector2(0.0, los_yd)).y
			view.qb_scrambling = (qb_y - los_yd) * offense_attack_dir > 0.0
	return view


func _resolve_tackle(role: StringName, carrier: TackleParticipant, tackler: TackleParticipant,
		attempt: Tackle.Attempt) -> Tackle.Outcome:
	if tackle == null:
		return Tackle.Outcome.NONE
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
		return tackle.attempt_tackle(carrier_body, carrier, tackler_body, tackler, Tackle.Attempt.WRAP, nearby)
	return tackle.attempt_tackle(carrier_body, carrier, tackler_body, tackler, attempt, nearby)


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


func _on_thrown(receiver: BallCatcher, _is_lob: bool) -> void:
	_target_role = _offense_role_of(receiver)


## The QB faked (#113): the defenders near that receiver may bite.
func _on_pump_faked(receiver: BallCatcher) -> void:
	if not active or coordinator == null or not _live:
		return
	var role := _offense_role_of(receiver)
	if role == &"" or not view.positions.has(role):
		return
	coordinator.pump_fake(view.positions[role])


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
		_:
			_live = false
			_stop_bodies()


func _stop_bodies() -> void:
	for role: StringName in players:
		var body := players[role]
		if is_instance_valid(body) and not body.human_controlled:
			body.move_command = Vector3.ZERO
			body.swat_command = false
