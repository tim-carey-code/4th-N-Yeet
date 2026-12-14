# Lets a node take part in catches (issue #20). Players add one as a child; the
# ball finds them through the "ball_catchers" group. Its position is the
# player's feet. During a wall catch leap (#32) the hands reach
# begin_leap()'s bonus higher than standing, measured from where the player
# planted, so the body's own rise is not counted twice.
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

## Multiplies the catching rating in catch rolls: 1.0 normally, 1.1 during a
## Yeet Meter cash-in (issue #164).
var rating_scale := 1.0
## Velocity used when the parent isn't a CharacterBody3D (tests, dummies).
var velocity: Vector3 = Vector3.ZERO

var _leaping := false
var _leap_bonus_m := 0.0
var _plant_y := 0.0


## The catching rating catch rolls use (0 to 100), with any Yeet Meter boost.
func effective_catching() -> float:
	return minf(float(catching) * rating_scale, 100.0)


func _enter_tree() -> void:
	add_to_group(GROUP)


## The player's current velocity, for leading passes.
func get_velocity() -> Vector3:
	var body := get_parent() as CharacterBody3D
	return body.velocity if body != null else velocity


## Starts a wall catch leap: until end_leap(), the hands reach bonus_m higher
## than standing reach above the spot where the player planted. plant_y is that
## spot's height when it is not the player's height now (a leap off a wall run
## starts higher than the turf the reach is measured from).
func begin_leap(bonus_m: float, plant_y := NAN) -> void:
	_leaping = true
	_leap_bonus_m = bonus_m
	if not is_nan(plant_y):
		_plant_y = plant_y
	else:
		_plant_y = global_position.y if is_inside_tree() else 0.0


func end_leap() -> void:
	_leaping = false
	_leap_bonus_m = 0.0


func is_leaping() -> bool:
	return _leaping


## Highest point the hands reach without a wall catch leap, in world Y. While
## leaping it stays at the plant spot's standing reach, so the body's rise
## never counts as standing reach.
func standing_top_y() -> float:
	return (_plant_y if _leaping else global_position.y) + reach_m


## Highest point the hands reach right now, in world Y.
func hands_top_y() -> float:
	if _leaping:
		return _plant_y + reach_m + _leap_bonus_m
	return standing_top_y()
