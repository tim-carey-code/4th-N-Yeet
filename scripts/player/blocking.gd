# Block engagement (issue #231, docs/gdd/07): an offensive blocker who meets a
# defender on the ball's side of him locks him up for a while, so the defender
# can't run straight through him to the carrier.
#
# Before this, BlockerAI steered into rushers and set TACKLE_OR_BLOCK, but
# nothing read it: defenders slid off the blocker's capsule at full speed.
#
# Every live frame:
# - Each running block ticks. It ends when the hold time is up (the defender
#   sheds and can't be picked up again for shed_cooldown_s), when the two drift
#   apart past release_range_m, or when either one gets the ball.
# - Free blockers (offense bodies whose play job is to block: BlockerAI brains
#   in the active AIOffenseDriver, and receivers who pivoted to downfield
#   blocking once the carrier crossed the line, #256; never a receiver still on
#   his route, never the carrier) take on the nearest free
#   defender within engage_range_m who has the blocker between him and the
#   ball. One blocker holds one defender.
# - A held defender's top speed is capped at held_speed_scale, his blocker's
#   at blocker_speed_scale (PlayerMovement.hold_scale), human or AI alike.
#   Tackle asks blocks_tackle() so a held defender can only tackle a carrier
#   who runs right past him (engaged_tackle_reach_m).
# The hold time comes from the blocker's Blocking/Strength against the
# defender's Pass Rush/Strength (BlockingTuning.hold_seconds). Values live in
# data/rules/blocking_tuning.tres.
#
# The match binds the Ball and the rosters (index = team) and calls
# step_match() each frame; tests can call step() with bodies directly.
class_name Blocking
extends Node

## A block started: the defender is held for hold_s seconds.
signal block_engaged(blocker: PlayerController, defender: PlayerController, hold_s: float)
## A block ended. shed is true when the defender beat it on time, false when
## the two came apart or the play moved on.
signal block_ended(blocker: PlayerController, defender: PlayerController, shed: bool)

const EventsBus := preload("res://scripts/autoload/events.gd")


## One running block.
class Engagement:
	var blocker: PlayerController
	var defender: PlayerController
	var hold_s := 0.0
	var elapsed_s := 0.0


@export var tuning: BlockingTuning = preload("res://data/rules/blocking_tuning.tres")

## The bus to listen on. Null means the Events autoload. Set before entering the tree.
var events: EventsBus = null
var ball: Ball = null
## Bodies per team: rosters[team] is that team's Array of PlayerController.
var rosters: Array = []
## Offense drivers per team: their BlockerAI brains say who blocks this play.
var offense_drivers: Array = []

## Running blocks, by the defender's instance id.
var engagements: Dictionary = {}
## Seconds left before each defender (instance id) can be blocked again.
var _defender_cooldown: Dictionary = {}
## Seconds left before each blocker (instance id) can block again.
var _blocker_cooldown: Dictionary = {}
var _live := false
var _connected_bus: EventsBus = null


func _ready() -> void:
	if tuning == null:
		push_error("Blocking: no tuning")
	else:
		for e in tuning.validate():
			push_error("Blocking: invalid tuning: %s" % e)


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	release_all()


func _physics_process(delta: float) -> void:
	step_match(delta)


func bind(p_ball: Ball, p_rosters: Array, p_offense_drivers: Array = []) -> void:
	ball = p_ball
	rosters = p_rosters
	offense_drivers = p_offense_drivers


func is_live() -> bool:
	return _live


## One live frame of the match: ball.team's bodies block the other team's.
func step_match(delta: float) -> void:
	if not _live or ball == null or not is_instance_valid(ball) \
			or ball.team < 0 or ball.team >= rosters.size() or rosters.size() < 2:
		return
	var carrier := _carrier()
	# A takeaway: the old offense isn't blocking for anyone now.
	if carrier != null and _team_of(carrier) != ball.team:
		release_all()
		return
	var blockers := play_blockers(ball.team)
	var defenders: Array[PlayerController] = []
	for team in rosters.size():
		if team == ball.team:
			continue
		for body: PlayerController in rosters[team]:
			defenders.append(body)
	step(delta, blockers, defenders, ball.global_position, carrier)


