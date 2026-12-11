class_name MatchYeetMeter
extends Node
## Wires the Yeet Meter (issue #164, GDD 03 and 05) into a match: it feeds the
## YeetMeter from the match's big plays, cashes in, applies the boost and
## announces the meter on Events (yeet_meter_changed, _activated, _ended).
##
## Fills: touchdowns (Events.match_scored), wall catches and interceptions (the
## Ball), big hits, forced fumbles and moves that beat a tackler (the Tackle),
## each credited to the team that made the play, and sacks (the SackDetector,
## #226) credited to the sacker's team.
##
## Cashing in: the human presses the yeet button (the `yeet` action of their
## slot) while the offense is lined up or the play is live; CPU teams cash in
## on their own when they line up with a full meter. The boost (speed and
## catching here, break-tackle, one unstoppable tackle and one guaranteed strip
## in Tackle) lasts one possession.
##
## It only adds to play while a cash-in is on; with the meter empty nothing in
## the match changes, so headless AI sims run as before.

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

## The bus to use. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
var tuning: YeetMeterTuning = preload("res://data/rules/yeet_meter_tuning.tres")
## The team a human plays, or -1 for none. Humans cash in by button, CPUs by themselves.
var human_team := -1
## The InputService slot of that human.
var human_slot := 0

var meter: YeetMeter
var _rosters: Array = []
var _bound_players: Array[PlayerController] = []
var _ball: Ball = null
var _tackle: Tackle = null
var _sacks: SackDetector = null
var _phase: int = Phase.NONE
var _connected_bus: EventsBus = null


func _ready() -> void:
	for e in tuning.validate():
		push_error("yeet_meter_tuning: %s" % e)
	if meter == null:
		meter = YeetMeter.new(tuning)
	meter.changed.connect(_on_meter_changed)
	meter.activated.connect(_on_activated)
	meter.ended.connect(_on_ended)
	_connected_bus = _bus()
	_connected_bus.match_scored.connect(_on_scored)
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_downs_changed.connect(_on_downs_changed)


func _exit_tree() -> void:
	_unbind()
	if _connected_bus != null:
		_connected_bus.match_scored.disconnect(_on_scored)
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus.match_downs_changed.disconnect(_on_downs_changed)
		_connected_bus = null


func _physics_process(_delta: float) -> void:
	_sync_active_speed_scales()
	if human_team < 0 or (_phase != Phase.PRE_SNAP and _phase != Phase.LIVE):
		return
	var action := InputService.action_name(human_slot, &"yeet")
	if InputMap.has_action(action) and Input.is_action_just_pressed(action):
		meter.activate(human_team)


## Each team's bodies, indexed by team, so the boost reaches their speed and hands.
func bind_rosters(rosters: Array) -> void:
	_unbind_rosters()
	_rosters = rosters
	for team_roster: Variant in _rosters:
		for body: Variant in team_roster:
			var player := body as PlayerController
			if player == null:
				continue
			player.taunt_completed.connect(_on_taunt_completed.bind(player))
			_bound_players.append(player)


func bind_ball(ball: Ball) -> void:
	_ball = ball
	ball.wall_caught.connect(_on_wall_caught)
	ball.bank_passed.connect(_on_bank_passed)
	ball.intercepted.connect(_on_intercepted)
	ball.lateral_caught.connect(_on_lateral_caught)
	ball.recovered.connect(_on_ball_recovered)


## Sacks fill the sacker's team's meter (#226).
func bind_sacks(sacks: SackDetector) -> void:
	_sacks = sacks
	sacks.sacked.connect(_on_sacked)


func _on_sacked(_passer: Node3D, tackler: Node3D, _loss_yd: float) -> void:
	var team := team_of(tackler)
	if team >= 0:
		add_sack(team)


func bind_tackle(tackle: Tackle) -> void:
	_tackle = tackle
	tackle.yeet = meter
	tackle.team_of = team_of
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.forced_fumble.connect(_on_forced_fumble)
	tackle.move_beat_tackle.connect(_on_move_beat_tackle)
	tackle.wall_iframes_beat_tackle.connect(_on_wall_iframes_beat_tackle)
	tackle.wall_slam_tackle.connect(_on_wall_slam_tackle)


