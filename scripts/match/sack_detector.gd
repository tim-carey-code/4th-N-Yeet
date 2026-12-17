# Decides when a play ends in a QB sack (issue #226) and says so with its own
# `sacked` signal. It only listens: the Events bus (phase changes) and the
# Ball's and Tackle's own signals. It never changes play.
#
# A sack is the passer brought down behind the line of scrimmage before a
# forward pass, on a pass play:
# - the carrier is the player who took the snap (the QB),
# - the play called is not a run play,
# - no forward pass has been thrown this play,
# - the QB never got past the line of scrimmage with the ball this play
#   (a scramble that crosses the line and comes back is a run),
# - a defender put him down (a wrap, a big hit or a wall pin), and
# - the spot is behind the line of scrimmage, in the offense's direction.
# A back or receiver tackled behind the line is a tackle for loss, not a sack.
# A tackle that knocks the ball loose is a forced fumble, not a sack: the
# carrier never goes down with the ball.
#
# Guesses for the game designer (the rule itself is #226's):
# - a QB who carried past the line and came back behind it is a runner, not
#   sacked;
# - a strip on the QB is a forced fumble only, not also a sack;
# - a sack on a try still gets the callout and banner, but no box score line;
# - a sack gets the big hit's hit-stop and shake, and its banner outranks
#   BIG HIT (MatchJuice); its callout is priority 1, like the turnover lines.
#
# MatchStatsFeed (box score), MatchAnnouncer (the "sack" callout, #180),
# MatchJuice (banner) and the Yeet Meter all take the call from here, so they
# always agree. The headless AI harness uses the same rule
# (SimRunner._record_play).
class_name SackDetector
extends Node

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

## The QB went down behind the line before throwing. loss_yd is how far
## behind the line of scrimmage he went down, in yards (always > 0).
signal sacked(passer: Node3D, tackler: Node3D, loss_yd: float)

## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## Called with no arguments: true when the play now running is a pass play.
## Unset means every play counts as a pass play. Set by the match.
var play_is_pass: Callable = Callable()

var _ball: Ball = null
var _tackle: Tackle = null
var _arena: ArenaData = null

var _active := false
var _off_team := 0
## The offense's Ball.attack_dir this play: +1 attacks toward +z.
var _dir := 1
var _los_yd := 0.0
var _qb: Node3D = null
var _thrown := false
var _qb_crossed := false
var _tackler: Node3D = null
var _sacked := false
var _connections: Array = []  # [signal, callable]


func bind(p_ball: Ball, p_tackle: Tackle, p_arena: ArenaData) -> void:
	_ball = p_ball
	_tackle = p_tackle
	_arena = p_arena
	_connect(_bus().match_phase_changed, _on_phase_changed)
	_connect(_ball.thrown, _on_thrown)
	_connect(_tackle.tackle_resolved, _on_tackle_resolved)
	_connect(_tackle.wall_pinned, _on_wall_pinned)
	_connect(_tackle.carrier_down, _on_carrier_down)


func _exit_tree() -> void:
	for pair: Array in _connections:
		var sig: Signal = pair[0]
		if is_instance_valid(sig.get_object()) and sig.is_connected(pair[1]):
			sig.disconnect(pair[1])
	_connections.clear()


## Watches the QB's run: once he holds the ball past the line, he is a runner
## for the rest of the play. The match calls it every step.
func poll() -> void:
	if not _active or _qb_crossed or _ball == null:
		return
	var holder := _body_of(_ball.holder)
	if is_instance_valid(_qb) and holder == _qb and gain_at(holder) > 0.0:
		_qb_crossed = true


## True once this play has ended in a sack (reset at each snap).
func was_sacked() -> bool:
	return _sacked


## True when this carrier going down now would be a sack. Listeners on
## Tackle.carrier_down can ask this whatever order the signals run in, since
## it only reads what came before the carrier went down.
func is_sack(carrier: Node3D) -> bool:
	var body := _body_of(carrier)
	if not _active or _thrown or _qb_crossed or body == null or body != _qb:
		return false
	if play_is_pass.is_valid() and not bool(play_is_pass.call()):
		return false
	if _tackler == null or not is_instance_valid(_tackler) or team_of(_tackler) == _off_team:
		return false
	return gain_at(body) < 0.0


## Yards gained by the offense with the ball at this node, from the line of
## scrimmage (negative behind it), kept inside the field.
func gain_at(node: Node3D) -> float:
	if node == null or not is_instance_valid(node) or _arena == null:
		return 0.0
	return _team_yd(node.global_position) - _los_yd


## The team of a player body (its BallCatcher's team), or -1.
static func team_of(node: Variant) -> int:
	return MatchYeetMeter.team_of(node)


## Resolves a BallCatcher holder/carrier to its owning PlayerController body.
static func _body_of(node: Node3D) -> Node3D:
	if node == null or not is_instance_valid(node):
		return null
	if node is BallCatcher:
		var parent := node.get_parent() as Node3D
		if parent != null:
			return parent
	return node


func _connect(sig: Signal, callable: Callable) -> void:
	sig.connect(callable)
	_connections.append([sig, callable])


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	# Tries count too: a sack on a try still happened (the callout and banner
	# play); the stats feed leaves tries out of the box score on its own.
	_active = phase == Phase.LIVE
	if not _active:
		return
	_off_team = _ball.team
	_dir = _ball.attack_dir
	_qb = _body_of(_ball.holder)
	_thrown = false
	_qb_crossed = false
	_tackler = null
	_sacked = false
	_los_yd = _team_yd(Vector3(0.0, 0.0, _ball.line_of_scrimmage_z))


## Yards of a world point from the offense's own goal line (by attack_dir),
## kept in the field.
func _team_yd(world: Vector3) -> float:
	var y := LiveBallPort.world_to_yd(world, _arena).y
	if _dir < 0:
		y = _arena.field_length_yd - y
	return clampf(y, 0.0, _arena.field_length_yd)


func _on_thrown(_receiver: BallCatcher, _is_lob: bool) -> void:
	_thrown = true


func _on_tackle_resolved(_carrier: Node3D, tackler: Node3D, outcome: int) -> void:
	if outcome == Tackle.Outcome.WRAP or outcome == Tackle.Outcome.BIG_HIT:
		_tackler = tackler


func _on_wall_pinned(_carrier: Node3D, defender: Node3D) -> void:
	_tackler = defender


func _on_carrier_down(carrier: Node3D, _outcome: int) -> void:
	if _sacked or not is_sack(carrier):
		return
	_sacked = true
	sacked.emit(carrier, _tackler, -gain_at(carrier))


func _bus() -> EventsBus:
	return events if events != null else Events
