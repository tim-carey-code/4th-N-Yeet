# Lets a node take part in catches (issue #20). Players add one as a child; the
# ball finds them through the "ball_catchers" group. Its position is the
# player's feet. Wall catches (#32) can raise reach_m while a player leaps.
class_name BallCatcher
extends Node3D

const GROUP := &"ball_catchers"

## Which team this player is on. Compared with the ball's team: same team
## catches, other team intercepts.
@export var team: int = 0
## Catching rating, 0 to 100 (docs/gdd/08).
@export_range(0, 100) var catching: int = 50
## Highest point the hands reach above the feet, in meters (docs/gdd/04: 2.6 m
## standing).
@export var reach_m: float = 2.6

## Velocity used when the parent isn't a CharacterBody3D (tests, dummies).
var velocity: Vector3 = Vector3.ZERO


func _enter_tree() -> void:
	add_to_group(GROUP)


## The player's current velocity, for leading passes.
func get_velocity() -> Vector3:
	var body := get_parent() as CharacterBody3D
	return body.velocity if body != null else velocity
