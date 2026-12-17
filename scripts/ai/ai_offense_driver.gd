# Drives one AI offense in a live match (issue #72, docs/gdd/07). The match
# scene (#28) calls setup() on the driver of the team that has the ball before
# each snap (that makes it active) and deactivate() on the other team's driver:
# only the active driver touches the Ball. For the human's team (Ball.human_team)
# it runs the receivers' routes and blocks and the AI's handoff on run plays,
# but leaves the QB to the human on pass plays (QBAI.human) and never touches
# the bodies' human_controlled flags: the match decides who the human plays. The active driver follows the match flow on Events.match_phase_changed:
# - PRE_SNAP: builds the play's brains (OffenseCoordinator) on a LiveBallPort,
#   lines them up from the real bodies, and readies the Ball (team, line of
#   scrimmage, receiver slots, QB holds it).
# - LIVE: snaps. Every physics frame the bodies' positions go into the brains,
#   the coordinator steps, and each brain's run direction goes to its
#   PlayerController.move_command (the body's MovementTuning sets the speed).
#   CarrierDecision decides laterals for any carrier the human doesn't control
#   (the #31 rule, now in scripts/ai), including an AI defender after a takeaway.
#   CarrierMoveAI presses juke, spin and truck for an AI carrier by the
#   difficulty level's move usage (#179).
#   Exactly one driver decides: the active one, or, while the human's team has
#   the ball (no driver is active), the AI team's deactivated driver.
#   After a throw-away the offense stops running its play. While the ball is
#   loose or the other team holds it (fumble, lateral pickup, interception) the
#   play's script is over and TurnoverScramble runs the bodies instead (#229).
# - Anything else (WHISTLE, quarter ends): the play is over and everyone stops.
# Touchdowns and downs are the rules' job (#22); tackles are Tackle's (#21).
class_name AIOffenseDriver
extends Node

const EventsBus := preload("res://scripts/autoload/events.gd")

## The bus to listen on. Null means the Events autoload. Set before entering the tree.
var events: EventsBus = null
var ball: Ball
var play: Play
var arena: ArenaData
var tuning: OffenseAITuning
## This offense's players by role. Each has a BallCatcher child.
var players: Dictionary[StringName, PlayerController] = {}
var team: int = 0
var los_yd: float = 0.0
var attack_dir: int = 1
var ball_x_yd: float = 0.0
var seed_value: int = 1
## Ratings per role for OffenseCoordinator.setup() (player data, #8).
var ratings: Dictionary = {}
## True while the back sprints to the handoff on turbo (#382).
var _handoff_turbo_on := false

## Only the active driver prepares plays and moves the Ball. setup() sets it.
var active: bool = false
## True when this driver's team is the human's: the QB is left to the human.
var human_team := false
## A try or the last down: the CPU QB never throws it away (#234). The match sets it.
var must_complete := false
var coordinator: OffenseCoordinator = null
var port: LiveBallPort = null
var carrier_decision := CarrierDecision.new()
## Juke, spin and truck decisions for AI carriers (issue #179).
var carrier_move_ai := CarrierMoveAI.new()
## Tackle ranges for Smart carriers (the defense they face). Null: they expect a wrap.
var defense_tuning: DefenseAITuning = null
## The live tackle resolver, for tackles after this team loses the ball (#229).
var tackle: Tackle = null

## A QB moving faster than this is not set in the pocket (issue #439).
const POCKET_SET_MAX_MPS := 1.5

var _scramble := TurnoverScramble.new()
## True from the snap until the play is whistled.
var _live := false
var _connected_bus: EventsBus = null


## Player's effective top speed in yd/s from PlayerData and MovementTuning, or 0 if unset.
static func body_speed_yd_s(body: Node) -> float:
	if body == null or not is_instance_valid(body):
		return 0.0
	var body_tuning := body.get(&"tuning") as MovementTuning
	if body_tuning == null:
		return 0.0
	var mps := body_tuning.top_speed_mps
	var pd := body.get(&"player_data") as PlayerData
	var rm := body.get(&"rating_mapping") as RatingMapping
	if pd != null and rm != null:
		mps = rm.top_speed_mps(pd, mps)
	return mps / ArenaData.YARDS_TO_METERS if mps > 0.0 else 0.0