## Lets go of the ball, rosters and tackle (they may outlive this node).
func _unbind() -> void:
	_unbind_rosters()
	if _ball != null and is_instance_valid(_ball):
		_ball.wall_caught.disconnect(_on_wall_caught)
		_ball.bank_passed.disconnect(_on_bank_passed)
		_ball.intercepted.disconnect(_on_intercepted)
		_ball.lateral_caught.disconnect(_on_lateral_caught)
		_ball.recovered.disconnect(_on_ball_recovered)
	_ball = null
	if _tackle != null and is_instance_valid(_tackle):
		_tackle.carrier_down.disconnect(_on_carrier_down)
		_tackle.forced_fumble.disconnect(_on_forced_fumble)
		_tackle.move_beat_tackle.disconnect(_on_move_beat_tackle)
		_tackle.wall_iframes_beat_tackle.disconnect(_on_wall_iframes_beat_tackle)
		_tackle.wall_slam_tackle.disconnect(_on_wall_slam_tackle)
		_tackle.yeet = null
		_tackle.team_of = Callable()
	_tackle = null
	if _sacks != null and is_instance_valid(_sacks) and _sacks.sacked.is_connected(_on_sacked):
		_sacks.sacked.disconnect(_on_sacked)
	_sacks = null


func _on_wall_caught(catcher: BallCatcher) -> void:
	if catcher == null:
		return
	meter.add_event(catcher.team, YeetMeter.Event.WALL_CATCH)


func _on_bank_passed(catcher: BallCatcher, style_bonus: float) -> void:
	if catcher == null:
		return
	meter.add_points(catcher.team, style_bonus)


func _on_intercepted(catcher: BallCatcher) -> void:
	if catcher == null:
		return
	var offense_team := _turnover_offense_team(catcher.team)
	if offense_team >= 0:
		meter.on_turnover(offense_team)
	meter.add_event(catcher.team, YeetMeter.Event.INTERCEPTION)


func _on_ball_recovered(catcher: BallCatcher, by_defense: bool) -> void:
	if not by_defense or catcher == null:
		return
	var offense_team := _turnover_offense_team(catcher.team)
	if offense_team >= 0:
		meter.on_turnover(offense_team)


func _turnover_offense_team(defender_team: int) -> int:
	var offense := meter.get_offense()
	if offense >= 0 and offense != defender_team:
		return offense
	if defender_team >= 0 and defender_team < meter.team_count() and meter.team_count() == 2:
		return 1 - defender_team
	return -1


func _on_lateral_caught(catcher: BallCatcher) -> void:
	if catcher == null:
		return
	meter.add_event(catcher.team, YeetMeter.Event.LATERAL)


func _on_taunt_completed(player: PlayerController) -> void:
	var team := team_of(player)
	if team >= 0:
		meter.add_event(team, YeetMeter.Event.TAUNT)


func _unbind_rosters() -> void:
	for player in _bound_players:
		if is_instance_valid(player):
			for conn in player.taunt_completed.get_connections():
				if conn["callable"].get_object() == self:
					player.taunt_completed.disconnect(conn["callable"])
	_bound_players.clear()


## A big hit credits the defense: the other team than the carrier's.
func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	if outcome != Tackle.Outcome.BIG_HIT:
		return
	var team := team_of(carrier)
	if team >= 0:
		meter.add_event(1 - team, YeetMeter.Event.BIG_HIT)


func _on_forced_fumble(_carrier: Node3D, tackler: Node3D, _velocity: Vector3) -> void:
	meter.add_event(team_of(tackler), YeetMeter.Event.FORCED_FUMBLE)


func _on_move_beat_tackle(carrier: Node3D, _tackler: Node3D, move: int) -> void:
	var event := _event_for_move(move)
	if event >= 0:
		var moves: CarrierMoves = carrier.get("carrier_moves") as CarrierMoves if is_instance_valid(carrier) else null
		var styled := moves != null and moves.is_style_evade()
		meter.add_event(team_of(carrier), event, styled)


