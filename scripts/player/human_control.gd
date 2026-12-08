# Picks which of the human team's bodies the human plays (issue #28).
# The match calls choose() and apply() every physics frame of a live play; the answer is the
# one body with human_controlled set, every other body of the team is the AI's.
# - The carrier, whenever the human's team holds the ball (the QB at the snap).
# - A pass in the air: the teammate nearest where it comes down (the receiver
#   on offense, the best man to pick it off on defense).
# - A loose ball or a lateral in the air: the teammate nearest the ball.
# - Otherwise (the other team has the ball): the teammate nearest the ball,
#   and he is kept until someone else is closer by switch_margin_m, so control
#   does not flicker between two defenders. The switch_defender action jumps
#   to the nearest other defender at once.
class_name HumanControl
extends RefCounted

## The human's team (index into the match's rosters).
var team := 0
## How much closer another defender must be before control moves to him.
var switch_margin_m := 0.0
## The body the human plays now, or null.
var current: PlayerController = null

var _ball: Ball = null


func _init(p_team := 0, p_switch_margin_m := 0.0) -> void:
	team = p_team
	switch_margin_m = p_switch_margin_m


## Chooses the body for this frame from the human team's roster. Pass
## manual_switch when the switch_defender button was pressed this frame.
func choose(ball: Ball, roster: Array, manual_switch := false) -> PlayerController:
	var bodies: Array[PlayerController] = []
	for b: PlayerController in roster:
		if is_instance_valid(b):
			bodies.append(b)
	if bodies.is_empty() or ball == null or not is_instance_valid(ball):
		current = null
		return null
	_ball = ball
	var holder := _holder_in(ball, bodies)
	if holder != null:
		current = holder
		return current
	var at := ball.global_position
	if ball.state == Ball.State.IN_FLIGHT:
		at = ball.position_in(ball.flight_time_left())
	var nearest := _nearest(bodies, at, null)
	if manual_switch:
		current = _nearest(bodies, ball.global_position, current)
	elif current == null or not bodies.has(current) or ball.state in [Ball.State.IN_FLIGHT, Ball.State.LATERAL, Ball.State.LOOSE]:
		current = nearest
	elif _flat_distance(nearest, at) + switch_margin_m < _flat_distance(current, at):
		current = nearest
	return current


## Forgets the last body (a new play starts fresh).
func reset() -> void:
	current = null


## Sets human_controlled on exactly the chosen body (null: nobody).
func apply(chosen: PlayerController, roster: Array) -> void:
	for b: PlayerController in roster:
		if is_instance_valid(b):
			b.human_controlled = b == chosen
			# Carrier moves (issue #118) need to know who holds the ball.
			if _ball != null and is_instance_valid(_ball):
				b.ball = _ball


func _holder_in(ball: Ball, bodies: Array[PlayerController]) -> PlayerController:
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	for b in bodies:
		if ball.holder == b or ball.holder.get_parent() == b:
			return b
	return null


func _nearest(bodies: Array[PlayerController], at: Vector3, excluding: PlayerController) -> PlayerController:
	var best: PlayerController = null
	var best_d := INF
	for b in bodies:
		if b == excluding:
			continue
		var d := _flat_distance(b, at)
		if d < best_d:
			best = b
			best_d = d
	return best if best != null else excluding


static func _flat_distance(b: PlayerController, at: Vector3) -> float:
	return Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length()
