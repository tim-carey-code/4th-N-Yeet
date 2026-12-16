# What AI players do once a play turns into a scramble (issue #229, docs/gdd/07):
# the ball is loose (fumble, dropped lateral) or the team without the ball now
# holds it (interception, fumble recovery, lateral picked up). The brains of the
# play (OffenseCoordinator, DefenseCoordinator) only know the original script, so
# before this the field froze. Both active drivers hand their AI bodies to this
# while is_active(ball) is true:
# - Ball LOOSE: the nearest AI player on each team contests the ball while
#   teammates give the recovery spot room.
# - Ball HELD after a recovery or takeaway: opponents pursue the carrier, and
#   try a wrap or dive tackle when in range (same odds as a human tackle).
# - Ball HELD by this team: the carrier runs for the goal his team now attacks;
#   teammates run at the nearest chaser to block (escort ahead if none are left).
# - Ball knocked up live off a pass (#866, Ball.is_tipped): the nearest AI
#   players of each team go for where it comes down; the rest close in.
# - Ball LATERAL during a scramble: the receiver runs to the landing spot,
#   teammates escort him, and opponents close in without tackling before the catch.
# Human-controlled bodies are never steered. Pure steering on world metres, so it
# works for 7v7 and 11v11.
class_name TurnoverScramble
extends RefCounted

## Longest pursuit lead (seconds) when aiming at a moving carrier.
const MAX_LEAD_S := 1.5
## A body this close (metres) to its target stops instead of jittering.
const ARRIVE_M := 0.3
## How far ahead of the carrier (metres) spare blockers escort.
const ESCORT_AHEAD_M := 3.0

## One tackle cooldown per body, so each AI player pays for his own misses.
var _tacklers: Dictionary = {}
var _ball: Ball
var _recovered_loose_ball := false


## Reset on each new play and listen for a recovery even between driver ticks.
func prepare(ball: Ball) -> void:
	if _ball != ball:
		if is_instance_valid(_ball):
			_ball.recovered.disconnect(_on_recovered)
		_ball = ball
		if is_instance_valid(_ball):
			_ball.recovered.connect(_on_recovered)
	_recovered_loose_ball = false
	_tacklers.clear()


func _on_recovered(_catcher: BallCatcher, _by_defense: bool) -> void:
	_recovered_loose_ball = true


## A loose ball, a recovery by either team, or a takeaway ends the scripted play.
func is_active(ball: Ball) -> bool:
	if ball == null or not is_instance_valid(ball):
		return false
	match ball.state:
		Ball.State.LOOSE:
			return true
		Ball.State.HELD:
			return ball.holder != null and (_recovered_loose_ball or ball.holding_team() != ball.team)
		Ball.State.LATERAL:
			return _recovered_loose_ball or ball.holding_team() != ball.team
		Ball.State.IN_FLIGHT:
			return ball.is_tipped()
	return false


## The body holding the ball, or null.
static func carrier_body(ball: Ball) -> PlayerController:
	if ball == null or not is_instance_valid(ball) or ball.state != Ball.State.HELD \
			or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	if ball.holder is PlayerController:
		return ball.holder as PlayerController
	return ball.holder.get_parent() as PlayerController


## Every body in the scene whose team is `team` (or, with `other`, any other team).
static func bodies_in_tree(tree: SceneTree, team: int, other := false) -> Array[PlayerController]:
	var out: Array[PlayerController] = []
	if tree == null:
		return out
	for node in tree.get_nodes_in_group(BallCatcher.GROUP):
		var c := node as BallCatcher
		var body := c.get_parent() as PlayerController if c != null else null
		if body != null and ((c.team != team) == other):
			out.append(body)
	return out


## One frame. `mine` are this driver's bodies (human-controlled ones are skipped),
## `opponents` the other team's. `tuning` and `tackle` are for tackle attempts;
## either may be null (then bodies only chase).
func step(delta: float, ball: Ball, mine: Array[PlayerController], my_team: int,
		opponents: Array[PlayerController], tuning: DefenseAITuning, tackle: Tackle) -> void:
	for t: HumanTackle in _tacklers.values():
		t.advance(delta)
	if ball == null or not is_instance_valid(ball):
		return
	if ball.state == Ball.State.LOOSE:
		_contest_loose_ball(ball, mine, my_team)
		return
	if ball.is_tipped():
		_chase_popped_ball(ball, mine)
		return
	var is_pitch := ball.state == Ball.State.LATERAL
	var carrier := carrier_body(ball)
	if is_pitch:
		var receiver := ball.flight_target()
		carrier = receiver.get_parent() as PlayerController if receiver != null else null
	if carrier == null:
		return
	if ball.holding_team() == my_team:
		_escort(ball, carrier, mine, opponents, is_pitch)
	else:
		_pursue(carrier, mine, tuning, null if is_pitch else tackle)


## How many AI players per team go straight for a ball knocked up live.
const POPPED_CHASERS := 2
## The rest close in to this far (metres) from where it comes down.
const POPPED_RING_M := 3.0


