# Picks which of the human team's bodies the human plays (issue #28).
# The match calls choose() and apply() every physics frame of a live play; the answer is the
# one body with human_controlled set, every other body of the team is the AI's.
# - The carrier, whenever the human's team holds the ball (the QB at the snap).
#   Except on a run play before the handoff (handoff_pending, #230): the QB
#   and the back meet and trade the ball on their own, nobody has the stick,
#   and the human gets the back the moment he holds the ball.
# - The human team's pass or pitch in the air: the thrower keeps control until
#   switch_defender takes an eligible receiver near the landing spot (#290).
# - The other team's pass in the air: the defender nearest where it comes down,
#   the best man to pick it off.
# - A manual switch on defense during either flight uses the landing spot.
# - A loose ball or an opponent's pitch on auto: the teammate nearest the ball.
# - Otherwise (the other team has the ball): the teammate nearest the ball,
#   and he is kept until someone else is closer by switch_margin_m, so control
#   does not flicker between two defenders. Auto-switch never takes the stick
#   from a defender in a tackle lunge or within switch_lock_m of the ball (he is
#   lining up a hit). The switch_defender action jumps
#   to the nearest other defender at once. With auto_switch off (the player's
#   option, issue #120) the defender stays put until that button is pressed.
# - Pre-snap on defense: switch_defender cycles to the next defender (cycle()).
#
# One HumanControl serves one human team. A 2P local versus game has two of them,
# one per team, each with its own input_slot (see TeamControllerSlot, #356).
class_name HumanControl
extends RefCounted

## The human's team (index into the match's rosters).
var team := 0
## The InputService player slot of this human (0 is the first pad or keyboard).
## apply() points the chosen body's controls at it, so in a 2P game each team's
## body reads its own player's stick and buttons.
var input_slot := 0
## How much closer another defender must be before control moves to him.
var switch_margin_m := 0.0
## Auto-switch leaves the human's defender alone while he lunges, or while he is
## this close to the ball (0 = no lock): the stick never jumps mid-tackle.
var switch_lock_m := 0.0
## Option gameplay/auto_switch: on defense, control follows the ball by itself.
## Off: it moves only when the human presses switch_defender.
var auto_switch := true
## A run play whose handoff has not happened yet: the AI walks the QB and the
## back to their mesh point, so the human has no one to play until the handoff.
var handoff_pending := false
## The body the human plays now, or null.
var current: PlayerController = null

var _ball: Ball = null


func _init(p_team := 0, p_switch_margin_m := 0.0, p_input_slot := 0) -> void:
	team = p_team
	switch_margin_m = p_switch_margin_m
	input_slot = p_input_slot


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
		if handoff_pending:
			current = null
			return null
		current = holder
		return current
	if ball.is_in_flight() and (manual_switch or ball.holding_team() == team):
		if manual_switch or not bodies.has(current):
			current = _flight_choice(ball, bodies)
		return current
	if not auto_switch and not manual_switch and _on_defense(ball) \
			and current != null and bodies.has(current):
		return current
	var at := ball.position_in(ball.flight_time_left()) if ball.state == Ball.State.IN_FLIGHT \
			else ball.global_position
	var nearest := _nearest(bodies, at, null)
	if not manual_switch and _locked_on(bodies, at):
		return current
	if manual_switch:
		current = _nearest(bodies, at, current)
	elif current == null or not bodies.has(current) or ball.state in [Ball.State.IN_FLIGHT, Ball.State.LATERAL, Ball.State.LOOSE]:
		current = nearest
	elif _flat_distance(nearest, at) + switch_margin_m < _flat_distance(current, at):
		current = nearest
	return current


## True while the current defender is in a tackle lunge, or within switch_lock_m
## of the held ball: auto-switch must not take him away mid-tackle.
func _locked_on(bodies: Array[PlayerController], at: Vector3) -> bool:
	if current == null or not bodies.has(current) or _ball == null \
			or _ball.state != Ball.State.HELD or not _on_defense(_ball):
		return false
	if current.is_in_tackle_lunge():
		return true
	return switch_lock_m > 0.0 and _flat_distance(current, at) <= switch_lock_m


func _flight_choice(ball: Ball, bodies: Array[PlayerController]) -> PlayerController:
	var landing := ball.position_in(ball.flight_time_left())
	if ball.holding_team() != team:
		return _nearest(bodies, landing, null)
	var target := ball.flight_target()
	var eligible: Array[PlayerController] = []
	var preferred: PlayerController = null
	for body in bodies:
		var catcher := body.get_catcher()
		if catcher == null:
			continue
		if catcher == target:
			preferred = body
		if (ball.state == Ball.State.LATERAL and catcher == target) \
				or (ball.state == Ball.State.IN_FLIGHT and ball.receivers_by_slot.has(catcher)):
			eligible.append(body)
	if not eligible.is_empty():
		return _nearest(eligible, landing, null, preferred)
	return current if bodies.has(current) else null


## Pre-snap: the next defender in the roster after the current one (the first
## one when nobody is chosen yet). Returns null for an empty roster.
func cycle(roster: Array) -> PlayerController:
	var bodies: Array[PlayerController] = []
	for b: PlayerController in roster:
		if is_instance_valid(b):
			bodies.append(b)
	if bodies.is_empty():
		current = null
		return null
	var i := bodies.find(current)
	current = bodies[(i + 1) % bodies.size()]
	return current


## True while the other team has the ball or has thrown it.
func _on_defense(ball: Ball) -> bool:
	if ball.state == Ball.State.IN_FLIGHT:
		return ball.team != team
	return ball.state == Ball.State.HELD


## Forgets the last body (a new play starts fresh).
func reset() -> void:
	current = null
	handoff_pending = false


## Sets human_controlled on exactly the chosen body (null: nobody).
func apply(chosen: PlayerController, roster: Array) -> void:
	for b: PlayerController in roster:
		if is_instance_valid(b):
			b.human_controlled = b == chosen
			if b == chosen:
				b.action_prefix = InputService.slot_prefix(input_slot)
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


func _nearest(bodies: Array[PlayerController], at: Vector3, excluding: PlayerController,
		preferred: PlayerController = null) -> PlayerController:
	var best: PlayerController = null
	var best_d := INF
	for b in bodies:
		if b == excluding:
			continue
		var d := _flat_distance(b, at)
		if d < best_d or (b == preferred and is_equal_approx(d, best_d)):
			best = b
			best_d = d
	return best if best != null else excluding


static func _flat_distance(b: PlayerController, at: Vector3) -> float:
	return Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length()
