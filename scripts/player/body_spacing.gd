# Keeps player bodies from standing inside each other (Haymaker, arcade feel).
#
# Player capsules only collide with the ground and walls (player_capsule.tscn
# mask), so without this step bodies walked straight through each other: about
# three pairs overlapped at any moment of a live CPU match. Every physics frame,
# after the bodies have moved, this pushes overlapping pairs apart along the
# line between them. A block holds its two players at a fixed gap.
#
# It only nudges positions (with move_and_collide, so nobody is shoved through
# a wall) and never touches velocity or the rules: tackles, blocks and catches
# still decide on their own. Bodies in the air, on the turf or mid-lunge are left
# alone so hurdles, dives and tackle lunges still reach their target.
class_name BodySpacing
extends Node

@export var tuning: BodySpacingTuning = preload("res://data/players/body_spacing_tuning.tres")

## Bodies per team; index = team.
var rosters: Array = []
var ball: Ball = null
## Block engagements: pairs held at tuning.block_gap_m. Null skips that.
var blocking: Blocking = null
## For hurdled, dive-recovering and stumbling bodies. Null skips those checks.
var tackle: Tackle = null
var events: Node = null
## Bodies in the air are left alone when true. Tests with no floor turn it off.
var require_floor := true

var _live := false
var _connected_bus: Node = null


func _init() -> void:
	# After the bodies (priority 0), before the line-of-scrimmage clamp (100).
	process_physics_priority = 90


func _ready() -> void:
	if tuning == null:
		push_error("BodySpacing: no tuning")
	else:
		for e in tuning.validate():
			push_error("BodySpacing: invalid tuning: %s" % e)


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


func bind(p_ball: Ball, p_rosters: Array) -> void:
	ball = p_ball
	rosters = p_rosters


func is_live() -> bool:
	return _live


func _physics_process(_delta: float) -> void:
	step_match()


## One frame of spacing during a live play.
func step_match() -> void:
	if not _live or tuning == null:
		return
	var bodies: Array[PlayerController] = []
	var teams: Array[int] = []
	for team in rosters.size():
		for body: PlayerController in rosters[team]:
			if is_instance_valid(body) and body.is_inside_tree():
				bodies.append(body)
				teams.append(team)
	separate(bodies, teams, _holder())


## Pushes apart every overlapping pair in bodies. teams[i] is bodies[i]'s team.
## holder is the ball holder (or null). Public for tests.
func separate(bodies: Array[PlayerController], teams: Array[int], holder: PlayerController) -> void:
	var free: Array[bool] = []
	for body in bodies:
		free.append(_can_push(body))
	for _pass in tuning.iterations:
		for i in bodies.size():
			if not free[i]:
				continue
			for j in range(i + 1, bodies.size()):
				if not free[j]:
					continue
				_separate_pair(bodies[i], bodies[j], teams[i] == teams[j], holder)


func _separate_pair(a: PlayerController, b: PlayerController, mates: bool,
		holder: PlayerController) -> void:
	var gap := tuning.opponent_gap_m
	if mates:
		if tuning.skip_holder_teammates and holder != null and (a == holder or b == holder):
			return
		gap = tuning.teammate_gap_m
	elif blocking != null and (blocking.defender_of(a) == b or blocking.defender_of(b) == a):
		gap = tuning.block_gap_m
	var d := b.global_position - a.global_position
	d.y = 0.0
	var dist := d.length()
	if dist >= gap:
		return
	var dir := d / dist if dist > 0.0001 else _fallback_dir(a, b)
	var overlap := gap - dist
	# Share of the overlap a moves; b moves the rest.
	var a_share := 0.5
	if not mates and holder != null:
		if a == holder:
			a_share = tuning.carrier_push_share
		elif b == holder:
			a_share = 1.0 - tuning.carrier_push_share
	a.move_and_collide(-dir * overlap * a_share)
	b.move_and_collide(dir * overlap * (1.0 - a_share))


## A body is pushed only while standing and moving on its feet.
func _can_push(body: PlayerController) -> bool:
	if require_floor and not body.is_on_floor():
		return false
	if body.wall_moves != null and body.wall_moves.state != WallMoves.State.NONE:
		return false
	if body.is_in_tackle_lunge() or body.is_tackle_sliding():
		return false
	if blocking != null and blocking.is_downed(body):
		return false
	if tackle != null and (tackle.is_hurdled(body) or tackle.is_dive_recovering(body)):
		return false
	return true


## Two bodies on the exact same spot: split them sideways by instance id so the
## push is repeatable.
static func _fallback_dir(a: PlayerController, b: PlayerController) -> Vector3:
	return Vector3.RIGHT if a.get_instance_id() < b.get_instance_id() else Vector3.LEFT


func _holder() -> PlayerController:
	if ball == null or not is_instance_valid(ball) or ball.state != Ball.State.HELD \
			or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	if ball.holder is PlayerController:
		return ball.holder as PlayerController
	return ball.holder.get_parent() as PlayerController


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
