# Feeds MatchStats from a running match (issue #170). It only listens: the
# Events bus (phase changes, touchdowns) and the Ball's and Tackle's own
# signals. It never changes play, and it stops listening in _exit_tree().
#
# What counts, per play (try plays are not counted at all):
# - Pass attempt on the throw; completion, catch and wall catch on the catch;
#   interception on the pick. Passing and receiving yards are the gain from the
#   line of scrimmage to where the ball was whistled dead (clamped to the field).
# - A run is any play that ended with the offense holding the ball and no pass
#   caught: rushing yards go to whoever held it at the whistle.
# - A tackle is credited when a tackle or wall pin puts the carrier down. A sack
#   is credited to the tackler when the SackDetector calls one (#226: the QB
#   down behind the line before a throw, on a pass play); a sacked QB gets no
#   rushing attempt or yards.
# - Touchdowns (not tries) go to the scorer by how he got the ball.
class_name MatchStatsFeed
extends Node

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
var stats := MatchStats.new()

var _ball: Ball = null
var _tackle: Tackle = null
var _sacks: SackDetector = null
var _rosters: Array = []
var _arena: ArenaData = null

var _active := false
var _off_team := 0
var _los_yd := 0.0
var _last_holder: Node3D = null
var _thrown := false
var _passer: Vector2i = Vector2i(-1, -1)
var _catcher: Vector2i = Vector2i(-1, -1)
var _incomplete := false
var _tackler: Vector2i = Vector2i(-1, -1)
var _down_by: Vector2i = Vector2i(-1, -1)
var _sacked := false
## How the last play ended, for a touchdown that follows: "rec", "rush", "def".
var _result := ""
var _result_player: Vector2i = Vector2i(-1, -1)
var _connections: Array = []  # [signal, callable]


func bind(p_ball: Ball, p_tackle: Tackle, p_rosters: Array, p_arena: ArenaData,
		p_sacks: SackDetector) -> void:
	_ball = p_ball
	_tackle = p_tackle
	_sacks = p_sacks
	_rosters = p_rosters
	_arena = p_arena
	var bus := _bus()
	_connect(bus.match_phase_changed, _on_phase_changed)
	_connect(bus.match_scored, _on_scored)
	_connect(_ball.thrown, _on_thrown)
	_connect(_ball.thrown_away, _on_thrown_away)
	_connect(_ball.caught, _on_caught)
	_connect(_ball.wall_caught, _on_wall_caught)
	_connect(_ball.intercepted, _on_intercepted)
	_connect(_ball.incomplete, _on_incomplete)
	_connect(_tackle.tackle_resolved, _on_tackle_resolved)
	_connect(_tackle.wall_pinned, _on_wall_pinned)
	_connect(_tackle.carrier_down, _on_carrier_down)
	_connect(_tackle.knockout_drop, _on_knockout_drop)
	_connect(_tackle.forced_fumble, _on_forced_fumble)
	_connect(_sacks.sacked, _on_sacked)


func _exit_tree() -> void:
	for pair: Array in _connections:
		var sig: Signal = pair[0]
		if is_instance_valid(sig.get_object()) and sig.is_connected(pair[1]):
			sig.disconnect(pair[1])
	_connections.clear()


## Remembers who holds the ball (a handoff or lateral changes the holder
## without a signal). The match calls it every step.
func poll() -> void:
	if _active and _ball != null and is_instance_valid(_ball.holder):
		_last_holder = _ball.holder


## Starts the stats over (a rematch).
func reset() -> void:
	stats.reset()
	_active = false
	_result = ""


func _connect(sig: Signal, callable: Callable) -> void:
	sig.connect(callable)
	_connections.append([sig, callable])


func _on_phase_changed(phase: int, _previous: int, is_try: bool) -> void:
	match phase:
		Phase.LIVE:
			_active = not is_try
			_thrown = false
			_incomplete = false
			_passer = Vector2i(-1, -1)
			_catcher = Vector2i(-1, -1)
			_tackler = Vector2i(-1, -1)
			_down_by = Vector2i(-1, -1)
			_sacked = false
			_result = ""
			_off_team = _ball.team
			_last_holder = _ball.holder
			_los_yd = _team_yd(Vector3(0.0, 0.0, _ball.line_of_scrimmage_z), _off_team)
		Phase.WHISTLE:
			if _active:
				_settle_play()
				_active = false


func _on_thrown(_receiver: BallCatcher, _is_lob: bool) -> void:
	if not _active:
		return
	_thrown = true
	_passer = _slot_of(_last_holder)
	if _passer.x >= 0:
		stats.record(_passer.x, _passer.y, MatchStats.PASS_ATT)


func _on_caught(catcher: BallCatcher) -> void:
	if not _active:
		return
	_catcher = _slot_of(catcher)
	_last_holder = catcher
	if _catcher.x >= 0:
		stats.record(_catcher.x, _catcher.y, MatchStats.REC)
	if _passer.x >= 0:
		stats.record(_passer.x, _passer.y, MatchStats.PASS_COMP)


func _on_wall_caught(catcher: BallCatcher) -> void:
	if not _active:
		return
	var s := _slot_of(catcher)
	if s.x >= 0:
		stats.record(s.x, s.y, MatchStats.WALL_CATCH)