## Combines PlayerData ratings from live bodies with explicit per-role overrides (#821).
static func build_role_ratings(p_players: Dictionary, overrides: Dictionary,
		per_player: Callable) -> Dictionary:
	var merged := {}
	for role: Variant in overrides:
		var src: Variant = overrides[role]
		if src is Dictionary:
			merged[role] = (src as Dictionary).duplicate()
	for role: Variant in p_players:
		var body := p_players[role] as Node
		if body == null or not is_instance_valid(body):
			continue
		var pd := body.get(&"player_data") as PlayerData
		if pd == null:
			continue
		var r: Dictionary = per_player.call(pd)
		var spd := body_speed_yd_s(body)
		if spd > 0.0:
			r["speed_yd_s"] = spd
		var extra: Variant = overrides.get(role)
		if extra is Dictionary:
			for k: Variant in (extra as Dictionary):
				r[k] = (extra as Dictionary)[k]
		merged[role] = r
	return merged


static func _offense_ratings(pd: PlayerData) -> Dictionary:
	return {
		"awareness": float(pd.awareness),
		"catching": float(pd.catching),
		"throw_power": pd.throw_power,
	}


## Sets the next play and makes this driver active. Call before PRE_SNAP.
func setup(p_play: Play, p_arena: ArenaData, p_tuning: OffenseAITuning, p_ball: Ball,
		p_players: Dictionary[StringName, PlayerController], p_team: int, p_los_yd: float,
		p_attack_dir: int, p_ball_x_yd: float = 0.0, p_seed: int = 1) -> bool:
	play = p_play
	arena = p_arena
	tuning = p_tuning
	ball = p_ball
	players = p_players
	team = p_team
	los_yd = p_los_yd
	attack_dir = p_attack_dir
	ball_x_yd = p_ball_x_yd
	seed_value = p_seed
	human_team = p_ball != null and p_team == p_ball.human_team
	if not human_team:
		for role: StringName in players:
			players[role].human_controlled = false
	active = true
	return true


## This team doesn't have the ball: stop and leave the Ball alone. Pass the
## match's Ball and this team's number if setup() never ran (the human had the
## first possession), so its defenders still decide laterals after a takeaway.
func deactivate(p_ball: Ball = null, p_team: int = -1) -> void:
	active = false
	_live = false
	if p_ball != null:
		ball = p_ball
	if p_team >= 0:
		team = p_team
	if coordinator != null:
		coordinator.end_play()
	_clear_qb_drop()
	_stop_bodies()
	for role: StringName in players:
		if is_instance_valid(players[role]):
			players[role].is_qb = false
	if port != null:
		port.disconnect_ball()
		port = null
	coordinator = null


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	_scramble.prepare(null)
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	if port != null:
		port.disconnect_ball()


func _physics_process(delta: float) -> void:
	step(delta)


## Builds the play and readies the Ball. Returns false on bad data or a missing
## player. Called on PRE_SNAP; tests may call it directly.
func prepare() -> bool:
	_clear_handoff_turbo()
	if port != null:
		port.disconnect_ball()
		port = null
	coordinator = null
	if play == null or ball == null or arena == null or tuning == null:
		return false
	_scramble.prepare(ball)
	var catchers: Dictionary[StringName, BallCatcher] = {}
	for slot: FormationSlot in play.formation.slots:
		var body: PlayerController = players.get(slot.role)
		var catcher := CarrierDecision._catcher_of(body) if body != null else null
		if catcher == null:
			push_error("AIOffenseDriver: no player with a BallCatcher for role %s" % slot.role)
			return false
		catchers[slot.role] = catcher
	var coord := OffenseCoordinator.new()
	coord.pass_tuning = ball.pass_tuning
	coord.ball_tuning = ball.tuning
	coord.human_qb = human_team
	coord.passes_disabled = ball.forward_passes_disabled
	coord.must_complete = must_complete
	if not coord.setup(play, arena, tuning, los_yd, attack_dir, ball_x_yd, seed_value,
			build_role_ratings(players, ratings, _offense_ratings)):
		return false
	coord.sync_positions(_positions())
	ball.team = team
	ball.attack_dir = attack_dir
	ball.line_of_scrimmage_z = LiveBallPort.yd_to_world(Vector2(ball_x_yd, los_yd), arena).z
	port = LiveBallPort.new(ball, arena, catchers, team, events)
	port.configure_receivers(play.formation)
	if coord.qb != null:
		for role: StringName in players:
			if is_instance_valid(players[role]):
				players[role].is_qb = role == coord.qb.role
				players[role].auto_move_cancelled = false
		var qb_body := catchers[coord.qb.role].get_parent() as Node3D
		ball.give_to(qb_body if qb_body != null else catchers[coord.qb.role])
		# The center's snap is drawn from his hand (#739); no center, no snap.
		if catchers.has(&"C"):
			ball.ready_snap(catchers[&"C"].get_parent() as Node3D)
	else:
		for role: StringName in players:
			if is_instance_valid(players[role]):
				players[role].is_qb = false
	coord.set_port(port)
	coordinator = coord
	# An option run (#477): the human's lateral button pitches to the trailing back first.
	ball.preferred_lateral_target = catchers.get(coord.carry_role) \
			if play.is_option_play and coord.carry_role != &"" else null
	# Any carrier the human doesn't control (only one driver is active).
	carrier_decision.team = -1
	carrier_decision.rng.seed = seed_value
	carrier_decision.reset()
	carrier_move_ai.rng.seed = seed_value
	carrier_move_ai.reset()
	return true