## The bodies of this team whose job this play is to block: those run by a
## BlockerAI brain in the team's active offense driver, plus receivers who pivoted
## to downfield blocking (#256) and are not human-controlled. Empty without one.
func play_blockers(team: int) -> Array[PlayerController]:
	var out: Array[PlayerController] = []
	if team < 0 or team >= offense_drivers.size():
		return out
	var driver := offense_drivers[team] as AIOffenseDriver
	if driver == null or not driver.active or driver.coordinator == null:
		return out
	for role: StringName in driver.coordinator.brains:
		var brain: PlayerBrain = driver.coordinator.brains[role]
		var receiver := brain as ReceiverAI
		if brain is BlockerAI or (receiver != null and receiver.pivoted_to_block):
			var body: PlayerController = driver.players.get(role)
			if body != null and is_instance_valid(body) and not (receiver != null and body.human_controlled):
				out.append(body)
	return out


## One frame with the bodies given: tick running blocks, start new ones, then
## set every body's hold_scale. anchor is where the ball is (the side a blocker
## must stand on); carrier (may be null) never blocks or gets blocked.
func step(delta: float, blockers: Array[PlayerController], defenders: Array[PlayerController],
		anchor: Vector3, carrier: PlayerController = null) -> void:
	if tuning == null:
		return
	_tick_cooldowns(delta)
	for id: int in engagements.keys():
		var e: Engagement = engagements[id]
		if not is_instance_valid(e.blocker) or not is_instance_valid(e.defender) \
				or e.blocker == carrier or e.defender == carrier:
			_end(id, false)
			continue
		e.elapsed_s += delta
		if e.elapsed_s >= e.hold_s:
			_end(id, true)
		elif _flat_distance(e.blocker, e.defender) > tuning.release_range_m:
			_end(id, false)
	_start_new(blockers, defenders, anchor, carrier)
	_apply_scales(blockers, defenders)


## True while this defender is held by a block.
func is_held(defender: Node) -> bool:
	return defender != null and engagements.has(defender.get_instance_id())


## The blocker holding this defender, or null.
func blocker_of(defender: Node) -> PlayerController:
	if not is_held(defender):
		return null
	return (engagements[defender.get_instance_id()] as Engagement).blocker


## True when a tackle by this defender must do nothing: he is held and the
## carrier is further than engaged_tackle_reach_m from him.
func blocks_tackle(tackler: Node3D, carrier: Node3D) -> bool:
	if tuning == null or not is_held(tackler) or carrier == null or not is_instance_valid(carrier):
		return false
	var d := Vector2(tackler.global_position.x - carrier.global_position.x,
			tackler.global_position.z - carrier.global_position.z).length()
	return d > tuning.engaged_tackle_reach_m


## Seconds this blocker would hold this defender, from their ratings.
func hold_seconds_for(blocker: PlayerController, defender: PlayerController) -> float:
	return tuning.hold_seconds(blocker_rating(blocker), defender_rating(defender))


func blocker_rating(body: PlayerController) -> float:
	var data := body.player_data if body != null else null
	if data == null:
		return tuning.default_rating
	return lerpf(float(data.strength), float(data.blocking), tuning.blocker_blocking_share)


func defender_rating(body: PlayerController) -> float:
	var data := body.player_data if body != null else null
	if data == null:
		return tuning.default_rating
	return lerpf(float(data.strength), float(data.pass_rush), tuning.defender_rush_share)


## Ends every block and frees every body's speed (between plays).
func release_all() -> void:
	for id: int in engagements.keys():
		_end(id, false, false)
	engagements.clear()
	_defender_cooldown.clear()
	_blocker_cooldown.clear()