func _on_intercepted(catcher: BallCatcher) -> void:
	if not _active:
		return
	_last_holder = catcher
	var s := _slot_of(catcher)
	if s.x >= 0:
		stats.record(s.x, s.y, MatchStats.INTERCEPTION)
	if _passer.x >= 0:
		stats.record(_passer.x, _passer.y, MatchStats.PASS_INT)


func _on_incomplete() -> void:
	_incomplete = true


func _on_knockout_drop(_carrier: Node3D, _tackler: Node3D) -> void:
	if not _active:
		return
	_incomplete = true
	if _catcher.x >= 0:
		stats.record(_catcher.x, _catcher.y, MatchStats.REC, -1)
		_catcher = Vector2i(-1, -1)
	if _passer.x >= 0:
		stats.record(_passer.x, _passer.y, MatchStats.PASS_COMP, -1)


func _on_thrown_away(_landing: Vector3) -> void:
	if not _active:
		return
	_thrown = true
	_incomplete = true
	_passer = _slot_of(_last_holder)
	if _passer.x >= 0:
		stats.record(_passer.x, _passer.y, MatchStats.PASS_ATT)


func _on_tackle_resolved(_carrier: Node3D, tackler: Node3D, outcome: int) -> void:
	if outcome == Tackle.Outcome.WRAP or outcome == Tackle.Outcome.BIG_HIT:
		_tackler = _slot_of(tackler)


func _on_wall_pinned(_carrier: Node3D, defender: Node3D) -> void:
	_tackler = _slot_of(defender)


func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	if not _active or _tackler.x < 0:
		return
	_down_by = _tackler
	stats.record(_tackler.x, _tackler.y, MatchStats.TACKLE)
	if outcome == Tackle.Outcome.BIG_HIT:
		stats.record(_tackler.x, _tackler.y, MatchStats.BIG_HIT)


func _on_sacked(_passer: Node3D, tackler: Node3D, _loss_yd: float) -> void:
	if not _active:
		return
	_sacked = true
	var s := _slot_of(tackler)
	if s.x >= 0:
		stats.record(s.x, s.y, MatchStats.SACK)


func _on_forced_fumble(_carrier: Node3D, tackler: Node3D, _velocity: Vector3) -> void:
	if not _active:
		return
	var s := _slot_of(tackler)
	if s.x >= 0:
		stats.record(s.x, s.y, MatchStats.FORCED_FUMBLE)


## At the whistle: credit yards to the passer and receiver, or to the runner.
func _settle_play() -> void:
	_result = ""
	var holder := _ball.holder if is_instance_valid(_ball.holder) else _last_holder
	var h := _slot_of(holder)
	if _incomplete or h.x < 0:
		return
	if h.x != _off_team:
		_result = "def"
		_result_player = h
		return
	var gain := roundi(_gain_at(holder))
	if _catcher.x >= 0:
		stats.record(_catcher.x, _catcher.y, MatchStats.REC_YD, gain)
		if _passer.x >= 0:
			stats.record(_passer.x, _passer.y, MatchStats.PASS_YD, gain)
		_result = "rec"
		_result_player = _catcher
	elif not _thrown and not _sacked:
		stats.record(h.x, h.y, MatchStats.RUSH_ATT)
		stats.record(h.x, h.y, MatchStats.RUSH_YD, gain)
		_result = "rush"
		_result_player = h


func _on_scored(_team: int, kind: int, _points: int, _s0: int, _s1: int) -> void:
	if kind != MatchScore.Kind.TOUCHDOWN or _result_player.x < 0:
		return
	var p := _result_player
	match _result:
		"rec":
			stats.record(p.x, p.y, MatchStats.REC_TD)
			if _passer.x >= 0:
				stats.record(_passer.x, _passer.y, MatchStats.PASS_TD)
		"rush":
			stats.record(p.x, p.y, MatchStats.RUSH_TD)
		"def":
			stats.record(p.x, p.y, MatchStats.DEF_TD)
	_result = ""


## Yards gained by the offense with the ball at this node, from the line of
## scrimmage (negative behind it), kept inside the field.
func _gain_at(node: Node3D) -> float:
	if node == null or not is_instance_valid(node):
		return 0.0
	var y := clampf(_team_yd(node.global_position, _off_team), 0.0, _arena.field_length_yd)
	return y - _los_yd


func _team_yd(world: Vector3, team: int) -> float:
	var y := LiveBallPort.world_to_yd(world, _arena).y
	return y if team == 0 else _arena.field_length_yd - y


## (team, roster slot) of a player node, a BallCatcher on one, or (-1, -1).
func _slot_of(node: Node) -> Vector2i:
	var n := node
	while n != null and is_instance_valid(n):
		for team in _rosters.size():
			# Not Array.find(): the rosters are typed arrays and n may be a BallCatcher.
			var roster: Array = _rosters[team]
			for idx in roster.size():
				if roster[idx] == n:
					if n is PlayerController and n.roster_index >= 0:
						return Vector2i(team, n.roster_index)
					return Vector2i(team, idx)
		n = n.get_parent()
	return Vector2i(-1, -1)


func _bus() -> EventsBus:
	return events if events != null else Events