## True on a run play until the QB has handed the ball off (#230): the match
## keeps the stick off the QB so he and the back can meet on their own.
func handoff_pending() -> bool:
	return active and coordinator != null and coordinator.handoff_pending()


## One frame of live play: sync, think, steer, decide laterals.
func step(delta: float) -> void:
	if not active:
		# The human has the ball: this AI team's defenders still decide their
		# own laterals after a takeaway.
		if ball != null and is_instance_valid(ball) and ball.human_team >= 0 \
				and ball.team == ball.human_team and team != ball.human_team:
			carrier_decision.step(delta, ball, tackle)
			_step_carrier_moves(delta)
		return
	if coordinator == null or coordinator.status == OffenseCoordinator.PlayStatus.PRE_SNAP:
		return
	if coordinator.status not in OffenseCoordinator.TERMINAL:
		if _live and _scramble.is_active(ball):
			# Keep the play status current without calling a scripted handoff or
			# throw against the loose ball or its new carrier.
			coordinator._apply_outcomes()
		else:
			coordinator.carrier_is_styling = Blocking.is_carrier_styling(_carrier_body())
			coordinator.sync_positions(_positions())
			coordinator.step(delta, _defender_positions())
	# A throw-away's whistle, after every brain has moved.
	if port != null:
		port.flush_whistle()
	if _live and _scramble.is_active(ball) and is_inside_tree():
		# The coordinator above still tracked what the ball did (its status);
		# the bodies now follow the scramble instead of the play's script.
		_clear_qb_drop()
		_clear_handoff_turbo()
		_run_scramble(delta)
		return
	if coordinator == null or coordinator.status in OffenseCoordinator.TERMINAL:
		_clear_qb_drop()
		_stop_bodies()
	else:
		for role: StringName in coordinator.brains:
			var body: PlayerController = players.get(role)
			if body == null:
				continue
			var brain := coordinator.brains[role]
			var amount := brain.velocity_yd.length() / brain.speed_yd_s if brain.speed_yd_s > 0.0 else 0.0
			if brain == coordinator.qb and coordinator.qb.is_dropping():
				amount = minf(amount, drop_brake_share(body.movement.tuning if body.movement != null else null,
						coordinator.qb.drop_distance_left_yd()))
			var dir := brain.velocity_yd.normalized() * minf(amount, 1.0)
			body.move_command = LiveBallPort.yd_dir_to_world(dir)
		_meet_the_pitch()
		_sync_qb_drop()
		_step_handoff_turbo()
	if not human_team:
		carrier_decision.step(delta, ball, tackle)
		_step_carrier_moves(delta)


## While a pitch is in the air (#867), the AI teammate it is for runs to where
## it comes down instead of carrying on with his script, so it reaches him.
func _meet_the_pitch() -> void:
	if ball == null or ball.state != Ball.State.LATERAL:
		return
	var target := ball.flight_target()
	var body := target.get_parent() as PlayerController if target != null else null
	if body == null or body.human_controlled or not players.values().has(body):
		return
	var spot := ball.position_in(ball.flight_time_left())
	var to := Vector3(spot.x - body.global_position.x, 0.0, spot.z - body.global_position.z)
	body.move_command = to.normalized() if to.length() > 0.3 else Vector3.ZERO


## The QB's drop state for his body (issue #439): the step count and progress for
## the footwork, whether he is set for the stance, and a human QB's auto drop. A
## stick push or a throw windup ends a human QB's drop.
func _sync_qb_drop() -> void:
	var qb := coordinator.qb
	var body: PlayerController = players.get(qb.role) if qb != null else null
	if body == null or not is_instance_valid(body):
		return
	if qb.human and (body.auto_move_cancelled or ball.is_winding_up()):
		qb.cancel_drop()
	var holding := ball.state == Ball.State.HELD and ball.holding_team() == team \
			and is_instance_valid(ball.holder) and (ball.holder == body or ball.holder.get_parent() == body)
	body.drop_steps = qb.drop_steps
	body.drop_progress = qb.drop_progress()
	body.pocket_set = holding and qb.is_set() and body.get_speed() < POCKET_SET_MAX_MPS
	body.auto_move = qb.human and qb.is_dropping() and not body.auto_move_cancelled