func _start_new(blockers: Array[PlayerController], defenders: Array[PlayerController],
		anchor: Vector3, carrier: PlayerController) -> void:
	var busy_blockers := {}
	for id: int in engagements:
		busy_blockers[(engagements[id] as Engagement).blocker.get_instance_id()] = true
	# Every legal pair, nearest first, so the closest contacts lock up first.
	var pairs: Array = []
	for b in blockers:
		if not is_instance_valid(b) or b == carrier or busy_blockers.has(b.get_instance_id()) \
				or _blocker_cooldown.has(b.get_instance_id()):
			continue
		for d in defenders:
			if not is_instance_valid(d) or d == carrier or engagements.has(d.get_instance_id()) \
					or _defender_cooldown.has(d.get_instance_id()):
				continue
			var dist := _flat_distance(b, d)
			if dist > tuning.engage_range_m or not _in_front(b, d, anchor):
				continue
			pairs.append([dist, b, d])
	pairs.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	for p: Array in pairs:
		var b: PlayerController = p[1]
		var d: PlayerController = p[2]
		if busy_blockers.has(b.get_instance_id()) or engagements.has(d.get_instance_id()):
			continue
		var e := Engagement.new()
		e.blocker = b
		e.defender = d
		e.hold_s = hold_seconds_for(b, d)
		engagements[d.get_instance_id()] = e
		busy_blockers[b.get_instance_id()] = true
		block_engaged.emit(b, d, e.hold_s)


## True when the blocker stands on the ball's side of the defender.
func _in_front(blocker: PlayerController, defender: PlayerController, anchor: Vector3) -> bool:
	var to_anchor := Vector2(anchor.x - defender.global_position.x, anchor.z - defender.global_position.z)
	var to_blocker := Vector2(blocker.global_position.x - defender.global_position.x,
			blocker.global_position.z - defender.global_position.z)
	if to_anchor.length() < 0.01 or to_blocker.length() < 0.01:
		return true
	return to_anchor.normalized().dot(to_blocker.normalized()) >= tuning.engage_front_cos


func _apply_scales(blockers: Array[PlayerController], defenders: Array[PlayerController]) -> void:
	var scales := {}
	for id: int in engagements:
		var e: Engagement = engagements[id]
		scales[e.defender.get_instance_id()] = tuning.held_speed_scale
		scales[e.blocker.get_instance_id()] = tuning.blocker_speed_scale
	for body in blockers + defenders:
		if is_instance_valid(body) and body.movement != null:
			body.movement.hold_scale = scales.get(body.get_instance_id(), 1.0)


func _end(id: int, shed: bool, announce := true) -> void:
	var e: Engagement = engagements.get(id)
	engagements.erase(id)
	if e == null:
		return
	for body in [e.blocker, e.defender]:
		if is_instance_valid(body) and body.movement != null:
			body.movement.hold_scale = 1.0
	if shed:
		_defender_cooldown[id] = tuning.shed_cooldown_s
	if is_instance_valid(e.blocker):
		_blocker_cooldown[e.blocker.get_instance_id()] = tuning.blocker_recover_s
	if announce and is_instance_valid(e.blocker) and is_instance_valid(e.defender):
		block_ended.emit(e.blocker, e.defender, shed)


func _tick_cooldowns(delta: float) -> void:
	for table: Dictionary in [_defender_cooldown, _blocker_cooldown]:
		for id: int in table.keys():
			var left: float = table[id] - delta
			if left <= 0.0:
				table.erase(id)
			else:
				table[id] = left


func _carrier() -> PlayerController:
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	return ball.holder as PlayerController if ball.holder is PlayerController \
			else ball.holder.get_parent() as PlayerController


func _team_of(body: PlayerController) -> int:
	for team in rosters.size():
		if (rosters[team] as Array).has(body):
			return team
	return -1


static func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	if not _live:
		release_all()