## A wall jump's i-frames made a tackler whiff (#277): the carrier's team.
func _on_wall_iframes_beat_tackle(carrier: Node3D, _tackler: Node3D) -> void:
	var team := team_of(carrier)
	if team >= 0:
		meter.add_event(team, YeetMeter.Event.WALL_JUKE, true)


## A tackle drove the carrier into a sideline wall (#475): the tackler's team,
## paid as a style play.
func _on_wall_slam_tackle(_carrier: Node3D, tackler: Node3D, _wall: int) -> void:
	var team := team_of(tackler)
	if team >= 0:
		meter.add_event(team, YeetMeter.Event.WALL_SLAM, true)


## A pass rusher took the QB down (#226).
func add_sack(team: int) -> void:
	meter.add_event(team, YeetMeter.Event.SACK)


## The team of a player body (its BallCatcher's team), or -1.
static func team_of(node: Variant) -> int:
	if typeof(node) != TYPE_OBJECT or not is_instance_valid(node) or not (node is Node):
		return -1
	var catcher: BallCatcher = null
	if node is BallCatcher:
		catcher = node
	else:
		for child in (node as Node).get_children():
			if child is BallCatcher:
				catcher = child
				break
	return catcher.team if catcher != null else -1


static func _event_for_move(move: int) -> int:
	match move:
		CarrierMoves.State.HURDLE, CarrierMoves.State.TRUCK:
			return YeetMeter.Event.HURDLE_OR_TRUCK
		CarrierMoves.State.JUKE, CarrierMoves.State.SPIN, CarrierMoves.State.STIFF_ARM:
			return YeetMeter.Event.MOVE_BEAT_TACKLE
	return -1


func _on_scored(team: int, kind: int, _points: int, _score_0: int, _score_1: int) -> void:
	if kind == MatchScore.Kind.TOUCHDOWN:
		meter.add_event(team, YeetMeter.Event.TOUCHDOWN)


func _on_downs_changed(offense: int, _down: int, _spot_yd: float, _line_to_gain_yd: float) -> void:
	meter.set_offense(offense)


func _on_phase_changed(phase: int, previous: int, _is_try: bool) -> void:
	_phase = phase
	if phase == Phase.PLAY_CALL and previous != Phase.NONE:
		meter.end_play()
	elif phase == Phase.PRE_SNAP:
		for team in meter.team_count():
			if team != human_team:
				meter.activate(team)


func _on_meter_changed(team: int) -> void:
	_bus().yeet_meter_changed.emit(team, meter.get_fraction(team), meter.is_active(team))


func _on_activated(team: int) -> void:
	_apply_boost(team)
	_bus().yeet_meter_activated.emit(team)


func _on_ended(team: int) -> void:
	_apply_boost(team)
	_bus().yeet_meter_ended.emit(team)


## Puts the team's current rating scale on its bodies' speed and hands.
func _apply_boost(team: int) -> void:
	var active := meter.is_active(team)
	if _ball != null and is_instance_valid(_ball) and team >= 0 and team < _ball.yeet_active_teams.size():
		_ball.yeet_active_teams[team] = active
	if team < 0 or team >= _rosters.size():
		return
	var scale := meter.rating_scale(team)
	var human_scale := meter.human_speed_scale(team)
	for body: Variant in _rosters[team]:
		var player := body as PlayerController
		if player == null or not is_instance_valid(player):
			continue
		player.yeet_active = active
		player.movement.speed_scale = human_scale if (active and player.human_controlled) else scale
		var catcher := player.get_catcher()
		if catcher != null:
			catcher.rating_scale = scale


## Keeps active-Yeet speed scales synced when human control switches mid-play (#450).
func _sync_active_speed_scales() -> void:
	if meter == null:
		return
	for team in mini(_rosters.size(), meter.team_count()):
		if not meter.is_active(team):
			continue
		var scale := meter.rating_scale(team)
		var human_scale := meter.human_speed_scale(team)
		for body: Variant in _rosters[team]:
			var player := body as PlayerController
			if player == null or not is_instance_valid(player):
				continue
			player.yeet_active = true
			player.movement.speed_scale = human_scale if player.human_controlled else scale


func _bus() -> EventsBus:
	return events if events != null else Events