## Stick share that lets a dropping QB stop on his depth (#711): the speed he can still
## brake from in `left_yd`, at the body's own stop deceleration, over his top speed. Quick
## acceleration gets him to full speed in a short drop, so without it he slid past.
static func drop_brake_share(t: MovementTuning, left_yd: float) -> float:
	if t == null or t.top_speed_mps <= 0.0:
		return 1.0
	return sqrt(2.0 * t.deceleration() * maxf(left_yd, 0.0) * ArenaData.YARDS_TO_METERS) / t.top_speed_mps


## The play is over: the QB's body forgets the drop.
func _clear_qb_drop() -> void:
	if coordinator == null or coordinator.qb == null:
		return
	var body: PlayerController = players.get(coordinator.qb.role)
	if body != null and is_instance_valid(body):
		body.drop_steps = 0
		body.drop_progress = 1.0
		body.pocket_set = false
		body.auto_move = false
		body.auto_move_cancelled = false


## Run play (#382): the back sprints on turbo from the snap until the handoff, so
## he reaches the mesh point before the rush does. After the handoff the carrier
## moves (CarrierMoveAI) own his turbo again.
func _step_handoff_turbo() -> void:
	var body: PlayerController = players.get(coordinator.carry_role) if coordinator.carry_role != &"" else null
	if body == null or body.human_controlled:
		_handoff_turbo_on = false
		return
	if coordinator.handoff_pending():
		body.turbo_command = true
		_handoff_turbo_on = true
	elif _handoff_turbo_on:
		body.turbo_command = false
		_handoff_turbo_on = false


## A fumble or a takeaway (#229): the play's script is over, so the bodies chase
## the ball, pursue the new carrier or block for him. The decision rules for the
## carrier (laterals, moves) still apply.
func _run_scramble(delta: float) -> void:
	var mine: Array[PlayerController] = []
	for role: StringName in players:
		if is_instance_valid(players[role]):
			mine.append(players[role])
	_scramble.step(delta, ball, mine, team, TurnoverScramble.bodies_in_tree(get_tree(), team, true),
			defense_tuning, tackle)
	if not human_team:
		carrier_decision.step(delta, ball, tackle)
		_step_carrier_moves(delta)


## Lets the ball carrier use a move when this AI decides for him: never the
## human's team, never a body the human controls.
func _step_carrier_moves(delta: float) -> void:
	if tuning == null or ball == null or not is_instance_valid(ball) or not is_inside_tree():
		return
	var carrier := _carrier_body()
	if carrier == null:
		return
	var catcher := carrier.get_catcher()
	if catcher == null or catcher.team == ball.human_team:
		return
	var defenders: Array[PlayerController] = []
	for node in get_tree().get_nodes_in_group(BallCatcher.GROUP):
		var c := node as BallCatcher
		var body := c.get_parent() as PlayerController if c != null else null
		if body != null and c.team != catcher.team:
			defenders.append(body)
	carrier_move_ai.step(delta, carrier, defenders, tuning, defense_tuning)


func _carrier_body() -> PlayerController:
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	return ball.holder as PlayerController if ball.holder is PlayerController \
			else ball.holder.get_parent() as PlayerController


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if not active:
		return
	match phase:
		MatchStateMachine.Phase.PRE_SNAP:
			prepare()
		MatchStateMachine.Phase.LIVE:
			_live = true
			if coordinator != null:
				coordinator.snap()
		_:
			_live = false
			if coordinator != null:
				coordinator.end_play()
			_stop_bodies()


## Gives the back's turbo back (the play ended or turned into a scramble before
## the handoff finished).
func _clear_handoff_turbo() -> void:
	if not _handoff_turbo_on:
		return
	_handoff_turbo_on = false
	if coordinator == null:
		return
	var body: PlayerController = players.get(coordinator.carry_role)
	if body != null and is_instance_valid(body) and not body.human_controlled:
		body.turbo_command = false


func _stop_bodies() -> void:
	_clear_handoff_turbo()
	for role: StringName in players:
		if is_instance_valid(players[role]):
			players[role].move_command = Vector3.ZERO


func _positions() -> Dictionary:
	var out := {}
	for role: StringName in players:
		if is_instance_valid(players[role]):
			out[role] = LiveBallPort.world_to_yd(players[role].global_position, arena)
	return out


## Every catcher on the other team, in field yards.
func _defender_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(BallCatcher.GROUP):
		var c := node as BallCatcher
		if c != null and c.team != team:
			out.append(LiveBallPort.world_to_yd(c.global_position, arena))
	return out