func _chase_popped_ball(ball: Ball, mine: Array[PlayerController]) -> void:
	var spot := _flat(ball.position_in(ball.flight_time_left()))
	var order: Array[PlayerController] = []
	for body in mine:
		if body != null and is_instance_valid(body) and not body.human_controlled:
			order.append(body)
	order.sort_custom(func(a: PlayerController, b: PlayerController) -> bool:
		return _flat(a.global_position).distance_squared_to(spot) < _flat(b.global_position).distance_squared_to(spot))
	for i in order.size():
		var body := order[i]
		if i < POPPED_CHASERS:
			_steer(body, spot)
			continue
		var offset := _flat(body.global_position) - spot
		if offset.length() <= POPPED_RING_M:
			body.move_command = Vector3.ZERO
		else:
			_steer(body, spot + offset.normalized() * POPPED_RING_M)


func _contest_loose_ball(ball: Ball, mine: Array[PlayerController], my_team: int) -> void:
	var spot := _flat(ball.global_position)
	if ball.lateral_tuning == null:
		for body in mine:
			_steer(body, spot)
		return
	var recovery_radius := ball.lateral_tuning.recover_radius_m
	var can_recover := ball.global_position.y <= ball.lateral_tuning.recover_height_m
	var challenger: PlayerController = null
	var nearest := INF
	for body in mine:
		if body.human_controlled:
			continue
		var distance := _flat(body.global_position).distance_squared_to(spot)
		if distance < nearest:
			challenger = body
			nearest = distance
	for i in mine.size():
		var body := mine[i]
		if body == challenger and can_recover:
			_steer(body, spot)
			continue
		var offset := _flat(body.global_position) - spot
		var outward := offset.normalized()
		if offset.is_zero_approx():
			outward = Vector2.RIGHT.rotated(TAU * (float(i) + 0.5 * my_team) / mine.size())
		# Stand outside pickup range until the bounce is low enough to contest.
		# Give the challengers an extra lane through their supporting teammates.
		var radius := recovery_radius if body == challenger else recovery_radius * 2.0
		_steer(body, spot + outward * (radius + ARRIVE_M))


func _pursue(carrier: PlayerController, mine: Array[PlayerController],
		tuning: DefenseAITuning, tackle: Tackle) -> void:
	var c_pos := _flat(carrier.global_position)
	var c_vel := _flat(carrier.velocity)
	for body in mine:
		if body == carrier or body.human_controlled:
			continue
		# Read by name: naming body.tuning here makes a cyclic parse error when some
		# test suites load first.
		var body_tuning := body.get(&"tuning") as MovementTuning
		var speed: float = body_tuning.top_speed_mps if body_tuning != null else 1.0
		if body.movement != null:
			speed *= body.movement.role_speed_cap
		var aim := Pursuit.intercept_point(_flat(body.global_position), maxf(speed, 0.1),
				c_pos, c_vel, 1.0, MAX_LEAD_S)
		_steer(body, aim)
		_try_tackle(body, carrier, tuning, tackle)


func _try_tackle(body: PlayerController, carrier: PlayerController,
		tuning: DefenseAITuning, tackle: Tackle) -> void:
	if tuning == null or tackle == null:
		return
	var dist_yd := (_flat(body.global_position) - _flat(carrier.global_position)).length() \
			/ ArenaData.YARDS_TO_METERS
	if dist_yd > tuning.dive_range_yd:
		return
	var key := body.get_instance_id()
	if not _tacklers.has(key):
		_tacklers[key] = HumanTackle.new()
	var attempt: HumanTackle = _tacklers[key]
	attempt.attempt(body, carrier, tackle, tuning, dist_yd > tuning.wrap_range_yd, false)


func _escort(ball: Ball, carrier: PlayerController, mine: Array[PlayerController],
		opponents: Array[PlayerController], is_pitch: bool) -> void:
	var c_pos := _flat(carrier.global_position)
	var forward := LiveBallPort.yd_dir_to_world(Vector2(0.0, float(ball.holding_dir())))
	if carrier in mine and not carrier.human_controlled:
		if is_pitch:
			_steer(carrier, _flat(ball.position_in(ball.flight_time_left())))
		else:
			carrier.move_command = forward
	# Chasers, nearest to the carrier first; each blocker takes the nearest free one.
	var chasers: Array[PlayerController] = opponents.duplicate()
	chasers.sort_custom(func(a: PlayerController, b: PlayerController) -> bool:
		return _flat(a.global_position).distance_squared_to(c_pos) \
				< _flat(b.global_position).distance_squared_to(c_pos))
	var blockers: Array[PlayerController] = []
	for body in mine:
		if body != carrier and not body.human_controlled:
			blockers.append(body)
	var spare: Vector2 = c_pos + Vector2(forward.x, forward.z) * ESCORT_AHEAD_M
	for chaser in chasers:
		if blockers.is_empty():
			break
		var c2 := _flat(chaser.global_position)
		var best := 0
		for i in blockers.size():
			if _flat(blockers[i].global_position).distance_squared_to(c2) \
					< _flat(blockers[best].global_position).distance_squared_to(c2):
				best = i
		_steer(blockers[best], c2 + _flat(chaser.velocity) * 0.25)
		blockers.remove_at(best)
	for body in blockers:
		_steer(body, spare)


func _steer(body: PlayerController, target: Vector2) -> void:
	if body == null or not is_instance_valid(body) or body.human_controlled:
		return
	var to := target - _flat(body.global_position)
	if to.length() <= ARRIVE_M:
		body.move_command = Vector3.ZERO
	else:
		var d := to.normalized()
		body.move_command = Vector3(d.x, 0.0, d.y)


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
