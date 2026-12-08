# Tells every player about the pass in the air in a live match (issue #83), so
# wall catches (#32) can happen in a game: when the Ball is thrown, every
# PlayerController that has a BallCatcher child (both teams, human or AI) gets
# incoming_ball set to it; when the pass is settled (caught, incomplete,
# intercepted) or the match leaves LIVE, it is cleared again.
#
# PlayerController.pass_incoming() only counts a pass of the player's own team
# that is still in flight, so defenders and laterals never trigger a wall
# catch; setting it for everyone keeps this node free of team bookkeeping.
#
# The match scene (#28) adds one of these per Ball and sets `ball` (before it
# enters the tree, or call watch() later). Players are found through the
# BallCatcher group when the pass is thrown, so substitutions and either team's
# possession need no setup.
class_name IncomingPassWiring
extends Node

const EventsBus := preload("res://scripts/autoload/events.gd")

## The match's Ball. Set before entering the tree, or call watch().
var ball: Ball = null
## The bus to listen on. Null means the Events autoload. Set before entering the tree.
var events: EventsBus = null

## The players told about the current pass (cleared when it is settled).
var _told: Array[PlayerController] = []
var _watched: Ball = null
var _connected_bus: EventsBus = null


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	if ball != null:
		watch(ball)


func _exit_tree() -> void:
	clear()
	_unwatch()
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


## Starts listening to this Ball (and stops listening to any other).
func watch(p_ball: Ball) -> void:
	if p_ball == _watched:
		return
	_unwatch()
	ball = p_ball
	if ball == null:
		return
	ball.thrown.connect(_on_thrown)
	ball.caught.connect(_on_settled_by)
	ball.intercepted.connect(_on_settled_by)
	ball.incomplete.connect(clear)
	_watched = ball


## The players currently told about a pass in the air.
func told_players() -> Array[PlayerController]:
	return _told.duplicate()


## Sets incoming_ball on every player body with a BallCatcher.
func tell_players() -> void:
	clear()
	if ball == null or not is_instance_valid(ball) or not ball.is_inside_tree():
		return
	for node in ball.get_tree().get_nodes_in_group(BallCatcher.GROUP):
		var body := (node as Node).get_parent() as PlayerController
		if body == null or body in _told:
			continue
		body.incoming_ball = ball
		_told.append(body)


## Clears incoming_ball on every player this node told (only if it still
## points at this node's Ball).
func clear() -> void:
	for body in _told:
		if is_instance_valid(body) and body.incoming_ball == ball:
			body.incoming_ball = null
	_told.clear()


func _unwatch() -> void:
	if _watched != null and is_instance_valid(_watched):
		_watched.thrown.disconnect(_on_thrown)
		_watched.caught.disconnect(_on_settled_by)
		_watched.intercepted.disconnect(_on_settled_by)
		_watched.incomplete.disconnect(clear)
	_watched = null


func _on_thrown(_receiver: BallCatcher, _is_lob: bool) -> void:
	tell_players()


func _on_settled_by(_catcher: BallCatcher) -> void:
	clear()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if phase != MatchStateMachine.Phase.LIVE:
		clear()
